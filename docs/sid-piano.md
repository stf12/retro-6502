# SID piano (Commodore 64, PAL)

A live instrument for the C64: the keyboard plays the SID, a small screen edits the sound.
Source: `apps/sidpiano/sidpiano.s`. Build with `make sidpiano`, try it with `make sidpiano-run`
(VICE) or copy `build/sidpiano.prg` to the real machine and `RUN` it.

## Keys

| Keys | Action |
|------|--------|
| `z s x d c v g b h n j m ,` | lower octave, 13 notes (`s d g h j` are the black keys) |
| `q 2 w 3 e r 5 t 6 y 7 u i` | the octave above, 13 notes (`2 3 5 6 7` are the black keys) |
| `f1` `f3` `f5` `f7` | triangle, sawtooth, pulse, noise |
| `+` `-` | octave up / down (0-5) |
| cursor up / down | select a parameter (with SHIFT: the other way) |
| cursor left / right | change it, with auto repeat (with SHIFT: the other way) |
| `run/stop` | back to BASIC |

Up to three notes sound at once, one per SID voice, all with the same patch. A fourth key is
ignored until a voice is free.

Editable parameters: waveform, attack, decay, sustain, release, pulse width, filter mode
(off / low / band / high), cutoff, resonance, octave.

## The screen

![The SID piano on a C64 PAL: the chord Z C B is held, its three keys are yellow and the voices show G-3, C-3 and E-3](images/sid-piano.png)

- The parameters, each with its value and a bar.
- The three voices, with the note each one is playing (`C-3`, `F#4`...) or `---`.
- A keyboard of two octaves and the top C. The letter on each key is the computer key that plays
  it, so it is also the key map. The keys of the notes that sound turn yellow. The picture shows
  what *sounds*, not what is pressed: a fourth key with no free voice stays dark, like it stays
  silent. The top C is on both `,` and `q`; the picture shows `q`.
  The picture follows the keys, not the octave: with another octave the same keys play other
  notes, and `z` is always the lowest key of the picture.

## How it works

- **Keyboard**: the CIA1 key matrix is scanned directly (`$DC00` selects a column, `$DC01` reads
  the rows). Unlike the KERNAL (`GETIN`) this sees every key that is down, so chords and key
  releases work.
- **Timing**: a raster IRQ at line 250 replaces the KERNAL IRQ and runs once per PAL frame
  (50 Hz). It scans the keys, handles the controls and writes the SID. The KERNAL keyboard scan is
  skipped (the handler exits through `$EA81`). The main loop only redraws the screen when
  something changed.
- **Pitch**: the PAL SID frequency register is `Hz * 2^24 / 985248`. The table holds the twelve
  notes of octave 7; lower octaves are the same value shifted right. A4 = 440 Hz is within 0.03 Hz.
- **Voices**: each pressed key takes a free voice (round robin, so a voice that just entered its
  release phase is not retriggered immediately). Releasing the key clears the gate bit.
- **Keyboard picture**: the characters are drawn once at start (`draw_kbd`), in reverse video:
  a white key is a column of reverse spaces, a black key sits in the gap between two white keys.
  Afterwards only the colour RAM changes (`draw_keys`): each key is coloured once per redraw, so it
  never flickers. The table `key_x` gives the column of each of the 25 notes, `key_black` tells
  black keys from white ones, `key_label` is the letter written on each key.
- **Exit**: `run/stop` stops the raster IRQ, silences the SID and calls the KERNAL
  `IOINIT`, `RESTOR` and `CINT` routines, then returns to BASIC.

## Testing without hardware

The program was checked in a py65 simulation with a fake CIA key matrix and a logged SID: note
frequencies in several octaves, three-note chords, voice release, waveform keys, octave limits,
parameter selection and auto repeat, filter bits and the drawn screen, including the colour of
every key of the picture. The first version (without the keyboard picture) was also run in VICE and
on a real C64 PAL.

## Next steps

- A tracker: three columns of notes in a pattern, played by the same IRQ.
- Vibrato, pulse width modulation and a filter sweep driven by the IRQ.
