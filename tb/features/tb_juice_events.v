// tb_juice_events.v — self-checking testbench for juice_events (line-clear banner, #112)
// Contract: print exactly one `TB_PASS tb_juice_events` at the end, or `TB_FAIL tb_juice_events: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"

module tb_juice_events;
  reg        clk = 0;
  reg        rst = 1;
  reg        clear_done = 0;
  reg  [2:0] lines_cleared = 0;
  reg        piece_clear = 0;
  reg  [3:0] combo = 0;
  reg  [3:0] level = 4'd1;
  wire       banner_on;
  wire [1:0] banner_big;
  wire [15:0] banner_pts;
  wire [3:0] banner_combo;
  wire [3:0] banner_level;
  integer errors = 0;
  integer k;

  juice_events #(.BANNER_CLKS(100)) dut (
    .clk(clk), .rst(rst), .clear_done(clear_done), .lines_cleared(lines_cleared),
    .piece_clear(piece_clear), .combo(combo), .level(level),
    .banner_on(banner_on), .banner_big(banner_big), .banner_pts(banner_pts),
    .banner_combo(banner_combo), .banner_level(banner_level)
  );

  always #5 clk = ~clk;

  // One clear like score_combo sees it: clear_done for one clock; combo and
  // level take their new values on the same edge (registered in score_combo).
  task clear;
    input [2:0] n;
    input       piece;
    input [3:0] new_combo;
    input [3:0] new_level;
    begin
      @(negedge clk); clear_done = 1; lines_cleared = n; piece_clear = piece;
      @(negedge clk); clear_done = 0; lines_cleared = 0; piece_clear = 0;
      combo = new_combo; level = new_level;
      repeat (3) @(negedge clk);
    end
  endtask

  initial begin
    repeat (3) @(negedge clk);
    rst = 0;
    repeat (2) @(negedge clk);
    `CHECK(!banner_on, "reset: no banner")

    // TETRIS as combo 3 with a level up: +950, COMBO X3, LEVEL UP 04 (mockup 3).
    clear(3'd4, 1'b1, 4'd3, 4'd4);
    `CHECK(banner_on && banner_big == 2'd3, "TETRIS banner")
    `CHECK(banner_pts == 16'h0950, "TETRIS combo 3 = 800 + 150 = 950")
    `CHECK(banner_combo == 4'd3, "combo line shows X3")
    `CHECK(banner_level == 4'd4, "level line shows LEVEL UP 04")

    // The banner stays for BANNER_CLKS, then goes.
    repeat (80) @(negedge clk);
    `CHECK(banner_on, "banner still on before BANNER_CLKS")
    repeat (30) @(negedge clk);
    `CHECK(!banner_on, "banner off after BANNER_CLKS")

    // Single line, first clear (combo 1), no level up: nothing to show.
    clear(3'd1, 1'b1, 4'd1, 4'd4);
    `CHECK(!banner_on, "single clear with combo 1 shows no banner")

    // Single line as combo 2: no big word, +200, COMBO X2.
    clear(3'd1, 1'b1, 4'd2, 4'd4);
    `CHECK(banner_on && banner_big == 2'd0, "combo single: no big word")
    `CHECK(banner_pts == 16'h0200 && banner_combo == 4'd2 && banner_level == 4'd0,
           "combo single: +200, COMBO X2, no level line")

    // A new clear replaces the banner and restarts its time.
    repeat (60) @(negedge clk);
    clear(3'd2, 1'b1, 4'd3, 4'd4);
    `CHECK(banner_big == 2'd1 && banner_pts == 16'h0450, "DOUBLE combo 3 = 300 + 150")
    repeat (80) @(negedge clk);
    `CHECK(banner_on, "a new clear restarts the banner time")
    repeat (30) @(negedge clk);

    // TRIPLE combo 15 (cap): 500 + 750 = 1250.
    clear(3'd3, 1'b1, 4'd15, 4'd4);
    `CHECK(banner_big == 2'd2 && banner_pts == 16'h1250 && banner_combo == 4'd15,
           "TRIPLE combo 15 = 1250")
    // TETRIS combo 14: 800 + 700 = 1500.
    clear(3'd4, 1'b1, 4'd14, 4'd4);
    `CHECK(banner_pts == 16'h1500, "TETRIS combo 14 = 1500")
    repeat (110) @(negedge clk);

    // Post-bomb clear (no piece): base points only, no combo line.
    clear(3'd2, 1'b0, 4'd5, 4'd4);
    `CHECK(banner_on && banner_big == 2'd1 && banner_pts == 16'h0300 && banner_combo == 4'd0,
           "bomb pass DOUBLE: +300, no combo line")
    repeat (110) @(negedge clk);

    // Single clear that levels up: +150 (combo 1 earns 50) and LEVEL UP 05 only.
    clear(3'd1, 1'b1, 4'd1, 4'd5);
    `CHECK(banner_on && banner_big == 2'd0 && banner_pts == 16'h0150 && banner_combo == 4'd0 &&
           banner_level == 4'd5, "single clear (combo 1) with level up: 100 + 50 = +150, LEVEL UP 05")

    // A level change without a clear (START LEVEL in the menu) shows nothing.
    repeat (110) @(negedge clk);
    level = 4'd9;
    repeat (5) @(negedge clk);
    `CHECK(!banner_on, "level change without a clear shows no banner")

    // Game reset clears the banner.
    clear(3'd4, 1'b1, 4'd1, 4'd9);
    `CHECK(banner_on, "banner on before reset")
    @(negedge clk) rst = 1; @(negedge clk) rst = 0;
    `CHECK(!banner_on, "game reset clears the banner")

    `TB_FINISH("tb_juice_events")
  end
endmodule
