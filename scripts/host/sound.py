"""sound.py — CHAOTETRIS sound effects and music for the laptop bridge.

The FPGA (rtl/io/host_status.v, protocol v2 in docs/INTERFACES.md) sends status bytes on the
second UART wire. This module turns them into sound. Three layers:

  decode()        byte -> ("event", kind, arg) | ("flags", Flags) | ("time", freeze, seconds)
                          | ("volume", sfx 0..5, music 0..5)   (SETTINGS SFX / MUSIC, #113)
  SoundDirector   pure logic: what to play / stop / fade / duck, given bytes and the time.
                  Returns commands; never touches pygame, so it is tested without speakers.
  Player          runs the commands with pygame.mixer (preloaded, level-matched sounds).

Timing: event bytes arrive < 1 ms after the game event. Every sound is loaded before the game
starts, the ~30 ms of silence at the start of each mp3 is cut off, and the mixer buffer is small
(512 samples, about 12 ms), so a sound starts about 20-35 ms after the event on wired speakers.
"""
from __future__ import annotations

import math
import os
import warnings
from array import array
from dataclasses import dataclass, field

# ---------------------------------------------------------------------------------------------
# Protocol v2 (FPGA -> laptop)
# ---------------------------------------------------------------------------------------------
EV_LOCK, EV_CLEAR, EV_BOMB, EV_EXPLODE, EV_FREEZE, EV_LEVEL, EV_OVER, EV_UI = range(8)
EVENT_NAMES = ("lock", "clear", "bomb start", "explode", "freeze", "level up", "game over", "ui")
UI_PAUSE, UI_RESUME, UI_MOVE, UI_SELECT = range(4)        # arg of EV_UI
UI_NAMES = ("pause", "resume", "menu move", "menu select")


@dataclass(frozen=True)
class Flags:
    bomb: bool = False
    chaos: bool = False
    paused: bool = False
    over: bool = False
    menu: bool = False
    playing: bool = False


def decode(byte: int):
    """One byte from the FPGA -> a tuple; None for a byte this protocol does not use."""
    top = byte >> 6
    if top == 0b00:
        return ("event", (byte >> 3) & 7, byte & 7)
    if top == 0b01:
        b = byte
        return ("flags", Flags(bomb=bool(b & 32), chaos=bool(b & 16), paused=bool(b & 8),
                               over=bool(b & 4), menu=bool(b & 2), playing=bool(b & 1)))
    if top == 0b11:
        return ("time", bool(byte & 32), byte & 31)
    return ("volume", min(byte & 7, 5), min((byte >> 3) & 7, 5))   # 10 mmm sss (#113)


# ---------------------------------------------------------------------------------------------
# Mix settings — change the levels here
# ---------------------------------------------------------------------------------------------
# All sound effects by xbun.
# name: (file stem in --sfx-dir, target loudness in dBFS RMS, max seconds or None, flatten)
# flatten = even out the loudness inside the sound (game_over got 8 dB louder at its end)
SFX = {
    "lock":      ("line_lock",            -26.0, None, False),  # every piece: quiet so it never tires
    "clear1":    ("tetris_lineclear1",    -21.0, None, False),
    "clear2":    ("tetris_lineclear2",    -20.0, None, False),
    "clear3":    ("tetris_lineclear3",    -18.0, None, False),
    "clear4":    ("tetris_lineclear4",    -16.0, None, False),  # combo 4 or more
    "hiss":      ("bomb_hissing",         -24.0, None, False),  # loops while the bomb is steered
    "explode":   ("bomb_explode",         -14.0, None, False),  # the biggest hit in the game
    "freeze":    ("freeze",               -22.0, 6.0,  False),  # FREEZE lasts 5 s; the file is 15.6 s
    "level_up":  ("level_up",             -18.0, None, False),
    "game_over": ("game_over",            -20.0, None, True),
    "pause":     ("tetris_pause",         -22.0, None, False),
    "select":    ("tetris_select_resume", -20.0, None, False),  # resume / confirm in a menu
    "hover":     ("main_menu_hover",      -26.0, None, False),  # moving in a menu: frequent, quiet
}
UI_CHANNEL_SOUNDS = ("pause", "select", "hover")    # own channel: still heard while paused
# Music is a bed under the effects; the CHAOS song sits a little higher (team request).
MUSIC_TARGET_DB = {"normal": -28.0, "chaos": -24.0}
# Music ducking: (level, seconds) while a big effect plays; levels multiply the music volume.
DUCK = {"explode": (0.5, 1.0), "clear4": (0.5, 0.8), "clear3": (0.6, 0.8), "level_up": (0.5, 1.5)}
DUCK_HELD = 0.7                  # while the bomb hisses or FREEZE runs
DUCK_ATTACK_S = 0.08             # music goes down this fast ...
DUCK_RELEASE_S = 0.30            # ... and comes back this slowly
CHAOS_FADE_OUT_S = 3.0           # normal music fades out over the last 3 s before CHAOS
CHAOS_END_FADE_S = 1.0           # CHAOS music fades out in its last second
RESUME_FADE_IN_S = 1.0           # normal music fades back in after CHAOS
PREVIEW_S = 3.0                  # MUSIC changed in SETTINGS: the normal song plays this long ...
PREVIEW_FADE_S = 0.5             # ... then fades out (#113)
LEVEL_AFTER_CLEAR_S = 0.15       # level up waits this long after a clear so both are heard
HISS_STOP_MS = 50
FREEZE_STOP_MS = 300


def clear_sound(combo: int) -> str:
    """Line clear sound by the on-screen COMBO (arg of the clear event)."""
    return f"clear{min(max(combo, 1), 4)}"


# ---------------------------------------------------------------------------------------------
# Director: pure decision logic. Commands are tuples:
#   ("play", name) ("loop", name) ("stop", name, fade_ms) ("stop_all_sfx",)
#   ("pause_all",) ("resume_all",)
#   ("music", track, start_s) ("music_stop",) ("music_volume", v)     track = "normal" | "chaos"
# ---------------------------------------------------------------------------------------------
@dataclass
class _Countdown:
    """Turns whole seconds from the FPGA into a smooth estimate between updates."""
    value: int = -1
    changed_at: float = 0.0

    def update(self, value: int, now: float) -> None:
        if value != self.value:
            self.value, self.changed_at = value, now

    def estimate(self, now: float, paused: bool) -> float:
        if self.value < 0:
            return 99.0
        if paused:
            return float(self.value)
        return max(self.value - (now - self.changed_at), self.value - 1.0, 0.0)


@dataclass
class SoundDirector:
    music_len: dict = field(default_factory=lambda: {"normal": 0.0, "chaos": 0.0})
    flags: Flags | None = None
    freeze: bool = False
    time_left: _Countdown = field(default_factory=_Countdown)
    track: str | None = None             # music now playing
    track_started: float = 0.0           # when the current play() began (now-time)
    track_offset: float = 0.0            # start position of that play()
    paused_total: float = 0.0
    paused_at: float | None = None
    normal_pos: float = 0.0              # where the normal song stopped for CHAOS
    resume_at: float | None = None       # fade-in start after CHAOS
    hiss_on: bool = False
    freeze_on: bool = False
    ducks: list = field(default_factory=list)      # (until, level)
    duck: float = 1.0
    last_clear_at: float = -99.0
    pending: list = field(default_factory=list)    # (at, name) delayed sounds
    last_tick: float | None = None
    last_volume: float = -1.0
    last_event: str = ""
    is_paused: bool = False
    sfx_master: float = -1.0             # SETTINGS SFX / 5; -1 until the board sends it
    music_master: float = -1.0           # SETTINGS MUSIC / 5
    preview_until: float | None = None   # MUSIC preview plays full until this time (menu only)

    # --- input -------------------------------------------------------------------------------
    def on_byte(self, byte: int, now: float) -> list:
        msg = decode(byte)
        if msg is None:
            return []
        if msg[0] == "event":
            return self._on_event(msg[1], msg[2], now)
        if msg[0] == "volume":                   # effects scale by SFX / 5, music by MUSIC / 5
            return self._on_volume(msg[1] / 5, msg[2] / 5, now)
        if msg[0] == "time":
            self.freeze = msg[1]
            self.time_left.update(msg[2], now)
            cmds = []
            if self.freeze_on and not self.freeze:
                self.freeze_on = False
                cmds.append(("stop", "freeze", FREEZE_STOP_MS))
            return cmds
        return self._on_flags(msg[1], now)

    def _on_volume(self, sfx: float, music: float, now: float) -> list:
        cmds = []
        if sfx != self.sfx_master:
            self.sfx_master = sfx
            cmds.append(("sfx_master", sfx))
        if music != self.music_master:
            first = self.music_master < 0
            self.music_master = music
            cmds.append(("music_master", music))
            if not first and self.flags is not None and self.flags.menu:
                self.preview_until = now + PREVIEW_S     # let the player hear the new level
        return cmds

    def _preview_live(self, now: float) -> bool:
        return (self.preview_until is not None and self.flags is not None and self.flags.menu
                and now < self.preview_until + PREVIEW_FADE_S)

    def _play(self, name: str, now: float) -> list:
        if name in DUCK:
            level, secs = DUCK[name]
            self.ducks.append((now + secs, level))
        return [("play", name)]

    def _on_event(self, kind: int, arg: int, now: float) -> list:
        self.last_event = EVENT_NAMES[kind] if kind < len(EVENT_NAMES) else f"event {kind}"
        if kind == EV_CLEAR:
            self.last_event += f" combo {arg}"
        if kind == EV_UI:
            return self._on_ui(arg, now)
        if self.is_paused:
            return []
        if kind == EV_LOCK:
            return self._play("lock", now)
        if kind == EV_CLEAR:
            self.last_clear_at = now
            return self._play(clear_sound(arg), now)
        if kind == EV_BOMB:
            self.hiss_on = True
            return [("loop", "hiss")]
        if kind == EV_EXPLODE:
            cmds = []
            if self.hiss_on:
                self.hiss_on = False
                cmds.append(("stop", "hiss", HISS_STOP_MS))
            return cmds + self._play("explode", now)
        if kind == EV_FREEZE:
            self.freeze_on = True
            return [("play", "freeze")]
        if kind == EV_LEVEL:
            at = self.last_clear_at + LEVEL_AFTER_CLEAR_S
            if at > now:
                self.pending.append((at, "level_up"))
                return []
            return self._play("level_up", now)
        if kind == EV_OVER:
            self.hiss_on = self.freeze_on = False
            self.pending.clear()
            return [("stop_all_sfx",)] + self._stop_music() + self._play("game_over", now)
        return []

    def _set_paused(self, paused: bool, now: float) -> list:
        if paused == self.is_paused:
            return []
        self.is_paused = paused
        if paused:
            self.paused_at = now
            return [("pause_all",)]
        if self.paused_at is not None:
            self.paused_total += now - self.paused_at
            self.paused_at = None
        return [("resume_all",)]

    def _on_ui(self, arg: int, now: float) -> list:
        self.last_event = UI_NAMES[arg] if arg < len(UI_NAMES) else f"ui {arg}"
        if arg == UI_PAUSE:
            return self._set_paused(True, now) + [("play", "pause")]
        if arg == UI_RESUME:
            return self._set_paused(False, now) + [("play", "select")]
        if arg == UI_MOVE:
            return [("play", "hover")]
        if arg == UI_SELECT:
            return [("play", "select")]
        return []

    def _on_flags(self, f: Flags, now: float) -> list:
        old = self.flags or Flags()
        self.flags = f
        # Pause normally comes as a UI event (at once); the flag only fixes a missed byte.
        cmds = self._set_paused(f.paused, now)
        if self.hiss_on and not f.bomb:
            self.hiss_on = False
            cmds.append(("stop", "hiss", HISS_STOP_MS))
        if f.menu and not old.menu:
            self.hiss_on = self.freeze_on = False
            self.pending.clear()
            cmds += [("stop_all_sfx",)] + self._stop_music()
            self.normal_pos = 0.0
        if f.playing and not old.playing:       # a new game
            self.normal_pos = 0.0
        if not f.menu:
            self.preview_until = None
        return cmds

    # --- music -------------------------------------------------------------------------------
    def _position(self, now: float) -> float:
        paused = self.paused_total + ((now - self.paused_at) if self.paused_at is not None else 0.0)
        pos = self.track_offset + (now - self.track_started) - paused
        length = self.music_len.get(self.track or "", 0.0)
        return pos % length if length > 0 else pos

    def _start(self, track: str, start: float, now: float) -> list:
        self.track, self.track_started, self.track_offset = track, now, start
        self.paused_total, self.paused_at = 0.0, (now if self.is_paused else None)
        self.last_volume = -1.0
        return [("music", track, start)]

    def _stop_music(self) -> list:
        if self.track is None:
            return []
        self.track = None
        self.resume_at = None
        return [("music_stop",)]

    def _wanted_track(self) -> str | None:
        f = self.flags
        if f is None or f.menu or f.over or not f.playing:
            return None
        return "chaos" if f.chaos else "normal"

    def tick(self, now: float) -> list:
        """Call every loop (about every 4 ms). Returns commands for delayed sounds and music."""
        dt = 0.0 if self.last_tick is None else max(0.0, now - self.last_tick)
        self.last_tick = now
        cmds = []
        due = [p for p in self.pending if p[0] <= now]
        self.pending = [p for p in self.pending if p[0] > now]
        for _, name in due:
            cmds += self._play(name, now)

        want = self._wanted_track()
        if want is None and self._preview_live(now):
            want = "preview"                    # the normal song, in the menu (#113)
        if want != self.track:
            if self.track == "normal" and want == "chaos":
                self.normal_pos = self._position(now)
            if want is None:
                cmds += self._stop_music()
            elif want == "preview":
                cmds += self._start("normal", 0.0, now)
                self.track = "preview"
            elif want == "chaos":
                cmds += self._start("chaos", 0.0, now)
            else:                                   # back to normal (after CHAOS or a new game)
                came_from_chaos = self.track == "chaos"
                cmds += self._start("normal", self.normal_pos if came_from_chaos else 0.0, now)
                self.resume_at = now if came_from_chaos else None
        if self.track is None:
            return cmds

        left = self.time_left.estimate(now, self.is_paused)
        if self.track == "preview":             # full for PREVIEW_S, then fade out
            fade = 1.0 - max(0.0, now - self.preview_until) / PREVIEW_FADE_S
        elif self.track == "normal":
            fade = min(1.0, left / CHAOS_FADE_OUT_S)
            if self.resume_at is not None:
                fade = min(fade, (now - self.resume_at) / RESUME_FADE_IN_S)
        else:
            fade = min(1.0, left / CHAOS_END_FADE_S)
        fade = max(0.0, fade)

        self.ducks = [d for d in self.ducks if d[0] > now]
        target = min([lvl for _, lvl in self.ducks] +
                     ([DUCK_HELD] if (self.hiss_on or self.freeze_on) else []) + [1.0])
        if target < self.duck:
            self.duck = max(target, self.duck - dt / DUCK_ATTACK_S)
        else:
            self.duck = min(target, self.duck + dt / DUCK_RELEASE_S)

        vol = round(fade * self.duck, 3)
        if abs(vol - self.last_volume) >= 0.005:
            self.last_volume = vol
            cmds.append(("music_volume", vol))
        return cmds


# ---------------------------------------------------------------------------------------------
# Level matching (pure, on 16-bit samples)
# ---------------------------------------------------------------------------------------------
SILENCE = int(32767 * 10 ** (-45 / 20))     # -45 dBFS: start of a sound (cut for less delay)
TAIL_SILENCE = 4                            # about -78 dBFS: only true silence at the end
                                            # (the files are quiet, so -45 would cut audible tails)
PEAK_LIMIT = 32767 * 10 ** (-1 / 20)        # -1 dBFS


def lead_silence(samples, channels: int, threshold: int = SILENCE) -> int:
    """Number of whole frames at the start that are quieter than the threshold."""
    for i, s in enumerate(samples):
        if s > threshold or s < -threshold:
            return i // channels
    return len(samples) // channels


def rms_db(samples, step: int = 1) -> float:
    """RMS level in dBFS (step > 1 looks at every step-th sample: fast for long music)."""
    part = samples[::step] if step > 1 else samples
    if not part:
        return -120.0
    acc = sum(s * s for s in part) / len(part)
    return 20 * math.log10(math.sqrt(acc) / 32767) if acc > 0 else -120.0


def trail_silence(samples, channels: int, threshold: int = TAIL_SILENCE) -> int:
    """Number of whole frames at the end that are quieter than the threshold."""
    n = len(samples)
    for i in range(n - 1, -1, -1):
        s = samples[i]
        if s > threshold or s < -threshold:
            return (n - 1 - i) // channels
    return n // channels


def flatten(samples, channels: int, freq: int, win_s: float = 0.05, max_db: float = 12.0):
    """Even out the loudness inside one sound: every 50 ms window is moved toward the median
    window level (at most +-12 dB, quiet windows left alone). The gain is smoothed over 5
    windows and ramps sample by sample, so there are no clicks. Returns a new array('h')."""
    win = max(1, int(win_s * freq)) * channels
    nwin = (len(samples) + win - 1) // win
    levels = []
    for w in range(nwin):
        part = samples[w * win:(w + 1) * win]
        acc = sum(s * s for s in part[::channels]) / max(1, len(part[::channels]))
        levels.append(20 * math.log10(math.sqrt(acc) / 32767) if acc > 0 else -120.0)
    loud = sorted(l for l in levels if l > -60.0)
    if not loud:
        return array("h", samples)
    median = loud[len(loud) // 2]
    gains_db = [0.0 if l <= -60.0 else max(-max_db, min(max_db, median - l)) for l in levels]
    smooth = []
    for w in range(nwin):
        near = gains_db[max(0, w - 2):w + 3]
        smooth.append(sum(near) / len(near))
    g = [10 ** (d / 20) for d in smooth]
    out = array("h", samples)
    for w in range(nwin):
        g0 = g[w]
        g1 = g[w + 1] if w + 1 < nwin else g0
        base = w * win
        end = min(len(samples), base + win)
        span = end - base
        for i in range(base, end):
            k = g0 + (g1 - g0) * ((i - base) / span)
            out[i] = max(-32768, min(32767, int(samples[i] * k)))
    return out


def match_gain(level_db: float, peak: int, target_db: float) -> float:
    """Gain that brings level_db to target_db without the peak going above -1 dBFS."""
    gain = 10 ** ((target_db - level_db) / 20)
    if peak > 0:
        gain = min(gain, PEAK_LIMIT / peak)
    return gain


def apply_gain(raw: bytes, gain: float) -> bytes:
    """Scale 16-bit samples with clipping (audioop when this Python still has it: much faster)."""
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", DeprecationWarning)
            import audioop                     # Python <= 3.12
        return audioop.mul(raw, 2, gain)
    except ImportError:
        a = array("h")
        a.frombytes(raw)
        out = array("h", (max(-32768, min(32767, int(s * gain))) for s in a))
        return out.tobytes()


# ---------------------------------------------------------------------------------------------
# Player: pygame.mixer side
# ---------------------------------------------------------------------------------------------
MIXER_ARGS = (44100, -16, 2, 512)            # ~12 ms buffer


def pre_init() -> None:
    """Call before pygame.init() so the mixer opens with a small buffer."""
    import pygame
    pygame.mixer.pre_init(*MIXER_ARGS)


class Player:
    def __init__(self, sfx_dir: str, music: dict, sfx_volume: float = 1.0,
                 music_volume: float = 1.0, log=print) -> None:
        import pygame
        self.pg = pygame
        self.log = log
        self.ok = False
        self.sounds: dict = {}
        self.music_files: dict = {}
        self.music_gain: dict = {}
        self.music_len = {"normal": 0.0, "chaos": 0.0}
        self.sfx_volume = sfx_volume
        self.music_volume = music_volume
        self.sfx_master = 1.0            # SETTINGS SFX / 5 (#113); full until the board says
        self.music_master = 1.0          # SETTINGS MUSIC / 5
        self.last_music = 1.0            # last fade/duck level from the director
        self.track = None
        self.last_volume = 1.0
        try:
            if not pygame.mixer.get_init():
                pygame.mixer.init(*MIXER_ARGS)
        except pygame.error as exc:
            log(f"[sound] no audio device ({exc}) - running without sound")
            return
        self.ok = True
        freq, _, self.channels = pygame.mixer.get_init()
        pygame.mixer.set_num_channels(16)
        pygame.mixer.set_reserved(3)
        ui = pygame.mixer.Channel(2)
        self.reserved = {"hiss": pygame.mixer.Channel(0), "freeze": pygame.mixer.Channel(1)}
        self.reserved.update({name: ui for name in UI_CHANNEL_SOUNDS})
        missing = []
        for name, (stem, target, max_s, flat) in SFX.items():
            path = self._find(sfx_dir, stem)
            if path is None:
                missing.append(stem)
                continue
            self.sounds[name] = self._load_sfx(path, target, max_s, flat, freq, sfx_volume)
        if missing:
            log(f"[sound] not found in {sfx_dir}: {', '.join(missing)} (those sounds are skipped)")
        for track, path in music.items():
            if not path:
                continue
            if not os.path.isfile(path):
                log(f"[sound] music file not found: {path}")
                continue
            self.music_files[track] = path
            snd = pygame.mixer.Sound(path)
            a = array("h")
            a.frombytes(snd.get_raw())
            level = rms_db(a, step=97)
            self.music_len[track] = snd.get_length()
            self.music_gain[track] = min(1.0, match_gain(level, 0, MUSIC_TARGET_DB.get(track, -28.0)))
            del snd, a
            log(f"[sound] music {track}: {os.path.basename(path)} {self.music_len[track]:.0f} s, "
                f"{level:.1f} dB -> volume {self.music_gain[track]:.2f}")
        log(f"[sound] ready: {len(self.sounds)} effects, music: {', '.join(self.music_files) or 'none'}")

    @staticmethod
    def _find(folder: str, stem: str) -> str | None:
        for ext in (".wav", ".ogg", ".mp3"):
            p = os.path.join(folder, stem + ext)
            if os.path.isfile(p):
                return p
        return None

    def _load_sfx(self, path: str, target: float, max_s, flat: bool, freq: int, volume: float):
        pg = self.pg
        raw = pg.mixer.Sound(path).get_raw()
        a = array("h")
        a.frombytes(raw)
        ch = self.channels
        start = lead_silence(a, ch) * ch
        end = len(a) - trail_silence(a, ch) * ch
        if max_s is not None:
            end = min(end, start + int(max_s * freq) * ch)
        a = a[start:max(start, end)]
        # short fade at the end so a cut never clicks (50 ms after max_s, else 10 ms)
        n = min(len(a), int((0.05 if max_s is not None else 0.01) * freq) * ch)
        for i in range(n):
            a[len(a) - n + i] = int(a[len(a) - n + i] * (1 - i / n))
        if flat:
            a = flatten(a, ch, freq)
        level = rms_db(a, step=3)
        peak = max((abs(s) for s in a[::2]), default=0)
        gain = match_gain(level, peak, target)
        snd = pg.mixer.Sound(buffer=apply_gain(a.tobytes(), gain))
        snd.set_volume(max(0.0, min(1.0, volume)))
        return snd

    def run(self, cmds: list) -> None:
        if not self.ok:
            return
        pg = self.pg
        for c in cmds:
            op = c[0]
            if op == "play" and c[1] in self.sounds:
                ch = self.reserved.get(c[1])
                (ch.play(self.sounds[c[1]]) if ch else self.sounds[c[1]].play())
            elif op == "loop" and c[1] in self.sounds:
                self.reserved.get(c[1], pg.mixer.Channel(0)).play(self.sounds[c[1]], loops=-1)
            elif op == "stop":
                ch = self.reserved.get(c[1])
                if ch is not None:
                    ch.fadeout(c[2])
            elif op == "stop_all_sfx":
                for name, ch in self.reserved.items():
                    if name not in UI_CHANNEL_SOUNDS:
                        ch.stop()
            elif op == "pause_all":
                pg.mixer.pause()
                pg.mixer.music.pause()
            elif op == "resume_all":
                pg.mixer.unpause()
                pg.mixer.music.unpause()
            elif op == "music":
                track, start = c[1], c[2]
                if track not in self.music_files:
                    self.track = None
                    pg.mixer.music.stop()
                    continue
                self.track = track
                pg.mixer.music.load(self.music_files[track])
                pg.mixer.music.set_volume(0.0)
                pg.mixer.music.play(loops=-1, start=start)
            elif op == "music_stop":
                self.track = None
                pg.mixer.music.stop()
            elif op == "music_volume":
                self.last_music = c[1]
                self._set_music_volume()
            elif op == "sfx_master":
                self.sfx_master = c[1]
                for snd in self.sounds.values():
                    snd.set_volume(max(0.0, min(1.0, self.sfx_volume * self.sfx_master)))
            elif op == "music_master":
                self.music_master = c[1]
                self._set_music_volume()

    def _set_music_volume(self) -> None:
        if self.track is None:
            return
        v = self.music_gain.get(self.track, 0.1) * self.music_volume * self.last_music * self.music_master
        self.pg.mixer.music.set_volume(max(0.0, min(1.0, v)))
