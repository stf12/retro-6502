#!/usr/bin/env python3
"""snapshot.py - pictures of merry-christmas-26 without VICE.

Runs the demo's own 6502 code in py65: its start-up, then its two raster
interrupts once per frame, as the KERNAL would call them. After a given
number of frames it draws the screen the way the VIC-II would: multicolour
text mode, the colours of the scroller's band, sprites (multicolour and
hires, expanded), the 38 columns of the band. A check of the program, not
an emulator: no timing, no badlines, no character ROM (the letters are
drawn with a stand-in font).

    snapshot.py build/merry-christmas-26.prg build/merry.lbl out.png FRAME [FRAME ...]
    snapshot.py --scale 1 ...       real size: 384 x 272, as a VICE screenshot

With several frames, several pictures: out-0100.png, out-0400.png, ...
The pictures are twice the real size unless --scale says otherwise.
Needs py65 and pillow.
"""

import sys

from PIL import Image, ImageDraw, ImageFont
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

PALETTE = [(0, 0, 0), (255, 255, 255), (136, 57, 50), (103, 182, 189),
           (139, 63, 150), (85, 160, 73), (64, 49, 141), (191, 206, 114),
           (139, 84, 41), (87, 66, 0), (184, 105, 98), (80, 80, 80),
           (120, 120, 120), (148, 224, 137), (120, 105, 196), (159, 159, 159)]
BORDER_X, BORDER_Y = 32, 35             # border around the 320 x 200 window
BORDER_BOTTOM = 37                      # 384 x 272, as VICE's PAL screenshots


def labels(path):
    out = {}
    for line in open(path):
        parts = line.split()
        if len(parts) == 3 and parts[0] == "al":
            out[parts[2].lstrip(".")] = int(parts[1], 16)
    return out


def stand_in_font():
    """8 x 8 glyphs for screen codes 0-63, drawn with Pillow's font."""
    font = ImageFont.load_default()
    glyphs = []
    for code in range(64):
        ch = "@" if code == 0 else chr(64 + code) if code < 27 else \
            " " if code < 33 else chr(code)
        im = Image.new("1", (8, 8))
        ImageDraw.Draw(im).text((1, -2), ch, font=font, fill=1)
        glyphs += [sum(im.getpixel((x, y)) << (7 - x) for x in range(8))
                   for y in range(8)]
    return glyphs


class Demo:
    def __init__(self, prg, lbl):
        self.lab = labels(lbl)
        data = open(prg, "rb").read()
        load = data[0] | data[1] << 8
        self.mem = mem = ObservableMemory()
        for i, b in enumerate(data[2:]):
            mem[load + i] = b
        for i, b in enumerate(stand_in_font()):      # the "character ROM"
            mem[0xD000 + i] = b
        mem[0xDC01] = 0xFF                           # no key pressed
        for i, b in enumerate((0x68, 0xA8, 0x68, 0xAA, 0x68, 0x40)):
            mem[0xEA81 + i] = b                      # the KERNAL's IRQ end
        self.mpu = MPU(memory=mem)
        self.mpu.pc = self.lab["start"]
        self.run_until_main()

    def run_until_main(self, limit=3_000_000):
        main = self.lab["main"]
        for _ in range(limit):
            if self.mpu.pc == main:
                return
            self.mpu.step()
        raise RuntimeError("never reached main (PC $%04X)" % self.mpu.pc)

    def irq(self):
        """One interrupt, as the KERNAL calls it: push PC, P, A, X, Y."""
        m, mem = self.mpu, self.mem
        for b in (m.pc >> 8, m.pc & 255, m.p, m.a, m.x, m.y):
            mem[0x100 + m.sp] = b
            m.sp = (m.sp - 1) & 255
        m.p |= m.INTERRUPT
        m.pc = mem[0x314] | mem[0x315] << 8
        self.run_until_main()

    def frame(self):
        self.irq()                                   # line 241: the band
        self.band = [self.mem[0xD000 + r] for r in range(0x2F)]
        self.irq()                                   # line 251: the frame

    def picture(self):
        mem = self.mem
        bank = (3 - (mem[0xDD00] & 3)) * 0x4000
        d018 = mem[0xD018]
        screen = bank + (d018 >> 4) * 0x400
        charset = bank + ((d018 >> 1) & 7) * 0x800
        img = Image.new("RGB", (320 + 2 * BORDER_X, 200 + BORDER_Y + BORDER_BOTTOM))
        px = img.load()
        for row in range(25):
            regs = self.band if row == 24 else [mem[0xD000 + r] for r in range(0x2F)]
            bg = [regs[0x21] & 15, regs[0x22] & 15, regs[0x23] & 15]
            xs = regs[0x16] & 7
            mc_mode = regs[0x16] & 0x10
            for col in range(40):
                code = mem[screen + row * 40 + col]
                colour = mem[0xD800 + row * 40 + col] & 15
                for y in range(8):
                    b = mem[charset + code * 8 + y]
                    line = []
                    if mc_mode and colour & 8:
                        for x in range(4):
                            v = (b >> (6 - 2 * x)) & 3
                            c = (bg + [colour & 7])[v]
                            line += [c, c]
                    else:
                        line = [colour if b >> (7 - x) & 1 else bg[0]
                                for x in range(8)]
                    for x, c in enumerate(line):
                        sx = col * 8 + x + xs
                        if sx < 320:
                            px[BORDER_X + sx, BORDER_Y + row * 8 + y] = PALETTE[c]
            if xs:                                   # the gap the scroll opens
                for y in range(8):
                    for x in range(xs):
                        px[BORDER_X + x, BORDER_Y + row * 8 + y] = PALETTE[bg[0]]
        # sprites: 7 first, 0 last (on top)
        regs = [mem[0xD000 + r] for r in range(0x2F)]
        sprptr = screen + 0x3F8
        for n in range(7, -1, -1):
            if not regs[0x15] >> n & 1:
                continue
            x = regs[2 * n] | (regs[0x10] >> n & 1) << 8
            y = regs[2 * n + 1]
            data = bank + mem[sprptr + n] * 64
            mc = regs[0x1C] >> n & 1
            ex, ey = 1 + (regs[0x1D] >> n & 1), 1 + (regs[0x17] >> n & 1)
            cols = [None, regs[0x25] & 15, regs[0x27 + n] & 15, regs[0x26] & 15]
            for r in range(21):
                bits = (mem[data + 3 * r] << 16 | mem[data + 3 * r + 1] << 8
                        | mem[data + 3 * r + 2])
                for i in range(24):
                    if mc:
                        v = bits >> (22 - (i & ~1)) & 3
                        c = cols[v]
                    else:
                        c = regs[0x27 + n] & 15 if bits >> (23 - i) & 1 else None
                    if c is None:
                        continue
                    for dy in range(ey):
                        for dx in range(ex):
                            X = x - 24 + BORDER_X + i * ex + dx
                            Y = y - 50 + BORDER_Y + r * ey + dy
                            if 0 <= X < img.width and 0 <= Y < img.height:
                                px[X, Y] = PALETTE[c]
        # the border, over everything (38 columns on the band's lines)
        border = PALETTE[regs[0x20] & 15]
        for Y in range(img.height):
            band = BORDER_Y + 192 <= Y < BORDER_Y + 200
            left = BORDER_X + (7 if band and not self.band[0x16] & 8 else 0)
            right = BORDER_X + 320 - (9 if band and not self.band[0x16] & 8 else 0)
            for X in range(img.width):
                if not (BORDER_Y <= Y < BORDER_Y + 200 and left <= X < right):
                    px[X, Y] = border
        return img


def main():
    args = sys.argv[1:]
    scale = 2
    if args[:1] == ["--scale"]:
        scale, args = int(args[1]), args[2:]
    prg, lbl, out = args[:3]
    frames = sorted(int(f) for f in args[3:]) or [100]
    demo = Demo(prg, lbl)
    done = 0
    for f in frames:
        while done < f:
            demo.frame()
            done += 1
        name = out if len(frames) == 1 else out.replace(".png", "-%04d.png" % f)
        pic = demo.picture()
        pic.resize((pic.width * scale, pic.height * scale), Image.NEAREST).save(name)
        print("Wrote", name)


if __name__ == "__main__":
    main()
