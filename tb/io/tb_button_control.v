// tb_button_control.v — self-checking testbench for button_control
// Contract: print exactly one `TB_PASS tb_button_control` at the end, or `TB_FAIL tb_button_control: <reason>`.
// Covers docs/input-controller.md section 8 (tb_button_control) and the input-layer cases of
// section 7: bouncing button -> one pulse, board OR host counted once, L/R auto-repeat timing,
// rotate never repeats, L+R = no move, BTNC + SW1 -> use_bomb / use_freeze, host BOMB/FREEZE,
// host keys ignored while link_ok = 0, keys released (timeout) stop the repeat, switches
// synchronized + debounced, actions still sent while paused (game_fsm ignores them, not this module).
`timescale 1ns/1ps
`include "tb_utils.vh"
`include "tetris_defs.vh"

module tb_button_control;
  localparam DEB   = 4;   // DEBOUNCE_CLKS
  localparam DELAY = 40;  // REPEAT_DELAY_CLKS
  localparam RATE  = 16;  // REPEAT_RATE_CLKS
  localparam HOLD  = 60;  // HOLD_CLKS (BTNC tap vs hold)

  reg           clk = 0;
  reg           rst = 0;
  reg  [4:0]    btn_raw = 0;
  reg           sw_pause = 0;
  reg           sw_demo = 0;
  reg  [8:0]    host_keys = 0;
  reg           link_ok = 0;
  wire          move_left;
  wire          move_right;
  wire          rotate;
  wire          soft_drop;
  wire          use_bomb;
  wire          use_freeze;
  wire          pause_level;
  wire          select_level;
  wire          demo_level;
  wire          up_level;
  wire          confirm;
  wire          hard_drop;
  wire          host_select;
  integer errors = 0;

  button_control #(.REPEAT_DELAY_CLKS(DELAY), .REPEAT_RATE_CLKS(RATE), .DEBOUNCE_CLKS(DEB),
                  .HOLD_CLKS(HOLD)) dut (
    .clk(clk),
    .rst(rst),
    .btn_raw(btn_raw),
    .sw_pause(sw_pause),
    .sw_demo(sw_demo),
    .host_keys(host_keys),
    .link_ok(link_ok),
    .move_left(move_left),
    .move_right(move_right),
    .rotate(rotate),
    .soft_drop(soft_drop),
    .use_bomb(use_bomb),
    .use_freeze(use_freeze),
    .pause_level(pause_level),
    .select_level(select_level),
    .demo_level(demo_level),
    .up_level(up_level),
    .confirm(confirm),
    .hard_drop(hard_drop),
    .host_select(host_select)
  );

  always #5 clk = ~clk;  // 100 MHz

  // ---------- pulse counters ----------
  integer now = 0;
  integer n_l = 0, n_r = 0, n_rot = 0, n_bomb = 0, n_frz = 0, n_conf = 0, n_hard = 0, n_sel = 0;
  integer t_rot = -1, t_up = -1;   // first rotate pulse / first up_level clock
  integer t_l [0:31];
  always @(posedge clk) begin
    now <= now + 1;
    if (move_left)  begin t_l[n_l] <= now; n_l <= n_l + 1; end
    if (move_right) n_r <= n_r + 1;
    if (rotate)     begin n_rot <= n_rot + 1; if (t_rot < 0) t_rot <= now; end
    if (up_level && t_up < 0) t_up <= now;
    if (confirm)    n_conf <= n_conf + 1;
    if (hard_drop)  n_hard <= n_hard + 1;
    if (host_select) n_sel <= n_sel + 1;
    if (use_bomb)   n_bomb <= n_bomb + 1;
    if (use_freeze) n_frz <= n_frz + 1;
  end

  task clocks(input integer n); begin repeat (n) @(posedge clk); #1; end endtask
  task settle; clocks(DEB + 6); endtask  // sync (2) + debounce + output register

  task clear_counts;
    begin n_l = 0; n_r = 0; n_rot = 0; n_bomb = 0; n_frz = 0; n_conf = 0; n_hard = 0; n_sel = 0; t_rot = -1; t_up = -1; end
  endtask

  // bouncing press: a few fast toggles, then stable high
  task bounce_press(input integer b);
    begin
      btn_raw[b] = 1; clocks(1); btn_raw[b] = 0; clocks(2);
      btn_raw[b] = 1; clocks(1); btn_raw[b] = 0; clocks(1);
      btn_raw[b] = 1;
    end
  endtask

  integer i;

  initial begin
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_button_control.vcd"); $dumpvars(0, tb_button_control); end
    #1;
    rst = 1; clocks(4); rst = 0; clocks(DEB + 10);
    `CHECK({move_left, move_right, rotate, soft_drop, use_bomb, use_freeze} == 6'd0, "idle after reset")
    `CHECK({pause_level, select_level, demo_level} == 3'd0, "switch levels 0 after reset")

    // 1) bouncing BTNU, held long: exactly one rotate (no repeat), also after a bouncy release
    clear_counts;
    bounce_press(`BTN_U); clocks(DELAY + 4 * RATE);
    btn_raw[`BTN_U] = 0; clocks(1); btn_raw[`BTN_U] = 1; clocks(1); btn_raw[`BTN_U] = 0; settle;
    `CHECK(n_rot == 1, "bouncing BTNU held: exactly one rotate")

    // 2) BTNL held: first move at once, then after DELAY, then every RATE
    clear_counts;
    btn_raw[`BTN_L] = 1; clocks(10 + DELAY + 3 * RATE);
    btn_raw[`BTN_L] = 0; settle;
    `CHECK(n_l == 5, "BTNL held: 1 + 1 (after delay) + 3 (rate) moves")
    if (n_l == 5) begin
      `CHECK(t_l[1] - t_l[0] == DELAY, "auto-repeat starts after REPEAT_DELAY_CLKS")
      `CHECK(t_l[2] - t_l[1] == RATE && t_l[4] - t_l[3] == RATE, "auto-repeat every REPEAT_RATE_CLKS")
    end
    `CHECK(n_r == 0, "no right move")

    // 3) board BTNL + host LEFT together: counted once
    clear_counts; link_ok = 1;
    host_keys[`KEY_LEFT] = 1; btn_raw[`BTN_L] = 1; clocks(DELAY / 2);
    host_keys[`KEY_LEFT] = 0; clocks(3); btn_raw[`BTN_L] = 0; settle;
    `CHECK(n_l == 1, "board + host pressed together: one move")

    // 4) L and R together: no move; release L while R still held -> one right move
    clear_counts;
    host_keys[`KEY_LEFT] = 1; host_keys[`KEY_RIGHT] = 1; clocks(DELAY + 2 * RATE);
    `CHECK(n_l == 0 && n_r == 0, "L+R together: no move")
    host_keys[`KEY_LEFT] = 0; clocks(5);
    `CHECK(n_r == 1 && n_l == 0, "release L while R held: one right move")
    host_keys = 7'd0; clocks(5);

    // 5) host ROTATE held: one pulse only
    clear_counts;
    host_keys[`KEY_ROTATE] = 1; clocks(DELAY + 4 * RATE); host_keys = 7'd0; clocks(3);
    `CHECK(n_rot == 1, "host ROTATE held: one rotate")

    // 6) BTNC without SW1 (board test 2026-12-09: SW1 was awkward in play):
    //    tap (< HOLD) swaps BOMB <-> FREEZE, hold (>= HOLD) uses the selected one once.
    clear_counts;
    `CHECK(select_level == 1'b0, "BTNC selection starts at BOMB")
    bounce_press(`BTN_C); clocks(HOLD / 3); btn_raw[`BTN_C] = 0; settle;
    `CHECK(select_level == 1'b1 && n_bomb == 0 && n_frz == 0, "BTNC tap: select FREEZE, no use")
    btn_raw[`BTN_C] = 1; clocks(HOLD / 3); btn_raw[`BTN_C] = 0; settle;
    `CHECK(select_level == 1'b0 && n_bomb == 0 && n_frz == 0, "BTNC tap again: back to BOMB")
    btn_raw[`BTN_C] = 1; clocks(HOLD + DEB + 8);
    `CHECK(n_bomb == 1 && n_frz == 0, "BTNC hold: use_bomb once while still held")
    clocks(3 * HOLD);
    `CHECK(n_bomb == 1, "BTNC held longer: no second use")
    btn_raw[`BTN_C] = 0; settle;
    `CHECK(select_level == 1'b0, "release after a hold does not swap")
    btn_raw[`BTN_C] = 1; clocks(HOLD / 3); btn_raw[`BTN_C] = 0; settle;
    btn_raw[`BTN_C] = 1; clocks(HOLD + DEB + 8); btn_raw[`BTN_C] = 0; settle;
    `CHECK(select_level == 1'b1 && n_bomb == 1 && n_frz == 1, "tap then hold: use_freeze once")

    // 6b) #113 menus: a BTNC tap is also `confirm` (menu select); a hold is not.
    clear_counts;
    btn_raw[`BTN_C] = 1; clocks(HOLD / 3); btn_raw[`BTN_C] = 0; settle;
    `CHECK(n_conf == 1, "BTNC tap: one confirm pulse")
    btn_raw[`BTN_C] = 1; clocks(HOLD + DEB + 8); btn_raw[`BTN_C] = 0; settle;
    `CHECK(n_conf == 1, "BTNC hold: no confirm")
    btn_raw[`BTN_C] = 1; clocks(HOLD / 3); btn_raw[`BTN_C] = 0; settle;   // back to the start selection

    // 6c) #113 UP: board BTNU and host UP give up_level. BTNU still rotates, and
    //     up_level is high before that rotate pulse so menu_control can drop it.
    clear_counts;
    `CHECK(!up_level, "up_level 0 at rest")
    bounce_press(`BTN_U); settle;
    `CHECK(up_level && n_rot == 1, "BTNU held: up_level and one rotate")
    `CHECK(t_up >= 0 && t_up < t_rot, "BTNU: up_level rises before the rotate pulse")
    btn_raw[`BTN_U] = 0; settle;
    `CHECK(!up_level, "BTNU released: up_level 0")
    clear_counts;
    host_keys[`KEY_UP] = 1; clocks(3);
    `CHECK(up_level && n_rot == 0, "host UP: up_level, no rotate")
    host_keys = 7'd0; clocks(3);
    `CHECK(!up_level, "host UP released")

    // 7) host BOMB / FREEZE keys, held: one pulse each
    clear_counts;
    host_keys[`KEY_BOMB] = 1; clocks(DELAY); host_keys = 7'd0; clocks(3);
    host_keys[`KEY_FREEZE] = 1; clocks(DELAY); host_keys = 7'd0; clocks(3);
    `CHECK(n_bomb == 1 && n_frz == 1, "host BOMB and FREEZE: one pulse each")

    // 7b) #113 round B: host HARD held = one hard_drop pulse; no other action
    clear_counts;
    host_keys[`KEY_HARD] = 1; clocks(DELAY + 4 * RATE); host_keys = 7'd0; clocks(3);
    `CHECK(n_hard == 1, "host HARD held: one hard_drop pulse")
    `CHECK(n_l + n_r + n_rot + n_bomb + n_frz + n_conf == 0 && !up_level, "host HARD: no other action")
    host_keys[`KEY_HARD] = 1; clocks(3); host_keys = 7'd0; clocks(3);
    `CHECK(n_hard == 2, "host HARD pressed again: a second pulse")
    `CHECK(n_sel == 0, "host HARD alone (pad B): no host_select")
    // Space = HARD + SELECT: one pulse each; SELECT alone is not a hard drop
    clear_counts;
    host_keys[`KEY_HARD] = 1; host_keys[`KEY_SELECT] = 1; clocks(DELAY); host_keys = 9'd0; clocks(3);
    `CHECK(n_hard == 1 && n_sel == 1, "host HARD + SELECT (Space): one hard_drop and one host_select")
    host_keys[`KEY_SELECT] = 1; clocks(5); host_keys = 9'd0; clocks(3);
    `CHECK(n_hard == 1 && n_sel == 2, "host SELECT alone: host_select only")
    clear_counts;
    btn_raw = 5'b01111; settle; clocks(DELAY); btn_raw = 5'd0; settle;   // all but BTNC
    `CHECK(n_hard == 0, "board buttons never hard drop")

    // 8) host keys ignored while link_ok = 0
    clear_counts; link_ok = 0;
    host_keys = 9'h1FF; clocks(DELAY + RATE);
    `CHECK(n_l + n_r + n_rot + n_bomb + n_frz + n_hard + n_sel == 0 && !soft_drop && !up_level, "link_ok = 0: host keys ignored")
    host_keys = 7'd0; link_ok = 1; clocks(3);

    // 9) host LEFT held (auto-repeat running), then keys released by host_input timeout: moves stop
    clear_counts;
    host_keys[`KEY_LEFT] = 1; clocks(DELAY + RATE + 4);
    `CHECK(n_l == 3, "host LEFT repeating")
    host_keys = 7'd0;  // what host_input does after TIMEOUT_CLKS
    clocks(DELAY + 4 * RATE);
    `CHECK(n_l == 3, "keys released: repeat stops")

    // 10) soft drop is a level: board BTND (debounced) and host SOFT_DROP
    btn_raw[`BTN_D] = 1; clocks(2);
    `CHECK(!soft_drop, "BTND not yet debounced")
    settle; `CHECK(soft_drop, "BTND held -> soft_drop")
    btn_raw[`BTN_D] = 0; settle; `CHECK(!soft_drop, "BTND released")
    host_keys[`KEY_SOFT_DROP] = 1; clocks(2); `CHECK(soft_drop, "host SOFT_DROP -> soft_drop")
    host_keys = 7'd0; clocks(2); `CHECK(!soft_drop, "host SOFT_DROP released")

    // 11) SW15 pause and SW2 demo are synchronized + debounced; a short glitch is ignored
    sw_pause = 1; clocks(1); sw_pause = 0; settle;
    `CHECK(!pause_level, "1-clock glitch on SW15 ignored")
    sw_pause = 1; clocks(2);
    `CHECK(!pause_level, "SW15 not yet debounced")
    settle; `CHECK(pause_level, "SW15 ON -> pause_level")
    sw_demo = 1; settle; `CHECK(demo_level, "SW2 ON -> demo_level")

    // 12) while paused the input layer still sends actions (game_fsm ignores them)
    clear_counts;
    host_keys[`KEY_ROTATE] = 1; clocks(3); host_keys = 7'd0; clocks(3);
    `CHECK(n_rot == 1, "actions are still sent while pause_level = 1")
    sw_pause = 0; sw_demo = 0; settle;
    `CHECK(!pause_level && !demo_level, "switches OFF")

    // 13) reset clears everything
    btn_raw = 5'b11111; settle;
    rst = 1; clocks(1); `CHECK(!soft_drop && !pause_level && !select_level, "reset clears levels and selection")
    rst = 0; btn_raw = 0; settle;

    `TB_FINISH("tb_button_control")
  end
endmodule
