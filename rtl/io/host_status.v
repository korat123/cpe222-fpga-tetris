// host_status.v — owner: Korat
// Game status for the laptop bridge (sound effects and music, docs/input-controller.md).
// Port contract: docs/INTERFACES.md. Bytes, by the top two bits:
//   00 + {0000, explode, line_clear}                   event, sent as soon as the line is free
//   01 + {bomb, chaos, paused, over, menu, playing}    state flags  } one of the two every
//   11 + {0, chaos_countdown[4:0]}                     countdown    } PERIOD_CLKS, alternating
// (10 is the laptop -> FPGA key byte; that runs on the other wire.)
//   parameter PERIOD_CLKS = 2_500_000   25 ms between status bytes
//   input           line_clear   1-cycle pulse: rows were cleared
//   input           explode      1-cycle pulse: a bomb went off
//   input           bomb ... playing, chaos_countdown   levels, sampled when a status byte goes
//   input           tx_busy      from uart_tx
//   output [7:0]    tx_data      byte for uart_tx, valid with tx_start
//   output          tx_start     1-cycle pulse to uart_tx
// Events are OR-ed into a pending register, so none is lost while a byte is on the line;
// two of the same kind before the line is free become one byte (one sound).
`default_nettype none

module host_status #(
  parameter PERIOD_CLKS = 2_500_000
) (
  input  wire          clk,
  input  wire          rst,
  input  wire          line_clear,
  input  wire          explode,
  input  wire          bomb,
  input  wire          chaos,
  input  wire          paused,
  input  wire          over,
  input  wire          menu,
  input  wire          playing,
  input  wire [4:0]    chaos_countdown,
  input  wire          tx_busy,
  output wire [7:0]    tx_data,
  output wire          tx_start
);

  reg [21:0] timer_q;        // counts down; a status byte is due at 0
  reg        due_q;          // a status byte is waiting for the line
  reg        which_q;        // 0 = flags byte next, 1 = countdown byte next
  reg [1:0]  ev_q;           // pending events {explode, line_clear}
  reg [7:0]  data_q;
  reg        start_q;

  assign tx_data  = data_q;
  assign tx_start = start_q;

  wire [1:0] ev_new = {explode, line_clear};
  wire       free   = !tx_busy && !start_q;   // uart_tx raises busy one clock after start

  always @(posedge clk) begin
    if (rst) begin
      timer_q <= PERIOD_CLKS - 1;
      due_q   <= 1'b0;
      which_q <= 1'b0;
      ev_q    <= 2'b00;
      data_q  <= 8'h00;
      start_q <= 1'b0;
    end else begin
      start_q <= 1'b0;
      if (timer_q == 22'd0) begin
        timer_q <= PERIOD_CLKS - 1;
        due_q   <= 1'b1;
      end else begin
        timer_q <= timer_q - 22'd1;
      end

      if (free && ev_q != 2'b00) begin
        data_q  <= {6'b000000, ev_q};
        start_q <= 1'b1;
        ev_q    <= ev_new;                        // keep events that arrive this clock
      end else begin
        ev_q <= ev_q | ev_new;
        if (free && due_q) begin
          data_q  <= which_q ? {3'b110, chaos_countdown}
                             : {2'b01, bomb, chaos, paused, over, menu, playing};
          start_q <= 1'b1;
          which_q <= ~which_q;
          due_q   <= (timer_q == 22'd0);          // a new one became due this clock
        end
      end
    end
  end
endmodule

`default_nettype wire
