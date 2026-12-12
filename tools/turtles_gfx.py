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

CHAR_GROUPS = [("SAND", SAND), ("JUNGLE", JUNGLE), ("EDGE", EDGE),
               ("FOAM", FOAM), ("SEA", SEA)]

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


def frame(top, legs):
    rows = top + legs
    return rows + ["." * 12] * (21 - len(rows))


def mirror(rows):
    return [r[::-1] for r in rows]


# body frames, in the order the game expects: facing * 2 + step
FACINGS = [
    ("DOWN", [frame(TOP_DOWN, LEGS_FRONT[0]), frame(TOP_DOWN, LEGS_FRONT[1])]),
    ("UP", [frame(TOP_UP, LEGS_FRONT[0]), frame(TOP_UP, LEGS_FRONT[1])]),
    ("RIGHT", [frame(TOP_RIGHT, LEGS_SIDE[0]), frame(TOP_RIGHT, LEGS_SIDE[1])]),
    ("LEFT", [mirror(frame(TOP_RIGHT, LEGS_SIDE[0])),
              mirror(frame(TOP_RIGHT, LEGS_SIDE[1]))]),
]

BODY_BITS = {".": 0, "b": 0, "s": 1, "g": 2, "h": 3}


def char_bytes(rows):
    out = []
    for r in rows:
        assert len(r) == 4, r
        v = 0
        for c in r:
            v = (v << 2) | (0 if c == "." else int(c))
        out.append(v)
    return out


def sprite_bytes(rows, overlay):
    out = []
    for r in rows:
        assert len(r) == 12, r
        v = 0
        for c in r:
            if overlay:
                v = (v << 2) | (3 if c == "b" else 0)
            else:
                v = (v << 2) | BODY_BITS[c]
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
    lines.append("NOURCHARS   = %d" % (code - 64))
    lines.append("")
    for i, (name, _) in enumerate(FACINGS):
        lines.append("F_%-9s = %d" % (name, i))
    nframes = sum(len(f) for _, f in FACINGS)
    lines.append("NKIMFRAMES  = %d          ; body frames; the overlays follow" % nframes)
    lines.append("")

    lines.append("our_chars:")
    for name, group in CHAR_GROUPS:
        for i, ch in enumerate(group):
            lines.append(hexrow(char_bytes(ch)) + "   ; %s %d" % (name.lower(), i))
    lines.append("")

    lines.append("; Kim: %d body frames (multicolour), then the same %d as hires overlays"
                 % (nframes, nframes))
    lines.append("kim_frames:")
    for overlay in (False, True):
        for name, frames in FACINGS:
            for i, rows in enumerate(frames):
                bs = sprite_bytes(rows, overlay)
                lines.append("        ; %s %s %d" % ("overlay" if overlay else "body",
                                                     name.lower(), i))
                for k in range(0, 64, 16):
                    lines.append(hexrow(bs[k:k + 16]))
    lines.append("")

    with open(args.output, "w") as f:
        f.write("\n".join(lines))
    print("Wrote %s: %d characters, %d sprite frames" % (args.output, code - 64, nframes * 2))


if __name__ == "__main__":
    main()
