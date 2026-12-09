#!/usr/bin/python3
r"""run_bridge.py — start the CHAOTETRIS bridge with the music, by double-click (#113).

Music is not in the repo: put two files in %USERPROFILE%\Music\CHAOTETRIS_MUSIC
  normal.mp3 = music during normal play,  chaos.mp3 = music during CHAOS
A missing file only turns that music off. Other options are passed on, e.g.
  py scripts/host/run_bridge.py --port COM5     or     py scripts/host/run_bridge.py --dry-run
If the bridge stops with an error, the window waits for Enter so the message can be read.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bridge  # noqa: E402  (same folder)

MUSIC_DIR = Path.home() / "Music" / "CHAOTETRIS_MUSIC"


def music_args(music_dir: Path = MUSIC_DIR) -> list[str]:
    """--music-normal / --music-chaos for the files that exist in music_dir."""
    args: list[str] = []
    for name, opt, what in (("normal.mp3", "--music-normal", "in normal play"),
                            ("chaos.mp3", "--music-chaos", "during CHAOS")):
        f = music_dir / name
        if f.is_file():
            args += [opt, str(f)]
        else:
            print(f"[run_bridge] no {f} - no music {what}")
    return args


def main(argv: list[str] | None = None) -> int:
    extra = sys.argv[1:] if argv is None else argv
    code = bridge.main(music_args() + extra)
    if code:
        input("[run_bridge] bridge stopped with an error, see above. Press Enter to close.")
    return code


if __name__ == "__main__":
    sys.exit(main())
