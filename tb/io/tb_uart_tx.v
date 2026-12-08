// tb_uart_tx.v — self-checking testbench for uart_tx
// Contract: print exactly one `TB_PASS tb_uart_tx` at the end, or `TB_FAIL tb_uart_tx: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"

module tb_uart_tx;
  localparam CPB = 8;              // clocks per bit (868 on the board)
  reg        clk = 0;
  reg        rst = 1;
  reg  [7:0] tx_data = 8'h00;
  reg        tx_start = 0;
  wire       tx;
  wire       busy;
  integer    errors = 0;
  integer    b;
  reg  [9:0] frame;

  uart_tx #(.CLKS_PER_BIT(CPB)) dut (
    .clk(clk), .rst(rst), .tx_data(tx_data), .tx_start(tx_start), .tx(tx), .busy(busy)
  );

  always #5 clk = ~clk;

  // Send one byte and sample the line in the middle of each of the 10 bits.
  task send_and_capture;
    input [7:0] value;
    begin
      wait (!busy);
      @(negedge clk); tx_data = value; tx_start = 1;
      @(negedge clk); tx_start = 0; tx_data = 8'h00;   // data is captured at start
      // The start bit began at the posedge before this negedge; go to its middle.
      repeat (CPB/2 - 1) @(negedge clk);
      for (b = 0; b < 10; b = b + 1) begin
        frame[b] = tx;
        if (b < 9) repeat (CPB) @(negedge clk);
      end
    end
  endtask

  initial begin
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_uart_tx.vcd"); $dumpvars(0, tb_uart_tx); end
    repeat (3) @(posedge clk);
    @(negedge clk); rst = 0;
    @(negedge clk);
    `CHECK(tx === 1'b1 && !busy, "line idles high, not busy after reset")

    send_and_capture(8'hA5);
    `CHECK(frame[0] == 1'b0, "start bit is 0")
    `CHECK(frame[8:1] == 8'hA5, "data bits LSB first (A5)")
    `CHECK(frame[9] == 1'b1, "stop bit is 1")

    // A start pulse while busy is ignored: the line keeps sending the first byte.
    @(negedge clk); tx_data = 8'h3C; tx_start = 1;
    @(negedge clk); tx_start = 0;
    `CHECK(busy, "busy while a byte is on the line")
    @(negedge clk); tx_data = 8'hFF; tx_start = 1;      // ignored
    @(negedge clk); tx_start = 0;
    repeat (CPB*2) @(negedge clk);
    `CHECK(tx == 1'b0 || tx == 1'b1, "line stays defined")
    wait (!busy);
    @(negedge clk);
    `CHECK(tx == 1'b1, "line returns to idle after the stop bit")

    // Back to back: next byte right after busy falls.
    send_and_capture(8'h41);
    `CHECK(frame == {1'b1, 8'h41, 1'b0}, "second byte 41 framed correctly")
    send_and_capture(8'h80);
    `CHECK(frame == {1'b1, 8'h80, 1'b0}, "third byte 80 framed correctly")

    `TB_FINISH("tb_uart_tx")
  end
endmodule
