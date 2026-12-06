// tb_powerup_controller.v — self-checking testbench for powerup_controller
// Contract: print exactly one `TB_PASS tb_powerup_controller` at the end, or `TB_FAIL tb_powerup_controller: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"

module tb_powerup_controller;
  reg           clk = 0;
  reg           rst = 0;
  reg           tick_second = 0;
  reg           playing = 0;
  reg           pause = 0;
  reg           clear_done = 0;
  reg  [2:0]    lines_cleared = 0;
  reg           use_bomb = 0;
  reg           use_freeze = 0;
  reg           bomb_done = 0;
  wire [3:0]    charges;
  wire          bomb_req;
  wire          freeze_active;
  wire [2:0]    freeze_remaining;
  wire          no_charge;
  integer errors = 0;

  powerup_controller dut (
    .clk(clk),
    .rst(rst),
    .tick_second(tick_second),
    .playing(playing),
    .pause(pause),
    .clear_done(clear_done),
    .lines_cleared(lines_cleared),
    .use_bomb(use_bomb),
    .use_freeze(use_freeze),
    .bomb_done(bomb_done),
    .charges(charges),
    .bomb_req(bomb_req),
    .freeze_active(freeze_active),
    .freeze_remaining(freeze_remaining),
    .no_charge(no_charge)
  );

  always #5 clk = ~clk;  // 100 MHz
  task step;
    begin @(posedge clk); #1; end
  endtask

  task clear_lines;
    input [2:0] count;
    begin
      @(negedge clk); clear_done = 1; lines_cleared = count;
      step;
      @(negedge clk); clear_done = 0; lines_cleared = 0;
      step;
    end
  endtask

  task second_tick;
    begin
      @(negedge clk); tick_second = 1;
      step;
      @(negedge clk); tick_second = 0;
      step;
    end
  endtask

  integer i;

  initial begin
    #100000;
    `CHECK(1'b0, "watchdog timeout")
    `TB_FINISH("tb_powerup_controller")
  end

  initial begin
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_powerup_controller.vcd"); $dumpvars(0, tb_powerup_controller); end
    rst = 1; step;
    `CHECK(charges === 0 && bomb_req === 0 && freeze_remaining === 0 &&
           freeze_active === 0 && no_charge === 0, "reset outputs")
    @(negedge clk); rst = 0;
    use_bomb = 1; use_freeze = 1;
    step;
    `CHECK(!bomb_req && !freeze_active && !no_charge, "ignore menu actions")
    @(negedge clk); use_bomb = 0; use_freeze = 0; playing = 1;
    clear_lines(4);
    `CHECK(charges == 0, "four lines do not earn a charge")
    clear_lines(4);
    `CHECK(charges == 1, "carry three lines across clears")
    clear_lines(2);
    `CHECK(charges == 2, "remainder earns next charge")
    clear_lines(0);
    `CHECK(charges == 2, "zero-line completion earns nothing")
    @(negedge clk); use_bomb = 1; use_freeze = 1;
    step;
    `CHECK(bomb_req && !freeze_active && charges == 1, "bomb wins simultaneous requests")
    @(negedge clk); use_freeze = 0;
    repeat (3) step;
    `CHECK(bomb_req && charges == 1, "pending bomb is held and cannot spend twice")
    @(negedge clk); use_bomb = 0; bomb_done = 1; pause = 1;
    step;
    `CHECK(!bomb_req, "acknowledge bomb even during pause")
    @(negedge clk); bomb_done = 0; use_freeze = 1;
    step;
    `CHECK(charges == 1 && !freeze_active, "paused request ignored")
    @(negedge clk); use_freeze = 0; pause = 0;
    step;
    `CHECK(!freeze_active, "paused request not queued")
    @(negedge clk); use_freeze = 1; tick_second = 1;
    step;
    `CHECK(charges == 0 && freeze_active && freeze_remaining == 5,
           "activation starts five ticks even on second boundary")
    @(negedge clk); use_freeze = 0; tick_second = 0;
    second_tick;
    `CHECK(freeze_remaining == 4, "first elapsed second")
    @(negedge clk); pause = 1; use_bomb = 1;
    second_tick;
    `CHECK(freeze_remaining == 4 && !no_charge, "pause holds timer and ignores requests")
    @(negedge clk); pause = 0; use_bomb = 0; use_freeze = 1;
    step;
    `CHECK(freeze_remaining == 4 && !no_charge, "repeat freeze ignored even at zero charges")
    @(negedge clk); use_freeze = 0;
    for (i = 3; i >= 0; i = i - 1) begin
      second_tick;
      `CHECK(freeze_remaining == i && freeze_active == (i != 0), "freeze expiry")
    end
    @(negedge clk); use_bomb = 1;
    step;
    `CHECK(no_charge && !bomb_req, "empty bomb rejected")
    @(negedge clk); use_bomb = 0;
    step;
    `CHECK(!no_charge, "no_charge is a pulse")
    @(negedge clk); use_freeze = 1;
    step;
    `CHECK(no_charge && !freeze_active, "empty freeze rejected")
    @(negedge clk); use_freeze = 0;
    // A clear may complete while paused; its award must not disappear.
    @(negedge clk); pause = 1;
    clear_lines(4);
    clear_lines(1);
    `CHECK(charges == 1, "credit completed clear during pause")
    @(negedge clk); pause = 0; use_bomb = 1;
    step;
    @(negedge clk); use_bomb = 0; bomb_done = 1;
    step;
    @(negedge clk); bomb_done = 0;
    // Credit is applied before spending on the same edge.
    clear_lines(4);
    @(negedge clk); clear_done = 1; lines_cleared = 1; use_bomb = 1;
    step;
    `CHECK(bomb_req && charges == 0 && !no_charge, "earn and spend on same edge")
    @(negedge clk); clear_done = 0; use_bomb = 0; bomb_done = 1;
    step;
    @(negedge clk); bomb_done = 0;
    repeat (10) clear_lines(4);
    `CHECK(charges == 5, "charges saturate at five")
    @(negedge clk); use_freeze = 1;
    step;
    `CHECK(charges == 4 && freeze_active, "spend at cap")
    @(negedge clk); use_freeze = 0;
    clear_lines(1);
    `CHECK(charges == 4, "overflow awards are not banked")
    @(negedge clk); use_freeze = 1;
    step;
    `CHECK(charges == 4, "active freeze does not spend another charge")
    @(negedge clk); use_freeze = 0; use_bomb = 1;
    step;
    `CHECK(charges == 3 && bomb_req && freeze_active, "bomb allowed during freeze")
    @(negedge clk); use_bomb = 0; playing = 0;
    step;
    `CHECK(charges == 0 && !bomb_req && !freeze_active, "game end clears session state")
    @(negedge clk); playing = 1;
    clear_lines(4);
    `CHECK(charges == 0, "new game has no carried remainder")
    clear_lines(1);
    @(negedge clk); use_freeze = 1;
    step;
    @(negedge clk); rst = 1; pause = 1;
    step;
    `CHECK(charges == 0 && !freeze_active && !bomb_req && !no_charge, "reset wins during effect and pause")
    @(negedge clk); rst = 0; pause = 0; use_freeze = 0;
    clear_lines(4);
    clear_lines(4);
    clear_lines(2);
    @(negedge clk); use_bomb = 1;
    step;
    @(negedge clk); bomb_done = 1;
    step;
    `CHECK(!bomb_req && charges == 1, "acknowledgement does not reissue pending bomb")
    @(negedge clk); bomb_done = 0; use_bomb = 0; use_freeze = 1;
    step;
    @(negedge clk); use_freeze = 0;
    repeat (8) step;
    `CHECK(freeze_remaining == 5, "no ticks means no elapsed game seconds")
    repeat (4) second_tick;
    @(negedge clk); tick_second = 1; use_freeze = 1;
    step;
    `CHECK(!freeze_active && !no_charge, "repeat freeze on expiry edge is ignored")
    @(negedge clk); tick_second = 0; use_freeze = 0;
    clear_lines(4);
    clear_lines(1);
    @(negedge clk); use_bomb = 1;
    step;
    @(negedge clk); use_bomb = 0; rst = 1;
    step;
    `CHECK(!bomb_req && charges == 0, "reset cancels pending bomb")
    `TB_FINISH("tb_powerup_controller")
  end
endmodule
