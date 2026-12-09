// chaos_controller.v — owner: Teerawit
// Port contract: docs/INTERFACES.md — change ports only together with that file.
`default_nettype none
`include "tetris_defs.vh"

module chaos_controller (
  input  wire          clk,
  input  wire          rst,
  input  wire          tick_second,
  input  wire          playing,
  input  wire [1:0]    rand_bits,
  input  wire          chaos_en,      // SETTINGS CHAOS: 0 = OFF, no events (#111)
  input  wire          chaos_hard,    // SETTINGS CHAOS HARD: an event every 15 s instead of 30
  output reg           chaos_reverse,
  output reg           chaos_fast,
  output reg  [4:0]    chaos_countdown,
  output reg  [2:0]    chaos_remaining
);

  // The settings only change in the menu; the game reset reloads the period.
  wire [4:0] period = chaos_hard ? 5'd15 : `CHAOS_PERIOD_S;

  always @(posedge clk) begin
    if (rst) begin
      chaos_reverse <= 1'b0;
      chaos_fast <= 1'b0;
      chaos_countdown <= period;
      chaos_remaining <= 3'd0;
    end else if (tick_second && playing && chaos_en) begin
      if (chaos_countdown == 5'd0) begin
        // Only after programming without a reset: the reset value depends on chaos_hard, so
        // these flip-flops power up at 0. Act as if the reset happened one second ago.
        chaos_countdown <= period - 5'd1;
      end else if (chaos_countdown <= 5'd1) begin
        chaos_countdown <= period;
        chaos_remaining <= `CHAOS_LEN_S;
        if ((rand_bits[0] ^ rand_bits[1]) == `CHAOS_REVERSE) begin
          chaos_reverse <= 1'b1;
          chaos_fast <= 1'b0;
        end else begin
          chaos_reverse <= 1'b0;
          chaos_fast <= 1'b1;
        end
      end else begin
        chaos_countdown <= chaos_countdown - 5'd1;
        if (chaos_remaining != 3'd0) begin
          if (chaos_remaining == 3'd1) begin
            chaos_remaining <= 3'd0;
            chaos_reverse <= 1'b0;
            chaos_fast <= 1'b0;
          end else begin
            chaos_remaining <= chaos_remaining - 3'd1;
          end
        end
      end
    end
  end

endmodule

`default_nettype wire
