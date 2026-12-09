"""test_sound.py — unit tests for sound.py (no board, no speakers).

Run:  py scripts/host/test_sound.py
"""
from __future__ import annotations

import os
import sys
import unittest
from array import array

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sound  # noqa: E402
from sound import (EV_BOMB, EV_CLEAR, EV_EXPLODE, EV_FREEZE, EV_LEVEL, EV_LOCK, EV_OVER,  # noqa: E402
                   EV_UI, UI_MOVE, UI_PAUSE, UI_RESUME, UI_SELECT, Flags, SoundDirector, decode)


def ev(kind: int, arg: int = 0) -> int:
    return (kind << 3) | arg


def flags(bomb=0, chaos=0, paused=0, over=0, menu=0, playing=1) -> int:
    return 0x40 | bomb << 5 | chaos << 4 | paused << 3 | over << 2 | menu << 1 | playing


def tbyte(freeze: int, secs: int) -> int:
    return 0xC0 | freeze << 5 | secs


def ops(cmds, op):
    return [c for c in cmds if c[0] == op]


class DecodeTest(unittest.TestCase):
    def test_event(self):
        self.assertEqual(decode(ev(EV_CLEAR, 3)), ("event", EV_CLEAR, 3))
        self.assertEqual(decode(ev(EV_OVER)), ("event", EV_OVER, 0))

    def test_flags(self):
        self.assertEqual(decode(flags(bomb=1, playing=1)), ("flags", Flags(bomb=True, playing=True)))
        self.assertEqual(decode(0b01_000100), ("flags", Flags(over=True)))

    def test_time(self):
        self.assertEqual(decode(tbyte(1, 17)), ("time", True, 17))

    def test_volume_byte(self):                 # #113: 10 + {music[2:0], sfx[2:0]}, 0..5 each
        self.assertEqual(decode(0x80), ("volume", 0, 0))
        self.assertEqual(decode(0x9B), ("volume", 3, 3))
        self.assertEqual(decode(0xA3), ("volume", 3, 4))     # SFX 3, MUSIC 4
        self.assertEqual(decode(0xBF), ("volume", 5, 5))     # out of range: clamp


def vbyte(sfx: int, music: int) -> int:
    return 0x80 | music << 3 | sfx


class VolumeTest(unittest.TestCase):
    def test_masters_follow_the_settings(self):
        d = SoundDirector()
        self.assertEqual(d.on_byte(vbyte(3, 3), 0.0), [("sfx_master", 0.6), ("music_master", 0.6)])
        self.assertEqual(d.on_byte(vbyte(3, 3), 0.1), [])           # same levels: no command
        self.assertEqual(d.on_byte(vbyte(0, 3), 0.2), [("sfx_master", 0.0)])
        self.assertEqual(d.on_byte(vbyte(0, 5), 0.3), [("music_master", 1.0)])

    def test_player_scales_effects_and_music_apart(self):
        class FakeSnd:
            def __init__(self): self.vol = None
            def set_volume(self, v): self.vol = v
        class FakeMusic:
            vol = None
            def set_volume(self, v): FakeMusic.vol = v
        class FakePg:
            class mixer:
                music = FakeMusic()
        p = sound.Player.__new__(sound.Player)
        p.pg, p.ok, p.track = FakePg, True, "normal"
        p.sounds = {"lock": FakeSnd(), "hover": FakeSnd()}
        p.sfx_volume, p.music_volume, p.sfx_master, p.music_master = 0.5, 1.0, 1.0, 1.0
        p.music_gain = {"normal": 0.8}
        p.last_music = 1.0
        p.run([("music_volume", 0.5)])
        self.assertAlmostEqual(FakeMusic.vol, 0.4)
        p.run([("sfx_master", 0.4)])
        self.assertAlmostEqual(p.sounds["lock"].vol, 0.2)
        self.assertAlmostEqual(p.sounds["hover"].vol, 0.2)
        self.assertAlmostEqual(FakeMusic.vol, 0.4)          # SFX level does not touch the music
        p.run([("music_master", 0.4)])
        self.assertAlmostEqual(FakeMusic.vol, 0.16)         # 0.8 gain x 0.5 fade x 0.4 music
        self.assertAlmostEqual(p.sounds["lock"].vol, 0.2)   # ... nor the music level the effects
        p.run([("music_master", 0.0)])
        self.assertEqual(FakeMusic.vol, 0.0)
        p.run([("music_volume", 1.0)])                      # later fades keep the level
        self.assertEqual(FakeMusic.vol, 0.0)


class PreviewTest(unittest.TestCase):
    """#113: changing MUSIC in the menu plays the normal song 3 s at the new level."""
    def setUp(self):
        self.d = SoundDirector(music_len={"normal": 77.0, "chaos": 73.0})
        self.d.on_byte(flags(menu=1, playing=0), 0.0)
        self.d.on_byte(vbyte(3, 3), 0.0)                     # first value: no preview

    def test_first_value_no_preview(self):
        self.assertEqual(ops(self.d.tick(0.1), "music"), [])

    def test_change_plays_three_seconds_then_fades(self):
        self.d.on_byte(vbyte(3, 4), 1.0)
        self.assertIn(("music", "normal", 0.0), self.d.tick(1.01))
        self.d.tick(1.02)
        self.assertAlmostEqual(self.d.last_volume, 1.0)
        self.d.tick(3.9)
        self.assertAlmostEqual(self.d.last_volume, 1.0)        # still full before 3 s
        self.d.tick(4.25)
        self.assertTrue(0.0 < self.d.last_volume < 1.0)        # fading
        self.assertIn(("music_stop",), self.d.tick(4.6))       # gone after 3 s + 0.5 s fade

    def test_second_change_extends_without_restart(self):
        self.d.on_byte(vbyte(3, 4), 1.0)
        self.d.tick(1.01)
        self.d.on_byte(vbyte(3, 5), 3.0)
        cmds = self.d.tick(3.01)
        self.assertEqual(ops(cmds, "music"), [])               # no restart
        self.assertEqual(ops(self.d.tick(4.6), "music_stop"), [])   # extended to 6 s
        self.assertIn(("music_stop",), self.d.tick(6.6))

    def test_sfx_change_does_not_preview(self):
        self.d.on_byte(vbyte(4, 3), 1.0)
        self.assertEqual(ops(self.d.tick(1.01), "music"), [])

    def test_no_preview_while_playing(self):
        self.d.on_byte(flags(), 1.0)                           # a game is running
        self.d.tick(1.01)
        self.d.on_byte(vbyte(3, 4), 2.0)
        self.assertEqual(ops(self.d.tick(2.01), "music"), [])  # normal song keeps going

    def test_game_start_ends_preview(self):
        self.d.on_byte(vbyte(3, 4), 1.0)
        self.d.tick(1.01)
        self.d.on_byte(flags(), 1.5)                           # START GAME during the preview
        self.assertIn(("music", "normal", 0.0), self.d.tick(1.51))   # the game song from the top
        self.assertEqual(ops(self.d.tick(5.0), "music_stop"), [])     # and it keeps playing


class BridgeKeysTest(unittest.TestCase):
    """#113 laptop -> FPGA: key byte 10 + 6 keys, extra-key byte 11 + {000, SELECT, HARD, UP}."""
    @classmethod
    def setUpClass(cls):
        import bridge
        cls.b = bridge

    def test_encode(self):
        b = self.b
        self.assertEqual(b.encode_state({b.LEFT, b.UP}), 0x81)   # UP is not in the key byte
        self.assertEqual(b.encode_ext({b.LEFT}), 0xC0)
        self.assertEqual(b.encode_ext({b.UP, b.ROTATE}), 0xC1)
        self.assertEqual(b.encode_state({b.HARD_DROP}), 0x80)  # HARD is not in the key byte
        self.assertEqual(b.encode_ext({b.HARD_DROP}), 0xC2)
        self.assertEqual(b.encode_ext({b.HARD_DROP, b.UP}), 0xC3)
        self.assertEqual(b.encode_ext({b.HARD_DROP, b.SELECT}), 0xC6)
        self.assertEqual(b.encode_state({b.SELECT}), 0x80)

    def test_keyboard_up_is_rotate_and_up(self):
        b = self.b
        self.assertEqual(set(b.key_actions(b.pygame.K_UP)), {b.ROTATE, b.UP})
        self.assertEqual(set(b.key_actions(b.pygame.K_w)), {b.ROTATE, b.UP})
        for k in (b.pygame.K_RETURN, b.pygame.K_KP_ENTER):
            self.assertEqual(set(b.key_actions(k)), {b.ROTATE})

    def test_space_and_pad_b_hard_drop(self):  # #113 round B: Space also selects in menus, pad B never
        b = self.b
        self.assertEqual(set(b.key_actions(b.pygame.K_SPACE)), {b.HARD_DROP, b.SELECT})
        class Pad:
            def get_numbuttons(self): return 4
            def get_button(self, i): return i == 1
            def get_numhats(self): return 0
            def get_numaxes(self): return 0
        self.assertEqual(b.pad_actions([Pad()]), {b.HARD_DROP})

    def test_dpad_up_is_up_only(self):
        b = self.b
        class Pad:
            def get_numbuttons(self): return 0
            def get_numhats(self): return 1
            def get_hat(self, i): return (0, 1)
            def get_numaxes(self): return 0
        self.assertEqual(b.pad_actions([Pad()]), {b.UP})

    def test_volume_line(self):                # what the bridge window shows for the SOUND byte
        b = self.b
        self.assertEqual(b.volume_line(None), "Volume from board: none yet")
        self.assertEqual(b.volume_line(0x9B), "Volume from board: SFX 3/5  MUSIC 3/5 (byte 0x9B)")
        self.assertEqual(b.volume_line(0xA0), "Volume from board: SFX 0/5  MUSIC 4/5 (byte 0xA0)")

    def test_describe(self):
        b = self.b
        self.assertEqual(b.describe(0x84), "ROTATE")
        self.assertEqual(b.describe(0xC1), "UP")
        self.assertEqual(b.describe(0xC0), "(nothing)")
        self.assertEqual(b.describe(0xC3), "UP + HARD")
        self.assertEqual(b.describe(0xC6), "HARD + SELECT")


class EffectsTest(unittest.TestCase):
    def setUp(self):
        self.d = SoundDirector()
        self.d.on_byte(flags(), 0.0)

    def test_clear_by_combo(self):
        for combo, name in ((1, "clear1"), (2, "clear2"), (3, "clear3"), (4, "clear4"), (7, "clear4")):
            self.assertIn(("play", name), self.d.on_byte(ev(EV_CLEAR, combo), 1.0), combo)

    def test_lock(self):
        self.assertEqual(self.d.on_byte(ev(EV_LOCK), 1.0), [("play", "lock")])

    def test_level_up_after_clear_waits(self):
        self.d.on_byte(ev(EV_CLEAR, 1), 1.000)
        self.assertEqual(self.d.on_byte(ev(EV_LEVEL), 1.001), [])
        self.assertEqual(ops(self.d.tick(1.10), "play"), [])
        self.assertIn(("play", "level_up"), self.d.tick(1.151))

    def test_level_up_alone_is_immediate(self):
        self.assertIn(("play", "level_up"), self.d.on_byte(ev(EV_LEVEL), 5.0))

    def test_bomb_hiss_and_explode(self):
        self.assertEqual(self.d.on_byte(ev(EV_BOMB), 1.0), [("loop", "hiss")])
        cmds = self.d.on_byte(ev(EV_EXPLODE), 2.0)
        self.assertEqual(cmds[0], ("stop", "hiss", sound.HISS_STOP_MS))
        self.assertIn(("play", "explode"), cmds)

    def test_hiss_stops_when_bomb_flag_drops(self):
        self.d.on_byte(flags(bomb=1), 0.5)
        self.d.on_byte(ev(EV_BOMB), 1.0)
        self.assertIn(("stop", "hiss", sound.HISS_STOP_MS), self.d.on_byte(flags(bomb=0), 1.5))

    def test_freeze_fades_when_freeze_ends(self):
        self.assertEqual(self.d.on_byte(ev(EV_FREEZE), 1.0), [("play", "freeze")])
        self.assertEqual(self.d.on_byte(tbyte(1, 20), 1.1), [])
        self.assertEqual(self.d.on_byte(tbyte(0, 15), 6.0), [("stop", "freeze", sound.FREEZE_STOP_MS)])

    def test_game_over(self):
        self.d.on_byte(ev(EV_BOMB), 1.0)
        cmds = self.d.on_byte(ev(EV_OVER), 2.0)
        self.assertEqual(cmds[0], ("stop_all_sfx",))
        self.assertIn(("play", "game_over"), cmds)

    def test_pause_mutes_and_resumes(self):
        self.assertEqual(self.d.on_byte(flags(paused=1), 1.0), [("pause_all",)])
        self.assertEqual(self.d.on_byte(ev(EV_LOCK), 1.1), [])          # no effects while paused
        self.assertEqual(self.d.on_byte(flags(paused=0), 2.0), [("resume_all",)])

    def test_ui_pause_then_resume(self):
        self.assertEqual(self.d.on_byte(ev(EV_UI, UI_PAUSE), 1.0), [("pause_all",), ("play", "pause")])
        # the slower status byte saying "paused" must not pause again (it would cut the pause sound)
        self.assertEqual(self.d.on_byte(flags(paused=1), 1.03), [])
        self.assertEqual(self.d.on_byte(ev(EV_LOCK), 1.1), [])
        self.assertEqual(self.d.on_byte(ev(EV_UI, UI_RESUME), 2.0), [("resume_all",), ("play", "select")])
        self.assertEqual(self.d.on_byte(flags(paused=0), 2.03), [])
        self.assertEqual(self.d.on_byte(ev(EV_LOCK), 2.1), [("play", "lock")])

    def test_ui_menu_sounds(self):
        self.assertEqual(self.d.on_byte(ev(EV_UI, UI_MOVE), 1.0), [("play", "hover")])
        self.assertEqual(self.d.on_byte(ev(EV_UI, UI_SELECT), 1.1), [("play", "select")])

    def test_ui_sounds_have_their_own_channel(self):
        for name in ("pause", "select", "hover"):
            self.assertIn(name, sound.UI_CHANNEL_SOUNDS)
            self.assertIn(name, sound.SFX)

    def test_menu_stops_everything(self):
        self.d.tick(0.0)
        cmds = self.d.on_byte(flags(menu=1, playing=0), 1.0)
        self.assertIn(("stop_all_sfx",), cmds)


class MusicTest(unittest.TestCase):
    def setUp(self):
        self.d = SoundDirector(music_len={"normal": 77.0, "chaos": 73.0})
        self.d.on_byte(tbyte(0, 20), 0.0)
        self.d.on_byte(flags(), 0.0)

    def vol(self, now):
        v = ops(self.d.tick(now), "music_volume")
        return v[-1][1] if v else self.d.last_volume

    def test_starts_normal_at_zero(self):
        self.assertIn(("music", "normal", 0.0), self.d.tick(0.01))
        self.assertAlmostEqual(self.vol(0.02), 1.0)

    def test_fade_before_chaos_then_switch_and_resume(self):
        self.d.tick(0.0)
        self.d.on_byte(tbyte(0, 3), 10.0)                 # 3 s before CHAOS
        self.assertAlmostEqual(self.vol(10.0), 1.0, places=2)
        self.d.on_byte(tbyte(0, 2), 11.0)
        self.assertAlmostEqual(self.vol(11.5), 0.5, places=2)
        self.d.on_byte(tbyte(0, 0), 13.0)
        self.assertAlmostEqual(self.vol(13.0), 0.0, places=2)
        self.d.on_byte(flags(chaos=1), 13.2)
        self.d.on_byte(tbyte(0, 5), 13.2)
        cmds = self.d.tick(13.2)
        self.assertIn(("music", "chaos", 0.0), cmds)
        self.assertAlmostEqual(self.vol(13.3), 1.0, places=2)
        self.d.on_byte(tbyte(0, 1), 17.2)                 # last second of CHAOS
        self.assertAlmostEqual(self.vol(17.7), 0.5, places=2)
        self.d.on_byte(flags(chaos=0), 18.2)
        self.d.on_byte(tbyte(0, 29), 18.2)
        cmds = self.d.tick(18.2)
        resume = ops(cmds, "music")
        self.assertEqual(resume[0][1], "normal")
        self.assertAlmostEqual(resume[0][2], 13.2, places=1)   # where the song stopped
        self.assertAlmostEqual(self.vol(18.7), 0.5, places=2)  # 1 s fade-in
        self.assertAlmostEqual(self.vol(19.3), 1.0, places=2)

    def test_pause_does_not_advance_song_position(self):
        self.d.tick(0.0)
        self.d.on_byte(flags(paused=1), 5.0)
        self.d.on_byte(flags(paused=0), 15.0)
        self.assertAlmostEqual(self.d._position(20.0), 10.0, places=3)

    def test_duck_on_explode(self):
        self.d.tick(0.0)
        self.d.on_byte(ev(EV_EXPLODE), 1.0)
        for t in range(1, 20):
            self.d.tick(1.0 + t * 0.01)
        self.assertAlmostEqual(self.d.duck, 0.5, places=2)
        for t in range(1, 60):
            self.d.tick(2.0 + t * 0.01)
        self.assertAlmostEqual(self.d.duck, 1.0, places=2)

    def test_game_over_and_menu_stop_music(self):
        self.d.tick(0.0)
        self.assertIn(("music_stop",), self.d.on_byte(ev(EV_OVER), 3.0))
        self.d.on_byte(flags(over=1, playing=0), 3.01)
        self.assertEqual(ops(self.d.tick(3.1), "music"), [])
        self.d.on_byte(flags(menu=1, playing=0), 5.0)
        self.d.on_byte(flags(playing=1), 6.0)
        self.assertIn(("music", "normal", 0.0), self.d.tick(6.0))     # a new game starts over


class LevelTest(unittest.TestCase):
    def test_trail_silence(self):
        a = array("h", [0, 0, 5000, 4000, 10, -10, 0, 1])
        self.assertEqual(sound.trail_silence(a, 2), 1)        # a quiet tail (+-10) is kept

    def test_flatten_evens_out_a_late_swell(self):
        import math
        freq, ch = 8000, 1
        quiet = int(32767 * 10 ** (-34 / 20) * math.sqrt(2))
        loud = int(32767 * 10 ** (-26 / 20) * math.sqrt(2))
        sig = array("h", [int((quiet if i < 3 * freq else loud) * math.sin(i * 0.3)) for i in range(4 * freq)])
        out = sound.flatten(sig, ch, freq)
        win = freq // 4
        levels = [sound.rms_db(out[i:i + win]) for i in range(0, len(out) - win + 1, win)]
        self.assertLessEqual(max(levels) - min(levels), 3.0, levels)     # +-1.5 dB
        before = [sound.rms_db(sig[i:i + win]) for i in range(0, len(sig) - win + 1, win)]
        self.assertGreater(max(before) - min(before), 7.0)

    def test_flatten_keeps_silence_and_range(self):
        a = array("h", [0] * 800 + [30000, -30000] * 400)
        out = sound.flatten(a, 1, 8000)
        self.assertEqual(list(out[:400]), [0] * 400)
        self.assertTrue(all(-32768 <= x <= 32767 for x in out))

    def test_chaos_music_4db_above_normal(self):
        self.assertAlmostEqual(sound.MUSIC_TARGET_DB["chaos"] - sound.MUSIC_TARGET_DB["normal"], 4.0)

    def test_lead_silence(self):
        a = array("h", [0, 0, 10, -10, 5000, 4000, 0, 0])
        self.assertEqual(sound.lead_silence(a, 2), 2)

    def test_gain_hits_target(self):
        self.assertAlmostEqual(sound.match_gain(-30.0, 100, -20.0), 10 ** 0.5, places=4)

    def test_gain_never_clips(self):
        g = sound.match_gain(-40.0, 20000, -10.0)
        self.assertLessEqual(20000 * g, 32767 * 10 ** (-1 / 20) + 1e-6)

    def test_apply_gain_clips(self):
        out = array("h")
        out.frombytes(sound.apply_gain(array("h", [1000, -30000, 30000]).tobytes(), 2.0))
        self.assertEqual(list(out), [2000, -32768, 32767])

    def test_rms(self):
        self.assertAlmostEqual(sound.rms_db(array("h", [32767, -32767] * 10)), 0.0, places=2)


if __name__ == "__main__":
    unittest.main(verbosity=1)
