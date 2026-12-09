// clear_anim.v — owner: Korat (optional P5 feature, #60)
// Holds the line clear for a short animation: full rows are shown vanishing
// from the middle out (vga_renderer), then line_clear removes them.
// Sits between game_fsm.start_clear and line_clear.start; game_fsm already
// waits in S_CLEAR for clear_done, so neither module changes.
// Port contract: docs/INTERFACES.md — change ports only together with that file.
//   input           clk          100 MHz system clock
//   input           rst          sync, active-high (game reset)
//   input           start_in     1-cycle pulse from game_fsm (start_clear)
//   input  [599:0]  board        locked cells, cell (x, y) = board[(y*10+x)*3 +: 3]
//   input           paused       SW15: the animation holds
//   output          start_out    1-cycle pulse to line_clear.start
//   output [19:0]   anim_rows    bit y = row y is animating (0 = no animation)
//   output [2:0]    anim_step    0-7, valid while anim_rows != 0
//
// HOLD_EN = 1 (old): no full row -> start_out the clock after start_in (no delay
// for a plain lock or a bomb); full rows -> 8 steps of STEP_CLKS each, then start_out.
// HOLD_EN = 0 (burst, #60 round 2, play test 2026-12-09): start_out is always the
// clock after start_in, so the rows clear and the next piece comes at once; the
// full rows are remembered and the 8 steps play on as an effect over the board
// (anim_rows = screen rows of the effect). A new clear restarts the effect.
`default_nettype none
`include "tetris_defs.vh"

module clear_anim #(
  parameter STEP_CLKS = 3_750_000,         // 8 steps = 0.3 s at 100 MHz
  parameter HOLD_EN   = 1                  // 1 = hold the clear, 0 = burst effect
) (
  input  wire          clk,
  input  wire          rst,
  input  wire          start_in,
  input  wire [599:0]  board,
  input  wire          paused,
  output reg           start_out,
  output wire [19:0]   anim_rows,
  output wire [2:0]    anim_step
);

  // Full rows: all 10 cells non-zero (same test as line_clear).
  integer x;
  integer y;
  reg [`BOARD_H-1:0] full_rows;
  always @* begin
    for (y = 0; y < `BOARD_H; y = y + 1) begin
      full_rows[y] = 1'b1;
      for (x = 0; x < `BOARD_W; x = x + 1)
        if (board[(y*`BOARD_W + x)*3 +: 3] == 3'd0)
          full_rows[y] = 1'b0;
    end
  end

  reg [`BOARD_H-1:0] rows_q;
  reg [2:0]          step_q;
  reg [23:0]         cnt_q;

  assign anim_rows = rows_q;
  assign anim_step = step_q;

  always @(posedge clk) begin
    if (rst) begin
      rows_q    <= {`BOARD_H{1'b0}};
      step_q    <= 3'd0;
      cnt_q     <= 24'd0;
      start_out <= 1'b0;
    end else if (HOLD_EN == 0) begin
      start_out <= start_in;
      if (start_in && full_rows != {`BOARD_H{1'b0}}) begin
        rows_q <= full_rows;
        step_q <= 3'd0;
        cnt_q  <= STEP_CLKS - 1;
      end else if (rows_q != {`BOARD_H{1'b0}} && !paused) begin
        if (cnt_q != 24'd0) begin
          cnt_q <= cnt_q - 24'd1;
        end else if (step_q == 3'd7) begin
          rows_q <= {`BOARD_H{1'b0}};
        end else begin
          step_q <= step_q + 3'd1;
          cnt_q  <= STEP_CLKS - 1;
        end
      end
    end else begin
      start_out <= 1'b0;
      if (rows_q == {`BOARD_H{1'b0}}) begin
        if (start_in) begin
          if (full_rows == {`BOARD_H{1'b0}}) begin
            start_out <= 1'b1;
          end else begin
            rows_q <= full_rows;
            step_q <= 3'd0;
            cnt_q  <= STEP_CLKS - 1;
          end
        end
      end else if (!paused) begin
        if (cnt_q != 24'd0) begin
          cnt_q <= cnt_q - 24'd1;
        end else if (step_q == 3'd7) begin
          rows_q    <= {`BOARD_H{1'b0}};
          start_out <= 1'b1;
        end else begin
          step_q <= step_q + 3'd1;
          cnt_q  <= STEP_CLKS - 1;
        end
      end
    end
  end

endmodule

`default_nettype wire
