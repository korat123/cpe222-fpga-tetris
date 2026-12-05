// lfsr.v — owner: Teerawit
// Port contract: docs/INTERFACES.md — change ports only together with that file.
//   input           clk          100 MHz system clock
//   input           rst          sync, active-high
//   input           seed_load    1-cycle pulse
//   input  [15:0]   seed         from free-running counter at start
//   input           step         1-cycle pulse: next piece
//   output [2:0]    piece_type   always 1-7
//   output [1:0]    rand_bits    free-running random bits for chaos_controller
`default_nettype none

module lfsr (
  input  wire          clk,
  input  wire          rst,
  input  wire          seed_load,
  input  wire [15:0]   seed,
  input  wire          step,
  output reg  [2:0]    piece_type,
  output wire [1:0]    rand_bits
);

  reg  [15:0] state_q;
  wire [15:0] state_next;

  // x^16 + x^14 + x^13 + x^11 + 1, shifted toward the MSB.
  assign state_next = {state_q[14:0],
                       state_q[15] ^ state_q[13] ^ state_q[12] ^ state_q[10]};
  assign rand_bits = state_q[15:14];

  function [2:0] state_to_piece;
    input [15:0] value;
    begin
      // Modulo mapping makes every output a legal piece type and skips zero.
      state_to_piece = (value % 16'd7) + 3'd1;
    end
  endfunction

  always @(posedge clk) begin
    if (rst) begin
      state_q <= 16'h0001;
      piece_type <= 3'd1;
    end else if (seed_load) begin
      if (seed == 16'd0) begin
        state_q <= 16'h0001;
        piece_type <= state_to_piece(16'h0001);
      end else begin
        state_q <= seed;
        piece_type <= state_to_piece(seed);
      end
    end else begin
      state_q <= state_next;
      if (step)
        piece_type <= state_to_piece(state_next);
    end
  end

endmodule

`default_nettype wire
