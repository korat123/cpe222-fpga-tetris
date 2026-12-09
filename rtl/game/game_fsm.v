// game_fsm.v — owner: Teerawit
// Port contract: docs/INTERFACES.md — change ports only together with that file.
`default_nettype none
`include "tetris_defs.vh"

module game_fsm #(
  // #113 round B: a piece that lands waits LOCK_DELAY_CLKS (0.5 s) before it
  // locks; each move/rotation that succeeds meanwhile restarts the wait, at
  // most LOCK_RESETS times per piece. 0 = lock at once (the old behaviour).
  parameter LOCK_DELAY_CLKS = 50_000_000,
  parameter LOCK_RESETS     = 15
) (
  input  wire          clk,
  input  wire          rst,
  input  wire          move_left,
  input  wire          move_right,
  input  wire          rotate,
  input  wire          hard_drop,     // #113 round B: 1-cycle pulse, drop to the floor and lock
  input  wire          pause,
  input  wire          chaos_reverse,
  input  wire          tick_fall,
  input  wire          collide,
  input  wire [2:0]    new_type,
  input  wire          bomb_req,
  input  wire          clear_shift_req,
  input  wire [4:0]    clear_shift_row,
  input  wire          clear_done,
  input  wire [599:0]  board,
  output wire [2:0]    game_state,
  output wire          playing,
  output wire [2:0]    piece_type,
  output wire [2:0]    next_type,
  output wire [1:0]    piece_rot,
  output wire [4:0]    piece_x,       // signed: the 4x4 box may hang left of the board (-2..9)
  output wire [4:0]    piece_y,
  output reg  [4:0]    test_x,
  output reg  [4:0]    test_y,
  output reg  [1:0]    test_rot,
  output reg           board_we,
  output reg  [3:0]    board_wx,
  output reg  [4:0]    board_wy,
  output reg  [2:0]    board_wdata,
  output wire          board_shift_en,
  output wire [4:0]    board_shift_row,
  output wire          start_clear,
  output wire          piece_locked,
  output wire          bomb_done,
  output reg           bomb_cell_removed,
  output wire          lfsr_step,
  output wire          bomb_active    // the active piece is a 1-cell bomb
);

  reg [2:0] state_q;
  reg [2:0] piece_type_q;
  reg [2:0] next_type_q;
  reg [1:0] piece_rot_q;
  reg [4:0] piece_x_q;   // signed box x
  reg [4:0] piece_y_q;
  reg [1:0] lock_cell_q;
  reg [3:0] bomb_cell_q;
  reg [1:0] spawn_stage_q;
  reg first_spawn_q;
  reg bomb_return_q;
  // BOMB (board test 2026-12-09): the falling piece becomes a 1-cell bomb the
  // player steers; it explodes 3x3 around the cell it lands on, then the same
  // piece respawns at the top. piece_type_q keeps the original type meanwhile.
  reg bomb_mode_q;
  reg respawn_q;
  reg start_clear_q;
  reg piece_locked_q;
  reg bomb_done_q;
  reg lfsr_step_q;
  // Registered move check (timing, #34): a move/rotate/fall request is
  // captured into test_* (chk 0), collision settles from registers and is
  // captured in collide_q (chk 1), then the move is applied (chk 2).
  reg [1:0] chk_q;
  reg [1:0] act_q;
  reg collide_q;
  // SRS wall kicks (P5, 2026-12-09): a clockwise rotation that collides is
  // retried at up to 4 more offsets (kick 1-4) before it is cancelled.
  reg [2:0] kick_q;
  // #113 round B: hard drop and lock delay.
  function integer clog2(input integer value);
    integer v;
    begin
      clog2 = 0;
      for (v = value - 1; v > 0; v = v >> 1) clog2 = clog2 + 1;
    end
  endfunction
  localparam LOCK_EN = (LOCK_DELAY_CLKS > 0);
  localparam LW = (clog2(LOCK_DELAY_CLKS) < 1) ? 1 : clog2(LOCK_DELAY_CLKS);
  localparam [LW-1:0] LOCK_LAST = LOCK_EN ? LOCK_DELAY_CLKS - 1 : 0;
  reg          drop_q;        // hard drop running: fall row by row until the piece collides
  reg          grounded_q;    // the last fall collided: the lock delay is counting
  reg [LW-1:0] lock_cnt_q;
  reg [3:0]    lock_resets_q; // restarts used by this piece
  wire         lock_due = grounded_q && (lock_cnt_q == LOCK_LAST);
  wire         lock_restart = grounded_q && (lock_resets_q != LOCK_RESETS);

  localparam ACT_ROT   = 2'd0;
  localparam ACT_LEFT  = 2'd1;
  localparam ACT_RIGHT = 2'd2;
  localparam ACT_DOWN  = 2'd3;

  wire [15:0] cells;
  wire move_left_eff;
  wire move_right_eff;
  reg [5:0] bomb_x;
  reg [5:0] bomb_y;
  reg bomb_cell_valid;
  reg [4:0] bomb_sx;     // start cell of the bomb inside the piece box
  reg [4:0] bomb_sy;
  // Timing (#34): one occupied bit per cell, then row/column muxes for the
  // bomb read (no y*10+x multiply into the 600-bit board).
  integer oi;
  reg [`BOARD_W*`BOARD_H-1:0] occupied;
  reg [`BOARD_W-1:0] bomb_row_bits;
  reg bomb_cell_occupied;
  reg [4:0] lock_x;
  reg [4:0] lock_y;

  tetromino u_tetromino (
    .piece_type(piece_type_q),
    .piece_rot(piece_rot_q),
    .cells(cells)
  );

  assign game_state      = state_q;
  assign playing         = (state_q != `S_RESET) &&
                           (state_q != `S_START_MENU) &&
                           (state_q != `S_GAME_OVER);
  assign piece_type      = piece_type_q;
  assign next_type       = next_type_q;
  assign piece_rot       = piece_rot_q;
  assign piece_x         = piece_x_q;
  assign piece_y         = piece_y_q;
  assign move_left_eff   = chaos_reverse ? move_right : move_left;
  assign move_right_eff  = chaos_reverse ? move_left : move_right;
  assign board_shift_en  = clear_shift_req && (state_q == `S_CLEAR);
  assign board_shift_row = clear_shift_row;
  assign start_clear     = start_clear_q;
  assign piece_locked    = piece_locked_q;
  assign bomb_done       = bomb_done_q;
  assign lfsr_step       = lfsr_step_q;
  assign bomb_active     = bomb_mode_q;

  // SRS clockwise kick offsets, from tetris.wiki "Super_Rotation_System"
  // (Guideline tables) with y negated because our y grows down.
  // Returns {dx[2:0], dy[2:0]}, both two's complement (-2..+2).
  function [5:0] kick_off;
    input       is_i;
    input [1:0] from_rot;
    input [2:0] idx;
    begin
      kick_off = 6'b000_000;
      case ({is_i, from_rot, idx})
        // J L S T Z
        {1'b0, 2'd0, 3'd1}: kick_off = {3'b111, 3'b000};   // (-1, 0)
        {1'b0, 2'd0, 3'd2}: kick_off = {3'b111, 3'b111};   // (-1,-1)
        {1'b0, 2'd0, 3'd3}: kick_off = {3'b000, 3'b010};   // ( 0,+2)
        {1'b0, 2'd0, 3'd4}: kick_off = {3'b111, 3'b010};   // (-1,+2)
        {1'b0, 2'd1, 3'd1}: kick_off = {3'b001, 3'b000};   // (+1, 0)
        {1'b0, 2'd1, 3'd2}: kick_off = {3'b001, 3'b001};   // (+1,+1)
        {1'b0, 2'd1, 3'd3}: kick_off = {3'b000, 3'b110};   // ( 0,-2)
        {1'b0, 2'd1, 3'd4}: kick_off = {3'b001, 3'b110};   // (+1,-2)
        {1'b0, 2'd2, 3'd1}: kick_off = {3'b001, 3'b000};   // (+1, 0)
        {1'b0, 2'd2, 3'd2}: kick_off = {3'b001, 3'b111};   // (+1,-1)
        {1'b0, 2'd2, 3'd3}: kick_off = {3'b000, 3'b010};   // ( 0,+2)
        {1'b0, 2'd2, 3'd4}: kick_off = {3'b001, 3'b010};   // (+1,+2)
        {1'b0, 2'd3, 3'd1}: kick_off = {3'b111, 3'b000};   // (-1, 0)
        {1'b0, 2'd3, 3'd2}: kick_off = {3'b111, 3'b001};   // (-1,+1)
        {1'b0, 2'd3, 3'd3}: kick_off = {3'b000, 3'b110};   // ( 0,-2)
        {1'b0, 2'd3, 3'd4}: kick_off = {3'b111, 3'b110};   // (-1,-2)
        // I
        {1'b1, 2'd0, 3'd1}: kick_off = {3'b110, 3'b000};   // (-2, 0)
        {1'b1, 2'd0, 3'd2}: kick_off = {3'b001, 3'b000};   // (+1, 0)
        {1'b1, 2'd0, 3'd3}: kick_off = {3'b110, 3'b001};   // (-2,+1)
        {1'b1, 2'd0, 3'd4}: kick_off = {3'b001, 3'b110};   // (+1,-2)
        {1'b1, 2'd1, 3'd1}: kick_off = {3'b111, 3'b000};   // (-1, 0)
        {1'b1, 2'd1, 3'd2}: kick_off = {3'b010, 3'b000};   // (+2, 0)
        {1'b1, 2'd1, 3'd3}: kick_off = {3'b111, 3'b110};   // (-1,-2)
        {1'b1, 2'd1, 3'd4}: kick_off = {3'b010, 3'b001};   // (+2,+1)
        {1'b1, 2'd2, 3'd1}: kick_off = {3'b010, 3'b000};   // (+2, 0)
        {1'b1, 2'd2, 3'd2}: kick_off = {3'b111, 3'b000};   // (-1, 0)
        {1'b1, 2'd2, 3'd3}: kick_off = {3'b010, 3'b111};   // (+2,-1)
        {1'b1, 2'd2, 3'd4}: kick_off = {3'b111, 3'b010};   // (-1,+2)
        {1'b1, 2'd3, 3'd1}: kick_off = {3'b001, 3'b000};   // (+1, 0)
        {1'b1, 2'd3, 3'd2}: kick_off = {3'b110, 3'b000};   // (-2, 0)
        {1'b1, 2'd3, 3'd3}: kick_off = {3'b001, 3'b010};   // (+1,+2)
        {1'b1, 2'd3, 3'd4}: kick_off = {3'b110, 3'b111};   // (-2,-1)
        default:            kick_off = 6'b000_000;          // kick 0 = (0,0)
      endcase
    end
  endfunction

  wire [2:0] kick_next = kick_q + 3'd1;
  wire [5:0] kick_nxt_off = kick_off(piece_type_q == `P_I, piece_rot_q, kick_next);
  wire [4:0] kick_dx = {{2{kick_nxt_off[5]}}, kick_nxt_off[5:3]};
  wire [4:0] kick_dy = {{2{kick_nxt_off[2]}}, kick_nxt_off[2:0]};

  function [2:0] legal_piece_type;
    input [2:0] value;
    begin
      if (value != `P_EMPTY)
        legal_piece_type = value;
      else
        legal_piece_type = `P_I;
    end
  endfunction

  always @* begin
    lock_x = piece_x_q + {3'b000, cells[lock_cell_q*4 + 2 +: 2]};
    lock_y = piece_y_q + {3'b000, cells[lock_cell_q*4 +: 2]};

    // 3x3 blast around (piece_x_q, piece_y_q) = the cell the bomb hit. A
    // negative coordinate wraps to >= 59 and is skipped as out of board.
    bomb_x = {piece_x_q[4], piece_x_q} - 6'd1 + {2'b00, (bomb_cell_q % 4'd3)};
    bomb_y = {1'b0, piece_y_q} - 6'd1 + {2'b00, (bomb_cell_q / 4'd3)};
    // Bomb start: box cell (1,1) if the piece covers it (all pieces except an
    // upright I), else (2,1) (I at rot 1), else (1,2) (I at rot 2).
    bomb_sx = 5'd1;
    bomb_sy = 5'd1;
    if (cells[3:0] != 4'b0101 && cells[7:4] != 4'b0101 &&
        cells[11:8] != 4'b0101 && cells[15:12] != 4'b0101) begin
      if (cells[3:0] == 4'b1001 || cells[7:4] == 4'b1001 ||
          cells[11:8] == 4'b1001 || cells[15:12] == 4'b1001)
        bomb_sx = 5'd2;
      else
        bomb_sy = 5'd2;
    end
    bomb_cell_valid = (bomb_x < `BOARD_W) && (bomb_y < `BOARD_H);
    for (oi = 0; oi < `BOARD_W*`BOARD_H; oi = oi + 1)
      occupied[oi] = |board[oi*`CELL_BITS +: `CELL_BITS];
    bomb_row_bits = occupied[bomb_y[4:0]*`BOARD_W +: `BOARD_W];
    bomb_cell_occupied = bomb_row_bits[bomb_x[3:0]];

    board_we = 1'b0;
    board_wx = 4'd0;
    board_wy = 5'd0;
    board_wdata = 3'd0;
    if (state_q == `S_LOCK) begin
      if (lock_x < `BOARD_W && lock_y < `BOARD_H) begin
        board_we = 1'b1;
        board_wx = lock_x[3:0];
        board_wy = lock_y;
        board_wdata = piece_type_q;
      end
    end else if (state_q == `S_BOMB && bomb_cell_valid) begin
      board_we = 1'b1;
      board_wx = bomb_x[3:0];
      board_wy = bomb_y[4:0];
      board_wdata = 3'd0;
    end
  end

  always @(posedge clk) begin
    if (rst) begin
      state_q <= `S_START_MENU;
      piece_type_q <= `P_EMPTY;  // menu shows an empty board (#25)
      next_type_q <= `P_EMPTY;
      piece_rot_q <= 2'd0;
      piece_x_q <= 5'd3;
      piece_y_q <= 5'd0;
      lock_cell_q <= 2'd0;
      bomb_cell_q <= 4'd0;
      spawn_stage_q <= 2'd0;
      first_spawn_q <= 1'b0;
      bomb_return_q <= 1'b0;
      bomb_mode_q <= 1'b0;
      respawn_q <= 1'b0;
      start_clear_q <= 1'b0;
      piece_locked_q <= 1'b0;
      bomb_done_q <= 1'b0;
      bomb_cell_removed <= 1'b0;
      lfsr_step_q <= 1'b0;
      chk_q <= 2'd0;
      act_q <= ACT_ROT;
      collide_q <= 1'b0;
      kick_q <= 3'd0;
      drop_q <= 1'b0;
      grounded_q <= 1'b0;
      lock_cnt_q <= {LW{1'b0}};
      lock_resets_q <= 4'd0;
      test_x <= 5'd3;
      test_y <= 5'd0;
      test_rot <= 2'd0;
    end else begin
      collide_q <= collide;
      // Outside a move check, the test position follows the active piece
      // (used by the spawn / game-over check).
      if (chk_q == 2'd0) begin
        test_x <= piece_x_q;
        test_y <= piece_y_q;
        test_rot <= piece_rot_q;
      end
      start_clear_q <= 1'b0;
      piece_locked_q <= 1'b0;
      bomb_done_q <= 1'b0;
      bomb_cell_removed <= 1'b0;
      lfsr_step_q <= 1'b0;

      case (state_q)
        `S_RESET: begin
          state_q <= `S_START_MENU;
        end

        `S_START_MENU: begin
          // Keep the LFSR output moving while waiting, so the first piece
          // depends on when start is pressed, not the reset value (#25).
          lfsr_step_q <= 1'b1;
          if (rotate) begin
            // The step seen on this edge deals the piece taken here; no
            // second step until the next piece is taken (piece_bag, #111).
            lfsr_step_q <= 1'b0;
            piece_type_q <= legal_piece_type(new_type);
            piece_rot_q <= 2'd0;
            piece_x_q <= 5'd3;
            piece_y_q <= 5'd0;
            first_spawn_q <= 1'b1;
            spawn_stage_q <= 2'd0;
            state_q <= `S_SPAWN;
          end
        end

        `S_SPAWN: begin
          drop_q <= 1'b0;
          grounded_q <= 1'b0;
          lock_resets_q <= 4'd0;
          if (spawn_stage_q == 2'd0) begin
            if (respawn_q) begin              // same piece again after a bomb
              piece_rot_q <= 2'd0;
              piece_x_q <= 5'd3;
              piece_y_q <= 5'd0;
            end else if (!first_spawn_q) begin
              piece_type_q <= legal_piece_type(next_type_q);
              next_type_q <= legal_piece_type(new_type);
              piece_rot_q <= 2'd0;
              piece_x_q <= 5'd3;
              piece_y_q <= 5'd0;
              lfsr_step_q <= 1'b1;            // one step per piece taken (#111)
            end
            spawn_stage_q <= 2'd1;
          end else if (spawn_stage_q == 2'd1) begin
            // test_* now holds the new piece position.
            spawn_stage_q <= 2'd2;
          end else if (spawn_stage_q == 2'd2) begin
            // collision settles; collide_q is valid next cycle.
            spawn_stage_q <= 2'd3;
          end else begin
            spawn_stage_q <= 2'd0;
            respawn_q <= 1'b0;
            if (first_spawn_q) begin
              next_type_q <= legal_piece_type(new_type);
              first_spawn_q <= 1'b0;
              lfsr_step_q <= 1'b1;
            end
            if (collide_q) begin
              state_q <= `S_GAME_OVER;
            end else begin
              state_q <= `S_FALL;
            end
          end
        end

        `S_FALL: begin
          if (grounded_q && !pause && lock_cnt_q != LOCK_LAST)
            lock_cnt_q <= lock_cnt_q + 1'b1;
          if (chk_q == 2'd1) begin
            chk_q <= 2'd2;
          end else if (chk_q == 2'd2) begin
            chk_q <= 2'd0;
            case (act_q)
              ACT_ROT: begin
                if (!collide_q) begin
                  piece_rot_q <= test_rot;
                  piece_x_q <= test_x;
                  piece_y_q <= test_y;
                  if (lock_restart) begin
                    lock_cnt_q <= {LW{1'b0}};
                    lock_resets_q <= lock_resets_q + 4'd1;
                  end
                end else if (kick_q != 3'd4) begin
                  // Try the next SRS kick from the original position.
                  kick_q <= kick_next;
                  test_x <= piece_x_q + kick_dx;
                  test_y <= piece_y_q + kick_dy;
                  chk_q <= 2'd1;
                end
              end
              ACT_LEFT, ACT_RIGHT: begin
                if (!collide_q) begin
                  piece_x_q <= test_x;
                  if (lock_restart) begin
                    lock_cnt_q <= {LW{1'b0}};
                    lock_resets_q <= lock_resets_q + 4'd1;
                  end
                end
              end
              default: begin
                if (collide_q && bomb_mode_q) begin
                  // Blast centre: the cell below, or this cell on the floor.
                  if (piece_y_q != 5'd19)
                    piece_y_q <= piece_y_q + 5'd1;
                  bomb_mode_q <= 1'b0;
                  bomb_cell_q <= 4'd0;
                  bomb_return_q <= 1'b1;
                  drop_q <= 1'b0;
                  grounded_q <= 1'b0;
                  state_q <= `S_BOMB;
                end else if (collide_q && (!LOCK_EN || drop_q || lock_due)) begin
                  lock_cell_q <= 2'd0;
                  drop_q <= 1'b0;
                  grounded_q <= 1'b0;
                  state_q <= `S_LOCK;
                end else if (collide_q) begin
                  if (!grounded_q) begin          // landed: start the lock delay
                    grounded_q <= 1'b1;
                    lock_cnt_q <= {LW{1'b0}};
                  end
                end else begin
                  piece_y_q <= test_y;
                  grounded_q <= 1'b0;
                end
              end
            endcase
          end else if (!pause) begin
            if (drop_q || (lock_due && !hard_drop)) begin
              // Hard drop: one row per check. Lock delay over: check the floor again.
              act_q <= ACT_DOWN;
              test_y <= piece_y_q + 5'd1;
              chk_q <= 2'd1;
            end else if (hard_drop) begin
              drop_q <= 1'b1;
            end else if (bomb_req && !bomb_mode_q) begin
              bomb_mode_q <= 1'b1;
              piece_x_q <= piece_x_q + bomb_sx;
              piece_y_q <= piece_y_q + bomb_sy;
            end else if (rotate && !bomb_mode_q) begin
              act_q <= ACT_ROT;
              test_rot <= piece_rot_q + 2'd1;
              test_x <= piece_x_q;                // kick 0 = (0, 0)
              test_y <= piece_y_q;
              kick_q <= 3'd0;
              chk_q <= 2'd1;
            end else if (move_left_eff && !move_right_eff) begin
              act_q <= ACT_LEFT;
              test_x <= piece_x_q - 5'd1;
              chk_q <= 2'd1;
            end else if (move_right_eff && !move_left_eff) begin
              act_q <= ACT_RIGHT;
              test_x <= piece_x_q + 5'd1;
              chk_q <= 2'd1;
            end else if (tick_fall) begin
              act_q <= ACT_DOWN;
              test_y <= piece_y_q + 5'd1;
              chk_q <= 2'd1;
            end
          end
        end

        `S_LOCK: begin
          if (lock_cell_q == 2'd3) begin
            piece_locked_q <= 1'b1;
            start_clear_q <= 1'b1;
            lock_cell_q <= 2'd0;
            bomb_return_q <= 1'b0;
            state_q <= `S_CLEAR;
          end else begin
            lock_cell_q <= lock_cell_q + 2'd1;
          end
        end

        `S_CLEAR: begin
          if (clear_done) begin
            if (bomb_return_q) begin
              bomb_return_q <= 1'b0;
              respawn_q <= 1'b1;
              spawn_stage_q <= 2'd0;
              state_q <= `S_SPAWN;
            end else begin
              state_q <= `S_SPAWN;
            end
          end
        end

        `S_BOMB: begin
          if (bomb_cell_valid && bomb_cell_occupied)
            bomb_cell_removed <= 1'b1;
          if (bomb_cell_q == 4'd8) begin
            bomb_done_q <= 1'b1;
            start_clear_q <= 1'b1;
            state_q <= `S_CLEAR;
          end else begin
            bomb_cell_q <= bomb_cell_q + 4'd1;
          end
        end

        `S_GAME_OVER: begin
          // The synchronous reset is the only way to leave game over.
        end

        default: state_q <= `S_START_MENU;
      endcase
    end
  end

endmodule

`default_nettype wire
