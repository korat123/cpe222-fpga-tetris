
`default_nettype none
`include "tetris_defs.vh"

module tetris_top #(
  // Optional P5 features (AGENTS.md §1): 0 = off, the game behaves as without them.
  parameter GHOST_EN        = 1,          // ghost piece (#58)
  parameter CLEAR_ANIM_EN   = 1,          // line clear animation (#60)
  parameter CLEAR_BURST     = 1,          // #60 round 2: 1 = burst over the game (no wait), 0 = hold 0.3 s
  parameter CLEAR_STEP_CLKS = 1_875_000,  // clear effect: 8 steps = 0.15 s (play test 2026-12-09)
  parameter NO_CHARGE_CLKS  = 100_000_000, // NO CHARGE message time, 1 s (#110)
  parameter BAG_EN          = 1,          // 7-bag randomizer, chosen in SETTINGS (#111); 0 = LFSR only
  parameter JUICE_EN        = 1,          // line-clear banner and warnings (#112)
  parameter MENU_BG_EN      = 1,          // dim pieces falling behind the main menu (#112)
  parameter BANNER_CLKS     = 150_000_000, // banner time, 1.5 s
  parameter HARD_DROP_EN    = 1,          // hard drop key (#113 round B); 0 = key ignored
  parameter LOCK_DELAY_CLKS = 0           // lock delay (#113 round B): off after play tests; 50_000_000 = 0.5 s
) (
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
  output wire        VGA_VS,

  output wire        UART_RXD_OUT     // game status to the laptop bridge (sound)
);

  // ------------------------------------------------------------
  // Reset and demo controls
  // ------------------------------------------------------------
  // Two resets (menu plan 2026-12-09):
  //   hard_rst = CPU_RESET: everything, including the high score and the laptop link.
  //   rst      = hard_rst or menu_control's game reset (RESTART / MAIN MENU / SW0): only the
  //              game modules, so the high score, the bridge link and the sound keep running.
  wire hard_rst;
  wire rst;
  wire pause;
  wire demo_mode;
  wire select_powerup;

  assign hard_rst  = ~CPU_RESETN;

  // SW0 is an asynchronous switch: two flip-flops before it is used as a game reset.
  reg sw0_meta_q, sw0_q;
  always @(posedge CLK100MHZ) begin
    if (hard_rst) begin
      sw0_meta_q <= 1'b0;
      sw0_q      <= 1'b0;
    end else begin
      sw0_meta_q <= SW[0];
      sw0_q      <= sw0_meta_q;
    end
  end
  wire        menu_game_rst;
  wire        fsm_rotate;
  wire [1:0]  menu_sel;
  // SETTINGS (#111): kept through game resets, defaults after CPU_RESET.
  wire        settings;
  wire [3:0]  set_row;
  wire [3:0]  set_level;
  wire        set_bag;
  wire [1:0]  set_chaos;
  wire        set_ghost;
  wire        set_demo;
  wire [2:0]  set_sfx;      // #113: laptop volumes 0-5
  wire [2:0]  set_music;
  wire        set_cb;
  wire        quit;
  wire [23:0] high_bcd;
  wire        new_record;
  wire        menu_move;
  wire        menu_select;
  assign rst       = hard_rst | menu_game_rst;

  // UART host input and board controls share the project's input-conditioning path.
  wire [7:0] host_rx_data;
  wire host_rx_valid;
  wire host_rx_error;
  wire [8:0] host_keys;
  wire link_ok;
  wire move_left;
  wire move_right;
  wire rotate;
  wire soft_drop;
  wire use_bomb;
  wire use_freeze;
  wire up_level;       // #113: BTNU or host UP, menus move up
  wire confirm;        // #113: BTNC tap, menu select
  wire hard_drop_key;  // #113 round B: host HARD (Space / pad B) pressed
  wire host_select;    // #113 round B: host SELECT (Space) pressed, menu select
  wire hard_drop = hard_drop_key && (HARD_DROP_EN != 0);

  uart_rx u_uart_rx (
    .clk      (CLK100MHZ),
    .rst      (hard_rst),
    .rx       (UART_TXD_IN),
    .rx_data  (host_rx_data),
    .rx_valid (host_rx_valid),
    .rx_error (host_rx_error)
  );

  host_input u_host_input (
    .clk      (CLK100MHZ),
    .rst      (hard_rst),
    .rx_data  (host_rx_data),
    .rx_valid (host_rx_valid),
    .host_keys(host_keys),
    .link_ok  (link_ok)
  );

  button_control u_button_control (
    .clk          (CLK100MHZ),
    .rst          (hard_rst),
    .btn_raw      ({BTNC, BTND, BTNU, BTNR, BTNL}),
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
    .demo_level   (demo_mode),
    .up_level     (up_level),
    .confirm      (confirm),
    .hard_drop    (hard_drop_key),
    .host_select  (host_select)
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
  wire [4:0] piece_x;   // signed box x
  wire [4:0] piece_y;
  wire [4:0] test_x;
  wire [4:0] test_y;
  wire [1:0] test_rot;
  wire [15:0] test_cells;
  wire [15:0] test_shape;
  wire bomb_active;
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
  wire [3:0] charges;
  wire bomb_req;
  wire freeze_active;
  wire [2:0] freeze_remaining;
  wire no_charge;
  reg lock_pending_q;

  // NO CHARGE (#110): powerup_controller's 1-clock pulse is held so the
  // renderer can show the message for NO_CHARGE_CLKS; a new pulse restarts it.
  reg [26:0] no_charge_q;
  always @(posedge CLK100MHZ) begin
    if (rst)
      no_charge_q <= 27'd0;
    else if (no_charge)
      no_charge_q <= NO_CHARGE_CLKS[26:0];
    else if (no_charge_q != 27'd0)
      no_charge_q <= no_charge_q - 27'd1;
  end
  wire no_charge_show = (no_charge_q != 27'd0);

  // The row scanner finishes after the FSM's lock pulse. Present both events
  // together to score_combo, while keeping post-bomb scans out of the combo.
  always @(posedge CLK100MHZ) begin
    if (rst)
      lock_pending_q <= 1'b0;
    else if (piece_locked)
      lock_pending_q <= 1'b1;
    else if (clear_done)
      lock_pending_q <= 1'b0;
  end

  powerup_controller u_powerup_controller (
    .clk              (CLK100MHZ),
    .rst              (rst),
    .tick_second      (tick_second && !pause),
    .playing          (playing),
    .pause            (pause),
    .clear_done       (clear_done),
    .lines_cleared    (lines_cleared),
    .use_bomb         (use_bomb),
    .use_freeze       (use_freeze),
    .bomb_done        (bomb_done),
    .charges          (charges),
    .bomb_req         (bomb_req),
    .freeze_active    (freeze_active),
    .freeze_remaining (freeze_remaining),
    .no_charge        (no_charge)
  );

  assign chaos_active = chaos_reverse | chaos_fast;

  timers u_timers (
    .clk           (CLK100MHZ),
    .rst           (rst),
    .level         (level),
    .soft_drop     (soft_drop),
    // Soft drop is a manual action and remains available during FREEZE.
    .freeze_active (freeze_active && !soft_drop),
    .chaos_fast    (chaos_fast),
    .pause         (pause || !playing),
    .demo_mode     (demo_mode | set_demo),   // SW2 or SETTINGS DEMO TIMER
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
    .rst       (hard_rst),
    .seed_load (1'b0),
    .seed      (16'h0001),
    .step      (lfsr_step),
    .piece_type(lfsr_piece_type),
    .rand_bits (rand_bits)
  );

  // RANDOM setting (#111): 7-bag or the plain LFSR. The bag restarts with each
  // game; reroll keeps its first piece changing until START is pressed.
  wire [2:0] new_piece_type;
  generate
    if (BAG_EN != 0) begin : g_bag
      wire [2:0] bag_piece_type;
      piece_bag u_piece_bag (
        .clk       (CLK100MHZ),
        .rst       (rst),
        .reroll    (game_state == `S_START_MENU && !fsm_rotate),
        .step      (lfsr_step),
        .piece_type(bag_piece_type)
      );
      assign new_piece_type = set_bag ? bag_piece_type : lfsr_piece_type;
    end else begin : g_no_bag
      assign new_piece_type = lfsr_piece_type;
    end
  endgenerate

  tetromino u_test_tetromino (
    .piece_type (piece_type),
    .piece_rot  (test_rot),
    .cells      (test_shape)
  );
  // A bomb is one cell: four copies of box cell (0,0) at (test_x, test_y).
  assign test_cells = bomb_active ? 16'h0000 : test_shape;

  collision u_collision (
    .test_x (test_x),
    .test_y (test_y),
    .cells  (test_cells),
    .board  (board),
    .collide(collide)
  );

  game_fsm #(.LOCK_DELAY_CLKS(LOCK_DELAY_CLKS)) u_game_fsm (
    .clk              (CLK100MHZ),
    .rst              (rst),
    .move_left        (move_left),
    .move_right       (move_right),
    .rotate           (fsm_rotate && !pause),
    .hard_drop        (hard_drop && !pause),
    .pause            (pause),
    .chaos_reverse    (chaos_reverse),
    // Discard an already registered tick when pause/FREEZE takes effect.
    .tick_fall        (tick_fall && !pause && (!freeze_active || soft_drop)),
    .collide          (collide),
    .new_type         (new_piece_type),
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
    .lfsr_step        (lfsr_step),
    .bomb_active      (bomb_active)
  );

  // ------------------------------------------------------------
  // Optional P5 features (rtl/features/)
  // ------------------------------------------------------------
  // clear_anim holds start_clear while full rows play their animation.
  wire        line_clear_start;
  wire [19:0] anim_rows;
  wire [2:0]  anim_step;
  generate
    if (CLEAR_ANIM_EN != 0) begin : g_clear_anim
      clear_anim #(.STEP_CLKS(CLEAR_STEP_CLKS), .HOLD_EN(CLEAR_BURST == 0)) u_clear_anim (
        .clk      (CLK100MHZ),
        .rst      (rst),
        .start_in (start_clear),
        .board    (board),
        .paused   (pause),
        .start_out(line_clear_start),
        .anim_rows(anim_rows),
        .anim_step(anim_step)
      );
    end else begin : g_no_clear_anim
      assign line_clear_start = start_clear;
      assign anim_rows        = 20'd0;
      assign anim_step        = 3'd0;
    end
  endgenerate

  wire [4:0] ghost_y;
  wire       ghost_valid;
  generate
    if (GHOST_EN != 0) begin : g_ghost
      ghost_piece u_ghost_piece (
        .clk        (CLK100MHZ),
        .rst        (rst),
        .piece_type (piece_type),
        .piece_rot  (piece_rot),
        .piece_x    (piece_x),
        .piece_y    (piece_y),
        .bomb_active(bomb_active),
        .board      (board),
        .ghost_y    (ghost_y),
        .ghost_valid(ghost_valid)
      );
    end else begin : g_no_ghost
      assign ghost_y     = 5'd0;
      assign ghost_valid = 1'b0;
    end
  endgenerate

  // Line-clear banner (#112): DOUBLE/TRIPLE/TETRIS, points, COMBO, LEVEL UP.
  wire        banner_on;
  wire [1:0]  banner_big;
  wire [15:0] banner_pts;
  wire [3:0]  banner_combo;
  wire [3:0]  banner_level;
  generate
    if (JUICE_EN != 0) begin : g_juice
      juice_events #(.BANNER_CLKS(BANNER_CLKS)) u_juice_events (
        .clk          (CLK100MHZ),
        .rst          (rst),
        .clear_done   (clear_done),
        .lines_cleared(lines_cleared),
        .piece_clear  (lock_pending_q),
        .combo        (combo),
        .level        (level),
        .banner_on    (banner_on),
        .banner_big   (banner_big),
        .banner_pts   (banner_pts),
        .banner_combo (banner_combo),
        .banner_level (banner_level)
      );
    end else begin : g_no_juice
      assign banner_on    = 1'b0;
      assign banner_big   = 2'd0;
      assign banner_pts   = 16'h0000;
      assign banner_combo = 4'd0;
      assign banner_level = 4'd0;
    end
  endgenerate

  line_clear u_line_clear (
    .clk          (CLK100MHZ),
    .rst          (rst),
    .start        (line_clear_start),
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
    .piece_locked     (clear_done && (lock_pending_q || piece_locked)),
    .bomb_cell_removed(bomb_cell_removed),
    .start_level      (set_level),
    .score_bcd        (score_bcd),
    .lines            (total_lines),
    .level            (level),
    .combo            (combo)
  );

  // Held in reset in the main menu, so the first CHAOS wait uses the SETTINGS and START LEVEL
  // chosen there (play test 2026-12-09), not the ones of the menu-entry reset.
  chaos_controller u_chaos_controller (
    .clk             (CLK100MHZ),
    .rst             (rst | (game_state == `S_START_MENU)),
    .tick_second     (tick_second),
    .playing         (playing),
    .rand_bits       (rand_bits),
    .chaos_en        (set_chaos != 2'd0),
    .chaos_hard      (set_chaos == 2'd2),
    .level           (level),
    .chaos_reverse   (chaos_reverse),
    .chaos_fast      (chaos_fast),
    .chaos_countdown (chaos_countdown),
    .chaos_remaining (chaos_remaining)
  );

  // ------------------------------------------------------------
  // VGA synchronization
  // ------------------------------------------------------------
  wire video_on;
  wire hsync_c;
  wire vsync_c;
  wire [3:0] vga_r_c;
  wire [3:0] vga_g_c;
  wire [3:0] vga_b_c;
  wire [9:0] pixel_x;
  wire [9:0] pixel_y;

  vga_sync u_vga_sync (
    .clk       (CLK100MHZ),
    .rst       (hard_rst),
    .tick_pixel(tick_pixel),
    .hsync     (hsync_c),
    .vsync     (vsync_c),
    .video_on  (video_on),
    .pixel_x   (pixel_x),
    .pixel_y   (pixel_y)
  );

  // ------------------------------------------------------------
  // ------------------------------------------------------------
  // VGA renderer
  // ------------------------------------------------------------
  vga_renderer #(.WARN_EN(JUICE_EN), .MENU_BG_EN(MENU_BG_EN), .CLEAR_BURST(CLEAR_BURST)) u_vga_renderer (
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
    .lines           (total_lines),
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
    .bomb_active     (bomb_active),
    .bomb_blast      (bomb_done),
    .menu_sel        (menu_sel),
    .banner_on       (banner_on),
    .banner_big      (banner_big),
    .banner_pts      (banner_pts),
    .banner_combo    (banner_combo),
    .banner_level    (banner_level),
    .settings        (settings),
    .set_row         (set_row),
    .set_level       (set_level),
    .set_bag         (set_bag),
    .set_chaos       (set_chaos),
    .set_ghost       (set_ghost),
    .set_demo        (set_demo),
    .set_sfx         (set_sfx),
    .set_music       (set_music),
    .set_cb          (set_cb),
    .high_bcd        (high_bcd),
    .new_record      (new_record),
    .ghost_y         (ghost_y),
    .ghost_valid     (ghost_valid && set_ghost),   // SETTINGS GHOST
    .anim_rows       (anim_rows),
    .anim_step       (anim_step),
    .no_charge_show  (no_charge_show),
    .quit            (quit),

    .vga_r           (vga_r_c),
    .vga_g           (vga_g_c),
    .vga_b           (vga_b_c)
  );

  // VGA sync output registers (board test 2026-12-08): hsync/vsync came
  // from counter compares and glitched between clock edges, which an analog
  // monitor sees as a torn/broken picture. They are now registered (10 ns
  // later, 1/4 pixel). RGB stays combinational: the renderer is a ~27 ns
  // path that only changes every 4 clocks (tick_pixel), so registering it at
  // 100 MHz fails timing; it would need a pipelined renderer.
  reg vga_hs_q;
  reg vga_vs_q;
  always @(posedge CLK100MHZ) begin
    if (hard_rst) begin
      vga_hs_q <= 1'b1;
      vga_vs_q <= 1'b1;
    end else begin
      vga_hs_q <= hsync_c;
      vga_vs_q <= vsync_c;
    end
  end
  // QUIT: LEDs and 7-seg off until any key is pressed; the renderer draws the
  // QUIT screen (black, dim title, PRESS ANY KEY, #110).
  assign VGA_R  = vga_r_c;
  assign VGA_G  = vga_g_c;
  assign VGA_B  = vga_b_c;
  assign VGA_HS = vga_hs_q;
  assign VGA_VS = vga_vs_q;

  assign LED = quit ? 16'h0000 : {link_ok, 9'b0, chaos_active, freeze_active, charges};

  // Show the live game score on the board's seven-segment display.
  wire [7:0] seg_an;
  wire [6:0] seg_pattern;
  seven_segment u_seven_segment (
    .clk      (CLK100MHZ),
    .rst      (hard_rst),
    .score_bcd(score_bcd),
    .an       (seg_an),
    .seg      (seg_pattern)
  );

  // seven_segment.seg is {g,f,e,d,c,b,a} (INTERFACES.md): CA = a = seg[0].
  assign {CG, CF, CE, CD, CC, CB, CA} = quit ? 7'b111_1111 : seg_pattern;
  assign DP = 1'b1;
  assign AN = quit ? 8'hFF : seg_an;

  // Main menu / game over / QUIT / high score.
  menu_control u_menu_control (
    .clk         (CLK100MHZ),
    .rst         (hard_rst),
    .sw_reset    (sw0_q),
    .game_state  (game_state),
    .score_bcd   (score_bcd),
    .down        (soft_drop),
    .up          (up_level),
    // A BTNC tap and host SELECT (Space) select only on the menu screens; in play the
    // tap just swaps BOMB/FREEZE and Space only drops the piece. Pad B (HARD alone) never selects.
    .select      (rotate | ((confirm | host_select) &&
                            (game_state == `S_START_MENU || game_state == `S_GAME_OVER))),
    .any_key     (rotate | move_left | move_right | soft_drop | use_bomb | use_freeze | confirm |
                  hard_drop_key | host_select),
    .game_rst    (menu_game_rst),
    .fsm_rotate  (fsm_rotate),
    .menu_sel    (menu_sel),
    .quit        (quit),
    .high_bcd    (high_bcd),
    .new_record  (new_record),
    .menu_move   (menu_move),
    .menu_select (menu_select),
    .settings    (settings),
    .set_row     (set_row),
    .set_level   (set_level),
    .set_bag     (set_bag),
    .set_chaos   (set_chaos),
    .set_ghost   (set_ghost),
    .set_demo    (set_demo),
    .set_sfx     (set_sfx),
    .set_music   (set_music),
    .set_cb      (set_cb)
  );

  // Game status to the laptop (sound effects and music in bridge.py).
  wire [7:0] status_byte;
  wire       status_start;
  wire       status_busy;
  host_status u_host_status (
    .clk            (CLK100MHZ),
    .rst            (hard_rst),
    // lock_pending_q tells a piece's row scan from the post-bomb scan (no sound there).
    .line_clear     (clear_done && lock_pending_q && lines_cleared != 3'd0),
    .lock           (clear_done && lock_pending_q && lines_cleared == 3'd0),
    .explode        (bomb_done),
    .menu_move      (menu_move),
    .menu_select    (menu_select),
    .combo          (combo),
    .level          (level),
    .bomb           (bomb_active),
    .freeze         (freeze_active),
    .chaos          (chaos_reverse | chaos_fast),
    .paused         (pause),
    .over           (game_state == `S_GAME_OVER),
    .menu           (game_state == `S_START_MENU),
    .playing        (playing),
    .chaos_countdown(chaos_countdown),
    .chaos_remaining(chaos_remaining),
    .sfx            (set_sfx),
    .music          (set_music),
    .tx_busy        (status_busy),
    .tx_data        (status_byte),
    .tx_start       (status_start)
  );
  uart_tx u_uart_tx (
    .clk      (CLK100MHZ),
    .rst      (hard_rst),
    .tx_data  (status_byte),
    .tx_start (status_start),
    .tx       (UART_RXD_OUT),
    .busy     (status_busy)
  );

endmodule

`default_nettype wire
