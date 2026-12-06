`default_nettype none
`include "tetris_defs.vh"

module tetris_top (
  input wire CLK100MHZ, CPU_RESETN,
  input wire BTNC, BTNU, BTNL, BTNR, BTND,
  input wire [15:0] SW,
  input wire UART_TXD_IN,
  output wire [15:0] LED,
  output wire CA, CB, CC, CD, CE, CF, CG, DP,
  output wire [7:0] AN,
  output wire [3:0] VGA_R, VGA_G, VGA_B,
  output wire VGA_HS, VGA_VS
);
  wire clk = CLK100MHZ;
  wire rst = ~CPU_RESETN | SW[0];
  wire pause, demo_mode, select_powerup;
  wire [7:0] host_rx_data;
  wire host_rx_valid, host_rx_error, link_ok;
  wire [5:0] host_keys;
  wire move_left, move_right, rotate, soft_drop, use_bomb, use_freeze;
  wire tick_pixel, tick_fall, tick_second;
  wire [599:0] board;
  wire [2:0] game_state, piece_type, next_type, new_type;
  wire [1:0] piece_rot, test_rot, rand_bits;
  wire [3:0] piece_x, board_wx;
  wire [4:0] piece_y, test_x, test_y, board_wy, board_shift_row;
  wire [2:0] board_wdata, lines_cleared;
  wire [15:0] test_cells;
  wire playing, collide, board_we, board_shift_en, start_clear;
  wire clear_busy, clear_done, clear_shift_req;
  wire [4:0] clear_shift_row;
  wire piece_locked, lfsr_step, bomb_done, bomb_req, no_charge;
  wire [3:0] charges, level, combo;
  wire [7:0] lines;
  wire [23:0] score_bcd;
  wire freeze_active, chaos_reverse, chaos_fast;
  wire [2:0] freeze_remaining, chaos_remaining;
  wire [4:0] chaos_countdown;
  wire video_on;
  wire [9:0] pixel_x, pixel_y;
  wire [6:0] seg_pattern;
  reg [15:0] seed_q;
  reg lock_pending_q;

  // Keep the original lock classification until the asynchronous row scan ends.
  // score_combo currently consumes piece_locked together with clear_done.
  always @(posedge clk) begin
    if (rst) begin
      seed_q <= 16'd1;
      lock_pending_q <= 1'b0;
    end else begin
      seed_q <= seed_q + 16'd1;
      if (piece_locked) lock_pending_q <= 1'b1;
      else if (clear_done) lock_pending_q <= 1'b0;
    end
  end

  uart_rx u_uart_rx (
    .clk(clk), .rst(rst), .rx(UART_TXD_IN), .rx_data(host_rx_data),
    .rx_valid(host_rx_valid), .rx_error(host_rx_error)
  );
  host_input u_host_input (
    .clk(clk), .rst(rst), .rx_data(host_rx_data), .rx_valid(host_rx_valid),
    .host_keys(host_keys), .link_ok(link_ok)
  );
  button_control u_button_control (
    .clk(clk), .rst(rst), .btn_raw({BTNC,BTND,BTNU,BTNR,BTNL}),
    .sw_select(SW[1]), .sw_pause(SW[15]), .sw_demo(SW[2]),
    .host_keys(host_keys), .link_ok(link_ok), .move_left(move_left),
    .move_right(move_right), .rotate(rotate), .soft_drop(soft_drop),
    .use_bomb(use_bomb), .use_freeze(use_freeze), .pause_level(pause),
    .select_level(select_powerup), .demo_level(demo_mode)
  );
  // FREEZE blocks gravity, but held soft drop remains a manual fall request.
  // Mask the registered enable again at its consumer to discard stale ticks
  // on pause/freeze activation and after releasing soft drop during FREEZE.
  timers u_timers (
    .clk(clk), .rst(rst), .level(level), .soft_drop(soft_drop),
    .freeze_active(freeze_active && !soft_drop), .chaos_fast(chaos_fast),
    .pause(pause || !playing), .demo_mode(demo_mode),
    .tick_pixel(tick_pixel), .tick_fall(tick_fall), .tick_second(tick_second)
  );
  lfsr u_lfsr (
    .clk(clk), .rst(rst),
    .seed_load((game_state == `S_START_MENU) && rotate && !pause),
    .seed(seed_q), .step(lfsr_step), .piece_type(new_type), .rand_bits(rand_bits)
  );
  game_fsm u_game_fsm (
    .clk(clk), .rst(rst), .move_left(move_left && !pause),
    .move_right(move_right && !pause), .rotate(rotate && !pause),
    .pause(pause), .chaos_reverse(chaos_reverse),
    .tick_fall(tick_fall && !pause && (!freeze_active || soft_drop)),
    .collide(collide), .new_type(new_type), .bomb_req(bomb_req),
    .clear_shift_req(clear_shift_req), .clear_shift_row(clear_shift_row),
    .clear_done(clear_done), .game_state(game_state), .playing(playing),
    .piece_type(piece_type), .next_type(next_type), .piece_rot(piece_rot),
    .piece_x(piece_x), .piece_y(piece_y), .test_x(test_x), .test_y(test_y),
    .test_rot(test_rot), .board_we(board_we), .board_wx(board_wx),
    .board_wy(board_wy), .board_wdata(board_wdata),
    .board_shift_en(board_shift_en), .board_shift_row(board_shift_row),
    .start_clear(start_clear), .piece_locked(piece_locked),
    .bomb_done(bomb_done), .lfsr_step(lfsr_step)
  );
  tetromino u_test_tetromino (
    .piece_type(piece_type), .piece_rot(test_rot), .cells(test_cells)
  );
  collision u_collision (
    .test_x(test_x), .test_y(test_y), .cells(test_cells),
    .board(board), .collide(collide)
  );
  board_memory u_board_memory (
    .clk(clk), .rst(rst), .we(board_we), .wx(board_wx), .wy(board_wy),
    .wdata(board_wdata), .shift_en(board_shift_en),
    .shift_row(board_shift_row), .board(board)
  );
  line_clear u_line_clear (
    .clk(clk), .rst(rst), .start(start_clear), .board(board),
    .busy(clear_busy), .done(clear_done), .shift_req(clear_shift_req),
    .shift_row(clear_shift_row), .lines_cleared(lines_cleared)
  );
  score_combo u_score_combo (
    .clk(clk), .rst(rst), .clear_done(clear_done), .lines_cleared(lines_cleared),
    .piece_locked(clear_done && (lock_pending_q || piece_locked)),
    .score_bcd(score_bcd), .lines(lines), .level(level), .combo(combo)
  );
  powerup_controller u_powerup_controller (
    .clk(clk), .rst(rst), .tick_second(tick_second && !pause),
    .playing(playing), .pause(pause), .clear_done(clear_done),
    .lines_cleared(lines_cleared), .use_bomb(use_bomb),
    .use_freeze(use_freeze), .bomb_done(bomb_done), .charges(charges),
    .bomb_req(bomb_req), .freeze_active(freeze_active),
    .freeze_remaining(freeze_remaining), .no_charge(no_charge)
  );
  chaos_controller u_chaos_controller (
    .clk(clk), .rst(rst), .tick_second(tick_second && !pause),
    .playing(playing), .rand_bits(rand_bits), .chaos_reverse(chaos_reverse),
    .chaos_fast(chaos_fast), .chaos_countdown(chaos_countdown),
    .chaos_remaining(chaos_remaining)
  );
  vga_sync u_vga_sync (
    .clk(clk), .rst(rst), .tick_pixel(tick_pixel), .hsync(VGA_HS),
    .vsync(VGA_VS), .video_on(video_on), .pixel_x(pixel_x), .pixel_y(pixel_y)
  );
  vga_renderer u_vga_renderer (
    .clk(clk), .rst(rst), .pixel_x(pixel_x), .pixel_y(pixel_y),
    .video_on(video_on), .board(board), .piece_type(piece_type),
    .next_type(next_type), .piece_rot(piece_rot), .piece_x(piece_x),
    .piece_y(piece_y), .score_bcd(score_bcd), .level(level), .combo(combo),
    .game_state(game_state), .charges(charges), .select_level(select_powerup),
    .freeze_active(freeze_active), .freeze_remaining(freeze_remaining),
    .chaos_reverse(chaos_reverse), .chaos_fast(chaos_fast),
    .chaos_countdown(chaos_countdown), .chaos_remaining(chaos_remaining),
    .paused(pause), .vga_r(VGA_R), .vga_g(VGA_G), .vga_b(VGA_B)
  );
  seven_segment u_seven_segment (
    .clk(clk), .rst(rst), .score_bcd(score_bcd), .an(AN), .seg(seg_pattern)
  );
  assign {CA,CB,CC,CD,CE,CF,CG} = seg_pattern;
  assign DP = 1'b1;
  assign LED = {link_ok, 9'd0, (chaos_reverse | chaos_fast), freeze_active, charges};
endmodule

`default_nettype wire
