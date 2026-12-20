#!/usr/bin/env python3
"""sidpiano_sim.py - the SID piano in py65, played by a script of keys.

The program runs as on the C64: its start, then its main loop, and its
raster interrupt once per frame (as the KERNAL calls it). The keyboard is a
simulated CIA1 matrix: the script says which keys are down, frame by frame.
The screen can be saved as a picture (standard text mode, with a stand-in
font: there is no character ROM here), and every write to the SID is
recorded. A check of the program, not an emulator: no timing.

    sidpiano_sim.py build/sidpiano.prg build/sidpiano.lbl SCRIPT OUTDIR [DISKDIR]

With DISKDIR, a stand-in for drive 8: the KERNAL's file calls (SETLFS,
SETNAM, OPEN, CLOSE, CHKIN, CHKOUT, CLRCHN, CHRIN, CHROUT) are done in
Python, the files are those of DISKDIR (sequential files only), the
command channel scratches ("S0:NAME") and answers like a 1541
("00, OK,00,00", "62,FILE NOT FOUND,00,00"). Like the Kung Fu Flash and
an SD2IEC, every file is a PRG: opened as a SEQ it answers
"64,FILE TYPE MISMATCH".

SCRIPT: one step per line:
    wait N             N frames, no key
    key NAME [N]       NAME down for N frames (default 2), then up 2 frames
    keys A+B [N]       several at once (e.g. shift+del, ctrl+2)
    shot NAME          OUTDIR/NAME.png, the screen now
    print EXPR         a value: mem[label], e.g.  print song_len
Needs py65 and pillow.
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFont
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

PALETTE = [(0, 0, 0), (255, 255, 255), (136, 57, 50), (103, 182, 189),
           (139, 63, 150), (85, 160, 73), (64, 49, 141), (191, 206, 114),
           (139, 84, 41), (87, 66, 0), (184, 105, 98), (80, 80, 80),
           (120, 120, 120), (148, 224, 137), (120, 105, 196), (159, 159, 159)]
FRAME_CYCLES = 19656

# The key matrix: name -> (column, row bit)
MATRIX = {
    "del": (0, 0x01), "return": (0, 0x02), "crsr_lr": (0, 0x04), "f7": (0, 0x08),
    "f1": (0, 0x10), "f3": (0, 0x20), "f5": (0, 0x40), "crsr_ud": (0, 0x80),
    "3": (1, 0x01), "w": (1, 0x02), "a": (1, 0x04), "4": (1, 0x08),
    "z": (1, 0x10), "s": (1, 0x20), "e": (1, 0x40), "shift": (1, 0x80),
    "5": (2, 0x01), "r": (2, 0x02), "d": (2, 0x04), "6": (2, 0x08),
    "c": (2, 0x10), "f": (2, 0x20), "t": (2, 0x40), "x": (2, 0x80),
    "7": (3, 0x01), "y": (3, 0x02), "g": (3, 0x04), "8": (3, 0x08),
    "b": (3, 0x10), "h": (3, 0x20), "u": (3, 0x40), "v": (3, 0x80),
    "9": (4, 0x01), "i": (4, 0x02), "j": (4, 0x04), "0": (4, 0x08),
    "m": (4, 0x10), "k": (4, 0x20), "o": (4, 0x40), "n": (4, 0x80),
    "+": (5, 0x01), "p": (5, 0x02), "l": (5, 0x04), "-": (5, 0x08),
    ".": (5, 0x10), ":": (5, 0x20), "@": (5, 0x40), ",": (5, 0x80),
    "pound": (6, 0x01), "*": (6, 0x02), ";": (6, 0x04), "home": (6, 0x08),
    "rshift": (6, 0x10), "=": (6, 0x20), "up": (6, 0x40), "/": (6, 0x80),
    "1": (7, 0x01), "left": (7, 0x02), "ctrl": (7, 0x04), "2": (7, 0x08),
    "space": (7, 0x10), "cbm": (7, 0x20), "q": (7, 0x40), "stop": (7, 0x80),
}


def labels(path):
    out = {}
    for line in open(path):
        parts = line.split()
        if len(parts) == 3 and parts[0] == "al":
            out[parts[2].lstrip(".")] = int(parts[1], 16)
    return out


def stand_in_font():
    font = ImageFont.load_default()
    glyphs = []
    for code in range(128):
        if code < 64:
            ch = "@" if code == 0 else chr(64 + code) if code < 27 else \
                " " if code == 32 else chr(code) if code > 32 else "[£]^<"[code - 27]
            im = Image.new("1", (8, 8))
            ImageDraw.Draw(im).text((1, -2), ch, font=font, fill=1)
            glyphs.append([sum(im.getpixel((x, y)) << (7 - x) for x in range(8))
                           for y in range(8)])
        else:
            glyphs.append([0] * 8)              # graphics: blank
    return glyphs


class Drive:
    """Drive 8 for the KERNAL calls, its files in a folder."""

    def __init__(self, folder):
        self.folder = folder
        os.makedirs(folder, exist_ok=True)
        self.files = {}                         # logical file -> state
        self.msg = b"73,CBM DOS V2.6 1541,00,00\r"
        self.lfs = (0, 0, 0)
        self.name = b""
        self.cin = self.cout = None

    def path(self, name):
        return os.path.join(self.folder, name.decode("latin-1").lower())

    def open(self):
        lf, dev, sa = self.lfs
        if dev != 8:
            return False
        if sa == 15:
            self.files[lf] = {"cmd": True, "buf": None}
            n = self.name
            if n.startswith(b"S0:"):
                f = self.path(n[3:])
                if os.path.exists(f):
                    os.remove(f)
                    self.msg = b"01, FILES SCRATCHED,01,00\r"
                else:
                    self.msg = b"01, FILES SCRATCHED,00,00\r"
            elif n:
                self.msg = b"31,SYNTAX ERROR,00,00\r"
            return True
        parts = self.name.split(b",")
        name, mode = parts[0], (parts[2] if len(parts) > 2 else b"R")
        ftype = parts[1] if len(parts) > 1 else b"P"
        f = self.path(name)
        if mode != b"W" and ftype != b"P" and os.path.exists(f):
            # like the Kung Fu Flash and the SD2IEC: a file on the card has
            # no type, and is a PRG
            self.files[lf] = {"cmd": False, "data": b"", "pos": 0}
            self.msg = b"64,FILE TYPE MISMATCH,00,00\r"
            return True
        if mode == b"W":
            self.files[lf] = {"cmd": False, "w": f, "data": bytearray()}
            self.msg = b"00, OK,00,00\r"
        else:
            if not os.path.exists(f):
                self.files[lf] = {"cmd": False, "data": b"", "pos": 0, "missing": True}
                self.msg = b"62,FILE NOT FOUND,00,00\r"
            else:
                self.files[lf] = {"cmd": False, "data": open(f, "rb").read(), "pos": 0}
                self.msg = b"00, OK,00,00\r"
        return True

    def close(self, lf):
        st = self.files.pop(lf, None)
        if st and "w" in st:
            open(st["w"], "wb").write(bytes(st["data"]))


class Sim:
    def __init__(self, prg, lbl, disk=None):
        self.lab = labels(lbl)
        data = open(prg, "rb").read()
        load = data[0] | data[1] << 8
        self.mem = mem = ObservableMemory()
        for i, b in enumerate(data[2:]):
            mem[load + i] = b
        for i, b in enumerate((0x68, 0xA8, 0x68, 0xAA, 0x68, 0x40)):
            mem[0xEA81 + i] = b                  # the KERNAL's IRQ end
        mem[0xE544] = 0x60                       # clear screen: see step()
        self.down = set()
        mem.subscribe_to_read([0xDC01], self.read_rows)
        self.sid = []
        mem.subscribe_to_write(range(0xD400, 0xD419),
                               lambda a, v: self.sid.append((self.frames, a - 0xD400, v)))
        self.mpu = MPU(memory=mem)
        self.mpu.pc = load + 12                  # SYS: after the BASIC line
        self.drive = Drive(disk) if disk else None
        self.frames = 0
        self.font = stand_in_font()
        self.run_cycles(200000)

    def read_rows(self, addr):
        sel = self.mem[0xDC00]
        rows = 0
        for k in self.down:
            col, bit = MATRIX[k]
            if not sel >> col & 1:
                rows |= bit
        return ~rows & 0xFF

    def step(self):
        m = self.mpu
        if m.pc == 0xE544:                       # KERNAL: clear the screen
            for i in range(1000):
                self.mem[0x0400 + i] = 0x20
                self.mem[0xD800 + i] = 14
        if self.drive and 0xFFB7 <= m.pc <= 0xFFD2:
            self.kernal_io()
            return
        m.step()

    def rts(self, carry=None):
        m, mem = self.mpu, self.mem
        m.sp = (m.sp + 1) & 255
        lo = mem[0x100 + m.sp]
        m.sp = (m.sp + 1) & 255
        hi = mem[0x100 + m.sp]
        m.pc = ((hi << 8) | lo) + 1
        if carry is not None:
            m.p = (m.p | m.CARRY) if carry else (m.p & ~m.CARRY & 255)

    def kernal_io(self):
        m, mem, d = self.mpu, self.mem, self.drive
        pc = m.pc
        if pc == 0xFFBA:                         # SETLFS
            d.lfs = (m.a, m.x, m.y)
            return self.rts()
        if pc == 0xFFBD:                         # SETNAM
            a = m.x | m.y << 8
            d.name = bytes(mem[a + i] for i in range(m.a))
            return self.rts()
        if pc == 0xFFC0:                         # OPEN
            mem[0x90] = 0 if d.open() else 0x80
            return self.rts(False)
        if pc == 0xFFC3:                         # CLOSE
            d.close(m.a)
            return self.rts(False)
        if pc == 0xFFC6:                         # CHKIN
            ok = m.x in d.files
            d.cin = m.x if ok else None
            return self.rts(not ok)
        if pc == 0xFFC9:                         # CHKOUT
            ok = m.x in d.files
            d.cout = m.x if ok else None
            return self.rts(not ok)
        if pc == 0xFFCC:                         # CLRCHN
            d.cin = d.cout = None
            return self.rts()
        if pc == 0xFFCF:                         # CHRIN
            st = d.files.get(d.cin)
            if st is None:
                m.a = 0x0D
            elif st["cmd"]:
                b, d.msg = d.msg[0], d.msg[1:] or b"00, OK,00,00\r"
                m.a = b
                mem[0x90] = 0x40 if b == 0x0D else 0
            else:
                data, pos = st["data"], st["pos"]
                m.a = data[pos] if pos < len(data) else 0x0D
                st["pos"] = pos + 1
                mem[0x90] = 0x40 if st["pos"] >= len(data) else 0
            return self.rts(False)
        if pc == 0xFFD2:                         # CHROUT
            st = d.files.get(d.cout)
            if st is not None and "w" in st:
                st["data"].append(m.a)
            return self.rts(False)
        if pc == 0xFFB7:                         # READST
            m.a = mem[0x90]
            return self.rts()
        m.step()

    def run_cycles(self, n):
        start = self.mpu.processorCycles
        while self.mpu.processorCycles - start < n:
            self.step()

    def frame(self):
        m, mem = self.mpu, self.mem
        self.run_cycles(FRAME_CYCLES - 3000)     # the main loop
        while m.p & m.INTERRUPT:                 # interrupts off: wait
            self.step()
        if not mem[0xD01A] & 1:                  # the raster interrupt is off
            self.frames += 1
            return
        ret, sp0 = m.pc, m.sp
        for b in (m.pc >> 8, m.pc & 255, m.p, m.a, m.x, m.y):
            mem[0x100 + m.sp] = b
            m.sp = (m.sp - 1) & 255
        m.p |= m.INTERRUPT
        m.pc = mem[0x314] | mem[0x315] << 8
        n = 0
        while not (m.pc == ret and m.sp == sp0):
            self.step()
            n += 1
            if n > 300000:
                raise RuntimeError("the interrupt does not return")
        self.frames += 1

    def picture(self, path):
        mem = self.mem
        img = Image.new("RGB", (384, 272), PALETTE[mem[0xD020] & 15])
        px = img.load()
        bg = PALETTE[mem[0xD021] & 15]
        for row in range(25):
            for col in range(40):
                code = mem[0x0400 + row * 40 + col]
                fg = PALETTE[mem[0xD800 + row * 40 + col] & 15]
                g = self.font[code & 127]
                for y in range(8):
                    b = g[y] ^ (0xFF if code & 128 else 0)
                    for x in range(8):
                        px[32 + col * 8 + x, 35 + row * 8 + y] = fg if b >> (7 - x) & 1 else bg
        img.save(path)


def main():
    prg, lbl, script, out = sys.argv[1:5]
    disk = sys.argv[5] if len(sys.argv) > 5 else None
    os.makedirs(out, exist_ok=True)
    sim = Sim(prg, lbl, disk)
    for line in open(script):
        t = line.split("#")[0].split()
        if not t:
            continue
        if t[0] == "wait":
            for _ in range(int(t[1])):
                sim.frame()
        elif t[0] in ("key", "keys"):
            sim.down = set(t[1].split("+")) if t[0] == "keys" else {t[1]}
            for _ in range(int(t[2]) if len(t) > 2 else 2):
                sim.frame()
            sim.down = set()
            sim.frame()
            sim.frame()
        elif t[0] == "shot":
            sim.picture(os.path.join(out, t[1] + ".png"))
        elif t[0] == "print":
            a = sim.lab[t[1]]
            n = int(t[2]) if len(t) > 2 else 1
            print(t[1], [sim.mem[a + i] for i in range(n)])
    print("frames %d, SID writes %d" % (sim.frames, len(sim.sid)))


if __name__ == "__main__":
    main()
