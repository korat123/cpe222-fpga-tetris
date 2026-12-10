# INTERFACES.md — port contract (source of truth)

Change a port only in the same PR as the RTL change, and tag everyone whose module connects to it.
Input path details (UART protocol, keymap, timeouts): [input-controller.md](input-controller.md).

## Conventions
- One clock `clk` (100 MHz). Slower rates are 1-cycle enables from `timers`:
  `tick_pixel` (25 MHz, never gated), `tick_fall` (gravity), `tick_second` (game seconds).
- Reset `rst`: synchronous, active-high. Only `tetris_top` makes it: `hard_rst` from `CPU_RESETN` (active-low) for I/O, menu_control and the high score; game modules get `rst` = `hard_rst` OR `menu_control.game_rst` (RESTART / MAIN MENU / SW0).
- **pulse** = high for exactly 1 `clk` cycle · **level** = holds its value until it changes.
- Board: x 0–9 (left→right), y 0–19 (top→bottom); `board` bus index = (y*10 + x)*3, 3 bits per cell.
- Piece type 0 = empty, 1–7 = I O T S Z J L. Rotation 0–3 clockwise. Score is BCD (6 digits).
- Rotation uses SRS wall kicks (P5, 2026-12-09): game_fsm tries the 5 clockwise kick offsets of the
  tetris.wiki Guideline tables (I has its own table) and takes the first that does not collide;
  if all 5 collide the rotation is cancelled. Each try takes 2 clocks (at most 10).
- Hard drop and lock delay (#113 round B): a hard drop falls row by row (one check per row, under
  1 µs) and locks at once. Lock delay is built into game_fsm but tetris_top turns it off
  (`LOCK_DELAY_CLKS = 0`, play test 2026-12-09: it slowed soft drop), so a piece locks on the fall
  tick that collides. When on, a piece whose fall collides waits `LOCK_DELAY_CLKS` before it locks;
  each move/rotation that succeeds meanwhile restarts the wait, at most `LOCK_RESETS` (15) times per
  piece; falls while grounded do not restart it; pause stops it.
- Board button bit order {C, D, U, R, L} = [4:0]. Host key bit order {SELECT, HARD, UP, FREEZE, BOMB, SOFT_DROP, ROTATE, RIGHT, LEFT} = [8:0] (UP, HARD and SELECT from the extra-key byte, #113).
- Constants live in `rtl/include/tetris_defs.vh`.
- **Only `game_fsm` changes the board** (`board_we`, `board_shift_en`). `line_clear`, `powerup_controller`
  and `chaos_controller` only send requests/status.
- **Pause (SW15)** is a level from `button_control`. It gates game enables only (`tick_fall`, `tick_second`,
  so also the chaos and freeze timers) — never `clk`, `tick_pixel` or VGA. See ARCHITECTURE.md.

## Gameplay rules (decided)
- Reset enters `S_START_MENU`; press rotate/start (BTNU or host rotate) to begin. The first piece
  appears only after that press; the menu shows an empty board (no active or next piece). The existing `rotate` input is interpreted as start while in the menu.
- A clearing piece advances the combo and adds `50 × combo` points to its normal line-clear score.
  A locked piece that clears no line resets combo to zero.
- Level is `START LEVEL + floor(total_lines / 10)`, capped at 15 (START LEVEL 1-10 in SETTINGS, default 1). Fall speed follows the guideline curve
  `(0.8 − (L−1)·0.007)^(L−1)` s per row: 1000, 793, 618, 473, 355, 262, 190, 135, 94, 64, 43, 28,
  18, 11, 7 ms for levels 1–15. Soft drop falls every 50 ms (or the level period if faster).
- SW2 demo mode (or SETTINGS DEMO TIMER) makes `tick_second` run four times faster (one tick per 25,000,000 clocks).
- SETTINGS (#111, from the main menu): START LEVEL 01-10, RANDOM 7-BAG (default) / LFSR, CHAOS OFF /
  NORMAL (30/25/20 s wait by level) / HARD (15/13/10 s), GHOST ON/OFF, DEMO TIMER OFF/ON, SFX 0-5 and MUSIC 0-5 (default 3 each, #113:
  laptop volumes; changing MUSIC plays a 3 s preview of the normal song),
  COLOURS NORMAL / CB. Kept through RESTART, MAIN MENU and SW0; CPU_RESET restores the defaults.
- LED15 reports host link. LED[3:0] show charge count, LED4 freeze active, LED5 chaos active;
  LED[14:6] are reserved low.
- BOMB (board test 2026-12-09): the falling piece turns into a 1-cell bomb at its centre cell
  (box cell (1,1); an upright I uses (2,1), rot 2 I (1,2)). The player moves it left/right and
  soft-drops it; rotate does nothing. When it cannot fall any more it explodes: the 3×3 centre is
  the cell it landed on, i.e. the cell below the bomb (or the bomb's own cell on the floor), clipped
  at board edges. The P5 bomb ghost outlines the same 3×3 (centre `ghost_y + 1`, or row 19). Then the same
  piece respawns at the spawn point (rot 0, NEXT unchanged; blocked spawn = game over).
  `bomb_done` pulses when the blast ends, so a second BOMB press while the bomb falls is ignored
  and spends nothing. After bomb writes, run line clear again. Only full
  rows are removed; a row the explosion empties is not collapsed (line_clear is unchanged).
  Full rows cleared in this pass score the normal 100/300/500/800, but the pass neither advances
  nor resets combo. score_combo tells it apart because its `clear_done` does not follow a
  `piece_locked`. Award one score point per occupied cell removed (decided in #16).
  Charge storage is capped at five.
- Bomb and freeze can be requested during chaos. If freeze and double-speed chaos overlap, freeze
  suppresses automatic fall until freeze expires; chaos state/timer continues normally.

## `timers` — `rtl/common/timers.v` — owner: Teerawit

Top-level FREEZE integration passes `freeze_active && !soft_drop` to the timer:
gravity is stopped, but held soft drop still requests manual falling. The FSM's
fall enable is also masked with `!pause && (!freeze_active || soft_drop)` so a
registered tick cannot leak through on activation or soft-drop release. Game
timers stop outside play; pixel timing remains active. `tick_second` is masked
with `!pause` at the power-up controller to discard an already registered tick.

| Parameter | Default | Meaning |
|---|---:|---|
| `PIXEL_PERIOD_CLKS` | 4 | clocks between `tick_pixel` pulses |
| `SECOND_PERIOD_CLKS` | `CLKS_PER_SECOND` | clocks per game second outside demo mode |
| `DEMO_PERIOD_CLKS` | `DEMO_CLKS_PER_SECOND` | clocks per game second in demo mode |
| `FALL_BASE_CLKS` | 100,000,000 | fall interval at level 1 (1 s) without soft drop or chaos |
| `SOFT_DROP_CLKS` | `FALL_BASE_CLKS / 20` | fall interval while soft drop is held (50 ms) |

The level interval is `FALL_BASE_CLKS / 1000 × table[level]` with the per-mille table above (level 0
is treated as level 1). Soft drop uses `min(level interval, SOFT_DROP_CLKS)`. `chaos_fast` halves the
resulting interval but not below `SOFT_DROP_CLKS`; an interval already shorter than that is kept
(level 9 → 50 ms, level 12 stays 28 ms). The interval is clamped to at least one clock.

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | [3:0] | `level` | level 1-15 from score_combo (sets fall speed) |
| input | 1 | `soft_drop` | level: soft drop held -> faster tick_fall |
| input | 1 | `freeze_active` | level: from powerup_controller -> no tick_fall |
| input | 1 | `chaos_fast` | level: from chaos_controller -> tick_fall twice as often |
| input | 1 | `pause` | level: SW15 paused -> no tick_fall, no tick_second |
| input | 1 | `demo_mode` | level: SW2 -> tick_second every DEMO_CLKS_PER_SECOND (25,000,000 clocks in demo mode) |
| output | 1 | `tick_pixel` | 1-cycle pulse every 4 clocks (25 MHz); never gated |
| output | 1 | `tick_fall` | 1-cycle pulse: one gravity step |
| output | 1 | `tick_second` | 1-cycle pulse every game second; off while paused |

## `button_control` — `rtl/io/button_control.v` — owner: Korat

| Parameter | Default | Meaning |
|---|---|---|
| `REPEAT_DELAY_CLKS` | 20_000_000 | hold time before L/R auto-repeat (200 ms) |
| `REPEAT_RATE_CLKS` | 8_000_000 | L/R auto-repeat period (80 ms) |
| `DEBOUNCE_CLKS` | 1_000_000 | board button / switch must be stable this long (10 ms) |
| `HOLD_CLKS` | 40_000_000 | BTNC held this long uses the selected power-up; a shorter tap swaps it (400 ms) |

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | [4:0] | `btn_raw` | raw board buttons {C,D,U,R,L}, asynchronous |
| input | 1 | `sw_pause` | raw SW15: 1 = paused |
| input | 1 | `sw_demo` | raw SW2: 1 = demo timer |
| input | [8:0] | `host_keys` | from host_input, level {SELECT,HARD,UP,FREEZE,BOMB,SOFT_DROP,ROTATE,RIGHT,LEFT} |
| input | 1 | `link_ok` | from host_input: 1 = laptop connected; host_keys are ignored while 0 |
| output | 1 | `move_left` | 1-cycle pulse per press + auto-repeat; none while L and R both held |
| output | 1 | `move_right` | 1-cycle pulse per press + auto-repeat; none while L and R both held |
| output | 1 | `rotate` | 1-cycle pulse per press, no repeat; starts from `S_START_MENU`, rotates while playing |
| output | 1 | `soft_drop` | level: board BTND OR host SOFT_DROP, debounced |
| output | 1 | `use_bomb` | 1-cycle pulse: host BOMB, or BTNC held `HOLD_CLKS` (400 ms) while BOMB is selected |
| output | 1 | `use_freeze` | 1-cycle pulse: host FREEZE, or BTNC held `HOLD_CLKS` while FREEZE is selected |
| output | 1 | `pause_level` | level: synchronized SW15 (1 = paused) |
| output | 1 | `select_level` | level: BTNC selection 0 = bomb, 1 = freeze; a BTNC tap (< `HOLD_CLKS`) swaps it; reset = bomb |
| output | 1 | `demo_level` | level: synchronized SW2 (to timers) |
| output | 1 | `up_level` | level (#113): board BTNU OR host UP, for the menus (move up). BTNU still rotates; `up_level` rises before that rotate pulse |
| output | 1 | `confirm` | 1-cycle pulse (#113): BTNC tap (released before `HOLD_CLKS`) = menu select; tetris_top passes it only on the menu / game over screens |
| output | 1 | `hard_drop` | 1-cycle pulse (#113 round B): host HARD pressed (Space or pad B; no board button); tetris_top sends it to game_fsm |
| output | 1 | `host_select` | 1-cycle pulse (#113 round B): host SELECT pressed (Space only); tetris_top passes it to `select` only on the menu / game over screens |

## `uart_rx` — `rtl/io/uart_rx.v` — owner: Korat

| Parameter | Default | Meaning |
|---|---|---|
| `CLKS_PER_BIT` | 868 | 100 MHz / 115200 baud |

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | 1 | `rx` | UART line from the USB-UART bridge (idle 1), asynchronous |
| output | [7:0] | `rx_data` | received byte, valid when rx_valid = 1 |
| output | 1 | `rx_valid` | 1-cycle pulse per byte with a good stop bit |
| output | 1 | `rx_error` | 1-cycle pulse: bad stop bit, byte dropped |

## `host_input` — `rtl/io/host_input.v` — owner: Korat

Key byte `10` + 6 keys; extra-key byte `11` + {reserved[2:0], SELECT, HARD, UP} (#113). Each byte type changes only
its own keys. Only key bytes keep the link up; the timeout releases every key, the extra keys too.

| Parameter | Default | Meaning |
|---|---|---|
| `TIMEOUT_CLKS` | 25_000_000 | 250 ms without a valid byte -> release all keys |

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | [7:0] | `rx_data` | from uart_rx |
| input | 1 | `rx_valid` | 1-cycle pulse from uart_rx |
| output | [8:0] | `host_keys` | level {SELECT,HARD,UP,FREEZE,BOMB,SOFT_DROP,ROTATE,RIGHT,LEFT}; 0 after reset/timeout |
| output | 1 | `link_ok` | level: 1 = valid byte (header 10) within TIMEOUT_CLKS |

## `uart_tx` — `rtl/io/uart_tx.v` — owner: Korat

| Parameter | Default | Meaning |
|---|---|---|
| `CLKS_PER_BIT` | 868 | 100 MHz / 115200 baud |

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | [7:0] | `tx_data` | byte to send, captured when `tx_start` = 1 and not busy |
| input | 1 | `tx_start` | 1-cycle pulse: send `tx_data` (ignored while busy) |
| output | 1 | `tx` | UART line to the USB-UART bridge (8N1, LSB first, idle 1) |
| output | 1 | `busy` | 1 from the clock after `tx_start` until the stop bit ends |

## `host_status` — `rtl/io/host_status.v` — owner: Korat

Game status for the laptop bridge (sound). Byte type by the top two bits (protocol v2):

- `00` + `kind[2:0]` + `arg[2:0]`: event, sent as soon as the line is free. Each kind has its own
  pending bit (none is lost); order when several wait: game over, UI, explode, clear, level up, bomb start, freeze, lock.
  kind 0 lock without a clear · 1 line clear (arg = combo after the clear, 7 = 7 or more) · 2 bomb start ·
  3 bomb explodes · 4 FREEZE starts · 5 level up (only upwards, only while playing) · 6 game over ·
  7 UI sound: arg 0 pause, 1 resume (edges of `paused` while playing), 2 menu move, 3 menu select.
- `01` + `{bomb, chaos, paused, over, menu, playing}`, `11` + `{freeze, time[4:0]}` (time =
  `chaos_remaining` while chaos runs, else `chaos_countdown`) and `10` + `{music[2:0], sfx[2:0]}` (#113,
  SETTINGS volumes 0-5; the bridge plays effects at sfx/5 and music at music/5): one every `PERIOD_CLKS`, in this order.

| Parameter | Default | Meaning |
|---|---|---|
| `PERIOD_CLKS` | 2_500_000 | 25 ms between status bytes |

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | 1 | `line_clear` | 1-cycle pulse: a piece cleared rows (`clear_done && lock_pending_q && lines_cleared != 0`; the post-bomb scan is not sent) |
| input | 1 | `lock` | 1-cycle pulse: a piece locked and cleared nothing (`clear_done && lock_pending_q && lines_cleared == 0`) |
| input | 1 | `explode` | 1-cycle pulse: a bomb went off (`bomb_done`) |
| input | 1 | `menu_move` | 1-cycle pulse: the highlighted option moved (main menu / game over); 0 until the menu exists |
| input | 1 | `menu_select` | 1-cycle pulse: an option was confirmed; 0 until the menu exists |
| input | [3:0] | `combo` | from score_combo, read when the clear byte is sent (updated one clock after `clear_done`) |
| input | [3:0] | `level` | from score_combo; a rise while playing sends level up |
| input | 1 | `bomb` | level: bomb is being steered (`bomb_active`); rising edge sends bomb start |
| input | 1 | `freeze` | level: `freeze_active`; rising edge sends FREEZE start |
| input | 1 | `chaos` | level: `chaos_reverse \| chaos_fast` |
| input | 1 | `paused` | level: SW15 pause; its edges while playing send the UI pause/resume events |
| input | 1 | `over` | level: game over; rising edge sends game over |
| input | 1 | `menu` | level: start menu |
| input | 1 | `playing` | level: a game is running |
| input | [4:0] | `chaos_countdown` | seconds until the next chaos event |
| input | [2:0] | `chaos_remaining` | seconds left in the active chaos event |
| input | [2:0] | `sfx` | from menu_control `set_sfx` (#113): SETTINGS SFX 0-5 |
| input | [2:0] | `music` | from menu_control `set_music` (#113): SETTINGS MUSIC 0-5 |
| input | 1 | `tx_busy` | from uart_tx |
| output | [7:0] | `tx_data` | byte for uart_tx, valid with `tx_start` |
| output | 1 | `tx_start` | 1-cycle pulse to uart_tx |

## `seven_segment` — `rtl/io/seven_segment.v` — owner: Pholawath

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | [23:0] | `score_bcd` | 6 BCD digits |
| output | [7:0] | `an` | digit enables, active-low |
| output | [6:0] | `seg` | segments g..a, active-low |

## `vga_sync` — `rtl/video/vga_sync.v` — owner: Nassasi

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | 1 | `tick_pixel` | 25 MHz enable from timers |
| output | 1 | `hsync` | active-low |
| output | 1 | `vsync` | active-low |
| output | 1 | `video_on` | 1 inside 640x480 |
| output | [9:0] | `pixel_x` | 0-799 |
| output | [9:0] | `pixel_y` | 0-524 |

## `vga_renderer` — `rtl/video/vga_renderer.v` — owner: Nassasi

| Parameter | Default | Meaning |
|---|---|---|
| `FLASH_CLKS` | 25_000_000 | clocks of white flash after a bomb blast (0.25 s) |
| `WARN_EN` | 1 | #112: CHAOS 3-2-1, FREEZE ending blink (16 frames on / 16 off, ~1.9 Hz) and DANGER (0 = none of them) |
| `MENU_BG_EN` | 1 | #112: dim pieces (25 %, 16 px cells) falling 1 px every 2 frames behind the main menu (not SETTINGS / QUIT) |
| `CLEAR_BURST` | 0 | #60 round 2: 1 = line-clear burst on the `anim_rows` screen rows (white at steps 0-1, then 4×4 px white/gold sparkles that thin out), frame glow at steps 0-5 (gold for 4 lines, cyan for 2-3) and screen shake (whole picture ±4 / ±2 / ±1 px for 4 / 2-3 / 1 lines, smaller each step, none while paused); 0 = middle-out wipe |

Play HUD layout H1 (#112, mockup round 5; text rows are 16 px, big rows 32 px):

| Side | Row (y) | Content |
|---|---|---|
| top | 1 (16) | `SCORE 012450`, centred on x 320 |
| left, centred on x 112 | 4 / 5 / 6 (64 / 80 / 96) | `POWER` / 5 charge slots / `READY` (or `CLEAR 5 LINES` with no charge) |
| left | 8 / 9 / 10 (128 / 144 / 160) | `>BOMB X` / `FREEZE Y` (NO CHARGE box over them) / `FREEZE 4 S` while it runs |
| left | 12, big 7, bar (192, 224, 262) | `CHAOS IN` + big seconds + bar; `CHAOS REVERSE` / `CHAOS FAST` in orange during an event; `CHAOS OFF` when set off; nothing at game over |
| left | big 9 + rows 18-25 (288-415) | line-clear banner (`banner_on`) |
| left | 25 / 26 / 27 (400-447) | controller hints `A ROTATE` / `B HARD DROP` / `D-PAD MOVE`, hidden under a banner |
| right, centred on x 528 | 4 (64), box x 496..559 y 88..151 | `NEXT` and the next piece |
| right | 12/13, 15/16, 18/19, 21/22 | `LEVEL` 04, `LINES` 030, `COMBO` 03, `HIGH` 031200 (label dim, value white) |

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | [9:0] | `pixel_x` | from vga_sync |
| input | [9:0] | `pixel_y` | from vga_sync |
| input | 1 | `video_on` | from vga_sync |
| input | [599:0] | `board` | 200 cells x 3 bits, index y*10+x |
| input | [2:0] | `piece_type` | active piece |
| input | [2:0] | `next_type` | next-piece preview |
| input | [1:0] | `piece_rot` |  |
| input | [4:0] | `piece_x` | signed box x (-2..9); sign-extend before adding dx |
| input | [4:0] | `piece_y` |  |
| input | [23:0] | `score_bcd` |  |
| input | [3:0] | `level` |  |
| input | [7:0] | `lines` | total cleared lines from score_combo (shown as 3 digits, #90) |
| input | [3:0] | `combo` | from score_combo |
| input | [2:0] | `game_state` | S_* from tetris_defs.vh: `S_START_MENU` = full-screen main menu (title, HIGH, START GAME / QUIT, hints, no board); `S_GAME_OVER` = GAME OVER box the width of the board frame (x 218..421, y 110..335) with `SCORE 012350`, `HIGH 031200` (or NEW RECORD), a gap, RESTART / MAIN MENU. Centred text has its ink centred on x 320 (#110) |
| input | [3:0] | `charges` | power-up charges |
| input | 1 | `select_level` | BTNC selection: 0 = bomb, 1 = freeze |
| input | 1 | `freeze_active` | FREEZE theme: ice-blue empty cells, white-blue frames, frost on the board edge, falling snow on empty cells |
| input | [2:0] | `freeze_remaining` | seconds |
| input | 1 | `chaos_reverse` | active chaos effect; with `chaos_fast` turns on the fire theme (red → orange bands, orange frames) |
| input | 1 | `chaos_fast` | active chaos effect |
| input | [4:0] | `chaos_countdown` | seconds until next chaos event: big `12 S` (4×, y 224, centred on x 112) under CHAOS IN, white; 3-2-1 (`WARN_EN`): pink, with pink board/NEXT frame; bar x 36..187, y 262..267 shows the part of the wait still to go (full at each new wait) |
| input | [2:0] | `chaos_remaining` | seconds left in active chaos event: label `CHAOS REVERSE` / `CHAOS FAST` and big seconds in orange, the bar shows the part of the event still to go |
| input | 1 | `paused` | show the PAUSED box (SW15 RESUME) |
| input | 1 | `bomb_active` | draw a rainbow bomb at (`piece_x`, `piece_y`) instead of the piece |
| input | 1 | `bomb_blast` | 1-cycle pulse (game_fsm `bomb_done`): flash the 3×3 around (`piece_x`, `piece_y`) white for `FLASH_CLKS` |
| input | [1:0] | `menu_sel` | from menu_control: menu arrow on START GAME (0, text row 15) / SETTINGS (1, row 17) / QUIT (2, row 19); game over RESTART (0) / MAIN MENU (1) |
| input | 1 | `banner_on` | from juice_events (#112): line-clear banner left of the board, never over it (play only): big DOUBLE/TRIPLE/TETRIS (4×, y 288, x 22..213, gold), then lines centred on x 112 with no gaps — `+points` (white), `COMBO Xn` (pink), `LEVEL UP nn` (gold), only those present — from text row 21 under a big word, else row 18 |
| input | [1:0] | `banner_big` | 0 no big word, 1 DOUBLE, 2 TRIPLE, 3 TETRIS |
| input | [15:0] | `banner_pts` | points of the clear, 4 BCD digits (leading zero not drawn) |
| input | [3:0] | `banner_combo` | combo to show, 0 = no COMBO line |
| input | [3:0] | `banner_level` | new level to show, 0 = no LEVEL UP line |
| input | 1 | `settings` | from menu_control (#111): SETTINGS screen instead of the menu: SETTINGS title (4×, y 32), rows 0-8 on text rows 6, 8 … 22 (label from x 131, value right-aligned to x 512, selected row white/gold with `>` and a 12'h124 bar x 120..519), hints on row 25 (`UP/DOWN ROW  A/ENTER CHANGE`, #113), help line for the selected row on row 27 |
| input | [3:0] | `set_row` | from menu_control: selected SETTINGS row 0-8 (#113: 4 bits) |
| input | [3:0] | `set_level` | from menu_control: START LEVEL value shown (01-10) |
| input | 1 | `set_bag` | from menu_control: RANDOM value shown (7-BAG / LFSR) |
| input | [1:0] | `set_chaos` | from menu_control: CHAOS value shown (OFF / NORMAL / HARD); OFF also replaces the play CHAOS group with the label `CHAOS OFF` |
| input | 1 | `set_ghost` | from menu_control: GHOST value shown (the ghost itself is gated in tetris_top) |
| input | 1 | `set_demo` | from menu_control: DEMO TIMER value shown |
| input | [2:0] | `set_sfx` | from menu_control (#113): SFX value shown as 5 squares |
| input | [2:0] | `set_music` | from menu_control (#113): MUSIC value shown as 5 squares |
| input | 1 | `set_cb` | from menu_control: COLOURS CB = Okabe-Ito piece colours (I 5be, O fe4, T c7a, S 0a7, Z d50, J 07b, L e90) for the board, ghost and NEXT |
| input | [23:0] | `high_bcd` | from menu_control: HIGH line on the main menu, the game over screen and the play HUD (right, row 22) |
| input | 1 | `new_record` | from menu_control: the game over HIGH line becomes NEW RECORD in yellow |
| input | [4:0] | `ghost_y` | from ghost_piece: box top where the piece lands; drawn as a 2 px outline in the piece colour on empty cells (bomb: red outline on the 3×3 it would clear, over locked cells too), only in `S_FALL` |
| input | 1 | `ghost_valid` | from ghost_piece: 1 = draw the ghost (0 when `GHOST_EN` = 0) |
| input | [19:0] | `anim_rows` | from clear_anim: bit y = row y is vanishing (wipe) or plays the burst (`CLEAR_BURST`); 0 when `CLEAR_ANIM_EN` = 0 |
| input | [2:0] | `anim_step` | from clear_anim: wipe: at step k the cells with ring < k are drawn empty (ring 0 = columns 4,5 … ring 4 = columns 0,9); burst: see `CLEAR_BURST` |
| input | 1 | `no_charge_show` | from tetris_top (#110): 1 = red NO CHARGE box over BOMB/FREEZE (x 22..195, y 116..153) while playing |
| input | 1 | `quit` | from menu_control (#110): QUIT screen = black with a dim CHAOTETRIS title and PRESS ANY KEY |
| output | [3:0] | `vga_r` | registered; colour of `pixel_x`/`pixel_y` appears 5 clocks later (S0 shake register + 4 stages; 1.25 pixels after HS/VS) |
| output | [3:0] | `vga_g` |  |
| output | [3:0] | `vga_b` |  |

## `board_memory` — `rtl/game/board_memory.v` — owner: Korat

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high; clears the board. Priority each clock: `rst` > `shift_en` > `we` |
| input | 1 | `we` | 1-cycle: write one cell (from game_fsm only); ignored if `wx` > 9 or `wy` > 19, and dropped if `shift_en` is high in the same cycle |
| input | [3:0] | `wx` | 0-9 |
| input | [4:0] | `wy` | 0-19 |
| input | [2:0] | `wdata` | 0 empty, 1-7 piece type |
| input | 1 | `shift_en` | 1-cycle: remove row shift_row, rows above drop, row 0 becomes empty (from game_fsm only); ignored if `shift_row` > 19 |
| input | [4:0] | `shift_row` |  |
| output | [599:0] | `board` | registered, index y*10+x |

## `tetromino` — `rtl/game/tetromino.v` — owner: Korat

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | [2:0] | `piece_type` | 1-7 = I O T S Z J L |
| input | [1:0] | `piece_rot` | 0-3 clockwise |
| output | [15:0] | `cells` | combinational. Cell k = `cells[4k+3:4k]` = {dx[1:0], dy[1:0]}; (dx, dy) = offset from the top-left of the 4x4 piece box = (`piece_x`, `piece_y`), dx right, dy down; cell order has no meaning. SRS shapes: I in 4x4, O fixed, T S Z J L in the top-left 3x3. Type 0 → 0 |

## `collision` — `rtl/game/collision.v` — owner: Korat

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | [4:0] | `test_x` | signed, may be negative |
| input | [4:0] | `test_y` |  |
| input | [15:0] | `cells` | from tetromino |
| input | [599:0] | `board` |  |
| output | 1 | `collide` | combinational: 1 = out of bounds or overlap |

## `lfsr` — `rtl/game/lfsr.v` — owner: Teerawit

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | 1 | `seed_load` | 1-cycle pulse |
| input | [15:0] | `seed` | from free-running counter at start |
| input | 1 | `step` | 1 = advance `piece_type`: 1-cycle pulse per piece game_fsm takes, held high in the start menu |
| output | [2:0] | `piece_type` | always 1-7 |
| output | [1:0] | `rand_bits` | free-running random bits for chaos_controller |

## `piece_bag` — `rtl/game/piece_bag.v` — owner: Korat (#111)

7-bag randomizer: deals the 7 pieces of a bag in a random order, then opens a new bag, so every group of
7 pieces from the start of a game holds all 7 types. The order comes from a counter that runs every clock,
read at each deal. Same contract as lfsr: `piece_type` is the next piece, `step` deals it.

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high (game reset: each game starts a fresh bag) |
| input | 1 | `reroll` | 1 while the start menu waits (tetris_top: `S_START_MENU` and no start pulse): the first piece keeps changing, the bag is refilled, `step` is ignored |
| input | 1 | `step` | game_fsm `lfsr_step`: deal `piece_type` and choose the next one |
| output | [2:0] | `piece_type` | always 1-7 |

## `chaos_controller` — `rtl/game/chaos_controller.v` — owner: Teerawit

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high; tetris_top also holds it in the main menu, so the first wait uses the SETTINGS chosen there |
| input | 1 | `tick_second` | from timers (already off while paused) |
| input | 1 | `playing` | level from game_fsm: count only while a game runs |
| input | [1:0] | `rand_bits` | from lfsr; picks the event |
| input | 1 | `chaos_en` | SETTINGS CHAOS (#111): 0 = OFF, no events (timers hold) |
| input | 1 | `chaos_hard` | SETTINGS CHAOS HARD: shorter waits (table below); read at each reload |
| input | [3:0] | `level` | from score_combo: picks the wait and length (table below); read at each reload |
| output | 1 | `chaos_reverse` | level: left/right swapped (used by game_fsm) |
| output | 1 | `chaos_fast` | level: double fall speed (used by timers) |
| output | [4:0] | `chaos_countdown` | seconds until the next event (UI); holds while an event runs |
| output | [2:0] | `chaos_remaining` | seconds left in the active event, 0 = none (UI) |

CHAOS by level (constants in `tetris_defs.vh`):

| level | NORMAL wait | HARD wait | event length |
|---|---|---|---|
| 1–4 | 30 s | 15 s | 5 s |
| 5–9 | 25 s | 13 s | 6 s |
| 10–15 | 20 s | 10 s | 7 s |

The wait counts only while no event runs (play test 2026-12-09): it is loaded one clock after
`rst` and again when an event ends, and holds during the event, so CHAOS IN shows the full wait
after each event. The length is read when an event starts. A level up mid-wait changes the next
event, not the running countdown. The first load waits one clock after `rst` because score_combo
resets `level` in the same clock.

## `powerup_controller` — `rtl/game/powerup_controller.v` — owner: Pornnapat

Controller ordering (no port changes):
- `rst` clears all state synchronously. `playing=0` clears charges, partial-line
  credit, pending bomb and freeze state for the next game.
- `clear_done` credits lines and `bomb_done` acknowledges a pending bomb even
  during pause, since an in-flight LOCK/CLEAR/BOMB operation may finish then.
- Credit precedes spending on the same clock. Whole awards above MAX_CHARGES
  are discarded; the remainder below LINES_PER_CHARGE is retained.
- Pause ignores action pulses and holds freeze time. Requests are not queued.
- An eligible BOMB has priority over FREEZE on the same clock. A pending bomb
  or active freeze cannot spend again or extend itself; an ignored busy request
  does not prevent the other eligible power-up. Bomb and freeze may coexist.
- FREEZE starts at FREEZE_LEN_S and expires on the fifth subsequent
  `tick_second`; a tick on the activation edge does not shorten it. These are
  shared game-second ticks, not a separate wall-clock timer.
- `no_charge` is asserted for a rejected eligible action pulse, then cleared
  on the next clock unless another rejected action arrives.

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | 1 | `tick_second` | from timers (already off while paused) |
| input | 1 | `playing` | level from game_fsm |
| input | 1 | `pause` | level: ignore use_bomb/use_freeze while paused (not queued) |
| input | 1 | `clear_done` | 1-cycle pulse from line_clear |
| input | [2:0] | `lines_cleared` | 0-4, valid with clear_done |
| input | 1 | `use_bomb` | 1-cycle pulse from button_control |
| input | 1 | `use_freeze` | 1-cycle pulse from button_control |
| input | 1 | `bomb_done` | 1-cycle pulse from game_fsm: bomb finished |
| output | [3:0] | `charges` | 0-MAX_CHARGES (5); +1 per LINES_PER_CHARGE (5) lines |
| output | 1 | `bomb_req` | level: held until bomb_done |
| output | 1 | `freeze_active` | level: FREEZE_LEN_S seconds |
| output | [2:0] | `freeze_remaining` | seconds left (UI) |
| output | 1 | `no_charge` | 1-cycle pulse: request with 0 charges; tetris_top holds it as the NO CHARGE message |

## `game_fsm` — `rtl/game/game_fsm.v` — owner: Teerawit

| Parameter | Default | Meaning |
|---|---|---|
| `LOCK_DELAY_CLKS` | 50_000_000 | lock delay, 0.5 s (#113 round B); 0 = lock as soon as a fall collides |
| `LOCK_RESETS` | 15 | moves/rotations that may restart the lock delay, per piece |

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | 1 | `move_left` | 1-cycle pulse from button_control |
| input | 1 | `move_right` | 1-cycle pulse from button_control |
| input | 1 | `rotate` | 1-cycle pulse from button_control; starts game in `S_START_MENU`, rotates active piece otherwise |
| input | 1 | `hard_drop` | 1-cycle pulse (#113 round B): in FALL drop the piece (or bomb) to the floor and lock at once; ignored elsewhere |
| input | 1 | `pause` | level: in FALL ignore actions and hold the piece |
| input | 1 | `chaos_reverse` | level: swap move_left/move_right |
| input | 1 | `tick_fall` | 1-cycle pulse from timers |
| input | 1 | `collide` | from collision for test_x/test_y/test_rot; registered inside game_fsm and used one clock later (a move/rotate/fall is decided 2 clocks after its pulse, #34) |
| input | [2:0] | `new_type` | next piece from lfsr or piece_bag (SETTINGS RANDOM, chosen in tetris_top) |
| input | 1 | `bomb_req` | level from powerup_controller; served at a safe point in FALL |
| input | 1 | `clear_shift_req` | 1-cycle pulse from line_clear |
| input | [4:0] | `clear_shift_row` | row to remove, valid with clear_shift_req |
| input | 1 | `clear_done` | 1-cycle pulse from line_clear |
| input | [599:0] | `board` | current board bus from board_memory; used to detect occupied bomb cells before their writes |
| output | [2:0] | `game_state` | S_RESET S_START_MENU S_SPAWN S_FALL S_LOCK S_CLEAR S_GAME_OVER S_BOMB |
| output | 1 | `playing` | level: game has started (not RESET / START_MENU / GAME_OVER) |
| output | [2:0] | `piece_type` | 0 (none) in `S_START_MENU`; 1-7 once play starts |
| output | [2:0] | `next_type` | 0 (none) in `S_START_MENU`; 1-7 after the first spawn |
| output | [1:0] | `piece_rot` |  |
| output | [4:0] | `piece_x` | signed x of the 4x4 box, -2..9: O and vertical pieces have empty left columns, so the box hangs left of the board to touch the wall |
| output | [4:0] | `piece_y` |  |
| output | [4:0] | `test_x` | registered; signed, to collision (follows piece_x outside a move check) |
| output | [4:0] | `test_y` | registered; to collision |
| output | [1:0] | `test_rot` | registered; to tetromino (test copy) |
| output | 1 | `board_we` | 1-cycle: write one cell (lock = piece type, bomb = 0) |
| output | [3:0] | `board_wx` |  |
| output | [4:0] | `board_wy` |  |
| output | [2:0] | `board_wdata` |  |
| output | 1 | `board_shift_en` | 1-cycle: remove board_shift_row |
| output | [4:0] | `board_shift_row` |  |
| output | 1 | `start_clear` | 1-cycle pulse to line_clear |
| output | 1 | `piece_locked` | 1-cycle pulse per locked piece (score_combo) |
| output | 1 | `bomb_done` | 1-cycle pulse to powerup_controller |
| output | 1 | `bomb_cell_removed` | 1-cycle pulse for each occupied in-board cell cleared by the bomb; connect to score_combo |
| output | 1 | `lfsr_step` | 1-cycle pulse right after each piece is taken from `new_type` (none for a bomb respawn, #111), so piece_bag deals one piece per pulse; held high in `S_START_MENU` so the first piece depends on when start is pressed (#25) |
| output | 1 | `bomb_active` | level: the active piece is a 1-cell bomb at (`piece_x`, `piece_y`); `tetris_top` gives `collision` a single cell meanwhile; `piece_type` keeps the piece that respawns |

## `line_clear` — `rtl/game/line_clear.v` — owner: Korat

| Parameter | Default | Meaning |
|---|---|---|
| `SHIFT_WAIT_CLKS` | 2 | clocks to wait after `shift_req` before checking the same row again (min 1) |

Contract with `game_fsm`: forward `shift_req`/`shift_row` to `board_memory` as `board_shift_en`/`shift_row`
directly or through at most one register, so the board shows the shift within `SHIFT_WAIT_CLKS` + 1 clocks.
`start` is ignored while `busy`; `done` comes in the cycle `busy` falls.

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | 1 | `start` | 1-cycle pulse from game_fsm |
| input | [599:0] | `board` |  |
| output | 1 | `busy` | level |
| output | 1 | `done` | 1-cycle pulse: finished (clear_done) |
| output | 1 | `shift_req` | 1-cycle pulse: ask game_fsm to remove shift_row |
| output | [4:0] | `shift_row` |  |
| output | [2:0] | `lines_cleared` | 0-4, valid with done |

## `score_combo` — `rtl/game/score_combo.v` — owner: Pholawath

`tetris_top` retains the FSM's early `piece_locked` pulse in `lock_pending_q`
until the row scan completes, then supplies a one-cycle `piece_locked` to this
module **together with `clear_done`**. A post-bomb scan has no pending lock and
therefore leaves combo unchanged. A normal zero-line scan resets combo; a
normal clearing scan increments it. This adapter changes no module ports.

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high |
| input | 1 | `clear_done` | 1-cycle pulse from line_clear; one not preceded by `piece_locked` is the post-bomb pass (scores lines, combo unchanged) |
| input | [2:0] | `lines_cleared` | 0-4, valid with clear_done |
| input | 1 | `piece_locked` | FSM lock indication aligned with `clear_done` by tetris_top; a lock with no clear resets combo |
| input | 1 | `bomb_cell_removed` | 1-cycle pulse from game_fsm for each occupied cell erased by a bomb; adds 1 point, without changing lines or combo |
| input | [3:0] | `start_level` | SETTINGS START LEVEL 1-10 (#111) |
| output | [23:0] | `score_bcd` | 6 BCD digits, updated ~21 clocks after the score changes (serial conversion): +100/300/500/800 per lines cleared + 50×updated combo per clearing piece + 1 per occupied cell erased by a bomb |
| output | [7:0] | `lines` | total cleared lines |
| output | [3:0] | `level` | `start_level` + total_lines/LINES_PER_LEVEL (10), max 15 |
| output | [3:0] | `combo` | consecutive clearing pieces |

## `menu_control` — `rtl/game/menu_control.v` — owner: Korat

Main menu (START GAME / SETTINGS / QUIT), the SETTINGS screen (#111), game over choices (RESTART /
MAIN MENU), QUIT screen-off and the high score. game_fsm is unchanged: it starts on a rotate pulse in `S_START_MENU`; this module decides when
that pulse reaches it, and resets the game modules for RESTART / MAIN MENU / SW0. Each screen opens on
its upper option; down / up move the arrow (wrap), rotate picks; a select while `up` is held is
dropped (the up arrow and BTNU also rotate), so up only moves (#113). RESTART = game reset, then a start pulse
as soon as the FSM is back in the menu. SETTINGS: down / up = next / previous row (wrap), rotate = next
value of the row (wraps); BACK returns to the menu with the arrow on SETTINGS. The settings live in this
module (reset by CPU_RESET only), so RESTART, MAIN MENU and SW0 keep them.

| Parameter | Default | Meaning |
|---|---|---|
| `SETTLE_CLKS` | 64 | clocks after entering game over before `score_bcd` is compared (serial BCD needs ~21) |

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | hard reset (CPU_RESET): clears everything, including the high score |
| input | 1 | `sw_reset` | synchronized SW0 level: game held in reset, back to the menu, high score kept |
| input | [2:0] | `game_state` | from game_fsm |
| input | [23:0] | `score_bcd` | from score_combo |
| input | 1 | `down` | level (button_control `soft_drop`); each new press moves the arrow |
| input | 1 | `up` | level (#113, button_control `up_level`); each new press moves the arrow up; while high, `select` is ignored |
| input | 1 | `select` | `rotate` OR (`confirm` or `host_select` on the menu / game over screens) from button_control |
| input | 1 | `any_key` | pulse: any key pressed (wakes the screen after QUIT, so does a new `up`; does not start a game) |
| output | 1 | `game_rst` | reset for the game modules: 1 clock for RESTART / MAIN MENU, level while SW0 is on |
| output | 1 | `fsm_rotate` | rotate for game_fsm: `select` while playing; one start pulse in the menu |
| output | [1:0] | `menu_sel` | menu: 0 START GAME, 1 SETTINGS, 2 QUIT; game over: 0 RESTART, 1 MAIN MENU |
| output | 1 | `quit` | 1 after QUIT: the renderer shows the QUIT screen; tetris_top turns LEDs and 7-seg off |
| output | [23:0] | `high_bcd` | best score since CPU_RESET (BCD) |
| output | 1 | `new_record` | 1 on the game over screen when this game beat the old high score |
| output | 1 | `menu_move` | 1-clock pulse: arrow moved (host_status UI sound) |
| output | 1 | `menu_select` | 1-clock pulse: option picked (host_status UI sound) |
| output | 1 | `settings` | 1 = SETTINGS screen open (only in the menu) |
| output | [3:0] | `set_row` | SETTINGS row: 0 START LEVEL, 1 RANDOM, 2 CHAOS, 3 GHOST, 4 DEMO TIMER, 5 SFX, 6 MUSIC, 7 COLOURS, 8 BACK |
| output | [3:0] | `set_level` | START LEVEL 1-10 (default 1) → score_combo `start_level` |
| output | 1 | `set_bag` | RANDOM: 1 = 7-BAG (default), 0 = LFSR → tetris_top `new_type` mux |
| output | [1:0] | `set_chaos` | CHAOS: 0 OFF, 1 NORMAL (default), 2 HARD → chaos_controller |
| output | 1 | `set_ghost` | GHOST: 1 = on (default) → gates `ghost_valid` in tetris_top |
| output | 1 | `set_demo` | DEMO TIMER: 1 = on (default 0) → OR-ed with SW2 into timers `demo_mode` |
| output | [2:0] | `set_sfx` | SFX 0-5 (default 3): laptop sound-effect volume, sent by host_status (#113) |
| output | [2:0] | `set_music` | MUSIC 0-5 (default 3): laptop music volume, sent by host_status (#113) |
| output | 1 | `set_cb` | COLOURS: 1 = CB palette (default 0) → vga_renderer |

## `ghost_piece` — `rtl/features/ghost_piece.v` — owner: Korat (optional P5, #58)

Where the falling piece would land. One shared tetromino + collision tests y+1, y+2, … one row every
2 clocks (≤ ~45 clocks a scan); scans repeat, so a board change shows one scan later. A change of the
piece restarts the scan and clears `ghost_valid` until it ends. A bomb is tested as one cell.

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high (game reset) |
| input | [2:0] | `piece_type` | from game_fsm, 0 = none |
| input | [1:0] | `piece_rot` | from game_fsm |
| input | [4:0] | `piece_x` | from game_fsm, signed box x |
| input | [4:0] | `piece_y` | from game_fsm |
| input | 1 | `bomb_active` | from game_fsm: the piece is a 1-cell bomb |
| input | [599:0] | `board` | from board_memory |
| output | [4:0] | `ghost_y` | landing box top, valid with `ghost_valid` |
| output | 1 | `ghost_valid` | 1 = `ghost_y` belongs to the current piece |

## `juice_events` — `rtl/features/juice_events.v` — owner: Korat (optional P5, #112)

Line-clear banner data. A clear shows the banner when it has something to tell: 2-4 lines, a combo of
2 or more (piece clears only), or a level up. Points follow score_combo (100/300/500/800 + 50 × combo
for a piece clear). A new clear replaces the banner and restarts its time.

| Parameter | Default | Meaning |
|---|---|---|
| `BANNER_CLKS` | 150_000_000 | banner time (1.5 s) |

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high (game reset: banner off) |
| input | 1 | `clear_done` | 1-cycle pulse from line_clear |
| input | [2:0] | `lines_cleared` | 0-4, valid with `clear_done` |
| input | 1 | `piece_clear` | tetris_top `lock_pending_q`: 1 = the scan follows a piece lock (has a combo), 0 = post-bomb scan |
| input | [3:0] | `combo` | from score_combo (new value the clock after `clear_done`) |
| input | [3:0] | `level` | from score_combo (new value the clock after `clear_done`) |
| output | 1 | `banner_on` | 1 for `BANNER_CLKS` after a clear worth showing |
| output | [1:0] | `banner_big` | 0 none, 1 DOUBLE, 2 TRIPLE, 3 TETRIS |
| output | [15:0] | `banner_pts` | points of the clear, BCD |
| output | [3:0] | `banner_combo` | combo, 0 = not shown |
| output | [3:0] | `banner_level` | new level, 0 = no level up |

## `clear_anim` — `rtl/features/clear_anim.v` — owner: Korat (optional P5, #60)

Sits between `game_fsm.start_clear` and `line_clear.start`; game_fsm already waits in `S_CLEAR` for
`clear_done`. No full row → `start_out` the next clock (plain lock and bomb are not delayed).
- `HOLD_EN` = 1: holds the line clear while the full rows vanish from the middle out (8 steps).
- `HOLD_EN` = 0 (burst, play test 2026-12-09): `start_out` is always the next clock, so the rows go
  and the next piece comes at once; the full rows are remembered in `anim_rows` and the 8 steps
  play on as an effect while the game continues. A new clear restarts it with its own rows.
The clear sound plays at `clear_done`, when the rows really go.

| Parameter | Default | Meaning |
|---|---|---|
| `STEP_CLKS` | 3_750_000 | clocks per step; 8 steps = 0.3 s |
| `HOLD_EN` | 1 | 1 = hold the clear for the animation, 0 = burst effect over the running game |

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `clk` | 100 MHz system clock |
| input | 1 | `rst` | sync, active-high (game reset) |
| input | 1 | `start_in` | 1-cycle pulse from game_fsm `start_clear` |
| input | [599:0] | `board` | from board_memory |
| input | 1 | `paused` | SW15: the animation holds |
| output | 1 | `start_out` | 1-cycle pulse to `line_clear.start` |
| output | [19:0] | `anim_rows` | bit y = row y is animating |
| output | [2:0] | `anim_step` | 0–7 while animating |

## `tetris_top` — `rtl/top/tetris_top.v` — owner: Pholawath

Only module that touches board pins. Pins come only from Digilent's master XDC (see constraints/README.md).

| Parameter | Default | Meaning |
|---|---|---|
| `GHOST_EN` | 1 | optional P5: ghost piece (0 = not built, `ghost_valid` = 0) |
| `CLEAR_ANIM_EN` | 1 | optional P5: line clear animation (0 = not built, `start_clear` goes straight to line_clear) |
| `CLEAR_BURST` | 1 | #60 round 2: clear_anim `HOLD_EN` = 0 and vga_renderer `CLEAR_BURST` = 1 (0 = the old 0.3 s hold and wipe) |
| `CLEAR_STEP_CLKS` | 1_875_000 | clear_anim `STEP_CLKS` (8 steps = 0.15 s) |
| `NO_CHARGE_CLKS` | 100_000_000 | NO CHARGE message time after a use with 0 charges (1 s, #110) |
| `BAG_EN` | 1 | 7-bag randomizer (#111): 1 = piece_bag built, SETTINGS RANDOM picks it or the LFSR; 0 = LFSR only |
| `JUICE_EN` | 1 | #112: line-clear banner (juice_events) and the renderer warnings (`WARN_EN`); 0 = neither |
| `BANNER_CLKS` | 150_000_000 | juice_events `BANNER_CLKS` |
| `MENU_BG_EN` | 1 | vga_renderer `MENU_BG_EN` (#112) |
| `HARD_DROP_EN` | 1 | #113 round B: host HARD drops the piece; 0 = ignored (Space still selects in menus) |
| `LOCK_DELAY_CLKS` | 0 | game_fsm `LOCK_DELAY_CLKS` (#113 round B); 0 = lock at once (off after play tests), 50_000_000 = 0.5 s |

| Dir | Width | Port | Meaning |
|---|---|---|---|
| input | 1 | `CLK100MHZ` | board clock |
| input | 1 | `CPU_RESETN` | board reset, active-low |
| input | 1 | `BTNC` | use selected power-up (backup input) |
| input | 1 | `BTNU` | rotate (backup input) |
| input | 1 | `BTNL` | move left (backup input) |
| input | 1 | `BTNR` | move right (backup input) |
| input | 1 | `BTND` | soft drop (backup input) |
| input | [15:0] | `SW` | SW0 back to the menu (game reset, high score kept; synchronized in tetris_top) · SW2 demo timer · SW15 pause (SW1 unused) |
| input | 1 | `UART_TXD_IN` | UART laptop → FPGA (115200 8N1), idle 1 |
| output | [15:0] | `LED` | LED15 host link; LED[3:0] charge count; LED4 freeze active; LED5 chaos active; LED[14:6] reserved low; all off after QUIT |
| output | 1 | `CA` | 7-seg segment a, active-low |
| output | 1 | `CB` | segment b |
| output | 1 | `CC` | segment c |
| output | 1 | `CD` | segment d |
| output | 1 | `CE` | segment e |
| output | 1 | `CF` | segment f |
| output | 1 | `CG` | segment g |
| output | 1 | `DP` | decimal point, active-low |
| output | [7:0] | `AN` | digit enables, active-low |
| output | [3:0] | `VGA_R` |  |
| output | [3:0] | `VGA_G` |  |
| output | [3:0] | `VGA_B` |  |
| output | 1 | `VGA_HS` | active-low |
| output | 1 | `VGA_VS` | active-low |
| output | 1 | `UART_RXD_OUT` | UART FPGA → laptop (115200 8N1), game status for sound (host_status), idle 1 |
