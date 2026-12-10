# rtl/
**Purpose:** all synthesizable Verilog — one module per file, file name = module name.
**What belongs here:** `rtl/<common|io|video|game|features|top>/<module>.v`, shared constants in `rtl/include/`.
**What does NOT belong here:** testbenches (→ `tb/`), constraints (→ `constraints/`), copies like `*_old.v`.
**Owners:** see table and `.github/CODEOWNERS`. Port contract: `docs/INTERFACES.md`.

| Module | Folder | Owner | Status (stub / sim-pass / board-pass) — 2026-12-10: all 24 in the full game on the board |
|---|---|---|---|
| timers | common | Teerawit | board-pass |
| uart_rx | io | Korat | board-pass |
| host_input | io | Korat | board-pass |
| button_control | io | Korat | board-pass |
| seven_segment | io | Pholawath | board-pass |
| vga_sync | video | Nassasi | board-pass |
| vga_renderer | video | Nassasi | board-pass |
| tetromino | game | Korat | board-pass |
| collision | game | Korat | board-pass |
| line_clear | game | Korat | board-pass |
| board_memory | game | Korat | board-pass |
| game_fsm | game | Teerawit | board-pass |
| lfsr | game | Teerawit | board-pass |
| chaos_controller | game | Teerawit | board-pass |
| powerup_controller | game | Pornnapat | board-pass |
| score_combo | game | Pholawath | board-pass |
| tetris_top | top | Pholawath | board-pass |
| uart_tx | io | Korat | board-pass |
| host_status | io | Korat | board-pass |
| menu_control | game | Korat | board-pass |
| piece_bag | game | Korat | board-pass |
| ghost_piece | features | Korat | board-pass |
| juice_events | features | Korat | board-pass |
| clear_anim | features | Korat | board-pass |
