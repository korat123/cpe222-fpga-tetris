# Architecture — CHAOTETRIS

Ports: [INTERFACES.md](INTERFACES.md) · input path: [input-controller.md](input-controller.md).
Gameplay values and rules are recorded in [INTERFACES.md](INTERFACES.md).

## Clock, reset, enables
- **Clock:** one 100 MHz `clk`. `timers` makes 1-cycle enables: `tick_pixel` (every 4 clocks → 25 MHz VGA,
  never gated), `tick_fall` (gravity; speed from `level`, faster with `soft_drop`, ×2 with `chaos_fast`)
  and `tick_second` (game seconds; faster when SW2 demo timer is ON).
- **Reset:** two synchronous active-high resets made in `tetris_top`. `hard_rst` = `CPU_RESETN` (active-low): everything, including the high score and the laptop link. `rst` = `hard_rst` OR `menu_control.game_rst` (RESTART / MAIN MENU / synchronized SW0): only the game modules (game_fsm, board_memory, line_clear, score_combo, powerup, chaos, timers, renderer); UART, button_control, lfsr, vga_sync, 7-seg, host_status and menu_control stay on `hard_rst`.
  Reset has priority over everything.

## Hierarchy (`tetris_top`)
New here? The plain-words version of this page is [GETTING-STARTED.md](GETTING-STARTED.md).
Which modules are finished: [rtl/README.md](../rtl/README.md).

```mermaid
flowchart LR
  PIN_UART[UART_TXD_IN] --> URX[uart_rx] --> HI[host_input]
  PIN_BTN[BTNL/R/U/D/C, SW2, SW15] --> BC[button_control]
  HI -->|host_keys, link_ok| BC
  BC -->|move_left/right, rotate, pause| FSM[game_fsm]
  BC -->|use_bomb, use_freeze, pause| PU[powerup_controller]
  BC -->|soft_drop, demo_level, pause| TM[timers]
  TM -->|tick_pixel| VS[vga_sync] --> VR[vga_renderer] --> PIN_VGA[VGA]
  TM -->|tick_fall| FSM
  TM -->|tick_second| CH[chaos_controller]
  TM -->|tick_second| PU
  LF[lfsr] -->|new_type| FSM
  LF -->|rand_bits| CH
  FSM -->|test_x/y/rot| TE[tetromino + collision] -->|collide| FSM
  FSM -->|board_we, board_shift_en| BM[board_memory]
  BM -->|board 600 bits| TE
  BM --> LC[line_clear]
  BM --> VR
  FSM -->|start_clear| CA[clear_anim, P5] -->|start| LC
  LC -->|shift_req, done| FSM
  BM --> GH[ghost_piece, P5] -->|ghost_y| VR
  CA -->|anim_rows, anim_step| VR
  LC -->|done, lines_cleared| SC[score_combo]
  LC -->|done, lines_cleared| PU
  FSM -->|piece_locked| SC
  SC -->|level| TM
  SC -->|score_bcd| SEG[seven_segment] --> PIN_SEG[7-seg]
  SC --> VR
  CH -->|chaos_reverse| FSM
  CH -->|chaos_fast| TM
  PU -->|bomb_req| FSM -->|bomb_done| PU
  PU -->|freeze_active| TM
  CH --> VR
  PU --> VR
```

Text version (same content):
```
UART_TXD_IN → uart_rx → host_input ─┐
BTNL/R/U/D/C, SW2, SW15 ───────────┴→ button_control ─→ game_fsm, powerup_controller, timers
timers ─ tick_pixel → vga_sync → vga_renderer → VGA
       ─ tick_fall, tick_second → game_fsm, chaos_controller, powerup_controller
game_fsm ⇄ tetromino + collision (test position)        lfsr → game_fsm (new piece), chaos_controller (rand_bits)
game_fsm → board_memory (board_we / board_shift_en)     line_clear ⇄ game_fsm (start_clear / shift_req / done)
optional P5 (rtl/features/, off by tetris_top parameters): game_fsm.start_clear → clear_anim → line_clear.start
                (burst effect over the running game, 0.15 s) · ghost_piece (piece + board → ghost_y) → vga_renderer
line_clear.done → score_combo → seven_segment, vga_renderer, timers (level)
                → powerup_controller (charges)
chaos_controller → game_fsm (chaos_reverse), timers (chaos_fast), vga_renderer
powerup_controller → game_fsm (bomb_req), timers (freeze_active), vga_renderer
```

## Game FSM
`S_RESET → S_START_MENU → S_SPAWN → S_FALL → S_LOCK → S_CLEAR → S_SPAWN …` · blocked spawn → `S_GAME_OVER` ·
`S_FALL` (piece becomes a steerable 1-cell bomb) `→ S_BOMB → S_CLEAR → S_SPAWN` (same piece respawns) when a bomb is used. Rotate/start begins play from the menu.

## Who changes the board
- **Only `game_fsm` writes `board_memory`.** Lock = write the 4 piece cells; bomb = write 0 into the
  3×3 locked cells centred on the cell the falling bomb landed on, one cell per clock, skipping cells outside the board
  (the bomb itself is never part of `board`); row clear = `board_shift_en`.
- `line_clear` only finds full rows and sends `shift_req`; `game_fsm` forwards it as `board_shift_en`.
  After bomb removal completes, request a line-clear pass so newly completed or emptied rows are handled.
- `powerup_controller` and `chaos_controller` only send requests/status (`bomb_req`, `freeze_active`,
  `chaos_reverse`, `chaos_fast`). Chaos "reversed controls" is done in `game_fsm` by swapping
  `move_left` / `move_right`; the input layer does not know the game state.

## Request priority (highest first)
1. Reset (`CPU_RESETN`; SW0 = game reset back to the menu).
2. Pause (SW15) — see below.
3. Finish work already started: LOCK, CLEAR, an active bomb.
4. `bomb_req`, served only in `S_FALL` at a safe update boundary (no move/rotate in the same cycle);
   `bomb_req` stays high until `bomb_done`.
5. Movement: `rotate`, `move_left` / `move_right` (swapped while `chaos_reverse`), then `tick_fall`.
Freeze never blocks movement, rotation or soft drop; it only stops automatic falling (`tick_fall` off).
When freeze overlaps double-speed chaos, freeze takes priority for automatic fall; chaos continues counting down.

## Pause (decided)
- SW15 = pause (ON paused, OFF running). `button_control` synchronizes + debounces it → `pause_level`.
- Pause gates game enables only: `tick_fall`, `tick_second` (so the chaos 30 s countdown, the chaos 5 s
  effect and the freeze 5 s timer stop too). **Never** `clk`, `tick_pixel` or VGA.
- `game_fsm` pauses only in `S_FALL`; LOCK / CLEAR / bomb finish first.
- While paused, all action pulses (move, rotate, bomb, freeze) are ignored and not queued.
- Fall is blocked when paused OR `freeze_active`; freeze and chaos timers count only when not paused.
- SW0 (game reset, back to the menu, high score kept) has priority. SW15 ON right after reset = the game starts paused.
- The renderer shows **"PAUSED - SW15 OFF to resume"**.

## Display
- VGA: board, active + next piece, score, level, combo, charges, selected power-up (SW1), chaos countdown,
  active effect + its timer, PAUSED and GAME OVER overlays.
- 7-segment: score. LEDs: LED15 = host link, LED[3:0] = charges, LED4 = freeze active,
  LED5 = chaos active, LED[14:6] reserved low.

For the report: redraw this diagram as `docs/diagrams/architecture.drawio` + `.svg` and link it here.
