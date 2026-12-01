// tb_vga_sync.v — self-checking testbench for vga_sync
// Contract: print exactly one `TB_PASS tb_vga_sync` at the end, or `TB_FAIL tb_vga_sync: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"

module tb_vga_sync;
  reg           clk = 0;
  reg           rst = 0;
  reg           tick_pixel = 0;
  wire          hsync;
  wire          vsync;
  wire          video_on;
  wire [9:0]    pixel_x;
  wire [9:0]    pixel_y;
  integer errors = 0;

  vga_sync dut (
    .clk(clk), .rst(rst), .tick_pixel(tick_pixel),
    .hsync(hsync), .vsync(vsync), .video_on(video_on),
    .pixel_x(pixel_x), .pixel_y(pixel_y)
  );

  always #5 clk = ~clk;  // 100 MHz

  // watchdog: 2 frames @ 1 tick/clk ~ 840k clk = 8.4 ms; give margin
  initial begin
    #50_000_000;
    $display("TB_FAIL tb_vga_sync: timeout");
    $finish;
  end

  // ---- reference model (independent literals, not shared with DUT) ----
  integer eh, ev;
  integer hs_low_cnt, vs_low_ticks;
  reg exp_hs, exp_vs, exp_on;
  reg [9:0] eh_r, ev_r;

  task check_outputs;
    begin
      eh_r = eh;
      ev_r = ev;
      exp_hs = ~(eh >= 656 && eh <= 751);
      exp_vs = ~(ev >= 490 && ev <= 491);
      exp_on = (eh <= 639) && (ev <= 479);
      `CHECK(pixel_x == eh_r, "pixel_x mismatch vs model")
      `CHECK(pixel_y == ev_r, "pixel_y mismatch vs model")
      `CHECK(hsync == exp_hs,    "hsync mismatch vs model (active-low 656..751)")
      `CHECK(vsync == exp_vs,    "vsync mismatch vs model (active-low lines 490..491)")
      `CHECK(video_on == exp_on, "video_on mismatch vs model")
      `CHECK(pixel_x <= 10'd799, "pixel_x out of range")
      `CHECK(pixel_y <= 10'd524, "pixel_y out of range")
    end
  endtask

  // one pixel tick (aligned at negedge), then `idle` clocks with tick low
  task step(input integer idle);
    integer i;
    begin
      tick_pixel = 1'b1;
      @(posedge clk); #1;
      if (eh == 799) begin
        eh = 0;
        ev = (ev == 524) ? 0 : ev + 1;
      end else begin
        eh = eh + 1;
      end
      check_outputs;
      if (!hsync) hs_low_cnt = hs_low_cnt + 1;
      if (!vsync) vs_low_ticks = vs_low_ticks + 1;
      @(negedge clk);
      tick_pixel = 1'b0;
      for (i = 0; i < idle; i = i + 1) begin
        @(posedge clk); #1;
        check_outputs;
        @(negedge clk);
      end
    end
  endtask

  integer n;

  initial begin
    if ($test$plusargs("dump")) begin
      $dumpfile("build/sim/tb_vga_sync.vcd");
      $dumpvars(0, tb_vga_sync);
    end

    eh = 0; ev = 0; hs_low_cnt = 0; vs_low_ticks = 0;

    // Test 1: synchronous reset
    rst = 1'b1;
    tick_pixel = 1'b0;
    @(posedge clk); #1;
    check_outputs;
    @(negedge clk);
    rst = 1'b0;

    // Test 2: hold without tick
    repeat (4) begin @(posedge clk); #1; check_outputs; end
    @(negedge clk);

    // Test 3: single tick -> x = 1
    step(0);
    `CHECK(pixel_x == 10'd1, "pixel_x should increment by 1")
    `CHECK(pixel_y == 10'd0, "pixel_y should remain 0")

    // Test 4: ticks separated by idle gaps (25 MHz enable from 100 MHz)
    for (n = 0; n < 40 && errors == 0; n = n + 1) step(3);

    // Test 5: full frame, back-to-back ticks (h wrap, v wrap, pulses, video_on)
    @(negedge clk); rst = 1'b1; @(negedge clk); rst = 1'b0;
    eh = 0; ev = 0; hs_low_cnt = 0; vs_low_ticks = 0;
    for (n = 0; n < 800*525 && errors == 0; n = n + 1) step(0);

    `CHECK(pixel_x == 10'd0 && pixel_y == 10'd0, "counters must wrap to (0,0) after 800*525 ticks")
    `CHECK(hs_low_cnt   == 96*525,  "hsync low width must be 96 ticks per line")
    `CHECK(vs_low_ticks == 2*800,   "vsync low must last exactly 2 lines (1600 ticks)")

    // Test 6: video_on boundary at x = 639 / 640
    for (n = 0; n < 639 && errors == 0; n = n + 1) step(0);
    `CHECK(pixel_x == 10'd639 && video_on, "video_on must be 1 at x=639")
    step(0);
    `CHECK(pixel_x == 10'd640 && !video_on, "video_on must be 0 at x=640")

    // Test 7: reset has priority over tick_pixel
    @(negedge clk);
    rst = 1'b1; tick_pixel = 1'b1;
    @(posedge clk); #1;
    `CHECK(pixel_x == 10'd0 && pixel_y == 10'd0, "rst must win over tick_pixel")
    @(negedge clk);
    rst = 1'b0; tick_pixel = 1'b0;

    `TB_FINISH("tb_vga_sync")
  end
endmodule