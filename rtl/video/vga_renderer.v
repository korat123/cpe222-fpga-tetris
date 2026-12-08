
// vga_renderer.v — v3: board, falling piece and score/status UI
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

  localparam integer BOARD_X = 220;
  localparam integer BOARD_Y = 50;
  localparam integer CELL_SIZE = 20;
  localparam integer BOARD_COLS = `BOARD_W;
  localparam integer BOARD_ROWS = `BOARD_H;
  localparam integer BOARD_WIDTH = BOARD_COLS * CELL_SIZE;
  localparam integer BOARD_HEIGHT = BOARD_ROWS * CELL_SIZE;

  localparam integer DIGIT_W = 12;
  localparam integer DIGIT_H = 20;
  localparam integer DIGIT_T = 3;

  localparam [11:0] COLOR_BG = 12'h012;
  localparam [11:0] COLOR_EMPTY = 12'h013;
  localparam [11:0] COLOR_BORDER = 12'h346;

  localparam [11:0] COLOR_I = 12'h2de;
  localparam [11:0] COLOR_O = 12'hfc1;
  localparam [11:0] COLOR_T = 12'ha5f;
  localparam [11:0] COLOR_S = 12'h2c5;
  localparam [11:0] COLOR_Z = 12'he44;
  localparam [11:0] COLOR_J = 12'h38f;
  localparam [11:0] COLOR_L = 12'hf71;

  localparam [11:0] COLOR_UI = 12'hfff;
  localparam [11:0] COLOR_STATUS = 12'hfc1;

  wire [15:0] active_cells;

  tetromino active_piece_shape (
    .piece_type(piece_type),
    .piece_rot(piece_rot),
    .cells(active_cells)
  );

  reg [11:0] pixel_color;
  reg [2:0] cell_type;
  reg active_piece_pixel;

  integer col;
  integer row;
  integer cell_x;
  integer cell_y;
  integer board_x;
  integer board_y;
  integer active_col;
  integer active_row;
  integer k;

  integer digit_index;
  integer digit_x;
  integer digit_y;
  integer status_index;
  integer glyph_x;
  integer glyph_y;
  integer glyph_index;

  reg [3:0] selected_digit;
  reg [6:0] selected_segments;
  reg [34:0] glyph;

  reg [11:0] lines_bcd;
  reg [11:0] combo_bcd;
  reg [11:0] level_bcd;

  // ------------------------------------------------------
  // Seven-segment digit decoder.
  // Pattern: {a,b,c,d,e,f,g}.
  // ------------------------------------------------------
  function [6:0] digit_segments;
    input [3:0] digit;
    begin
      case (digit)
        4'd0: digit_segments = 7'b1111110;
        4'd1: digit_segments = 7'b0110000;
        4'd2: digit_segments = 7'b1101101;
        4'd3: digit_segments = 7'b1111001;
        4'd4: digit_segments = 7'b0110011;
        4'd5: digit_segments = 7'b1011011;
        4'd6: digit_segments = 7'b1011111;
        4'd7: digit_segments = 7'b1110000;
        4'd8: digit_segments = 7'b1111111;
        4'd9: digit_segments = 7'b1111011;
        default: digit_segments = 7'b0000001;
      endcase
    end
  endfunction

  // ------------------------------------------------------
  // Convert an 8-bit binary number into three BCD digits.
  // ------------------------------------------------------
  function [11:0] binary_to_bcd3;
    input [7:0] value;
    reg [7:0] hundreds;
    reg [7:0] tens;
    reg [7:0] ones;
    begin
      hundreds = value / 8'd100;
      tens     = (value % 8'd100) / 8'd10;
      ones     = value % 8'd10;

      binary_to_bcd3 = {
        hundreds[3:0],
        tens[3:0],
        ones[3:0]
      };
    end
  endfunction

  // ------------------------------------------------------
  // Convert a 4-bit binary number into two BCD digits.
  // Result format: {0000, tens, ones}.
  // ------------------------------------------------------
  function [11:0] binary_to_bcd2;
    input [3:0] value;
    reg [3:0] tens;
    reg [3:0] ones;
    begin
      tens = value / 10;
      ones = value % 10;

      binary_to_bcd2 = {4'd0, tens, ones};
    end
  endfunction

  // ------------------------------------------------------
  // Check whether a pixel belongs to a seven-segment digit.
  // ------------------------------------------------------
  function digit_pixel;
    input integer px;
    input integer py;
    input [6:0] segments;
    input integer width;
    input integer height;
    input integer thickness;
    begin
      digit_pixel = 1'b0;

      if (segments[6] &&
          py < thickness &&
          px >= thickness &&
          px < width - thickness)
        digit_pixel = 1'b1;

      if (segments[5] &&
          px >= width - thickness &&
          py >= thickness &&
          py < height / 2)
        digit_pixel = 1'b1;

      if (segments[4] &&
          px >= width - thickness &&
          py >= height / 2 &&
          py < height - thickness)
        digit_pixel = 1'b1;

      if (segments[3] &&
          py >= height - thickness &&
          px >= thickness &&
          px < width - thickness)
        digit_pixel = 1'b1;

      if (segments[2] &&
          px < thickness &&
          py >= height / 2 &&
          py < height - thickness)
        digit_pixel = 1'b1;

      if (segments[1] &&
          px < thickness &&
          py >= thickness &&
          py < height / 2)
        digit_pixel = 1'b1;

      if (segments[0] &&
          py >= (height - thickness) / 2 &&
          py < (height + thickness) / 2 &&
          px >= thickness &&
          px < width - thickness)
        digit_pixel = 1'b1;
    end
  endfunction

  // ------------------------------------------------------
  // 5x7 bitmap font for status messages.
  // ------------------------------------------------------
  function [34:0] letter_bitmap;
    input [7:0] character;
    begin
      case (character)
        "A": letter_bitmap =
          35'b01110_10001_10001_11111_10001_10001_10001;

        "D": letter_bitmap =
          35'b11110_10001_10001_10001_10001_10001_11110;

        "E": letter_bitmap =
          35'b11111_10000_10000_11110_10000_10000_11111;

        "G": letter_bitmap =
          35'b01111_10000_10000_10111_10001_10001_01111;

        "M": letter_bitmap =
          35'b10001_11011_10101_10101_10001_10001_10001;

        "O": letter_bitmap =
          35'b01110_10001_10001_10001_10001_10001_01110;

        "P": letter_bitmap =
          35'b11110_10001_10001_11110_10000_10000_10000;

        "S": letter_bitmap =
          35'b01111_10000_10000_01110_00001_00001_11110;

        "U": letter_bitmap =
          35'b10001_10001_10001_10001_10001_10001_01110;

        "V": letter_bitmap =
          35'b10001_10001_10001_10001_10001_01010_00100;

        "R": letter_bitmap =
          35'b11110_10001_10001_11110_10100_10010_10001;

        default: letter_bitmap = 35'd0;
      endcase
    end
  endfunction

  // ------------------------------------------------------
  // Select a character for PAUSED or GAME OVER.
  // ------------------------------------------------------
  function [7:0] status_character;
    input integer index;
    input game_over;
    begin
      if (game_over) begin
        case (index)
          0: status_character = "G";
          1: status_character = "A";
          2: status_character = "M";
          3: status_character = "E";
          4: status_character = " ";
          5: status_character = "O";
          6: status_character = "V";
          7: status_character = "E";
          8: status_character = "R";
          default: status_character = " ";
        endcase
      end else begin
        case (index)
          0: status_character = "P";
          1: status_character = "A";
          2: status_character = "U";
          3: status_character = "S";
          4: status_character = "E";
          5: status_character = "D";
          default: status_character = " ";
        endcase
      end
    end
  endfunction

  wire game_over = (game_state == `S_GAME_OVER);
  wire show_status = game_over || paused;

  // ------------------------------------------------------
  // Combinational pixel renderer.
  // ------------------------------------------------------
  always @* begin
    pixel_color = COLOR_BG;
    cell_type = `P_EMPTY;
    active_piece_pixel = 1'b0;

    col = 0;
    row = 0;
    cell_x = 0;
    cell_y = 0;

    // Explicitly extend 10-bit pixel coordinates to 32 bits.
    board_x = {22'd0, pixel_x};
    board_y = {22'd0, pixel_y};

    active_col = 0;
    active_row = 0;

    digit_index = 0;
    digit_x = 0;
    digit_y = 0;
    status_index = 0;
    glyph_x = 0;
    glyph_y = 0;
    glyph_index = 0;

    selected_digit = 4'd0;
    selected_segments = 7'd0;
    glyph = 35'd0;

    lines_bcd = binary_to_bcd3(lines);
    combo_bcd = binary_to_bcd2(combo);
    level_bcd = binary_to_bcd2(level);

    if (rst || !video_on) begin
      pixel_color = 12'h000;
    end else begin

      // --------------------------------------------------
      // Board frame and locked cells.
      // --------------------------------------------------
      if (
        board_x >= BOARD_X - 2 &&
        board_x < BOARD_X + BOARD_WIDTH + 2 &&
        board_y >= BOARD_Y - 2 &&
        board_y < BOARD_Y + BOARD_HEIGHT + 2
      ) begin

        if (
          board_x < BOARD_X ||
          board_x >= BOARD_X + BOARD_WIDTH ||
          board_y < BOARD_Y ||
          board_y >= BOARD_Y + BOARD_HEIGHT
        ) begin
          pixel_color = COLOR_BORDER;
        end else begin
          col = (board_x - BOARD_X) / CELL_SIZE;
          row = (board_y - BOARD_Y) / CELL_SIZE;

          cell_x = (board_x - BOARD_X) % CELL_SIZE;
          cell_y = (board_y - BOARD_Y) % CELL_SIZE;

          if (
            cell_x == 0 ||
            cell_x == CELL_SIZE - 1 ||
            cell_y == 0 ||
            cell_y == CELL_SIZE - 1
          ) begin
            pixel_color = COLOR_BG;
          end else begin

            cell_type =
              board[
                ((row * BOARD_COLS + col) * `CELL_BITS)
                +: `CELL_BITS
              ];

            case (cell_type)
              `P_EMPTY: pixel_color = COLOR_EMPTY;
              `P_I:     pixel_color = COLOR_I;
              `P_O:     pixel_color = COLOR_O;
              `P_T:     pixel_color = COLOR_T;
              `P_S:     pixel_color = COLOR_S;
              `P_Z:     pixel_color = COLOR_Z;
              `P_J:     pixel_color = COLOR_J;
              `P_L:     pixel_color = COLOR_L;
              default:  pixel_color = COLOR_EMPTY;
            endcase

            // Check the four cells of the falling tetromino.
            for (k = 0; k < 4; k = k + 1) begin
              active_col =
                {{27{piece_x[4]}}, piece_x} +
                {30'd0, active_cells[4*k+2 +: 2]};

              active_row =
                {27'd0, piece_y} +
                {30'd0, active_cells[4*k +: 2]};

              if (
                piece_type != `P_EMPTY &&
                col == active_col &&
                row == active_row
              )
                active_piece_pixel = 1'b1;
            end

            // Falling piece has priority over locked cells.
            if (active_piece_pixel) begin
              case (piece_type)
                `P_I: pixel_color = COLOR_I;
                `P_O: pixel_color = COLOR_O;
                `P_T: pixel_color = COLOR_T;
                `P_S: pixel_color = COLOR_S;
                `P_Z: pixel_color = COLOR_Z;
                `P_J: pixel_color = COLOR_J;
                `P_L: pixel_color = COLOR_L;
                default: pixel_color = COLOR_EMPTY;
              endcase
            end
          end
        end
      end

      // --------------------------------------------------
      // Score: six BCD digits.
      // Position: x=220, y=10.
      // --------------------------------------------------
      if (
        pixel_y >= 10 &&
        pixel_y < 34 &&
        {22'd0, pixel_x} >= 32'd220 &&
        {22'd0, pixel_x} < 32'd316
      ) begin
        digit_index = ({22'd0, pixel_x} - 32'd220) / 16;
        digit_x = ({22'd0, pixel_x} - 32'd220) % 16;
        digit_y = {22'd0, pixel_y} - 32'd12;

        if (digit_y >= 0 && digit_y < DIGIT_H) begin
          selected_digit =
            score_bcd[23 - digit_index*4 -: 4];

          selected_segments = digit_segments(selected_digit);

          if (
            digit_pixel(
              digit_x,
              digit_y,
              selected_segments,
              DIGIT_W,
              DIGIT_H,
              DIGIT_T
            )
          )
            pixel_color = COLOR_UI;
        end
      end

      // --------------------------------------------------
      // Level: two BCD digits.
      // Position: x=440, y=100.
      // --------------------------------------------------
      if (
        {22'd0, pixel_x} >= 32'd440 &&
        {22'd0, pixel_x} < 32'd472 &&
        pixel_y >= 100 &&
        pixel_y < 124
      ) begin
        digit_index = ({22'd0, pixel_x} - 32'd440) / 16;
        digit_x = ({22'd0, pixel_x} - 32'd440) % 16;
        digit_y = {22'd0, pixel_y} - 32'd102;

        selected_digit =
          level_bcd[7 - digit_index*4 -: 4];

        selected_segments = digit_segments(selected_digit);

        if (
          digit_y >= 0 &&
          digit_y < DIGIT_H &&
          digit_pixel(
            digit_x,
            digit_y,
            selected_segments,
            DIGIT_W,
            DIGIT_H,
            DIGIT_T
          )
        )
          pixel_color = COLOR_UI;
      end

      // --------------------------------------------------
      // Lines: three BCD digits.
      // Position: x=440, y=160.
      // --------------------------------------------------
      if (
        {22'd0, pixel_x} >= 32'd440 &&
        {22'd0, pixel_x} < 32'd488 &&
        pixel_y >= 160 &&
        pixel_y < 184
      ) begin
        digit_index = ({22'd0, pixel_x} - 32'd440) / 16;
        digit_x = ({22'd0, pixel_x} - 32'd440) % 16;
        digit_y = {22'd0, pixel_y} - 32'd162;

        selected_digit =
          lines_bcd[11 - digit_index*4 -: 4];

        selected_segments = digit_segments(selected_digit);

        if (
          digit_y >= 0 &&
          digit_y < DIGIT_H &&
          digit_pixel(
            digit_x,
            digit_y,
            selected_segments,
            DIGIT_W,
            DIGIT_H,
            DIGIT_T
          )
        )
          pixel_color = COLOR_UI;
      end

      // --------------------------------------------------
      // Combo: two BCD digits.
      // Position: x=440, y=220.
      // --------------------------------------------------
      if (
        {22'd0, pixel_x} >= 32'd440 &&
        {22'd0, pixel_x} < 32'd472 &&
        pixel_y >= 220 &&
        pixel_y < 244
      ) begin
        digit_index = ({22'd0, pixel_x} - 32'd440) / 16;
        digit_x = ({22'd0, pixel_x} - 32'd440) % 16;
        digit_y = {22'd0, pixel_y} - 32'd222;

        selected_digit =
          combo_bcd[7 - digit_index*4 -: 4];

        selected_segments = digit_segments(selected_digit);

        if (
          digit_y >= 0 &&
          digit_y < DIGIT_H &&
          digit_pixel(
            digit_x,
            digit_y,
            selected_segments,
            DIGIT_W,
            DIGIT_H,
            DIGIT_T
          )
        )
          pixel_color = COLOR_UI;
      end

      // --------------------------------------------------
      // PAUSED / GAME OVER status message.
      // GAME OVER has priority over PAUSED.
      // --------------------------------------------------
      if (
        show_status &&
        pixel_y >= 460 &&
        pixel_y < 474 &&
        {22'd0, pixel_x} >= 32'd220 &&
        {22'd0, pixel_x} < 32'd420
      ) begin

        if (game_over)
          status_index = ({22'd0, pixel_x} - 32'd220) / 12;
        else
          status_index = ({22'd0, pixel_x} - 32'd260) / 12;

        if (
          game_over ||
          (pixel_x >= 260 && pixel_x < 332)
        ) begin
          glyph_x =
            ({22'd0, pixel_x} -
            (game_over ? 32'd220 : 32'd260)) % 12;

          glyph_y = ({22'd0, pixel_y} - 32'd460) / 2;

          glyph =
            letter_bitmap(
              status_character(status_index, game_over)
            );

          glyph_index = glyph_y * 5 + glyph_x / 2;

          if (
            glyph_x < 10 &&
            glyph_y < 7 &&
            glyph[34 - glyph_index]
          )
            pixel_color = COLOR_STATUS;
        end
      end
    end
  end

  assign vga_r = pixel_color[11:8];
  assign vga_g = pixel_color[7:4];
  assign vga_b = pixel_color[3:0];

endmodule

`default_nettype wire
