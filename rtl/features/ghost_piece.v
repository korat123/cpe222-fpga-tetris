// ghost_piece.v — owner: Korat (optional P5 feature, #58)
// Finds where the falling piece would land (the "ghost" drawn by vga_renderer).
// Port contract: docs/INTERFACES.md — change ports only together with that file.
//   input           clk          100 MHz system clock
//   input           rst          sync, active-high (game reset)
//   input  [2:0]    piece_type   falling piece, 0 = none
//   input  [1:0]    piece_rot    0-3
//   input  [4:0]    piece_x      signed, top-left of the 4x4 box
//   input  [4:0]    piece_y      top of the 4x4 box
//   input           bomb_active  the piece is a 1-cell bomb at piece_x/y
//   input  [599:0]  board        locked cells, cell (x, y) = board[(y*10+x)*3 +: 3]
//   output [4:0]    ghost_y      box top where the piece would land (valid with ghost_valid)
//   output          ghost_valid  1 = ghost_y belongs to the current piece_type/rot/x/y
//
// One shared tetromino + collision tests y+1, y+2, ... one row every 2 clocks
// (the collision result is registered for timing), so a scan takes at most
// ~45 clocks. Scans repeat forever, so a board change shows up one scan later.
// A change of the piece restarts the scan and hides the ghost until it is done.
`default_nettype none
`include "tetris_defs.vh"

module ghost_piece (
  input  wire          clk,
  input  wire          rst,
  input  wire [2:0]    piece_type,
  input  wire [1:0]    piece_rot,
  input  wire [4:0]    piece_x,
  input  wire [4:0]    piece_y,
  input  wire          bomb_active,
  input  wire [599:0]  board,
  output wire [4:0]    ghost_y,
  output wire          ghost_valid
);

  // Snapshot of the piece being scanned.
  reg [2:0] snap_type_q;
  reg [1:0] snap_rot_q;
  reg [4:0] snap_x_q;
  reg [4:0] snap_y_q;
  reg       snap_bomb_q;
  reg [4:0] test_y_q;
  reg       wait_q;       // 1 = collide_q is not yet for test_y_q
  reg       collide_q;
  reg [4:0] ghost_y_q;
  reg       valid_q;

  wire changed = (piece_type != snap_type_q) || (piece_rot != snap_rot_q) ||
                 (piece_x != snap_x_q) || (piece_y != snap_y_q) ||
                 (bomb_active != snap_bomb_q);
  wire has_piece = bomb_active || (piece_type != `P_EMPTY);

  wire [15:0] shape;
  tetromino u_shape (.piece_type(snap_type_q), .piece_rot(snap_rot_q), .cells(shape));
  // A bomb is one cell at (0,0): all four cells = 0 test the same square.
  wire [15:0] cells = snap_bomb_q ? 16'h0000 : shape;
  wire        collide;
  collision u_collision (.test_x(snap_x_q), .test_y(test_y_q), .cells(cells), .board(board),
                         .collide(collide));

  assign ghost_y     = ghost_y_q;
  assign ghost_valid = valid_q;

  always @(posedge clk) begin
    if (rst) begin
      snap_type_q <= `P_EMPTY;
      snap_rot_q  <= 2'd0;
      snap_x_q    <= 5'd0;
      snap_y_q    <= 5'd0;
      snap_bomb_q <= 1'b0;
      test_y_q    <= 5'd1;
      wait_q      <= 1'b1;
      collide_q   <= 1'b0;
      ghost_y_q   <= 5'd0;
      valid_q     <= 1'b0;
    end else begin
      collide_q <= collide;
      if (changed) begin
        // New piece or move: start over from the row under it.
        snap_type_q <= piece_type;
        snap_rot_q  <= piece_rot;
        snap_x_q    <= piece_x;
        snap_y_q    <= piece_y;
        snap_bomb_q <= bomb_active;
        test_y_q    <= piece_y + 5'd1;
        wait_q      <= 1'b1;
        valid_q     <= 1'b0;
      end else if (wait_q) begin
        wait_q <= 1'b0;                      // collide_q catches up next clock
      end else if (collide_q || test_y_q == 5'd31) begin
        // test_y_q is blocked: the piece lands one row higher. Publish, rescan.
        ghost_y_q <= test_y_q - 5'd1;
        valid_q   <= has_piece;
        test_y_q  <= snap_y_q + 5'd1;
        wait_q    <= 1'b1;
      end else begin
        test_y_q <= test_y_q + 5'd1;
        wait_q   <= 1'b1;
      end
    end
  end

endmodule

`default_nettype wire
