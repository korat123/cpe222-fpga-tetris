# Testing

How to run tests, lint and read waveforms: [TOOLS.md](TOOLS.md). Testbench rules, good examples and pitfalls: [tb/README.md](../tb/README.md).
Before opening a PR, try a **mutation test**: break one line of your RTL on purpose and check that your tb fails.

## Results (finished testbenches)
| Module | Testbench | Cases covered | Sim | Board |
|---|---|---|---|---|
| tetromino | tb_tetromino | all 28 type×rotation entries vs expected 4×4 masks · SRS clockwise rule (and 4 turns = start) · 4 distinct cells · 3×3 pieces stay in 3×3 box · type 0 = empty · 7 distinct spawn shapes | pass | pass 2026-12-08 (T7) |
| board_memory | tb_board_memory | reference model compared after every clock · single write appears after 1 edge · 4 corners by raw bit index · overwrite with 0, we = 0 · out-of-range writes ignored · shift bottom/middle/top row, row 0 empty, rows below unchanged · shift_row ≥ 20 ignored · shift beats same-cycle write · bomb-style 3×3 clear at corners (0,19) and (9,0) · reset clears all | pass | pass 2026-12-08 (T7) |
| collision | tb_collision | real tetromino ROM · hand cases: every wall/floor edge fits vs one step out, negative test_x (box hangs left), x = 15 / −16 and y = 31 never wrap, locked cell next to vs under the piece, all 7 non-zero cell values block, cells (0,0) and (9,19), 4-wide hole · exhaustive: 7 pieces × 4 rotations × 32 x × 32 y on an empty board vs reference model · 3000 random boards/positions vs reference model · 6/6 mutations caught | pass | pass 2026-12-08 (T7) |
| line_clear | tb_line_clear | real board_memory, shift forwarded direct and through 1 register · empty board · rows with holes only · 1/2/3/4 rows with partial rows above dropping · non-adjacent rows 19 + 17 · middle row · top row 0 · 5 scattered rows · start again while busy ignored · 25 random boards per forward mode vs reference model (final board, lines_cleared, number of shift_req) · monitor every clock: shift_req/done 1 cycle, shift_req only while busy, done when busy falls, one done per start · reset mid-run · 7/7 mutations caught | pass | pass 2026-12-08 (T7) |
| uart_rx | tb_uart_rx | `send_byte` drives rx bit by bit · 0x80/0x81/0xBF · back-to-back bytes · bad stop bit → rx_error then recovery · glitch < ½ bit ignored · reset mid-byte · rx_valid is 1 cycle | pass | pass 2026-12-08 (T7) |
| host_input | tb_host_input | real uart_rx in front · after reset keys 0 / link 0 · wrong headers dropped · key combos 0x89/0xBF/0x80 · steady heartbeat never times out · link lost while LEFT held → keys 0 + link 0 exactly TIMEOUT after last good byte (junk does not extend) · link returns · reset | pass | pass 2026-12-08 (T7) |
| button_control | tb_button_control | bouncing button → 1 pulse · board + host together → 1 move · L/R repeat at DELAY then RATE (clock-exact) · rotate no repeat · L+R no move · BTNC+SW1 bomb/freeze, SW1 flip while held → no pulse · host BOMB/FREEZE · link_ok 0 ignores host · release stops repeat · soft_drop level · SW15/SW2 debounced, glitch ignored · actions still sent while paused · reset | pass | pass 2026-12-08 (T7) |
| game_fsm | tb_game_fsm | start menu → spawn → fall · pause ignores actions · move/reverse/rotate/fall, colliding move cancelled · **P5 SRS wall kicks: all 40 kick tests (JLSTZ + I, 4 rotations × 5 kicks) land on the table position, all-5-blocked rotation cancelled; 5/5 mutations caught** · **registered 3-clock move check (collide taken one clock after the request, #34)** · **signed box x: left move from 0 gives −1, not 15 (#23)** · lock writes 4 cells · clear forwards shifts · blocked spawn → game over · bomb 3×3 writes, occupied-cell count, returns to FALL | pass | pass 2026-12-08 (T7) |
| timers | tb_timers | pixel period 4 · fall period per level, soft drop, chaos ×2 (registered limit, #34) · freeze/pause hold and resume the counter · normal/demo second | pass | fall speed pass 2026-12-08; level speed-up not yet |
| vga_renderer | tb_vga_renderer | background, border, board cells, falling T in all rotations · **O at box x = −1 draws in columns 0–1 (#23)** · P5: ghost outline 2 px in the piece colour, hollow, not over locked cells, hidden outside S_FALL / when not valid, FREEZE theme · bomb ghost red 3×3 outline over locked cells, centred one row below the stop cell (or row 19 on the floor) · clear wipe steps 0/1/3/5 from the middle out · 6/6 mutations caught | pass | pass 2026-12-08 (T7) |
| menu_control | tb_menu_control | menu down moves once per press and wraps · START GAME sends one start pulse · QUIT, any key wakes without starting · rotate passes through while playing · first game over = NEW RECORD · RESTART resets then starts · lower / equal score no record · BCD compare 10000 > 2400 · score read after it settles · SW0 keeps the high score · CPU_RESET clears it · 3 mutations caught | pass | pass (MENU-1f16b01) |
| ghost_piece | tb_ghost_piece | no piece → no ghost · T / flat I / vertical I on an empty board · stops on a block · board change alone updates · resting piece = piece_y · negative piece_x · ghost hidden right after a move, two moves mid-scan · bomb as one cell · reset · 4/4 mutations caught | pass | |
| clear_anim | tb_clear_anim | no full row → start_out the next clock · one row: mask, 8 steps, delay 8 × STEP_CLKS, second start ignored · rows 2/7/12/19 mask · pause holds · reset mid-animation · 5/5 mutations caught | pass | |
| tetris_top | tb_tetris_top | start → spawn → fall through real FSM, wall-rotation regression (now kicked inside, SRS), P5 kicks with real collision: upright I on both walls, T on the left wall, O, lock 4 cells → clear → next piece · **O at box x = −1 and vertical I at −2 keep falling (#23)** · **7-seg pins CA..CG = seg a..g, live score (#26)** · **VGA_HS/VS registered** · P5: ghost of the O at 18 · bomb ghost centre = real blast centre (3 bomb cases) · full rows animate ≥ 8 × STEP_CLKS before line_clear runs, plain lock not delayed · same tb passes with `-Ptb_tetris_top.FEAT=0` (features off, game unchanged) · 4 mutations caught (incl. bomb-centre and no-kick) | pass | pass 2026-12-08 (T7) |

## Board test 2026-12-08 (Nexys A7-100T + VGA monitor)
Bitstreams built locally with Vivado 2024.2 (`create_project.tcl` then `build_bitstream.tcl`, separate sessions); not committed.

| Bitstream | Source | WNS | Result on board |
|---|---|---|---|
| M | main `d067065` | −3.917 ns (661 failing endpoints) | steps 1–7 below OK · **bug:** O / vertical piece moved to the left wall vanished and a new piece spawned · picture looked broken · 7-seg unreadable ("15E…") |
| T1–T3 | + #100 commits 1–3 | −2.296 → −1.294 → **+1.272 ns** | not tried (timing builds only) |
| T5 | + #101 left-wall fix + registered VGA_HS/VS | **+1.398 ns** | steps 1–7 OK · left-wall bug gone · picture better · 7-seg still wrong |
| T7 | + #101 7-seg pin order + live score + bomb read | **+0.584 ns**, 0 failing | steps 1–7 OK · **7-seg shows the live score** |

Steps tried (M, T5, T7): 1 picture + board frame · 2 BTNU starts, piece falls by itself · 3 BTNL/BTNR/BTNU/BTND move, rotate, soft drop, no passing through walls or pieces, L at the right wall ·
4 full row clears and score rises · 5 `bridge.py` keyboard play, LED15 on · 6 SW15 pause, SW0 reset · 7 stack to the top → game over.

Bugs found on the board and the test that now reproduces each one (fails on the old code, passes after the fix):
| Bug | Cause | Fix (PR) | Test |
|---|---|---|---|
| Piece vanishes at the left wall | O and vertical pieces have empty left box columns; touching the wall needs box x = −1/−2, but `piece_x` was 4-bit unsigned and wrapped to 15 → next fall locked off-board | `piece_x` → [4:0] signed in game_fsm, tetris_top, vga_renderer (#101) | tb_tetris_top, tb_game_fsm, tb_vga_renderer |
| Broken picture | VGA_HS/VS came from counter compares straight to the pins and glitched | register VGA_HS/VS (#101). RGB stays combinational: registering it needs a pipelined renderer (~27 ns path, WNS −16.9 ns if registered at 100 MHz) | tb_tetris_top |
| 7-seg unreadable | `seven_segment.seg` is {g..a} but was wired to {CA..CG} (reversed); top also showed the P2 constant 123456 | `{CG..CA} = seg`, live `score_bcd` (#101) | tb_tetris_top |
| Timing fails (not visible yet, CI is green) | button → test position → collision over 600 bits → piece/state in one clock; y*10+x multiplies; level → fall period | registered 3-clock move check, mux lookups, registered fall limit (#100), bomb read (#101) | tb_game_fsm + Vivado WNS |

Mutation check of these tests (put each bug back on purpose, run the tbs): renderer box x zero-extended instead of sign-extended → tb_vga_renderer fails · collision reads test_x as unsigned → tb_collision + tb_tetris_top fail · 7-seg pins reversed → tb_tetris_top fails · registered collide ignored → tb_game_fsm + tb_tetris_top fail · fall limit off by one → tb_timers fails. 5/5 caught. Registering the fall limit itself changes only timing (one clock later), so Vivado WNS checks it, not a testbench.

Photos: [T7 — live score 001100 on the 7-seg](../media/board/20261208-t7-live-score-7seg.jpg) ·
[ALL-preview (main + #101 + #98 + #96 merged locally, WNS +0.452 ns) — game over, score 000300](../media/board/20261208-all-preview-game-over.jpg)

**Board test 2026-12-09 (main `e032bc7` = `MAIN-e032bc7.bit`, WNS +0.584 ns):** checklist items 1–14 all pass (picture, 7-seg, start, move, left/right wall with O and vertical I, rotate, soft drop, stacking, line clear + score, bridge keyboard + LED15, SW15 pause, SW0 reset, game over). **Found:** the first piece was always I and the start menu showed an I piece → fixed in #103 (LFSR steps in the menu; piece types reset to empty), each with a tb_tetris_top case that fails on the old code. `FIX25-random-first.bit` (+0.589 ns): first piece random ✔ · `FIX25b-empty-menu.bit` (+0.667 ns): empty board in the menu, normal play ✔.

**Board test 2026-12-09 (integration PR #106 = `INTEG-d16d6c2.bit`, WNS +0.462 ns):** game plays to GAME OVER; GAME OVER and PAUSED text are clear; score/level/lines/combo appear but the digits are **hard to read** (segments missing/garbled). Cause: the renderer's combinational path to the RGB pins is 56.9 ns (47 logic levels) but a pixel lasts 40 ns, so the colour has not settled (measured from the routed checkpoint with a temporary 40 ns max-delay; Vivado does not time unconstrained pins). Fix planned in the UI-hint PR (#56): shorter renderer paths.

**Board test (UI hints #56 = `UI2-3a71dd6.bit`, WNS +0.721 ns):** thin bars after LEVEL/LINES/COMBO are gone (pipelined renderer), digits read clearly, START/PAUSED/GAME OVER boxes are easy to read, level speed follows the guideline curve, D-pad up no longer rotates (an old bridge.py copy was used at first). **Found:** no sign when a power-up is usable; BOMB spent a charge with no visible effect → READY label (`READY-c909feb.bit`) and steerable bomb (`BOMB-f28ecae.bit`).

### Board checklist v2 (tick ✔ / ✘ on the board)
| # | Check | Result |
|---|---|---|
| 1 | No charge: BOMB/FREEZE/X/Y grey, CLEAR 5 LINES shown, no READY | |
| 2 | After 5 lines: READY (yellow) next to the charge slots, BOMB rainbow letters, FREEZE/Y ice blue | |
| 3 | BTNC tap moves the arrow BOMB ↔ FREEZE; hold 0.4 s uses the selected one | |
| 4 | Controller X / keyboard B: piece turns into a round rainbow bomb at its centre | |
| 5 | Bomb moves left/right, soft drop works, rotate (A / BTNU) does nothing | |
| 6 | Bomb lands on blocks: white 3x3 flash ~0.25 s, then that 3x3 is empty, score +1 per cell | |
| 7 | Bomb on the floor and at the left/right wall: only cells inside the board vanish | |
| 8 | After the blast the same piece starts again at the top; NEXT unchanged | |
| 9 | Pressing BOMB again while the bomb falls does nothing and keeps the charges | |
| 10 | SW15 pause while the bomb falls: it stops, then continues | |
| 11 | CHAOS reverse while the bomb falls: left/right swapped | |
| 12 | FREEZE (Y): bomb/piece stops falling 5 s, FREEZE 4 S countdown shown | |
| 13 | CHAOS: red → orange background bands, orange frames, grid visible in every band (GRID-1f57fd0 ✔ 2026-12-09) | ✔ |
| 14 | FREEZE: ice-blue cells, frost on the board edge, snow falls only on empty cells | ✔ |

### Sound checklist (SOUND2 bit + bridge.py sound; wired speakers, FTDI latency timer 1 ms)
| # | Check | Result |
|---|---|---|
| S1 | Lock without a clear: short line_lock click, in time with the piece landing | |
| S2 | Line clear plays tetris_lineclear1/2/3/4 by the COMBO shown on screen (4 for 4 or more) | |
| S3 | Level up: level_up right after the clear sound, both audible | |
| S4 | BOMB: hissing starts at once and loops while steering; stops when it explodes; bomb_explode in time with the white flash | |
| S5 | FREEZE: freeze sound starts with the effect and fades out when FREEZE ends | |
| S6 | Music: normal song; 3 s before CHAOS it fades out, CHAOS song during CHAOS, fades in its last second, normal song continues from where it stopped | |
| S7 | Music goes quieter for a moment on explode / combo 3-4 / level up, then comes back smoothly | |
| S8 | SW15 pause silences everything; unpause continues | |
| S9 | Game over: music stops, game_over plays once | |
| S10 | Effects are clearly louder than the music; nothing distorts | |
| S11 | SW15 pause: tetris_pause plays at once while everything else stops; unpause plays tetris_select_resume and the music continues | |
| S12 | game_over stays at one loudness to the end; the bomb hiss loops with no silent gap | |

### Menu checklist (`MENU-1f16b01.bit`, WNS +0.657 ns; menu plan 2026-12-09) — board test: M1–M11 all pass
| # | Check | Result |
|---|---|---|
| M1 | Power on / CPU_RESET: full-screen menu (T icon, CHAOTETRIS, >START GAME, QUIT, hint line), no board | ✔ |
| M2 | Down (BTND / ↓ / D-pad) moves the arrow and wraps; hover sound each move | ✔ |
| M3 | Up / A / BTNU on START GAME starts play; select sound; music starts | ✔ |
| M4 | QUIT: screen black, LEDs and 7-seg off; any key returns to the menu without starting | ✔ |
| M5 | GAME OVER box shows SCORE and HIGH; a gap before RESTART / MAIN MENU | ✔ |
| M6 | Beating the high score: HIGH yellow + NEW RECORD | ✔ |
| M7 | RESTART starts a new game at once, HIGH kept | ✔ |
| M8 | MAIN MENU goes back to the menu, HIGH kept | ✔ |
| M9 | SW0 during play: back to the menu, HIGH kept (switch back off to use the menu) | ✔ |
| M10 | CPU_RESET clears HIGH | ✔ |
| M11 | Music stops in the menu / QUIT and starts again when play starts | ✔ |

### P5 checklist (ghost piece #58 + clear animation #60 + wall kicks) — passed 2026-12-09 on the board (bit built from abd64c0)
| # | Check | Result |
|---|---|---|
| P1 | Ghost (piece-colour outline) sits exactly where the piece lands (soft drop to the bottom matches it) | ✔ |
| P2 | Ghost follows moves and rotations, also with CHAOS reversed controls | ✔ |
| P3 | BOMB shows a red 3×3 outline that matches the cells the blast clears | ✔ |
| P4 | 1-row and 4-row clears: cells vanish from the middle out in 0.3 s, then the rows drop; SCORE / COMBO right; clear sound | ✔ |
| P5 | SW15 during the animation holds it; switching back finishes it | ✔ |
| P6 | Ghost easy to see on the FREEZE and CHAOS themes | ✔ |
| P7 | (fix 2026-12-09) BOMB 3×3 outline = the cells that vanish, both above a stack and on the empty floor | ✔ |
| P8 | Wall kicks: every piece (also I, both upright sides) rotates while touching the left and the right wall | ✔ |
| P9 | A piece boxed in on all sides still does not rotate; no piece ever ends up inside blocks | ✔ |

Not yet tried on the board: level speed-up · bomb/freeze (needs #98) · chaos (needs #96) · LED map (#96) · unplug the bridge while holding a key · demo timer SW2.

## Checks before opening or merging a PR
1. **Local (before every push)** — same commands as CI: `python3 scripts/ci/check_layout.py` · Verilator lint (see [TOOLS.md](TOOLS.md)) · `bash scripts/sim/run_all.sh` → `result: OK`.
2. **GitHub CI** — open the PR as Draft, wait for layout · lint · sim · synth to be green, then mark it ready. Merge only when green on the latest commit.
3. **Vivado timing (every RTL change)** — CI cannot check it. Build, then run `py scripts/vivado/check_timing.py` (reads `build/out/timing_summary.rpt`, prints the worst path, exits 1 if WNS < 0): **WNS must be ≥ 0**. A green CI with WNS < 0 can still misbehave on the board.
4. **Board** — run the steps above for anything visible on the board, and again with a bitstream built from main after each merge.
A bug found on the board gets a testbench case that fails first, then the fix.

## Planned test cases (CHAOTETRIS)
Use small timer parameters in testbenches so they finish in < 120 s.

| Area | Testbench | Cases |
|---|---|---|
| Row clearing | tb_game_fsm | line_clear wired through game_fsm: clear 1/2/3/4 rows, non-adjacent rows, rows above drop correctly |
| Bomb | tb_game_fsm, tb_powerup_controller | 3×3 in the middle, at left/right edges, at corners and the top row (no out-of-bounds write), active piece never removed, no charge → nothing happens |
| Freeze | tb_powerup_controller, tb_timers | no `tick_fall` for FREEZE_LEN_S, movement/rotation/soft drop still work, expires on time, second freeze while active is ignored |
| Chaos | tb_chaos_controller, tb_timers | event every CHAOS_PERIOD_S, lasts CHAOS_LEN_S, both event types reachable from LFSR, double speed doubles `tick_fall`, reversed L/R in game_fsm |
| Combo / score | tb_score_combo | +100/300/500/800, combo grows on consecutive clearing pieces, resets on a lock with no clear, level from lines |
| Demo timer | tb_timers | SW2 makes `tick_second` faster |
| Pause | tb_timers, tb_game_fsm, tb_powerup_controller | pause in FALL freezes the piece and all timers · actions ignored while paused (not queued) · pause during LOCK/CLEAR waits until they finish · pause + freeze keeps the remaining freeze time · reset with SW15 ON starts paused |
| Input | tb_uart_rx, tb_host_input, tb_button_control | see [input-controller.md](input-controller.md) §8 |

Board test checklist (P3): every button and keyboard/controller key · rotate at left/right wall · land on floor ·
clear 1/2/3/4 lines · score on 7-seg and VGA · level speed-up · bomb at an edge · freeze · chaos (with SW2) ·
pause/resume with SW15 · unplug the bridge while holding a key · game over · reset.

## Integration verification: issues #27, #28, #50 and #51

`tb_tetris_top` drives actual board-button pins and UART frames through the input
conditioning, real FSM, collision detector, board memory, line scanner, score and
power-up controller. Child timing parameters are accelerated. Only board fixtures
and the random piece source are controlled; gameplay events, timers, charge and
score are not forced. The final lock/spawn check uses the real LFSR.

Checks cover exact lock/clear board contents, 1-4 row clears, consecutive combos,
charge accumulation, empty use, clipped BOMB footprints and per-cell scoring,
active-piece preservation, FREEZE/manual actions/repeat/pause/expiry, wall rotation,
queued next-piece spawning, display wiring, game over and reset.

### Execution status (2026-12-07)

- The real FSM and power-up controller dependencies are merged into main.
- The BOMB per-cell scoring interface is present and connected.
- PR [#98](https://github.com/korat123/cpe222-fpga-tetris/pull/98), commit `374dbfb`:
  Linux CI **layout, lint, sim and generic synthesis PASS**.
  The [simulation job](https://github.com/korat123/cpe222-fpga-tetris/actions/runs/47780246627/job/146497181860)
  reports `PASS tb_tetris_top` and `17 testbenches, 0 still stubs, result: OK`.
  The system test runs in about three seconds, within the 120-second limit.
- Local layout and Verilog-2001 RTL lint/system-test elaboration pass (nonfatal
  warnings). Windows Application Control blocks Icarus and generated Verilator
  executables, including outside the sandbox; simulation evidence is from Linux CI.
- PR #90 remains a separate renderer change. Reconcile its interface when it lands.
- LED mapping and chaos integration are separate teammate tasks; the existing
  diagnostic LED mapping and disabled chaos wiring are retained here.
### Physical-board results (#28, #50, #51)

All rows below are **NOT RUN**. Record the exact commit, Vivado timing result,
normal/demo mode, outcome and evidence link when a human performs each test.
Simulation results must not be entered as board results.

| Check | Procedure and expected result | Result | Evidence |
|---|---|---|---|
| Start/reset | SW0 resets to menu with empty board/zero score; BTNU starts | NOT RUN | Pending |
| Board and host input | Test L/R, rotate, drop, BOMB and FREEZE from both sources | NOT RUN | Pending |
| Walls/floor | Rotate near both walls; move into walls and floor; no out-of-board cells | NOT RUN | Pending |
| Lock/spawn | Piece locks exactly four cells; next piece spawns | NOT RUN | Pending |
| Row clears | Clear 1, 2, 3 and 4 rows; rows above compact correctly | NOT RUN | Pending |
| Score/combo | Confirm base points plus 50 times updated combo; non-clear breaks combo | NOT RUN | Pending |
| Displays | VGA and 7-seg match score; LED15 follows host link | NOT RUN | Pending |
| Level | Ten cleared lines raise level and falling speed | NOT RUN | Pending |
| Charges | Every five cleared rows earns one charge; cap five; use spends one | NOT RUN | Pending |
| Empty use | BOMB/FREEZE at zero charges changes neither board nor effect | NOT RUN | Pending |
| BOMB | Test center, left/right, top and bottom; only clipped 3x3 locked cells removed | NOT RUN | Pending |
| Active piece | BOMB leaves active type/position/rotation intact | NOT RUN | Pending |
| FREEZE | With SW2 off, automatic fall stops for five subsequent game-second ticks | NOT RUN | Pending |
| Manual actions | During FREEZE, move, rotate and hold soft drop; release stops fall again | NOT RUN | Pending |
| Repeat FREEZE | A second request during FREEZE spends nothing and does not extend it | NOT RUN | Pending |
| Pause | SW15 stops gameplay and countdowns; VGA continues; resume restores remaining time | NOT RUN | Pending |
| Paused actions | Move/rotate/power-up presses while paused are ignored, not replayed | NOT RUN | Pending |
| Chaos/demo | Use SW2 to exercise both chaos events; check reverse/fast behavior | NOT RUN | Pending |
| Host disconnect | Unplug bridge while holding a key; held input releases after timeout | NOT RUN | Pending |
| Game over | Block spawn; game over stops play; SW0 resets successfully | NOT RUN | Pending |

FREEZE uses shared second ticks: activation between boundaries lasts between four
and five real seconds in normal mode, and roughly one to 1.25 seconds in demo mode.
This is the documented #46 behavior; a strict five wall-clock-second requirement
would need a separately agreed timer change.
