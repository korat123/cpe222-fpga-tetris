# UI review checklist (run before every UI PR)

Each item links to the reason. Tick in the PR description.

**Readability**
- [ ] Squint test / view from 2 m on the projector: board is seen first. ([ux-foundations](ux-foundations.md))
- [ ] Text drawn at ≥ 2× scale (≥ ~30 px on a 1080p projector). ([accessibility](accessibility.md))
- [ ] Text and key UI ≥ 4.5:1 (text) / 3:1 (shapes) against their background. ([accessibility](accessibility.md))
- [ ] At most 2–3 text sizes and ≤ 3 contrast levels. ([ux-foundations](ux-foundations.md))

**State & feedback**
- [ ] Every game state is visible: START / playing / PAUSED / GAME OVER. ([game-flow](game-flow.md))
- [ ] Every button press has a visible result within one frame (or a "can't" message). ([game-ui-patterns](game-ui-patterns.md))
- [ ] Charges, selected power-up, FREEZE time, CHAOS countdown/effect are shown when they matter.
- [ ] Control hints name the demo's main input (controller: A / B / X / Y / D-pad), text only. ([game-ui-patterns](game-ui-patterns.md))
- [ ] Nothing is shown for a state that is off (e.g. CHAOS OFF, game over) as if it were running.

**Meaning**
- [ ] No information by colour alone (text or shape too); no red-vs-green only distinctions. ([accessibility](accessibility.md))
- [ ] Piece colours used only for pieces; one accent colour for warnings. ([falling-block-ui](falling-block-ui.md))
- [ ] Related items grouped (proximity / one panel); temporary events near the board.

**Safety**
- [ ] Nothing flashes faster than 3 Hz; no large full-screen red flashes. ([accessibility](accessibility.md))

**Engineering**
- [ ] Coordinates table in the PR; tb_vga_renderer checks each new box.
- [ ] Vivado `check_timing.py` WNS ≥ 0. ([vga-ui-constraints](vga-ui-constraints.md))
- [ ] Board photo in `media/ui/` and a projector check before merge.
- [ ] Original look only — no other game's logo, name, art or exact layout. ([README](README.md))
