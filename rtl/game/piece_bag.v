// piece_bag.v — owner: Korat
// 7-bag randomizer (#111): pieces are dealt from a "bag" holding each of the
// 7 tetrominoes once; when the bag is empty a new one is opened. Every group
// of 7 dealt pieces (counted from the start of a game) therefore holds all 7
// types, so no piece is missing for more than 12 spawns and none repeats more
// than twice in a row (unlike the plain LFSR, which can starve the I piece).
// Same contract as lfsr: piece_type is the next piece to deal; a step pulse
// deals it and moves to the next one. The random choice comes from a counter
// that runs every clock, so it depends on when the player's spawns happen.
// Port contract: docs/INTERFACES.md — change ports only together with that file.
//   input           clk          100 MHz system clock
//   input           rst          sync, active-high (game reset: a new game opens a fresh bag)
//   input           reroll       1 while the start menu waits: the first piece keeps changing and
//                                the bag is refilled; step is ignored
//   input           step         1-cycle pulse: deal piece_type and choose the next one
//   output [2:0]    piece_type   1-7
`default_nettype none

module piece_bag (
  input  wire          clk,
  input  wire          rst,
  input  wire          reroll,
  input  wire          step,
  output wire [2:0]    piece_type
);

  reg [2:0] cnt_q;          // 0..6, +1 every clock: the random start index
  reg [2:0] piece_q;        // 1..7
  reg [6:0] used_q;         // bit t-1 = type t dealt from this bag before piece_q

  assign piece_type = piece_q;

  // First type not in `used`, scanning upward (with wrap) from type start+1.
  function [2:0] pick;
    input [2:0] start;      // 0..6
    input [6:0] used;
    integer k;
    reg [3:0] sum;          // start + k needs 4 bits (6 + 6 = 12)
    reg [2:0] idx;
    reg       found;
    begin
      pick  = 3'd1;
      found = 1'b0;
      for (k = 0; k < 7; k = k + 1) begin
        sum = {1'b0, start} + k[3:0];
        idx = (sum >= 4'd7) ? sum[2:0] - 3'd7 : sum[2:0];
        if (!found && !used[idx]) begin
          pick  = idx + 3'd1;
          found = 1'b1;
        end
      end
    end
  endfunction

  wire [6:0] dealt     = used_q | (7'd1 << (piece_q - 3'd1));
  wire [6:0] bag_left  = (dealt == 7'h7f) ? 7'd0 : dealt;   // empty bag -> open a new one
  wire [2:0] next_pick = pick(cnt_q, bag_left);
  wire [2:0] first     = cnt_q + 3'd1;

  always @(posedge clk) begin
    if (rst) begin
      cnt_q   <= 3'd0;
      piece_q <= 3'd1;
      used_q  <= 7'd0;
    end else begin
      cnt_q <= (cnt_q == 3'd6) ? 3'd0 : cnt_q + 3'd1;
      if (reroll) begin
        piece_q <= first;
        used_q  <= 7'd0;
      end else if (step) begin
        piece_q <= next_pick;
        used_q  <= bag_left;
      end
    end
  end

endmodule

`default_nettype wire
