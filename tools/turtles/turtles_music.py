#!/usr/bin/env python3
"""Music and sound effects of Defender of the Turtles, written as text, turned into
apps/turtles/songs.s; and a preview of them as WAV files.

    make turtles-music
    python3 tools/turtles/turtles_music.py [-o apps/turtles/songs.s] [--wav DIR]

All original. The patterns use the format of the SID piano's tracker (see
docs/sid-piano.md), as Flappy's do: a row = 3 cells, one per voice; a cell
= a note (octave * 12 + semitone + 1, 0 empty, $FF note off) and an
instrument (1-8). Songs: a speed (frames per row), a list of 16-row
patterns, then SONG_LOOP to a position or SONG_STOP.

Here a pattern is written as three lines of 16 tokens, one per voice:
    .       empty: the voice goes on
    -       note off: the release starts
    A2      a note with the voice's instrument in that pattern
    C#5/7   a note with instrument 7
(sharps only: C C# D D# E F F# G G# A A# B).

LAYERS replace one voice of the night's or the day's song when the beach
gets dangerous, or the jaguar is out (sound.s, mus_tense and mus_jag).

--wav DIR renders every song and effect with a small SID-like synthesizer
(the waveforms, the SID's ADSR times, 50 frames a second, as the player
plays them): an approximation, for listening on the Mac before VICE.
Only the Python standard library is needed.
"""

import argparse
import math
import os
import random
import struct
import wave

# --- instruments ----------------------------------------------------------------------
# waveform (0 triangle, 1 sawtooth, 2 pulse, 3 noise), attack, decay, sustain,
# release (0-15, the SID's), pulse width (0-15, 8 = square)
INSTRUMENTS = [
    ("bass", 2, 0, 7, 6, 3, 6),         # 1  round pulse bass
    ("lead", 2, 1, 9, 8, 6, 4),         # 2  pulse 25 %: the day's melody
    ("flute", 0, 3, 9, 10, 8, 8),       # 3  soft triangle: the night's melody
    ("kick", 0, 0, 5, 0, 1, 8),         # 4  low triangle thump
    ("snare", 3, 0, 6, 0, 3, 8),        # 5  noise
    ("hat", 3, 0, 2, 0, 1, 8),          # 6  short bright noise
    ("pluck", 2, 0, 6, 2, 4, 3),        # 7  thin pulse: the day's chords
    ("marimba", 0, 0, 8, 0, 7, 8),      # 8  struck triangle: the night's arpeggios
]

# --- patterns -------------------------------------------------------------------------
# (name, default instrument of voices 1-3, voice 1, voice 2, voice 3)

def arp(*notes):
    """16 sixteenths going up and down a chord's notes, for the marimba."""
    seq = list(notes) + list(notes[-2:0:-1])
    return " ".join(seq[i % len(seq)] for i in range(16))


NIGHT_BASS = {
    "Am": "A1 . . . . . A1 . E2 . . . A1 . G1 .",
    "F":  "F1 . . . . . F1 . C2 . . . F1 . E1 .",
    "G":  "G1 . . . . . G1 . D2 . . . G1 . B1 .",
    "Em": "E1 . . . . . E1 . B1 . . . E2 . D2 .",
    "Dm": "D2 . . . . . D2 . A1 . . . D2 . C2 .",
    "E":  "E1 . . . . . E1 . B1 . . . E2 . G#1 .",
}
NIGHT_ARP = {
    "Am": arp("A3", "C4", "E4", "A4"),
    "F":  arp("F3", "A3", "C4", "F4"),
    "G":  arp("G3", "B3", "D4", "G4"),
    "Em": arp("E3", "G3", "B3", "E4"),
    "Dm": arp("D3", "F3", "A3", "D4"),
    "E":  arp("E3", "G#3", "B3", "E4"),
}
NIGHT_TUNE = {          # the flute over the chords
    "a1": ["E5 . . . . . D5 . C5 . . . D5 . E5 .",
           "C5 . . . A4 . . . . . . . - . . .",
           "B4 . . . D5 . . . G5 . . . F5 . E5 .",
           "E5 . . . . . . . . . . . - . . ."],
    "a2": ["A5 . . . G5 . E5 . . . D5 . E5 . . .",
           "F5 . . . E5 . C5 . . . A4 . C5 . . .",
           "D5 . . . B4 . G4 . . . B4 . D5 . G5 .",
           "E5 . . . . . . . B4 . . . E5 . . -"],
    "b":  ["F5 . . . A5 . . . G5 . F5 . E5 . . .",
           "E5 . . . C5 . . . A4 . . . . . . .",
           "C5 . . . F5 . . . A5 . G5 . F5 . . .",
           "G#5 . . . . . . . B5 . . . G#5 . E5 ."],
}
NIGHT_CHORDS = {"a1": ["Am", "F", "G", "Em"], "a2": ["Am", "F", "G", "Em"],
                "b": ["Dm", "Am", "F", "E"]}

DAY_BASS = {            # calypso: 3 + 3 + 2
    "C":  "C2 . . C2 . . E2 . G1 . . G1 . . A1 .",
    "F":  "F1 . . F1 . . A1 . C2 . . C2 . . A1 .",
    "G":  "G1 . . G1 . . B1 . D2 . . D2 . . B1 .",
    "Am": "A1 . . A1 . . C2 . E2 . . E2 . . C2 .",
}
DAY_DRUMS = "C2/4 . C7/6 C7/6 D4/5 . C7/6 . C2/4 . C2/4 C7/6 D4/5 . C7/6 C7/6"
DAY_TUNE = {
    "a": ["E5 . G5 . . . E5 . C5 . D5 . E5 . . .",
          "F5 . A5 . . . F5 . C5 . . . A4 . C5 .",
          "D5 . B4 . . . G4 . B4 . D5 . G5 . F5 .",
          "E5 . . . C5 . . . G5 . . . - . . ."],
    "b": ["A5 . . . G5 . E5 . . . C5 . E5 . . .",
          "F5 . . . E5 . D5 . C5 . . . A4 . . .",
          "B4 . D5 . G5 . . . F5 . E5 . D5 . . .",
          "D5 . . . . . . . - . . . G4 . B4 ."],
}
DAY_CHORDS = {"a": ["C", "F", "G", "C"], "b": ["Am", "F", "G", "G"]}

PATTERNS = []           # (name, (inst1, inst2, inst3), v1, v2, v3)
for part in ("a1", "a2", "b"):
    for i, chord in enumerate(NIGHT_CHORDS[part]):
        PATTERNS.append(("night_%s%d" % (part, i + 1), (1, 3, 8),
                         NIGHT_BASS[chord], NIGHT_TUNE[part][i], NIGHT_ARP[chord]))
for part in ("a", "b"):
    for i, chord in enumerate(DAY_CHORDS[part]):
        PATTERNS.append(("day_%s%d" % (part, i + 1), (1, 2, 6),
                         DAY_BASS[chord], DAY_TUNE[part][i], DAY_DRUMS))
PATTERNS += [
    # "night n, get ready": the night's chords climbing, the flute answering
    ("intro", (1, 3, 8),
     "A1 . . . . . . . E2 . . . . . . -",
     ". . . . E5 . . . A5 . . . . . . -",
     "A3 . C4 . E4 . A4 . C5 . E5 . A5 . . -"),
    # "the sun is up": a fanfare in C, with a drum roll
    ("sunup1", (1, 2, 6),
     "C2 . . . . . . . G1 . . . . . . .",
     "C5 . E5 . G5 . C6 . . . G5 . C6 . . .",
     "C2/4 . D4/5 D4/5 C2/4 . D4/5 D4/5 C2/4 . D4/5 D4/5 D4/5 D4/5 D4/5 D4/5"),
    ("sunup2", (1, 2, 6),
     "C2 . . . . . . . . . . . - . . .",
     "E6 . . . D6 . . . E6 . . . . . . -",
     "C2/4 . . . C7/6 . . . C2/4 . . . . . . ."),
    # game over: the night's minor, coming down
    ("over1", (1, 3, 8),
     "A1 . . . . . . . E1 . . . . . . .",
     "E5 . . . D5 . . . C5 . . . B4 . . .",
     "E4 . . . D4 . . . C4 . . . B3 . . ."),
    ("over2", (1, 3, 8),
     "A1 . . . . . . . . . . . - . . .",
     "A4 . . . . . . . . . . . - . . .",
     "A3 . . . E3 . . . A2 . . . - . . ."),
]

# --- songs ----------------------------------------------------------------------------
# (name, frames per row, patterns, loop position or None to stop)
NIGHT = ["night_a1%d" % i for i in range(1, 5)] + ["night_a2%d" % i for i in range(1, 5)] \
    + ["night_b%d" % i for i in range(1, 5)] + ["night_a2%d" % i for i in range(1, 5)]
DAY = ["day_a%d" % i for i in range(1, 5)] + ["day_b%d" % i for i in range(1, 5)] \
    + ["day_a%d" % i for i in range(1, 5)]
SONGS = [
    ("NIGHT", 8, NIGHT, 0),             # calm, A minor, a marimba under a flute
    ("DAY", 6, DAY, 0),                 # from first light: a calypso in C
    ("INTRO", 7, ["intro"], None),
    ("SUNUP", 6, ["sunup1", "sunup2"], None),
    ("OVER", 9, ["over1", "over2"], None),
]

# --- layers ---------------------------------------------------------------------------
# One voice's 16 cells, played instead of the pattern's when the game asks
# (sound.s: mus_tense, mus_jag), from the start of the next pattern:
#   tense_night  voice 3 of the night: drums instead of the marimba, when two
#                or more enemies are on the beach or a nest is being eaten
#   tense_day    voice 3 of the day: the same drums, busier
#   jag_bass     voice 1: a dark, insistent bass while the jaguar is out
# (name, instrument, the 16 cells)
LAYERS = [
    ("tense_night", 6, "C2/4 . C7/6 . D4/5 . C7/6 C7/6 C2/4 . C7/6 C2/4 D4/5 . C7/6 D4/5"),
    ("tense_day", 6, "C2/4 C7 C7 C7 D4/5 C7 C2/4 C7 C2/4 C7 C2/4 C7 D4/5 C7 D4/5 D4/5"),
    ("jag_bass", 1, "A1 . A1 A1 . . A1 . A#1 . A1 . . . E1 ."),
]

# --- sound effects -----------------------------------------------------------------------
# (name, attack/decay, sustain/release, pulse width, frames of (control, freq high))
SFX = [
    ("SHOO", 0x03, 0x00, 0x08,          # a quick whoosh: noise sweeping down
     [(0x81, 0x30), (0x81, 0x28), (0x81, 0x20), (0x81, 0x18), (0x81, 0x12), (0x81, 0x0C)]),
    ("STEAL", 0x06, 0x00, 0x08,         # an egg is taken: two blips going down
     [(0x41, 0x2C)] * 3 + [(0x40, 0x2C)] + [(0x41, 0x21)] * 4),
    ("BACK", 0x06, 0x00, 0x08,          # an egg goes back: two blips going up
     [(0x41, 0x21)] * 3 + [(0x40, 0x21)] + [(0x41, 0x2C)] * 4),
    ("LAY", 0x08, 0x00, 0x08,           # a nest: a little bell, E6 then B6
     [(0x11, 0x57)] * 4 + [(0x11, 0x83)] * 10),
    ("CAW", 0x05, 0x00, 0x08,           # the vulture's shadow: a hoarse cry
     [(0x21, 0x1C), (0x21, 0x1E), (0x81, 0x30), (0x21, 0x1D), (0x21, 0x1B),
      (0x81, 0x28), (0x21, 0x19), (0x21, 0x17)]),
    ("PINCH", 0x02, 0x00, 0x08,         # a crab's pinch: a click
     [(0x41, 0x60), (0x81, 0x50)]),
    ("LOST", 0x0A, 0x00, 0x08,          # a nest is lost: a falling, fading moan
     [(0x21, 0x20 - i) for i in range(0, 20)]),
    ("BUBBLE", 0x03, 0x00, 0x08,        # bubbles in the foam: three quick bloops,
     [(0x11, 0x18), (0x11, 0x24), (0x10, 0x24),     # each sliding up
      (0x11, 0x1C), (0x11, 0x2A), (0x10, 0x2A),
      (0x11, 0x20), (0x11, 0x30)]),
    ("GROWL", 0x0A, 0x00, 0x08,         # the jaguar's eyes: a low growl, noise and
     [(0x41, 0x05), (0x81, 0x04), (0x41, 0x05), (0x81, 0x04),   # a low pulse
      (0x41, 0x06), (0x81, 0x05), (0x41, 0x05), (0x81, 0x04),
      (0x41, 0x04), (0x81, 0x03), (0x41, 0x04), (0x81, 0x03),
      (0x41, 0x03), (0x81, 0x03), (0x41, 0x03), (0x81, 0x02)]),
    ("SURPRISE", 0x05, 0x00, 0x08,      # after Kim's yell: a quick chord climbing,
     [(0x41, 0x22), (0x41, 0x2B), (0x41, 0x33), (0x41, 0x44),   # A, C#, E, A
      (0x41, 0x44), (0x40, 0x44)]),
]

NOTE_NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


def parse(token, inst):
    """A token -> (note byte, instrument)."""
    if token == ".":
        return 0, 0
    if token == "-":
        return 0xFF, 0
    if "/" in token:
        token, i = token.split("/")
        inst = int(i)
    name, octave = token[:-1], int(token[-1])
    n = octave * 12 + NOTE_NAMES.index(name)
    assert 0 <= n <= 84, token
    return n + 1, inst


def pattern_rows(p):
    name, insts, *voices = p
    cells = []
    for v, line in enumerate(voices):
        toks = line.split()
        assert len(toks) == 16, (name, v, len(toks))
        cells.append([parse(t, insts[v]) for t in toks])
    return [[cells[v][r] for v in range(3)] for r in range(16)]


def asm(out):
    L = ["; songs.s - Defender of the Turtles' music and sound effects, included by sound.s",
         "; Generated by tools/turtles/turtles_music.py: edit the music there, then",
         "; make turtles-music. Do not edit by hand.", "",
         "        .segment \"HIDATA\"        ; runs above $8000, see turtles.cfg", "",
         "SONG_LOOP = $FF                 ; followed by the position to go back to",
         "SONG_STOP = $FE", "",
         "; The 8 instruments: waveform, attack, decay, sustain, release, pulse width",
         "instruments:"]
    for i, (name, *vals) in enumerate(INSTRUMENTS):
        L.append("        .byte %s       ; %d  %s" % (", ".join(str(v) for v in vals), i + 1, name))
    L.append("")
    names = [p[0] for p in PATTERNS]
    for i, (name, *_rest) in enumerate(SONGS):
        L.append("SONG_%-6s = %d" % (name, i))
    L.append("song_lo: .byte " + ", ".join("<song_%s" % s[0].lower() for s in SONGS))
    L.append("song_hi: .byte " + ", ".join(">song_%s" % s[0].lower() for s in SONGS))
    for name, speed, pats, loop in SONGS:
        L.append("song_%s:" % name.lower())
        L.append("        .byte %d                 ; frames per row" % speed)
        for k in range(0, len(pats), 8):
            L.append("        .byte " + ", ".join(str(names.index(p)) for p in pats[k:k + 8]))
        L.append("        .byte SONG_LOOP, %d" % loop if loop is not None else "        .byte SONG_STOP")
    L.append("")
    L.append("pattern_lo:")
    for k in range(0, len(names), 6):
        L.append("        .byte " + ", ".join("<pat_%s" % n for n in names[k:k + 6]))
    L.append("pattern_hi:")
    for k in range(0, len(names), 6):
        L.append("        .byte " + ", ".join(">pat_%s" % n for n in names[k:k + 6]))
    L.append("")
    L.append("; The patterns: 16 rows of 3 cells (note, instrument): voice 1 the bass,")
    L.append("; 2 the melody, 3 the arpeggios or the drums")
    for p in PATTERNS:
        L.append("pat_%s:" % p[0])
        for row in pattern_rows(p):
            L.append("        .byte " + ", ".join("$%02X,%d" % c for c in row))
    L.append("")
    L.append("; Layers: 16 cells of one voice, played instead of the pattern's (see")
    L.append("; LAYERS in tools/turtles/turtles_music.py)")
    for name, inst, line in LAYERS:
        toks = line.split()
        assert len(toks) == 16, name
        L.append("layer_%s:" % name)
        cells = [parse(t, inst) for t in toks]
        for k in range(0, 16, 8):
            L.append("        .byte " + ", ".join("$%02X,%d" % c for c in cells[k:k + 8]))
    L.append("")
    L.append("; Sound effects on voice 3: attack/decay, sustain/release, pulse width,")
    L.append("; then frames of (control register, frequency high byte), then 0")
    for i, s in enumerate(SFX):
        L.append("SFX_%-6s = %d" % (s[0], i))
    L.append("sfx_lo: .byte " + ", ".join("<sfx_%s" % s[0].lower() for s in SFX))
    L.append("sfx_hi: .byte " + ", ".join(">sfx_%s" % s[0].lower() for s in SFX))
    for name, ad, sr, pw, frames in SFX:
        L.append("sfx_%s:" % name.lower())
        L.append("        .byte $%02X, $%02X, $%02X" % (ad, sr, pw))
        for k in range(0, len(frames), 8):
            L.append("        .byte " + ",  ".join("$%02X, $%02X" % f for f in frames[k:k + 8]))
        L.append("        .byte 0")
    L.append("")
    with open(out, "w") as f:
        f.write("\n".join(L))


# --- the preview synthesizer --------------------------------------------------------------

RATE = 22050
FRAME = RATE // 50
ATTACK_MS = [2, 8, 16, 24, 38, 56, 68, 80, 100, 250, 500, 800, 1000, 3000, 5000, 8000]
DECAY_MS = [6, 24, 48, 72, 114, 168, 204, 240, 300, 750, 1500, 2400, 3000, 9000, 15000, 24000]


class Voice:
    def __init__(self):
        self.freq = 0.0
        self.wave = 0x10
        self.pw = 0.5
        self.ad = self.sr = 0
        self.gate = False
        self.level = 0.0
        self.stage = "release"
        self.phase = 0.0
        self.noise = 0.0
        self.rng = random.Random(1)

    def set_gate(self, on):
        if on and not self.gate:
            self.stage = "attack"
        if not on:
            self.stage = "release"
        self.gate = on

    def sample(self):
        a, d = ATTACK_MS[self.ad >> 4], DECAY_MS[self.ad & 15]
        s, r = (self.sr >> 4) / 15, DECAY_MS[self.sr & 15]
        if self.stage == "attack":
            self.level += 1000 / (a * RATE)
            if self.level >= 1:
                self.level, self.stage = 1, "decay"
        elif self.stage == "decay":
            self.level = max(s, self.level - 1000 / (d * RATE))
        else:
            self.level = max(0, self.level - 1000 / (r * RATE))
        old = self.phase
        self.phase = (self.phase + self.freq / RATE) % 1
        w = self.wave
        if w & 0x80:
            if self.phase < old or int(self.phase * 8) != int(old * 8):
                self.noise = self.rng.uniform(-1, 1)
            v = self.noise
        elif w & 0x40:
            v = 1 if self.phase < self.pw else -1
        elif w & 0x20:
            v = 2 * self.phase - 1
        elif w & 0x10:
            v = 4 * abs(self.phase - 0.5) - 1
        else:
            v = 0
        return v * self.level


def note_hz(n):
    return 16.3516 * 2 ** (n / 12)


def render(frames_fn, nframes):
    voices = [Voice(), Voice(), Voice()]
    out = []
    for f in range(nframes):
        frames_fn(f, voices)
        for _ in range(FRAME):
            out.append(sum(v.sample() for v in voices) / 3)
    return out


def song_events(song, layers=()):
    """layers: (voice, layer name) played instead of the patterns' cells."""
    name, speed, pats, loop = song
    rows = []
    for p in pats:
        rows += pattern_rows(next(x for x in PATTERNS if x[0] == p))
    for voice, lname in layers:
        _, inst, line = next(x for x in LAYERS if x[0] == lname)
        cells = [parse(t, inst) for t in line.split()]
        rows = [[cells[r % 16] if v == voice else c for v, c in enumerate(row)]
                for r, row in enumerate(rows)]
    if loop is not None:
        rows = rows + rows[loop * 16:] * 1     # once more round the loop
    insts = INSTRUMENTS

    def fn(f, voices):
        if f % speed or f // speed >= len(rows):
            return
        for v, (note, inst) in enumerate(rows[f // speed]):
            if note == 0:
                continue
            if note == 0xFF:
                voices[v].set_gate(False)
                continue
            _, wave, a, d, s, r, pw = insts[inst - 1]
            vc = voices[v]
            vc.wave = [0x10, 0x20, 0x40, 0x80][wave]
            vc.ad, vc.sr, vc.pw = a << 4 | d, s << 4 | r, max(pw, 1) / 16
            vc.freq = note_hz(note - 1)
            vc.gate = False
            vc.set_gate(True)
    return fn, len(rows) * speed + 60


def sfx_events(sfx):
    name, ad, sr, pw, frames = sfx

    def fn(f, voices):
        v = voices[2]
        if f == 0:
            v.ad, v.sr, v.pw = ad, sr, pw / 16
        if f < len(frames):
            ctrl, hi = frames[f]
            v.wave = ctrl & 0xF0
            v.freq = hi * 256 * 985248 / 2 ** 24
            v.set_gate(bool(ctrl & 1))
        elif f == len(frames):
            v.set_gate(False)
    return fn, len(frames) + 40


def write_wav(path, samples):
    peak = max(1e-9, max(abs(x) for x in samples))
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(x / peak * 0.8 * 32767)) for x in samples))


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("-o", "--output", default="apps/turtles/songs.s")
    ap.add_argument("--wav", help="write a preview WAV of every song and effect here")
    args = ap.parse_args()
    asm(args.output)
    size = len(PATTERNS) * 96
    print("Wrote %s: %d patterns (%d bytes), %d songs, %d effects"
          % (args.output, len(PATTERNS), size, len(SONGS), len(SFX)))
    if args.wav:
        os.makedirs(args.wav, exist_ok=True)
        for s in SONGS:
            fn, n = song_events(s)
            write_wav(os.path.join(args.wav, "song_%s.wav" % s[0].lower()), render(fn, n))
        for sname, layers, out in (("NIGHT", [(2, "tense_night")], "night_tense"),
                                   ("DAY", [(2, "tense_day")], "day_tense"),
                                   ("NIGHT", [(0, "jag_bass"), (2, "tense_night")],
                                    "night_jaguar")):
            fn, n = song_events(next(x for x in SONGS if x[0] == sname), layers)
            write_wav(os.path.join(args.wav, "song_%s.wav" % out), render(fn, n))
        allfx = []
        for s in SFX:
            fn, n = sfx_events(s)
            allfx += render(fn, n)
        write_wav(os.path.join(args.wav, "effects.wav"), allfx)
        print("Wrote the previews in", args.wav)


if __name__ == "__main__":
    main()
