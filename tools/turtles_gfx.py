#!/usr/bin/env python3
"""Graphics of Defend the Turtles, drawn as text, turned into apps/turtles/gfx.s.

    make turtles-gfx
    python3 tools/turtles_gfx.py [-o apps/turtles/gfx.s]

Characters are multicolour: 4 pixels per row, 2 bits each.
    .  %00  background ($D021): the sand
    1  %01  $D022: sand speckles, jungle texture
    2  %10  $D023: foam
    3  %11  colour RAM of the cell (colours 0-7 only): jungle, sea

Kim is two sprites: a multicolour body and a hires overlay on top of it.
    .  transparent
    s  %01  $D025, shared by all multicolour sprites: skin and shorts
    g  %10  the body sprite's own colour: the shirt
    h  %11  $D026, shared: hair, belt, outlines (black)
    b  the overlay sprite (hires, its own colour): the shoes

The crab is one multicolour sprite (see CRAB_TOP).

The art is 12 multicolour pixels wide (24 screen pixels) and up to 21 rows.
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
    ["3313", "3333", "1333", "3331", "3133", "3333", "3313", "1333"],
    ["3333", "3133", "3331", "1333", "3333", "3313", "1333", "3331"],
    ["3133", "3333", "3313", "3333", "1331", "3333", "3133", "3333"],
    ["3333", "1333", "3333", "3313", "3333", "3133", "3331", "1333"],
]

# the bottom of the jungle, ragged over the sand
EDGE = [
    ["3333", "3133", "3333", "1331", ".33.", "..3.", "....", "...."],
    ["3313", "3333", "3331", "33..", "3...", "1...", "....", "...."],
    ["3333", "1333", ".333", "..31", "...3", "....", "....", "...."],
    ["3333", "3331", "3333", "3333", "1333", ".33.", "..1.", "...."],
]

# the shore: sand, a line of foam, the sea
FOAM = [
    ["....", "...1", "....", "2..2", "2222", "3223", "3333", "3323"],
    ["....", "....", "1...", "..22", "2222", "2233", "3333", "3333"],
    ["....", "..1.", "22..", "2222", "3222", "3332", "3333", "2333"],
    ["....", "....", "...2", "2222", "2223", "3333", "3233", "3333"],
]

SEA = [
    ["3333", "3333", "3323", "3333", "3333", "2333", "3333", "3333"],
    ["3333", "3332", "3333", "3333", "3333", "3333", "3233", "3333"],
    ["3333", "3333", "3333", "3333", "3333", "3333", "3333", "3333"],
    ["3333", "3223", "2333", "3333", "3333", "3333", "3333", "3333"],
]

# the tracks of the flippers, left behind on the sand
TRAIL = [
    ["1...", "....", "1...", "....", "1...", "....", "1...", "...."],   # left
    ["....", "...1", "....", "...1", "....", "...1", "....", "...1"],   # right
]

CHAR_GROUPS = [("SAND", SAND), ("JUNGLE", JUNGLE), ("EDGE", EDGE),
               ("FOAM", FOAM), ("SEA", SEA), ("TRAIL", TRAIL)]

# a hires character for the status line: a turtle, one per life
#   #  the colour of the cell (colour RAM, below 8: hires)
ICON = [
    "...##...",
    "#.####.#",
    ".######.",
    "..####..",
    ".######.",
    "#.####.#",
    "...##...",
    "........",
]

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

TOP_DOWN = [            # head and body, seen from the front
    "....hhhh....",
    "...hhhhhh...",
    "...hhhhhhh..",
    "...hsssshh..",
    "....ssss.h..",
    ".....ss.....",
    "...gggggg...",
    "..gggggggg..",
    ".sggggggggs.",
    ".sggggggggs.",
    ".s.gggggg.s.",
    "...hhhhhh...",
    "...ssssss...",
]
TOP_UP = [              # from the back: hair and ponytail
    "....hhhh....",
    "...hhhhhh...",
    "...hhhhhh...",
    "...hhhhhh...",
    "....hhhh....",
    ".....hh.....",
    "...gggggg...",
    "..gggggggg..",
    ".sggggggggs.",
    ".sggggggggs.",
    ".s.gggggg.s.",
    "...hhhhhh...",
    "...ssssss...",
]
LEGS_FRONT = [
    ["...ss..ss...",      # standing
     "...ss..ss...",
     "...ss..ss...",
     "...ss..ss...",
     "..bbb..bbb.."],
    ["...ss..ss...",      # a step
     "...ss..ss...",
     "..bbb..ss...",
     ".......ss...",
     "......bbb..."],
]
TOP_RIGHT = [           # seen from the side, walking right
    "....hhhh....",
    "...hhhhhh...",
    "..hhhhhsss..",
    ".hhhhhssss..",
    ".h..hssss...",
    "......ss....",
    ".....ggg....",
    "....ggggg...",
    "....gggggg..",
    "....ggggsss.",
    "....ggggg...",
    "....hhhhh...",
    "....sssss...",
]
LEGS_SIDE = [
    ["....ss.ss...",
     "....ss.ss...",
     "....ss.ss...",
     "....ss.ss...",
     "...bbbbbbb.."],
    ["...ss...ss..",
     "..ss.....ss.",
     "..ss.....ss.",
     ".ss......ss.",
     "bbb......bbb"],
]


# shooing: arms up, clapping (standing legs)
TOP_DOWN_SHOO = [
    "....hhhh....",
    "...hhhhhh...",
    "...hhhhhhh..",
    "...hsssshh..",
    "s...ssss.h.s",
    ".s...ss...s.",
    "..sggggggs..",
    "..gggggggg..",
    "...gggggg...",
    "...gggggg...",
    "...gggggg...",
    "...hhhhhh...",
    "...ssssss...",
]
TOP_UP_SHOO = [
    "....hhhh....",
    "...hhhhhh...",
    "...hhhhhh...",
    "...hhhhhh...",
    "s...hhhh...s",
    ".s...hh...s.",
    "..sggggggs..",
    "..gggggggg..",
    "...gggggg...",
    "...gggggg...",
    "...gggggg...",
    "...hhhhhh...",
    "...ssssss...",
]
TOP_RIGHT_SHOO = [
    "....hhhh....",
    "...hhhhhh...",
    "..hhhhhsss..",
    ".hhhhhssss.s",
    ".h..hssss.s.",
    "......ss.s..",
    ".....gggs...",
    "....ggggg...",
    "....gggggg..",
    "....gggggg..",
    "....ggggg...",
    "....hhhhh...",
    "....sssss...",
]


def frame(top, legs):
    rows = top + legs
    return rows + ["." * 12] * (21 - len(rows))


def mirror(rows):
    return [r[::-1] for r in rows]


# body frames, in the order the game expects: facing * 2 + step, then the
# shooing frames (8 + facing)
FACINGS = [
    ("DOWN", [frame(TOP_DOWN, LEGS_FRONT[0]), frame(TOP_DOWN, LEGS_FRONT[1])]),
    ("UP", [frame(TOP_UP, LEGS_FRONT[0]), frame(TOP_UP, LEGS_FRONT[1])]),
    ("RIGHT", [frame(TOP_RIGHT, LEGS_SIDE[0]), frame(TOP_RIGHT, LEGS_SIDE[1])]),
    ("LEFT", [mirror(frame(TOP_RIGHT, LEGS_SIDE[0])),
              mirror(frame(TOP_RIGHT, LEGS_SIDE[1]))]),
]

SHOO = [
    ("DOWN", frame(TOP_DOWN_SHOO, LEGS_FRONT[0])),
    ("UP", frame(TOP_UP_SHOO, LEGS_FRONT[0])),
    ("RIGHT", frame(TOP_RIGHT_SHOO, LEGS_SIDE[0])),
    ("LEFT", mirror(frame(TOP_RIGHT_SHOO, LEGS_SIDE[0]))),
]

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


def crab_frames():
    out = []
    for top in (CRAB_TOP, CRAB_CARRY_TOP):
        for legs in CRAB_LEGS:
            rows = top + legs
            out.append(rows + ["." * 12] * (21 - len(rows)))
    return out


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

    lines = ["; gfx.s - Defend the Turtles: characters and sprites",
             "; Generated by tools/turtles_gfx.py: edit the art there, then",
             "; make turtles-gfx. Do not edit by hand.", ""]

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
    lines.append("NOURCHARS   = %d" % (code - 64))
    lines.append("")
    for i, (name, _) in enumerate(FACINGS):
        lines.append("F_%-9s = %d" % (name, i))
    lines.append("F_SHOO      = 8           ; + facing: the shooing frames")
    nframes = sum(len(f) for _, f in FACINGS) + len(SHOO)
    lines.append("NKIMFRAMES  = %d          ; body frames; the overlays follow" % nframes)
    lines.append("FR_CRAB     = %d          ; the crab's frames: walking 0, 1, carrying 0, 1"
                 % (2 * nframes))
    lines.append("NFRAMES     = %d" % (2 * nframes + 4))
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
        named += [("shoo %s" % n.lower(), rows) for n, rows in SHOO]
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
    lines.append("")

    with open(args.output, "w") as f:
        f.write("\n".join(lines))
    print("Wrote %s: %d characters, %d sprite frames" % (args.output, code - 64, nframes * 2 + 4))
    assert code <= 256, "too many characters"


if __name__ == "__main__":
    main()
