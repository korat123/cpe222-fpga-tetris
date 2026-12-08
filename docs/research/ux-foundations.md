# UX foundations (for any screen)

## Nielsen's 10 usability heuristics → game screen
Source: [NN/g 10 heuristics](https://www.nngroup.com/articles/ten-usability-heuristics/); game examples from
[NN/g heuristics applied to video games](https://www.nngroup.com/articles/usability-heuristics-applied-video-games/).
| # | Heuristic | On a game screen |
|---|---|---|
| 1 | Visibility of system status | always show state: playing / paused / game over, score, charges, timers; feedback immediately |
| 2 | Match the real world | words players know ("NEXT", "LEVEL"); left button moves left |
| 3 | User control & freedom | clear way out: pause, reset |
| 4 | Consistency & standards | same colour/position for the same thing everywhere; follow genre conventions |
| 5 | Error prevention | e.g. confirm before quitting; ignore impossible inputs safely |
| 6 | Recognition over recall | show controls/hints in context instead of a long tutorial |
| 7 | Flexibility & efficiency | shortcuts for experts (keyboard via bridge) without confusing beginners |
| 8 | Aesthetic & minimalist design | every extra item competes with the board |
| 9 | Help recover from errors | say what is needed ("NO CHARGES") rather than doing nothing |
| 10 | Help & documentation | short, task-focused, ideally on screen |

## Visual hierarchy
- Hierarchy guides the eye with **colour/contrast, scale and grouping**; it is about contrast between an
  element and its context. ([NN/g visual hierarchy](https://www.nngroup.com/articles/visual-hierarchy-ux-definition/))
- Make the most important element the largest; at most ~2 large elements; ≤ 3 contrast levels;
  2–3 type sizes. ([NN/g visual hierarchy](https://www.nngroup.com/articles/visual-hierarchy-ux-definition/),
  [NN/g visual design principles](https://www.nngroup.com/articles/principles-visual-design/))
- Don't use colour as the only signal. ([NN/g visual hierarchy](https://www.nngroup.com/articles/visual-hierarchy-ux-definition/))
- **Squint test:** blur the screen (or step back); the first thing you see should be the most important.
  ([NN/g visual hierarchy](https://www.nngroup.com/articles/visual-hierarchy-ux-definition/))

## Gestalt grouping
Similarity, proximity, common region (a box/container — use sparingly), figure/ground, closure,
continuation, symmetry. Things close together read as one group.
([NN/g visual design principles](https://www.nngroup.com/articles/principles-visual-design/))

## Contrast numbers
- Text 4.5:1, large text 3:1 (WCAG AA); 7:1 for AAA.
  ([WCAG 1.4.3](https://www.w3.org/WAI/WCAG21/Understanding/contrast-minimum.html))
- Xbox: same 4.5:1 / 3:1; measure against the lowest-contrast part of a busy background.
  ([XAG 102](https://docs.xbox.com/build/game-principles/accessibility/xag-deep-dives/xag-102-contrast.md))

## CHAOTETRIS now / gaps
- Largest element = board (200×400 px) ✔. Score/level/combo labels and status text come with #90.
- Use the squint test on the projector screenshot before each UI PR (see checklist).
