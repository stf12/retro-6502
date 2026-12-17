#!/usr/bin/env python3
"""Draw the figures of docs/turtles.md as SVG files.

    python3 tools/turtles/turtles_figures.py [apps/turtles/turtles.s] [-o docs/images]
    make turtles-figures

The sprites come from the art in tools/turtles/turtles_gfx.py, the numbers (raster
lines, speeds, the pace of every night, the memory map) from turtles.s and
build/turtles.map, so the pictures follow the game when it changes. The
drawing helpers (Svg, colours) are Flappy's (tools/flappy/flappy_figures.py). Only
the Python standard library is needed.
"""

import argparse
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "flappy"))
import turtles_gfx as gfx                                   # noqa: E402
from flappy_figures import (Svg, hexrgb, ca65_value, TEXT, INK, ACCENT,   # noqa: E402
                            ACCENT_BG, GREEN, GREEN_BG, GREY_BG, RED)


# --- reading turtles.s -------------------------------------------------------------

def read_names(path):
    names = {}
    for line in open(path, encoding="utf-8"):
        m = re.match(r"^([A-Za-z_]\w*)\s*=\s*([^;]+)", line)
        if m:
            try:
                names[m.group(1)] = ca65_value(m.group(2), names)
            except Exception:
                pass
    return names


def read_pacing(path):
    """The rows of the pacing table: lists of 10 numbers (flags by name)."""
    rows, on = [], False
    for line in open(path, encoding="utf-8"):
        if line.startswith("pacing:"):
            on = True
            continue
        if on:
            s = line.split(";")[0].strip()
            if not s.startswith(".byte"):
                break
            vals = [v.strip() for v in s[5:].split(",")]
            rows.append(vals)
    return rows


def read_map(path):
    """Segment name -> (start, end) from ld65's map file."""
    segs = {}
    if not os.path.exists(path):
        return segs
    for line in open(path):
        m = re.match(r"^(\w+)\s+([0-9A-F]{6})\s+([0-9A-F]{6})\s+([0-9A-F]{6})", line)
        if m:
            segs[m.group(1)] = (int(m.group(2), 16), int(m.group(3), 16))
    return segs


# --- sprites ------------------------------------------------------------------------

def draw_sprite(svg, x, y, rows, colours, pw=3, ph=3, wide=2):
    """rows of characters; colours: char -> palette index (absent: clear)."""
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            col = colours.get(ch)
            if col is not None:
                svg.rect(x + c * pw * wide, y + r * ph, pw * wide, ph, hexrgb(col))


def trim(rows):
    """Without the empty rows at the bottom."""
    rows = list(rows)
    while rows and rows[-1].strip(".") == "":
        rows.pop()
    return rows


def fig_sprites(out):
    KIM = {"g": 5, "s": 10, "h": 0}
    SHOES = {"b": 14}
    CRAB = {"s": 10, "o": 8, "h": 0}
    MCRAB = {"s": 10, "o": 2, "h": 0}
    VULT = {"s": 10, "k": 9, "h": 0}
    JAG = {"s": 10, "o": 7, "h": 0}
    svg = Svg(760, 520, "The sprites", crisp=True)
    svg.text(30, 30, "The sprites (12 multicolour pixels wide: 24 on the screen)", 15, INK,
             weight=500)
    sand = hexrgb(15)

    def cell(x, y, w, h, label):
        svg.rect(x - 6, y - 6, w + 12, h + 12, sand, None, rx=4)
        svg.text(x + w / 2, y + h + 22, label, 11, INK, "middle")

    # Kim
    y = 60
    x = 30
    for name, frames in gfx.FACINGS:
        rows = frames[1]
        cell(x, y, 72, 63, "Kim " + name.lower())
        draw_sprite(svg, x, y, rows, KIM)
        draw_sprite(svg, x, y, rows, SHOES)
        x += 100
    rows = gfx.SHOO[0][1][1]
    cell(x, y, 72, 63, "shooing")
    draw_sprite(svg, x, y, rows, KIM)
    draw_sprite(svg, x, y, rows, SHOES)
    x += 100
    rows = gfx.KIM_DOWN[12:]
    cell(x, y + 36, 72, 27, "knocked down")
    draw_sprite(svg, x, y + 36, rows, KIM)
    draw_sprite(svg, x, y + 36, rows, SHOES)

    # crabs
    y = 200
    x = 30
    for rows, cols, label in ((gfx.crab_frames()[0], CRAB, "crab"),
                              (gfx.crab_frames()[2], CRAB, "with an egg"),
                              (gfx.flip_frames()[0], CRAB, "tumbling"),
                              (gfx.mcrab_frames()[0], MCRAB, "medium crab"),
                              (gfx.mcrab_frames()[2], MCRAB, "eating")):
        rows = trim(rows)
        cell(x, y, 72, len(rows) * 3, label)
        draw_sprite(svg, x, y, rows, cols)
        x += 100
    # warnings
    rows = trim(gfx.BUBBLES[0])
    cell(x, y, 72, len(rows) * 3, "bubbles")
    draw_sprite(svg, x, y, rows, {"o": 1})
    x += 100
    rows = gfx.EYES
    cell(x, y, 72, len(rows) * 6, "jaguar's eyes")
    draw_sprite(svg, x, y, rows, {"o": 7, "h": 0}, ph=6)

    # vulture
    y = 300
    x = 30
    vf = gfx.vulture_frames()
    for rows, label in ((vf[0], "vulture flying"), (vf[2], "eating"), (vf[4], "landing")):
        rows = trim(rows)
        cell(x, y, 72, len(rows) * 3, label)
        draw_sprite(svg, x, y, rows, VULT)
        x += 100
    shadow = gfx.SHADOW
    cell(x, y, 72, len(shadow) * 3, "its shadow")
    for r, row in enumerate(shadow):
        for c, ch in enumerate(row):
            if ch == "#" and (r + c) % 2 == 0:
                svg.rect(x + c * 3, y + r * 3, 3, 3, hexrgb(11))
    x += 100
    # hatchlings
    hf = gfx.hatch_frames()
    for n in (3, 6):
        rows = trim(hf[(n - 1) * 2])
        cell(x, y, 72, len(rows) * 3, "%d hatchlings" % n)
        draw_sprite(svg, x, y, rows, {"o": 9, "h": 0})
        x += 100

    # jaguar
    y = 420
    x = 30
    for k, label in ((0, "jaguar walking (2 sprites)"), (2, "digging")):
        left, right = gfx.jaguar_frames()[k]
        rows = trim([a + b for a, b in zip(left, right)])
        cell(x, y, 144, len(rows) * 6, label)
        draw_sprite(svg, x, y, rows, JAG, ph=6)
        x += 200
    svg.text(470, 432, "The jaguar: expanded in height ($D017).", 11, TEXT)
    svg.text(470, 448, "Colours: each sprite its own (shirt, shell, coat),", 11, TEXT)
    svg.text(470, 464, "light red ($D025) and black ($D026) shared;", 11, TEXT)
    svg.text(470, 480, "Kim's shoes and the shadow: hires sprites.", 11, TEXT)
    svg.save(os.path.join(out, "turtles-sprites.svg"))


# --- program structure ---------------------------------------------------------------

def fig_structure(n, out):
    svg = Svg(720, 520, "Program structure")
    svg.text(30, 30, "Program structure: four raster interrupts a frame, the main loop, an NMI",
             15, INK, weight=500)
    # the frame as a vertical strip of raster lines
    x0, y0, h = 40, 60, 400
    lines = 312

    def ly(line):
        return y0 + h * line / lines

    bands = [(0, 51, "top border", GREY_BG), (51, 59, "status line", "#D3D1C7"),
             (59, 91, "jungle", GREEN_BG), (91, 219, "beach", "#F1E3B8"),
             (219, 251, "sea", ACCENT_BG), (251, 312, "bottom border", GREY_BG)]
    for a, b, name, col in bands:
        svg.rect(x0, ly(a), 120, ly(b) - ly(a), col, TEXT, 0.4)
        svg.text(x0 + 60, (ly(a) + ly(b)) / 2 + 4, name, 10, INK, "middle")
    for line, name in ((250, "irq (line 250)"), (58, "irq_hud (58)"),
                       (90, "irq_beach (90)"), (218, "irq_sea (218)")):
        svg.line(x0 - 6, ly(line), x0 + 130, ly(line), RED, 1.2)
        svg.text(x0 + 136, ly(line) + 4, name, 11, RED, weight=500)
    # the main interrupt
    bx = 290
    svg.rect(bx, 60, 400, 250, ACCENT_BG, ACCENT, 0.6, 10)
    svg.text(bx + 16, 82, "irq: the main interrupt, from line 250", 13, "#3C3489", weight=500)
    first = [("first part, interrupts off: by line 58", None),
             ("read_controls, yell_tick, music and effects", None),
             ("check_gesture, shoo, move_kim, camera / show_back", None)]
    rest = [("then cli: the rest, interrupted by the colour lines", None),
            ("turtles redrawn, sea, clock, turtles, crabs, vulture,", None),
            ("jaguar, warnings, music_mood, pinches", None),
            ("update_sprites, the radar (2 frames in 4)", None)]
    y = 100
    for k, (t, _) in enumerate(first):
        svg.text(bx + 20, y + 18 * k, t, 11.5 if k else 12, INK if k else "#3C3489",
                 weight=None if k else 500)
    y = 170
    svg.line(bx + 10, y - 14, bx + 390, y - 14, ACCENT, 0.8, dash="4 3")
    for k, (t, _) in enumerate(rest):
        svg.text(bx + 20, y + 18 * k, t, 11.5 if k else 12, INK if k else "#3C3489",
                 weight=None if k else 500)
    svg.text(bx + 20, 270, "the colour interrupts: $D021 and $D022/23 for the band", 11, TEXT)
    svg.text(bx + 20, 286, "below them, $D016's fine scroll for the beach (58)", 11, TEXT)
    # main loop
    svg.rect(bx, 330, 400, 90, GREY_BG, TEXT, 0.6, 10)
    svg.text(bx + 16, 352, "main loop: the slow work", 13, INK, weight=500)
    svg.text(bx + 20, 372, "prepare_back: the next window of the map into the", 11.5, INK)
    svg.text(bx + 20, 388, "screen not shown; new night, messages, points, colours", 11.5, INK)
    svg.text(bx + 20, 406, "talks with the interrupt through event, advance, phase", 11, TEXT)
    # NMI
    svg.rect(bx, 440, 400, 56, "#FBEAF0", "#993556", 0.6, 10)
    svg.text(bx + 16, 462, "NMI, CIA 2 timer A, every 126 cycles (only while Kim yells)", 12,
             "#72243E", weight=500)
    svg.text(bx + 20, 480, "nmi_voice: the next sample of her voice into $D418", 11.5, INK)
    svg.save(os.path.join(out, "turtles-structure.svg"))


# --- phases ---------------------------------------------------------------------------

def fig_phases(n, out):
    svg = Svg(720, 350, "Phases")
    svg.text(30, 30, "The phases of the game (phase)", 15, INK, weight=500)
    y = 80
    svg.box(20, y, 140, 64, "P_INTRO", ["night n,", "get ready"])
    svg.box(210, y, 140, 64, "P_PLAY", ["the game runs"], "accent")
    svg.box(400, y, 140, 64, "P_HATCH", ["hatchlings", "to the sea"], "green")
    svg.box(580, y, 130, 64, "P_NIGHTEND", ["the night's", "points"], "green")
    svg.box(210, y + 150, 140, 64, "P_OVER", ["game over,", "score, best"])
    svg.line(160, y + 32, 206, y + 32, TEXT, 1.2, arrow="a")
    svg.text(183, y + 24, "3 s / fire", 10, INK, "middle")
    svg.line(350, y + 32, 396, y + 32, TEXT, 1.2, arrow="a")
    svg.text(373, y + 24, "dawn over", 10, INK, "middle")
    svg.line(540, y + 32, 576, y + 32, TEXT, 1.2, arrow="a")
    svg.text(558, y + 24, "5 s", 10, INK, "middle")
    svg.path(f"M645 {y + 64} V{y + 110} H90 V{y + 68}", TEXT, 1.2, arrow="a")
    svg.text(370, y + 104, "5 s / fire: the next night (start_night)", 11, INK, "middle")
    svg.line(280, y + 64, 280, y + 146, TEXT, 1.2, arrow="a")
    svg.text(288, y + 132, "no turtles left", 11, INK)
    svg.path(f"M210 {y + 182} H50 V{y + 68}", TEXT, 1.2, dash="4 3", arrow="a")
    svg.text(60, y + 200, "fire: new_game", 11, INK)
    svg.text(30, 318, "Between two phases the game is P_FROZEN: the interrupt sets event or "
             "advance,", 11, TEXT)
    svg.text(30, 334, "the main loop does the work, then sets the next phase.", 11, TEXT)
    svg.save(os.path.join(out, "turtles-phases.svg"))


# --- a night ---------------------------------------------------------------------------

def fig_night(n, pacing, out):
    svg = Svg(740, 370, "A night")
    svg.text(30, 30, "A night: four light steps of 30 s, each with a character", 15, INK,
             weight=500)
    x0, w = 150, 560
    steps = [("night", "build-up"), ("pre-dawn", "the peak"),
             ("first light", "a breath"), ("dawn", "the finale")]
    cols = ["#3C3489", "#534AB7", "#EF9F27", "#FAC775"]
    for k, (a, b) in enumerate(steps):
        x = x0 + w * k / 4
        svg.rect(x, 50, w / 4, 36, cols[k], None)
        svg.text(x + w / 8, 66, a, 12, "#ffffff" if k < 2 else INK, "middle", 500)
        svg.text(x + w / 8, 80, b, 10, "#ffffff" if k < 2 else INK, "middle")
    rows = [("turtles", [(0, 2, GREEN, "come up, lay")]),
            ("crabs", [(0, 1, "#D85A30", "small; pairs"), (1, 2, "#993C1D", "+ medium, more often"),
                       (2, 2.15, "#B4B2A9", "go back")]),
            ("jaguar", [(1.1, 1.45, "#BA7517", "eyes, then out")]),
            ("vultures", [(2, 2.5, "#B4B2A9", "shadows"), (2.5, 3, "#7F77DD", "one lands"),
                          (3, 4, "#534AB7", "more and more often")]),
            ("music", [(0, 2, "#5DCAA5", "night (A minor)"), (2, 3.67, "#EF9F27", "calypso"),
                       (3.67, 4, "#E24B4A", "rush")])]
    for k, (name, spans) in enumerate(rows):
        y = 104 + k * 48
        svg.text(30, y + 18, name, 12, INK, weight=500)
        svg.line(x0, y + 30, x0 + w, y + 30, "#D3D1C7", 0.6)
        for a, b, col, label in spans:
            sw = w * (b - a) / 4
            svg.rect(x0 + w * a / 4, y + 4, sw, 22, col, None, rx=4)
            if sw > 6.2 * len(label) + 10:
                svg.text(x0 + w * a / 4 + 6, y + 19, label, 10.5,
                         "#ffffff" if col not in ("#B4B2A9", "#5DCAA5", "#EF9F27") else INK)
            else:
                svg.text(x0 + w * a / 4 + 3, y + 38, label, 10, INK)
    svg.text(30, 355, "Tense drums whenever 2 enemies or more are on the beach; the jaguar's "
             "bass while it is out (step 18).", 11, TEXT)
    svg.save(os.path.join(out, "turtles-night.svg"))


# --- memory ----------------------------------------------------------------------------

def fig_memory(n, segs, out):
    svg = Svg(740, 300, "Memory")
    svg.text(30, 30, "The 64 KB while the game runs", 15, INK, weight=500)
    x0, w, y = 30, 680, 70
    prog_end = segs.get("RODATA", (0, 0x3700))[1]
    hid_end = segs.get("HIDATA", (0, 0xBF6C))[1]
    bss = segs.get("BSS", (0x6900, 0x6B09))
    parts = [(0x0000, 0x0800, "", GREY_BG),
             (0x0801, prog_end, "program", ACCENT_BG),
             (0x4000, 0x4800, "", GREEN_BG),
             (0x4800, 0x5000, "", GREEN_BG),
             (0x5000, 0x5000 + n.get("NFRAMES", 98) * 64, "sprites", GREEN_BG),
             (bss[0], bss[1], "", "#FAEEDA"),
             (0x8000, hid_end, "HIDATA: graphics, music, voice", "#EEEDFE"),
             (0xC000, 0xCC80, "map", "#F1E3B8"),
             (0xD000, 0x10000, "I/O, KERNAL", GREY_BG)]
    for a, b, name, col in parts:
        xa, xb = x0 + w * a / 65536, x0 + w * b / 65536
        svg.rect(xa, y, xb - xa, 60, col, TEXT, 0.5)
        svg.text((xa + xb) / 2, y + 34, name, 10, INK, "middle")
    for addr in (0x0801, 0x4000, 0x8000, 0xC000, 0xD000):
        xa = x0 + w * addr / 65536
        svg.line(xa, y + 60, xa, y + 70, TEXT, 0.8)
        svg.text(xa, y + 84, "$%04X" % addr, 10, TEXT, "middle")
    svg.rect(x0 + w * 0x4000 / 65536, y - 16, w * 0x4000 / 65536, 10, "#5DCAA5", None)
    svg.text(x0 + w * 0x6000 / 65536, y - 20, "the VIC-II's bank 1", 10, GREEN, "middle")
    svg.text(x0 + w * 0x4000 / 65536, y + 100, "$4000 two screens, $4800 the charset, "
             "$5000 the sprite frames, $%04X the variables" % bss[0], 10.5, TEXT)
    notes = ["The program runs from $0801; its big data (HIDATA) follows it in the file and is",
             "copied to $8000 at start, BASIC's ROM switched off. The variables live after the",
             "sprite frames, in the VIC's bank (it only reads screens, charset and frames).",
             "free: %d bytes below $4000, %d after the variables, %d in HIDATA" % (
                 0x4000 - prog_end, 0x8000 - bss[1], 0xC000 - hid_end)]
    for k, s in enumerate(notes):
        svg.text(30, 200 + 18 * k, s, 11.5, INK if k < 3 else TEXT)
    svg.save(os.path.join(out, "turtles-memory.svg"))


# --- scrolling ---------------------------------------------------------------------------

def fig_scroll(n, out):
    svg = Svg(740, 300, "Scrolling")
    svg.text(30, 30, "The beach on a map, the screen a window on it", 15, INK, weight=500)
    x0, w, y = 30, 680, 60
    mapw = n.get("MAPW", 163)
    beach = 160
    svg.rect(x0, y, w, 40, GREY_BG, TEXT, 0.5)
    svg.rect(x0, y, w * beach / mapw, 40, "#F1E3B8", TEXT, 0.5)
    svg.text(x0 + 8, y + 62, "the map at $C000: 25 rows of %d columns, the beach up to %d "
             "(night 5)" % (mapw, beach), 11.5, INK)
    cam = 46
    svg.rect(x0 + w * cam / mapw, y - 6, w * 40 / mapw, 52, "none", RED, 1.6, 4)
    svg.text(x0 + w * (cam + 20) / mapw, y - 12, "the window: 40 columns from cam_x / 8",
             11, RED, "middle")
    # two screens
    for k, (name, sub) in enumerate((("screen shown ($4000)", "the turtles drawn on it"),
                                     ("screen not shown ($4400)", "prepare_back copies the next "
                                      "window into it"))):
        x = 60 + k * 340
        svg.box(x, 170, 300, 60, name, sub, "accent" if k == 0 else "grey")
    svg.path("M360 200 H396", TEXT, 1.2, arrow="a")
    svg.path("M396 215 H364", TEXT, 1.2, arrow="a")
    svg.text(378, 252, "show_back swaps them ($D018) when the camera crosses a column",
             11, INK, "middle")
    svg.text(30, 275, "Within a column only $D016 moves (fine scroll, 38 columns); Kim runs, the "
             "camera follows at up to 2 pixels a frame.", 11, TEXT)
    svg.save(os.path.join(out, "turtles-scroll.svg"))


# --- Kim's speed --------------------------------------------------------------------------

def fig_speed(n, out):
    svg = Svg(680, 260, "Kim's speed")
    svg.text(30, 30, "Kim's speed, the stick held the same way", 15, INK, weight=500)
    x0, y0, w, h = 70, 60, 560, 140
    frames = 50
    top = 2.0
    svg.line(x0, y0 + h, x0 + w, y0 + h, TEXT, 0.8)
    svg.line(x0, y0, x0, y0 + h, TEXT, 0.8)
    for v in (0.5, 1.0, 1.25, 1.5):
        yy = y0 + h - h * v / top
        svg.line(x0 - 4, yy, x0 + w, yy, "#E8E6DF", 0.6)
        svg.text(x0 - 8, yy + 4, "%g" % v, 10, TEXT, "end")
    pts = []
    for f in range(frames):
        if f < n.get("START_FRAMES", 4):
            q = n.get("SPEED_START", 2)
        elif f < n.get("RUN_FRAMES", 25):
            q = n.get("SPEED_WALK", 4)
        else:
            q = n.get("SPEED_RUN", 5)
        pts.append((f, q / 4))
    d = ""
    for f, v in pts:
        x = x0 + w * f / frames
        y = y0 + h - h * v / top
        d += ("M" if not d else "L") + "%.1f %.1f " % (x, y)
        d += "L%.1f %.1f " % (x0 + w * (f + 1) / frames, y)
    svg.path(d, ACCENT, 2)
    for f in (0, 10, 20, 30, 40, 50):
        svg.text(x0 + w * f / frames, y0 + h + 16, str(f), 10, TEXT, "middle")
    svg.text(x0 + w / 2, y0 + h + 34, "frames the same way (letting go, or turning back: "
             "from 0 again)", 11, INK, "middle")
    svg.text(24, y0 + h / 2, "pixels a frame", 10, TEXT, "middle", rotate=-90)
    svg.text(x0 + 6, y0 + h - h * 0.5 / top - 6, "sets off", 10, INK)
    svg.text(x0 + w * 8 / frames, y0 + h - h * 1 / top - 6, "walks: 50 pixels a second", 10, INK)
    svg.text(x0 + w * 27 / frames, y0 + h - h * 1.25 / top - 6, "runs: 62 pixels a second",
             10, INK)
    svg.save(os.path.join(out, "turtles-speed.svg"))


# --- the screen ------------------------------------------------------------------------

def fig_screen(n, out):
    svg = Svg(740, 470, "The screen")
    svg.text(30, 30, "The screen: 40 × 25 characters in bands of colour", 15, INK, weight=500)
    x0, y0, cw, ch = 40, 50, 12, 13
    bands = [(0, 1, "status line: eggs, nests, lives, radar, yell, the light", "#2C2C2A",
              "#ffffff"),
             (1, 5, "jungle (rows 1-4): leaves, flowers; the jaguar's eyes", "#3B6D11",
              "#ffffff"),
             (5, 21, "beach (rows 5-20): sand, tracks, nests, turtles; Kim and the animals "
              "are sprites", "#E9DBB0", INK),
             (21, 25, "shore and sea (rows 21-24): foam and waves, turning", "#185FA5",
              "#ffffff")]
    for a, b, label, col, ink in bands:
        svg.rect(x0, y0 + a * ch, 40 * cw, (b - a) * ch, col, TEXT, 0.4)
        svg.text(x0 + 8, y0 + a * ch + (b - a) * ch / 2 + 4, label, 10.5, ink)
    for c in range(41):
        svg.line(x0 + c * cw, y0, x0 + c * cw, y0 + 25 * ch, "#ffffff", 0.2)
    # status line detail
    y = y0 + 25 * ch + 30
    fields = [(1, 9, "eggs ×10"), (10, 17, "nests"), (18, 23, "lives"), (24, 36, "radar"),
              (36, 37, ""), (37, 39, "sky")]
    for a, b, name in fields:
        svg.rect(x0 + a * cw, y, (b - a) * cw, 20, GREY_BG, TEXT, 0.5)
        svg.text(x0 + (a + b) * cw / 2, y + 14, name, 9.5, INK, "middle")
    bx = x0 + 36 * cw + 3                                   # the yell's battery
    svg.rect(bx + 2, y + 3, 2, 2, INK)
    svg.rect(bx, y + 5, 6, 12, "none", INK, 1)
    for k in range(3):
        svg.rect(bx + 1.5, y + 7 + k * 3.4, 3, 2, "#BA7517")
    svg.text(x0, y + 38, "the status line's columns: hires letters, the radar in multicolour "
             "(12 characters, 48 × 8 pixels)", 10.5, TEXT)
    svg.text(x0 + 40 * cw + 16, y0 + ch / 2 + 4, "line 51", 10, RED)
    svg.text(x0 + 40 * cw + 16, y0 + 3 * ch + 4, "line 59", 10, RED)
    for row, line in ((5, 91), (21, 219)):
        svg.text(x0 + 40 * cw + 16, y0 + row * ch + 4, "line %d" % line, 10, RED)
    svg.save(os.path.join(out, "turtles-screen.svg"))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("source", nargs="?", default="apps/turtles/turtles.s")
    ap.add_argument("-o", "--out", default="docs/images")
    ap.add_argument("--map", default="build/turtles.map")
    args = ap.parse_args()
    n = read_names(args.source)
    n.update(read_names(os.path.join(os.path.dirname(args.source), "gfx.s")))
    pacing = read_pacing(args.source)
    segs = read_map(args.map)
    os.makedirs(args.out, exist_ok=True)
    fig_sprites(args.out)
    fig_structure(n, args.out)
    fig_phases(n, args.out)
    fig_night(n, pacing, args.out)
    fig_memory(n, segs, args.out)
    fig_scroll(n, args.out)
    fig_speed(n, args.out)
    fig_screen(n, args.out)


if __name__ == "__main__":
    main()
