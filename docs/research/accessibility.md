# Accessibility for a demo screen

## Colour
- Never carry essential information by colour alone; pair it with shape, position or text.
  ([Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/full-list/),
  [XAG 102](https://docs.xbox.com/build/game-principles/accessibility/xag-deep-dives/xag-102-contrast.md))
- Red + green together commonly fail for colour-blind players.
  ([XAG 102](https://docs.xbox.com/build/game-principles/accessibility/xag-deep-dives/xag-102-contrast.md))
- Contrast: text 4.5:1, large text / UI parts 3:1.
  ([WCAG 1.4.3](https://www.w3.org/WAI/WCAG21/Understanding/contrast-minimum.html))

## Text size
- Xbox minimum body text height: 26 px at 1080p on a TV (console), 18 px for PC at 1080p; allow scaling to 200%.
  Sentence case is easier to read than ALL CAPS. ([XAG 101](https://docs.xbox.com/build/game-principles/accessibility/xag-deep-dives/xag-101-text-display.md))
- **Inference for us:** 640×480 is shown on a 1920×1080 projector at ~2.25× vertical scale. A 5×7 font
  drawn at 2× (14 px tall) becomes ~31 px → above the 26 px TV minimum. 1× (7 px → ~16 px) is too small
  for the audience. Our tiny font is caps-only; that is acceptable for short labels.

## Flashing
- Nothing flashes more than **3 times per second** (or stays below the general/red flash thresholds).
  ([WCAG 2.3.1](https://www.w3.org/WAI/WCAG21/Understanding/three-flashes-or-below-threshold.html))
- Large flashing areas (~20 % of the screen or more) and saturated red flashes are the risky ones; remove
  the trigger rather than adding a warning.
  ([XAG 118](https://docs.xbox.com/build/game-principles/accessibility/xag-deep-dives/xag-118-photosensitivity.md))
- Avoid flickering images and repetitive high-contrast patterns.
  ([Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/full-list/))

## CHAOTETRIS gaps (proposals)
- Line-clear / CHAOS effects: blink at ≤ 2 Hz (toggle every ≥ 250 ms = 15 frames), keep them inside the board
  or a small panel, avoid full-screen red.
- CHAOS mode must show *text* ("REVERSE" / "FAST"), not only a colour tint.
- Power-up selection (SW1): show the selected name, not only a coloured box.
