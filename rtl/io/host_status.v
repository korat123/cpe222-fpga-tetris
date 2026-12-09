// host_status.v — owner: Korat
// Game status for the laptop bridge (sound effects and music, docs/input-controller.md).
// Port contract: docs/INTERFACES.md. Bytes, by the top two bits:
//   00 + kind[2:0] + arg[2:0]                          event, sent as soon as the line is free
//        kind 0 lock without a clear   1 line clear (arg = combo, 7 = 7 or more)
//             2 bomb start             3 bomb explodes     4 FREEZE starts
//             5 level up               6 game over
//             7 UI sound (arg 0 pause, 1 resume, 2 menu move, 3 menu select)
//   01 + {bomb, chaos, paused, over, menu, playing}    state flags  } one of the three every
//   11 + {freeze, time[4:0]}                           time         } PERIOD_CLKS, in this
//   10 + {music[2:0], sfx[2:0]}                        volumes 0..5 } order (#113)
//        time = chaos_remaining while chaos runs, else chaos_countdown
//        sfx / music = SETTINGS volumes, the bridge plays effects at sfx/5, music at music/5 (0 = mute)
// (The laptop -> FPGA key bytes run on the other wire.)
//   parameter PERIOD_CLKS = 2_500_000   25 ms between status bytes
// Each event kind has its own pending bit, so none is lost while a byte is on the line; two
// of the same kind before the line is free become one byte (one sound). When several are
// pending the order is: game over, UI, explode, clear, level up, bomb start, freeze, lock.
// Pause/resume are the edges of `paused` while a game runs.
`default_nettype none

module host_status #(
  parameter PERIOD_CLKS = 2_500_000
) (
  input  wire          clk,
  input  wire          rst,
  input  wire          line_clear,
  input  wire          lock,
  input  wire          explode,
  input  wire          menu_move,
  input  wire          menu_select,
  input  wire [3:0]    combo,
  input  wire [3:0]    level,
  input  wire          bomb,
  input  wire          freeze,
  input  wire          chaos,
  input  wire          paused,
  input  wire          over,
  input  wire          menu,
  input  wire          playing,
  input  wire [4:0]    chaos_countdown,
  input  wire [2:0]    chaos_remaining,
  input  wire [2:0]    sfx,
  input  wire [2:0]    music,
  input  wire          tx_busy,
  output wire [7:0]    tx_data,
  output wire          tx_start
);

  localparam K_LOCK = 3'd0, K_CLEAR = 3'd1, K_BOMB = 3'd2, K_EXPLODE = 3'd3,
             K_FREEZE = 3'd4, K_LEVEL = 3'd5, K_OVER = 3'd6, K_UI = 3'd7;

  reg [21:0] timer_q;        // counts down; a status byte is due at 0
  reg        due_q;          // a status byte is waiting for the line
  reg [1:0]  which_q;        // next status byte: 0 flags, 1 time, 2 sound
  reg [6:0]  ev_q;           // pending events, bit index = kind
  reg [3:0]  ui_q;           // pending UI sounds, bit index = arg
  reg        paused_q;
  reg        bomb_q, freeze_q, over_q;
  reg [3:0]  level_q;
  reg        armed_q;        // 0 in the first clock after reset: edges not valid yet
  reg [7:0]  data_q;
  reg        start_q;

  assign tx_data  = data_q;
  assign tx_start = start_q;

  // New events this clock (edges of the level inputs).
  wire [6:0] ev_new;
  assign ev_new[K_LOCK]    = lock;
  assign ev_new[K_CLEAR]   = line_clear;
  assign ev_new[K_BOMB]    = armed_q && bomb && !bomb_q;
  assign ev_new[K_EXPLODE] = explode;
  assign ev_new[K_FREEZE]  = armed_q && freeze && !freeze_q;
  assign ev_new[K_LEVEL]   = armed_q && playing && (level > level_q);
  assign ev_new[K_OVER]    = armed_q && over && !over_q;
  wire [3:0] ui_new = {menu_select, menu_move,
                       armed_q && playing && !paused && paused_q,     // resume
                       armed_q && playing && paused && !paused_q};    // pause
  // Lowest pending UI sound.
  wire [1:0] ui_pick = ui_q[0] ? 2'd0 : ui_q[1] ? 2'd1 : ui_q[2] ? 2'd2 : 2'd3;

  // Highest-priority pending event.
  reg [2:0] pick;
  always @* begin
    if      (ev_q[K_OVER])    pick = K_OVER;
    else if (ui_q != 4'd0)    pick = K_UI;
    else if (ev_q[K_EXPLODE]) pick = K_EXPLODE;
    else if (ev_q[K_CLEAR])   pick = K_CLEAR;
    else if (ev_q[K_LEVEL])   pick = K_LEVEL;
    else if (ev_q[K_BOMB])    pick = K_BOMB;
    else if (ev_q[K_FREEZE])  pick = K_FREEZE;
    else                      pick = K_LOCK;
  end
  // The combo is read when the clear byte goes out: score_combo updates it one clock after
  // clear_done, and the byte leaves at the earliest one clock after the event.
  wire [2:0] combo_arg = (combo > 4'd7) ? 3'd7 : combo[2:0];
  wire [2:0] ev_arg    = (pick == K_CLEAR) ? combo_arg :
                         (pick == K_UI)    ? {1'b0, ui_pick} : 3'd0;
  wire [4:0] time_v    = chaos ? {2'b00, chaos_remaining} : chaos_countdown;

  wire       free = !tx_busy && !start_q;   // uart_tx raises busy one clock after start

  always @(posedge clk) begin
    if (rst) begin
      timer_q  <= PERIOD_CLKS - 1;
      due_q    <= 1'b0;
      which_q  <= 2'd0;
      ev_q     <= 7'd0;
      ui_q     <= 4'd0;
      paused_q <= 1'b0;
      bomb_q   <= 1'b0;
      freeze_q <= 1'b0;
      over_q   <= 1'b0;
      level_q  <= 4'd1;
      armed_q  <= 1'b0;
      data_q   <= 8'h00;
      start_q  <= 1'b0;
    end else begin
      start_q  <= 1'b0;
      bomb_q   <= bomb;
      freeze_q <= freeze;
      over_q   <= over;
      paused_q <= paused;
      level_q  <= level;
      armed_q  <= 1'b1;
      if (timer_q == 22'd0) begin
        timer_q <= PERIOD_CLKS - 1;
        due_q   <= 1'b1;
      end else begin
        timer_q <= timer_q - 22'd1;
      end

      if (free && (ev_q != 7'd0 || ui_q != 4'd0)) begin
        data_q  <= {2'b00, pick, ev_arg};
        start_q <= 1'b1;
        if (pick == K_UI) begin
          ev_q <= ev_q | ev_new;
          ui_q <= (ui_q & ~(4'd1 << ui_pick)) | ui_new;
        end else begin
          ev_q <= (ev_q & ~(7'd1 << pick)) | ev_new;
          ui_q <= ui_q | ui_new;
        end
      end else begin
        ev_q <= ev_q | ev_new;
        ui_q <= ui_q | ui_new;
        if (free && due_q) begin
          data_q  <= (which_q == 2'd0) ? {2'b01, bomb, chaos, paused, over, menu, playing} :
                     (which_q == 2'd1) ? {2'b11, freeze, time_v} :
                                         {2'b10, music, sfx};
          start_q <= 1'b1;
          which_q <= (which_q == 2'd2) ? 2'd0 : which_q + 2'd1;
          due_q   <= (timer_q == 22'd0);          // a new one became due this clock
        end
      end
    end
  end
endmodule

`default_nettype wire
