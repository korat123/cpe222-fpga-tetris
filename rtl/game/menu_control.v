// menu_control.v — owner: Korat
// Main menu (START GAME / SETTINGS / QUIT), the SETTINGS screen (#111), game over choices
// (RESTART / MAIN MENU), QUIT screen-off and the high score. game_fsm is unchanged: it still starts on a rotate pulse in S_START_MENU; this module
// decides when that pulse reaches it and resets the game modules for RESTART / MAIN MENU / SW0.
// Port contract: docs/INTERFACES.md.
//   parameter SETTLE_CLKS = 64   wait after entering game over before reading score_bcd
//                                (score_combo's serial BCD needs ~21 clocks)
//   input  rst          hard reset (CPU_RESET): clears everything, including the high score
//   input  sw_reset     synchronized SW0: back to the menu, keeps the high score
//   input  down         level (soft drop): each new press moves the arrow down (wraps)
//   input  up           level (#113, BTNU or host UP): each new press moves the arrow up (wraps);
//                       while it is held a select pulse is ignored (the up arrow also rotates)
//   input  select       rotate pulse: picks the highlighted option; passed through while playing
//   input  any_key      pulse when any key is pressed: wakes the screen after QUIT (so does up)
//   output game_rst     reset for the game modules (1 clock for RESTART / MAIN MENU, level for SW0)
//   output fsm_rotate   rotate pulse for game_fsm
//   output menu_sel     main menu: 0 START GAME, 1 SETTINGS, 2 QUIT; game over: 0 RESTART, 1 MAIN MENU
//   output quit         1 = QUIT chosen: tetris_top blanks the screen, LEDs and 7-seg
//   output high_bcd     best score since CPU_RESET (6 BCD digits)
//   output new_record   1 on the game over screen when this game beat the old high score
//   output menu_move, menu_select   1-clock pulses for the menu sounds (host_status)
//   output settings     1 = the SETTINGS screen is open (in the main menu)
//   output set_row      SETTINGS row 0-8: START LEVEL, RANDOM, CHAOS, GHOST, DEMO TIMER, SFX, MUSIC,
//                       COLOURS, BACK. Down/up move to the next/previous row (wrap); rotate changes the value.
//   output set_*        the settings; kept through game resets and SW0, defaults after CPU_RESET:
//                       set_level 1-10 (1), set_bag 1 = 7-BAG (1), set_chaos 0 OFF / 1 NORMAL /
//                       2 HARD (1), set_ghost (1), set_demo (0), set_sfx 0-5 (3),
//                       set_music 0-5 (3) (#113: laptop volumes), set_cb (0)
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
  input  wire          up,
  input  wire          select,
  input  wire          any_key,
  output wire          game_rst,
  output wire          fsm_rotate,
  output wire [1:0]    menu_sel,
  output wire          quit,
  output wire [23:0]   high_bcd,
  output wire          new_record,
  output wire          menu_move,
  output wire          menu_select,
  output wire          settings,
  output wire [3:0]    set_row,
  output reg  [3:0]    set_level,
  output reg           set_bag,
  output reg  [1:0]    set_chaos,
  output reg           set_ghost,
  output reg           set_demo,
  output reg  [2:0]    set_sfx,
  output reg  [2:0]    set_music,
  output reg           set_cb
);

  wire in_menu = (game_state == `S_START_MENU);
  wire in_over = (game_state == `S_GAME_OVER);

  reg [1:0]  sel_q;
  reg        quit_q, record_q, down_q, up_q, restart_q, rst_pulse_q;
  reg        settings_q;
  reg [3:0]  row_q;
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
  assign settings    = settings_q;
  assign set_row     = row_q;

  wire down_press = down && !down_q;
  wire up_press   = up && !up_q;
  wire pick       = select && !up;            // menus: the up arrow moves, never selects

  always @(posedge clk) begin
    if (rst) begin
      sel_q       <= 2'd0;
      quit_q      <= 1'b0;
      record_q    <= 1'b0;
      settings_q  <= 1'b0;
      row_q       <= 4'd0;
      set_level   <= 4'd1;
      set_bag     <= 1'b1;
      set_chaos   <= 2'd1;
      set_ghost   <= 1'b1;
      set_demo    <= 1'b0;
      set_sfx     <= 3'd3;
      set_music   <= 3'd3;
      set_cb      <= 1'b0;
      down_q      <= 1'b0;
      up_q        <= 1'b0;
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
      up_q        <= up;
      rst_pulse_q <= 1'b0;
      start_q     <= 1'b0;
      move_q      <= 1'b0;
      pick_q      <= 1'b0;
      was_menu_q  <= in_menu;
      was_over_q  <= in_over;

      // Every screen opens on its upper option.
      if ((in_menu && !was_menu_q) || (in_over && !was_over_q))
        sel_q <= 2'd0;

      if (sw_reset) begin
        sel_q      <= 2'd0;
        settings_q <= 1'b0;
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
          if (any_key || up_press) begin           // wake up only; the key does not start a game (#113: or UP)
            quit_q <= 1'b0;
            sel_q  <= 2'd0;
          end
        end else if (settings_q) begin             // SETTINGS screen
          if (pick) begin
            pick_q <= 1'b1;
            case (row_q)
              4'd0: set_level <= (set_level == 4'd10) ? 4'd1 : set_level + 4'd1;
              4'd1: set_bag   <= ~set_bag;
              4'd2: set_chaos <= (set_chaos == 2'd2) ? 2'd0 : set_chaos + 2'd1;
              4'd3: set_ghost <= ~set_ghost;
              4'd4: set_demo  <= ~set_demo;
              4'd5: set_sfx   <= (set_sfx == 3'd5) ? 3'd0 : set_sfx + 3'd1;
              4'd6: set_music <= (set_music == 3'd5) ? 3'd0 : set_music + 3'd1;
              4'd7: set_cb    <= ~set_cb;
              default: begin                       // BACK: arrow stays on SETTINGS
                settings_q <= 1'b0;
                sel_q      <= 2'd1;
              end
            endcase
          end else if (down_press) begin
            row_q  <= (row_q == 4'd8) ? 4'd0 : row_q + 4'd1;   // 8 (BACK) wraps to 0
            move_q <= 1'b1;
          end else if (up_press) begin
            row_q  <= (row_q == 4'd0) ? 4'd8 : row_q - 4'd1;   // 0 wraps to 8 (BACK)
            move_q <= 1'b1;
          end
        end else if (pick) begin
          pick_q <= 1'b1;
          case (sel_q)
            2'd0:    start_q <= 1'b1;
            2'd1: begin settings_q <= 1'b1; row_q <= 4'd0; end
            default: quit_q  <= 1'b1;
          endcase
        end else if (down_press) begin
          sel_q  <= (sel_q == 2'd2) ? 2'd0 : sel_q + 2'd1;
          move_q <= 1'b1;
        end else if (up_press) begin
          sel_q  <= (sel_q == 2'd0) ? 2'd2 : sel_q - 2'd1;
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
        if (pick) begin
          pick_q      <= 1'b1;
          rst_pulse_q <= 1'b1;
          restart_q   <= (sel_q == 2'd0);          // RESTART: start again after the reset
        end else if (down_press || up_press) begin  // two options: up and down both toggle
          sel_q  <= {1'b0, ~sel_q[0]};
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
