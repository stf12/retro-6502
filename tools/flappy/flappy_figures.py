#!/usr/bin/env python3
"""Draw the figures of docs/flappy.md as SVG files.

    python3 tools/flappy/flappy_figures.py [apps/flappy/flappy.s] [-o docs/images]
    make flappy-figures

Everything that comes from the game (the characters, the bird, the tuning
constants) is read from flappy.s, so the pictures follow the code when it
changes. Only the Python standard library is needed.
"""

import argparse
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))  # tools/
from gfx_chip import PALETTE  # noqa: E402  (the C64 "Colodore" palette)

# --- reading flappy.s ----------------------------------------------------------


def ca65_value(expr, names):
    """Evaluate a ca65 constant expression with the names known so far."""
    expr = expr.strip()
    expr = re.sub(r"\$([0-9A-Fa-f]+)", r"0x\1", expr)
    expr = re.sub(r"%([01]+)", r"0b\1", expr)
    expr = expr.replace("/", "//")
    return int(eval(expr, {"__builtins__": {}}, dict(names)))


def read_source(path):
    text = open(path, encoding="utf-8").read()
    lines = text.splitlines()
    names = {}
    for line in lines:
        m = re.match(r"^([A-Za-z_]\w*)\s*=\s*([^;]+)", line)
        if m:
            try:
                names[m.group(1)] = ca65_value(m.group(2), names)
            except Exception:
                pass

    # our_chars: ".byte b0, ..., b7    ; code name"
    chars = []
    i = lines.index("our_chars:") + 1
    while lines[i].strip().startswith(".byte"):
        data, _, comment = lines[i].partition(";")
        values = [int(v.strip().lstrip("$"), 16) for v in data.strip()[5:].split(",")]
        code, _, name = comment.strip().partition(" ")
        chars.append((int(code), name, values))
        i += 1

    # bird_frames: "ROW b0, b1, b2       ; picture"
    frames = [[]]
    i = lines.index("bird_frames:") + 1
    while i < len(lines) and not lines[i].startswith("; ---"):
        s = lines[i].strip()
        if s.startswith("ROW"):
            frames[-1].append([int(v.strip().lstrip("$"), 16)
                               for v in s[3:].partition(";")[0].split(",")])
        elif s.startswith(".res") and frames[-1]:
            frames.append([])
        i += 1
    frames = [f for f in frames if f]
    return names, chars, frames


def read_stages(path):
    """The stage_* tables and level_stage: {name: [values]}."""
    out = {}
    for line in open(path, encoding="utf-8"):
        m = re.match(r"^(stage_\w+|level_stage):\s*\.byte([^;]*)", line)
        if m:
            out[m.group(1)] = [int(v) for v in m.group(2).split(",")]
    return out


def read_scenery(path):
    """scenery.s: the skyline's 40 characters and the 3 cloud sprites."""
    lines = open(path, encoding="utf-8").read().splitlines()

    def table(label):
        i = lines.index(label) + 1
        out = []
        while i < len(lines) and (lines[i].strip().startswith(".byte")
                                  or lines[i].strip().startswith(";")):
            t = lines[i].partition(";")[0].strip()
            if t.startswith(".byte"):
                out += [int(v.strip().lstrip("$"), 16) for v in t[5:].split(",")]
            i += 1
        return out

    sky = table("skyline_chars:")
    clouds = table("cloud_frames:")
    return [sky[k * 8:k * 8 + 8] for k in range(40)], [clouds[k * 64:k * 64 + 63]
                                                     for k in range(3)]


def read_font(path):
    """score_font: 11 glyphs (0-9, blank) of 8 bytes."""
    lines = open(path, encoding="utf-8").read().splitlines()
    i = lines.index("score_font:") + 1
    glyphs = []
    while lines[i].strip().startswith(".byte"):
        data = lines[i].partition(";")[0].strip()[5:]
        glyphs.append([int(v.strip().lstrip("$"), 16) for v in data.split(",")])
        i += 1
    return glyphs


def read_songs(path):
    """songs.s: instruments, songs (speed, pattern names, end) and patterns."""
    lines = open(path, encoding="utf-8").read().splitlines()
    pcs = ["N_C", "N_CS", "N_D", "N_DS", "N_E", "N_F", "N_FS", "N_G", "N_GS", "N_A",
           "N_AS", "N_B"]
    insts, songs, patterns = [], {}, {}
    i = lines.index("instruments:") + 1
    while lines[i].strip().startswith(".byte"):
        data, _, comment = lines[i].partition(";")
        insts.append(([int(v) for v in data.strip()[5:].split(",")],
                      comment.strip().split(None, 1)[1]))
        i += 1
    cur = None
    for line in lines:
        m = re.match(r"^song_(\w+):", line)
        if m:
            cur = m.group(1)
            songs[cur] = {"speed": None, "order": [], "end": None}
            continue
        if cur and line.strip().startswith(".byte"):
            data = line.partition(";")[0].strip()[5:]
            items = [v.strip() for v in data.split(",")]
            if songs[cur]["speed"] is None:
                songs[cur]["speed"] = int(items[0])
            elif items[0].startswith("P_"):
                songs[cur]["order"] += [v[2:].lower() for v in items]
            else:
                songs[cur]["end"] = items
                cur = None
    cur = None
    for line in lines:
        m = re.match(r"^pat_(\w+):", line)
        if m:
            cur = m.group(1)
            patterns[cur] = []
            continue
        if cur:
            t = line.partition(";")[0].strip()
            if t.startswith("NOTE"):
                o, pc, inst = [v.strip() for v in t[4:].split(",")]
                patterns[cur].append((int(o) * 12 + pcs.index(pc), int(inst)))
            elif t == "EMPTY":
                patterns[cur].append(None)
            elif t == "OFF":
                patterns[cur].append("off")
            elif t:
                cur = None
    return insts, songs, patterns


# --- a tiny SVG writer --------------------------------------------------------

FONT = "-apple-system, 'Segoe UI', Helvetica, Arial, sans-serif"
MONO = "Menlo, Consolas, 'DejaVu Sans Mono', monospace"
INK = "#2C2C2A"         # titles
TEXT = "#5F5E5A"        # labels
FAINT = "#B4B2A9"       # grid lines
ACCENT = "#534AB7"      # purple, as in the other figures
ACCENT_BG = "#EEEDFE"
GREEN = "#0F6E56"
GREEN_BG = "#E1F5EE"
GREY_BG = "#F1EFE8"
RED = "#C0392B"


def hexrgb(c):
    if isinstance(c, int):
        c = PALETTE[c]
    return "#%02X%02X%02X" % c


def esc(s):
    return str(s).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


class Svg:
    def __init__(self, w, h, title, crisp=False):
        self.w, self.h = w, h
        self.crisp = crisp
        self.parts = [f'<title>{esc(title)}</title>',
                      '<defs><marker id="a" viewBox="0 0 10 10" refX="8" refY="5" '
                      'markerWidth="6" markerHeight="6" orient="auto-start-reverse">'
                      f'<path d="M2 1L8 5L2 9" fill="none" stroke="{TEXT}" stroke-width="1.5" '
                      'stroke-linecap="round" stroke-linejoin="round"/></marker>'
                      '<marker id="r" viewBox="0 0 10 10" refX="8" refY="5" '
                      'markerWidth="6" markerHeight="6" orient="auto-start-reverse">'
                      f'<path d="M2 1L8 5L2 9" fill="none" stroke="{RED}" stroke-width="1.5" '
                      'stroke-linecap="round" stroke-linejoin="round"/></marker>'
                      '<pattern id="hatch" width="6" height="6" patternUnits="userSpaceOnUse" '
                      'patternTransform="rotate(45)"><rect width="6" height="6" fill="#444441" '
                      'fill-opacity="0.55"/><line x1="0" y1="0" x2="0" y2="6" stroke="#2C2C2A" '
                      'stroke-width="3"/></pattern></defs>',
                      f'<rect width="{w}" height="{h}" fill="#ffffff"/>']

    def rect(self, x, y, w, h, fill="none", stroke=None, sw=0.6, rx=0, extra=""):
        s = f' stroke="{stroke}" stroke-width="{sw}"' if stroke else ""
        r = f' rx="{rx}"' if rx else ""
        self.parts.append(f'<rect x="{x:g}" y="{y:g}" width="{w:g}" height="{h:g}"{r} '
                          f'fill="{fill}"{s}{extra}/>')

    def line(self, x1, y1, x2, y2, stroke=TEXT, sw=1, dash=None, arrow=None):
        d = f' stroke-dasharray="{dash}"' if dash else ""
        a = f' marker-end="url(#{arrow})"' if arrow else ""
        self.parts.append(f'<line x1="{x1:g}" y1="{y1:g}" x2="{x2:g}" y2="{y2:g}" '
                          f'stroke="{stroke}" stroke-width="{sw}"{d}{a}/>')

    def path(self, d, stroke=TEXT, sw=1, fill="none", dash=None, arrow=None, extra=""):
        ds = f' stroke-dasharray="{dash}"' if dash else ""
        a = f' marker-end="url(#{arrow})"' if arrow else ""
        self.parts.append(f'<path d="{d}" fill="{fill}" stroke="{stroke}" '
                          f'stroke-width="{sw}"{ds}{a}{extra}/>')

    def text(self, x, y, s, size=12, fill=TEXT, anchor="start", weight=None, mono=False,
             rotate=None):
        w = f' font-weight="{weight}"' if weight else ""
        f = f' font-family="{MONO}"' if mono else ""
        r = f' transform="rotate({rotate} {x:g} {y:g})"' if rotate else ""
        self.parts.append(f'<text x="{x:g}" y="{y:g}" font-size="{size}" fill="{fill}" '
                          f'text-anchor="{anchor}"{w}{f}{r}>{esc(s)}</text>')

    def box(self, x, y, w, h, title, sub=None, kind="grey"):
        fill, stroke, ink = {"grey": (GREY_BG, TEXT, "#444441"),
                             "accent": (ACCENT_BG, ACCENT, "#3C3489"),
                             "green": (GREEN_BG, GREEN, "#085041")}[kind]
        self.rect(x, y, w, h, fill, stroke, rx=8)
        if sub:
            self.text(x + w / 2, y + h / 2 - 3, title, 14, ink, "middle", 500)
            for k, s in enumerate(sub if isinstance(sub, list) else [sub]):
                self.text(x + w / 2, y + h / 2 + 14 + 15 * k, s, 12, TEXT, "middle")
        else:
            self.text(x + w / 2, y + h / 2 + 5, title, 14, ink, "middle", 500)

    def save(self, path):
        with open(path, "w", encoding="utf-8") as f:
            f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{self.w}" '
                    f'height="{self.h}" viewBox="0 0 {self.w} {self.h}" '
                    f'font-family="{FONT}"'
                    + (' shape-rendering="crispEdges"' if self.crisp else "") + '>\n')
            f.write("\n".join(self.parts))
            f.write("\n</svg>\n")
        print("wrote", path)


# --- C64 pixels -----------------------------------------------------------------

# Multicolour characters: bit pairs -> colour (the colour RAM gives %11).
def char_colours(names, colour_ram):
    return {0: names["C_SKY"], 1: names["C_SHINE"], 2: names["C_GREEN"],
            3: colour_ram & 7}


def mc_pixels(byte):
    return [(byte >> s) & 3 for s in (6, 4, 2, 0)]


def draw_mc_char(svg, x, y, data, colours, pw, ph, grid=True):
    """A multicolour character: 4 x 8 pixels, each pw x ph."""
    for r, byte in enumerate(data):
        for c, p in enumerate(mc_pixels(byte)):
            svg.rect(x + c * pw, y + r * ph, pw, ph, hexrgb(colours[p]))
    if grid:
        for c in range(5):
            svg.line(x + c * pw, y, x + c * pw, y + 8 * ph, "#ffffff", 0.6)
        for r in range(9):
            svg.line(x, y + r * ph, x + 4 * pw, y + r * ph, "#ffffff", 0.6)


def draw_hires_char(svg, x, y, data, fg, bg, pw, ph, grid=True):
    for r, byte in enumerate(data):
        for c in range(8):
            on = (byte >> (7 - c)) & 1
            svg.rect(x + c * pw, y + r * ph, pw, ph, hexrgb(fg if on else bg))
    if grid:
        for c in range(9):
            svg.line(x + c * pw, y, x + c * pw, y + 8 * ph, "#ffffff", 0.6)
        for r in range(9):
            svg.line(x, y + r * ph, x + 8 * pw, y + r * ph, "#ffffff", 0.6)


def swatch(svg, x, y, colour, label, sub):
    svg.rect(x, y, 22, 22, hexrgb(colour), TEXT, 0.6, 3)
    svg.text(x + 30, y + 10, label, 12, INK, weight=500, mono=True)
    svg.text(x + 30, y + 24, sub, 11, TEXT)


# --- figures ----------------------------------------------------------------------


def fig_charset(names, chars, out):
    """Our 8 characters, enlarged, with their bytes."""
    svg = Svg(680, 580, "Flappy's own characters, from screen code 64", crisp=True)
    svg.text(30, 30, "Our characters (screen codes 64-71), enlarged", 15, INK, weight=500)
    svg.text(30, 48, "Multicolour: 4 double-width pixels per row, 2 bits each. "
                     "The sand is a normal hires character.", 12)
    pipe = char_colours(names, names["C_PIPE"])
    pw, ph = 18, 9          # a multicolour pixel is twice as wide as it is tall
    for k, (code, name, data) in enumerate(chars):
        col, row = k % 4, k // 4
        x, y = 30 + col * 160, 70 + row * 150
        if code == names["CH_SAND"]:
            draw_hires_char(svg, x, y, data, names["C_YELLOW"], names["C_SKY"], pw // 2, ph)
        else:
            draw_mc_char(svg, x, y, data, pipe, pw, ph)
        for r, byte in enumerate(data):
            svg.text(x + 4 * pw + 6, y + r * ph + 7.5, f"${byte:02X}", 9, TEXT, mono=True)
        svg.text(x, y + 8 * ph + 18, f"{code}  {name}", 12, INK, weight=500)
        bits = "multicolour" if code != names["CH_SAND"] else "hires"
        svg.text(x, y + 8 * ph + 33, bits, 11)

    # how one byte becomes four pixels
    y = 400
    svg.text(30, y, "One row of “body left”: one byte, four pixels", 14, INK, weight=500)
    byte = chars[0][2][0]
    bits = f"{byte:08b}"
    for k in range(4):
        x = 30 + k * 70
        svg.rect(x, y + 14, 62, 26, GREY_BG, TEXT, 0.6, 4)
        svg.text(x + 31, y + 32, "%" + bits[2 * k:2 * k + 2], 13, INK, "middle", mono=True)
        p = int(bits[2 * k:2 * k + 2], 2)
        svg.line(x + 31, y + 42, x + 31, y + 56, TEXT, 1, arrow="a")
        svg.rect(x + 4, y + 60, 54, 26, hexrgb(pipe[p]), TEXT, 0.6)
    svg.text(320, y + 32, f"${byte:02X} = %{bits}", 13, INK, mono=True)
    svg.text(320, y + 52, "each pair of bits picks one of four colours;", 12)
    svg.text(320, y + 68, "the pixel is two screen pixels wide", 12)

    y = 510
    swatch(svg, 30, y, names["C_SKY"], "%00", "$D021 background (sky)")
    swatch(svg, 200, y, names["C_SHINE"], "%01", "$D022 white (shine)")
    swatch(svg, 350, y, names["C_GREEN"], "%10", "$D023 green")
    swatch(svg, 480, y, names["C_PIPE"] & 7, "%11", "colour RAM: 8 = MC + black")
    svg.save(os.path.join(out, "flappy-charset.svg"))


def fig_pipe(names, chars, out):
    """How the characters make one pipe column, and the column sequence."""
    rows = names["PLAY_ROWS"]
    gap_top, gap = 7, names["GAP_ROWS"]
    cell = 24
    svg = Svg(680, 120 + rows * cell + 160, "How the characters make a pipe", crisp=True)
    svg.text(30, 30, "A pipe on screen: 3 columns × 21 rows of characters", 15, INK, weight=500)
    svg.text(30, 48, f"Example with gap_top = {gap_top}. Dashed lines: character cells; "
                     "numbers: screen codes.", 12)
    by_code = {c: d for c, _, d in chars}
    colours = char_colours(names, names["C_PIPE"])
    x0, y0 = 200, 70
    body, cap = names["CH_BODY"], names["CH_CAP"]
    for r in range(rows):
        for c in range(3):
            x, y = x0 + c * cell, y0 + r * cell
            if gap_top <= r < gap_top + gap:
                code = None
                svg.rect(x, y, cell, cell, hexrgb(names["C_SKY"]))
            else:
                code = (cap if r in (gap_top - 1, gap_top + gap) else body) + c
                draw_mc_char(svg, x, y, by_code[code], colours, cell / 4, cell / 8, grid=False)
            svg.rect(x, y, cell, cell, "none", "#ffffff", 1,
                     extra=' stroke-dasharray="2 2" stroke-opacity="0.8"')
        svg.text(x0 - 10, y0 + r * cell + 15, r, 11, TEXT, "end")
    svg.text(x0 - 10, y0 - 8, "row", 11, TEXT, "end")
    for c in range(3):
        svg.text(x0 + c * cell + cell / 2, y0 - 8, "LMR"[c], 11, TEXT, "middle")

    # the codes of each kind of row
    xc = x0 + 3 * cell + 10
    for r in (0, gap_top - 1, gap_top + gap):
        first = cap if r in (gap_top - 1, gap_top + gap) else body
        svg.text(xc, y0 + r * cell + 16, f"{first} {first + 1} {first + 2}", 10, INK,
                 mono=True)

    # right-hand labels
    xl = x0 + 3 * cell + 96

    def brace(r0, r1, label, sub=None, colour=TEXT):
        ya, yb = y0 + r0 * cell + 3, y0 + (r1 + 1) * cell - 3
        svg.path(f"M{xl} {ya} h6 V{yb} h-6", colour, 1)
        svg.text(xl + 14, (ya + yb) / 2 + (0 if sub else 4), label, 12, INK, weight=500)
        if sub:
            svg.text(xl + 14, (ya + yb) / 2 + 16, sub, 11)

    brace(0, gap_top - 2, "body of the top pipe")
    brace(gap_top - 1, gap_top - 1, "end: row gap_top − 1")
    brace(gap_top, gap_top + gap - 1, f"the gap: GAP_ROWS = {gap} rows",
          f"{gap * 8} pixels of sky; the bird is {names['BIRD_H']}")
    brace(gap_top + gap, gap_top + gap, f"end: row gap_top + {gap}")
    brace(gap_top + gap + 1, rows - 1, "body of the bottom pipe")
    svg.text(30, y0 + 14, "next_column fills", 11)
    svg.text(30, y0 + 28, "colbuf (21 bytes)", 11)
    svg.text(30, y0 + 42, "with one of these", 11)
    svg.text(30, y0 + 56, "columns at a time:", 11)
    svg.text(30, y0 + 76, "1. all body", 11)
    svg.text(30, y0 + 90, "2. the two ends", 11)
    svg.text(30, y0 + 104, "3. the gap: spaces", 11)

    # the sequence of columns
    y = y0 + rows * cell + 40
    svg.text(30, y, "The columns that enter on the right, one per coarse scroll", 14, INK,
             weight=500)
    seq = (["sky"] * names["FIRST_PIPE"] + ["L", "M", "R"] + ["sky"] * names["PIPE_SPACE"]
           + ["L", "M", "R"] + ["sky"] * 3)
    w = 600 / len(seq)
    for k, s in enumerate(seq):
        x = 30 + k * w
        fill = hexrgb(names["C_SKY"]) if s == "sky" else hexrgb(names["C_GREEN"])
        svg.rect(x, y + 14, w - 2, 26, fill, TEXT, 0.5, 2)
        if s != "sky":
            svg.text(x + w / 2 - 1, y + 32, s, 11, "#ffffff", "middle", 600)

    def span(k0, k1, label, level):
        xa, xb = 30 + k0 * w, 30 + (k1 + 1) * w - 2
        yy = y + 48 + level * 30
        svg.path(f"M{xa} {yy} v6 H{xb} v-6", TEXT, 1)
        svg.text((xa + xb) / 2, yy + 20, label, 11, TEXT, "middle")

    f, s = names["FIRST_PIPE"], names["PIPE_SPACE"]
    span(0, f - 1, f"FIRST_PIPE = {f}", 0)
    span(f, f + 2, "pipe_part 0, 1, 2", 1)
    span(f + 3, f + 2 + s, f"PIPE_SPACE = {s}: pipe_wait counts down", 0)
    span(f + 3 + s, f + 5 + s, "a new pipe", 1)
    svg.text(30, y + 128, "new pipe = new random gap_top (between "
             f"{names['GAP_MIN']} and {names['GAP_MAX']})", 11)
    svg.save(os.path.join(out, "flappy-pipe.svg"))


def fig_sprite(names, frames, out):
    """The two frames of the bird, enlarged."""
    svg = Svg(680, 390, "The bird sprite, two frames", crisp=True)
    svg.text(30, 30, "The bird: sprite 0, multicolour, 12 × 9 pixels, each row stored twice",
             15, INK, weight=500)
    svg.text(30, 48, "A sprite row is 3 bytes = 12 double-width pixels. Dashed lines "
                     "separate a row from its stored copy.", 12)
    colours = {0: None, 1: names["C_BLACK"], 2: names["C_YELLOW"], 3: names["C_ORANGE"]}
    u = 8           # one screen pixel; a multicolour pixel is 2u wide and u tall

    def pixels(row):
        out = []
        for b in row:
            out += mc_pixels(b)
        return out

    for f, frame in enumerate(frames):
        x0, y0 = 30 + f * 340, 84
        svg.text(x0, y0 - 10, ("frame 0: wing up", "frame 1: wing down")[f] +
                 f"  (pointer ${names['SPRBASE'] + f:02X})", 12, INK, weight=500)
        n = len(frame)
        svg.rect(x0, y0, 24 * u, 2 * n * u, "#FAFAF7", FAINT, 0.6)
        for r, row in enumerate(frame):
            for c, p in enumerate(pixels(row)):
                if colours[p] is not None:
                    svg.rect(x0 + 2 * c * u, y0 + 2 * r * u, 2 * u, 2 * u, hexrgb(colours[p]))
            svg.line(x0, y0 + (2 * r + 1) * u, x0 + 24 * u, y0 + (2 * r + 1) * u,
                     "#ffffff", 0.6, "2 2")
            svg.text(x0 + 24 * u + 8, y0 + 2 * r * u + 12,
                     " ".join(f"${b:02X}" for b in row), 10, TEXT, mono=True)
        for c in range(13):
            svg.line(x0 + 2 * c * u, y0, x0 + 2 * c * u, y0 + 2 * n * u, "#ffffff", 0.4)
        # real size, enlarged 2x
        ax, ay = x0, y0 + 2 * n * u + 34
        svg.text(ax, ay - 8, "2 × real size (24 × 18 screen pixels)", 10)
        svg.rect(ax, ay, 24 * 2 + 16, 18 * 2 + 12, hexrgb(names["C_SKY"]))
        for r, row in enumerate(frame):
            for c, p in enumerate(pixels(row)):
                if colours[p] is not None:
                    svg.rect(ax + 8 + c * 4, ay + 6 + r * 4, 4, 4, hexrgb(colours[p]))
    y = 340
    svg.text(30, y - 10, "Bits → colour (multicolour sprite)", 12, INK, weight=500)
    swatch(svg, 30, y, names["C_SKY"], "%00", "transparent")
    swatch(svg, 170, y, names["C_BLACK"], "%01", "$D025, all sprites")
    swatch(svg, 330, y, names["C_YELLOW"], "%10", "$D027, sprite 0")
    swatch(svg, 490, y, names["C_ORANGE"], "%11", "$D026, all sprites")
    svg.save(os.path.join(out, "flappy-sprite.svg"))


def draw_strip(svg, names, chars, x0, y0, scale, xscroll, first_col, pipe_col, ncols,
               label_cols=True, xmax=None):
    """A row of characters as the VIC shows it: column c at x = 8c + xscroll."""
    by_code = {c: d for c, _, d in chars}
    colours = char_colours(names, names["C_PIPE"])
    h = 8 * scale
    for k in range(ncols + 1):
        col = first_col + k
        x = x0 + (8 * k + xscroll) * scale
        part = col - pipe_col
        if 0 <= part < 3:
            draw_mc_char(svg, x, y0, by_code[names["CH_BODY"] + part], colours,
                         2 * scale, scale, grid=False)
        else:
            svg.rect(x, y0, 8 * scale, h, hexrgb(names["C_SKY"]))
        svg.rect(x, y0, 8 * scale, h, "none", "#ffffff", 0.6,
                 extra=' stroke-dasharray="2 2"')
        if label_cols and (xmax is None or x + 4 * scale < xmax - 6):
            svg.text(x + 4 * scale, y0 + h + 12, col, 10, TEXT, "middle", mono=True)


def fig_fine_scroll(names, chars, out):
    """Six frames of scrolling, fine and coarse."""
    sp = names["SPEED"]
    scale = 4
    ncols = 11
    panel = 92
    frames = 7
    svg = Svg(680, 80 + frames * panel + 20, "Fine and coarse scrolling, frame by frame")
    svg.text(30, 30, f"Scrolling {sp} pixels per frame: what the VIC-II shows", 15, INK,
             weight=500)
    svg.text(30, 48, "One row of characters near the left edge. Numbers under the cells: "
                     "column in screen memory.", 12)
    x0 = 130
    left_hidden = 7               # the 38 column border covers 7 more pixels on the left
    xs, shifts = 0, 0
    pipe_col0 = 4                 # memory column of the pipe in the first frame
    xpix_first = None
    for f in range(frames):
        y0 = 74 + f * panel
        if f > 0:
            xs -= sp
            if xs < 0:
                xs += 8
                shifts += 1
        shifted = f > 0 and xs == 8 - sp
        pipe_col = pipe_col0 - shifts
        # what screen x the pipe's left edge is at
        xpix = 8 * pipe_col + xs
        if xpix_first is None:
            xpix_first = xpix
        svg.text(30, y0 + 14, f"frame {f + 1}", 13, INK, weight=500)
        svg.text(30, y0 + 30, f"$D016: {xs}", 12, mono=True)
        if shifted:
            svg.text(30, y0 + 46, "+ coarse scroll", 11, RED, weight=600)
        # clip the strip to the 40-column area
        svg.parts.append(f'<clipPath id="c{f}"><rect x="{x0}" y="{y0}" '
                         f'width="{ncols * 8 * scale}" height="{8 * scale + 16}"/></clipPath>'
                         f'<g clip-path="url(#c{f})">')
        draw_strip(svg, names, chars, x0, y0, scale, xs, 0, pipe_col, ncols, label_cols=False)
        svg.parts.append("</g>")
        for k in range(ncols + 1):
            lx = x0 + (8 * k + xs + 4) * scale
            if lx < x0 + ncols * 8 * scale - 6:
                svg.text(lx, y0 + 8 * scale + 12, k, 10, TEXT, "middle", mono=True)
        # the border of the 38 column mode
        svg.rect(x0, y0, left_hidden * scale, 8 * scale, "url(#hatch)")
        svg.rect(x0 - 26, y0, 26, 8 * scale, hexrgb(0))
        # marker at the pipe's left edge
        mx = x0 + xpix * scale
        svg.line(mx, y0 - 6, mx, y0 + 8 * scale + 2, RED, 1.5)
        svg.text(mx + 4, y0 - 6, f"x = {xpix}", 10, RED)
        if f > 0:
            pmx = x0 + (xpix + sp) * scale
            svg.line(pmx, y0 + 8 * scale / 2, mx + 3, y0 + 8 * scale / 2, RED, 1, arrow="r")
    # notes on the right
    nx = x0 + ncols * 8 * scale + 14
    svg.text(nx, 90, "red line: left edge of", 11, RED)
    svg.text(nx, 104, "the pipe column; it moves", 11, RED)
    svg.text(nx, 118, f"{sp} pixels every frame", 11, RED)
    svg.text(nx, 74 + 3 * panel + 10, "hatched: hidden by", 11)
    svg.text(nx, 74 + 3 * panel + 24, "the border in 38", 11)
    svg.text(nx, 74 + 3 * panel + 38, "column mode", 11)
    for k, t in enumerate(("coarse scroll: the", "screen jumps 8 pixels",
                           "right and the characters", "move one column left:",
                           f"−{sp} pixels in all")):
        svg.text(nx, 74 + panel + 6 + 14 * k, t, 11, RED)
    svg.save(os.path.join(out, "flappy-fine-scroll.svg"))


def fig_coarse_scroll(names, chars, out):
    """shift_playfield on one row of screen memory."""
    svg = Svg(680, 360, "The coarse scroll in screen memory")
    svg.text(30, 30, "Coarse scroll: one row of screen memory before and after "
                     "shift_playfield", 15, INK, weight=500)
    svg.text(30, 48, "Rows 0-20 are all moved the same way; the ground rows are not "
                     "touched.", 12)
    cols = [0, 1, 2, 3, 4, 5, None, 35, 36, 37, 38, 39]   # fits in 680 pixels
    content_before = {0: "·", 1: "·", 2: "64", 3: "65", 4: "66", 5: "·",
                      35: "·", 36: "·", 37: "64", 38: "65", 39: "66"}
    w, h = 42, 34
    x0 = 76

    def cx(k):
        return x0 + k * (w + 6)

    def row(y, content, title):
        svg.text(30, y + 22, title, 12, INK, "middle", 500, rotate=None)
        for k, c in enumerate(cols):
            if c is None:
                svg.text(cx(k) + w / 2, y + 22, "…", 16, TEXT, "middle")
                continue
            hidden = c in (0, 39)
            v = content.get(c, "·")
            fill = hexrgb(names["C_GREEN"]) if v != "·" else hexrgb(names["C_SKY"])
            svg.rect(cx(k), y, w, h, fill, TEXT, 0.6, 3)
            if hidden:
                svg.rect(cx(k), y, w, h, "url(#hatch)", rx=3)
            svg.text(cx(k) + w / 2, y + 22, v, 12, "#ffffff" if v != "·" else INK, "middle",
                     600, mono=True)
            svg.text(cx(k) + w / 2, y - 6, c, 10, TEXT, "middle", mono=True)

    y1, y2 = 90, 200
    svg.text(cx(0) - 12, y1 + 22, "before", 12, INK, "end", 500)
    svg.text(cx(0) - 12, y2 + 22, "after", 12, INK, "end", 500)
    row(y1, content_before, "")
    after = {}
    for c in range(39):
        after[c] = content_before.get(c + 1, "·")
    after[39] = "colbuf"
    row(y2, {k: v for k, v in after.items() if k != 39}, "")
    # column 39 after: from colbuf
    k39 = cols.index(39)
    svg.rect(cx(k39), y2, w, h, hexrgb(names["C_SKY"]), RED, 1.2, 3)
    svg.rect(cx(k39), y2, w, h, "url(#hatch)", rx=3)
    svg.text(cx(k39) + w / 2, y2 + 22, "new", 11, "#ffffff", "middle", 600)
    # arrows: column c+1 -> c
    for k, c in enumerate(cols):
        if c is None or c == 0:
            continue
        if cols[k - 1] is None:
            continue
        svg.line(cx(k) + w / 2, y1 + h + 4, cx(k - 1) + w / 2 + 4, y2 - 14, TEXT, 0.9,
                 arrow="a")
    svg.text(cx(0) + w / 2, y1 + h + 22, "lost", 10, RED, "middle")
    # colbuf box
    bx, by = cx(k39) - 60 + w / 2, y2 + h + 30
    svg.rect(bx, by, 104, 30, ACCENT_BG, ACCENT, 0.8, 4)
    svg.text(bx + 52, by + 19, "colbuf[row]", 12, "#3C3489", "middle", 500, mono=True)
    svg.line(cx(k39) + w / 2, by - 2, cx(k39) + w / 2, y2 + h + 4, ACCENT, 1.2, arrow="a")
    svg.text(30, 316, "lda SCREEN + row*40 + 1,x  /  sta SCREEN + row*40,x   for x = 0..38, "
                      "then column 39 ← colbuf", 11, INK, mono=True)
    svg.text(30, 336, "Hatched: columns 0 and 39 are under the border (38 columns), so the "
                      "change at the edges is never seen.", 11)
    svg.save(os.path.join(out, "flappy-coarse-scroll.svg"))


# --- the race against the beam ---------------------------------------------------

LINES = 312             # PAL
CYCLES = 63             # per line
IRQ_LINE = 250
FIRST_BADLINE = 0x33    # 51: first line of character row 0
BADLINE_STEAL = 40


def row_copy_cycles(names, row):
    """Exact cycles of one unrolled row copy in shift_playfield."""
    base = names["SCREEN"] + row * 40 + 1
    total = 2                                       # ldx #0
    for x in range(39):
        cross = 1 if (base & 0xFF) + x > 0xFF else 0
        total += 4 + cross + 5 + 2 + 2 + 3          # lda abs,x / sta abs,x / inx / cpx / bne
    return total - 1                                # the last bne is not taken


def race(names, start=110):
    """For each row: (line when its copy is done, line when the beam starts it),
    in lines after IRQ_LINE. The CPU loses BADLINE_STEAL cycles on bad lines."""
    rows = names["PLAY_ROWS"]
    work = [row_copy_cycles(names, r) for r in range(rows)]
    done = []
    line, used = 0, start               # line counted from IRQ_LINE, cycles used in it
    for w in work:
        while w > 0:
            raster = (IRQ_LINE + line) % LINES
            avail = CYCLES
            if FIRST_BADLINE <= raster < FIRST_BADLINE + 200 and (raster - FIRST_BADLINE) % 8 == 0:
                avail -= BADLINE_STEAL
            take = min(w, avail - used)
            w -= take
            used += take
            if used >= avail:
                line, used = line + 1, 0
        done.append(line + used / CYCLES)
    beam = [(LINES - IRQ_LINE) + FIRST_BADLINE + 8 * r for r in range(rows)]
    return done, beam, sum(work)


def fig_beam_race(names, out):
    done, beam, total = race(names)
    rows = len(done)
    svg = Svg(680, 470, "The coarse scroll racing the raster beam")
    svg.text(30, 30, "Racing the beam: the copy of each row is ready before the VIC-II "
                     "draws it", 15, INK, weight=500)
    svg.text(30, 48, f"shift_playfield starts at raster line {IRQ_LINE}; {total:,} cycles "
                     "of copying; 63 cycles per line, 40 lost on each bad line.", 12)
    x0, y0, pw, ph = 80, 80, 540, 320
    tmax = 300
    sx = pw / tmax
    sy = ph / rows

    def X(t):
        return x0 + t * sx

    def Y(r):
        return y0 + r * sy

    # background bands: border / display
    disp0 = LINES - IRQ_LINE + FIRST_BADLINE
    svg.rect(X(0), y0, X(disp0) - X(0), ph, GREY_BG)
    svg.text(X(disp0 / 2), y0 + ph + 34, "bottom + top border (no picture)", 11, TEXT,
             "middle")
    svg.text(X(disp0 + (tmax - disp0) / 2), y0 + ph + 34, "the VIC-II draws rows 0-20",
             11, TEXT, "middle")
    # axes
    svg.rect(x0, y0, pw, ph, "none", TEXT, 0.6)
    for raster in (250, 280, 311, 51, 100, 150, 200, 230):
        t = (raster - IRQ_LINE) % LINES
        if t > tmax:
            continue
        svg.line(X(t), y0 + ph, X(t), y0 + ph + 4, TEXT, 0.8)
        svg.text(X(t), y0 + ph + 16, raster, 10, TEXT, "middle", mono=True)
    wrap = LINES - IRQ_LINE
    svg.line(X(wrap), y0, X(wrap), y0 + ph, FAINT, 0.8, "3 3")
    svg.text(X(wrap) + 3, y0 + ph - 6, "312 = 0", 10)
    svg.line(X(disp0), y0, X(disp0), y0 + ph, FAINT, 0.8, "3 3")
    svg.text(x0 + pw / 2, y0 + ph + 52, "raster line", 12, INK, "middle")
    for r in range(0, rows, 4):
        svg.text(x0 - 8, Y(r) + sy / 2 + 4, r, 10, TEXT, "end", mono=True)
    svg.text(x0 - 40, y0 + ph / 2, "screen row", 12, INK, "middle", rotate=-90)
    # the two curves
    pts_c = " ".join(f"{X(t):.1f},{Y(r) + sy / 2:.1f}" for r, t in enumerate(done))
    pts_b = " ".join(f"{X(t):.1f},{Y(r) + sy / 2:.1f}" for r, t in enumerate(beam))
    poly = pts_c + " " + " ".join(reversed(pts_b.split()))
    svg.parts.append(f'<polygon points="{poly}" fill="{GREEN_BG}"/>')
    svg.parts.append(f'<polyline points="{pts_c}" fill="none" stroke="{ACCENT}" '
                     'stroke-width="2"/>')
    svg.parts.append(f'<polyline points="{pts_b}" fill="none" stroke="{RED}" '
                     'stroke-width="2"/>')
    for r in (0, rows - 1):
        svg.line(X(done[r]), Y(r) + sy / 2, X(beam[r]), Y(r) + sy / 2, GREEN, 1, arrow="a")
        svg.text((X(done[r]) + X(beam[r])) / 2, Y(r) + sy / 2 + (16 if r == 0 else -5),
                 f"{beam[r] - done[r]:.0f} lines ahead", 11, GREEN, "middle", 600)
    # legend
    lx, ly = x0 + pw - 250, y0 + 26
    svg.rect(lx - 6, ly - 14, 250, 50, "#ffffff", FAINT, 0.6, 4)
    svg.line(lx, ly, lx + 24, ly, ACCENT, 2)
    svg.text(lx + 30, ly + 4, "row copied (shift_playfield)", 11, INK)
    svg.line(lx, ly + 20, lx + 24, ly + 20, RED, 2)
    svg.text(lx + 30, ly + 24, "beam starts drawing the row", 11, INK)
    svg.save(os.path.join(out, "flappy-beam-race.svg"))
    return done, beam, total


def fig_frame_budget(names, total, out, profile=None):
    """Cycles per frame over 8 frames (measured means when the profile exists)."""
    if profile:
        p = profile["champion"]
        coarse_c = p["coarse"]["total"]["mean"]
        rot_c = p["rotation"]["total"]["mean"]
        fine_c = p["fine"]["total"]["mean"]
    else:
        coarse_c, rot_c, fine_c = 110 + total + 21 * 8 + 750, 6300, 1000
    budget = LINES * CYCLES
    svg = Svg(680, 300, "Cycles per frame")
    svg.text(30, 30, "CPU time per frame while flying", 15, INK, weight=500)
    svg.text(30, 48, f"A PAL frame has {budget:,} cycles. Every 4 frames: a coarse "
                     "scroll, two skyline rotations, one light frame.", 12)
    x0, y0, pw, ph = 90, 70, 540, 170
    sy = ph / budget
    svg.rect(x0, y0, pw, ph, "none", FAINT, 0.6)
    for v in (0, 5000, 10000, 15000, budget):
        y = y0 + ph - v * sy
        svg.line(x0 - 4, y, x0, y, TEXT, 0.8)
        svg.text(x0 - 8, y + 4, f"{v:,}", 10, TEXT, "end", mono=True)
    svg.line(x0, y0, x0 + pw, y0, RED, 1, "4 3")
    svg.text(x0 + pw - 4, y0 - 5, "one frame", 10, RED, "end")
    bw = pw / 8
    xs = 0
    for f in range(8):
        xs -= names["SPEED"]
        coarse = xs < 0
        if coarse:
            xs += 8
        if coarse:
            v, col = coarse_c, ACCENT
        elif xs & 3 == 0:
            v, col = rot_c, "#7F77DD"
        else:
            v, col = fine_c, GREEN
        x = x0 + f * bw + 12
        svg.rect(x, y0 + ph - v * sy, bw - 24, max(v * sy, 1.5), col, rx=2)
        shown = round(v, -2)
        svg.text(x + (bw - 24) / 2, y0 + ph - v * sy - 6, f"~{shown:,}", 10, INK, "middle")
        svg.text(x + (bw - 24) / 2, y0 + ph + 16, f"$D016={xs}", 10, TEXT, "middle", mono=True)
    for k, (col, lab) in enumerate(((ACCENT, "coarse scroll"), ("#7F77DD", "skyline rotation"),
                                    (GREEN, "neither"))):
        svg.rect(x0 + k * 170, y0 + ph + 30, 14, 14, col, rx=2)
        svg.text(x0 + k * 170 + 20, y0 + ph + 41, lab, 11, INK)
    svg.save(os.path.join(out, "flappy-frame-budget.svg"))


# --- physics ----------------------------------------------------------------------


def s16(v):
    return v - 0x10000 if v & 0x8000 else v


def simulate_flight(names, flaps, frames):
    y = names["Y_START"] << 8
    vel = 0
    out = []
    for f in range(frames):
        if f in flaps:
            vel = s16(names["FLAP_VEL"])
        vel += names["GRAVITY"]
        if vel >= 0 and (vel >> 8) >= names["MAX_FALL"]:
            vel = names["MAX_FALL"] << 8
        y += vel
        if (y >> 8) < names["Y_TOP"]:
            y, vel = names["Y_TOP"] << 8, 0
        if (y >> 8) >= names["Y_DEAD"]:
            y = names["Y_DEAD"] << 8
            out.append((f, y / 256, vel / 256))
            break
        out.append((f, y / 256, vel / 256))
    return out


def fig_flight(names, out):
    flaps = [0, 30, 50]
    track = simulate_flight(names, flaps, 160)
    svg = Svg(680, 430, "The bird's flight: height over time")
    svg.text(30, 30, "Flight in 8.8 fixed point: three flaps, then a fall to the ground",
             15, INK, weight=500)
    g = names["GRAVITY"] / 256
    fv = s16(names["FLAP_VEL"]) / 256
    svg.text(30, 48, f"GRAVITY = ${names['GRAVITY']:04X} = {g:.3f} px/frame², "
                     f"FLAP_VEL = ${names['FLAP_VEL']:04X} = {fv} px/frame, "
                     f"MAX_FALL = {names['MAX_FALL']} px/frame", 12, mono=False)
    x0, y0, pw, ph = 80, 74, 560, 270
    fmax = track[-1][0] + 5
    ytop, ybot = names["Y_TOP"] - 5, names["Y_DEAD"] + 18 + 6
    sx = pw / fmax
    sy = ph / (ybot - ytop)

    def X(f):
        return x0 + f * sx

    def Y(y):
        return y0 + (y - ytop) * sy

    svg.rect(x0, y0, pw, ph, hexrgb(names["C_SKY"]), None)
    gy = Y(names["GROUND_Y"])
    svg.rect(x0, gy, pw, y0 + ph - gy, hexrgb(names["C_YELLOW"]))
    svg.rect(x0, gy, pw, 4, hexrgb(names["C_GREEN"]))
    svg.line(x0, Y(names["Y_TOP"]), x0 + pw, Y(names["Y_TOP"]), "#ffffff", 1, "4 3")
    svg.text(x0 + pw - 4, Y(names["Y_TOP"]) - 4, f"Y_TOP = {names['Y_TOP']}", 10, INK, "end")
    svg.text(x0 + pw - 4, gy - 4, f"ground: sprite Y {names['GROUND_Y']}", 10, INK, "end")
    # the track (top of the sprite + half height = centre of the bird)
    pts = " ".join(f"{X(f):.1f},{Y(y + 9):.1f}" for f, y, _ in track)
    svg.parts.append(f'<polyline points="{pts}" fill="none" stroke="{ACCENT}" '
                     'stroke-width="2"/>')
    for f in flaps:
        y = [t[1] for t in track if t[0] == f][0]
        svg.line(X(f), Y(y + 9) + 14, X(f), Y(y + 9) + 2, RED, 1.2, arrow="r")
        svg.text(X(f), Y(y + 9) + 26, "flap", 10, RED, "middle", 600)
    # apex of the first flap
    first = [t for t in track if t[0] < flaps[1]]
    apex = min(first, key=lambda t: t[1])
    start = track[0][1]
    svg.line(X(apex[0]), Y(apex[1] + 9), X(apex[0]), Y(start + 9), GREEN, 1, "3 2")
    svg.text(X(apex[0]), Y(apex[1] + 9) - 10,
             f"{start - apex[1]:.0f} px up in {apex[0] + 1} frames", 11, GREEN, "middle", 600)
    # max fall
    fall = [t for t in track if t[2] >= names["MAX_FALL"]]
    if fall:
        f, y, _ = fall[len(fall) // 2]
        svg.text(X(f) - 10, Y(y + 9), f"top speed: {names['MAX_FALL']} px/frame", 11, INK,
                 "end")
    # axes
    for f in range(0, fmax + 1, 10):
        svg.line(X(f), y0 + ph, X(f), y0 + ph + 4, TEXT, 0.8)
        svg.text(X(f), y0 + ph + 16, f, 10, TEXT, "middle", mono=True)
    svg.text(x0 + pw / 2, y0 + ph + 34, "frame (50 per second)", 12, INK, "middle")
    for y in range(40, 220, 40):
        svg.line(x0 - 4, Y(y), x0, Y(y), TEXT, 0.8)
        svg.text(x0 - 8, Y(y) + 4, y, 10, TEXT, "end", mono=True)
    svg.text(x0 - 46, y0 + ph / 2, "sprite Y (down = larger)", 12, INK, "middle", rotate=-90)
    svg.text(30, y0 + ph + 60, "Every frame: if pressed, vel = FLAP_VEL;  vel += GRAVITY "
             "(up to MAX_FALL);  ypos.yfrac += vel", 11, INK, mono=True)
    svg.save(os.path.join(out, "flappy-flight.svg"))


# --- screen and program structure ---------------------------------------------------


def fig_screen(names, out):
    c = 11
    x0, y0 = 100, 84
    svg = Svg(680, y0 + 25 * c + 128, "Screen layout")
    svg.text(30, 30, "The screen: 40 × 25 characters", 15, INK, weight=500)
    svg.text(30, 48, "Rows 0-20 scroll (16-20 with the skyline); grass and sand never "
                     "copied; bird, score, clouds and HARDER are sprites.", 12)
    bd = 14
    svg.rect(x0 - bd, y0 - bd, 40 * c + 2 * bd, 25 * c + 2 * bd, hexrgb(0))
    for r in range(25):
        for col in range(40):
            if r < names["BAND_ROW"]:
                fill = names["C_SKY"]
            elif r < names["GROUND_ROW"]:
                fill = names["C_SHINE"]
            elif r == names["GROUND_ROW"]:
                fill = names["C_GREEN"]
            else:
                fill = names["C_YELLOW"]
            svg.rect(x0 + col * c, y0 + r * c, c, c, hexrgb(fill))
    for col in range(41):
        svg.line(x0 + col * c, y0, x0 + col * c, y0 + 25 * c, "#ffffff", 0.3)
    for r in range(26):
        svg.line(x0, y0 + r * c, x0 + 40 * c, y0 + r * c, "#ffffff", 0.3)
    # hidden columns
    svg.rect(x0, y0, c, 25 * c, "url(#hatch)")
    svg.rect(x0 + 39 * c, y0, c, 25 * c, "url(#hatch)")
    # text rows
    mr = names["MENU_ROW"]
    lr, lc = names["LOGO_ROW"], names["LOGO_COL"]
    svg.rect(x0 + lc * c, y0 + lr * c + 2, 20 * c, 4 * c - 4, "#ffffff", None, rx=2,
             extra=' fill-opacity="0.7"')
    svg.text(x0 + (lc + 1) * c, y0 + (lr + 3) * c + 4, "logo (title)", 10, INK, "start", 600)
    for r, label in ((9, "menu"), (mr, "menu"), (mr + 2, "menu"),
                     (mr + 4, "menu"), (names["FIRE_ROW"], "fire to fly (blinks)"),
                     (19, "hints")):
        svg.rect(x0 + 8 * c, y0 + r * c + 2, 24 * c, c - 4, "#ffffff", None, rx=2,
                 extra=' fill-opacity="0.7"')
        svg.text(x0 + 20 * c, y0 + r * c + c - 3, label, 9, INK, "middle")
    # the bird
    bx = x0 + (names["BIRD_X"] - 24) / 8 * c
    by = y0 + (names["Y_START"] - 50) / 8 * c
    svg.rect(bx, by, 24 / 8 * c, 18 / 8 * c, hexrgb(names["C_YELLOW"]), INK, 1, 3)
    svg.text(bx + 24 / 8 * c + 4, by + 12, "bird (sprite 0)", 10, INK, weight=600)
    for cx, cy in ((40, 58), (250, 52)):                 # two of the clouds
        x = x0 + (cx - 24) / 8 * c
        y = y0 + (cy - 50) / 8 * c
        svg.rect(x, y, 48 / 8 * c, 30 / 8 * c, "#ffffff", TEXT, 0.6, 8,
                 extra=' stroke-dasharray="3 2"')
    svg.text(x0 + (250 - 24) / 8 * c - 4, y0 + (52 - 50) / 8 * c + 30 / 8 * c + 12,
             "clouds: sprites 3-5, behind", 10, INK, weight=600)
    sx = x0 + (names["SCORE_X"] - 24) / 8 * c
    sy = y0 + (names["SCORE_Y"] - 50) / 8 * c
    svg.rect(sx + 2, sy + 2, 48 / 8 * c, 16 / 8 * c, hexrgb(0), rx=2)
    svg.rect(sx, sy, 48 / 8 * c, 16 / 8 * c, "#ffffff", INK, 0.8, 2)
    svg.text(sx + 24 / 8 * c, sy + 16 / 8 * c / 2 + 4, "score", 9, INK, "middle", 600)
    svg.text(sx + 48 / 8 * c + 6, sy + 12, "sprites 1 + 2", 10, INK, weight=600)
    # labels left: rows
    for r in (0, 10, 20, 21, 24):
        svg.text(x0 - bd - 6, y0 + r * c + 10, f"row {r}", 10, TEXT, "end", mono=True)
    for col in (0, 39):
        svg.text(x0 + col * c + c / 2, y0 - bd - 4, col, 10, TEXT, "middle", mono=True)
    # right: braces
    xr = x0 + 40 * c + bd + 10

    def brace(r0, r1, a, b=None):
        ya, yb = y0 + r0 * c + 2, y0 + (r1 + 1) * c - 2
        svg.path(f"M{xr} {ya} h5 V{yb} h-5", TEXT, 1)
        svg.text(xr + 10, (ya + yb) / 2 + (0 if b else 4), a, 11, INK, weight=500)
        if b:
            svg.text(xr + 10, (ya + yb) / 2 + 14, b, 10)

    brace(0, names["BAND_ROW"] - 1, "rows 0-15", "sky, pipes")
    brace(names["BAND_ROW"], names["GROUND_ROW"] - 1, "rows 16-20", "skyline (flying)")
    brace(names["GROUND_ROW"], names["GROUND_ROW"], "grass (MC)")
    brace(names["GROUND_ROW"] + 1, 24, "sand (hires)")
    yb = y0 + 25 * c + bd + 22
    svg.rect(x0, yb - 10, 12, 12, "url(#hatch)")
    svg.text(x0 + 18, yb, "columns 0 and 39: under the border in 38 column mode", 11)
    svg.text(x0 + 300, yb, f"game over: rows {names['MSG_ROW']}, {names['MSG_ROW'] + 2}, "
             f"{names['MSG_ROW'] + 4}", 11)
    svg.text(x0, yb + 56, "The logo, the menu and its hints are on the title screen only; the "
             "skyline is drawn when the game starts.", 11)
    svg.text(x0, yb + 20, f"Sprite Y: row 0 starts at 50, the grass at GROUND_Y = "
             f"{names['GROUND_Y']}; the bird dies at Y_DEAD = {names['Y_DEAD']}.", 11)
    svg.text(x0, yb + 38, "Screen at $0400, colour RAM at $D800, charset at $3800, "
             "sprite frames at $3000.", 11)
    svg.save(os.path.join(out, "flappy-screen.svg"))


def fig_states(names, out):
    svg = Svg(680, 300, "Game states")
    svg.text(30, 30, "Game states", 15, INK, weight=500)
    y = 90
    svg.box(20, y, 150, 70, "ST_READY", ["bird bobs", "title, GET READY!"])
    svg.box(230, y, 150, 70, "ST_PLAY", ["scroll, gravity, flaps", "hit test, score"],
            "accent")
    svg.box(510, y, 150, 70, "ST_DEAD", ["screen still", "GAME OVER, scores"])
    svg.box(370, y + 120, 150, 60, "ST_FALL", ["gravity only"])
    svg.line(170, y + 35, 226, y + 35, TEXT, 1.2, arrow="a")
    svg.text(198, y + 28, "press", 11, INK, "middle")
    svg.line(380, y + 35, 506, y + 35, TEXT, 1.2, arrow="a")
    svg.text(443, y + 26, "ground", 11, INK, "middle")
    svg.path(f"M330 {y + 70} V{y + 150} H366", TEXT, 1.2, arrow="a")
    svg.text(336, y + 106, "a pipe", 11, INK)
    svg.text(336, y + 120, "(check_hit)", 10, TEXT)
    svg.path(f"M520 {y + 150} H585 V{y + 74}", TEXT, 1.2, arrow="a")
    svg.text(592, y + 120, "ground", 11, INK)
    svg.path(f"M635 {y + 70} V{y + 196} M635 {y + 196} H95 V{y + 74}", TEXT, 1.2,
             arrow="a")
    svg.text(220, y + 192, f"press, after DEAD_WAIT = {names['DEAD_WAIT']} frames "
             f"({names['DEAD_WAIT'] / 50:.1f} s)", 11, INK, "middle")
    svg.text(95, y - 14, "new_game", 10, TEXT, "middle")
    svg.text(305, y - 14, "start_play: score = 0", 10, TEXT, "middle")
    svg.text(585, y - 14, "game_over: best score", 10, TEXT, "middle")
    svg.save(os.path.join(out, "flappy-states.svg"))


def fig_structure(names, out):
    svg = Svg(680, 470, "Program structure: raster IRQ and main loop")
    svg.text(30, 30, "Program structure", 15, INK, weight=500)
    svg.text(30, 48, "All the game runs in the raster interrupt; the main loop only "
                     "prints messages.", 12)
    svg.box(30, 80, 170, 56, "VIC-II", f"raster line {IRQ_LINE}, 50 Hz")
    svg.line(200, 108, 246, 108, TEXT, 1.2, arrow="a")
    svg.rect(250, 70, 400, 252, ACCENT_BG, ACCENT, 0.6, 10)
    svg.text(266, 92, "irq → frame", 14, "#3C3489", weight=500)
    steps = [("scroll", "$D016; every 4th frame: coarse scroll + point?"),
             ("read_controls", "CIA1: joystick 2, space, S, run/stop"),
             ("state machine", "do_play: flap, gravity, check_hit → state, msg"),
             ("update_sprite", "ypos → $D001, wing → sprite pointer $07F8"),
             ("sound", "sfx_tick (voice 3), music_tick (a row?)")]
    for k, (a, b) in enumerate(steps):
        y = 104 + k * 42
        svg.rect(266, y, 368, 34, "#ffffff", ACCENT, 0.6, 6)
        svg.text(278, y + 21, a, 12, INK, weight=600, mono=True)
        svg.text(400, y + 21, b, 11, TEXT)
        if k:
            svg.line(330, y - 8, 330, y - 1, ACCENT, 1, arrow="a")
    svg.box(30, 362, 170, 56, "main loop", "between interrupts")
    svg.rect(250, 342, 400, 96, GREY_BG, TEXT, 0.6, 10)
    svg.text(266, 366, "msg ≠ msg_shown  →  show_message (print the lines)", 12, INK)
    svg.text(266, 390, "quit  →  leave: IRQ off, sprite off, SID silent,", 12, INK)
    svg.text(266, 408, "            KERNAL IOINIT / RESTOR / CINT, back to BASIC", 12, INK)
    svg.line(200, 390, 246, 390, TEXT, 1.2, arrow="a")
    svg.path("M450 322 V338", ACCENT, 1.2, dash="4 3", arrow="a")
    svg.text(458, 335, "msg, quit (variables)", 11, ACCENT)
    svg.save(os.path.join(out, "flappy-structure.svg"))


# --- collisions and score -------------------------------------------------------


def fig_collision(names, frames, chars, out):
    """The hit box, its four corners and the characters they read."""
    svg = Svg(680, 470, "Collision test: four corners of the hit box", crisp=True)
    svg.text(30, 30, "Collisions: the characters under the four corners of the hit box",
             15, INK, weight=500)
    svg.text(30, 48, "Example: fine scroll 6, the bird (sprite Y 93) flies into the lower "
                     "end of a pipe.", 12)
    u = 8                                   # one screen pixel
    xs, ypos = 6, 93
    x0, y0 = 40, 80
    c0, r0, ncol, nrow = 7, 4, 6, 4         # the part of the screen shown
    by_code = {c: d for c, _, d in chars}
    colours = char_colours(names, names["C_PIPE"])

    def SX(x):          # screen pixel x -> figure
        return x0 + (x - 8 * c0) * u

    def SY(y):          # sprite Y -> figure
        return y0 + (y - 50 - 8 * r0) * u

    # characters: a pipe end in row 6, body above, columns 10-12
    svg.parts.append(f'<clipPath id="cc"><rect x="{x0}" y="{y0}" width="{ncol * 8 * u}" '
                     f'height="{nrow * 8 * u}"/></clipPath><g clip-path="url(#cc)">')
    for r in range(r0, r0 + nrow):
        for col in range(c0 - 1, c0 + ncol + 1):
            x = SX(8 * col + xs)
            y = y0 + (r - r0) * 8 * u
            part = col - 9
            if 0 <= part < 3 and r <= 6:
                code = (names["CH_CAP"] if r == 6 else names["CH_BODY"]) + part
                draw_mc_char(svg, x, y, by_code[code], colours, 2 * u, u, grid=False)
            else:
                svg.rect(x, y, 8 * u, 8 * u, hexrgb(names["C_SKY"]))
            svg.rect(x, y, 8 * u, 8 * u, "none", "#ffffff", 1,
                     extra=' stroke-dasharray="3 3" stroke-opacity="0.9"')
    # the bird
    bx = names["BIRD_X"] - 24
    frame = frames[0]
    pal = {1: names["C_BLACK"], 2: names["C_YELLOW"], 3: names["C_ORANGE"]}
    for r, row in enumerate(frame):
        px = []
        for b in row:
            px += mc_pixels(b)
        for k, p in enumerate(px):
            if p:
                for dy in (0, 1):
                    svg.rect(SX(bx + 2 * k), SY(ypos + 2 * r + dy), 2 * u, u, hexrgb(pal[p]),
                             extra=' fill-opacity="0.85"')
    svg.parts.append("</g>")
    # column and row labels
    for col in range(c0, c0 + ncol):
        x = SX(8 * col + xs) + 4 * u
        if x0 < x < x0 + ncol * 8 * u:
            svg.text(x, y0 - 8, f"col {col}", 10, TEXT, "middle", mono=True)
    for r in range(r0, r0 + nrow):
        svg.text(x0 - 6, y0 + (r - r0) * 8 * u + 4 * u + 4, f"row {r}", 10, TEXT, "end",
                 mono=True)
    # hit box and corners
    hx0, hx1 = bx + names["HIT_X0"], bx + names["HIT_X1"]
    hy0, hy1 = ypos + names["HIT_Y0"], ypos + names["HIT_Y1"]
    svg.rect(SX(hx0), SY(hy0), (hx1 - hx0 + 1) * u, (hy1 - hy0 + 1) * u, "none", RED, 2)
    res = []
    for (x, y, name) in ((hx0, hy0, "top left"), (hx1, hy0, "top right"),
                         (hx0, hy1, "bottom left"), (hx1, hy1, "bottom right")):
        cx, cy = SX(x) + u / 2, SY(y) + u / 2
        col, row = (x - xs) // 8, max(y - 50, 0) // 8
        hit = 0 <= col - 9 < 3 and row <= 6
        svg.parts.append(f'<circle cx="{cx}" cy="{cy}" r="6" fill="{RED if hit else "#ffffff"}" '
                         f'stroke="{RED}" stroke-width="2"/>')
        res.append((name, x, y, col, row, hit))
    # the table of the computation
    tx = x0 + ncol * 8 * u + 24
    svg.text(tx, y0 + 4, "corner", 11, INK, weight=600)
    svg.text(tx + 92, y0 + 4, "column", 11, INK, weight=600)
    svg.text(tx + 150, y0 + 4, "row", 11, INK, weight=600)
    for k, (name, x, y, col, row, hit) in enumerate(res):
        yy = y0 + 26 + k * 40
        svg.text(tx, yy, name, 11, RED if hit else INK, weight=600 if hit else None)
        svg.text(tx + 92, yy, f"({x}−{xs})/8", 10, TEXT, mono=True)
        svg.text(tx + 92, yy + 14, f"= {col}", 10, INK, mono=True)
        svg.text(tx + 150, yy, f"({y}−50)/8", 10, TEXT, mono=True)
        svg.text(tx + 150, yy + 14, f"= {row}" + ("  pipe!" if hit else ""), 10,
                 RED if hit else INK, mono=True)
    yb = y0 + nrow * 8 * u + 30
    svg.text(30, yb, f"Hit box: {hx1 - hx0 + 1} × {hy1 - hy0 + 1} pixels "
             f"(HIT_X0-HIT_X1 = {names['HIT_X0']}-{names['HIT_X1']}, HIT_Y0-HIT_Y1 = "
             f"{names['HIT_Y0']}-{names['HIT_Y1']}), inside the 24 × 18 bird.", 11, INK)
    svg.text(30, yb + 18, "Column: the VIC draws column c from x = 8c + fine scroll. "
             "Row: sprite Y 50 is the top of row 0.", 11)
    svg.text(30, yb + 36, "A corner on a pipe character (codes 64-69) is a hit; a corner "
             "on the sky is not.", 11)
    svg.save(os.path.join(out, "flappy-collision.svg"))


def fig_score(names, font, out):
    """The score sprite: three glyphs, expansion, shadow, centring, BCD."""
    svg = Svg(680, 520, "The score sprite", crisp=True)
    svg.text(30, 30, "The score: our digits drawn into a sprite, expanded, with a shadow",
             15, INK, weight=500)
    svg.text(30, 48, "Sprite 1 (white) over sprite 2 (black, 2 pixels right and down). "
                     "Both use the same data.", 12)
    # sprite data 24 x 21, score 107
    digits = [1, 0, 7]
    u = 9
    x0, y0 = 30, 90
    svg.text(x0, y0 - 12, "SCOREDATA: 24 × 21 hires pixels, 3 bytes per row (score 107)",
             12, INK, weight=500)
    svg.rect(x0, y0, 24 * u, 21 * u, "#FAFAF7", FAINT, 0.6)
    for r in range(21):
        for k in range(3):
            byte = font[digits[k]][r] if r < 8 else 0
            for b in range(8):
                if byte >> (7 - b) & 1:
                    svg.rect(x0 + (8 * k + b) * u, y0 + r * u, u, u, hexrgb(0))
    for k in range(1, 3):
        svg.line(x0 + 8 * k * u, y0, x0 + 8 * k * u, y0 + 21 * u, ACCENT, 1, "3 2")
    svg.line(x0, y0 + 8 * u, x0 + 24 * u, y0 + 8 * u, ACCENT, 1, "3 2")
    for k in range(3):
        svg.text(x0 + (8 * k + 4) * u, y0 + 21 * u + 16, f"byte {k}", 10, ACCENT, "middle")
    svg.text(x0 + 24 * u + 8, y0 + 4 * u + 4, "rows 0-7: digits", 10, ACCENT)
    svg.text(x0 + 24 * u + 8, y0 + 14 * u, "rows 8-20: empty", 10, TEXT)
    # on screen, expanded, with shadow
    sx, sy = 380, 90
    s = 4                                    # one screen pixel
    svg.text(sx, sy - 12, "On screen: double width and height, + shadow", 12, INK,
             weight=500)
    svg.rect(sx, sy, 56 * s, 22 * s, hexrgb(names["C_SKY"]))
    for colour, off in ((0, names["SHADOW"]), (1, 0)):
        for r in range(8):
            for k in range(3):
                byte = font[digits[k]][r]
                for b in range(8):
                    if byte >> (7 - b) & 1:
                        svg.rect(sx + (2 + off + 2 * (8 * k + b)) * s,
                                 sy + (2 + off + 2 * r) * s, 2 * s, 2 * s, hexrgb(colour))
    svg.text(sx, sy + 22 * s + 16, "48 × 16 pixels on screen", 10)
    # centring
    cy = 330
    svg.text(30, cy, "Centring: blank leading zeros, and the sprites move 8 pixels "
                     "right per blank", 12, INK, weight=500)
    for k, (val, label) in enumerate(((7, "7"), (42, "42"), (107, "107"))):
        x = 30 + k * 215
        ds = [val // 100, val // 10 % 10, val % 10]
        blanks = 0
        for d in ds[:2]:
            if d:
                break
            blanks += 1
        glyphs = [10] * blanks + ds[blanks:]
        sxp = names["SCORE_X"] + 8 * blanks
        svg.rect(x, cy + 14, 52 * 3 + 20, 52, hexrgb(names["C_SKY"]))
        ox = x + 10 + 8 * blanks * 1.5
        for kk, gidx in enumerate(glyphs):
            for r in range(8):
                byte = font[gidx][r]
                for b in range(8):
                    if byte >> (7 - b) & 1:
                        svg.rect(ox + (16 * kk + 2 * b) * 1.5, cy + 22 + 2 * r * 1.5,
                                 3, 3, hexrgb(0))
        svg.line(x + 10 + 36, cy + 12, x + 10 + 36, cy + 70, RED, 1, "3 2")
        svg.text(x, cy + 84, f"score {label}: {blanks} blank, sprite X = {sxp}", 11, INK)
    svg.text(30, cy + 106, "Red line: the centre of the screen.", 11, RED)
    # BCD
    by = 470
    svg.text(30, by, "BCD: score = $07 (lo), $01 (hi)  →  digits 1, 0, 7. "
             "add_point: sed, clc, adc #1 ... cld (decimal mode does the carry from 9 "
             "to 10).", 11, INK, mono=False)
    svg.text(30, by + 18, "best is compared byte by byte, hi first: in BCD the order of "
             "the numbers is the same as in binary.", 11)
    svg.save(os.path.join(out, "flappy-score.svg"))


# --- music ----------------------------------------------------------------------

VOICE_COL = ["#BA7517", ACCENT, GREEN]          # bass, melody, drums/arpeggio
NOTE_NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


def note_name(v):
    return f"{NOTE_NAMES[v % 12]}{v // 12}"


def fig_pianoroll(songs, patterns, insts, out):
    """The first bars of the game theme as a piano roll."""
    order = songs["game"]["order"][:6]
    rows = 16 * len(order)
    lo, hi = 24, 86                             # C2 .. D7
    W, cw = 600, 600 / rows
    nh = 4.2
    x0, y0 = 60, 76
    H = (hi - lo + 1) * nh
    svg = Svg(680, y0 + H + 150, "Piano roll of the game theme")
    svg.text(30, 30, "The game theme, first 6 patterns: " + ", ".join(order), 15, INK,
             weight=500)
    svg.text(30, 48, f"One column = one row of the pattern = {songs['game']['speed']} "
                     "frames (a sixteenth note at 125 beats per minute).", 12)
    for v in range(lo, hi + 1):
        if v % 12 in (1, 3, 6, 8, 10):
            svg.rect(x0, y0 + (hi - v) * nh, W, nh, "#F4F3EF")
        if v % 12 == 0:
            svg.line(x0, y0 + (hi - v + 1) * nh, x0 + W, y0 + (hi - v + 1) * nh, FAINT, 0.4)
            svg.text(x0 - 6, y0 + (hi - v + 1) * nh, note_name(v), 9, TEXT, "end", mono=True)
    for b in range(len(order) + 1):
        svg.line(x0 + b * 16 * cw, y0, x0 + b * 16 * cw, y0 + H, TEXT, 0.8)
        if b < len(order):
            svg.text(x0 + (b * 16 + 8) * cw, y0 - 6, order[b], 10, INK, "middle", 600,
                     mono=True)
            for q in range(1, 4):
                xq = x0 + (b * 16 + 4 * q) * cw
                svg.line(xq, y0, xq, y0 + H, FAINT, 0.3, "2 2")
    # notes: a note lasts until the next event of its voice (drums: one row)
    for voice in range(3):
        events = []
        for b, name in enumerate(order):
            cells = patterns[name][voice::3]
            for r, c in enumerate(cells):
                if c is not None:
                    events.append((b * 16 + r, c))
        for k, (t, c) in enumerate(events):
            if c == "off":
                continue
            nxt = events[k + 1][0] if k + 1 < len(events) else rows
            v, inst = c
            if insts[inst - 1][0][0] == 3 or voice == 2:
                nxt = min(nxt, t + 1)
            svg.rect(x0 + t * cw + 0.5, y0 + (hi - v) * nh, max((nxt - t) * cw - 1, 2),
                     nh, VOICE_COL[voice], rx=1)
    ly = y0 + H + 24
    for k, (label, sub) in enumerate((("voice 1: bass", "bouncing octaves, pulse"),
                                      ("voice 2: melody", "pulse 25 %"),
                                      ("voice 3: drums", "kick, snare, hi-hat"))):
        x = 60 + k * 210
        svg.rect(x, ly, 14, 14, VOICE_COL[k], rx=2)
        svg.text(x + 20, ly + 11, label, 12, INK, weight=500)
        svg.text(x + 20, ly + 26, sub, 11)
    svg.text(30, ly + 56, "Drums are noise at a high pitch (snare F5, hi-hat C7) and a "
             "short low triangle (kick G2): one voice plays all three.", 11)
    svg.text(30, ly + 74, "Chords: C and G in the intro, then C, Am, F, G: the melody "
             "and the bass outline them, with no chord notes as such.", 11)
    svg.save(os.path.join(out, "flappy-pianoroll.svg"))


def fig_song(songs, patterns, out):
    """From a song to a cell: the data format."""
    svg = Svg(680, 470, "The music data: songs, patterns, rows, cells")
    svg.text(30, 30, "The music data, from a song down to a byte", 15, INK, weight=500)
    svg.text(30, 48, "Patterns, cells and instruments are in the format of the SID "
                     "piano's tracker; songs are Flappy's addition.", 12)
    g = songs["game"]
    order = g["order"]
    loop = int(g["end"][1])
    y = 80
    svg.text(30, y, f"song_game: speed {g['speed']}, {len(order)} patterns, then "
             f"SONG_LOOP to position {loop}", 12, INK, weight=500)
    w = 620 / len(order)
    part = {"i": "#D3D1C7", "a": ACCENT_BG, "b": GREEN_BG}
    for k, name in enumerate(order):
        x = 30 + k * w
        svg.rect(x, y + 12, w - 3, 30, part[name[0]], TEXT, 0.5, 3)
        svg.text(x + (w - 3) / 2, y + 31, name, 9 if len(name) > 3 else 10, INK, "middle",
                 mono=True)
    lx = 30 + loop * w + (w - 3) / 2
    ex = 30 + len(order) * w - 3
    svg.path(f"M{ex} {y + 27} h6 V{y + 56} H{lx} V{y + 46}", TEXT, 1, arrow="a")
    svg.text((lx + ex) / 2, y + 70, "loop: the intro plays once", 11, TEXT, "middle")
    y = 180
    name = "a1"
    svg.text(30, y, f"pattern {name}: 16 rows × 3 cells, 6 bytes per row, 96 bytes",
             12, INK, weight=500)
    cells = patterns[name]
    for r in range(16):
        x = 30 + r * 38.5
        svg.text(x + 18, y + 18, f"{r:02d}", 9, TEXT, "middle", mono=True)
        for v in range(3):
            c = cells[r * 3 + v]
            fill = "#ffffff"
            label = "·"
            if c == "off":
                label = "off"
            elif c is not None:
                label = note_name(c[0])
                fill = ["#F6E7D2", ACCENT_BG, GREEN_BG][v]
            svg.rect(x, y + 24 + v * 24, 36, 21, fill, TEXT, 0.4, 2)
            svg.text(x + 18, y + 38 + v * 24, label, 9, INK, "middle", mono=True)
    for v, lab in enumerate(("v1", "v2", "v3")):
        svg.text(26, y + 38 + v * 24, lab, 9, TEXT, "end", mono=True)
    y = 300
    svg.text(30, y, "One cell: 2 bytes", 12, INK, weight=500)
    svg.rect(30, y + 12, 120, 40, ACCENT_BG, ACCENT, 0.8, 4)
    svg.text(90, y + 30, "note", 12, "#3C3489", "middle", 600)
    svg.text(90, y + 45, "E5 = 5×12+4+1 = 65", 10, TEXT, "middle", mono=True)
    svg.rect(156, y + 12, 120, 40, ACCENT_BG, ACCENT, 0.8, 4)
    svg.text(216, y + 30, "instrument", 12, "#3C3489", "middle", 600)
    svg.text(216, y + 45, "2 = lead", 10, TEXT, "middle", mono=True)
    svg.text(30, y + 72, "note 0: empty, the voice goes on (the note is held)", 11)
    svg.text(30, y + 88, "note $FF: note off, the release starts", 11)
    svg.text(30, y + 104, "else: gate off, load the instrument, frequency, gate on", 11)
    x = 330
    svg.text(x, y, "One instrument: 6 bytes", 12, INK, weight=500)
    fields = ["wave", "A", "D", "S", "R", "PW"]
    vals = ["2", "0", "9", "8", "5", "4"]
    for k, (f, v) in enumerate(zip(fields, vals)):
        svg.rect(x + k * 54, y + 12, 50, 40, GREEN_BG, GREEN, 0.8, 4)
        svg.text(x + k * 54 + 25, y + 30, f, 11, "#085041", "middle", 600)
        svg.text(x + k * 54 + 25, y + 45, v, 10, TEXT, "middle", mono=True)
    svg.text(x, y + 72, "wave: 0 triangle, 1 sawtooth, 2 pulse, 3 noise", 11)
    svg.text(x, y + 88, "A D S R: 0-15, written to $D405/$D406 as nibbles", 11)
    svg.text(x, y + 104, "PW: 0-15, the high bits of the pulse width (8 = square)", 11)
    svg.text(30, 440, "Lead instrument above: pulse 25 %, instant attack, decay 750 ms "
             "to a high sustain, release 168 ms.", 11, INK)
    svg.save(os.path.join(out, "flappy-song.svg"))


ATTACK_MS = [2, 8, 16, 24, 38, 56, 68, 80, 100, 250, 500, 800, 1000, 3000, 5000, 8000]
DECAY_MS = [6, 24, 48, 72, 114, 168, 204, 240, 300, 750, 1500, 2400, 3000, 9000, 15000,
            24000]


def fig_adsr(insts, out):
    """The envelopes of the instruments."""
    svg = Svg(680, 420, "SID envelopes of Flappy's instruments")
    svg.text(30, 30, "The SID's envelope (ADSR) of each instrument", 15, INK, weight=500)
    svg.text(30, 48, "Volume over time for a note held 200 ms, then released. "
                     "The waveform is in brackets.", 12)
    waves = ["triangle", "sawtooth", "pulse", "noise"]
    cols = ["#BA7517", ACCENT, "#7F77DD", RED, "#888780", "#B4B2A9", GREEN, "#D85A30"]
    for k, ((w, a, d, s_, r, pw), name) in enumerate(insts):
        col, row = k % 4, k // 4
        x0, y0, pw_, ph = 30 + col * 160, 76 + row * 160, 140, 80
        svg.rect(x0, y0, pw_, ph, "#FAFAF7", FAINT, 0.6)
        total = 1000.0                       # ms shown
        hold = 200.0
        sx = pw_ / total
        level = s_ / 15
        ta, td = ATTACK_MS[a], DECAY_MS[d]
        pts = [(0, 0), (ta, 1)]
        t = ta
        while t < hold:
            frac = min((t - ta) / max(td, 1), 1)
            pts.append((t, level + (1 - level) * (1 - frac) ** 2))
            t += 8
        lv = pts[-1][1]
        tr = DECAY_MS[r]
        t = hold
        while t < total:
            frac = min((t - hold) / max(tr, 1), 1)
            pts.append((t, lv * (1 - frac) ** 2))
            t += 8
        poly = " ".join(f"{x0 + t * sx:.1f},{y0 + ph - v * (ph - 6):.1f}" for t, v in pts)
        svg.parts.append(f'<polyline points="{poly}" fill="none" stroke="{cols[k]}" '
                         'stroke-width="2"/>')
        svg.line(x0 + hold * sx, y0, x0 + hold * sx, y0 + ph, FAINT, 0.6, "2 2")
        svg.text(x0, y0 + ph + 16, f"{k + 1} {name.split(':')[0]}", 12, INK, weight=500)
        svg.text(x0, y0 + ph + 31, f"({waves[w]})  A{a} D{d} S{s_} R{r}", 10, TEXT, mono=True)
    svg.text(30, 400, "Dashed line: gate off (release). Times from the SID data sheet; "
             "the curves are a sketch: the real decay is exponential-like.", 11)
    svg.save(os.path.join(out, "flappy-adsr.svg"))


def fig_voices(out):
    """Voice 3 shared by the music and the sound effects."""
    svg = Svg(680, 300, "Voice 3 shared by the drums and the sound effects")
    svg.text(30, 30, "Three voices: the effects borrow voice 3 for a moment", 15, INK,
             weight=500)
    svg.text(30, 48, "One second of play: the bird flaps twice and passes a pipe.", 12)
    x0, w = 130, 520
    frames = 50
    sx = w / frames
    rows = [("voice 1", "bass"), ("voice 2", "melody"), ("voice 3", "drums / effects")]
    for k, (a, b) in enumerate(rows):
        y = 80 + k * 50
        svg.text(30, y + 18, a, 12, INK, weight=500)
        svg.text(30, y + 32, b, 10)
        svg.rect(x0, y, w, 36, "#FAFAF7", FAINT, 0.5)
        for f in range(0, frames, 6):           # a row every 6 frames
            svg.line(x0 + f * sx, y, x0 + f * sx, y + 36, FAINT, 0.3)
    # bass and melody: notes every 12 frames
    for k in range(0, frames, 12):
        ln = min(12, frames - k)
        svg.rect(x0 + k * sx + 1, 84, ln * sx - 2, 28, "#F6E7D2", "#BA7517", 0.6, 3)
        svg.rect(x0 + k * sx + 1, 134, ln * sx - 2, 28, ACCENT_BG, ACCENT, 0.6, 3)
    # voice 3: a drum hit every 6 frames, skipped while an effect has the voice
    effects = [(3, 6, "flap"), (27, 6, "flap"), (36, 14, "point")]
    busy = set()
    for st, ln, _ in effects:
        busy.update(range(st, st + ln + 1))
    for f in range(0, frames, 6):
        x = x0 + f * sx
        if f in busy:
            svg.rect(x + 1, 202, 2 * sx, 14, "none", GREEN, 1, 2,
                     extra=' stroke-dasharray="3 2"')
        else:
            svg.rect(x + 1, 202, 2 * sx, 14, GREEN, rx=2)
    for st, ln, name in effects:
        svg.rect(x0 + st * sx, 182, ln * sx, 18, RED, rx=3)
        svg.text(x0 + (st + ln / 2) * sx, 195, name, 10, "#ffffff", "middle", 600)
    for f in range(0, frames + 1, 10):
        svg.text(x0 + f * sx, 240, f"{f * 20} ms", 9, TEXT, "middle", mono=True)
    svg.text(30, 268, "Red: an effect has voice 3 (sfx_active); dashed: a drum that "
             "play_row skips meanwhile. The next drum loads its instrument again.", 11)
    svg.text(30, 286, "Effects: a list of frames (control register, frequency high "
             "byte); flap 6 frames, point 16, crash 38.", 11)
    svg.save(os.path.join(out, "flappy-voices.svg"))


# --- levels -----------------------------------------------------------------------


def fig_levels(names, st, out):
    """The four stages side by side, and how the levels use them."""
    gaps, spaces, jumps, margins = (st["stage_gap"], st["stage_space"], st["stage_jump"],
                                    st["stage_margin"])
    rows = names["PLAY_ROWS"]
    c = 6                                       # pixels per character, figure scale
    svg = Svg(680, 460, "Difficulty stages and levels", crisp=True)
    svg.text(30, 30, "Difficulty: four stages, three levels", 15, INK, weight=500)
    svg.text(30, 48, "Each panel: two pipes in a row, at their closest and with the "
                     "largest jump between the gaps. Same scale for all.", 12)
    titles = ["stage 0", "stage 1", "stage 2", "stage 3"]
    subs = ["Training 0-49", "Training 50-99", "Normal; Training 100+", "Champion"]
    pw = 150
    for k in range(4):
        x0, y0 = 30 + k * 160, 90
        g, sp, j = gaps[k], spaces[k], min(jumps[k], rows - 4 - gaps[k])
        width_cols = 3 + sp + 3 + 2
        sx = (pw - 10) / (width_cols * 8)
        cw = 8 * sx
        svg.rect(x0, y0, pw - 10, rows * c, hexrgb(names["C_SKY"]))
        top1 = 2 + (rows - 4 - g - j) // 2 + j      # the first gap lower, the second higher
        top2 = top1 - j
        for pipe, (col, top) in enumerate(((1, top1), (1 + 3 + sp, top2))):
            x = x0 + col * cw
            svg.rect(x, y0, 3 * cw, top * c, hexrgb(names["C_GREEN"]))
            svg.rect(x, y0 + (top + g) * c, 3 * cw, (rows - top - g) * c,
                     hexrgb(names["C_GREEN"]))
            svg.rect(x - 0.5, y0 + (top - 1) * c, 3 * cw + 1, c, "#2C2C2A")
            svg.rect(x - 0.5, y0 + (top + g) * c, 3 * cw + 1, c, "#2C2C2A")
        # gap height
        gx = x0 + (1 + 3) * cw + 4
        svg.line(gx, y0 + top1 * c, gx, y0 + (top1 + g) * c, INK, 1)
        svg.text(gx + 4, y0 + (top1 + g / 2) * c + 4, f"{g * 8} px", 10, INK, weight=600)
        # spacing
        ya = y0 + rows * c + 12
        svg.line(x0 + 4 * cw, ya, x0 + (4 + sp) * cw, ya, INK, 1)
        svg.text(x0 + (4 + sp / 2) * cw, ya + 14, f"{sp} columns", 10, INK, "middle")
        # jump
        if jumps[k] < 15:
            jx = x0 + (1 + 3 + sp) * cw - 4
            svg.line(jx, y0 + top2 * c, jx, y0 + top1 * c, RED, 1.2)
            svg.text(jx - 4, y0 + (top2 - 1) * c, f"±{jumps[k]} rows", 10, RED, "end", 600)
        else:
            svg.text(x0 + (pw - 10) / 2, y0 + 12, "any jump", 10, RED, "middle", 600)
        svg.text(x0, ya + 36, titles[k], 13, INK, weight=500)
        svg.text(x0, ya + 52, subs[k], 11)
        svg.text(x0, ya + 68, f"hit box margin {margins[k]} px", 11)
    # the levels
    y = 330
    svg.text(30, y, "The levels", 14, INK, weight=500)
    ls = st["level_stage"]
    names_l = ["Training", "Normal", "Champion"]
    for k in range(3):
        yy = y + 22 + k * 30
        svg.text(30, yy + 15, names_l[k], 12, INK, weight=500)
        if k == 0:
            for s_, (a, b) in enumerate(((0, 49), (50, 99), (100, None))):
                x = 130 + s_ * 150
                svg.rect(x, yy, 144, 22, [GREEN_BG, ACCENT_BG, "#F6E7D2"][s_],
                         TEXT, 0.5, 4)
                lab = f"stage {s_}: {a}-{b} points" if b else f"stage {s_}: {a}+ points"
                svg.text(x + 72, yy + 15, lab, 11, INK, "middle")
                if s_:
                    svg.text(x - 3, yy + 15, "→", 12, RED, "middle", 600)
            svg.text(586, yy + 15, "jingle, flash", 10, RED)
        else:
            svg.rect(130, yy, 144, 22, ["#F6E7D2", "#F1EFE8"][k - 1], TEXT, 0.5, 4)
            svg.text(202, yy + 15, f"stage {ls[k]}, always", 11, INK, "middle")
    svg.text(30, y + 120, "Gravity, flap and speed are the same everywhere: only the "
             "pipes and the hit box change.", 11)
    svg.save(os.path.join(out, "flappy-levels.svg"))


# --- performance ----------------------------------------------------------------

PERF_COL = {"irq": "#888780", "scroll": ACCENT, "parallax": "#7F77DD", "game": GREEN,
            "sound": "#BA7517", "demo": "#D3D1C7"}
PERF_NAME = {"irq": "interrupt", "scroll": "scrolling", "parallax": "parallax",
             "game": "game", "sound": "music and effects", "demo": "demo pilot"}


def fig_performance(profile, out):
    """Where the CPU time goes, from tools/flappy/flappy_profile.py's summary."""
    p = profile["champion"]
    budget = p["frame_cycles"]
    svg = Svg(680, 610, "Where the 6502's time goes")
    svg.text(30, 30, "Where the 6502's time goes (Champion, measured)", 15, INK, weight=500)
    svg.text(30, 48, f"A PAL frame: {budget:,} cycles = 312 raster lines of 63. "
                     "Bars: the mean of each kind of frame while flying.", 12)
    x0, w = 200, 440
    sx = w / budget
    cats = [c for c in PERF_COL if c in p["share"]]
    rows = [("coarse", "coarse scroll", "1 frame in 4"),
            ("rotation", "skyline rotation", "2 frames in 4"),
            ("fine_music_row", "fine scroll + music row", "a few"),
            ("fine", "fine scroll only", "1 frame in 4")]
    rows = [r for r in rows if r[0] in p and p[r[0]]["total"]["mean"] > 0]
    y = 80
    for key, label, sub in rows:
        st = p[key]
        svg.text(30, y + 14, label, 12, INK, weight=500)
        svg.text(30, y + 29, sub, 11)
        svg.rect(x0, y, w, 30, "#FAFAF7", FAINT, 0.6, 3)
        x = x0
        for c in cats:
            v = st[c]["mean"]
            if v <= 0:
                continue
            svg.rect(x, y, max(v * sx, 1), 30, PERF_COL[c])
            x += v * sx
        tot = st["total"]["mean"]
        label = f"{tot:,}  ({100 * tot / budget:.0f} %)"
        if x + 120 < x0 + w:
            svg.text(x + 6, y + 19, label, 11, INK, "start", 600)
        else:                               # no room after the bar: inside it
            svg.text(x0 + st["scroll"]["mean"] * sx - 6, y + 19, label, 11, "#ffffff",
                     "end", 600)
        y += 48
    for v in range(0, budget + 1, 5000):
        svg.line(x0 + v * sx, y - 6, x0 + v * sx, y - 2, TEXT, 0.8)
        svg.text(x0 + v * sx, y + 10, f"{v:,}", 9, TEXT, "middle", mono=True)
    svg.line(x0 + w, 74, x0 + w, y - 2, RED, 1, "4 3")
    svg.text(x0 + w, 70, "one frame", 10, RED, "end")
    worst = p["worst"]
    svg.line(x0 + worst * sx, 74, x0 + worst * sx, y - 2, INK, 1, "2 2")
    svg.text(x0 + worst * sx - 4, 70, f"worst {worst:,} ({100 * worst / budget:.0f} %)", 10,
             INK, "end")
    # legend
    y += 30
    lx = 30
    for c in cats:
        svg.rect(lx, y, 12, 12, PERF_COL[c], rx=2)
        svg.text(lx + 17, y + 10, PERF_NAME[c], 11, INK)
        lx += 30 + len(PERF_NAME[c]) * 6.2
    # the CPU over a whole game
    y += 44
    share = p["share"]
    busy = sum(share.values())
    svg.text(30, y, f"Over a whole game: the CPU is busy {busy:.0f} % of the time", 14, INK,
             weight=500)
    y += 14
    x = 30
    W = 620
    for c in cats:
        v = share[c]
        svg.rect(x, y, W * v / 100, 30, PERF_COL[c])
        x += W * v / 100
    svg.rect(x, y, 30 + W - x, 30, "#F1EFE8", FAINT, 0.5)
    svg.text((x + 30 + W) / 2, y + 19, f"free: {100 - busy:.0f} %, the main loop waiting", 11,
             TEXT, "middle")
    svg.text(30, y + 48, f"scrolling {share['scroll']:.0f} %, parallax "
             f"{share.get('parallax', 0):.0f} %, game {share['game']:.0f} %, music and effects "
             f"{share['sound']:.1f} %, interrupt and demo pilot "
             f"{share['irq'] + share['demo']:.1f} %", 11, INK)
    # top routines
    y += 82
    svg.text(30, y, "The routines that take the most (share of all the cycles)", 14, INK,
             weight=500)
    top = p["routines"][:6]
    for k, (r, c, pct) in enumerate(top):
        yy = y + 16 + k * 22
        svg.text(30, yy + 12, r, 11, INK, mono=True)
        svg.rect(170, yy + 2, 4.4 * pct, 14,
                 PERF_COL[{"shift_playfield": "scroll", "next_column": "scroll",
                           "rotate_skyline": "parallax", "move_clouds": "parallax",
                           "band_column": "parallax", "autopilot": "demo",
                           "frame": "irq"}.get(r, "game")], rx=2)
        svg.text(176 + 4.4 * pct, yy + 13, f"{pct:.1f} %", 10, INK)
    svg.save(os.path.join(out, "flappy-performance.svg"))


# --- parallax ---------------------------------------------------------------------


def fig_parallax(names, sky, clouds, out):
    """The layers, their speeds, and frame by frame."""
    svg = Svg(680, 560, "Parallax: four layers, four speeds")
    svg.text(30, 30, "Parallax: four layers at four speeds", 15, INK, weight=500)
    svg.text(30, 48, "How far each layer moves in one second (50 frames), and how.", 12)
    layers = [
        ("pipes", "2 px per frame, 100 px/s", "fine scroll + coarse scroll", 100, names["C_GREEN"]),
        ("ground", "2 px per frame, 100 px/s", "fine scroll only: all columns alike", 100,
         names["C_YELLOW"]),
        ("skyline", "1 px per frame, 50 px/s", "its characters rotated back 2 px every "
         "other frame", 50, names["C_SHINE"]),
        ("clouds", "0.5 px per frame, 25 px/s", "sprites behind the characters, X - 1 "
         "every other frame", 25, names["C_WHITE"]),
    ]
    y = 74
    for name, speed, how, px, col in layers:
        svg.text(30, y + 14, name, 13, INK, weight=500)
        svg.text(30, y + 29, speed, 10)
        svg.rect(190, y + 4, 3 * px, 18, hexrgb(col), INK, 1, 3)
        svg.line(190 + 3 * px, y + 13, 186, y + 13, INK, 1.2, arrow="a")
        svg.text(190 + 3 * px + 8, y + 17, how, 10, TEXT)
        y += 44
    # frame by frame
    y += 16
    svg.text(30, y, "Frame by frame (SPEED = 2): the skyline is rotated on the frames "
                    "without a coarse scroll", 13, INK, weight=500)
    y += 16
    hdr = ["frame", "$D016", "coarse scroll", "pipes, ground", "skyline rotated",
           "skyline moves", "clouds move"]
    cw, x0 = 62, 150
    xs = 0
    for k, h in enumerate(hdr):
        yy = y + 14 + k * 24
        svg.text(30, yy + 14, h, 11, INK, weight=500 if k == 0 else None)
    for f in range(8):
        xs -= 2
        coarse = xs < 0
        if coarse:
            xs += 8
        rot = xs & 3 == 0
        vals = [str(f + 1), str(xs), "yes" if coarse else "", "−2", "+2" if rot else "",
                "0" if rot else "−2", "−1" if f % 2 else "0"]
        for k, v in enumerate(vals):
            yy = y + 14 + k * 24
            fill = "#ffffff"
            if k == 2 and coarse:
                fill = ACCENT_BG
            if k == 4 and rot:
                fill = GREEN_BG
            svg.rect(x0 + f * cw, yy, cw - 4, 20, fill, FAINT, 0.8, 3)
            svg.text(x0 + f * cw + (cw - 4) / 2, yy + 14, v, 11, INK, "middle",
                     600 if k == 0 else None, mono=k > 0)
    y += 14 + 7 * 24 + 18
    svg.text(30, y, "Over 4 frames: pipes −8 px, skyline −4 px, clouds −2 px. The "
             "rotations never fall on a coarse scroll frame,", 11)
    svg.text(30, y + 16, "so the slowest frame does not get slower: about 5,200 "
             "cycles for a rotation, 13,700 for a coarse scroll.", 11)
    # a cloud, next to its row, on a patch of sky
    cx, cy = 610, 196
    svg.rect(cx - 4, cy - 4, 24 * 2 + 8, 18 * 2 + 8, hexrgb(names["C_SKY"]), rx=4)
    for r in range(18):
        for b in range(24):
            byte = clouds[0][r * 3 + b // 8]
            if byte >> (7 - b % 8) & 1:
                svg.rect(cx + b * 2, cy + r * 2, 2.2, 2.2, "#ffffff")
    svg.save(os.path.join(out, "flappy-parallax.svg"))


def fig_skyline(names, sky, out):
    """The skyline tile, and how a line is rotated."""
    svg = Svg(680, 470, "The skyline tile and its rotation")
    svg.text(30, 30, "The skyline: 40 characters, rotated a pixel at a time", 15, INK,
             weight=500)
    svg.text(30, 48, "8 characters × 5 rows (screen rows 16-20), repeated every 8 "
                     "columns. Numbers: screen codes.", 12)
    colours = char_colours(names, names["C_PIPE"])
    pw, ph = 10, 5
    x0, y0 = 60, 70
    for br in range(5):
        for ch in range(8):
            draw_mc_char(svg, x0 + ch * 4 * pw, y0 + br * 8 * ph, sky[br * 8 + ch], colours,
                         pw, ph, grid=False)
            svg.rect(x0 + ch * 4 * pw, y0 + br * 8 * ph, 4 * pw, 8 * ph, "none", INK, 0.5,
                     extra=' stroke-dasharray="2 2"')
            svg.text(x0 + ch * 4 * pw + 2 * pw, y0 + br * 8 * ph + 8 * ph - 4,
                     names["CH_SKY0"] + br * 8 + ch, 9, INK, "middle", 600)
        svg.text(x0 - 8, y0 + br * 8 * ph + 4 * ph + 4, f"row {names['BAND_ROW'] + br}", 10,
                 TEXT, "end", mono=True)
    svg.rect(x0, y0, 32 * pw, 40 * ph, "none", INK, 1)
    tx = x0 + 32 * pw + 20
    for k, t in enumerate(["%01 white: buildings (and", "the pipes' shine, the grass)",
                           "%00 sky: the windows", "%10 green: the bushes",
                           "%11 black: their rim",
                           "", "The same colours as the pipes:",
                           "the colour RAM stays the same", "in every cell, as before."]):
        svg.text(tx, y0 + 14 + k * 16, t, 11, INK if k < 5 else TEXT)
    # one line, rotated
    y = y0 + 5 * 8 * ph + 40
    svg.text(30, y, "One line (row 19, line 6): 8 bytes = 32 multicolour pixels, rotated "
                    "right by one pixel", 13, INK, weight=500)
    line = 6                                        # row 19 (band row 3), line 6
    data = [sky[3 * 8 + ch][line] for ch in range(8)]
    pix = []
    for b in data:
        pix += mc_pixels(b)
    rot = pix[-1:] + pix[:-1]
    cw = 18
    for k, (lab, px) in enumerate((("before", pix), ("after", rot))):
        yy = y + 16 + k * 56
        svg.text(30, yy + 15, lab, 11, INK, weight=500)
        for i, v in enumerate(px):
            svg.rect(80 + i * cw, yy, cw, 22, hexrgb(colours[v]), "#888780", 0.6)
        for ch in range(9):
            svg.line(80 + ch * 4 * cw, yy - 3, 80 + ch * 4 * cw, yy + 25, INK, 1)
        if k == 0:
            for ch in range(8):
                svg.text(80 + ch * 4 * cw + 2 * cw, yy - 6, f"char {ch}", 9, TEXT, "middle")
    yy = y + 16
    svg.path(f"M{80 + 31.5 * cw} {yy + 24} C{80 + 31.5 * cw} {yy + 44} {80 + 0.5 * cw} "
             f"{yy + 36} {80 + 0.5 * cw} {yy + 54}", RED, 1.4, arrow="r")
    svg.text(80 + 16 * cw, yy + 46, "the pixel that falls off the right comes back on the "
             "left", 10, RED, "middle")
    y = y + 16 + 2 * 56 + 6
    svg.text(30, y, "lda char7,x / lsr / ror char0,x / ror char1,x ... ror char7,x   "
             "twice per line, x = line 0-7, for each of the 5 rows", 10, INK, mono=True)
    svg.text(30, y + 18, "5 rows × 8 lines × 2 × (6 + 8 × 7) cycles + loops: about 5,200 "
             "cycles, every other frame.", 11)
    svg.save(os.path.join(out, "flappy-skyline.svg"))


# --- main -------------------------------------------------------------------------


# --- memory ----------------------------------------------------------------------

MEM_COL = {"header": "#888780", "game": ACCENT, "player": "#7F77DD", "music": "#BA7517",
           "effects": "#EF9F27", "scenery": GREEN, "logo": "#D4537E", "graphics": "#1D9E75",
           "texts": "#5DCAA5", "tables": "#9FE1CB"}
RAM_COL = {"system": "#888780", "file": None, "built": "#EF9F27", "rom": "#D3D1C7",
           "io": "#B4B2A9", "free": "#ffffff"}


def fig_memory(mem, out):
    """The file part by part, and the 64 KB while the game runs."""
    size = mem["file_size"]
    svg = Svg(680, 575, "Flappy's memory")
    svg.text(30, 30, f"The file: build/flappy.prg, {size:,} bytes "
                     f"({mem['blocks']} blocks on a 1541 disk)", 15, INK, weight=500)
    x0, w, y = 30, 620, 50
    sx = w / size
    x = x0
    for p in mem["parts"]:
        svg.rect(x, y, p["bytes"] * sx, 34, MEM_COL[p["key"]], "#ffffff", 0.8)
        x += p["bytes"] * sx
    code = sum(p["bytes"] for p in mem["parts"] if p["group"] == "code")
    data = sum(p["bytes"] for p in mem["parts"] if p["group"] == "data")
    xc = x0 + mem["parts"][0]["bytes"] * sx
    for lo, n, label in ((xc, code, "code"), (xc + code * sx, data, "data")):
        svg.path(f"M{lo + 1:g} {y + 42}v5H{lo + n * sx - 1:g}v-5", TEXT, 0.8)
        svg.text(lo + n * sx / 2, y + 62, f"{label}: {n:,} bytes ({100 * n / size:.0f} %)",
                 12, INK, "middle", 500)
    # legend, two columns
    y = 135
    for i, p in enumerate(mem["parts"]):
        cx, cy = 30 + 320 * (i % 2), y + 20 * (i // 2)
        svg.rect(cx, cy - 10, 12, 12, MEM_COL[p["key"]], rx=2)
        svg.text(cx + 18, cy, p["label"], 11.5)
        svg.text(cx + 300, cy, f"{p['bytes']:,}", 11.5, INK, "end", mono=True)

    # the 64 KB, one square per KB
    y0 = 255
    svg.text(30, y0, "While it runs: the 64 KB, one square per KB", 15, INK, weight=500)
    svg.text(30, y0 + 18, f"The game uses {mem['used']:,} bytes ({100 * mem['used'] / 65536:.0f} %); "
                          f"{mem['free_total']:,} bytes of RAM are still free.", 12)
    regs = [(r["start"], r["end"], r["kind"], r["name"]) for r in mem["ram"]]
    regs += [(f["start"], f["end"], "free", "free") for f in mem["free"]]
    filecol = {"BASIC line": "#888780", "code": ACCENT, "data": GREEN}
    cell, gx, gy = 36, 88, y0 + 36
    for k in range(64):
        cx, cy = gx + (k % 16) * cell, gy + (k // 16) * (cell + 6)
        lo, hi = k * 1024, (k + 1) * 1024
        svg.rect(cx, cy, cell - 2, cell, "#ffffff")
        for s, e, kind, name in regs:
            a, b = max(s, lo), min(e, hi)
            if a >= b:
                continue
            col = filecol[name] if kind == "file" else RAM_COL[kind]
            svg.rect(cx + (a - lo) / 1024 * (cell - 2), cy, (b - a) / 1024 * (cell - 2), cell,
                     col)
        svg.rect(cx, cy, cell - 2, cell, "none", FAINT, 0.6)
        if k % 16 == 0:
            svg.text(gx - 8, cy + cell / 2 + 4, f"${lo:04X}", 11, TEXT, "end", mono=True)
    leg = [("#888780", "system: zero page, stack, KERNAL work area"),
           (ACCENT, "code (from the file)"), (GREEN, "data (from the file)"),
           ("#EF9F27", "built at start: screen, variables, sprites, charset"),
           ("#ffffff", "free RAM"),
           ("#D3D1C7", "BASIC and KERNAL ROM (RAM underneath, unused)"),
           ("#B4B2A9", "I/O: VIC-II, SID, colour RAM, CIA")]
    y = gy + 4 * (cell + 6) + 16
    for i, (col, label) in enumerate(leg):
        cx, cy = 30 + 320 * (i % 2), y + 20 * (i // 2)
        svg.rect(cx, cy - 10, 12, 12, col, FAINT, 0.6, 2)
        svg.text(cx + 18, cy, label, 11.5)
    svg.save(os.path.join(out, "flappy-memory.svg"))


def fig_phone(out):
    """A smartphone, as a C64 would draw it: multicolour pixels, 16 colours."""
    W, H = 22, 90                       # multicolour pixels: 2 hires pixels wide
    BLACK, WHITE, CYAN, GREEN, BLUE, YELLOW, ORANGE = 0, 1, 3, 5, 6, 7, 8
    DGREY, GREY, LBLUE = 11, 12, 14
    px = [[None] * W for _ in range(H)]

    def fill(x0, y0, x1, y1, c):        # inclusive
        for yy in range(y0, y1 + 1):
            for xx in range(x0, x1 + 1):
                if 0 <= xx < W and 0 <= yy < H:
                    px[yy][xx] = c

    # body: dark grey, black outline, the corners cut
    fill(0, 0, W - 1, H - 1, BLACK)
    fill(1, 1, W - 2, H - 2, DGREY)
    for (x, y) in ((0, 0), (1, 0), (0, 1), (W - 1, 0), (W - 2, 0), (W - 1, 1),
                   (0, H - 1), (1, H - 1), (0, H - 2),
                   (W - 1, H - 1), (W - 2, H - 1), (W - 1, H - 2)):
        px[y][x] = None
    for (x, y) in ((1, 1), (W - 2, 1), (1, H - 2), (W - 2, H - 2)):
        px[y][x] = BLACK
    fill(2, 2, 2, 8, GREY)                          # a glint on the edge
    fill(8, 6, 13, 7, BLACK)                        # speaker
    fill(5, 6, 5, 7, BLACK)                         # camera
    # the screen: our game, of course
    sx0, sy0, sx1, sy1 = 2, 12, W - 3, 75
    fill(sx0, sy0, sx1, sy1, CYAN)
    fill(sx0, sy1 - 7, sx1, sy1 - 7, GREEN)         # grass
    fill(sx0, sy1 - 6, sx1, sy1, YELLOW)            # sand
    fill(sx0, sy1 - 5, sx1, sy1 - 5, ORANGE)
    # skyline
    for x, h in ((2, 7), (3, 7), (4, 10), (5, 10), (6, 5), (7, 12), (8, 12), (9, 8),
                 (10, 8), (11, 6), (16, 9), (17, 9), (18, 4)):
        fill(x, sy1 - 7 - h, x, sy1 - 8, WHITE)
    # a cloud
    fill(3, 23, 7, 24, WHITE)
    fill(4, 22, 6, 22, WHITE)
    # pipes, top and bottom, with their lips
    px0, px1 = 13, 16
    fill(px0, sy0, px1, 31, GREEN)
    fill(px0 - 1, 29, px1 + 1, 32, GREEN)
    fill(px0 - 1, 32, px1 + 1, 32, BLACK)
    fill(px0 - 1, 47, px1 + 1, 50, GREEN)
    fill(px0 - 1, 47, px1 + 1, 47, BLACK)
    fill(px0, 50, px1, sy1 - 8, GREEN)
    fill(px0, sy0, px0, 28, WHITE)
    fill(px0, 51, px0, sy1 - 8, WHITE)
    fill(px1 + 1, sy0, px1 + 1, 28, BLACK)
    fill(px1 + 1, 51, px1 + 1, sy1 - 8, BLACK)
    # the bird
    for y, (a, b) in zip(range(37, 44), ((6, 8), (5, 9), (4, 9), (4, 9), (4, 9), (5, 8),
                                         (6, 7))):
        fill(a, y, b, y, YELLOW)
    fill(8, 38, 9, 39, WHITE)                       # eye
    fill(9, 39, 9, 39, BLACK)
    fill(10, 40, 11, 41, ORANGE)                    # beak
    fill(9, 41, 9, 41, ORANGE)
    fill(4, 40, 6, 41, WHITE)                       # wing
    # score
    for y, (a, b) in zip(range(14, 19), ((9, 11), (11, 11), (10, 11), (11, 11), (9, 11))):
        fill(a, y, b, y, WHITE)
    # home button
    fill(9, 79, 12, 79, GREY)
    fill(9, 85, 12, 85, GREY)
    fill(8, 80, 8, 84, GREY)
    fill(13, 80, 13, 84, GREY)

    sc = 3                                          # one hires pixel = 3 x 3
    border, bw = LBLUE, 24
    pw, ph = 2 * sc, sc
    iw = 2 * W * sc + 2 * 60
    ih = H * ph + 40 + 44
    svg = Svg(iw + 2 * bw, ih + 2 * bw, "A smartphone, as a C64 would draw it", crisp=True)
    svg.rect(0, 0, iw + 2 * bw, ih + 2 * bw, hexrgb(border))
    svg.rect(bw, bw, iw, ih, hexrgb(BLUE))
    ox, oy = bw + 60, bw + 24
    for yy in range(H):
        for xx in range(W):
            if px[yy][xx] is not None:
                svg.rect(ox + xx * pw, oy + yy * ph, pw, ph, hexrgb(px[yy][xx]))
    ty = oy + H * ph + 30
    svg.text(bw + 8, ty, "READY.", 16, hexrgb(LBLUE), mono=True, weight=700)
    svg.rect(bw + 8, ty + 8, 10, 14, hexrgb(LBLUE))
    svg.save(os.path.join(out, "flappy-phone.svg"))


# --- the title logo ----------------------------------------------------------------

def read_logo(src_dir, names):
    """logo.s: the picture in its comment (. G K); flappy.s: the stripes' lines
    and colours (rainbow, as on the first step of the cycling)."""
    art = []
    for line in open(os.path.join(src_dir, "logo.s"), encoding="utf-8"):
        m = re.match(r"^;   ([.GK]{20,})\s*$", line)
        if m:
            art.append(m.group(1))
    tables = {}
    lines = open(os.path.join(src_dir, "flappy.s"), encoding="utf-8").read().splitlines()
    for label in ("stripe_line:", "rainbow:"):
        i = lines.index(label) + 1
        vals = []
        while lines[i].strip().startswith(".byte"):
            vals += [ca65_value(v, names)
                     for v in lines[i].partition(";")[0].strip()[5:].split(",")]
            i += 1
        tables[label[:-1]] = vals
    rainbow = tables["rainbow"]               # colour cycling, at its first step:
    return art, tables["stripe_line"][:-1], rainbow[1:6] + [names["C_GREEN"]]


def fig_logo(names, logo, out):
    art, lines, cols = logo
    top = names["LOGO_TOP"]
    first = names["C_GREEN"]                  # $D023 before the first interrupt
    colour_at = []                            # $D023 on each line of the logo
    c, k = first, 0
    for y in range(len(art)):
        while k < len(lines) and top + y >= lines[k] + 1:
            c = cols[k]
            k += 1
        colour_at.append(c)
    svg = Svg(680, 500, "The title logo: one colour register, six stripes", crisp=True)
    svg.text(30, 30, "The title logo: one colour register, six stripes", 15, INK, weight=500)
    svg.text(30, 48, "The letters are %10 pixels, all drawn in the colour of $D023; an interrupt "
                     "on the line before each stripe changes it.", 12)
    svg.text(30, 64, f"Every {names['CYCLE_FRAMES']} frames the colours move down a stripe "
                     "(colour cycling): here, the first of the six steps.", 12)
    px, py = 5, 3                             # one multicolour pixel: 2 hires wide
    x0, y0 = 30, 85
    w = len(art[0])
    svg.rect(x0 - 4, y0 - 6, w * px + 8, len(art) * py + 12, hexrgb(names["C_SKY"]))
    for y, row in enumerate(art):
        x = 0
        while x < w:                          # runs of the same pixel, fewer rects
            ch = row[x]
            n = 1
            while x + n < w and row[x + n] == ch:
                n += 1
            if ch != ".":
                col = hexrgb(0) if ch == "K" else hexrgb(colour_at[y])
                svg.rect(x0 + x * px, y0 + y * py, n * px, py, col)
            x += n
    # labels: raster line of each stripe
    xl = x0 + w * px + 18
    names_c = {names["C_GREEN"]: "green", names["C_YELLOW"]: "yellow",
               names["C_ORANGE"]: "orange", names["C_RED"]: "red",
               names["C_PURPLE"]: "purple", names["C_BLUE"]: "blue"}
    starts = [(top, first, None)] + [(ln + 1, cl, ln) for ln, cl in zip(lines, cols)]
    for i, (line, cl, irq) in enumerate(starts):
        if line - top >= len(art):
            continue
        yy = y0 + (line - top) * py
        svg.line(x0 - 4, yy, xl - 4, yy, TEXT, 0.5, dash="2 2")
        svg.rect(xl, yy - 1, 10, 10, hexrgb(cl), INK, 0.5)
        txt = f"line {line}: {names_c.get(cl, cl)}"
        txt += f", irq {irq}" if irq else ""
        svg.text(xl + 16, yy + 8, txt, 11, mono=True)
    yy = y0 + len(art) * py
    end = lines[-1]
    svg.text(xl + 16, yy + 8, f"irq {end}: green again", 11, mono=True)
    svg.text(xl + 16, yy + 22, "(the grass); then 250", 11, mono=True)

    # one raster line: when the store happens
    ty = 260
    svg.text(30, ty, "When the colour changes: the line before a stripe, and the start of the next",
             13, INK, weight=500)
    cyc = 7.6                                 # pixels per cycle
    bx, by, bh = 30, ty + 30, 26
    def zone(c0, c1, row, fill, label=None, ink=INK):
        svg.rect(bx + c0 * cyc, by + row * (bh + 44), (c1 - c0) * cyc, bh, fill, "#ffffff", 0.8)
        if label:
            svg.text(bx + (c0 + c1) / 2 * cyc, by + row * (bh + 44) + bh / 2 + 4, label, 10,
                     ink, "middle")
    for row, name in ((0, "line before"), (1, "stripe line")):
        zone(0, 16, row, "#D3D1C7", "border")
        zone(16, 26, row, hexrgb(names["C_SKY"]))
        zone(26, 46, row, "#7F77DD", "logo, columns 10-29", "#ffffff")
        zone(46, 56, row, hexrgb(names["C_SKY"]))
        zone(56, 63, row, "#D3D1C7", "border")
        svg.text(bx + 63 * cyc + 8, by + row * (bh + 44) + bh / 2 + 4, name, 11)
    for cyc_mark in (0, 16, 56, 63):
        svg.text(bx + cyc_mark * cyc, by - 6, str(cyc_mark), 10, TEXT, "middle", mono=True)
    svg.text(bx - 2, by - 18, "cycle", 10, TEXT)
    # the interrupt's way, on the line before
    ay = by + bh + 8
    steps = [(0, 4, "instr."), (4, 11, "IRQ"), (11, 40, "KERNAL entry"),
             (40, 58, "logo_irq")]
    for a, b, lab in steps:
        svg.path(f"M{bx + a * cyc + 1} {ay}h{(b - a) * cyc - 2}", ACCENT, 2)
        svg.text(bx + (a + b) / 2 * cyc, ay + 14, lab.split("\n")[0], 9.5, ACCENT, "middle")
    svg.path(f"M{bx + 58 * cyc} {ay + 18}V{by + bh + 2}", INK, 1.2, arrow="a")
    svg.text(bx + 58 * cyc + 6, ay + 28, "sta $D023", 10, INK, "start", 600, mono=True)
    # the safe window
    wx0 = bx + 54 * cyc
    svg.rect(wx0, by - 4, bx + 63 * cyc - wx0, bh + 8, "none", GREEN, 2, 3)
    svg.rect(bx, by + bh + 44 - 4, 26 * cyc, bh + 8, "none", GREEN, 2, 3)
    svg.text(bx, by + 2 * (bh + 44) + 8,
             "Green frames: where the store to $D023 may fall without a visible step in the "
             "logo.", 11)
    svg.text(bx, by + 2 * (bh + 44) + 26,
             "It lands near cycle 60: a few cycles more or less (the instruction the interrupt "
             "waits for, sprite", 11)
    svg.text(bx, by + 2 * (bh + 44) + 42,
             "DMA for the clouds) only move it within the frames. The lines before a stripe are "
             "never bad lines.", 11)
    svg.save(os.path.join(out, "flappy-logo.svg"))


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.dirname(os.path.dirname(here))       # tools/flappy -> the repository
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("source", nargs="?", default=os.path.join(root, "apps/flappy/flappy.s"))
    ap.add_argument("-o", "--out", default=os.path.join(root, "docs/images"))
    args = ap.parse_args()
    names, chars, frames = read_source(args.source)
    # The pipes, the collision and the flight figures show the Champion stage
    # (the hardest, the game as it was before the levels).
    stages = read_stages(args.source)
    top = stages["level_stage"][-1]
    names["GAP_ROWS"] = stages["stage_gap"][top]
    names["PIPE_SPACE"] = stages["stage_space"][top]
    names["GAP_MAX"] = names["PLAY_ROWS"] - 2 - names["GAP_ROWS"]
    m = stages["stage_margin"][top]
    names.update(HIT_X0=m, HIT_X1=23 - m, HIT_Y0=m, HIT_Y1=17 - m)
    font = read_font(args.source)
    insts, songs, patterns = read_songs(os.path.join(os.path.dirname(args.source),
                                                     "songs.s"))
    os.makedirs(args.out, exist_ok=True)
    prof_path = os.path.join(args.out, "flappy-profile.json")
    profile = json.load(open(prof_path)) if os.path.exists(prof_path) else None
    fig_structure(names, args.out)
    fig_states(names, args.out)
    fig_screen(names, args.out)
    fig_charset(names, chars, args.out)
    fig_pipe(names, chars, args.out)
    fig_sprite(names, frames, args.out)
    fig_collision(names, frames, chars, args.out)
    fig_score(names, font, args.out)
    fig_pianoroll(songs, patterns, insts, args.out)
    fig_song(songs, patterns, args.out)
    fig_adsr(insts, args.out)
    fig_voices(args.out)
    fig_levels(names, stages, args.out)
    sky, clouds = read_scenery(os.path.join(os.path.dirname(args.source), "scenery.s"))
    fig_parallax(names, sky, clouds, args.out)
    fig_skyline(names, sky, args.out)
    if profile:
        fig_performance(profile, args.out)
    else:
        print("no", prof_path, "(make flappy-profile): performance figure skipped")
    mem_path = os.path.join(args.out, "flappy-memory.json")
    if os.path.exists(mem_path):
        fig_memory(json.load(open(mem_path)), args.out)
    else:
        print("no", mem_path, "(make flappy-memory): memory figure skipped")
    fig_phone(args.out)
    fig_logo(names, read_logo(os.path.dirname(args.source), names), args.out)
    fig_flight(names, args.out)
    fig_fine_scroll(names, chars, args.out)
    fig_coarse_scroll(names, chars, args.out)
    done, beam, total = fig_beam_race(names, args.out)
    fig_frame_budget(names, total, args.out, profile)
    print(f"coarse scroll: {total} cycles; row 0 ready {beam[0] - done[0]:.0f} lines "
          f"ahead, row {len(done) - 1} {beam[-1] - done[-1]:.0f} lines ahead")


if __name__ == "__main__":
    main()
