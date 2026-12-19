#!/usr/bin/env python3
"""compose.py - the music of merry-christmas-26, arranged for the SID.

Writes apps/merry-christmas-26/songs.s (do not edit that file by hand: change
the arrangement here and run `make merry-songs`).

The medley, a chain of songs that never ends:
  SONG_JINGLE  Jingle Bells, 4/4, a row per sixteenth, 16-row patterns:
               intro (sleigh bells), chorus, verse, second half of the chorus
  SONG_BRIDGE  3/4: the last G of Jingle Bells rings on, then the waltz
               starts softly and speeds up into the next song (the sleigh
               turns round)
  SONG_WISH    We Wish You a Merry Christmas, 3/4, 12-row patterns:
               intro bar, A, B, A one tone higher, a coda that slows down
               and a bar of silence before Jingle Bells comes back
The tempo changes bar by bar (SONG_SPEED): Jingle Bells slows down at its
end, the bridge speeds up into the waltz, the waltz slows down at its end.
Both tunes are traditional (public domain); the arrangement is original.

Voices: 1 bass, 2 melody, 3 the "jolly" voice (sleigh bells, broken chords,
chord stabs). Every bar is written as melody + chords; the bass and voice 3
are generated from the chords.
Only the Python standard library is needed.
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "apps", "merry-christmas-26", "songs.s")

PCS = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6,
       "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}


def note(name, transpose=0):
    """'F#4' -> semitones above C0."""
    pc, octv = name[:-1], int(name[-1])
    return octv * 12 + PCS[pc] + transpose


# Chords: name -> root and intervals
CHORD_TYPES = {"": (0, 4, 7), "m": (0, 3, 7), "7": (0, 4, 7, 10)}


def chord(name, transpose=0):
    root = name[:2] if len(name) > 1 and name[1] == "#" else name[:1]
    kind = name[len(root):]
    return (PCS[root] + transpose) % 12, CHORD_TYPES[kind]


# --- instruments (tracker format: waveform, A, D, S, R, pulse width) -------
INSTRUMENTS = [
    ("bass: pulse",              (2, 0, 8, 6, 4, 6)),   # 1
    ("lead: pulse 25 %",         (2, 1, 8, 10, 5, 4)),  # 2
    ("music box: triangle",      (0, 0, 7, 0, 7, 8)),   # 3
    ("sleigh bell, long: noise", (3, 0, 7, 0, 6, 8)),   # 4
    ("sleigh bell, short",       (3, 0, 3, 0, 2, 8)),   # 5
    ("bright lead: sawtooth",    (1, 1, 8, 9, 6, 8)),   # 6
    ("chord stab: thin pulse",   (2, 0, 5, 0, 4, 3)),   # 7
    ("soft lead: triangle",      (0, 2, 9, 8, 9, 8)),   # 8
]
BASS, LEAD, BOX, BELL_L, BELL_S, SAW, STAB, SOFT = range(1, 9)

MELODY_SHIFT = 12               # the melodies are written an octave low


class Song:
    """A timeline of rows, three voices; cells are (note byte, instrument)."""

    def __init__(self, name, speed, rows_per_bar):
        self.name, self.speed, self.rpb = name, speed, rows_per_bar
        self.voices = [{}, {}, {}]
        self.bars = 0
        self.speeds = []                # frames per row, bar by bar

    def put(self, voice, row, n, inst):
        self.voices[voice][row] = (n + 1, inst)

    def off(self, voice, row):
        self.voices[voice].setdefault(row, (0xFF, 0))

    def bar(self, melody, chords, jolly, bass="bounce", lead=LEAD,
            transpose=0, speed=None, hush=False, hold=False):
        """One bar. melody: [(note or 'r', rows)]; chords: one per beat
        (a single name fills the bar); jolly: what voice 3 plays.
        speed: frames per row from this bar on (default: unchanged);
        hush: all voices released at the start of the bar;
        hold: the melody's last note is not released (it rings into the
        next bar)."""
        start = self.bars * self.rpb
        self.speeds.append(speed or (self.speeds[-1] if self.speeds
                                     else self.speed))
        if hush:
            for v in range(3):
                self.off(v, start)
        beats = self.rpb // 4
        if isinstance(chords, str):
            chords = [chords] * beats
        chords = [chord(c, transpose) for c in chords]
        # melody: a note longer than 2 rows is released on its last row
        row = start
        for k, (name, dur) in enumerate(melody):
            last = k == len(melody) - 1
            if name == "-":                     # the previous note goes on
                if not hold or not last:
                    self.off(1, row + dur - 1)
            elif name != "r":
                self.put(1, row, note(name, transpose) + MELODY_SHIFT, lead)
                if dur >= 3 and not (hold and last):
                    self.off(1, row + dur - 1)
            row += dur
        assert row == start + self.rpb, (self.name, self.bars, melody)
        # bass
        for b, (root, iv) in enumerate(chords):
            r = start + b * 4
            low = 2 * 12 + root                 # octave 2
            if bass == "bounce":                # 4/4: root, fifth, root, fifth
                n = low if b % 2 == 0 else low + 7
                if n > 3 * 12 + 2:
                    n -= 12
                self.put(0, r, n, BASS)
                self.off(0, r + 3)
            elif bass == "waltz" and b == 0:    # 3/4: the "oom"
                self.put(0, r, low, BASS)
            elif bass == "hold" and b == 0:
                self.put(0, r, low, BASS)
        # voice 3
        for b, (root, iv) in enumerate(chords):
            r = start + b * 4
            base = 4 * 12 + root
            if jolly == "bells":                # sleigh bells: 1 . & a
                self.put(2, r, note("C7"), BELL_L)
                self.put(2, r + 2, note("A6"), BELL_S)
                self.put(2, r + 3, note("A6"), BELL_S)
            elif jolly == "bells8":             # lighter: on the eighths
                self.put(2, r, note("C7"), BELL_L if b % 2 == 0 else BELL_S)
                self.put(2, r + 2, note("A6"), BELL_S)
            elif jolly == "bells3":             # one soft bell per beat
                self.put(2, r, note("A6"), BELL_S if b else BELL_L)
            elif jolly == "arp":                # broken chord on sixteenths
                for i, k in enumerate((0, iv[1], iv[2], 12)):
                    self.put(2, r + i, base + k, BOX)
            elif jolly in ("papa", "bellpapa"):  # 3/4: the "pa pa"
                if b == 0 and jolly == "bellpapa":
                    self.put(2, r, note("C7"), BELL_L)
                elif b > 0:
                    self.put(2, r, base + iv[1], STAB)
                    self.put(2, r + 2, base + iv[2], STAB)
        self.bars += 1

    def rows(self):
        total = self.bars * self.rpb
        out = []
        for r in range(total):
            out.append([self.voices[v].get(r, (0, 0)) for v in range(3)])
        return out


# --- Jingle Bells (G major, 4/4) ------------------------------------------
def jingle():
    s = Song("jingle", speed=6, rows_per_bar=16)
    R = [("r", 16)]
    # intro: two bars of sleigh bells, the bass joins in the second
    s.bar(R, "G", "bells", bass=None)
    s.bar(R, "G", "bells")

    chorus = [
        ([("B4", 4), ("B4", 4), ("B4", 8)], "G"),
        ([("B4", 4), ("B4", 4), ("B4", 8)], "G"),
        ([("B4", 4), ("D5", 4), ("G4", 6), ("A4", 2)], "G"),
        ([("B4", 16)], "G"),
        ([("C5", 4), ("C5", 4), ("C5", 6), ("C5", 2)], "C"),
        ([("C5", 4), ("B4", 4), ("B4", 4), ("B4", 2), ("B4", 2)], "G"),
        ([("B4", 4), ("A4", 4), ("A4", 4), ("B4", 4)], "A7"),
        ([("A4", 8), ("D5", 8)], "D7"),
        ([("B4", 4), ("B4", 4), ("B4", 8)], "G"),
        ([("B4", 4), ("B4", 4), ("B4", 8)], "G"),
        ([("B4", 4), ("D5", 4), ("G4", 6), ("A4", 2)], "G"),
        ([("B4", 16)], "G"),
        ([("C5", 4), ("C5", 4), ("C5", 4), ("C5", 4)], "C"),
        ([("C5", 4), ("B4", 4), ("B4", 4), ("B4", 2), ("B4", 2)], "G"),
        ([("D5", 4), ("D5", 4), ("C5", 4), ("A4", 4)], "D7"),
        ([("G4", 16)], "G"),
    ]
    verse = [
        ([("D4", 4), ("B4", 4), ("A4", 4), ("G4", 4)], "G"),
        ([("D4", 12), ("D4", 2), ("D4", 2)], "G"),
        ([("D4", 4), ("B4", 4), ("A4", 4), ("G4", 4)], "G"),
        ([("E4", 16)], "C"),
        ([("E4", 4), ("C5", 4), ("B4", 4), ("A4", 4)], "C"),
        ([("F#4", 16)], "D"),
        ([("D5", 4), ("D5", 4), ("C5", 4), ("A4", 4)], "D7"),
        ([("B4", 16)], "G"),
        ([("D4", 4), ("B4", 4), ("A4", 4), ("G4", 4)], "G"),
        ([("D4", 16)], "G"),
        ([("D4", 4), ("B4", 4), ("A4", 4), ("G4", 4)], "G"),
        ([("E4", 12), ("E4", 4)], "C"),
        ([("E4", 4), ("C5", 4), ("B4", 4), ("A4", 4)], "Am"),
        ([("D5", 4), ("D5", 4), ("D5", 4), ("D5", 4)], "D"),
        ([("E5", 4), ("D5", 4), ("C5", 4), ("A4", 4)], "D7"),
        ([("G4", 8), ("D5", 8)], ["G", "G", "D7", "D7"]),
    ]
    for m, c in chorus:
        s.bar(m, c, "bells")
    for m, c in verse:
        s.bar(m, c, "arp")
    for m, c in chorus[8:13]:          # the second half once more,
        s.bar(m, c, "bells")
    m, c = chorus[13]                   # slowing down at the end
    s.bar(m, c, "bells", speed=7)
    m, c = chorus[14]
    s.bar(m, c, "bells8", speed=8)
    m, c = chorus[15]                   # the last G rings into the bridge
    s.bar(m, c, None, bass="hold", speed=9, hold=True)
    return s


# --- the bridge: from 4/4 to 3/4 while the sleigh turns round -------------
# Jingle Bells' last G still rings; a few bells mark the three beats of the
# waltz, slowly; then the "oom-pa-pa" starts and speeds up, the music box
# climbs to D, and We Wish You's own intro bar takes over at full speed.
def bridge():
    s = Song("bridge", speed=10, rows_per_bar=12)
    s.bar([("-", 12)], "G", "bells3", bass=None, speed=10)
    s.bar([("r", 12)], "G", "papa", bass="waltz", speed=8)
    s.bar([("r", 4), ("G4", 4), ("B4", 4)], "G", "papa", bass="waltz",
          lead=BOX, speed=7)
    s.bar([("r", 4), ("C5", 4), ("D5", 4)], "D7", "papa", bass="waltz",
          lead=BOX, speed=6)
    return s


# --- We Wish You a Merry Christmas (G major, 3/4; last A in A major) -------
def wish():
    s = Song("wish", speed=5, rows_per_bar=12)
    A = [
        ([("G4", 4), ("G4", 2), ("A4", 2), ("G4", 2), ("F#4", 2)], "G"),
        ([("E4", 4), ("E4", 4), ("E4", 4)], "C"),
        ([("A4", 4), ("A4", 2), ("B4", 2), ("A4", 2), ("G4", 2)], "A7"),
        ([("F#4", 4), ("D4", 4), ("D4", 4)], "D"),
        ([("B4", 4), ("B4", 2), ("C5", 2), ("B4", 2), ("A4", 2)], "B7"),
        ([("G4", 4), ("E4", 4), ("D4", 2), ("D4", 2)], "Em"),
        ([("E4", 4), ("A4", 4), ("F#4", 4)], ["C", "D7", "D7"]),
        ([("G4", 8), ("D4", 4)], "G"),
    ]
    B = [
        ([("G4", 4), ("G4", 4), ("G4", 4)], "G"),
        ([("F#4", 8), ("F#4", 4)], "D"),
        ([("G4", 4), ("F#4", 4), ("E4", 4)], "Em"),
        ([("D4", 8), ("A4", 4)], "D"),
        ([("B4", 4), ("A4", 4), ("G4", 4)], "G"),
        ([("D5", 4), ("D4", 4), ("D4", 2), ("D4", 2)], "D7"),
        ([("E4", 4), ("A4", 4), ("F#4", 4)], ["C", "D7", "D7"]),
        # the pickup goes up a tone: E leads into A major
        ([("G4", 8), ("E4", 4)], ["G", "G", "E7"]),
    ]
    s.bar([("r", 8), ("D4", 4)], "G", "papa", bass="waltz")   # intro
    for m, c in A:
        s.bar(m, c, "papa", bass="waltz")
    for m, c in B:
        s.bar(m, c, "papa", bass="waltz")
    for m, c in A[:-2]:                 # one tone higher, brighter
        s.bar(m, c, "bellpapa", bass="waltz", lead=SAW, transpose=2)
    m, c = A[6]                         # "and a happy new..." slowing down
    s.bar(m, c, "bellpapa", bass="waltz", lead=SAW, transpose=2, speed=6)
    s.bar([("G4", 12)], "G", "bellpapa", bass="waltz", lead=SAW,
          transpose=2, speed=7)
    # coda: the last note an octave up, slower, ringing out
    s.bar([("G5", 12)], "G", "bells3", bass="hold", lead=LEAD,
          transpose=2, speed=8, hold=True)
    s.bar([("-", 12)], "G", None, bass=None, speed=8)
    # a breath of silence before the sleigh bells start again
    s.bar([("r", 12)], "G", None, bass=None, speed=6, hush=True)
    return s


# --- writing songs.s --------------------------------------------------------
def build():
    songs = [jingle(), bridge(), wish()]
    nexts = {"jingle": "SONG_BRIDGE", "bridge": "SONG_WISH",
             "wish": "SONG_JINGLE"}
    patterns, index = [], {}
    order = []
    for s in songs:
        rows = s.rows()
        assert len(rows) % s.rpb == 0
        seq = []
        cur = s.speeds[0]
        for p in range(0, len(rows), s.rpb):
            sp = s.speeds[p // s.rpb]
            if sp != cur:
                seq.append("SONG_SPEED, %d" % sp)
                cur = sp
            key = tuple(tuple(c) for row in rows[p:p + s.rpb] for c in row)
            if key not in index:
                index[key] = len(patterns)
                patterns.append((s.name, rows[p:p + s.rpb]))
            seq.append(str(index[key]))
        order.append((s, seq))
    assert len(patterns) < 254

    L = []
    w = L.append
    w("; songs.s - the music of merry-christmas-26, included by sound.s")
    w(";")
    w("; GENERATED by tools/merry-christmas-26/compose.py: do not edit by hand;")
    w("; change the arrangement there and run `make merry-songs`.")
    w(";")
    w("; Jingle Bells and We Wish You a Merry Christmas, traditional; the")
    w("; arrangement is original. Format of the SID piano's tracker:")
    w(";   a row = 3 cells, one per voice; a cell = 2 bytes:")
    w(";     note: 0 empty, $FF note off, else octave * 12 + semitone + 1")
    w(";     instrument: 1-8")
    w(";   an instrument = 6 bytes: waveform (0 triangle, 1 sawtooth, 2 pulse,")
    w(";     3 noise), attack, decay, sustain, release, pulse width.")
    w("; A song: speed (frames per row), rows per pattern, pattern numbers, then")
    w("; SONG_NEXT and the song that follows; SONG_SPEED s changes the speed")
    w("; between two patterns.")
    w("")
    w("SONG_LOOP = $FF                 ; followed by the position to go back to")
    w("SONG_STOP = $FE")
    w("SONG_NEXT = $FD                 ; followed by the next song")
    w("SONG_SPEED = $FC                ; followed by the new frames per row")
    w("")
    w("instruments:")
    for i, (desc, v) in enumerate(INSTRUMENTS):
        w("        .byte " + ", ".join(str(x) for x in v)
          + "   ; %d  %s" % (i + 1, desc))
    w("")
    for i, (s, _) in enumerate(order):
        w("SONG_%s = %d" % (s.name.upper(), i))
    w("song_lo: .byte " + ", ".join("<song_" + s.name for s, _ in order))
    w("song_hi: .byte " + ", ".join(">song_" + s.name for s, _ in order))
    for s, seq in order:
        secs = sum(s.speeds) * s.rpb / 50
        w("song_%s:                     ; %d bars, %.1f s" % (s.name, s.bars, secs))
        w("        .byte %d, %d           ; frames per row, rows per pattern"
          % (s.speeds[0], s.rpb))
        for k in range(0, len(seq), 12):
            w("        .byte " + ", ".join(seq[k:k + 12]))
        w("        .byte SONG_NEXT, " + nexts[s.name])
    w("")
    w("pattern_lo:")
    for k in range(0, len(patterns), 8):
        w("        .byte " + ", ".join("<pat_%d" % n
                                    for n in range(k, min(k + 8, len(patterns)))))
    w("pattern_hi:")
    for k in range(0, len(patterns), 8):
        w("        .byte " + ", ".join(">pat_%d" % n
                                    for n in range(k, min(k + 8, len(patterns)))))
    w("")
    w("; The patterns: one row per line, voice 1 (bass), 2 (melody), 3 (jolly)")
    for n, (name, rows) in enumerate(patterns):
        w("pat_%d:                         ; %s" % (n, name))
        for r, row in enumerate(rows):
            cells = ", ".join("$%02X,%d" % c for c in row)
            w("        .byte %s   ; %02d" % (cells, r))
    w("")
    with open(OUT, "w") as f:
        f.write("\n".join(L))
    total = sum(sum(s.speeds) * s.rpb / 50 for s, seq in order)
    print("Wrote %s: %d patterns, medley %.0f s" %
          (os.path.relpath(OUT), len(patterns), total))


if __name__ == "__main__":
    build()
