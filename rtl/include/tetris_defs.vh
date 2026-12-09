// tetris_defs.vh — shared constants. Changing a value = interface change (see docs/INTERFACES.md).
`ifndef TETRIS_DEFS_VH
`define TETRIS_DEFS_VH
`define BOARD_W      10
`define BOARD_H      20
`define CELL_BITS    3
// piece types (0 = empty)
`define P_EMPTY 3'd0
`define P_I     3'd1
`define P_O     3'd2
`define P_T     3'd3
`define P_S     3'd4
`define P_Z     3'd5
`define P_J     3'd6
`define P_L     3'd7
// game states (game_fsm.game_state)
`define S_RESET     3'd0
`define S_SPAWN     3'd1
`define S_FALL      3'd2
`define S_LOCK      3'd3
`define S_CLEAR     3'd4
`define S_GAME_OVER 3'd5
`define S_BOMB      3'd6
`define S_START_MENU 3'd7           // Reset enters the menu; rotate/start press begins play.
// button bit order in btn_raw (board buttons)
`define BTN_L 0
`define BTN_R 1
`define BTN_U 2
`define BTN_D 3
`define BTN_C 4
// host key bit order in host_keys (docs/input-controller.md section 4)
`define KEY_LEFT      0
`define KEY_RIGHT     1
`define KEY_ROTATE    2
`define KEY_SOFT_DROP 3
`define KEY_BOMB      4
`define KEY_FREEZE    5
`define KEY_UP        6   // extra-key byte (#113): menus move up
`define KEY_HARD      7   // extra-key byte bit 1 (#113 round B): hard drop
`define KEY_SELECT    8   // extra-key byte bit 2 (#113 round B): menu select (Space)
// timing
`define CLKS_PER_SECOND      100000000
`define DEMO_CLKS_PER_SECOND 25000000   // SW2 makes each game-second tick take 0.25 real seconds.
// Power-ups.
`define LINES_PER_CHARGE 5              // Award one charge for each five lines cleared.
`define BOMB_SIZE        3              // Bomb removes a 3x3 area centered on the 4x4 piece-box center.
`define FREEZE_LEN_S     5              // Freeze stops automatic fall for five game-seconds.
`define MAX_CHARGES      5              // Cap stored bomb/freeze charges at five.
`define BOMB_SCORE_PER_CELL 1            // Bomb adds one score point for every occupied cell removed.
// Chaos events.
`define CHAOS_PERIOD_S   30             // Start a chaos event every 30 game-seconds while playing.
`define CHAOS_LEN_S      5              // Each chaos effect remains active for five game-seconds.
// CHAOS by level: levels 1-4 use the values above; from CHAOS_LEVEL_MID and CHAOS_LEVEL_HIGH
// the wait gets shorter and the event longer. HARD (SETTINGS) has its own waits.
`define CHAOS_LEVEL_MID       5
`define CHAOS_LEVEL_HIGH      10
`define CHAOS_PERIOD_MID_S    25
`define CHAOS_PERIOD_HIGH_S   20
`define CHAOS_HARD_PERIOD_S       15
`define CHAOS_HARD_PERIOD_MID_S   13
`define CHAOS_HARD_PERIOD_HIGH_S  10
`define CHAOS_LEN_MID_S       6
`define CHAOS_LEN_HIGH_S      7         // chaos_remaining is 3 bits: at most 7
`define CHAOS_REVERSE    1'b0           // rand bit value that selects reversed left/right
`define CHAOS_FAST       1'b1           // rand bit value that selects double falling speed
// Difficulty: level rises once per ten cleared lines; fall speed per level is in timers.v.
`define LINES_PER_LEVEL  10             // Lines needed for each level increase (level starts at 1).
`define COMBO_BONUS_PER_COMBO 50        // Add 50 points times the updated combo count per clearing piece.
`endif
