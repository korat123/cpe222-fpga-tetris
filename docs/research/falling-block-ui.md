# Falling-block game screen (applies to CHAOTETRIS)

## Conventions from guideline games
- Board 10 wide × 20 visible rows in the centre; next queue right of or above the board, next piece
  closest to the top, shown in spawn orientation. ([Hard Drop Preview](https://harddrop.com/wiki/Preview),
  [tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline))
- Standard piece colours: I cyan / light blue, O yellow, T purple (magenta), S green, Z red, J blue, L orange
  (sources differ only in names). ([tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline),
  [Hard Drop Guideline](https://harddrop.com/wiki/Tetris_Guideline))
- Ghost piece shown as outline or semi-transparent. ([tetris.wiki Guideline](https://tetris.wiki/Tetris_Guideline))

## Layout rules (inference from ux-foundations.md + game-ui-patterns.md)
1. **Board is the hero**: largest, centred, highest contrast. Nothing overlaps it except short
   centred status text (START / PAUSED / GAME OVER) that the player must read.
2. **Group by meaning** (Gestalt proximity/common region):
   right side = *what's coming* (NEXT, CHAOS countdown); left side = *how I'm doing* (SCORE, LEVEL, LINES,
   COMBO) and *what I can use* (charges, selected power-up, FREEZE time).
3. **Label + value** pairs, label small/dim, value large/bright (2–3 sizes total).
4. **Temporary events near the board** (combo pop, "CHAOS: REVERSE") so the eye doesn't leave it.
5. **One colour = one meaning**: piece colours only for pieces; one accent colour for warnings (CHAOS);
   don't reuse a piece colour for UI text.

## Sketch for 640×480 (board at x=220..420, y=50..450 as in vga_renderer)
```
x: 0      200 220            420 440        640
   SCORE        +------------+   NEXT
   001200       |            |   [piece]
   LEVEL 03     |   board    |
   LINES 024    |  200×400   |   CHAOS IN 12
   COMBO x2     |            |   (REVERSE 3s)
   BOMB  ■■□    |            |
   FREEZE ■□□   |            |   FREEZE 4s
   SW1: BOMB    +------------+
```
(Placement proposal only; miranassasi owns the renderer, #31/#56.)

## CHAOTETRIS now
- Palette in `rtl/video/vga_renderer.v` already follows the standard colour assignment.
- Contrast vs empty cell `12'h013` (computed with the WCAG formula): I 11.2, O 12.3, S 8.7, L 7.0, J 5.4,
  Z 4.9, T 4.8 — all ≥ 3:1 ✔. Board border `12'h346` is only 1.9:1 → frame is faint on a projector.
- S (green) vs Z (red) differ only 1.8:1 and are a red–green pair → see accessibility.md.

## Gaps (proposals)
- Brighten the border (e.g. `12'h79b`) — cheap, renderer only.
- Locked cells keep only colour; an inner 1-px highlight per cell would help shape reading (optional).
