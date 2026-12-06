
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
  wire [3:0] level;
  wire [23:0] score_bcd;
  wire [7:0] total_lines;
  wire [3:0] combo;
  wire [3:0] charges;
  wire bomb_req;
  wire freeze_active;
  wire [2:0] freeze_remaining;
  wire no_charge;
  wire chaos_reverse;
  wire chaos_fast;
  wire [4:0] chaos_countdown;
  wire [2:0] chaos_remaining;
  wire chaos_active;
  wire [599:0] board;
  wire [2:0] game_state;
  wire playing;
  wire [2:0] piece_type;
  wire [2:0] next_type;
  wire [1:0] piece_rot;
  wire [3:0] piece_x;
  wire [4:0] piece_y;
  wire [4:0] test_x;
  wire [4:0] test_y;
  wire [1:0] test_rot;
  wire [15:0] test_cells;
  wire collide;
  wire [2:0] lfsr_piece_type;
  wire [1:0] rand_bits;
  wire lfsr_step;
  wire board_we;
  wire [3:0] board_wx;
  wire [4:0] board_wy;
  wire [2:0] board_wdata;
  wire board_shift_en;
  wire [4:0] board_shift_row;
  wire start_clear;
  wire piece_locked;
  wire bomb_done;
  wire bomb_cell_removed;
  wire clear_done;
  wire [4:0] clear_shift_row;
  wire clear_shift_req;
  wire [2:0] lines_cleared;

  assign chaos_active = chaos_reverse | chaos_fast;

  timers u_timers (
    .clk           (CLK100MHZ),
    .rst           (rst),
    .level         (level),
    .soft_drop     (soft_drop),
    .freeze_active (freeze_active),
    .chaos_fast    (chaos_fast),
    .pause         (pause),
    .demo_mode     (demo_mode),
    .tick_pixel    (tick_pixel),
    .tick_fall     (tick_fall),
    .tick_second   (tick_second)
  );

  // ------------------------------------------------------------
  // Falling-piece game datapath
  // ------------------------------------------------------------
  board_memory u_board_memory (
    .clk       (CLK100MHZ),
    .rst       (rst),
    .we        (board_we),
    .wx        (board_wx),
    .wy        (board_wy),
    .wdata     (board_wdata),
    .shift_en  (board_shift_en),
    .shift_row (board_shift_row),
    .board     (board)
  );

  lfsr u_lfsr (
    .clk       (CLK100MHZ),
    .rst       (rst),
    .seed_load (1'b0),
    .seed      (16'h0001),
    .step      (lfsr_step),
    .piece_type(lfsr_piece_type),
    .rand_bits (rand_bits)
  );

  tetromino u_test_tetromino (
    .piece_type (piece_type),
    .piece_rot  (test_rot),
    .cells      (test_cells)
  );

  collision u_collision (
    .test_x (test_x),
    .test_y (test_y),
    .cells  (test_cells),
    .board  (board),
    .collide(collide)
  );

  game_fsm u_game_fsm (
    .clk              (CLK100MHZ),
    .rst              (rst),
    .move_left        (move_left),
    .move_right       (move_right),
    .rotate           (rotate),
    .pause            (pause),
    .chaos_reverse    (chaos_reverse),
    .tick_fall        (tick_fall),
    .collide          (collide),
    .new_type         (lfsr_piece_type),
    .bomb_req         (bomb_req),
    .clear_shift_req  (clear_shift_req),
    .clear_shift_row  (clear_shift_row),
    .clear_done       (clear_done),
    .board            (board),
    .game_state       (game_state),
    .playing          (playing),
    .piece_type       (piece_type),
    .next_type        (next_type),
    .piece_rot        (piece_rot),
    .piece_x          (piece_x),
    .piece_y          (piece_y),
    .test_x           (test_x),
    .test_y           (test_y),
    .test_rot         (test_rot),
    .board_we         (board_we),
    .board_wx         (board_wx),
    .board_wy         (board_wy),
    .board_wdata      (board_wdata),
    .board_shift_en   (board_shift_en),
    .board_shift_row  (board_shift_row),
    .start_clear      (start_clear),
    .piece_locked     (piece_locked),
    .bomb_done        (bomb_done),
    .bomb_cell_removed(bomb_cell_removed),
    .lfsr_step        (lfsr_step)
  );

  line_clear u_line_clear (
    .clk          (CLK100MHZ),
    .rst          (rst),
    .start        (start_clear),
    .board        (board),
    .busy         (),
    .done         (clear_done),
    .shift_req    (clear_shift_req),
    .shift_row    (clear_shift_row),
    .lines_cleared(lines_cleared)
  );

  score_combo u_score_combo (
    .clk              (CLK100MHZ),
    .rst              (rst),
    .clear_done       (clear_done),
    .lines_cleared    (lines_cleared),
    .piece_locked     (piece_locked),
    .bomb_cell_removed(bomb_cell_removed),
    .score_bcd        (score_bcd),
    .lines            (total_lines),
    .level            (level),
    .combo            (combo)
  );

  powerup_controller u_powerup_controller (
    .clk             (CLK100MHZ),
    .rst             (rst),
    .tick_second     (tick_second),
    .playing         (playing),
    .pause           (pause),
    .clear_done      (clear_done),
    .lines_cleared   (lines_cleared),
    .use_bomb        (use_bomb),
    .use_freeze      (use_freeze),
    .bomb_done       (bomb_done),
    .charges         (charges),
    .bomb_req        (bomb_req),
    .freeze_active   (freeze_active),
    .freeze_remaining(freeze_remaining),
    .no_charge       (no_charge)
  );

  chaos_controller u_chaos_controller (
    .clk             (CLK100MHZ),
    .rst             (rst),
    .tick_second     (tick_second),
    .playing         (playing),
    .rand_bits       (rand_bits),
    .chaos_reverse   (chaos_reverse),
    .chaos_fast      (chaos_fast),
    .chaos_countdown (chaos_countdown),
    .chaos_remaining (chaos_remaining)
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
  // ------------------------------------------------------------
  // VGA renderer
  // ------------------------------------------------------------
  vga_renderer u_vga_renderer (
    .clk             (CLK100MHZ),
    .rst             (rst),
    .pixel_x         (pixel_x),
    .pixel_y         (pixel_y),
    .video_on        (video_on),
    .board           (board),

    .piece_type      (piece_type),
    .next_type       (next_type),
    .piece_rot       (piece_rot),
    .piece_x         (piece_x),
    .piece_y         (piece_y),
    .score_bcd       (score_bcd),
    .level           (level),
    .combo            (combo),
    .game_state      (game_state),
    .charges         (charges),
    .select_level    (select_powerup),
    .freeze_active   (freeze_active),
    .freeze_remaining(freeze_remaining),
    .chaos_reverse   (chaos_reverse),
    .chaos_fast      (chaos_fast),
    .chaos_countdown (chaos_countdown),
    .chaos_remaining (chaos_remaining),
    .paused          (pause),

    .vga_r           (VGA_R),
    .vga_g           (VGA_G),
    .vga_b           (VGA_B)
  );

  assign LED = {link_ok, 9'b0, chaos_active, freeze_active, charges};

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
