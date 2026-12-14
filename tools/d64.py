#!/usr/bin/env python3
"""Write a 1541 disk image (.d64) with some PRG files.

    python3 tools/d64.py build/turtles.d64 --name DEFENDER --id DT \\
        build/turtles_intro.prg=DEFENDER build/turtles.prg=TURTLES
    python3 tools/d64.py build/turtles.d64 --list

The files go on the disk in the order given: the first is the one that
LOAD"*",8 and VICE's autostart take. A file's name on the disk follows the
"=" (upper case, at most 16 characters); without it, the file's own name.
A standard 35-track image, 174848 bytes; the files are laid out as the
1541's DOS would lay them, near the directory on track 18 first, with an
interleave of 10. Only the Python standard library is needed.
"""

import argparse
import os
import sys

TRACKS = 35
DIR_TRACK = 18


def sectors(track):
    if track <= 17:
        return 21
    if track <= 24:
        return 19
    if track <= 30:
        return 18
    return 17


def offset(track, sector):
    return (sum(sectors(t) for t in range(1, track)) + sector) * 256


def petscii(name, size):
    """Upper case ASCII to PETSCII (the same codes for A-Z, digits, signs),
    padded with $A0."""
    raw = name.upper().encode("ascii")[:size]
    return raw + b"\xA0" * (size - len(raw))


class Disk:
    def __init__(self, name, ident):
        self.img = bytearray(offset(TRACKS + 1, 0))
        self.free = {t: set(range(sectors(t))) for t in range(1, TRACKS + 1)}
        self.free[DIR_TRACK] -= {0, 1}          # the BAM and the first directory sector
        self.name, self.ident = name, ident
        self.entries = []

    def track_order(self):
        """The 1541's order: from track 17 down to 1, then 19 up to 35."""
        return list(range(DIR_TRACK - 1, 0, -1)) + list(range(DIR_TRACK + 1, TRACKS + 1))

    def alloc(self, after=None):
        if after is not None:
            t, s = after
            n = sectors(t)
            for k in range(n):
                cand = (s + 10 + k) % n
                if cand in self.free[t]:
                    self.free[t].discard(cand)
                    return t, cand
        for t in self.track_order():
            if self.free[t]:
                s = min(self.free[t])
                self.free[t].discard(s)
                return t, s
        sys.exit("d64: the disk is full")

    def add(self, data, name):
        chain = []
        pos = None
        for k in range(0, max(len(data), 1), 254):
            pos = self.alloc(pos if chain else None)
            chain.append((pos, data[k:k + 254]))
        for i, ((t, s), part) in enumerate(chain):
            o = offset(t, s)
            if i + 1 < len(chain):
                nt, ns = chain[i + 1][0]
                self.img[o:o + 2] = bytes([nt, ns])
            else:
                self.img[o:o + 2] = bytes([0, len(part) + 1])
            self.img[o + 2:o + 2 + len(part)] = part
        self.entries.append((name, chain[0][0], len(chain)))

    def finish(self):
        # the directory: 8 entries a sector, from 18/1, interleave 3
        dir_sectors = [1]
        while len(dir_sectors) * 8 < len(self.entries):
            nxt = (dir_sectors[-1] + 3) % sectors(DIR_TRACK)
            while nxt not in self.free[DIR_TRACK]:
                nxt = (nxt + 1) % sectors(DIR_TRACK)
            self.free[DIR_TRACK].discard(nxt)
            dir_sectors.append(nxt)
        for i, s in enumerate(dir_sectors):
            o = offset(DIR_TRACK, s)
            nxt = dir_sectors[i + 1] if i + 1 < len(dir_sectors) else None
            self.img[o:o + 2] = bytes([DIR_TRACK, nxt]) if nxt is not None else b"\x00\xFF"
            for j, (name, (t, sec), size) in enumerate(self.entries[i * 8:i * 8 + 8]):
                e = o + j * 32
                self.img[e + 2] = 0x82                  # PRG, closed
                self.img[e + 3:e + 5] = bytes([t, sec])
                self.img[e + 5:e + 21] = petscii(name, 16)
                self.img[e + 30:e + 32] = bytes([size & 0xFF, size >> 8])
        # the BAM
        o = offset(DIR_TRACK, 0)
        self.img[o:o + 4] = bytes([DIR_TRACK, 1, 0x41, 0])
        for t in range(1, TRACKS + 1):
            bits = 0
            for s in self.free[t]:
                bits |= 1 << s
            e = o + 4 * t
            self.img[e:e + 4] = bytes([len(self.free[t]), bits & 0xFF, (bits >> 8) & 0xFF,
                                       bits >> 16])
        self.img[o + 0x90:o + 0xA0] = petscii(self.name, 16)
        self.img[o + 0xA0:o + 0xA2] = b"\xA0\xA0"
        self.img[o + 0xA2:o + 0xA4] = petscii(self.ident, 2)
        self.img[o + 0xA4] = 0xA0
        self.img[o + 0xA5:o + 0xA7] = b"2A"
        self.img[o + 0xA7:o + 0xAB] = b"\xA0" * 4
        return bytes(self.img)


def listing(path):
    img = open(path, "rb").read()
    o = offset(DIR_TRACK, 0)
    print('0 "%s" %s' % (img[o + 0x90:o + 0xA0].rstrip(b"\xA0").decode("latin-1"),
                         img[o + 0xA2:o + 0xA4].decode("latin-1")))
    t, s = DIR_TRACK, 1
    free = sum(img[o + 4 * k] for k in range(1, TRACKS + 1) if k != DIR_TRACK)
    while t:
        d = offset(t, s)
        for j in range(8):
            e = d + j * 32
            if img[e + 2]:
                size = img[e + 30] | img[e + 31] << 8
                name = img[e + 5:e + 21].rstrip(b"\xA0").decode("latin-1")
                print('%-4d "%s" PRG' % (size, name))
        t, s = img[d], img[d + 1]
    print("%d BLOCKS FREE." % free)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("image")
    ap.add_argument("files", nargs="*", help="file.prg[=NAME]")
    ap.add_argument("--name", default="DISK")
    ap.add_argument("--id", default="00")
    ap.add_argument("--list", action="store_true", help="show the directory of the image")
    args = ap.parse_args()
    if args.list:
        listing(args.image)
        return
    disk = Disk(args.name, args.id)
    for spec in args.files:
        path, _, name = spec.partition("=")
        name = name or os.path.splitext(os.path.basename(path))[0]
        disk.add(open(path, "rb").read(), name)
    open(args.image, "wb").write(disk.finish())
    print("Wrote %s:" % args.image)
    listing(args.image)


if __name__ == "__main__":
    main()
