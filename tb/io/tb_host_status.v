// tb_host_status.v — self-checking testbench for host_status (protocol v2)
// Contract: print exactly one `TB_PASS tb_host_status` at the end, or `TB_FAIL tb_host_status: <reason>`.
`timescale 1ns/1ps
`include "tb_utils.vh"

module tb_host_status;
  localparam PERIOD = 200;          // 25 ms on the board
  localparam BUSY   = 20;           // pretend one byte takes 20 clocks on the line
  // event kinds (byte = 00 kind[2:0] arg[2:0])
  localparam K_LOCK = 3'd0, K_CLEAR = 3'd1, K_BOMB = 3'd2, K_EXPLODE = 3'd3,
             K_FREEZE = 3'd4, K_LEVEL = 3'd5, K_OVER = 3'd6, K_UI = 3'd7;
  localparam U_PAUSE = 0, U_RESUME = 1, U_MOVE = 2, U_SELECT = 3;
  reg        clk = 0;
  reg        rst = 1;
  reg        line_clear = 0, lock = 0, explode = 0, menu_move = 0, menu_select = 0;
  reg  [3:0] combo = 4'd0;
  reg  [3:0] level = 4'd1;
  reg        bomb = 0, freeze = 0, chaos = 0, paused = 0, over = 0, menu = 0, playing = 0;
  reg  [4:0] chaos_countdown = 5'd0;
  reg  [2:0] chaos_remaining = 3'd0;
  reg  [2:0] sfx = 3'd3;         // #113 SETTINGS SFX 0..5
  reg  [2:0] music = 3'd4;       // #113 SETTINGS MUSIC 0..5
  reg        tx_busy = 0;
  wire [7:0] tx_data;
  wire       tx_start;
  integer    errors = 0;
  integer    busy_left = 0;
  integer    nbytes = 0;
  reg  [7:0] got [0:255];

  host_status #(.PERIOD_CLKS(PERIOD)) dut (
    .clk(clk), .rst(rst),
    .line_clear(line_clear), .lock(lock), .explode(explode),
    .menu_move(menu_move), .menu_select(menu_select),
    .combo(combo), .level(level),
    .bomb(bomb), .freeze(freeze), .chaos(chaos), .paused(paused), .over(over), .menu(menu),
    .playing(playing), .chaos_countdown(chaos_countdown), .chaos_remaining(chaos_remaining),
    .sfx(sfx), .music(music),
    .tx_busy(tx_busy), .tx_data(tx_data), .tx_start(tx_start)
  );

  always #5 clk = ~clk;

  // Model of uart_tx: busy from the clock after tx_start for BUSY clocks.
  always @(posedge clk) begin
    if (tx_start) begin
      if (tx_busy) begin
        $display("CHECK FAILED: tx_start while busy");
        errors = errors + 1;
      end
      if (nbytes < 256) got[nbytes] <= tx_data;
      nbytes <= nbytes + 1;
      busy_left <= BUSY;
      tx_busy <= 1'b1;
    end else if (busy_left > 1) begin
      busy_left <= busy_left - 1;
    end else begin
      busy_left <= 0;
      tx_busy <= 1'b0;
    end
  end

  // Count event bytes of one kind (and arg, if arg >= 0) from index `from`.
  function integer count_ev;
    input integer from;
    input [2:0]   kind;
    input integer arg;
    integer k;
    begin
      count_ev = 0;
      for (k = from; k < nbytes; k = k + 1)
        if (got[k][7:6] == 2'b00 && got[k][5:3] == kind && (arg < 0 || got[k][2:0] == arg))
          count_ev = count_ev + 1;
    end
  endfunction

  // Index of the first event byte of a kind from `from`, or -1.
  function integer find_ev;
    input integer from;
    input [2:0]   kind;
    integer k;
    begin
      find_ev = -1;
      for (k = nbytes - 1; k >= from; k = k - 1)
        if (got[k][7:6] == 2'b00 && got[k][5:3] == kind) find_ev = k;
    end
  endfunction

  task idle_line;
    integer guard;
    begin
      guard = 0;
      while (!(!tx_busy && !dut.due_q && !tx_start && dut.timer_q > 3*BUSY) && guard < 20*PERIOD) begin
        @(negedge clk); guard = guard + 1;
      end
      `CHECK(guard < 20*PERIOD, "line goes idle (no stuck pending event)")
      @(negedge clk);
    end
  endtask
  task settle;    begin repeat (8*BUSY) @(negedge clk); end endtask

  initial begin : body
    integer n0, i, last_timer;
    if ($test$plusargs("dump")) begin $dumpfile("build/sim/tb_host_status.vcd"); $dumpvars(0, tb_host_status); end
    repeat (3) @(posedge clk);
    @(negedge clk); rst = 0;

    // ---- periodic status: flags byte then time byte, alternating ----
    playing = 1; bomb = 0; chaos_countdown = 5'd17;
    repeat (2*PERIOD + 10) @(negedge clk);
    `CHECK(nbytes == 2, "one status byte per period")
    `CHECK(got[0] == 8'b01_000001, "flags byte 01 + {bomb,chaos,paused,over,menu,playing}")
    `CHECK(got[1] == {3'b110, 5'd17}, "time byte 11 + {freeze, chaos_countdown}")
    // #113: third byte of the round is the SOUND level, then the round starts again
    repeat (2*PERIOD) @(negedge clk);
    `CHECK(nbytes == 4, "still one status byte per period")
    `CHECK(got[2] == 8'b10_100_011, "sound byte 10 + {music 4, sfx 3}")
    `CHECK(got[3] == 8'b01_000001, "round restarts with the flags byte")
    sfx = 3'd0; music = 3'd5;
    repeat (3*PERIOD) @(negedge clk);
    last_timer = -1;
    for (i = 0; i < nbytes; i = i + 1) if (got[i][7:6] == 2'b10) last_timer = i;
    `CHECK(last_timer >= 4 && got[last_timer] == 8'b10_101_000, "sound byte follows both settings (SFX 0 = mute)")

    // freeze bit and chaos_remaining in the time byte while chaos runs
    freeze = 1; chaos = 1; chaos_remaining = 3'd4; chaos_countdown = 5'd29;
    repeat (2*PERIOD) @(negedge clk);
    last_timer = -1;
    for (i = 0; i < nbytes; i = i + 1) if (got[i][7:6] == 2'b11) last_timer = i;
    `CHECK(last_timer >= 0 && got[last_timer] == {3'b111, 5'd4}, "time byte = freeze + chaos_remaining during chaos")
    chaos = 0; freeze = 0;
    settle;

    // ---- lock without clear ----
    idle_line; n0 = nbytes;
    @(negedge clk); lock = 1; @(negedge clk); lock = 0;
    repeat (3) @(negedge clk);
    `CHECK(nbytes == n0 + 1 && got[n0] == {2'b00, K_LOCK, 3'd0}, "lock event byte sent at once")

    // ---- line clear: arg is the combo after the clear (combo updates one clock later) ----
    idle_line; n0 = nbytes;
    combo = 4'd0;
    @(negedge clk); line_clear = 1; @(negedge clk); line_clear = 0; combo = 4'd1;
    repeat (3) @(negedge clk);
    `CHECK(nbytes == n0 + 1 && got[n0] == {2'b00, K_CLEAR, 3'd1}, "clear event carries the updated combo 1")
    idle_line; n0 = nbytes;
    @(negedge clk); line_clear = 1; @(negedge clk); line_clear = 0; combo = 4'd9;
    settle;
    `CHECK(count_ev(n0, K_CLEAR, 7) == 1, "combo above 7 is sent as 7")
    combo = 4'd0;

    // ---- bomb start (rising edge only) and explode ----
    idle_line; n0 = nbytes;
    @(negedge clk); bomb = 1;
    settle;
    `CHECK(count_ev(n0, K_BOMB, -1) == 1, "bomb start event once on the rising edge")
    n0 = nbytes;
    @(negedge clk); explode = 1; @(negedge clk); explode = 0; bomb = 0;
    settle;
    `CHECK(count_ev(n0, K_EXPLODE, -1) == 1, "explode event once")
    `CHECK(count_ev(n0, K_BOMB, -1) == 0, "bomb falling edge sends nothing")

    // ---- freeze start ----
    n0 = nbytes;
    @(negedge clk); freeze = 1;
    settle;
    @(negedge clk); freeze = 0;
    settle;
    `CHECK(count_ev(n0, K_FREEZE, -1) == 1, "freeze event once on the rising edge")

    // ---- level up only while playing and only upwards ----
    n0 = nbytes;
    @(negedge clk); level = 4'd2;
    settle;
    `CHECK(count_ev(n0, K_LEVEL, -1) == 1, "level up event when level rises")
    n0 = nbytes;
    @(negedge clk); level = 4'd1;                 // new game: back to level 1
    settle;
    `CHECK(count_ev(n0, K_LEVEL, -1) == 0, "no level event when level drops")
    n0 = nbytes;
    @(negedge clk); playing = 0; level = 4'd3;
    settle;
    `CHECK(count_ev(n0, K_LEVEL, -1) == 0, "no level event when not playing")
    @(negedge clk); playing = 1;

    // ---- several events in the same clock: none lost, priority order ----
    idle_line; n0 = nbytes;
    @(negedge clk); lock = 1; line_clear = 1; explode = 1; level = 4'd4; over = 1; combo = 4'd3;
    @(negedge clk); lock = 0; line_clear = 0; explode = 0;
    settle;
    `CHECK(count_ev(n0, K_OVER, -1) == 1 && count_ev(n0, K_EXPLODE, -1) == 1 &&
           count_ev(n0, K_CLEAR, 3) == 1 && count_ev(n0, K_LEVEL, -1) == 1 &&
           count_ev(n0, K_LOCK, -1) == 1, "all simultaneous events delivered")
    `CHECK(find_ev(n0, K_OVER) < find_ev(n0, K_EXPLODE) &&
           find_ev(n0, K_EXPLODE) < find_ev(n0, K_CLEAR) &&
           find_ev(n0, K_CLEAR) < find_ev(n0, K_LEVEL) &&
           find_ev(n0, K_LEVEL) < find_ev(n0, K_LOCK), "priority: over > explode > clear > level > lock")

    // ---- events arriving while the line is busy are queued ----
    wait (tx_busy); n0 = nbytes;
    @(negedge clk); explode = 1; @(negedge clk); explode = 0;
    @(negedge clk); lock = 1;    @(negedge clk); lock = 0;
    settle;
    `CHECK(count_ev(n0, K_EXPLODE, -1) == 1 && count_ev(n0, K_LOCK, -1) == 1, "events during a busy line are kept")

    // ---- an event in the very clock another byte starts is kept ----
    settle; n0 = nbytes;
    @(negedge clk); lock = 1;
    @(negedge clk); lock = 0;                     // lock pending
    while (!(dut.free && dut.ev_q != 7'd0)) begin @(negedge clk); end
    explode = 1;                                  // 1-clock pulse in the clock the lock byte starts
    @(negedge clk); explode = 0;
    settle;
    `CHECK(count_ev(n0, K_LOCK, -1) == 1 && count_ev(n0, K_EXPLODE, -1) == 1, "event arriving as a byte starts is kept")

    // ---- UI sounds: pause / resume while playing, menu move / select ----
    over = 0;
    settle; n0 = nbytes;
    @(negedge clk); paused = 1;
    repeat (3) @(negedge clk);
    `CHECK(count_ev(n0, K_UI, U_PAUSE) == 1, "pause sends a UI pause event at once")
    @(negedge clk); paused = 0;
    settle;
    `CHECK(count_ev(n0, K_UI, U_RESUME) == 1, "unpause sends a UI resume event")
    n0 = nbytes;
    @(negedge clk); playing = 0; paused = 1;
    settle;
    @(negedge clk); paused = 0;
    settle;
    `CHECK(count_ev(n0, K_UI, -1) == 0, "SW15 outside a game sends no pause sound")
    @(negedge clk); playing = 1;
    n0 = nbytes;
    @(negedge clk); menu_move = 1; @(negedge clk); menu_move = 0;
    settle;
    @(negedge clk); menu_select = 1; @(negedge clk); menu_select = 0;
    settle;
    `CHECK(count_ev(n0, K_UI, U_MOVE) == 1 && count_ev(n0, K_UI, U_SELECT) == 1, "menu move and select events")
    // UI events together with others: none lost, UI right after game over, before explode.
    idle_line; n0 = nbytes;
    @(negedge clk); paused = 1; explode = 1; menu_select = 1; lock = 1;
    @(negedge clk); explode = 0; menu_select = 0; lock = 0;
    settle;
    `CHECK(count_ev(n0, K_UI, U_PAUSE) == 1 && count_ev(n0, K_UI, U_SELECT) == 1 &&
           count_ev(n0, K_EXPLODE, -1) == 1 && count_ev(n0, K_LOCK, -1) == 1, "UI events kept alongside others")
    `CHECK(find_ev(n0, K_UI) < find_ev(n0, K_EXPLODE), "UI sound goes before explode")
    @(negedge clk); paused = 0;
    settle;
    over = 1;

    // ---- game over flag in the status byte (a full round of three) ----
    repeat (3*PERIOD) @(negedge clk);
    n0 = 0;
    for (i = 0; i < nbytes; i = i + 1) if (got[i] == 8'b01_000101) n0 = 1;
    `CHECK(n0 == 1, "game-over flag reported")

    // ---- reset clears pending events ----
    @(negedge clk); lock = 1; rst = 1; @(negedge clk); lock = 0;
    @(negedge clk); rst = 0;
    n0 = nbytes;
    repeat (PERIOD/2) @(negedge clk);
    `CHECK(nbytes == n0, "reset drops a pending event")

    `TB_FINISH("tb_host_status")
  end
endmodule
