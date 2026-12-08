// tb_score_combo.v — self-checking testbench for score_combo
// Contract: print exactly one `TB_PASS tb_score_combo` at the end, or `TB_FAIL tb_score_combo: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"

module tb_score_combo;
  reg           clk = 0;
  reg           rst = 0;
  reg           clear_done = 0;
  reg  [2:0]    lines_cleared = 0;
  reg           piece_locked = 0;
  reg           bomb_cell_removed = 0;
  wire [23:0]   score_bcd;
  wire [7:0]    lines;
  wire [3:0]    level;
  wire [3:0]    combo;
  integer errors = 0;

  score_combo dut (
    .clk(clk),
    .rst(rst),
    .clear_done(clear_done),
    .lines_cleared(lines_cleared),
    .piece_locked(piece_locked),
    .bomb_cell_removed(bomb_cell_removed),
    .score_bcd(score_bcd),
    .lines(lines),
    .level(level),
    .combo(combo)
  );

  always #5 clk = ~clk;  // 100 MHz

  // Stimulus is changed on falling edges; sample one following rising edge.
  task step;
    begin @(posedge clk); #1; end
  endtask

  // Match game_fsm/line_clear timing: lock starts the pass, then done reports it.
  task clear_piece;
    input [2:0] count;
    begin
      @(negedge clk); piece_locked = 1;
      step;
      @(negedge clk); piece_locked = 0; lines_cleared = count; clear_done = 1;
      step;
      @(negedge clk); clear_done = 0; lines_cleared = 0;
      step;
    end
  endtask

  // Locking without a clear resets combo but does not score points.
  task lock_without_clear;
    begin
      @(negedge clk); piece_locked = 1; step;
      @(negedge clk); piece_locked = 0; lines_cleared = 0; clear_done = 1; step;
      @(negedge clk); clear_done = 0; step;
    end
  endtask

  initial begin
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_score_combo.vcd"); $dumpvars(0, tb_score_combo); end
    rst = 1; repeat (2) @(posedge clk); @(negedge clk); rst = 0; step;
    `CHECK(score_bcd == 24'h000000 && lines == 0 && level == 1 && combo == 0, "reset initializes score and counters")

    // Check the normal award and bonus based on the updated combo count.
    clear_piece(1);
    `CHECK(score_bcd == 24'h000150 && lines == 1 && combo == 1, "single clear scores 100 plus first combo bonus")
    clear_piece(2);
    `CHECK(score_bcd == 24'h000550 && lines == 3 && combo == 2, "double clear scores 300 plus second combo bonus")
    clear_piece(3);
    `CHECK(score_bcd == 24'h001200 && lines == 6 && combo == 3, "triple clear scores 500 plus third combo bonus")
    clear_piece(4);
    `CHECK(score_bcd == 24'h002200 && lines == 10 && level == 2 && combo == 4, "tetris clear scores 800 plus fourth combo bonus and advances level")

    // Post-bomb clear: count and score rows while leaving combo unchanged.
    @(negedge clk); lines_cleared = 1; clear_done = 1; step;
    @(negedge clk); clear_done = 0; lines_cleared = 0; step;
    `CHECK(score_bcd == 24'h002300 && lines == 11 && combo == 4, "post-bomb clear scores lines without changing combo")

    lock_without_clear;
    `CHECK(combo == 0 && score_bcd == 24'h002300, "locking without clearing resets combo only")
    clear_piece(1);
    `CHECK(score_bcd == 24'h002450 && combo == 1, "combo restarts at one after a no-clear lock")

    // Verify a no-clear lock leaves score and total lines intact.
    lock_without_clear;
    `CHECK(score_bcd == 24'h002450 && lines == 12 && combo == 0, "no-clear lock leaves score and lines unchanged")

    // Bomb scoring counts one pulse per occupied cell removed and leaves lines/combo alone.
    step;
    `CHECK(score_bcd == 24'h002450, "bomb removing zero occupied cells adds no points")
    @(negedge clk); bomb_cell_removed = 1; step;
    @(negedge clk); bomb_cell_removed = 0; step;
    `CHECK(score_bcd == 24'h002451 && lines == 12 && combo == 0,
           "bomb removing one occupied cell adds one point only")
    repeat (3) begin
      @(negedge clk); bomb_cell_removed = 1; step;
      @(negedge clk); bomb_cell_removed = 0; step;
    end
    `CHECK(score_bcd == 24'h002454 && lines == 12 && combo == 0,
           "bomb removing multiple occupied cells scores once per cell")
    `TB_FINISH("tb_score_combo")
  end
endmodule
