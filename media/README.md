# media/
**Purpose:** small images used in the report or docs, and the game's sound effects.
**What belongs here:** `media/waveforms/<module>/YYYYMMDD-desc.png`, `media/board/YYYYMMDD-desc.jpg`, `media/ui/YYYYMMDD-desc.png` — PNG/JPG under 1 MB.
Also `media/sfx/<name>.mp3|wav|ogg` — game sound effects played by `scripts/host/bridge.py` (lower-case names, under 1 MB each). Music tracks are not committed; bridge.py takes them as local paths.
**What does NOT belong here:** videos (→ link in `VIDEOS.md`), screenshots only needed for a PR (drag them into the PR instead).
