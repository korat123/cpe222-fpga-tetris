
// tb_vga_renderer.v — self-checking testbench for vga_renderer v3
`timescale 1ns/1ps
`include "tb_utils.vh"
`include "tetris_defs.vh"

module tb_vga_renderer;
  localparam integer BOARD_X = 220;
  localparam integer BOARD_Y = 50;
  localparam integer CELL_SIZE = 20;

  reg clk = 0;
  reg rst = 0;
  reg [9:0] pixel_x = 0;
  reg [9:0] pixel_y = 0;
  reg video_on = 0;
  reg [599:0] board = 0;

  reg [2:0] piece_type = 0;
  reg [2:0] next_type = 0;
  reg [1:0] piece_rot = 0;
  reg [4:0] piece_x = 0;
  reg [4:0] piece_y = 0;

  reg [23:0] score_bcd = 0;
  reg [3:0] level = 0;
  reg [7:0] lines = 0;
  reg [3:0] combo = 0;
  reg [2:0] game_state = 0;

  reg [3:0] charges = 0;
  reg select_level = 0;
  reg freeze_active = 0;
  reg [2:0] freeze_remaining = 0;
  reg chaos_reverse = 0;
  reg chaos_fast = 0;
  reg [4:0] chaos_countdown = 0;
  reg [2:0] chaos_remaining = 0;
  reg paused = 0;

  wire [3:0] vga_r;
  wire [3:0] vga_g;
  wire [3:0] vga_b;

  integer errors = 0;
  integer i;

  vga_renderer dut (
    .clk(clk),
    .rst(rst),
    .pixel_x(pixel_x),
    .pixel_y(pixel_y),
    .video_on(video_on),
    .board(board),

    .piece_type(piece_type),
    .next_type(next_type),
    .piece_rot(piece_rot),
    .piece_x(piece_x),
    .piece_y(piece_y),

    .score_bcd(score_bcd),
    .level(level),
    .lines(lines),
    .combo(combo),
    .game_state(game_state),

    .charges(charges),
    .select_level(select_level),
    .freeze_active(freeze_active),
    .freeze_remaining(freeze_remaining),
    .chaos_reverse(chaos_reverse),
    .chaos_fast(chaos_fast),
    .chaos_countdown(chaos_countdown),
    .chaos_remaining(chaos_remaining),
    .paused(paused),

    .vga_r(vga_r),
    .vga_g(vga_g),
    .vga_b(vga_b)
  );

  always #5 clk = ~clk;

  task check_pixel;
    input integer x;
    input integer y;
    input [11:0] expected;
    input [8*80-1:0] message;
    begin
      pixel_x = x;
      pixel_y = y;
      #1;
      `CHECK({vga_r, vga_g, vga_b} === expected, message)
    end
  endtask

  initial begin
    if ($test$plusargs("dump")) begin
      $dumpfile("build/sim/tb_vga_renderer.vcd");
      $dumpvars(0, tb_vga_renderer);
    end

    // --------------------------------------------------
    // Reset and blanking.
    // --------------------------------------------------
    rst = 1;
    video_on = 1;

    check_pixel(230, 60, 12'h000,
                "reset forces RGB black");

    rst = 0;
    video_on = 0;

    check_pixel(230, 60, 12'h000,
                "video_on low forces RGB black");

    // --------------------------------------------------
    // Locked board colors.
    // --------------------------------------------------
    board = 600'd0;

    for (i = 0; i < 7; i = i + 1)
      board[(i * 3) +: 3] = i + 1;

    video_on = 1;

    check_pixel(BOARD_X + 10, BOARD_Y + 10,
                12'h2de, "locked I piece color");

    check_pixel(BOARD_X + 30, BOARD_Y + 10,
                12'hfc1, "locked O piece color");

    check_pixel(BOARD_X + 50, BOARD_Y + 10,
                12'ha5f, "locked T piece color");

    check_pixel(BOARD_X + 70, BOARD_Y + 10,
                12'h2c5, "locked S piece color");

    check_pixel(BOARD_X + 90, BOARD_Y + 10,
                12'he44, "locked Z piece color");

    check_pixel(BOARD_X + 110, BOARD_Y + 10,
                12'h38f, "locked J piece color");

    check_pixel(BOARD_X + 130, BOARD_Y + 10,
                12'hf71, "locked L piece color");

    check_pixel(BOARD_X + 150, BOARD_Y + 10,
                12'h013, "empty cell color");

    // Last board cell.
    board[599:597] = 3'd7;

    check_pixel(BOARD_X + 190, BOARD_Y + 390,
                12'hf71, "bottom-right board cell");

    // Border and background.
    check_pixel(BOARD_X, BOARD_Y + 10,
                12'h012, "left cell inset is background");

    check_pixel(BOARD_X - 1, BOARD_Y + 100,
                12'h346, "left border color");

    check_pixel(BOARD_X + 100, BOARD_Y - 1,
                12'h346, "top border color");

    check_pixel(100, 100,
                12'h012, "outside board background");

    // --------------------------------------------------
    // Issue #24: Falling T piece, rotation 0.
    // --------------------------------------------------
    board = 600'd0;

    piece_type = 3'd3;
    piece_x = 5'd3;
    piece_y = 5'd4;
    piece_rot = 2'd0;

    check_pixel(BOARD_X + 4*CELL_SIZE + 10,
                BOARD_Y + 4*CELL_SIZE + 10,
                12'ha5f, "T rot0 top cell");

    check_pixel(BOARD_X + 3*CELL_SIZE + 10,
                BOARD_Y + 5*CELL_SIZE + 10,
                12'ha5f, "T rot0 left cell");

    check_pixel(BOARD_X + 4*CELL_SIZE + 10,
                BOARD_Y + 5*CELL_SIZE + 10,
                12'ha5f, "T rot0 center cell");

    check_pixel(BOARD_X + 5*CELL_SIZE + 10,
                BOARD_Y + 5*CELL_SIZE + 10,
                12'ha5f, "T rot0 right cell");

    check_pixel(BOARD_X + 3*CELL_SIZE + 10,
                BOARD_Y + 4*CELL_SIZE + 10,
                12'h013, "T rot0 empty position");

    // --------------------------------------------------
    // Issue #24: Falling T piece, rotation 1.
    // --------------------------------------------------
    piece_rot = 2'd1;

    check_pixel(BOARD_X + 4*CELL_SIZE + 10,
                BOARD_Y + 4*CELL_SIZE + 10,
                12'ha5f, "T rot1 top cell");

    check_pixel(BOARD_X + 4*CELL_SIZE + 10,
                BOARD_Y + 5*CELL_SIZE + 10,
                12'ha5f, "T rot1 center cell");

    check_pixel(BOARD_X + 5*CELL_SIZE + 10,
                BOARD_Y + 5*CELL_SIZE + 10,
                12'ha5f, "T rot1 right cell");

    check_pixel(BOARD_X + 4*CELL_SIZE + 10,
                BOARD_Y + 6*CELL_SIZE + 10,
                12'ha5f, "T rot1 bottom cell");

    check_pixel(BOARD_X + 3*CELL_SIZE + 10,
                BOARD_Y + 5*CELL_SIZE + 10,
                12'h013, "T rot1 empty position");

    // Falling piece overrides locked board cell.
    board[((4*10 + 4)*3) +: 3] = 3'd1;

    check_pixel(BOARD_X + 4*CELL_SIZE + 10,
                BOARD_Y + 4*CELL_SIZE + 10,
                12'ha5f, "falling piece overrides locked cell");

    // --------------------------------------------------
    // Issue #31: Score, level, lines and combo.
    // --------------------------------------------------
    board = 600'd0;
    piece_type = 3'd0;

    score_bcd = 24'h123456;
    level = 4'd9;
    lines = 8'd123;
    combo = 4'd4;

    game_state = `S_FALL;
    paused = 1'b0;

    // Score first digit = 1.
    // Its upper-right segment should be illuminated.
    check_pixel(BOARD_X + 10, 17,
                12'hfff, "score digit 1 upper-right");

    // Score second digit = 2.
    // Its top horizontal segment should be illuminated.
    check_pixel(BOARD_X + 16 + 5, 12,
                12'hfff, "score digit 2 top segment");

    // Level = 09.
    // First digit (0), top segment.
    check_pixel(440 + 5, 102,
                12'hfff, "level tens zero top segment");

    // Lines = 123.
    // First digit (1), upper-right segment.
    check_pixel(440 + 10, 167,
                12'hfff, "lines hundreds digit");

    // Combo = 04.
    // Ones digit (4), upper-left segment.
    check_pixel(440 + 16 + 1, 227,
                12'hfff, "combo ones digit");

    // --------------------------------------------------
    // PAUSED status.
    // --------------------------------------------------
    paused = 1'b1;

    check_pixel(260 + 2, 461,
                12'hfc1, "paused message first glyph");

    // --------------------------------------------------
    // GAME OVER status.
    // GAME OVER must take priority over PAUSED.
    // --------------------------------------------------
    game_state = `S_GAME_OVER;

    check_pixel(220 + 2, 461,
                12'hfc1, "game over message first glyph");

    // Check the R glyph at the end of GAME OVER.
    // R starts at x = 220 + 8*12.
    check_pixel(220 + 8*12 + 2, 461,
                12'hfc1, "game over final R glyph");

    // --------------------------------------------------
    // UI must not override board cells.
    // --------------------------------------------------
    board = 600'd0;
    board[2:0] = 3'd1;

    game_state = `S_FALL;
    paused = 1'b0;

    check_pixel(BOARD_X + 10, BOARD_Y + 10,
                12'h2de, "UI does not override locked cells");

    // Board test 2026-12-08: an O piece against the left wall has its 4x4 box
    // at x = -1 (O cells use dx = 1, 2). It must draw in columns 0 and 1.
    board = 600'd0;
    piece_type = 3'd2;
    piece_rot = 2'd0;
    piece_x = 5'h1f;   // -1
    piece_y = 5'd4;
    check_pixel(BOARD_X + 0*CELL_SIZE + 10,
                BOARD_Y + 4*CELL_SIZE + 10,
                12'hfc1, "O at box x=-1 draws in column 0");
    check_pixel(BOARD_X + 1*CELL_SIZE + 10,
                BOARD_Y + 5*CELL_SIZE + 10,
                12'hfc1, "O at box x=-1 draws in column 1");
    check_pixel(BOARD_X + 2*CELL_SIZE + 10,
                BOARD_Y + 4*CELL_SIZE + 10,
                12'h013, "O at box x=-1 leaves column 2 empty");

    `TB_FINISH("tb_vga_renderer")
  end
endmodule
