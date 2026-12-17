#!/usr/bin/env python3
"""Measure where Defender of the Turtles' CPU time goes, frame by frame.

    make turtles-profile
    .venv/bin/python tools/turtles/turtles_profile.py build/turtles.prg build/turtles.lbl \\
        [--nights 3] [--json FILE] [--svg FILE]

Runs the game in py65, a 6502 emulator: the program in 64 KB of memory,
`start` up to the main loop, then, frame after frame, the four raster
interrupts (irq, irq_hud, irq_beach, irq_sea) as the VIC-II would call them,
and the main loop until it waits again. The cycles of every instruction of
the interrupts are added to the routine it belongs to.

A simple autopilot plays: Kim walks to the nearest crab or vulture that is
on the beach (or else to the middle) and shoos when it is close. Lives are
topped up, so the run gets through the nights however it plays: the later
nights have more nests and quicker crabs.

It is a CPU alone: no VIC-II, no SID, no KERNAL. The cycles are those of
the 6502 (with page crossings); the report adds what the real machine does:
the KERNAL's way into and out of each interrupt, and the bad lines.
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
BAD_LINES = 25 * 40              # the VIC-II reads the characters: 40 cycles a row
KERNAL_IRQ = 7 + 29 + 18         # interrupt, $FF48 (push, test BRK, jmp), $EA81
# The main interrupt starts at line 250. Its first part (up to its CLI:
# the controls, Kim, the camera, maybe a new screen) must end before line 58
# of the next frame, where irq_hud must start: 120 lines, less the bad line
# of row 0. The rest runs with interrupts on, interrupted by the colour
# changes, and must end before line 250 again: a frame, less the bad lines.
DEADLINE = (312 - 250 + 58) * 63 - 40
DEADLINE_ALL = 312 * 63 - 25 * 40
IRQ_EXIT = 0xEA81

CATEGORY = {
    "irq_hud": "colours", "irq_beach": "colours", "irq_sea": "colours",
    "read_controls": "controls", "read_column": "controls", "wait_phase": "controls",
    "move_kim": "kim", "blocked": "kim", "kim_on_turtle": "kim",
    "update_sprites": "sprites", "sprite_x": "sprites",
    "spawn_turtle": "turtles", "update_turtles": "turtles", "block_addr": "turtles",
    "erase_turtle": "turtles", "draw_turtle": "turtles", "leave_tracks": "turtles",
    "make_nest": "turtles",
    "spawn_crab": "crabs", "update_crabs": "crabs", "crab_step": "crabs",
    "crab_near": "crabs", "obj_near": "crabs", "shoo": "crabs", "check_pinch": "crabs",
    "pick_nest": "crabs", "draw_nest": "crabs",
    "spawn_vulture": "vulture", "update_vulture": "vulture",
    "animate_sea": "sea",
    "camera": "scroll", "camera_target": "scroll", "cam_coarse": "scroll",
    "show_back": "scroll", "redraw_turtles": "scroll", "put_cell": "turtles",
    "cell_addr": "turtles", "next_row": "turtles",
    "play_song": "sound", "stop_music": "sound", "start_pattern": "sound",
    "hold_music": "sound", "music_tick": "sound", "play_row": "sound",
    "load_voice": "sound", "play_note": "sound", "play_sfx": "sound",
    "sfx_tick": "sound", "sound_init": "sound", "sound_fx": "sound",
    "toggle_music": "sound",
    "crab_on_turtle": "crabs", "crab_pushed": "crabs", "crab_step0": "crabs",
    "crab_aside": "crabs", "crabs_apart": "crabs", "kim_on_crab": "kim",
    "jag_scares": "jaguar", "fear_x": "jaguar", "fear_y": "jaguar",
    "nests_attacked": "game", "nest_attacked": "game",
    "music_mood": "sound", "get_cell": "sound",
    "spawn_jaguar": "jaguar", "update_jaguar": "jaguar", "jag_step": "jaguar",
    "jag_active": "jaguar", "jag_obj": "jaguar", "jag_xmax": "jaguar",
    "shoo_jaguar": "jaguar", "check_knock": "jaguar", "jaguar_sprites": "jaguar",
    "draw_radar": "radar", "show_radar": "radar", "rrow_of": "radar",
    "rplot_x": "radar", "rplot_col": "radar", "rplot_px": "radar",
}
CATEGORIES = ["game", "colours", "controls", "kim", "sprites", "turtles", "crabs",
              "vulture", "sea", "sound", "scroll", "radar", "jaguar"]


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
        end = load + len(data) - 2
        # CIA1: port A drives the keyboard columns and reads the joystick
        self.pra, self.joy = [0xFF], 0xFF
        self.mem.subscribe_to_write([0xDC00], lambda a, v: self.pra.__setitem__(0, v))
        self.mem.subscribe_to_read([0xDC00], lambda a: self.pra[0] & self.joy)
        self.mem.subscribe_to_read([0xDC01], lambda a: 0xFF)
        # the raster: moves on at every read, so that irq_hud's wait ends
        self.raster = [0]
        self.mem.subscribe_to_read([0xD012], self._raster)
        self.cpu = MPU(memory=self.mem)
        code = sorted((a, n) for n, a in self.lbl.items()
                      if "@" not in n and not n.startswith("__") and a < end)
        self.addrs = [a for a, _ in code]
        self.names = [n for _, n in code]

    def _raster(self, a):
        self.raster[0] = (self.raster[0] + 1) % 312
        return self.raster[0] & 255

    def routine(self, pc):
        i = bisect.bisect_right(self.addrs, pc) - 1
        return self.names[i] if i >= 0 else "?"

    def get(self, name, i=0):
        return self.mem[self.lbl[name] + i]

    def put(self, name, value, i=0):
        self.mem[self.lbl[name] + i] = value

    def run_until(self, stops, limit=2_000_000):
        cpu = self.cpu
        for _ in range(limit):
            if cpu.pc in stops:
                return
            cpu.step()
        sys.exit("runaway at $%04X" % cpu.pc)

    def boot(self):
        cpu = self.cpu
        cpu.pc, cpu.sp = self.lbl["start"], 0xF0
        self.run_until({self.lbl["main"]})

    def interrupt(self, profile):
        """The interrupt the vector points to, up to the KERNAL's exit; its
        cycles, and those up to its CLI (all of them if it has none)."""
        cpu = self.cpu
        cpu.pc = self.mem[0x314] | self.mem[0x315] << 8
        total, first = 0, None
        while cpu.pc != IRQ_EXIT:
            if first is None and self.mem[cpu.pc] == 0x58:      # CLI
                first = total
            pc, c0 = cpu.pc, cpu.processorCycles
            cpu.step()
            d = cpu.processorCycles - c0
            total += d
            profile[self.routine(pc)] += d
        self.first = total if first is None else first
        return total

    def main_loop(self):
        """The main loop until it is back at its top; its cycles."""
        cpu = self.cpu
        main = self.lbl["main"]
        c0 = cpu.processorCycles
        cpu.pc = main
        cpu.step()
        self.run_until({main, self.lbl["leave"]})
        return cpu.processorCycles - c0

    def frame(self, profile):
        irq = self.lbl["irq"]
        main_cycles = self.interrupt(profile)
        first = self.first
        others = 0
        while (self.mem[0x314] | self.mem[0x315] << 8) != irq:
            others += self.interrupt(profile)
        loop = self.main_loop()
        return main_cycles, first, others, loop


def autopilot(m):
    """Joystick bits (0 = pressed) for Kim: to the nearest enemy, fire when close."""
    kx = m.get("kim_x") | m.get("kim_x", 1) << 8
    ky = m.get("kim_y")
    targets = []
    for i in range(2):
        if m.get("c_state", i) in (1, 2, 3):
            targets.append((m.get("c_x", i) | m.get("c_xh", i) << 8, m.get("c_y", i) - 6))
    if m.get("v_state") in (2, 3, 5):
        targets.append((m.get("v_x") | m.get("v_x", 1) << 8, m.get("v_y") - 3))
    elif m.get("v_state") == 1:
        targets.append((m.get("v_tx") | m.get("v_tx", 1) << 8, m.get("v_ty") - 3))
    if not targets:
        targets = [(148, 90)]
    tx, ty = min(targets, key=lambda t: abs(t[0] - kx) + abs(t[1] - ky))
    bits = 0
    if tx < kx - 2:
        bits |= 4
    elif tx > kx + 2:
        bits |= 8
    if ty < ky - 2:
        bits |= 1
    elif ty > ky + 2:
        bits |= 2
    if abs(tx - kx) < 16 and abs(ty - ky) < 16 and m.get("fprev") == 0:
        bits |= 16
    return 0xFF & ~bits


def play(prg, labels, nights):
    m = Machine(prg, labels)
    m.boot()
    frames, routines = [], collections.Counter()
    while m.get("night") <= nights:
        if m.get("lives") < 3:
            m.put("lives", 3)
        phase = m.get("phase")
        m.joy = autopilot(m) if phase == 0 else (0xEF if len(frames) % 50 == 49 else 0xFF)
        prof = collections.Counter()
        main_cycles, first, others, loop = m.frame(prof)
        routines.update(prof)
        cats = collections.Counter()
        for r, c in prof.items():
            cats[CATEGORY.get(r, "game")] += c
        frames.append({"phase": phase, "night": m.get("night"), "main": main_cycles,
                       "first": first, "others": others, "loop": loop, **cats})
    return frames, routines


def summary(frames, routines):
    play = [f for f in frames if f["phase"] == 0]
    main = [f["main"] for f in play]
    total = [f["main"] + f["others"] for f in play]
    k4 = 4 * KERNAL_IRQ
    worst = max(play, key=lambda f: f["main"])
    allc = sum(routines.values())
    return {
        "frames": len(frames),
        "playing": len(play),
        "frame_cycles": FRAME_CYCLES,
        "bad_lines": BAD_LINES,
        "kernal_irq": KERNAL_IRQ,
        "deadline": DEADLINE,
        "deadline_all": DEADLINE_ALL,
        "first": {"mean": round(statistics.mean(f["first"] for f in play)),
                  "max": max(f["first"] for f in play)},
        "main": {"mean": round(statistics.mean(main)),
                 "p99": sorted(main)[int(len(main) * 0.99)], "max": max(main)},
        "total": {"mean": round(statistics.mean(total)) + k4, "max": max(total) + k4},
        "mean_by_category": {c: round(statistics.mean(f.get(c, 0) for f in play))
                             for c in CATEGORIES},
        "worst_by_category": {c: worst.get(c, 0) for c in CATEGORIES},
        "worst_night": worst["night"],
        "main_loop": {"mean": round(statistics.mean(f["loop"] for f in play)),
                      "max": max(f["loop"] for f in play)},
        "routines": [(r, c, round(100 * c / allc, 1)) for r, c in routines.most_common(12)],
    }


def t_max(s):
    return s["total"]["max"]


def svg(s):
    """Two bars, the mean frame and the worst frame, by category, against
    the deadline of the main interrupt and the frame's free cycles."""
    colours = {"game": "#888780", "colours": "#B4B2A9", "controls": "#5F5E5A",
               "kim": "#1D9E75", "sprites": "#5DCAA5", "turtles": "#D85A30",
               "crabs": "#EF9F27", "vulture": "#7F77DD", "sea": "#378ADD", "sound": "#D4537E", "scroll": "#639922",
               "radar": "#E24B4A", "jaguar": "#BA7517"}
    free = s["frame_cycles"] - s["bad_lines"]
    w, x0, scale = 680, 150, 480 / free
    rows = [("mean frame", s["mean_by_category"]), ("worst frame", s["worst_by_category"])]
    out = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d 250" '
           'font-family="sans-serif" font-size="12">' % w,
           '<title>Where the 6502\'s time goes in Defender of the Turtles</title>']
    for i, (label, cats) in enumerate(rows):
        y = 40 + i * 50
        out.append('<text x="10" y="%d">%s</text>' % (y + 15, label))
        x = x0
        for c in CATEGORIES:
            v = cats.get(c, 0)
            if v:
                out.append('<rect x="%.1f" y="%d" width="%.1f" height="22" fill="%s"/>'
                           % (x, y, v * scale, colours[c]))
                x += v * scale
        out.append('<text x="%.1f" y="%d">%d cycles</text>'
                   % (x + 6, y + 15, sum(cats.values())))
    for value, label in ((s["deadline"], "deadline of its first part"),
                         (free, "deadline of it all (a frame, less the bad lines)")):
        x = x0 + value * scale
        out.append('<line x1="%.1f" y1="30" x2="%.1f" y2="150" stroke="#444" '
                   'stroke-dasharray="4 3"/>' % (x, x))
        out.append('<text x="%.1f" y="%d" text-anchor="end">%s: %d</text>'
                   % (x - 4, 165 if value == free else 25, label, value))
    for i, c in enumerate(CATEGORIES):
        x, y = 10 + (i % 5) * 130, 195 + (i // 5) * 22
        out.append('<rect x="%d" y="%d" width="12" height="12" fill="%s"/>'
                   % (x, y, colours[c]))
        out.append('<text x="%d" y="%d">%s</text>' % (x + 18, y + 10, c))
    out.append("</svg>")
    return "\n".join(out)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("prg")
    ap.add_argument("labels")
    ap.add_argument("--nights", type=int, default=3)
    ap.add_argument("--json", help="write the summary here")
    ap.add_argument("--svg", help="draw the figure here")
    args = ap.parse_args()
    frames, routines = play(args.prg, args.labels, args.nights)
    s = summary(frames, routines)
    k = KERNAL_IRQ
    free = FRAME_CYCLES - BAD_LINES
    print(f"{s['frames']} frames, {s['playing']} playing, {args.nights} nights "
          f"(a PAL frame has {FRAME_CYCLES} cycles, {free} without the bad lines)")
    mi, fi = s["main"], s["first"]
    print(f"  main interrupt, first part (up to CLI): mean {fi['mean']}, worst "
          f"{fi['max']} (+{k} KERNAL); it must end in {DEADLINE}: margin "
          f"{DEADLINE - fi['max'] - k}")
    print(f"  main interrupt, all of it: mean {mi['mean']}, 99 % under {mi['p99']}, worst "
          f"{mi['max']}; with the colour changes it must end in {DEADLINE_ALL}: margin "
          f"{DEADLINE_ALL - t_max(s)}")
    t = s["total"]
    print(f"  all four interrupts with the KERNAL: mean {t['mean']} = "
          f"{100 * t['mean'] / free:.0f} % of the CPU, worst {t['max']} = "
          f"{100 * t['max'] / free:.0f} % (night {s['worst_night']})")
    ml = s["main_loop"]
    print(f"  main loop (copying a window for the scroll, colours, counters): "
          f"mean {ml['mean']}, worst {ml['max']} cycles")
    print("  mean frame:  " + "  ".join(f"{c} {v}" for c, v in s["mean_by_category"].items()))
    print("  worst frame: " + "  ".join(f"{c} {v}" for c, v in s["worst_by_category"].items()))
    print("  routines (share of all the cycles):")
    for r, c, p in s["routines"][:10]:
        print(f"    {r:18} {p:5.1f} %")
    if args.json:
        with open(args.json, "w") as f:
            json.dump(s, f, indent=1)
        print("wrote", args.json)
    if args.svg:
        with open(args.svg, "w") as f:
            f.write(svg(s))
        print("wrote", args.svg)


if __name__ == "__main__":
    main()
