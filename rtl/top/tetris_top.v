
`default_nettype none
`include "tetris_defs.vh"

module tetris_top (
  input  wire        CLK100MHZ,
  input  wire        CPU_RESETN,
  input  wire        BTNC,
  input  wire        BTNU,
  input  wire        BTNL,
  input  wire        BTNR,
  input  wire        BTND,
  input  wire [15:0] SW,
  input  wire        UART_TXD_IN,

  output wire [15:0] LED,
  output wire        CA,
  output wire        CB,
  output wire        CC,
  output wire        CD,
  output wire        CE,
  output wire        CF,
  output wire        CG,
  output wire        DP,
  output wire [7:0]  AN,

  output wire [3:0]  VGA_R,
  output wire [3:0]  VGA_G,
  output wire [3:0]  VGA_B,
  output wire        VGA_HS,
  output wire        VGA_VS
);

  // ------------------------------------------------------------
  // Reset and demo controls
  // ------------------------------------------------------------
  wire rst;
  wire pause;
  wire demo_mode;

  assign rst       = ~CPU_RESETN | SW[0];
  assign pause     = SW[15];
  assign demo_mode = SW[2];

  // ------------------------------------------------------------
  // Timer signals
  // ------------------------------------------------------------
  wire tick_pixel;
  wire tick_fall;
  wire tick_second;

  timers u_timers (
    .clk           (CLK100MHZ),
    .rst           (rst),
    .level         (4'd1),
    .soft_drop     (1'b0),
    .freeze_active (1'b0),
    .chaos_fast    (1'b0),
    .pause         (pause),
    .demo_mode     (demo_mode),
    .tick_pixel    (tick_pixel),
    .tick_fall     (tick_fall),
    .tick_second   (tick_second)
  );

  // ------------------------------------------------------------
  // VGA synchronization
  // ------------------------------------------------------------
  wire video_on;
  wire [9:0] pixel_x;
  wire [9:0] pixel_y;

  vga_sync u_vga_sync (
    .clk       (CLK100MHZ),
    .rst       (rst),
    .tick_pixel(tick_pixel),
    .hsync     (VGA_HS),
    .vsync     (VGA_VS),
    .video_on  (video_on),
    .pixel_x   (pixel_x),
    .pixel_y   (pixel_y)
  );

  // ------------------------------------------------------------
  // Static demonstration board
  // Index: (y * 10 + x) * 3
  // ------------------------------------------------------------
  localparam [599:0] DEMO_BOARD = {
    // Row 19: T O I L J Z S T O I
    30'b001_010_011_100_101_110_111_001_010_011,

    // Row 18: O O O ... S S S
    30'b100_100_100_000_000_000_000_010_010_010,

    // Row 17
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 16
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 15
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 14
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 13
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 12
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 11
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 10
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 9
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 8
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 7
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 6
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 5
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 4
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 3
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 2
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 1
    30'b000_000_000_000_000_000_000_000_000_000,

    // Row 0
    30'b000_000_000_000_000_000_000_000_000_000
  };

  // ------------------------------------------------------------
  // VGA renderer
  // ------------------------------------------------------------
  vga_renderer u_vga_renderer (
    .clk             (CLK100MHZ),
    .rst             (rst),
    .pixel_x         (pixel_x),
    .pixel_y         (pixel_y),
    .video_on        (video_on),
    .board           (DEMO_BOARD),

    .piece_type      (3'd0),
    .next_type       (3'd0),
    .piece_rot       (2'd0),
    .piece_x         (4'd0),
    .piece_y         (5'd0),
    .score_bcd       (24'd0),
    .level           (4'd1),
    .combo           (4'd0),
    .game_state      (3'd0),
    .charges         (4'd0),
    .select_level    (1'b0),
    .freeze_active   (1'b0),
    .freeze_remaining(3'd0),
    .chaos_reverse   (1'b0),
    .chaos_fast      (1'b0),
    .chaos_countdown (5'd0),
    .chaos_remaining (3'd0),
    .paused          (pause),

    .vga_r           (VGA_R),
    .vga_g           (VGA_G),
    .vga_b           (VGA_B)
  );

  // ------------------------------------------------------------
  // Unused board controls and outputs for static-board version
  // ------------------------------------------------------------
  assign LED = 16'd0;

  assign CA = 1'b1;
  assign CB = 1'b1;
  assign CC = 1'b1;
  assign CD = 1'b1;
  assign CE = 1'b1;
  assign CF = 1'b1;
  assign CG = 1'b1;
  assign DP = 1'b1;
  assign AN = 8'hFF;

  // Inputs reserved for future gameplay integration:
  // BTNC, BTNU, BTNL, BTNR, BTND, UART_TXD_IN

endmodule

`default_nettype wire
