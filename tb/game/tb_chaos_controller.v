// tb_chaos_controller.v — self-checking testbench for chaos_controller
// Contract: print exactly one `TB_PASS tb_chaos_controller` at the end, or `TB_FAIL tb_chaos_controller: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"
`include "tetris_defs.vh"

module tb_chaos_controller;
  reg           clk = 0;
  reg           rst = 0;
  reg           tick_second = 0;
  reg           playing = 0;
  reg  [1:0]    rand_bits = 0;
  reg           chaos_en = 1;
  reg           chaos_hard = 0;
  wire          chaos_reverse;
  wire          chaos_fast;
  wire [4:0]    chaos_countdown;
  wire [2:0]    chaos_remaining;
  integer errors = 0;
  integer i;

  chaos_controller dut (
    .clk(clk),
    .rst(rst),
    .tick_second(tick_second),
    .playing(playing),
    .rand_bits(rand_bits),
    .chaos_en(chaos_en),
    .chaos_hard(chaos_hard),
    .chaos_reverse(chaos_reverse),
    .chaos_fast(chaos_fast),
    .chaos_countdown(chaos_countdown),
    .chaos_remaining(chaos_remaining)
  );

  always #5 clk = ~clk;

  task second_tick;
    begin
      @(negedge clk);
      tick_second = 1;
      @(posedge clk);
      #1;
      tick_second = 0;
    end
  endtask

  initial begin
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_chaos_controller.vcd"); $dumpvars(0, tb_chaos_controller); end
    rst = 1;
    repeat (3) begin @(posedge clk); #1; end
    rst = 0;
    @(posedge clk); #1;
    `CHECK(chaos_countdown == `CHAOS_PERIOD_S && chaos_remaining == 0,
           "reset initializes the next-event countdown")
    `CHECK(!chaos_reverse && !chaos_fast, "reset clears active chaos outputs")

    // Countdown and effects freeze unless the game is running.
    repeat (3) second_tick;
    `CHECK(chaos_countdown == `CHAOS_PERIOD_S && chaos_remaining == 0,
           "not-playing ticks do not change chaos timers")

    playing = 1;
    rand_bits = 2'b00;  // even parity selects reversed controls
    for (i = 1; i < `CHAOS_PERIOD_S; i = i + 1) begin
      second_tick;
      `CHECK(chaos_countdown == `CHAOS_PERIOD_S - i, "countdown decrements once per game second")
      `CHECK(!chaos_reverse && !chaos_fast, "no event starts before the countdown expires")
    end
    second_tick;
    `CHECK(chaos_countdown == `CHAOS_PERIOD_S, "countdown reloads at event start")
    `CHECK(chaos_remaining == `CHAOS_LEN_S, "event starts with full duration")
    `CHECK(chaos_reverse && !chaos_fast, "zero selector chooses reverse controls only")

    playing = 0;
    repeat (3) second_tick;
    `CHECK(chaos_remaining == `CHAOS_LEN_S && chaos_reverse,
           "active effect and duration hold while not playing")

    playing = 1;
    for (i = `CHAOS_LEN_S - 1; i > 0; i = i - 1) begin
      second_tick;
      `CHECK(chaos_remaining == i, "active effect counts down one second at a time")
      `CHECK(chaos_reverse && !chaos_fast, "reverse remains active through its duration")
    end
    second_tick;
    `CHECK(chaos_remaining == 0 && !chaos_reverse && !chaos_fast,
           "event outputs clear after five seconds")
    `CHECK(chaos_countdown == `CHAOS_PERIOD_S - `CHAOS_LEN_S,
           "next-event countdown continues during the active event")

    // The next event begins 30 game seconds after the first, and uses the other event type.
    rand_bits = 2'b01;
    for (i = 0; i < `CHAOS_PERIOD_S - `CHAOS_LEN_S - 1; i = i + 1) begin
      second_tick;
      `CHECK(!chaos_reverse && !chaos_fast, "gap between events has no active effect")
    end
    `CHECK(chaos_countdown == 5'd1, "countdown reaches one before the next event")
    second_tick;
    `CHECK(chaos_countdown == `CHAOS_PERIOD_S && chaos_remaining == `CHAOS_LEN_S,
           "second event starts at the 30-second period")
    `CHECK(!chaos_reverse && chaos_fast, "one selector chooses double speed only")

    // A missing tick is ignored and does not shorten the event.
    tick_second = 0;
    repeat (4) begin @(posedge clk); #1; end
    `CHECK(chaos_remaining == `CHAOS_LEN_S && chaos_fast,
           "timer changes only on tick_second")

    // CHAOS setting (#111): HARD = an event every 15 game seconds.
    chaos_hard = 1; playing = 1;
    @(negedge clk) rst = 1; @(negedge clk) rst = 0;
    `CHECK(chaos_countdown == 5'd15, "HARD: first event in 15 seconds")
    for (i = 1; i < 15; i = i + 1) second_tick;
    `CHECK(!chaos_reverse && !chaos_fast && chaos_countdown == 5'd1, "HARD: no event before 15 seconds")
    second_tick;
    `CHECK((chaos_reverse || chaos_fast) && chaos_countdown == 5'd15 && chaos_remaining == `CHAOS_LEN_S,
           "HARD: event at 15 seconds, next one 15 seconds later")
    // OFF: never starts an event.
    chaos_hard = 0; chaos_en = 0;
    @(negedge clk) rst = 1; @(negedge clk) rst = 0;
    for (i = 0; i < 70; i = i + 1) begin
      second_tick;
      `CHECK(!chaos_reverse && !chaos_fast && chaos_remaining == 0, "OFF: no chaos event")
    end

    // Power-up without reset (board bug 2026-12-09): the countdown flip-flops come up at 0
    // after programming, because their reset value depends on chaos_hard. The first game must
    // still wait the full period instead of starting chaos in its first second.
    chaos_en = 1; chaos_hard = 0; playing = 1;
    @(negedge clk) rst = 1; @(negedge clk) rst = 0;
    @(negedge clk) dut.chaos_countdown = 5'd0;
    second_tick;
    `CHECK(!chaos_reverse && !chaos_fast && chaos_remaining == 0,
           "power-up: a zero countdown does not start chaos")
    `CHECK(chaos_countdown == `CHAOS_PERIOD_S - 1, "power-up: zero countdown reloads the period")
    for (i = 2; i < `CHAOS_PERIOD_S; i = i + 1) second_tick;
    `CHECK(!chaos_reverse && !chaos_fast && chaos_countdown == 5'd1,
           "power-up: no event before 30 seconds")
    second_tick;
    `CHECK((chaos_reverse || chaos_fast) && chaos_remaining == `CHAOS_LEN_S,
           "power-up: first event at 30 seconds, as after a reset")
    chaos_hard = 1;
    @(negedge clk) rst = 1; @(negedge clk) rst = 0;
    @(negedge clk) dut.chaos_countdown = 5'd0;
    for (i = 1; i < 15; i = i + 1) second_tick;
    `CHECK(!chaos_reverse && !chaos_fast && chaos_countdown == 5'd1,
           "power-up HARD: no event before 15 seconds")
    second_tick;
    `CHECK((chaos_reverse || chaos_fast) && chaos_remaining == `CHAOS_LEN_S,
           "power-up HARD: first event at 15 seconds")

    `TB_FINISH("tb_chaos_controller")
  end
endmodule
