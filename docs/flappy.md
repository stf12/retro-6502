# Flappy (Commodore 64, PAL)

A Flappy Bird style game for the C64, built one step at a time.

- **Step 1: the bird.** It hovers on the title screen, falls under gravity once the game starts,
  flaps when you press a button and dies when it reaches the ground.
- **Step 2: the pipes.** They scroll in from the right, smoothly, two pixels per frame, each with
  its gap at a random height.
- **Step 3: collisions and score.** Touching a pipe makes the bird drop to the ground; every pipe
  passed is a point, shown at the top of the screen; the game over screen shows the score and the
  best score.
- **Step 4: music and sound.** Three original tunes (title, game, game over) on the SID, in the
  format of the SID piano's tracker, and sound effects for the flap, the point and the crash.
- **Step 5: levels.** Training, Normal and Champion, chosen on the title screen,
  each with its own best score. Training gets a little harder every 50 points, up to Normal.
- **Step 6: parallax.** A city skyline scrolls behind the pipes at half their
  speed, and three clouds drift at a quarter of it, passing behind the pipes.
- **Step 7: the title logo.** "FLAP 64" in big letters with a black outline,
  crossed by the six stripes of the old rainbow logos, changed by raster interrupts.
- **Step 8: a livelier title.** The logo's colours cycle down its stripes, and
  FIRE TO FLY blinks on a line of its own, under the menu.
- **Step 9: HARDER.** When Training gets harder, the word HARDER rises over the
  pipes in changing colours, the border flashes, and a fanfare plays alone while the music waits.
- **Step 10: best scores on disk (this version).** The best scores are read from the disk at the
  start and written when a record falls; R on the title screen, twice, resets them. The first
  level is now called Training.

Source: `apps/flappy/flappy.s`, with `sound.s` (the sound effects; the music player is the shared `lib/sidplay.s`), `songs.s`
(the music), `scenery.s` (the skyline characters and the cloud sprites) and `logo.s` (the
title logo). Build with `make flappy`, try it with `make flappy-run` (VICE) or copy
`build/flappy.prg` to the real machine (Kung Fu Flash, disk) and `RUN` it.
`make flappy-demo-run` builds and opens a version that plays by itself; `make flappy-sid` builds
`build/flappy.sid`, the soundtrack for any SID player.

![Flappy on a C64 PAL: the yellow bird flies between green pipes, in front of a white city skyline and under white clouds, over a strip of grass and sand; the score at the top](images/flappy.png)

## Playing

| Control | Action |
|---------|--------|
| joystick in port 2: fire or up | flap |
| `space` | flap |
| title screen: joystick up / down, or `1` `2` `3` | choose the level (there, up does not flap) |
| `S` | music on / off (the sound effects stay) |
| title screen: `R`, then `R` again within 3 s | clear the best scores of the three levels |
| `run/stop` | back to BASIC |

- **Choose your level**: the bird hovers and bobs gently over the menu. The chosen level is black
  with an arrow, the others blue; each shows its best score. Fire or space starts the game.
  The choice stays for the next games.
  - **Training**: the level to learn the game (called Beginner until step 9): wide gaps, pipes
    further apart, gentle changes of height from one gap to the next, a more forgiving hit box. Every 50 points it gets a little harder (HARDER rises on the
    screen with a fanfare, see *Levels*), and from 100 points it plays like Normal.
  - **Normal**: a little narrower, a little closer, bigger changes of height.
  - **Champion**: the game as it was before the levels: the narrowest gaps, the closest pipes,
    and a gap can be anywhere, whatever the last one was.
- **Flying**: the pipes start coming from the right; fly through the gaps. Every flap throws the
  bird up by about 35 pixels; in between it falls faster and faster. Holding the button does not
  keep it flying: only pressing it again counts. The bird cannot leave the top of the screen, and
  it cannot fly over the pipes either: they reach up into the border.
- **Score**: one point for every pipe passed, shown in big digits at the top.
- **Best scores**: kept on the disk the game was loaded from, in the file `flap64-best` (see
  *Best scores on disk*): a new record is written at the game over, and the next time the game
  starts the menu shows them again. `R` on the title screen asks "press r again to clear best
  scores" on the hint line; a second `R` within 3 seconds sets the three to 0 (and writes that).
- **Game over**: touching a pipe stops the scrolling and the bird drops to the grass; touching the
  grass ends the round at once. The screen shows the score and the best score of the level (kept
  on disk, see *Best scores*). After a short pause (0.8 s, so that a late flap does not restart by mistake) a new
  press goes back to *get ready*.

![Game over: the bird on the grass between two pipes, the score 20 at the top, and the messages GAME OVER, SCORE 20 BEST 20, FIRE OR SPACE TO TRY AGAIN](images/flappy-gameover.png)

![The title screen: the FLAP 64 logo in rainbow stripes with a black outline, the bird hovering, and the menu: Training, Normal with an arrow, Champion, each with its best score; below, FIRE TO FLY, then one line of hints: 1-3 level, S music, R clear best](images/flappy-title.png)

A joystick in port 1 also works for fire, by accident of the hardware: port 1 shares its lines
with the keyboard rows, and its fire line is the same row as `space`.

### Demo mode

`make flappy-demo` builds `build/flappy-demo.prg` from the same source with `AUTOPLAY` defined.
It presses the button by itself: on the title and game over screens every 1.3 s, and in flight
whenever the bird is below its target and not climbing. The target is the gap of the next pipe to
pass: `next_column` puts every new `gap_top` in a small queue (`gaps`, 4 entries), and
`add_point` takes it off when the pipe is passed. The target is 4 × `gap_rows` + 8 pixels below
the top of the gap (36 in Champion): a flap lifts the bird 34 pixels, so it swings between the
top and the bottom of the gap with a few pixels to spare. It plays whatever level is chosen on
the title screen, and it is not perfect, which shows the levels well: in the simulator it
scores 1 to 36 in Champion, about 230-300 before its first fall in Training, and in Normal it
did not fall at all in 13 minutes. It plays a real game, collisions included. Handy for screenshots and as an
attract mode in the museum. The joystick and the keyboard still work.

## How it works

The figures in this section are drawn by `tools/flappy/flappy_figures.py` (`make flappy-figures`), which
reads the characters, the sprite and the tuning constants straight from `flappy.s`: change the
code, run it again, and the pictures follow.

### Program structure

![The VIC-II raises an interrupt at raster line 250; irq calls frame, which runs scroll, read_controls, the state machine and update_sprite. The main loop prints messages and leaves on run/stop; the two talk through the variables msg and quit.](images/flappy-structure.svg)

The program replaces the KERNAL interrupt with its own **raster interrupt**: the VIC-II raises it
when its beam reaches line 250, just below the picture, once per frame (50 times a second on a
PAL machine). All of the game runs there, in `frame`, in a fixed order:

1. `scroll` first, because it must finish moving the screen before the beam comes back to the top
   (see *Racing the beam* below); then, on the frames without a coarse scroll, `rotate_skyline`
   (see *Parallax*);
2. `read_controls`, then the state machine moves the bird and tests the collisions;
3. `move_clouds`, then `update_sprite` puts the new position and wing frame in the VIC-II registers. The beam is in
   the border, so the bird never moves while it is being drawn;
4. `sfx_tick` and `music_tick` play the next frame of the sound effect and, every few frames, the
   next row of the music.

The main loop only does the slow, non urgent work: printing a message when `msg` changes, and
leaving when `quit` is set. The CIA timer interrupt of the KERNAL is switched off, which also
stops its keyboard scan: it would fight with `read_controls` for the CIA1 port.

### Game states

![Four states: ST_READY goes to ST_PLAY at the first press; ST_PLAY goes to ST_DEAD when the bird reaches the ground, or to ST_FALL when it hits a pipe; ST_FALL goes to ST_DEAD on the ground; ST_DEAD goes back to ST_READY with a press after 40 frames.](images/flappy-states.svg)

| State | Each frame | Screen | Message |
|---|---|---|---|
| `ST_READY` | `ypos = Y_START + bob[...]`, wings flap, the menu | still | title, menu |
| `ST_PLAY` | scroll, points, flap on press, gravity, ceiling, ground, `check_hit` | scrolls | none |
| `ST_FALL` | gravity only, until the ground | still | none |
| `ST_DEAD` | count down `deadwait`, then wait for a press | still, pipes stay | GAME OVER, scores |

- `new_game` (entering `ST_READY`) clears rows 0-20 with the text colour and hides the score.
- `start_play` (the first flap) sets the level's first difficulty stage, clears rows 0-20 again
  with the pipe colour, prepares the first column,
  sets the score to 0 and shows it.
- `fall_step` is the gravity of both `ST_PLAY` and `ST_FALL`; it reports when the bird is on the
  ground, and `game_over` then keeps the best score and asks for the GAME OVER message.

### Screen layout

![The 40 by 25 character screen: rows 0 to 20 are sky, scrolled by shift_playfield, with the logo on rows 1 to 4 and the game over on rows 10 to 14; while the bird flies, rows 16 to 20 hold the skyline. Row 21 is grass, rows 22 to 24 sand. Columns 0 and 39 are hatched: hidden by the border. The bird and the clouds are sprites.](images/flappy-screen.svg)

- **Rows 0-20**: the sky, where the pipes scroll. While the bird flies, rows 16-20 hold the
  skyline behind the pipes (see *Parallax*); the title and game over screens leave them empty, so
  the menu and the messages stay readable. The texts are printed here when the screen is
  still (the logo on rows 1-4, the menu on rows 9-19, the game over on rows 10, 12 and 14); a message
  drawn over the pipes after a
  game over cuts its letters out of them.
- **Row 21**: grass; **rows 22-24**: sand. Every column is the same, so these rows are never
  copied: the fine scroll alone moves them.
- **Columns 0 and 39** are hidden by the border in 38 column mode (see *Scrolling*).
- The bird, the score and the three clouds are sprites, not characters: they have their own coordinates and float
  over the screen, untouched by the scrolling.
- Sprite coordinates: row 0 starts at Y = 50, so the grass is at `GROUND_Y = 50 + 21 × 8 = 218`
  and the bird (18 pixels high) touches it at `Y_DEAD = 200`.
- Texts: a table of lines (`lines_scr_*` for the screen address, `lines_txt_*` for the text in
  screen codes); a message is a first line and a number of lines (`msg_first`, `msg_lines`).

### Characters

![The eight characters of the game, enlarged with their bytes: pipe body left, middle and right; pipe end left, middle and right; grass; sand. Below, how the byte $35 becomes four double-width pixels, and the four colours: sky, white (the shine), green and black.](images/flappy-charset.svg)

The program builds its own charset at `$3800` (`make_charset`) and tells the VIC-II to use it
(`$D018 = $1E`: screen at `$0400`, characters at `$3800`):

- codes **0-63** are copied from the character ROM: letters, digits and punctuation for the texts.
  The ROM is visible to the CPU only when the I/O is switched out (`$01 = $33`), so the copy runs
  with interrupts off;
- codes **64-71** are ours: the pipes, the grass and the sand;
- codes **72-111** are the skyline (see *Parallax*);
- codes **112-147** are the title logo (see *The title logo*). The charset fills `$3800-$3C9F`.

The screen is in **multicolour character mode** (bit 4 of `$D016`). Each cell decides by its
colour RAM value how it is drawn:

| Colour RAM | The cell is | Used for |
|---|---|---|
| 0-7 | a normal character, 8 × 8 pixels in that colour | texts (black), sand (yellow) |
| 8-15 | multicolour, 4 × 8 double-width pixels | pipes and grass (`8` = black for `%11`) |

In a multicolour cell every pair of bits is one pixel, twice as wide as a normal one, and picks
one of four colours: three are shared by the whole screen (`$D021`, `$D022`, `$D023`), the fourth
comes from the cell's colour RAM. So a pipe gets a white shine on the left (`%01`, `$D022`), a
green body (`%10`, `$D023`) and a black outline (`%11`, colour RAM), in 8 bytes per character.
The shine was light green until step 6: white is what lets the clouds pass behind the pipes
cleanly (see *Parallax*).

### Pipes

The pipe figures below show Champion's values; the other levels change the gap height, the
spacing and the largest jump (see *Levels*).

![A pipe as 3 columns by 21 rows of characters with gap_top = 7: body characters 64 to 66 in rows 0 to 5, end characters 67 to 69 in row 6, seven rows of sky, ends in row 14, body down to row 20. Below, the sequence of columns entering on the right: 4 of sky, a pipe of 3 columns, 10 of sky, the next pipe.](images/flappy-pipe.svg)

The scenery is generated one column at a time by `next_column`, into `colbuf` (21 bytes, one per
row), which the next coarse scroll writes into column 39:

- a **sky** column is 21 spaces;
- a **pipe** column is drawn in three strokes: the whole column of body characters, the two ends
  (row `gap_top - 1` and row `gap_top + gap_rows`), and the gap of spaces between them. Left,
  middle and right column use consecutive codes, so the code is just `CH_BODY + pipe_part`
  (or `CH_CAP + pipe_part` for the ends).

`pipe_wait` counts the sky columns before the next pipe (`FIRST_PIPE` at the start, then
`pipe_space`, 10 to 13 depending on the level); `pipe_part` is the column of the pipe being
drawn. With 3 + 10 columns per pipe at 2 pixels per frame, a pipe arrives every 52 frames, about
one second.

`gap_top` is chosen by `pick_gap` when a pipe starts: a random value between `GAP_MIN` = 2 and
the lowest row that leaves two rows of pipe under the gap, and at most `gap_jump` rows away from
the previous gap (from 3 in Training to any in Champion). The random numbers come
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

### Collisions

![The hit box of the bird drawn over the character grid, with fine scroll 6: its top right corner falls on a pipe body character in column 10, row 5, and that is a hit. Beside it, the column and row of each corner: (x minus fine scroll) divided by 8, (sprite Y minus 50) divided by 8.](images/flappy-collision.svg)

The C64 has a hardware collision register (`$D01F`, sprite against characters), but here the test
is done in software, by `check_hit`, for two reasons:

- in multicolour characters the VIC-II counts the `%01` pixels as background: the white
  shine of the pipes would never be hit;
- it is pixel-exact: the tip of a wing touching the edge of a pipe would end the game, which feels
  unfair. The original game is forgiving too.

`check_hit` looks at four points only: the corners of a **hit box** inside the 24 × 18 bird, 3
pixels from every side in Normal and Champion (18 × 12 pixels), 4 in Training (16 × 10). The
stage sets them in `hit_xl`, `hit_xr` (screen X of the sides) and `hit_y0`, `hit_y1` (lines from
the top of the sprite). For each corner it finds the character under it in screen memory:

- **column** = (screen X − fine scroll) / 8, because the VIC-II draws column *c* from
  x = 8*c* + fine scroll. The bird never moves sideways, so only the fine scroll changes it;
- **row** = (sprite Y − 50) / 8, with a table of row addresses (`row_lo`, `row_hi`). Above the top
  of the screen (the bird can fly into the border) it counts as row 0, where every pipe reaches
  the top: so the bird cannot fly over a pipe;
- a character from 64 to 69 (body or end of a pipe) is a hit.

Four corners are enough: a pipe is 3 columns (24 pixels) wide and a gap is 7 rows high, so no
pipe can sit between two corners without touching one of them. The test costs about 250 cycles.

A hit sets `ST_FALL`: the scrolling stops, the speed is set to 0, and the bird drops to the grass
with its wing down, through the pipe if it is in the way.

### Score

A pipe is passed when its right column has gone behind the hit box. That can only change at a
coarse scroll, so `scroll` checks it right after `shift_playfield`: if the character in row 0,
column `SCORE_COL` (7) is the right body column of a pipe, `add_point` adds 1. Row 0 always holds
pipe body (the gap never starts above row 2), so one character is enough.

The score is kept in **BCD**, two decimal digits per byte (`score` = tens and units, `score+1` =
hundreds): the 6502's decimal mode (`sed` ... `cld`) does the carry from 9 to 10 by itself, and
each digit is just 4 bits to show. `best` is updated by `game_over`; BCD numbers compare like
binary ones, high byte first.

![The score sprite: three 8 by 8 digits side by side in the top 8 rows of a 24 by 21 sprite, one byte each per row; on screen at double width and height with a black shadow 2 pixels right and down; centring for 7, 42 and 107 by moving the sprites 8 pixels right per blank leading zero.](images/flappy-score.svg)

The score must stay still while the screen scrolls, so it cannot be made of characters: the fine
scroll moves all of them. It is a **sprite** instead, which the scrolling does not touch:

- `render_score` draws three 8 × 8 digits side by side into the top 8 rows of a sprite
  (`SCOREDATA` at `$3080`, 3 bytes per row), only when the score changes;
- the digits are ours (`score_font`), bold, 2 pixels per stroke: the ROM zero has a slash and,
  enlarged, looks like a 9;
- sprite 1 (white) and sprite 2 (black) show the same data, both expanded to double width and
  height; sprite 2 is 2 pixels right and down, and lower numbered sprites are drawn in front, so
  the black one becomes a shadow;
- leading zeros are left blank (glyph 10), and both sprites move 8 pixels right per blank, so the
  number stays centred.

On the game over screen the score and the best are printed as text by `put_number` (three
characters, leading zeros as spaces) into the line "score ... best ...".

### Best scores on disk

The best scores live in a file of 11 bytes, `flap64-best`, on the drive the game was loaded from:
the KERNAL keeps that device number at `$BA`, and the game uses it if it is 8 or more (a disk
drive), else 8. On the real C64 that is the Kung Fu Flash or an SD2IEC; in VICE, a disk image or
a folder of the host.

| Bytes | What |
|---|---|
| 0-3 | `F64` and the version, 1: the file is ours |
| 4-6 | the best of Training, Normal, Champion: tens and units (BCD, as `best_lo`) |
| 7-9 | the same: hundreds (`best_hi`) |
| 10 | the sum of bytes 0-9, low byte |

It is an ordinary program file (the KERNAL's `SAVE` and `LOAD`, with the two bytes of a load
address in front), the simplest thing every drive and the Kung Fu Flash understand.

- **At the start** (`load_best`), while the KERNAL's interrupt still runs, `LOAD` reads the file
  into `$C000`, a free area, not over the scores themselves. The scores are taken only if the
  file is exactly 11 bytes, starts with `F64` 1 and the sum is right; no drive, no file, a read
  error or someone else's file leaves them at 0. `SETMSG` 0 first keeps the KERNAL from printing
  "SEARCHING" or an error over the screen.
- **When a record falls**, `game_over` only sets `best_dirty` (a score equal to the best is no
  record). The main loop, never in flight, then calls `save_best`: it fills an 11-byte buffer,
  switches off our raster interrupt and the volume, scratches the old file (`S0:FLAP64-BEST` on
  the command channel: the 1541's `@0:` replace has a known bug) and `SAVE`s the new one, then
  switches everything back on. With the Kung Fu Flash or an SD2IEC it is a moment; a 1541 would
  stop the screen for a few seconds, at the game over, where nothing moves anyway. Errors are
  ignored: without a drive the scores simply stay in memory until the C64 is switched off.
- **Why the interrupt goes off**: the KERNAL talks to the drive on the serial bus with its own
  timing, and our raster interrupt, with the music and the scroll, does not belong in the middle
  of it. The screen stays as it was, without the logo's stripes, for the time of the save.
- **R resets** (`reset_key`, called by `read_controls` every frame, only on the title screen): the
  first press sets `rconfirm` to 150 frames, and the main loop prints line 6, "press r again
  to clear best scores", over the hint line; a second press within those 3 seconds sets the three
  best scores to 0, redraws the menu, plays the point sound and sets `best_dirty`, so the zeros
  are written too. When the time runs out the hints come back. R is column 2, row 1 of the
  keyboard matrix, read like `S`: on the edge, so a held key counts once.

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

### Parallax

![The three layers and their speeds: pipes, grass and sand 2 pixels a frame; the skyline 1 pixel a frame on average (2 pixels every other frame); the clouds half a pixel (1 pixel every other frame). Below, eight frames of flying: which frame does the coarse scroll, which rotates the skyline, which moves the clouds.](images/flappy-parallax.svg)

Parallax is the illusion of depth: things far away move slower than things near. Flappy has
three layers: the pipes, the grass and the sand at 2 pixels per frame, the skyline at 1, the
clouds at ½.

**Why not the classic way.** On the C64 parallax is usually done with **raster splits**: the
screen cut in horizontal bands, and `$D016` changed by an interrupt at the top of each band, so
each band scrolls at its own speed. That does not work here: the pipes go through every row,
from the top of the screen to the grass, and they must all move together. A band with its own
fine scroll would shift the pipes too. So the skyline is moved *inside its characters*.

**The skyline: soft scrolling characters.** The skyline is 40 characters (codes 72-111) making a
tile 8 characters wide and 5 rows high, repeated across rows 16-20. Every pixel line of the
tile is 8 bytes, 64 bits: `rotate_skyline` rotates each of these 40 lines right by 2 bits (one
multicolour pixel), the bit that falls out at the right end going back in at the left. The
characters change, so every copy of them on the screen moves at once, with no screen memory
written at all.

![The skyline tile: 8 by 5 characters, codes 72 to 111, with the four colours. Below, one pixel line of row 19 before and after a rotation: the 64 bits move 2 to the right and the last 2 come back at the start.](images/flappy-skyline.svg)

- The screen moves left 2 pixels per frame, and the characters move it back right 2 pixels
  every other frame: so the skyline goes left 1 pixel per frame on average, half the speed of the
  pipes. It rotates when `xscroll & 3 = 0`, that is on the frames without a coarse scroll: the
  heaviest work (`shift_playfield`, about 14,000 cycles) and the rotation (about 5,200) never
  fall in the same frame.
- The coarse scroll copies the band with the rest of rows 0-20; the new column 39 is filled by
  `band_column`: where `next_column` left sky in rows 16-20 it puts the skyline character of the
  right tile column (`bg_tcol`, counting 0-7). `draw_band` draws the whole band when a game starts.
- Where a pipe crosses the band, its characters (64-69) take the place of the skyline. The pipe
  end is one multicolour pixel wider on each side than the body ("the lip"), so beside the body
  there is a sliver of 2 pixels of sky, not skyline. The skyline is too small to notice, and the
  only cure would be a pipe without a lip.

**The clouds: sprites behind the pipes.** The clouds are sprites 3, 4 and 5: hires, white,
double width and height (48 × 42 pixels). `move_clouds` moves each one 1 pixel left every other
frame, and when one leaves the screen on the left it comes back on the right at a random
distance. They keep moving on the title screen too.

Why do they go *behind* the pipes? The VIC-II has a priority register, `$D01B`: a bit at 1 puts
that sprite behind the characters. The game writes `%00111000`: sprites 3-5 (the clouds) behind,
0-2 (the bird and the score) in front. But "behind" has a precise meaning: a sprite is hidden
only by the character pixels that are *foreground*. In a multicolour cell the VIC-II counts
`%00` and `%01` as background, `%10` and `%11` as foreground. So a cloud is hidden by the green
body (`%10`) and the black outline (`%11`) of a pipe, but it shows *through* the `%01` pixels.
With the old light green shine, a strip of white cloud appeared on the left side of every pipe it
crossed. The cure costs nothing: the shine is now white (`$D022`), the same colour as the cloud,
so when the cloud shows through it nobody can tell.

**Sprite X on PAL.** A sprite X is 9 bits (the low byte in `$D000`+2n, the ninth bit in `$D010`),
0 to 511. The screen's left edge is X = 24, and a cloud is 48 pixels wide, so to slide off
smoothly it needs X below 0. On a PAL VIC-II the X positions wrap: 480-503 are drawn as -24 to -1,
and 504-511 are not drawn at all (checked in VICE). `move_clouds` keeps X as a 16-bit signed number
and, when it is negative, writes `X + 504`: from -24 to -1 that lands on 480-503. Below -48 the
cloud is gone and respawns at 344 plus a random number up to 63.

### The title logo

![The FLAP 64 logo: the letters crossed by six stripes, green, yellow, orange, red, purple and blue, each starting on a raster line (59, 65, 70, 75, 81, 86), with the interrupt on the line before. Below, two raster lines as cycles 0 to 63: the border, the screen and the logo in columns 10 to 29; the interrupt's way (the end of an instruction, the IRQ, the KERNAL entry, logo_irq) ends with the store to $D023 near cycle 60, in the right border; green frames mark where the store can fall without a visible step.](images/flappy-logo.svg)

The title was plain text, "F L A P 6 4", and got lost in the sky. Now it is a logo of 36
characters (codes 112-147, generated into `logo.s` with the picture in its comment): four rows of
20 characters, rows 1-4 from column 10, letters 3 characters wide and 4 high. `draw_logo` puts it
on screen with the menu.

**Why the stripes need the raster.** Each letter's pixels are `%10`, so they all take the
colour of one register, `$D023`. The obvious way to colour letters, the colour RAM, gives one
colour per character cell, and in multicolour only the first eight colours: no orange, and the
stripes would be 8 pixels high, the height of a character. Instead the colour of `$D023` is
changed while the beam is drawing the logo: six stripes of five or six lines, in the order of the
old rainbow logos, green, yellow, orange, red, purple, blue. The outline is `%11`, black from the
colour RAM.

**The interrupt chain.** `irq` (line 250) does the frame; then, if `logo_on`, it points the
raster interrupt at the first stripe and the vector at `logo_irq`. Each `logo_irq` stores the next
colour, sets the line of the next one (table `stripe_line`) and, after the last, sets `$D023` back
to green for the grass and gives the interrupt back to `irq` at line 250. `start_play` clears
`logo_on`, so in the game there is only the frame interrupt, as before.

**Timing without a stable raster.** Demos change colours exactly on a cycle with a "stable
raster" routine; here it is not needed. The interrupt comes on the line *before* each stripe:
the CPU finishes its instruction (up to 7 cycles), takes the interrupt (7), runs the KERNAL entry
(29) and the first instructions of `logo_irq`, and stores near cycle 60: in the right border,
where the beam draws no logo. A few cycles early or late (the instruction, the sprite DMA of the
clouds) the store still falls in the border, or in the first columns of the next line, far from
the logo's columns 10-29: no line is ever drawn half in one colour and half in the other. The
lines before a stripe are never *bad lines*, where the VIC-II would stop the CPU for 40 cycles.
In VICE the screenshots of many frames show every pixel line of the logo in one colour.

**Colour cycling.** Every `CYCLE_FRAMES` (6) frames, `do_ready` moves `cyc_off` back by one,
and the colours move down a stripe: in a second the rainbow goes round more than once. The colours
come from the table `rainbow`, written twice so that `cyc_off` + 5 never needs to wrap. At line
250, `irq` stores the first stripe's colour (the beam is in the border) and copies the next five
into `stripe_col`, the table `logo_irq` reads, with green last for the grass: the interrupts
themselves did not change, and neither did their timing. It moves a whole stripe at a time, like
the colour cycling of the games of the time. A smooth one, a line at a time, would put the stripe
boundaries on bad lines too, where the store would fall in the middle of the logo: it would need a
stable raster routine.

**FIRE TO FLY** has a line of its own, row 17, under the menu, and blinks: `do_ready` writes its
11 cells of colour RAM every frame, black for 16 frames and the colour of the sky for 16 (bit 4
of `tick`), so the text appears and disappears without touching the screen memory. The hints for
the level and the music share row 19.

**What it costs.** Six short interrupts of about 60 cycles, about 400 cycles a frame (2 %), only
on the title screen. The clouds pass behind the logo, because `%10` and `%11` count as
foreground (see *Parallax*).

### Levels

![Four panels, one per stage, at the same scale: two pipes in a row with their gap height, spacing and largest jump. Stage 0: 72 pixels, 13 columns, plus or minus 3 rows. Stage 1: 64 pixels, 12 columns, 4 rows. Stage 2: 64 pixels, 12 columns, 5 rows. Stage 3: 56 pixels, 10 columns, any jump. Below, Training goes through stages 0, 1 and 2 at 50 and 100 points; Normal is stage 2, Champion stage 3.](images/flappy-levels.svg)

The difficulty is a **stage**, a row of four small tables at the end of `flappy.s`:

| Stage | `stage_gap` | `stage_space` | `stage_jump` | `stage_margin` | Used by |
|---|---|---|---|---|---|
| 0 | 9 rows (72 px) | 13 columns | 3 rows | 4 px | Training, 0-49 points |
| 1 | 8 rows (64 px) | 12 columns | 4 rows | 4 px | Training, 50-99 points |
| 2 | 8 rows (64 px) | 12 columns | 5 rows | 3 px | Normal; Training from 100 points |
| 3 | 7 rows (56 px) | 10 columns | any | 3 px | Champion |

`set_stage` copies a stage into the variables the game uses (`gap_rows`, `pipe_space`,
`gap_jump`) and works out the hit box from the margin. `start_play` sets the first stage of the
level (`level_stage`); for Training, `add_point` checks the score after every point and moves to
stage 1 at 50 and stage 2 at 100. A new stage changes the pipes still to come; those already on
screen keep their gaps.

**Telling the player.** A stage up must be noticed by someone who is looking at the bird, not at
the score, and with the music playing. So it speaks to the eye and to the ear at once:

![Training at 50 points: the word HARDER in big letters in the middle of the screen, between the pipes, under the score 50](images/flappy-harder.png)

- **HARDER**, in letters 16 pixels high, rises a pixel every other frame for 1.2 seconds in the
  middle of the screen (`start_harder`, `update_harder`). Its colour changes every 4 frames,
  yellow, orange, red, purple, blue, white, never green, which would vanish over a pipe; in the
  last frames it fades through white and light grey into the colour of the sky. The word says what
  happens: the pipes do not go faster (the speed never changes), they get narrower, closer and
  more irregular.
- It is made of **sprites 6 and 7**, the last two free, expanded to 48 × 42 pixels: three letters
  each, one per byte column. `make_harder` builds them at the start from the letters of the
  charset (that is, of the character ROM), made bold by ORing each line with itself a pixel to the
  right. Being sprites, they pass over the pipes without cutting holes in them, as a text in
  characters would.
- **The border flashes white** for 4 frames: it is seen out of the corner of the eye.
- **A fanfare** on a sawtooth (brighter than the square wave of the point's ding): C6, E6, G6,
  C7, each note struck again with a frame of gate off, then E7 held with a slight vibrato, 0.7 s.
  So that it is heard, **the music holds** for 40 frames (`hold_music` in `lib/sidplay.s`): voices 1
  and 2 are released, the song waits and then goes on from the row where it was.
- The score still flashes yellow for a second, as before.

Gravity, the flap and the scrolling speed are the same in every level, so the hand does not have
to learn the bird again. What makes the game hard is mostly the **jump** between two gaps: going
from the top of the screen to the bottom in a second is where players fall. Limiting it to 3, 4
or 5 rows (`gap_jump`) changes the game more than any other number, as the demo's scores show.

**The menu.** On the title screen `read_controls` calls `menu_input`: joystick up and down move
the choice when the stick is pushed (not while it is held, by comparing with `joyprev`), and the
keys `1`, `2`, `3` choose directly (rows 0 and 3 of column 7, row 0 of column 1). There, up does
not flap: only fire and space start the game. The main loop redraws the menu when `level`
changes (`draw_menu`): the arrow, black for the chosen level and blue for the others, and each
level's best score (`best_lo`, `best_hi`, one BCD number per level).

### Music and sound

The SID has three voices; each has a frequency, a waveform (triangle, sawtooth, pulse or noise),
a pulse width and an envelope (attack, decay, sustain, release). Setting the gate bit starts the
attack; clearing it starts the release. Everything the game plays comes down to writing those
registers at the right moment, once per frame, from the raster interrupt.

**The format.** The music is written in the format of the SID piano's tracker
(`apps/sidpiano`, see [sid-piano.md](sid-piano.md)), so that tunes can one day be composed there:

![From a song down to a byte: the game song as a strip of 18 patterns with a loop back to the third; pattern a1 as 16 rows by 3 cells with their notes; one cell of 2 bytes, note and instrument; one instrument of 6 bytes, waveform, A, D, S, R and pulse width.](images/flappy-song.svg)

- a **pattern** is 16 rows × 3 cells, one cell per voice; a **cell** is 2 bytes: a note (0 = empty,
  the voice goes on; `$FF` = note off; else octave × 12 + semitone + 1) and an instrument (1-8);
- an **instrument** is 6 bytes: waveform, attack, decay, sustain, release, pulse width;
- a **song** is Flappy's addition: a speed (frames per row), a list of pattern numbers, and an
  end: `SONG_LOOP` and a position to go back to, or `SONG_STOP`.

The macros `NOTE`, `EMPTY` and `OFF` in `songs.s` are the tracker's: a pattern copied from one
source file to the other works unchanged.

**The player** (`lib/sidplay.s`, shared by the programs of this repo: see
[sidplay.md](sidplay.md)) is the tracker's `play_row` with songs added. `music_tick` counts
frames; every `speed` frames it plays a row: for each voice, a note means gate off (so the
envelope starts again), load the instrument, set the frequency, gate on. The frequency comes from
a table of the 12 notes of octave 7, shifted right once per octave below, as in the tracker. After
the song's rows per pattern (16 for all of Flappy's) it moves to the next pattern of the song. A row costs at most about 1,300 cycles.

**The tunes**, all original and all in C major, so that they sound like one game:

| Song | Speed | Patterns | Voices |
|---|---|---|---|
| title | 8 frames per row | 8, loops | bass, the theme on a soft triangle, a running arpeggio |
| game | 6 frames per row (125 beats per minute) | 2 of intro, then 16 that loop | bouncing bass, the theme on a 25 % pulse, drums |
| game over | 7 frames per row | 2, then stops | a falling phrase on a sawtooth over the bass |

![The game theme as a piano roll: the drums alone in the intro with the bass jumping by octaves, then the melody from pattern a1 over C, A minor, F and G.](images/flappy-pianoroll.svg)

The game theme has two parts: *A*, a bouncy melody over C, A minor, F and G, played twice with a
different ending, and *B*, longer notes and a syncopated bass for contrast; then back to *A*. The
drums are all on voice 3: a kick (a short low triangle), a snare and a hi-hat (noise, at two
pitches), with a fill at the end of each part. The title plays the same melody, slower and softer,
over an arpeggio, so the game theme sounds familiar when it starts.

![The envelope of each of the 8 instruments: bass, lead, soft lead, kick, snare, hi-hat, arpeggio and jingle, with their waveforms and A, D, S, R values.](images/flappy-adsr.svg)

The envelopes do most of the character: a bass that decays quickly so the octaves bounce, a lead
that holds, drums that are only a few milliseconds long. No filter is used: the 6581 and 8580
filters sound very different, the envelopes and waveforms sound the same on both.

**Sound effects** take voice 3 for a moment. An effect is a short list of frames, each a value of
the control register (waveform and gate) and a frequency high byte, ended by 0:

| Effect | Frames | Sound |
|---|---|---|
| flap | 6 | noise sweeping up: a whoosh |
| point | 16 | square wave, B5 then E6: ding-ding |
| crash | 38 | a burst of noise falling in pitch, then a triangle whistle falling with the bird |
| HARDER | 34 | sawtooth fanfare: C6 E6 G6 C7 struck one by one, then E7 held with a slight vibrato; the music holds meanwhile |

![One second of play on the three voices: bass and melody go on; on voice 3 two flaps and a point take over, and the drums that fall during them are skipped.](images/flappy-voices.svg)

`play_sfx` turns the gate of voice 3 off, sets the effect's envelope and pulse width, and from the
next frame `sfx_tick` plays the frames; meanwhile `play_row` leaves voice 3 alone, so the bass and
the melody never stop (except for HARDER: there `hold_music` releases them too and makes the song
wait, so that the fanfare sounds alone). When the effect ends, the next drum loads its instrument again. The game
calls them from `flap`, `add_point`, the pipe hit and `game_over`; the music changes in
`new_game` (title), `start_play` (game), the hit (stop) and `game_over` (the jingle).

**Listening outside the game**: `make flappy-sid` builds `build/flappy.sid`, a PSID file with the
same player and songs (`flappy-sid.s`, `flappy-sid.cfg`): init with the song number, play 50 times
a second. It plays in `sidplayfp`, in VICE's `vsid`, or in a SID player on the C64.

### Performance

How much of the 6502 does the game use? One PAL frame lasts 312 raster lines of 63 cycles:
**19,656 cycles**, 50 times a second. All the game runs in the raster interrupt, once per frame;
whatever the interrupt leaves is spent by the main loop waiting for a message to print. So the
question is: how many cycles does `frame` take, frame after frame?

![Where the 6502's time goes, Champion: a coarse scroll frame takes 15,014 cycles on average, 76 % of a frame, almost all of it scrolling; a frame that rotates the skyline 6,399 (33 %); a fine scroll frame 1,130 (6 %). The worst frame measured: 16,077 (82 %), the first frame of a game. Over a whole game the CPU is busy 37 % of the time: scrolling 17.6 %, parallax 14.3 %, game 3 %, music and effects 0.7 %. The routines that take the most: shift_playfield 46 %, rotate_skyline 35 %, then move_clouds.](images/flappy-performance.svg)

**How it is measured.** `make flappy-profile` builds the demo with debug labels and runs it in
py65, a 6502 emulator in Python (`tools/flappy/flappy_profile.py`): the program in 64 KB of memory,
`frame` called once per frame as the interrupt would, and the cycles of every instruction (page
crossings included) added to the routine it belongs to. The demo plays Normal and then Champion,
6,000 frames each (two minutes of play, about 20 seconds to run). The summary goes to
`docs/images/flappy-profile.json`, which `make flappy-figures` turns into the figure above.

| Frame, Champion | Mean | Worst | What takes the time |
|---|---|---|---|
| flying, coarse scroll (1 frame in 4) | 15,014 | 15,590 | `shift_playfield`: 13,700 |
| flying, skyline rotation (1 frame in 2) | 6,399 | 7,475 | `rotate_skyline`: about 5,300 |
| flying, fine scroll (1 frame in 4) | 1,130 | 1,352 | controls, physics, collisions, clouds: about 850 |
| new game or first flap (clears rows 0-20, draws the skyline) | about 13,300 | 16,077 | `clear_playfield`, `draw_band` |
| title, game over, falling | 200-350 | | |

Normal gives the same numbers within a few cycles: the levels change the pipes, not the work.

**Where the time goes.** Almost half of all the cycles are one routine, `shift_playfield`: 819
characters moved one by one, about 16 cycles each (`lda` 4 or 5, `sta` 5, `inx` 2, `cpx` 2,
`bne` 3). Everything else is small: reading the CIA (`read_controls`, three keyboard columns
and the joystick) about 220 cycles, the collision test about 250, a row of music up to 1,300,
an effect frame a few dozen. The parallax added in step 6 takes about a third: `rotate_skyline`
(40 lines of 8 bytes, each `lsr` and 8 `ror`, about 5,200 cycles every other frame) and
`move_clouds` (about 3 %). Over a whole game the CPU works 37 % of the time and waits 63 %.

![Eight frames of flying: one in four uses about 15,000 of the 19,656 cycles of a PAL frame for the coarse scroll; one in two about 6,300 to rotate the skyline; the fourth about 1,000.](images/flappy-frame-budget.svg)

**What the real machine adds.** py65 is a CPU alone; on a C64 three things cost a little more:

- the KERNAL's way into the interrupt and out of it (`$FF48`, `$EA81`): about 54 cycles;
- **bad lines**: on the first line of each character row the VIC-II takes the bus for about 40
  cycles to fetch the characters, and the CPU waits. The interrupt runs in the border, where
  there are none, except the coarse scroll, which runs into the picture: about 15 bad lines,
  600 cycles (they are counted in *Racing the beam*);
- **sprites**: on each line where a sprite is shown the VIC-II takes about 2 cycles for it: the
  bird, the two score sprites and the clouds, about 100 cycles while the interrupt runs (it runs
  mostly in the border and below the clouds); about 200 more for the 1.2 seconds of HARDER.

So the worst flying frame is about 15,590 + 54 + 600 + 300 ≈ 16,550 cycles on the real machine,
**84 % of a frame**: some 3,200 cycles (50 lines) are still free even then, and on average the
CPU is idle almost two thirds of the time.

**If more speed were ever needed**, the place is clear, and there are two classic ways:

- **unroll the copy completely**: one `lda`/`sta` pair per character and no loop, 9 cycles
  instead of about 16: the coarse scroll would drop to about 7,500 cycles, for about 5 KB of
  code;
- **double buffering**: two screens, the next one prepared in the background a quarter at a
  time (about 3,500 cycles in every frame instead of 13,700 in one frame out of four), and the
  VIC-II switched to it with one write to `$D018` when it is ready. The load becomes flat, and
  there is no more race with the beam.

The game does not need either today. To see the numbers on the real machine, the classic tool
is a "raster bar": change the border colour when the interrupt starts and back when it ends,
and the band of colour on the screen is the time it took, a raster line per 63 cycles.

### Memory

How big is the game, and how much of the C64 does it take?

![Above, the 8,861 bytes of build/flappy.prg part by part: code 4,586 bytes (52 %), of which the game 4,025 and the music player 561; data 4,261 bytes (48 %), of which the music 2,442, the skyline and the clouds 512, the title logo 368, the bird, pipes, ground and score digits 280, the texts 270, the sound effects 221, other tables 168. Below, the 64 KB of the C64 as 64 squares of 1 KB while the game runs: 11,713 bytes used (18 %), 32,318 bytes of RAM still free.](images/flappy-memory.svg)

**How it is measured.** `make flappy` asks ca65 and ld65 for a debug file
(`build/flappy.dbg`, `-g` and `--dbgfile`; the program does not change by a byte): it tells, for
every byte of the program, the source file and the line it comes from. `make flappy-memory` runs
`tools/flappy/flappy_memory.py`, which adds the bytes up by part (code by source file, data by file and
by label), prints the table and writes `docs/images/flappy-memory.json` for the figure. So the
numbers follow the code, step after step.

**The file: 8,861 bytes**, 35 blocks of the 664 on a 1541 disk.

| Part | Bytes | Share |
|---|---|---|
| BASIC line `SYS 2061` and load address | 14 | 0.2 % |
| game code (`flappy.s`) | 4,025 | 45.4 % |
| music and effects player (`sound.s`) | 561 | 6.3 % |
| music: three songs (`songs.s`) | 2,442 | 27.6 % |
| skyline and clouds (`scenery.s`) | 512 | 5.8 % |
| title logo (`logo.s`) | 368 | 4.2 % |
| bird, pipes, ground, score digits | 280 | 3.2 % |
| texts and their tables | 270 | 3.0 % |
| sound effects and note table (`sound.s`) | 221 | 2.5 % |
| other tables: stages, rows, clouds, stripes, HARDER, file names | 168 | 1.9 % |

- **More than a quarter of the game is music.** The 24 patterns are stored as they are, 96 bytes each, in
  the tracker's format: simple to play and to edit, not compact. A packed format (only the rows
  that change something) could make them much smaller, if room were ever needed.
- **The graphics are tiny**, because the C64 does much of the work: the letters come from the
  character ROM, a whole pipe is 6 characters repeated, the ground 2, the skyline is one tile of
  40 characters repeated five times, and a cloud is a hires sprite shown at double size.
- **The code is half.** The biggest routine is `shift_playfield`, 400 bytes: 21 copies of the
  same loop, one per row, each with the row's addresses written in, so there is no pointer to
  update and the copy keeps ahead of the beam (see *Racing the beam*): speed paid with memory,
  the classic trade.

**While it runs.** The game uses more memory than the file: the screen, the variables, the
sprite frames and the charset are built at start and never loaded.

| Address | What | Bytes |
|---|---|---|
| `$0000-$03FF` | zero page, stack, KERNAL and BASIC work area | 1,024 |
| `$0400-$07FF` | screen (40 × 25) and sprite pointers | 1,024 |
| `$0801-$080C` | BASIC line `SYS 2061` | 12 |
| `$080D-$19F6` | code (the game, then the sound) | 4,586 |
| `$19F7-$2A9B` | data: music, effects, texts, tables, skyline, logo, cloud and bird frames, characters | 4,261 |
| `$2A9C-$2B21` | variables | 134 |
| `$3000-$307F` | bird frames, copied here at start | 128 |
| `$3080-$30BF` | score sprite, drawn by `render_score` | 64 |
| `$30C0-$317F` | cloud frames, copied here at start | 192 |
| `$3180-$31FF` | HARDER, built by `make_harder` from the charset | 128 |
| `$3800-$3C9F` | charset: 64 characters from the ROM, 8 for the pipes and the ground, 40 for the skyline, 36 for the logo | 1,184 |
| `$C000-$C00A` | the best scores file, loaded here at the start and checked (then free again) | 11 |
| `$22-$23` | zero page pointer for `check_hit` (IRQ); BASIC's, unused while the game runs | |
| `$24-$29` | zero page pointers for the song, the pattern row and the sound effect (IRQ) | |
| `$FB-$FE` | zero page pointers for `print` (main loop) | |

Some data is there twice: the bird and cloud frames are in the program and in their copy at
`$3000`, because the VIC-II sees memory in 16 KB banks and a sprite frame must sit at a multiple of
64 bytes in its bank, so the program copies them where it wants them. The cost is 320 bytes;
the gain is a program that can grow without moving anything.

**What is left.** 11,713 bytes are the game's, 18 % of the 64 KB. Free RAM: 32,318 bytes, in four
places: `$2B22-$2FFF` (1.2 KB, where the program can grow without moving the sprites), `$3200-$37FF`,
`$3CA0-$9FFF` (25 KB) and `$C000-$CFFF` (4 KB). And that is without touching the 20 KB of RAM
under the BASIC and KERNAL ROMs, that a game could switch in. There is room for many more songs,
levels and pictures before memory becomes a problem; the CPU time (see *Performance*) will run
out long before.

### Controls

`read_controls` reads the CIA1 directly, because the KERNAL keyboard scan is switched off:

| Read | How | Bits (0 = pressed) |
|---|---|---|
| joystick 2 | write `$FF` to `$DC00` (no keyboard column selected), read `$DC00` | bit 0 up, bit 1 down, bit 4 fire |
| `1`, `2`, `space`, `run/stop` | write `$7F` to `$DC00` (column 7), read `$DC01` | row 0 `1`, row 3 `2`, row 4 space, row 7 run/stop |
| `3`, `S` | write `$FD` to `$DC00` (column 1), read `$DC01` | row 0 `3`, row 5 `S` |
| `R` | write `$FB` to `$DC00` (column 2), read `$DC01` | row 1 `R` |

`S` is in row 5 on purpose: a joystick in port 1 pulls rows 0-4 low, and with `M` (row 4) its
fire button would switch the music at every flap.

The flap buttons (fire and space, and joystick up except on the title screen) are merged into
`button` (1 while any is down). `press` is 1 only in the frame where `button` goes from 0 to 1:
that is what makes a held button flap once.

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
  - Step 3: 20,000 frames of the demo build (22 games, scores 1 to 36, best kept). In every frame
    of flight, `check_hit` was compared with a test of every character under the hit box: no
    difference. The game over lines were read back from screen memory, and the score sprite's
    position checked for 1, 2 and 3 digits.
  - Step 4: the player run as in `flappy.sid` (init, then play once per frame): the frequency of
    every gate on, turned back into a note name, matches the patterns, voice by voice; a row
    costs at most 1,274 cycles. The demo build with music: 15,000 frames, at most 14,974 cycles
    in a frame. `S` switches the music off and on again.
  - Step 5: the menu with joystick and keys (up and down at the ends, held, and up not
    starting the game); 5,200 pipe columns per stage (gap height, spacing, largest jump, at
    least 2 rows of pipe above and below); Training moving to stage 1 at 50 and 2 at 100 and no
    further, Normal and Champion never changing; one best score per level; the demo playing
    each level (scores in *Demo mode*), at most about 15,250 cycles in a frame.
  - Step 6: 6,000 frames of the demo in Champion: after each of the 2,456 rotations the tile
    matches a rotation done in Python; in 4,913 flying frames every cell of rows 16-20 is either
    the skyline character of the right row and tile column, or a pipe (codes 64-69); the cloud X
    and the `$D010` bits checked against the 16-bit positions. Worst frame 15,831 cycles (the
    first of a game), coarse scroll 15,546, rotation 7,399. In VICE: sprite X 0, 500, 504 and
    508 to see where a PAL VIC-II draws them, and screenshots of the clouds behind the pipes.
  - Step 7: in VICE, screenshots of the title in six frames taken at unrelated moments: every
    pixel line of the logo has its letters in a single colour (no stripe boundary inside a
    line), and the demo in flight shows green pipes and grass, so `$D023` is set back.
  - Step 8: eight more title screenshots at unrelated moments: the stripes' colours move down
    one stripe between shots a few frames apart, every pixel line of the logo still has one
    colour, the grass stays green, and FIRE TO FLY is there in some shots and gone in others.
  - Step 9: a test build of the demo that starts in Training, run in VICE (warp) until a stage
    up, with a breakpoint in `update_harder` that stops it at a chosen frame for a screenshot:
    HARDER appears at 50 points, the border is white in its first frames and black after, the
    colours change, and the game goes on. The fanfare and the held music were not listened to in
    the emulator: to be heard on the real machine.
  - Step 10: VICE with device 8 on a folder of the host (`-virtualdev8 -iecdevice8 -fs8`): a
    demo build in Champion wrote `flap64-best` at its records (13 bytes on the host: the load
    address, `F64` 1, the scores, the sum; the Champion best was 21); started again, the title
    menu showed CHAMPION BEST 21. With no drive at all (`-drive8type 0`) the game ran 80 million
    cycles through many game overs without a stop. `R` in py65 (the keyboard row poked into
    `$DC01`): the first press asks for 150 frames, the second resets and sets `best_dirty`, a
    press after the 3 seconds only asks again, a held key counts once, and R does nothing in
    flight. Not yet tried: the real Kung Fu Flash and SD2IEC, and a 1541.
- **VICE monitor**: the game over screenshot was taken by a breakpoint on `do_dead`, 15 frames
  after the bird landed (`-moncommands` with `break`, `ignore` and a `screenshot` command).
- **sidplayfp** (reSID, 6581): `build/flappy.sid` rendered to audio, song by song; and the whole
  demo build, loaded as a program with the C64 ROMs, recorded with its sound effects.

## Next steps

1. **Polish**: the ground and the skyline scrolling on the title screen, messages that do
   not cut holes in the pipes.
2. **Tunes from the tracker**: the player is now shared (`lib/sidplay.s`); next, the SID
   piano's tracker gets songs and can export them, and new tunes can be composed there.

## One more little thing…

Who said that a bit of healthy fun needs a modern device, a few gigabytes of operating system
and a program of a few megabytes? FLAP 64 in numbers, all measured on our own build:

| | FLAP 64 |
|---|---|
| Size | 8,861 bytes |
| On 1541 disks | 35 blocks: 18 copies on one disk |
| In C64 memory | 18 % of one C64: 11,713 bytes of 64 KB, with the screen, the sprites and the charset built at start |
| Written in | several steps, and a lot of fun |
| Disclaimer | if it gets too addictive, there is a power switch on the right side |
| To play it | a breadbin, a joystick, and a tape of patience |

Same bird, same pipes, same rage after the first pipe. The fun was never in the megabytes.

![A smartphone as a Commodore 64 would draw it: chunky multicolour pixels, a light blue border, a dark blue screen and, on the phone, the bird between two green pipes in front of a white skyline. Below, READY. and the cursor.](images/flappy-phone.svg)
