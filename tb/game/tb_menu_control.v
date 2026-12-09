// tb_menu_control.v — self-checking testbench for menu_control
// Contract: print exactly one `TB_PASS tb_menu_control` at the end, or `TB_FAIL tb_menu_control: <reason>`.
`timescale 1ns/1ps
`include "tetris_defs.vh"
`include "tb_utils.vh"

module tb_menu_control;
  reg         clk = 0;
  reg         rst = 1;
  reg         sw_reset = 0;
  reg  [2:0]  game_state = `S_START_MENU;
  reg  [23:0] score_bcd = 24'h0;
  reg         down = 0;
  reg         select = 0;
  reg         any_key = 0;
  reg         up = 0;            // #113: level, board BTNU or host UP
  wire        game_rst, fsm_rotate, quit, new_record, menu_move, menu_select;
  wire [1:0]  menu_sel;
  wire [23:0] high_bcd;
  // SETTINGS (#111)
  wire        settings, set_bag, set_ghost, set_demo, set_cb;
  wire [3:0]  set_row;
  wire [2:0]  set_sfx, set_music;   // #113: SOUND split into SFX + MUSIC
  wire [3:0]  set_level;
  wire [1:0]  set_chaos;
  integer     errors = 0;
  integer     n_rot = 0, n_rst = 0, n_move = 0, n_sel = 0;

  menu_control #(.SETTLE_CLKS(8)) dut (
    .clk(clk), .rst(rst), .sw_reset(sw_reset), .game_state(game_state), .score_bcd(score_bcd),
    .down(down), .up(up), .select(select), .any_key(any_key),
    .game_rst(game_rst), .fsm_rotate(fsm_rotate), .menu_sel(menu_sel), .quit(quit),
    .high_bcd(high_bcd), .new_record(new_record), .menu_move(menu_move), .menu_select(menu_select),
    .settings(settings), .set_row(set_row), .set_level(set_level), .set_bag(set_bag),
    .set_chaos(set_chaos), .set_ghost(set_ghost), .set_demo(set_demo), .set_sfx(set_sfx), .set_music(set_music),
    .set_cb(set_cb)
  );

  always #5 clk = ~clk;
  always @(posedge clk) begin
    if (fsm_rotate)  n_rot  <= n_rot + 1;
    if (game_rst)    n_rst  <= n_rst + 1;
    if (menu_move)   n_move <= n_move + 1;
    if (menu_select) n_sel  <= n_sel + 1;
  end

  // A press of the rotate key: select and any_key pulse together for one clock.
  task press_select; begin @(negedge clk); select = 1; any_key = 1; @(negedge clk); select = 0; any_key = 0; repeat (3) @(negedge clk); end endtask
  // Down is a level (soft drop): hold it a few clocks, then let go.
  task press_down;   begin @(negedge clk); down = 1; any_key = 1; @(negedge clk); any_key = 0; repeat (4) @(negedge clk); down = 0; repeat (3) @(negedge clk); end endtask
  // #113 UP (D-pad up): a level held a few clocks.
  task press_up;     begin @(negedge clk); up = 1; any_key = 1; @(negedge clk); any_key = 0; repeat (4) @(negedge clk); up = 0; repeat (3) @(negedge clk); end endtask
  // Keyboard up arrow / board BTNU: up rises first, the rotate (select) pulse comes while it is held.
  task press_up_rotate; begin @(negedge clk); up = 1; any_key = 1; @(negedge clk); any_key = 0; select = 1; @(negedge clk); select = 0; repeat (3) @(negedge clk); up = 0; repeat (3) @(negedge clk); end endtask
  task press_other;  begin @(negedge clk); any_key = 1; @(negedge clk); any_key = 0; repeat (3) @(negedge clk); end endtask
  // Model of game_fsm leaving reset: a game reset puts it back in the menu.
  always @(posedge clk) if (game_rst) game_state <= `S_START_MENU;

  task reach_game_over;
    input [23:0] score;
    begin
      @(negedge clk); game_state = `S_FALL; score_bcd = score;
      repeat (5) @(negedge clk);
      game_state = `S_GAME_OVER;
      repeat (20) @(negedge clk);
    end
  endtask

  initial begin : body
    integer r0, s0, m0, q0, k;
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_menu_control.vcd"); $dumpvars(0, tb_menu_control); end
    repeat (3) @(negedge clk); rst = 0;
    repeat (2) @(negedge clk);
    `CHECK(menu_sel == 2'd0 && !quit && high_bcd == 24'h0 && !new_record && !game_rst, "reset: START GAME selected, no high score")
    `CHECK(!settings && set_level == 4'd1 && set_bag && set_chaos == 2'd1 && set_ghost && !set_demo &&
           set_sfx == 3'd3 && set_music == 3'd3 && !set_cb,
           "reset: default settings (level 1, 7-BAG, CHAOS NORMAL, ghost on, SFX 3, MUSIC 3)")

    // ---- main menu: START GAME / SETTINGS / QUIT; down moves (wraps), select picks ----
    m0 = n_move;
    press_down;
    `CHECK(menu_sel == 2'd1 && n_move == m0 + 1, "down moves to SETTINGS and sends one move sound")
    press_down;
    `CHECK(menu_sel == 2'd2 && n_move == m0 + 2, "down again moves to QUIT")
    press_down;
    `CHECK(menu_sel == 2'd0 && n_move == m0 + 3, "down again wraps back to START GAME")
    @(negedge clk); down = 1; repeat (40) @(negedge clk); down = 0; repeat (3) @(negedge clk);
    `CHECK(menu_sel == 2'd1 && n_move == m0 + 4, "holding down moves only once")

    // rotate in the menu is not passed to game_fsm unless START GAME is chosen
    r0 = n_rot; s0 = n_sel;
    press_down;                                     // QUIT
    press_select;
    `CHECK(quit && n_rot == r0 && n_sel == s0 + 1, "QUIT: screen off, no game start, select sound")
    // any key wakes up, but does not start a game
    press_select;
    `CHECK(!quit && menu_sel == 2'd0 && n_rot == r0, "any key leaves QUIT back to START GAME without starting")
    press_down;
    `CHECK(quit == 1'b0 && menu_sel == 2'd1, "menu works again after QUIT")
    // #113 D-pad up alone (no any_key pulse) also wakes up, without moving
    press_down; press_select;
    `CHECK(quit, "QUIT again")
    @(negedge clk); up = 1; repeat (3) @(negedge clk); up = 0; repeat (3) @(negedge clk);
    `CHECK(!quit && menu_sel == 2'd0 && n_rot == r0, "UP alone wakes up from QUIT on START GAME")
    press_down;

    // ---- SETTINGS: down = next row (wraps), rotate = change the value, BACK returns ----
    s0 = n_sel;
    press_select;
    `CHECK(settings && set_row == 4'd0 && n_rot == r0 && n_sel == s0 + 1, "SETTINGS opens on START LEVEL, no game start")
    for (k = 0; k < 9; k = k + 1) press_select;
    `CHECK(set_level == 4'd10, "START LEVEL goes up to 10")
    press_select;
    `CHECK(set_level == 4'd1, "START LEVEL wraps 10 -> 1")
    press_select;
    `CHECK(set_level == 4'd2 && settings, "START LEVEL 2; still in SETTINGS")
    m0 = n_move;
    press_down;
    `CHECK(set_row == 4'd1 && n_move == m0 + 1, "down moves to RANDOM with a move sound")
    press_select;
    `CHECK(!set_bag, "RANDOM: 7-BAG -> LFSR")
    press_down; press_select;
    `CHECK(set_chaos == 2'd2, "CHAOS: NORMAL -> HARD")
    press_select;
    `CHECK(set_chaos == 2'd0, "CHAOS: HARD -> OFF")
    press_select; press_select;
    `CHECK(set_chaos == 2'd2, "CHAOS: OFF -> NORMAL -> HARD")
    press_down; press_select;
    `CHECK(!set_ghost, "GHOST: ON -> OFF")
    press_down; press_select;
    `CHECK(set_demo, "DEMO TIMER: OFF -> ON")
    press_down;
    for (k = 0; k < 3; k = k + 1) press_select;
    `CHECK(set_sfx == 3'd0 && set_music == 3'd3, "SFX: 3 -> 4 -> 5 -> 0, MUSIC unchanged")
    press_select;
    `CHECK(set_sfx == 3'd1, "SFX: 0 -> 1")
    press_down;
    `CHECK(set_row == 4'd6, "row 6 is MUSIC")
    for (k = 0; k < 4; k = k + 1) press_select;
    `CHECK(set_music == 3'd1 && set_sfx == 3'd1, "MUSIC: 3 -> 4 -> 5 -> 0 -> 1, SFX unchanged")
    press_down; press_select;
    `CHECK(set_cb, "COLOURS (row 7): NORMAL -> CB")
    press_down;
    `CHECK(set_row == 4'd8, "row 8 is BACK")
    press_down;
    `CHECK(set_row == 4'd0 && settings, "down at BACK wraps to START LEVEL")
    for (k = 0; k < 8; k = k + 1) press_down;
    press_select;
    `CHECK(!settings && menu_sel == 2'd1 && n_rot == r0, "BACK closes SETTINGS with the arrow on SETTINGS")
    `CHECK(set_level == 4'd2 && !set_bag && set_chaos == 2'd2 && !set_ghost && set_demo &&
           set_sfx == 3'd1 && set_music == 3'd1 && set_cb, "settings keep their values after BACK")

    press_down; press_down;                         // -> QUIT -> START GAME
    `CHECK(menu_sel == 2'd0, "back on START GAME")
    s0 = n_sel;
    press_select;
    `CHECK(n_rot == r0 + 1 && n_sel == s0 + 1, "START GAME sends one rotate pulse to game_fsm and a select sound")

    // ---- playing: rotate passes straight through, down does nothing to the menu ----
    @(negedge clk); game_state = `S_FALL;
    r0 = n_rot; m0 = n_move;
    press_select; press_select;
    press_down;
    `CHECK(n_rot == r0 + 2 && n_move == m0, "while playing rotate passes through, no menu sounds")

    // ---- game over: first game sets the high score (new record) ----
    reach_game_over(24'h002400);
    `CHECK(high_bcd == 24'h002400 && new_record, "first game over: high = score, NEW RECORD")
    `CHECK(menu_sel == 2'd0, "game over starts on RESTART")
    r0 = n_rot; q0 = n_rst;
    press_select;                                   // RESTART
    `CHECK(n_rst == q0 + 1, "RESTART resets the game once")
    repeat (5) @(negedge clk);
    `CHECK(n_rot == r0 + 1, "RESTART then starts the new game by itself")
    `CHECK(!new_record && high_bcd == 24'h002400, "restart keeps the high score, clears NEW RECORD")

    // ---- lower score: no record; MAIN MENU ----
    reach_game_over(24'h001200);
    `CHECK(high_bcd == 24'h002400 && !new_record, "lower score keeps the high score, no NEW RECORD")
    r0 = n_rot; q0 = n_rst; m0 = n_move;
    press_down;
    `CHECK(menu_sel == 2'd1 && n_move == m0 + 1, "down moves to MAIN MENU with a move sound")
    press_down;
    `CHECK(menu_sel == 2'd0, "game over has two options: down wraps to RESTART")
    press_down;
    press_select;
    repeat (10) @(negedge clk);
    `CHECK(n_rst == q0 + 1 && n_rot == r0 && game_state == `S_START_MENU, "MAIN MENU resets to the menu without starting")
    `CHECK(menu_sel == 2'd0 && !settings, "menu opens on START GAME")
    `CHECK(set_level == 4'd2 && !set_bag && set_cb, "a game reset keeps the settings")

    // ---- equal score is not a record; BCD compare is numeric ----
    press_select; @(negedge clk); game_state = `S_FALL;
    reach_game_over(24'h002400);
    `CHECK(!new_record, "same score is not a new record")
    press_down; press_select; repeat (10) @(negedge clk);
    press_select; @(negedge clk); game_state = `S_FALL;
    reach_game_over(24'h010000);
    `CHECK(high_bcd == 24'h010000 && new_record, "10000 beats 2400 (BCD compare)")

    // ---- score read only after the BCD settles ----
    press_down; press_select; repeat (10) @(negedge clk);
    press_select;
    @(negedge clk); game_state = `S_FALL; score_bcd = 24'h009000;
    repeat (3) @(negedge clk);
    game_state = `S_GAME_OVER;
    repeat (3) @(negedge clk);
    score_bcd = 24'h020000;                         // final score arrives a little later
    repeat (20) @(negedge clk);
    `CHECK(high_bcd == 24'h020000, "high score takes the settled score, not the one at the first clock")

    // ---- SW0: back to the menu, keeps the high score ----
    @(negedge clk); game_state = `S_FALL;
    @(negedge clk); sw_reset = 1;
    repeat (5) @(negedge clk);
    `CHECK(game_rst, "SW0 holds the game in reset")
    @(negedge clk); sw_reset = 0;
    repeat (5) @(negedge clk);
    `CHECK(!game_rst && game_state == `S_START_MENU && high_bcd == 24'h020000 && !new_record && !quit,
           "SW0 returns to the menu and keeps the high score")

    // ---- #113 UP moves up (wraps) on every screen; a select while UP is held is dropped ----
    `CHECK(menu_sel == 2'd0 && !settings, "UP tests start on START GAME")
    m0 = n_move; r0 = n_rot; s0 = n_sel;
    press_up;
    `CHECK(menu_sel == 2'd2 && n_move == m0 + 1, "UP on START GAME wraps to QUIT with a move sound")
    press_up;
    `CHECK(menu_sel == 2'd1, "UP: QUIT -> SETTINGS")
    press_up_rotate;
    `CHECK(menu_sel == 2'd0 && !settings && !quit && n_rot == r0 && n_sel == s0,
           "up arrow (UP + rotate): moves up only, no select")
    press_down;
    press_select;
    `CHECK(settings && set_row == 4'd0, "SETTINGS opened")
    press_up;
    `CHECK(set_row == 4'd8, "SETTINGS: UP on the first row wraps to BACK")
    press_up_rotate;
    `CHECK(set_row == 4'd7 && settings && set_cb == 1'b1, "SETTINGS: up arrow moves up, value unchanged")
    press_down; press_select;
    `CHECK(!settings && menu_sel == 2'd1, "BACK to the menu")
    press_up;
    press_select; @(negedge clk); game_state = `S_FALL;
    r0 = n_rot;
    @(negedge clk); up = 1; @(negedge clk); select = 1; @(negedge clk); select = 0; up = 0;
    repeat (3) @(negedge clk);
    `CHECK(n_rot == r0 + 1, "in play the rotate key still rotates while UP is held")
    reach_game_over(24'h000100);
    `CHECK(menu_sel == 2'd0, "game over on RESTART")
    press_up;
    `CHECK(menu_sel == 2'd1, "game over: UP toggles to MAIN MENU")
    press_up;
    `CHECK(menu_sel == 2'd0, "game over: UP toggles back to RESTART")

    // ---- CPU_RESET clears the high score ----
    @(negedge clk); rst = 1; @(negedge clk); rst = 0;
    @(negedge clk);
    `CHECK(high_bcd == 24'h0, "CPU_RESET clears the high score")
    `CHECK(set_level == 4'd1 && set_bag && set_chaos == 2'd1 && set_ghost && !set_demo &&
           set_sfx == 3'd3 && set_music == 3'd3 && !set_cb, "CPU_RESET restores the default settings")

    `TB_FINISH("tb_menu_control")
  end
endmodule
