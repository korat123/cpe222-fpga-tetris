// vga_renderer.v — v1: board frame and locked cells
// Board geometry and palette follow docs/slides/chaotetris-slides.html.
// Port contract: docs/INTERFACES.md. UI/effects/active-piece rendering are out of scope.
`default_nettype none
`include "tetris_defs.vh"

module vga_renderer (
  input  wire          clk,
  input  wire          rst,
  input  wire [9:0]    pixel_x,
  input  wire [9:0]    pixel_y,
  input  wire          video_on,
  input  wire [599:0]  board,
  input  wire [2:0]    piece_type,
  input  wire [2:0]    next_type,
  input  wire [1:0]    piece_rot,
  input  wire [3:0]    piece_x,
  input  wire [4:0]    piece_y,
  input  wire [23:0]   score_bcd,
  input  wire [3:0]    level,
  input  wire [3:0]    combo,
  input  wire [2:0]    game_state,
  input  wire [3:0]    charges,
  input  wire          select_level,
  input  wire          freeze_active,
  input  wire [2:0]    freeze_remaining,
  input  wire          chaos_reverse,
  input  wire          chaos_fast,
  input  wire [4:0]    chaos_countdown,
  input  wire [2:0]    chaos_remaining,
  input  wire          paused,
  output wire [3:0]    vga_r,
  output wire [3:0]    vga_g,
  output wire [3:0]    vga_b
);

  // 640x480 display; 10x20 cells, each 20x20 pixels.
  localparam integer BOARD_X      = 220;
  localparam integer BOARD_Y      = 50;
  localparam integer CELL_SIZE    = 20;
  localparam integer BOARD_COLS   = `BOARD_W;
  localparam integer BOARD_ROWS   = `BOARD_H;
  localparam integer BOARD_WIDTH  = BOARD_COLS * CELL_SIZE;
  localparam integer BOARD_HEIGHT = BOARD_ROWS * CELL_SIZE;

  // RGB444 palette converted from the RGB888 colors in the project slides.
  localparam [11:0] COLOR_BG      = 12'h012; // #0b1226
  localparam [11:0] COLOR_EMPTY   = 12'h013; // #0f1830
  localparam [11:0] COLOR_BORDER  = 12'h346; // #33456f
  localparam [11:0] COLOR_I       = 12'h2de; // #22d3ee
  localparam [11:0] COLOR_O       = 12'hfc1; // #facc15
  localparam [11:0] COLOR_T       = 12'ha5f; // #a855f7
  localparam [11:0] COLOR_S       = 12'h2c5; // #22c55e
  localparam [11:0] COLOR_Z       = 12'he44; // #ef4444
  localparam [11:0] COLOR_J       = 12'h38f; // #3b82f6
  localparam [11:0] COLOR_L       = 12'hf71; // #f97316

  reg [11:0] pixel_color;
  reg [2:0] cell_type;
  integer col;
  integer row;
  integer cell_x;
  integer cell_y;
  integer board_x;
  integer board_y;

  // Combinational renderer: RGB corresponds to the current pixel coordinates.
  // The 1-pixel inset around each cell reproduces the grid gaps in the slides.
  always @* begin
    pixel_color = COLOR_BG;
    cell_type   = 3'd0;
    col         = 0;
    row         = 0;
    cell_x      = 0;
    cell_y      = 0;
    board_x     = {22'd0, pixel_x};
    board_y     = {22'd0, pixel_y};

    if (rst || !video_on) begin
      pixel_color = 12'h000;
    end else if (
      (board_x >= BOARD_X - 2) &&
      (board_x <  BOARD_X + BOARD_WIDTH + 2) &&
      (board_y >= BOARD_Y - 2) &&
      (board_y <  BOARD_Y + BOARD_HEIGHT + 2)
    ) begin
      // The 2-pixel outer frame is drawn around the 200x400 board.
      if (
        (board_x < BOARD_X) ||
        (board_x >= BOARD_X + BOARD_WIDTH) ||
        (board_y < BOARD_Y) ||
        (board_y >= BOARD_Y + BOARD_HEIGHT)
      ) begin
        pixel_color = COLOR_BORDER;
      end else begin
        col    = (board_x - BOARD_X) / CELL_SIZE;
        row    = (board_y - BOARD_Y) / CELL_SIZE;
        cell_x = (board_x - BOARD_X) % CELL_SIZE;
        cell_y = (board_y - BOARD_Y) % CELL_SIZE;

        // One pixel of background separates neighboring cells.
        if ((cell_x == 0) || (cell_x == CELL_SIZE - 1) ||
            (cell_y == 0) || (cell_y == CELL_SIZE - 1)) begin
          pixel_color = COLOR_BG;
        end else begin
          cell_type = board[((row * BOARD_COLS + col) * `CELL_BITS) +: `CELL_BITS];
          case (cell_type)
            `P_EMPTY: pixel_color = COLOR_EMPTY;
            `P_I:     pixel_color = COLOR_I;
            `P_O:     pixel_color = COLOR_O;
            `P_T:     pixel_color = COLOR_T;
            `P_S:     pixel_color = COLOR_S;
            `P_Z:     pixel_color = COLOR_Z;
            `P_J:     pixel_color = COLOR_J;
            `P_L:     pixel_color = COLOR_L;
            default: pixel_color = COLOR_EMPTY;
          endcase
        end
      end
    end
  end

  assign vga_r = pixel_color[11:8];
  assign vga_g = pixel_color[7:4];
  assign vga_b = pixel_color[3:0];

  // clk and the non-board gameplay/UI inputs are reserved by the shared
  // interface for later renderer issues (#30, #31 and #56). v1 is combinational.

endmodule

`default_nettype wire
