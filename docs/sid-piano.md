# SID piano (Commodore 64, PAL)

A music program for the C64 with two screens: a **piano** to play live and edit the sound, and a
**tracker** to write a short tune and play it back.

Source: `apps/sidpiano/sidpiano.s`. Build with `make sidpiano`, try it with `make sidpiano-run`
(VICE) or copy `build/sidpiano.prg` to the real machine and `RUN` it.

1. [How to use the program](#1-how-to-use-the-program)
2. [How it is built](#2-how-it-is-built)

---

# 1. How to use the program

The program starts on the piano screen. `return` switches between the two screens, `run/stop`
goes back to BASIC.

## 1.1 The piano screen

![The SID piano on a C64 PAL: the chord Z C B is held, its three keys are yellow and the voices show G-3, C-3 and E-3](images/sid-piano.png)

- The **parameters** of the sound, each with its value and a bar.
- The three **voices**, with the note each one is playing (`C-3`, `F#4`...) or `---`.
- A **keyboard** of two octaves and the top C. The letter on each key is the computer key that
  plays it, so it is also the key map. The keys of the notes that sound turn yellow. The picture
  shows what *sounds*, not what is pressed: a fourth key with no free voice stays dark, like it
  stays silent. The top C is on both `,` and `q`; the picture shows `q`.
  The picture follows the keys, not the octave: with another octave the same keys play other
  notes, and `z` is always the lowest key of the picture.

| Keys | Action |
|------|--------|
| `z s x d c v g b h n j m ,` | lower octave, 13 notes (`s d g h j` are the black keys) |
| `q 2 w 3 e r 5 t 6 y 7 u i` | the octave above, 13 notes (`2 3 5 6 7` are the black keys) |
| `f1` `f3` `f5` `f7` | triangle, sawtooth, pulse, noise |
| `+` `-` | octave up / down (0-5) |
| cursor up / down | select a parameter (with SHIFT: the other way) |
| cursor left / right | change it, with auto repeat (with SHIFT: the other way) |
| `return` | go to the tracker |
| `run/stop` | back to BASIC |

Up to three notes sound at once, one per SID voice, all with the same patch. A fourth key is
ignored until a voice is free.

Editable parameters: waveform, attack, decay, sustain, release, pulse width, filter mode
(off / low / band / high), cutoff, resonance, octave.

## 1.2 The tracker screen

![The tracker screen: a pattern of 16 rows by 3 voices, the row being played in yellow, the cursor in white, the side panel and the piano keyboard](images/sid-tracker.png)

A tracker is a table of notes that is played from top to bottom. Here the table (the *pattern*)
has **16 rows** and **3 columns**, one for each SID voice. The program plays one row every 6 frames
(0.12 s) and starts again from the top after row 15.

What is on the screen:

- **The pattern**, in the middle. Each cell is a note (`C-3`), a space and an instrument number
  (`1`). `--- -` is an empty cell: the voice keeps doing what it was doing. `=== -` is a **note
  off**: the voice is released and falls silent. The row numbers are bright every fourth row, to
  find your way in the pattern.
- **The row being played** is a yellow band across the pattern.
- **The cursor** is a white block on one cell. It is where the next note goes.
- **The side panel**: `> PLAY` or `  STOP`, the speed (frames per row), the row being played, the
  octave of the notes you write, the length of the pattern.
- **The keyboard** at the bottom is the one of the piano screen: the keys of the notes that sound
  turn yellow. It shows two octaves starting from the octave in the panel; a note outside them
  sounds but does not light a key.
- **The two help lines** at the bottom show the keys: the key in a box, what it does next to it.
  They are grey on purpose: they are passive, the live part of the screen is green, white and
  yellow.

| Keys | Action |
|------|--------|
| `space` | play / stop the pattern |
| cursor keys | move the cursor (with SHIFT: up and left), with auto repeat; at the edges it wraps |
| the piano keys (`z s x d c v ...`) | write that note at the cursor and go down one row |
| `=` | write a note off and go down one row |
| `del` | clear the cell |
| `+` `-` | octave of the notes you write (it is the octave of the piano screen) |
| `return` | go to the piano |
| `run/stop` | back to BASIC |

### Writing a tune

1. Press `return` to open the tracker. It starts with a short example pattern: press `space` to
   hear it, `space` again to stop.
2. Move the cursor to the cell you want with the cursor keys (hold SHIFT to go up or left).
3. Press a piano key: the note is written, you hear it for as long as you hold the key, and the
   cursor goes down one row. Play the notes of a melody one after the other and they fill the
   column.
4. To end a note press `=`: it writes a note off. Without it the note goes on until the next note
   of that voice.
5. `del` clears a cell you do not want. Use `+` and `-` to write in another octave.
6. Press `space` to hear the result. You can keep writing while it plays: a note is played when the
   yellow band reaches its row.

A chord is a row with a note in each of the three columns. A note that starts in the middle of a
longer one restarts the sound of that voice, it does not blend with it.

### What the tracker does not do yet

- The speed (6) and the length (16 rows) cannot be changed.
- The instrument number is stored and shown, but every voice uses the sound of the piano screen.
  Set the sound on the piano screen, then go to the tracker.
- The pattern is in memory only: it is lost when you leave the program.
- On the tracker screen the parameters of the sound cannot be edited, and the voices are silenced
  when you change screen.

---

# 2. How it is built

## 2.1 The parts

![Block diagram: the keyboard and the raster interrupt feed the IRQ; the IRQ writes the SID and the shared state; the main loop reads the state and draws the screen](images/sid-blocks.svg)

The program has two parts that run one after the other, never together:

- The **raster interrupt** (IRQ) runs once per frame, 50 times per second, and does all the work
  that must be on time: it reads the keyboard, runs the controls of the current screen and
  writes the SID. On the tracker screen it also runs the **sequencer**.
- The **main loop** only draws. It does nothing until the IRQ has changed something (the flag
  `dirty`), then redraws the current screen. A redraw can take longer than a frame: the music
  does not wait for it.

The two parts talk through a small **shared state** in RAM: the parameters of the sound
(`param_val`), the note on each voice (`voicekey`, `voicenote`), the pattern (`pat`), the cursor, the
current screen and the flags `dirty` and `redraw`.

The program has two parts that run one after the other, never together:

- The **raster interrupt** (IRQ) runs once per frame, 50 times per second, and does all the work
  that must be on time: it reads the keyboard, runs the controls of the current screen and
  writes the SID. On the tracker screen it also runs the **sequencer**.
- The **main loop** only draws. It does nothing until the IRQ has changed something (the flag
  `dirty`), then redraws the current screen. A redraw can take longer than a frame: the music
  does not wait for it.

The two parts talk through a small **shared state** in RAM: the parameters of the sound
(`param_val`), the note on each voice (`voicekey`, `voicenote`), the pattern (`pat`), the cursor, the
current screen and the flags `dirty` and `redraw`.

The diagram shows the routines. Its source is `images/sid-blocks.mmd` (Mermaid): to draw it again
after a change, `mmdc -i docs/images/sid-blocks.mmd -o docs/images/sid-blocks.svg -s 2`.

## 2.2 Memory

The program is loaded at `$0801` (a BASIC `SYS` line starts it) and takes about 4 KB: roughly
3.3 KB of code, 0.85 KB of constant data (`RODATA`: tables, texts, the starting pattern) and
220 bytes of variables (`BSS`). The screen is the normal text screen at `$0400` with its colour
RAM at `$D800`. Two pointers in zero page (`dst` at `$FB`, `src` at `$FD`) and a third (`cdst` at
`$F9`, the colour RAM pointer) are used by the drawing routines; they are free because the KERNAL
only uses those locations for the RS232 buffers.

`BSS` is not cleared at load: `start` sets what it needs. The pattern in RAM (`pat`, 96 bytes)
is a copy of `pattern_init` in `RODATA`, made at start.

## 2.3 The raster interrupt

A raster IRQ at line 250 (just below the visible screen) replaces the KERNAL IRQ. It runs once per
PAL frame, 50 Hz, and that is the clock of everything: the keyboard, the sequencer, the speed of
the music. The CIA timer interrupt is turned off.

One frame is the routine `frame`:

1. `scan_keys` reads the keyboard.
2. `handle_global`: `return` switches screen, `run/stop` sets `quit`, SHIFT is noted.
3. On the **piano** screen: `handle_ui` (parameters), `scan_piano` and `update_voices`.
   On the **tracker** screen: `handle_tracker` (editing) and `sequencer`.
4. The keys of this frame are copied to `prev`, so the next frame can see which keys *just* went
   down.

`frame` is separate from the IRQ entry so a test can call it without an interrupt.

## 2.4 The keyboard

The CIA1 key matrix is scanned directly: `$DC00` selects a column, `$DC01` returns the rows.
Unlike the KERNAL (`GETIN`) this sees every key that is down, so chords and key releases work.
`keys[c]` holds one bit per row for column `c`. A key press is the key being down now and not in
`prev`: the macro `SKIP_UNLESS_NEW col, mask, label` does that test. The piano keys are listed in
three tables (`key_col`, `key_mask`, `key_note`).

The cursor keys have their own auto repeat (15 frames of delay, then one step every 3 frames).

## 2.5 Sound

- **Pitch**: the PAL SID frequency register is `Hz * 2^24 / 985248`. The table `freq_tab` holds the
  twelve notes of octave 7; lower octaves are the same value shifted right. A4 = 440 Hz is within
  0.03 Hz. A note is a number of semitones above C0, so `play_note` divides it by 12 (octave and
  pitch class), looks the pitch class up and shifts.
- **The patch**: waveform, attack, decay, sustain, release, pulse width and the filter are written
  by `apply_patch` to the three voices and the filter registers. All voices share it.
- **Starting a note**: `play_note` (note in A, voice in X) writes the frequency and then the control
  register with the gate bit on. The piano and the tracker both use it.
- **Piano voices**: each pressed key takes a free voice (round robin, so a voice that just entered
  its release phase is not retriggered immediately). Releasing the key clears the gate bit. The
  array `voicekey` tells which key each voice plays, `$FF` for a free voice.

## 2.6 The tracker

### The pattern

`pat` is 16 rows of 3 cells, 6 bytes per row, 2 bytes per cell:

| Byte | Meaning |
|------|---------|
| note | `0` empty, `$FF` note off, otherwise *semitones above C0* + 1 (C-3 is 37) |
| instrument | a number, stored and drawn but not used yet |

The offset of a cell is `row * 6 + voice * 2`. `cell_offset` computes it for the cursor.

### The sequencer

`sequencer` runs every frame while the tracker screen is up. If `playing` is set it counts frames
in `tick`; when `tick` reaches `speed` it goes to the next row (`prow`, wrapping at 16), calls
`play_row` and sets `dirty` so the yellow band moves.

`space` starts it with `prow = 15` and `tick = speed - 1`: the very same frame advances to row 0, so
there is no delay before the first row.

`play_row` looks at the 3 cells of the row:

- empty: nothing, the voice goes on;
- note off: the gate bit goes off, the release phase starts, `voicekey` becomes `$FF`;
- note: the gate goes **off first**, then `play_note` sets the frequency and the gate on again. The
  gate must really go from 0 to 1 for the envelope to restart: a new note on a voice that was
  still sounding would otherwise glide without a new attack. Between the two writes there is the
  code that computes the frequency, which is plenty of time for the SID to see the edge.

The tracker marks a voice busy with `voicekey = 0` (it has no piano key); the keyboard picture
uses that to know which voices sound.

### Editing

`handle_tracker` calls `handle_cursor` (the cursor, with auto repeat), reads `del`, `=`, `+` and
`-`, and `handle_notes` for the piano keys. A new piano key becomes a note in the cursor's cell
(`put_cell`) and the cursor goes down (`cursor_down`). When the pattern is not playing, the note is
also started on the cursor's voice (`audkey`, `audvoice`) and released when the key goes up, so the
person hears what is written. When it plays, the sequencer is the only one that touches the
voices.

### Drawing

`draw_pattern` writes the 16 rows. Each cell is built by `putc`, which writes a character and
its colour. A cell has three looks:

- normal: note in light green, instrument in cyan, empty in grey, note off in cyan;
- on the row being played: reverse video on yellow (`rvs`, `lock`);
- under the cursor: reverse video, white, over the yellow if the cursor is on the played row.

Reverse video means the character code plus `$80`: the cell shows as a coloured block with the
text cut out. The colour is in colour RAM, so a row can change colour without redrawing the
characters of the next screen.

## 2.7 The piano screen

- **Keyboard picture**: the characters are drawn once when the screen is built (`draw_kbd`), in
  reverse video: a white key is a column of reverse spaces, a black key sits in the gap between
  two white keys. Afterwards only the colour RAM changes (`draw_keys`): each key is coloured once
  per redraw, so it never flickers. The table `key_x` gives the column of each of the 25 notes,
  `key_black` tells black keys from white ones, `key_label` is the letter written on each key.
  The piano screen takes the lit notes from the piano keys, the tracker screen from the notes of
  the voices.
- **Refresh**: the IRQ only sets `dirty`. The main loop clears it *before* it draws, so a change that
  arrives during a redraw is not lost: the next pass draws again.
- **Row table**: `row_lo` / `row_hi` hold the address of each screen row, generated with
  `.repeat`, so the drawing routines do not multiply by 40.

## 2.8 Switching screens

`return` toggles `screen`, silences the voices (`stop_voices`: gate off, sequencer stopped) and sets
`redraw`. The main loop sees `redraw`, calls `draw_screen` (the KERNAL clear-screen routine plus
the fixed part of the new screen: titles, labels, help lines, colour RAM) and then draws the
changing part. The piano and the tracker share the keyboard picture and the voices, but not their
controls.

## 2.9 Drawing and the IRQ do not share variables

The main loop is interrupted every frame. The IRQ routines use `tmp` and `vtmp` as scratch bytes;
if the drawing routines used them too, an interrupt in the middle of a redraw could change a value
(for example the number of cells of a bar) and draw it wrong. So the drawing routines have their
own scratch bytes (`dtmp`, `dvt`, `dpoff`, `dnote`, `dinst`, `rvs`, `cvs`, `lock`, `ccol`).

## 2.10 Exit

`run/stop` stops the raster IRQ, silences the SID and calls the KERNAL `IOINIT`, `RESTOR` and
`CINT` routines, then returns to BASIC.

## 2.11 Testing without hardware

The program was checked in a py65 simulation with a fake CIA key matrix, a logged SID and the screen
and colour RAM read back after each frame:

- **Piano**: note frequencies in several octaves, three-note chords, voice release, waveform keys,
  octave limits, parameter selection and auto repeat, filter bits and the drawn screen, including
  the colour of every key of the picture.
- **Tracker**: the notes and frequencies of the rows, the gate off and on of a repeated note, the
  note off rows, the timing (6 frames per row for 64 frames), the yellow band, the lit keys, the
  switch between the screens, the cursor (moves, wraps, SHIFT, auto repeat), writing notes from
  both key rows, hearing and releasing them, `=`, `del`, the octave, and playing back what was
  written.

The first version of the piano (without the keyboard picture) was also run in VICE and on a real
C64 PAL.

---

# Next steps

- Tracker step 3: the speed and the length of the pattern, saving the pattern.
- Tracker step 4: instruments (the patch of the piano screen, several of them).
- Vibrato, pulse width modulation and a filter sweep driven by the IRQ.
