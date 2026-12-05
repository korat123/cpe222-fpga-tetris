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
    .FALL_BASE_CLKS(64)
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

    reset_timers;
    level = 4'd1;
    fall_pulses = 0;
    for (i = 1; i <= 64; i = i + 1) begin
      cycle;
      if (tick_fall) begin
        fall_pulses = fall_pulses + 1;
        `CHECK(i == 64, "level-one fall period is the base interval")
      end
    end
    `CHECK(fall_pulses == 1, "base gravity tick occurs once in 64 clocks")

    // Level 2 adds three rate units; soft drop adds six more.
    level = 4'd2;
    fall_pulses = 0;
    for (i = 1; i <= 16; i = i + 1) begin
      cycle;
      if (tick_fall) begin
        fall_pulses = fall_pulses + 1;
        `CHECK(i == 16, "level increase shortens the fall interval")
      end
    end
    `CHECK(fall_pulses == 1, "level two falls at its configured rate")

    level = 4'd1;
    soft_drop = 1;
    fall_pulses = 0;
    for (i = 1; i <= 9; i = i + 1) begin
      cycle;
      if (tick_fall) begin
        fall_pulses = fall_pulses + 1;
        `CHECK(i == 9, "soft drop adds six fall-rate units")
      end
    end
    `CHECK(fall_pulses == 1, "soft-drop interval is faster than base gravity")

    chaos_fast = 1;
    fall_pulses = 0;
    for (i = 1; i <= 4; i = i + 1) begin
      cycle;
      if (tick_fall) begin
        fall_pulses = fall_pulses + 1;
        `CHECK(i == 4, "chaos halves the current fall interval")
      end
    end
    `CHECK(fall_pulses == 1, "chaos fast doubles fall frequency")

    freeze_active = 1;
    repeat (10) begin
      cycle;
      `CHECK(!tick_fall, "freeze gates gravity ticks")
    end
    freeze_active = 0;
    for (i = 1; i <= 4; i = i + 1) begin
      cycle;
      if (i < 4) `CHECK(!tick_fall, "freeze resumes the held fall counter")
    end
    `CHECK(tick_fall, "fall resumes after freeze is removed")

    pause = 1;
    repeat (8) begin
      cycle;
      `CHECK(!tick_fall, "pause gates gravity ticks")
    end
    pause = 0;
    for (i = 1; i <= 4; i = i + 1) begin
      cycle;
      if (i < 4) `CHECK(!tick_fall, "pause resumes the held fall counter")
    end
    `CHECK(tick_fall, "fall resumes after pause is removed")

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
