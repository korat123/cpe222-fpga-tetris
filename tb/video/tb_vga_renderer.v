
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
  reg bomb_active = 0;
  reg bomb_blast = 0;
  reg [1:0] menu_sel = 0;
  // SETTINGS (#111)
  reg settings = 0;
  reg [2:0] set_row = 0;
  reg [3:0] set_level = 4'd1;
  reg set_bag = 1, set_ghost = 1, set_demo = 0, set_cb = 0;
  reg [1:0] set_chaos = 2'd1;
  reg [2:0] set_sound = 3'd3;
  reg [23:0] high_bcd = 0;
  reg new_record = 0;
  reg [4:0] ghost_y = 0;
  reg ghost_valid = 0;
  reg [19:0] anim_rows = 0;
  reg [2:0] anim_step = 0;
  reg no_charge_show = 0;
  reg quit = 0;

  wire [3:0] vga_r;
  wire [3:0] vga_g;
  wire [3:0] vga_b;

  integer errors = 0;
  integer i;

  vga_renderer #(.FLASH_CLKS(40)) dut (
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
    .bomb_active(bomb_active),
    .bomb_blast(bomb_blast),
    .menu_sel(menu_sel),
    .settings(settings),
    .set_row(set_row),
    .set_level(set_level),
    .set_bag(set_bag),
    .set_chaos(set_chaos),
    .set_ghost(set_ghost),
    .set_demo(set_demo),
    .set_sound(set_sound),
    .set_cb(set_cb),
    .high_bcd(high_bcd),
    .new_record(new_record),
    .ghost_y(ghost_y),
    .ghost_valid(ghost_valid),
    .anim_rows(anim_rows),
    .anim_step(anim_step),
    .no_charge_show(no_charge_show),
    .quit(quit),

    .vga_r(vga_r),
    .vga_g(vga_g),
    .vga_b(vga_b)
  );

  always #5 clk = ~clk;

  reg [11:0] pc;
  reg [2:0]  saved_piece_type;               // colour read by read_pixel
  task read_pixel;
    input integer x;
    input integer y;
    begin
      pixel_x = x;
      pixel_y = y;
      repeat (4) @(posedge clk);
      #1;
      pc = {vga_r, vga_g, vga_b};
    end
  endtask

  task check_pixel;
    input integer x;
    input integer y;
    input [11:0] expected;
    input [8*80-1:0] message;
    begin
      pixel_x = x;
      pixel_y = y;
      // v5 renderer is a 3-stage pipeline with a registered output; pixel
      // coordinates hold for 4 clocks on the board, so wait 4 clocks here.
      repeat (4) @(posedge clk);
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
                12'h79b, "left border color");

    check_pixel(BOARD_X + 100, BOARD_Y - 1,
                12'h79b, "top border color");

    check_pixel(100, 100,
                12'h012, "outside board background");

    // Cell edges: 20 px cells, offset 0 and 19 are the 1 px gap (#56 timing
    // rewrite uses a /5 table on x>>2, so check every edge case of it).
    board[3*3 +: 3] = 3'd1;                      // column 3, row 0 = I
    check_pixel(BOARD_X + 60,  BOARD_Y + 10, 12'h012, "cell col3 offset 0 is gap");
    check_pixel(BOARD_X + 61,  BOARD_Y + 10, 12'h2de, "cell col3 offset 1 is filled");
    check_pixel(BOARD_X + 78,  BOARD_Y + 10, 12'h2de, "cell col3 offset 18 is filled");
    check_pixel(BOARD_X + 79,  BOARD_Y + 10, 12'h012, "cell col3 offset 19 is gap");
    check_pixel(BOARD_X + 70,  BOARD_Y + 19, 12'h012, "cell row0 y offset 19 is gap");
    check_pixel(BOARD_X + 70,  BOARD_Y + 18, 12'h2de, "cell row0 y offset 18 is filled");
    // COLOURS CB (#111): Okabe-Ito palette for colour-blind players.
    set_cb = 1'b1;
    check_pixel(BOARD_X + 61,  BOARD_Y + 10, 12'h5be, "COLOURS CB: I piece sky blue");
    board[3*3 +: 3] = 3'd5;
    check_pixel(BOARD_X + 61,  BOARD_Y + 10, 12'hd50, "COLOURS CB: Z piece vermillion");
    board[3*3 +: 3] = 3'd4;
    check_pixel(BOARD_X + 61,  BOARD_Y + 10, 12'h0a7, "COLOURS CB: S piece bluish green");
    set_cb = 1'b0;
    check_pixel(BOARD_X + 61,  BOARD_Y + 10, 12'h2c5, "COLOURS NORMAL: S piece green");
    board[3*3 +: 3] = 3'd1;
    board[(19*10 + 9)*3 +: 3] = 3'd2;            // last cell = O
    check_pixel(BOARD_X + 181, BOARD_Y + 381, 12'hfc1, "row 19 col 9 first inner pixel");
    check_pixel(BOARD_X + 198, BOARD_Y + 398, 12'hfc1, "row 19 col 9 last inner pixel");
    check_pixel(BOARD_X + 199, BOARD_Y + 398, 12'h012, "row 19 col 9 right gap");
    check_pixel(BOARD_X + 200, BOARD_Y + 398, 12'h79b, "right frame after last column");
    check_pixel(BOARD_X + 190, BOARD_Y + 400, 12'h79b, "bottom frame after last row");
    board[(19*10 + 9)*3 +: 3] = 3'd0;
    board[3*3 +: 3] = 3'd0;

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
    // v4 UI on the 16 px tile grid (layout A, #31 #56 #30).
    // A glyph bit (gx, gy) of the character in tile (row, col) is the pixel
    // (col*16 + 2*gx, row*16 + 2*gy).
    // --------------------------------------------------
    board = 600'd0;
    piece_type = 3'd0;
    score_bcd = 24'h123456;
    level = 4'd9;
    lines = 8'd123;
    combo = 4'd4;
    game_state = `S_FALL;
    paused = 1'b0;

    // A5: "SCORE 123456" is centred on x 320: ink x 227..412.
    check_pixel(327,       1*16, 12'hfff, "score digit 1 at x 323");
    check_pixel(341,       1*16, 12'hfff, "score digit 2 at x 339");
    check_pixel(229,       1*16, 12'h8ab, "SCORE label is dim, starts at x 227");
    check_pixel(8*16 + 2,  1*16, 12'h012, "no SCORE label at the old left position");
    check_pixel(27*16 + 2, 6*16, 12'hfff, "level tens 0");
    check_pixel(28*16 + 2, 6*16, 12'hfff, "level ones 9");
    check_pixel(27*16 + 4, 9*16, 12'hfff, "lines hundreds 1");
    check_pixel(29*16 + 0, 9*16, 12'hfff, "lines ones 3");
    check_pixel(28*16 + 6, 12*16, 12'hfff, "combo ones 4");
    check_pixel(27*16 + 0, 5*16, 12'h8ab, "LEVEL label");

    // Power-up hints: 2 of 5 charges, BOMB selected.
    charges = 4'd2;
    select_level = 1'b0;
    check_pixel( 2*16,      6*16,      12'hfc1, "charge slot 1 filled");
    check_pixel( 4*16,      6*16,      12'h346, "charge slot 3 empty outline");
    check_pixel( 4*16 + 4,  6*16 + 4,  12'h012, "charge slot 3 empty inside");
    check_pixel( 1*16 + 2,  8*16,      12'hfff, "arrow points at BOMB");
    // Ready (mockup 3b-A, 2026-12-09): READY next to the charges, BOMB in
    // rainbow letters, FREEZE and Y in ice blue, X white.
    check_pixel( 8*16,      6*16,      12'hfc1, "READY shown next to the charges");
    check_pixel( 2*16,      8*16,      12'hf22, "ready BOMB letter B red");
    check_pixel( 3*16 + 2,  8*16,      12'hf81, "ready BOMB letter O orange");
    check_pixel( 4*16,      8*16,      12'hfe2, "ready BOMB letter M yellow");
    check_pixel( 5*16,      8*16,      12'h2d4, "ready BOMB letter B green");
    check_pixel( 2*16,      9*16,      12'h8ef, "ready FREEZE ice blue");
    check_pixel( 9*16,      8*16,      12'hfff, "controller key X white");
    check_pixel( 9*16,      9*16,      12'h8ef, "controller key Y ice blue");
    check_pixel( 2*16 + 2, 12*16,      12'h012, "no earn hint while charges > 0");
    check_pixel( 2*16 + 2, 10*16,      12'h012, "no SW1 SELECT line any more");
    select_level = 1'b1;
    check_pixel( 1*16 + 2,  9*16,      12'hfff, "arrow points at FREEZE");
    check_pixel( 1*16 + 2,  8*16,      12'h012, "no arrow at BOMB");
    check_pixel( 2*16,      8*16,      12'hf22, "BOMB keeps its ready colour when not selected");
    charges = 4'd0;
    check_pixel( 2*16 + 2, 12*16,      12'h8ab, "earn hint CLEAR 5 LINES when no charge");
    check_pixel( 8*16,      6*16,      12'h012, "no READY without a charge");
    check_pixel( 2*16,      8*16,      12'h8ab, "BOMB dim without a charge");
    check_pixel( 2*16,      9*16,      12'h8ab, "FREEZE dim without a charge");
    check_pixel( 9*16,      8*16,      12'h8ab, "X dim without a charge");
    check_pixel( 9*16,      9*16,      12'h8ab, "Y dim without a charge");
    check_pixel( 1*16 + 2,  9*16,      12'hfff, "arrow still white without a charge");
    // A6: NO CHARGE box over BOMB/FREEZE (x 22..195, y 116..153).
    no_charge_show = 1'b1;
    check_pixel(22,        130,        12'hf22, "NO CHARGE box red border");
    check_pixel(30,        150,        12'h400, "NO CHARGE box dark red fill");
    check_pixel(40,        128,        12'hfff, "NO CHARGE text starts at x 40");
    check_pixel(32,        128,        12'h400, "BOMB hidden under the NO CHARGE box");
    check_pixel( 2*16 + 2, 12*16,      12'h8ab, "earn hint still shown under the box");
    no_charge_show = 1'b0;
    check_pixel(32,        128,        12'h8ab, "BOMB back after NO CHARGE");

    // FREEZE active with 4 s left.
    freeze_active = 1'b1;
    freeze_remaining = 3'd4;
    check_pixel( 2*16,     15*16,      12'h8ef, "FREEZE active label");
    check_pixel( 2*16 + 6, 16*16,      12'h8ef, "FREEZE seconds 4");
    check_pixel( 3*16 + 2, 16*16,      12'h012, "space between FREEZE digit and S");
    check_pixel( 4*16 + 2, 16*16,      12'h8ef, "FREEZE S after a space");
    freeze_active = 1'b0;
    check_pixel( 2*16,     15*16,      12'h012, "FREEZE label hidden when inactive");

    // FREEZE effect (mockup freeze-C, 2026-12-09): ice-blue empty cells, white-
    // blue frame, icicles and frost on the board edge, falling 2x2 snowflakes
    // on empty cells only.
    begin : freeze_fx
      integer x, y, flakes, wrong, fx, fy, f0, blocks_hit;
      saved_piece_type = piece_type;
      piece_type = 3'd0;
      board = 600'd0;
      for (x = 0; x < 10; x = x + 1) board[(10*10 + x)*3 +: 3] = 3'd1;   // row 10 full of I
      freeze_active = 1'b1;
      check_pixel(218,       100,        12'hbef, "freeze board frame white-blue");
      check_pixel(551,       120,        12'hbef, "freeze NEXT frame white-blue");
      check_pixel(221,       50,         12'hfff, "icicle root white at the top edge");
      check_pixel(220,       50,         12'hfff, "frost in the top-left corner");
      check_pixel(220,       151,        12'hcef, "frost on the left edge");
      check_pixel(419,       153,        12'hcef, "frost on the right edge");
      // Scan cell interiors of rows 2..5: only ice-blue or snow colours, some snow.
      flakes = 0; wrong = 0; fx = -1; fy = -1;
      for (y = 50 + 2*20 + 1; y < 50 + 6*20; y = y + 1)
        for (x = 220 + 21; x < 220 + 179; x = x + 3) begin
          if (((x - 220) % 20) != 0 && ((x - 220) % 20) != 19 &&
              ((y - 50) % 20) != 0 && ((y - 50) % 20) != 19) begin
            read_pixel(x, y);
            if (pc == 12'hfff || pc == 12'hcef) begin
              flakes = flakes + 1;
              if (fx < 0 && ((y + 1 - 50) % 20) < 19) begin fx = x; fy = y; end
            end else if (pc != 12'h135) wrong = wrong + 1;
          end
        end
      `CHECK(wrong == 0, "freeze empty cells are ice blue (12'h135)")
      `CHECK(flakes > 10, "snowflakes appear on empty cells")
      // Next frame: the same flake is one pixel lower.
      f0 = dut.frame_q;
      read_pixel(5, 0);
      read_pixel(5, 5);
      `CHECK(dut.frame_q == f0 + 1, "frame counter steps when pixel_y returns to 0")
      read_pixel(fx, fy + 1);
      `CHECK(pc == 12'hfff || pc == 12'hcef, "snowflake moved down one pixel next frame")
      // No snow on locked blocks.
      blocks_hit = 0;
      for (x = 220 + 4; x < 220 + 196; x = x + 2)   // skip the 3 px edge frost
        if (((x - 220) % 20) != 0 && ((x - 220) % 20) != 19) begin
          read_pixel(x, 50 + 10*20 + 9);
          if (pc != 12'h2de) blocks_hit = blocks_hit + 1;
        end
      `CHECK(blocks_hit == 0, "locked blocks stay clear of snow")
      // FREEZE during CHAOS: icy red cells by band, frame still white-blue.
      chaos_reverse = 1'b1;
      check_pixel(218,       100,        12'hbef, "freeze frame wins over the chaos frame");
      read_pixel(230 + 1, 60);
      `CHECK(pc == 12'h423 || pc == 12'hfff || pc == 12'hcef, "freeze + chaos empty cell top band 12'h423")
      chaos_reverse = 1'b0;
      freeze_active = 1'b0;
      check_pixel(218,       100,        12'h79b, "normal frame when freeze ends");
      check_pixel(230 + 1,   60 + 1,     12'h013, "normal empty cell when freeze ends");
      piece_type = saved_piece_type;
      board = 600'd0;
    end

    // CHAOS: countdown, then REVERSE / FAST with seconds left.
    chaos_countdown = 5'd12;
    check_pixel(27*16 + 4, 16*16,      12'hfff, "chaos countdown tens 1");
    check_pixel(27*16 + 2, 15*16,      12'h8ab, "CHAOS IN label dim");
    check_pixel(29*16 + 2, 16*16,      12'h012, "space between countdown and S");
    check_pixel(30*16 + 2, 16*16,      12'hfff, "countdown S after a space (12 S)");
    chaos_reverse = 1'b1;
    chaos_remaining = 3'd3;
    check_pixel(27*16 + 2, 15*16,      12'hf3c, "CHAOS label warns while active");
    check_pixel(27*16,     16*16,      12'hf3c, "REVERSE shown");
    check_pixel(27*16,     17*16,      12'hf3c, "chaos seconds left 3");
    check_pixel(28*16 + 2, 17*16,      12'h400, "space between seconds left and S (fire band 4)");
    check_pixel(29*16 + 2, 17*16,      12'hf3c, "seconds-left S after a space (3 S)");
    chaos_reverse = 1'b0;
    chaos_fast = 1'b1;
    check_pixel(27*16,     16*16,      12'hf3c, "FAST shown");
    // CHAOS fire theme (mockup round3 5-A): background and empty cells by
    // 64 px band (pixel_y[8:6]), orange board and NEXT frames.
    board = 600'd0;
    check_pixel(5,         5,          12'h200, "chaos background top band dark red");
    check_pixel(5,         470,        12'h830, "chaos background bottom band orange");
    check_pixel(230,       60,         12'h300, "chaos empty cell top band");
    check_pixel(230,       432,        12'h510, "chaos empty cell band 6");
    // Grid lines stay darker than the empty cells in every band (board 2026-12-09:
    // bands 2 and 4 had line = cell colour, so the grid vanished there).
    check_pixel(220,       432,        12'h400, "chaos grid line band 6 darker than the cell");
    check_pixel(220,       155,        12'h200, "chaos grid line band 2");
    check_pixel(230,       155,        12'h300, "chaos empty cell band 2");
    check_pixel(220,       295,        12'h300, "chaos grid line band 4");
    check_pixel(230,       295,        12'h400, "chaos empty cell band 4");
    check_pixel(220,       60,         12'h200, "chaos grid line band 0");
    check_pixel(218,       100,        12'hf60, "chaos board frame orange");
    check_pixel(551,       120,        12'hf60, "chaos NEXT frame orange");
    chaos_fast = 1'b0;
    check_pixel(5,         470,        12'h012, "normal background again after chaos");
    check_pixel(218,       100,        12'h79b, "normal frame again after chaos");

    // Next piece box: T at rotation 0 -> cell (1,0) filled, (0,0) empty.
    // A4: the next piece is centred in the 64 px box: T/S/Z/J/L move (+8, +16),
    // O (0, +16), I (0, +8).
    next_type = 3'd3;
    check_pixel(584,          128,     12'ha5f, "next T top cell, centred");
    check_pixel(568,          112,     12'h013, "next T: old top-cell spot is empty");
    check_pixel(576,          128,     12'h013, "next cell gap moves with the piece");
    check_pixel(564,          144,     12'ha5f, "next T bottom-left cell");
    check_pixel(555,          144,     12'h013, "next T: left of the shifted piece is empty");
    check_pixel(551,          120,     12'h79b, "next box frame");
    next_type = 3'd1;
    check_pixel(560,          136,     12'h2de, "next I centred on row y 128..143");
    check_pixel(560,          122,     12'h013, "next I: old row is empty");
    next_type = 3'd2;
    check_pixel(588,          140,     12'hfc1, "next O centred");
    check_pixel(584,          112,     12'h013, "next O: old top row is empty");
    next_type = 3'd0;
    check_pixel(552 + 16 + 8, 104 + 8, 12'h013, "next box empty with no next piece");

    // Status box (layout A, 2026-12-09): yellow border + 4x title + white hint,
    // board behind at 25 % + tint 12'h012. Locked I at row 6 col 4 sits under it.
    board = 600'd0;
    board[(6*10 + 4)*3 +: 3] = 3'd1;
    game_state = `S_FALL;
    paused = 1'b0;
    check_pixel(310,       185,        12'h2de, "no box while playing: board shows normally");
    game_state = `S_FALL;
    paused = 1'b1;
    check_pixel(216,       200,        12'hfc1, "PAUSED box left border");
    check_pixel(310,       185,        12'h045, "board under the box is dimmed (2de -> 045)");
    // A2: PAUSED ink x 230..409, SW15 RESUME ink x 235..404 (centre 320).
    check_pixel(230,       192,        12'hfc1, "PAUSED title P starts at x 230");
    check_pixel(226,       192,        12'h012, "nothing left of PAUSED");
    check_pixel(237,       240,        12'hfff, "SW15 RESUME hint starts at x 235");
    check_pixel(218,       280,        12'h79b, "PAUSED box ends at y 271 (board frame below)");

    // Main menu, full screen (menu plan 2026-12-09, mockup m2): no board.
    paused = 1'b0;
    game_state = `S_START_MENU;
    menu_sel = 1'b0;
    check_pixel(310,       185,        12'h012, "menu hides the board");
    check_pixel(218,       280,        12'h012, "menu hides the board frame");
    check_pixel(551,       120,        12'h012, "menu hides the next box");
    check_pixel(8*16 + 2,  1*16,       12'h012, "menu hides the SCORE line");
    // A1: every line centred on x 320 by its ink.
    high_bcd = 24'h031200;
    check_pixel(170,       129,        12'hfc1, "CHAOTETRIS title C at 4x, starts at x 166");
    check_pixel(166,       129,        12'h012, "title C left column is blank");
    check_pixel(235,       176,        12'h8ab, "HIGH under the title, starts at x 235");
    check_pixel(331,       176,        12'h8ab, "HIGH digit 3 of 031200 at x 331");
    check_pixel(197,       432,        12'h346, "footer CPE222 starts at x 195");
    check_pixel(315,       70,         12'ha5f, "T icon top cell");
    check_pixel(295,       90,         12'ha5f, "T icon bottom-left cell");
    check_pixel(308,       90,         12'h012, "T icon gap between cells");
    check_pixel(229,       240,        12'hfff, "arrow on START GAME (x 227)");
    check_pixel(245,       240,        12'hfff, "START GAME white, starts at x 243");
    check_pixel(291,       272,        12'h8ab, "SETTINGS grey under START GAME, T at x 291");
    check_pixel(245,       272,        12'h012, "no arrow on SETTINGS");
    check_pixel(293,       304,        12'h8ab, "QUIT grey on the third line, starts at x 291");
    check_pixel(277,       304,        12'h012, "no arrow on QUIT");
    check_pixel(139,       400,        12'h8ab, "hint DOWN MOVE starts at x 139");
    check_pixel(371,       400,        12'h8ab, "hint slash in UP/A");
    menu_sel = 2'd1;
    check_pixel(229,       240,        12'h012, "arrow moves off START GAME");
    check_pixel(245,       240,        12'h8ab, "START GAME grey when not selected");
    check_pixel(245,       272,        12'hfff, "arrow on SETTINGS (x 243)");
    check_pixel(291,       272,        12'hfff, "SETTINGS white when selected");
    menu_sel = 2'd2;
    check_pixel(245,       272,        12'h012, "arrow moves off SETTINGS");
    check_pixel(277,       304,        12'hfff, "arrow on QUIT (x 275)");
    check_pixel(293,       304,        12'hfff, "QUIT white when selected");
    paused = 1'b1;
    check_pixel(293,       304,        12'hfff, "SW15 does not cover the menu");
    paused = 1'b0;

    // SETTINGS screen (#111, mockup c1): title, 8 rows (label left, value
    // right), a bar behind the selected row, button hints and a help line.
    settings = 1'b1;
    set_row = 3'd2;
    check_pixel(203,       33,         12'hfc1, "SETTINGS title S at 4x, starts at x 198");
    check_pixel(170,       129,        12'h012, "no CHAOTETRIS title on SETTINGS");
    check_pixel(315,       70,         12'h012, "no T icon on SETTINGS");
    check_pixel(235,       180,        12'h012, "no HIGH line on SETTINGS (H ink, below the bar)");
    check_pixel(245,       240,        12'h012, "no menu options on SETTINGS");
    check_pixel(148,       96,         12'h8ab, "row 0 START LEVEL grey, T at x 147");
    check_pixel(503,       96,         12'h8ab, "START LEVEL value 01: 1 (col 31) at x 503");
    check_pixel(435,       128,        12'h8ab, "row 1 RANDOM value 7-BAG starts at x 435");
    check_pixel(101,       160,        12'hfff, "arrow on the selected row CHAOS (x 99)");
    check_pixel(147,       160,        12'hfff, "selected label CHAOS white, H at x 147");
    check_pixel(419,       160,        12'hfc1, "selected value NORMAL gold, starts at x 419");
    check_pixel(125,       156,        12'h124, "bar behind the selected row (x 120..519, y 154..179)");
    check_pixel(119,       156,        12'h012, "bar starts at x 120");
    check_pixel(125,       153,        12'h012, "bar starts at y 154");
    check_pixel(125,       92,         12'h012, "no bar behind other rows");
    check_pixel(101,       96,         12'h012, "no arrow on other rows");
    check_pixel(471,       262,        12'h8ab, "SOUND 3: third square (x 467) filled");
    check_pixel(487,       262,        12'h012, "SOUND 3: fourth square (x 483) empty inside");
    check_pixel(483,       256,        12'h346, "SOUND 3: empty square outline in the slot colour");
    check_pixel(139,       400,        12'h8ab, "hint DOWN NEXT starts at x 139");
    check_pixel(99,        432,        12'h346, "help line for CHAOS starts at x 99");
    set_row = 3'd7;
    check_pixel(101,       320,        12'hfff, "arrow on BACK");
    check_pixel(155,       432,        12'h346, "help line for BACK starts at x 155");
    check_pixel(99,        432,        12'h012, "help line changes with the row");
    set_row = 3'd0;
    set_level = 4'd10;
    check_pixel(487,       96,         12'hfc1, "START LEVEL 10: 1 at x 483 (gold, selected)");
    set_chaos = 2'd2; set_bag = 1'b0;
    check_pixel(451,       128,        12'h8ab, "RANDOM LFSR starts at x 451");
    check_pixel(451,       160,        12'h8ab, "CHAOS HARD starts at x 451");
    set_level = 4'd1; set_chaos = 2'd1; set_bag = 1'b1;
    settings = 1'b0;
    menu_sel = 2'd2;
    paused = 1'b1;
    // A7: QUIT screen: black, dim title, PRESS ANY KEY.
    quit = 1'b1;
    paused = 1'b0;
    check_pixel(5,         5,          12'h000, "quit: black background");
    check_pixel(170,       225,        12'h531, "quit: dim CHAOTETRIS title");
    check_pixel(219,       272,        12'h345, "quit: PRESS ANY KEY starts at x 219");
    check_pixel(315,       70,         12'h000, "quit: no T icon");
    check_pixel(293,       272,        12'h000, "quit: no menu options");
    quit = 1'b0;
    paused = 1'b1;

    // Game over box (mockup 4.1): SCORE/HIGH, NEW RECORD, a gap, RESTART/MAIN MENU.
    game_state = `S_GAME_OVER;                     // game over wins over pause
    menu_sel = 1'b0;
    score_bcd = 24'h002400;
    high_bcd = 24'h003100;
    new_record = 1'b0;
    // A3: box = board frame width (218..421), y 110..335: SCORE and HIGH on one
    // line each with their numbers (no LINES), then RESTART / MAIN MENU; centred on 320.
    lines = 8'd27;
    check_pixel(218,       200,        12'hfc1, "GAME OVER box left border at x 218");
    check_pixel(421,       200,        12'hfc1, "GAME OVER box right border at x 421");
    check_pixel(300,       110,        12'hfc1, "GAME OVER box top border at y 110");
    check_pixel(300,       335,        12'hfc1, "GAME OVER box bottom border at y 335");
    check_pixel(305,       352,        12'h013, "below the box the board shows normally");
    check_pixel(432,       128,        12'h8ab, "right HUD LINES not covered by the box");
    check_pixel(310,       185,        12'h045, "board under the box is dimmed");
    check_pixel(266,       128,        12'hfc1, "GAME title starts at x 262");
    check_pixel(266,       160,        12'hfc1, "OVER title on the second line");
    check_pixel(229,       208,        12'h8ab, "SCORE label dim, starts at x 227");
    check_pixel(357,       208,        12'hfff, "score 002400 digit 2 at x 355, same line");
    // SCORE and HIGH share one 16 px column grid: labels at x 227, digits at x 323..
    check_pixel(227,       232,        12'h8ab, "HIGH grey, label aligned with SCORE at x 227");
    check_pixel(355,       232,        12'h8ab, "HIGH digit 3 of 003100 at x 355, under the score digit");
    check_pixel(357,       208,        12'hfff, "score digit in the same column as the HIGH digit");
    check_pixel(253,       272,        12'h012, "no LINES line in the box");
    check_pixel(253,       280,        12'hfff, "arrow on RESTART (x 251)");
    check_pixel(269,       280,        12'hfff, "RESTART white, starts at x 267");
    check_pixel(251,       304,        12'h8ab, "MAIN MENU grey, starts at x 251");
    check_pixel(237,       304,        12'h012, "no arrow on MAIN MENU");
    new_record = 1'b1;
    high_bcd = 24'h002400;
    check_pixel(243,       232,        12'hfc1, "NEW RECORD replaces HIGH, starts at x 243");
    check_pixel(227,       232,        12'h012, "no HIGH text on a new record");
    menu_sel = 1'b1;
    check_pixel(253,       280,        12'h012, "arrow moves off RESTART");
    check_pixel(269,       280,        12'h8ab, "RESTART grey when not selected");
    check_pixel(237,       304,        12'hfff, "arrow on MAIN MENU (x 235)");
    check_pixel(251,       304,        12'hfff, "MAIN MENU white when selected");
    menu_sel = 1'b0;
    new_record = 1'b0;
    paused = 1'b0;

    // Bomb (mockup 3b-B): rainbow disc, white rim, spark, inside cell (4,6)
    // whose top-left pixel is (300,170). The held T is not drawn meanwhile.
    board = 600'd0;
    game_state = `S_FALL;
    piece_type = 3'd3;
    piece_rot = 2'd0;
    piece_x = 5'd4;
    piece_y = 5'd6;
    bomb_active = 1'b1;
    check_pixel(300 + 9,  170 + 9,  12'hf22, "bomb centre stripe red");
    check_pixel(300 + 5,  170 + 10, 12'ha4f, "bomb stripe purple");
    check_pixel(300 + 2,  170 + 9,  12'hfff, "bomb white rim");
    check_pixel(300 + 1,  170 + 1,  12'h013, "bomb corner shows the empty cell");
    check_pixel(300 + 12, 170 + 2,  12'hfe2, "bomb spark");
    check_pixel(300,      170 + 9,  12'h012, "bomb cell keeps the 1 px gap");
    check_pixel(300 + 10, 190 + 10, 12'h013, "held T piece is hidden while the bomb falls");
    bomb_active = 1'b0;
    check_pixel(300 + 10, 190 + 10, 12'ha5f, "T piece drawn again once the bomb is gone");
    piece_type = 3'd0;

    // Blast flash: white over cells (3..5, 5..7) for FLASH_CLKS clocks.
    @(negedge clk); bomb_blast = 1'b1; @(negedge clk); bomb_blast = 1'b0;
    check_pixel(280,      150,      12'hfff, "flash covers the 3x3 area, gaps included");
    check_pixel(339,      209,      12'hfff, "flash bottom-right corner");
    check_pixel(340 + 10, 170 + 10, 12'h013, "flash stops at the 3x3 edge");
    repeat (50) @(posedge clk);
    check_pixel(280 + 10, 150 + 10, 12'h013, "flash ends after FLASH_CLKS");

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

    // --------------------------------------------------
    // P5 ghost piece (#58, mockup p5 style A): 2 px outline in the piece
    // colour (cell offsets 1-2 and 17-18), hollow inside, only on empty cells.
    // Cell (c, r) has its top-left pixel at (220 + 20c, 50 + 20r).
    // --------------------------------------------------
    board = 600'd0;
    game_state = `S_FALL;
    piece_type = 3'd3; piece_rot = 2'd0; piece_x = 5'd3; piece_y = 5'd0;
    ghost_y = 5'd18; ghost_valid = 1'b1;
    // T ghost cells: (4,18), (3,19), (4,19), (5,19).
    check_pixel(300 + 1,  410 + 10, 12'ha5f, "ghost: left outline in the T colour");
    check_pixel(300 + 18, 410 + 10, 12'ha5f, "ghost: right outline");
    check_pixel(300 + 10, 410 + 2,  12'ha5f, "ghost: top outline 2 px");
    check_pixel(300 + 10, 410 + 10, 12'h013, "ghost: hollow inside");
    check_pixel(300 + 3,  410 + 10, 12'h013, "ghost: outline is only 2 px wide");
    check_pixel(300,      410 + 10, 12'h012, "ghost: cell gap kept");
    check_pixel(280 + 1,  430 + 10, 12'ha5f, "ghost: bottom-left cell (3,19)");
    check_pixel(320 + 18, 430 + 10, 12'ha5f, "ghost: bottom-right cell (5,19)");
    check_pixel(280 + 1,  410 + 10, 12'h013, "ghost: (3,18) is not a ghost cell");
    check_pixel(340 + 1,  430 + 10, 12'h013, "ghost: (6,19) is not a ghost cell");
    check_pixel(300 + 10, 70 + 10,  12'ha5f, "falling T still drawn");
    // Locked cell under the ghost: the block wins.
    board[(19*10 + 3)*3 +: 3] = 3'd1;
    check_pixel(280 + 1,  430 + 10, 12'h2de, "ghost does not draw over a locked cell");
    board = 600'd0;
    // The falling piece wins where it overlaps its own ghost.
    piece_y = 5'd18;
    check_pixel(300 + 1,  410 + 10, 12'ha5f, "piece on its ghost: piece colour");
    check_pixel(300 + 10, 410 + 10, 12'ha5f, "piece on its ghost: filled, not hollow");
    piece_y = 5'd0;
    // Hidden when not valid, and outside S_FALL.
    ghost_valid = 1'b0;
    check_pixel(300 + 1,  410 + 10, 12'h013, "no ghost when ghost_valid = 0");
    ghost_valid = 1'b1;
    game_state = `S_CLEAR;
    check_pixel(300 + 1,  410 + 10, 12'h013, "no ghost outside S_FALL");
    game_state = `S_FALL;
    // FREEZE theme: same outline over the icy empty cell.
    freeze_active = 1'b1;
    check_pixel(300 + 1,  410 + 10, 12'ha5f, "ghost outline on the FREEZE theme");
    freeze_active = 1'b0;

    // Bomb ghost: red (f22) outline on the 3x3 the bomb would clear. The
    // blast is centred on the cell below where the bomb stops (game_fsm
    // S_FALL), or on the bomb itself on the floor; drawn over locked cells.
    // Bomb stops at (4,16) -> blast centre (4,17) -> rows 16-18.
    bomb_active = 1'b1;
    piece_x = 5'd4; piece_y = 5'd2; ghost_y = 5'd16;
    board[(18*10 + 5)*3 +: 3] = 3'd1;
    check_pixel(280 + 1,  370 + 10, 12'hf22, "bomb ghost: top-left cell (3,16) outline");
    check_pixel(280 + 10, 370 + 10, 12'h013, "bomb ghost: hollow inside");
    check_pixel(320 + 18, 410 + 10, 12'hf22, "bomb ghost: outline over a locked cell (5,18)");
    check_pixel(320 + 10, 410 + 10, 12'h2de, "bomb ghost: locked cell kept inside");
    check_pixel(340 + 1,  390 + 10, 12'h013, "bomb ghost: (6,17) outside the 3x3");
    check_pixel(260 + 18, 390 + 10, 12'h013, "bomb ghost: (2,17) outside the 3x3");
    check_pixel(300 + 1,  350 + 10, 12'h013, "bomb ghost: (4,15) above the blast");
    check_pixel(300 + 1,  410 + 10, 12'hf22, "bomb ghost: (4,18) below the stop cell is blasted");
    check_pixel(300 + 1,  430 + 10, 12'h013, "bomb ghost: (4,19) outside the 3x3");
    check_pixel(300 + 9,  90 + 9,   12'hf22, "bomb sprite still drawn");
    // On the floor the blast centre is the bomb's own cell: rows 18-19.
    ghost_y = 5'd19;
    board = 600'd0;
    check_pixel(300 + 1,  430 + 10, 12'hf22, "bomb ghost on the floor: (4,19)");
    check_pixel(300 + 1,  410 + 10, 12'hf22, "bomb ghost on the floor: (4,18)");
    check_pixel(300 + 1,  390 + 10, 12'h013, "bomb ghost on the floor: (4,17) outside");
    bomb_active = 1'b0;
    piece_type = 3'd0; ghost_valid = 1'b0;
    board = 600'd0;

    // --------------------------------------------------
    // P5 line clear animation (#60, mockup p5 style B): the cells of an
    // animating row vanish from the middle out; at step k the columns with
    // ring < k are empty (ring 0 = columns 4,5 ... ring 4 = columns 0,9).
    // --------------------------------------------------
    game_state = `S_CLEAR;
    for (i = 0; i < 10; i = i + 1) board[(19*10 + i)*3 +: 3] = 3'd2;
    board[(18*10 + 4)*3 +: 3] = 3'd2;
    anim_rows = 20'h80000;
    anim_step = 3'd0;
    check_pixel(300 + 10, 430 + 10, 12'hfc1, "clear step 0: row still full");
    anim_step = 3'd1;
    check_pixel(300 + 10, 430 + 10, 12'h013, "clear step 1: column 4 gone");
    check_pixel(320 + 10, 430 + 10, 12'h013, "clear step 1: column 5 gone");
    check_pixel(280 + 10, 430 + 10, 12'hfc1, "clear step 1: column 3 still there");
    check_pixel(340 + 10, 430 + 10, 12'hfc1, "clear step 1: column 6 still there");
    anim_step = 3'd3;
    check_pixel(260 + 10, 430 + 10, 12'h013, "clear step 3: column 2 gone");
    check_pixel(360 + 10, 430 + 10, 12'h013, "clear step 3: column 7 gone");
    check_pixel(220 + 10, 430 + 10, 12'hfc1, "clear step 3: column 0 still there");
    check_pixel(400 + 10, 430 + 10, 12'hfc1, "clear step 3: column 9 still there");
    anim_step = 3'd5;
    check_pixel(220 + 10, 430 + 10, 12'h013, "clear step 5: column 0 gone");
    check_pixel(400 + 10, 430 + 10, 12'h013, "clear step 5: column 9 gone");
    anim_step = 3'd7;
    check_pixel(300 + 10, 410 + 10, 12'hfc1, "clear: a row that is not animating stays");
    anim_rows = 20'd0;
    check_pixel(300 + 10, 430 + 10, 12'hfc1, "no animation: the full row is drawn");
    board = 600'd0;
    game_state = `S_FALL;

    `TB_FINISH("tb_vga_renderer")
  end
endmodule
