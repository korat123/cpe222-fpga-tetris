// vga_renderer.v — v6: full-screen main menu; board, falling piece, next piece, score/status UI,
// power-up / CHAOS / FREEZE hints and a centred status box (layout A,
// docs/research/falling-block-ui.md).
//
// Pipeline (board test 2026-12-09): v4 drove RGB combinationally, so at each
// 16 px tile edge the new column (fast path) met the old character (slow path)
// for ~20 ns and a thin bar appeared after LEVEL/LINES/COMBO. v5 computes the
// colour in four registered stages at 100 MHz and drives RGB from a flip-flop:
//   S1 geometry (cell row/col, tile, box flags) -> S2 board row, piece hits,
//   characters -> S3 board column, glyph bits -> S4 colour = rgb_q -> pins.
// S0 registers pixel_x (minus the screen-shake offset), pixel_y and video_on.
// pixel_x/pixel_y hold for 4 clocks (tick_pixel), so the 5-clock latency still shows
// each pixel for a full, glitch-free pixel time, 1.25 pixels after HS/VS.
// Text: 16 px tiles (5x7 glyph at 2x), tile = pixel_x[9:4], pixel_y[8:4];
// box titles: 32 px tiles (glyph at 4x).
// P5 #110 centring: a glyph is drawn at the left of its tile, so text centred
// by tiles sat 3-7 px left. Each centred line now shifts its tiles so the INK
// is centred on x 320: small text by txt_off (-3 px for an even number of
// characters, +5 px for odd), big text by -6 px (all big titles are even).
`default_nettype none
`include "tetris_defs.vh"

module vga_renderer #(
  parameter FLASH_CLKS = 25_000_000,  // white 3x3 flash after a bomb, 0.25 s
  parameter WARN_EN    = 1,           // #112: CHAOS 3-2-1, FREEZE ending blink, DANGER
  parameter MENU_BG_EN = 1,           // #112: dim pieces falling behind the main menu
  parameter CLEAR_BURST = 0           // #60 round 2: 1 = line clear burst (flash, sparkles,
                                      // frame glow, screen shake); 0 = old middle-out wipe
) (
  input  wire          clk,
  input  wire          rst,
  input  wire [9:0]    pixel_x,
  input  wire [9:0]    pixel_y,
  input  wire          video_on,
  input  wire [599:0]  board,
  input  wire [2:0]    piece_type,
  input  wire [2:0]    next_type,
  input  wire [1:0]    piece_rot,
  input  wire [4:0]    piece_x,       // signed: box may hang left of the board
  input  wire [4:0]    piece_y,
  input  wire [23:0]   score_bcd,
  input  wire [3:0]    level,
  input  wire [7:0]    lines,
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
  input  wire          bomb_active,   // the active piece is a 1-cell bomb at piece_x/y
  input  wire          bomb_blast,    // pulse: blast centred on piece_x/y just finished
  input  wire [1:0]    menu_sel,      // menu_control: menu 0 START GAME / 1 SETTINGS / 2 QUIT;
                                      // game over 0 RESTART / 1 MAIN MENU
  input  wire          banner_on,     // juice_events: line-clear banner (#112)
  input  wire [1:0]    banner_big,    // 0 none, 1 DOUBLE, 2 TRIPLE, 3 TETRIS
  input  wire [15:0]   banner_pts,    // points, 4 BCD digits
  input  wire [3:0]    banner_combo,  // 0 = no COMBO line
  input  wire [3:0]    banner_level,  // 0 = no LEVEL UP line
  input  wire          settings,      // menu_control: SETTINGS screen open (#111)
  input  wire [3:0]    set_row,       // menu_control: selected SETTINGS row 0-8
  input  wire [3:0]    set_level,     // SETTINGS values, shown on the SETTINGS screen
  input  wire          set_bag,
  input  wire [1:0]    set_chaos,
  input  wire          set_ghost,
  input  wire          set_demo,
  input  wire [2:0]    set_sfx,       // #113: laptop volumes 0-5, shown as 5 squares
  input  wire [2:0]    set_music,
  input  wire          set_cb,        // COLOURS CB: Okabe-Ito piece palette
  input  wire [23:0]   high_bcd,      // menu_control: best score (BCD)
  input  wire          new_record,    // menu_control: this game beat the high score
  input  wire [4:0]    ghost_y,       // ghost_piece: landing box top (P5 #58)
  input  wire          ghost_valid,   // ghost_piece: 1 = draw the ghost
  input  wire [19:0]   anim_rows,     // clear_anim: bit y = row y is vanishing (P5 #60)
  input  wire [2:0]    anim_step,     // clear_anim: 0-7
  input  wire          no_charge_show,// top: NO CHARGE message for ~1 s (P5 #110)
  input  wire          quit,          // menu_control: QUIT screen (P5 #110)
  output wire [3:0]    vga_r,
  output wire [3:0]    vga_g,
  output wire [3:0]    vga_b
);
  // Board: x 220..419, y 50..449, 20 px cells with a 1 px gap; 2 px frame.
  localparam [9:0] BOARD_X = 10'd220;
  localparam [9:0] BOARD_Y = 10'd50;
  // Next box: 4x4 cells of 16 px at x 552..615, y 104..167; frame 2 px.
  localparam [9:0] NEXT_X = 10'd496;   // HUD H1: right column, under NEXT (row 4)
  localparam [9:0] NEXT_Y = 10'd88;

  localparam [11:0] COLOR_BG     = 12'h012;
  localparam [11:0] COLOR_EMPTY  = 12'h013;
  localparam [11:0] COLOR_BORDER = 12'h79b;  // 1.9:1 -> brighter frame for projectors
  localparam [11:0] COLOR_SLOT   = 12'h346;  // empty charge slot
  localparam [11:0] COLOR_I = 12'h2de;
  localparam [11:0] COLOR_O = 12'hfc1;
  localparam [11:0] COLOR_T = 12'ha5f;
  localparam [11:0] COLOR_S = 12'h2c5;
  localparam [11:0] COLOR_Z = 12'he44;
  localparam [11:0] COLOR_J = 12'h38f;
  localparam [11:0] COLOR_L = 12'hf71;
  // Text colours (index used by the tile map).
  localparam [3:0] C_DIM = 4'd0, C_WHITE = 4'd1, C_STATUS = 4'd2, C_WARN = 4'd3,
                   C_ICE = 4'd4, C_CHARGE = 4'd5, C_SLOT = 4'd6,
                   // BOMB letters while a charge is ready (rainbow, mockup 3b-A)
                   C_RED = 4'd7, C_ORANGE = 4'd8, C_YELLOW = 4'd9, C_GREEN = 4'd10,
                   C_QUIT = 4'd11;   // PRESS ANY KEY on the QUIT screen

  // COLOURS CB (#111): Okabe-Ito colours, told apart with red-green colour
  // blindness (mockup cb-palettes, option A).
  localparam [11:0] CB_I = 12'h5be;   // sky blue
  localparam [11:0] CB_O = 12'hfe4;   // yellow
  localparam [11:0] CB_T = 12'hc7a;   // reddish purple
  localparam [11:0] CB_S = 12'h0a7;   // bluish green
  localparam [11:0] CB_Z = 12'hd50;   // vermillion
  localparam [11:0] CB_J = 12'h07b;   // blue
  localparam [11:0] CB_L = 12'he90;   // orange
  function [11:0] piece_color;
    input [2:0] t;
    input       cb;
    begin
      case (t)
        `P_I: piece_color = cb ? CB_I : COLOR_I;
        `P_O: piece_color = cb ? CB_O : COLOR_O;
        `P_T: piece_color = cb ? CB_T : COLOR_T;
        `P_S: piece_color = cb ? CB_S : COLOR_S;
        `P_Z: piece_color = cb ? CB_Z : COLOR_Z;
        `P_J: piece_color = cb ? CB_J : COLOR_J;
        `P_L: piece_color = cb ? CB_L : COLOR_L;
        default: piece_color = COLOR_EMPTY;
      endcase
    end
  endfunction

  function [11:0] text_color;
    input [3:0] c;
    begin
      case (c)
        C_WHITE:  text_color = 12'hfff;
        C_RED:    text_color = 12'hf22;
        C_ORANGE: text_color = 12'hf81;
        C_YELLOW: text_color = 12'hfe2;
        C_GREEN:  text_color = 12'h2d4;
        C_STATUS: text_color = 12'hfc1;
        C_WARN:   text_color = 12'hf3c;
        C_ICE:    text_color = 12'h8ef;
        C_CHARGE: text_color = 12'hfc1;
        C_SLOT:   text_color = COLOR_SLOT;
        C_QUIT:   text_color = 12'h345;
        default:  text_color = 12'h8ab;
      endcase
    end
  endfunction

  // 5x7 font, one row (5 bits, MSB = left). Characters are ASCII; 8'h01 is a
  // filled square (charge) and 8'h02 an empty square (slot).
  function [4:0] glyph_row;
    input [7:0] ch;
    input [2:0] r;
    reg [34:0] g;
    begin
      case (ch)
        "0": g = 35'b01110_10001_10011_10101_11001_10001_01110;
        "1": g = 35'b00100_01100_00100_00100_00100_00100_01110;
        "2": g = 35'b01110_10001_00001_00010_00100_01000_11111;
        "3": g = 35'b11110_00001_00001_01110_00001_00001_11110;
        "4": g = 35'b00010_00110_01010_10010_11111_00010_00010;
        "5": g = 35'b11111_10000_11110_00001_00001_10001_01110;
        "6": g = 35'b00110_01000_10000_11110_10001_10001_01110;
        "7": g = 35'b11111_00001_00010_00100_01000_01000_01000;
        "8": g = 35'b01110_10001_10001_01110_10001_10001_01110;
        "9": g = 35'b01110_10001_10001_01111_00001_00010_01100;
        "A": g = 35'b01110_10001_10001_11111_10001_10001_10001;
        "B": g = 35'b11110_10001_10001_11110_10001_10001_11110;
        "C": g = 35'b01110_10001_10000_10000_10000_10001_01110;
        "D": g = 35'b11110_10001_10001_10001_10001_10001_11110;
        "E": g = 35'b11111_10000_10000_11110_10000_10000_11111;
        "F": g = 35'b11111_10000_10000_11110_10000_10000_10000;
        "G": g = 35'b01110_10001_10000_10111_10001_10001_01111;
        "H": g = 35'b10001_10001_10001_11111_10001_10001_10001;
        "I": g = 35'b01110_00100_00100_00100_00100_00100_01110;
        "L": g = 35'b10000_10000_10000_10000_10000_10000_11111;
        "M": g = 35'b10001_11011_10101_10101_10001_10001_10001;
        "N": g = 35'b10001_11001_10101_10011_10001_10001_10001;
        "O": g = 35'b01110_10001_10001_10001_10001_10001_01110;
        "P": g = 35'b11110_10001_10001_11110_10000_10000_10000;
        "Q": g = 35'b01110_10001_10001_10001_10101_10010_01101;
        "R": g = 35'b11110_10001_10001_11110_10100_10010_10001;
        "S": g = 35'b01111_10000_10000_01110_00001_00001_11110;
        "T": g = 35'b11111_00100_00100_00100_00100_00100_00100;
        "U": g = 35'b10001_10001_10001_10001_10001_10001_01110;
        "V": g = 35'b10001_10001_10001_10001_10001_01010_00100;
        "W": g = 35'b10001_10001_10001_10101_10101_11011_10001;
        "X": g = 35'b10001_10001_01010_00100_01010_10001_10001;
        "Y": g = 35'b10001_10001_01010_00100_00100_00100_00100;
        "Z": g = 35'b11111_00001_00010_00100_01000_10000_11111;
        "/": g = 35'b00001_00010_00010_00100_01000_01000_10000;
        ">": g = 35'b01000_00100_00010_00001_00010_00100_01000;
        "J": g = 35'b00111_00010_00010_00010_00010_10010_01100;
        "K": g = 35'b10001_10010_10100_11000_10100_10010_10001;
        "!": g = 35'b00100_00100_00100_00100_00100_00000_00100;
        "+": g = 35'b00000_00100_00100_11111_00100_00100_00000;
        "-": g = 35'b00000_00000_00000_11111_00000_00000_00000;
        ":": g = 35'b00000_01100_01100_00000_01100_01100_00000;
        8'h01: g = 35'b11111_11111_11111_11111_11111_11111_11111;
        8'h02: g = 35'b11111_10001_10001_10001_10001_10001_11111;
        default: g = 35'd0;
      endcase
      glyph_row = g[34 - 5*r -: 5];
    end
  endfunction

  // Character i (0-based) of a string literal of n characters.
  function [7:0] str_ch;
    input [8*12-1:0] s;
    input [3:0] n;
    input [5:0] i;
    begin
      str_ch = s[8*({2'b00, n} - 6'd1 - i) +: 8];
    end
  endfunction

  // Like str_ch for up to 32 characters (SETTINGS help line).
  function [7:0] lstr_ch;
    input [8*32-1:0] s;
    input [5:0] n;
    input [5:0] i;
    begin
      lstr_ch = s[8*({2'b00, n} - 8'd1 - {2'b00, i}) +: 8];
    end
  endfunction

  // SETTINGS help line (row 27) for the selected row, centred like the menu
  // lines: odd length starts at column (41 - n) / 2, even at 20 - n / 2.
  function [7:0] help_ch;
    input [3:0] r;
    input [5:0] c;
    begin
      help_ch = " ";
      case (r)
        4'd0: if (c >= 6'd8  && c < 6'd33) help_ch = lstr_ch("FIRST LEVEL OF EVERY GAME", 6'd25, c - 6'd8);
        4'd1: if (c >= 6'd6  && c < 6'd35) help_ch = lstr_ch("7-BAG: FAIR   LFSR: PURE LUCK", 6'd29, c - 6'd6);
        4'd2: if (c >= 6'd6  && c < 6'd34) help_ch = lstr_ch("EVENT EVERY 30 S  HARD: 15 S", 6'd28, c - 6'd6);
        4'd3: if (c >= 6'd7  && c < 6'd33) help_ch = lstr_ch("SHOW WHERE THE PIECE LANDS", 6'd26, c - 6'd7);
        4'd4: if (c >= 6'd7  && c < 6'd33) help_ch = lstr_ch("GAME SECONDS RUN 4X FASTER", 6'd26, c - 6'd7);
        4'd5: if (c >= 6'd10 && c < 6'd30) help_ch = lstr_ch("SOUND EFFECTS VOLUME", 6'd20, c - 6'd10);
        4'd6: if (c >= 6'd7  && c < 6'd33) help_ch = lstr_ch("MUSIC VOLUME - 3 S PREVIEW", 6'd26, c - 6'd7);
        4'd7: if (c >= 6'd8  && c < 6'd32) help_ch = lstr_ch("COLOUR BLIND SAFE PIECES", 6'd24, c - 6'd8);
        default: if (c >= 6'd10 && c < 6'd31) help_ch = lstr_ch("BACK TO THE MAIN MENU", 6'd21, c - 6'd10);
      endcase
    end
  endfunction

  function [7:0] digit_ch;
    input [3:0] d;
    begin
      digit_ch = 8'h30 + {4'd0, d};
    end
  endfunction

  // Quotient and remainder of v / 5 for v = 0..127, written as tables.
  function [4:0] div5_q;
    input [6:0] v;
    integer t, q;
    begin
      div5_q = 5'd0;
      for (t = 0; t < 128; t = t + 1) begin
        q = t / 5;
        if (v == t[6:0]) div5_q = q[4:0];
      end
    end
  endfunction

  function [2:0] div5_r;
    input [6:0] v;
    integer t, r;
    begin
      div5_r = 3'd0;
      for (t = 0; t < 128; t = t + 1) begin
        r = t % 5;
        if (v == t[6:0]) div5_r = r[2:0];
      end
    end
  endfunction

  // CHAOS fire theme (mockup round3 5-A): dark red at the top to orange at
  // the bottom, by 64 px band (py[8:6]); no flashing.
  function [11:0] fire_bg;
    input [2:0] b;
    begin
      case (b)
        3'd0, 3'd1: fire_bg = 12'h200;
        3'd2, 3'd3: fire_bg = 12'h300;
        3'd4:       fire_bg = 12'h400;
        3'd5:       fire_bg = 12'h510;
        3'd6:       fire_bg = 12'h620;
        default:    fire_bg = 12'h830;
      endcase
    end
  endfunction
  function [11:0] fire_empty;
    input [2:0] b;
    begin
      case (b)
        3'd0, 3'd1, 3'd2: fire_empty = 12'h300;
        3'd3, 3'd4:       fire_empty = 12'h400;
        3'd5:             fire_empty = 12'h410;
        3'd6:             fire_empty = 12'h510;
        default:          fire_empty = 12'h610;
      endcase
    end
  endfunction

  // CHAOS grid lines: one red step darker than the empty cell of the same
  // band, so the grid shows in every band.
  function [11:0] fire_line;
    input [2:0] b;
    begin
      case (b)
        3'd0, 3'd1, 3'd2: fire_line = 12'h200;
        3'd3, 3'd4, 3'd5: fire_line = 12'h300;
        3'd6:             fire_line = 12'h400;
        default:          fire_line = 12'h500;
      endcase
    end
  endfunction

  // FREEZE over the CHAOS theme: icy red empty cells by band.
  function [11:0] ice_fire_empty;
    input [2:0] b;
    begin
      case (b)
        3'd0, 3'd1, 3'd2: ice_fire_empty = 12'h423;
        3'd3, 3'd4:       ice_fire_empty = 12'h523;
        3'd5:             ice_fire_empty = 12'h534;
        3'd6:             ice_fire_empty = 12'h634;
        default:          ice_fire_empty = 12'h734;
      endcase
    end
  endfunction

  // Bomb sprite (mockup 3b-B): a rainbow disc with diagonal stripes, a white
  // rim and a spark on top, drawn inside one 20 px cell (offsets ox, oy).
  function [8:0] sq5;            // a*a for 0..19
    input [4:0] a;
    begin sq5 = a * a; end
  endfunction
  function [11:0] rainbow;       // stripe ((ox + oy) mod 18) / 3
    input [5:0] d;
    reg [5:0] m;
    begin
      m = (d >= 6'd36) ? d - 6'd36 : (d >= 6'd18) ? d - 6'd18 : d;
      case (m)
        6'd0, 6'd1, 6'd2:    rainbow = 12'hf22;
        6'd3, 6'd4, 6'd5:    rainbow = 12'hf81;
        6'd6, 6'd7, 6'd8:    rainbow = 12'hfe2;
        6'd9, 6'd10, 6'd11:  rainbow = 12'h2d4;
        6'd12, 6'd13, 6'd14: rainbow = 12'h39f;
        default:             rainbow = 12'ha4f;
      endcase
    end
  endfunction

  // ------------------------------------------------------------------
  // Small binary -> decimal conversions (inputs change slowly).
  // ------------------------------------------------------------------
  wire [3:0] level_tens  = (level >= 4'd10) ? 4'd1 : 4'd0;
  wire [3:0] level_ones  = (level >= 4'd10) ? level - 4'd10 : level;
  wire [3:0] combo_tens  = (combo >= 4'd10) ? 4'd1 : 4'd0;
  wire [3:0] combo_ones  = (combo >= 4'd10) ? combo - 4'd10 : combo;
  wire [7:0] lines_h8    = lines / 8'd100;
  wire [7:0] lines_r8    = lines % 8'd100;
  wire [7:0] lines_t8    = lines_r8 / 8'd10;
  wire [7:0] lines_o8    = lines_r8 % 8'd10;
  wire [4:0] chaos_t5    = chaos_countdown / 5'd10;
  wire [4:0] chaos_o5    = chaos_countdown % 5'd10;
  wire unused_hi = &{1'b0, lines_h8[7:4], lines_t8[7:4], lines_o8[7:4], chaos_t5[4], chaos_o5[4]};
  wire       chaos_on    = chaos_reverse | chaos_fast;
  wire       ready       = (charges != 4'd0);   // a power-up can be used now
  wire       in_menu     = (game_state == `S_START_MENU);
  wire       in_over     = (game_state == `S_GAME_OVER);
  wire       in_play     = !in_menu && !in_over && (game_state != `S_RESET);

  // Status box mode: game over > paused. The main menu is a full screen
  // (menu plan 2026-12-09, mockup m2), not a box.
  localparam [1:0] M_NONE = 2'd0, M_PAUSE = 2'd2, M_OVER = 2'd3;
  // CHAOS 3-2-1 (#112, mockup side.html): the last 3 s before an event a big
  // digit replaces "03 S" under CHAOS IN and the board frame turns pink.
  wire cd_show  = (WARN_EN != 0) && in_play && !chaos_on &&
                  (chaos_countdown != 5'd0) && (chaos_countdown <= 5'd3);
  // Line-clear banner (#112, mockup side.html L): left of the board, never over
  // it. Big word 4x on big row 9 (y 288); small lines centred on x 112, stacked
  // with no gaps from text row 21 (under a big word) or 18: +points, COMBO, LEVEL UP.
  wire ban_show = banner_on && in_play;
  reg [4:0] ban_r_pts, ban_r_combo, ban_r_level;   // text row of each line (31 = none)
  always @(posedge clk) begin
    ban_r_pts   <= (banner_big != 2'd0) ? 5'd21 : 5'd18;
    ban_r_combo <= (banner_combo == 4'd0) ? 5'd31 : (banner_big != 2'd0) ? 5'd23 : 5'd20;
    ban_r_level <= (banner_level == 4'd0) ? 5'd31 :
                   ((banner_big != 2'd0) ? 5'd21 : 5'd18) + ((banner_combo != 4'd0) ? 5'd4 : 5'd2);
  end
  // DANGER (#112, mockup b8): a locked cell in board rows 0-3 (registered).
  reg danger_q;
  always @(posedge clk) danger_q <= (WARN_EN != 0) && in_play && (board[119:0] != 120'd0);
  wire [1:0] box_mode = in_over ? M_OVER : (paused && !in_menu) ? M_PAUSE : M_NONE;
  // PAUSED box: x 216..423 (board 220..419 plus 4 px), y 176..271.
  // GAME OVER box (P5 #110, mockup a4): the board frame width x 218..421, so
  // the right HUD stays visible, y 110..335; 2 px border.
  wire [9:0] box_x0 = (box_mode == M_OVER) ? 10'd218 : 10'd216;
  wire [9:0] box_x1 = (box_mode == M_OVER) ? 10'd422 : 10'd424;
  wire [9:0] box_y0 = (box_mode == M_OVER) ? 10'd110 : 10'd176;
  wire [9:0] box_y1 = (box_mode == M_OVER) ? 10'd336 : 10'd272;
  // NO CHARGE box (P5 #110, mockup b6) over BOMB/FREEZE: x 22..195, y 116..153.
  wire nc_on   = no_charge_show && !in_menu && !in_over;

  // ==================================================================
  // S0: screen shake (#60 round 2). While a line-clear burst plays, the whole picture moves
  // left/right by a few pixels: 4 px for a TETRIS, 2 px for 2-3 lines, 1 px for 1 line,
  // getting smaller each step. Done on a register so S1 timing does not change.
  // ==================================================================
  reg [2:0] burst_lines_q;                  // number of rows in anim_rows (0-4)
  integer   bi;
  reg [2:0] burst_cnt;
  always @* begin
    burst_cnt = 3'd0;
    for (bi = 0; bi < 20; bi = bi + 1)
      burst_cnt = burst_cnt + {2'b00, anim_rows[bi]};
  end
  always @(posedge clk) burst_lines_q <= burst_cnt;
  wire       burst_on  = (CLEAR_BURST != 0) && (anim_rows != 20'd0);
  wire [2:0] shake_amp = (burst_lines_q >= 3'd4) ? 3'd4 : (burst_lines_q >= 3'd2) ? 3'd2 : 3'd1;
  wire [2:0] shake_dec = {1'b0, anim_step[2:1]};
  wire [2:0] shake_mag = (shake_amp > shake_dec) ? shake_amp - shake_dec : 3'd0;
  wire [9:0] shake_dx  = (!burst_on || paused) ? 10'd0 :
                         anim_step[0] ? (10'd0 - {7'd0, shake_mag}) : {7'd0, shake_mag};
  reg  [9:0] px, py;
  reg        von;
  always @(posedge clk) begin
    px  <= pixel_x - shake_dx;
    py  <= pixel_y;
    von <= rst ? 1'b0 : video_on;
  end

  // ==================================================================
  // S1: geometry from px / py.
  // ==================================================================
  wire       in_board_x = (px >= BOARD_X) && (px < BOARD_X + 10'd200);
  wire       in_board_y = (py >= BOARD_Y) && (py < BOARD_Y + 10'd400);
  wire       in_frame   = (px >= BOARD_X - 10'd2) && (px < BOARD_X + 10'd202) &&
                          (py >= BOARD_Y - 10'd2) && (py < BOARD_Y + 10'd402);
  wire [9:0] bx10 = px - BOARD_X;
  wire [9:0] by10 = py - BOARD_Y;
  wire [7:0] bx   = bx10[7:0];               // 0..199 inside the board
  wire [8:0] by   = by10[8:0];               // 0..399 inside the board
  // v / 20 = (v >> 2) / 5 as a table: 1-2 LUT levels instead of a carry chain.
  wire [6:0] bx4 = {1'b0, bx[7:2]};
  wire [6:0] by4 = by[8:2];
  wire [4:0] col5 = div5_q(bx4);
  wire [2:0] cxr  = div5_r(bx4);
  wire [4:0] row  = div5_q(by4);
  wire [2:0] cyr  = div5_r(by4);
  // Gap = first or last pixel of a 20 px cell (offset 0 or 19).
  wire cell_gap = (cxr == 3'd0 && bx[1:0] == 2'd0) || (cxr == 3'd4 && bx[1:0] == 2'd3) ||
                  (cyr == 3'd0 && by[1:0] == 2'd0) || (cyr == 3'd4 && by[1:0] == 2'd3);
  wire unused_div = &{1'b0, col5[4], bx10[9:8], by10[9]};

  // The next piece is drawn at rotation 0 from the box's top-left; shift it so
  // it is centred (P5 #110): T S Z J L are 3x2 at the top-left (+8, +16),
  // O is 2x2 in the middle columns (0, +16), I is 4x1 on row 1 (0, +8).
  wire [9:0] next_dx = (next_type == `P_I || next_type == `P_O) ? 10'd0 : 10'd8;
  wire [9:0] next_dy = (next_type == `P_I) ? 10'd8 : 10'd16;
  wire [9:0] nx10 = px - NEXT_X - next_dx;
  wire [9:0] ny10 = py - NEXT_Y - next_dy;
  wire next_ok = (nx10[9:6] == 4'd0) && (ny10[9:6] == 4'd0);
  wire in_next  = (px >= NEXT_X) && (px < NEXT_X + 10'd64) &&
                  (py >= NEXT_Y) && (py < NEXT_Y + 10'd64);
  wire in_nfrm  = (px >= NEXT_X - 10'd2) && (px < NEXT_X + 10'd66) &&
                  (py >= NEXT_Y - 10'd2) && (py < NEXT_Y + 10'd66);
  wire next_gap = (nx10[3:0] == 4'd0) || (nx10[3:0] == 4'd15) ||
                  (ny10[3:0] == 4'd0) || (ny10[3:0] == 4'd15);

  wire in_box  = (box_mode != M_NONE) && (px >= box_x0) && (px < box_x1) &&
                 (py >= box_y0) && (py < box_y1);
  wire box_edge = (px < box_x0 + 10'd2) || (px >= box_x1 - 10'd2) ||
                  (py < box_y0 + 10'd2) || (py >= box_y1 - 10'd2);
  wire in_nc   = nc_on && (px >= 10'd22) && (px < 10'd196) &&
                 (py >= 10'd116) && (py < 10'd154);
  wire nc_edge = (px < 10'd24) || (px >= 10'd194) ||
                 (py < 10'd118) || (py >= 10'd152);
  // GAME OVER text lines (P5 #110), off the 16 px tile rows, in two groups:
  // 1 SCORE 012350 y 208, 2 HIGH  031200 / NEW RECORD 232 (SCORE and HIGH on
  // one 16 px column grid: labels left, digits in the same columns), a gap,
  // 3 RESTART 280, 4 MAIN MENU 304. ov_dy = pixel row inside the line.
  reg [2:0] ov_line;
  reg [9:0] ov_dy;
  always @* begin
    ov_line = 3'd0;
    ov_dy   = 10'd0;
    if      (py >= 10'd208 && py < 10'd222) begin ov_line = 3'd1; ov_dy = py - 10'd208; end
    else if (py >= 10'd232 && py < 10'd246) begin ov_line = 3'd2; ov_dy = py - 10'd232; end
    else if (py >= 10'd280 && py < 10'd294) begin ov_line = 3'd3; ov_dy = py - 10'd280; end
    else if (py >= 10'd304 && py < 10'd318) begin ov_line = 3'd4; ov_dy = py - 10'd304; end
  end
  wire unused_ov = &{1'b0, ov_dy[9:4], ov_dy[0]};

  // Small text tiles, shifted per line so the ink is centred (see header):
  // tile column c starts at pixel x = 16c - txt_off.
  localparam [9:0] OFF_EVEN = 10'h3fd;   // -3: even number of characters
  localparam [9:0] OFF_ODD  = 10'd5;     // +5: odd number of characters
  wire [4:0] prow = py[8:4];
  // SETTINGS (#111): help lines 0 1 5 7 have an odd number of characters.
  wire help_odd = (set_row == 4'd0) || (set_row == 4'd1) || (set_row == 4'd8);
  reg  [9:0] txt_off;
  always @* begin
    txt_off = 10'd0;
    if (quit)                                       // PRESS ANY KEY (13)
      txt_off = OFF_ODD;
    else if (in_menu && settings)                   // SETTINGS: hints odd, help line by length
      txt_off = (prow == 5'd25 || (prow == 5'd27 && help_odd)) ? OFF_ODD : OFF_EVEN;
    else if (in_menu)                               // HIGH odd; options, hints, footer even
      txt_off = (prow == 5'd11) ? OFF_ODD : OFF_EVEN;
    else if (in_box)                                // box lines: SCORE/HIGH share one 12-char grid
      txt_off = (box_mode == M_OVER && (ov_line == 3'd1 || ov_line == 3'd2)) ? OFF_EVEN : OFF_ODD;
    else if (prow == 5'd1)                          // SCORE 123456 (12)
      txt_off = OFF_EVEN;
    else if (nc_on && prow == 5'd8 && px < 10'd216)
      txt_off = 10'd8;                              // NO CHARGE centred on x 109
    else if (ban_show && px < 10'd216 && prow >= 5'd18)   // banner: +950 / COMBO X3 even; +1250, X12, LEVEL UP odd
      txt_off = (prow == ban_r_pts)   ? (banner_pts[15:12] != 4'd0 ? OFF_ODD : OFF_EVEN) :
                (prow == ban_r_combo) ? (banner_combo >= 4'd10 ? OFF_ODD : OFF_EVEN) : OFF_ODD;
    else if (px < 10'd218)                          // HUD H1 left column, centred on x 112 (13-char lines end at x 217)
      case (prow)
        5'd4, 5'd5, 5'd6: txt_off = OFF_ODD;        // POWER, 5 slots, READY / CLEAR 5 LINES
        5'd10:            txt_off = OFF_EVEN;       // FREEZE 4 S
        5'd12:            txt_off = ((chaos_on && chaos_reverse) || set_chaos == 2'd0) ? OFF_ODD : OFF_EVEN;
        5'd26:            txt_off = OFF_ODD;        // B HARD DROP
        5'd25, 5'd27:     txt_off = OFF_EVEN;       // A ROTATE, D-PAD MOVE
        default:          txt_off = 10'd0;          // >BOMB X / >FREEZE Y keep their columns
      endcase
    else                                            // HUD H1 right column, centred on x 528
      case (prow)
        5'd12, 5'd15, 5'd16, 5'd18: txt_off = OFF_ODD;   // LEVEL, LINES, 030, COMBO
        5'd4, 5'd13, 5'd19, 5'd21, 5'd22: txt_off = OFF_EVEN;   // NEXT, 04, 03, HIGH, 031200
        default: txt_off = 10'd0;
      endcase
  end
  wire [9:0] txt_x = px + txt_off;
  // Bar behind the selected SETTINGS row (text row 6 + 2 * set_row): x 120..519,
  // 6 px above to 12 px below the 14 px glyphs.
  wire [9:0] bar_y0 = 10'd90 + {1'b0, set_row, 5'd0};
  wire bar_on = in_menu && settings && (px >= 10'd120) && (px < 10'd520) &&
                (py >= bar_y0) && (py < bar_y0 + 10'd26);
  // Big text tiles: titles centred on 320 (-6); banner word on big row 9 left
  // of x 320 from x 22 (-22); HUD H1 CHAOS seconds on big row 7 left of x 216,
  // centred on x 112: "12 S" from x 54 (-54), "5 S" from x 70 (-70).
  wire chaos_two = !chaos_on && (chaos_countdown >= 5'd10);
  // The CHAOS group (label, seconds, bar) shows only while a game runs with CHAOS on;
  // CHAOS OFF shows the label CHAOS OFF, GAME OVER shows nothing (H1 e2e review).
  wire chaos_hud = in_play && !quit && (set_chaos != 2'd0);
  wire big7_left = chaos_hud && (py[8:5] == 4'd7) && (px < 10'd216);
  wire [9:0] big_x = px - ((py[8:5] == 4'd9 && px < 10'd320) ? 10'd22 :
                           big7_left ? (chaos_two ? 10'd54 : 10'd70) : 10'd6);
  // CHAOS bar (HUD H1): x 36..187, y 262..267. The fill is the part of the wait
  // (or of the event) still to go: full when a wait or an event starts.
  // cd_full_q / rem_full_q remember the start value (a jump up = a new start);
  // width = (value * K) >> 3 with K ~ 152 * 8 / start value, at most 152 px.
  reg  [4:0] cd_prev_q, cd_full_q;
  reg  [2:0] rem_prev_q, rem_full_q;
  reg  [11:0] cbar_p_q;
  reg  [7:0] cbar_w_q;
  reg  [6:0] k_full;
  reg  [7:0] k_len;
  always @* begin
    case (cd_full_q)
      5'd25:   k_full = 7'd49;
      5'd20:   k_full = 7'd61;
      5'd15:   k_full = 7'd81;
      5'd13:   k_full = 7'd94;
      5'd10:   k_full = 7'd122;
      default: k_full = 7'd41;                      // 30 s
    endcase
    case (rem_full_q)
      3'd6:    k_len = 8'd203;
      3'd7:    k_len = 8'd174;
      default: k_len = 8'd243;                      // 5 s
    endcase
  end
  always @(posedge clk) begin
    cd_prev_q  <= chaos_countdown;
    rem_prev_q <= chaos_remaining;
    if (rst || in_menu || chaos_countdown > cd_prev_q) cd_full_q <= chaos_countdown;
    if (rst || chaos_remaining > rem_prev_q)            rem_full_q <= chaos_remaining;
    cbar_p_q <= chaos_on ? {9'd0, chaos_remaining} * {4'd0, k_len} : {7'd0, chaos_countdown} * {5'd0, k_full};
    cbar_w_q <= (cbar_p_q[11:3] > 9'd152) ? 8'd152 : cbar_p_q[10:3];
  end
  wire unused_cbar = &{1'b0, cbar_p_q[2:0]};
  wire cbar_on   = chaos_hud && (py >= 10'd262) && (py < 10'd268) &&
                   (px >= 10'd36) && (px < 10'd188);
  wire cbar_fill = (px < 10'd36 + {2'b00, cbar_w_q});
  wire unused_tx = &{1'b0, txt_x[0], big_x[1:0], px[1:0]};

  // ---- FREEZE effect geometry (mockup freeze-C) ----
  // Frame counter: +1 each time py returns to 0 (one step per frame).
  reg [9:0] frame_q;
  // ---- Menu background (#112 B5): dim pieces falling slowly behind the menu ----
  // 10 lanes of 64 px (4 cells of 16 px, 1 px gap); each lane moves down 1 px
  // every 2 frames from its own phase (lane x 40). Each 64 px block of a lane
  // holds a piece about 1 time in 5; a hash of (lane, block) picks type and rotation.
  wire [3:0]  mb_lane = px[9:6];
  wire [8:0]  mb_y    = py[8:0] - frame_q[9:1] + {mb_lane, 5'd0} + {2'b00, mb_lane, 3'd0};
  wire [6:0]  mb_key  = {mb_lane, mb_y[8:6]};
  wire [6:0]  mb_m    = mb_key * 7'd37 + 7'd11;
  wire [6:0]  mb_h    = mb_m ^ {3'b000, mb_m[6:3]};
  wire [2:0]  mb_type = (mb_h[1:0] == 2'd0) ? mb_h[6:4] : 3'd0;   // 0 = no piece
  // Stage 1 registers the slot; stage 2 looks up the shape (timing: two clocks).
  reg  [2:0]  mb1_type;
  reg  [1:0]  mb1_rot, mb1_cx, mb1_cy;
  always @(posedge clk) begin
    mb1_type <= ((MENU_BG_EN != 0) && (px[3:0] != 4'd15) && (mb_y[3:0] != 4'd15)) ? mb_type : 3'd0;
    mb1_rot  <= mb_h[3:2];
    mb1_cx   <= px[5:4];
    mb1_cy   <= mb_y[5:4];
  end
  wire [15:0] mb_cells;
  tetromino u_menu_shape (.piece_type(mb1_type), .piece_rot(mb1_rot), .cells(mb_cells));
  reg mb_hit;
  integer mi;
  always @* begin
    mb_hit = 1'b0;
    for (mi = 0; mi < 4; mi = mi + 1)
      if (mb_cells[4*mi+2 +: 2] == mb1_cx && mb_cells[4*mi +: 2] == mb1_cy)
        mb_hit = 1'b1;
  end
  wire [2:0] mbg2 = (mb_hit && mb1_type != 3'd0) ? mb1_type : 3'd0;   // aligned with stage 2
  // FREEZE ending (#112): in the last 2 s the freeze look and its label blink
  // (frame_q[4]: 16 frames on, 16 off = ~1.9 Hz, under the 3 Hz flash limit);
  // fz_vis replaces freeze_active for drawing.
  wire fz_blink_off = (WARN_EN != 0) && (freeze_remaining <= 3'd2) && frame_q[4];
  wire fz_vis       = freeze_active && !fz_blink_off;
  reg       top_d;
  always @(posedge clk) begin
    if (rst) begin
      frame_q <= 10'd0;
      top_d   <= 1'b0;
    end else begin
      top_d <= (py == 10'd0);
      if (py == 10'd0 && !top_d) frame_q <= frame_q + 10'd1;
    end
  end
  // Snow: the screen is cut into 8x8 tiles that move down 1 px per frame;
  // a hash of the tile picks whether it holds a 2x2 flake and where.
  wire [9:0] snow_y = py - frame_q;
  wire [9:0] snow_x = px + {9'd0, snow_y[4]};       // slight zig-zag
  // Frost: icicles hang from the top edge in 4 px groups (lengths 2..9 px),
  // short spikes on the side edges, and a triangle in each corner.
  wire [5:0] ic_g   = bx[7:2];
  wire [3:0] ic_len = 4'd2 + {1'b0, ic_g[0] ^ ic_g[3], ic_g[1] ^ ic_g[5], ic_g[2] ^ ic_g[4]};
  wire       ic_on  = ((bx[1:0] == 2'd1) && (by < {5'd0, ic_len})) ||
                      ((bx[1:0] == 2'd2) && (by + 9'd2 < {5'd0, ic_len}));
  wire [6:0] fk     = by[8:2];
  wire [1:0] fl_v   = {fk[1] ^ fk[4], fk[0] ^ fk[3]};
  wire [1:0] fr_v   = {fk[2] ^ fk[5], fk[1] ^ fk[6]};
  wire [1:0] fl_len = (fl_v == 2'd3) ? 2'd1 : fl_v + 2'd1;  // 1..3
  wire [1:0] fr_len = (fr_v == 2'd3) ? 2'd1 : fr_v + 2'd1;
  wire [7:0] bx_r   = 8'd199 - bx;
  wire [8:0] by_b   = 9'd399 - by;
  wire       fr_l   = (by[1:0] == 2'd1) && (bx < {6'd0, fl_len});
  wire       fr_r   = (by[1:0] == 2'd3) && (bx_r < {6'd0, fr_len});
  wire [7:0] c_ax   = (bx < 8'd100) ? bx : bx_r;
  wire [8:0] c_ay   = (by < 9'd200) ? by : by_b;
  wire [9:0] c_sum  = {2'b00, c_ax} + {1'b0, c_ay};
  wire       corner = (c_ax < 8'd7) && (c_ay < 9'd7) && (c_sum < 10'd7);
  wire       frost_w = (ic_on && by < 9'd2) || (corner && c_sum < 10'd4);
  wire       frost_on = ic_on || fr_l || fr_r || corner;

  reg        s1_on, s1_inb, s1_frame, s1_innext, s1_nfrm, s1_gap, s1_ngap, s1_box, s1_edge;
  reg        s1_nok, s1_nc, s1_ncedge;
  reg [4:0]  s1_ox, s1_oy;   // pixel offset inside the 20 px cell
  reg [2:0]  s1_band;        // 64 px band for the CHAOS theme
  reg [6:0]  s1_scx, s1_scy; // snow tile
  reg [2:0]  s1_slx, s1_sly; // pixel inside the snow tile
  reg [1:0]  s1_frost;       // 0 none, 1 frost (light), 2 frost (white)
  reg [4:0]  s1_row;
  reg        s1_top4;                  // board rows 0-3 (DANGER tint)
  reg [3:0]  s1_col;
  reg [1:0]  s1_ncx, s1_ncy;
  reg [5:0]  s1_tcol;
  reg [4:0]  s1_trow;
  reg [2:0]  s1_gx, s1_gy;
  reg [2:0]  s1_ovl, s1_ovgy;
  reg        s1_bar, s1_cbar, s1_cfill;
  reg [1:0]  s1_bc;                   // big text colour: 0 gold, 1 white, 2 pink, 3 orange
  reg [2:0]  s2_mbg, s3_mbg;           // menu background piece type (0 = none)
  reg [4:0]  s1_bcol;
  reg [3:0]  s1_brow;
  reg [2:0]  s1_bgx, s1_bgy;
  always @(posedge clk) begin
    if (rst) s1_on <= 1'b0;
    else     s1_on <= von;
    s1_inb    <= in_board_x && in_board_y;
    s1_frame  <= in_frame;
    s1_innext <= in_next;
    s1_nfrm   <= in_nfrm;
    s1_gap    <= cell_gap;
    s1_ox     <= {cxr, 2'b00} + {3'b000, bx[1:0]};
    s1_band   <= py[8:6];
    s1_scx    <= snow_x[9:3];
    s1_scy    <= snow_y[9:3];
    s1_slx    <= snow_x[2:0];
    s1_sly    <= snow_y[2:0];
    s1_frost  <= !frost_on ? 2'd0 : frost_w ? 2'd2 : 2'd1;
    s1_oy     <= {cyr, 2'b00} + {3'b000, by[1:0]};
    s1_ngap   <= next_gap;
    s1_nok    <= next_ok;
    s1_nc     <= in_nc;
    s1_ncedge <= nc_edge;
    s1_row    <= row;
    s1_top4   <= (row < 5'd4);
    s1_col    <= col5[3:0];
    s1_ncx    <= nx10[5:4];
    s1_ncy    <= ny10[5:4];
    s1_tcol   <= txt_x[9:4];
    s1_trow   <= py[8:4];
    s1_gx     <= txt_x[3:1];
    s1_gy     <= py[3:1];
    s1_ovl    <= ov_line;
    s1_ovgy   <= ov_dy[3:1];
    s1_bc     <= !big7_left ? 2'd0 : chaos_on ? 2'd3 : cd_show ? 2'd2 : 2'd1;
    s1_cbar   <= cbar_on;
    s1_cfill  <= cbar_fill;
    s1_bar    <= bar_on;
    s1_bcol   <= big_x[9:5];
    s1_brow   <= py[8:5];
    s1_bgx    <= big_x[4:2];
    s1_bgy    <= py[4:2];
    s1_box    <= in_box;
    s1_edge   <= box_edge;
  end

  // ==================================================================
  // S2: board cell, piece hits and characters.
  // ==================================================================
  reg [29:0] row_cells;       // S2 picks the board row, S3 the column
  integer ri;
  always @* begin
    row_cells = 30'd0;
    for (ri = 0; ri < `BOARD_H; ri = ri + 1)
      if (s1_row == ri[4:0]) row_cells = board[ri*30 +: 30];
  end

  wire [15:0] active_cells;
  tetromino u_active_shape (.piece_type(piece_type), .piece_rot(piece_rot), .cells(active_cells));
  wire [5:0] adx = {2'b00, s1_col} - {piece_x[4], piece_x};   // signed difference
  wire [5:0] ady = {1'b0, s1_row} - {1'b0, piece_y};
  reg active_hit;
  integer ki;
  always @* begin
    active_hit = 1'b0;
    if (!bomb_active && piece_type != `P_EMPTY && adx[5:2] == 4'd0 && ady[5:2] == 4'd0)
      for (ki = 0; ki < 4; ki = ki + 1)
        if (active_cells[4*ki+2 +: 2] == adx[1:0] && active_cells[4*ki +: 2] == ady[1:0])
          active_hit = 1'b1;
  end

  // Ghost piece (P5 #58, mockup p5-A): the falling piece's cells at ghost_y,
  // or for a bomb the 3x3 it would clear: game_fsm centres the blast on the
  // cell below where the bomb stops (ghost_y + 1), or on row 19 at the floor.
  wire       ghost_on = ghost_valid && (game_state == `S_FALL);
  wire [5:0] gdy = {1'b0, s1_row} - {1'b0, ghost_y};
  reg ghost_hit;
  integer gi;
  always @* begin
    ghost_hit = 1'b0;
    if (ghost_on && !bomb_active && piece_type != `P_EMPTY && adx[5:2] == 4'd0 && gdy[5:2] == 4'd0)
      for (gi = 0; gi < 4; gi = gi + 1)
        if (active_cells[4*gi+2 +: 2] == adx[1:0] && active_cells[4*gi +: 2] == gdy[1:0])
          ghost_hit = 1'b1;
  end
  wire [4:0] gbx = {1'b0, s1_col} - {1'b0, piece_x[3:0]} + 5'd1;   // 0..2 = inside
  wire [5:0] gby = gdy + {5'd0, ghost_y == 5'd19};                 // 0..2 = inside
  wire ghost_bomb = ghost_on && bomb_active && (gbx <= 5'd2) && (gby <= 6'd2);
  // 2 px outline: offsets 1-2 and 17-18 (0 and 19 are the cell gap).
  wire ghost_edge = (s1_ox <= 5'd2) || (s1_ox >= 5'd17) || (s1_oy <= 5'd2) || (s1_oy >= 5'd17);

  // Line clear animation (P5 #60, mockup p5-B): ring 0 = columns 4,5 ...
  // ring 4 = columns 0,9; at step k the rings below k are already gone.
  wire [3:0] wipe_ring = (s1_col <= 4'd4) ? 4'd4 - s1_col : s1_col - 4'd5;
  wire       wipe_row  = (s1_row < 5'd20) && anim_rows[s1_row];
  // Burst (CLEAR_BURST): steps 0-1 the rows are white; then 4x4 px sparkles (white, some
  // gold) that thin out each step. Hash of the 4x4 block in the board and the step.
  wire [12:0] sp0 = {s1_row[2:0], s1_col, s1_ox[4:2], s1_oy[4:2]} ^ {anim_step, 10'h2b5};
  wire [12:0] sp1 = sp0 ^ {sp0[7:0], 5'd0};
  wire [12:0] sp2 = sp1 ^ {6'd0, sp1[12:6]};
  wire [12:0] sp  = sp2 ^ {sp2[9:0], 3'd0};
  reg  [3:0]  sp_keep;
  always @* begin
    case (anim_step)
      3'd2: sp_keep = 4'd13;
      3'd3: sp_keep = 4'd10;
      3'd4: sp_keep = 4'd7;
      3'd5: sp_keep = 4'd5;
      3'd6: sp_keep = 4'd3;
      default: sp_keep = 4'd1;
    endcase
  end
  wire unused_sp = &{1'b0, sp[12:6]};
  wire burst_px   = (anim_step < 3'd2) || (sp[3:0] < sp_keep);
  wire burst_gold = (anim_step >= 3'd2) && (sp[5:4] == 2'd0);
  wire wipe_hit   = wipe_row && ((CLEAR_BURST != 0) ? burst_px
                                                    : (wipe_ring < {1'b0, anim_step}));

  // Snow flake: xor-shift hash of the tile; 1 tile in 8 holds a flake.
  wire [13:0] sh0 = {s1_scy, s1_scx} ^ 14'h2a5b;
  wire [13:0] sh1 = sh0 ^ {sh0[8:0], 5'd0};
  wire [13:0] sh2 = sh1 ^ {7'd0, sh1[13:7]};
  wire [13:0] sh  = sh2 ^ {sh2[10:0], 3'd0};
  wire [2:0]  fl_ox = {1'b0, sh[5:4]} + {2'b00, sh[6]};    // 0..4
  wire [2:0]  fl_oy = {1'b0, sh[9:8]} + {2'b00, sh[10]};
  wire unused_sh = &{1'b0, sh[13], sh[11], sh[7], sh[3]};
  wire        flake = (sh[2:0] == 3'd0) &&
                      (s1_slx == fl_ox || s1_slx == fl_ox + 3'd1) &&
                      (s1_sly == fl_oy || s1_sly == fl_oy + 3'd1);

  // Bomb cell and sprite colour.
  wire       bomb_hit = bomb_active && (s1_col == piece_x[3:0]) && (s1_row == piece_y);
  wire [4:0] bax = (s1_ox >= 5'd10) ? {s1_ox[3:0], 1'b0} - 5'd19 : 5'd19 - {s1_ox[3:0], 1'b0};
  wire [4:0] bay = (s1_oy >= 5'd10) ? {s1_oy[3:0], 1'b0} - 5'd19 : 5'd19 - {s1_oy[3:0], 1'b0};
  wire [9:0] bd2 = {1'b0, sq5(bax)} + {1'b0, sq5(bay)};   // (2*dist)^2 from the centre
  reg  [11:0] bomb_col;
  reg         bomb_px;           // 1 = sprite pixel, 0 = empty cell colour
  always @* begin
    bomb_px  = 1'b1;
    bomb_col = 12'hfff;
    if (s1_ox == 5'd12 && s1_oy == 5'd2)       bomb_col = 12'hfe2;   // spark
    else if (s1_ox == 5'd13 && s1_oy == 5'd1)  bomb_col = 12'hf81;
    else if ((s1_ox == 5'd11 || s1_ox == 5'd12) && s1_oy == 5'd1) bomb_col = 12'hfff;
    else if (bd2 <= 10'd196) bomb_col = rainbow({1'b0, s1_ox} + {1'b0, s1_oy});
    else if (bd2 <= 10'd256) bomb_col = 12'hfff;                      // rim
    else bomb_px = 1'b0;
  end

  // White 3x3 flash for FLASH_CLKS after a blast, centred where it hit.
  reg [24:0] flash_q;
  reg [3:0]  flash_x_q;
  reg [4:0]  flash_y_q;
  always @(posedge clk) begin
    if (rst) begin
      flash_q   <= 25'd0;
      flash_x_q <= 4'd0;
      flash_y_q <= 5'd0;
    end else if (bomb_blast) begin
      flash_q   <= FLASH_CLKS[24:0];
      flash_x_q <= piece_x[3:0];
      flash_y_q <= piece_y;
    end else if (flash_q != 25'd0) begin
      flash_q <= flash_q - 25'd1;
    end
  end
  wire [4:0] fdx = {1'b0, s1_col} - {1'b0, flash_x_q} + 5'd1;   // 0..2 = inside
  wire [5:0] fdy = {1'b0, s1_row} - {1'b0, flash_y_q} + 6'd1;
  wire flash_hit = (flash_q != 25'd0) && (fdx <= 5'd2) && (fdy <= 6'd2);

  wire [15:0] next_cells;
  tetromino u_next_shape (.piece_type(next_type), .piece_rot(2'd0), .cells(next_cells));
  reg next_hit;
  integer ni;
  always @* begin
    next_hit = 1'b0;
    if (next_type != `P_EMPTY && s1_nok)
      for (ni = 0; ni < 4; ni = ni + 1)
        if (next_cells[4*ni+2 +: 2] == s1_ncx && next_cells[4*ni +: 2] == s1_ncy)
          next_hit = 1'b1;
  end

  // Small text tile map. otext = the character belongs to the status box.
  wire [5:0] tcol = s1_tcol;
  wire [4:0] trow = s1_trow;
  wire [3:0] srow     = trow[4:1] - 4'd3;          // SETTINGS row: text rows 6, 8 .. 22 -> 0..8
  wire       srow_sel = (srow == set_row);
  wire       lvl_ten  = (set_level >= 4'd10);
  wire [2:0] vol      = (srow == 4'd5) ? set_sfx : set_music;   // squares of the SFX / MUSIC rows
  reg [7:0] ch;
  reg [3:0] csel;
  reg       otext;
  // GAME OVER box text replaces the tile map in its columns on its lines.
  wire ov_text = (box_mode == M_OVER) && (s1_ovl != 3'd0) && s1_box;
  always @* begin
    ch = " ";
    csel = C_DIM;
    otext = 1'b0;
    if (quit) begin                                 // QUIT screen: PRESS ANY KEY
      csel = C_QUIT;
      if (trow == 5'd17) begin
        if (tcol >= 6'd14 && tcol < 6'd23) ch = str_ch("PRESS ANY", 4'd9, tcol - 6'd14);
        if (tcol >= 6'd24 && tcol < 6'd27) ch = str_ch("KEY", 4'd3, tcol - 6'd24);
      end
    end else if (in_menu && settings) begin         // SETTINGS screen (#111, mockup c1)
      if (trow >= 5'd6 && trow <= 5'd22 && !trow[0]) begin
        if (tcol == 6'd6 && srow_sel) begin ch = ">"; csel = C_WHITE; end
        if (tcol >= 6'd8 && tcol < 6'd20) begin       // label, left
          csel = srow_sel ? C_WHITE : C_DIM;
          case (srow)
            4'd0: if (tcol < 6'd19) ch = str_ch("START LEVEL", 4'd11, tcol - 6'd8);
            4'd1: if (tcol < 6'd14) ch = str_ch("RANDOM", 4'd6, tcol - 6'd8);
            4'd2: if (tcol < 6'd13) ch = str_ch("CHAOS", 4'd5, tcol - 6'd8);
            4'd3: if (tcol < 6'd13) ch = str_ch("GHOST", 4'd5, tcol - 6'd8);
            4'd4: if (tcol < 6'd18) ch = str_ch("DEMO TIMER", 4'd10, tcol - 6'd8);
            4'd5: if (tcol < 6'd11) ch = str_ch("SFX", 4'd3, tcol - 6'd8);
            4'd6: if (tcol < 6'd13) ch = str_ch("MUSIC", 4'd5, tcol - 6'd8);
            4'd7: if (tcol < 6'd15) ch = str_ch("COLOURS", 4'd7, tcol - 6'd8);
            default: if (tcol < 6'd12) ch = str_ch("BACK", 4'd4, tcol - 6'd8);
          endcase
        end
        if (tcol >= 6'd26 && tcol < 6'd32) begin      // value, right-aligned to column 31
          csel = srow_sel ? C_STATUS : C_DIM;
          case (srow)
            4'd0: begin
              if (tcol == 6'd30) ch = digit_ch(lvl_ten ? 4'd1 : 4'd0);
              if (tcol == 6'd31) ch = digit_ch(lvl_ten ? set_level - 4'd10 : set_level);
            end
            4'd1: if (set_bag) begin
                    if (tcol >= 6'd27) ch = str_ch("7-BAG", 4'd5, tcol - 6'd27);
                  end else begin
                    if (tcol >= 6'd28) ch = str_ch("LFSR", 4'd4, tcol - 6'd28);
                  end
            4'd2: case (set_chaos)
                    2'd0:    if (tcol >= 6'd29) ch = str_ch("OFF", 4'd3, tcol - 6'd29);
                    2'd2:    if (tcol >= 6'd28) ch = str_ch("HARD", 4'd4, tcol - 6'd28);
                    default: ch = str_ch("NORMAL", 4'd6, tcol - 6'd26);
                  endcase
            4'd3: if (set_ghost) begin
                    if (tcol >= 6'd30) ch = str_ch("ON", 4'd2, tcol - 6'd30);
                  end else begin
                    if (tcol >= 6'd29) ch = str_ch("OFF", 4'd3, tcol - 6'd29);
                  end
            4'd4: if (set_demo) begin
                    if (tcol >= 6'd30) ch = str_ch("ON", 4'd2, tcol - 6'd30);
                  end else begin
                    if (tcol >= 6'd29) ch = str_ch("OFF", 4'd3, tcol - 6'd29);
                  end
            4'd5, 4'd6: if (tcol >= 6'd27) begin         // 5 squares, SFX / MUSIC level filled
                    if (tcol - 6'd27 < {3'd0, vol}) ch = 8'h01;
                    else begin ch = 8'h02; csel = C_SLOT; end
                  end
            4'd7: if (set_cb) begin
                    if (tcol >= 6'd30) ch = str_ch("CB", 4'd2, tcol - 6'd30);
                  end else begin
                    ch = str_ch("NORMAL", 4'd6, tcol - 6'd26);
                  end
            default: ;
          endcase
        end
      end
      if (trow == 5'd25 && tcol >= 6'd7 && tcol < 6'd34)   // #113 key hint (27)
        ch = lstr_ch("UP/DOWN ROW  A/ENTER CHANGE", 6'd27, tcol - 6'd7);
      if (trow == 5'd27) begin                      // help for the selected row
        csel = C_SLOT;
        ch = help_ch(set_row, tcol);
      end
    end else if (in_menu) begin                     // full-screen main menu (mockup a1)
      case (trow)
        5'd11: begin                                // HIGH 031200
          if (tcol >= 6'd15 && tcol < 6'd19) ch = str_ch("HIGH", 4'd4, tcol - 6'd15);
          if (tcol >= 6'd20 && tcol < 6'd26) ch = digit_ch(high_bcd[4*(6'd25 - tcol) +: 4]);
        end
        5'd15: begin                                // >START GAME
          if (tcol == 6'd14 && menu_sel == 2'd0) begin ch = ">"; csel = C_WHITE; end
          if (tcol >= 6'd15 && tcol < 6'd25) begin
            ch = str_ch("START GAME", 4'd10, tcol - 6'd15); csel = (menu_sel == 2'd0) ? C_WHITE : C_DIM;
          end
        end
        5'd17: begin                                // >SETTINGS (#111)
          if (tcol == 6'd15 && menu_sel == 2'd1) begin ch = ">"; csel = C_WHITE; end
          if (tcol >= 6'd16 && tcol < 6'd24) begin
            ch = str_ch("SETTINGS", 4'd8, tcol - 6'd16); csel = (menu_sel == 2'd1) ? C_WHITE : C_DIM;
          end
        end
        5'd19: begin                                // >QUIT
          if (tcol == 6'd17 && menu_sel == 2'd2) begin ch = ">"; csel = C_WHITE; end
          if (tcol >= 6'd18 && tcol < 6'd22) begin
            ch = str_ch("QUIT", 4'd4, tcol - 6'd18); csel = (menu_sel == 2'd2) ? C_WHITE : C_DIM;
          end
        end
        5'd25:                                      // #113 key hint (28)
          if (tcol >= 6'd6 && tcol < 6'd34)
            ch = lstr_ch("UP/DOWN MOVE  A/ENTER SELECT", 6'd28, tcol - 6'd6);
        5'd27: begin                                // CPE222  NEXYS A7
          csel = C_SLOT;
          if (tcol >= 6'd12 && tcol < 6'd18) ch = str_ch("CPE222", 4'd6, tcol - 6'd12);
          if (tcol >= 6'd20 && tcol < 6'd28) ch = str_ch("NEXYS A7", 4'd8, tcol - 6'd20);
        end
        default: ;
      endcase
    end else if (ov_text) begin                     // GAME OVER box lines
      otext = 1'b1;
      case (s1_ovl)
        3'd1: begin                                 // SCORE 012350
          if (tcol >= 6'd14 && tcol < 6'd19) ch = str_ch("SCORE", 4'd5, tcol - 6'd14);
          if (tcol >= 6'd20 && tcol < 6'd26) begin
            ch = digit_ch(score_bcd[4*(6'd25 - tcol) +: 4]); csel = C_WHITE;
          end
        end
        3'd2: begin                                 // HIGH  031200 or NEW RECORD
          if (new_record) begin
            csel = C_STATUS;
            if (tcol >= 6'd15 && tcol < 6'd25) ch = str_ch("NEW RECORD", 4'd10, tcol - 6'd15);
          end else begin
            if (tcol >= 6'd14 && tcol < 6'd18) ch = str_ch("HIGH", 4'd4, tcol - 6'd14);
            if (tcol >= 6'd20 && tcol < 6'd26) ch = digit_ch(high_bcd[4*(6'd25 - tcol) +: 4]);
          end
        end
        3'd3: begin
          if (tcol == 6'd16 && menu_sel == 2'd0) begin ch = ">"; csel = C_WHITE; end
          if (tcol >= 6'd17 && tcol < 6'd24) begin
            ch = str_ch("RESTART", 4'd7, tcol - 6'd17); csel = (menu_sel == 2'd0) ? C_WHITE : C_DIM;
          end
        end
        3'd4: begin
          if (tcol == 6'd15 && menu_sel == 2'd1) begin ch = ">"; csel = C_WHITE; end
          if (tcol >= 6'd16 && tcol < 6'd25) begin
            ch = str_ch("MAIN MENU", 4'd9, tcol - 6'd16); csel = (menu_sel == 2'd1) ? C_WHITE : C_DIM;
          end
        end
        default: ;
      endcase
    end else if (ban_show && tcol < 6'd14 && trow >= 5'd18) begin   // banner lines, left of the board
      if (trow == ban_r_pts) begin                 // +950 / +1250, from column 5
        csel = C_WHITE;
        if (tcol == 6'd5) ch = "+";
        if (banner_pts[15:12] != 4'd0) begin
          if (tcol >= 6'd6 && tcol < 6'd10) ch = digit_ch(banner_pts[4*(6'd9 - tcol) +: 4]);
        end else begin
          if (tcol >= 6'd6 && tcol < 6'd9) ch = digit_ch(banner_pts[4*(6'd8 - tcol) +: 4]);
        end
      end
      if (trow == ban_r_combo) begin               // COMBO X3 / COMBO X12, from column 3
        csel = C_WARN;
        if (tcol >= 6'd3 && tcol < 6'd10) ch = str_ch("COMBO X", 4'd7, tcol - 6'd3);
        if (banner_combo >= 4'd10) begin
          if (tcol == 6'd10) ch = "1";
          if (tcol == 6'd11) ch = digit_ch(banner_combo - 4'd10);
        end else if (tcol == 6'd10) ch = digit_ch(banner_combo);
      end
      if (trow == ban_r_level) begin               // LEVEL UP 05, from column 2
        csel = C_STATUS;
        if (tcol >= 6'd2 && tcol < 6'd10) ch = str_ch("LEVEL UP", 4'd8, tcol - 6'd2);
        if (tcol == 6'd11) ch = (banner_level >= 4'd10) ? "1" : "0";
        if (tcol == 6'd12) ch = digit_ch(banner_level >= 4'd10 ? banner_level - 4'd10 : banner_level);
      end
    end else
    case (trow)
      5'd1: begin                                   // SCORE 123456, centred
        if (tcol >= 6'd14 && tcol < 6'd19) ch = str_ch("SCORE", 4'd5, tcol - 6'd14);
        if (tcol >= 6'd20 && tcol < 6'd26) begin
          ch = digit_ch(score_bcd[4*(6'd25 - tcol) +: 4]);
          csel = C_WHITE;
        end
      end
      // HUD H1 (#112, mockup round 5): left column centred on x 112 (tile 7),
      // right column on x 528 (tile 33); txt_off moves odd-length lines half a tile.
      5'd4: begin
        if (tcol >= 6'd5 && tcol < 6'd10)  ch = str_ch("POWER", 4'd5, tcol - 6'd5);
        if (tcol >= 6'd31 && tcol < 6'd35) ch = str_ch("NEXT", 4'd4, tcol - 6'd31);
      end
      5'd5: begin
        if (tcol >= 6'd5 && tcol < 6'd10) begin     // 5 charge slots
          if ({2'b00, charges} > tcol - 6'd5) begin ch = 8'h01; csel = C_CHARGE; end
          else begin ch = 8'h02; csel = C_SLOT; end
        end
      end
      5'd6: begin                                   // READY, or how to earn a charge
        if (ready) begin
          if (tcol >= 6'd5 && tcol < 6'd10) begin ch = str_ch("READY", 4'd5, tcol - 6'd5); csel = C_STATUS; end
        end else if (tcol >= 6'd1 && tcol < 6'd14)
          ch = lstr_ch("CLEAR 5 LINES", 6'd13, tcol - 6'd1);
      end
      5'd8: begin                                   // >BOMB   X  (controller key)
        if (nc_on) begin                            // NO CHARGE replaces BOMB/FREEZE
          if (tcol >= 6'd3 && tcol < 6'd12) begin
            ch = str_ch("NO CHARGE", 4'd9, tcol - 6'd3); csel = C_WHITE;
          end
        end else begin
          if (tcol == 6'd1 && !select_level) begin ch = ">"; csel = C_WHITE; end
          if (tcol >= 6'd2 && tcol < 6'd6) begin
            ch = str_ch("BOMB", 4'd4, tcol - 6'd2);
            csel = !ready ? C_DIM : (tcol == 6'd2) ? C_RED : (tcol == 6'd3) ? C_ORANGE :
                   (tcol == 6'd4) ? C_YELLOW : C_GREEN;
          end
          if (tcol == 6'd9) begin ch = "X"; csel = ready ? C_WHITE : C_DIM; end
        end
      end
      5'd9: begin                                   // >FREEZE Y
        if (!nc_on) begin
          if (tcol == 6'd1 && select_level) begin ch = ">"; csel = C_WHITE; end
          if (tcol >= 6'd2 && tcol < 6'd8) begin
            ch = str_ch("FREEZE", 4'd6, tcol - 6'd2);
            csel = ready ? C_ICE : C_DIM;
          end
          if (tcol == 6'd9) begin ch = "Y"; csel = ready ? C_ICE : C_DIM; end
        end
      end
      5'd10: begin                                  // FREEZE 4 S while it runs
        if (fz_vis && tcol >= 6'd2 && tcol < 6'd12) begin
          csel = C_ICE;
          if (tcol < 6'd8)        ch = str_ch("FREEZE", 4'd6, tcol - 6'd2);
          else if (tcol == 6'd9)  ch = digit_ch({1'b0, freeze_remaining});
          else if (tcol == 6'd11) ch = "S";
        end
      end
      5'd12: begin
        if (tcol < 6'd14 && in_play) begin          // CHAOS IN / CHAOS REVERSE / CHAOS FAST / CHAOS OFF
          if (set_chaos == 2'd0) begin
            if (tcol >= 6'd3 && tcol < 6'd12) ch = str_ch("CHAOS OFF", 4'd9, tcol - 6'd3);
          end else if (!chaos_on) begin
            if (tcol >= 6'd3 && tcol < 6'd11) ch = str_ch("CHAOS IN", 4'd8, tcol - 6'd3);
          end else begin
            csel = C_ORANGE;
            if (chaos_reverse) begin
              if (tcol >= 6'd1) ch = lstr_ch("CHAOS REVERSE", 6'd13, tcol - 6'd1);
            end else if (tcol >= 6'd2 && tcol < 6'd12)
              ch = str_ch("CHAOS FAST", 4'd10, tcol - 6'd2);
          end
        end
        if (tcol >= 6'd31 && tcol < 6'd36) ch = str_ch("LEVEL", 4'd5, tcol - 6'd31);
      end
      5'd13: begin
        if (tcol == 6'd32) begin ch = digit_ch(level_tens); csel = C_WHITE; end
        if (tcol == 6'd33) begin ch = digit_ch(level_ones); csel = C_WHITE; end
      end
      5'd15: begin
        if (tcol >= 6'd31 && tcol < 6'd36) ch = str_ch("LINES", 4'd5, tcol - 6'd31);
        if (box_mode == M_PAUSE && s1_box && tcol >= 6'd15 && tcol < 6'd26) begin
          ch = str_ch("SW15 RESUME", 4'd11, tcol - 6'd15); csel = C_WHITE; otext = 1'b1;
        end
      end
      5'd16: begin
        if (tcol == 6'd32) begin ch = digit_ch(lines_h8[3:0]); csel = C_WHITE; end
        if (tcol == 6'd33) begin ch = digit_ch(lines_t8[3:0]); csel = C_WHITE; end
        if (tcol == 6'd34) begin ch = digit_ch(lines_o8[3:0]); csel = C_WHITE; end
      end
      5'd18: begin
        if (tcol >= 6'd31 && tcol < 6'd36) ch = str_ch("COMBO", 4'd5, tcol - 6'd31);
      end
      5'd19: begin
        if (tcol == 6'd32) begin ch = digit_ch(combo_tens); csel = C_WHITE; end
        if (tcol == 6'd33) begin ch = digit_ch(combo_ones); csel = C_WHITE; end
      end
      5'd21: begin
        if (tcol >= 6'd31 && tcol < 6'd35) ch = str_ch("HIGH", 4'd4, tcol - 6'd31);
      end
      5'd22: begin
        if (tcol >= 6'd30 && tcol < 6'd36) begin
          ch = digit_ch(high_bcd[4*(6'd35 - tcol) +: 4]); csel = C_WHITE;
        end
      end
      // Controller hints (the demo input; X / Y are beside BOMB / FREEZE), hidden
      // while a banner uses these rows.
      5'd25: if (tcol >= 6'd3 && tcol < 6'd11) ch = str_ch("A ROTATE", 4'd8, tcol - 6'd3);
      5'd26: if (tcol >= 6'd2 && tcol < 6'd13) ch = str_ch("B HARD DROP", 4'd11, tcol - 6'd2);
      5'd27: if (tcol >= 6'd2 && tcol < 6'd12) ch = str_ch("D-PAD MOVE", 4'd10, tcol - 6'd2);
      default: ;
    endcase
  end

  // Big title characters (32 px tiles): menu CHAOTETRIS row 4 (y 128..159);
  // PAUSED row 6 (192..223); GAME / OVER rows 4 and 5 (128..191).
  reg [7:0] bch;
  always @* begin
    bch = " ";
    if (quit) begin                                 // QUIT screen title, row 7 (y 224)
      if (s1_brow == 4'd7 && s1_bcol >= 5'd5 && s1_bcol < 5'd15)
        bch = str_ch("CHAOTETRIS", 4'd10, {1'b0, s1_bcol - 5'd5});
    end else if (in_menu && settings) begin         // SETTINGS title, row 1 (y 32)
      if (s1_brow == 4'd1 && s1_bcol >= 5'd6 && s1_bcol < 5'd14)
        bch = str_ch("SETTINGS", 4'd8, {1'b0, s1_bcol - 5'd6});
    end else if (in_menu) begin
      if (s1_brow == 4'd4 && s1_bcol >= 5'd5 && s1_bcol < 5'd15)
        bch = str_ch("CHAOTETRIS", 4'd10, {1'b0, s1_bcol - 5'd5});
    end else
    case (box_mode)
      M_PAUSE: if (s1_brow == 4'd6 && s1_bcol >= 5'd7 && s1_bcol < 5'd13)
                 bch = str_ch("PAUSED", 4'd6, {1'b0, s1_bcol - 5'd7});
      M_OVER: begin
        if (s1_brow == 4'd4 && s1_bcol >= 5'd8 && s1_bcol < 5'd12)
          bch = str_ch("GAME", 4'd4, {1'b0, s1_bcol - 5'd8});
        if (s1_brow == 4'd5 && s1_bcol >= 5'd8 && s1_bcol < 5'd12)
          bch = str_ch("OVER", 4'd4, {1'b0, s1_bcol - 5'd8});
      end
      default: ;
    endcase
    // #112 beside the board (play only): banner word left (big row 9, x 22..213),
    // CHAOS 3-2-1 digit right (big row 8, x 432).
    if (ban_show && !quit && s1_brow == 4'd9 && s1_bcol < 5'd6)
      case (banner_big)
        2'd1:    bch = str_ch("DOUBLE", 4'd6, {1'b0, s1_bcol});
        2'd2:    bch = str_ch("TRIPLE", 4'd6, {1'b0, s1_bcol});
        2'd3:    bch = str_ch("TETRIS", 4'd6, {1'b0, s1_bcol});
        default: ;
      endcase
    if (s1_bc != 2'd0 && s1_brow == 4'd7) begin   // HUD H1 CHAOS seconds: "12 S" / "5 S"
      if (chaos_two) begin
        if (s1_bcol == 5'd0) bch = digit_ch(chaos_t5[3:0]);
        if (s1_bcol == 5'd1) bch = digit_ch(chaos_o5[3:0]);
        if (s1_bcol == 5'd3) bch = "S";
      end else begin
        if (s1_bcol == 5'd0) bch = digit_ch(chaos_on ? {1'b0, chaos_remaining} : chaos_o5[3:0]);
        if (s1_bcol == 5'd2) bch = "S";
      end
    end
  end

  reg        s2_on, s2_inb, s2_frame, s2_innext, s2_nfrm, s2_gap, s2_ngap, s2_box, s2_edge;
  reg        s2_nc, s2_ncedge;
  reg [29:0] s2_rowc;
  reg [3:0]  s2_col;
  reg        s2_active, s2_nhit, s2_otext, s2_bomb, s2_flash, s2_bar, s2_top4, s2_cbar, s2_cfill;
  reg [1:0]  s2_bc, s3_bc;
  reg        s2_ghost, s2_gbomb, s2_wipe, s2_wgold;
  reg [11:0] s2_bcol;
  reg [2:0]  s2_band;
  reg        s2_snow, s2_snow_w;
  reg [1:0]  s2_frost;
  reg [7:0]  s2_ch, s2_bch;
  reg [3:0]  s2_csel;
  reg [2:0]  s2_gx, s2_gy, s2_bgx, s2_bgy;
  always @(posedge clk) begin
    if (rst) s2_on <= 1'b0;
    else     s2_on <= s1_on;
    s2_inb    <= s1_inb;
    s2_frame  <= s1_frame;
    s2_innext <= s1_innext;
    s2_nfrm   <= s1_nfrm;
    s2_gap    <= s1_gap;
    s2_ngap   <= s1_ngap;
    s2_box    <= s1_box;
    s2_edge   <= s1_edge;
    s2_nc     <= s1_nc;
    s2_ncedge <= s1_ncedge;
    s2_rowc   <= row_cells;
    s2_col    <= s1_col;
    s2_active <= active_hit;
    s2_bomb   <= bomb_hit && bomb_px;
    s2_bcol   <= bomb_col;
    s2_band   <= s1_band;
    s2_snow   <= flake;
    s2_snow_w <= sh[12];
    s2_frost  <= s1_frost;
    s2_flash  <= flash_hit;
    s2_ghost  <= ghost_hit && ghost_edge;
    s2_gbomb  <= ghost_bomb && ghost_edge;
    s2_wipe   <= wipe_hit;
    s2_wgold  <= burst_gold;
    s2_nhit   <= next_hit;
    s2_ch     <= ch;
    s2_csel   <= csel;
    s2_otext  <= otext;
    s2_bch    <= bch;
    s2_gx     <= s1_gx;
    s2_gy     <= ov_text ? s1_ovgy : s1_gy;
    s2_bc     <= s1_bc;
    s2_cbar   <= s1_cbar;
    s2_cfill  <= s1_cfill;
    s2_top4   <= s1_top4;
    s2_mbg    <= mbg2;
    s2_bar    <= s1_bar;
    s2_bgx    <= s1_bgx;
    s2_bgy    <= s1_bgy;
  end

  // ==================================================================
  // S3: board column, glyph bits.
  // ==================================================================
  reg [2:0] cell_type;
  integer ci;
  always @* begin
    cell_type = 3'd0;
    for (ci = 0; ci < `BOARD_W; ci = ci + 1)
      if (s2_col == ci[3:0]) cell_type = s2_rowc[ci*3 +: 3];
  end
  wire [4:0] grow    = glyph_row(s2_ch, s2_gy);
  wire       text_on = (s2_gx < 3'd5) && (s2_gy < 3'd7) && grow[3'd4 - s2_gx];
  wire [4:0] brow    = glyph_row(s2_bch, s2_bgy);
  wire       big_on  = (s2_bgx < 3'd5) && (s2_bgy < 3'd7) && brow[3'd4 - s2_bgx];

  reg        s3_on, s3_inb, s3_frame, s3_innext, s3_nfrm, s3_gap, s3_ngap, s3_box, s3_edge;
  reg        s3_nc, s3_ncedge;
  reg [2:0]  s3_cell;
  reg [3:0]  s3_csel;
  reg        s3_active, s3_nhit, s3_otext, s3_text, s3_big, s3_bomb, s3_flash, s3_bar, s3_top4, s3_cbar, s3_cfill;
  reg        s3_ghost, s3_gbomb, s3_wipe, s3_wgold;
  reg [11:0] s3_bcol;
  reg [2:0]  s3_band;
  reg        s3_snow, s3_snow_w;
  reg [1:0]  s3_frost;
  always @(posedge clk) begin
    if (rst) s3_on <= 1'b0;
    else     s3_on <= s2_on;
    s3_inb    <= s2_inb;
    s3_frame  <= s2_frame;
    s3_innext <= s2_innext;
    s3_nfrm   <= s2_nfrm;
    s3_gap    <= s2_gap;
    s3_ngap   <= s2_ngap;
    s3_box    <= s2_box;
    s3_edge   <= s2_edge;
    s3_nc     <= s2_nc;
    s3_ncedge <= s2_ncedge;
    s3_cell   <= cell_type;
    s3_csel   <= s2_csel;
    s3_active <= s2_active;
    s3_bomb   <= s2_bomb;
    s3_bcol   <= s2_bcol;
    s3_band   <= s2_band;
    s3_snow   <= s2_snow;
    s3_snow_w <= s2_snow_w;
    s3_frost  <= s2_frost;
    s3_flash  <= s2_flash;
    s3_ghost  <= s2_ghost;
    s3_gbomb  <= s2_gbomb;
    s3_wipe   <= s2_wipe;
    s3_wgold  <= s2_wgold;
    s3_nhit   <= s2_nhit;
    s3_otext  <= s2_otext;
    s3_text   <= text_on;
    s3_big    <= big_on;
    s3_bc     <= s2_bc;
    s3_cbar   <= s2_cbar;
    s3_cfill  <= s2_cfill;
    s3_top4   <= s2_top4;
    s3_mbg    <= s2_mbg;
    s3_bar    <= s2_bar;
  end

  // ==================================================================
  // S4: final colour -> rgb_q.
  // ==================================================================
  // Theme colours: normal blue, or the fire bands while CHAOS is on.
  wire [11:0] bg_c     = chaos_on ? fire_bg(s3_band)    : COLOR_BG;
  wire [11:0] empty_c  = fz_vis ? (chaos_on ? ice_fire_empty(s3_band) : 12'h135) :
                         (danger_q && s3_top4) ? 12'h302 :          // DANGER tint, rows 0-3
                         chaos_on ? fire_empty(s3_band) : COLOR_EMPTY;
  // Burst frame glow: gold for a TETRIS, cyan for 2-3 lines, steps 0-5.
  wire        glow_on  = burst_on && (anim_step < 3'd6) && (burst_lines_q >= 3'd2);
  wire [11:0] border_c = glow_on ? ((burst_lines_q >= 3'd4) ? 12'hfc1 : 12'h2de) :
                         fz_vis ? 12'hbef : danger_q ? 12'hf22 :
                         cd_show ? 12'hf3c : chaos_on ? 12'hf60 : COLOR_BORDER;
  wire [11:0] line_c   = chaos_on ? fire_line(s3_band) : COLOR_BG;   // board grid
  wire [11:0] snow_c   = s3_snow_w ? 12'hfff : 12'hcef;

  // Colour under the status box (board, frame, side text).
  reg [11:0] base_color;
  always @* begin
    if (s3_inb && s3_flash)
      base_color = 12'hfff;
    else if (s3_inb && s3_wipe && (CLEAR_BURST != 0))
      base_color = s3_wgold ? 12'hfc1 : 12'hfff;
    else if (s3_inb && fz_vis && s3_frost != 2'd0)
      base_color = (s3_frost == 2'd2) ? 12'hfff : 12'hcef;
    else if (s3_inb)
      base_color = s3_gap ? line_c :
                   s3_bomb ? s3_bcol :
                   s3_active ? piece_color(piece_type, set_cb) :
                   s3_wipe ? empty_c :
                   s3_gbomb ? 12'hf22 :
                   (s3_cell != 3'd0) ? piece_color(s3_cell, set_cb) :
                   s3_ghost ? piece_color(piece_type, set_cb) :
                   (fz_vis && s3_snow) ? snow_c : empty_c;
    else if (s3_frame)
      base_color = border_c;
    else if (s3_innext)
      base_color = (s3_nhit && !s3_ngap) ? piece_color(next_type, set_cb) : empty_c;
    else if (s3_nfrm)
      base_color = border_c;
    else if (s3_nc)                                 // NO CHARGE: white text, red box
      base_color = s3_text ? text_color(s3_csel) : s3_ncedge ? 12'hf22 : 12'h400;
    else if (s3_cbar)                               // HUD H1 CHAOS bar
      base_color = !s3_cfill ? 12'h235 : chaos_on ? 12'hf81 : 12'hf3c;
    else if (s3_text && !s3_otext)
      base_color = text_color(s3_csel);
    else
      base_color = bg_c;
  end

  // Status box: border and title in the status colour, hint in white, and the
  // board behind it at 25 % plus a dark blue tint (12'h012), so the grid shows
  // through but text keeps >= 4.5:1 contrast (mockup 2026-12-09, layout A).
  wire [11:0] dimmed = {2'b00, base_color[11:10], 2'b00, base_color[7:6], 2'b00, base_color[3:2]} + 12'h012;
  // Menu background piece at 25 % on the menu blue (same mix as the box dimming).
  wire [11:0] mbg_full = piece_color(s3_mbg, set_cb);
  wire [11:0] mbg_c    = {2'b00, mbg_full[11:10], 2'b00, mbg_full[7:6], 2'b00, mbg_full[3:2]} + 12'h012;
  wire        mbg_unused = &{1'b0, mbg_full[9:8], mbg_full[5:4], mbg_full[1:0]};

  reg  [11:0] pixel_color;
  always @* begin
    if (!s3_on)
      pixel_color = 12'h000;
    else if (quit)                                  // QUIT: black, dim title and hint
      pixel_color = s3_big  ? 12'h531 :
                    s3_text ? text_color(s3_csel) : 12'h000;
    else if (in_menu)                               // full-screen main menu
      pixel_color = s3_big  ? text_color(C_STATUS) :
                    s3_text ? text_color(s3_csel) :
                    s3_bar  ? 12'h124 :               // SETTINGS selected-row bar
                    (s3_mbg != 3'd0 && !settings) ? mbg_c : COLOR_BG;
    else if (s3_box)
      pixel_color = (s3_edge || s3_big) ? text_color(C_STATUS) :
                    (s3_text && s3_otext) ? text_color(s3_csel) : dimmed;
    else if (s3_big)                                // banner word gold; CHAOS seconds white / pink / orange
      pixel_color = (s3_bc == 2'd1) ? 12'hfff : (s3_bc == 2'd2) ? 12'hf3c :
                    (s3_bc == 2'd3) ? 12'hf81 : text_color(C_STATUS);
    else
      pixel_color = base_color;
  end

  reg [11:0] rgb_q;
  always @(posedge clk) begin
    if (rst) rgb_q <= 12'h000;
    else     rgb_q <= pixel_color;
  end

  assign {vga_r, vga_g, vga_b} = rgb_q;
endmodule
`default_nettype wire
