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
  // collide mock: forced on, or (kick tests) on everywhere except one free
  // position/rotation, so each SRS kick can be made the first that fits.
  reg           collide_force = 0;
  reg           kick_mock = 0;
  reg  [4:0]    free_x = 0;
  reg  [4:0]    free_y = 0;
  reg  [1:0]    free_rot = 0;
  wire          collide;
  integer       kt, kr, kk, kdx, kdy;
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
  wire          bomb_active;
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
    .lfsr_step(lfsr_step),
    .bomb_active(bomb_active)
  );

  always #5 clk = ~clk;

  // 7-bag (#111): piece_bag deals one piece per lfsr_step, so outside the menu
  // step must pulse exactly once per piece taken from new_type: once per spawn
  // that leaves S_SPAWN, but not for the bomb respawn (same piece again).
  integer n_step = 0, n_take = 0;
  reg     bombed = 1'b0;
  reg [2:0] prev_state = `S_RESET;
  always @(negedge clk) begin                   // sample between edges (no race with the DUT)
    prev_state <= game_state;
    if (lfsr_step && game_state != `S_START_MENU) n_step = n_step + 1;
    if (game_state == `S_BOMB) bombed <= 1'b1;
    if (prev_state == `S_SPAWN && game_state != `S_SPAWN) begin
      if (!bombed) n_take = n_take + 1;
      bombed <= 1'b0;
    end
  end

  assign collide = collide_force ||
                   (kick_mock && !(test_x == free_x && test_y == free_y && test_rot == free_rot));

  // SRS clockwise kicks as printed on tetris.wiki (+y UP); kick k of the
  // rotation from rot r. The tb negates y itself (our y grows down).
  task wiki_kick;
    input        is_i;
    input [1:0]  r;
    input integer k;
    output integer dx;
    output integer dy_up;
    integer t;
    begin
      t = is_i*100 + r*10 + k;
      dx = 0; dy_up = 0;
      case (t)
        1:   begin dx=-1; dy_up= 0; end   2:   begin dx=-1; dy_up= 1; end
        3:   begin dx= 0; dy_up=-2; end   4:   begin dx=-1; dy_up=-2; end
        11:  begin dx= 1; dy_up= 0; end   12:  begin dx= 1; dy_up=-1; end
        13:  begin dx= 0; dy_up= 2; end   14:  begin dx= 1; dy_up= 2; end
        21:  begin dx= 1; dy_up= 0; end   22:  begin dx= 1; dy_up= 1; end
        23:  begin dx= 0; dy_up=-2; end   24:  begin dx= 1; dy_up=-2; end
        31:  begin dx=-1; dy_up= 0; end   32:  begin dx=-1; dy_up=-1; end
        33:  begin dx= 0; dy_up= 2; end   34:  begin dx=-1; dy_up= 2; end
        101: begin dx=-2; dy_up= 0; end   102: begin dx= 1; dy_up= 0; end
        103: begin dx=-2; dy_up=-1; end   104: begin dx= 1; dy_up= 2; end
        111: begin dx=-1; dy_up= 0; end   112: begin dx= 2; dy_up= 0; end
        113: begin dx=-1; dy_up= 2; end   114: begin dx= 2; dy_up=-1; end
        121: begin dx= 2; dy_up= 0; end   122: begin dx=-1; dy_up= 0; end
        123: begin dx= 2; dy_up= 1; end   124: begin dx=-1; dy_up=-2; end
        131: begin dx= 1; dy_up= 0; end   132: begin dx=-2; dy_up= 0; end
        133: begin dx= 1; dy_up=-2; end   134: begin dx=-2; dy_up= 1; end
        default: begin dx=0; dy_up=0; end
      endcase
    end
  endtask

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
    collide_force = 1;
    @(negedge clk); move_right = 1;
    cycle;
    move_right = 0;
    finish_check;
    `CHECK(piece_x == 4'd3, "colliding move is cancelled")
    collide_force = 0;

    @(negedge clk); rotate = 1;
    cycle;
    rotate = 0;
    finish_check;
    `CHECK(piece_rot == 2'd1, "valid rotation advances orientation")
    collide_force = 1;
    @(negedge clk); rotate = 1;
    cycle;
    rotate = 0;
    finish_check;
    repeat (4) finish_check;           // kicks 1-4 are tried, 2 clocks each
    `CHECK(piece_rot == 2'd1 && piece_x == 5'd3 && piece_y == 5'd0 && dut.kick_q == 3'd4,
           "rotation colliding at all 5 SRS kicks is cancelled")
    collide_force = 0;

    // SRS wall kicks (P5): for every piece class, start rotation and kick,
    // only the kicked position is free; the rotation must land exactly there.
    kick_mock = 1;
    for (kt = 0; kt < 2; kt = kt + 1)
      for (kr = 0; kr < 4; kr = kr + 1)
        for (kk = 0; kk < 5; kk = kk + 1) begin
          wiki_kick(kt[0], kr[1:0], kk, kdx, kdy);
          dut.piece_type_q = kt ? `P_I : ((kr[0]) ? `P_J : `P_T);
          dut.piece_rot_q  = kr[1:0];
          dut.piece_x_q    = 5'd4;
          dut.piece_y_q    = 5'd8;
          free_x   = 5'd4 + kdx;
          free_y   = 5'd8 - kdy;
          free_rot = kr[1:0] + 2'd1;
          cycle;
          @(negedge clk); rotate = 1;
          cycle;
          rotate = 0;
          repeat (6) finish_check;
          `CHECK(piece_rot == free_rot && piece_x == free_x && piece_y == free_y,
                 "SRS kick lands on the first free kick position")
          if (!(piece_rot == free_rot && piece_x == free_x && piece_y == free_y))
            $display("  kick I=%0d from rot %0d test %0d: got rot %0d (%0d,%0d)",
                     kt, kr, kk, piece_rot, piece_x, piece_y);
        end
    // A free position that is not one of the 5 kicks: rotation cancelled.
    dut.piece_type_q = `P_T; dut.piece_rot_q = 2'd0;
    dut.piece_x_q = 5'd4; dut.piece_y_q = 5'd8;
    free_x = 5'd6; free_y = 5'd8; free_rot = 2'd1;
    cycle;
    @(negedge clk); rotate = 1; cycle; rotate = 0;
    repeat (6) finish_check;
    `CHECK(piece_rot == 2'd0 && piece_x == 5'd4 && piece_y == 5'd8, "no free kick: rotation cancelled, piece stays")
    // Back to the T at the spawn point (rot 1) for the tests below.
    kick_mock = 0;
    dut.piece_type_q = `P_T; dut.piece_rot_q = 2'd1;
    dut.piece_x_q = 5'd3; dut.piece_y_q = 5'd0;
    cycle;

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
    collide_force = 1;
    finish_check;
    collide_force = 0;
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
    collide_force = 1;
    @(negedge clk); tick_fall = 1;
    cycle;
    tick_fall = 0;
    finish_check;
    collide_force = 0;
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
    collide_force = 1;
    cycle;
    cycle;
    cycle;
    cycle;
    `CHECK(game_state == `S_GAME_OVER && !playing, "blocked spawn enters game over")

    // Reset works from game over; bomb requests are ignored while paused.
    collide_force = 0;
    rst = 1;
    cycle;
    rst = 0;
    cycle;
    // ------------------------------------------------------------------
    // BOMB = a 1-cell piece the player steers (board test 2026-12-09).
    // T at (3,0) rot 0 covers box cell (1,1) -> the bomb starts at (4,1).
    // ------------------------------------------------------------------
    start_game;
    begin : bomb_tests
      integer removed_count, writes, bad;
      reg [2:0] next_before;
      pause = 1;
      bomb_req = 1;
      cycle;
      `CHECK(game_state == `S_FALL && !bomb_active, "bomb request is ignored while paused")
      @(negedge clk); pause = 0;
      cycle;
      `CHECK(bomb_active && game_state == `S_FALL, "bomb request turns the piece into a bomb")
      `CHECK(piece_x == 5'd4 && piece_y == 5'd1, "bomb starts on the centre cell of the piece")
      `CHECK(!bomb_done, "bomb_done waits for the explosion")
      next_before = next_type;
      // bomb_req stays high (power-up holds it until bomb_done): no re-entry.
      repeat (3) cycle;
      `CHECK(bomb_active && piece_x == 5'd4 && piece_y == 5'd1, "held bomb_req does not restart the bomb")
      bomb_req = 0;

      // Rotate does nothing; left/right and falling work.
      @(negedge clk); rotate = 1; cycle; rotate = 0; finish_check;
      `CHECK(piece_rot == 2'd0 && piece_x == 5'd4, "rotate is ignored while steering a bomb")
      @(negedge clk); move_right = 1; cycle; move_right = 0;
      `CHECK(test_x == 5'd5, "bomb move tests one cell to the right")
      finish_check;
      `CHECK(piece_x == 5'd5, "bomb moves right")
      @(negedge clk); tick_fall = 1; cycle; tick_fall = 0; finish_check;
      `CHECK(piece_y == 5'd2 && bomb_active, "bomb falls one row")

      // Land on a block: the 3x3 blast is centred on the cell it hit (5,3).
      board = 600'd0;
      board[(3*10+5)*3 +: 3] = `P_T;   // hit cell
      board[(4*10+4)*3 +: 3] = `P_J;   // inside the blast
      board[(4*10+6)*3 +: 3] = `P_L;   // inside the blast
      board[(5*10+5)*3 +: 3] = `P_I;   // below the blast: must stay
      @(negedge clk); tick_fall = 1; collide_force = 1; cycle; tick_fall = 0; finish_check; collide_force = 0;
      `CHECK(game_state == `S_BOMB && !bomb_active, "landing bomb explodes")
      `CHECK(!piece_locked, "a bomb never locks into the board")
      removed_count = 0; writes = 0; bad = 0;
      for (i = 0; i < 9; i = i + 1) begin
        @(negedge clk);
        if (board_we) begin
          writes = writes + 1;
          if (board_wdata != 3'd0 || board_wx < 4 || board_wx > 6 || board_wy < 2 || board_wy > 4)
            bad = bad + 1;
        end
        cycle;
        if (bomb_cell_removed) removed_count = removed_count + 1;
      end
      `CHECK(writes == 9 && bad == 0, "blast clears columns 4-6, rows 2-4 around the hit cell")
      `CHECK(removed_count == 3, "blast reports the three occupied cells it removed")
      `CHECK(game_state == `S_CLEAR && start_clear && bomb_done,
             "blast notifies the power-up once and reruns line clear")
      @(negedge clk); clear_done = 1; cycle; clear_done = 0;
      `CHECK(game_state == `S_SPAWN, "after the blast the held piece respawns")
      repeat (4) cycle;
      `CHECK(game_state == `S_FALL && piece_type == `P_T && piece_x == 5'd3 && piece_y == 5'd0 &&
             piece_rot == 2'd0 && !bomb_active, "the original piece comes back at the spawn point")
      `CHECK(next_type == next_before, "NEXT is unchanged by a bomb")

      // Floor + left wall: bomb at (0,19) -> blast clipped to columns 0-1, rows 18-19.
      @(negedge clk); bomb_req = 1; cycle; bomb_req = 0;
      @(negedge clk); dut.piece_x_q = 5'd0; dut.piece_y_q = 5'd19;
      @(negedge clk); tick_fall = 1; collide_force = 1; cycle; tick_fall = 0; finish_check; collide_force = 0;
      `CHECK(game_state == `S_BOMB, "bomb on the floor explodes")
      writes = 0; bad = 0;
      for (i = 0; i < 9; i = i + 1) begin
        @(negedge clk);
        if (board_we) begin
          writes = writes + 1;
          if (board_wx > 1 || board_wy < 18) bad = bad + 1;
        end
        cycle;
      end
      `CHECK(writes == 4 && bad == 0, "corner blast skips cells outside the board")
      // Spawn point blocked after the blast -> game over.
      @(negedge clk); clear_done = 1; cycle; clear_done = 0; collide_force = 1;
      repeat (4) cycle;
      collide_force = 0;
      `CHECK(game_state == `S_GAME_OVER, "blocked respawn after a bomb ends the game")

      // Vertical I (rot 1) does not cover box cell (1,1): use (2,1) instead.
      rst = 1; cycle; rst = 0; cycle;
      new_type = `P_I;
      start_game;
      @(negedge clk); rotate = 1; cycle; rotate = 0; finish_check;
      `CHECK(piece_type == `P_I && piece_rot == 2'd1, "I piece turned upright")
      @(negedge clk); bomb_req = 1; cycle; bomb_req = 0;
      `CHECK(bomb_active && piece_x == 5'd5 && piece_y == 5'd1, "upright I drops its bomb from cell (2,1)")
    end

    `CHECK(n_take >= 3 && n_step == n_take, "lfsr_step pulses once per piece taken (none for a bomb respawn)")
    $display("tb_game_fsm: %0d pieces taken, %0d steps", n_take, n_step);
    `TB_FINISH("tb_game_fsm")
  end
endmodule
