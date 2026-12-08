// tb_tetris_top.v — self-checking testbench for tetris_top
// Contract: print exactly one `TB_PASS tb_tetris_top` at the end, or `TB_FAIL tb_tetris_top: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"

module tb_tetris_top;
  reg           CLK100MHZ = 0;
  reg           CPU_RESETN = 1;
  reg           BTNC = 0;
  reg           BTNU = 0;
  reg           BTNL = 0;
  reg           BTNR = 0;
  reg           BTND = 0;
  reg  [15:0]   SW = 0;
  reg           UART_TXD_IN = 1;  // UART idle
  wire [15:0]   LED;
  wire          CA;
  wire          CB;
  wire          CC;
  wire          CD;
  wire          CE;
  wire          CF;
  wire          CG;
  wire          DP;
  wire [7:0]    AN;
  wire [3:0]    VGA_R;
  wire [3:0]    VGA_G;
  wire [3:0]    VGA_B;
  wire          VGA_HS;
  wire          VGA_VS;
  integer errors = 0;
  integer locked_writes;
  integer occupied_cells;
  integer x;
  integer y;
  integer wait_cycles;
  reg [2:0] expected_next_piece;
  reg [7:0] first_types_seen;
  integer trial;

  task cycle;
    begin
      @(posedge CLK100MHZ);
      #1;
    end
  endtask

  tetris_top dut (
    .CLK100MHZ(CLK100MHZ),
    .CPU_RESETN(CPU_RESETN),
    .BTNC(BTNC),
    .BTNU(BTNU),
    .BTNL(BTNL),
    .BTNR(BTNR),
    .BTND(BTND),
    .SW(SW),
    .UART_TXD_IN(UART_TXD_IN),
    .LED(LED),
    .CA(CA),
    .CB(CB),
    .CC(CC),
    .CD(CD),
    .CE(CE),
    .CF(CF),
    .CG(CG),
    .DP(DP),
    .AN(AN),
    .VGA_R(VGA_R),
    .VGA_G(VGA_G),
    .VGA_B(VGA_B),
    .VGA_HS(VGA_HS),
    .VGA_VS(VGA_VS)
  );

  always #5 CLK100MHZ = ~CLK100MHZ;  // 100 MHz

  initial begin
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_tetris_top.vcd"); $dumpvars(0, tb_tetris_top); end
    CPU_RESETN = 0;
    repeat (3) cycle;
    CPU_RESETN = 1;
    cycle;
    `CHECK(dut.game_state == 3'd7, "reset leaves game in start menu")
    // Board test 2026-12-09 (#25): the menu showed an I piece at the top.
    // No active or next piece exists until start is pressed.
    `CHECK(dut.piece_type == 3'd0 && dut.next_type == 3'd0,
           "start menu shows an empty board (no active or next piece)")

    // Drive the conditioned action at the top boundary, then exercise the real FSM path.
    force dut.rotate = 1'b1;
    cycle;
    release dut.rotate;
    repeat (4) cycle;  // spawn: place piece, step LFSR, settle collide, check
    `CHECK(dut.game_state == 3'd2 && dut.piece_y == 0,
           "start action spawns a piece at the top in FALL")
    `CHECK(dut.piece_type >= 1 && dut.piece_type <= 7,
           "spawned piece type is a legal tetromino")

    // Advance the game-second input to the first CHAOS event. The production
    // timer is long, so force one tick per test clock and a deterministic roll.
    force dut.tick_second = 1'b1;
    force dut.rand_bits = 2'b00;
    repeat (30) cycle;
    release dut.tick_second;
    release dut.rand_bits;
    `CHECK(dut.chaos_reverse && !dut.chaos_fast && dut.chaos_remaining == 3'd5,
           "CHAOS starts reversed movement for five game seconds")
    force dut.tick_second = 1'b1;
    repeat (5) cycle;
    release dut.tick_second;
    `CHECK(!dut.chaos_reverse && !dut.chaos_fast && dut.chaos_remaining == 3'd0,
           "CHAOS effect expires after five game-second ticks")

    // The production timer has a long board-scale period; force one pulse to
    // verify it reaches the integrated FSM, while tb_timers checks its period.
    force dut.tick_fall = 1'b1;
    cycle;
    release dut.tick_fall;
    repeat (2) cycle;  // registered collision check (#34)
    `CHECK(dut.piece_y == 1, "tick_fall advances the active piece one row")
    repeat (2) cycle;
    `CHECK(dut.piece_y == 1, "piece holds position between fall ticks")

    // I rot1 is legal at x=7 (its cells use dx=2), but rotating to horizontal
    // would put cells beyond the right wall. Collision must inspect test_rot.
    dut.u_board_memory.board_q = 600'd0;
    dut.u_game_fsm.state_q = 3'd2;
    dut.u_game_fsm.piece_type_q = 3'd1;
    dut.u_game_fsm.piece_rot_q = 2'd1;
    dut.u_game_fsm.piece_x_q = 4'd7;
    dut.u_game_fsm.piece_y_q = 5'd4;
    force dut.rotate = 1'b1;
    cycle;
    release dut.rotate;
    `CHECK(dut.test_rot == 2'd2 && dut.collide, "candidate rotation beyond wall is detected")
    repeat (2) cycle;
    `CHECK(dut.piece_rot == 2'd1 && dut.piece_x == 4'd7,
           "wall collision cancels rotation without moving the piece")

    // Lock an active T piece through the real FSM and board_memory, then let
    // line_clear finish so the queued next_type becomes the active piece.
    dut.u_board_memory.board_q = 600'd0;
    dut.u_game_fsm.state_q = 3'd2;
    dut.u_game_fsm.piece_type_q = 3'd3;
    dut.u_game_fsm.piece_rot_q = 2'd0;
    dut.u_game_fsm.piece_x_q = 4'd3;
    dut.u_game_fsm.piece_y_q = 5'd4;
    expected_next_piece = dut.next_type;
    `CHECK(expected_next_piece >= 1 && expected_next_piece <= 7,
           "next_type is a legal queued piece before lock")
    force dut.collide = 1'b1;
    force dut.tick_fall = 1'b1;
    cycle;
    release dut.tick_fall;
    repeat (2) cycle;  // collide is sampled one clock after the request
    release dut.collide;
    `CHECK(dut.game_state == 3'd3, "blocked fall enters LOCK")

    locked_writes = 0;
    repeat (4) begin
      @(negedge CLK100MHZ);
      if (dut.board_we && dut.board_wdata == 3'd3)
        locked_writes = locked_writes + 1;
      cycle;
    end
    `CHECK(locked_writes == 4 && dut.game_state == 3'd4,
           "LOCK writes all four T cells and enters CLEAR")

    occupied_cells = 0;
    for (y = 0; y < 20; y = y + 1)
      for (x = 0; x < 10; x = x + 1)
        if (dut.board[(y*10+x)*3 +: 3] != 3'd0)
          occupied_cells = occupied_cells + 1;
    `CHECK(occupied_cells == 4, "locked piece remains stored in board_memory")

    wait_cycles = 0;
    while (dut.game_state != 3'd2 && wait_cycles < 50) begin
      cycle;
      wait_cycles = wait_cycles + 1;
    end
    `CHECK(dut.game_state == 3'd2, "line clear completes and spawns the following piece")
    `CHECK(dut.piece_type == expected_next_piece,
           "spawned active piece matches next_type shown before lock")
    `CHECK(dut.u_vga_renderer.next_type == dut.next_type,
           "VGA next-piece display receives next_type")

    // Board test 2026-12-08: O (cells dx=1,2) at the left wall needs its box
    // at x = -1. Moving there must keep the piece alive, not wrap to x=15.
    wait_cycles = 0;
    while (dut.game_state != 3'd2 && wait_cycles < 50) begin
      cycle;
      wait_cycles = wait_cycles + 1;
    end
    dut.u_board_memory.board_q = 600'd0;
    dut.u_game_fsm.state_q = 3'd2;
    dut.u_game_fsm.piece_type_q = 3'd2;
    dut.u_game_fsm.piece_rot_q = 2'd0;
    dut.u_game_fsm.piece_x_q = 0;
    dut.u_game_fsm.piece_y_q = 5'd4;
    cycle;
    force dut.move_left = 1'b1;
    cycle;
    release dut.move_left;
    repeat (3) cycle;
    `CHECK(dut.piece_x == 5'h1f, "O moves to box x=-1 at the left wall")
    force dut.move_left = 1'b1;
    cycle;
    release dut.move_left;
    repeat (3) cycle;
    `CHECK(dut.piece_x == 5'h1f, "O cannot move past the left wall")
    force dut.tick_fall = 1'b1;
    cycle;
    release dut.tick_fall;
    repeat (3) cycle;
    `CHECK(dut.game_state == 3'd2 && dut.piece_y == 5'd5,
           "O at the left wall keeps falling instead of locking off-board")

    // Vertical I (rot1, cells dx=2) reaches the wall at box x=-2.
    dut.u_game_fsm.piece_type_q = 3'd1;
    dut.u_game_fsm.piece_rot_q = 2'd1;
    dut.u_game_fsm.piece_x_q = 0;
    cycle;
    repeat (3) begin
      force dut.move_left = 1'b1;
      cycle;
      release dut.move_left;
      repeat (3) cycle;
    end
    `CHECK(dut.piece_x == 5'h1e, "vertical I stops at box x=-2 (column 0)")

    // VGA sync pins are registered copies of vga_sync outputs.
    @(negedge CLK100MHZ);
    y = {dut.hsync_c, dut.vsync_c};
    cycle;
    `CHECK({VGA_HS, VGA_VS} == y[1:0], "VGA sync pins follow vga_sync one clock later")

    // Board test 2026-12-08: the 7-seg showed garbage. seven_segment.seg is
    // {g,f,e,d,c,b,a}, so CA must be seg[0] and CG seg[6]; it shows the score.
    `CHECK(CA == dut.seg_pattern[0] && CB == dut.seg_pattern[1] &&
           CF == dut.seg_pattern[5] && CG == dut.seg_pattern[6],
           "seven-segment pins CA..CG map to seg a..g")
    `CHECK(dut.u_seven_segment.score_bcd == dut.score_bcd,
           "seven-segment display shows the live score")

    // Board test 2026-12-09 (#25): the first piece was always I, because the
    // FSM read the LFSR before its first step. Start after different menu
    // waits; the first piece must come from the running LFSR, not reset value.
    first_types_seen = 8'd0;
    for (trial = 0; trial < 8; trial = trial + 1) begin
      CPU_RESETN = 0;
      repeat (3) cycle;
      CPU_RESETN = 1;
      repeat (5 + trial * 3) cycle;
      force dut.rotate = 1'b1;
      cycle;
      release dut.rotate;
      repeat (4) cycle;
      first_types_seen[dut.piece_type] = 1'b1;
    end
    `CHECK(first_types_seen[0] == 1'b0, "first piece is always a legal tetromino")
    `CHECK(first_types_seen != 8'b0000_0010,
           "first piece is not always I: it depends on when start is pressed")

    `TB_FINISH("tb_tetris_top")
  end
endmodule
