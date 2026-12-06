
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
  wire select_powerup;

  assign rst       = ~CPU_RESETN | SW[0];

  // UART host input and board controls share the project's input-conditioning path.
  wire [7:0] host_rx_data;
  wire host_rx_valid;
  wire host_rx_error;
  wire [5:0] host_keys;
  wire link_ok;
  wire move_left;
  wire move_right;
  wire rotate;
  wire soft_drop;
  wire use_bomb;
  wire use_freeze;

  uart_rx u_uart_rx (
    .clk      (CLK100MHZ),
    .rst      (rst),
    .rx       (UART_TXD_IN),
    .rx_data  (host_rx_data),
    .rx_valid (host_rx_valid),
    .rx_error (host_rx_error)
  );

  host_input u_host_input (
    .clk      (CLK100MHZ),
    .rst      (rst),
    .rx_data  (host_rx_data),
    .rx_valid (host_rx_valid),
    .host_keys(host_keys),
    .link_ok  (link_ok)
  );

  button_control u_button_control (
    .clk          (CLK100MHZ),
    .rst          (rst),
    .btn_raw      ({BTNC, BTND, BTNU, BTNR, BTNL}),
    .sw_select    (SW[1]),
    .sw_pause     (SW[15]),
    .sw_demo      (SW[2]),
    .host_keys    (host_keys),
    .link_ok      (link_ok),
    .move_left    (move_left),
    .move_right   (move_right),
    .rotate       (rotate),
    .soft_drop    (soft_drop),
    .use_bomb     (use_bomb),
    .use_freeze   (use_freeze),
    .pause_level  (pause),
    .select_level (select_powerup),
    .demo_level   (demo_mode)
  );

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
    .lines           (8'd0),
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

  // P2 diagnostics: LEDs[14:6] count accepted input actions; LED[5:0]
  // mirror host key bits {FREEZE, BOMB, SOFT_DROP, ROTATE, RIGHT, LEFT}.
  reg [8:0] press_count_q;
  reg soft_drop_d;
  wire input_action = move_left | move_right | rotate | use_bomb | use_freeze |
                      (soft_drop & ~soft_drop_d);

  always @(posedge CLK100MHZ) begin
    if (rst) begin
      press_count_q <= 9'd0;
      soft_drop_d <= 1'b0;
    end else begin
      soft_drop_d <= soft_drop;
      if (input_action) press_count_q <= press_count_q + 9'd1;
    end
  end

  assign LED = {link_ok, press_count_q, host_keys};

  // P2 display check: six decimal digits show 123456 on the board's 7-segment display.
  wire [7:0] seg_an;
  wire [6:0] seg_pattern;
  seven_segment u_seven_segment (
    .clk      (CLK100MHZ),
    .rst      (rst),
    .score_bcd(24'h123456),
    .an       (seg_an),
    .seg      (seg_pattern)
  );

  assign {CA, CB, CC, CD, CE, CF, CG} = seg_pattern;
  assign DP = 1'b1;
  assign AN = seg_an;

endmodule

`default_nettype wire
