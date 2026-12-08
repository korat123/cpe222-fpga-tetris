# Game UI patterns: HUD, feedback, hints, status screens

## Four kinds of game UI (Fagerholt & Lorentzon, "Beyond the HUD", Chalmers 2009)
Classified by *is it in the game fiction?* and *is it in the game space?*
([thesis PDF](https://publications.lib.chalmers.se/records/fulltext/111921.pdf),
summary in [Game Developer: UI design in video games](https://gamedeveloper.com/design/user-interface-design-in-video-games))
- **Non-diegetic** — overlay only the player sees (classic HUD: score, next piece). ← CHAOTETRIS is all this.
- **Diegetic** — part of the world (a cockpit gauge).
- **Spatial** — drawn in the game space but not part of the fiction (outline around a target, ghost piece).
- **Meta** — fiction shown as an overlay (screen cracks when hit). A screen-edge tint during CHAOS is this idea.

## Feedback ("visibility of system status")
- Give feedback immediately for every action and state change.
  ([NN/g 10 heuristics](https://www.nngroup.com/articles/ten-usability-heuristics/))
- Hodent's game-UX framework splits **usability** (pillars include *signs and feedback*, *clarity*,
  *form follows function*) and **engage-ability**. ([PocketGamer.biz interview](https://www.pocketgamer.biz/interview/76630/celia-hodent-on-the-importance-of-cognitive-science-and-a-ux-framework-to-improve-your-game/);
  full list: *The Gamer's Brain*, [Routledge](https://www.routledge.com/The-Gamers-Brain-How-Neuroscience-and-UX-Can-Impact-Video-Game-Design/Hodent/p/book/9780367638184) — not read in full)
- "Juice" (Jonasson & Purho, *Juice it or lose it*, 2012 talk): small extra reactions (flash, shake, scale
  pop, particles, sound) make simple actions feel good. **Not verified from a source in this pass** —
  watch the talk before quoting it.

## Hints and onboarding
- Offer help in context instead of a long tutorial. ([NN/g 10 heuristics](https://www.nngroup.com/articles/ten-usability-heuristics/))
- Let players see/recall controls during play; contextual tips; practice without failure.
  ([Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/full-list/))
- Put essential temporary information in the player's eye-line (near the board).
  ([Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/full-list/))

## Status screens (inference from the sources above)
| State | Must show | Why |
|---|---|---|
| Start | empty board + how to start | heuristic 1, 6 |
| Playing | board, next, score/level, charges, timers | heuristic 1 |
| Paused | "PAUSED" clearly, optionally dimmed board | heuristic 1, 3 |
| Game over | "GAME OVER" + final score + how to restart | heuristic 1, 9 |

## CHAOTETRIS gaps (proposals for #31 / #56, owner miranassasi)
- **Power-up hint:** show charges as icons near the board, highlight the SW1-selected one, flash/brighten
  when a charge is earned (≤ 3 Hz), show "NO CHARGE" if BTNC is pressed with 0. Korat will only board-test
  BOMB/FREEZE once this exists.
- **CHAOS:** countdown (seconds to next event) + which effect is active ("REVERSE" / "FAST") while active.
- **FREEZE:** remaining seconds next to the board.
- **Start:** "PRESS BTNU" (or START) text in the empty board.
