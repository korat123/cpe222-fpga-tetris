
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
  // Line-clear banner (#112)
  reg banner_on = 0;
  reg [1:0] banner_big = 0;
  reg [15:0] banner_pts = 0;
  reg [3:0] banner_combo = 0, banner_level = 0;
  // SETTINGS (#111)
  reg settings = 0;
  reg [3:0] set_row = 0;
  reg [3:0] set_level = 4'd1;
  reg set_bag = 1, set_ghost = 1, set_demo = 0, set_cb = 0;
  reg [1:0] set_chaos = 2'd1;
  reg [2:0] set_sfx = 3'd3;
  reg [2:0] set_music = 3'd4;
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

  vga_renderer #(.FLASH_CLKS(40), .MENU_BG_EN(0)) dut (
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
    .banner_on(banner_on),
    .banner_big(banner_big),
    .banner_pts(banner_pts),
    .banner_combo(banner_combo),
    .banner_level(banner_level),
    .settings(settings),
    .set_row(set_row),
    .set_level(set_level),
    .set_bag(set_bag),
    .set_chaos(set_chaos),
    .set_ghost(set_ghost),
    .set_demo(set_demo),
    .set_sfx(set_sfx),
    .set_music(set_music),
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
  // Second renderer with the menu background on (#112 B5); the main dut has it
  // off so the menu checks above see a plain background.
  wire [3:0] bg_r, bg_g, bg_b;
  vga_renderer #(.FLASH_CLKS(40)) dut_bg (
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
    .banner_on(banner_on),
    .banner_big(banner_big),
    .banner_pts(banner_pts),
    .banner_combo(banner_combo),
    .banner_level(banner_level),
    .settings(settings),
    .set_row(set_row),
    .set_level(set_level),
    .set_bag(set_bag),
    .set_chaos(set_chaos),
    .set_ghost(set_ghost),
    .set_demo(set_demo),
    .set_sfx(set_sfx),
    .set_music(set_music),
    .set_cb(set_cb),
    .high_bcd(high_bcd),
    .new_record(new_record),
    .ghost_y(ghost_y),
    .ghost_valid(ghost_valid),
    .anim_rows(anim_rows),
    .anim_step(anim_step),
    .no_charge_show(no_charge_show),
    .quit(quit),

    .vga_r(bg_r),
    .vga_g(bg_g),
    .vga_b(bg_b)
  );

  // Third renderer with the line-clear burst (#60 round 2).
  wire [3:0] bu_r, bu_g, bu_b;
  vga_renderer #(.FLASH_CLKS(40), .MENU_BG_EN(0), .CLEAR_BURST(1)) dut_bu (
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
    .banner_on(banner_on),
    .banner_big(banner_big),
    .banner_pts(banner_pts),
    .banner_combo(banner_combo),
    .banner_level(banner_level),
    .settings(settings),
    .set_row(set_row),
    .set_level(set_level),
    .set_bag(set_bag),
    .set_chaos(set_chaos),
    .set_ghost(set_ghost),
    .set_demo(set_demo),
    .set_sfx(set_sfx),
    .set_music(set_music),
    .set_cb(set_cb),
    .high_bcd(high_bcd),
    .new_record(new_record),
    .ghost_y(ghost_y),
    .ghost_valid(ghost_valid),
    .anim_rows(anim_rows),
    .anim_step(anim_step),
    .no_charge_show(no_charge_show),
    .quit(quit),

    .vga_r(bu_r),
    .vga_g(bu_g),
    .vga_b(bu_b)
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
      repeat (5) @(posedge clk);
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
      // The renderer has a 5-clock latency (S0 shake register + 4 stages); pixel
      // coordinates hold for 4 clocks on the board, so wait 5 clocks here.
      repeat (5) @(posedge clk);
      #1;
      `CHECK({vga_r, vga_g, vga_b} === expected, message)
    end
  endtask

  task check_bu;
    input integer x;
    input integer y;
    input [11:0] expected;
    input [8*80-1:0] message;
    begin
      pixel_x = x;
      pixel_y = y;
      repeat (5) @(posedge clk);
      #1;
      `CHECK({bu_r, bu_g, bu_b} === expected, message)
      if ({bu_r, bu_g, bu_b} !== expected) $display("  %0s: got %h", message, {bu_r, bu_g, bu_b});
    end
  endtask
  integer bu_n2, bu_n7, bx_i, by_i;
  // HUD H1: count pixels of one colour in a box (every x, every 2nd y).
  integer ink_n, ink_x, ink_y;
  task count_ink;
    input integer x0;
    input integer y0;
    input integer x1;
    input integer y1;
    input [11:0] colour;
    begin
      ink_n = 0;
      for (ink_y = y0; ink_y < y1; ink_y = ink_y + 2)
        for (ink_x = x0; ink_x < x1; ink_x = ink_x + 1) begin
          read_pixel(ink_x, ink_y);
          if (pc === colour) ink_n = ink_n + 1;
        end
    end
  endtask
  task count_sparks;
    output integer n;
    begin
      n = 0;
      for (by_i = 0; by_i < 5; by_i = by_i + 1)
        for (bx_i = 0; bx_i < 50; bx_i = bx_i + 1) begin
          pixel_x = 220 + bx_i*4 + 1; pixel_y = 430 + by_i*4 + 1;
          repeat (5) @(posedge clk); #1;
          if ({bu_r, bu_g, bu_b} == 12'hfff || {bu_r, bu_g, bu_b} == 12'hfc1) n = n + 1;
        end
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
    check_pixel(517,      13*16, 12'hfff, "H1 level tens 0 (col 32, row 13)");
    check_pixel(533,      13*16, 12'hfff, "H1 level ones 9");
    check_pixel(511,      16*16, 12'hfff, "H1 lines hundreds 1 (row 16)");
    check_pixel(539,      16*16, 12'hfff, "H1 lines ones 3");
    check_pixel(537,      19*16, 12'hfff, "H1 combo ones 4 (row 19)");
    check_pixel(491,      12*16, 12'h8ab, "H1 LEVEL label (col 31, row 12)");

    // Power-up hints: 2 of 5 charges, BOMB selected.
    charges = 4'd2;
    select_level = 1'b0;
    check_pixel( 75,       5*16,      12'hfc1, "H1 charge slot 1 filled (row 5, x 75)");
    check_pixel(107,       5*16,      12'h346, "H1 charge slot 3 empty outline");
    check_pixel(111,       5*16 + 4,  12'h012, "H1 charge slot 3 empty inside");
    check_pixel( 1*16 + 2,  8*16,      12'hfff, "arrow points at BOMB");
    // Ready (mockup 3b-A, 2026-12-09): READY next to the charges, BOMB in
    // rainbow letters, FREEZE and Y in ice blue, X white.
    check_pixel( 75,       6*16,      12'hfc1, "H1 READY under the charges (row 6)");
    check_pixel( 2*16,      8*16,      12'hf22, "ready BOMB letter B red");
    check_pixel( 3*16 + 2,  8*16,      12'hf81, "ready BOMB letter O orange");
    check_pixel( 4*16,      8*16,      12'hfe2, "ready BOMB letter M yellow");
    check_pixel( 5*16,      8*16,      12'h2d4, "ready BOMB letter B green");
    check_pixel( 2*16,      9*16,      12'h8ef, "ready FREEZE ice blue");
    check_pixel( 9*16,      8*16,      12'hfff, "controller key X white");
    check_pixel( 9*16,      9*16,      12'h8ef, "controller key Y ice blue");
    count_ink(0, 96, 216, 112, 12'h8ab); `CHECK(ink_n == 0, "H1 no earn hint while charges > 0")
    check_pixel( 2*16 + 2, 10*16,      12'h012, "no SW1 SELECT line any more");
    select_level = 1'b1;
    check_pixel( 1*16 + 2,  9*16,      12'hfff, "arrow points at FREEZE");
    check_pixel( 1*16 + 2,  8*16,      12'h012, "no arrow at BOMB");
    check_pixel( 2*16,      8*16,      12'hf22, "BOMB keeps its ready colour when not selected");
    charges = 4'd0;
    check_pixel( 13,       6*16,      12'h8ab, "H1 earn hint CLEAR 5 LINES on row 6 when no charge");
    count_ink(0, 96, 216, 112, 12'hfc1); `CHECK(ink_n == 0, "H1 no READY without a charge")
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
    check_pixel( 13,       6*16,      12'h8ab, "H1 earn hint still shown above the box");
    no_charge_show = 1'b0;
    check_pixel(32,        128,        12'h8ab, "BOMB back after NO CHARGE");

    // FREEZE active with 4 s left.
    freeze_active = 1'b1;
    freeze_remaining = 3'd4;
    check_pixel( 35,      10*16,      12'h8ef, "H1 FREEZE active label (row 10)");
    check_pixel(153,      10*16,      12'h8ef, "H1 FREEZE seconds 4");
    check_pixel(165,      10*16,      12'h012, "H1 space between FREEZE digit and S");
    check_pixel(181,      10*16,      12'h8ef, "H1 FREEZE S after a space");
    freeze_active = 1'b0;
    check_pixel( 35,      10*16,      12'h012, "FREEZE label hidden when inactive");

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
      check_pixel(495,       120,        12'hbef, "freeze NEXT frame white-blue");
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

    // FREEZE ending (#112): in the last 2 s the FREEZE label and the whole
    // freeze look blink (8 frames on, 8 off); before that they stay on.
    begin : freeze_end
      integer k;
      freeze_active = 1'b1;
      freeze_remaining = 3'd3;
      for (k = 0; k < 40 && dut.frame_q[4:3] != 2'b11; k = k + 1) begin read_pixel(5, 0); read_pixel(5, 5); end
      check_pixel( 35,      10*16,      12'h8ef, "3 s left: FREEZE label does not blink");
      freeze_remaining = 3'd2;
      check_pixel( 35,      10*16,      12'h012, "2 s left, off phase: FREEZE label hidden");
      check_pixel(218,       100,        12'h79b, "2 s left, off phase: normal frame");
      // H1 e2e: 16 frames on / 16 off (~1.9 Hz, under the 3 Hz flash limit); with
      // frame_q[4:3] = 01 the old 8-frame blink would be off, the new one is on.
      for (k = 0; k < 40 && dut.frame_q[4:3] != 2'b01; k = k + 1) begin read_pixel(5, 0); read_pixel(5, 5); end
      check_pixel( 35,      10*16,      12'h8ef, "2 s left, on phase: FREEZE label shown");
      check_pixel(218,       100,        12'hbef, "2 s left, on phase: freeze frame");
      freeze_active = 1'b0;
      freeze_remaining = 3'd0;
    end

    // CHAOS (HUD H1): label row 12 left, big seconds on big row 7 (y 224..255).
    chaos_countdown = 5'd12;
    count_ink(  0, 192, 216, 208, 12'h8ab);  `CHECK(ink_n > 0, "H1 CHAOS IN label dim")
    count_ink( 40, 224, 190, 256, 12'hfff);  `CHECK(ink_n > 0, "H1 countdown 12 S big white")
    chaos_reverse = 1'b1;
    chaos_remaining = 3'd3;
    count_ink(  0, 192, 216, 208, 12'hf81);  `CHECK(ink_n > 0, "H1 CHAOS REVERSE label orange while active")
    count_ink( 40, 224, 190, 256, 12'hf81);  `CHECK(ink_n > 0, "H1 seconds left 3 big orange")
    chaos_reverse = 1'b0;
    chaos_fast = 1'b1;
    count_ink(  0, 192, 216, 208, 12'hf81);  `CHECK(ink_n > 0, "H1 CHAOS FAST label orange")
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
    check_pixel(495,       120,        12'hf60, "chaos NEXT frame orange");
    chaos_fast = 1'b0;
    check_pixel(5,         470,        12'h012, "normal background again after chaos");
    check_pixel(218,       100,        12'h79b, "normal frame again after chaos");

    // Next piece box: T at rotation 0 -> cell (1,0) filled, (0,0) empty.
    // A4: the next piece is centred in the 64 px box: T/S/Z/J/L move (+8, +16),
    // O (0, +16), I (0, +8).
    next_type = 3'd3;
    check_pixel(528,          112,     12'ha5f, "next T top cell, centred");
    check_pixel(512,           96,     12'h013, "next T: old top-cell spot is empty");
    check_pixel(520,          112,     12'h013, "next cell gap moves with the piece");
    check_pixel(508,          128,     12'ha5f, "next T bottom-left cell");
    check_pixel(499,          128,     12'h013, "next T: left of the shifted piece is empty");
    check_pixel(495,          120,     12'h79b, "next box frame");
    next_type = 3'd1;
    check_pixel(504,          120,     12'h2de, "next I centred on row y 128..143");
    check_pixel(504,          106,     12'h013, "next I: old row is empty");
    next_type = 3'd2;
    check_pixel(532,          124,     12'hfc1, "next O centred");
    check_pixel(528,           96,     12'h013, "next O: old top row is empty");
    next_type = 3'd0;
    check_pixel(496 + 16 + 8,  88 + 8, 12'h013, "next box empty with no next piece");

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
    check_pixel(495,       120,        12'h012, "menu hides the next box");
    check_pixel(8*16 + 2,  1*16,       12'h012, "menu hides the SCORE line");
    // A1: every line centred on x 320 by its ink.
    high_bcd = 24'h031200;
    check_pixel(170,       129,        12'hfc1, "CHAOTETRIS title C at 4x, starts at x 166");
    check_pixel(166,       129,        12'h012, "title C left column is blank");
    check_pixel(235,       176,        12'h8ab, "HIGH under the title, starts at x 235");
    check_pixel(331,       176,        12'h8ab, "HIGH digit 3 of 031200 at x 331");
    check_pixel(197,       432,        12'h346, "footer CPE222 starts at x 195");
    check_pixel(315,       70,         12'h012, "no T icon above the title (#112)");
    check_pixel(295,       90,         12'h012, "no T icon bottom row");
    check_pixel(229,       240,        12'hfff, "arrow on START GAME (x 227)");
    check_pixel(245,       240,        12'hfff, "START GAME white, starts at x 243");
    check_pixel(291,       272,        12'h8ab, "SETTINGS grey under START GAME, T at x 291");
    check_pixel(245,       272,        12'h012, "no arrow on SETTINGS");
    check_pixel(293,       304,        12'h8ab, "QUIT grey on the third line, starts at x 291");
    check_pixel(277,       304,        12'h012, "no arrow on QUIT");
    // #113 hint, 28 chars centred: UP/DOWN MOVE  A/ENTER SELECT, cols 6..33 from x 99
    check_pixel(99,        400,        12'h8ab, "hint UP/DOWN MOVE: U at x 99");
    check_pixel(325,       400,        12'h8ab, "hint A/ENTER SELECT: A top at x 325 (col 20)");
    check_pixel(323,       400,        12'h012, "hint: A top-left corner empty");
    check_pixel(531,       400,        12'h8ab, "hint: last T of SELECT at x 531");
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

    // Menu background (#112 B5): dim pieces fall slowly behind the menu text.
    // dut_bg differs from dut only where a piece is, and only on plain background.
    menu_sel = 2'd0;
    begin : menu_bg
      integer x, y, diff, bad, fx, fy, k;
      reg [11:0] pb;
      diff = 0; bad = 0; fx = -1; fy = -1;
      for (y = 2; y < 478; y = y + 3)
        for (x = 1; x < 640; x = x + 6) begin
          read_pixel(x, y); pb = {bg_r, bg_g, bg_b};
          if (pb != pc) begin
            diff = diff + 1;
            if (pc != 12'h012 || pb[11:8] > 4'd4 || pb[7:4] > 4'd5 || pb[3:0] > 4'd6) bad = bad + 1;
          end
        end
      `CHECK(diff > 40, "menu background: dim pieces drawn")
      `CHECK(bad == 0, "menu background: only on plain background, colours at 25 percent")
      // A top edge of a piece cell: pixel above plain, pixel itself a piece.
      for (y = 40; y < 400 && fx < 0; y = y + 1)
        for (x = 1; x < 640 && fx < 0; x = x + 4) begin
          read_pixel(x, y - 1); pb = {bg_r, bg_g, bg_b};
          if (pb == 12'h012 && pc == 12'h012) begin
            read_pixel(x, y); pb = {bg_r, bg_g, bg_b};
            if (pb != 12'h012 && pc == 12'h012) begin
              read_pixel(x, y + 1);
              if ({bg_r, bg_g, bg_b} == pb && pc == 12'h012) begin fx = x; fy = y; end
            end
          end
        end
      `CHECK(fx >= 0, "menu background: found the top edge of a piece")
      for (k = 0; k < 2; k = k + 1) begin read_pixel(5, 0); read_pixel(5, 5); end
      read_pixel(fx, fy);     `CHECK({bg_r, bg_g, bg_b} == 12'h012, "two frames later the edge moved off")
      read_pixel(fx, fy + 1); `CHECK({bg_r, bg_g, bg_b} == pb, "two frames later the piece is 1 px lower")
      read_pixel(fx | 15, fy + 1); `CHECK({bg_r, bg_g, bg_b} == 12'h012, "1 px gap on the right of each 16 px cell")
      // Not in game or on SETTINGS.
      diff = 0;
      game_state = `S_FALL;
      for (y = 2; y < 478; y = y + 7)
        for (x = 1; x < 640; x = x + 9) begin read_pixel(x, y); if ({bg_r, bg_g, bg_b} != pc) diff = diff + 1; end
      game_state = `S_START_MENU; settings = 1'b1;
      for (y = 2; y < 478; y = y + 7)
        for (x = 1; x < 640; x = x + 9) begin read_pixel(x, y); if ({bg_r, bg_g, bg_b} != pc) diff = diff + 1; end
      settings = 1'b0;
      `CHECK(diff == 0, "no menu background in game or on SETTINGS")
    end

    // SETTINGS screen (#111, mockup c1): title, 8 rows (label left, value
    // right), a bar behind the selected row, button hints and a help line.
    settings = 1'b1;
    set_row = 4'd2;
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
    // #113: 9 rows, SOUND split into SFX (row 5) and MUSIC (row 6), COLOURS row 7, BACK row 8
    check_pixel(147,       256,        12'h8ab, "row 5 label SFX: F at x 147");
    check_pixel(471,       262,        12'h8ab, "SFX 3: third square (x 467) filled");
    check_pixel(487,       262,        12'h012, "SFX 3: fourth square (x 483) empty inside");
    check_pixel(483,       256,        12'h346, "SFX 3: empty square outline in the slot colour");
    check_pixel(131,       288,        12'h8ab, "row 6 label MUSIC: M at x 131");
    check_pixel(487,       294,        12'h8ab, "MUSIC 4: fourth square (x 483) filled");
    check_pixel(503,       294,        12'h012, "MUSIC 4: fifth square (x 499) empty inside");
    check_pixel(419,       320,        12'h8ab, "row 7 COLOURS value NORMAL starts at x 419");
    check_pixel(131,       352,        12'h8ab, "row 8 BACK on text row 22, B at x 131");
    // #113 hint, 27 chars centred: UP/DOWN ROW  A/ENTER CHANGE, cols 7..33 from x 107
    check_pixel(107,       400,        12'h8ab, "hint UP/DOWN ROW: U at x 107");
    check_pixel(317,       400,        12'h8ab, "hint A/ENTER CHANGE: A top at x 317 (col 20)");
    check_pixel(523,       400,        12'h8ab, "hint: last E of CHANGE at x 523");
    check_pixel(99,        432,        12'h346, "help line for CHAOS starts at x 99");
    set_row = 4'd5;
    check_pixel(165,       432,        12'h346, "help line SOUND EFFECTS VOLUME: S at x 163");
    set_row = 4'd6;
    check_pixel(115,       432,        12'h346, "help line MUSIC VOLUME - 3 S PREVIEW starts at x 115");
    check_pixel(487,       294,        12'hfc1, "selected MUSIC squares gold");
    set_row = 4'd8;
    check_pixel(101,       352,        12'hfff, "arrow on BACK (row 8)");
    check_pixel(125,       348,        12'h124, "bar behind BACK (y 346..371)");
    check_pixel(155,       432,        12'h346, "help line for BACK starts at x 155");
    check_pixel(99,        432,        12'h012, "help line changes with the row");
    set_row = 4'd0;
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
    check_pixel(491,       240,        12'h8ab, "right HUD LINES not covered by the box");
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

    // Line-clear banner (#112, mockup side.html L): beside the board on the left,
    // never over it. Big word 4x at y 288 (x 22..213); small lines centred on
    // x 112, stacked with no gaps: +points, COMBO, LEVEL UP (only those present),
    // from text row 21 under a big word, else from row 18.
    board = 600'd0;
    game_state = `S_FALL;
    piece_type = 3'd2; piece_rot = 2'd0; piece_x = 5'd4; piece_y = 5'd8;
    banner_on = 1'b1; banner_big = 2'd3; banner_pts = 16'h0950; banner_combo = 4'd3; banner_level = 4'd5;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    check_pixel(23,        289,        12'hfc1, "banner TETRIS 4x on the left, T starts at x 22");
    check_pixel(85,        342,        12'hfff, "+950 on row 21: + at x 83");
    check_pixel(53,        368,        12'hf3c, "COMBO X3 on row 23, C ink at x 53");
    check_pixel(27,        400,        12'hfc1, "LEVEL UP 05 on row 25, L at x 27");
    check_pixel(305,       180,        12'h013, "board middle stays clear (empty cell)");
    check_pixel(305,       240,        12'h013, "board stays clear lower too");
    check_pixel(325,       225,        12'hfc1, "falling piece drawn normally");
    banner_combo = 4'd0;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    check_pixel(27,        368,        12'hfc1, "no combo: LEVEL UP moves up to row 23");
    check_pixel(27,        400,        12'h012, "no combo: row 25 empty");
    banner_level = 4'd0;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    check_pixel(27,        368,        12'h012, "points only: row 23 empty");
    banner_big = 2'd0; banner_pts = 16'h0200; banner_combo = 4'd2;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    check_pixel(23,        289,        12'h012, "no big word for a single clear");
    check_pixel(85,        294,        12'hfff, "no big word: +200 moves up to row 18");
    check_pixel(53,        320,        12'hf3c, "no big word: COMBO X2 on row 20");
    check_pixel(53,        368,        12'h012, "no big word: nothing on row 23");
    banner_combo = 4'd0; banner_pts = 16'h0150; banner_level = 4'd5;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    check_pixel(27,        320,        12'hfc1, "level up only: LEVEL UP on row 20");
    check_pixel(27,        352,        12'h012, "level up only: nothing on row 22");
    banner_big = 2'd2; banner_pts = 16'h1250; banner_combo = 4'd12; banner_level = 4'd0;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    check_pixel(77,        342,        12'hfff, "+1250 (5 chars): + at x 75");
    check_pixel(45,        368,        12'hf3c, "COMBO X12 (9 chars): C ink at x 45");
    banner_big = 2'd1;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    check_pixel(23,        289,        12'hfc1, "DOUBLE: D starts at x 22");
    banner_on = 1'b0;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    check_pixel(23,        289,        12'h012, "banner off: left side empty");
    check_pixel(45,        368,        12'h012, "banner off: no COMBO line");
    board = 600'd0;

    // CHAOS 3-2-1 (#112, mockup side.html): the last 3 s before an event the board
    // frame turns pink and a big white digit (4x, x 432, y 256) replaces "03 S"
    // under CHAOS IN, with S on row 17. The board stays clear.
    chaos_reverse = 1'b0; chaos_fast = 1'b0;
    chaos_countdown = 5'd3;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    check_pixel(218,       100,        12'hf3c, "countdown: pink board frame");
    check_pixel(305,       180,        12'h013, "countdown: board middle stays clear");
    check_pixel( 71,       225,        12'hf3c, "H1 big digit 3 pink, starts at x 70");
    count_ink(134, 224, 166, 256, 12'hf3c); `CHECK(ink_n > 0, "H1 big S after the digit")
    check_pixel(483,       256,        12'h012, "small 03 S hidden during the countdown");
    chaos_countdown = 5'd1;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    check_pixel( 79,       225,        12'hf3c, "H1 big digit 1 (stem at x 78)");
    banner_on = 1'b1; banner_big = 2'd3; banner_pts = 16'h0800; banner_combo = 4'd0; banner_level = 4'd0;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    check_pixel(23,        289,        12'hfc1, "banner and countdown show together");
    check_pixel( 79,       225,        12'hf3c, "countdown digit still shown with a banner");
    banner_on = 1'b0;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    chaos_countdown = 5'd4;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    check_pixel(218,       100,        12'h79b, "4 s before: no countdown yet");
    count_ink(40, 224, 190, 256, 12'hf3c); `CHECK(ink_n == 0, "H1 4 s before: white, not pink")
    chaos_countdown = 5'd3; chaos_reverse = 1'b1;
    read_pixel(5, 5);   // banner line rows are registered: let them settle
    count_ink(40, 224, 190, 256, 12'hf81); `CHECK(ink_n > 0, "H1 chaos running: big seconds left orange")
    chaos_reverse = 1'b0; chaos_countdown = 5'd12;
    read_pixel(5, 5);   // banner line rows are registered: let them settle

    // DANGER (#112, mockup b8): a locked cell in rows 0-3 turns the board frame
    // red and tints the empty cells of rows 0-3.
    board[(3*10 + 7)*3 +: 3] = 3'd4;
    check_pixel(218,       300,        12'hf22, "danger: red board frame");
    check_pixel(305,       61,         12'h302, "danger: empty cell in row 0 tinted red");
    check_pixel(305,       121,        12'h302, "danger: empty cell in row 3 tinted red");
    check_pixel(305,       141,        12'h013, "danger: row 4 not tinted");
    check_pixel(361,       121,        12'h2c5, "danger: the locked cell keeps its colour");
    board[(3*10 + 7)*3 +: 3] = 3'd0;
    board[(4*10 + 7)*3 +: 3] = 3'd4;
    check_pixel(218,       300,        12'h79b, "a cell in row 4 is not danger");
    board = 600'd0;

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

    // --------------------------------------------------
    // #60 round 2 burst (dut_bu, CLEAR_BURST=1): the rows are already gone; the effect plays
    // on the screen rows in anim_rows: white at steps 0-1, sparkles after; frame glow for 2+
    // lines; screen shake (4 px for 4 lines) that stops while paused.
    // --------------------------------------------------
    board = 600'd0;
    board[(18*10 + 4)*3 +: 3] = 3'd2;
    anim_rows = 20'h80000; anim_step = 3'd0;
    check_bu(300 + 10, 430 + 10, 12'hfff, "burst step 0: the row is white");
    check_bu(300 + 19, 430 + 10, 12'hfff, "burst step 0: the grid gap is white too");
    check_bu(300 + 10, 410 + 10, 12'hfc1, "burst: a row that is not in anim_rows keeps its block");
    paused = 1;
    check_bu(218, 100, 12'h79b, "burst, 1 line: no frame glow");
    anim_step = 3'd2; count_sparks(bu_n2);
    anim_step = 3'd7; count_sparks(bu_n7);
    `CHECK(bu_n2 > 150 && bu_n7 < bu_n2 / 4 && bu_n7 > 0, "burst: sparkles thin out from step 2 to step 7")
    $display("  sparkles: step 2 = %0d / 250, step 7 = %0d / 250", bu_n2, bu_n7);
    anim_rows = 20'h30000; anim_step = 3'd0;
    check_bu(218, 100, 12'h2de, "burst, 2 lines: cyan frame glow");
    anim_rows = 20'hf0000;
    check_bu(218, 100, 12'hfc1, "burst, TETRIS: gold frame glow");
    check_bu(222, 100, 12'h013, "paused: no screen shake");
    anim_step = 3'd6;
    check_bu(218, 100, 12'h79b, "burst: the glow ends at step 6");
    paused = 0;
    anim_step = 3'd0;
    check_bu(222, 100, 12'hfc1, "TETRIS step 0: the picture moves 4 px right");
    check_bu(218, 100, 12'h012, "TETRIS step 0: background left of the moved frame");
    anim_step = 3'd1;
    check_bu(214, 100, 12'hfc1, "TETRIS step 1: the picture moves 4 px left");
    anim_rows = 20'h80000; anim_step = 3'd0;
    repeat (2) @(posedge clk);                    // the line count is registered
    check_bu(219, 100, 12'h79b, "1 line step 0: 1 px shake");
    check_bu(220, 100, 12'h79b, "1 line step 0: the frame edge moves 1 px right");
    anim_rows = 20'd0;
    check_bu(218, 100, 12'h79b, "no burst: frame in place");
    `CHECK({vga_r, vga_g, vga_b} !== 12'hxxx, "main dut still drives RGB")
    board = 600'd0;

    // ---- HUD H1 (#112, mockup round 5): left = power-ups, CHAOS big + bar,
    // banner or key hints; right = NEXT on top, then LEVEL / LINES / COMBO / HIGH.
    anim_rows = 20'd0; board = 600'd0; game_state = `S_FALL; paused = 0;
    chaos_reverse = 0; chaos_fast = 0; chaos_remaining = 0; banner_on = 0;
    freeze_active = 0; no_charge_show = 0; next_type = 3'd0;
    level = 4'd4; lines = 8'd30; combo = 4'd3; high_bcd = 24'h031200; charges = 4'd2;
    chaos_countdown = 5'd30;
    repeat (4) @(posedge clk);
    count_ink(470, 192, 590, 208, 12'h8ab);  `CHECK(ink_n > 0, "H1: LEVEL label right, row 12")
    count_ink(480, 208, 580, 224, 12'hfff);  `CHECK(ink_n > 0, "H1: level value row 13")
    count_ink(470, 240, 590, 256, 12'h8ab);  `CHECK(ink_n > 0, "H1: LINES label row 15")
    count_ink(470, 288, 590, 304, 12'h8ab);  `CHECK(ink_n > 0, "H1: COMBO label row 18")
    count_ink(470, 336, 590, 352, 12'h8ab);  `CHECK(ink_n > 0, "H1: HIGH label row 21")
    count_ink(460, 352, 600, 368, 12'hfff);  `CHECK(ink_n > 0, "H1: high score value row 22")
    count_ink(470,  64, 590,  80, 12'h8ab);  `CHECK(ink_n > 0, "H1: NEXT label row 4")
    count_ink(424,  80, 470, 112, 12'h8ab);  `CHECK(ink_n == 0, "H1: no LEVEL at the old x 432")
    check_pixel(494, 120, 12'h79b, "H1: NEXT box frame at x 494");
    check_pixel(552, 120, 12'h013, "H1: inside the NEXT box at the old frame x");
    count_ink( 40,  64, 190,  80, 12'h8ab);  `CHECK(ink_n > 0, "H1: POWER label row 4")
    count_ink( 60,  80, 170,  96, 12'hfc1);  `CHECK(ink_n > 0, "H1: charge slots row 5")
    count_ink( 60,  96, 170, 112, 12'hfc1);  `CHECK(ink_n > 0, "H1: READY row 6")
    charges = 4'd0;
    count_ink(  0,  96, 216, 112, 12'h8ab);  `CHECK(ink_n > 0, "H1: CLEAR 5 LINES row 6")
    count_ink(  0, 208, 216, 224, 12'h8ab);  `CHECK(ink_n == 0, "H1: no old earn hint row 13 left")
    charges = 4'd2;
    freeze_active = 1; freeze_remaining = 3'd4;
    count_ink(  0, 160, 216, 176, 12'h8ef);  `CHECK(ink_n > 0, "H1: FREEZE 4 S row 10")
    count_ink(  0, 240, 216, 272, 12'h8ef);  `CHECK(ink_n == 0, "H1: no FREEZE at old rows 15-16")
    freeze_active = 0;
    count_ink(  0, 160, 216, 176, 12'h8ef);  `CHECK(ink_n == 0, "H1: FREEZE line only while active")
    // CHAOS: label row 12 left, big seconds B7 (y 224..255), bar y 262..267 x 36..187.
    count_ink(  0, 192, 216, 208, 12'h8ab);  `CHECK(ink_n > 0, "H1: CHAOS IN left row 12")
    count_ink( 30, 224, 200, 256, 12'hfff);  `CHECK(ink_n > 0, "H1: big 30 S white")
    count_ink(424, 240, 470, 288, 12'hfff);  `CHECK(ink_n == 0, "H1: no countdown right any more")
    check_pixel( 40, 264, 12'hf3c, "H1: bar fill pink, left end");
    check_pixel(185, 264, 12'hf3c, "H1: bar full at the start of the wait");
    chaos_countdown = 5'd15; repeat (4) @(posedge clk);
    check_pixel( 40, 264, 12'hf3c, "H1: half wait, left end still filled");
    check_pixel(150, 264, 12'h235, "H1: half wait, right part empty");
    check_pixel(100, 264, 12'hf3c, "H1: half wait, ~76 px filled");
    check_pixel( 30, 264, 12'h012, "H1: no bar left of x 36");
    chaos_countdown = 5'd3; repeat (4) @(posedge clk);
    count_ink( 30, 224, 200, 256, 12'hf3c);  `CHECK(ink_n > 0, "H1: 3-2-1 big digit pink")
    count_ink( 30, 224, 200, 256, 12'hfff);  `CHECK(ink_n == 0, "H1: 3-2-1 not white")
    // A new wait of 10 s (HARD level 10) fills the whole bar again.
    chaos_countdown = 5'd10; repeat (4) @(posedge clk);
    check_pixel(185, 264, 12'hf3c, "H1: 10 s wait starts full");
    chaos_countdown = 5'd5; repeat (4) @(posedge clk);
    check_pixel(150, 264, 12'h235, "H1: 10 s wait, half gone");
    check_pixel(100, 264, 12'hf3c, "H1: 10 s wait, half left");
    chaos_countdown = 5'd25; repeat (4) @(posedge clk);
    check_pixel(185, 264, 12'hf3c, "H1: 25 s wait (level 5) starts full");
    chaos_countdown = 5'd1; chaos_reverse = 1; chaos_remaining = 3'd5; repeat (4) @(posedge clk);
    count_ink(  0, 192, 216, 208, 12'hf81);  `CHECK(ink_n > 0, "H1: CHAOS REVERSE orange row 12")
    count_ink( 30, 224, 200, 256, 12'hf81);  `CHECK(ink_n > 0, "H1: big seconds left orange")
    check_pixel(185, 264, 12'hf81, "H1: CHAOS bar orange, full at the event start");
    chaos_remaining = 3'd2; repeat (4) @(posedge clk);
    check_pixel(150, 264, 12'h235, "H1: CHAOS bar shrinks with the time left");
    chaos_reverse = 0; chaos_remaining = 0; chaos_countdown = 5'd30;
    // Key hints rows 25-27 left, hidden while a banner shows.
    count_ink(  0, 400, 216, 416, 12'h8ab);  `CHECK(ink_n > 0, "H1: key hint SPACE DROP row 25")
    count_ink(  0, 416, 216, 432, 12'h8ab);  `CHECK(ink_n > 0, "H1: key hint B BOMB row 26")
    count_ink(  0, 432, 216, 448, 12'h8ab);  `CHECK(ink_n > 0, "H1: key hint F FREEZE row 27")
    count_ink(  0, 384, 216, 400, 12'h8ab);  `CHECK(ink_n == 0, "H1: nothing on row 24 without a banner")
    banner_on = 1; banner_big = 2'd3; banner_pts = 16'h0950; banner_combo = 0; banner_level = 0;
    repeat (4) @(posedge clk);
    count_ink(  0, 416, 216, 448, 12'h8ab);  `CHECK(ink_n == 0, "H1: hints hidden under a banner")
    banner_on = 0; banner_big = 0; banner_pts = 0;
    // H1 e2e (controller is the demo input): hints A ROTATE / B HARD DROP / D-PAD MOVE.
    repeat (4) @(posedge clk);
    check_pixel( 27, 26*16, 12'h8ab, "H1: B of B HARD DROP at x 27 (11 chars, centred)");
    // CHAOS OFF in SETTINGS: CHAOS OFF label only, no seconds, no bar.
    set_chaos = 2'd0; chaos_countdown = 5'd30; repeat (4) @(posedge clk);
    count_ink(  0, 192, 216, 208, 12'h8ab);  `CHECK(ink_n > 0, "H1: CHAOS OFF label row 12")
    count_ink( 30, 224, 200, 256, 12'hfff);  `CHECK(ink_n == 0, "H1: CHAOS OFF: no big seconds")
    count_ink( 30, 262, 200, 268, 12'h235);  `CHECK(ink_n == 0, "H1: CHAOS OFF: no bar track")
    count_ink( 30, 262, 200, 268, 12'hf3c);  `CHECK(ink_n == 0, "H1: CHAOS OFF: no bar fill")
    set_chaos = 2'd1;
    // GAME OVER: the CHAOS group is gone.
    game_state = `S_GAME_OVER; repeat (4) @(posedge clk);
    count_ink(  0, 192, 216, 208, 12'h8ab);  `CHECK(ink_n == 0, "H1: game over: no CHAOS label")
    count_ink( 30, 224, 200, 256, 12'hfff);  `CHECK(ink_n == 0, "H1: game over: no big seconds")
    count_ink( 30, 262, 200, 268, 12'h235);  `CHECK(ink_n == 0, "H1: game over: no bar")
    game_state = `S_FALL;

    `TB_FINISH("tb_vga_renderer")
  end
endmodule
