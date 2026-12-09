// tb_timers.v — self-checking testbench for timers
// Contract: print exactly one `TB_PASS tb_timers` at the end, or `TB_FAIL tb_timers: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"

module tb_timers;
  reg           clk = 0;
  reg           rst = 0;
  reg  [3:0]    level = 0;
  reg           soft_drop = 0;
  reg           freeze_active = 0;
  reg           chaos_fast = 0;
  reg           pause = 0;
  reg           demo_mode = 0;
  wire          tick_pixel;
  wire          tick_fall;
  wire          tick_second;
  integer errors = 0;
  integer i;
  integer fall_pulses;
  integer second_pulses;
  integer pixel_pulses;

  timers #(
    .PIXEL_PERIOD_CLKS(4),
    .SECOND_PERIOD_CLKS(20),
    .DEMO_PERIOD_CLKS(5),
    .FALL_BASE_CLKS(1000)
  ) dut (
    .clk(clk),
    .rst(rst),
    .level(level),
    .soft_drop(soft_drop),
    .freeze_active(freeze_active),
    .chaos_fast(chaos_fast),
    .pause(pause),
    .demo_mode(demo_mode),
    .tick_pixel(tick_pixel),
    .tick_fall(tick_fall),
    .tick_second(tick_second)
  );

  always #5 clk = ~clk;

  task cycle;
    begin
      @(posedge clk);
      #1;
    end
  endtask

  task reset_timers;
    begin
      @(negedge clk);
      rst = 1;
      cycle;
      cycle;
      @(negedge clk);
      rst = 0;
    end
  endtask

  task check_period;
    input [3:0] lv;
    input sd;
    input cf;
    input integer expect_clks;
    input [8*48-1:0] what;
    integer n, first;
    begin
      level = lv; soft_drop = sd; chaos_fast = cf;
      reset_timers;
      first = 0;
      for (n = 1; n <= 1100 && first == 0; n = n + 1) begin
        cycle;
        if (tick_fall) first = n;
      end
      `CHECK(first == expect_clks, what)
      if (first != expect_clks) $display("  %0s: got %0d clocks, expected %0d", what, first, expect_clks);
    end
  endtask

  initial begin
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_timers.vcd"); $dumpvars(0, tb_timers); end
    reset_timers;

    // Pixel enable is exact and remains independent of pause/freeze.
    pixel_pulses = 0;
    for (i = 1; i <= 12; i = i + 1) begin
      cycle;
      if (tick_pixel) begin
        pixel_pulses = pixel_pulses + 1;
        `CHECK((i % 4) == 0, "tick_pixel period is exactly four clocks")
      end
    end
    `CHECK(pixel_pulses == 3, "three pixel ticks occur in twelve clocks")

    // Fall period per level follows the guideline curve (#34 board test
    // 2026-12-09: level 2 was 4x faster than level 1). FALL_BASE_CLKS = 1000
    // here, so the expected period in clocks equals the per-mille table:
    // (0.8 - (L-1)*0.007)^(L-1) s -> 1000 793 618 ... 7.
    check_period(4'd1,  1'b0, 1'b0, 1000, "level 1 period = base (1 s)");
    check_period(4'd2,  1'b0, 1'b0,  793, "level 2 period = 0.793 base");
    check_period(4'd3,  1'b0, 1'b0,  618, "level 3 period = 0.618 base");
    check_period(4'd9,  1'b0, 1'b0,   94, "level 9 period = 0.094 base");
    check_period(4'd15, 1'b0, 1'b0,    7, "level 15 period = 0.007 base");
    check_period(4'd0,  1'b0, 1'b0, 1000, "level 0 is treated as level 1");
    // Soft drop: 50 ms (base / 20), or the level period if that is faster.
    check_period(4'd1,  1'b1, 1'b0,   50, "soft drop at level 1 = base / 20");
    check_period(4'd15, 1'b1, 1'b0,    7, "soft drop never slower than the level");
    // CHAOS fast halves the period, but never below the soft drop rate (base / 20), and never
    // slows a level that is already faster than that (high levels would fall at once).
    check_period(4'd2,  1'b0, 1'b1,  396, "chaos fast halves level 2");
    check_period(4'd8,  1'b0, 1'b1,   67, "chaos fast halves level 8 (135 -> 67)");
    check_period(4'd9,  1'b0, 1'b1,   50, "chaos fast at level 9 stops at the soft drop rate");
    check_period(4'd12, 1'b0, 1'b1,   28, "chaos fast keeps level 12 as it is");
    check_period(4'd15, 1'b0, 1'b1,    7, "chaos fast keeps level 15 as it is");
    check_period(4'd1,  1'b1, 1'b1,   50, "chaos fast + soft drop = soft drop rate");

    // Freeze and pause hold the fall counter (period 50: soft drop).
    level = 4'd1; soft_drop = 1; chaos_fast = 0;
    reset_timers;
    for (i = 1; i <= 50; i = i + 1) cycle;
    `CHECK(tick_fall, "fast period ticks before freeze test")
    freeze_active = 1;
    repeat (40) begin
      cycle;
      `CHECK(!tick_fall, "freeze gates gravity ticks")
    end
    freeze_active = 0;
    for (i = 1; i <= 50; i = i + 1) begin
      cycle;
      if (i < 50) `CHECK(!tick_fall, "freeze resumes the held fall counter")
    end
    `CHECK(tick_fall, "fall resumes after freeze is removed")

    pause = 1;
    repeat (40) begin
      cycle;
      `CHECK(!tick_fall, "pause gates gravity ticks")
    end
    pause = 0;
    for (i = 1; i <= 50; i = i + 1) begin
      cycle;
      if (i < 50) `CHECK(!tick_fall, "pause resumes the held fall counter")
    end
    `CHECK(tick_fall, "fall resumes after pause is removed")
    soft_drop = 0; chaos_fast = 0;

    // Seconds run at normal/demo periods, pause holds elapsed time, pixel stays live.
    reset_timers;
    second_pulses = 0;
    for (i = 1; i <= 20; i = i + 1) begin
      cycle;
      if (tick_second) begin
        second_pulses = second_pulses + 1;
        `CHECK(i == 20, "normal game-second interval is exact")
      end
    end
    `CHECK(second_pulses == 1, "one normal second tick occurs in twenty clocks")

    demo_mode = 1;
    second_pulses = 0;
    for (i = 1; i <= 5; i = i + 1) begin
      cycle;
      if (tick_second) begin
        second_pulses = second_pulses + 1;
        `CHECK(i == 5, "demo timer uses the shorter interval")
      end
    end
    `CHECK(second_pulses == 1, "demo mode speeds up tick_second")

    repeat (2) cycle;
    pause = 1;
    pixel_pulses = 0;
    repeat (8) begin
      cycle;
      `CHECK(!tick_second, "pause gates second ticks")
      if (tick_pixel) pixel_pulses = pixel_pulses + 1;
    end
    `CHECK(pixel_pulses == 2, "pixel timing continues during pause")
    pause = 0;
    cycle;
    cycle;
    `CHECK(!tick_second, "paused second counter resumes from its held value")
    cycle;
    `CHECK(tick_second, "second tick resumes after pause")

    `TB_FINISH("tb_timers")
  end
endmodule
