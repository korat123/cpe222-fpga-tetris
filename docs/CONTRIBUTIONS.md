# Contributions

Fill in as work is merged. If a task was taken over, say so (e.g. "taken over from X in #23").
The **PRs** column lists merged pull requests by GitHub author (from `gh pr list --state merged`, 2026-12-10); each member writes the other columns.
Modules / tasks for Nassasi, Teerawit, Pornnapat and Pholawath are copied from the README Team table at their request (assigned ownership).

| Member | Modules / tasks | PRs | Docs / report sections | Demo role |
|---|---|---|---|---|
| Korat | Repo update to CHAOTETRIS (stubs, INTERFACES, docs) · tetromino · board_memory · uart_rx, host_input, button_control (taken over from Pholawath in #18, #47) · host bridge `scripts/host/bridge.py` + layout check · onboarding docs · Vivado build script fix + first board bitstream (#4) · per-issue workflow in CONTRIBUTING · collision · line_clear · bomb/line_clear scoring rules in INTERFACES (#16) · CHAOTETRIS slide deck source (#42) · board bring-up on the real Nexys A7 (VGA, buttons/switches, 7-seg, bridge → UART → LED15; branch `exp/board-bringup`, not merged) · opened PR #89 for Teerawit's game_fsm with permission (code is Teerawit's) · Vivado timing closure (registered move check in game_fsm, mux lookups in collision/line_clear/board_memory, registered fall limit in timers; WNS −3.9 → +0.6 ns) · full-game board test 2026-12-08 and fixes for the bugs it found (left-wall piece_x wrap, VGA sync glitches, reversed 7-seg pins / live score) with regression tests | #44, #63, #64, #65, #66, #68, #69, #71, #72, #73, #77, #79, #89 (Teerawit's code), #99, #100, #101, #102, #103, #104, #106, #108, #109, #114, #115, #118, #120, #121, #123, #124, #125, #126, #127, #128, #132 | | |
| Nassasi | vga_sync, vga_renderer (VGA timing, UI layout, visual effects, pause/effect overlays) + monitor tests | #76, #80, #84, #85, #90 | | |
| Teerawit | game_fsm, lfsr, chaos_controller, timers (incl. pause gating) + timing tests | #81, #82, #83 (game_fsm also merged through #89) | | |
| Pornnapat | powerup_controller (charges, bomb/freeze), testbenches & verification evidence | #91, #98 | | |
| Pholawath | score_combo, seven_segment, tetris_top, constraints, README, report, demo video | #74, #75, #86, #87, #88, #93, #94, #95, #96, #97, #107, #117, #129, #130, #131, #133 | | |
