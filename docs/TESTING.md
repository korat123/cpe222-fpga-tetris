# Testing

How to run tests, lint and read waveforms: [TOOLS.md](TOOLS.md). Testbench rules, good examples and pitfalls: [tb/README.md](../tb/README.md).
Before opening a PR, try a **mutation test**: break one line of your RTL on purpose and check that your tb fails.

## Results (finished testbenches)
| Module | Testbench | Cases covered | Sim | Board |
|---|---|---|---|---|
| tetromino | tb_tetromino | all 28 type×rotation entries vs expected 4×4 masks · SRS clockwise rule (and 4 turns = start) · 4 distinct cells · 3×3 pieces stay in 3×3 box · type 0 = empty · 7 distinct spawn shapes | pass | — |
| board_memory | tb_board_memory | reference model compared after every clock · single write appears after 1 edge · 4 corners by raw bit index · overwrite with 0, we = 0 · out-of-range writes ignored · shift bottom/middle/top row, row 0 empty, rows below unchanged · shift_row ≥ 20 ignored · shift beats same-cycle write · bomb-style 3×3 clear at corners (0,19) and (9,0) · reset clears all | pass | — |
| collision | tb_collision | real tetromino ROM · hand cases: every wall/floor edge fits vs one step out, negative test_x (box hangs left), x = 15 / −16 and y = 31 never wrap, locked cell next to vs under the piece, all 7 non-zero cell values block, cells (0,0) and (9,19), 4-wide hole · exhaustive: 7 pieces × 4 rotations × 32 x × 32 y on an empty board vs reference model · 3000 random boards/positions vs reference model · 6/6 mutations caught | pass | — |
| line_clear | tb_line_clear | real board_memory, shift forwarded direct and through 1 register · empty board · rows with holes only · 1/2/3/4 rows with partial rows above dropping · non-adjacent rows 19 + 17 · middle row · top row 0 · 5 scattered rows · start again while busy ignored · 25 random boards per forward mode vs reference model (final board, lines_cleared, number of shift_req) · monitor every clock: shift_req/done 1 cycle, shift_req only while busy, done when busy falls, one done per start · reset mid-run · 7/7 mutations caught | pass | — |
| uart_rx | tb_uart_rx | `send_byte` drives rx bit by bit · 0x80/0x81/0xBF · back-to-back bytes · bad stop bit → rx_error then recovery · glitch < ½ bit ignored · reset mid-byte · rx_valid is 1 cycle | pass | — |
| host_input | tb_host_input | real uart_rx in front · after reset keys 0 / link 0 · wrong headers dropped · key combos 0x89/0xBF/0x80 · steady heartbeat never times out · link lost while LEFT held → keys 0 + link 0 exactly TIMEOUT after last good byte (junk does not extend) · link returns · reset | pass | — |
| button_control | tb_button_control | bouncing button → 1 pulse · board + host together → 1 move · L/R repeat at DELAY then RATE (clock-exact) · rotate no repeat · L+R no move · BTNC+SW1 bomb/freeze, SW1 flip while held → no pulse · host BOMB/FREEZE · link_ok 0 ignores host · release stops repeat · soft_drop level · SW15/SW2 debounced, glitch ignored · actions still sent while paused · reset | pass | — |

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

The working integration connects the actual board, FSM, collision ROM, line scanner,
score, input path and power-up controller. `tb_tetris_top` drives board buttons and
UART frames with accelerated child timing parameters. It fixes only the random
piece source and preloads locked-board fixtures; it does not force action pulses,
collision results, charge counts, scoring events or timer outputs.

Scripted checks include exact board contents after locking and clearing 1-4 rows,
score/combo across consecutive clears, six cleared rows earning one charge, empty
BOMB rejection, clipped BOMB footprints at top/bottom and left/right boundaries,
active-piece preservation, FREEZE expiration, pause, manual movement/rotation/drop,
UART controls, blocked spawn and reset. These new integration checks are **not yet
simulation-verified**. Elaboration/lint is not a simulation pass.

### Dependency and execution status (2026-12-06)

- #46 implementation: PR #91, CI layout/lint/sim/synth passed. Simulation job reports
  `PASS tb_powerup_controller`:
  https://github.com/korat123/cpe222-fpga-tetris/actions/runs/47625559091/job/146006139503
- Integrated gameplay requires the real `game_fsm` from PR #89; main still contains
  its stub. Do not interpret a successful stub compile as working gameplay.
- Local Icarus execution is blocked by Windows execution policy. New integration
  code has Verilator lint/elaboration evidence only, including an unmodified PR #89
  FSM extracted under ignored `build/dependencies/`.
- After the FSM dependency is incorporated, run `bash scripts/sim/run_all.sh` and
  `python3 scripts/ci/check_layout.py`, plus the documented Verilator lint command.
  Require an actual `TB_PASS tb_tetris_top` before marking #27 complete.
- BOMB +1 point per removed occupied cell is still blocked by the unresolved
  game_fsm/score_combo interface discussion in #16. No per-cell scoring is claimed.
- PR #90 changes the renderer interface; reconcile its `lines` input when integrating
  that PR. This branch uses the renderer interface currently on main.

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
