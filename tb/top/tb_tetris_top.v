// tb_tetris_top.v — self-checking testbench for tetris_top
// Contract: print exactly one `TB_PASS tb_tetris_top` at the end, or `TB_FAIL tb_tetris_top: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"

module tb_tetris_top;
  reg           CLK100MHZ = 0;
  reg           CPU_RESETN = 1;
  reg           BTNC = 0;
  reg           BTNU = 0;
  reg           BTNL = 0;
  reg           BTNR = 0;
  reg           BTND = 0;
  reg  [15:0]   SW = 0;
  reg           UART_TXD_IN = 1;  // UART idle
  wire [15:0]   LED;
  wire          CA;
  wire          CB;
  wire          CC;
  wire          CD;
  wire          CE;
  wire          CF;
  wire          CG;
  wire          DP;
  wire [7:0]    AN;
  wire [3:0]    VGA_R;
  wire [3:0]    VGA_G;
  wire [3:0]    VGA_B;
  wire          VGA_HS;
  wire          VGA_VS;
  integer errors = 0;

  task cycle;
    begin
      @(posedge CLK100MHZ);
      #1;
    end
  endtask

  tetris_top dut (
    .CLK100MHZ(CLK100MHZ),
    .CPU_RESETN(CPU_RESETN),
    .BTNC(BTNC),
    .BTNU(BTNU),
    .BTNL(BTNL),
    .BTNR(BTNR),
    .BTND(BTND),
    .SW(SW),
    .UART_TXD_IN(UART_TXD_IN),
    .LED(LED),
    .CA(CA),
    .CB(CB),
    .CC(CC),
    .CD(CD),
    .CE(CE),
    .CF(CF),
    .CG(CG),
    .DP(DP),
    .AN(AN),
    .VGA_R(VGA_R),
    .VGA_G(VGA_G),
    .VGA_B(VGA_B),
    .VGA_HS(VGA_HS),
    .VGA_VS(VGA_VS)
  );

  always #5 CLK100MHZ = ~CLK100MHZ;  // 100 MHz

  initial begin
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_tetris_top.vcd"); $dumpvars(0, tb_tetris_top); end
    CPU_RESETN = 0;
    repeat (3) cycle;
    CPU_RESETN = 1;
    cycle;
    `CHECK(dut.game_state == 3'd7, "reset leaves game in start menu")

    force dut.link_ok = 1'b1;
    force dut.charges = 4'd5;
    force dut.freeze_active = 1'b1;
    force dut.chaos_active = 1'b1;
    #1;
    `CHECK(LED == 16'h8035, "LED map reports link, charges, freeze and chaos in assigned bits")
    release dut.link_ok;
    release dut.charges;
    release dut.freeze_active;
    release dut.chaos_active;
    #1;
    `CHECK(LED[14:6] == 9'd0, "reserved LED bits remain off")

    // Drive the conditioned action at the top boundary, then exercise the real FSM path.
    force dut.rotate = 1'b1;
    cycle;
    release dut.rotate;
    repeat (3) cycle;
    `CHECK(dut.game_state == 3'd2 && dut.piece_y == 0,
           "start action spawns a piece at the top in FALL")
    `CHECK(dut.piece_type >= 1 && dut.piece_type <= 7,
           "spawned piece type is a legal tetromino")

    // The production timer has a long board-scale period; force one pulse to
    // verify it reaches the integrated FSM, while tb_timers checks its period.
    force dut.tick_fall = 1'b1;
    cycle;
    release dut.tick_fall;
    `CHECK(dut.piece_y == 1, "tick_fall advances the active piece one row")
    repeat (2) cycle;
    `CHECK(dut.piece_y == 1, "piece holds position between fall ticks")

    // I rot1 is legal at x=7 (its cells use dx=2), but rotating to horizontal
    // would put cells beyond the right wall. Collision must inspect test_rot.
    dut.u_board_memory.board_q = 600'd0;
    dut.u_game_fsm.state_q = 3'd2;
    dut.u_game_fsm.piece_type_q = 3'd1;
    dut.u_game_fsm.piece_rot_q = 2'd1;
    dut.u_game_fsm.piece_x_q = 4'd7;
    dut.u_game_fsm.piece_y_q = 5'd4;
    force dut.rotate = 1'b1;
    #1;
    `CHECK(dut.collide, "candidate rotation beyond wall is detected")
    cycle;
    release dut.rotate;
    `CHECK(dut.piece_rot == 2'd1 && dut.piece_x == 4'd7,
           "wall collision cancels rotation without moving the piece")
    `TB_FINISH("tb_tetris_top")
  end
endmodule
