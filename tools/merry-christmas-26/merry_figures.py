#!/usr/bin/env python3
"""Draw the figures of docs/merry-christmas-26.md as SVG files.

    python3 tools/merry-christmas-26/merry_figures.py [-o docs/images]
    make merry-figures

The pictures are drawn from the demo's own data: the snow, the sprites, the
houses and the gifts come from scene.py, the medley from compose.py; the
style (and the C64 palette) from Flappy's figures. Only the Python standard
library is needed.
"""

import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "flappy"))
import compose                      # noqa: E402
import scene                        # noqa: E402
from flappy_figures import (Svg, hexrgb, INK, TEXT, FAINT, ACCENT,  # noqa: E402
                            ACCENT_BG, GREEN, GREEN_BG, GREY_BG, RED, MONO)

BG, WHITE_, GREY_ = 14, 1, 11       # $D021, $D022, $D023 of the scene


def mc_colour(v, cell):
    return {0: BG, 1: WHITE_, 2: GREY_, 3: cell}[v]


# --- 1. one frame: the two raster interrupts -----------------------------------
def fig_frame(out):
    s = Svg(680, 430, "One frame of merry-christmas-26: two raster interrupts")
    s.text(30, 30, "One frame, two raster interrupts", 15, INK, weight=500)
    s.text(30, 48, "The beam draws the picture from top to bottom, 50 times a second.",
           12, TEXT)
    x0, y0, k = 60, 70, 1.1             # screen picture: raster line -> y
    def Y(line):
        return y0 + (line - 30) * k
    # the picture, as a small screen
    s.rect(x0, Y(30), 180, Y(290) - Y(30), hexrgb(6))
    s.rect(x0 + 14, Y(51), 152, Y(243) - Y(51), hexrgb(14))
    s.rect(x0 + 14, Y(51 + 80), 152, Y(51 + 120) - Y(51 + 80), hexrgb(6))
    s.rect(x0 + 14, Y(51 + 120), 152, Y(243) - Y(51 + 120), hexrgb(1))
    s.rect(x0 + 18, Y(243), 144, 8 * k, hexrgb(6), "#ffffff", 0.8)
    s.text(x0 + 90, Y(90), "sky, snow, sleigh", 11, "#ffffff", "middle")
    s.text(x0 + 90, Y(155), "sea", 11, "#ffffff", "middle")
    s.text(x0 + 90, Y(205), "village", 11, INK, "middle")
    s.text(x0 - 8, Y(51) + 4, "51", 10, TEXT, "end", mono=True)
    s.text(x0 - 8, Y(243) + 4, "243", 10, TEXT, "end", mono=True)
    s.text(x0 - 8, Y(251) + 8, "251", 10, TEXT, "end", mono=True)
    # the interrupts
    for line, colour in ((241, RED), (251, ACCENT)):
        s.line(x0 - 4, Y(line), x0 + 230, Y(line), colour, 1.4, dash="4 3")
    bx = 300
    s.line(x0 + 230, Y(241), bx - 4, 112, RED, 1.2, arrow="r")
    s.rect(bx, 80, 350, 92, "#FDEDEC", RED, rx=8)
    s.text(bx + 14, 102, "line 241: irq_split", 14, "#7B241C", weight=500)
    for k2, t in enumerate(("the scroller's band starts two lines later:",
                            "background dark blue, 38 columns,",
                            "the scroller's fine scroll in $D016")):
        s.text(bx + 14, 122 + 16 * k2, t, 12, TEXT)
    s.line(x0 + 230, Y(251), bx - 4, 236, ACCENT, 1.2, arrow="a")
    s.rect(bx, 196, 350, 210, ACCENT_BG, ACCENT, rx=8)
    s.text(bx + 14, 218, "line 251: irq_frame", 14, "#3C3489", weight=500)
    s.text(bx + 14, 238, "the scene's colours again, then the frame's work:", 12, TEXT)
    jobs = (("music_tick", "a row of the medley, every few frames"),
            ("snow_tick", "roll the snow characters"),
            ("sleigh_tick", "move the sleigh, choose its sprites"),
            ("gift_tick", "drop the gift, let it fall and bounce"),
            ("flakes_tick", "the three big flakes"),
            ("scroller_tick", "the text and its colours"),
            ("star_tick", "the star of the tree twinkles"))
    for k2, (name, what) in enumerate(jobs):
        s.text(bx + 14, 262 + 20 * k2, name, 12, INK, mono=True)
        s.text(bx + 124, 262 + 20 * k2, what, 12, TEXT)
    s.text(30, 420, "Everything happens below the picture: the beam never sees a sprite "
           "or a character change while it draws it.", 11, TEXT)
    s.save(os.path.join(out, "merry-frame.svg"))


# --- 2. memory -----------------------------------------------------------------
def fig_memory(out):
    s = Svg(680, 300, "The 64 KB of merry-christmas-26")
    s.text(30, 30, "Memory: the VIC-II looks at bank 3", 15, INK, weight=500)
    s.text(30, 48, "so the RAM from $0801 is all the program's.", 12, TEXT)
    x0, w, y, h = 30, 620, 90, 46
    def X(a):
        return x0 + a / 0x10000 * w
    parts = [(0x0000, 0x0801, GREY_BG, "", ""),
             (0x0801, 0x3F00, GREEN_BG, "program", "code, music, scene"),
             (0x3F00, 0xA000, "#ffffff", "free", ""),
             (0xA000, 0xC000, GREY_BG, "BASIC", ""),
             (0xC000, 0xC400, ACCENT_BG, "", ""),
             (0xC400, 0xC800, "#ffffff", "", ""),
             (0xC800, 0xD000, ACCENT_BG, "", ""),
             (0xD000, 0xE000, GREY_BG, "I/O", ""),
             (0xE000, 0xE9C0, ACCENT_BG, "", ""),
             (0xE9C0, 0x10000, GREY_BG, "KERNAL", "")]
    for a, b, fill, name, sub in parts:
        s.rect(X(a), y, X(b) - X(a), h, fill, TEXT, 0.6)
        if name:
            s.text((X(a) + X(b)) / 2, y + (20 if sub else 28), name, 12, INK, "middle", 500)
        if sub:
            s.text((X(a) + X(b)) / 2, y + 36, sub, 11, TEXT, "middle")
    for a in (0x0801, 0xC000, 0xD000, 0x10000):
        s.text(X(a), y + h + 16, "$%04X" % a if a < 0x10000 else "$FFFF", 10, TEXT,
               "middle", mono=True)
    # bank 3 bracket
    s.path("M%g %g V%g H%g V%g" % (X(0xC000), y - 6, y - 16, X(0x10000), y - 6),
           ACCENT, 1)
    s.text((X(0xC000) + X(0x10000)) / 2, y - 22, "VIC-II bank 3", 12, ACCENT, "middle", 500)
    # details
    details = [
        (0xC200, "$C000 screen", "1000 characters and the sprite pointers"),
        (0xCC00, "$C800 charset", "0-63 the ROM's letters, 64-95 snow, 96-255 the scene"),
        (0xE400, "$E000 sprites", "39 drawings, in the RAM under the KERNAL"),
    ]
    for k, (a, title, sub) in enumerate(details):
        ty = 196 + 34 * k
        s.line(X(a), y + h, X(a), ty + 5, ACCENT, 0.8, dash="3 2")
        s.line(X(a), ty + 5, 30, ty + 5, ACCENT, 0.8, dash="3 2")
        s.text(30, ty - 8, title, 12, INK, mono=True)
        s.text(166, ty - 8, sub, 12, TEXT)
    s.text(30, 290, "The VIC-II sees the RAM under the KERNAL ROM, and the CPU always "
           "writes to the RAM: sprites can live there.", 11, TEXT)
    s.save(os.path.join(out, "merry-memory.svg"))


# --- 3. the cell's colours ----------------------------------------------------------
def fig_cell(out):
    s = Svg(680, 280, "Multicolour characters: four colours per cell, one of them free",
            crisp=True)
    s.text(30, 30, "A multicolour cell: 4 x 8 double-wide pixels, 4 colours", 15, INK,
           weight=500)
    s.text(30, 48, "Three colours are shared by the whole screen; only %11 comes from the "
           "cell's colour RAM.", 12, TEXT)
    rows = [("%00", "$D021", BG, "sky, windows, baubles"),
            ("%01", "$D022", WHITE_, "snow"),
            ("%10", "$D023", GREY_, "roofs, doors, outlines"),
            ("%11", "colour RAM", None, "walls, sea, tree: one per cell")]
    for k, (bits, reg, colour, what) in enumerate(rows):
        y = 80 + 34 * k
        if colour is None:
            for j, c in enumerate((2, 6, 5, 7)):
                s.rect(30 + j * 7, y, 7, 22, hexrgb(c), TEXT, 0.4)
        else:
            s.rect(30, y, 28, 22, hexrgb(colour), TEXT, 1)
        s.text(70, y + 16, bits, 12, INK, mono=True)
        s.text(112, y + 16, reg, 12, INK, mono=True)
        s.text(206, y + 16, what, 12, TEXT)
    # the problem: the tree over the sea
    px = 8
    def cell(x0, y0, pixels, cellcol, title):
        for j in range(8):
            for i in range(4):
                v = pixels[j][i]
                s.rect(x0 + i * 2 * px, y0 + j * px, 2 * px, px,
                       hexrgb(mc_colour(v, cellcol)))
        s.rect(x0, y0, 8 * px, 8 * px, "none", TEXT, 0.8)
        s.text(x0 + 4 * px, y0 + 8 * px + 16, title, 11, TEXT, "middle")
    tree = ["..g.", ".gg.", ".gg.", "gggg", ".gg.", "gggg", "gggg", "gggg"]
    pix = [[3 if ch == "g" else 0 for ch in line] for line in tree]
    sea = [[3 if ch == "g" else 3 for ch in line] for line in tree]
    x = 440
    s.text(x, 80, "A tree on the sea?", 13, INK, weight=500)
    cell(x, 96, [[3] * 4] * 8, 6, "sea: %11 blue")
    cell(x + 100, 96, pix, 5, "tree: %11 green")
    s.text(x, 210, "In one cell %11 is blue or green,", 12, TEXT)
    s.text(x, 226, "never both: around the tree the sea", 12, TEXT)
    s.text(x, 242, "becomes %00, light blue. So the tree", 12, TEXT)
    s.text(x, 258, "and the snowman stand on the snow.", 12, TEXT)
    s.save(os.path.join(out, "merry-cell.svg"))


# --- 4. the falling snow ----------------------------------------------------------
def fig_snow(out):
    s = Svg(680, 400, "Falling snow: rolling 32 bytes of the charset", crisp=True)
    s.text(30, 30, "Falling snow: a column is 4 characters, i.e. 32 bytes", 15, INK,
           weight=500)
    s.text(30, 48, "Roll the 32 bytes down by one and every flake of the column falls a "
           "pixel.", 12, TEXT)
    kind = 2
    data = scene.snow[kind * 32:(kind + 1) * 32]
    base = scene.SNOW_BASE + kind * 4
    # left: a column of the screen, the same 4 characters again and again
    x0, y0, ch = 80, 80, 30
    s.text(x0 + ch / 2, y0 - 8, "screen", 11, TEXT, "middle")
    for r in range(8):
        y = y0 + r * ch
        s.rect(x0, y, ch, ch, ACCENT_BG if r % 4 == 0 else "#ffffff", ACCENT, 0.6)
        s.text(x0 + ch / 2, y + ch / 2 + 4, str(base + r % 4), 11, INK, "middle", mono=True)
        s.text(x0 - 6, y + ch / 2 + 4, "row %d" % r, 10, TEXT, "end")
    # middle and right: the 32 bytes before and after a roll
    def strip(x, rows, title, highlight):
        p = 7
        s.text(x + 4 * p, y0 - 8, title, 11, TEXT, "middle")
        for j, b in enumerate(rows):
            for i in range(8):
                on = b >> (7 - i) & 1
                s.rect(x + i * p, y0 + j * p, p, p, hexrgb(1 if on else 14))
            if j % 8 == 0:
                s.line(x - 3, y0 + j * p, x + 8 * p + 3, y0 + j * p, ACCENT, 0.8)
                s.text(x + 8 * p + 8, y0 + j * p + 12, "char %d" % (base + j // 8), 10,
                       ACCENT)
        s.rect(x, y0, 8 * p, 32 * p, "none", TEXT, 0.6)
        if highlight:
            s.rect(x - 1, y0 - 1, 8 * p + 2, p + 2, "none", RED, 1.2)
    rolled = [data[31]] + data[:31]
    strip(220, data, "the 32 bytes", False)
    strip(420, rolled, "one roll later", True)
    s.path("M%g %g C %g %g, %g %g, %g %g" % (220 + 56, 80 + 31 * 7 + 3, 360, 340, 360, 60,
                                            420 - 2, 80 + 3), RED, 1, arrow="r")
    s.text(372, 350, "the last byte comes back on top", 11, RED, "middle")
    s.text(30, 388, "8 kinds of column (sky and sea, near and far): "
           "256 bytes, rolled every 2 or 4 frames.", 11, TEXT)
    s.save(os.path.join(out, "merry-snow.svg"))


# --- 5. the sleigh at three depths --------------------------------------------------
def sprite_pixels(data, mc, colours):
    """[(x, y, colour)] of a sprite, in single pixels."""
    out = []
    for r in range(21):
        bits = data[3 * r] << 16 | data[3 * r + 1] << 8 | data[3 * r + 2]
        for i in range(24):
            if mc:
                v = bits >> (22 - (i & ~1)) & 3
                c = colours[v]
            else:
                c = colours[2] if bits >> (23 - i) & 1 else None
            if c is not None:
                out.append((i, r, c))
    return out


def fig_depths(out):
    s = Svg(680, 455, "The sleigh at three depths", crisp=True)
    s.text(30, 30, "The sleigh at three depths: size and speed give the distance", 15,
           INK, weight=500)
    s.text(30, 48, "Each crossing it turns round off the screen and comes back at the "
           "next depth.", 12, TEXT)
    names = ("far", "middle", "near")
    speeds = ("½ pixel a frame", "1 pixel a frame", "2 pixels a frame")
    sprites = ("3 sprites, half-size drawings", "3 sprites", "8 sprites, a big drawing")
    data = dict(scene.SPRITES)
    order = [n for n, _ in scene.SPRITES]
    y = 80
    p = 1.5
    for d, depth in enumerate(scene.DEPTHS):
        s.text(30, y + 14, names[d], 14, INK, weight=500)
        s.text(30, y + 32, speeds[d], 12, TEXT)
        s.text(30, y + 48, sprites[d], 12, TEXT)
        ex = depth["xexp"]
        for k, sl in enumerate(depth["slots"]):
            dxr, dy, ptr, colour = sl[0] - scene.BIAS, sl[2], sl[3], sl[7]
            spr = data[order[ptr]]
            yexp = 2 if depth["yexp"] >> k & 1 else 1
            cols = {0: None, 1: 1, 2: colour, 3: 0}
            for (i, r, c) in sprite_pixels(spr, True, cols):
                s.rect(230 + (dxr + i) * p, y + (dy + r * yexp) * p, p, p * yexp, hexrgb(c))
        y += 64 if d == 0 else 80 if d == 1 else 120
    # the order of the crossings
    y = 375
    s.text(30, y, "the crossings:", 12, INK, weight=500)
    seq = [names[scene.DEPTH_SEQ[k % 4]] for k in range(6)]
    for k, n in enumerate(seq):
        x = 140 + k * 86
        s.rect(x, y - 15, 70, 22, {"far": GREY_BG, "middle": GREEN_BG,
                                    "near": ACCENT_BG}[n], TEXT, 0.5, rx=6)
        s.text(x + 35, y, n, 12, INK, "middle")
        if k:
            s.line(x - 14, y - 4, x - 2, y - 4, TEXT, 1, arrow="a")
    s.text(140, y + 30, "going right, then left, then right again: a new depth each time",
           11, TEXT)
    s.text(30, 440, "Near, the sleigh takes all 8 sprites: the three big flakes wait "
           "until it has gone.", 11, TEXT)
    s.save(os.path.join(out, "merry-depths.svg"))


# --- 6. the gift -------------------------------------------------------------------
def fig_gift(out):
    s = Svg(680, 400, "A gift: a sprite that falls, bounces and becomes a character",
            crisp=True)
    s.text(30, 30, "A gift: a sprite that becomes a character", 15, INK, weight=500)
    s.text(30, 48, "It falls with gravity, bounces once, and stops in front of the door.",
           12, TEXT)
    # the fall, with the program's physics (8.8 fixed point, gravity 1/8)
    start, land = 78, 202
    gy, vy, bounced, pts = start * 256, 0, False, []
    while True:
        vy += 0x20
        gy += vy
        if gy >> 8 >= land:
            if bounced:
                pts.append(land)
                break
            bounced = True
            gy = land * 256
            vy = -(vy >> 2)
        pts.append(gy >> 8)
    k = 1.3
    x0, ybase = 60, 70
    def Y(v):
        return ybase + (v - start) * k + 30
    # the sleigh (middle size) at the top, the house at the bottom
    data = dict(scene.SPRITES)
    for (i, r, c) in sprite_pixels(data["SPR_SLEIGH_R"], True, {0: None, 1: 1, 2: 2, 3: 0}):
        s.rect(x0 - 20 + i * 2, Y(start - 16) + r * 2, 2, 2, hexrgb(c))
    s.rect(x0 - 60, Y(land) + 12, 330, 4, hexrgb(1), TEXT, 0.4)
    for j, line in enumerate(scene.HOUSE):
        for i, ch in enumerate(line):
            if ch != ".":
                v = scene.HV[ch]
                s.rect(x0 - 28 + i * 4, Y(land) + 12 - 24 * 2 + j * 2, 4, 2,
                       hexrgb(mc_colour(v, 2)))
    # the path: one dot every 2 frames, the x goes on with time for clarity
    for t in range(0, len(pts), 2):
        s.rect(x0 + 120 + t * 2.2, Y(pts[t]), 4, 4, hexrgb(2))
    s.text(x0 + 120, Y(start) - 8, "frame 0: dropped", 11, TEXT)
    s.text(x0 + 120 + 60 * 2.2, Y(land) - 12, "bounce", 11, TEXT)
    s.text(x0 + 120 + (len(pts) - 1) * 2.2 + 8, Y(land) + 8, "stops", 11, TEXT)
    s.text(x0 + 120, Y(land) + 34, "time → (a dot every 2 frames, about %d in all)"
           % len(pts), 10, TEXT)
    # the switch
    bx = 440
    s.box(bx, 90, 210, 56, "falling: sprite 3", ["gift_tick moves it", ], "accent")
    s.line(bx + 105, 146, bx + 105, 182, TEXT, 1.2, arrow="a")
    s.text(bx + 112, 168, "it stops", 11, TEXT)
    s.box(bx, 186, 210, 72, "landed: a character",
          ["GIFT_CHAR on the screen", "its colour in colour RAM"], "green")
    s.text(bx, 290, "Sprite 3 is free again for the next", 12, TEXT)
    s.text(bx, 306, "gift: they pile up for nothing.", 12, TEXT)
    s.text(bx, 330, "After 9 houses, they all go", 12, TEXT)
    s.text(bx, 346, "(the scene's own characters", 12, TEXT)
    s.text(bx, 362, "come back) and it starts again.", 12, TEXT)
    s.save(os.path.join(out, "merry-gift.svg"))


# --- 7. the medley -----------------------------------------------------------------
def fig_medley(out):
    s = Svg(680, 330, "The medley: Jingle Bells, a bridge, We Wish You a Merry Christmas")
    s.text(30, 30, "The medley: about two minutes, then again", 15, INK, weight=500)
    s.text(30, 48, "Three songs that chain by themselves; the tempo slows and speeds "
           "up bar by bar between them.", 12, TEXT)
    songs = [compose.jingle(), compose.bridge(), compose.wish()]
    # every bar: start time, length, speed
    bars, t = [], 0.0
    for so in songs:
        for b, sp in enumerate(so.speeds):
            dur = sp * so.rpb / 50
            bars.append((so.name, b, t, dur, sp, so.rpb))
            t += dur
    total = t
    x0, w = 40, 610
    def X(tt):
        return x0 + tt / total * w
    # the parts
    parts = [("jingle", 0, 2, "intro"), ("jingle", 2, 18, "chorus"),
             ("jingle", 18, 34, "verse"), ("jingle", 34, 42, "chorus"),
             ("bridge", 0, 4, "bridge"),
             ("wish", 0, 1, ""), ("wish", 1, 9, "A"), ("wish", 9, 17, "B"),
             ("wish", 17, 25, "A ↑"), ("wish", 25, 28, "")]
    fills = {"jingle": GREEN_BG, "bridge": "#FDEDEC", "wish": ACCENT_BG}
    for name, b0, b1, label in parts:
        sel = [bb for bb in bars if bb[0] == name and b0 <= bb[1] < b1]
        a, b = sel[0][2], sel[-1][2] + sel[-1][3]
        s.rect(X(a), 80, X(b) - X(a), 40, fills[name], TEXT, 0.5)
        if label and X(b) - X(a) > 24:
            s.text((X(a) + X(b)) / 2, 104, label, 11, INK, "middle")
    s.text(X(0), 72, "Jingle Bells, 4/4", 12, GREEN, weight=500)
    jb = [bb for bb in bars if bb[0] == "bridge"][0][2]
    s.text(X(jb) - 4, 72, "bridge", 12, RED, "end", 500)
    ww = [bb for bb in bars if bb[0] == "wish"][0][2]
    s.text(X(ww) + 4, 72, "We Wish You, 3/4", 12, ACCENT, weight=500)
    for tt in range(0, int(total) + 1, 20):
        s.line(X(tt), 120, X(tt), 126, TEXT, 0.6)
        s.text(X(tt), 138, "%d s" % tt, 10, TEXT, "middle")
    # the tempo: quarter notes per minute, bar by bar
    s.text(30, 158, "A ↑: the last A one tone higher; then a coda and a breath of silence.",
           11, TEXT)
    s.text(30, 180, "tempo (quarter notes a minute)", 12, INK, weight=500)
    def bpm(sp):
        return 50 * 60 / (sp * 4)
    yb, ys = 300, 1.0
    for v in (60, 90, 120, 150):
        yy = yb - (v - 50) * ys
        s.line(x0, yy, x0 + w, yy, FAINT, 0.5)
        s.text(x0 - 6, yy + 4, str(v), 10, TEXT, "end")
    d = ""
    for name, b, tt, dur, sp, rpb in bars:
        yy = yb - (bpm(sp) - 50) * ys
        d += ("M" if not d else "L") + "%g %g H%g " % (X(tt), yy, X(tt + dur))
    s.path(d, ACCENT, 2)
    s.text(X(jb) - 30, yb - (bpm(9) - 50) * ys + 16, "slows down", 11, RED, "middle")
    s.text(X(ww) - 10, yb - (bpm(6) - 50) * ys - 10, "speeds up", 11, RED, "end")
    s.text(X(total) - 50, yb - (bpm(8) - 50) * ys + 18, "slows down", 11, RED, "middle")
    s.save(os.path.join(out, "merry-medley.svg"))


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("-o", default=os.path.join(HERE, "..", "..", "docs", "images"))
    out = ap.parse_args().o
    fig_frame(out)
    fig_memory(out)
    fig_cell(out)
    fig_snow(out)
    fig_depths(out)
    fig_gift(out)
    fig_medley(out)


if __name__ == "__main__":
    main()
