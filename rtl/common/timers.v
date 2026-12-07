// timers.v — owner: Teerawit
// Port contract: docs/INTERFACES.md — change ports only together with that file.
`default_nettype none
`include "tetris_defs.vh"

module timers #(
  parameter PIXEL_PERIOD_CLKS = 4,
  parameter SECOND_PERIOD_CLKS = `CLKS_PER_SECOND,
  parameter DEMO_PERIOD_CLKS = `DEMO_CLKS_PER_SECOND,
  parameter FALL_BASE_CLKS = 50000000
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

  localparam [5:0] FALL_SPEED_UNITS = `FALL_SPEED_PER_LEVEL;
  localparam [5:0] SOFT_DROP_UNITS = `SOFT_DROP_SPEED;

  reg [31:0] pixel_count_q;
  reg [31:0] fall_count_q;
  reg [31:0] second_count_q;
  reg [3:0] effective_level;
  reg [5:0] fall_rate_units;
  reg [31:0] fall_period_clks;
  // Timing (#34): the fall limit is registered, so a level/soft-drop/chaos
  // change reaches the compare one clock later (no level math in that path).
  reg [31:0] fall_limit_q;

  function [31:0] period_for_rate;
    input [5:0] rate_units;
    begin
      case (rate_units)
        6'd1:  period_for_rate = FALL_BASE_CLKS / 1;
        6'd4:  period_for_rate = FALL_BASE_CLKS / 4;
        6'd7:  period_for_rate = FALL_BASE_CLKS / 7;
        6'd10: period_for_rate = FALL_BASE_CLKS / 10;
        6'd13: period_for_rate = FALL_BASE_CLKS / 13;
        6'd16: period_for_rate = FALL_BASE_CLKS / 16;
        6'd19: period_for_rate = FALL_BASE_CLKS / 19;
        6'd22: period_for_rate = FALL_BASE_CLKS / 22;
        6'd25: period_for_rate = FALL_BASE_CLKS / 25;
        6'd28: period_for_rate = FALL_BASE_CLKS / 28;
        6'd31: period_for_rate = FALL_BASE_CLKS / 31;
        6'd34: period_for_rate = FALL_BASE_CLKS / 34;
        6'd37: period_for_rate = FALL_BASE_CLKS / 37;
        6'd40: period_for_rate = FALL_BASE_CLKS / 40;
        6'd43: period_for_rate = FALL_BASE_CLKS / 43;
        6'd46: period_for_rate = FALL_BASE_CLKS / 46;
        6'd49: period_for_rate = FALL_BASE_CLKS / 49;
        default: period_for_rate = FALL_BASE_CLKS / 1;
      endcase
    end
  endfunction

  always @* begin
    // Treat an unset level as level 1. Each level adds configured rate units,
    // increasing the tick frequency by shortening the fall period.
    effective_level = (level == 4'd0) ? 4'd1 : level;
    fall_rate_units = 6'd1 + (({2'b00, effective_level} - 6'd1) * FALL_SPEED_UNITS);
    if (soft_drop)
      fall_rate_units = fall_rate_units + SOFT_DROP_UNITS;

    fall_period_clks = period_for_rate(fall_rate_units);
    if (chaos_fast)
      fall_period_clks = fall_period_clks >> 1;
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
