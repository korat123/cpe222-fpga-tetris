// chaos_controller.v — owner: Teerawit
// Port contract: docs/INTERFACES.md — change ports only together with that file.
`default_nettype none
`include "tetris_defs.vh"

module chaos_controller (
  input  wire          clk,
  input  wire          rst,
  input  wire          tick_second,
  input  wire          playing,
  input  wire [1:0]    rand_bits,
  input  wire          chaos_en,      // SETTINGS CHAOS: 0 = OFF, no events (#111)
  input  wire          chaos_hard,    // SETTINGS CHAOS HARD: shorter waits (15 / 13 / 10 s)
  input  wire [3:0]    level,         // score_combo level: 1-4 / 5-9 / 10-15 pick the wait and length
  output reg           chaos_reverse,
  output reg           chaos_fast,
  output reg  [4:0]    chaos_countdown,
  output reg  [2:0]    chaos_remaining
);

  // CHAOS by level (3 tiers). The wait counts only while no event runs: it is loaded one clock
  // after reset and when an event ends, and the length when an event starts, so a level up
  // mid-wait changes the next event, not the running countdown.
  wire tier_high = (level >= `CHAOS_LEVEL_HIGH);
  wire tier_mid  = (level >= `CHAOS_LEVEL_MID) && !tier_high;
  wire [4:0] period = chaos_hard ? (tier_high ? `CHAOS_HARD_PERIOD_HIGH_S :
                                    tier_mid  ? `CHAOS_HARD_PERIOD_MID_S  : `CHAOS_HARD_PERIOD_S)
                                 : (tier_high ? `CHAOS_PERIOD_HIGH_S :
                                    tier_mid  ? `CHAOS_PERIOD_MID_S  : `CHAOS_PERIOD_S);
  wire [2:0] len = tier_high ? `CHAOS_LEN_HIGH_S : tier_mid ? `CHAOS_LEN_MID_S : `CHAOS_LEN_S;

  // score_combo resets the level in the same clock as this module, so during rst `level` is
  // still the old game's: load the first wait one clock after the reset.
  reg load_q;

  always @(posedge clk) begin
    if (rst) begin
      chaos_reverse <= 1'b0;
      chaos_fast <= 1'b0;
      chaos_countdown <= period;
      chaos_remaining <= 3'd0;
      load_q <= 1'b1;
    end else if (load_q) begin
      chaos_countdown <= period;
      load_q <= 1'b0;
    end else if (tick_second && playing && chaos_en) begin
      if (chaos_countdown == 5'd0) begin
        // Only after programming without a reset: the reset value depends on chaos_hard, so
        // these flip-flops power up at 0. Act as if the reset happened one second ago.
        chaos_countdown <= period - 5'd1;
      end else if (chaos_remaining != 3'd0) begin
        // Event running: the wait holds; when the event ends the full wait starts
        // (play test 2026-12-09: CHAOS IN shows the whole 30 s after an event).
        if (chaos_remaining == 3'd1) begin
          chaos_remaining <= 3'd0;
          chaos_reverse <= 1'b0;
          chaos_fast <= 1'b0;
          chaos_countdown <= period;
        end else begin
          chaos_remaining <= chaos_remaining - 3'd1;
        end
      end else if (chaos_countdown <= 5'd1) begin
        chaos_remaining <= len;
        if ((rand_bits[0] ^ rand_bits[1]) == `CHAOS_REVERSE) begin
          chaos_reverse <= 1'b1;
          chaos_fast <= 1'b0;
        end else begin
          chaos_reverse <= 1'b0;
          chaos_fast <= 1'b1;
        end
      end else begin
        chaos_countdown <= chaos_countdown - 5'd1;
      end
    end
  end

endmodule

`default_nettype wire
