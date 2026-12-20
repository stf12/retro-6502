#!/usr/bin/env python3
"""sidplay_check.py - does the music still play the same, byte for byte?

For each app that uses the music player (Flappy, Defender of the Turtles,
merry-christmas-26), builds a test bench around its sound.s and songs.s
(tools/sidplay/harness.s), runs it in py65 for every song, a minute each,
with sound effects, holds, layers and rushes at fixed frames, and records
every write to the SID registers: (frame, register, value).

    sidplay_check.py --save build/sidplay-ref.json     # before a change
    sidplay_check.py --check build/sidplay-ref.json    # after: identical?

Needs ca65/ld65 (cc65) and py65 (make setup).
"""

import argparse
import hashlib
import json
import os
import subprocess
import sys

from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
FRAMES = 3000                           # a minute at 50 Hz

APPS = {                                # define, folder, number of songs
    "flappy": ("APP_FLAPPY", "apps/flappy", 3),
    "turtles": ("APP_TURTLES", "apps/turtles", 5),
    "merry": ("APP_MERRY", "apps/merry-christmas-26", 3),
}


def build(app):
    define, folder, _ = APPS[app]
    out = os.path.join(ROOT, "build", "sidplay")
    os.makedirs(out, exist_ok=True)
    obj, img = os.path.join(out, app + ".o"), os.path.join(out, app + ".bin")
    subprocess.run(["ca65", "-D", define, "-I", os.path.join(ROOT, folder),
                    "-I", os.path.join(ROOT, "lib"),
                    "-o", obj, os.path.join(HERE, "harness.s")], check=True)
    subprocess.run(["ld65", "-C", os.path.join(HERE, "harness.cfg"), "-o", img, obj],
                   check=True)
    return open(img, "rb").read()


def run(image, song, frames=FRAMES):
    mem = ObservableMemory()
    for i, b in enumerate(image):
        mem[0x1000 + i] = b
    writes = []
    frame = [0]
    mem.subscribe_to_write(range(0xD400, 0xD419),
                           lambda a, v: writes.append((frame[0], a - 0xD400, v)))
    mpu = MPU(memory=mem)

    def call(addr, a=0):
        mem[0x1FF], mem[0x1FE] = 0xFF, 0xEF         # RTS to $FFF0
        mpu.sp, mpu.a, mpu.pc = 0xFD, a, addr
        n = 0
        while mpu.pc != 0xFFF0:
            mpu.step()
            n += 1
            if n > 100000:
                raise RuntimeError("no return from $%04X" % addr)
    call(0x1000, song)
    for f in range(frames):
        frame[0] = f + 1
        call(0x1003)
    return writes


def fingerprint():
    out = {}
    for app, (_, _, songs) in APPS.items():
        image = build(app)
        for song in range(songs):
            w = run(image, song)
            h = hashlib.sha256(repr(w).encode()).hexdigest()
            out["%s/%d" % (app, song)] = {"writes": len(w), "sha256": h}
            print("%-10s song %d: %6d writes  %s" % (app, song, len(w), h[:16]))
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--save", metavar="JSON")
    g.add_argument("--check", metavar="JSON")
    args = ap.parse_args()
    now = fingerprint()
    if args.save:
        with open(args.save, "w") as f:
            json.dump(now, f, indent=1)
        print("saved", args.save)
        return
    ref = json.load(open(args.check))
    bad = [k for k in ref if ref[k] != now.get(k)]
    if bad:
        print("DIFFERENT:", ", ".join(bad))
        sys.exit(1)
    print("identical: %d songs, every SID write the same" % len(ref))


if __name__ == "__main__":
    main()
