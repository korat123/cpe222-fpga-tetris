// timers.v — owner: Teerawit
// Port contract: docs/INTERFACES.md — change ports only together with that file.
`default_nettype none
`include "tetris_defs.vh"

module timers #(
  parameter PIXEL_PERIOD_CLKS = 4,
  parameter SECOND_PERIOD_CLKS = `CLKS_PER_SECOND,
  parameter DEMO_PERIOD_CLKS = `DEMO_CLKS_PER_SECOND,
  parameter FALL_BASE_CLKS = 100000000,       // level 1 fall period (1 s)
  parameter SOFT_DROP_CLKS = FALL_BASE_CLKS / 20 // soft drop period (50 ms)
) (
  input  wire          clk,
  input  wire          rst,
  input  wire [3:0]    level,
  input  wire          soft_drop,
  input  wire          freeze_active,
  input  wire          chaos_fast,
  input  wire          pause,
  input  wire          demo_mode,
  output reg           tick_pixel,
  output reg           tick_fall,
  output reg           tick_second
);

  reg [31:0] pixel_count_q;
  reg [31:0] fall_count_q;
  reg [31:0] second_count_q;
  reg [31:0] fall_period_clks;
  // Timing (#34): the fall limit is registered, so a level/soft-drop/chaos
  // change reaches the compare one clock later (no level math in that path).
  reg [31:0] fall_limit_q;

  // Guideline gravity (Tetris Worlds curve): (0.8 - (L-1)*0.007)^(L-1) s per
  // row, as per-mille of the level-1 period. Board test 2026-12-09: the old
  // linear rate made level 2 four times faster than level 1.
  function [31:0] period_for_level;
    input [3:0] lv;
    begin
      case (lv)
        4'd0, 4'd1: period_for_level = FALL_BASE_CLKS;
        4'd2:  period_for_level = FALL_BASE_CLKS / 1000 * 793;
        4'd3:  period_for_level = FALL_BASE_CLKS / 1000 * 618;
        4'd4:  period_for_level = FALL_BASE_CLKS / 1000 * 473;
        4'd5:  period_for_level = FALL_BASE_CLKS / 1000 * 355;
        4'd6:  period_for_level = FALL_BASE_CLKS / 1000 * 262;
        4'd7:  period_for_level = FALL_BASE_CLKS / 1000 * 190;
        4'd8:  period_for_level = FALL_BASE_CLKS / 1000 * 135;
        4'd9:  period_for_level = FALL_BASE_CLKS / 1000 * 94;
        4'd10: period_for_level = FALL_BASE_CLKS / 1000 * 64;
        4'd11: period_for_level = FALL_BASE_CLKS / 1000 * 43;
        4'd12: period_for_level = FALL_BASE_CLKS / 1000 * 28;
        4'd13: period_for_level = FALL_BASE_CLKS / 1000 * 18;
        4'd14: period_for_level = FALL_BASE_CLKS / 1000 * 11;
        default: period_for_level = FALL_BASE_CLKS / 1000 * 7;
      endcase
    end
  endfunction

  always @* begin
    fall_period_clks = period_for_level(level);
    // Soft drop is a fixed fast rate, never slower than the level itself.
    if (soft_drop && SOFT_DROP_CLKS < fall_period_clks)
      fall_period_clks = SOFT_DROP_CLKS;
    // CHAOS fast halves the period but stops at the soft drop rate; a level already faster
    // than that keeps its own period (halving it would drop pieces at once).
    if (chaos_fast) begin
      if ((fall_period_clks >> 1) >= SOFT_DROP_CLKS)
        fall_period_clks = fall_period_clks >> 1;
      else if (fall_period_clks > SOFT_DROP_CLKS)
        fall_period_clks = SOFT_DROP_CLKS;
    end
    if (fall_period_clks == 32'd0)
      fall_period_clks = 32'd1;
  end

  always @(posedge clk) begin
    if (rst) begin
      pixel_count_q <= 32'd0;
      fall_count_q <= 32'd0;
      second_count_q <= 32'd0;
      tick_pixel <= 1'b0;
      tick_fall <= 1'b0;
      tick_second <= 1'b0;
      fall_limit_q <= FALL_BASE_CLKS - 1;
    end else begin
      fall_limit_q <= fall_period_clks - 32'd1;
      // Pixel timing is always enabled, including during pause and freeze.
      if (pixel_count_q >= PIXEL_PERIOD_CLKS - 1) begin
        pixel_count_q <= 32'd0;
        tick_pixel <= 1'b1;
      end else begin
        pixel_count_q <= pixel_count_q + 32'd1;
        tick_pixel <= 1'b0;
      end

      if (pause || freeze_active) begin
        tick_fall <= 1'b0;
      end else if (fall_count_q >= fall_limit_q) begin
        fall_count_q <= 32'd0;
        tick_fall <= 1'b1;
      end else begin
        fall_count_q <= fall_count_q + 32'd1;
        tick_fall <= 1'b0;
      end

      if (pause) begin
        tick_second <= 1'b0;
      end else if (second_count_q >= (demo_mode ? DEMO_PERIOD_CLKS : SECOND_PERIOD_CLKS) - 1) begin
        second_count_q <= 32'd0;
        tick_second <= 1'b1;
      end else begin
        second_count_q <= second_count_q + 32'd1;
        tick_second <= 1'b0;
      end
    end
  end

endmodule

`default_nettype wire
