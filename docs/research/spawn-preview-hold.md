# Spawn, next preview, hold

## What guideline games do
- **Size:** 10 wide, 20 visible rows plus hidden rows above (2 rows on Hard Drop; a 20-row buffer on
  tetris.wiki — sources disagree). ([Hard Drop Guideline](https://harddrop.com/wiki/Tetris_Guideline),
  [tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline))
- **Spawn:** above the visible field (rows 21–22), "centered and rounded to the left": I and O in the
  middle columns, the 3-wide pieces in the left-middle columns; flat side down; then fall immediately.
  ([tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline), [tetris.wiki SRS](https://tetris.wiki/Super_Rotation_System),
  [Hard Drop Spawn Location](https://harddrop.com/wiki/Spawn_Location))
- **Next queue:** shown right of or above the field, next piece closest to the top, in spawn orientation;
  most games show at least 3, some up to 6 — no fixed number.
  ([Hard Drop Preview](https://harddrop.com/wiki/Preview), [tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline))
- **Hold:** one stored piece; can't hold again until the current piece locks; the swapped-in piece
  starts again from the top. ([tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline))
- **Ghost piece** (outline where the piece would land) is listed as indispensable by Hard Drop.
  ([Hard Drop Guideline](https://harddrop.com/wiki/Tetris_Guideline))

## CHAOTETRIS now
- 10×20, no hidden rows. Spawn box at x=3, y=0 (inside the visible field), rotation 0.
- `next_type` exists (1 piece) in game_fsm; drawing it is #30 / #90.
- No hold, no ghost (optional issues #59 hold, #58 ghost).

## Gaps (proposals)
- #30: draw 1 next piece to the right of the board, at spawn orientation, labelled "NEXT".
- #58 ghost: a cheap win visually, but it needs a second collision search per frame → timing risk;
  only after P4 freeze if time remains.
