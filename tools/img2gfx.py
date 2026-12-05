#!/usr/bin/env python3
"""
img2gfx.py - turn a picture into strips of colour for the Chiplab GFX chip.

The GFX chip (docs/gfx-chip.md) draws 320x200 pixels in the 16 C64 colours,
but it has no "pixel" command: it draws lines and filled rectangles. A
picture is therefore drawn as horizontal strips of one colour, one
FILL_RECT each. This script does the conversion:

  1. fits the picture on the 320x200 screen (--fit);
  2. reduces it to a grid of blocks, --scale pixels wide and high
     (--scale 2: 160x100 blocks of 2x2 pixels, the default);
  3. stretches the contrast and boosts the saturation: the C64 palette is
     dull, and without this red comes out as salmon (--cut, --sat);
  4. picks, for every block, the nearest of the 16 colours (CIELAB distance),
     with Floyd-Steinberg dithering by default (--dither);
  5. writes the strips as a binary file that chiplab/photo.s draws.

    python3 tools/img2gfx.py picture.png -o chiplab/photo.gfx --preview p.png
    make photo-data IMG=picture.png

The cost on the board is the number of strips (about 91 cycles each, at
0.86 kHz): dithering gives more tones but many more strips. The script prints
the estimate. Needs pygame-ce, which `make setup` installs.

Output format (.gfx), always for the full 320x200 screen:
    byte 0       h     height in pixels of every strip row (= --scale)
    byte 1       rows  number of strip rows (200 / h)
    then, for each row, strips from left to right until x reaches 320:
        byte     w     width in pixels, 1-255
        byte     c     colour, 0-15
A strip is FILL_RECT(x, y, w, h) with PEN = c; the rows follow each other
from the top, h pixels apart.
"""
import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gfx_chip                                  # palette and PNG writer

W, H = gfx_chip.WIDTH, gfx_chip.HEIGHT
PALETTE = gfx_chip.PALETTE
SCALES = (1, 2, 4, 5, 8, 10)                     # they divide both 320 and 200
CYCLES_PER_STRIP = 91                            # measured with chiplab/photo.s
BOARD_HZ = 860                                   # clock cycles per second
ROM_LIMIT = 32000                                # of the 32762 bytes of ROM


# --- colour -----------------------------------------------------------------

def _linear(v):
    v /= 255.0
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


LINEAR = [_linear(i) for i in range(256)]


def lab(r, g, b):
    """sRGB (0-255) to CIELAB, D65."""
    r, g, b = LINEAR[r], LINEAR[g], LINEAR[b]
    x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
    y = 0.2126 * r + 0.7152 * g + 0.0722 * b
    z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883

    def f(t):
        return t ** (1 / 3) if t > 0.008856 else 7.787 * t + 16 / 116
    fx, fy, fz = f(x), f(y), f(z)
    return 116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)


PALETTE_LAB = [lab(*c) for c in PALETTE]


def nearest(r, g, b):
    """Index of the palette colour nearest to (r, g, b), which may be float
    and outside 0-255 (dithering error): it is clamped."""
    r = 0 if r < 0 else 255 if r > 255 else int(r + 0.5)
    g = 0 if g < 0 else 255 if g > 255 else int(g + 0.5)
    b = 0 if b < 0 else 255 if b > 255 else int(b + 0.5)
    L, a, bb = lab(r, g, b)
    best, best_d = 0, 1e30
    for i, (pl, pa, pb) in enumerate(PALETTE_LAB):
        d = (L - pl) ** 2 + (a - pa) ** 2 + (bb - pb) ** 2
        if d < best_d:
            best, best_d = i, d
    return best


# --- reading and fitting the picture -------------------------------------------

def load_grid(path, scale, fit, bg):
    """The picture as a grid of (r, g, b) tuples, gw x gh, or None where the
    picture does not reach (bars of the --bg colour)."""
    os.environ.setdefault("PYGAME_HIDE_SUPPORT_PROMPT", "1")
    try:
        import pygame
    except ImportError:
        sys.exit("img2gfx needs pygame-ce: run `make setup`")
    try:
        picture = pygame.image.load(path)
    except (pygame.error, OSError) as e:
        sys.exit(f"{path}: {e}")
    sw, sh = picture.get_size()
    gw, gh = W // scale, H // scale

    # alpha, palettes: flatten onto black in a plain 24-bit surface
    flat = pygame.Surface((sw, sh), 0, 24)
    flat.fill((0, 0, 0))
    flat.blit(picture, (0, 0))

    if fit == "stretch":
        nw, nh = gw, gh
    else:
        k = min(gw / sw, gh / sh) if fit == "contain" else max(gw / sw, gh / sh)
        nw, nh = max(1, round(sw * k)), max(1, round(sh * k))
    if (nw, nh) != (sw, sh):
        flat = pygame.transform.smoothscale(flat, (nw, nh))
    data = pygame.image.tobytes(flat, "RGB")

    grid = [[None] * gw for _ in range(gh)]
    ox, oy = (gw - nw) // 2, (gh - nh) // 2      # negative when cropping
    for y in range(gh):
        for x in range(gw):
            sx, sy = x - ox, y - oy
            if 0 <= sx < nw and 0 <= sy < nh:
                i = (sy * nw + sx) * 3
                grid[y][x] = (data[i], data[i + 1], data[i + 2])
    return grid


def enhance(grid, cut, sat):
    """Contrast stretch per channel (like Photoshop's auto levels, ignoring the
    `cut` percent darkest and brightest values) and saturation boost."""
    pixels = [p for row in grid for p in row if p is not None]
    if not pixels:
        return
    lut = []
    for ch in range(3):
        hist = [0] * 256
        for p in pixels:
            hist[p[ch]] += 1
        limit = len(pixels) * cut / 100.0
        lo, acc = 0, 0
        while lo < 255 and acc + hist[lo] <= limit:
            acc += hist[lo]
            lo += 1
        hi, acc = 255, 0
        while hi > 0 and acc + hist[hi] <= limit:
            acc += hist[hi]
            hi -= 1
        if hi <= lo:
            lut.append(list(range(256)))
        else:
            lut.append([min(255.0, max(0.0, (v - lo) * 255.0 / (hi - lo)))
                        for v in range(256)])
    for y, row in enumerate(grid):
        for x, p in enumerate(row):
            if p is None:
                continue
            r, g, b = lut[0][p[0]], lut[1][p[1]], lut[2][p[2]]
            gray = 0.299 * r + 0.587 * g + 0.114 * b
            row[x] = tuple(min(255.0, max(0.0, gray + sat * (c - gray)))
                           for c in (r, g, b))


# --- quantising ---------------------------------------------------------------

def quantise(grid, dither, bg):
    gh, gw = len(grid), len(grid[0])
    idx = [[bg] * gw for _ in range(gh)]
    if dither == "none":
        for y in range(gh):
            for x in range(gw):
                if grid[y][x] is not None:
                    idx[y][x] = nearest(*grid[y][x])
        return idx
    # Floyd-Steinberg, alternating direction; the bars are never touched
    work = [[list(p) if p is not None else None for p in row] for row in grid]
    for y in range(gh):
        step = 1 if y % 2 == 0 else -1
        for x in (range(gw) if step == 1 else range(gw - 1, -1, -1)):
            p = work[y][x]
            if p is None:
                continue
            i = nearest(*p)
            idx[y][x] = i
            err = [p[c] - PALETTE[i][c] for c in range(3)]
            for dx, dy, k in ((step, 0, 7 / 16), (-step, 1, 3 / 16),
                              (0, 1, 5 / 16), (step, 1, 1 / 16)):
                xx, yy = x + dx, y + dy
                if 0 <= xx < gw and 0 <= yy < gh and work[yy][xx] is not None:
                    q = work[yy][xx]
                    q[0] += err[0] * k
                    q[1] += err[1] * k
                    q[2] += err[2] * k
    return idx


def clean(idx, passes):
    """Majority filter: a block that 5 or more of its 3x3 neighbourhood
    disagree with takes their colour. Fewer isolated blocks, fewer strips."""
    gh, gw = len(idx), len(idx[0])
    for _ in range(passes):
        out = [row[:] for row in idx]
        for y in range(1, gh - 1):
            for x in range(1, gw - 1):
                count = {}
                for yy in (y - 1, y, y + 1):
                    for xx in (x - 1, x, x + 1):
                        c = idx[yy][xx]
                        count[c] = count.get(c, 0) + 1
                best = max(count, key=lambda c: (count[c], c == idx[y][x]))
                if count[best] >= 5:
                    out[y][x] = best
        idx = out
    return idx


# --- strips -----------------------------------------------------------------

def encode(idx, scale):
    """The .gfx bytes and the number of strips."""
    gw = len(idx[0])
    longest = 255 - 255 % scale                  # widest strip, a multiple of scale
    out = bytearray([scale, len(idx)])
    strips = 0
    for row in idx:
        x = 0
        while x < gw:
            c, n = row[x], 1
            while x + n < gw and row[x + n] == c:
                n += 1
            x += n
            pixels = n * scale
            while pixels > 0:
                w = min(pixels, longest)
                out += bytes([w, c])
                pixels -= w
                strips += 1
    return bytes(out), strips


def expand(idx, scale):
    """The 320x200 screen (colour indices, like GfxChip.screen) that the
    strips draw."""
    screen = bytearray(W * H)
    for gy, row in enumerate(idx):
        line = bytearray()
        for c in row:
            line += bytes([c]) * scale
        for k in range(scale):
            y = gy * scale + k
            screen[y * W:(y + 1) * W] = line
    return screen


def convert(path, scale=2, dither="fs", sat=1.6, cut=1.0, passes=0,
            fit="contain", bg=0):
    """Everything: returns (gfx bytes, strips, 320x200 screen)."""
    grid = load_grid(path, scale, fit, bg)
    enhance(grid, cut, sat)
    idx = quantise(grid, dither, bg)
    if passes:
        idx = clean(idx, passes)
    data, strips = encode(idx, scale)
    return data, strips, expand(idx, scale)


# --- command line -----------------------------------------------------------

def main():
    ap = argparse.ArgumentParser(
        description="Turn a picture into strips for the Chiplab GFX chip "
                    "(see the top of this file).")
    ap.add_argument("image", help="PNG, JPEG, GIF, BMP... (anything pygame reads)")
    ap.add_argument("-o", "--output", default="photo.gfx",
                    help="strips file for chiplab/photo.s (default: photo.gfx)")
    ap.add_argument("-p", "--preview", metavar="PNG",
                    help="also save what the chip will draw, as a 320x200 PNG")
    ap.add_argument("--scale", type=int, default=2, choices=SCALES,
                    help="block size in pixels: 1 = full detail, 2 = 160x100 "
                         "blocks (default), 4, 5, 8, 10 = coarser and faster")
    ap.add_argument("--dither", choices=("fs", "none"), default="fs",
                    help="fs = Floyd-Steinberg (default), none = flat areas")
    ap.add_argument("--sat", type=float, default=1.6,
                    help="saturation boost, 1 = none (default 1.6)")
    ap.add_argument("--cut", type=float, default=1.0,
                    help="%% of darkest/brightest values ignored when "
                         "stretching the contrast, 0 = keep (default 1)")
    ap.add_argument("--clean", type=int, default=0, metavar="N",
                    help="N passes of the majority filter, for --dither none")
    ap.add_argument("--fit", choices=("contain", "cover", "stretch"),
                    default="contain",
                    help="contain = whole picture with bars (default), "
                         "cover = fill the screen and crop, stretch = distort")
    ap.add_argument("--bg", type=int, default=0, choices=range(16),
                    metavar="0-15", help="colour of the bars (default 0, black)")
    a = ap.parse_args()

    data, strips, screen = convert(a.image, a.scale, a.dither, a.sat, a.cut,
                                   a.clean, a.fit, a.bg)
    seconds = strips * CYCLES_PER_STRIP / BOARD_HZ
    print(f"{a.image}: {W // a.scale}x{H // a.scale} blocks of "
          f"{a.scale}x{a.scale} pixels, dither {a.dither}")
    print(f"{strips} strips, {len(data)} bytes; about {seconds / 60:.0f} "
          f"minutes on the board ({CYCLES_PER_STRIP} cycles per strip, "
          f"{BOARD_HZ} cycles per second)")
    if len(data) > ROM_LIMIT:
        sys.exit(f"error: {len(data)} bytes do not fit in the 32 KB ROM of the "
                 "Chiplab image. Try a larger --scale, or --dither none "
                 "with --clean 2.")
    with open(a.output, "wb") as f:
        f.write(data)
    print(f"wrote {a.output}")
    if a.preview:
        gfx_chip.write_png(a.preview, screen)
        print(f"wrote {a.preview}")


if __name__ == "__main__":
    main()
