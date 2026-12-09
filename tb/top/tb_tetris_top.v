// System checks use real pins, input conditioning, gameplay and board storage.
// Only the random piece source and board setup are test fixtures; no gameplay
// event, charge, score, collision result or timer output is forced.
`timescale 1ns/1ps
`include "tb_utils.vh"
`include "tetris_defs.vh"
module tb_tetris_top;
  // P5 features: FEAT=1 (default, as on the board) or FEAT=0 to show the game
  // is unchanged without them: iverilog -Ptb_tetris_top.FEAT=0 ...
  parameter FEAT = 1;
  localparam STEP = 50;              // clear animation: 8 x 50 clocks in simulation
  reg clk = 0;
  reg reset_n = 0;
  reg btn_l = 0, btn_r = 0, btn_u = 0, btn_d = 0, btn_c = 0;
  reg [15:0] sw = 0;
  reg uart = 1;
  wire [15:0] led;
  wire ca, cb, cc, cd, ce, cf, cg, dp, hs, vs;
  wire [7:0] an;
  wire [3:0] red, green, blue;
  integer errors = 0;
  integer no_charge_count = 0;
  integer bomb_count = 0;
  reg [4:0] ghost_at_use = 0;   // ghost_y when the bomb starts falling
  reg [4:0] blast_y = 0;        // piece_y on entering S_BOMB = blast centre row
  integer j, n, before_count;
  reg [4:0] saved_y;
  reg [4:0] saved_x;
  reg [1:0] saved_rot;
  reg [2:0] saved_seconds;
  reg [2:0] expected_next_type;
  reg [7:0] bag_seen;
  integer   bag_taken, bag_in_spawn;
  reg [599:0] fixture, expected;
  reg [7:0] first_types_seen;
  integer trial;
  integer before_lc, before_ex, before_lk, before_bs;

  tetris_top #(.GHOST_EN(FEAT), .CLEAR_ANIM_EN(FEAT), .JUICE_EN(FEAT), .MENU_BG_EN(FEAT), .CLEAR_STEP_CLKS(STEP),
               .NO_CHARGE_CLKS(500), .HARD_DROP_EN(FEAT)) dut (
    .CLK100MHZ(clk), .CPU_RESETN(reset_n), .BTNC(btn_c), .BTNU(btn_u),
    .BTNL(btn_l), .BTNR(btn_r), .BTND(btn_d), .SW(sw), .UART_TXD_IN(uart),
    .LED(led), .CA(ca), .CB(cb), .CC(cc), .CD(cd), .CE(ce), .CF(cf),
    .CG(cg), .DP(dp), .AN(an), .VGA_R(red), .VGA_G(green), .VGA_B(blue),
    .VGA_HS(hs), .VGA_VS(vs), .UART_RXD_OUT(uart_out)
  );
  // Status bytes to the laptop: decode them like bridge.py would.
  wire       uart_out;
  wire [7:0] mon_data;
  wire       mon_valid, mon_err;
  integer    lc_events = 0, ex_events = 0, lk_events = 0, bs_events = 0, pz_events = 0, rs_events = 0, mv_events = 0, sl_events = 0;
  reg  [7:0] last_flags = 8'h00;
  reg  [7:0] last_sound = 8'h00;   // #113 status byte 10 + {000, SOUND}
  reg  [2:0] last_clear_arg = 3'd0;
  uart_rx #(.CLKS_PER_BIT(8)) u_status_monitor (
    .clk(clk), .rst(!reset_n), .rx(uart_out), .rx_data(mon_data), .rx_valid(mon_valid), .rx_error(mon_err)
  );
  always @(posedge clk)
    if (mon_valid) begin
      // protocol v2 event byte: 00 kind[2:0] arg[2:0]
      if (mon_data[7:3] == 5'b00_000) lk_events = lk_events + 1;
      if (mon_data[7:3] == 5'b00_001) begin lc_events = lc_events + 1; last_clear_arg = mon_data[2:0]; end
      if (mon_data[7:3] == 5'b00_010) bs_events = bs_events + 1;
      if (mon_data[7:3] == 5'b00_011) ex_events = ex_events + 1;
      if (mon_data == 8'b00_111_000) pz_events = pz_events + 1;
      if (mon_data == 8'b00_111_001) rs_events = rs_events + 1;
      if (mon_data == 8'b00_111_010) mv_events = mv_events + 1;
      if (mon_data == 8'b00_111_011) sl_events = sl_events + 1;
      if (mon_data[7:6] == 2'b01) last_flags = mon_data;
      if (mon_data[7:6] == 2'b10) last_sound = mon_data;
    end
  defparam dut.u_uart_tx.CLKS_PER_BIT = 8;
  defparam dut.u_host_status.PERIOD_CLKS = 2000;
  // Accelerate existing child parameters; production pin/port contract is unchanged.
  defparam dut.u_button_control.DEBOUNCE_CLKS = 2;
  defparam dut.u_button_control.REPEAT_DELAY_CLKS = 10000;
  defparam dut.u_button_control.REPEAT_RATE_CLKS = 10000;
  defparam dut.u_button_control.HOLD_CLKS = 6;          // board_key(4) (12 clocks) = a BTNC hold = use
  defparam dut.u_uart_rx.CLKS_PER_BIT = 8;
  defparam dut.u_host_input.TIMEOUT_CLKS = 1000000;
  defparam dut.u_timers.FALL_BASE_CLKS = 1400;
  defparam dut.u_timers.SECOND_PERIOD_CLKS = 50000;
  defparam dut.u_timers.DEMO_PERIOD_CLKS = 12500;

  always #5 clk = ~clk;
  always @(posedge clk) begin
    if (!dut.rst) begin
      if (dut.no_charge) no_charge_count = no_charge_count + 1;
      if (dut.bomb_done) bomb_count = bomb_count + 1;
      if (dut.game_state == `S_BOMB) blast_y = dut.piece_y;
      if (dut.piece_locked) expected_next_type = dut.next_type;
      `CHECK(dut.u_seven_segment.score_bcd == dut.score_bcd,
             "seven-segment display receives live score")
      `CHECK(dut.u_vga_renderer.next_type == dut.next_type,
             "VGA preview receives queued piece")
      if (dut.board_we) begin
        `CHECK(dut.board_wx < 10 && dut.board_wy < 20, "all board writes in bounds")
        `CHECK(dut.game_state == `S_LOCK || dut.game_state == `S_BOMB,
               "only LOCK/BOMB write cells")
      end
    end
  end
  integer n_locks = 0;
  always @(posedge clk) if (dut.piece_locked) n_locks <= n_locks + 1;
  task cycle;
    begin @(posedge clk); #1; end
  endtask
  task cycles;
    input integer count;
    integer k;
    begin for (k=0; k<count; k=k+1) cycle; end
  endtask
  task board_key;
    input integer key;
    begin
      @(negedge clk);
      case (key)
        0: btn_l=1; 1: btn_r=1; 2: btn_u=1; 3: btn_d=1; 4: btn_c=1;
      endcase
      cycles(12);
      @(negedge clk); btn_l=0; btn_r=0; btn_u=0; btn_d=0; btn_c=0;
      cycles(12);
    end
  endtask
  task host_byte;
    input [7:0] value;
    integer bit_index;
    begin
      @(negedge clk); uart=0; cycles(8);
      for (bit_index=0; bit_index<8; bit_index=bit_index+1) begin
        @(negedge clk); uart=value[bit_index]; cycles(8);
      end
      @(negedge clk); uart=1; cycles(12);
    end
  endtask
  // #113: a short BTNC press (released before HOLD_CLKS) = confirm, the board's menu select.
  task board_tap;
    begin
      @(negedge clk); btn_c=1; cycles(5);
      @(negedge clk); btn_c=0; cycles(12);
    end
  endtask
  task host_key;
    input [5:0] keys;
    begin host_byte({2'b10,keys}); host_byte(8'h80); end
  endtask
  task reset_game;
    begin
      @(negedge clk); reset_n=0; sw=0;
      btn_l=0; btn_r=0; btn_u=0; btn_d=0; btn_c=0;
      cycles(4);
      @(negedge clk); reset_n=1;
      cycles(12);
      `CHECK(dut.board === 600'd0 && dut.score_bcd === 24'd0,
             "reset clears board and score")
      `CHECK(dut.game_state == `S_START_MENU, "reset enters menu")
      // Board test 2026-12-09 (#103): the menu shows no active or next piece.
      `CHECK(dut.piece_type == 3'd0 && dut.next_type == 3'd0,
             "start menu shows an empty board (no active or next piece)")
      host_key(6'b000100);                       // Enter / A: ROTATE without UP selects
      `CHECK(dut.game_state == `S_FALL && dut.playing, "host select starts game")
    end
  endtask
  reg saw_anim;
  integer anim_clks;               // clocks the full rows stayed on the board, animating
  task await_clear;
    integer timeout;
    begin
      timeout=0; saw_anim=0; anim_clks=0;
      while (!dut.clear_done && timeout<10000) begin
        if (dut.anim_rows != 20'd0) begin
          saw_anim=1;
          if (!dut.u_line_clear.busy) anim_clks=anim_clks+1;
        end
        cycle; timeout=timeout+1;
      end
      `CHECK(dut.clear_done, "bounded wait for real line-clear completion")
      @(negedge clk); btn_d=0;
      cycles(16);
      `CHECK(dut.game_state == `S_FALL, "next piece spawned after clear")
      `CHECK(dut.piece_type == expected_next_type, "lock spawns the queued next piece")
    end
  endtask
  task double_clear;
    integer x;
    begin
      fixture=0;
      for (x=0; x<10; x=x+1) begin
        if (x!=4 && x!=5) begin
          fixture[(18*10+x)*3 +: 3]=`P_J;
          fixture[(19*10+x)*3 +: 3]=`P_J;
        end
      end
      @(negedge clk); dut.u_board_memory.board_q=fixture; btn_d=1;
      await_clear;
      `CHECK(dut.board === 600'd0, "O completes two rows; final board empty")
    end
  endtask
  task earn_charge;
    begin
      double_clear; double_clear;
      `CHECK(dut.total_lines == 4 && dut.charges == 0, "four rows do not earn a charge")
      double_clear;
      `CHECK(dut.total_lines == 6 && dut.charges == 1, "six real cleared rows earn one charge")
      repeat (50) @(posedge clk); #1;   // score_bcd converts in ~21 clocks
      `CHECK(dut.combo == 3 && dut.score_bcd == 24'h001200,
             "consecutive clears retain lock classification and award combo")
    end
  endtask
  task clear_case;
    input integer row_count;
    input [23:0] expected_score;
    integer x, y;
    begin
      force dut.new_piece_type=`P_I;
      reset_game; board_key(2); // vertical I occupies column 5
      fixture=0; expected=0;
      for (y=20-row_count; y<20; y=y+1)
        for (x=0; x<10; x=x+1)
          if (x!=5) fixture[(y*10+x)*3 +: 3]=`P_J;
      fixture[(15*10)*3 +: 3]=`P_T;
      expected[((15+row_count)*10)*3 +: 3]=`P_T;
      for (y=16+row_count; y<20; y=y+1)
        expected[(y*10+5)*3 +: 3]=`P_I;
      @(negedge clk); dut.u_board_memory.board_q=fixture; btn_d=1;
      before_lc = lc_events;
      await_clear;
      `CHECK(saw_anim == (FEAT != 0), "full rows play the clear effect only when CLEAR_ANIM_EN")
      // #60 round 2 burst: line_clear starts at once; the effect goes on after the clear.
      if (FEAT != 0) `CHECK(anim_clks <= 2, "burst: line_clear does not wait for the effect")
      if (FEAT != 0) `CHECK(dut.anim_rows != 20'd0, "burst: the effect still plays after the clear")
      `CHECK(dut.board === expected, "one-to-four clears compact exact expected cells")
      cycles(400);
      `CHECK(lc_events == before_lc + 1, "line clear sends one sound event to the laptop")
      // #112: a 2-4 line clear shows the banner with its points (first clear: combo 1).
      `CHECK(dut.banner_on == (FEAT != 0 && row_count >= 2),
             "2-4 line clears show the banner, only when JUICE_EN")
      if (FEAT != 0 && row_count >= 2)
        `CHECK(dut.banner_big == row_count - 1 && dut.banner_pts == expected_score[15:0],
               "banner names the clear (DOUBLE/TRIPLE/TETRIS) and its points")
      `CHECK(last_clear_arg == 3'd1, "clear event carries the on-screen combo (1)")
      cycles(4000);
      `CHECK(last_flags == 8'b01_000001, "status byte reports playing")
      repeat (50) @(posedge clk); #1;   // score_bcd converts in ~21 clocks
      `CHECK(dut.total_lines == row_count[7:0] && dut.combo == 1 &&
             dut.score_bcd == expected_score, "one-to-four clear score and line count")
      force dut.new_piece_type=`P_O;
    end
  endtask
  task move_to;
    input integer target_x;
    input integer target_y;
    integer timeout;
    begin
      timeout=0;
      while (dut.piece_x != target_x[3:0] && timeout<12) begin
        if (dut.piece_x < target_x[3:0]) board_key(1); else board_key(0);
        timeout=timeout+1;
      end
      @(negedge clk); btn_d=1;
      timeout=0;
      while (dut.piece_y < target_y[4:0] && timeout<10000) begin cycle; timeout=timeout+1; end
      @(negedge clk); btn_d=0;
      cycles(12);
      `CHECK(dut.piece_x == target_x[3:0] && dut.piece_y == target_y[4:0], "script reaches bomb position")
    end
  endtask
  // SRS wall kick end to end (P5, real collision on an empty board): put
  // the piece against a wall, press BTNU, expect the kicked x and new rot.
  task kick_case;
    input [2:0]  ptype;
    input [1:0]  from_rot;
    input [4:0]  from_x;
    input [4:0]  want_x;
    input [1:0]  want_rot;
    begin
      @(negedge clk);
      dut.u_game_fsm.piece_type_q = ptype;
      dut.u_game_fsm.piece_rot_q  = from_rot;
      dut.u_game_fsm.piece_x_q    = from_x;
      dut.u_game_fsm.piece_y_q    = 5'd5;
      board_key(2);
      `CHECK(dut.piece_rot == want_rot && dut.piece_x == want_x,
             "rotation against a wall is kicked to the SRS position")
      if (!(dut.piece_rot == want_rot && dut.piece_x == want_x))
        $display("  kick type %0d rot %0d x %0d: got rot %0d x %0d", ptype, from_rot, from_x,
                 dut.piece_rot, dut.piece_x);
    end
  endtask

  // BOMB end to end (rules of 2026-12-09): the O piece at box (bx,by) turns
  // into a 1-cell bomb at its centre cell (bx+1, by+1), the bomb falls on a
  // block at (cx,18), clears the 3x3 around it (rows 17-19) and the O comes
  // back at the spawn point.
  task bomb_case;
    input integer bx;
    input integer by;
    integer x, y, cx, removed_cells, timeout;
    begin
      reset_game; earn_charge; move_to(bx,by);
      cx = bx + 1;
      fixture=0; removed_cells=0;
      for (y=17; y<=19; y=y+1)
        for (x=cx-1; x<=cx+1; x=x+1)
          if (x>=0 && x<10 && !(y==17 && x==cx)) begin   // (cx,17) = where the bomb stops
            fixture[(y*10+x)*3 +: 3]=`P_J;
            removed_cells=removed_cells+1;
          end
      fixture[(0*10+9)*3 +: 3]=`P_T;    // outside every tested blast
      expected=600'd0; expected[(0*10+9)*3 +: 3]=`P_T;
      @(negedge clk); dut.u_board_memory.board_q=fixture;
      before_count=bomb_count;
      before_ex=ex_events;
      before_bs=bs_events;
      before_lc=lc_events;
      before_lk=lk_events;
      board_key(4); cycles(12);
      `CHECK(dut.bomb_active && dut.piece_x == cx[4:0] && dut.piece_y == by[4:0] + 5'd1,
             "BOMB turns the O into a bomb at its centre cell")
      `CHECK(dut.charges == 0, "using the bomb spends the charge")
      // P5 ghost: the bomb stops at row 17; the 3x3 the renderer outlines
      // (centre ghost_y+1, or 19 on the floor) must be the real blast centre.
      timeout=0;
      while (FEAT != 0 && !dut.ghost_valid && timeout<200) begin cycle; timeout=timeout+1; end
      ghost_at_use = dut.ghost_y;
      if (FEAT != 0) `CHECK(dut.ghost_valid && dut.ghost_y == 5'd17, "bomb ghost stops on the block")
      @(negedge clk); btn_d=1;
      timeout=0;
      while (bomb_count == before_count && timeout<20000) begin cycle; timeout=timeout+1; end
      @(negedge clk); btn_d=0;
      cycles(80);
      `CHECK(bomb_count == before_count+1 && !dut.bomb_req, "bomb acknowledged exactly once")
      if (FEAT != 0)
        `CHECK(blast_y == ((ghost_at_use == 5'd19) ? 5'd19 : ghost_at_use + 5'd1),
               "bomb ghost 3x3 is centred where the blast really happens")
      `CHECK(dut.board === expected, "blast clears the 3x3 around the hit cell, keeps the rest")
      `CHECK(dut.piece_type == `P_O && dut.piece_x == 5'd3 && !dut.bomb_active,
             "the O piece comes back at the spawn point")
      `CHECK(dut.charges == 0 && dut.combo == 3, "bomb spends once and preserves combo")
      repeat (50) @(posedge clk); #1;   // score_bcd converts in ~21 clocks
      `CHECK(dut.score_bcd == (24'h001200 + removed_cells[23:0]),
             "bomb scores exactly one point per occupied cell removed")
      `CHECK(dut.total_lines == 6, "bomb does not count erased cells as lines")
      cycles(300);
      `CHECK(ex_events == before_ex + 1, "explosion sends one sound event to the laptop")
      `CHECK(bs_events == before_bs + 1, "bomb start sends one sound event")
      `CHECK(lc_events == before_lc && lk_events == before_lk, "the post-bomb row scan sends no clear/lock sound")
    end
  endtask

  initial begin
    #20000000;
    `CHECK(1'b0,"system watchdog timeout")
    `TB_FINISH("tb_tetris_top")
  end
  initial begin
    if ($test$plusargs("dump")) begin
      $dumpfile("build/sim/tb_tetris_top.vcd"); $dumpvars(0,tb_tetris_top);
    end
    force dut.new_piece_type=`P_O;
    reset_game;
    saved_x=dut.piece_x;
    host_key(6'b000010);
    `CHECK(led[15] && dut.piece_x == saved_x+1, "UART host RIGHT reaches gameplay")
    board_key(0);
    `CHECK(dut.piece_x == saved_x, "board LEFT reaches gameplay")
    before_count=no_charge_count;
    board_key(4);
    `CHECK(no_charge_count == before_count+1 && !dut.bomb_req, "zero-charge bomb reports one pulse")
    `CHECK(dut.board === 600'd0, "zero-charge bomb changes no cells")
    // P5 #110: the pulse is held as a NO CHARGE message for NO_CHARGE_CLKS.
    `CHECK(dut.u_vga_renderer.no_charge_show, "zero-charge use shows NO CHARGE")
    cycles(520);
    `CHECK(!dut.u_vga_renderer.no_charge_show, "NO CHARGE message ends after its time")

    // P5 ghost: the O (cells dy 0..1) on an empty board lands with its box top at 18.
    cycles(100);
    `CHECK(dut.ghost_valid == (FEAT != 0), "ghost shown only when GHOST_EN")
    if (FEAT != 0) `CHECK(dut.ghost_y == 5'd18, "ghost of the O on an empty floor at 18")

    // Wall kicks: upright I on the left wall (box x -2) turning flat needs
    // kick 2 (+2,0); upright I on the right wall (x 8) needs kick 2 (-2,0);
    // T (rot 1) on the left wall (box x -1) needs kick 1 (+1,0).
    kick_case(`P_I, 2'd1, 5'h1e, 5'd0, 2'd2);
    kick_case(`P_I, 2'd3, 5'd8,  5'd6, 2'd0);
    kick_case(`P_T, 2'd1, 5'h1f, 5'd0, 2'd2);
    kick_case(`P_O, 2'd0, 5'd3,  5'd3, 2'd1);   // O never needs a kick
    reset_game;
    // Check the four real lock writes before the row scanner runs.
    @(negedge clk); btn_d=1;
    n=0;
    while (!dut.piece_locked && n<10000) begin cycle; n=n+1; end
    `CHECK(dut.piece_locked, "soft drop locks a piece")
    expected=0;
    expected[(18*10+4)*3 +: 3]=`P_O; expected[(18*10+5)*3 +: 3]=`P_O;
    expected[(19*10+4)*3 +: 3]=`P_O; expected[(19*10+5)*3 +: 3]=`P_O;
    `CHECK(dut.board === expected, "locked O occupies exactly four floor cells")
    before_lk = lk_events;
    await_clear;
    `CHECK(!saw_anim, "a lock without a full row plays no animation")
    `CHECK(dut.score_bcd == 0 && dut.combo == 0, "non-clearing lock scores zero")
    cycles(400);
    `CHECK(lk_events == before_lk + 1, "lock without a clear sends one lock sound event")

    clear_case(1,24'h000150); clear_case(2,24'h000350);
    clear_case(3,24'h000550); clear_case(4,24'h000850);
    // Wall-rotation regression using actual conditioned button pins. Before
    // P5 this rotation was rejected; with SRS kicks (2026-12-09) the upright
    // I at x 7 (column 9) turning flat takes kick 1 (-1,0) to x 6.
    force dut.new_piece_type=`P_I;
    reset_game; board_key(2); move_to(7,0);
    board_key(2);
    `CHECK(dut.piece_rot == 2 && dut.piece_x == 6,
           "horizontal I beyond the right wall is kicked back inside (SRS)")
    force dut.new_piece_type=`P_O;
    reset_game; earn_charge;
    host_key(6'b100000);
    `CHECK(dut.freeze_active && dut.charges == 0, "UART FREEZE consumes charge")
    saved_y=dut.piece_y;
    cycles(3000);
    `CHECK(dut.piece_y == saved_y, "freeze blocks automatic fall")
    saved_x=dut.piece_x; saved_rot=dut.piece_rot;
    board_key(1); board_key(2);
    `CHECK(dut.piece_x == saved_x+1 && dut.piece_rot == saved_rot+1,
           "movement and rotation remain available during freeze")
    @(negedge clk); btn_d=1;
    cycles(250);
    @(negedge clk); btn_d=0;
    cycles(12);
    `CHECK(dut.piece_y > saved_y, "manual soft drop works during freeze")
    saved_y=dut.piece_y;
    cycles(3000);
    `CHECK(dut.piece_y == saved_y, "releasing soft drop restores freeze")
    saved_seconds=dut.freeze_remaining;
    before_count=no_charge_count;
    host_key(6'b100000);
    `CHECK(dut.freeze_remaining == saved_seconds && dut.charges == 0 &&
           no_charge_count == before_count,
           "repeated freeze is ignored")
    before_lk=pz_events; before_bs=rs_events;
    @(negedge clk); sw[15]=1; cycles(12);
    cycles(300);
    `CHECK(pz_events == before_lk + 1, "SW15 pause sends one pause sound event")
    saved_seconds=dut.freeze_remaining; saved_x=dut.piece_x;
    cycles(60000); board_key(0);
    `CHECK(dut.freeze_remaining == saved_seconds && dut.piece_x == saved_x,
           "pause holds freeze countdown and ignores movement")
    @(negedge clk); sw[15]=0; cycles(12);
    cycles(300);
    `CHECK(rs_events == before_bs + 1, "SW15 unpause sends one resume sound event")
    // Count the remaining shared game-second enables, as specified by #46.
    j=0; n=0;
    while (dut.freeze_active && n<300000) begin
      @(negedge clk);
      if (dut.tick_second) j=j+1;
      cycle; n=n+1;
    end
    `CHECK(!dut.freeze_active && j == {29'd0,saved_seconds}, "freeze expires after remaining second ticks")
    saved_y=dut.piece_y; cycles(1500);
    `CHECK(dut.piece_y > saved_y, "automatic fall resumes after freeze")

    bomb_case(0,0); bomb_case(7,0); bomb_case(3,8);
    // A blocked spawn ends play; reset remains usable.
    reset_game;
    @(negedge clk); btn_d=1;
    n=0;
    while (!dut.piece_locked && n<10000) begin cycle; n=n+1; end
    @(negedge clk); btn_d=0;
    force dut.score_bcd = 24'h001234;                    // this game's final score
    dut.u_board_memory.board_q[4*3 +: 3]=`P_J;
    cycles(100);
    `CHECK(dut.game_state == `S_GAME_OVER && !dut.playing, "blocked spawn enters game over")

    // ---- menu plan 2026-12-09: high score, RESTART, MAIN MENU, QUIT, SW0 ----
    cycles(200);
    release dut.score_bcd;
    `CHECK(dut.high_bcd == 24'h001234 && dut.new_record && dut.menu_sel == 1'b0,
           "game over records the high score, NEW RECORD, RESTART highlighted")
    before_lk = sl_events;
    board_tap;                                           // RESTART (BTNC tap, #113)
    cycles(50);
    `CHECK(dut.game_state == `S_FALL && dut.playing && dut.score_bcd == 24'd0,
           "RESTART starts a fresh game at once")
    `CHECK(dut.high_bcd == 24'h001234, "RESTART keeps the high score")
    cycles(400);
    `CHECK(sl_events == before_lk + 1, "RESTART sends one select sound")
    // second game over: lower score, choose MAIN MENU
    @(negedge clk); dut.u_board_memory.board_q[4*3 +: 3]=`P_J;
    @(negedge clk); btn_d=1;
    n=0;
    while (dut.game_state != `S_GAME_OVER && n<20000) begin cycle; n=n+1; end
    @(negedge clk); btn_d=0;
    cycles(200);
    `CHECK(dut.game_state == `S_GAME_OVER && !dut.new_record && dut.high_bcd == 24'h001234,
           "lower score: no NEW RECORD, high score unchanged")
    before_bs = mv_events;
    board_key(3);                                        // down -> MAIN MENU
    `CHECK(dut.menu_sel == 2'd1, "down moves to MAIN MENU")
    // #113: BTNU moves up (no select, even though it also rotates); so does host UP
    board_key(2);
    `CHECK(dut.menu_sel == 2'd0 && dut.game_state == `S_GAME_OVER, "BTNU moves up to RESTART, no select")
    host_byte(8'hC1); host_byte(8'hC0);
    `CHECK(dut.menu_sel == 2'd1 && dut.game_state == `S_GAME_OVER, "host UP byte (11) moves to MAIN MENU")
    board_tap;
    cycles(50);
    `CHECK(dut.game_state == `S_START_MENU && dut.board === 600'd0, "MAIN MENU returns to an empty menu")
    cycles(400);
    `CHECK(mv_events == before_bs + 3, "each arrow move (down, BTNU up, host up) sends one move sound")
    `CHECK(last_sound == 8'b10_011_011, "status byte 10 reports MUSIC 3, SFX 3 (defaults)")
    // QUIT (third option since SETTINGS, #111): blank everything, any key wakes up without starting
    board_key(3); board_key(3); board_tap;
    cycles(20);
    `CHECK(dut.quit && dut.u_vga_renderer.quit && led == 16'h0000 && an == 8'hFF,
           "QUIT shows the QUIT screen; LEDs and 7-seg off")
    `CHECK({red,green,blue} == 12'h000 || {red,green,blue} == 12'h531 || {red,green,blue} == 12'h345,
           "QUIT screen uses only black and the dim title/hint colours")
    board_key(0);
    `CHECK(!dut.quit && dut.game_state == `S_START_MENU && dut.menu_sel == 2'd0,
           "any key wakes up to the menu without starting a game")
    // SW0: back to the menu, high score kept; CPU_RESET clears it
    board_tap;
    `CHECK(dut.game_state == `S_FALL, "START GAME from the menu")
    // #113: in play a BTNC tap only swaps BOMB/FREEZE; it must not rotate the piece
    n = dut.piece_rot; j = dut.select_powerup;
    board_tap;
    `CHECK(dut.piece_rot == n && dut.select_powerup != j, "BTNC tap in play: swap power-up, no rotate")
    // #113 round B: host HARD (Space / pad B, extra-key byte bit 1) drops and locks at once;
    // a plain fall would take many fall ticks. Off when HARD_DROP_EN = 0.
    n = n_locks;
    host_byte(8'hC6); host_byte(8'hC0);                 // Space = HARD + SELECT
    cycles(100);
    if (FEAT) begin
      `CHECK(n_locks == n + 1, "host HARD: the piece drops and locks at once")
    end else begin
      `CHECK(n_locks == n, "HARD_DROP_EN = 0: host HARD ignored in play")
    end
    @(negedge clk); sw[0]=1; cycles(20);
    @(negedge clk); sw[0]=0; cycles(20);
    `CHECK(dut.game_state == `S_START_MENU && dut.high_bcd == 24'h001234, "SW0 returns to the menu and keeps the high score")
    @(negedge clk); reset_n=0; cycles(4); @(negedge clk); reset_n=1; cycles(12);
    `CHECK(dut.high_bcd == 24'h000000, "CPU_RESET clears the high score")
    // #113 round B: pad B (HARD only) does not select in the menu; Space (HARD + SELECT) does
    // (a key byte first: CPU_RESET dropped the link, only key bytes bring it up)
    host_byte(8'h80); host_byte(8'hC2); host_byte(8'hC0);
    cycles(20);
    `CHECK(dut.game_state == `S_START_MENU, "pad B (HARD only) does not select in the menu")
    host_byte(8'hC6); host_byte(8'hC0);
    `CHECK(dut.game_state == `S_FALL, "Space (HARD + SELECT) selects START GAME in the menu")
    release dut.new_piece_type;
    reset_game;
    // Exercise the real LFSR queue, with no piece-source fixture.
    @(negedge clk); btn_d=1;
    await_clear;
    `CHECK(dut.piece_type >= 1 && dut.piece_type <= 7, "real LFSR supplies legal next piece")

    // Board test 2026-12-08 (#101): O has empty box column 0, so touching the
    // left wall needs box x = -1. It must lock in columns 0-1, not vanish.
    force dut.new_piece_type=`P_O;
    reset_game;
    for (j=0; j<6; j=j+1) board_key(0);
    `CHECK(dut.piece_x == 5'h1f, "O reaches the left wall at box x=-1")
    @(negedge clk); btn_d=1;
    n=0;
    while (!dut.piece_locked && n<10000) begin cycle; n=n+1; end
    @(negedge clk); btn_d=0;
    expected=0;
    expected[(18*10+0)*3 +: 3]=`P_O; expected[(18*10+1)*3 +: 3]=`P_O;
    expected[(19*10+0)*3 +: 3]=`P_O; expected[(19*10+1)*3 +: 3]=`P_O;
    `CHECK(dut.board === expected, "O at the left wall locks in columns 0-1")
    release dut.new_piece_type;

    // Board test 2026-12-08 (#101): seven_segment.seg is {g..a}; CA = a.
    `CHECK(ca == dut.seg_pattern[0] && cb == dut.seg_pattern[1] &&
           cf == dut.seg_pattern[5] && cg == dut.seg_pattern[6],
           "seven-segment pins CA..CG map to seg a..g")

    // #96 LED map: {link, 9 reserved, chaos, freeze, charges[3:0]}.
    force dut.link_ok = 1'b1;
    force dut.charges = 4'd5;
    force dut.freeze_active = 1'b1;
    force dut.chaos_active = 1'b1;
    #1;
    `CHECK(led == 16'h8035, "LED map reports link, charges, freeze and chaos in assigned bits")
    release dut.link_ok;
    release dut.charges;
    release dut.freeze_active;
    release dut.chaos_active;
    #1;
    `CHECK(led[14:6] == 9'd0, "reserved LED bits remain off")
    `CHECK(dut.u_seven_segment.score_bcd == dut.score_bcd,
           "seven-segment display shows the live score")
    @(negedge clk); saved_rot = {dut.hsync_c, dut.vsync_c};
    cycle;
    `CHECK({hs, vs} == saved_rot, "VGA sync pins follow vga_sync one clock later")

    // CHAOS reaches gameplay (test from #105 by Atom, moved here because #106
    // already wires chaos_controller). Force one game second per clock and a
    // fixed roll so the first event is REVERSE.
    reset_game;
    force dut.tick_second = 1'b1;
    force dut.rand_bits = 2'b00;
    repeat (30) cycle;
    release dut.tick_second;
    release dut.rand_bits;
    `CHECK(dut.chaos_reverse && !dut.chaos_fast && dut.chaos_remaining == 3'd5,
           "CHAOS starts reversed movement for five game seconds")
    saved_x = dut.piece_x;
    board_key(0);
    `CHECK(dut.piece_x == saved_x + 1, "CHAOS reverse: board LEFT moves the piece right")
    force dut.tick_second = 1'b1;
    repeat (5) cycle;
    release dut.tick_second;
    `CHECK(!dut.chaos_reverse && !dut.chaos_fast && dut.chaos_remaining == 3'd0,
           "CHAOS effect expires after five game-second ticks")

    // Board test 2026-12-09 (#103): the first piece was always I. Start after
    // different menu waits with the real LFSR; it must not always be I.
    first_types_seen = 8'd0;
    for (trial = 0; trial < 8; trial = trial + 1) begin
      @(negedge clk); reset_n=0;
      cycles(4);
      @(negedge clk); reset_n=1;
      cycles(12 + trial*3);
      board_tap;
      first_types_seen[dut.piece_type] = 1'b1;
    end
    `CHECK(first_types_seen[0] == 1'b0, "first piece is always a legal tetromino")
    `CHECK(first_types_seen != 8'b0000_0010,
           "first piece is not always I: it depends on when start is pressed")

    // ---- SETTINGS (#111) ----
    // RANDOM 7-BAG (default): every 7 pieces taken in a game hold all 7 types.
    // The board is emptied after each spawn so the stack never tops out.
    reset_game;
    `CHECK(dut.set_bag, "RANDOM defaults to 7-BAG")
    bag_seen = 8'd0; bag_taken = 1; bag_in_spawn = 0;
    bag_seen[dut.piece_type] = 1'b1;
    @(negedge clk); btn_d = 1;
    n = 0;
    while (bag_taken < 21 && n < 600000) begin
      @(negedge clk); n = n + 1;
      if (dut.game_state == `S_SPAWN) bag_in_spawn = 1;
      else if (bag_in_spawn && dut.game_state == `S_FALL) begin
        bag_in_spawn = 0;
        bag_seen[dut.piece_type] = 1'b1;
        bag_taken = bag_taken + 1;
        dut.u_board_memory.board_q = 600'd0;
        if (bag_taken % 7 == 0) begin
          `CHECK(bag_seen == 8'b1111_1110, "7-BAG: each group of 7 pieces holds all 7 types")
          bag_seen = 8'd0;
        end
      end
    end
    @(negedge clk); btn_d = 0;
    `CHECK(bag_taken == 21, "7-BAG: 21 pieces dealt")
    // RANDOM LFSR: the game takes its pieces from the LFSR again.
    force dut.set_bag = 1'b0;
    cycles(2);
    `CHECK(dut.new_piece_type == dut.lfsr_piece_type, "RANDOM LFSR feeds the LFSR piece to game_fsm")
    release dut.set_bag;
    // START LEVEL, CHAOS, GHOST and DEMO TIMER reach their modules.
    force dut.set_level = 4'd7;
    cycles(2);
    `CHECK(dut.level == 4'd7, "START LEVEL 7: the game starts at level 7")
    release dut.set_level;
    force dut.set_ghost = 1'b0;
    cycles(2);
    `CHECK(!dut.u_vga_renderer.ghost_valid, "GHOST OFF hides the ghost")
    release dut.set_ghost;
    force dut.set_demo = 1'b1;
    cycles(2);
    `CHECK(dut.u_timers.demo_mode, "DEMO TIMER ON reaches timers like SW2")
    release dut.set_demo;
    force dut.set_chaos = 2'd0;
    reset_game;
    force dut.tick_second = 1'b1;
    repeat (70) cycle;
    `CHECK(!dut.chaos_reverse && !dut.chaos_fast, "CHAOS OFF: no chaos event")
    release dut.tick_second;
    force dut.set_chaos = 2'd2;
    reset_game;
    force dut.tick_second = 1'b1;
    repeat (15) cycle;
    release dut.tick_second;
    `CHECK(dut.chaos_reverse || dut.chaos_fast, "CHAOS HARD: event after 15 game seconds")
    release dut.set_chaos;
    // Play test 2026-12-09: SETTINGS changed in the menu apply to the first CHAOS wait of the
    // next game, not only after its first event (the menu-entry reset loaded the old wait).
    reset_game;                                  // NORMAL, level 1: menu entry loads 30
    `CHECK(dut.chaos_countdown == 5'd30, "NORMAL level 1: first wait 30 s")
    @(negedge clk); sw[0] = 1; cycles(4); @(negedge clk); sw[0] = 0; cycles(12);
    `CHECK(dut.game_state == `S_START_MENU, "SW0 back to the menu")
    force dut.set_chaos = 2'd2;                  // now change SETTINGS in the menu
    cycles(20);
    host_key(6'b000100);
    cycles(4);
    `CHECK(dut.playing && dut.chaos_countdown == 5'd15,
           "CHAOS HARD set in the menu: the first wait of the next game is 15 s")
    @(negedge clk); sw[0] = 1; cycles(4); @(negedge clk); sw[0] = 0; cycles(12);
    force dut.set_level = 4'd10;
    cycles(20);
    host_key(6'b000100);
    cycles(4);
    `CHECK(dut.playing && dut.chaos_countdown == 5'd10,
           "START LEVEL 10 + HARD set in the menu: the first wait is 10 s")
    release dut.set_level;
    release dut.set_chaos;
    `TB_FINISH("tb_tetris_top")
  end
endmodule
