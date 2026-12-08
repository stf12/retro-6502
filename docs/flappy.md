# Flappy (Commodore 64, PAL)

A Flappy Bird style game for the C64, built one step at a time. **Step 1 (this version): the bird.**
It hovers on the title screen, falls under gravity once the game starts, flaps when you press a
button and dies when it reaches the ground. Pipes, score and sound come in the next steps.

Source: `apps/flappy/flappy.s`. Build with `make flappy`, try it with `make flappy-run` (VICE) or
copy `build/flappy.prg` to the real machine (Kung Fu Flash, disk) and `RUN` it.

![Flappy on a C64 PAL: the title "FLAP 64", the yellow bird hovering in a cyan sky, the message GET READY! and a strip of grass over brown earth](images/flappy.png)

## Playing

| Control | Action |
|---------|--------|
| joystick in port 2: fire or up | flap |
| `space` | flap |
| `run/stop` | back to BASIC |

- **Get ready**: the bird hovers and bobs gently. The first flap starts the game.
- **Flying**: every flap throws the bird up by about 40 pixels; in between it falls faster and
  faster. Holding the button does not keep it flying: only pressing it again counts. The bird
  cannot leave the top of the screen.
- **Game over**: touching the grass ends the round. After a short pause (0.8 s, so that a late
  flap does not restart by mistake) a new press goes back to *get ready*.

A joystick in port 1 also works for fire, by accident of the hardware: port 1 shares its lines
with the keyboard rows, and its fire line is the same row as `space`.

## How it works

### Block diagram

```
                 ┌──────────────── once per PAL frame (50 Hz) ─────────────────┐
                 │                                                             │
  VIC-II  raster line 250 ──► irq ──► frame                                    │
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
      msg changed?  ──► show_message: clear rows 12-14, print the new text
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

| State | Each frame | Message |
|---|---|---|
| `ST_READY` | `ypos = Y_START + bob[...]`, wings flap | GET READY! |
| `ST_PLAY` | gravity, flap on press, ceiling, ground test, wings flap | none |
| `ST_DEAD` | count down `deadwait`, then wait for a press | GAME OVER |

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

### The bird sprite

- Sprite 0, **multicolour**: each pixel is two bits and twice as wide as a normal one.
  `%01` black (`$D025`, shared by all sprites), `%10` yellow (`$D027`, sprite 0's own colour),
  `%11` orange (`$D026`, shared), `%00` transparent.
- 12 × 9 multicolour pixels, every row stored twice, so the bird is 24 × 18 screen pixels and its
  pixels look square instead of flat.
- Two frames, wing up and wing down; `animate_wings` switches every 4 frames.
- The frames are in the program as `bird_frames` (with an ASCII picture of each row in the
  comments) and copied at start to `$3000`. The VIC-II in bank 0 sees the character ROM at
  `$1000-$1FFF`, not RAM, so sprite data must not be placed there; `$3000` is safe and leaves room
  for more frames. The sprite pointer at `$07F8` is `$3000 / 64 = $C0` (wing up) or `$C1`.
- The bird is an original design, not the character of the original game.

### Controls

`read_controls` reads the CIA1 directly, because the KERNAL keyboard scan is switched off:

| Read | How | Bits (0 = pressed) |
|---|---|---|
| joystick 2 | write `$FF` to `$DC00` (no keyboard column selected), read `$DC00` | bit 0 up, bit 4 fire |
| `space`, `run/stop` | write `$7F` to `$DC00` (column 7), read `$DC01` | row 4 space, row 7 run/stop |

The buttons are merged into `button` (1 while any flap button is down). `press` is 1 only in the
frame where `button` goes from 0 to 1: that is what makes a held button flap once.

### Screen

- Sky: background colour cyan, border black.
- Ground: rows 21-24 filled with reversed spaces (`$A0`, solid blocks), coloured by the colour
  RAM: light green, green, then brown. The top of the grass is at sprite Y `50 + 21 × 8 = 218`, so
  the bird (18 pixels high) touches it at `Y_DEAD = 200`.
- Text: one table of lines (`lines_scr_*` for the screen address, `lines_txt_*` for the text in
  screen codes). Line 0 is the title; message *m* uses lines *2m + 1* and *2m + 2*.

### Timing and memory

- One frame of game logic takes about 265 CPU cycles, out of about 19,700 in a PAL frame: plenty
  of room for the pipes and the sound.
- The IRQ runs at raster line 250, below the visible screen, so the sprite is never moved while
  the VIC-II is drawing it.

| Address | What |
|---|---|
| `$0801` | BASIC line `SYS 2061` |
| `$080D-$0AB5` | code |
| `$0AB6-$0BAD` | data: texts, bobbing table, sprite frames |
| `$0BAE-$0BBB` | variables |
| `$3000-$307F` | sprite frames, copied here at start |
| `$FB-$FE` | zero page pointers for `print` |

## Testing without hardware

The title screen was checked in VICE (the picture above). The flight was checked in a py65
simulation that calls `frame` once per frame with a fake CIA (joystick and `space`): the rise and
fall curve, the speed limit, the ceiling, the death on the ground, the wait before a restart, a
held button flapping only once, and the sprite pointer alternating between the two frames.

## Next steps

1. **Pipes**: character-based pipes scrolling to the left, smooth scrolling with `$D016` (0-7
   pixels) and a coarse scroll of the screen every 8 pixels.
2. **Collisions and score**: the bird against the pipes, a point for each pipe passed, best score.
3. **Sound**: SID effects for flap, point and crash, perhaps music.
4. **Polish**: title screen, random gaps (from the SID noise generator), difficulty.
