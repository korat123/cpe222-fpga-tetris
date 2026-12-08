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
  wire        game_rst, fsm_rotate, menu_sel, quit, new_record, menu_move, menu_select;
  wire [23:0] high_bcd;
  integer     errors = 0;
  integer     n_rot = 0, n_rst = 0, n_move = 0, n_sel = 0;

  menu_control #(.SETTLE_CLKS(8)) dut (
    .clk(clk), .rst(rst), .sw_reset(sw_reset), .game_state(game_state), .score_bcd(score_bcd),
    .down(down), .select(select), .any_key(any_key),
    .game_rst(game_rst), .fsm_rotate(fsm_rotate), .menu_sel(menu_sel), .quit(quit),
    .high_bcd(high_bcd), .new_record(new_record), .menu_move(menu_move), .menu_select(menu_select)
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
    integer r0, s0, m0, q0;
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_menu_control.vcd"); $dumpvars(0, tb_menu_control); end
    repeat (3) @(negedge clk); rst = 0;
    repeat (2) @(negedge clk);
    `CHECK(!menu_sel && !quit && high_bcd == 24'h0 && !new_record && !game_rst, "reset: START GAME selected, no high score")

    // ---- main menu: down moves (wraps), select picks ----
    m0 = n_move;
    press_down;
    `CHECK(menu_sel == 1'b1 && n_move == m0 + 1, "down moves to QUIT and sends one move sound")
    press_down;
    `CHECK(menu_sel == 1'b0 && n_move == m0 + 2, "down again wraps back to START GAME")
    @(negedge clk); down = 1; repeat (40) @(negedge clk); down = 0; repeat (3) @(negedge clk);
    `CHECK(menu_sel == 1'b1 && n_move == m0 + 3, "holding down moves only once")
    press_down;

    // rotate in the menu is not passed to game_fsm unless START GAME is chosen
    r0 = n_rot; s0 = n_sel;
    press_down;                                     // QUIT
    press_select;
    `CHECK(quit && n_rot == r0 && n_sel == s0 + 1, "QUIT: screen off, no game start, select sound")
    // any key wakes up, but does not start a game
    press_select;
    `CHECK(!quit && !menu_sel && n_rot == r0, "any key leaves QUIT back to START GAME without starting")
    press_down;
    `CHECK(quit == 1'b0 && menu_sel == 1'b1, "menu works again after QUIT")
    press_down;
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
    `CHECK(menu_sel == 1'b0, "game over starts on RESTART")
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
    `CHECK(menu_sel == 1'b1 && n_move == m0 + 1, "down moves to MAIN MENU with a move sound")
    press_select;
    repeat (10) @(negedge clk);
    `CHECK(n_rst == q0 + 1 && n_rot == r0 && game_state == `S_START_MENU, "MAIN MENU resets to the menu without starting")
    `CHECK(menu_sel == 1'b0, "menu opens on START GAME")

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

    // ---- CPU_RESET clears the high score ----
    @(negedge clk); rst = 1; @(negedge clk); rst = 0;
    @(negedge clk);
    `CHECK(high_bcd == 24'h0, "CPU_RESET clears the high score")

    `TB_FINISH("tb_menu_control")
  end
endmodule
