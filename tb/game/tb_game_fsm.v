// tb_game_fsm.v — self-checking testbench for game_fsm
// Contract: print exactly one `TB_PASS tb_game_fsm` at the end, or `TB_FAIL tb_game_fsm: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"
`include "tetris_defs.vh"

module tb_game_fsm;
  reg           clk = 0;
  reg           rst = 0;
  reg           move_left = 0;
  reg           move_right = 0;
  reg           rotate = 0;
  reg           pause = 0;
  reg           chaos_reverse = 0;
  reg           tick_fall = 0;
  reg           collide = 0;
  reg  [2:0]    new_type = `P_T;
  reg           bomb_req = 0;
  reg           clear_shift_req = 0;
  reg  [4:0]    clear_shift_row = 0;
  reg           clear_done = 0;
  reg  [599:0]  board = 0;
  wire [2:0]    game_state;
  wire          playing;
  wire [2:0]    piece_type;
  wire [2:0]    next_type;
  wire [1:0]    piece_rot;
  wire [4:0]    piece_x;
  wire [4:0]    piece_y;
  wire [4:0]    test_x;
  wire [4:0]    test_y;
  wire [1:0]    test_rot;
  wire          board_we;
  wire [3:0]    board_wx;
  wire [4:0]    board_wy;
  wire [2:0]    board_wdata;
  wire          board_shift_en;
  wire [4:0]    board_shift_row;
  wire          start_clear;
  wire          piece_locked;
  wire          bomb_done;
  wire          bomb_cell_removed;
  wire          lfsr_step;
  integer errors = 0;
  integer i;

  game_fsm dut (
    .clk(clk),
    .rst(rst),
    .move_left(move_left),
    .move_right(move_right),
    .rotate(rotate),
    .pause(pause),
    .chaos_reverse(chaos_reverse),
    .tick_fall(tick_fall),
    .collide(collide),
    .new_type(new_type),
    .bomb_req(bomb_req),
    .clear_shift_req(clear_shift_req),
    .clear_shift_row(clear_shift_row),
    .clear_done(clear_done),
    .board(board),
    .game_state(game_state),
    .playing(playing),
    .piece_type(piece_type),
    .next_type(next_type),
    .piece_rot(piece_rot),
    .piece_x(piece_x),
    .piece_y(piece_y),
    .test_x(test_x),
    .test_y(test_y),
    .test_rot(test_rot),
    .board_we(board_we),
    .board_wx(board_wx),
    .board_wy(board_wy),
    .board_wdata(board_wdata),
    .board_shift_en(board_shift_en),
    .board_shift_row(board_shift_row),
    .start_clear(start_clear),
    .piece_locked(piece_locked),
    .bomb_done(bomb_done),
    .bomb_cell_removed(bomb_cell_removed),
    .lfsr_step(lfsr_step)
  );

  always #5 clk = ~clk;

  task cycle;
    begin
      @(posedge clk);
      #1;
    end
  endtask

  // A move/rotate/fall request is checked over three clocks: capture the
  // test position, let collision settle into a register, then apply.
  task finish_check;
    begin
      cycle;
      cycle;
    end
  endtask

  task start_game;
    begin
      @(negedge clk);
      rotate = 1;
      cycle;
      rotate = 0;
      cycle;
      cycle;
      cycle;
      cycle;
    end
  endtask

  initial begin
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_game_fsm.vcd"); $dumpvars(0, tb_game_fsm); end
    rst = 1;
    repeat (3) cycle;
    rst = 0;
    cycle;
    `CHECK(game_state == `S_START_MENU && !playing, "reset enters start menu")

    start_game;
    `CHECK(game_state == `S_FALL && playing, "rotate starts first piece")
    `CHECK(piece_type == `P_T && next_type >= `P_I && next_type <= `P_L, "spawn selects active and next types")

    // Pause holds position and ignores all action pulses.
    pause = 1;
    @(negedge clk); move_left = 1; tick_fall = 1;
    cycle;
    move_left = 0; tick_fall = 0;
    `CHECK(piece_x == 4'd3 && piece_y == 5'd0, "pause ignores movement and fall")
    pause = 0;

    // Ordinary movement, reversed controls, and collision cancellation.
    @(negedge clk); move_right = 1;
    cycle;
    move_right = 0;
    finish_check;
    `CHECK(piece_x == 4'd4, "move right advances one column")
    chaos_reverse = 1;
    @(negedge clk); move_right = 1;
    cycle;
    move_right = 0;
    finish_check;
    chaos_reverse = 0;
    `CHECK(piece_x == 4'd3, "chaos reverses horizontal controls")
    collide = 1;
    @(negedge clk); move_right = 1;
    cycle;
    move_right = 0;
    finish_check;
    `CHECK(piece_x == 4'd3, "colliding move is cancelled")
    collide = 0;

    @(negedge clk); rotate = 1;
    cycle;
    rotate = 0;
    finish_check;
    `CHECK(piece_rot == 2'd1, "valid rotation advances orientation")
    collide = 1;
    @(negedge clk); rotate = 1;
    cycle;
    rotate = 0;
    finish_check;
    `CHECK(piece_rot == 2'd1, "colliding rotation is cancelled")
    collide = 0;

    @(negedge clk); tick_fall = 1;
    cycle;
    tick_fall = 0;
    finish_check;
    `CHECK(piece_y == 5'd1 && game_state == `S_FALL, "fall tick advances one row")

    // Registered check (#34): the test position is held in registers and
    // collide is taken one clock later, not in the request cycle.
    @(negedge clk); move_left = 1;
    cycle;
    move_left = 0;
    `CHECK(test_x == 5'd2 && piece_x == 4'd3, "move request is captured into test_x")
    collide = 1;
    finish_check;
    collide = 0;
    `CHECK(piece_x == 4'd3, "move uses collide from the registered test position")

    // Board test 2026-12-08: the box x is signed. A legal left move from
    // column 0 must give -1 (5'h1f), not wrap to 15.
    dut.piece_x_q = 5'd0;
    cycle;
    @(negedge clk); move_left = 1;
    cycle;
    move_left = 0;
    finish_check;
    `CHECK(piece_x == 5'h1f, "left move from box x=0 gives signed -1")
    dut.piece_x_q = 5'd3;
    cycle;

    // A blocked fall enters LOCK, which writes exactly four active cells.
    collide = 1;
    @(negedge clk); tick_fall = 1;
    cycle;
    tick_fall = 0;
    finish_check;
    collide = 0;
    `CHECK(game_state == `S_LOCK, "blocked fall enters lock")
    for (i = 0; i < 4; i = i + 1) begin
      @(negedge clk);
      `CHECK(board_we && board_wdata == piece_type, "lock writes an occupied piece cell")
      `CHECK(board_wx < 10 && board_wy < 20, "lock write stays inside board")
      cycle;
    end
    `CHECK(game_state == `S_CLEAR && start_clear && piece_locked, "lock requests line clear and signals lock")

    // The FSM forwards row shifts, then spawns the queued type after clear_done.
    clear_shift_req = 1;
    clear_shift_row = 5'd7;
    #1;
    `CHECK(board_shift_en && board_shift_row == 5'd7, "line-clear shift is forwarded")
    @(negedge clk); clear_shift_req = 0; clear_done = 1;
    cycle;
    clear_done = 0;
    `CHECK(game_state == `S_SPAWN, "clear completion returns to spawn")
    collide = 1;
    cycle;
    cycle;
    cycle;
    cycle;
    `CHECK(game_state == `S_GAME_OVER && !playing, "blocked spawn enters game over")

    // Reset works from game over; bomb requests are ignored while paused.
    collide = 0;
    rst = 1;
    cycle;
    rst = 0;
    cycle;
    start_game;
    pause = 1;
    bomb_req = 1;
    cycle;
    `CHECK(game_state == `S_FALL, "bomb request is ignored while paused")
    pause = 0;
    board[(1*10+4)*3 +: 3] = `P_T;
    board[(2*10+5)*3 +: 3] = `P_J;
    @(negedge clk);
    cycle;
    bomb_req = 0;
    `CHECK(game_state == `S_BOMB, "bomb request enters bomb state")

    i = 0;
    begin : count_bomb_removals
      integer removed_count;
      removed_count = 0;
      for (i = 0; i < 9; i = i + 1) begin
        @(negedge clk);
        `CHECK(board_we && board_wdata == 3'd0, "bomb writes empty cells")
        `CHECK(board_wx >= 4 && board_wx <= 6 && board_wy >= 1 && board_wy <= 3,
               "bomb footprint is centered on active piece box")
        cycle;
        if (bomb_cell_removed) removed_count = removed_count + 1;
      end
      `CHECK(removed_count == 2, "bomb reports only occupied in-board cells as removed")
    end
    `CHECK(game_state == `S_CLEAR && start_clear && bomb_done,
           "bomb finishes, notifies power-up, and reruns line clear")
    `CHECK(!piece_locked, "bomb does not signal a piece lock")
    clear_done = 1;
    cycle;
    clear_done = 0;
    `CHECK(game_state == `S_FALL, "bomb clear returns to the active piece")

    `TB_FINISH("tb_game_fsm")
  end
endmodule
