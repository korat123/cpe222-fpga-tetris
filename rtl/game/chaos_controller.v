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
  output reg           chaos_reverse,
  output reg           chaos_fast,
  output reg  [4:0]    chaos_countdown,
  output reg  [2:0]    chaos_remaining
);

  always @(posedge clk) begin
    if (rst) begin
      chaos_reverse <= 1'b0;
      chaos_fast <= 1'b0;
      chaos_countdown <= `CHAOS_PERIOD_S;
      chaos_remaining <= 3'd0;
    end else if (tick_second && playing) begin
      if (chaos_countdown <= 5'd1) begin
        chaos_countdown <= `CHAOS_PERIOD_S;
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
