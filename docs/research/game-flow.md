# Game flow: start, pause, top-out

## What guideline games do
- **Before play** the playfield has no active piece; a piece spawns and "moves down immediately after
  appearing" only once the game starts. ([tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline))
- Players can choose the starting level. ([tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline))
- **Ready/Go countdown and pause screen**: the guideline pages we read do not specify them
  (checked: [Hard Drop Guideline](https://harddrop.com/wiki/Tetris_Guideline), [tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline)).
  **Inference:** many games hide or dim the playfield while paused so pausing can't be used to plan; a
  short "READY / GO" gives the player time to look at the board and the next piece.
- **Top-out (game over)** ([Hard Drop Top out](https://harddrop.com/wiki/Top_out)):
  - *Block out* — a new piece spawns overlapping a block.
  - *Lock out* — a piece locks completely above the visible field.
  - *Garbage out* — multiplayer garbage pushes blocks above the buffer (not relevant to us).
  - tetris.wiki also counts blocks pushed above the 20-row buffer. ([tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline))
- Accessibility guidance: let the game start without several levels of menus.
  ([Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/full-list/))

## CHAOTETRIS now
- Reset → `S_START_MENU`: empty board, no active/next piece (PR #103); BTNU / host rotate starts.
- No Ready/Go. First piece spawns immediately at box (x=3, y=0); it depends on when start was pressed (#103).
- SW15 pause freezes timers (`pause` gates the enables); the board stays visible.
- Game over = block out only (spawn collides). The board has no hidden rows above row 0, so a
  piece can never lock "above" the field — lock out cannot happen.
- Leaving game over needs a reset (SW0 / CPU_RESETN).

## Gaps (proposals)
- Start menu text ("PRESS START" / how to start) — #90 / #31 (font lacks T, B, N today).
- Optional: dim the board while paused (#31). Optional: 1 s "READY" before the first spawn.
- Optional: restart from game over with BTNU instead of reset (game_fsm, owner Atom).
