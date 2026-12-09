#!/usr/bin/python3
"""bridge.py — CHAOTETRIS host bridge: laptop keyboard / game controller -> FPGA over USB-UART.

Spec: docs/input-controller.md (sections 3, 4, 6, 7). The laptop is only a "controller adapter":
it reads which keys are held and sends ONE byte with all of them. There is NO game logic here —
the FPGA (host_input -> button_control -> game_fsm) decides what every key does.

Two bytes (115200 baud, 8N1), sent when the state changes AND every 50 ms as a heartbeat:
    key byte    bit  7 6   5      4     3          2       1      0
                     1 0   FREEZE BOMB  SOFT_DROP  ROTATE  RIGHT  LEFT
    extra byte       1 1   (5..3 reserved, 0)   SELECT     HARD   UP      (#113: UP moves menus up,
                                                    HARD = hard drop, SELECT = menu select)
    0x80 = nothing held, 0x81 = LEFT, 0x89 = LEFT + SOFT_DROP; 0xC1 = UP, 0xC2 = HARD (pad B),
    0xC6 = HARD + SELECT (Space), 0xC0 = none.

The FPGA answers on the other wire with game status bytes (protocol v2, rtl/io/host_status.v);
sound.py turns them into sound effects and music.

Usage (Windows):  py scripts/host/bridge.py [--port COM5] [--dry-run] [--list-pad]
                  [--sfx-dir DIR] [--music-normal MP3] [--music-chaos MP3] [--no-sound] [--sound-demo]
Needs: py -m pip install pygame pyserial   (Python 3.10+)
"""
from __future__ import annotations

import argparse
import os
import sys
import threading
import time

# controller input keeps working while another window (e.g. Vivado) has focus
os.environ.setdefault("SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS", "1")
os.environ.setdefault("PYGAME_HIDE_SUPPORT_PROMPT", "1")

import pygame  # noqa: E402  (must come after the environment variables above)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sound  # noqa: E402

try:
    import serial
    from serial.tools import list_ports
except ImportError:  # --dry-run and --list-pad still work without pyserial
    serial = None
    list_ports = None

# ---------------------------------------------------------------------------------------------
# Settings — change the keys here (docs/input-controller.md section 3)
# ---------------------------------------------------------------------------------------------
LEFT, RIGHT, ROTATE, SOFT_DROP, BOMB, FREEZE, UP, HARD_DROP, SELECT = range(9)  # 0..5 = bit in the key byte;
ACTION_NAMES = ("LEFT", "RIGHT", "ROTATE", "SOFT_DROP", "BOMB", "FREEZE", "UP", "HARD", "SELECT")  # UP..: extra byte

KEYMAP = {                      # keyboard key -> action or actions (main key, backup key)
    pygame.K_LEFT: LEFT,       pygame.K_a: LEFT,
    pygame.K_RIGHT: RIGHT,     pygame.K_d: RIGHT,
    # up arrow: rotates in play; in a menu UP wins and moves the arrow up (#113)
    pygame.K_UP: (ROTATE, UP), pygame.K_w: (ROTATE, UP),
    pygame.K_RETURN: ROTATE,   pygame.K_KP_ENTER: ROTATE,  # also menu select
    pygame.K_SPACE: (HARD_DROP, SELECT),  # hard drop in play, select in a menu (#113); pad B = HARD only
    pygame.K_DOWN: SOFT_DROP,  pygame.K_s: SOFT_DROP,
    pygame.K_b: BOMB,          pygame.K_q: BOMB,
    pygame.K_f: FREEZE,        pygame.K_e: FREEZE,
}
QUIT_KEY = pygame.K_ESCAPE

PADMAP = {                      # game controller (SDL numbering; check yours with --list-pad)
    "buttons": {0: ROTATE,      # Xbox A / PlayStation Cross
                1: HARD_DROP,   # Xbox B / PlayStation Circle (#113)
                2: BOMB,        # Xbox X / PlayStation Square
                3: FREEZE},     # Xbox Y / PlayStation Triangle
    "hat": 0,                   # D-pad: left/right = move, down = soft drop, up = UP (menus only)
    "stick_x": 0,               # left stick axes: tilt left/right = move, tilt down = soft drop
    "stick_y": 1,
    "deadzone": 0.5,            # tilt more than half way to count
}

BAUD = 115200
HEARTBEAT_S = 0.050             # resend the state every 50 ms (FPGA times out after 250 ms)
RECONNECT_S = 1.0               # try to (re)open the port every second while disconnected
FTDI_VID = 0x0403               # Digilent boards use an FTDI FT2232 USB-UART
RELEASE_ALL = 0x80
RELEASE_EXT = 0xC0
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DEFAULT_SFX_DIR = os.path.join(REPO, "media", "sfx")


# ---------------------------------------------------------------------------------------------
# Pure helpers (no hardware needed — easy to test)
# ---------------------------------------------------------------------------------------------
def encode_state(actions: set[int]) -> int:
    """Held actions -> key byte: header 10 in bits 7..6, one bit per action (UP is not here)."""
    byte = 0x80
    for a in actions:
        if a < UP:
            byte |= 1 << a
    return byte


def encode_ext(actions: set[int]) -> int:
    """Held actions -> extra-key byte: header 11, bit 0 = UP, bit 1 = HARD, bit 2 = SELECT, bits 5..3 = 0."""
    return (0xC0 | (1 if UP in actions else 0) | (2 if HARD_DROP in actions else 0)
            | (4 if SELECT in actions else 0))


def describe(byte: int) -> str:
    names = ACTION_NAMES[:UP] if byte >> 6 == 0b10 else ACTION_NAMES[UP:]
    held = [name for bit, name in enumerate(names) if byte & (1 << bit)]
    return " + ".join(held) if held else "(nothing)"


def volume_line(byte: int | None) -> str:
    """Bridge window line for the last SETTINGS volume byte (10 mmm sss) from the board."""
    if byte is None:
        return "Volume from board: none yet"
    sfx, music = min(byte & 7, 5), min((byte >> 3) & 7, 5)
    return f"Volume from board: SFX {sfx}/5  MUSIC {music}/5 (byte 0x{byte:02X})"


def key_actions(key: int) -> tuple:
    """Keyboard key -> the actions it holds (KEYMAP values are one action or a tuple)."""
    a = KEYMAP.get(key, ())
    return a if isinstance(a, tuple) else (a,)


class KeyboardState:
    """Tracks held keys from KEYDOWN/KEYUP events (works only while the window has focus)."""

    def __init__(self) -> None:
        self.held_keys: set[int] = set()

    def handle(self, event: pygame.event.Event) -> None:
        if event.type == pygame.KEYDOWN and event.key in KEYMAP:
            self.held_keys.add(event.key)
        elif event.type == pygame.KEYUP:
            self.held_keys.discard(event.key)
        elif event.type == getattr(pygame, "WINDOWFOCUSLOST", -1):
            self.held_keys.clear()      # no KEYUP arrives after focus is lost: never leave keys stuck

    def actions(self) -> set[int]:
        return {a for k in self.held_keys for a in key_actions(k)}


def pad_actions(pads: list) -> set[int]:
    """Current actions from every connected controller (OR-ed together)."""
    acts: set[int] = set()
    dz = PADMAP["deadzone"]
    for js in pads:
        for button, action in PADMAP["buttons"].items():
            if button < js.get_numbuttons() and js.get_button(button):
                acts.add(action)
        if PADMAP["hat"] < js.get_numhats():
            hx, hy = js.get_hat(PADMAP["hat"])
            if hx < 0: acts.add(LEFT)
            if hx > 0: acts.add(RIGHT)
            if hy < 0: acts.add(SOFT_DROP)
            if hy > 0: acts.add(UP)
        if max(PADMAP["stick_x"], PADMAP["stick_y"]) < js.get_numaxes():
            x, y = js.get_axis(PADMAP["stick_x"]), js.get_axis(PADMAP["stick_y"])
            if x < -dz: acts.add(LEFT)
            if x > dz: acts.add(RIGHT)
            if y > dz: acts.add(SOFT_DROP)
    return acts


def find_board_port() -> tuple[str | None, list[str]]:
    """Return (port, all candidate descriptions). Port is None unless exactly one candidate."""
    if list_ports is None:
        return None, []
    cands = []
    for p in list_ports.comports():
        text = f"{p.description} {p.manufacturer or ''}".lower()
        if p.vid == FTDI_VID or "digilent" in text or "ft2232" in text:
            cands.append(p)
    names = [f"{p.device} ({p.description})" for p in cands]
    return (cands[0].device if len(cands) == 1 else None), names


# ---------------------------------------------------------------------------------------------
# Link to the board (real serial port, or printing for --dry-run)
# ---------------------------------------------------------------------------------------------
class SerialLink:
    def __init__(self, port_arg: str | None) -> None:
        self.port_arg = port_arg
        self.port: str | None = port_arg
        self.ser = None
        self.next_try = 0.0
        self.warned = False
        self.last_msg = ""
        self.status = "Disconnected"

    def tick(self, now: float) -> None:
        """(Re)open the port at most once per RECONNECT_S while disconnected."""
        if self.ser is not None or now < self.next_try:
            return
        self.next_try = now + RECONNECT_S
        if serial is None:
            self.status = "pyserial missing: py -m pip install pyserial"
            return
        if self.port_arg is None:
            self.port, cands = find_board_port()
            if self.port is None:
                self.status = "No board port found - use --port COMx" if not cands else "Several ports - use --port"
                if not self.warned:
                    print(f"[bridge] board USB-UART candidates: {cands or 'none'} -> run with --port COMx")
                    self.warned = True
                return
        try:
            # serial_for_url also accepts "loop://" (used to test this class without a board)
            # reads block up to 20 ms (sound thread only); writes from the main loop never wait long
            self.ser = serial.serial_for_url(self.port, BAUD, timeout=0.02, write_timeout=0.2)
            self.status = "Connected"
            self.last_msg = ""
            print(f"[bridge] connected to {self.port} at {BAUD} baud")
        except (serial.SerialException, OSError) as exc:
            self.status = "Disconnected"
            self.ser = None
            msg = f"[bridge] cannot open {self.port}: {exc} (retrying every {RECONNECT_S:.0f} s)"
            if msg != self.last_msg:            # print once, not every retry
                print(msg)
                self.last_msg = msg

    def send(self, byte: int) -> None:
        if self.ser is None:
            return
        try:
            self.ser.write(bytes([byte]))
        except (serial.SerialException, OSError) as exc:
            print(f"[bridge] link lost: {exc}")
            self.close()

    def read(self) -> bytes:
        """Status bytes from the FPGA. Called from the sound thread: waits up to 20 ms for one."""
        ser = self.ser
        if ser is None:
            time.sleep(0.02)
            return b""
        try:
            first = ser.read(1)            # returns as soon as a byte arrives (timeout set below)
            n = ser.in_waiting if first else 0
            return first + (ser.read(n) if n else b"")
        except (serial.SerialException, OSError, TypeError, AttributeError):
            time.sleep(0.02)               # port closed by the main thread: it reconnects
            return b""

    def close(self) -> None:
        if self.ser is not None:
            try:
                self.ser.close()
            except (serial.SerialException, OSError):
                pass
        self.ser = None
        self.status = "Disconnected"


class DryRunLink:
    """--dry-run: no board. Prints every change; heartbeats are summarised once per second."""

    def __init__(self) -> None:
        self.port = "DRY-RUN"
        self.status = "DRY-RUN (no board)"
        self.t0 = time.monotonic()
        self.last = {}                  # header (byte >> 6) -> last byte of that type
        self.beats = 0
        self.next_report = self.t0 + 1.0

    def tick(self, now: float) -> None:
        if now >= self.next_report:
            seen = " + ".join(f"0x{b:02X}" for _, b in sorted(self.last.items()))
            print(f"{now - self.t0:7.3f}s  heartbeat: {self.beats} x ({seen}) in the last second")
            self.beats = 0
            self.next_report = now + 1.0

    def send(self, byte: int) -> None:
        now = time.monotonic()
        if byte != self.last.get(byte >> 6):
            print(f"{now - self.t0:7.3f}s  send 0x{byte:02X}  {describe(byte)}")
            self.last[byte >> 6] = byte
        elif byte >> 6 == 0b10:         # count one heartbeat per key byte
            self.beats += 1

    def read(self) -> bytes:
        time.sleep(0.02)
        return b""

    def close(self) -> None:
        pass


def demo_script() -> list[tuple[float, int]]:
    """--sound-demo: a fake game as FPGA status bytes (time in s, byte), to hear the mix."""
    ev = lambda kind, arg=0: (kind << 3) | arg                      # noqa: E731
    play, tb = 0x41, (lambda freeze, s: 0xC0 | freeze << 5 | s)     # noqa: E731
    out = [(0.0, tb(0, 20)), (0.0, play)]
    t = 1.5
    for _ in range(3):
        out.append((t, ev(sound.EV_LOCK))); t += 0.8
    for combo in (1, 2, 3, 4):
        out.append((t, ev(sound.EV_CLEAR, combo))); t += 1.6
    out += [(t, ev(sound.EV_CLEAR, 2)), (t, ev(sound.EV_LEVEL))]; t += 2.5
    out += [(t, play | 0x20), (t, ev(sound.EV_BOMB))]; t += 2.5
    out += [(t, ev(sound.EV_EXPLODE)), (t + 0.05, play)]; t += 2.5
    out += [(t, ev(sound.EV_FREEZE)), (t + 0.05, tb(1, 12))]; t += 5
    out.append((t, tb(0, 7))); t += 1.5
    out += [(t, ev(sound.EV_UI, sound.UI_PAUSE)), (t + 0.03, play | 0x08)]; t += 2     # SW15 pause
    out += [(t, ev(sound.EV_UI, sound.UI_RESUME)), (t + 0.03, play)]; t += 1.5
    for s in (3, 2, 1, 0):                                           # fade into CHAOS
        out.append((t, tb(0, s))); t += 1
    out += [(t, play | 0x10), (t, tb(0, 5))]
    for s in (4, 3, 2, 1):
        t += 1; out.append((t, tb(0, s)))
    t += 1
    out += [(t, play), (t, tb(0, 29))]; t += 4
    out += [(t, ev(sound.EV_OVER)), (t + 0.02, 0x44)]; t += 5
    for _ in range(3):                                               # game over menu
        out.append((t, ev(sound.EV_UI, sound.UI_MOVE))); t += 0.5
    out.append((t, ev(sound.EV_UI, sound.UI_SELECT))); t += 0.3
    out.append((t, 0x42)); t += 1                                    # back to the menu
    # #113 SETTINGS first: SFX 3 / MUSIC 3, then MUSIC 3 -> 4 -> 2 (3 s song preview each)
    menu = [(0.0, 0x42), (0.0, 0x9B), (0.8, ev(sound.EV_UI, sound.UI_SELECT)), (0.8, 0xA3),
            (4.6, ev(sound.EV_UI, sound.UI_SELECT)), (4.6, 0x93)]
    return menu + [(t0 + 8.5, b) for t0, b in out]


class DemoFeed:
    def __init__(self, script: list[tuple[float, int]]) -> None:
        self.t0 = time.monotonic()
        self.script = sorted(script, key=lambda x: x[0])
        self.end = self.script[-1][0] + 0.5 if self.script else 0.0
        self.max_late_ms = 0.0             # how late a byte was handed over (demo timing check)

    def read(self) -> bytes:
        if self.script:                    # sleep until the next byte is due (like a real port)
            time.sleep(max(0.0, min(0.02, self.script[0][0] - (time.monotonic() - self.t0))))
        now = time.monotonic() - self.t0
        out = bytes(b for t, b in self.script if t <= now)
        for t, _ in self.script:
            if t <= now:
                self.max_late_ms = max(self.max_late_ms, (now - t) * 1000)
        self.script = [x for x in self.script if x[0] > now]
        return out


class SoundThread(threading.Thread):
    """Reads status bytes and starts sounds at once, without waiting for the window loop
    (on Windows that loop can sleep ~16 ms). Music fades run in the same thread every 10 ms."""

    def __init__(self, feed, director, player) -> None:
        super().__init__(daemon=True)
        self.feed, self.director, self.player = feed, director, player
        self.stop = threading.Event()
        self.line = ""
        self.sound_byte = None          # last SETTINGS SOUND byte (header 10), for the window
        self.worst_ms = 0.0
        self.next_tick = 0.0

    def run(self) -> None:
        while not self.stop.is_set():
            data = self.feed.read()
            for b in data:
                t_in = time.monotonic()
                self.player.run(self.director.on_byte(b, t_in))
                self.worst_ms = max(self.worst_ms, (time.monotonic() - t_in) * 1000)
                if b >> 6 == 0:
                    self.line = f"Sound: {self.director.last_event}"
                elif b >> 6 == 0b10:
                    self.sound_byte = b
            now = time.monotonic()
            if now >= self.next_tick:
                self.player.run(self.director.tick(now))
                self.next_tick = now + 0.01


# ---------------------------------------------------------------------------------------------
# Window
# ---------------------------------------------------------------------------------------------
def draw(screen, font, link, held: set[int], pads: list, sound_line: str = "",
         volume: str = "") -> None:
    screen.fill((20, 20, 28))
    ok = link.status.startswith(("Connected", "DRY-RUN"))
    lines = [(f"Port: {link.port or '?'}", (220, 220, 220)),
             (f"Status: {link.status}", (90, 220, 120) if ok else (240, 90, 90)),
             (f"Controllers: {', '.join(js.get_name() for js in pads) or 'none'}", (200, 200, 200))]
    for i, (text, colour) in enumerate(lines):
        screen.blit(font.render(text, True, colour), (12, 10 + 22 * i))
    for bit, name in enumerate(ACTION_NAMES[:SELECT]):   # SELECT has no box (Space lights HARD)
        x = 12 + bit * 60
        on = bit in held
        pygame.draw.rect(screen, (240, 200, 60) if on else (60, 60, 72), (x, 92, 55, 44), border_radius=6)
        label = font.render(name.replace("SOFT_DROP", "DROP"), True, (20, 20, 20) if on else (200, 200, 200))
        screen.blit(label, (x + 27 - label.get_width() // 2, 105))
    hint = "Click this window before using the keyboard.  Esc = quit"
    screen.blit(font.render(hint, True, (150, 150, 160)), (12, 160))
    if sound_line:
        screen.blit(font.render(sound_line, True, (150, 190, 230)), (12, 186))
    if volume:
        screen.blit(font.render(volume, True, (150, 190, 230)), (12, 210))
    pygame.display.flip()


# ---------------------------------------------------------------------------------------------
# Modes
# ---------------------------------------------------------------------------------------------
def open_pads() -> list:
    return [pygame.joystick.Joystick(i) for i in range(pygame.joystick.get_count())]


def list_pad(exit_after: float | None) -> int:
    """--list-pad: print controller numbers so PADMAP can be adjusted."""
    pygame.init()
    pygame.display.set_mode((420, 120))
    pygame.display.set_caption("CHAOTETRIS bridge - list pad (Esc to quit)")
    pads = open_pads()
    if not pads:
        print("[list-pad] no controller found - plug one in (USB is more reliable than Bluetooth)")
    for js in pads:
        print(f"[list-pad] {js.get_instance_id()}: {js.get_name()}  buttons={js.get_numbuttons()} "
              f"axes={js.get_numaxes()} hats={js.get_numhats()}")
    t_end = None if exit_after is None else time.monotonic() + exit_after
    clock = pygame.time.Clock()
    while t_end is None or time.monotonic() < t_end:
        for ev in pygame.event.get():
            if ev.type == pygame.QUIT or (ev.type == pygame.KEYDOWN and ev.key == QUIT_KEY):
                pygame.quit()
                return 0
            if ev.type == pygame.JOYDEVICEADDED:
                pads = open_pads()
                print(f"[list-pad] connected: {pads[-1].get_name()}" if pads else "[list-pad] connected")
            elif ev.type == pygame.JOYBUTTONDOWN:
                print(f"[list-pad] button {ev.button} pressed")
            elif ev.type == pygame.JOYHATMOTION:
                print(f"[list-pad] hat {ev.hat} = {ev.value}")
            elif ev.type == pygame.JOYAXISMOTION and abs(ev.value) > PADMAP["deadzone"]:
                print(f"[list-pad] axis {ev.axis} = {ev.value:+.2f}")
        clock.tick(100)
    pygame.quit()
    return 0


def make_sound(args):
    """(director, player) or (None, None) with --no-sound / no audio device."""
    if args.no_sound:
        return None, None
    player = sound.Player(args.sfx_dir, {"normal": args.music_normal, "chaos": args.music_chaos},
                          sfx_volume=args.sfx_volume, music_volume=args.music_volume,
                          log=lambda m: print(m))
    if not player.ok:
        return None, None
    return sound.SoundDirector(music_len=dict(player.music_len)), player


def run_bridge(args) -> int:
    if not args.no_sound:
        sound.pre_init()
    pygame.init()
    screen = pygame.display.set_mode((492, 238))
    pygame.display.set_caption("CHAOTETRIS bridge")
    font = pygame.font.Font(None, 22)
    link = DryRunLink() if args.dry_run else SerialLink(args.port)
    keyboard = KeyboardState()
    pads = open_pads()
    clock = pygame.time.Clock()
    last_byte, last_sent = None, 0.0
    t_end = None if args.exit_after is None else time.monotonic() + args.exit_after
    director, player = make_sound(args)
    feed = DemoFeed(demo_script()) if args.sound_demo else link
    if args.sound_demo and t_end is None:
        t_end = time.monotonic() + feed.end
    snd = None
    if director is not None:
        snd = SoundThread(feed, director, player)
        snd.start()
    print(f"[bridge] {'dry run - nothing is sent to a board' if args.dry_run else 'looking for the board'}; "
          f"controllers: {[js.get_name() for js in pads] or 'none'}")
    try:
        running = True
        while running and (t_end is None or time.monotonic() < t_end):
            for ev in pygame.event.get():
                if ev.type == pygame.QUIT or (ev.type == pygame.KEYDOWN and ev.key == QUIT_KEY):
                    running = False
                elif ev.type in (pygame.JOYDEVICEADDED, pygame.JOYDEVICEREMOVED):
                    pads = open_pads()
                    print(f"[bridge] controllers: {[js.get_name() for js in pads] or 'none'}")
                keyboard.handle(ev)
            now = time.monotonic()
            link.tick(now)
            held = keyboard.actions() | pad_actions(pads)   # keyboard OR controller
            byte = (encode_state(held), encode_ext(held))   # key byte, extra-key byte (UP, HARD)
            if byte != last_byte:
                link.send(byte[0]); link.send(byte[1])
                last_byte, last_sent = byte, now
            elif now - last_sent >= HEARTBEAT_S:
                link.send(byte[0]); link.send(byte[1])
                # keep a steady 50 ms rhythm even if the loop wakes up late (Windows timer ~15 ms)
                last_sent = max(last_sent + HEARTBEAT_S, now - HEARTBEAT_S)
            sound_line = ""
            if snd is not None and snd.line:
                sound_line = f"{snd.line}  (byte -> play {snd.worst_ms:.1f} ms max)"
            volume = volume_line(snd.sound_byte) if snd is not None else ""
            draw(screen, font, link, held, pads, sound_line, volume)
            clock.tick(250)
    except KeyboardInterrupt:
        pass
    finally:
        if snd is not None:
            snd.stop.set()
            snd.join(timeout=1.0)
        link.send(RELEASE_ALL)          # always release every key on the FPGA before closing
        link.send(RELEASE_EXT)
        print(f"[bridge] exit: sent 0x{RELEASE_ALL:02X} 0x{RELEASE_EXT:02X} (release all)")
        link.close()
        if snd is not None:
            print(f"[sound] slowest byte -> play: {snd.worst_ms:.1f} ms")
            if isinstance(feed, DemoFeed):
                print(f"[sound] demo: bytes handed over at most {feed.max_late_ms:.1f} ms late")
        pygame.quit()
    return 0


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="CHAOTETRIS keyboard/controller -> FPGA bridge (UART 115200 8N1)")
    ap.add_argument("--port", help="serial port of the board, e.g. COM5 (default: auto-detect)")
    ap.add_argument("--dry-run", action="store_true", help="no board: print the bytes instead of sending")
    ap.add_argument("--list-pad", action="store_true", help="print controller button/axis/hat numbers")
    ap.add_argument("--exit-after", type=float, metavar="SECONDS", help="quit automatically (for tests)")
    ap.add_argument("--sfx-dir", default=DEFAULT_SFX_DIR, help="folder with the sound effects (default: media/sfx)")
    ap.add_argument("--music-normal", metavar="FILE", help="music during normal play (mp3/ogg, not in the repo)")
    ap.add_argument("--music-chaos", metavar="FILE", help="music during CHAOS")
    ap.add_argument("--sfx-volume", type=float, default=1.0, help="0..1, all effects (default 1)")
    ap.add_argument("--music-volume", type=float, default=1.0, help="0..1 on top of the auto level (default 1)")
    ap.add_argument("--no-sound", action="store_true", help="keys only, no sound")
    ap.add_argument("--sound-demo", action="store_true",
                    help="play a fake game's sounds (no board needed; use with --dry-run)")
    args = ap.parse_args(argv)
    for stream in (sys.stdout, sys.stderr):    # e.g. a Japanese song title on a Thai console
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(errors="replace")
    if sys.version_info < (3, 10):
        print("Python 3.10+ is required")
        return 1
    if args.list_pad:
        return list_pad(args.exit_after)
    return run_bridge(args)


if __name__ == "__main__":
    sys.exit(main())
