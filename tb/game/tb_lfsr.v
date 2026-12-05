// tb_lfsr.v — self-checking testbench for lfsr
// Contract: print exactly one `TB_PASS tb_lfsr` at the end, or `TB_FAIL tb_lfsr: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"

module tb_lfsr;
  reg           clk = 0;
  reg           rst = 0;
  reg           seed_load = 0;
  reg  [15:0]   seed = 0;
  reg           step = 0;
  wire [2:0]    piece_type;
  wire [1:0]    rand_bits;
  integer errors = 0;
  integer i;
  integer sequence_differs;
  reg [7:1] seen_pieces;
  reg [2:0] reference_sequence [0:23];
  reg [1:0] first_rand_bits;

  lfsr dut (
    .clk(clk),
    .rst(rst),
    .seed_load(seed_load),
    .seed(seed),
    .step(step),
    .piece_type(piece_type),
    .rand_bits(rand_bits)
  );

  always #5 clk = ~clk;  // 100 MHz
  initial begin rst = 1; repeat (4) @(posedge clk); rst = 0; end

  task load_seed;
    input [15:0] seed_value;
    begin
      @(negedge clk);
      seed = seed_value;
      seed_load = 1;
      @(posedge clk);
      #1;
      seed_load = 0;
    end
  endtask

  task sample_next_piece;
    begin
      @(negedge clk);
      step = 1;
      @(posedge clk);
      #1;
      step = 0;
    end
  endtask

  initial begin
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_lfsr.vcd"); $dumpvars(0, tb_lfsr); end
    wait (rst == 0);
    @(negedge clk);

    `CHECK(piece_type >= 3'd1 && piece_type <= 3'd7, "reset piece type is legal")

    // Zero is an invalid LFSR seed and must be replaced with a nonzero state.
    load_seed(16'd0);
    `CHECK(piece_type >= 3'd1 && piece_type <= 3'd7, "zero seed produces legal piece type")

    // The state free-runs without step, and its upper bits feed chaos_controller.
    load_seed(16'hf3a5);
    first_rand_bits = rand_bits;
    repeat (32) @(posedge clk);
    #1;
    `CHECK(rand_bits != first_rand_bits, "rand_bits changes while step is low")

    // A long sample sequence must produce all seven pieces and never zero.
    load_seed(16'h1ace);
    seen_pieces = 7'b0;
    for (i = 0; i < 512; i = i + 1) begin
      sample_next_piece;
      `CHECK(piece_type >= 3'd1 && piece_type <= 3'd7, "piece type remains in range 1 through 7")
      if (piece_type >= 3'd1 && piece_type <= 3'd7)
        seen_pieces[piece_type] = 1'b1;
    end
    `CHECK(seen_pieces == 7'b1111111, "sequence contains all seven piece types")

    // Different seeds should lead to different sampled piece sequences.
    load_seed(16'h1234);
    for (i = 0; i < 24; i = i + 1) begin
      sample_next_piece;
      reference_sequence[i] = piece_type;
    end
    load_seed(16'habcd);
    sequence_differs = 0;
    for (i = 0; i < 24; i = i + 1) begin
      sample_next_piece;
      if (piece_type != reference_sequence[i])
        sequence_differs = 1;
    end
    `CHECK(sequence_differs == 1, "different seeds produce different piece sequences")

    `TB_FINISH("tb_lfsr")
  end
endmodule
