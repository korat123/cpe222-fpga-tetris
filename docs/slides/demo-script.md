# CHAOTETRIS — Demo script (≤ 7 min) · #38

Live demo on the board, 2026-12-11. One person plays, one person talks; swap if you like.
Fill in the speaker names yourselves. Times are targets; the total leaves 1 min spare.

## Before the demo (10 min before, at the table)

- [ ] Nexys A7 on USB (power + programming + UART on one cable), VGA monitor on, speakers on the laptop.
- [ ] Program the latest `main` bitstream (Vivado Hardware Manager → Program Device).
      Program FIRST, then start the bridge: a bridge left open while the board is re-programmed
      can play the 3 s MUSIC preview by itself.
- [ ] Press **CPU_RESET** once (clears the high score; the menu should show an empty board).
- [ ] Double-click `scripts/host/run_bridge.py`. The window must show **Status: Connected** and LED15 on.
      Music needs `normal.mp3` and `chaos.mp3` in `%USERPROFILE%\Music\CHAOTETRIS_MUSIC`.
- [ ] Plug in the controller (wired is safer than Bluetooth). It works even when the bridge window is
      not selected; the keyboard only works while it is selected.
- [ ] SETTINGS: CHAOS NORMAL, GHOST ON, SFX 3, MUSIC 3 (defaults; leave MUSIC alone). Switches SW0, SW2, SW15 all **down**.
- [ ] Controller: D-pad move (↓ soft drop, ↑ menus), A rotate / menu select, B hard drop, X BOMB, Y FREEZE.
- [ ] Backup: if the laptop link fails, play with the board buttons (BTNL/R move, BTNU rotate,
      BTND soft drop, BTNC tap = swap BOMB/FREEZE, hold = use it). Backup video: media/VIDEOS.md.

## Running order

| Time | Who | Show on the board | Say (key points) |
|---|---|---|---|
| 0:00–0:45 | ___ | Main menu (title, HIGH, falling pieces behind) | CHAOTETRIS = falling-block game in pure Verilog on the Nexys A7: no CPU, no software; VGA 640×480, 7-seg score, LEDs. |
| 0:45–1:30 | ___ | ↓ to SETTINGS, show the rows (change MUSIC only if asked: a 3 s preview plays), back, START GAME | Menus read UP/DOWN/select from the controller, the laptop or the board; SETTINGS sets start level, 7-bag or LFSR, CHAOS (OFF / NORMAL / HARD), ghost, demo timer, volumes. The laptop only forwards keys and plays sound; all game logic is on the FPGA. |
| 1:30–2:45 | ___ | D-pad move, A rotate against a wall (wall kick), ↓ soft drop, B hard drop, clear 2+ lines | SRS rotation with wall kicks, ghost piece, hard drop (lock delay is built in but off). Line-clear burst (sparkles + shake, the game does not stop), DOUBLE/TRIPLE banner beside the board, COMBO bonus, score on the 7-seg. HUD: left = power-ups + CHAOS, right = NEXT / LEVEL / LINES / COMBO / HIGH; the hints show the pad buttons. |
| 2:45–3:45 | ___ | X = BOMB (steer the 1-cell bomb, it clears 3×3 where it lands), then Y = FREEZE | +1 charge per 5 lines (LED0–3). BOMB and FREEZE are requests; only `game_fsm` changes the board. FREEZE stops auto-fall for 5 s (LED4); the board blinks slowly in the last 2 s. |
| 3:45–4:45 | ___ | Flip **SW2** (demo timer) → CHAOS IN countdown + bar → 3-2-1 in pink → CHAOS in orange (reversed or double speed); music changes | Wait 30 / 25 / 20 game-seconds by level (HARD 15 / 13 / 10), counted after each event; the event lasts 5–7 s, chosen by an LFSR. SW2 makes the game clock 4× faster so we do not wait. Pause with SW15 to show the timers stop. |
| 4:45–5:30 | ___ | Let the stack reach the top → GAME OVER, NEW RECORD | High score kept through RESTART / MAIN MENU / SW0; CPU_RESET clears it. |
| 5:30–6:00 | ___ | (slides or laptop) testbench run / Vivado timing | 24 self-checking testbenches in CI on every PR, tests written first and checked with mutations; timing closed from −3.917 ns to positive WNS (now +0.34 ns) by pipelining the collision check. |
| 6:00–7:00 | all | — | Questions. |

## If something goes wrong

- Bridge shows Disconnected → re-plug USB; the bridge reconnects by itself within 1 s.
- No sound → check the laptop volume and SFX/MUSIC in SETTINGS (the bridge window shows "Volume from board").
- Game stuck or odd → SW0 back to the menu (keeps the high score), or CPU_RESET.
- Board does not respond at all → re-program the bitstream, then CPU_RESET.
