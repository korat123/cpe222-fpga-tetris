# Rotation, scoring, speed, lock, auto-repeat

## What guideline games do
- **Rotation:** SRS; all pieces spawn horizontal; with wall kicks. ([tetris.wiki SRS](https://tetris.wiki/Super_Rotation_System))
- **Scoring** (recent games, × level): Single 100, Double 300, Triple 500, Tetris 800; combo 50 × combo × level;
  soft drop 1 per cell, hard drop 2 per cell; back-to-back ×1.5; T-spins and perfect clears score more.
  ([tetris.wiki Scoring](https://tetris.wiki/Scoring))
- **Level:** up by clearing lines (Hard Drop also counts T-spins). Lines per level are not given on
  these pages.
- **Gravity curve** (Tetris Worlds, the base of the Guideline): `(0.8 − (Level−1) × 0.007)^(Level−1)`
  seconds per row → 1.000, 0.793, 0.618, 0.473, 0.355 s for levels 1–5.
  ([Hard Drop: Tetris Worlds](https://harddrop.com/wiki/Tetris_Worlds)) ([Hard Drop Guideline](https://harddrop.com/wiki/Tetris_Guideline),
  [tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline))
- **Lock delay:** 0.5 s after landing; move reset, limited to 15 moves/rotations in later games.
  ([tetris.wiki Lock delay](https://tetris.wiki/Lock_delay), [tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline))
- **Auto-repeat:** recommended DAS 10 frames (~167 ms), ARR 2 frames (~33 ms) at 60 fps; not mandatory.
  ([tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline))

## CHAOTETRIS now (checked against RTL)
| Topic | CHAOTETRIS | Source in repo |
|---|---|---|
| Rotation | SRS shapes, clockwise only, **SRS wall kicks** (5 tests, I has its own table; cancelled only if all 5 collide; added 2026-12-09 after board feedback) | `rtl/game/tetromino.v`, `rtl/game/game_fsm.v` (`kick_off`) |
| Score | 100/300/500/800 **not × level**; +50 × combo per clearing piece; +1 per cell erased by BOMB | `rtl/game/score_combo.v`, `tetris_defs.vh` |
| Level | 1 + ⌊lines / 10⌋, max 15 | `LINES_PER_LEVEL` |
| Fall speed | guideline curve: 1000, 793, 618, 473 … 7 ms (levels 1–15); soft drop 50 ms; CHAOS fast ×2; FREEZE stops | `rtl/common/timers.v` |
| Lock | **no lock delay**: locks on the fall tick where it can't move down | `rtl/game/game_fsm.v` |
| Auto-repeat | L/R delay 200 ms, rate 80 ms; rotate never repeats; debounce 10 ms | `rtl/io/button_control.v` |

## Gaps (proposals)
- No lock delay + 500 ms first tick is playable at level 1 but harsh at high levels; a short lock delay
  (e.g. 1 extra fall tick) would be a game_fsm change — after the demo.
- ARR 80 ms vs guideline ~33 ms: our slower repeat is easier on a button board; keep it.
- Our score not × level is a deliberate simplification; say so on the slides.
