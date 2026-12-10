# CHAOTETRIS — Demo video script (≤ 7 min) · #39

The course asks for a video of **at most 7 minutes** that shows the **team intro**, the **block diagram**
and a **demo of the working project**. Target 6:00–6:30 so there is room to spare.
Upload it outside git (YouTube unlisted or Drive) and put the link in [media/VIDEOS.md](../../media/VIDEOS.md).

## Recording setup

- Two sources:
  - **A:** a phone on a stand, pointing at the monitor, with the board and controller in view
  - **B:** a screen recording of the slides
- A capture card for VGA is not needed.
- Lock the phone camera at 60 fps if it can. At 30 fps the monitor may flicker on video.
- Use the final `main` bitstream. SETTINGS defaults: CHAOS NORMAL, SFX 3, MUSIC 3.
- Program the board first, then start `scripts/host/run_bridge.py`.
- Record the laptop audio, or add the music and SFX afterwards.
- One person speaks. Each member says their own line in the intro.

## Shot list

| Time | Shot | Show | Say (key points) |
|---|---|---|---|
| 0:00–0:20 | B | Title slide | "CHAOTETRIS: a falling-block arcade game in pure Verilog on the Nexys A7-100T, by PingPeem Fanclub Official TH." |
| 0:20–0:50 | A (faces) or B | Members slide | Each member: name + the modules they built (one sentence each). |
| 0:50–1:40 | B | Block diagram (`media/ui` or the slides) | Input (buttons, laptop bridge over UART) → control (menu, timers, LFSR / 7-bag, CHAOS, power-ups) → game core (`game_fsm` is the only writer of the 10×20 board; tetromino, collision, line_clear, score) → video (`vga_sync` + `vga_renderer`, no frame buffer) and 7-seg. One 100 MHz clock with enable pulses. |
| 1:40–2:00 | A | Main menu, then SETTINGS | Menu, SETTINGS rows (start level, 7-bag / LFSR, CHAOS OFF / NORMAL / HARD, ghost, volumes). |
| 2:00–3:00 | A, close on the monitor | Play: D-pad move, A rotate at a wall (wall kick), ↓ soft drop, B hard drop, clear 2+ lines | Ghost piece, SRS wall kicks, hard drop. Line-clear burst + banner; score on the 7-seg, COMBO bonus. |
| 3:00–3:50 | A | X = BOMB: steer it, it clears 3×3. Then Y = FREEZE | +1 charge every 5 lines (LED0–3). FREEZE stops auto-fall for 5 s and blinks in the last 2 s. |
| 3:50–4:50 | A | Flip SW2 (demo timer) → CHAOS IN countdown + bar → pink 3-2-1 → CHAOS REVERSE or FAST (orange); music changes | Wait 30 / 25 / 20 s by level (HARD 15 / 13 / 10 s), counted after each event; 5–7 s long; picked by an LFSR. SW2 makes the game clock 4× faster for the demo. |
| 4:50–5:10 | A | SW15 pause → resume | Pause gates every timer enable; the clock never stops. |
| 5:10–5:40 | A | Top out → GAME OVER, NEW RECORD → RESTART | The high score survives RESTART / SW0; CPU_RESET clears it. |
| 5:40–6:15 | B | Verification slide + GitHub Actions (4 green checks) | 24 self-checking testbenches in CI on every PR; tests written first plus mutation checks; timing closed from −3.917 ns to +0.335 ns. |
| 6:15–6:30 | B | Thank-you slide | Repo link. |

## Checklist before upload

- [ ] Length ≤ 7:00 (aim 6:30)
- [ ] Shows: team intro · block diagram · working demo
- [ ] The monitor is readable: HUD text, CHAOS bar, banner
- [ ] Every member appears or speaks in the intro
- [ ] No student IDs on screen in a public upload (use unlisted if the course needs them)
- [ ] Link added to `media/VIDEOS.md` and submitted on LEB2
