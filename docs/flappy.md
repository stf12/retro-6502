# Flappy (Commodore 64, PAL)

A Flappy Bird style game for the C64, built one step at a time.

- **Step 1: the bird.** It hovers on the title screen, falls under gravity once the game starts,
  flaps when you press a button and dies when it reaches the ground.
- **Step 2: the pipes (this version).** They scroll in from the right, smoothly, two pixels per
  frame, each with its gap at a random height. The bird still flies through them: collisions and
  score are step 3.

Source: `apps/flappy/flappy.s`. Build with `make flappy`, try it with `make flappy-run` (VICE) or
copy `build/flappy.prg` to the real machine (Kung Fu Flash, disk) and `RUN` it.
`make flappy-demo-run` builds and opens a version that plays by itself.

![Flappy on a C64 PAL: the yellow bird flies between green pipes over a strip of grass and sand](images/flappy.png)

## Playing

| Control | Action |
|---------|--------|
| joystick in port 2: fire or up | flap |
| `space` | flap |
| `run/stop` | back to BASIC |

- **Get ready**: the bird hovers and bobs gently. The first flap starts the game.
- **Flying**: the pipes start coming from the right. Every flap throws the bird up by about 35
  pixels; in between it falls faster and faster. Holding the button does not keep it flying: only
  pressing it again counts. The bird cannot leave the top of the screen.
- **Game over**: touching the grass ends the round and stops the scrolling. After a short pause
  (0.8 s, so that a late flap does not restart by mistake) a new press goes back to *get ready*.

![The title screen: FLAP 64, the bird hovering, GET READY! and the hint to flap with fire or space](images/flappy-title.png)

A joystick in port 1 also works for fire, by accident of the hardware: port 1 shares its lines
with the keyboard rows, and its fire line is the same row as `space`.

### Demo mode

`make flappy-demo` builds `build/flappy-demo.prg` from the same source with `AUTOPLAY` defined.
It presses the button by itself: on the title and game over screens every 1.3 s, and in flight
whenever the bird is falling below the middle of the newest gap. Handy for screenshots and as an
attract mode in the museum. The joystick and the keyboard still work.

## How it works

The figures in this section are drawn by `tools/flappy_figures.py` (`make flappy-figures`), which
reads the characters, the sprite and the tuning constants straight from `flappy.s`: change the
code, run it again, and the pictures follow.

### Program structure

![The VIC-II raises an interrupt at raster line 250; irq calls frame, which runs scroll, read_controls, the state machine and update_sprite. The main loop prints messages and leaves on run/stop; the two talk through the variables msg and quit.](images/flappy-structure.svg)

The program replaces the KERNAL interrupt with its own **raster interrupt**: the VIC-II raises it
when its beam reaches line 250, just below the picture, once per frame (50 times a second on a
PAL machine). All of the game runs there, in `frame`, in a fixed order:

1. `scroll` first, because it must finish moving the screen before the beam comes back to the top
   (see *Racing the beam* below);
2. `read_controls`, then the state machine moves the bird;
3. `update_sprite` puts the new position and wing frame in the VIC-II registers. The beam is in
   the border, so the bird never moves while it is being drawn.

The main loop only does the slow, non urgent work: printing a message when `msg` changes, and
leaving when `quit` is set. The CIA timer interrupt of the KERNAL is switched off, which also
stops its keyboard scan: it would fight with `read_controls` for the CIA1 port.

### Game states

![Three states: ST_READY goes to ST_PLAY at the first press, ST_PLAY goes to ST_DEAD when the bird reaches the ground, ST_DEAD goes back to ST_READY with a press after 40 frames.](images/flappy-states.svg)

| State | Each frame | Screen | Message |
|---|---|---|---|
| `ST_READY` | `ypos = Y_START + bob[...]`, wings flap | still | title, GET READY! |
| `ST_PLAY` | scroll, gravity, flap on press, ceiling, ground test, wings flap | scrolls | none |
| `ST_DEAD` | count down `deadwait`, then wait for a press | still, pipes stay | GAME OVER |

`new_game` (entering `ST_READY`) clears rows 0-20 with the text colour; `start_play` (the first
flap) clears them again, this time with the pipe colour, and prepares the first column.

### Screen layout

![The 40 by 25 character screen: rows 0 to 20 are sky, scrolled by shift_playfield, with the title on row 2 and the messages on rows 12 and 14; row 21 is grass, rows 22 to 24 sand. Columns 0 and 39 are hatched: hidden by the border. The bird is a sprite near column 9.](images/flappy-screen.svg)

- **Rows 0-20**: the sky, where the pipes scroll. The texts are printed here when the screen is
  still; a message drawn over the pipes after a game over cuts its letters out of them.
- **Row 21**: grass; **rows 22-24**: sand. Every column is the same, so these rows are never
  copied: the fine scroll alone moves them.
- **Columns 0 and 39** are hidden by the border in 38 column mode (see *Scrolling*).
- The bird is a sprite, not characters: it has its own coordinates and floats over the screen.
- Sprite coordinates: row 0 starts at Y = 50, so the grass is at `GROUND_Y = 50 + 21 × 8 = 218`
  and the bird (18 pixels high) touches it at `Y_DEAD = 200`.
- Texts: a table of lines (`lines_scr_*` for the screen address, `lines_txt_*` for the text in
  screen codes); a message is a first line and a number of lines (`msg_first`, `msg_lines`).

### Characters

![The eight characters of the game, enlarged with their bytes: pipe body left, middle and right; pipe end left, middle and right; grass; sand. Below, how the byte $35 becomes four double-width pixels, and the four colours: sky, light green, green and black.](images/flappy-charset.svg)

The program builds its own charset at `$3800` (`make_charset`) and tells the VIC-II to use it
(`$D018 = $1E`: screen at `$0400`, characters at `$3800`):

- codes **0-63** are copied from the character ROM: letters, digits and punctuation for the texts.
  The ROM is visible to the CPU only when the I/O is switched out (`$01 = $33`), so the copy runs
  with interrupts off;
- codes **64-71** are ours: the pipes, the grass and the sand.

The screen is in **multicolour character mode** (bit 4 of `$D016`). Each cell decides by its
colour RAM value how it is drawn:

| Colour RAM | The cell is | Used for |
|---|---|---|
| 0-7 | a normal character, 8 × 8 pixels in that colour | texts (black), sand (yellow) |
| 8-15 | multicolour, 4 × 8 double-width pixels | pipes and grass (`8` = black for `%11`) |

In a multicolour cell every pair of bits is one pixel, twice as wide as a normal one, and picks
one of four colours: three are shared by the whole screen (`$D021`, `$D022`, `$D023`), the fourth
comes from the cell's colour RAM. So a pipe gets a light green highlight on the left, a green
body and a black outline, in 8 bytes per character.

### Pipes

![A pipe as 3 columns by 21 rows of characters with gap_top = 7: body characters 64 to 66 in rows 0 to 5, end characters 67 to 69 in row 6, seven rows of sky, ends in row 14, body down to row 20. Below, the sequence of columns entering on the right: 4 of sky, a pipe of 3 columns, 10 of sky, the next pipe.](images/flappy-pipe.svg)

The scenery is generated one column at a time by `next_column`, into `colbuf` (21 bytes, one per
row), which the next coarse scroll writes into column 39:

- a **sky** column is 21 spaces;
- a **pipe** column is drawn in three strokes: the whole column of body characters, the two ends
  (row `gap_top - 1` and row `gap_top + GAP_ROWS`), and the gap of spaces between them. Left,
  middle and right column use consecutive codes, so the code is just `CH_BODY + pipe_part`
  (or `CH_CAP + pipe_part` for the ends).

`pipe_wait` counts the sky columns before the next pipe (`FIRST_PIPE` at the start, then
`PIPE_SPACE` = 10); `pipe_part` is the column of the pipe being drawn. With 3 + 10 columns per
pipe at 2 pixels per frame, a pipe arrives every 52 frames, about one second.

`gap_top` is chosen when a pipe starts: a random value between `GAP_MIN` = 2 and `GAP_MAX` = 12,
so there are always at least two rows of pipe above and below the gap. The random numbers come
from an 8-bit **linear feedback shift register** (`random`: shift left, and when a 1 falls out,
XOR with `$1D`), which goes through all 255 non-zero values before repeating. The seed is mixed
with the frame counter at the first flap, so every game has different pipes.

### The bird sprite

![The two frames of the bird enlarged, wing up and wing down, each 12 double-width pixels by 9 rows stored twice, with the three bytes of each row, and at twice the real size. The colours: transparent, black from $D025, yellow from $D027, orange from $D026.](images/flappy-sprite.svg)

- Sprite 0, **multicolour**, like the characters: each pair of bits is a double-width pixel.
  Black and orange are shared by all sprites (`$D025`, `$D026`), yellow is sprite 0's own colour
  (`$D027`), `%00` is transparent.
- 12 × 9 multicolour pixels, every row stored twice, so the bird is 24 × 18 screen pixels and its
  pixels look square instead of flat.
- Two frames, wing up and wing down; `animate_wings` switches every 4 frames by changing the
  sprite pointer at `$07F8`: `$3000 / 64 = $C0` or `$C1`.
- The frames are in the program as `bird_frames` and copied at start to `$3000`. The VIC-II in
  bank 0 sees the character ROM at `$1000-$1FFF`, not RAM, so sprite data and charsets must not
  be placed there.
- Sprites do not follow the fine scroll: the bird stays at the same X while the world moves.
- The bird is an original design, not the character of the original game.

### Physics in 8.8 fixed point

![The height of the bird over 100 frames: three flaps, each a quick rise followed by a curve, then a fall that becomes a straight line at the top speed of 5 pixels per frame until the ground. The first flap climbs 34 pixels in 22 frames.](images/flappy-flight.svg)

The bird's height and speed are 16-bit numbers: the high byte is whole pixels, the low byte is
1/256ths of a pixel. This gives smooth motion with plain 8-bit additions, no multiplication.

| Variable | Meaning |
|---|---|
| `ypos` / `yfrac` | height: sprite Y coordinate and its fraction |
| `vel` (lo, hi) | speed in pixels per frame, signed; positive = down |

Every frame in `ST_PLAY`:

1. a press sets `vel = FLAP_VEL` (`$FC80` = -3.5 px/frame, upwards);
2. `vel += GRAVITY` (`$0028` = +0.16 px/frame each frame), but the fall stops getting faster at
   `MAX_FALL` (5 px/frame): that is where the curve becomes a straight line;
3. `ypos.yfrac += vel`, a 16-bit addition: adding a negative speed is just adding its two's
   complement;
4. above `Y_TOP` the bird stops and loses its upward speed; at `Y_DEAD` it is on the ground.

A flap rises for 22 frames (0.45 s) and climbs 34 pixels. All the numbers are constants at the
top of `flappy.s` (*game tuning*), so the feel of the game can be changed without touching the
code, and the figure follows.

### Scrolling

The VIC-II can move the whole picture of the characters 0-7 pixels to the right: it reads the
amount from **bits 0-2 of `$D016`** (the *fine scroll*) and simply waits that many pixels before
drawing each row. Screen memory does not change, so moving the screen this way costs one write
to a register. Moving it by more than 7 pixels means moving the characters in screen memory
(the *coarse scroll*).

![Seven frames of one row of characters near the left edge. $D016 goes 0, 6, 4, 2, 0, 6, 4; the pipe's left edge moves from x = 32 to x = 20, 2 pixels per frame. In frames 2 and 6 the screen jumps 8 pixels right and the characters move one column left in memory.](images/flappy-fine-scroll.svg)

Every frame while flying, `scroll` lowers the fine scroll by `SPEED` = 2. It cannot go below 0, so
when it would, the program does two things in the same frame:

1. it sets the fine scroll back to 6: the picture jumps **8 pixels right** (from -2 to +6);
2. it moves every character of rows 0-20 **one column left** in memory: 8 pixels left.

The net result is -2 pixels, like every other frame, and the eye sees a steady movement. The heavy
work, the copy, happens only one frame in four; the other three just write a number into `$D016`.

Two other bits of `$D016` matter:

- **bit 3 = 0, 38 columns**: the border covers 7 more pixels on the left and 9 on the right, that
  is the leftmost and rightmost column. The new column is written in column 39, which is never
  visible, and the column that leaves on the left disappears under the border instead of leaving
  a hole as wide as the fine scroll;
- **bit 4 = 1, multicolour characters**: so `scroll` writes `xscroll OR $10`.

![One row of screen memory before and after shift_playfield: every cell moves one column to the left, the content of column 0 is lost, column 39 receives the new column from colbuf. Columns 0 and 39 are hatched, hidden by the border.](images/flappy-coarse-scroll.svg)

`shift_playfield` is 21 copies of the same loop, one per row (`.repeat` in ca65), each moving
columns 1-39 to 0-38 with `lda` / `sta` and an index, then 21 writes of `colbuf` into column 39.
Unrolling the rows avoids computing the row addresses: each loop has its own fixed addresses.

- **The ground is not copied**: all its columns are the same, so the fine scroll alone moves it,
  and its stripes seem to run forever.
- **The colour RAM is not copied**: while flying, every cell of rows 0-20 has the same colour RAM
  value (`C_PIPE`), so only the characters need to move. Copying the colour too would double the
  time.

### Racing the beam

The copy must not be seen half done: if the beam drew a row while it was being moved, that row
would show for one frame half in the old place and half in the new one. The usual cure is two
screens (double buffering); here it is not needed, because the copy is **always ahead of the
beam**.

![Raster lines on the horizontal axis, from 250 through 312 = 0 to about 230; screen rows on the vertical axis. The copy line starts at line 250 and reaches row 20 near line 155; the beam line starts drawing row 0 at line 51 and row 20 near line 211. The shaded area between them shows the copy 101 lines ahead at row 0 and 53 lines ahead at row 20.](images/flappy-beam-race.svg)

- The interrupt comes at line 250. From there to line 51, where the VIC-II starts drawing row 0,
  there are about 110 lines of border with no picture: a head start of about 6,900 cycles.
- One row takes about 625 cycles to copy (a bit more when an `lda` crosses a page), about 10
  lines; the beam needs only 8 lines per row, so the head start shrinks as the rows go by.
- On the *bad lines* (the first line of each character row) the VIC-II takes the bus for about
  40 cycles to fetch the characters, and the CPU waits: the figure counts them.
- The copy wins anyway: row 0 is ready about 100 lines before the beam reaches it, row 20 about 50.

The figure is computed from the exact cycles of the instructions in `shift_playfield`; the
simulator (see *Testing*) gives the same numbers.

### Timing and memory

![Eight frames of flying: one in four uses about 14,000 of the 19,656 cycles of a PAL frame for the coarse scroll; the other three about 280.](images/flappy-frame-budget.svg)

| Frame | Cycles |
|---|---|
| bird only (title, game over, flying without a coarse scroll) | about 280 |
| flying, with a coarse scroll (every 4th frame) | about 14,100 |
| the first flap (clears rows 0-20, screen and colour RAM) | about 11,900 |

| Address | What |
|---|---|
| `$0801` | BASIC line `SYS 2061` |
| `$080D-$0D64` | code |
| `$0D65-$0EA0` | data: texts, bobbing table, characters, sprite frames |
| `$0EA1-$0EC9` | variables |
| `$3000-$307F` | sprite frames, copied here at start |
| `$3800-$3A3F` | charset: 64 characters from the ROM, 8 of ours |
| `$FB-$FE` | zero page pointers for `print` |

### Controls

`read_controls` reads the CIA1 directly, because the KERNAL keyboard scan is switched off:

| Read | How | Bits (0 = pressed) |
|---|---|---|
| joystick 2 | write `$FF` to `$DC00` (no keyboard column selected), read `$DC00` | bit 0 up, bit 4 fire |
| `space`, `run/stop` | write `$7F` to `$DC00` (column 7), read `$DC01` | row 4 space, row 7 run/stop |

The buttons are merged into `button` (1 while any flap button is down). `press` is 1 only in the
frame where `button` goes from 0 to 1: that is what makes a held button flap once.

## Testing without hardware

- **VICE**: the title screen and the demo build in flight (the screenshots above). A screenshot
  taken by VICE while the frame is half drawn shows the top and the bottom of the screen two pixels
  apart; that is the screenshot, not the game.
- **py65 simulation**: calls `frame` once per frame with a fake CIA (joystick and `space`).
  - Step 1: the rise and fall curve, the speed limit, the ceiling, the death on the ground, the
    wait before a restart, a held button flapping only once, the two sprite frames.
  - Step 2: 1,200 frames of flight. The fine scroll goes 0, 6, 4, 2, 0...; after the coarse
    scrolls every pipe column on screen has exactly two ends, eight rows apart, with sky between;
    pipes are 3 columns wide and 10 apart; the cycle counts in the table above, and the time at
    which each row of the coarse scroll is finished compared with the beam.

## Next steps

1. **Collisions and score**: the bird against the pipes (a test on `gap_top` of the pipe under
   the bird, or the sprite-background collision register `$D01F`), a point for each pipe passed,
   best score.
2. **Sound**: SID effects for flap, point and crash, perhaps music.
3. **Polish**: a title screen, difficulty that grows, the ground scrolling on the title screen,
   messages that do not cut holes in the pipes.
