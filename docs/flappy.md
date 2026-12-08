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
- **Flying**: the pipes start coming from the right. Every flap throws the bird up by about 40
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

### Block diagram

```
                 ┌──────────────── once per PAL frame (50 Hz) ─────────────────┐
                 │                                                             │
  VIC-II  raster line 250 ──► irq ──► frame                                    │
                 │                     ├─ scroll         (only while flying)   │
                 │                     │    fine scroll  $D016 -= 2            │
                 │                     │    every 4th frame: shift_playfield,  │
                 │                     │    then next_column prepares colbuf   │
                 │                     ├─ read_controls  CIA1: joystick 2,     │
                 │                     │                 space, run/stop       │
                 │                     │                 → press, quit         │
                 │                     ├─ state machine  do_ready / do_play /  │
                 │                     │                 do_dead               │
                 │                     │                 → ypos, wing, msg     │
                 │                     └─ update_sprite  ypos → $D001,         │
                 │                                       wing → sprite pointer │
                 └─────────────────────────────────────────────────────────────┘

  main loop (whatever time is left)
      quit?  ──► leave: IRQ off, sprite off, KERNAL IOINIT/RESTOR/CINT, back to BASIC
      msg changed?  ──► show_message: print the lines of the new message
```

All of the game runs inside the raster interrupt, as in the SID piano. The main loop only does the
slow, non urgent work: printing messages. The two halves talk through a few variables: `msg`
(written by the IRQ, read by the main loop) and `quit`.

### Game states

```
            first press                    bird reaches the ground
  ST_READY ────────────► ST_PLAY ────────────────────────────► ST_DEAD
     ▲                                                             │
     └──────────── press, after DEAD_WAIT frames (0.8 s) ──────────┘
```

| State | Each frame | Screen | Message |
|---|---|---|---|
| `ST_READY` | `ypos = Y_START + bob[...]`, wings flap | still | title, GET READY! |
| `ST_PLAY` | scroll, gravity, flap on press, ceiling, ground test, wings flap | scrolls | none |
| `ST_DEAD` | count down `deadwait`, then wait for a press | still, pipes stay | GAME OVER |

`new_game` (entering `ST_READY`) clears rows 0-20 with the text colour; `start_play` (the first
flap) clears them again, this time with the pipe colour, and prepares the first column.

### Physics in 8.8 fixed point

The bird's height and speed are 16-bit numbers: the high byte is whole pixels, the low byte is
1/256ths of a pixel. This gives smooth motion with plain 8-bit additions, no multiplication.

| Variable | Meaning |
|---|---|
| `ypos` / `yfrac` | height: sprite Y coordinate and its fraction |
| `vel` (lo, hi) | speed in pixels per frame, signed; positive = down |

Every frame in `ST_PLAY`:

1. a press sets `vel = FLAP_VEL` (-3.5 px/frame, upwards);
2. `vel += GRAVITY` (+0.16 px/frame each frame), but the fall stops getting faster at
   `MAX_FALL` (5 px/frame);
3. `ypos.yfrac += vel` (a 16-bit signed addition: adding a negative speed is just adding its
   two's complement);
4. above `Y_TOP` the bird stops and loses its upward speed; at `Y_DEAD` it is on the ground.

With these values a flap rises for about 22 frames (0.45 s) and climbs about 40 pixels. All the
numbers are constants at the top of `flappy.s` (*game tuning*), so the feel of the game can be
changed without touching the code.

### Scrolling

The C64 can move the whole screen by 0-7 pixels in hardware (fine scroll, bits 0-2 of `$D016`);
anything more means moving the characters in screen memory (coarse scroll). Every frame while
flying, `scroll` does:

```
xscroll -= SPEED                        SPEED = 2: xscroll goes 6, 4, 2, 0, 6, 4, ...
if it went below 0:
    xscroll += 8
    write $D016                         the screen jumps 8 pixels right ...
    shift_playfield                     ... and its characters one column left:
                                        net effect, 2 more pixels to the left
    next_column                         prepare the column that enters next time
else:
    write $D016
```

- **38 columns**: bit 3 of `$D016` is 0, so the border covers the leftmost and rightmost column.
  The new column is written in column 39, which is never visible, and the column that leaves on
  the left disappears under the border instead of flickering.
- **Only rows 0-20 are copied**: the ground (rows 21-24) has the same characters in every column,
  so the fine scroll alone moves it, and its stripes seem to run forever.
- **Racing the beam**: `shift_playfield` copies 21 rows × 39 characters (an unrolled loop per
  row, about 13,000 cycles). It starts at raster line 250, so it has the rest of the frame and the
  top border (about 110 lines) before the VIC-II starts drawing row 0, and then needs about 10
  lines per row while the beam needs 8. Measured in the simulator: row 0 is ready about 6,400
  cycles before the beam reaches it, row 20 about 3,000 cycles before. So the screen never shows
  a half-moved row, and no second screen (double buffering) is needed.
- **No colour RAM copy**: while flying, every cell of rows 0-20 has the same colour RAM value
  (`C_PIPE`), so only the characters move. That would double the copying time otherwise.

### Pipes

The scenery is generated one column at a time by `next_column`, into `colbuf` (21 bytes):

```
sky columns ──► pipe left ──► pipe middle ──► pipe right ──► PIPE_SPACE sky columns ──► ...

one pipe column:   row 0            body
                   ...              body
                   gap_top - 1      end    ← lower end of the top pipe
                   gap_top          sky    ┐
                   ...              sky    │ GAP_ROWS = 7 rows (56 pixels)
                   gap_top + 6      sky    ┘
                   gap_top + 7      end    ← upper end of the bottom pipe
                   ...              body
                   row 20           body
```

- `pipe_wait` counts the sky columns before the next pipe (`FIRST_PIPE` at the start, then
  `PIPE_SPACE` = 10); `pipe_part` is the column of the pipe being drawn (left, middle, right).
- `gap_top` is chosen when a pipe starts: a random value between `GAP_MIN` = 2 and
  `GAP_MAX` = 12, so there are always at least two rows of pipe above and below the gap.
- **Random numbers**: an 8-bit linear feedback shift register (`random`: shift left, XOR `$1D`
  when a 1 falls out). It goes through all 255 non-zero values. The seed is mixed with the frame
  counter at the first flap, so every game has different pipes.
- With 3 + 10 columns per pipe at 2 pixels per frame, a pipe arrives every 52 frames (about one
  second).

### Characters and colours

The program builds its own charset at `$3800` (`make_charset`, `$D018 = $1E`): the first 64
characters are copied from the character ROM (switching it in at `$D000` for a moment, with
interrupts off) for the texts; the pipe and ground characters follow from code 64.

The screen is in **multicolour character mode** (bit 4 of `$D016`). Each cell decides by its
colour RAM value:

| Colour RAM | The cell is | Used for |
|---|---|---|
| 0-7 | a normal character, 8 × 8, pixels in that colour | texts (black), sand (yellow) |
| 8-15 | multicolour, 4 × 8 double-width pixels | pipes and grass (`8` = black for `%11`) |

| Pixel bits (multicolour) | Colour | Register |
|---|---|---|
| `%00` | cyan, the sky | `$D021` |
| `%01` | light green | `$D022` |
| `%10` | green | `$D023` |
| `%11` | black (colour RAM 8 minus the multicolour bit) | colour RAM |

So a pipe has a light green highlight on the left, a green body and a black outline; the ends are
wider than the body and outlined at the top and bottom. The pictures of all the characters are in
the comments above `our_chars`.

### The bird sprite

- Sprite 0, **multicolour**: `%01` black (`$D025`, shared by all sprites), `%10` yellow (`$D027`,
  sprite 0's own colour), `%11` orange (`$D026`, shared), `%00` transparent.
- 12 × 9 multicolour pixels, every row stored twice, so the bird is 24 × 18 screen pixels and its
  pixels look square instead of flat.
- Two frames, wing up and wing down; `animate_wings` switches every 4 frames.
- The frames are in the program as `bird_frames` (with an ASCII picture of each row in the
  comments) and copied at start to `$3000`. The VIC-II in bank 0 sees the character ROM at
  `$1000-$1FFF`, not RAM, so sprite data and charsets must not be placed there. The sprite pointer
  at `$07F8` is `$3000 / 64 = $C0` (wing up) or `$C1`.
- Sprites do not follow the fine scroll: the bird stays at the same X while the world moves.
- The bird is an original design, not the character of the original game.

### Controls

`read_controls` reads the CIA1 directly, because the KERNAL keyboard scan is switched off:

| Read | How | Bits (0 = pressed) |
|---|---|---|
| joystick 2 | write `$FF` to `$DC00` (no keyboard column selected), read `$DC00` | bit 0 up, bit 4 fire |
| `space`, `run/stop` | write `$7F` to `$DC00` (column 7), read `$DC01` | row 4 space, row 7 run/stop |

The buttons are merged into `button` (1 while any flap button is down). `press` is 1 only in the
frame where `button` goes from 0 to 1: that is what makes a held button flap once.

### Screen layout

- Rows 0-20: the sky, where the pipes scroll. The texts are printed here when the screen is
  still (title row 2, messages rows 12 and 14); a message drawn over the pipes after a game over
  cuts its letters out of them.
- Row 21: grass; rows 22-24: sand. The top of the grass is at sprite Y `50 + 21 × 8 = 218`, so the
  bird (18 pixels high) touches it at `Y_DEAD = 200`.
- Texts: a table of lines (`lines_scr_*` for the screen address, `lines_txt_*` for the text in
  screen codes); a message is a first line and a number of lines (`msg_first`, `msg_lines`).

### Timing and memory

Cycles per frame, measured in the simulator (a PAL frame has 19,656):

| Frame | Cycles |
|---|---|
| bird only (title, game over, flying without a coarse scroll) | about 280 |
| flying, with a coarse scroll (every 4th frame) | about 14,100 |
| the first flap (clears rows 0-20, screen and colour RAM) | about 11,900 |

The IRQ runs at raster line 250, below the visible screen, so the sprite and `$D016` never change
while the VIC-II is drawing.

| Address | What |
|---|---|
| `$0801` | BASIC line `SYS 2061` |
| `$080D-$0D64` | code |
| `$0D65-$0EA0` | data: texts, bobbing table, characters, sprite frames |
| `$0EA1-$0EC9` | variables |
| `$3000-$307F` | sprite frames, copied here at start |
| `$3800-$3A3F` | charset: 64 characters from the ROM, 8 of ours |
| `$FB-$FE` | zero page pointers for `print` |

## Testing without hardware

- **VICE**: the title screen and the demo build in flight (the pictures above). A screenshot taken
  by VICE while the frame is half drawn shows the top and the bottom of the screen two pixels apart;
  that is the screenshot, not the game.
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
3. **Polish**: a title screen, difficulty that grows, the ground scrolling on the title screen.
