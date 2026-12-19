#!/usr/bin/env python3
"""scene.py - the picture of merry-christmas-26: a Nordic village by the sea.

Writes apps/merry-christmas-26/scene.s (do not edit that file by hand: change
the drawing here and run `make merry-scene`):
  - the scene's own characters (multicolour, from SCENE_FIRST on; the first
    64 characters of the charset are the ROM's letters, copied at start);
  - the 32 snow characters (SNOW_BASE...): 8 kinds of column, each a stack
    of 4 characters, i.e. 32 bytes that the program rolls down to make the
    snow fall (4 kinds over the sky, hires; 4 over the sea, multicolour);
  - the screen (1000 character codes) and the colour RAM (1000 colours);
  - the sprites: the sleigh with Santa and the reindeer (two running
    frames), each facing right and left, and two snowflakes.

Layout (rows):  0-7 sky with falling snow, 8-9 snowy hills on the far shore,
10-14 the sea with ice floes (snow falls there too), 15 the shore,
16-23 the village on the snowy slope, 24 the scroller (left empty here).

Multicolour pixels: 00 background (light blue: sky, and the windows),
01 $D022 white (snow), 10 $D023 dark grey (roofs, doors, rocks),
11 the cell's colour in colour RAM (walls, the sea).
Only the Python standard library is needed.
"""

import math
import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "apps", "merry-christmas-26", "scene.s")

# C64 colours
BLACK, WHITE, RED, CYAN, PURPLE, GREEN, BLUE, YELLOW = range(8)
BROWN, LBLUE, DGREY = 9, 14, 11
MC = 8                                  # colour RAM bit 3: multicolour cell

SNOW_BASE = 64
SCENE_FIRST = SNOW_BASE + 32
SKY_ROWS = range(0, 10)
SEA_ROWS = range(10, 15)

rnd = random.Random(2026)

# The gift character: a box in the cell's colour (c, 11) with a white
# ribbon and bow, on the snow (w, 01). The falling sprite is the same.
GIFT = ["wwww", "wwww", "cwcw", "wcww", "cwcw", "cwcw", "wwww", "cwcw"]


# --- the picture as a grid of multicolour pixels ----------------------------
W, H = 160, 200                         # multicolour pixels (2 hires wide)
pix = [[None] * W for _ in range(H)]    # None: a snow character goes here
owner = [[None] * W for _ in range(H)]  # colour of the 11 pixels


def put(x, y, v, colour=None):
    if 0 <= x < W and 0 <= y < H:
        pix[y][x] = v
        if v == 3:
            owner[y][x] = colour


# hills: rows 7-9 (y 56-79), a skyline of snowy hills on the far shore
def hill_top(x):
    h = (8 + 5.0 * math.sin(x / 11.0) + 2.5 * math.sin(x / 4.7 + 1.0)
         + 3.0 * math.sin(x / 23.0 + 2.0))
    return 79 - max(2, min(22, int(h)))


for x in range(W):
    top = hill_top(x)
    for y in range(56, 80):
        if y >= top:
            # grey on the slopes that face right, for relief
            slope = hill_top(x + 2) - top
            shade = slope > 0 and (y - top) < 1 + slope
            put(x, y, 2 if shade and (x + y) % 3 else 1)
# the cells of rows 7-9 with no hill at all stay snow characters
for cy in (7, 8, 9):
    for cx in range(40):
        if all(pix[y][x] is None or pix[y][x] == 0
               for y in range(cy * 8, cy * 8 + 8)
               for x in range(cx * 4, cx * 4 + 4)):
            for y in range(cy * 8, cy * 8 + 8):
                for x in range(cx * 4, cx * 4 + 4):
                    pix[y][x] = None
        else:
            for y in range(cy * 8, cy * 8 + 8):
                for x in range(cx * 4, cx * 4 + 4):
                    if pix[y][x] is None:
                        pix[y][x] = 0

# ice floes: some cells of the sea get white streaks (and no snow)
floe_cells = set()
for cy in SEA_ROWS:
    p = 0.22 if cy < 12 else 0.14
    for cx in range(40):
        if rnd.random() < p:
            floe_cells.add((cx, cy))
            for y in range(cy * 8, cy * 8 + 8):
                for x in range(cx * 4, cx * 4 + 4):
                    put(x, y, 3, BLUE)
            for _ in range(rnd.choice((1, 1, 2))):
                y = cy * 8 + rnd.randrange(1, 7)
                x0 = cx * 4 + rnd.randrange(0, 2)
                n = rnd.randrange(2, 5) if cy < 12 else rnd.randrange(2, 4)
                for x in range(x0, min(x0 + n, cx * 4 + 4)):
                    put(x, y, 1)
                if cy >= 12 and rnd.random() < 0.6:
                    for x in range(x0 + 1, min(x0 + n - 1, cx * 4 + 4)):
                        put(x, y + 1, 1)

# the shore: row 15, sea above an uneven edge of snow
for x in range(W):
    edge = 120 + 2 + int(2.5 + 2 * math.sin(x / 5.0) + math.sin(x / 2.3))
    for y in range(120, 128):
        if y < edge:
            put(x, y, 3, BLUE)
        else:
            put(x, y, 1)

# the slope: rows 16-23, snow with a few grey rocks
for y in range(128, 192):
    for x in range(W):
        put(x, y, 1)
for _ in range(26):
    x, y = rnd.randrange(W), rnd.randrange(130, 190)
    for dx in range(rnd.randrange(1, 4)):
        put(x + dx, y, 2)

# the houses: 12 x 24 multicolour pixels (3 x 3 characters).
# '.' transparent, 's' snow (white), 'r' roof/door (grey), 'c' the wall
# (colour RAM), 'w' window (background, light blue: it reflects the sky)
HOUSE = [
    "....ssss....",
    "....srrs....",
    "...ssrrss...",
    "...srrrrs...",
    "..ssrrrrss..",
    "..srrrrrrs..",
    ".ssrrrrrrss.",
    ".srrrrrrrrs.",
    "ssrrrrrrrrss",
    "rrrrrrrrrrrr",
    ".cccccccccc.",
    ".cccccccccc.",
    ".cwwccccwwc.",
    ".cwwccccwwc.",
    ".cwwccccwwc.",
    ".cccccccccc.",
    ".cccccccccc.",
    ".cccccccccc.",
    ".cwwcrrcwwc.",
    ".cwwcrrcwwc.",
    ".cwwcrrcwwc.",
    ".ccccrrcccc.",
    ".ccccrrcccc.",
    "ssssssssssss",
]
HV = {"s": 1, "r": 2, "c": 3, "w": 0}


HOUSES = []                             # (column, top row) of each house


def house(cx, cy, colour):
    HOUSES.append((cx, cy))
    for j, line in enumerate(HOUSE):
        for i, ch in enumerate(line):
            if ch != ".":
                put(cx * 4 + i, cy * 8 + j, HV[ch], colour)


COLOURS = [RED, YELLOW, BLUE, GREEN, CYAN, RED, BLUE, YELLOW, GREEN, PURPLE]
k = 0
# the corners of the tree (bottom left) and of the snowman (bottom right)
# stay free of houses
TREE_CORNER = 4
SNOWMAN_CORNER = 35
for top, start, step in ((16, 0, 4), (18, 2, 4), (20, 0, 5)):
    cx = start
    while cx + 3 <= 40:
        lucky = top < 20 or rnd.random() < 0.8
        if top == 20 and cx + 3 > SNOWMAN_CORNER:
            lucky = False
        if top >= 18 and cx < TREE_CORNER:
            lucky = False
        if lucky:
            house(cx, top, COLOURS[k % len(COLOURS)])
            k += 1
        cx += step + (rnd.choice((0, 0, 1)) if top == 20 else 0)

# --- the Christmas tree and the snowman -------------------------------------------
# Multicolour pixels: '.' transparent; tree: 'g' green (11), 'o' a bauble
# (00: the light blue background), 'w' snow on the branches (01), 't' the
# trunk (10), 's' the star (11, its cells yellow: the program makes it
# twinkle); snowman: 'w' snow, 'k' outline, hat, eyes, buttons, arms (10),
# 'r' carrot nose and scarf (11, red).
TREE = [                                # 16 x 40: 4 x 5 characters
    "................",
    ".......ss.......",
    "......ssss......",
    "....ssssssss....",
    ".....ssssss.....",
    "......ssss......",
    ".....ss..ss.....",
    "................",
    ".......gg.......",
    "......gggg......",
    "......ggog......",
    ".....gggggg.....",
    ".....gogggg.....",
    "....gggggggg....",
    "....ggggggog....",
    "...wggggggggw...",
    "......gggg......",
    ".....gggggg.....",
    "....ggoggggg....",
    "....gggggggg....",
    "...gggggggogg...",
    "...gggogggggg...",
    "..gggggggggggg..",
    "..ggggggoggggg..",
    ".wgggggggggggggw",
    ".....gggggg.....",
    "....ggggoggg....",
    "...gggggggggg...",
    "...goggggggog...",
    "..gggggggggggg..",
    "..gggogggggggg..",
    ".gggggggggoggggg",
    "gggggggggggggggg",
    "gggoggggggggoggg",
    "wggggggggggggggw",
    ".......tt.......",
    ".......tt.......",
    "......tttt......",
    "................",
    "................",
]
assert all(len(line) == 16 for line in TREE)
SNOWMAN = [
    "....kkkk....",
    "....kkkk....",
    "...kkkkkk...",
    "...kwwwwk...",
    "...wkwwkw...",
    "...wwwrrr...",
    "...kwwwwk...",
    "...rrrrrr...",
    "..krrwwwwk..",
    ".kwrwwwwwwk.",
    "kkwrwwkwwwkk",
    ".kwwwwwwwwk.",
    "..kwwwkwwk..",
    "...kwwwwk...",
    "..kwwwwwwk..",
    ".kwwwwkwwwk.",
    "kwwwwwwwwwwk",
    "kwwwwwkwwwwk",
    "kwwwwwwwwwwk",
    ".kwwwwwwwwk.",
    "..kkwwwwkk..",
    "....kkkk....",
    "............",
    "............",
]
TREE_PIX = {"g": (3, GREEN), "o": (0, None), "w": (1, None), "t": (2, None),
            "s": (3, YELLOW)}
SNOWMAN_PIX = {"w": (1, None), "k": (2, None), "r": (3, RED)}

# where they stand (column, top row), by placement:
#   front  in the foreground, at the two bottom corners, before the houses
#   shore  on the shore, the sea behind them, above the village
#   mixed  the tree on the shore (left), the snowman in front (right)
PLACES = {
    "front": ((0, 19), (36, 20)),
    "shore": ((1, 12), (35, 13)),
    "mixed": ((1, 12), (36, 20)),
}
DECOR = os.environ.get("MERRY_DECOR", "front")


def draw(art, table, cx, cy):
    for j, line in enumerate(art):
        for i, ch in enumerate(line):
            if ch in table:
                v, colour = table[ch]
                put(cx * 4 + i, cy * 8 + j, v, colour)


(tree_x, tree_y), (man_x, man_y) = PLACES[DECOR]
draw(TREE, TREE_PIX, tree_x, tree_y)
draw(SNOWMAN, SNOWMAN_PIX, man_x, man_y)
# the star's cells: those of the top row with star pixels
STAR_CELLS = [tree_y * 40 + tree_x + k for k in range(len(TREE[0]) // 4)
              if any(line[4 * k:4 * k + 4].count("s") for line in TREE[:8])]

# --- cut the picture into characters -----------------------------------------
chars, char_index = [], {}
screen = [32] * 1000
colours = [WHITE] * 1000


# every column of cells gets a kind of snow and a vertical offset of its
# own, so the four kinds do not repeat in a visible pattern
COL_KIND = [rnd.randrange(4) for _ in range(40)]
COL_SHIFT = [rnd.randrange(4) for _ in range(40)]


def snow_char(cx, cy):
    kind = COL_KIND[cx] + (4 if cy in SEA_ROWS else 0)
    return SNOW_BASE + kind * 4 + (cy + COL_SHIFT[cx]) % 4


for cy in range(24):
    for cx in range(40):
        cell = [pix[cy * 8 + y][cx * 4:cx * 4 + 4] for y in range(8)]
        if all(v is None for row in cell for v in row):
            screen[cy * 40 + cx] = snow_char(cx, cy)
            colours[cy * 40 + cx] = WHITE if cy not in SEA_ROWS else MC + BLUE
            continue
        data = []
        for row in cell:
            b = 0
            for v in row:
                b = b << 2 | (v or 0)
            data.append(b)
        key = tuple(data)
        if key not in char_index:
            char_index[key] = SCENE_FIRST + len(chars)
            chars.append(key)
        screen[cy * 40 + cx] = char_index[key]
        # the cell's colour: the wall (or the sea) that most of its 11
        # pixels belong to
        votes = {}
        for y in range(8):
            for x in range(4):
                o = owner[cy * 8 + y][cx * 4 + x]
                if o is not None and pix[cy * 8 + y][cx * 4 + x] == 3:
                    votes[o] = votes.get(o, 0) + 1
        best = max(votes, key=votes.get) if votes else BLUE
        colours[cy * 40 + cx] = MC + best

# --- the gifts -----------------------------------------------------------------
# The gift character: a box in the cell's colour (11) with a white ribbon
# and bow, on the snow (01). The sprite that falls is the same drawing.
GIFT_CHAR = SCENE_FIRST + len(chars)
chars.append(tuple(sum({"w": 1, "c": 3}[ch] << (6 - 2 * i)
                       for i, ch in enumerate(line)) for line in GIFT))

# Where they land: the cell under each house's door, if it is plain snow
# and the door is in the middle of the screen (the sleigh must have time
# to drop it and see it land before it leaves).
targets = []
for (hx, htop) in HOUSES:
    cx, cy = hx + 1, htop + 3
    if cy > 23:
        continue
    cell = [pix[cy * 8 + y][cx * 4 + x] for y in range(8) for x in range(4)]
    sprite_x = 24 + cx * 8
    if all(v == 1 for v in cell) and 80 <= sprite_x <= 230:
        targets.append((cx, cy))
rnd.shuffle(targets)
assert targets, "no house to bring a gift to"

assert SCENE_FIRST + len(chars) <= 256, "too many characters: %d" % len(chars)


# --- the snow characters -----------------------------------------------------
def sky_column(seed, big):
    """32 hires bytes: a column of 4 characters with a few flakes."""
    r = random.Random(seed)
    col = [0] * 32
    for y in r.sample(range(0, 32, 4), 3 if big else 4):
        y += r.randrange(0, 3)
        x = r.randrange(1, 7)
        if big:                         # a small cross, nearer and faster
            col[y % 32] |= 1 << (7 - x)
            col[(y + 1) % 32] |= 7 << (6 - x)
            col[(y + 2) % 32] |= 1 << (7 - x)
        else:
            col[y % 32] |= 1 << (7 - x)
    return col


def sea_column(seed, big):
    """32 multicolour bytes: sea (11) with white flakes (01)."""
    r = random.Random(seed)
    col = [0xFF] * 32
    for y in r.sample(range(0, 32, 4), 3 if big else 4):
        y += r.randrange(0, 3)
        x = r.randrange(0, 4)
        mask = 3 << (6 - 2 * x)
        col[y % 32] = (col[y % 32] & ~mask) | (1 << (6 - 2 * x))
        if big:
            col[(y + 1) % 32] = (col[(y + 1) % 32] & ~mask) | (1 << (6 - 2 * x))
    return col


# kinds 0, 1: small, slow (rolled every other frame); 2, 3: bigger, fast
snow = []
for kind in range(4):
    snow += sky_column(10 + kind, kind >= 2)
for kind in range(4):
    snow += sea_column(20 + kind, kind >= 2)


# --- the sprites (multicolour: '.' transparent, 'a' $D025 white,
#     'b' the sprite's colour, 'c' $D026 black) -------------------------------
SLEIGH = [                              # facing right: Santa holds the reins
    "............",
    ".....a......",
    "....bb......",
    "...bbbb.....",
    "..aaaaaa....",
    "..acaaca....",
    "..aaaaaa....",
    "..baaaab..c.",
    ".bbbaabbbc..",
    ".bbbbbbbc...",
    "abbcccbbbb.a",
    "abbbbbbbbbba",
    "aaaaaaaaaaaa",
    ".bbbbbbbbbb.",
    ".bbbbbbbbbb.",
    "..bbbbbbbb..",
    "...c....c...",
    "...c....c..c",
    "cccccccccccc",
    "............",
    "............",
]
DEER_A = [                              # galloping, legs stretched
    "............",
    "............",
    "........c.c.",
    ".........cc.",
    ".........bb.",
    ".........bbb",
    "........bbb.",
    "........bb..",
    "a......bbb..",
    "abbbbbbbbb..",
    ".bbbbbbbbb..",
    ".bbbbbbbbb..",
    ".baaaaaabb..",
    ".bb....bb...",
    ".b.b..b..b..",
    "b...b.b...b.",
    "c...c.c...c.",
    "............",
    "............",
    "............",
    "............",
]
DEER_B = DEER_A[:13] + [                # legs gathered
    "..bb...bb...",
    "..b.b..bb...",
    "..bb...b.b..",
    "..cc...c.c..",
    "............",
    "............",
    "............",
    "............",
]
# Near: drawn at double size, in detail. The sleigh is 24 x 42 multicolour
# pixels (2 x 2 sprites); each reindeer 24 x 21, shown with every row
# doubled (Y-expanded), i.e. 2 sprites side by side.
SLEIGH_BIG = [
    "........................",
    "........................",
    "..........a.............",
    ".........aaa............",
    "..........cbb...........",
    "...........bbb..........",
    "..........bbbbb.........",
    ".........bbbbbbb........",
    "........aaaaaaaaa.......",
    "........aaaaaaaaa.......",
    ".........aaaaaaa........",
    ".........acaaaca........",
    ".........aaabaaa........",
    "........aaaaaaaaa.......",
    ".......aaaaaaaaaaa......",
    ".......baaaaaaaaab......",
    "......bbbaaaaaaabbb.....",
    ".....bbbbbaaaaabbbbbc...",
    ".....bbbbbbaaabbbbbb.c..",
    "....bbbbbbbbabbbbbb...c.",
    "....bbbbbbbbbbbbbb.....c",
    "....cccccccaacccccc.....",
    "aa..bbbbbbbbbbbbbb....aa",
    "aba.bbbbbbbbbbbbbb...aba",
    "abaaaaaaaaaaaaaaaaaaaab.",
    "abbbbbbbbbbbbbbbbbbbbba.",
    ".abbbbbbbbbbbbbbbbbbbba.",
    ".abbaaabbbbbbbbbaaabbba.",
    ".abbbbabbbbbbbbabbbbbba.",
    "..abbbbbbbbbbbbbbbbbba..",
    "..aabbbbbbbbbbbbbbbbaa..",
    "...aaaaaaaaaaaaaaaaaa...",
    "....c......c......c.cc..",
    "....c......c......c...c.",
    "....c......c......c...c.",
    ".ccccccccccccccccccccccc",
    "........................",
    "........................",
    "........................",
    "........................",
    "........................",
    "........................",
]


def with_arm(art, pixels):
    """A copy of art with the free arm drawn: (row, column, colour)."""
    out = [list(line) for line in art]
    for r, c, v in pixels:
        out[r][c] = v
    return ["".join(line) for line in out]


# Santa waves with his free arm (the one behind): two positions
SLEIGH_WAVE1 = with_arm(SLEIGH_BIG, [
    (8, 3, "c"), (8, 4, "c"), (9, 3, "c"), (9, 4, "c"),
    (10, 4, "b"), (10, 5, "b"), (11, 4, "b"), (11, 5, "b"),
    (12, 5, "b"), (12, 6, "b"), (13, 5, "b"), (13, 6, "b"),
    (14, 6, "b"), (15, 6, "b")])
SLEIGH_WAVE2 = with_arm(SLEIGH_BIG, [
    (7, 6, "c"), (7, 7, "c"), (8, 6, "c"), (8, 7, "c"),
    (9, 6, "b"), (9, 7, "b"), (10, 6, "b"), (10, 7, "b"),
    (11, 6, "b"), (11, 7, "b"), (12, 6, "b"), (12, 7, "b"),
    (13, 6, "b"), (14, 6, "b"), (15, 6, "b")])

DEER_BIG_A = [
    "..................c.c.c.",
    "...................ccc.c",
    "..................c.cc..",
    "...................bbb..",
    "..................bbcbbb",
    "..................bbbbbc",
    ".................bbbb...",
    "................bbbb....",
    "...a...........bbbb.....",
    "..aabbbbbbbbbbbbbbb.....",
    "...bbbbbbbbbbbbbbbb.....",
    "...bbbbbbbbbbcbbbbb.....",
    "...bbbbbbbbbbcbbbbb.....",
    "...baaaaaaaaaaaaabb.....",
    "....bb.........bb.......",
    "....b.b.......b.b.......",
    "...b...b.....b...b......",
    "..b.....b...b.....b.....",
    ".c.......c.c.......c....",
    "........................",
    "........................",
]
DEER_BIG_B = DEER_BIG_A[:14] + [
    ".....bb.......bbb.......",
    "......bb.....b.bb.......",
    "......b.b....b..b.......",
    ".....b..b.....b..b......",
    ".....c..c.....c..c......",
    "........................",
    "........................",
]
FLAKE_BIG = [                           # hires: 'X' white
    "...X...",
    ".X.X.X.",
    "..XXX..",
    "XXXXXXX",
    "..XXX..",
    ".X.X.X.",
    "...X...",
]
FLAKE_SMALL = [
    "..X..",
    "X.X.X",
    ".XXX.",
    "X.X.X",
    "..X..",
]
SV = {".": 0, "a": 1, "b": 2, "c": 3}


def shrink(art):
    """Half size, for the far sleigh: each 2 x 2 block of multicolour pixels
    becomes one pixel, the colour most of its pixels have (transparent if
    fewer than 2 are drawn)."""
    out = []
    for y in range(0, 21, 2):
        line = ""
        for x in range(0, 12, 2):
            block = [art[yy][xx] for yy in (y, y + 1) if yy < 21
                     for xx in (x, x + 1)]
            drawn = [c for c in block if c != "."]
            if len(drawn) < 2:
                line += "."
            else:
                line += max("abc", key=drawn.count)
        out.append(line + "......")
    return out + ["." * 12] * (21 - len(out))


def parts(art, mirror=False):
    """Cut a big drawing (24 pixels wide, 21 or 42 rows) into sprites:
    top left, top right (, bottom left, bottom right)."""
    if mirror:
        art = [line[::-1] for line in art]
    out = []
    for top in range(0, len(art), 21):
        for left in (0, 12):
            out.append(mc_sprite([line[left:left + 12]
                                  for line in art[top:top + 21]]))
    return out


def mc_sprite(art, mirror=False):
    out = []
    for y in range(21):
        line = art[y]
        if mirror:
            line = line[::-1]
        bits = 0
        for ch in line:
            bits = bits << 2 | SV[ch]
        out += [bits >> 16 & 255, bits >> 8 & 255, bits & 255]
    return out + [0]


def hires_sprite(art):
    out = []
    for y in range(21):
        bits = 0
        if y < len(art):
            for i, ch in enumerate(art[y]):
                if ch == "X":
                    bits |= 1 << (23 - i)
        out += [bits >> 16 & 255, bits >> 8 & 255, bits & 255]
    return out + [0]


SPRITES = [
    ("SPR_SLEIGH_R", mc_sprite(SLEIGH)),
    ("SPR_SLEIGH_L", mc_sprite(SLEIGH, True)),
    ("SPR_DEER_A_R", mc_sprite(DEER_A)),
    ("SPR_DEER_B_R", mc_sprite(DEER_B)),
    ("SPR_DEER_A_L", mc_sprite(DEER_A, True)),
    ("SPR_DEER_B_L", mc_sprite(DEER_B, True)),
    ("SPR_FLAKE_BIG", hires_sprite(FLAKE_BIG)),
    ("SPR_FLAKE_SMALL", hires_sprite(FLAKE_SMALL)),
    # far away: half size (drawn in the left half of the sprite, so the
    # mirrored ones are drawn in the right half)
    ("SPR_SLEIGH_S_R", mc_sprite(shrink(SLEIGH))),
    ("SPR_SLEIGH_S_L", mc_sprite(shrink(SLEIGH), True)),
    ("SPR_DEER_S_A_R", mc_sprite(shrink(DEER_A))),
    ("SPR_DEER_S_B_R", mc_sprite(shrink(DEER_B))),
    ("SPR_DEER_S_A_L", mc_sprite(shrink(DEER_A), True)),
    ("SPR_DEER_S_B_L", mc_sprite(shrink(DEER_B), True)),
]
# the falling gift: the gift character's drawing, the snow left out (the
# ribbon across the box stays white)
GIFT_SPRITE = []
for r, line in enumerate(GIFT):
    GIFT_SPRITE.append("".join(
        "b" if ch == "c" else "a" if r >= 4 and i <= 2 else "."
        for i, ch in enumerate(line)) + "." * 8)
GIFT_SPRITE += ["." * 12] * (21 - len(GIFT_SPRITE))
SPRITES.append(("SPR_GIFT", mc_sprite(GIFT_SPRITE)))
for name, art in (("SLEIGH_W1", SLEIGH_WAVE1), ("SLEIGH_W2", SLEIGH_WAVE2),
                  ("DEER_BIG_A", DEER_BIG_A), ("DEER_BIG_B", DEER_BIG_B)):
    for side, mirror in (("R", False), ("L", True)):
        for k, data in enumerate(parts(art, mirror)):
            SPRITES.append(("SPR_%s_%s%d" % (name, side, k), data))
SPR = {name: n for n, (name, _) in enumerate(SPRITES)}
for art in (SLEIGH_BIG, DEER_BIG_A, DEER_BIG_B):
    assert all(len(line) == 24 for line in art), art


# --- the sleigh at three depths ------------------------------------------------
# Each depth: its sprites (slot by slot: x going right, x going left, y,
# pointers going right (frames A, B) and left (A, B), colour, bob phase),
# how it moves, how high it flies. X offsets are stored + 16, so that the
# far sleigh's mirrored sprites (drawn in their right half) can start a
# little left of the chain.
BIAS = 16
RED_, BROWN_ = RED, BROWN


def slot(dxr, dxl, dy, ra, rb, la, lb, colour, phase, rate=0):
    """rate 0: frames A and B follow the gallop; 1: the wave (slower)."""
    return (dxr + BIAS, dxl + BIAS, dy, ra, rb, la, lb, colour, phase, rate)


def far():
    # half-size drawings: 12 pixels wide; mirrored ones 12 pixels to the right
    S, D = "SPR_SLEIGH_S_", "SPR_DEER_S_"
    return dict(
        slots=[slot(0, 26 - 12, 0, SPR[S + "R"], SPR[S + "R"], SPR[S + "L"],
                    SPR[S + "L"], RED_, 0),
               slot(13, 13 - 12, 0, SPR[D + "A_R"], SPR[D + "B_R"],
                    SPR[D + "A_L"], SPR[D + "B_L"], BROWN_, 24),
               slot(26, 0 - 12, 0, SPR[D + "B_R"], SPR[D + "A_R"],
                    SPR[D + "B_L"], SPR[D + "A_L"], BROWN_, 48)],
        width=38, speed=0, anim=4, xexp=0x40, yexp=0x40, mc=0x0F,
        heights=(86, 90, 94, 88),
        bob=(0, 0, 1, 1, 1, 1, 0, 0, 0, 0, -1, -1, -1, -1, 0, 0))


def middle():
    return dict(
        slots=[slot(0, 52, 0, SPR["SPR_SLEIGH_R"], SPR["SPR_SLEIGH_R"],
                    SPR["SPR_SLEIGH_L"], SPR["SPR_SLEIGH_L"], RED_, 0),
               slot(26, 26, 0, SPR["SPR_DEER_A_R"], SPR["SPR_DEER_B_R"],
                    SPR["SPR_DEER_A_L"], SPR["SPR_DEER_B_L"], BROWN_, 24),
               slot(52, 0, 0, SPR["SPR_DEER_B_R"], SPR["SPR_DEER_A_R"],
                    SPR["SPR_DEER_B_L"], SPR["SPR_DEER_A_L"], BROWN_, 48)],
        width=76, speed=1, anim=3, xexp=0x40, yexp=0x40, mc=0x0F,
        heights=(60, 66, 72, 78),
        bob=(0, 1, 1, 2, 2, 2, 1, 1, 0, -1, -1, -2, -2, -2, -1, -1))


def near():
    sl = []
    # the sleigh: 4 sprites; going left its mirrored halves swap places.
    # Frames A and B: Santa waving.
    for k, (dx, dy) in enumerate(((0, 0), (24, 0), (0, 21), (24, 21))):
        sl.append(slot(dx, 104 + dx, dy,
                       SPR["SPR_SLEIGH_W1_R%d" % k], SPR["SPR_SLEIGH_W2_R%d" % k],
                       SPR["SPR_SLEIGH_W1_L%d" % k], SPR["SPR_SLEIGH_W2_L%d" % k],
                       RED_, 0, rate=1))
    # the reindeer: 2 sprites each, the second out of step
    for d, (xr, xl, phase) in enumerate(((52, 52, 24), (104, 0, 48))):
        a, b = ("A", "B") if d == 0 else ("B", "A")
        for k in (0, 1):
            sl.append(slot(xr + 24 * k, xl + 24 * k, 0,
                           SPR["SPR_DEER_BIG_%s_R%d" % (a, k)],
                           SPR["SPR_DEER_BIG_%s_R%d" % (b, k)],
                           SPR["SPR_DEER_BIG_%s_L%d" % (a, k)],
                           SPR["SPR_DEER_BIG_%s_L%d" % (b, k)],
                           BROWN_, phase))
    return dict(slots=sl, width=152, speed=2, anim=2, xexp=0x00, yexp=0xF0,
                mc=0xFF, heights=(84, 90, 96, 102),
                bob=(0, 1, 2, 3, 3, 3, 2, 1, 0, -1, -2, -3, -3, -3, -2, -1))


DEPTHS = [far(), middle(), near()]
DEPTH_SEQ = (1, 2, 1, 0)                # middle, near, middle, far, ...


# --- writing scene.s ---------------------------------------------------------
def rows_of(data, n=16):
    for k in range(0, len(data), n):
        yield "        .byte " + ", ".join("$%02X" % b for b in data[k:k + n])


def main():
    L = []
    w = L.append
    w("; scene.s - the picture of merry-christmas-26, included by merry.s")
    w(";")
    w("; GENERATED by tools/merry-christmas-26/scene.py: do not edit by hand;")
    w("; change the drawing there and run `make merry-scene`.")
    w("")
    w("SNOW_BASE   = %d            ; 8 columns of 4 characters: 256 bytes" % SNOW_BASE)
    w("SCENE_FIRST = %d            ; the scene's own characters" % SCENE_FIRST)
    w("SCENE_CHARS = %d            ; how many" % len(chars))
    for n, (name, _) in enumerate(SPRITES):
        w("%-15s = %d" % (name, n))
    w("")
    w("        .segment \"RODATA\"")
    w("")
    w("; the snow: 4 columns over the sky (hires), 4 over the sea (multicolour)")
    w("snow_chars:")
    L += rows_of(snow)
    w("scene_chars:")
    for c in chars:
        w("        .byte " + ", ".join("$%02X" % b for b in c))
    w("; the screen, row by row")
    w("scene_screen:")
    for r in range(25):
        L += rows_of(screen[r * 40:(r + 1) * 40], 20)
    w("scene_colours:")
    for r in range(25):
        L += rows_of(colours[r * 40:(r + 1) * 40], 20)
    w("; the sleigh at three depths: 0 far, 1 middle, 2 near (see scene.py)")
    w("CH_BIAS = %d                  ; added to the X offsets" % BIAS)
    w("depth_seq:  .byte " + ", ".join(map(str, DEPTH_SEQ)))
    for key, fmt in (("count", None), ("speed", None), ("anim", None),
                     ("xexp", None), ("yexp", None), ("mc", None)):
        vals = [len(d["slots"]) if key == "count" else d[key] for d in DEPTHS]
        w("ch_%-8s .byte %s" % (key + ":", ", ".join("$%02X" % v for v in vals)))
    w("ch_left_lo: .byte " + ", ".join("<(%d)" % (-d["width"] - 1) for d in DEPTHS))
    w("ch_left_hi: .byte " + ", ".join(">(%d)" % (-d["width"] - 1) for d in DEPTHS))
    w("ch_y:       .byte " + ", ".join(str(h) for d in DEPTHS for h in d["heights"]))
    w("ch_bob:")
    for d in DEPTHS:
        w("        .byte " + ", ".join(str(b & 255) for b in d["bob"]))
    names = ("dxr", "dxl", "dy", "pra", "prb", "pla", "plb", "col", "phase",
             "rate")
    for f, name in enumerate(names):
        vals = []
        for d in DEPTHS:
            row = [sl[f] for sl in d["slots"]] + [0] * (8 - len(d["slots"]))
            if name in ("pra", "prb", "pla", "plb"):
                row = ["SPR_BASE+%d" % v for v in row]
            vals.append(", ".join(str(v) for v in row))
        w("ch_%s:" % name)
        for v in vals:
            w("        .byte " + v)
    w("")
    w("; the Christmas tree's star: its cells in colour RAM (placement: %s)" % DECOR)
    w("STAR_CELLS = %d" % len(STAR_CELLS))
    w("star_lo: .byte " + ", ".join("<%d" % c for c in STAR_CELLS))
    w("star_hi: .byte " + ", ".join(">%d" % c for c in STAR_CELLS))
    w("")
    w("; the gifts: the cell in front of a door, where each one lands")
    w("GIFT_CHAR = %d" % GIFT_CHAR)
    w("GIFTS = %d" % len(targets))
    w("; the sleigh (middle depth) drops it when its X is gift_rel")
    w("gift_rel_lo:  .byte " + ", ".join("<%d" % (24 + cx * 8 - 9) for cx, cy in targets))
    w("gift_rel_hi:  .byte " + ", ".join(">%d" % (24 + cx * 8 - 9) for cx, cy in targets))
    w("gift_x:       .byte " + ", ".join(str(24 + cx * 8) for cx, cy in targets))
    w("gift_land:    .byte " + ", ".join(str(50 + cy * 8) for cx, cy in targets))
    w("gift_cell_lo: .byte " + ", ".join("<%d" % (cy * 40 + cx) for cx, cy in targets))
    w("gift_cell_hi: .byte " + ", ".join(">%d" % (cy * 40 + cx) for cx, cy in targets))
    w("")
    w("; the sprites, 64 bytes each")
    w("sprite_data:")
    for name, data in SPRITES:
        w("; %s" % name)
        L += rows_of(data)
    w("sprite_data_end:")
    w("")
    w("        .segment \"CODE\"")
    with open(OUT, "w") as f:
        f.write("\n".join(L) + "\n")
    print("Wrote %s: %d scene characters (of %d), %d sprites" %
          (os.path.relpath(OUT), len(chars), 256 - SCENE_FIRST, len(SPRITES)))


if __name__ == "__main__":
    main()
