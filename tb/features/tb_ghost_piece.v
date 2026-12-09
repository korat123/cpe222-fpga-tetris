// tb_ghost_piece.v — self-checking testbench for ghost_piece
// Contract: print exactly one `TB_PASS tb_ghost_piece` at the end, or `TB_FAIL tb_ghost_piece: <reason>`.
`timescale 1ns/1ps
`include "tetris_defs.vh"
`include "tb_utils.vh"

module tb_ghost_piece;
  reg          clk = 0;
  reg          rst = 1;
  reg  [2:0]   piece_type = `P_EMPTY;
  reg  [1:0]   piece_rot = 2'd0;
  reg  [4:0]   piece_x = 5'd3;
  reg  [4:0]   piece_y = 5'd0;
  reg          bomb_active = 0;
  reg  [599:0] board = 600'd0;
  wire [4:0]   ghost_y;
  wire         ghost_valid;
  integer      errors = 0;

  ghost_piece dut (
    .clk(clk), .rst(rst), .piece_type(piece_type), .piece_rot(piece_rot),
    .piece_x(piece_x), .piece_y(piece_y), .bomb_active(bomb_active), .board(board),
    .ghost_y(ghost_y), .ghost_valid(ghost_valid)
  );

  always #5 clk = ~clk;

  task put(input integer x, input integer y); begin board[(y*10+x)*3 +: 3] = 3'd1; end endtask
  // One full scan takes at most ~45 clocks; wait well past it.
  task settle; begin repeat (60) @(negedge clk); end endtask

  initial begin
    repeat (3) @(negedge clk);
    `CHECK(!ghost_valid, "reset: no ghost")
    rst = 0;

    // No piece: no ghost.
    settle;
    `CHECK(!ghost_valid, "empty piece type: no ghost")

    // T (rot 0, bottom row dy=1) on an empty board lands with its box top at 18.
    piece_type = `P_T; piece_x = 5'd3; piece_y = 5'd0;
    settle;
    `CHECK(ghost_valid, "T: ghost valid")
    `CHECK(ghost_y == 5'd18, "T empty board: ghost_y 18")

    // I rot 0 (dy=1) -> 18; I rot 1 (vertical, dy 0..3) -> 16.
    piece_type = `P_I; piece_rot = 2'd0; piece_x = 5'd0;
    settle;
    `CHECK(ghost_y == 5'd18, "I flat: ghost_y 18")
    piece_rot = 2'd1;
    settle;
    `CHECK(ghost_valid && ghost_y == 5'd16, "I vertical: ghost_y 16")

    // A block at (4,15) under the T's middle column: T stops with its bottom row on 14.
    piece_type = `P_T; piece_rot = 2'd0; piece_x = 5'd3; piece_y = 5'd0;
    put(4, 15);
    settle;
    `CHECK(ghost_y == 5'd13, "T over a block: ghost_y 13")

    // A block only under the T's right wing (5,10) stops it earlier: bottom row 9.
    put(5, 10);
    settle;
    `CHECK(ghost_y == 5'd8, "board change alone updates the ghost: 8")

    // Piece already resting: ghost = piece position.
    piece_y = 5'd8;
    settle;
    `CHECK(ghost_valid && ghost_y == 5'd8, "resting piece: ghost_y == piece_y")

    // Piece hanging left of the board (x = -1): I vertical uses column dx=2 -> x=1.
    piece_type = `P_I; piece_rot = 2'd1; piece_x = 5'b11111; piece_y = 5'd0;
    settle;
    `CHECK(ghost_valid && ghost_y == 5'd16, "negative piece_x: ghost_y 16")

    // Input change mid-scan: the ghost is hidden at once and the result follows the new input.
    piece_type = `P_T; piece_rot = 2'd0; piece_x = 5'd3; piece_y = 5'd0;
    settle;
    `CHECK(ghost_y == 5'd8, "before move: 8")
    piece_x = 5'd6;                         // cells x 6..8, nothing below -> 18
    repeat (2) @(negedge clk);
    `CHECK(!ghost_valid, "ghost hidden right after the piece moves")
    repeat (5) @(negedge clk);
    piece_x = 5'd2;                         // again mid-scan: cells x 2..4, block at (4,15) -> 13
    settle;
    `CHECK(ghost_valid && ghost_y == 5'd13, "second move mid-scan: ghost_y 13")

    // Bomb: one cell at (piece_x, y) whatever piece_type says. Block at (6,17) -> 16.
    bomb_active = 1; piece_type = `P_T; piece_x = 5'd6; piece_y = 5'd0;
    put(6, 17);
    settle;
    `CHECK(ghost_valid && ghost_y == 5'd16, "bomb: single cell lands on 16")
    piece_x = 5'd0;                         // column 0 empty -> 19
    settle;
    `CHECK(ghost_y == 5'd19, "bomb on an empty column: 19")

    // Reset clears the ghost.
    rst = 1; @(negedge clk); @(negedge clk);
    `CHECK(!ghost_valid, "reset clears the ghost")
    rst = 0;

    `TB_FINISH("tb_ghost_piece")
  end
endmodule
