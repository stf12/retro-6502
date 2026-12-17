#!/usr/bin/env python3
"""Graphics of Defender of the Turtles, drawn as text, turned into apps/turtles/gfx.s.

    make turtles-gfx
    python3 tools/turtles/turtles_gfx.py [-o apps/turtles/gfx.s]

Characters are multicolour: 4 pixels per row, 2 bits each. The screen has
three bands, each with its own $D021-$D023 (raster interrupts change them):
              jungle            beach                   sea
    .  %00    the sand          the sand                the water
    1  %01    leaves            speckles, tracks        waves
    2  %10    flowers           foam, eggs              glints
    3  %11    colour RAM of the cell (colours 0-7): the jungle, the shells,
              the shallow water

Kim is two sprites: a multicolour body and a hires overlay on top of it.
    .  transparent
    s  %01  $D025, shared by all multicolour sprites: skin and shorts
    g  %10  the body sprite's own colour: the shirt
    h  %11  $D026, shared: hair, belt, outlines (black)
    b  the overlay sprite (hires, its own colour): the shoes

The crabs are one multicolour sprite (see CRAB_TOP, MCRAB_TOP), the vulture
one multicolour sprite and a hires one for its shadow (see VULT_FLY), the
jaguar two multicolour sprites side by side (see JAG_BODY).

The art is 12 multicolour pixels wide (24 screen pixels) and 21 rows.
Left is right mirrored. Only the Python standard library is needed.
"""

import argparse

# --- characters -------------------------------------------------------------------

SAND = [
    ["....", "....", "..1.", "....", "....", "1...", "....", "...."],
    ["....", "1...", "....", "....", "...1", "....", "....", "...."],
    ["....", "....", "....", ".1..", "....", "....", "....", "..1."],
    ["....", "....", "....", "....", "....", "....", "....", "...."],
]

JUNGLE = [
    ["3313", "3323", "1333", "3331", "3133", "3333", "3313", "1333"],
    ["3333", "3133", "3331", "1333", "3332", "3313", "1333", "3331"],
    ["3133", "3333", "2313", "3333", "1331", "3333", "3133", "3233"],
    ["3333", "1333", "3333", "3313", "3333", "3123", "3331", "1333"],
]

# the bottom of the jungle, ragged over the sand
# (their last row must stay empty: the beach's colours start there)
EDGE = [
    ["3333", "3123", "3333", "1331", ".33.", "..3.", "....", "...."],
    ["3313", "3333", "3331", "33..", "3...", "1...", "....", "...."],
    ["3333", "1333", ".323", "..31", "...3", "....", "....", "...."],
    ["3233", "3331", "3333", "3333", "1333", ".33.", "..1.", "...."],
]

# the shore: sand, a line of foam, the shallow water (beach band; their
# last row must have no . or 1: the sea's colours start there)
FOAM = [
    ["....", "...1", "....", "2..2", "2222", "3223", "3333", "3323"],
    ["....", "....", "1...", "..22", "2222", "2233", "3333", "3333"],
    ["....", "..1.", "22..", "2222", "3222", "3332", "3333", "2333"],
    ["....", "....", "...2", "2222", "2223", "3333", "3233", "3333"],
]

# the sea band: water, waves, glints (they drift: animate_sea turns these
# characters one pixel at a time, so a shape must look right cut anywhere)
SEA = [
    ["....", "..11", "....", "....", "11..", "....", "..2.", "...."],
    ["....", "....", "11..", "....", "...1", "....", "....", "2..."],
    ["....", "....", ".11.", "....", "1...", "....", "...2", "...."],
    ["..11", "....", "....", "1...", "....", "..2.", "....", "...."],
]

# the tracks of the flippers, left behind on the sand
TRAIL = [
    ["1...", "....", "1...", "....", "1...", "....", "1...", "...."],   # left
    ["....", "...1", "....", "...1", "....", "...1", "....", "...1"],   # right
]

CHAR_GROUPS = [("SAND", SAND), ("JUNGLE", JUNGLE), ("EDGE", EDGE),
               ("FOAM", FOAM), ("SEA", SEA), ("TRAIL", TRAIL)]

# a hires character for the status line: a smiling turtle's face, one per
# life
#   #  the colour of the cell (colour RAM, below 8: hires)
ICON = [
    "..####..",
    ".######.",
    "##.##.##",
    "########",
    "#.####.#",
    "##....##",
    ".######.",
    "..####..",
]

# the light step in the status line: two hires characters side by side
# (16 x 8), in place of its name. Night, pre-dawn, first light, dawn.
#   #  the colour of the cells (sky_colours in turtles.s)
SKY = [
    [   # night: the moon and two stars
        "...####.....#...",
        "..###...........",
        ".###............",
        ".###.......#....",
        ".###............",
        "..###...........",
        "...####.........",
        "................",
    ],
    [   # pre-dawn: the moon going down into the sea
        "................",
        "................",
        "......####......",
        ".....###........",
        "....###.........",
        "....###.........",
        ".....###........",
        "################",
    ],
    [   # first light: half the sun out of the sea, its rays
        ".......##.......",
        "..#....##....#..",
        "...#........#...",
        "......####......",
        ".....######.....",
        "##..########..##",
        "....########....",
        "################",
    ],
    [   # dawn: the whole sun and its rays
        "..#....##....#..",
        "...#........#...",
        "......####......",
        "##...######...##",
        ".....######.....",
        "......####......",
        "...#........#...",
        "..#....##....#..",
    ],
]

# Kim's yell in the status line: a battery charging, multicolour (4 wide
# pixels): "w" its outline (the colour RAM: white, green when full), "y" the
# bars (yellow, the radar's $D023). Full (3 bars): the yell is ready. Empty
# once she has used it; every egg taken back from a small crab, a bar.
BATTERY = [
    ".ww.",
    "wwww",
    "w%sw",
    "w..w",
    "w%sw",
    "w..w",
    "w%sw",
    "wwww",
]


def battery(level):
    bars = ["yy" if n < level else ".." for n in (2, 1, 0)]
    rows = list(BATTERY)
    for i, r in zip((2, 4, 6), bars):
        rows[i] = BATTERY[i] % r
    return rows


BATTERY_BITS = {".": 0, "r": 1, "y": 2, "w": 3}

# --- nests --------------------------------------------------------------------------
# Two characters side by side: a ring of dug sand and up to 6 eggs, 3 in each
# half. The eggs are %10 ($D023, the foam's colour: light at night, white at
# dawn). NEST_L + n is the left half with n eggs (0-3), NEST_R + n the right.

NEST = [
    "........",
    ".111111.",
    "1......1",
    "1......1",
    "1......1",
    "1......1",
    ".111111.",
    "........",
]
EGGS = [(2, 1), (2, 3), (4, 2), (2, 5), (4, 4), (4, 6)]   # (row, column), 2 rows tall


def nest_grid(n):
    g = [list(r) for r in NEST]
    for row, col in EGGS[:n]:
        g[row][col] = "2"
        g[row + 1][col] = "2"
    return ["".join(r) for r in g]


NEST_L = [[r[:4] for r in nest_grid(n)] for n in range(4)]
NEST_R = [[r[4:] for r in nest_grid(3 + n)] for n in range(4)]

# --- turtles ------------------------------------------------------------------------
# A turtle is a block of 3 x 3 characters, drawn over the sand. She crawls 2
# pixels at a time: 4 positions inside a character row (0, 2, 4, 6 pixels
# down), each with its own 9 characters, and the flippers change at every
# move (frame A at 0 and 4, frame B at 2 and 6).
#   .  %00  the sand
#   1  %01  $D022: head, flippers, rim of the shell
#   2  %10  $D023: a glint on the shell
#   3  %11  colour RAM: the shell. The colour RAM of all the sand is red
#           (2), the only brown among the colours 0-7.

TURTLE_A = [            # facing up: front flippers forward
    ".....11.....",
    "....1111....",
    "11...11...11",
    ".11.1331.11.",
    "..11333311..",
    "..13323331..",
    "..13333331..",
    "..13233231..",
    "..13333331..",
    "..13323331..",
    "...133331...",
    ".11.1111.11.",
    "11...11...11",
    "......1.....",
]
TURTLE_B = [            # facing up: front flippers back
    ".....11.....",
    "....1111....",
    ".....11.....",
    "....1331....",
    "111133331111",
    "1.13323331.1",
    "..13333331..",
    "..13233231..",
    "..13333331..",
    "..13323331..",
    "...133331...",
    "....1111....",
    "...11.11.1..",
    "..11..1...11",
]


def turtle_blocks():
    """The 9 cells (rows of 4 pixels) of every direction and position:
    up 0, 2, 4, 6, then down 0, 2, 4, 6."""
    blocks = []
    for down in (False, True):
        for phase in range(4):
            art = TURTLE_A if phase % 2 == 0 else TURTLE_B
            if down:
                art = art[::-1]
            grid = ["." * 12] * 24
            grid = grid[:2 * phase] + art + grid[2 * phase + len(art):]
            grid = grid[:24]
            cells = []
            for r in range(3):
                for c in range(3):
                    cells.append([row[4 * c:4 * c + 4] for row in grid[8 * r:8 * r + 8]])
            blocks.append(cells)
    return blocks

# --- Kim ------------------------------------------------------------------------
# 21 rows: head and body (rows 0-14, with the belt), then the legs (15-20).
# Walking: 4 frames for every facing, the legs going stand, step, stand,
# other step; seen from the back and the side, the ponytail swings with them.
# Shooing: 2 frames, the arms low and high, waving.

FRONT = [               # seen from the front
    "....hhhh....",
    "...hhhhhh...",
    "..hhhhhhhh..",
    "..hhssssshh.",
    "..hshsshsh..",
    "..hssssssh..",
    "....ssss....",
    ".....ss.....",
    "...gggggg...",
    "..gggggggg..",
    ".sggggggggs.",
    ".sggggggggs.",
    ".sggggggggs.",
    "..sggggggs..",
    "...hhhhhh...",
]
BACK_HEAD = [           # from the back: hair, then the ponytail, 3 ways
    "....hhhh....",
    "...hhhhhh...",
    "..hhhhhhhh..",
    "..hhhhhhhh..",
    "..hhhhhhhh..",
    "...hhhhhh...",
    "....hhhh....",
]
PONY_BACK = {           # rows 7-9 of the back: in the middle, left, right
    "mid":   [".....hh.....", "...gghhgg...", "..ggghgggg.."],
    "left":  ["....hh......", "...hhgggg...", "..ghgggggg.."],
    "right": ["......hh....", "...gggghh...", "..gggggghg.."],
}
BACK_BODY = [           # rows 10-14 of the back
    ".sggggggggs.",
    ".sggggggggs.",
    ".sggggggggs.",
    "..sggggggs..",
    "...hhhhhh...",
]
SIDE_HEAD = {           # rows 0-7 seen from the side, ponytail up or down
    "up": [
        "....hhhh....",
        "...hhhhhh...",
        "..hhhhhhhh..",
        ".hhhhhhsss..",
        "hh.hhhsshs..",
        "h..hhhssss..",
        "....hssss...",
        "......ss....",
    ],
    "down": [
        "....hhhh....",
        "...hhhhhh...",
        "..hhhhhhhh..",
        "..hhhhhsss..",
        ".hhhhhsshs..",
        ".h.hhhssss..",
        ".h..hssss...",
        "..h...ss....",
    ],
}
SIDE_BODY = [           # rows 8-14 seen from the side
    ".....ggg....",
    "....ggggg...",
    "....gggggg..",
    "....gggggg..",
    "....ggggg...",
    "....ggggs...",
    "....hhhhh...",
]
LEGS = {                # rows 15-20; h = the shorts (black), b = the shoes
    "stand": ["...hhhhhh...",
              "...hh..hh...",
              "...ss..ss...",
              "...ss..ss...",
              "...ss..ss...",
              "..bbb..bbb.."],
    "left":  ["...hhhhhh...",
              "...hh..hh...",
              "...ss..ss...",
              "..bbb..ss...",
              ".......ss...",
              "......bbb..."],
    "right": ["...hhhhhh...",
              "...hh..hh...",
              "...ss..ss...",
              "...ss..bbb..",
              "...ss.......",
              "..bbb......."],
    "pass":  ["....hhhhh...",       # from the side: legs together
              "....hhhh....",
              ".....ss.....",
              ".....sss....",
              ".....ss.....",
              "....bbbb...."],
    "stride": ["....hhhhh...",      # from the side: legs apart
               "...hh..hh...",
               "...ss...ss..",
               "..ss.....ss.",
               "..ss.....ss.",
               ".bbb.....bbb"],
}

# Shooing: the arms by the body go, raised ones come. (row, column) of the
# raised arm on the left of the picture; the right one is its mirror.
ARMS_LOW = [(8, 2), (7, 1), (6, 1), (5, 0)]
ARMS_HIGH = [(8, 2), (7, 2), (6, 1), (5, 1), (4, 1), (3, 1), (2, 1), (1, 2)]
ARM_SIDE_LOW = [(11, 9), (10, 10), (9, 10), (8, 11)]
ARM_SIDE_HIGH = [(9, 9), (8, 10), (7, 10), (6, 11), (5, 11)]


def mirror(rows):
    return [r[::-1] for r in rows]


def put(rows, pixels, c="s"):
    g = [list(r) for r in rows]
    for y, x in pixels:
        g[y][x] = c
    return ["".join(r) for r in g]


def arms_down_off(rows):
    """The arms by the body removed: skin on rows 10-13 outside the shirt."""
    out = list(rows)
    for y in range(10, 14):
        out[y] = out[y][:3].replace("s", ".") + out[y][3:9] + out[y][9:].replace("s", ".")
    return out


def both_arms(pixels):
    return pixels + [(y, 11 - x) for y, x in pixels]


def back(pony):
    return BACK_HEAD + PONY_BACK[pony] + BACK_BODY


def side(pony):
    return SIDE_HEAD[pony] + SIDE_BODY


WALK = [                # facing: 4 frames of (top, legs)
    ("DOWN", [(FRONT, "stand"), (FRONT, "left"), (FRONT, "stand"), (FRONT, "right")]),
    ("UP", [(back("mid"), "stand"), (back("left"), "left"),
            (back("mid"), "stand"), (back("right"), "right")]),
    ("RIGHT", [(side("up"), "pass"), (side("down"), "stride"),
               (side("up"), "pass"), (side("down"), "stride")]),
]


def kim_frame(top, legs):
    return top + LEGS[legs]


FACINGS = []            # walking frames: facing * 4 + step
for name, steps in WALK:
    FACINGS.append((name, [kim_frame(t, l) for t, l in steps]))
FACINGS.append(("LEFT", [mirror(f) for f in FACINGS[2][1]]))


def shoo_frames(top, legs, low, high):
    """Front and back: the arms by the body go up."""
    base = arms_down_off(top)
    return [kim_frame(put(base, low), legs), kim_frame(put(base, high), legs)]


side_top = put(side("up"), [(13, 8)], "g")      # the hand goes up
SHOO = [                # shooing frames: 16 + facing * 2 + 0 (low) / 1 (high)
    ("DOWN", shoo_frames(FRONT, "stand", both_arms(ARMS_LOW), both_arms(ARMS_HIGH))),
    ("UP", shoo_frames(back("mid"), "stand", both_arms(ARMS_LOW), both_arms(ARMS_HIGH))),
    ("RIGHT", [kim_frame(put(side_top, ARM_SIDE_LOW), "pass"),
               kim_frame(put(side_top, ARM_SIDE_HIGH), "pass")]),
]
SHOO.append(("LEFT", [mirror(f) for f in SHOO[2][1]]))

for _, fs in FACINGS + SHOO:
    for f in fs:
        assert len(f) == 21 and all(len(r) == 12 for r in f), f

BODY_BITS = {".": 0, "b": 0, "s": 1, "g": 2, "h": 3}

# --- the small crab -----------------------------------------------------------------
# One multicolour sprite: the shell in its own colour (o, %10), claws and the
# egg it steals in $D025 (s, light red, shared with Kim's skin), eyes and
# legs in $D026 (h, black). Frames: walking 0 and 1, carrying 0 and 1.

CRAB_TOP = [
    "...h....h...",
    "s..h....h..s",
    "ss.oooooo.ss",
    ".soooooooos.",
    "..oooooooo..",
]
CRAB_CARRY_TOP = [
    "....hhhh....",
    "s..hssssh..s",
    "ss.oossoo.ss",
    ".soooooooos.",
    "..oooooooo..",
]
CRAB_LEGS = [
    [".h.oooooo.h.",
     "h.h.h..h.h.h"],
    ["h..oooooo..h",
     ".h.h.hh.h.h."],
]
CRAB_BITS = {".": 0, "s": 1, "o": 2, "h": 3}

# --- the medium crab ----------------------------------------------------------------
# Bigger and harder: the same colours (its shell red, set by the game).
# Frames: walking 0 and 1, eating 0 and 1 (the claws to its mouth).
MCRAB_TOP = [
    "...h....h...",
    "s..h....h..s",
    "ss.hoooooh.s",
    "sssoooooooss",
    ".soooooooos.",
    "..oooooooo..",
    "..oohoohoo..",
]
MCRAB_EAT_TOP = [
    "...h....h...",
    "...hssssh...",
    "..shoossosh.",
    ".ssoooooos..",
    "..oooooooo..",
    "..oooooooo..",
    "..oohoohoo..",
]
MCRAB_LEGS = [
    [".h.oooooo.h.",
     "h.h.h..h.h.h",
     "h..........h"],
    ["h..oooooo..h",
     ".h.h.hh.h.h.",
     "..h......h.."],
]

# --- the jaguar ---------------------------------------------------------------------
# Two multicolour sprites side by side, expanded in height (the game sets
# $D017): 48 x 20 on the screen. Seen from the side, facing right (left is
# the mirror): its golden coat in its own colour (o), spots and outlines
# black (h, $D026), the nose in $D025 (s). Frames: walking 0 and 1, digging
# 0 and 1 (the head down, the front paws scraping).
JAG_BODY = [
    "....................h.h.",
    "...................hoooh",
    "hh.....oooooooooo.oohoos",
    ".h...ooohooohoooooooooo.",
    "..hoooooooohoooohooooo..",
    "...oohooooooohooooooo...",
    "...ooooohoooooooohooo...",
]
JAG_DIG_BODY = [
    "........................",
    "........................",
    "hh.....oooooooooo.......",
    ".h...ooohooohoooooo.h.h.",
    "..hoooooooohoooohoohoooh",
    "...oohooooooohoooooohooo",
    "...ooooohoooooooohooooos",
]
JAG_LEGS = [
    ["....oo.oo.....oo.oo.....",
     "...oo...oo...oo...oo....",
     "...hh....hh..hh....hh..."],
    ["....oo.oo......oooo.....",
     "....oo.oo......oooo.....",
     "....hh.hh......hhhh....."],
]
JAG_DIG_LEGS = [
    ["....oo.oo.....oo..oo....",
     "....oo.oo.....oo...oo...",
     "....hh.hh.....hh....hh.."],
    ["....oo.oo.....oo.oo.....",
     "....oo.oo.....oo..ooh...",
     "....hh.hh.....hh........"],
]

# --- Kim knocked down by the jaguar --------------------------------------------
# Lying on her back on the sand, head on the left (body and overlay, as for
# her other frames).
KIM_DOWN = ["." * 12] * 14 + [
    "............",
    ".hhh........",
    "hhhh.gggg...",
    "hsssgggghhss",
    "hsssgggghhsb",
    ".hs..ss....b",
    "............",
]


# --- the vulture -------------------------------------------------------------------
# One multicolour sprite: brown feathers in its own colour (k), black
# outlines (h, $D026), the bare head in $D025 (s, light red). Frames: flying
# 0 and 1 (seen from above, the head up the screen: wings level with the
# long fingers at their tips, and wings down), eating 0 and 1 (on the
# ground, from the side: head up and down), landing (wings up, legs out).
# Its shadow is a hires sprite of its own, every other pixel (it looks
# see-through): the flying bird's outline when it is low, a smaller one
# (2/3) when it is high.

VULT_FLY = [
    [".....ss.....",
     ".....ss.....",
     ".....hh.....",
     "h...hkkh...h",
     "hh.hkkkkh.hh",
     "hkhkkkkkkhkh",
     "hkkkkkkkkkkh",
     ".hkkkkkkkkh.",
     "h.hhkkkkhh.h",
     ".h..hkkh..h.",
     "....hkkh....",
     "...hkkkkh...",
     "...hkhhkh..."],
    [".....ss.....",
     ".....ss.....",
     ".....hh.....",
     "....hkkh....",
     "...hkkkkh...",
     "..hkkkkkkh..",
     ".hkkkkkkkkh.",
     "hkkhkkkkhkkh",
     "hkh.hkkh.hkh",
     "h.h.hkkh.h.h",
     "....hkkh....",
     "...hkkkkh...",
     "...hkhhkh..."],
]
VULT_EAT = [
    ["..hss.......",
     ".hssss......",
     "hhshss......",
     "...ss.......",
     "...hhhhh....",
     "..hkkkkkhh..",
     ".hkkkkkkkkh.",
     ".hkkhkkkkkkh",
     ".hkkkhhkkkkh",
     ".hkkkkkhkkkh",
     "..hkkkkkkkh.",
     "...hkkkkkhhh",
     "....hhhhh...",
     "....s...s...",
     "....s...s...",
     "...ss..ss..."],
    ["............",
     "............",
     "............",
     "....hhhhh...",
     "...hkkkkkhh.",
     "..hkkkkkkkkh",
     ".hkkhkkkkkkh",
     "hhkkkhhkkkkh",
     "sshkkkkhkkkh",
     "hssh.kkkkkh.",
     "hss.hkkkkhhh",
     ".s..hhhhh...",
     "............",
     "....s...s...",
     "....s...s...",
     "...ss..ss..."],
]
VULT_LAND = [
    ["h..........h",
     "hh........hh",
     "hkh......hkh",
     ".hkh.ss.hkh.",
     ".hkkhsshkkh.",
     "..hkkhhkkh..",
     "..hkkkkkkh..",
     "...hkkkkh...",
     "...hkkkkh...",
     "....hkkh....",
     "....hhhh....",
     "....s..s....",
     "...ss..ss..."],
]
VULT_BITS = {".": 0, "s": 1, "k": 2, "h": 3}
# the shadow: the outline of the first flying frame, its pixels doubled
SHADOW = ["".join("##" if ch != "." else ".." for ch in r) for r in VULT_FLY[0]]
# high up: the same outline, 2/3 the size, in the middle of the sprite
SHADOW_SMALL = ["...." + "".join(SHADOW[(y * 2 + 1) * len(SHADOW) // 18][(x * 2 + 1) * 3 // 4]
                                 for x in range(16)) + "...." for y in range(9)]


def vulture_frames():
    """Flying 0, 1, eating 0, 1, landing: 21 rows each."""
    return [f + ["." * 12] * (21 - len(f)) for f in VULT_FLY + VULT_EAT + VULT_LAND]


def shadow_bytes(shape=None):
    rows = (shape or SHADOW) + ["." * 24] * (21 - len(shape or SHADOW))
    out = []
    for y, r in enumerate(rows):
        r = "".join(c if (x + y) % 2 == 0 else "." for x, c in enumerate(r))
        v = int(r.replace("#", "1").replace(".", "0"), 2)
        out += [(v >> 16) & 255, (v >> 8) & 255, v & 255]
    return out + [0]


def crab_frames():
    out = []
    for top in (CRAB_TOP, CRAB_CARRY_TOP):
        for legs in CRAB_LEGS:
            rows = top + legs
            out.append(rows + ["." * 12] * (21 - len(rows)))
    return out


# Warnings. Bubbles rising in the foam, a second before a crab comes out
# (two frames; their colour, o, is the sprite's own: white). The
# jaguar's eyes in the jungle, two seconds before it comes out (yellow,
# black pupils; expanded in height like the jaguar).
BUBBLES = [
    ["...o........",
     "..o.o...o...",
     "...o...o.o..",
     "........o...",
     "....o.......",
     "...o.o......",
     "....o.......",
     "............"],
    ["........o...",
     ".......o.o..",
     "..o.....o...",
     ".o.o........",
     "..o....o....",
     "......o.o...",
     ".......o....",
     "............"],
]
EYES = [
    "............",
    "..oo....oo..",
    ".oohh..hhoo.",
    "..oo....oo..",
]


# The hatchlings: at dawn, from every nest saved, a little group runs down
# to the sea: one sprite a nest, 1 to 6 hatchlings in it (as many as the
# eggs), 2 frames of flippers. A hatchling, head down (towards the sea):
# shell in the sprite's own colour (o, brown), flippers and head black (h).
HATCHLING = [
    ["h.h",             # flippers forward
     ".o.",
     "hoh",
     ".h."],
    [".o.",             # flippers back
     "hoh",
     ".o.",
     "h.h"],
]
HATCH_SPOTS = [(1, 1), (6, 2), (3, 7), (8, 8), (0, 12), (5, 14)]   # (column, row)


def hatch_frames():
    """For 1 to 6 hatchlings, 2 frames each."""
    out = []
    for n in range(1, 7):
        for f in HATCHLING:
            grid = [["."] * 12 for _ in range(21)]
            for c, r in HATCH_SPOTS[:n]:
                for dy, row in enumerate(f):
                    for dx, ch in enumerate(row):
                        if ch != ".":
                            grid[r + dy][c + dx] = ch
            out.append(["".join(g) for g in grid])
    return out


def warning_frames():
    return [b + ["." * 12] * (21 - len(b)) for b in BUBBLES] + \
        [EYES + ["." * 12] * (21 - len(EYES))]


def flip_frames():
    """A crab tumbling, shooed: the small one and the medium one upside
    down (their rows the other way round, at the top of the sprite)."""
    out = []
    for frame in (crab_frames()[0], mcrab_frames()[0]):
        rows = [r for r in frame]
        while rows and rows[-1].strip(".") == "":
            rows.pop()
        out.append(rows[::-1] + ["." * 12] * (21 - len(rows)))
    return out


def mcrab_frames():
    out = []
    for top in (MCRAB_TOP, MCRAB_EAT_TOP):
        for legs in MCRAB_LEGS:
            rows = top + legs
            out.append(rows + ["." * 12] * (21 - len(rows)))
    return out


def jaguar_frames():
    """Walking 0, 1, digging 0, 1, facing right, then the same facing left;
    each as (left half, right half)."""
    whole = []
    for body, legs in ((JAG_BODY, JAG_LEGS), (JAG_DIG_BODY, JAG_DIG_LEGS)):
        for l in legs:
            rows = body + l
            assert all(len(r) == 24 for r in rows), rows
            whole.append(rows + ["." * 24] * (21 - len(rows)))
    whole += [[r[::-1] for r in f] for f in whole]
    return [([r[:12] for r in f], [r[12:] for r in f]) for f in whole]


def char_bytes(rows):
    out = []
    for r in rows:
        assert len(r) == 4, r
        v = 0
        for c in r:
            v = (v << 2) | (0 if c == "." else int(c))
        out.append(v)
    return out


def sprite_bytes(rows, overlay, bits=BODY_BITS):
    out = []
    for r in rows:
        assert len(r) == 12, r
        v = 0
        for c in r:
            if overlay:
                v = (v << 2) | (3 if c == "b" else 0)
            else:
                v = (v << 2) | bits[c]
        out += [(v >> 16) & 255, (v >> 8) & 255, v & 255]
    return out + [0]


def hexrow(bs):
    return "        .byte " + ",".join("$%02X" % b for b in bs)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("-o", "--output", default="apps/turtles/gfx.s")
    args = ap.parse_args()

    lines = ["; gfx.s - Defender of the Turtles: characters and sprites",
             "; Generated by tools/turtles/turtles_gfx.py: edit the art there, then",
             "; make turtles-gfx. Do not edit by hand.", "",
             "        .segment \"HIDATA\"        ; runs above $8000, see turtles.cfg", ""]

    # character codes: ours follow the 64 characters copied from the ROM
    code = 64
    for name, group in CHAR_GROUPS:
        lines.append("CH_%-8s = %d" % (name, code))
        lines.append("N_%-9s = %d" % (name, len(group)))
        code += len(group)
    lines.append("CH_ICON     = %d          ; hires: a life" % code)
    code += 1
    lines.append("CH_NEST_L   = %d          ; + eggs 0-3" % code)
    code += 4
    lines.append("CH_NEST_R   = %d          ; + eggs 0-3 (the 4th to 6th)" % code)
    code += 4
    # the turtles: the empty cells are 0 (not drawn), equal cells share a character
    tchars, tcodes = [], []
    for cells in turtle_blocks():
        for cell in cells:
            if all(r == "...." for r in cell):
                tcodes.append(0)
                continue
            if cell not in tchars:
                tchars.append(cell)
            tcodes.append(code + tchars.index(cell))
    lines.append("CH_TURTLE   = %d          ; %d characters" % (code, len(tchars)))
    code += len(tchars)
    lines.append("CH_SKY      = %d          ; hires: the light step * 2, + 0/1 (left, right)" % code)
    code += 2 * len(SKY)
    lines.append("CH_BATTERY  = %d          ; + bars 0-3 (multicolour): the yell's charge" % code)
    code += 4
    lines.append("NOURCHARS   = %d" % (code - 64))
    lines.append("")
    for i, (name, _) in enumerate(FACINGS):
        lines.append("F_%-9s = %d" % (name, i))
    lines.append("F_SHOO      = 16          ; + facing * 2 + 0/1: the shooing frames")
    nframes = sum(len(f) for _, f in FACINGS) + sum(len(f) for _, f in SHOO)
    lines.append("NKIMFRAMES  = %d          ; body frames; the overlays follow" % nframes)
    lines.append("FR_CRAB     = %d          ; the crab's frames: walking 0, 1, carrying 0, 1"
                 % (2 * nframes))
    lines.append("FR_VULT     = %d          ; the vulture: flying 0, 1, eating 0, 1, landing;"
                 " + 5: its shadow high up (hires)" % (2 * nframes + 4))
    lines.append("FR_SHADOW   = %d          ; its shadow low down (hires)" % (2 * nframes + 10))
    lines.append("FR_MCRAB    = %d          ; the medium crab: walking 0, 1, eating 0, 1"
                 % (2 * nframes + 11))
    lines.append("FR_JAG      = %d          ; the jaguar: (left, right) x walking 0, 1,"
                 % (2 * nframes + 15))
    lines.append("                                ; digging 0, 1; +8 facing left")
    lines.append("FR_KIMDOWN  = %d          ; Kim knocked down: body, overlay"
                 % (2 * nframes + 31))
    lines.append("FR_FLIP     = %d          ; a crab tumbling: small, medium"
                 % (2 * nframes + 33))
    lines.append("FR_BUBBLE   = %d          ; bubbles in the foam: 2 frames"
                 % (2 * nframes + 35))
    lines.append("FR_EYES     = %d          ; the jaguar's eyes" % (2 * nframes + 37))
    lines.append("FR_HATCH    = %d          ; hatchlings: (n - 1) * 2 + 0/1 for 1-6"
                 % (2 * nframes + 38))
    lines.append("NFRAMES     = %d" % (2 * nframes + 50))
    lines.append("")

    lines.append("our_chars:")
    for name, group in CHAR_GROUPS:
        for i, ch in enumerate(group):
            lines.append(hexrow(char_bytes(ch)) + "   ; %s %d" % (name.lower(), i))
    lines.append(hexrow([int(r.replace("#", "1").replace(".", "0"), 2) for r in ICON])
                 + "   ; icon (hires)")
    for i, ch in enumerate(NEST_L):
        lines.append(hexrow(char_bytes(ch)) + "   ; nest left %d" % i)
    for i, ch in enumerate(NEST_R):
        lines.append(hexrow(char_bytes(ch)) + "   ; nest right %d" % i)
    for i, ch in enumerate(tchars):
        lines.append(hexrow(char_bytes(ch)) + "   ; turtle %d" % i)
    for i, icon in enumerate(SKY):
        for half in (0, 8):
            lines.append(hexrow([int(r[half:half + 8].replace("#", "1").replace(".", "0"), 2)
                                 for r in icon]) + "   ; sky %d %s (hires)"
                         % (i, "left" if half == 0 else "right"))
    for level in range(4):
        rows = battery(level)
        lines.append(hexrow([sum(BATTERY_BITS[ch] << (6 - 2 * i) for i, ch in enumerate(r))
                             for r in rows])
                     + "   ; the yell's battery, %d bar%s (multicolour)" % (level, "" if level == 1 else "s"))
    lines.append("")

    lines.append("; The turtle's 9 characters (3 rows of 3) for every position: up at 0, 2,")
    lines.append("; 4, 6 pixels down the block, then down; 0 = an empty cell, not drawn")
    lines.append("turtle_cells:")
    for k in range(0, len(tcodes), 9):
        lines.append("        .byte " + ",".join("%d" % v for v in tcodes[k:k + 9]))
    lines.append("")

    lines.append("; Kim: %d body frames (multicolour), then the same %d as hires overlays;"
                 % (nframes, nframes))
    lines.append("; then the crab")
    lines.append("sprite_frames:")
    for overlay in (False, True):
        named = [("%s %d" % (n.lower(), i), rows) for n, fs in FACINGS
                 for i, rows in enumerate(fs)]
        named += [("shoo %s %d" % (n.lower(), i), rows) for n, fs in SHOO
                  for i, rows in enumerate(fs)]
        for name, rows in named:
            bs = sprite_bytes(rows, overlay)
            lines.append("        ; %s %s" % ("overlay" if overlay else "body", name))
            for k in range(0, 64, 16):
                lines.append(hexrow(bs[k:k + 16]))
    for i, rows in enumerate(crab_frames()):
        bs = sprite_bytes(rows, False, CRAB_BITS)
        lines.append("        ; crab %s %d" % ("carrying" if i >= 2 else "walking", i % 2))
        for k in range(0, 64, 16):
            lines.append(hexrow(bs[k:k + 16]))
    for i, rows in enumerate(vulture_frames()):
        bs = sprite_bytes(rows, False, VULT_BITS)
        lines.append("        ; vulture " + ["flying 0", "flying 1", "eating 0", "eating 1",
                                             "landing"][i])
        for k in range(0, 64, 16):
            lines.append(hexrow(bs[k:k + 16]))
    bs = shadow_bytes(SHADOW_SMALL)
    lines.append("        ; the vulture's shadow high up (hires)")
    for k in range(0, 64, 16):
        lines.append(hexrow(bs[k:k + 16]))
    bs = shadow_bytes()
    lines.append("        ; the vulture's shadow low down (hires)")
    for k in range(0, 64, 16):
        lines.append(hexrow(bs[k:k + 16]))
    for i, rows in enumerate(mcrab_frames()):
        bs = sprite_bytes(rows, False, CRAB_BITS)
        lines.append("        ; medium crab %s %d" % ("eating" if i >= 2 else "walking", i % 2))
        for k in range(0, 64, 16):
            lines.append(hexrow(bs[k:k + 16]))
    for i, halves in enumerate(jaguar_frames()):
        for h, rows in enumerate(halves):
            bs = sprite_bytes(rows, False, CRAB_BITS)
            lines.append("        ; jaguar %s %s %d, %s half" % (
                "left" if i >= 4 else "right", "digging" if i % 4 >= 2 else "walking",
                i % 2, "left" if h == 0 else "right"))
            for k in range(0, 64, 16):
                lines.append(hexrow(bs[k:k + 16]))
    for overlay in (False, True):
        bs = sprite_bytes(KIM_DOWN, overlay)
        lines.append("        ; Kim knocked down, %s" % ("overlay" if overlay else "body"))
        for k in range(0, 64, 16):
            lines.append(hexrow(bs[k:k + 16]))
    for i, rows in enumerate(flip_frames()):
        bs = sprite_bytes(rows, False, CRAB_BITS)
        lines.append("        ; %s crab tumbling" % ("medium" if i else "small"))
        for k in range(0, 64, 16):
            lines.append(hexrow(bs[k:k + 16]))
    for i, rows in enumerate(warning_frames()):
        bs = sprite_bytes(rows, False, CRAB_BITS)
        lines.append("        ; %s" % ("the jaguar's eyes" if i == 2 else "bubbles %d" % i))
        for k in range(0, 64, 16):
            lines.append(hexrow(bs[k:k + 16]))
    for i, rows in enumerate(hatch_frames()):
        bs = sprite_bytes(rows, False, CRAB_BITS)
        lines.append("        ; %d hatchlings, frame %d" % (i // 2 + 1, i % 2))
        for k in range(0, 64, 16):
            lines.append(hexrow(bs[k:k + 16]))
    lines.append("")

    with open(args.output, "w") as f:
        f.write("\n".join(lines))
    print("Wrote %s: %d characters, %d sprite frames" % (args.output, code - 64, nframes * 2 + 50))
    assert code <= 256, "too many characters"


if __name__ == "__main__":
    main()
