#!/usr/bin/env python3
"""check_timing.py - read Vivado's timing summary and fail if timing is not met.

Usage (after build_bitstream.tcl):
    py scripts/vivado/check_timing.py [build/out/timing_summary.rpt]

Prints WNS / TNS / failing endpoints and the worst setup path, then exits
0 when WNS >= 0 and 1 when WNS < 0 (2 if the report cannot be read).
CI has no Vivado, so run this locally before opening a PR that changes RTL.
"""
import pathlib
import re
import sys

DEFAULT = pathlib.Path(__file__).resolve().parents[2] / "build" / "out" / "timing_summary.rpt"


def summary(text):
    """Return (wns, tns, failing, total) from the Design Timing Summary table."""
    lines = text.splitlines()
    for i, line in enumerate(lines):
        if line.strip().startswith("WNS(ns)") and i + 2 < len(lines):
            values = lines[i + 2].split()
            return float(values[0]), float(values[1]), int(values[2]), int(values[3])
    raise ValueError("no 'WNS(ns)' table found")


def worst_path(text):
    """Return the first setup path block's key fields (the worst one)."""
    start = text.find("Max Delay Paths")
    if start < 0:
        return {}
    fields = {}
    for key in ("Slack", "Source", "Destination", "Data Path Delay", "Logic Levels"):
        match = re.search(r"^\s*" + re.escape(key) + r"[^:]*:\s*(.+)$", text[start:], re.M)
        if match:
            fields[key] = " ".join(match.group(1).split())
    return fields


def main(argv):
    path = pathlib.Path(argv[1]) if len(argv) > 1 else DEFAULT
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
        wns, tns, failing, total = summary(text)
    except (OSError, ValueError) as err:
        print(f"check_timing: cannot read {path}: {err}")
        return 2
    print(f"report : {path}")
    print(f"WNS    : {wns:+.3f} ns   TNS: {tns:.3f} ns   failing endpoints: {failing} / {total}")
    for key, value in worst_path(text).items():
        print(f"{key:<16}: {value}")
    if wns < 0:
        print("TIMING FAILED: WNS < 0 - the design may misbehave on the board.")
        return 1
    print("TIMING OK: WNS >= 0")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
