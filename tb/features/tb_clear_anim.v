// tb_clear_anim.v — self-checking testbench for clear_anim
// Contract: print exactly one `TB_PASS tb_clear_anim` at the end, or `TB_FAIL tb_clear_anim: <reason>`.
`timescale 1ns/1ps
`include "tetris_defs.vh"
`include "tb_utils.vh"

module tb_clear_anim;
  localparam STEP = 4;                     // clocks per animation step (8 steps)
  reg          clk = 0;
  reg          rst = 1;
  reg          start_in = 0;
  reg          paused = 0;
  reg  [599:0] board = 600'd0;
  wire         start_out;
  wire [19:0]  anim_rows;
  wire [2:0]   anim_step;
  integer      errors = 0;
  integer      n_out = 0;
  integer      t_out = 0;
  integer      now = 0;
  integer      i;
  reg  [7:0]   steps_seen;

  clear_anim #(.STEP_CLKS(STEP)) dut (
    .clk(clk), .rst(rst), .start_in(start_in), .board(board), .paused(paused),
    .start_out(start_out), .anim_rows(anim_rows), .anim_step(anim_step)
  );

  // Burst mode (HOLD_EN = 0, #60 round 2): the clear starts at once and the effect plays on
  // while the game goes on.
  reg          start_in2 = 0;
  reg          paused2 = 0;
  wire         start_out2;
  wire [19:0]  anim_rows2;
  wire [2:0]   anim_step2;
  integer      n_out2 = 0;
  integer      t_out2 = 0;
  integer      t2;
  clear_anim #(.STEP_CLKS(STEP), .HOLD_EN(0)) dut2 (
    .clk(clk), .rst(rst), .start_in(start_in2), .board(board), .paused(paused2),
    .start_out(start_out2), .anim_rows(anim_rows2), .anim_step(anim_step2)
  );
  task kick2; begin @(negedge clk); start_in2 = 1; t2 = now; @(negedge clk); start_in2 = 0; end endtask

  always #5 clk = ~clk;
  always @(posedge clk) begin
    if (start_out2) begin n_out2 <= n_out2 + 1; t_out2 <= now; end
    now <= now + 1;
    if (start_out) begin n_out <= n_out + 1; t_out <= now; end
    if (anim_rows != 20'd0) steps_seen[anim_step] <= 1'b1;
  end

  task fill_row(input integer y); integer x; begin
    for (x = 0; x < 10; x = x + 1) board[(y*10+x)*3 +: 3] = 3'd2;
  end endtask
  task kick; begin @(negedge clk); start_in = 1; @(negedge clk); start_in = 0; end endtask

  integer t0;
  initial begin
    repeat (3) @(negedge clk);
    rst = 0;
    `CHECK(anim_rows == 20'd0 && !start_out, "idle after reset")

    // No full row: start passes straight through (next clock), no animation.
    board[(19*10+0)*3 +: 3] = 3'd1;        // one cell, row 19 not full
    @(negedge clk); start_in = 1; t0 = now;
    @(negedge clk); start_in = 0;
    @(negedge clk);
    `CHECK(n_out == 1 && t_out == t0 + 1, "no full row: start_out the clock after start_in")
    `CHECK(anim_rows == 20'd0, "no full row: no animation")

    // One full row (19): animation of 8 steps, then start_out.
    fill_row(19);
    steps_seen = 8'd0;
    @(negedge clk); start_in = 1; t0 = now;
    @(negedge clk); start_in = 0;
    `CHECK(anim_rows == 20'h80000, "row 19 animates")
    `CHECK(anim_step == 3'd0, "starts at step 0")
    `CHECK(n_out == 1, "no start_out during the animation")
    // A second start while busy is ignored.
    kick;
    repeat (8*STEP - 4) @(negedge clk);
    `CHECK(n_out == 1, "still animating near the end")
    repeat (4) @(negedge clk);
    `CHECK(n_out == 2, "start_out once after 8 steps")
    `CHECK(t_out - t0 == 8*STEP + 1, "delay = 8 * STEP_CLKS (+1 clock, as with no full row)")
    `CHECK(steps_seen == 8'hff, "all 8 steps shown")
    `CHECK(anim_rows == 20'd0, "mask cleared after the animation")
    repeat (3) @(negedge clk);
    `CHECK(n_out == 2, "the ignored start did not queue a second start_out")

    // Four rows, not next to each other: 2, 7, 12, 19.
    board = 600'd0;
    fill_row(2); fill_row(7); fill_row(12); fill_row(19);
    kick;
    `CHECK(anim_rows == ((20'd1 << 2) | (20'd1 << 7) | (20'd1 << 12) | (20'd1 << 19)), "mask of rows 2 7 12 19")

    // Pause freezes the animation.
    repeat (STEP) @(negedge clk);
    paused = 1;
    repeat (20*STEP) @(negedge clk);
    `CHECK(n_out == 2 && anim_rows != 20'd0, "paused: animation holds")
    paused = 0;
    repeat (8*STEP) @(negedge clk);
    `CHECK(n_out == 3 && anim_rows == 20'd0, "resumes and finishes after the pause")

    // Reset in the middle of an animation: back to idle, no start_out.
    kick;
    repeat (2*STEP) @(negedge clk);
    rst = 1; @(negedge clk); rst = 0;
    `CHECK(anim_rows == 20'd0, "reset clears the animation")
    repeat (10*STEP) @(negedge clk);
    `CHECK(n_out == 3, "no start_out after a reset")

    // ---- burst mode (dut2) ----
    board = 600'd0;
    kick2;
    @(negedge clk);
    `CHECK(n_out2 == 1 && t_out2 == t2 + 1, "burst: no full row, start_out the clock after start_in")
    `CHECK(anim_rows2 == 20'd0, "burst: no full row, no effect")
    fill_row(19); fill_row(17);
    kick2;
    @(negedge clk);
    `CHECK(n_out2 == 2 && t_out2 == t2 + 1, "burst: full rows still start the clear the next clock")
    `CHECK(anim_rows2 == ((20'd1 << 19) | (20'd1 << 17)) && anim_step2 == 3'd0,
           "burst: the effect starts on the full rows at step 0")
    board = 600'd0;                               // line_clear removes the rows meanwhile
    repeat (3*STEP) @(negedge clk);
    `CHECK(anim_rows2 == ((20'd1 << 19) | (20'd1 << 17)) && anim_step2 == 3'd3,
           "burst: the rows are kept after the board changes; steps advance")
    paused2 = 1;
    repeat (10*STEP) @(negedge clk);
    `CHECK(anim_step2 == 3'd3 && anim_rows2 != 20'd0, "burst: pause holds the effect")
    paused2 = 0;
    repeat (5*STEP + 2) @(negedge clk);
    `CHECK(anim_rows2 == 20'd0, "burst: the effect ends after 8 steps")
    `CHECK(n_out2 == 2, "burst: no extra start_out at the end of the effect")
    // A new clear during an effect restarts it with the new rows.
    fill_row(19);
    kick2;
    board = 600'd0; fill_row(5);
    repeat (2*STEP) @(negedge clk);
    kick2;
    @(negedge clk);
    `CHECK(n_out2 == 4 && anim_rows2 == (20'd1 << 5) && anim_step2 == 3'd0,
           "burst: a new clear restarts the effect on its own rows")
    rst = 1; @(negedge clk); rst = 0;
    `CHECK(anim_rows2 == 20'd0, "burst: reset clears the effect")

    `TB_FINISH("tb_clear_anim")
  end
endmodule
