#!/usr/bin/env python3
"""song.py - the SID piano's song files and the songs.s of the games and demos.

The tracker saves a song as a SEQ file (see docs/sid-piano.md): 12 bytes of
header ("SPT1", speed, pages of 16 rows, positions, loop, patterns), the
positions' patterns and speeds (64 + 64), the 8 instruments (48), then the
patterns, rows x 6 bytes each. A songs.s is what lib/sidplay.s plays
(docs/sidplay.md). This script goes from one to the other:

    song.py info  FILE                     what is in a song file
    song.py to-asm FILE [FILE...] -o songs.s
                                           songs.s for a game or a demo: one
                                           song per file (SONG_<NAME> = 0, 1...),
                                           their patterns, their instruments
    song.py from-asm songs.s SONG -o FILE  a song of a songs.s for the tracker
                                           (SONG: its number or its name, e.g. 1
                                           or game); needs ca65 and ld65

Copy the files to and from the SD card of the Kung Fu Flash (or an SD2IEC):
on the card a song file has no extension; the name is the one typed on the
C64, in lower case. Only the Python standard library is needed.
"""

import argparse
import os
import re
import subprocess
import sys
import tempfile

MARK = b"SPT1"
NPAT, MAX_POS, MAX_ROWS, NINST = 32, 64, 64, 8
SONG_LOOP, SONG_STOP, SONG_NEXT, SONG_SPEED = 0xFF, 0xFE, 0xFD, 0xFC


class Song:
    """A song as the tracker has it."""

    def __init__(self):
        self.speed = 6
        self.rows = 16
        self.positions = []             # (pattern, new speed or 0)
        self.loop = None                # a position, or None: the song stops
        self.instruments = [[2, 0, 9, 4, 6, 8]] * NINST
        self.patterns = []              # rows x [(note, instrument) x 3]

    # --- the tracker's file ------------------------------------------------
    @classmethod
    def read(cls, path):
        data = open(path, "rb").read()
        if len(data) < 188 or data[:4] != MARK:
            raise SystemExit("%s: not a song file of the SID piano" % path)
        s = cls()
        s.speed, pages, length, loop, npat = data[4:9]
        s.rows = pages * 16
        s.positions = [(data[12 + i], data[76 + i]) for i in range(length)]
        s.loop = None if loop == 0xFF else loop
        s.instruments = [list(data[140 + 6 * i:146 + 6 * i]) for i in range(NINST)]
        p = 188
        for _ in range(npat):
            pat = []
            for r in range(s.rows):
                row = data[p + 6 * r:p + 6 * r + 6]
                if len(row) < 6:
                    raise SystemExit("%s: the file is too short" % path)
                pat.append([(row[0], row[1]), (row[2], row[3]), (row[4], row[5])])
            s.patterns.append(pat)
            p += 6 * s.rows
        return s

    def write(self, path):
        self.check()
        out = bytearray(MARK)
        out += bytes([self.speed, self.rows // 16, len(self.positions),
                      0xFF if self.loop is None else self.loop,
                      len(self.patterns), 0, 0, 0])
        pats = [p for p, _ in self.positions] + [0] * (MAX_POS - len(self.positions))
        speeds = [s for _, s in self.positions] + [0] * (MAX_POS - len(self.positions))
        out += bytes(pats) + bytes(speeds)
        for inst in self.instruments:
            out += bytes(inst)
        for pat in self.patterns:
            for row in pat:
                for note, inst in row:
                    out += bytes([note, inst])
        open(path, "wb").write(bytes(out))

    def check(self):
        assert 1 <= self.speed <= 16, "speed %d: the tracker has 1-16" % self.speed
        assert self.rows in (16, 32, 48, 64), \
            "%d rows per pattern: the tracker has 16, 32, 48 or 64" % self.rows
        assert 1 <= len(self.positions) <= MAX_POS, "%d positions: at most 64" % len(self.positions)
        assert len(self.patterns) <= NPAT, "%d patterns: at most 32" % len(self.patterns)

    # --- the player's song ----------------------------------------------------
    def player_bytes(self, patnum):
        """The song in the player's format, as the tracker builds it
        (build_song): patnum maps the song's patterns to the songs.s's."""
        out = [self.speed, self.rows]
        changes = any(s for _, s in self.positions)
        ent, eff = [], self.speed
        for i, (p, sp) in enumerate(self.positions):
            ent.append(len(out))
            if sp:
                eff = sp
            if sp or (changes and i == self.loop):
                out += ["SONG_SPEED", eff]
            out.append(patnum[p])
        if self.loop is None:
            out.append("SONG_STOP")
        else:
            out += ["SONG_LOOP", ent[self.loop] - 2]
        return out


def name_of(path):
    n = re.sub(r"[^A-Za-z0-9]", "_", os.path.basename(path)).upper()
    return n if n[:1].isalpha() else "S_" + n


def to_asm(paths, out):
    songs = [(name_of(p), Song.read(p)) for p in paths]
    inst = songs[0][1].instruments
    for name, s in songs[1:]:
        if s.instruments != inst:
            raise SystemExit("%s: other instruments than %s: a songs.s has one set "
                             "of 8 for all its songs" % (name, songs[0][0]))
    L = ["; songs.s - generated by tools/sidpiano/song.py from the SID piano's",
         "; song files: " + ", ".join(os.path.basename(p) for p in paths) + ".",
         "; Edit the songs in the tracker, then run song.py again.",
         "; The format of lib/sidplay.s (docs/sidplay.md).", "",
         "; The 8 instruments: waveform, attack, decay, sustain, release, pulse width",
         "instruments:"]
    for i, v in enumerate(inst):
        L.append("        .byte %s   ; %d" % (", ".join(str(x) for x in v), i + 1))
    L.append("")
    allpats, songlines = [], []
    for k, (name, s) in enumerate(songs):
        L.append("SONG_%s = %d" % (name, k))
        used = sorted({p for p, _ in s.positions})
        patnum = {}
        for p in used:
            patnum[p] = len(allpats)
            pat = s.patterns[p] if p < len(s.patterns) else \
                [[(0, 0)] * 3 for _ in range(s.rows)]
            allpats.append(("%s, pattern %02d" % (name.lower(), p), pat))
        b = s.player_bytes(patnum)
        songlines.append("song_%s:" % name.lower())
        songlines.append("        .byte %d, %d             ; frames per row, rows per pattern"
                         % (b[0], b[1]))
        body = [str(x) for x in b[2:]]
        for i in range(0, len(body), 12):
            songlines.append("        .byte " + ", ".join(body[i:i + 12]))
    L.append("song_lo: .byte " + ", ".join("<song_%s" % n.lower() for n, _ in songs))
    L.append("song_hi: .byte " + ", ".join(">song_%s" % n.lower() for n, _ in songs))
    L += songlines
    L.append("")
    for part in ("lo", "hi"):
        L.append("pattern_%s:" % part)
        for i in range(0, len(allpats), 8):
            L.append("        .byte " + ", ".join(
                "%spat_%d" % ("<" if part == "lo" else ">", n)
                for n in range(i, min(i + 8, len(allpats)))))
    L.append("")
    L.append("; The patterns: one row per line, voice 1, 2, 3 (note, instrument)")
    for n, (title, pat) in enumerate(allpats):
        L.append("pat_%d:                         ; %s" % (n, title))
        for r, row in enumerate(pat):
            L.append("        .byte %s   ; %02d" %
                     (", ".join("$%02X,%d" % c for c in row), r))
    open(out, "w").write("\n".join(L) + "\n")
    print("wrote %s: %d songs, %d patterns" % (out, len(songs), len(allpats)))


# --- from a songs.s -------------------------------------------------------------
WRAPPER = """
SONG_LOOP  = $FF
SONG_STOP  = $FE
SONG_NEXT  = $FD
SONG_SPEED = $FC
        .segment "RODATA"
        .include "{songs}"
"""
CFG = """
MEMORY { RAM: start = $1000, size = $C000, file = %O; }
SEGMENTS {
    CODE:   load = RAM, type = ro, optional = yes;
    RODATA: load = RAM, type = ro;
    HIDATA: load = RAM, type = ro, optional = yes;
    DATA:   load = RAM, type = rw, optional = yes;
    BSS:    load = RAM, type = bss, optional = yes;
}
"""


def assemble(songs_s):
    with tempfile.TemporaryDirectory() as d:
        w, c = os.path.join(d, "w.s"), os.path.join(d, "w.cfg")
        open(w, "w").write(WRAPPER.format(songs=os.path.basename(songs_s)))
        open(c, "w").write(CFG)
        o, b, l = (os.path.join(d, x) for x in ("w.o", "w.bin", "w.lbl"))
        subprocess.run(["ca65", "-g", "-I", os.path.dirname(os.path.abspath(songs_s)),
                        "-o", o, w], check=True)
        subprocess.run(["ld65", "-C", c, "-Ln", l, "-o", b, o], check=True)
        image = open(b, "rb").read()
        labels = {}
        for line in open(l):
            parts = line.split()
            if len(parts) == 3 and parts[0] == "al":
                labels[parts[2].lstrip(".")] = int(parts[1], 16)
    return image, labels


def from_asm(songs_s, which, out):
    image, lab = assemble(songs_s)

    def mem(a):
        return image[a - 0x1000]
    nsongs = lab["song_hi"] - lab["song_lo"]
    names = sorted((v, k[5:]) for k, v in lab.items()
                   if k.startswith("song_") and k not in ("song_lo", "song_hi"))
    if which.isdigit():
        k = int(which)
    else:
        addrs = {n.lower(): a for a, n in names}
        if which.lower() not in addrs:
            raise SystemExit("no song %s: %s" % (which, ", ".join(n for _, n in names)))
        a = addrs[which.lower()]
        k = [mem(lab["song_lo"] + i) | mem(lab["song_hi"] + i) << 8
             for i in range(nsongs)].index(a)
    if not 0 <= k < nsongs:
        raise SystemExit("song %d: the songs.s has %d" % (k, nsongs))
    a = mem(lab["song_lo"] + k) | mem(lab["song_hi"] + k) << 8
    s = Song()
    s.speed, s.rows = mem(a), mem(a + 1)
    s.instruments = [[mem(lab["instruments"] + 6 * i + j) for j in range(6)]
                     for i in range(NINST)]
    # the positions: patterns, speed changes, the end
    pos, offsets, used, i, loop_off = [], {}, [], 2, None
    pending = 0
    while True:
        b = mem(a + i)
        if b == SONG_SPEED:
            offsets.setdefault(i, len(pos))
            pending = mem(a + i + 1)
            i += 2
            continue
        if b in (SONG_LOOP, SONG_STOP, SONG_NEXT):
            if b == SONG_LOOP:
                loop_off = mem(a + i + 1) + 2
            elif b == SONG_NEXT:
                print("note: the song goes on with song %d: here it stops" % mem(a + i + 1))
            break
        offsets.setdefault(i, len(pos))
        if b not in used:
            used.append(b)
        pos.append((used.index(b), pending))
        pending = 0
        i += 1
    s.positions = pos
    s.loop = offsets.get(loop_off) if loop_off is not None else None
    # the patterns, numbered in the order they come
    plo, phi = lab["pattern_lo"], lab["pattern_hi"]
    for p in used:
        pa = mem(plo + p) | mem(phi + p) << 8
        s.patterns.append([[(mem(pa + 6 * r + 2 * v), mem(pa + 6 * r + 2 * v + 1))
                            for v in range(3)] for r in range(s.rows)])
    try:
        s.check()
    except AssertionError as e:
        raise SystemExit("this song does not fit in the tracker: %s" % e)
    s.write(out)
    print("wrote %s: %d positions, %d patterns of %d rows, speed %d, %s" %
          (out, len(pos), len(used), s.rows, s.speed,
           "loop to %02d" % s.loop if s.loop is not None else "stops at the end"))


def info(path):
    s = Song.read(path)
    print("%s: speed %d, %d rows per pattern, %d patterns saved" %
          (path, s.speed, s.rows, len(s.patterns)))
    print("positions: " + " ".join(
        "%02d%s" % (p, "/%d" % sp if sp else "") for p, sp in s.positions))
    print("end: " + ("loop to position %02d" % s.loop if s.loop is not None else "stop"))
    for i, v in enumerate(s.instruments):
        print("instrument %d: %s" % (i + 1, " ".join(str(x) for x in v)))


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    a = sub.add_parser("info")
    a.add_argument("file")
    a = sub.add_parser("to-asm")
    a.add_argument("files", nargs="+")
    a.add_argument("-o", required=True)
    a = sub.add_parser("from-asm")
    a.add_argument("songs")
    a.add_argument("song")
    a.add_argument("-o", required=True)
    args = ap.parse_args()
    if args.cmd == "info":
        info(args.file)
    elif args.cmd == "to-asm":
        to_asm(args.files, args.o)
    else:
        from_asm(args.songs, args.song, args.o)


if __name__ == "__main__":
    main()
