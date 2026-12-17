#!/usr/bin/env python3
"""Play Defender of the Turtles many times with a bot, and count the eggs.

    make turtles-balance
    .venv/bin/python tools/turtles/turtles_balance.py build/turtles.prg build/turtles.lbl \\
        [--games 4] [--nights 5] [--json FILE] [--svg FILE]

The game runs in py65, as in tools/turtles/turtles_profile.py (its Machine), but
without measuring cycles. A bot plays it, a little better than the
profiler's autopilot: it goes for the nearest enemy, shoos the jaguar from
a little way off (closer, it would be knocked down), and comes to an
eating vulture from behind (from the right: in front, it would be
pecked). It does not yell. Lives are topped up, so every game gets through
all the nights.

The game is the same every time for the same moves (its random numbers
start from the same seed every night), so every game here starts each
night from a seed of its own.

For every night, and every light step of it, it counts:
  laid       eggs laid (6 a nest)
  lost_*     eggs taken, by whom: small crabs, medium crabs, the vulture,
             the jaguar (a small crab's egg counts as lost when it is taken,
             and as back when Kim takes it back)
  back       eggs Kim took back from small crabs
  nests_lost nests emptied (a turtle less in the status line)
and, at dawn, saved: the eggs still in their nests. The figure shows how
many of the eggs laid were saved, night by night, and where the others went.

The bot is not a player: what matters is how the numbers change when the
pace of the game (pacing, in turtles.s) changes, more than the numbers.
"""

import argparse
import collections
import json
import os
import statistics
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from turtles_profile import Machine, IRQ_EXIT      # noqa: E402

CAUSES = ["small", "medium", "vulture", "jaguar", "other"]
STEPS = ["night", "pre-dawn", "first light", "dawn"]


class Game(Machine):
    def interrupt_fast(self):
        cpu = self.cpu
        cpu.pc = self.mem[0x314] | self.mem[0x315] << 8
        while cpu.pc != IRQ_EXIT:
            cpu.step()

    def frame_fast(self):
        irq = self.lbl["irq"]
        self.interrupt_fast()
        while (self.mem[0x314] | self.mem[0x315] << 8) != irq:
            self.interrupt_fast()
        self.main_loop()

    def word(self, lo, hi=None, i=0):
        return self.get(lo, i) | self.get(hi or lo, i + (0 if hi else 1)) << 8


def bot(m):
    """Joystick bits (0 = pressed) for Kim."""
    kx = m.word("kim_x")
    ky = m.get("kim_y")
    targets = []                # (x, y Kim should go to, fire when there)
    for i in range(2):
        if m.get("c_state", i) in (1, 2, 3):
            targets.append((m.get("c_x", i) | m.get("c_xh", i) << 8, m.get("c_y", i) - 6))
    vs = m.get("v_state")
    if vs in (3, 5):            # eating or hopping: from its right
        targets.append((m.word("v_x") + 18, m.get("v_y") - 3))
    elif vs == 2:
        targets.append((m.word("v_x"), m.get("v_y") - 3))
    elif vs == 1 and not ("v_pass" in m.lbl and m.get("v_pass")):
        targets.append((m.word("v_tx") + 18, m.get("v_ty") - 3))
    js = m.get("j_state")
    if js in (1, 2, 3):         # the jaguar: 26 pixels from its middle
        jx = m.word("j_x") + 12
        side = -26 if kx < jx else 26
        targets.append((jx + side, m.get("j_y")))
    if not targets:
        nests = [(m.get("n_col", i) * 8 - 4, m.get("n_row", i) * 8 - 10)
                 for i in range(m.get("nests"))
                 if m.get("n_eggs", i) and not m.get("n_lost", i)]
        targets = nests or [(m.word("cam_x") + 140, 90)]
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
    if abs(tx - kx) < 20 and abs(ty - ky) < 18 and m.get("fprev") == 0:
        bits |= 16
    return 0xFF & ~bits


def cause(m, nest):
    """Who took an egg from this nest just now."""
    for i in range(2):          # (a small crab is already carrying it)
        if m.get("c_state", i) in (2, 3) and m.get("c_nest", i) == nest:
            return "medium" if m.get("c_big", i) else "small"
    if m.get("v_state") == 3 and m.get("v_nest") == nest:
        return "vulture"
    if m.get("j_state") == 2 and m.get("j_nest") == nest:
        return "jaguar"
    return "other"


def play(prg, labels, nights, seed):
    m = Game(prg, labels)
    m.boot()
    stats = {}                  # night -> step -> Counter
    saved = {}
    eggs = [0] * 8
    lost = [0] * 8
    nests = 0
    night = 0
    frames = 0
    seeded = 0
    while True:
        n = m.get("night")
        if n > nights:
            break
        phase = m.get("phase")
        if n != night:          # a new night: forget the old nests
            if night:
                saved[night] = last_saved
            night = n
            eggs = [0] * 8
            lost = [0] * 8
            nests = 0
        if phase == 0 and seeded != n:
            m.put("seed", (seed * 37 + n * 11) % 255 + 1)
            seeded = n
        if m.get("lives") < 3:
            m.put("lives", 3)
        m.joy = bot(m) if phase == 0 else (0xEF if frames % 50 == 49 else 0xFF)
        m.frame_fast()
        frames += 1
        if m.get("phase") != 0:     # only the game: at dawn the hatchlings
            continue                # take the eggs, the night's points follow
        st = stats.setdefault(n, {}).setdefault(min(m.get("step"), 3),
                                                  collections.Counter())
        nn = m.get("nests")
        while nests < nn:
            st["laid"] += 6
            eggs[nests] = m.get("n_eggs", nests)
            nests += 1
        for i in range(nests):
            e = m.get("n_eggs", i)
            if e < eggs[i]:
                st["lost_" + cause(m, i)] += eggs[i] - e
            elif e > eggs[i]:
                st["back"] += e - eggs[i]
            eggs[i] = e
            if m.get("n_lost", i) and not lost[i]:
                st["nests_lost"] += 1
                lost[i] = 1
        last_saved = sum(eggs[:nests])
    if night and night not in saved:
        saved[night] = last_saved
    return stats, saved


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("prg")
    ap.add_argument("labels")
    ap.add_argument("--games", type=int, default=4)
    ap.add_argument("--nights", type=int, default=5)
    ap.add_argument("--json")
    ap.add_argument("--svg")
    args = ap.parse_args()

    total = {}
    saved = collections.defaultdict(list)
    for g in range(args.games):
        stats, sv = play(args.prg, args.labels, args.nights, g + 1)
        for n, steps in stats.items():
            for s, c in steps.items():
                total.setdefault(n, {}).setdefault(s, collections.Counter()).update(c)
        for n, v in sv.items():
            saved[n].append(v)
        print("game %d: saved %s" % (g + 1, [sv.get(n) for n in sorted(sv)]), flush=True)

    rows = []
    print("\n%d games, mean per game:" % args.games)
    print("night  step         laid  small medium vulture jaguar  back  nests lost")
    for n in sorted(total):
        night_laid = 0
        for s in range(4):
            c = total[n].get(s, collections.Counter())
            k = 1 / args.games
            night_laid += c["laid"]
            print("%5d  %-11s %5.1f %6.1f %6.1f %7.1f %6.1f %5.1f %6.1f" % (
                n, STEPS[s], c["laid"] * k, c["lost_small"] * k, c["lost_medium"] * k,
                c["lost_vulture"] * k, c["lost_jaguar"] * k, c["back"] * k,
                c["nests_lost"] * k))
            rows.append({"night": n, "step": STEPS[s],
                         **{key: c[key] * k for key in
                            ["laid", "lost_small", "lost_medium", "lost_vulture",
                             "lost_jaguar", "lost_other", "back", "nests_lost"]}})
        laid = night_laid / args.games
        sv = statistics.mean(saved[n]) if saved[n] else 0
        print("       saved at dawn: %.1f of %.1f eggs (%d %%)" % (
            sv, laid, round(100 * sv / laid) if laid else 0))
    if args.json:
        json.dump({"games": args.games, "rows": rows,
                   "saved": {n: statistics.mean(v) for n, v in saved.items()}},
                  open(args.json, "w"), indent=1)
        print("Wrote", args.json)
    if args.svg:
        svg(args.svg, rows, saved, args.games)
        print("Wrote", args.svg)


def svg(path, rows, saved, games):
    """A bar a night: the eggs laid, split into saved and lost (by whom)."""
    nights = sorted(saved)
    per = {n: collections.Counter() for n in nights}
    for r in rows:
        if r["night"] in per:
            for key in ("laid", "lost_small", "lost_medium", "lost_vulture",
                        "lost_jaguar", "back"):
                per[r["night"]][key] += r[key]
    colours = [("saved", "#1D9E75"), ("small crabs", "#E8A33C"),
               ("medium crabs", "#C4511F"), ("vultures", "#6B5B95"),
               ("jaguar", "#B8860B")]
    w, h, left, top, bh = 760, 120 + 50 * len(nights), 110, 50, 30
    top_laid = max(per[n]["laid"] for n in nights) or 1
    scale = 560 / top_laid
    out = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" '
           'font-family="sans-serif" font-size="12">' % (w, h),
           '<rect width="100%" height="100%" fill="white"/>',
           '<text x="20" y="25" font-size="14" fill="#222">Eggs laid in a night, '
           'and what became of them (the bot, mean of %d games)</text>' % games]
    for k, n in enumerate(nights):
        y = top + 50 * k
        c = per[n]
        sv = statistics.mean(saved[n])
        parts = [sv, c["lost_small"] - c["back"], c["lost_medium"],
                 c["lost_vulture"], c["lost_jaguar"]]
        out.append('<text x="20" y="%d" fill="#444">night %d</text>' % (y + 20, n))
        x = left
        for v, (_, col) in zip(parts, colours):
            if v > 0:
                out.append('<rect x="%.1f" y="%d" width="%.1f" height="%d" fill="%s"/>'
                           % (x, y, v * scale, bh, col))
                x += v * scale
        out.append('<text x="%.1f" y="%d" fill="#444">%d %% saved</text>'
                   % (x + 8, y + 20, round(100 * sv / c["laid"]) if c["laid"] else 0))
    y = top + 50 * len(nights) + 10
    x = left
    for name, col in colours:
        out.append('<rect x="%d" y="%d" width="12" height="12" fill="%s"/>' % (x, y, col))
        out.append('<text x="%d" y="%d" fill="#444">%s</text>' % (x + 16, y + 11, name))
        x += 120
    out.append("</svg>")
    open(path, "w").write("\n".join(out) + "\n")


if __name__ == "__main__":
    main()
