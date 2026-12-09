// tb_piece_bag.v — self-checking testbench for piece_bag (7-bag randomizer, #111)
// Contract: print exactly one `TB_PASS tb_piece_bag` at the end, or `TB_FAIL tb_piece_bag: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"

module tb_piece_bag;
  reg        clk = 0;
  reg        rst = 1;
  reg        reroll = 0;
  reg        step = 0;
  wire [2:0] piece_type;
  integer errors = 0;
  integer i, g, b, k, gap;
  reg [7:1] seen;
  reg [2:0] seq [0:69];
  reg [7:1] first_seen;
  integer orders_differ;

  piece_bag dut (.clk(clk), .rst(rst), .reroll(reroll), .step(step), .piece_type(piece_type));

  always #5 clk = ~clk;

  // A spawn: one step pulse after a gap of `gap_clks` clocks.
  task do_step;
    input integer gap_clks;
    begin
      repeat (gap_clks) @(posedge clk);
      @(negedge clk) step = 1;
      @(negedge clk) step = 0;
    end
  endtask

  initial begin
    repeat (3) @(posedge clk);
    @(negedge clk) rst = 0;

    // While the menu waits (reroll held), the first piece keeps changing and is legal.
    seen = 0;
    reroll = 1;
    for (i = 0; i < 40; i = i + 1) begin
      @(negedge clk);
      `CHECK(piece_type >= 3'd1 && piece_type <= 3'd7, "reroll: piece type is 1-7")
      seen[piece_type] = 1'b1;
    end
    `CHECK(seen != 7'b0000001 && seen != 7'b0, "reroll: the first piece changes while waiting")

    // Ten bags: every group of 7 dealt pieces (from the first one) holds all 7 types.
    for (g = 0; g < 3; g = g + 1) begin
      @(negedge clk) rst = 1;
      @(negedge clk) rst = 0;
      reroll = 1;
      repeat (5 + 13*g) @(negedge clk);
      reroll = 0;
      first_seen[piece_type] = 1'b1;
      for (i = 0; i < 70; i = i + 1) begin
        seq[i] = piece_type;
        `CHECK(piece_type >= 3'd1 && piece_type <= 3'd7, "dealt piece type is 1-7")
        gap = 3 + ((i * 37 + g * 11) % 23);       // uneven gaps, like real spawns
        do_step(gap);
      end
      for (b = 0; b < 10; b = b + 1) begin
        seen = 0;
        for (k = 0; k < 7; k = k + 1) seen[seq[b*7 + k]] = 1'b1;
        `CHECK(seen == 7'b1111111, "every bag of 7 holds all seven pieces")
      end
      orders_differ = 0;
      for (b = 1; b < 10; b = b + 1)
        for (k = 0; k < 7; k = k + 1)
          if (seq[b*7 + k] != seq[k]) orders_differ = 1;
      `CHECK(orders_differ == 1, "bags are not all in the same order")
    end
    `CHECK(first_seen != 7'b0000001 && first_seen != 7'b0000010 && first_seen != 7'b0000100,
           "different start times give different first pieces")

    // Reset starts a new bag: the 7 pieces after a reset are a full set again,
    // even when the previous game stopped in the middle of a bag.
    do_step(4); do_step(4); do_step(4);
    @(negedge clk) rst = 1;
    @(negedge clk) rst = 0;
    reroll = 1; repeat (9) @(negedge clk); reroll = 0;
    seen = 0;
    for (i = 0; i < 7; i = i + 1) begin
      seen[piece_type] = 1'b1;
      do_step(5 + i);
    end
    `CHECK(seen == 7'b1111111, "a reset starts a fresh bag")

    // step is ignored while reroll is high (the menu holds the game's step high).
    reroll = 1;
    @(negedge clk) step = 1;
    repeat (20) @(negedge clk);
    step = 0; reroll = 0;
    seen = 0;
    for (i = 0; i < 7; i = i + 1) begin
      seen[piece_type] = 1'b1;
      do_step(6);
    end
    `CHECK(seen == 7'b1111111, "reroll restarts the bag; the first 7 dealt are a full set")

    `TB_FINISH("tb_piece_bag")
  end
endmodule
