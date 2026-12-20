# retro-6502

6502 assembly for three machines: the EmulationOnline **Chiplab 6502**
board, the **Commodore 64** and the **Apple I** (in MAME). Built on macOS
(Apple Silicon) with cc65, from VS Code.

## Layout

```
chiplab/     Chiplab board: hello.s, chiplab.cfg (memory map), io.s, gfx.s, chiplab.mk,
             and the GFX chip's demos: gfxtest.s, window.s, photo.s, bench.s
c64/         Commodore 64:  hello.s, io.s, c64.mk
apple1/      Apple I:       hello.s, apple1.cfg, apple1.mk, programs/
lib/         shared by the programs: gfx.inc (all machines), sidplay.s (the C64's music player)
apps/        the applications, for one machine or more
  calc/      16-bit calculator, Chiplab + C64: portable code + calc.mk
  sidpiano/  SID piano, C64: sidpiano.s + sidpiano.mk
  flappy/    Flappy, a game for the C64: flappy.s + flappy.mk
  turtles/   Defender of the Turtles, a game for the C64: turtles.s + turtles.mk
    intro/   its intro (poster, instructions) and the disk: intro.s + intro.mk
  word64/    Word64, a word processor for the C64: word64.s + word64.mk
  merry-christmas-26/  a Christmas demo for the C64: merry.s + merry.mk
tools/       host tools in Python: running, emulating, converting, measuring
  flappy/    ... the ones that serve only Flappy
  turtles/   ... only Defender of the Turtles
  word64/    ... only Word64 (see Tools below)
  merry-christmas-26/  ... only the Christmas demo
  sidplay/   ... and the music player's check (make sidplay-check)
docs/        notes, e.g. the Chiplab programming model, the GFX chip, the C64 programs
Makefile     includes the .mk files above; run make from this folder
```

Where things go:

- **`apps/<name>/`**: an application, a program with a name and a life of
  its own (it is used for what it does, it has its own document, it grows),
  for one machine or more.
- **the machine's folder** (`chiplab/`, `c64/`, `apple1/`): what makes the
  machine work or tests it: start-up, memory map, basic I/O, hello world,
  demos of its hardware.
- **`tools/`**: host scripts; the ones that serve a single application go in
  `tools/<name>/`.
- **`docs/`**: all the documents, named after what they describe.

Each machine folder holds its own `io.s`: the basic I/O (read a key,
print a character, quit). A program that links with it and contains only
portable code, like the calculator, moves to another machine by writing
that machine's `io.s`, nothing else.

## Chiplab board: how it works (read this first)

The Chiplab board has **no RAM and no ROM**. A microcontroller clocks the
W65C02 one cycle at a time and reports the bus over USB serial. Your Mac
runs `tools/chiplab_run.py`, which holds the 64 KB memory image, answers
every read and records every write.

So "printing" is a host-side convention defined in this project:

| Address | Name    | Effect                                   |
|---------|---------|------------------------------------------|
| `$F001` | CONSOLE | byte written → printed as a character    |
| `$F000` | EXIT    | any write → the run stops cleanly        |

Code lives at `$8000`, vectors at `$FFFA–$FFFF`. How the Mac and the board
exchange each clock cycle, with a timing diagram:
[docs/chiplab-bus-protocol.md](docs/chiplab-bus-protocol.md). How the host script is
organised (memory, devices, trace, GFX chip):
[docs/chiplab-run-architecture.md](docs/chiplab-run-architecture.md).

## One-time setup (iMac M1)

```bash
# 1. Command-line tools (make, git, python3)
xcode-select --install

# 2. Homebrew (skip if you already have it) — https://brew.sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# 3. 6502 assembler/linker (native arm64)
brew install cc65

# 4. VS Code + its `code` command
brew install --cask visual-studio-code
```

Then open this folder in VS Code (`code .`), accept the recommended
extensions, and in the terminal run once:

```bash
make setup      # creates .venv with pyserial, py65 and pygame-ce
```

## Daily use

VS Code tasks are named *machine · program: action*, for example
*Chiplab · calc: run with disassembled trace*. A name ending in "…"
asks for input first.

| VS Code                         | Terminal      | What it does                     |
|---------------------------------|---------------|----------------------------------|
| ⇧⌘B → *Chiplab · hello: build*  | `make`        | assemble + link `build/hello.bin`|
| Tasks → *Chiplab · hello: run*  | `make run`    | upload/run on the board          |
| Tasks → *Chiplab · hello: run with bus trace* | `make trace`  | same, printing every bus cycle   |
| Tasks → *Chiplab · hello: run with disassembled trace* | `make trace-asm` | same, one disassembled line per instruction (see below) |
| Tasks → *Chiplab · board: list serial ports* | `make ports`  | find the board's device name     |

The port is auto-detected (`/dev/cu.usbmodem…` or `/dev/cu.usbserial-…`).
Override with `make run PORT=/dev/cu.usbmodem1101`.
Other programs: put `foo.s` in `chiplab/` and run `make run PROG=foo`.

### Disassembled trace

`make trace-asm` (and `make calc-trace-asm` for the calculator) runs the
program and writes one line per instruction to `build/<program>.asm-trace.txt`,
while the program's own output stays in the terminal. For any image already
built, `make trace-bin BIN=build/calc.bin CYCLES=0` writes the trace next to
it and opens it in VS Code; the task *Chiplab · any .bin: disassembled trace…*
asks for the file and the number of cycles.

```
 cycle  address   label        bytes     instruction                bus
  2327  $8154     @loop        4E 05 02  LSR $0205  ; num2+1        R $0205(num2+1)=$00  W $0205(num2+1)<-$00
  2332  $8157                  6E 04 02  ROR $0204  ; num2          R $0204(num2)=$05  W $0204(num2)<-$02
  2337  $815A                  90 10     BCC $816C  ; @shift
```

- Instruction starts come from the 6502's SYNC pin (`sync=1` from the board).
  On a board that does not report it, the trace falls back to one line per
  bus cycle after 64 cycles.
- The **bus** column lists the instruction's other accesses: data reads and
  writes, stack, dummy cycles. Operand bytes are not repeated.
- Names come from the ld65 label file next to the image (`build/hello.lbl`),
  as `name` or `name+offset`. Assemble with `-g` to include local labels.
- Disassembly uses py65 (`make setup` installs it; in an existing venv:
  `.venv/bin/pip install py65`). The code is in `tools/asm_trace.py`.

Expected output:

```
[chiplab] /dev/cu.usbmodem1101
Hello, World!

[chiplab] program exited after ~200 cycles
```

### Graphics

The Chiplab can also draw: `tools/gfx_chip.py` emulates a graphics chip
with a 320x200 screen and the 16 C64 colours, shown in a window on the
Mac. Programs use the graphics library: the interface is
[lib/gfx.inc](lib/gfx.inc), the Chiplab implementation `chiplab/gfx.s`.

```asm
        .include "gfx.inc"
        jsr gfx_init
        PAPER BLUE
        jsr clear_screen
        PEN YELLOW
        LINE 10, 20, 300, 150           ; macro: constant values
        lda radius                      ; computed values: store the
        sta gfx_r                       ; gfx_* variables yourself
        stz gfx_r+1
        jsr draw_circle
```

Parameters go in the `gfx_*` variables, 16 bit, low byte first; on the
Chiplab they are the chip's own registers, so nothing is copied. The
routines change only A, and leave the `gfx_*` variables as they are.
`lib/gfx.inc` lists every routine; the chip itself is described in
[docs/gfx-chip.md](docs/gfx-chip.md).

| VS Code | Terminal | What it draws |
|---|---|---|
| Tasks → *Chiplab · gfxtest: run* | `make run PROG=gfxtest CYCLES=0` | every routine: colours, lines, circles, XOR, clipping |
| Tasks → *Chiplab · window: run* | `make run PROG=window CYCLES=0` | a Macintosh Classic style window, its content clipped |

![The window demo: a Macintosh Classic style window with a 6502 chip drawn over rainbow rings](docs/images/window-demo.png)

*`chiplab/window.s` drawn by the Chiplab's 6502: every shape is a call
to the graphics library, the "6502" lettering is a table of rectangles,
and the rings are cut at the window's edge by the clip rectangle.*

Add `GFX_PNG=build/screen.png` to save the final screen. The window opens
at the first access to the graphics, so text programs never open one, and
stays open after the program ends: close it or press Esc.

### Pictures

The chip has no "pixel" command, so a picture is drawn as horizontal strips
of one colour, one `fill_rect` each. `tools/img2gfx.py` does the conversion
(it needs pygame-ce, which `make setup` installs): it fits the picture on
the 320x200 screen, stretches contrast and saturation (the C64 palette is
dull: red comes out as salmon otherwise), and picks the nearest of the 16
colours for every block, with Floyd-Steinberg dithering. `chiplab/photo.s`
reads the strips and draws them with the graphics library.

```bash
make photo-data IMG=~/Pictures/me.png   # chiplab/photo.gfx + build/photo-preview.png
make run PROG=photo CYCLES=0            # draw it on the board
```

Look at `build/photo-preview.png` first: it is exactly what the chip will
draw. The repository comes with a picture already converted, so the second
command works as it is. The default is 160x100 blocks of 2x2 pixels: about
9500 strips at 91 cycles each, so about 17 minutes at 0.86 kHz. Options go in
`IMG_ARGS`, e.g. `make photo-data IMG=me.png IMG_ARGS="--scale 4"`:

| Option | Effect |
|---|---|
| `--scale N` | block size in pixels: 1 (full detail), 2 (default), 4, 5, 8, 10. Bigger is coarser and much faster |
| `--dither none --clean 2` | flat areas instead of dots: far fewer strips, a poster look |
| `--sat X`, `--cut P` | saturation boost (default 1.6); % of the darkest and brightest values ignored when stretching contrast (default 1) |
| `--fit` | `contain` (default, bars around), `cover` (fills the screen, crops), `stretch` |
| `--bg N` | colour of the bars (default 0, black) |

The strips must fit in the 32 KB ROM of the image: the script says so if
they do not. At full detail with dithering a photo does not fit and would
take hours, which is why 2x2 blocks are the default.

Single-file programs in `chiplab/` are linked with the library
(`build/chiplab/chiplab.lib`, made with `ar65`): ld65 takes only the
modules a program uses, so `hello.bin` gets no graphics code.

## Commodore 64 version

`c64/hello.s` is the same program for the C64's 6510 (NMOS 6502):
`BRA` becomes an always-taken branch, output goes through the KERNAL
routine CHROUT (`JSR $FFD2`), and `RTS` returns to BASIC.

| VS Code                  | Terminal       | What it does                         |
|--------------------------|----------------|--------------------------------------|
| Tasks → *C64 · hello: build* | `make c64`     | builds `build/hello-c64.prg`         |
| Tasks → *C64 · hello: run in VICE* | `make c64-run` | opens it in the VICE emulator      |

The .prg includes a BASIC line `SYS 2061`, so it starts with a plain `RUN`.

- **VICE**: `brew install --cask vice`. If `make c64-run` can't find it,
  drag `build/hello-c64.prg` onto the x64sc app, or run
  `make c64-run X64=/path/to/x64sc`.
- **Real C64 with Kung Fu Flash**: copy `hello-c64.prg` to the SD card,
  pick it in the Kung Fu Flash menu, and it loads and runs.
  On a plain disk: `LOAD"HELLO-C64",8` then `RUN`.

## Calculator (16-bit unsigned, Chiplab + C64)

Type `1234*56`, `300+45`, `1000/7` or `90-12` and press RETURN.
Spaces are allowed; an empty line ends the program. Range 0-65535.

| File | What it holds |
|---|---|
| `apps/calc/calc.s` | main loop: reads the line, calls the operation, prints, handles errors |
| `apps/calc/math16.s` | add, subtract, multiply (shift and add), divide (shift and subtract) |
| `apps/calc/numio.s` | decimal text to number and back, string printing |
| `chiplab/io.s` | Chiplab I/O: `$F004` keyboard, `$F001` console, `$F000` exit, reset vector |
| `c64/io.s` | C64 I/O through the KERNAL: CHRIN `$FFCF`, CHROUT `$FFD2` |

The files in `apps/calc/` are identical on both machines; only the
machine's `io.s` changes. They use plain 6502 instructions only: the C64
build is assembled as 6502, so a 65C02-only instruction would be an error.

| VS Code | Terminal | What it does |
|---|---|---|
| Tasks → *Chiplab · calc: build* | `make calc` | builds `build/calc.bin` |
| Tasks → *C64 · calc: build* | `make calc-c64` | builds `build/calc-c64.prg` |
| Tasks → *Chiplab · calc: run* | `make calc-run` | runs on the Chiplab, no cycle limit (Ctrl-C stops) |
| Tasks → *Chiplab · calc: run with disassembled trace* | `make calc-trace-asm` | same, trace in `build/calc.asm-trace.txt` |
| Tasks → *C64 · calc: run in VICE* | `make calc-c64-run` | opens the C64 version in VICE |

On the Chiplab each line takes roughly 10-25 s (about 1,500-3,500 cycles
at ~170 cycles/s): turning numbers into text and back costs more than the
arithmetic itself. On the C64 it is instant.

## SID piano (C64)

A music program for the C64 (PAL) with three screens: a piano to play live
and edit the sound of 8 instruments, a tracker to write 32 patterns of up
to 64 rows on the three SID voices, and a song screen that puts them in
order (up to 64 positions, speed changes, a loop), saved on disk. It
plays through `lib/sidplay.s`, the player of the games and demos, and
`tools/sidpiano/song.py` turns a saved song into a `songs.s` for them, or
their music into a file for the tracker. `return` goes to the next
screen, `run/stop` back to BASIC.

| VS Code | Terminal | What it does |
|---|---|---|
| Tasks → *C64 · sidpiano: build* | `make sidpiano` | builds `build/sidpiano.prg` |
| Tasks → *C64 · sidpiano: run in VICE* | `make sidpiano-run` | opens it in VICE |
| Tasks → *C64 · sidpiano: a saved song to songs.s…* | `make sidpiano-asm FILE=… OUT=…` | a song saved by the tracker, for a game or a demo |
| Tasks → *C64 · sidpiano: a song of a songs.s for the tracker…* | `make sidpiano-song SONGS=… SONG=… OUT=…` | the music of a game, for the tracker |

On the real machine, copy `build/sidpiano.prg` to the Kung Fu Flash SD card
and pick it from the menu.

![The tracker screen while it plays: a pattern of 16 rows by 3 voices, row 10 being played in yellow and its notes lit on the piano keyboard, the cursor in white on row 00; the side panel shows PLAY, speed 06, row 09/16, octave 3, instrument 1, length 16, and the keys F1-F7 and CTRL 1-8](docs/images/sid-tracker.png)

How to use it and how it is built (raster IRQ, keyboard matrix, SID
envelopes, the patterns and the song in the format of the shared player):
[docs/sid-piano.md](docs/sid-piano.md).

## Flappy (C64 game)

A Flappy Bird style game for the C64 (PAL), written step by step.
Done so far: the bird (step 1: gravity, flaps, death on the ground), the
pipes (step 2: smooth scrolling, random gaps), the game (step 3:
collisions, score in a sprite, best score), the sound (step 4: three
original tunes in the SID tracker's format, sound effects), the levels
(step 5: Training, Normal, Champion), the parallax (step 6: a city
skyline at half speed and clouds passing behind the pipes) and the title
logo (step 7: rainbow stripes made with raster interrupts; step 8: the
colours cycle and FIRE TO FLY blinks), and HARDER with a fanfare when
Training gets harder (step 9), and best scores saved on disk, with R to
reset them (step 10).

| VS Code | Terminal | What it does |
|---|---|---|
| Tasks → *C64 · flappy: build* | `make flappy` | builds `build/flappy.prg` |
| Tasks → *C64 · flappy: run in VICE* | `make flappy-run` | opens it in VICE |
| Tasks → *C64 · flappy: demo in VICE (plays by itself)* | `make flappy-demo-run` | builds `build/flappy-demo.prg` and opens it |
| Tasks → *C64 · flappy: build the music as a SID file* | `make flappy-sid` | builds `build/flappy.sid`, the music for any SID player |
| Tasks → *C64 · flappy: measure the performance* | `make flappy-profile` | runs the demo in py65 and shows where the CPU time goes |
| Tasks → *C64 · flappy: measure the memory* | `make flappy-memory` | shows how many bytes each part takes and how much RAM is free |

Choose the level on the title screen with the joystick (up / down) or
`1` `2` `3`. Flap with fire (or up) on a joystick in port 2, or with
`space`; `S` switches the music on and off; `run/stop` goes back to
BASIC. On the real machine, copy `build/flappy.prg`
to the Kung Fu Flash SD card and pick it from the menu.

![Flappy: the bird flying between scrolling pipes, in front of a city skyline and under clouds, over grass and sand, the score at the top](docs/images/flappy.png)

How it works, with figures (raster IRQ, 8.8 fixed-point physics, fine and
coarse scrolling racing the beam, multicolour characters and sprites,
collisions read from screen memory, parallax with soft-scrolled
characters and sprites behind the pipes, raster colour stripes in the logo, a BCD score drawn into a sprite,
a music player and sound effects on the SID, reading joystick and
keyboard straight from the CIA, the levels, the performance measured
cycle by cycle, and the memory byte by byte):
[docs/flappy.md](docs/flappy.md). The figures are drawn from the data in
`flappy.s` by `tools/flappy/flappy_figures.py` (`make flappy-figures`).

## Defender of the Turtles (C64 game)

A game for the C64 (PAL), written step by step, its dynamics inspired by
Commando turned around: Kim does not attack, she defends the sea turtles
that lay their eggs on a volcanic beach, keeping crabs, vultures and a
jaguar away from the nests until dawn, when the hatchlings run to the sea.
In 21 steps so far: four light steps from night to dawn, a beach up to
four screens wide that scrolls with Kim, three kinds of enemies (each with
its warning), a radar that shows the nests in danger, Kim's yell in her own
voice, music that follows the danger, nights one harder than the other and
the night's points at dawn, and an intro with a poster and instructions on
a disk. The steps, one line each, are at the top of
[docs/turtles.md](docs/turtles.md).

![Defender of the Turtles: the poster of the intro. Kim in the middle, her stick raised against the vulture, her ponytail flying; a turtle at each side; the jaguar on the left, the crabs on the right; the title above, on the night sea](docs/images/turtles.png)

| VS Code | Terminal | What it does |
|---|---|---|
| Tasks → *C64 · turtles: build* | `make turtles` | builds `build/turtles.prg` |
| Tasks → *C64 · turtles: run in VICE* | `make turtles-run` | opens it in VICE |
| | `make turtles-gfx` | redraws `apps/turtles/gfx.s` from the art in `tools/turtles/turtles_gfx.py` |
| Tasks → *C64 · turtles: measure the performance* | `make turtles-profile` | plays 5 nights in py65 and shows where the CPU time goes |
| | `make turtles-music` | writes `apps/turtles/songs.s` from `tools/turtles/turtles_music.py`, and WAV previews in `build/music` |
| | `make turtles-balance` | a bot plays 8 games of 5 nights: eggs saved and lost, night by night (`docs/images/turtles-balance.svg`) |
| | `make turtles-voice` | writes `apps/turtles/voice.s` (Kim's yell) from `apps/turtles/kim_voice.m4a`, and `build/voice.wav` (needs ffmpeg and numpy) |
| | `make turtles-figures` | draws the figures of `docs/turtles.md` from the game's art and numbers |
| Tasks → *C64 · turtles: disk in VICE* | `make turtles-d64-run` | builds `build/turtles.d64` (the intro, then the game) and opens it in VICE |
| | `make turtles-intro` | builds `build/turtles_intro.prg`, the intro alone (it needs the disk to load the game) |
| | `make turtles-poster` | redraws the poster, `apps/turtles/intro/art.s`, from `tools/turtles/turtles_poster.py` |

Walk with a joystick in port 2 or with `W` `A` `S` `D` (hold a direction
and Kim runs), shoo with fire or `space` (fire also starts a night and goes
on after a message); fire held and the stick left-right-left-right for
Kim's yell; `M` switches the music off and on; `N` jumps to the next light
step and `J` calls the jaguar (both for testing); `run/stop` goes back to
BASIC.

How to play and how it works, with figures: [docs/turtles.md](docs/turtles.md).
Its music, effects and Kim's voice: [docs/turtles-sound.md](docs/turtles-sound.md).

## merry-christmas-26 (C64 Christmas demo)

A Christmas card for the C64 (PAL): a Nordic village by a frozen sea under
the falling snow, Santa's sleigh crossing the sky at three depths (far,
middle, and near and big, waving), a gift dropped in front of each house, a
Christmas tree and a snowman, BUON NATALE DAL LITTLE COMPUTER MUSEUM
scrolling at the bottom, and Jingle Bells and We Wish You a Merry Christmas
on the SID. Nothing to press; `run/stop` resets the machine.

![merry-christmas-26: the village by the sea under the snow, Santa's sleigh close and big over the horizon, the Christmas tree and the snowman in the corners, the scroller at the bottom](docs/images/merry-christmas-26.png)

| VS Code | Terminal | What it does |
|---|---|---|
| Tasks → *C64 · merry-christmas-26: build* | `make merry` | builds `build/merry-christmas-26.prg` |
| Tasks → *C64 · merry-christmas-26: run in VICE* | `make merry-run` | opens it in VICE |
| Tasks → *C64 · merry-christmas-26: build the music as a SID file* | `make merry-sid` | `build/merry-christmas-26.sid`, for any SID player |
| Tasks → *C64 · merry-christmas-26: render the music to WAV* | `make merry-wav` | the real player in py65 through reSID, to a WAV file |
| | `make merry-songs` | writes `songs.s` from the arrangement in `tools/merry-christmas-26/compose.py` |
| | `make merry-scene` | writes `scene.s` from the drawing in `tools/merry-christmas-26/scene.py` |
| | `make merry-figures` | draws the figures of `docs/merry-christmas-26.md` |
| | `make merry-screenshot` | a picture of the demo without VICE (`snapshot.py`) |

How it works, with figures (two raster interrupts, the VIC-II in bank 3
with sprites under the KERNAL, snow falling by rolling characters, the
sleigh's depths driven by tables, gifts that turn from sprites into
characters, a medley that changes tempo bar by bar):
[docs/merry-christmas-26.md](docs/merry-christmas-26.md).

## Word64 (C64 word processor)

A word processor for the C64, written step by step. Done so far: the text
engine (step 1), the disk (step 2), the menu bar (step 3), blocks and
search (step 4), a file browser and texts on the Mac (step 5). Type and
edit up to about 42 KB of text; the lines wrap on whole words at 39
columns and the screen scrolls with the cursor. Texts are saved and loaded
as SEQ files on drive 8. The status line shows the file name, `*` if not
saved, the line (paragraph), the column and the free bytes.

| VS Code | Terminal | What it does |
|---|---|---|
| Tasks → *C64 · word64: build* | `make word64` | builds `build/word64.prg` |
| Tasks → *C64 · word64: run in VICE* | `make word64-run` | opens it in VICE |
| Tasks → *C64 · word64: a saved text to UTF-8…* | `make word64-txt FILE=…/LETTER` | a text saved by Word64, to read on the Mac |
| Tasks → *C64 · word64: a text from the Mac to Word64…* | `make word64-seq FILE=…/letter.txt` | a text from the Mac, for Word64 |

Keys: a tap on `C=` (or `run/stop`) opens the menu bar (File, Edit,
Search, Go). `C=` + `O` open (a list of the texts on the disk), `C=` + `S`
save, `C=` + `D` directory, `C=` + `N` new, `C=` + `Q` quit; `C=` + `B`
selection on / off, `C=` + `C` / `X` / `V` copy, cut, paste, `C=` + `A`
select all; `C=` + `F` find, `C=` + `G` next, `C=` + `R` replace. Cursor
keys to move, `del` / `inst` to delete before / under the cursor, `home` /
`clr` for the start / end of the line, `f1` / `f7` for a page up / down,
`f2` / `f8` for the start / end of the text, `f3` graphic characters on /
off (`C=` + a key types them). Next step: printing.

How to use it: [docs/word64.md](docs/word64.md). How it is built (the gap buffer, the line
layout, the disk, the menus, the clipboard under the KERNAL, the search):
[docs/word64-dev.md](docs/word64-dev.md).

## Apple I version

`apple1/hello.s` is the same program for the Apple I (MOS 6502, NMOS).
It is loaded at `$0280`, prints through the Woz Monitor routine ECHO
(`JSR $FFEF`, character with bit 7 set) and returns to the `\` prompt
with `JMP $FF1F`. UPPERCASE only: the Apple I has no lowercase.

| VS Code                            | Terminal           | What it does |
|------------------------------------|--------------------|--------------|
| Tasks → *Apple I · hello: build* | `make apple1`      | builds `build/hello-apple1.bin` and `.woz`, prints the hex to type |
| Tasks → *Apple I · hello: run in terminal (quick check)* | `make apple1-sim`  | runs it in py65 with a fake ECHO: instant check, no ROMs |
| Tasks → *Apple I · hello: run in MAME* | `make apple1-run`  | starts MAME's Apple I and types the program into the Woz Monitor |
| —                                  | `make apple1-snap` | same, but loads it as a snapshot: starts instantly |

- `apple1-sim` needs py65 in the project venv: `.venv/bin/pip install py65`.
- **By hand** (MAME, POM1 or a real Apple I / replica): at the `\` prompt
  type the lines in `build/hello-apple1.woz`; the last line, `280R`,
  starts the program.
- `tools/bin2woz.py` works for any program: `python3 tools/bin2woz.py file.bin --addr 0x300`.

### MAME setup

- **Install**: `brew install mame` (skip if you already have it).
- **ROMs**: MAME does not include the Apple I firmware. Put the ROM sets,
  still zipped, in `~/Applications/mame/roms` (the default in `apple1/apple1.mk`):
  - `apple1.zip`: `apple-a1.a1`, `apple-a2.a2` (Woz Monitor), `s2513.d2` (character generator)
  - `a1cass.zip`: `apple-a3.3`, `apple-a4.4` (cassette interface card, fitted by default)

  Check with `mame -verifyroms apple1 -rompath ~/Applications/mame/roms`.
  A different folder: `make apple1-run MAME_ROMPATH=/your/roms/folder`.
  MAME's own default `rompath` is just `roms`, i.e. relative to the folder
  it is started from, so there is no global ROM folder to discover.
- **Keyboard**: by default MAME maps key *positions* to a US keyboard.
  On a British/International Mac keyboard `#` is Option+3, which reaches
  the Apple I as `3`; `"` is on Shift+'. Easiest fix: press **Tab** for
  MAME's menu and set *Keyboard Mode* to **Natural**.
- **Quitting**: the Makefile passes `-ui_active`, so **Esc** quits MAME.
  Otherwise close the window, or run `killall mame` from a terminal.

## Apple I Integer BASIC

Woz's original BASIC lives in the 4 KB of RAM at `$E000-$EFFF`.
Put the 4096-byte image at `apple1/basic.bin` (or pass `BASIC=path`).
The original, unpatched version ends with the bytes `0C E0`:
`tail -c 2 apple1/basic.bin | od -t x1`. One source is `images/basic.rom`
in https://github.com/jscrane/Apple1, whose `data/` folder also has
ready-to-type programs: copy them to `apple1/programs/`.

| VS Code                              | Terminal | What it does |
|--------------------------------------|----------|--------------|
| Tasks → *Apple I · BASIC: start* | `make basic-run` | loads BASIC and starts it (`>` prompt) |
| Tasks → *Apple I · BASIC: type in a program…* | `make basic-prog PROG=apple1/programs/HAMURABI.txt` | starts BASIC, types the listing, then `RUN` |
| Tasks → *Apple I · machine code: type in a program…* | `make woz-prog PROG=apple1/programs/life.txt RUN=2000` | types Woz Monitor hex and runs it (`microchess.txt`: `RUN=300`) |

How it works:

- `tools/bin2snp.py` wraps a binary into a MAME snapshot (`.snp`:
  `"LOAD:"` + big-endian start address + `"DATA:"` + bytes), which MAME
  loads at startup with `-snapshot`.
- MAME's apple1 snapshot loader has an off-by-one: a load that ends at
  `$EFFF` is rejected ("Snapshot can't fit in RAM"). So the snapshot holds
  `$E000-$EFFE` (`--trim-last`) and the last byte is typed in the Woz
  Monitor (`EFFF: E0`) before `E000R`. The Monitor answers `EFFF: 00`,
  the value *before* the write: that is normal.
- `tools/txt2lua.py` turns a listing into a MAME Lua script
  (`-autoboot_script`) that types it **one line at a time**. The Apple I
  keyboard latches a single character: while BASIC is busy storing a line
  and printing to the slow screen (~60 characters/s), a fast typist loses
  the next character (`5030` becomes `030`). The script waits until a line
  has been typed, then pauses `LINE_DELAY` frames (default 40, 60 = 1 s).
  If characters still get lost: `make basic-prog ... LINE_DELAY=60`.
- Long programs take minutes to type in, just like on the real machine.

Integer BASIC cheat sheet:

| Command | Effect |
|---|---|
| `LIST 1,100` | lists lines 1 to 100 (a comma, not a dash) |
| `LIST 5020` | lists one line |
| `40` | a line number alone deletes that line |
| `CALL -256` | back to the Woz Monitor (`$FF00`); the program stays in memory |
| `E2B3R` | (from the Monitor) warm start: back to BASIC, program kept |
| `E000R` | (from the Monitor) cold start: BASIC from scratch, program erased |

Integers only (-32767..32767), uppercase only; `#` and `<>` both mean
"not equal".

## Tools

The scripts in `tools/`, by what they serve. How to run each one is at the
top of the script; most of them have a make target.

| Script | What it is for |
|---|---|
| **Chiplab** | |
| `chiplab_run.py` | runs a 64 KB memory image on the board, answering its bus cycles |
| `asm_trace.py` | the bus trace as disassembled 6502 instructions (`--trace-asm`) |
| `gfx_chip.py` | the GFX chip, emulated on the Mac in a window |
| `img2gfx.py` | a picture into strips of colour for the GFX chip |
| `hex_app_only.py` | keeps only the application part of a flash dump of the board's ATmega32U4 |
| **Apple I** | |
| `apple1_sim.py` | runs an Apple I program in the terminal, without ROMs or MAME |
| `bin2woz.py` | a binary as Woz Monitor input, to type into the Apple I |
| `bin2snp.py` | a binary as a MAME snapshot (`.snp`) |
| `txt2autoboot.py` | a text file as a MAME `-autoboot_command` |
| `txt2lua.py` | a text file as a MAME Lua script that types it line by line |
| **Commodore 64** | |
| `d64.py` | writes a 1541 disk image (`.d64`) with PRG files |
| **Flappy** (`tools/flappy/`) | |
| `flappy_figures.py` | the figures of `docs/flappy.md` |
| `flappy_profile.py` | where Flappy's CPU time goes, routine by routine |
| `flappy_memory.py` | how much memory Flappy takes, part by part |
| **Defender of the Turtles** (`tools/turtles/`) | |
| `turtles_gfx.py` | Defender of the Turtles' characters and sprites, drawn as text |
| `turtles_music.py` | its music and sound effects, written as text; WAV previews |
| `turtles_voice.py` | Kim's yell, from a recording to 4-bit samples |
| `turtles_poster.py` | the intro's poster, a multicolour bitmap |
| `turtles_profile.py` | where the game's CPU time goes, frame by frame |
| `turtles_balance.py` | a bot plays the game and counts the eggs saved and lost |
| `turtles_figures.py` | the figures of `docs/turtles.md` |
| **Word64** (`tools/word64/`) | |
| `word64_text.py` | a text saved by Word64 (PETSCII) to UTF-8 and back |

## Notes

- Upstream's `serial_rom.py` uses `stty -F`, which is Linux-only, and stops
  after 200 cycles. `chiplab_run.py` uses pyserial instead, defaults to 2000
  cycles (`CYCLES=…`), and adds the console/exit ports.
- Each cycle is a USB round-trip plus fixed delays in the board firmware:
  about 170 cycles per second, measured — fine for learning, not for big loops.
- `build/hello.lst` shows the assembled bytes next to the source; handy with
  `make trace`.
- Source for the board: https://github.com/EmulationOnline/chiplab (6502/)
