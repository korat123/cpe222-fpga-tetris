// juice_events.v — owner: Korat (optional P5, #112)
// Line-clear banner for the middle of the board (mockup banners.html, option 3:
// everything in one band for BANNER_CLKS). A clear shows a banner when there is
// something to tell: 2-4 lines (DOUBLE / TRIPLE / TETRIS), a combo of 2 or more,
// or a level up. The banner holds the points this clear earned (same rule as
// score_combo: 100/300/500/800, plus 50 x combo for a piece clear), the combo
// and the new level. A new clear replaces the banner and restarts its time.
// Port contract: docs/INTERFACES.md.
//   parameter BANNER_CLKS = 150_000_000   1.5 s
//   input  clear_done      1-cycle pulse from line_clear
//   input  lines_cleared   0-4, valid with clear_done
//   input  piece_clear     1 = this scan follows a piece lock (has a combo); 0 = post-bomb scan
//   input  combo, level    from score_combo; they take the new values on the clear_done edge
//   output banner_on       1 while the banner shows
//   output banner_big      0 none, 1 DOUBLE, 2 TRIPLE, 3 TETRIS
//   output banner_pts      points of the clear, 4 BCD digits
//   output banner_combo    combo to show (0 = no combo line)
//   output banner_level    new level to show (0 = no level line)
`default_nettype none

module juice_events #(
  parameter BANNER_CLKS = 150_000_000
) (
  input  wire          clk,
  input  wire          rst,
  input  wire          clear_done,
  input  wire [2:0]    lines_cleared,
  input  wire          piece_clear,
  input  wire [3:0]    combo,
  input  wire [3:0]    level,
  output reg           banner_on,
  output reg  [1:0]    banner_big,
  output reg  [15:0]   banner_pts,
  output reg  [3:0]    banner_combo,
  output reg  [3:0]    banner_level
);

  reg        pend_q, piece_q;
  reg [2:0]  lines_q;
  reg [3:0]  old_level_q;
  reg [27:0] timer_q;


  // Points in BCD: 50 x combo = (combo / 2) hundreds + 5 tens when combo is odd.
  reg [3:0] base_h;
  always @* begin
    case (lines_q)
      3'd2:    base_h = 4'd3;
      3'd3:    base_h = 4'd5;
      3'd4:    base_h = 4'd8;
      default: base_h = 4'd1;
    endcase
  end
  wire [4:0] hund   = {1'b0, base_h} + (piece_q ? {2'b00, combo[3:1]} : 5'd0);   // 1..15
  wire       thou   = (hund >= 5'd10);
  wire [4:0] hund_r = thou ? hund - 5'd10 : hund;
  wire [15:0] pts   = {3'b000, thou, hund_r[3:0], (piece_q && combo[0]) ? 4'd5 : 4'd0, 4'd0};

  wire show_combo = piece_q && (combo >= 4'd2);
  wire level_up   = (level > old_level_q);
  wire show       = (lines_q >= 3'd2) || show_combo || level_up;
  wire unused     = &{1'b0, hund_r[4]};

  always @(posedge clk) begin
    if (rst) begin
      pend_q       <= 1'b0;
      piece_q      <= 1'b0;
      lines_q      <= 3'd0;
      old_level_q  <= 4'd0;
      timer_q      <= 28'd0;
      banner_on    <= 1'b0;
      banner_big   <= 2'd0;
      banner_pts   <= 16'h0000;
      banner_combo <= 4'd0;
      banner_level <= 4'd0;
    end else begin
      pend_q <= 1'b0;
      if (clear_done && lines_cleared != 3'd0) begin   // capture; read combo/level next clock
        pend_q      <= 1'b1;
        piece_q     <= piece_clear;
        lines_q     <= lines_cleared;
        old_level_q <= level;
      end
      if (pend_q && show) begin
        timer_q      <= BANNER_CLKS[27:0];
        banner_on    <= 1'b1;
        banner_big   <= (lines_q >= 3'd2) ? lines_q[1:0] - 2'd1 : 2'd0;   // 2,3,4 -> 1,2,3 (4 = 3'b100)
        banner_pts   <= pts;
        banner_combo <= show_combo ? combo : 4'd0;
        banner_level <= level_up ? level : 4'd0;
      end else if (timer_q != 28'd0) begin
        timer_q <= timer_q - 28'd1;
        if (timer_q == 28'd1) banner_on <= 1'b0;   // registered flag: off with the timer
      end
    end
  end

endmodule

`default_nettype wire
