# Defend the Turtles (Commodore 64, PAL)

A game for the C64, written step by step. Its dynamics are inspired by
Capcom's *Commando* (1985), turned around: the player does not attack, but
**defends**. Characters, graphics and music are all original.

Kim watches over the sea turtles that come up a black volcanic sand beach at
night to lay their eggs. Crabs, vultures and now and then a jaguar want the
eggs: Kim keeps them away from the nests until dawn.

Source: `apps/turtles/turtles.s`, graphics in `apps/turtles/gfx.s` (generated
by `tools/turtles_gfx.py`). Build with `make turtles`, try it with
`make turtles-run` (VICE), or copy `build/turtles.prg` to the real machine
and `RUN` it.

1. [The game](#1-the-game)
2. [Steps](#2-steps)
3. [How it is built](#3-how-it-is-built)

---

# 1. The game

The design below is the starting point. All numbers are first values, to be
tuned by playing.

## 1.1 Kim

- Kim cannot die. A crab's pinch slows her down for about 1 s; the jaguar
  knocks her down for about 3 s, and the nests are left alone meanwhile.
- She does not hurt the animals, she shoos them away: fire is a short-range
  shoo (a stick, clapping hands), a second action throws a pebble.

## 1.2 Nests and the end of the game

- Turtles come up from the sea, dig, lay and go back. A nest is born when a
  turtle lays; the turtle must be protected while she does.
- A nest has 6 eggs, drawn one by one. The status line counts eggs × 10.
- Instead of lives, the status line shows 3 turtles. A nest emptied
  completely costs one; every so many eggs saved gives one back. No turtles
  left: game over. Dawn with at least one turtle: the next night.
- Night 1 has 4 nests, then more.

## 1.3 Enemies

At 50 frames per second (PAL):

| Enemy | At a nest | Time | How to stop it |
|---|---|---|---|
| Small crab | steals an egg and runs to the sea | 1 s to grab it | catch it before the water: the egg goes back |
| Medium crab | eats on the spot | 2 s per egg | two shoos, or chase it |
| Vulture | its shadow first, then it dives; eats until shooed | 1.5 s per egg | one shoo; it comes back later |
| Jaguar | digs out the whole nest | 4 s for the nest | it cannot be beaten, only kept away |

A nest under attack blinks; each lost egg disappears.

## 1.4 From night to dawn

A level is one night. The light changes in four steps, a quarter of the
night each; the sky is the clock. Crabs and the jaguar come at night, the
vultures at dawn (they fly by day).

| Step | Sand | Sea | Jungle | |
|---|---|---|---|---|
| Night | dark grey | blue | black | a torch around Kim (later) |
| Pre-dawn | dark grey, grey speckles | blue | black, grey texture | |
| First light | grey | blue, light grey foam | green | the first vultures |
| Dawn | grey | cyan, white foam | green | vultures are the main threat |

## 1.5 Later

- Scrolling along the shore, with a map or radar of the nests.
- A bonus at the end of the night: the hatchlings run to the sea.

---

# 2. Steps

- **Step 1: the beach and Kim (this version).** A fixed screen: the status
  line, the jungle, the sand, the shore and the sea, in multicolour
  characters. Kim walks in 8 directions. The light goes from night to dawn
  in four steps of 30 s each; `N` jumps to the next one.

Controls:

| Key | |
|---|---|
| joystick in port 2, or `W` `A` `S` `D` | walk |
| `N` | next light step (for testing) |
| `run/stop` | back to BASIC |

---

# 3. How it is built

## 3.1 The screen

25 rows of 40 multicolour characters. Every kind of row (jungle, its ragged
edge, sand, shore, sea) has 4 characters drawn in `tools/turtles_gfx.py`;
`draw_scene` picks one at random for every cell, from the same seed every
time, so the beach does not look tiled and is always the same.

In multicolour mode a character pixel has 4 values, and only one of the 4
colours belongs to the cell:

| Pixels | Colour | Used for |
|---|---|---|
| `%00` | `$D021`, the background | the sand |
| `%01` | `$D022`, shared | sand speckles, jungle texture |
| `%10` | `$D023`, shared | the foam |
| `%11` | colour RAM of the cell | the jungle, the sea |

The colour RAM gives a multicolour cell only the colours 0-7 (bit 3 says
"multicolour"). That is why the sea at dawn is cyan and not the light blue
of the drafts: light blue is colour 14.

## 3.2 The status line

The status line uses the ROM's letters, copied into our charset with the
beach characters. Its background must be black, but there is only one
`$D021` for the whole screen, so it changes during the frame:

- at raster line 250, below the screen, the interrupt sets `$D021` to black
  for the top of the next frame, then does the work of the frame;
- at line 58, the last line of the status line, a second interrupt waits for
  line 59 and sets `$D021` to the colour of the sand.

Line 59 is a *bad line*: the VIC-II stops the CPU to read the characters of
row 1. The colour is loaded before the wait, so that the store happens in the
first cycles of the line, before the CPU is stopped.

## 3.3 The light

A light step is a row of `pal_*` tables: `$D021` (through `sand_col`),
`$D022`, `$D023`, and the colour RAM of the jungle and the sea (360 cells).
When the step changes, the main loop rewrites them: the interrupts only move
the clock.

## 3.4 Kim

Kim is two sprites at the same position:

| Sprite | Mode | Colours |
|---|---|---|
| 1, the body | multicolour, 12 × 21 double-width pixels | shirt (its own colour, green), skin and shorts (`$D025`, light red), hair and belt (`$D026`, black) |
| 0, the shoes | hires, on top (a lower number wins) | light blue |

`$D025` and `$D026` are shared by all multicolour sprites: the enemies will
use them too (black is a good outline for everyone). Five colours do not fit
in two sprites, so the shorts have the colour of the skin, separated by the
black belt.

There are 8 body frames (down, up, right, left, two each: standing and a
step) and the same 8 for the shoes; left is right mirrored by the script.
The legs change every 8 frames while she walks.

## 3.5 World coordinates

Kim's position is kept in world coordinates (x 0-511, y 0-255), and the
sprites are placed through a camera: screen x = world x − `cam_x` + 24. On
this fixed screen `cam_x` stays 0; scrolling along the beach will move it,
without touching the game logic.
