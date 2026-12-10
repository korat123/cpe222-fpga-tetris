# CHAOTETRIS: FPGA Arcade Falling-Block Game

CPE222 Digital Electronics and Logic Design — final project by **PingPeem Fanclub Official TH**.
An arcade falling-block game written entirely in Verilog on the Digilent **Nexys A7-100T** (no CPU, no software), shown on VGA 640×480.
Signature features: **BOMB** and **FREEZE** power-ups (1 charge per 5 cleared lines), a **CHAOS** event 30 s after the last one ends, sooner and
longer at higher levels (reversed controls or double speed for 5–7 s), **COMBO** bonus, and a demo timer switch. Play with a laptop keyboard or
game controller (via a small host bridge over USB-UART) or with the board buttons as backup.

![CI](../../actions/workflows/ci.yml/badge.svg)

## Team
| Member | GitHub | Owns |
|---|---|---|
| Korat Keaukob | @korat123 | tetromino, collision, line_clear, board_memory (core gameplay/movement) + tests, input path: uart_rx, host_input, button_control + host bridge (`scripts/host/bridge.py`) |
| Nassasi Treesuptavee | @miranassasi | vga_sync, vga_renderer (VGA timing, UI layout, visual effects, pause/effect overlays) + monitor tests |
| Teerawit Ekwonganan | @Atom7792 | game_fsm, lfsr, chaos_controller, timers (incl. pause gating) + timing tests |
| Pornnapat Poonpolsub | @penguinnoiii | powerup_controller (charges, bomb/freeze), testbenches & verification evidence |
| Pholawath Channukool | @XbunGam | score_combo, seven_segment, tetris_top, constraints, README, report, demo video |

Ownership is the default; tasks can be taken over openly (see [CONTRIBUTING.md](CONTRIBUTING.md)). Actual contributions: [docs/CONTRIBUTIONS.md](docs/CONTRIBUTIONS.md).

## Quick start
- **New here?** Start with [docs/GETTING-STARTED.md](docs/GETTING-STARTED.md) (what each module does, glossary, your first task), then [CONTRIBUTING.md](CONTRIBUTING.md) (Thai, issue → branch → PR workflow).
- **Install tools / run tests / read waveforms:** [docs/TOOLS.md](docs/TOOLS.md).
- **Simulate:** `bash scripts/sim/run_all.sh` (needs Icarus Verilog) — or just push and let CI run it.
- **Vivado:** Tcl Console → `source scripts/vivado/create_project.tcl` → open `build/vivado/tetris.xpr`.
- **Play:** program the bitstream first, then double-click `scripts/host/run_bridge.py` (or `py scripts/host/bridge.py`) and plug in a controller ([scripts/host/README.md](scripts/host/README.md)). Music files are not in the repo: put `normal.mp3` / `chaos.mp3` in `%USERPROFILE%\Music\CHAOTETRIS_MUSIC`.
- **Rules for humans and AI agents:** [AGENTS.md](AGENTS.md).

## Repository map
| Folder | What lives there |
|---|---|
| `rtl/` | Synthesizable Verilog, one module per file (`common`, `io`, `video`, `game`, `features`, `top`) |
| `tb/` | Self-checking testbenches mirroring `rtl/` |
| `constraints/` | The single Nexys A7 XDC |
| `scripts/` | Vivado, simulation, CI and GitHub scripts; `scripts/host/` = laptop keyboard/controller bridge |
| `docs/` | Interfaces, architecture, testing, meetings, decisions, proposal, report, slides |
| `media/` | Small images (waveforms, board photos, UI); video links in `media/VIDEOS.md` |

## Controls
Main input: a game controller through the laptop bridge (keyboard works too) — see [docs/input-controller.md](docs/input-controller.md).

| Action | Controller (Xbox / PlayStation) | Keyboard |
|---|---|---|
| Move left / right | D-pad or left stick | ← / → (A / D) |
| Soft drop | D-pad ↓ | ↓ (S) |
| Rotate (menus: select) | A / ✕ | ↑ (W), Enter |
| Hard drop | B / ○ | Space (menus: select) |
| BOMB / FREEZE | X / □ · Y / △ | B (Q) · F (E) |
| Menus: move | D-pad ↑ / ↓ | ↑ / ↓ |

Pause and back-to-menu are on the board only (SW15, SW0).

| Board control | Action |
|---|---|
| BTNL / BTNR | move left / right (backup) |
| BTNU | rotate (backup); menus: move up |
| BTND | soft drop (backup); menus: move down |
| BTNC | tap = swap BOMB/FREEZE (menus: select), hold 0.4 s = use the selected power-up (backup) |
| SW0 | back to the main menu (keeps the high score; CPU_RESET clears it) |
| SW2 | demo timer (game clock 4× faster, for showing CHAOS quickly) |
| SW15 | pause (ON = paused) |

7-segment = score · LEDs = power-up / chaos status, LED15 = host link.

### LED status

| LED(s) | Meaning | On when |
|---|---|---|
| LED[3:0] | Available power-up charges (unsigned count) | Shows 0–5 charges |
| LED4 | FREEZE active | Freeze timer is running |
| LED5 | CHAOS active | Reversed controls or double-speed fall is active |
| LED[14:6] | Reserved | Always off |
| LED15 | Host link | A valid laptop/controller link is active |

## Status
- **2026-12-10: complete and running on the board** (Nexys A7-100T, Vivado 2024.2, WNS +0.34 ns). Demo 2026-12-11.
- Core game: 7 pieces (7-bag or LFSR), SRS rotation with wall kicks, ghost piece, soft + hard drop, line clear with a burst
  animation, score / level / combo, high score, main menu + SETTINGS, pause, game over.
- Signature features: BOMB and FREEZE power-ups (+1 charge per 5 lines), CHAOS events (reversed controls or double speed)
  that come faster with the level (OFF / NORMAL / HARD in SETTINGS), COMBO bonus, demo timer (SW2).
- Laptop bridge: controller / keyboard in, sound effects + music out (UART both ways).
- Built in but off: lock delay (`LOCK_DELAY_CLKS = 0` in `tetris_top`). Not done: counter-clockwise rotate, hold piece.
- Tests: 24 self-checking testbenches in CI (layout, Verilator lint, Icarus sim, Yosys synth) on every PR.
  Module status: [rtl/README.md](rtl/README.md).

## References and credits
Everything in `rtl/`, `tb/` and `scripts/` was written by the team. Outside sources we used or followed:

| What | Source | Used for |
|---|---|---|
| Tetris (A. Pajitnov, 1984) | https://tetris.com/history-of-tetris | the falling-block game idea |
| Tetris Guideline, Super Rotation System | https://tetris.wiki/Tetris_Guideline , https://tetris.wiki/Super_Rotation_System | piece shapes, SRS rotation and wall-kick table, ghost, hard drop, fall speeds ([docs/research/](docs/research/)) |
| Nexys A7 Reference Manual (Digilent) | https://digilent.com/reference/programmable-logic/nexys-a7/reference-manual | board I/O, VGA port, 7-segment, USB-UART |
| Nexys A7-100T master XDC (Digilent, MIT) | https://github.com/Digilent/digilent-xdc | pin assignments in `constraints/nexys_a7_100t.xdc` ([THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)) |
| VGA 640×480 @ 60 Hz timing | http://tinyvga.com/vga-timing/640x480@60Hz | `vga_sync` porch and sync values |
| AMD Vivado 2024.2, Icarus Verilog, Verilator, Yosys | vendor / project sites | synthesis, simulation, lint, CI synthesis |
| pygame, pyserial | https://www.pygame.org , https://pyserial.readthedocs.io | laptop bridge: controller, keyboard, sound, serial port |
| Sound effects | made by team member XbunGam (`media/sfx/`) | in-game sound effects |
| Music (2 tracks, not in the repo) | Tetris theme song by Hirokazu Tanaka [link (NOT OFFICIAL)](https://youtu.be/NmCCQxVBfyM?si=wIzSP9MlToPYJA66) Tetoris / Kasane Teto by Hiiragi Magnetite [link](https://youtu.be/Soy4jGPHr3g?si=274SlQhX0vyIT5GQ) | background music during play and during CHAOS |

---
© 2026 PingPeem Fanclub Official TH. All rights reserved. Coursework for CPE222 — not licensed for reuse in coursework.
