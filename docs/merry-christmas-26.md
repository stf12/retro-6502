# merry-christmas-26 (Commodore 64, PAL)

A Christmas card for the C64. A Nordic village sits by a frozen sea, the snow falls, and
Santa's sleigh crosses the sky again and again: sometimes far away on the horizon, sometimes
close, waving at you. Over each house it drops a gift, which bounces in the snow and stays in
front of the door. A Christmas tree and a snowman stand in the corners, the star on the tree
twinkles, and at the bottom **BUON NATALE DAL LITTLE COMPUTER MUSEUM** scrolls by in changing
colours. The SID plays *Jingle Bells* and *We Wish You a Merry Christmas*, forever.

![The village by the sea under the falling snow: Santa's sleigh, close and big, flies over the horizon pulled by two reindeer; the colourful houses on the snowy slope, gifts in front of some doors, the Christmas tree on the left, the snowman on the right; at the bottom the scroller.](images/merry-christmas-26.png)

*(This picture comes from `snapshot.py`, described at the end, so the letters of the scroller
are a stand-in font; on the C64 they are the machine's own.)*

## Watching it

- **VICE:** `make merry-run`, or the VS Code task *C64 · merry-christmas-26: run in VICE*.
- **The real machine:** `make merry` builds `build/merry-christmas-26.prg`; copy it to the
  Kung Fu Flash (or a disk) and `RUN` it.
- **RUN/STOP** resets the machine.

There is nothing to press: the demo runs by itself. A complete cycle of the sleigh (four
crossings) takes about 37 seconds, the music about two minutes, and all the gifts are delivered
after about two and a half minutes.

To hear only the music: `make merry-sid` builds `build/merry-christmas-26.sid` for any SID
player, and `make merry-wav` renders it to a WAV file (see *The music*).

## Files

| File | What it is |
|---|---|
| `apps/merry-christmas-26/merry.s` | the program: interrupts, snow, sleigh, gifts, scroller |
| `apps/merry-christmas-26/sound.s` | the music: the shared player (`lib/sidplay.s`) and the songs |
| `apps/merry-christmas-26/songs.s` | the music, **generated** by `compose.py` |
| `apps/merry-christmas-26/scene.s` | the picture and the sprites, **generated** by `scene.py` |
| `tools/merry-christmas-26/compose.py` | the arrangement of the medley |
| `tools/merry-christmas-26/scene.py` | the drawing: village, sea, snow, sprites, depths, gifts |
| `tools/merry-christmas-26/sid2wav.py` | the music to a WAV file, the way a C64 plays it |
| `tools/merry-christmas-26/snapshot.py` | pictures of the demo without VICE |
| `tools/merry-christmas-26/merry_figures.py` | the figures of this document |

The two generated files are never edited by hand: change the Python and run `make merry-songs`
or `make merry-scene` (`make merry` does it by itself when the Python has changed).

## How it works

The figures below are drawn by `tools/merry-christmas-26/merry_figures.py`
(`make merry-figures`) from the demo's own data: the snow, the sprites and the music are the
real ones.

### One frame, two raster interrupts

![A small picture of the screen: sky, sea, village, and the scroller's row at the bottom. A dashed line at raster line 241 leads to irq_split, which starts the scroller's band; a dashed line at 251 leads to irq_frame, which restores the scene's colours and then runs music_tick, snow_tick, sleigh_tick, gift_tick, flakes_tick, scroller_tick and star_tick.](images/merry-frame.svg)

Like the other programs of this repo, the demo replaces the KERNAL's interrupt with its own
raster interrupts: the VIC-II calls them when its beam reaches a given line. Here there are
two per frame.

- **Line 241**, just before the last row of characters: `irq_split` turns the background dark
  blue, switches to 38 columns and sets the scroller's fine scroll. For these eight lines, and
  only for them, the screen looks different: that is the band of the scroller.
- **Line 251**, just after it: `irq_frame` puts the scene's colours back, and then does all
  the work of the frame, one routine after the other.

All of it happens while the beam is below the picture, in the bottom border: no sprite and no
character ever changes while it is being drawn. The main loop does nothing but watch RUN/STOP.

### Memory: the VIC-II in bank 3

![The 64 KB: the program from $0801, free memory, BASIC, then the VIC-II's bank 3 from $C000: the screen at $C000, the charset at $C800, the I/O at $D000, the sprites at $E000 under the KERNAL.](images/merry-memory.svg)

The VIC-II can only see 16 KB at a time, one of four *banks*. The demo picks the last one,
`$C000-$FFFF`, so all the low memory stays free for the program. In that bank:

- the **screen** at `$C000`;
- the **charset** at `$C800`: the first 64 characters are the ROM's letters, copied at start
  for the scroller; then 32 characters of snow; then the scene's own characters;
- the **sprites** at `$E000`, which is under the KERNAL ROM. That works because the VIC-II
  always sees the RAM there, never the ROM, and because the CPU's writes always go to the RAM
  even when the ROM is switched in.

### The picture

`scene.py` draws the whole picture as a grid of pixels: the hills with a little grey for
relief, the sea with its ice floes, the shore, the snowy slope with a few rocks, three rows of
houses, the Christmas tree and the snowman. The houses, the tree and the snowman are written in
the Python file as little drawings made of letters. Then the script cuts the picture into 8x8
cells, keeps one copy of each different cell as a character, and writes the screen, the colour
RAM and the characters into `scene.s`. The whole picture takes about 150 characters.

The screen is in **multicolour** mode, and that brings one rule that shaped the picture:

![A multicolour cell has four colours: %00 the background ($D021), light blue: the sky, the windows, the tree's baubles; %01 $D022, white: the snow; %10 $D023, dark grey: roofs, doors, outlines; %11 the cell's colour RAM: walls, sea, tree, one per cell. On the right, a cell of sea is all %11 blue, a cell of the tree is %11 green: one cell cannot hold both, so around the tree the sea would turn light blue.](images/merry-cell.svg)

Three of the four colours are the same all over the screen; only the fourth comes from the
colour RAM, and there is one per cell. A wall is red *or* yellow, the sea is blue, the tree is
green: never two of them in the same cell. That is why each house is drawn on whole cells, and
why the tree and the snowman stand on the snow, in front of the village: on the shore, the
sea around them would turn light blue.

### Falling snow

![On the left, a column of the screen: rows 0 to 7 show the characters 72, 73, 74, 75, 72, 73, 74, 75. In the middle, the 32 bytes of those four characters with their flakes; on the right the same bytes one roll later: everything moved down one line, and the last byte came back on top.](images/merry-snow.svg)

Moving hundreds of flakes one by one would take far too long. The trick is to move the
*characters* instead.

Every cell of sky (and of sea) shows a snow character, and down each column the same four
characters repeat: 72, 73, 74, 75, 72, 73, ... Those four characters are 32 bytes in a row in
the charset. If the program moves the 32 bytes down by one, putting the last one back on top,
every flake of the four characters moves down one pixel, and so does every flake in every cell
that shows them: the snow falls on the whole column at once.

There are 8 kinds of column: 4 over the sky and 4 over the sea, with flakes of their own, and
every column of the screen gets one of them with its own vertical offset, so that no pattern
shows. Half of them have small flakes that move every 4 frames, far away; the other half have
bigger ones that move every 2 frames, nearer. All in all, 256 bytes to move, and a whole sky of
snow. Three more flakes, big ones, are sprites: they fall in front of everything, swaying.

### The sleigh at three depths

![The sleigh drawn at its three depths, to scale: far, half-size drawings, 3 sprites, half a pixel a frame; middle, 3 sprites, a pixel a frame; near, a big detailed drawing with 8 sprites, 2 pixels a frame. Below, the order of the crossings: middle, near, middle, far, middle, near.](images/merry-depths.svg)

The sleigh crosses the sky, turns round off the screen and comes back at a different
**depth**: middle, near, middle, far, and again. Two things make it look far or near: the size
of the drawing and the speed.

- **Far**, low on the horizon: drawings at half size, half a pixel per frame.
- **Middle**: the sleigh and the two reindeer, one sprite each, a pixel per frame.
- **Near**: a big drawing made on purpose, not the middle one enlarged. The sleigh is 2 x 2
  sprites, with Santa's eyes, red nose, beard and belt; each reindeer is two sprites side by
  side. Two pixels per frame, and Santa waves at you with his free arm.

Near, the sleigh uses all eight sprites of the VIC-II, so the three big flakes wait until it
has gone.

The routine that moves the sleigh knows nothing about sleighs or reindeer: `scene.py` writes a
table for each depth (how many sprites, where each one sits in the chain going right and going
left, its two frames, its colour, the speed, the possible heights, how much it bobs up and
down), and `sleigh_tick` just follows the table of the current depth. A different drawing or
a fourth depth would need no change in the 6502 code.

### Gifts

![On the left, the sleigh drops a gift over a house: its path, a dot every 2 frames, falls faster and faster, makes a small bounce and stops in front of the door. On the right: while it falls it is sprite 3, moved by gift_tick; when it stops it becomes a character on the screen, with its colour in the colour RAM. Sprite 3 is free again for the next gift; after 9 houses they all go and it starts again.](images/merry-gift.svg)

At middle depth, when the sleigh passes over the next house of the list, it drops a gift. The
gift is a sprite: it falls with gravity (its speed grows by an eighth of a pixel every frame,
in 8.8 fixed point, as in Flappy), bounces once at a quarter of its speed, and stops on the
snow in front of the door.

There it becomes a **character**: the program writes the gift character into the screen and
its colour into the colour RAM, exactly where the sprite stood, and switches the sprite off.
Nobody sees the change, but now the gift costs nothing: the sprite is free for the next one,
and the gifts pile up in front of the houses. `scene.py` picks the 9 houses that have plain
snow in front of their door and are near the middle of the screen, so that the gift always has
time to land before the sleigh leaves. When every house has its gift, the program puts the
original characters back and the deliveries start again.

### The scroller and the star

The scroller is the classic one: the band's fine scroll (`$D016`) goes from 7 down to 0, one
pixel per frame; then the whole row moves one character to the left in memory and the next
letter of the text comes in on the right. In 38-column mode the border hides the letters that
come and go at the edges. The colours of the row run along it every 4 frames. The text is in
lower case in the source: `scrcode` turns it into the screen codes 1-26, which the upper case
charset shows as capitals.

The star on the tree twinkles in the same cheap way as the scroller's colours: every 8 frames
its two cells get the next colour of a short list in the colour RAM, yellow, white, yellow,
and now and then a red flash.

### The music

![The medley over about two minutes: Jingle Bells in 4/4 (intro, chorus, verse, half a chorus), the bridge, We Wish You a Merry Christmas in 3/4 (intro, A, B, A one tone higher, coda). Below, the tempo bar by bar: about 125 for Jingle Bells, slowing down to 75 at its end, speeding up through the bridge to 150 for the waltz, slowing down at its end.](images/merry-medley.svg)

The player is the one shared by the programs of this repo, `lib/sidplay.s` (see
[sidplay.md](sidplay.md)): the format of the SID piano's tracker, patterns of rows, each row a
note and an instrument for each of the three voices. The demo uses two of its features, which
were born here for the medley:

- every song says **how many rows its patterns have**: 16 for Jingle Bells in 4/4, 12 for the
  waltz in 3/4, a row being a sixteenth note;
- between two patterns a song can change its **speed** (`SONG_SPEED`), and at its end it can
  start **the next song** (`SONG_NEXT`). The tempo slows down and speeds up bar by bar, and the
  songs flow into each other without a break.

The arrangement lives in `compose.py`, written as music rather than as numbers: each bar is a
melody (notes and lengths) and a chord per beat. The script makes the bass (bouncing in 4/4,
"oom" in 3/4) and the third voice (sleigh bells made of noise, broken chords of a music box,
the "pa-pa" of the waltz) from the chords, cuts everything into patterns, keeps only one copy
of the ones that repeat, and writes `songs.s`.

To listen without a C64, `sid2wav.py` runs the real player, the 6502 code itself, in the py65
emulator, 50 times a second, and sends every value it writes to the SID registers to reSID, an
emulation of the chip (the Python package `pyresidfp`). What comes out is what the C64 plays.

### Seeing the demo without VICE

`snapshot.py` does the same for the picture: it runs the program in py65 (its start, then its
two interrupts once per frame), and after a given number of frames it draws what the VIC-II
would show: the multicolour characters, the band of the scroller, the sprites. It is a check,
not an emulator: no timing and no character ROM. It made the pictures of this document and the
previews of the demo while it was being written.

```
make merry-screenshot    # docs/images/merry-christmas-26.png
.venv/bin/python tools/merry-christmas-26/snapshot.py build/merry-christmas-26.prg \
    build/merry.lbl build/shot.png 600 1400      # two pictures, at frames 600 and 1400
```
