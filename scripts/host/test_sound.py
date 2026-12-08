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

    def test_key_byte_ignored(self):
        self.assertIsNone(decode(0x81))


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
