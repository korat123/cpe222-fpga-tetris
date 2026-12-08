// score_combo.v — score, line, level, and consecutive-clear tracking.
`default_nettype none
`include "tetris_defs.vh"

module score_combo (
  input  wire          clk,
  input  wire          rst,
  input  wire          clear_done,
  input  wire [2:0]    lines_cleared,
  input  wire          piece_locked,
  input  wire          bomb_cell_removed,
  output wire [23:0]   score_bcd,
  output reg  [7:0]    lines,
  output wire [3:0]    level,
  output reg  [3:0]    combo
);

  reg [19:0] score_q;
  reg [3:0] next_combo;
  reg [10:0] base_points;
  reg [10:0] points_to_add;
  reg [20:0] score_sum;
  reg lock_pending_q;
  wire normal_piece_clear;
  wire [7:0] level_steps;

  // Convert the internal binary score to six decimal digits for the display.
  function [23:0] binary_to_bcd;
    input [19:0] value;
    integer work;
    begin
      work = value;
      binary_to_bcd[23:20] = (work / 100000) % 10;
      binary_to_bcd[19:16] = (work / 10000) % 10;
      binary_to_bcd[15:12] = (work / 1000) % 10;
      binary_to_bcd[11:8]  = (work / 100) % 10;
      binary_to_bcd[7:4]   = (work / 10) % 10;
      binary_to_bcd[3:0]   = work % 10;
    end
  endfunction

  assign score_bcd = binary_to_bcd(score_q);
  // game_fsm pulses piece_locked when it starts the clear pass; clear_done
  // arrives later, after line_clear has determined whether any rows were full.
  assign normal_piece_clear = clear_done && (piece_locked || lock_pending_q);
  // One level step is earned per LINES_PER_LEVEL cleared rows; level starts at 1.
  assign level_steps = lines / `LINES_PER_LEVEL;
  // The 4-bit level output tops out at 15 (140 or more lines with current settings).
  assign level = (level_steps >= 8'd14) ? 4'd15 : level_steps[3:0] + 4'd1;

  always @* begin
    // Standard Tetris points for clearing one through four lines.
    case (lines_cleared)
      3'd1: base_points = 11'd100;
      3'd2: base_points = 11'd300;
      3'd3: base_points = 11'd500;
      3'd4: base_points = 11'd800;
      default: base_points = 11'd0;
    endcase

    // A normal piece clear advances combo and earns the bonus. A post-bomb
    // clear_done has no piece_locked pulse, so it earns base points only.
    if (normal_piece_clear && (lines_cleared != 0)) begin
      if (combo == 4'hf) next_combo = 4'hf;
      else next_combo = combo + 1'b1;
      points_to_add = base_points + (`COMBO_BONUS_PER_COMBO * next_combo);
    end else begin
      next_combo = combo;
      points_to_add = base_points;
    end
    if (!clear_done)
      points_to_add = 11'd0;
    if (bomb_cell_removed)
      points_to_add = points_to_add + 11'd1;
    score_sum = {1'b0, score_q} + points_to_add;
  end

  always @(posedge clk) begin
    if (rst) begin
      score_q <= 20'd0;
      lines <= 8'd0;
      combo <= 4'd0;
      lock_pending_q <= 1'b0;
    end else begin
      if (piece_locked) lock_pending_q <= 1'b1;
      if (clear_done && (piece_locked || lock_pending_q))
        lock_pending_q <= 1'b0;
      if (clear_done && (lines_cleared != 0)) begin
        // Saturate the line count at 255.
        if (lines > (8'd255 - lines_cleared)) lines <= 8'd255;
        else lines <= lines + lines_cleared;
      end
      if (normal_piece_clear) begin
        if (lines_cleared != 0) combo <= next_combo;
        else combo <= 4'd0;
      end
      if (clear_done || bomb_cell_removed) begin
        if (score_sum > 21'd999999) score_q <= 20'd999999;
        else score_q <= score_sum[19:0];
      end
    end
  end

endmodule

`default_nettype wire
