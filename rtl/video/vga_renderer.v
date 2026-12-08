// vga_renderer.v — v4: board, falling piece, next piece, score/status UI and
// power-up / CHAOS / FREEZE hints (layout A, docs/research/falling-block-ui.md).
//
// RGB is combinational from pixel_x/pixel_y and must settle inside one pixel
// (40 ns at tick_pixel = 25 MHz). v3 used 32-bit integer / and % and reached
// 56.9 ns, so on-screen digits were garbled on the board (2026-12-09). v4 keeps
// every coordinate narrow and puts all text on a 16x16 px tile grid:
//   tile column = pixel_x[9:4], tile row = pixel_y[8:4]   (shifts, no divide)
//   glyph = 5x7 font drawn at 2x (10x14 px) inside each tile.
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
  output wire [3:0]    vga_r,
  output wire [3:0]    vga_g,
  output wire [3:0]    vga_b
);
  // Board: x 220..419, y 50..449, 20 px cells with a 1 px gap; 2 px frame.
  localparam [9:0] BOARD_X = 10'd220;
  localparam [9:0] BOARD_Y = 10'd50;
  // Next box: 4x4 cells of 16 px at x 552..615, y 104..167; frame 2 px.
  localparam [9:0] NEXT_X = 10'd552;
  localparam [9:0] NEXT_Y = 10'd104;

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
  localparam [2:0] C_DIM = 3'd0, C_WHITE = 3'd1, C_STATUS = 3'd2, C_WARN = 3'd3,
                   C_ICE = 3'd4, C_CHARGE = 3'd5, C_SLOT = 3'd6;

  function [11:0] piece_color;
    input [2:0] t;
    begin
      case (t)
        `P_I: piece_color = COLOR_I;
        `P_O: piece_color = COLOR_O;
        `P_T: piece_color = COLOR_T;
        `P_S: piece_color = COLOR_S;
        `P_Z: piece_color = COLOR_Z;
        `P_J: piece_color = COLOR_J;
        `P_L: piece_color = COLOR_L;
        default: piece_color = COLOR_EMPTY;
      endcase
    end
  endfunction

  function [11:0] text_color;
    input [2:0] c;
    begin
      case (c)
        C_WHITE:  text_color = 12'hfff;
        C_STATUS: text_color = 12'hfc1;
        C_WARN:   text_color = 12'hf3c;
        C_ICE:    text_color = 12'h8ef;
        C_CHARGE: text_color = 12'hfc1;
        C_SLOT:   text_color = COLOR_SLOT;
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
        "R": g = 35'b11110_10001_10001_11110_10100_10010_10001;
        "S": g = 35'b01111_10000_10000_01110_00001_00001_11110;
        "T": g = 35'b11111_00100_00100_00100_00100_00100_00100;
        "U": g = 35'b10001_10001_10001_10001_10001_10001_01110;
        "V": g = 35'b10001_10001_10001_10001_10001_01010_00100;
        "W": g = 35'b10001_10001_10001_10101_10101_11011_10001;
        "X": g = 35'b10001_10001_01010_00100_01010_10001_10001;
        "Z": g = 35'b11111_00001_00010_00100_01000_10000_11111;
        ">": g = 35'b01000_00100_00010_00001_00010_00100_01000;
        8'h01: g = 35'b11111_11111_11111_11111_11111_11111_11111;
        8'h02: g = 35'b11111_10001_10001_10001_10001_10001_11111;
        default: g = 35'd0;
      endcase
      glyph_row = g[34 - 5*r -: 5];
    end
  endfunction

  // Character i (0-based) of a string literal of n characters.
  function [7:0] str_ch;
    input [8*10-1:0] s;
    input [3:0] n;
    input [5:0] i;
    begin
      str_ch = s[8*({2'b00, n} - 6'd1 - i) +: 8];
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

  // ------------------------------------------------------------------
  // Small binary -> decimal conversions (narrow constant divides).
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

  // ------------------------------------------------------------------
  // Board geometry (narrow arithmetic).
  // ------------------------------------------------------------------
  wire       in_board_x = (pixel_x >= BOARD_X) && (pixel_x < BOARD_X + 10'd200);
  wire       in_board_y = (pixel_y >= BOARD_Y) && (pixel_y < BOARD_Y + 10'd400);
  wire       in_frame   = (pixel_x >= BOARD_X - 10'd2) && (pixel_x < BOARD_X + 10'd202) &&
                          (pixel_y >= BOARD_Y - 10'd2) && (pixel_y < BOARD_Y + 10'd402);
  wire [9:0] bx10 = pixel_x - BOARD_X;
  wire [9:0] by10 = pixel_y - BOARD_Y;
  wire [7:0] bx   = bx10[7:0];               // 0..199 inside the board
  wire [8:0] by   = by10[8:0];               // 0..399 inside the board
  // v / 20 = (v >> 2) / 5. A table on (v >> 2) maps to 1-2 LUT levels; a
  // plain "/ 20" became a long carry chain (most of v3's 56.9 ns).
  wire [6:0] bx4 = {1'b0, bx[7:2]};
  wire [6:0] by4 = by[8:2];
  wire [4:0] col5 = div5_q(bx4);
  wire [2:0] cxr  = div5_r(bx4);
  wire [4:0] row  = div5_q(by4);
  wire [2:0] cyr  = div5_r(by4);
  wire [3:0] col  = col5[3:0];
  // Gap = first or last pixel of a 20 px cell (offset 0 or 19).
  wire cell_gap = (cxr == 3'd0 && bx[1:0] == 2'd0) || (cxr == 3'd4 && bx[1:0] == 2'd3) ||
                  (cyr == 3'd0 && by[1:0] == 2'd0) || (cyr == 3'd4 && by[1:0] == 2'd3);
  wire unused_div = &{1'b0, col5[4], bx10[9:8], by10[9]};

  // Locked cell: pick the row (30 bits), then the column (3 bits).
  reg [29:0] row_cells;
  reg [2:0]  cell_type;
  integer ri;
  always @* begin
    row_cells = 30'd0;
    for (ri = 0; ri < `BOARD_H; ri = ri + 1)
      if (row == ri[4:0]) row_cells = board[ri*30 +: 30];
    cell_type = 3'd0;
    for (ri = 0; ri < `BOARD_W; ri = ri + 1)
      if (col == ri[3:0]) cell_type = row_cells[ri*3 +: 3];
  end

  // Falling piece: offset of this cell inside the piece's 4x4 box.
  wire [15:0] active_cells;
  tetromino u_active_shape (.piece_type(piece_type), .piece_rot(piece_rot), .cells(active_cells));
  wire [5:0] adx = {2'b00, col} - {piece_x[4], piece_x};   // signed difference
  wire [5:0] ady = {1'b0, row} - {1'b0, piece_y};
  reg active_hit;
  integer ki;
  always @* begin
    active_hit = 1'b0;
    if (piece_type != `P_EMPTY && adx[5:2] == 4'd0 && ady[5:2] == 4'd0)
      for (ki = 0; ki < 4; ki = ki + 1)
        if (active_cells[4*ki+2 +: 2] == adx[1:0] && active_cells[4*ki +: 2] == ady[1:0])
          active_hit = 1'b1;
  end

  // Next piece box.
  wire [15:0] next_cells;
  tetromino u_next_shape (.piece_type(next_type), .piece_rot(2'd0), .cells(next_cells));
  wire [9:0] nx10 = pixel_x - NEXT_X;
  wire [9:0] ny10 = pixel_y - NEXT_Y;
  wire in_next  = (pixel_x >= NEXT_X) && (pixel_x < NEXT_X + 10'd64) &&
                  (pixel_y >= NEXT_Y) && (pixel_y < NEXT_Y + 10'd64);
  wire in_nfrm  = (pixel_x >= NEXT_X - 10'd2) && (pixel_x < NEXT_X + 10'd66) &&
                  (pixel_y >= NEXT_Y - 10'd2) && (pixel_y < NEXT_Y + 10'd66);
  wire unused_nxt = &{1'b0, nx10[9:6], ny10[9:6]};
  wire next_gap = (nx10[3:0] == 4'd0) || (nx10[3:0] == 4'd15) ||
                  (ny10[3:0] == 4'd0) || (ny10[3:0] == 4'd15);
  reg next_hit;
  integer ni;
  always @* begin
    next_hit = 1'b0;
    if (next_type != `P_EMPTY)
      for (ni = 0; ni < 4; ni = ni + 1)
        if (next_cells[4*ni+2 +: 2] == nx10[5:4] && next_cells[4*ni +: 2] == ny10[5:4])
          next_hit = 1'b1;
  end

  // ------------------------------------------------------------------
  // Text tile map: which character (and colour) is in tile (trow, tcol).
  // ------------------------------------------------------------------
  wire [5:0] tcol = pixel_x[9:4];
  wire [4:0] trow = pixel_y[8:4];
  wire [2:0] gx   = pixel_x[3:1];
  wire [2:0] gy   = pixel_y[3:1];
  wire in_menu    = (game_state == `S_START_MENU);
  wire in_over    = (game_state == `S_GAME_OVER);

  reg [7:0] ch;
  reg [2:0] csel;
  reg       status_tile;   // text drawn over the board on a dark band
  always @* begin
    ch = " ";
    csel = C_DIM;
    status_tile = 1'b0;
    case (trow)
      5'd1: begin                                   // SCORE 123456
        if (tcol >= 6'd8 && tcol < 6'd13) ch = str_ch("SCORE", 4'd5, tcol - 6'd8);
        if (tcol >= 6'd15 && tcol < 6'd21) begin
          ch = digit_ch(score_bcd[4*(6'd20 - tcol) +: 4]);
          csel = C_WHITE;
        end
      end
      5'd5: begin
        if (tcol >= 6'd2 && tcol < 6'd7)   ch = str_ch("POWER", 4'd5, tcol - 6'd2);
        if (tcol >= 6'd27 && tcol < 6'd32) ch = str_ch("LEVEL", 4'd5, tcol - 6'd27);
        if (tcol >= 6'd34 && tcol < 6'd38) ch = str_ch("NEXT", 4'd4, tcol - 6'd34);
      end
      5'd6: begin
        if (tcol >= 6'd2 && tcol < 6'd7) begin      // 5 charge slots
          if ({2'b00, charges} > tcol - 6'd2) begin ch = 8'h01; csel = C_CHARGE; end
          else begin ch = 8'h02; csel = C_SLOT; end
        end
        if (tcol == 6'd27) begin ch = digit_ch(level_tens); csel = C_WHITE; end
        if (tcol == 6'd28) begin ch = digit_ch(level_ones); csel = C_WHITE; end
      end
      5'd8: begin
        if (tcol == 6'd1 && !select_level) begin ch = ">"; csel = C_WHITE; end
        if (tcol >= 6'd2 && tcol < 6'd6) begin
          ch = str_ch("BOMB", 4'd4, tcol - 6'd2);
          csel = select_level ? C_DIM : C_WHITE;
        end
        if (tcol >= 6'd27 && tcol < 6'd32) ch = str_ch("LINES", 4'd5, tcol - 6'd27);
      end
      5'd9: begin
        if (tcol == 6'd1 && select_level) begin ch = ">"; csel = C_WHITE; end
        if (tcol >= 6'd2 && tcol < 6'd8) begin
          ch = str_ch("FREEZE", 4'd6, tcol - 6'd2);
          csel = select_level ? C_WHITE : C_DIM;
        end
        if (tcol == 6'd27) begin ch = digit_ch(lines_h8[3:0]); csel = C_WHITE; end
        if (tcol == 6'd28) begin ch = digit_ch(lines_t8[3:0]); csel = C_WHITE; end
        if (tcol == 6'd29) begin ch = digit_ch(lines_o8[3:0]); csel = C_WHITE; end
      end
      5'd10: begin
        if (tcol >= 6'd2 && tcol < 6'd12) ch = str_ch("SW1 SELECT", 4'd10, tcol - 6'd2);
      end
      5'd11: begin
        if (tcol >= 6'd27 && tcol < 6'd32) ch = str_ch("COMBO", 4'd5, tcol - 6'd27);
      end
      5'd12: begin
        if (tcol >= 6'd2 && tcol < 6'd9 && charges == 4'd0)
          ch = str_ch("CLEAR 5", 4'd7, tcol - 6'd2);  // how to earn a charge
        if (tcol == 6'd27) begin ch = digit_ch(combo_tens); csel = C_WHITE; end
        if (tcol == 6'd28) begin ch = digit_ch(combo_ones); csel = C_WHITE; end
      end
      5'd13: begin
        if (tcol >= 6'd2 && tcol < 6'd7 && charges == 4'd0)
          ch = str_ch("LINES", 4'd5, tcol - 6'd2);
        if (in_menu && tcol >= 6'd14 && tcol < 6'd24) begin
          ch = str_ch("PRESS BTNU", 4'd10, tcol - 6'd14); csel = C_STATUS; status_tile = 1'b1;
        end
      end
      5'd14: begin
        if (in_over && tcol >= 6'd15 && tcol < 6'd24) begin
          ch = str_ch("GAME OVER", 4'd9, tcol - 6'd15); csel = C_STATUS; status_tile = 1'b1;
        end else if (paused && !in_menu && tcol >= 6'd16 && tcol < 6'd22) begin
          ch = str_ch("PAUSED", 4'd6, tcol - 6'd16); csel = C_STATUS; status_tile = 1'b1;
        end
      end
      5'd15: begin
        if (freeze_active && tcol >= 6'd2 && tcol < 6'd8) begin
          ch = str_ch("FREEZE", 4'd6, tcol - 6'd2); csel = C_ICE;
        end
        if (tcol >= 6'd27 && tcol < 6'd35) begin
          if (chaos_on) begin
            if (tcol < 6'd32) begin ch = str_ch("CHAOS", 4'd5, tcol - 6'd27); csel = C_WARN; end
          end else
            ch = str_ch("CHAOS IN", 4'd8, tcol - 6'd27);
        end
        if (in_menu && tcol >= 6'd15 && tcol < 6'd23) begin
          ch = str_ch("TO START", 4'd8, tcol - 6'd15); csel = C_STATUS; status_tile = 1'b1;
        end
      end
      5'd16: begin
        if (freeze_active && tcol == 6'd2) begin ch = digit_ch({1'b0, freeze_remaining}); csel = C_ICE; end
        if (freeze_active && tcol == 6'd3) begin ch = "S"; csel = C_ICE; end
        if (chaos_on) begin
          if (chaos_reverse && tcol >= 6'd27 && tcol < 6'd34) begin
            ch = str_ch("REVERSE", 4'd7, tcol - 6'd27); csel = C_WARN;
          end else if (!chaos_reverse && tcol >= 6'd27 && tcol < 6'd31) begin
            ch = str_ch("FAST", 4'd4, tcol - 6'd27); csel = C_WARN;
          end
        end else begin
          if (tcol == 6'd27) begin ch = digit_ch(chaos_t5[3:0]); csel = C_WHITE; end
          if (tcol == 6'd28) begin ch = digit_ch(chaos_o5[3:0]); csel = C_WHITE; end
          if (tcol == 6'd29) begin ch = "S"; csel = C_WHITE; end
        end
        if (in_over && tcol >= 6'd15 && tcol < 6'd24) begin
          ch = str_ch("SW0 RESET", 4'd9, tcol - 6'd15); csel = C_STATUS; status_tile = 1'b1;
        end
      end
      5'd17: begin
        if (chaos_on && tcol == 6'd27) begin ch = digit_ch({1'b0, chaos_remaining}); csel = C_WARN; end
        if (chaos_on && tcol == 6'd28) begin ch = "S"; csel = C_WARN; end
      end
      default: ;
    endcase
  end

  wire [4:0] grow    = glyph_row(ch, gy);
  wire       text_on = (gx < 3'd5) && (gy < 3'd7) && grow[3'd4 - gx];

  // ------------------------------------------------------------------
  // Final colour (priority: status band > board > next box > text > bg).
  // ------------------------------------------------------------------
  reg [11:0] pixel_color;
  always @* begin
    if (rst || !video_on)
      pixel_color = 12'h000;
    else if (status_tile)
      pixel_color = text_on ? text_color(csel) : COLOR_BG;
    else if (in_board_x && in_board_y)
      pixel_color = cell_gap ? COLOR_BG :
                    active_hit ? piece_color(piece_type) :
                    (cell_type != 3'd0) ? piece_color(cell_type) : COLOR_EMPTY;
    else if (in_frame)
      pixel_color = COLOR_BORDER;
    else if (in_next)
      pixel_color = (next_hit && !next_gap) ? piece_color(next_type) : COLOR_EMPTY;
    else if (in_nfrm)
      pixel_color = COLOR_BORDER;
    else if (text_on)
      pixel_color = text_color(csel);
    else
      pixel_color = COLOR_BG;
  end

  assign {vga_r, vga_g, vga_b} = pixel_color;

  // clk is unused: the renderer is combinational (see header).
  wire unused_ok = &{1'b0, clk};
endmodule
`default_nettype wire
