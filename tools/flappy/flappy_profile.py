#!/usr/bin/env python3
"""Measure where Flappy's CPU time goes, routine by routine.

    make flappy-profile
    .venv/bin/python tools/flappy/flappy_profile.py build/flappy-demo-g.prg \\
        build/flappy-demo-g.lbl [--frames 6000] [--json FILE]

Runs the demo build (it plays by itself) in py65, a 6502 emulator: the
program is loaded in 64 KB of memory, `frame` is called once per frame as
the raster interrupt would, and the cycles of every instruction are added
to the routine it belongs to. Normal and Champion are played in turn.

It is a CPU alone: no VIC-II, no SID, no KERNAL. The cycles are those of
the 6502 (with page crossings); what the real machine adds is listed in the
report: the bad lines that stop the CPU, and the KERNAL's way into and out
of the interrupt.
"""

import argparse
import bisect
import collections
import json
import statistics
import sys

try:
    from py65.devices.mpu6502 import MPU
    from py65.memory import ObservableMemory
except ImportError:
    sys.exit("py65 is missing: run `make setup` (it installs it in .venv)")

FRAME_CYCLES = 312 * 63          # PAL: 312 lines of 63 cycles
KERNAL_IRQ = 7 + 29 + 18         # interrupt, $FF48 (push, test BRK, jmp), $EA81

# routine -> category; anything not listed is "game"
CATEGORY = {
    "scroll": "scroll", "set_scroll": "scroll", "shift_playfield": "scroll",
    "next_column": "scroll", "pick_gap": "scroll", "random": "scroll",
    "play_song": "sound", "stop_music": "sound", "start_pattern": "sound",
    "music_tick": "sound", "play_row": "sound", "load_voice": "sound",
    "play_note": "sound", "play_sfx": "sound", "sfx_tick": "sound",
    "sound_init": "sound",
    "irq": "irq", "frame": "irq",
    "autopilot": "demo",
    "rotate_skyline": "parallax", "band_column": "parallax", "draw_band": "parallax",
    "move_clouds": "parallax",
}
CATEGORIES = ["irq", "scroll", "parallax", "game", "sound", "demo"]


class Machine:
    def __init__(self, prg, labels):
        self.lbl = {}
        for line in open(labels):
            _, addr, name = line.split()
            self.lbl[name.lstrip(".")] = int(addr, 16)
        data = open(prg, "rb").read()
        self.mem = ObservableMemory()
        load = data[0] | data[1] << 8
        for i, b in enumerate(data[2:]):
            self.mem[load + i] = b
        self.end = load + len(data) - 2
        # CIA1: nothing pressed (the demo presses for itself)
        self.pra = [0xFF]
        self.mem.subscribe_to_write([0xDC00], lambda a, v: self.pra.__setitem__(0, v))
        self.mem.subscribe_to_read([0xDC00], lambda a: self.pra[0])
        self.mem.subscribe_to_read([0xDC01], lambda a: 0xFF)
        self.cpu = MPU(memory=self.mem)
        code = sorted((a, n) for n, a in self.lbl.items()
                      if "@" not in n and not n.startswith("__") and a < self.end)
        self.addrs = [a for a, _ in code]
        self.names = [n for _, n in code]

    def routine(self, pc):
        i = bisect.bisect_right(self.addrs, pc) - 1
        return self.names[i] if i >= 0 else "?"

    def set(self, name, value):
        self.mem[self.lbl[name]] = value

    def get(self, name):
        return self.mem[self.lbl[name]]

    def call(self, name, a=0, profile=None):
        """JSR to a routine from a stub at $0300; with profile, add the
        cycles of each instruction to its routine."""
        addr = self.lbl[name]
        for i, b in enumerate((0x20, addr & 255, addr >> 8, 0xEA)):
            self.mem[0x0300 + i] = b
        cpu = self.cpu
        cpu.pc, cpu.sp, cpu.a = 0x0300, 0xFF, a
        total = 0
        while cpu.pc != 0x0303:
            pc, c0 = cpu.pc, cpu.processorCycles
            cpu.step()
            d = cpu.processorCycles - c0
            total += d
            if profile is not None:
                profile[self.routine(pc) if pc != 0x0300 else "irq"] += d
        return total

    def boot(self, level):
        """What `start` does, without the KERNAL and the IRQ set-up."""
        self.call("sound_init")
        self.set("music_on", 1)
        for name in ("quit", "tick", "button", "skey", "joyprev", "flash", "score"):
            self.set(name, 0)
        self.mem[self.lbl["score"] + 1] = 0
        for k in range(3):
            self.mem[self.lbl["best_lo"] + k] = 0
            self.mem[self.lbl["best_hi"] + k] = 0
        self.set("seed", 1)
        self.set("level", level)
        self.call("new_game")


def play(prg, labels, level, frames):
    m = Machine(prg, labels)
    m.boot(level)
    per_frame = []
    routines = collections.Counter()
    for _ in range(frames):
        state, xscroll = m.get("state"), m.get("xscroll")
        prof = collections.Counter()
        m.call("frame", profile=prof)
        routines.update(prof)
        cats = collections.Counter()
        for r, c in prof.items():
            cats[CATEGORY.get(r, "game")] += c
        per_frame.append({"state": state, "xscroll": xscroll, **cats})
    return per_frame, routines


def summary(per_frame, routines):
    play = [f for f in per_frame if f["state"] == 1]
    coarse = [f for f in play if f.get("scroll", 0) > 5000]
    fine = [f for f in play if f.get("scroll", 0) <= 5000 and f.get("parallax", 0) <= 2000]
    rotation = [f for f in play if f.get("parallax", 0) > 2000]

    def stats(group):
        out = {}
        for c in CATEGORIES:
            vals = [f.get(c, 0) for f in group] or [0]
            out[c] = {"mean": round(statistics.mean(vals)), "max": max(vals)}
        tot = [sum(f.get(c, 0) for c in CATEGORIES) for f in group] or [0]
        out["total"] = {"mean": round(statistics.mean(tot)), "max": max(tot)}
        return out

    music_row = [f for f in fine if f.get("sound", 0) > 600]
    no_row = [f for f in fine if f.get("sound", 0) <= 600]
    total = sum(routines.values())
    share = {c: round(100 * statistics.mean(f.get(c, 0) for f in play) / FRAME_CYCLES, 1)
             for c in CATEGORIES}
    return {
        "share": share,
        "frames": len(per_frame),
        "flying": len(play),
        "frame_cycles": FRAME_CYCLES,
        "kernal_irq": KERNAL_IRQ,
        "coarse": stats(coarse),
        "rotation": stats(rotation),
        "fine_music_row": stats(music_row),
        "fine": stats(no_row),
        "play_mean": round(statistics.mean(
            sum(f.get(c, 0) for c in CATEGORIES) for f in play)),
        "worst": max(sum(f.get(c, 0) for c in CATEGORIES) for f in per_frame),
        "routines": [(r, c, round(100 * c / total, 1))
                     for r, c in routines.most_common(15)],
    }


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("prg")
    ap.add_argument("labels")
    ap.add_argument("--frames", type=int, default=6000)
    ap.add_argument("--json", help="write the summary here (for flappy_figures.py)")
    args = ap.parse_args()
    out = {}
    for level, name in ((1, "normal"), (2, "champion")):
        per_frame, routines = play(args.prg, args.labels, level, args.frames)
        s = summary(per_frame, routines)
        out[name] = s
        k = KERNAL_IRQ
        print(f"\n{name}: {s['frames']} frames, {s['flying']} flying "
              f"(a PAL frame has {FRAME_CYCLES} cycles)")
        print(f"  {'frame':38} {'mean':>7} {'max':>7}   (+{k} KERNAL interrupt entry/exit)")
        for label, key in (("flying, coarse scroll (1 in 4)", "coarse"),
                           ("flying, skyline rotation (2 in 4)", "rotation"),
                           ("flying, fine scroll, a row of music", "fine_music_row"),
                           ("flying, fine scroll", "fine")):
            t = s[key]["total"]
            print(f"  {label:38} {t['mean']:7} {t['max']:7}   "
                  + "  ".join(f"{c} {s[key][c]['mean']}" for c in CATEGORIES))
        print(f"  mean while flying: {s['play_mean']} cycles = "
              f"{100 * s['play_mean'] / FRAME_CYCLES:.0f} % of the CPU; "
              f"worst frame {s['worst']} = {100 * s['worst'] / FRAME_CYCLES:.0f} %")
        print("  routines (share of all the cycles):")
        for r, c, p in s["routines"][:10]:
            print(f"    {r:18} {p:5.1f} %")
    if args.json:
        with open(args.json, "w") as f:
            json.dump(out, f, indent=1)
        print("\nwrote", args.json)


if __name__ == "__main__":
    main()
