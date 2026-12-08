// menu_control.v — owner: Korat
// Main menu (START GAME / QUIT), game over choices (RESTART / MAIN MENU), QUIT screen-off and the
// high score. game_fsm is unchanged: it still starts on a rotate pulse in S_START_MENU; this module
// decides when that pulse reaches it and resets the game modules for RESTART / MAIN MENU / SW0.
// Port contract: docs/INTERFACES.md.
//   parameter SETTLE_CLKS = 64   wait after entering game over before reading score_bcd
//                                (score_combo's serial BCD needs ~21 clocks)
//   input  rst          hard reset (CPU_RESET): clears everything, including the high score
//   input  sw_reset     synchronized SW0: back to the menu, keeps the high score
//   input  down         level (soft drop): each new press moves the arrow (wraps)
//   input  select       rotate pulse: picks the highlighted option; passed through while playing
//   input  any_key      pulse when any key is pressed: wakes the screen after QUIT
//   output game_rst     reset for the game modules (1 clock for RESTART / MAIN MENU, level for SW0)
//   output fsm_rotate   rotate pulse for game_fsm
//   output menu_sel     0 = upper option (START GAME / RESTART), 1 = lower (QUIT / MAIN MENU)
//   output quit         1 = QUIT chosen: tetris_top blanks the screen, LEDs and 7-seg
//   output high_bcd     best score since CPU_RESET (6 BCD digits)
//   output new_record   1 on the game over screen when this game beat the old high score
//   output menu_move, menu_select   1-clock pulses for the menu sounds (host_status)
`default_nettype none
`include "tetris_defs.vh"

module menu_control #(
  parameter SETTLE_CLKS = 64
) (
  input  wire          clk,
  input  wire          rst,
  input  wire          sw_reset,
  input  wire [2:0]    game_state,
  input  wire [23:0]   score_bcd,
  input  wire          down,
  input  wire          select,
  input  wire          any_key,
  output wire          game_rst,
  output wire          fsm_rotate,
  output wire          menu_sel,
  output wire          quit,
  output wire [23:0]   high_bcd,
  output wire          new_record,
  output wire          menu_move,
  output wire          menu_select
);

  wire in_menu = (game_state == `S_START_MENU);
  wire in_over = (game_state == `S_GAME_OVER);

  reg        sel_q, quit_q, record_q, down_q, restart_q, rst_pulse_q;
  reg        start_q, move_q, pick_q, judged_q, was_menu_q, was_over_q;
  reg [23:0] high_q;
  reg [6:0]  settle_q;

  assign game_rst    = rst_pulse_q | sw_reset;
  assign fsm_rotate  = (!in_menu && !in_over) ? select : start_q;
  assign menu_sel    = sel_q;
  assign quit        = quit_q;
  assign high_bcd    = high_q;
  assign new_record  = record_q;
  assign menu_move   = move_q;
  assign menu_select = pick_q;

  wire down_press = down && !down_q;

  always @(posedge clk) begin
    if (rst) begin
      sel_q       <= 1'b0;
      quit_q      <= 1'b0;
      record_q    <= 1'b0;
      down_q      <= 1'b0;
      restart_q   <= 1'b0;
      rst_pulse_q <= 1'b0;
      start_q     <= 1'b0;
      move_q      <= 1'b0;
      pick_q      <= 1'b0;
      judged_q    <= 1'b0;
      was_menu_q  <= 1'b0;
      was_over_q  <= 1'b0;
      high_q      <= 24'h000000;
      settle_q    <= 7'd0;
    end else begin
      down_q      <= down;
      rst_pulse_q <= 1'b0;
      start_q     <= 1'b0;
      move_q      <= 1'b0;
      pick_q      <= 1'b0;
      was_menu_q  <= in_menu;
      was_over_q  <= in_over;

      // Every screen opens on its upper option.
      if ((in_menu && !was_menu_q) || (in_over && !was_over_q))
        sel_q <= 1'b0;

      if (sw_reset) begin
        sel_q     <= 1'b0;
        quit_q    <= 1'b0;
        record_q  <= 1'b0;
        restart_q <= 1'b0;
        judged_q  <= 1'b0;
        settle_q  <= 7'd0;
      end else if (in_menu) begin
        record_q <= 1'b0;
        judged_q <= 1'b0;
        settle_q <= 7'd0;
        if (restart_q) begin                       // RESTART: start as soon as the menu is back
          restart_q <= 1'b0;
          start_q   <= 1'b1;
        end else if (quit_q) begin
          if (any_key) begin                       // wake up only; the key does not start a game
            quit_q <= 1'b0;
            sel_q  <= 1'b0;
          end
        end else if (select) begin
          pick_q <= 1'b1;
          if (sel_q) quit_q  <= 1'b1;
          else       start_q <= 1'b1;
        end else if (down_press) begin
          sel_q  <= ~sel_q;
          move_q <= 1'b1;
        end
      end else if (in_over) begin
        if (!judged_q) begin
          if (settle_q == SETTLE_CLKS[6:0]) begin
            judged_q <= 1'b1;
            if (score_bcd > high_q) begin          // BCD digits compare like the number
              high_q   <= score_bcd;
              record_q <= 1'b1;
            end
          end else begin
            settle_q <= settle_q + 7'd1;
          end
        end
        if (select) begin
          pick_q      <= 1'b1;
          rst_pulse_q <= 1'b1;
          restart_q   <= ~sel_q;                   // RESTART: start again after the reset
        end else if (down_press) begin
          sel_q  <= ~sel_q;
          move_q <= 1'b1;
        end
      end else begin
        settle_q <= 7'd0;
        judged_q <= 1'b0;
        record_q <= 1'b0;
      end
    end
  end
endmodule

`default_nettype wire
