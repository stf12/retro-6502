#!/usr/bin/env python3
"""The poster of Defender of the Turtles: a multicolour bitmap for the C64.

    python3 tools/turtles/turtles_poster.py -o apps/turtles/intro/art.s --png docs/images/turtles-poster.png
    make turtles-poster

It writes the intro's art: the poster, and the few sprite frames the
instructions show (from the game's art in tools/turtles/turtles_gfx.py).

The picture is drawn here with simple shapes (polygons, ellipses, lines) in
the screen's proportions, 320 x 200, four times finer; then every wide
pixel of the C64's multicolour bitmap (160 x 200) takes the colour most of
its 8 x 4 points have. Last, every 4 x 8 cell is allowed what the VIC-II
allows: the background ($D021) and 3 colours of its own (the screen RAM's
two nybbles and the colour RAM); a fourth colour becomes the nearest kept.

Kim stands in the middle, a turtle a little behind her at each side; the
enemies behind them in a triangle: the vulture at the top, the jaguar on
the left, the crabs on the right. Above, the title. The sea is the
background. Only the Python standard library is needed.
"""

import argparse
import os
import struct
import sys
import zlib

PALETTE = [
    (0x00, 0x00, 0x00), (0xFF, 0xFF, 0xFF), (0x9F, 0x4E, 0x44), (0x6A, 0xBF, 0xC6),
    (0xA0, 0x57, 0xA3), (0x5C, 0xAB, 0x5E), (0x50, 0x45, 0x9B), (0xC9, 0xD4, 0x87),
    (0xA1, 0x68, 0x3C), (0x6D, 0x54, 0x12), (0xCB, 0x7E, 0x75), (0x62, 0x62, 0x62),
    (0x89, 0x89, 0x89), (0x9A, 0xE2, 0x9B), (0x88, 0x7E, 0xCB), (0xAD, 0xAD, 0xAD),
]
(BLACK, WHITE, RED, CYAN, PURPLE, GREEN, BLUE, YELLOW, ORANGE, BROWN, LTRED,
 DKGREY, GREY, LTGREEN, LTBLUE, LTGREY) = range(16)

BG = BLUE                   # $D021: the sea

# Dithered "inks": two colours mixed in a level 0-16 (16: all the second),
# by a 4 x 4 ordered (Bayer) pattern on the wide pixels. Codes from 16 up.
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
INKS = []


def mix(a, b, level):
    """An ink: colour a with level/16 of colour b."""
    level = max(0, min(16, int(round(level))))
    if level == 0:
        return a
    if level == 16:
        return b
    key = (a, b, level)
    if key not in INKS:
        INKS.append(key)
    return 16 + INKS.index(key)


def resolve(c, x, y):
    if c < 16 or c == 255:
        return c
    a, b, level = INKS[c - 16]
    return b if BAYER[y & 3][x & 3] < level else a
K = 4                       # drawing points per screen pixel
W, H = 320, 200
CLEAR = 255


# --- drawing ------------------------------------------------------------------------

class Canvas:
    """Colours (or CLEAR) on a 320 x 200 picture, K x K points a pixel."""

    def __init__(self, fill=CLEAR):
        self.w, self.h = W * K, H * K
        self.p = bytearray([fill]) * (self.w * self.h)

    def poly(self, pts, col):
        """A filled polygon (even-odd), its points in screen pixels."""
        pts = [(x * K, y * K) for x, y in pts]
        y0 = max(0, int(min(p[1] for p in pts)))
        y1 = min(self.h - 1, int(max(p[1] for p in pts)) + 1)
        n = len(pts)
        for y in range(y0, y1 + 1):
            yc = y + 0.5
            xs = []
            for i in range(n):
                (ax, ay), (bx, by) = pts[i], pts[(i + 1) % n]
                if (ay <= yc < by) or (by <= yc < ay):
                    xs.append(ax + (yc - ay) * (bx - ax) / (by - ay))
            xs.sort()
            row = y * self.w
            for a, b in zip(xs[::2], xs[1::2]):
                xa = max(0, int(a + 0.5))
                xb = min(self.w, int(b + 0.5))
                if xb > xa:
                    self.p[row + xa:row + xb] = bytes([col]) * (xb - xa)

    def ellipse(self, cx, cy, rx, ry, col, a0=0, a1=360):
        import math
        steps = 48
        pts = []
        if a1 - a0 < 360:
            pts.append((cx, cy))
        for i in range(steps + 1):
            a = math.radians(a0 + (a1 - a0) * i / steps)
            pts.append((cx + rx * math.cos(a), cy + ry * math.sin(a)))
        self.poly(pts, col)

    def rect(self, x0, y0, x1, y1, col):
        self.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], col)

    def line(self, x0, y0, x1, y1, width, col):
        import math
        dx, dy = x1 - x0, y1 - y0
        d = math.hypot(dx, dy) or 1
        nx, ny = -dy / d * width / 2, dx / d * width / 2
        self.poly([(x0 + nx, y0 + ny), (x1 + nx, y1 + ny), (x1 - nx, y1 - ny),
                   (x0 - nx, y0 - ny)], col)

    def path(self, pts, width, col):
        for a, b in zip(pts, pts[1:]):
            self.line(a[0], a[1], b[0], b[1], width, col)
            self.ellipse(b[0], b[1], width / 2, width / 2, col)

    def reduce(self):
        """160 x 200 wide pixels: each the colour most of its points have
        (CLEAR if most are clear)."""
        out = []
        bw, bh = 2 * K, K
        for y in range(H):
            row = []
            for x in range(W // 2):
                count = {}
                for yy in range(y * bh, y * bh + bh):
                    base = yy * self.w + x * bw
                    for c in self.p[base:base + bw]:
                        count[c] = count.get(c, 0) + 1
                c = max(count, key=lambda k: (count[k], k != CLEAR))
                row.append(c)
            out.append(row)
        return out


def shaded(c, cx, cy, rx, ry, base, light=None, dark=None, a0=0, a1=360):
    """An ellipse lit from the upper left: a dithered shadow at the lower
    right, a dithered light at the upper left."""
    if dark is not None:
        c.ellipse(cx, cy, rx, ry, mix(base, dark, 7), a0, a1)
        c.ellipse(cx - rx * 0.12, cy - ry * 0.14, rx * 0.86, ry * 0.84, base, a0, a1)
    else:
        c.ellipse(cx, cy, rx, ry, base, a0, a1)
    if light is not None:
        c.ellipse(cx - rx * 0.3, cy - ry * 0.32, rx * 0.5, ry * 0.45, mix(base, light, 6), a0, a1)


# --- the title: a 5 x 7 font, big --------------------------------------------------

FONT = {
    "D": ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
    "E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
    "F": ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
    "N": ["#...#", "##..#", "#.#.#", "#.#.#", "#..##", "#...#", "#...#"],
    "T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
    "H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    "U": ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    "R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
    "L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
    "S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
    "O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    " ": [".."] * 7,
}


def title(px, text, y, pw, ph, gap, colours):
    """Letters of pw x ph screen pixels a dot, centred; colours: one a row of
    the font (a gradient), and a shadow below right."""
    width = sum(len(FONT[ch][0]) * pw + gap for ch in text) - gap
    x = (W - width) // 2
    for ch in text:
        for r, line in enumerate(FONT[ch]):
            for c, dot in enumerate(line):
                if dot == "#":
                    xx = x + c * pw
                    px.rect(xx, y + r * ph, xx + pw, y + r * ph + ph, colours[r])
        x += len(FONT[ch][0]) * pw + gap


# --- the figures ----------------------------------------------------------------------

def kim(c):
    """Kim in the middle, in action: legs wide, leaning in, her stick up over
    her head, the other arm out; black hair with straight bangs, her
    ponytail flying out behind; the green shirt, black shorts, light blue
    shoes."""
    cx = 162
    # the ponytail, flying out to her left, wavy; the red band
    c.poly([(172, 88), (184, 92), (196, 92), (206, 96), (216, 94), (212, 102), (202, 104),
            (190, 102), (180, 102), (174, 98)], BLACK)
    c.path([(182, 95), (196, 96), (206, 99)], 2, mix(BLACK, DKGREY, 8))
    c.ellipse(175, 92, 4, 4, RED)
    # the legs: the right one (on the left) stepping out, the left one bent
    c.path([(153, 146), (144, 166), (137, 184)], 7.5, LTRED)
    c.path([(169, 146), (179, 164), (180, 184)], 7.5, LTRED)
    c.path([(172, 150), (180, 166), (181, 182)], 2.5, mix(LTRED, ORANGE, 8))
    for x, d in ((136, -1), (181, 1)):                      # the shoes
        c.poly([(x - 6, 182), (x + 6, 182), (x + 7 + 3 * d, 190), (x - 7 + 3 * d, 190)], LTBLUE)
        c.rect(x - 8 + 3 * d, 189, x + 8 + 3 * d, 193, WHITE)
    # the shorts
    c.poly([(148, 132), (176, 132), (178, 148), (168, 154), (162, 144), (156, 154), (146, 150)],
           BLACK)
    # her right arm, up, the stick over her head
    c.path([(117, 56), (138, 92)], 3.5, ORANGE)
    c.path([(148, 112), (138, 100), (132, 82)], 6.5, LTRED)
    c.ellipse(131, 80, 4.5, 4.5, LTRED)
    # her left arm, out to the side, the hand open
    c.path([(176, 112), (190, 118), (202, 112)], 6.5, LTRED)
    c.ellipse(204, 111, 4, 4, LTRED)
    # the shirt, leaning a little
    c.poly([(147, 106), (175, 106), (182, 112), (180, 121), (175, 119), (174, 134),
            (148, 134), (147, 119), (140, 116), (140, 108)], GREEN)
    c.poly([(148, 108), (160, 108), (156, 124), (149, 128)], mix(GREEN, LTGREEN, 5))
    c.poly([(166, 122), (174, 118), (174, 134), (162, 134)], mix(GREEN, BLACK, 4))
    # the neck, the head: hair, face, bangs
    c.rect(158, 100, 166, 108, LTRED)
    c.rect(158, 100, 166, 103, mix(LTRED, ORANGE, 8))
    c.ellipse(cx, 89, 14, 13, BLACK, 180, 360)
    c.rect(148, 88, 176, 103, BLACK)
    c.ellipse(cx - 4, 80, 7, 2.5, mix(BLACK, DKGREY, 8))   # a shine
    c.ellipse(cx, 94, 10, 11, LTRED)                     # the face
    c.rect(151, 83, 173, 90, BLACK)                      # straight bangs
    c.rect(154, 93, 159, 94.6, BLACK)                    # eyes, narrow
    c.rect(165, 93, 170, 94.6, BLACK)
    c.rect(159, 100, 165, 101.5, RED)                    # the mouth


def turtle(c, cx, cy, face):
    """A sea turtle from the side, crawling, her head towards face (1: to
    the right, -1: to the left); cx, cy: the middle of her shell's foot."""
    f = face

    def P(pts):
        return [(cx + f * x, cy + y) for x, y in pts]
    # the back flipper, the far front flipper (darker), the near one later
    c.poly(P([(-18, -2), (-34, 4), (-30, 8), (-16, 4)]), mix(GREY, DKGREY, 8))
    c.poly(P([(6, -2), (20, 2), (24, 9), (12, 5)]), mix(GREY, DKGREY, 8))
    # the head and neck, a little up, the beak
    c.poly(P([(18, -8), (28, -12), (30, -4), (20, -2)]), GREY)
    shaded(c, cx + f * 33, cy - 9, 8, 6.5, GREY, LTGREY, DKGREY)
    c.ellipse(cx + f * 35, cy - 11, 1.8, 1.6, BLACK)            # the eye
    c.line(cx + f * 36, cy - 6, cx + f * 41, cy - 7, 1.2, DKGREY)  # the mouth
    # the shell: a dome, its lower edge (the plastron), the scutes' seams
    c.ellipse(cx, cy, 25, 4, mix(ORANGE, YELLOW, 6))
    shaded(c, cx, cy, 26, 18, BROWN, None, None, 180, 360)
    shaded(c, cx - f * 1, cy - 1, 22, 15, ORANGE, YELLOW, BROWN, 180, 360)
    c.line(cx - 22, cy - 2, cx + 22, cy - 2, 2, BROWN)          # the rim's scutes
    for x in (-15, -5, 5, 15):
        c.line(cx + x, cy - 2, cx + x * 0.8, cy - 8, 2.4, BROWN)
    c.path([(cx - 17, cy - 8), (cx - 8, cy - 13), (cx + 8, cy - 13), (cx + 17, cy - 8)], 2,
           BROWN)
    for x in (-8, 0, 8):
        c.line(cx + x * 0.9, cy - 8, cx + x, cy - 13, 2.4, BROWN)
    # the near front flipper, big, reaching forward to pull her on
    c.poly(P([(8, -4), (22, -2), (36, 6), (40, 12), (26, 10), (12, 4)]), mix(GREY, LTGREY, 5))
    c.poly(P([(20, 4), (36, 8), (40, 12), (26, 10)]), mix(GREY, DKGREY, 8))


def vulture(c, cx, cy, s=1.0, face=-1):
    """The vulture at the top, wings wide open, its head in profile to the
    left (face -1) or right (1): the bare red head, the hooked beak, the
    white ruff. s: its size."""
    f = -face

    def P(pts, sx=1):
        return [(cx + sx * f * x * s, cy + y * s) for x, y in pts]

    def E(x, y, rx, ry, *rest):
        return (cx + f * x * s, cy + y * s, rx * s, ry * s) + rest

    for sx in (-1, 1):
        # the wing: broad, brown, dark behind, its long fingers at the tip
        c.poly(P([(6, -4), (24, -12), (44, -12), (52, -8), (50, 2), (36, 8), (20, 10), (6, 8)],
                 sx), BROWN)
        c.poly(P([(8, 2), (48, -2), (50, 2), (36, 8), (20, 10), (6, 8)], sx),
               mix(BROWN, BLACK, 8))
        c.poly(P([(8, -4), (24, -12), (40, -12), (24, -8), (8, -1)], sx), mix(BROWN, ORANGE, 6))
        for k in range(4):                                  # the fingers, apart
            y = -11 + k * 3.4
            c.poly(P([(48, y), (60 - k * 2, y - 2 + k), (62 - k * 2, y + 0.4 + k),
                      (48, y + 2)], sx), DKGREY)
    # the tail, the body
    shaded(c, *E(0, 4, 8, 11), BROWN, ORANGE, BLACK)
    # the ruff, the bare neck and head turned to the left, the beak
    c.ellipse(*E(-1, -6, 8, 4), WHITE)
    c.path(P([(-2, -7), (-6, -12)]), 4 * s, LTRED)
    shaded(c, *E(-7, -14, 5.5, 4.5), LTRED, WHITE, RED)
    c.ellipse(*E(-7, -15, 1.4, 1.4), BLACK)                  # the eye
    c.poly(P([(-11, -16), (-18, -14), (-19, -11), (-16, -12), (-11, -12)]), LTGREY)
    c.poly(P([(-17, -14.5), (-19, -13.5), (-19, -10.5), (-17, -12)]), BLACK)   # the hook


def jaguar(c, x0, y0):
    """The jaguar on the left, long and low, stalking towards the nests: the
    head down, a square muzzle, small round ears, rosettes, a long tail."""
    J = YELLOW
    # the tail: long, thick, low, its tip curling up, rings at the end
    c.path([(x0 + 10, y0 + 18), (x0 - 2, y0 + 26), (x0 - 10, y0 + 30), (x0 - 16, y0 + 24),
            (x0 - 14, y0 + 14)], 4.5, J)
    for t in ((x0 - 15, y0 + 22), (x0 - 15, y0 + 16)):
        c.ellipse(t[0], t[1], 2.6, 1.3, BLACK)
    # the legs: far ones darker, behind
    for lx, ly in ((x0 + 22, y0 + 26), (x0 + 70, y0 + 26)):
        c.rect(lx - 3, ly, lx + 3, ly + 16, mix(J, ORANGE, 9))
        c.ellipse(lx + 2, ly + 16, 5, 2.5, mix(J, ORANGE, 9))
    # the body, long; the shoulders high
    shaded(c, x0 + 40, y0 + 20, 36, 11, J, None, ORANGE)
    shaded(c, x0 + 64, y0 + 16, 14, 11, J, None, ORANGE)
    c.ellipse(x0 + 40, y0 + 29, 26, 3, mix(J, WHITE, 8))       # the pale belly
    # the near legs: the back one bent (the haunch), the front one straight
    c.poly([(x0 + 6, y0 + 16), (x0 + 22, y0 + 18), (x0 + 20, y0 + 34), (x0 + 14, y0 + 44),
            (x0 + 6, y0 + 44), (x0 + 10, y0 + 32), (x0 + 4, y0 + 26)], J)
    c.ellipse(x0 + 12, y0 + 44, 6, 2.6, J)
    c.poly([(x0 + 72, y0 + 22), (x0 + 80, y0 + 22), (x0 + 79, y0 + 44), (x0 + 73, y0 + 44)], J)
    c.ellipse(x0 + 78, y0 + 44, 6, 2.6, J)
    # the head in profile, low and forward: a cat's head, round with a
    # short muzzle, the ear a rounded triangle, the eye almond-shaped
    c.poly([(x0 + 78, y0 + 14), (x0 + 81, y0 + 4), (x0 + 87, y0 + 12)], J)   # the ear
    c.poly([(x0 + 80, y0 + 12), (x0 + 81.5, y0 + 7), (x0 + 84, y0 + 12)], BLACK)
    c.ellipse(x0 + 86, y0 + 20, 11.5, 10.5, BLACK)              # the head, apart
    c.ellipse(x0 + 95, y0 + 24, 7.5, 6.5, BLACK)
    shaded(c, x0 + 86, y0 + 20, 10, 9, J, None, ORANGE)
    c.ellipse(x0 + 95, y0 + 24, 6, 5, mix(J, WHITE, 8))         # the muzzle, short
    c.poly([(x0 + 98, y0 + 19), (x0 + 102, y0 + 20), (x0 + 100, y0 + 23)], LTRED)  # nose
    c.path([(x0 + 100, y0 + 23), (x0 + 99, y0 + 27), (x0 + 94, y0 + 28)], 1.2, BLACK)
    c.poly([(x0 + 86, y0 + 17), (x0 + 95, y0 + 15), (x0 + 93, y0 + 19.5), (x0 + 86, y0 + 19.5)],
           BLACK)                                                  # the eye
    for sx, sy in ((82, 15), (84, 24), (80, 20)):                  # spots on the head
        c.ellipse(x0 + sx, y0 + sy, 1.3, 1.1, BLACK)
    # rosettes: dark rings, smaller spots on the head and legs
    for sx, sy in ((14, 14), (26, 10), (38, 13), (50, 9), (62, 11), (20, 22), (32, 22),
                   (46, 21), (58, 20), (68, 17)):
        c.ellipse(x0 + sx, y0 + sy, 3.4, 2.6, BLACK)
        c.ellipse(x0 + sx, y0 + sy, 1.6, 1.0, BROWN)
    for sx, sy in ((12, 36), (76, 32), (76, 38)):
        c.ellipse(x0 + sx, y0 + sy, 1.4, 1.2, BLACK)


def crab(c, cx, cy, shell, size):
    """A crab, front, claws up; size 1 small, 1.5 medium."""
    s = size
    for sx in (-1, 1):
        for k in range(3):                                                   # legs
            c.path([(cx + sx * 10 * s, cy + (k * 4 - 2) * s), (cx + sx * (18 + k * 2) * s,
                    cy + (k * 4 - 4) * s), (cx + sx * (22 + k * 2) * s, cy + (k * 5 + 4) * s)],
                   2 * s, BLACK)
        c.path([(cx + sx * 8 * s, cy - 4 * s), (cx + sx * 16 * s, cy - 12 * s)], 3 * s, shell)
        shaded(c, cx + sx * 17 * s, cy - 16 * s, 6 * s, 5 * s, LTRED, WHITE, shell)  # claws
        c.poly([(cx + sx * 15 * s, cy - 18 * s), (cx + sx * 19 * s, cy - 24 * s),
                (cx + sx * 21 * s, cy - 18 * s)], BG)
    shaded(c, cx, cy, 13 * s, 8 * s, shell, LTRED, BLACK)                        # shell
    for sx in (-1, 1):                                                             # eyes
        c.line(cx + sx * 4 * s, cy - 6 * s, cx + sx * 5 * s, cy - 11 * s, 1.5 * s, BLACK)
        c.ellipse(cx + sx * 5 * s, cy - 12 * s, 2 * s, 2 * s, BLACK)


def sea(c):
    """Dark at the top (the night), lighter towards the shore at the bottom."""
    for y in range(0, 200, 1):
        if y < 84:
            ink = mix(BLUE, BLACK, 16 - y * 16 / 84)
        elif y > 120:
            ink = mix(BLUE, LTBLUE, (y - 120) * 7 / 80)
        else:
            ink = BLUE
        c.rect(0, y, W, y + 1, ink)


def waves(c):
    """The sea: rows of little waves, light blue, more of them lower down."""
    import random
    rnd = random.Random(7)
    for y in range(64, 200, 9):
        n = 3 + (y - 64) // 14
        for _ in range(n):
            x = rnd.randrange(0, 300)
            w = rnd.randrange(8, 20)
            c.line(x, y + rnd.randrange(-2, 3), x + w, y, 1.4, LTBLUE)


# --- the picture ------------------------------------------------------------------------

def draw():
    back = Canvas(BG)
    sea(back)
    waves(back)
    fig = Canvas()
    vulture(fig, 70, 66, 1.3, 1)
    jaguar(fig, 20, 100)
    crab(fig, 270, 116, RED, 1.5)
    crab(fig, 292, 172, ORANGE, 1.0)
    turtle(fig, 92, 176, 1)
    turtle(fig, 228, 176, -1)
    kim(fig)
    text = Canvas()
    title(text, "DEFENDER OF THE", 2, 4, 2, 2, [WHITE] * 7)
    title(text, "TURTLES", 18, 6, 3, 6, [YELLOW, YELLOW, YELLOW, YELLOW, ORANGE, ORANGE, ORANGE])

    b, f, t = back.reduce(), fig.reduce(), text.reduce()
    for layer in (b, f, t):
        for y in range(H):
            for x in range(160):
                layer[y][x] = resolve(layer[y][x], x, y)
    pic = [[BG] * 160 for _ in range(H)]
    global FRONT
    FRONT = [[f[y][x] != CLEAR or t[y][x] != CLEAR for x in range(160)] for y in range(H)]
    for y in range(H):
        for x in range(160):
            pic[y][x] = b[y][x] if b[y][x] != CLEAR else BG
    # the figures, with a black outline around them
    outline(pic, f)
    # the title, with a black shadow below and right
    for y in range(H):
        for x in range(160):
            if t[y][x] != CLEAR:
                for dy, dx in ((1, 0), (2, 0), (1, 1), (2, 1)):
                    if y + dy < H and x + dx < 160 and t[y + dy][x + dx] == CLEAR:
                        pic[y + dy][x + dx] = BLACK
                        FRONT[y + dy][x + dx] = True
    for y in range(H):
        for x in range(160):
            if t[y][x] != CLEAR:
                pic[y][x] = t[y][x]
    return pic


def outline(pic, layer):
    for y in range(H):
        for x in range(160):
            if layer[y][x] != CLEAR:
                pic[y][x] = layer[y][x]
    for y in range(H):
        for x in range(160):
            if layer[y][x] == CLEAR:
                for dy, dx in ((0, -1), (0, 1), (-1, 0), (1, 0)):
                    yy, xx = y + dy, x + dx
                    if 0 <= yy < H and 0 <= xx < 160 and layer[yy][xx] not in (CLEAR, BG):
                        pic[y][x] = BLACK
                        FRONT[y][x] = True
                        break


# --- the VIC-II's rules -----------------------------------------------------------------

def dist(a, b):
    pa, pb = PALETTE[a], PALETTE[b]
    return sum((u - v) ** 2 for u, v in zip(pa, pb))


def fit_cells(pic):
    """Every 4 x 8 cell: the background and at most 3 colours. Returns the
    cells' colour lists (3 each) and the number of pixels changed."""
    changed = 0
    cells = []
    for cy in range(25):
        for cx in range(40):
            count = {}
            for y in range(cy * 8, cy * 8 + 8):
                for x in range(cx * 4, cx * 4 + 4):
                    c = pic[y][x]
                    if c != BG:             # the figures before the sea's dither
                        count[c] = count.get(c, 0) + (8 if FRONT[y][x] else 1)
            keep = sorted(count, key=lambda k: -count[k])[:3]
            for y in range(cy * 8, cy * 8 + 8):
                for x in range(cx * 4, cx * 4 + 4):
                    c = pic[y][x]
                    if c != BG and c not in keep:
                        pic[y][x] = (min(keep + [BG], key=lambda k: dist(c, k))
                                     if FRONT[y][x] else BG)
                        changed += 1
            while len(keep) < 3:
                keep.append(BLACK)
            cells.append(keep)
    return cells, changed


def encode(pic, cells):
    """bitmap (8000), screen RAM (1000: %01 high nybble, %10 low), colour RAM
    (1000: %11)."""
    bitmap = bytearray(8000)
    screen = bytearray(1000)
    colour = bytearray(1000)
    for n, (c1, c2, c3) in enumerate(cells):
        cy, cx = divmod(n, 40)
        screen[n] = c1 << 4 | c2
        colour[n] = c3
        for r in range(8):
            b = 0
            for x in range(4):
                c = pic[cy * 8 + r][cx * 4 + x]
                v = 0 if c == BG else 1 + (c1, c2, c3).index(c)
                b = b << 2 | v
            bitmap[n * 8 + r] = b
    return bitmap, screen, colour


# --- output ---------------------------------------------------------------------------

def write_png(path, pic, scale=3, border=None):
    """The picture, scale times; with border (a colour), as the C64 shows it:
    384 x 272, the border around (the size of a VICE screenshot)."""
    bx, by = (32, 36) if border is not None else (0, 0)
    edge = bytes(PALETTE[border]) if border is not None else b""
    rows = []
    for _ in range(by * scale):
        rows.append(b"\0" + edge * ((320 + 2 * bx) * scale))
    for row in pic:
        line = bytearray([0]) + edge * (bx * scale)
        for c in row:
            line += bytes(PALETTE[c]) * (2 * scale)
        line += edge * (bx * scale)
        rows.extend([bytes(line)] * scale)
    rows.extend(rows[:by * scale])
    raw = b"".join(rows)
    w, h = (320 + 2 * bx) * scale, (200 + 2 * by) * scale

    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))
    open(path, "wb").write(png)


def intro_sprites():
    """The frames the instructions show, from the game's art: (name, 64 bytes)."""
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import turtles_gfx as g
    out = []
    crab, mcrab, vult, jag = g.crab_frames(), g.mcrab_frames(), g.vulture_frames(), g.jaguar_frames()
    for i in (0, 1):
        out.append(("crab walking %d" % i, g.sprite_bytes(crab[i], False, g.CRAB_BITS)))
    for i in (0, 1):
        out.append(("medium crab walking %d" % i, g.sprite_bytes(mcrab[i], False, g.CRAB_BITS)))
    for i in (0, 1):
        out.append(("vulture flying %d" % i, g.sprite_bytes(vult[i], False, g.VULT_BITS)))
    for i in (0, 1):
        for h in (0, 1):
            out.append(("jaguar walking %d, %s half" % (i, "left" if h == 0 else "right"),
                        g.sprite_bytes(jag[i][h], False, g.CRAB_BITS)))
    for k in (0, 1):                    # Kim facing down, standing and a step
        rows = g.FACINGS[0][1][k]
        out.append(("Kim %d, body" % k, g.sprite_bytes(rows, False)))
        out.append(("Kim %d, shoes" % k, g.sprite_bytes(rows, True)))
    return out


def write_s(path, bitmap, screen, colour):
    out = ["; art.s - Defender of the Turtles' intro: the poster (a multicolour",
           "; bitmap) and the sprites of the instructions. Generated by",
           "; tools/turtles/turtles_poster.py (make turtles-poster): do not edit by hand.",
           "",
           "POSTER_BG   = %d          ; $D021" % BG,
           "",
           '        .segment "RODATA"',
           ""]
    for name, data, what in (("poster_bitmap", bitmap, "8000 bytes, 25 rows of 40 cells"),
                             ("poster_screen", screen, "the %01 and %10 colours of each cell"),
                             ("poster_colour", colour, "the %11 colour of each cell")):
        out.append("; " + what)
        out.append(name + ":")
        for i in range(0, len(data), 16):
            out.append("        .byte " + ",".join("$%02X" % v for v in data[i:i + 16]))
        out.append("")
    frames = intro_sprites()
    out.append("; the sprites: %d frames, copied to SPRITES" % len(frames))
    out.append("NSPRITES    = %d" % len(frames))
    out.append("SP_CRAB     = 0           ; walking 0, 1")
    out.append("SP_MCRAB    = 2")
    out.append("SP_VULT     = 4")
    out.append("SP_JAG      = 6           ; (left, right half) x walking 0, 1")
    out.append("SP_KIM      = 10          ; (body, shoes) x standing, a step")
    out.append("sprite_art:")
    for name, data in frames:
        out.append("        ; " + name)
        for i in range(0, 64, 16):
            out.append("        .byte " + ",".join("$%02X" % v for v in data[i:i + 16]))
    out.append("")
    open(path, "w").write("\n".join(out))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("-o", "--out", help="the .s file")
    ap.add_argument("--png", help="a preview, 3 times the C64's size")
    ap.add_argument("--screen", help="the poster as the C64 shows it, with the border, 384 x 272")
    args = ap.parse_args()
    pic = draw()
    cells, changed = fit_cells(pic)
    print("pixels changed for the VIC-II's 3 colours a cell:", changed)
    if args.png:
        write_png(args.png, pic)
    if args.screen:
        write_png(args.screen, pic, 1, BLACK)
    if args.out:
        write_s(args.out, *encode(pic, cells))


if __name__ == "__main__":
    main()
