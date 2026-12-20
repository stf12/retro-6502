# sidplay: the shared music player (C64)

`lib/sidplay.s` is the music player of the C64 programs of this repo: Flappy, Defender of the
Turtles (game and intro), merry-christmas-26 and the SID piano's tracker all include it. It reads the format of the SID
piano's tracker, so a pattern written for one of them plays the same in all the others.

Before, each program had its own copy, grown from Flappy's: the turtles added layers and a
rush, the Christmas demo patterns of any length, tempo changes and songs that chain. Now there
is one player with all of it; each program turns on only the parts it needs.

## The format

![From a song down to a byte: a song is a strip of patterns with a loop back; a pattern is rows of 3 cells; a cell is 2 bytes, note and instrument; an instrument is 6 bytes, waveform, A, D, S, R and pulse width.](images/flappy-song.svg)

*(The figure comes from Flappy's document; since then a song also says how many rows its
patterns have.)*

- **A cell**, 2 bytes: the note (0 empty: the voice goes on; `$FF` note off; else
  octave × 12 + semitone + 1, from C0 = 1 to C7 = 85) and the instrument (1-8).
- **A row**: 3 cells, one per voice, 6 bytes.
- **An instrument**, 6 bytes: waveform (0 triangle, 1 sawtooth, 2 pulse, 3 noise), attack,
  decay, sustain, release (0-15) and pulse width (0-15, the high 4 bits; 8 is a square wave).
- **A song**: its speed (frames per row), its rows per pattern, then the numbers of its
  patterns, and at the end one of:

| Command | What it does |
|---|---|
| `SONG_LOOP, n` | back to position n (0 = the first pattern) |
| `SONG_STOP` | the music stops; the voices fade out |
| `SONG_NEXT, s` | song s starts at once, with its own speed and pattern length |
| `SONG_SPEED, f` | (between two patterns) from here on, f frames per row |

For example, Flappy's game song, and the bridge of the Christmas medley that slows down and
then speeds up into the waltz:

```
song_game:
        .byte 6, 16             ; frames per row, rows per pattern
        .byte P_INTRO1, P_INTRO2, P_A1, P_A2, ...
        .byte SONG_LOOP, 2      ; back to P_A1: the intro plays once

song_bridge:
        .byte 10, 12            ; slow, patterns of 12 rows (3/4)
        .byte 27, SONG_SPEED, 8, 28, SONG_SPEED, 7, 29, SONG_SPEED, 6, 30
        .byte SONG_NEXT, SONG_WISH
```

## Using it

A program gives the player two zero page pointers, turns on the options it wants, includes it,
and provides its songs:

```
songptr = $24                   ; the song being played
patptr  = $26                   ; the row of the pattern being played
sfxptr  = $28                   ; with SIDPLAY_SFX only

SIDPLAY_SFX  = 1                ; the options it wants
SIDPLAY_HOLD = 1
        .include "sidplay.s"    ; (ca65 -I lib)

        .segment "RODATA"
        .include "songs.s"      ; instruments, song_lo/hi, pattern_lo/hi
```

Then, from the raster interrupt, once per frame: `sfx_tick` (with effects) and `music_tick`.
`sound_init` at the start, `play_song` with the song in A.

| Option | What it adds | Used by |
|---|---|---|
| `SIDPLAY_MUSIC_ON` | `play_song` plays only while `music_on` is 1 (music on/off) | Flappy, Turtles |
| `SIDPLAY_SFX` | sound effects on voice 3: `play_sfx`, `sfx_tick`; the music's voice 3 waits, the melody and the bass go on | Flappy, Turtles |
| `SIDPLAY_HOLD` | `hold_music`: the music waits a few frames, so a fanfare sounds alone | Flappy, Turtles |
| `SIDPLAY_RUSH` | `mus_rush` = 1 plays the rows a frame quicker | Turtles |
| `SIDPLAY_ON_PLAY` | the program's `on_play` runs when a song starts | Turtles |
| `SIDPLAY_ON_PATTERN` | the program's `on_pattern` runs when a pattern starts, on the bar | Turtles (layers) |
| `SIDPLAY_GET_CELL` | the program's `get_cell` gives each voice's cell, e.g. from a layer instead of the pattern | Turtles (layers) |
| `SIDPLAY_ON_NOTE` | the program's `on_note` (A the semitone, X the voice) and `on_note_off` (X) run when a row starts or releases a note | the SID piano (lights the keys) |

Without options the player is about 470 bytes (code and tables); `mus_song` always tells which song is playing
(the Christmas demo moves the sleigh with it).

## Checking that nothing changed

Moving three players into one must not change a single note. `tools/sidplay/sidplay_check.py`
builds a test bench around each program's music (`tools/sidplay/harness.s`), plays every song
for a minute in py65, with sound effects, holds, layers and rushes at fixed moments, and records
every write to the SID's registers: the frame, the register, the value.

```
make sidplay-check      # every song of every program: the same as the reference?
make sidplay-ref        # after a change to the music on purpose: a new reference
```

The reference, `tools/sidplay/reference.json`, was recorded with the three old players: the
shared one writes exactly the same values, in the same order, on the same frames, for all 11
songs. A test with a small fault on purpose (the jaguar's layer switched off) is caught at
once, on the two songs that use it.

The SID piano includes the player in a scope of its own (`.scope sidplay` around the
`.include`), because some of its names (`load_voice`, `play_note`, `vctrl`) are also the piano's.

## Next

The SID piano's tracker plays its patterns and its song with this player, saves them on disk,
and `tools/sidpiano/song.py` turns a saved song into a `songs.s` for the games and the demos, and
any song of a `songs.s` into a file the tracker opens (see [sid-piano.md](sid-piano.md)). A
song written on the C64 goes into a game as it is, and the music of a game can be changed on
the C64.
