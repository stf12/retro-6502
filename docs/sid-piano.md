# SID piano (Commodore 64, PAL)

A music program for the C64 with three screens: a **piano** to play live and edit the sounds (8
*instruments*), a **tracker** to write the patterns of a tune (32 of them), each note with its
instrument, and a **song** screen that puts the patterns in order. It plays through
`lib/sidplay.s`, the music player of the games and demos of this repo (see
[sidplay.md](sidplay.md)): what is heard here is what they play.

Source: `apps/sidpiano/sidpiano.s`. Build with `make sidpiano`, try it with `make sidpiano-run`
(VICE) or copy `build/sidpiano.prg` to the real machine and `RUN` it.

1. [How to use the program](#1-how-to-use-the-program)
2. [How it is built](#2-how-it-is-built)

---

# 1. How to use the program

The program starts on the piano screen. `return` goes to the next screen (piano, tracker, song,
piano...), `run/stop`
goes back to BASIC.

## 1.1 The piano screen

![The SID piano on a C64 PAL: the parameters of instrument 1 (pulse waveform, attack, decay, sustain, release, pulse width, filter, cutoff, resonance, octave) with their values and green bars, the three voices silent, the piano keyboard and the help lines](images/sid-piano.png)

- The **parameters** of the sound, each with its value and a bar. The first one is the
  **instrument** (1 to 8): the other six that follow it (waveform to pulse width) are the sound of
  that instrument, so changing them changes that instrument.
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
| `ctrl` + `1` ... `8` | choose the instrument (the same as the first parameter) |
| `return` | go to the tracker |
| `run/stop` | back to BASIC |

Up to three notes sound at once, one per SID voice, all with the instrument chosen. A fourth key is
ignored until a voice is free. While `ctrl` is down the piano keys are silent (`2 3 5 6 7` are
also digits).

Parameters: instrument, waveform, attack, decay, sustain, release, pulse width, filter mode
(off / low / band / high), cutoff, resonance, octave. Waveform to pulse width belong to the
instrument; filter, cutoff, resonance and octave do not (see 1.4).

## 1.2 The tracker screen

![The tracker screen while it plays: a pattern of 16 rows by 3 voices, row 10 being played in yellow and its notes lit on the piano keyboard, the cursor in white on row 00; the side panel shows PLAY, speed 06, row 09/16, octave 3, instrument 1, length 16, and the keys F1-F7 and CTRL 1-8](images/sid-tracker.png)

A tracker is a table of notes that is played from top to bottom. Here the table (the *pattern*)
has **3 columns**, one for each SID voice, and **16 to 64 rows** (it starts with 16). There are
**32 patterns**, `00` to `31`: the title says which one is on the screen, `:` and `;` show the
previous and the next one. All of them have the same length. The program
plays one row every 6 frames (0.12 s) to start with, and starts again from the top after the last
row. The screen shows 16 rows at a time: a *page*. A pattern of 32 rows has two pages, and so on.

What is on the screen:

- **The pattern**, in the middle. Each cell is a note (`C-3`), a space and an instrument number
  (`1`). `--- -` is an empty cell: the voice keeps doing what it was doing. `=== -` is a **note
  off**: the voice is released and falls silent. The row numbers are bright every fourth row, to
  find your way in the pattern.
- **The row being played** is a yellow band across the pattern.
- **The cursor** is a white block on one cell. It is where the next note goes.
- **The page** on the screen is the one with the cursor. While the pattern plays it is the one with
  the yellow band, so the screen follows the music. The row numbers (00 to 63) tell which page it
  is.
- **The side panel**: `> PLAY` or `  STOP`, the speed (frames per row: the lower, the faster),
  the row being played out of the length, the octave and the **instrument** of the notes you
  write, the length of the pattern in rows. Under them, in grey, the keys that change speed,
  length and instrument.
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
| `ctrl` + `1` ... `8` | the instrument of the notes you write (shown in the panel) |
| `f1` `f3` | faster / slower: 1 to 16 frames per row (6 at start; 1 frame is 0.02 s) |
| `f5` `f7` | shorter / longer patterns (all of them): 16, 32, 48 or 64 rows |
| `:` `;` | the previous / next pattern (while it plays, the new one plays) |
| `return` | go to the song screen |
| `run/stop` | back to BASIC |

The function keys do other things here than on the piano screen, where they choose the waveform.

### Writing a tune

1. Press `return` to open the tracker. It starts with a short example pattern: press `space` to
   hear it, `space` again to stop.
2. Move the cursor to the cell you want with the cursor keys (hold SHIFT to go up or left).
3. Press a piano key: the note is written, you hear it for as long as you hold the key, and the
   cursor goes down one row. Play the notes of a melody one after the other and they fill the
   column.
4. To end a note press `=`: it writes a note off. Without it the note goes on until the next note
   of that voice.
5. `del` clears a cell you do not want. Use `+` and `-` to write in another octave, and
   `ctrl` + `1` ... `8` to write with another instrument: the number is shown after the note.
6. Press `space` to hear the result. You can keep writing while it plays: a note is played when the
   yellow band reaches its row.
7. Too fast or too slow? `f1` and `f3` change the speed, also while it plays. For a longer tune press
   `f7`: the pattern grows by 16 rows, the cursor keys take you to the new page.

A chord is a row with a note in each of the three columns. A note that starts in the middle of a
longer one restarts the sound of that voice, it does not blend with it.

### What the tracker does not do yet

- The instruments cannot be edited on the tracker screen: edit them on the piano screen.
- The instrument of a cell cannot be changed without writing the note again.
- Save the patterns and the song before leaving the program (`s` on the song screen): in memory
  they are lost.
- On the tracker screen the parameters of the sound cannot be edited, and the voices are silenced
  when you change screen.

## 1.3 The song screen

A song is the patterns in order: up to **64 positions**, each one a pattern. At the end the song
goes back to a position (the *loop*) and goes on forever, or it stops. A position can also
change the **speed**, from there on: a slower bridge, a faster finale.

On the screen, a page of 16 positions:

- **`POS`** the position, **`PAT`** its pattern, **`SPEED`** its new speed, or `--` for no
  change. The cursor is a white block on the pattern or on the speed.
- **`<- LOOP`** marks the position the end goes back to; **`END`** is after the last one
  (`END STOP` if the song stops there).
- **The position playing** is a yellow band, and the page follows it.
- **The side panel**: `> PLAY` or `  STOP`, the speed at the start, the rows of the patterns,
  the number of positions, the loop.

| Keys | Action |
|------|--------|
| `space` | play / stop the song, from the cursor's position |
| cursor keys | move the cursor: up and down the positions, left and right pattern / speed |
| `+` `-` | the pattern (00-31) or the speed (`--`, 01-16) at the cursor |
| `del` | delete the position |
| `inst` (`shift` + `del`) | insert a copy of the position |
| `f1` `f3` | faster / slower: the speed at the start (the same as the tracker's) |
| `f5` `f7` | one position less / more at the end (the new one has the next pattern) |
| `l` | the loop goes back to the cursor's position; again on the same position: the song stops |
| `e` | edit the cursor's pattern: the tracker screen opens with it |
| `s` | save the song on disk (drive 8), see below |
| `o` | open a song from disk |
| `return` | go to the piano |
| `run/stop` | back to BASIC |

A change to the song while it plays stops it: press `space` again.

### Saving and opening

`s` asks for a name (`SAVE AS:`) and `o` too (`OPEN:`): type it with the letters, the digits,
space, `-` and `.`; `del` takes back the last character, `return` does it, `run/stop` gives up.
The name of the last file stays there, so saving again after a change is `s` and `return`.

The file is a SEQ file on drive 8: a floppy, or the SD card of the Kung Fu Flash or of an SD2IEC.
It has everything: the 32 patterns (only up to the last one used), the song, its speed and loop,
and the 8 instruments. Under the list the program says how it went: `SAVED`, `LOADED`, the
drive's own message if it refused (`DISK: 62, FILE NOT FOUND,00,00`), `NOT A SONG FILE` if the
file is something else, `DRIVE 8 IS NOT ANSWERING`.

### From the tracker to a game, and back

On the Mac, `tools/sidpiano/song.py` turns a saved song into a `songs.s` for a game or a demo,
and a song of any `songs.s` into a file for the tracker. On the SD card a song saved by the
tracker has the name typed on the C64, in capitals, and no extension; give the same kind of
name to a file going the other way (`GAME`, not `game.spt`):

| VS Code | Terminal | What it does |
|---|---|---|
| Tasks → *C64 · sidpiano: a saved song to songs.s…* | `make sidpiano-asm FILE=/Volumes/KFF/tune OUT=build/songs.s` | the song, its patterns and instruments, ready for `lib/sidplay.s` |
| Tasks → *C64 · sidpiano: a song of a songs.s for the tracker…* | `make sidpiano-song SONGS=apps/flappy/songs.s SONG=game OUT=build/GAME` | copy `build/GAME` to the SD card and open `GAME` on the C64 |
| | `make sidpiano-info FILE=...` | what is in a song file |

So the music of Flappy, of Defender of the Turtles or of the Christmas demo can be opened in the
tracker, changed and brought back. What does not fit is said: the tracker has patterns of 16,
32, 48 or 64 rows (the waltz of the Christmas demo has 12), one song at a time (a `SONG_NEXT`
becomes the end), and the layers of the turtles' music are the game's, not the song's.

### Making a song

1. Write the patterns on the tracker screen: `;` for a new one, `:` to go back.
2. On the song screen, `f7` adds a position with the next pattern: 00, 01, 02... Change any of
   them with `+` and `-`, add a repeat with `inst`.
3. Put the loop where the music should start again with `l`: often after an intro.
4. Need a change of tempo? Move the cursor to the speed column of a position and set it.
5. `space` plays from the cursor's position: handy to listen to the end without waiting.

## 1.4 Instruments

An instrument is a sound: a waveform, an envelope (attack, decay, sustain, release) and the width of
the pulse. There are 8. Each note in the pattern remembers its instrument (the digit after the
note), and when the note is played the voice takes that sound. A pattern can use all 8, even in one
row: voice 1 a bass, voice 2 a chord, voice 3 a lead.

| # | Sound | Waveform | A / D / S / R | Pulse width |
|---|-------|----------|---------------|-------------|
| 1 | pulse, the sound the program had | pulse | 0 / 9 / 4 / 6 | 8 |
| 2 | sawtooth lead | sawtooth | 0 / 8 / 6 / 5 | 8 |
| 3 | soft triangle | triangle | 2 / 8 / 8 / 8 | 8 |
| 4 | noise hit | noise | 0 / 5 / 0 / 4 | 8 |
| 5 | thin, plucked pulse | pulse | 0 / 6 / 0 / 5 | 3 |
| 6 | slow, wide pulse | pulse | 6 / 9 / 10 / 9 | 10 |
| 7 | sawtooth bass | sawtooth | 0 / 7 / 8 / 4 | 8 |
| 8 | triangle bass | triangle | 0 / 6 / 10 / 5 | 8 |

To change an instrument: on the piano screen choose it (`ctrl` + digit, or the first parameter with
`left` / `right`), change waveform, envelope or pulse width and play to hear it. Everything that
uses it changes: if the melody uses instrument 2, it gets the new sound. Instruments are in
memory only, like the pattern: they are back to this table when the program starts.

Not part of an instrument: the **filter** (mode, cutoff, resonance) is the same for all voices, it is
a single filter in the SID, and the **octave**.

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
(`param_val`), the note on each voice (`voicekey`, `voicenote`), the patterns (`pats`), the song,
the cursors, the current screen, the instruments and the flags `dirty` and `redraw`.

## 2.2 Memory

The program is loaded at `$0801` (a BASIC `SYS` line starts it) and takes about 9.6 KB: roughly
7.9 KB of code (the music player of `lib/sidplay.s` and the disk included), 1.6 KB of constant
data (`RODATA`: tables, texts, the starting pattern and instruments) and, after it, 12.8 KB of
variables (`BSS`): 12 KB for the 32 patterns, about 500 bytes for the song, 48 for the
instruments and about 100 for the disk. The screen is the normal text screen at `$0400` with its colour RAM at `$D800`.

### Zero page pointers

The 6502 has no 16-bit registers. To read or write at an address that changes at run time (a
screen position, a row of the pattern) the program keeps the address in two consecutive bytes in
zero page, low byte first, and uses the *indirect indexed* addressing mode:

```
lda (src),y     ; read from  (address stored in src/src+1) + Y
sta (dst),y     ; write to   (address stored in dst/dst+1) + Y
```

This mode only works with a pointer in zero page. For example, with `dst` = `$0400` (`dst` =
`$00`, `dst+1` = `$04`) and Y = 5, `sta (dst),y` writes to `$0405`. The routine that copies a text
sets `src` to the string in `RODATA` and `dst` to a screen position, then loops `lda (src),y` /
`sta (dst),y` while Y counts the characters.

| Pointer | Address | Points to |
|---|---|---|
| `dst` | `$FB`-`$FC` | where to write on the screen (`$0400`...) |
| `src` | `$FD`-`$FE` | the text to copy |
| `cdst` | `$F9`-`$FA` | where to write in the colour RAM (`$D800`...) |
| `pp` | `$F7`-`$F8` | a row of the pattern, used by the IRQ (sequencer) |
| `dpp` | `$F5`-`$F6` | a row of the pattern, used by the drawing code |

These locations are free because the KERNAL only uses them for the RS232 buffers and the
keyboard decoder: the program does not use RS232 and has taken over the interrupt, so the KERNAL
keyboard scan never runs. `IOINIT`, `RESTOR` and `CINT` restore the system on exit.

The IRQ can interrupt the drawing code at any moment, so the two never share a pointer: `pp` is
the IRQ's and `dpp` is the drawing's (see 2.9).

`BSS` is not cleared at load: `start` sets what it needs. The pattern in RAM (`pat`, 384 bytes
for 64 rows) is cleared at start and its first page is a copy of `pattern_init` in `RODATA`. The
instruments (`inst_tab`) are a copy of `inst_default`.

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
- **The patch**: waveform, attack, decay, sustain, release and pulse width are the sound of an
  instrument (see "Instruments" in 2.6); the filter is global. `apply_patch` writes the instrument being edited to
  the three voices and the filter to its registers; it runs when something changed
  (`patchdirty`), on the piano screen. The waveform bits of each voice are kept in `vctrl`, one
  byte for each voice, because on the tracker the voices can have different instruments: every
  gate-on and gate-off write uses the `vctrl` of its voice.
- **Starting a note**: `play_note` (note in A, voice in X) writes the frequency and then the control
  register with the gate bit on. The piano and the tracker both use it.
- **Piano voices**: each pressed key takes a free voice (round robin, so a voice that just entered
  its release phase is not retriggered immediately). Releasing the key clears the gate bit. The
  array `voicekey` tells which key each voice plays, `$FF` for a free voice.

## 2.6 The tracker

### The patterns

`pats` holds the 32 patterns (`NPAT`), each with room for 64 rows (`MAX_ROWS`, 384 bytes:
`PAT_BYTES`), 12 KB in all; `cur_base` is where the one on the tracker screen (`cur_pat`)
starts. A pattern is up to 64 rows of 3 cells, 6 bytes per row, 2 bytes per cell. The length is
`plen` rows, always a whole number of pages of 16 (`npages`, 1 to 4):

| Byte | Meaning |
|------|---------|
| note | `0` empty, `$FF` note off, otherwise *semitones above C0* + 1 (C-3 is 37) |
| instrument | 1 to 8, the instrument the note was written with (0 on an empty or note off cell) |

A cell is at `row * 6 + voice * 2`. With 64 rows the offset does not fit in a byte, so the code
does not index the pattern directly: the tables `rowoff_lo` and `rowoff_hi` give where each row
starts, the routine adds `cur_base` and puts the address in a zero page pointer (`pp`), and reads
the cell with `lda (pp),y`, where Y is the voice times 2. The cells are those of the shared
player's format (see [sidplay.md](sidplay.md)), and so are the instruments: the player reads
`inst_tab` as its `instruments`, and finds the patterns through `pattern_lo` / `pattern_hi`. The IRQ uses `pp`, the drawing routines use their own `dpp`, for the reason given in
2.9.

### Instruments

An instrument is 6 bytes: waveform (0-3, an index into `wave_ctrl`), attack, decay, sustain,
release and pulse width, the parameters `P_WAVE` to `P_PW`. The 8 are in `inst_tab` (48 bytes).

The piano screen edits parameters in `param_val`, one byte each, with the same code for all of
them. So the instrument being edited is kept **twice**: in `inst_tab`, and as a copy in
`param_val` (`P_WAVE` to `P_PW`, next to each other so they can be copied as a block).
`inst_cur` says which instrument `param_val` holds. The first parameter, `P_INST`, is the one chosen.

`sync_inst` keeps them together. When `P_INST` is not `inst_cur` it copies `param_val` back to
`inst_tab` for the instrument that is left (`store_inst`), then loads the new one into `param_val`
(`load_inst`). When it is the same it only copies `param_val` to `inst_tab`, so the table always
holds what was edited. `apply_patch` calls it first, so every change on the piano screen is in the
table the same frame. `select_inst` (the `ctrl` + digit keys) sets `P_INST` and calls it at once.

On the tracker the table is the only source: `load_voice` (voice in X, instrument in A) reads one
entry, sets `vctrl` for that voice and writes attack/decay, sustain/release and pulse width
to the voice's registers. `handle_notes` calls it with `inst_cur` for the note heard while
writing; the player has its own `load_voice`, which reads the same table.

The `ctrl` + digit keys are in `handle_global`, so they work on both screens. While `ctrl` is down
`ctrlflag` is set: `scan_piano` reports no key and `handle_notes` does nothing, so that `2 3 5 6 7`
are not also notes. The matrix position of the digits is in `digit_col` and `digit_mask`.

### Playing: the shared player

The tracker and the song are played by `lib/sidplay.s`, the player of the games and demos,
included in a scope of its own (`.scope sidplay`), so that its names (`load_voice`, `play_note`,
`vctrl`...) do not clash with the piano's: the program calls `sidplay::play_song`,
`sidplay::music_tick`, `sidplay::stop_music`. It gives the player two zero page pointers
(`$22`-`$25`), its instruments, its patterns, and two songs:

- **song 0**, `song_buf`: the song of the song screen, built by `build_song` just before it plays;
- **song 1**, `pat_song`: 5 bytes, one pattern in a loop: speed, rows, `cur_pat`, `SONG_LOOP`, 0.
  `space` on the tracker plays it (`play_pattern`).

`playing` says which one plays (1 the pattern, 2 the song). Every frame `sequencer` calls
`music_tick`, then works out the row just played (`prow`: the one before the player's `mus_row`)
and, for the song, the position playing (`spos_play`: the one whose pattern is at the player's
`mus_pos`), and sets `dirty` when they change, so the yellow band moves. When a song without a
loop ends, the player stops and `playing` goes back to 0.

The player calls back the program (the option `SIDPLAY_ON_NOTE`): `on_note` when a row starts a
note, `on_note_off` when it releases a voice. They keep `voicekey` and `voicenote` up to date, so
the keyboard picture lights the notes that sound, as before.

The speed follows `f1` and `f3` at once while a pattern plays (the program writes the player's
`mus_speed`). A new length (`f5` `f7`) stops the music, because the player counts on the length
it started with.

### The song

The song is two tables of `song_len` positions: `ord_pat` (the pattern) and `ord_speed` (the new
speed, 0 for no change), plus `song_loop` (the position the end goes back to, `$FF`: stop). Its
speed at the start is the tracker's `speed`, its rows per pattern the tracker's `plen`.

`build_song` turns them into a song of the player's format in `song_buf`: the speed, the rows,
then for each position its pattern, with `SONG_SPEED` and the speed before it where the speed
changes, and at the end `SONG_LOOP` and the loop's position, or `SONG_STOP`. If the speed changes
anywhere, the loop's position always says its speed too, so that every turn of the loop starts
at the same speed. On the way it notes where each position starts (`ent_off`), where its pattern
is (`pat_off`) and its speed (`eff_speed`): `start_song` uses them to play from the cursor's
position, and `sequencer` to know which position is playing.

Building the song just before playing it keeps the editing simple: the screen changes only the
two tables, and any change while the song plays stops it (`song_edit`).

### Editing

`handle_tracker` calls `handle_cursor` (the cursor, with auto repeat), reads `del`, `=`, `+`, `-`
and the four keys of speed and length, and `handle_notes` for the piano keys. `faster` and `slower`
change `speed` between 1 and 16 (`MAX_SPEED`). `shorter` and `longer` change `npages`; `set_length`
then computes `plen` and keeps the cursor and the row being played inside the new length. The
cursor wraps at `plen`. A new piano key becomes a note in the cursor's cell
(`put_cell`) and the cursor goes down (`cursor_down`). When the pattern is not playing, the note is
also started on the cursor's voice (`audkey`, `audvoice`) and released when the key goes up, so the
person hears what is written. When it plays, the sequencer is the only one that touches the
voices.

### Drawing

`draw_pattern` writes the 16 lines of the screen. First it picks the page: the one of the row
being played while it plays, otherwise the one of the cursor (`dbase` is the first row of the page,
`prr` the row drawn on the line, which is the number shown, the cursor and the yellow band are
compared with). Each cell is built by `putc`, which writes a character and
its colour. A cell has three looks:

- normal: note in light green, instrument in cyan, empty in grey, note off in cyan;
- on the row being played: reverse video on yellow (`rvs`, `lock`);
- under the cursor: reverse video, white, over the yellow if the cursor is on the played row.

Reverse video means the character code plus `$80`: the cell shows as a coloured block with the
text cut out. The colour is in colour RAM, so a row can change colour without redrawing the
characters of the next screen.

### Disk

The song is saved as a SEQ file with the KERNAL's routines, as Word64 does: logical file 15 is
the drive's command channel (`S0:name` scratches the old file, reading it gives the drive's
message), logical file 2 the song (`name,S,W` to write, `name,S,R` to read). The file:

| Bytes | What |
|---|---|
| 12 | the header: `SPT1` (the mark), speed, length in pages of 16 rows, positions, loop (`$FF`: stop), patterns saved, 3 zeros |
| 64 + 64 | `ord_pat` and `ord_speed` |
| 48 | the 8 instruments (`inst_tab`) |
| rows × 6 per pattern | the patterns 00 to the last one that is not empty, each `plen` rows |

The name is typed in the IRQ (`handle_prompt`, with a table of the keys of letters and digits:
`type_col`, `type_mask`, `type_char`); the disk work is done by the main loop (`do_disk`), with
the raster interrupt switched off meanwhile: the KERNAL's serial bus needs no interrupt, and so
nothing touches the keyboard, the SID or the song while a file is read or written. Opening
asks for a SEQ file first and, if the drive answers `64, FILE TYPE MISMATCH`, once more as a
PRG: on the SD card of a Kung Fu Flash or an SD2IEC a file has no type, and is listed as PRG,
both one copied there from the Mac and one the tracker saved there (Word64 does the same). It
reads the header first and checks it (`check_header`): only a song file replaces the song. A
file that ends too early keeps what was read and says so.

`tools/sidpiano/song.py` reads and writes the same file on the Mac. To read a `songs.s` it
assembles it (ca65, ld65) and reads the song, the patterns and the instruments from the binary,
by their labels: so it reads any `songs.s`, whatever macros or tables it is written with.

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

`return` moves `screen` to the next one (piano, tracker, song), silences the voices (`stop_voices`: gate off, sequencer stopped), sets
`redraw` and `patchdirty` (so that, on the piano screen, `apply_patch` gives the instrument being
edited back to the voices after the tracker used other ones). The main loop sees `redraw`, calls `draw_screen` (the KERNAL clear-screen routine plus
the fixed part of the new screen: titles, labels, help lines, colour RAM) and then draws the
changing part. The piano and the tracker share the keyboard picture and the voices, but not their
controls.

## 2.9 Drawing and the IRQ do not share variables

The main loop is interrupted every frame. The IRQ routines use `tmp` and `vtmp` as scratch bytes;
if the drawing routines used them too, an interrupt in the middle of a redraw could change a value
(for example the number of cells of a bar) and draw it wrong. So the drawing routines have their
own scratch bytes (`dtmp`, `dvt`, `dpoff`, `dnote`, `dinst`, `dbase`, `prr`, `rvs`, `cvs`, `lock`,
`ccol`) and their own pointer to a row of the pattern (`dpp`, while the IRQ uses `pp`).

## 2.10 Exit

`run/stop` stops the raster IRQ, silences the SID and calls the KERNAL `IOINIT`, `RESTOR` and
`CINT` routines, then returns to BASIC.

## 2.11 Addresses used by the program

All the hardware and system addresses are defined at the top of `sidpiano.s`. Good places to look
them up: the *Commodore 64 Programmer's Reference Guide*, *Mapping the Commodore 64* (Sheldon
Leemon, COMPUTE!, 1984), the C64-Wiki memory map and <https://www.pagetable.com/c64ref>, which also
has the KERNAL ROM disassembly.

| Address | Name | What the program does with it |
|---|---|---|
| `$0314`-`$0315` | `IRQ_VECTOR` | RAM vector the KERNAL IRQ jumps through. Set to `irq` at start, restored on exit. |
| `$0400`-`$07E7` | `SCREEN` | Text screen, written directly. |
| `$D400`-`$D414` | `SID` | Three voices, 7 registers each (frequency, pulse width, control, AD, SR). |
| `$D415`-`$D416` | `SID_FCLO`, `SID_FCHI` | Filter cutoff. |
| `$D417` | `SID_RES` | Filter resonance and voice routing. |
| `$D418` | `SID_MODE` | Filter mode and volume. |
| `$D011` | `VIC_CTRL1` | Bit 7 is bit 8 of the raster line: cleared, so the line is below 256. |
| `$D012` | `VIC_RASTER` | Raster line that triggers the IRQ (250, just below the visible screen). |
| `$D019` | `VIC_IRQFLAG` | Interrupt flags. Writing 1 to bit 0 acknowledges the raster interrupt. |
| `$D01A` | `VIC_IRQMASK` | Enables the raster interrupt. |
| `$D020`, `$D021` | `VIC_BORDER`, `VIC_BACKGROUND` | Both set to black. |
| `$D800`-`$DBE7` | `COLORRAM` | Colour of each character (cursor, playing row, help lines). |
| `$DC00` | `CIA1_PRA` | Keyboard matrix: column select, active low. |
| `$DC01` | `CIA1_PRB` | Keyboard matrix: rows, a 0 bit is a key down. |
| `$DC02`, `$DC03` | `CIA1_DDRA`, `CIA1_DDRB` | Port A as output, port B as input. |
| `$DC0D` | `CIA1_ICR` | CIA1 interrupts switched off, so only the raster IRQ remains. |
| `$E544` | `K_CLRSCR` | KERNAL: clear the screen. |
| `$EA81` | `IRQ_EXIT` | KERNAL: pull Y, X, A and `RTI`. Jumping here skips the KERNAL keyboard scan. |
| `$FF81`, `$FF84`, `$FF8A` | `K_CINT`, `K_IOINIT`, `K_RESTOR` | KERNAL calls that restore the system on exit. |
| `$FFBA`-`$FFD2` | `SETLFS` ... `CHROUT` | KERNAL file calls: the song on disk. |
| `$90` | `STATUS` | KERNAL I/O status: bit 6 end of file, bit 7 no device. |
| `$22`-`$25` | `songptr`, `patptr` | The shared player's zero page pointers. |
| `$F5`-`$F8`, `$F9`-`$FA`, `$FB`-`$FE` | `dpp`, `pp`, `cdst`, `dst`, `src` | Zero page pointers (see 2.2). |

## 2.12 Testing without hardware

The program was checked in a py65 simulation with a fake CIA key matrix, a logged SID and the screen
and colour RAM read back after each frame:

- **Piano**: note frequencies in several octaves, three-note chords, voice release, waveform keys,
  octave limits, parameter selection and auto repeat, filter bits and the drawn screen, including
  the colour of every key of the picture.
- **Tracker**: the notes and frequencies of the rows, the gate off and on of a repeated note, the
  note off rows, the timing (6 frames per row for 64 frames), the yellow band, the lit keys, the
  switch between the screens, the cursor (moves, wraps, SHIFT, auto repeat), writing notes from
  both key rows, hearing and releasing them, `=`, `del`, the octave, and playing back what was
  written; the speed (limits 1 and 16, the real timing with 3 frames per row), the length (16 to 64,
  limits, the cursor wrapping on 32 rows, the cursor and the row being played clamped when the
  pattern is shortened), the second page (row numbers, the cursor, the screen following the music)
  and a note written on row 20 heard exactly 120 frames after the start.
- **Instruments**: the first parameter, the six values loaded when the instrument changes and kept
  when it changes back, `ctrl` + digit on both screens (and the piano keys silent), a note on the
  piano with the waveform of the instrument, a note written with the instrument chosen, the
  envelope, pulse width and waveform registers of each voice at each row (voices with different
  instruments in the same row), a note off with the waveform of its own voice, and the instrument
  being edited on the voices again after the tracker.

- **Disk** (the simulation's stand-in for drive 8, below): a song saved, a file that is not
  there (the drive's message on the screen), the song changed and opened again as it was saved,
  the patterns too. `song.py` turns the saved file into a `songs.s` and back into the very same
  file, byte for byte.
- **The same music as the games**: Flappy's game song and the turtles' night song, turned into
  tracker files by `song.py`, opened and played by the tracker: every write to the voices of
  the SID is the same as in the game, frame by frame.
- **Patterns and song** (with `tools/sidpiano/sidpiano_sim.py`, below): the pattern played in a
  loop through the shared player and its row on the screen, `:` and `;`, notes written in pattern
  01, positions added with `f7`, a speed change at a position, the loop, the song played from the
  cursor's position, the song built in `song_buf`, and the loop going back to a position that
  changes the speed (this found a bug in the shared player, fixed there: a loop could not start
  with `SONG_SPEED`).

The first version of the piano (without the keyboard picture) was also run in VICE and on a real
C64 PAL.

`tools/sidpiano/sidpiano_sim.py` is that simulation as a tool: it runs the program in py65 with a
script of keys (`key space`, `keys shift+del`, `wait 30`), saves the screen as a picture (with a
stand-in font: there is no character ROM) and prints variables by their name. With a folder as
last argument it also plays drive 8: the KERNAL's file calls are done in Python, on the files of
that folder:

```
make sidpiano      # also writes build/sidpiano.lbl, the names
.venv/bin/python tools/sidpiano/sidpiano_sim.py build/sidpiano.prg build/sidpiano.lbl \
    script.txt build/sim [build/disk]
```

---

# Next steps

- Patterns of any length (the 12 rows of a 3/4 bar), and several songs in one file.
- Edit the instruments on the tracker screen, and the filter per instrument (for example a
  cutoff that moves with the envelope).
- Vibrato, pulse width modulation and a filter sweep driven by the IRQ.
