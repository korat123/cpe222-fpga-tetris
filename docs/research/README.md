# docs/research/ — knowledge library

Short, sourced notes so nobody has to re-research the same question. Read the relevant file **before**
designing a rule or a screen, and use [`ui-review-checklist.md`](ui-review-checklist.md) before any UI PR.

| File | Use it when you… |
|---|---|
| [`game-flow.md`](game-flow.md) | design the start menu, pause, game over / top-out |
| [`randomizer.md`](randomizer.md) | touch piece randomness (lfsr, first piece, next queue) |
| [`spawn-preview-hold.md`](spawn-preview-hold.md) | change spawn position, next preview (#30), hold (#59) |
| [`rotation-scoring-speed.md`](rotation-scoring-speed.md) | change rotation, scoring, level speed, lock, auto-repeat |
| [`ux-foundations.md`](ux-foundations.md) | lay out any screen (heuristics, hierarchy, contrast, type) |
| [`game-ui-patterns.md`](game-ui-patterns.md) | design HUD, feedback, hints, status screens |
| [`falling-block-ui.md`](falling-block-ui.md) | design the CHAOTETRIS screen itself |
| [`accessibility.md`](accessibility.md) | pick colours, sizes, flashing effects |
| [`vga-ui-constraints.md`](vga-ui-constraints.md) | turn a mock-up into Verilog on 640×480 |
| [`ui-review-checklist.md`](ui-review-checklist.md) | check a UI change before opening the PR |

## Rules for this folder
- Every claim has a source link. If sources disagree, say so. Mark your own reasoning as **inference**.
- Each file ends with **CHAOTETRIS now** (what the code does, checked against the RTL) and **Gaps**
  (proposals with issue numbers). A gap is a proposal — the module owner decides.
- We borrow *rule ideas and design principles* only. CHAOTETRIS is our own game: never copy another
  game's name, logo, art, music, screen layout or assets.
- Keep files short (< ~150 lines). Add a row to the table above when you add a file.
- Notes were collected on 2026-12-09; the "CHAOTETRIS now" parts match main `fd1d564` + PR #103.
