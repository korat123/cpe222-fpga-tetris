// tb_host_status.v — self-checking testbench for host_status
// Contract: print exactly one `TB_PASS tb_host_status` at the end, or `TB_FAIL tb_host_status: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"

module tb_host_status;
  localparam PERIOD = 200;          // 25 ms on the board
  localparam BUSY   = 20;           // pretend one byte takes 20 clocks on the line
  reg        clk = 0;
  reg        rst = 1;
  reg        line_clear = 0;
  reg        explode = 0;
  reg        bomb = 0, chaos = 0, paused = 0, over = 0, menu = 0, playing = 0;
  reg  [4:0] chaos_countdown = 5'd0;
  reg        tx_busy = 0;
  wire [7:0] tx_data;
  wire       tx_start;
  integer    errors = 0;
  integer    busy_left = 0;
  integer    nbytes = 0;
  integer    i;
  reg  [7:0] got [0:63];

  host_status #(.PERIOD_CLKS(PERIOD)) dut (
    .clk(clk), .rst(rst),
    .line_clear(line_clear), .explode(explode),
    .bomb(bomb), .chaos(chaos), .paused(paused), .over(over), .menu(menu), .playing(playing),
    .chaos_countdown(chaos_countdown),
    .tx_busy(tx_busy), .tx_data(tx_data), .tx_start(tx_start)
  );

  always #5 clk = ~clk;

  // Model of uart_tx: busy from the clock after tx_start for BUSY clocks.
  always @(posedge clk) begin
    if (tx_start) begin
      if (tx_busy) begin
        $display("CHECK FAILED: tx_start while busy");
        errors = errors + 1;
      end
      if (nbytes < 64) got[nbytes] <= tx_data;
      nbytes <= nbytes + 1;
      busy_left <= BUSY;
      tx_busy <= 1'b1;
    end else if (busy_left > 1) begin
      busy_left <= busy_left - 1;
    end else begin
      busy_left <= 0;
      tx_busy <= 1'b0;
    end
  end

  task pulse_line_clear; begin @(negedge clk); line_clear = 1; @(negedge clk); line_clear = 0; end endtask
  task pulse_explode;    begin @(negedge clk); explode = 1;    @(negedge clk); explode = 0;    end endtask

  initial begin : body
    integer n0, seen_lc, seen_ex, k;
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_host_status.vcd"); $dumpvars(0, tb_host_status); end
    repeat (3) @(posedge clk);
    @(negedge clk); rst = 0;

    // Periodic status: flags byte then countdown byte, alternating.
    playing = 1; chaos = 0; bomb = 1; chaos_countdown = 5'd17;
    repeat (2*PERIOD + 10) @(negedge clk);
    `CHECK(nbytes == 2, "one status byte per period")
    `CHECK(got[0] == 8'b01_100001, "flags byte 01 + {bomb,chaos,paused,over,menu,playing}")
    `CHECK(got[1] == {3'b110, 5'd17}, "countdown byte 11 + chaos_countdown")
    repeat (PERIOD) @(negedge clk);
    `CHECK(nbytes == 3 && got[2][7:6] == 2'b01, "flags and countdown keep alternating")

    // Event: line clear is sent at once when the line is free.
    wait (!tx_busy && dut.timer_q > 10);
    n0 = nbytes;
    pulse_line_clear;
    repeat (3) @(negedge clk);
    `CHECK(nbytes == n0 + 1 && got[n0] == 8'b00_000001, "line clear event byte sent at once")

    // Two events while the line is busy are both delivered (same or separate bytes).
    n0 = nbytes;
    pulse_explode;
    pulse_line_clear;
    repeat (3*BUSY) @(negedge clk);
    seen_lc = 0; seen_ex = 0;
    for (k = n0; k < nbytes; k = k + 1)
      if (got[k][7:6] == 2'b00) begin
        if (got[k][0]) seen_lc = 1;
        if (got[k][1]) seen_ex = 1;
      end
    `CHECK(seen_lc && seen_ex, "no event is lost while the line is busy")

    // Events win over a due status byte.
    over = 1; playing = 0; bomb = 0;
    wait (dut.timer_q == 1);
    pulse_explode;
    repeat (3*BUSY) @(negedge clk);
    for (k = 0; k < nbytes; k = k + 1) if (got[k] == 8'b00_000010) n0 = k;
    `CHECK(got[n0 + 1][7:6] != 2'b00, "status byte follows after the event")
    repeat (2*PERIOD) @(negedge clk);
    seen_ex = 0;
    for (k = 0; k < nbytes; k = k + 1) if (got[k] == 8'b01_000100) seen_ex = 1;
    `CHECK(seen_ex, "game-over flag reported")

    // Reset clears pending events and the timer.
    @(negedge clk); line_clear = 1; rst = 1; @(negedge clk); line_clear = 0;
    @(negedge clk); rst = 0;
    n0 = nbytes;
    repeat (PERIOD/2) @(negedge clk);
    `CHECK(nbytes == n0, "reset drops a pending event")

    `TB_FINISH("tb_host_status")
  end
endmodule
