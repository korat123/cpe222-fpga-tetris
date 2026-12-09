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
  reg  [3:0]    level = 4'd1;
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
    .level(level),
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

  // Game reset at level lv, then one clock (the period is taken from the level after the reset).
  task start_at;
    input [3:0] lv;
    begin
      level = lv;
      @(negedge clk) rst = 1;
      @(negedge clk) rst = 0;
      @(posedge clk); #1;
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
    `CHECK(chaos_countdown == 5'd1, "countdown holds while the event runs")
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
    `CHECK(chaos_countdown == `CHAOS_PERIOD_S,
           "the full wait starts again when the event ends (play test 2026-12-09)")

    // The next event begins 30 game seconds after the first one ENDS, and uses the other type.
    rand_bits = 2'b01;
    for (i = 0; i < `CHAOS_PERIOD_S - 1; i = i + 1) begin
      second_tick;
      `CHECK(!chaos_reverse && !chaos_fast, "gap between events has no active effect")
    end
    `CHECK(chaos_countdown == 5'd1, "countdown reaches one before the next event")
    second_tick;
    `CHECK(chaos_countdown == 5'd1 && chaos_remaining == `CHAOS_LEN_S,
           "second event starts 30 seconds after the first one ended")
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
    `CHECK((chaos_reverse || chaos_fast) && chaos_remaining == `CHAOS_LEN_S, "HARD: event at 15 seconds")
    for (i = 0; i < `CHAOS_LEN_S; i = i + 1) second_tick;
    `CHECK(!chaos_reverse && !chaos_fast && chaos_countdown == 5'd15, "HARD: 15 seconds again after the event")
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

    // CHAOS by level: levels 1-4 / 5-9 / 10-15 wait 30 / 25 / 20 s (HARD 15 / 13 / 10 s)
    // and last 5 / 6 / 7 s.
    chaos_en = 1; chaos_hard = 0; playing = 1;
    start_at(4'd4);  `CHECK(chaos_countdown == 5'd30, "level 4: wait 30 s")
    start_at(4'd5);  `CHECK(chaos_countdown == 5'd25, "level 5: wait 25 s")
    start_at(4'd9);  `CHECK(chaos_countdown == 5'd25, "level 9: wait 25 s")
    start_at(4'd10); `CHECK(chaos_countdown == 5'd20, "level 10: wait 20 s")
    start_at(4'd15); `CHECK(chaos_countdown == 5'd20, "level 15: wait 20 s")
    chaos_hard = 1;
    start_at(4'd4);  `CHECK(chaos_countdown == 5'd15, "HARD level 4: wait 15 s")
    start_at(4'd5);  `CHECK(chaos_countdown == 5'd13, "HARD level 5: wait 13 s")
    start_at(4'd10); `CHECK(chaos_countdown == 5'd10, "HARD level 10: wait 10 s")
    // Length and the next wait come from the level when the event starts.
    for (i = 1; i < 10; i = i + 1) second_tick;
    `CHECK(!chaos_reverse && !chaos_fast && chaos_countdown == 5'd1, "HARD level 10: no event before 10 s")
    second_tick;
    `CHECK((chaos_reverse || chaos_fast) && chaos_remaining == 3'd7, "HARD level 10: a 7 s event")
    for (i = 1; i < 7; i = i + 1) second_tick;
    `CHECK(chaos_remaining == 3'd1 && (chaos_reverse || chaos_fast), "level 10: still active in its 7th second")
    second_tick;
    `CHECK(chaos_remaining == 3'd0 && !chaos_reverse && !chaos_fast, "level 10: the event ends after 7 s")
    `CHECK(chaos_countdown == 5'd10, "HARD level 10: 10 s wait after the event ends")
    chaos_hard = 0;
    start_at(4'd5);
    for (i = 0; i < 25; i = i + 1) second_tick;
    `CHECK((chaos_reverse || chaos_fast) && chaos_remaining == 3'd6, "level 5: a 6 s event")
    for (i = 0; i < 6; i = i + 1) second_tick;
    `CHECK(!chaos_reverse && !chaos_fast && chaos_countdown == 5'd25, "level 5: 25 s wait after the event")
    // A level up mid-wait does not make the countdown jump; it counts from the next event.
    start_at(4'd1);
    for (i = 0; i < 10; i = i + 1) second_tick;
    level = 4'd10;
    second_tick;
    `CHECK(chaos_countdown == 5'd19, "level up mid-wait: the countdown keeps going")
    for (i = 0; i < 18; i = i + 1) second_tick;
    `CHECK(!chaos_reverse && !chaos_fast && chaos_countdown == 5'd1, "level up mid-wait: same event time")
    second_tick;
    `CHECK(chaos_remaining == 3'd7, "level up mid-wait: the event uses level 10")
    for (i = 0; i < 7; i = i + 1) second_tick;
    `CHECK(chaos_countdown == 5'd20, "level up mid-wait: then a 20 s wait")
    // A level up during an event sets the wait that follows it.
    start_at(4'd1);
    for (i = 0; i < 30; i = i + 1) second_tick;
    `CHECK(chaos_remaining == 3'd5, "level 1 event before the level up")
    level = 4'd5;
    for (i = 0; i < 5; i = i + 1) second_tick;
    `CHECK(chaos_remaining == 3'd0 && chaos_countdown == 5'd25, "level up during the event: 25 s wait after it")
    // The game reset clears the level one clock after the reset: use that level, not the old one.
    level = 4'd10;
    @(negedge clk) rst = 1;
    @(negedge clk) begin rst = 0; level = 4'd1; end
    @(posedge clk); #1;
    `CHECK(chaos_countdown == 5'd30, "reset: wait comes from the new game's level")

    `TB_FINISH("tb_chaos_controller")
  end
endmodule
