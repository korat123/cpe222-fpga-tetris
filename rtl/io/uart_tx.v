// uart_tx.v — owner: Korat
// UART transmitter, 8 data bits, no parity, 1 stop bit (8N1), LSB first. Sends game status to
// the laptop bridge (docs/input-controller.md). Port contract: docs/INTERFACES.md.
//   parameter CLKS_PER_BIT = 868  100 MHz / 115200 baud
//   input           clk          100 MHz system clock
//   input           rst          sync, active-high
//   input  [7:0]    tx_data      byte to send, captured when tx_start = 1 and not busy
//   input           tx_start     1-cycle pulse: send tx_data (ignored while busy)
//   output          tx           UART line to the USB-UART bridge (idle 1)
//   output          busy         1 from the clock after tx_start until the stop bit ends
//
// How it works: a 10-bit shift register holds {stop 1, data, start 0}. Every CLKS_PER_BIT clocks
// (a counter, no derived clock) the next bit goes to the registered tx output.
`default_nettype none

module uart_tx #(
  parameter CLKS_PER_BIT = 868
) (
  input  wire          clk,
  input  wire          rst,
  input  wire [7:0]    tx_data,
  input  wire          tx_start,
  output wire          tx,
  output wire          busy
);

  function integer clog2(input integer value);
    integer v;
    begin
      clog2 = 0;
      for (v = value - 1; v > 0; v = v >> 1) clog2 = clog2 + 1;
    end
  endfunction

  localparam CW = (clog2(CLKS_PER_BIT) < 1) ? 1 : clog2(CLKS_PER_BIT);
  localparam [CW-1:0] FULL = CLKS_PER_BIT - 1;

  reg [9:0]    shift_q;     // bit 0 is on the line
  reg [3:0]    left_q;      // bits still to send (incl. the one on the line); 0 = idle
  reg [CW-1:0] cnt_q;
  reg          tx_q;

  assign tx   = tx_q;
  assign busy = (left_q != 4'd0);

  always @(posedge clk) begin
    if (rst) begin
      shift_q <= 10'h3FF;
      left_q  <= 4'd0;
      cnt_q   <= {CW{1'b0}};
      tx_q    <= 1'b1;
    end else if (left_q == 4'd0) begin
      tx_q <= 1'b1;
      if (tx_start) begin
        shift_q <= {1'b1, tx_data, 1'b0};
        left_q  <= 4'd10;
        cnt_q   <= FULL;
        tx_q    <= 1'b0;                  // start bit
      end
    end else if (cnt_q != {CW{1'b0}}) begin
      cnt_q <= cnt_q - {{(CW-1){1'b0}}, 1'b1};
    end else begin
      // Bit time over: move to the next bit, or finish after the stop bit.
      shift_q <= {1'b1, shift_q[9:1]};
      left_q  <= left_q - 4'd1;
      cnt_q   <= FULL;
      tx_q    <= (left_q == 4'd1) ? 1'b1 : shift_q[1];
    end
  end
endmodule

`default_nettype wire
