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
| Night | light grey (moonlight), grey tracks | blue, light blue waves | green, brown leaves, pink flowers | |
| Pre-dawn | light grey, grey tracks | blue, light blue waves | green, brown leaves, pink flowers | |
| First light | golden, orange tracks | cyan, white foam | green, light green leaves, yellow flowers | the first vultures |
| Dawn | golden, orange tracks | cyan, white foam | green, light green leaves, yellow flowers | vultures are the main threat |

## 1.5 Later

- Scrolling along the shore, with a map or radar of the nests.
- A bonus at the end of the night: the hatchlings run to the sea.

---

# 2. Steps

- **Step 1: the beach and Kim.** A fixed screen: the status line, the
  jungle, the sand, the shore and the sea, in multicolour characters. Kim
  walks in 8 directions. The light goes from night to dawn in four steps of
  30 s each; `N` jumps to the next one.
- **Step 2: turtles and nests.** Four turtles a night come
  out of the sea, the first after 2 s and then one every 8 s. Each crawls up
  the beach leaving the tracks of her flippers, digs (3 s), lays 6 eggs
  (4 s), turns and goes back to the sea; the nest stays on the sand. The
  status line counts the eggs (× 10) and the nests.
- **Step 3: the small crab.** From night to first light, a
  crab comes out of the foam every 5 s (two at most on the beach), runs to
  a nest that still has eggs, takes one in 1 s and carries it to the sea at
  half speed: there the egg is lost. Kim shoos with the button: a crab
  within reach runs back to the sea, and if it carried an egg, the egg goes
  back to its nest.
- **Step 4: the rules.** Three turtles in the status line
  instead of lives, up to five. A nest whose last egg a crab carries into the
  sea is lost: one turtle less, and the border flashes red. No turtles left:
  game over, with the score, and fire plays again. At the end of dawn the
  night is over: the eggs still in the nests go to the score, every 20 eggs
  saved give a turtle back, and the next night has one nest more (up to 8)
  and a crab 0.5 s sooner (down to one every 2 s). A crab at Kim's feet
  pinches her: half speed for 1 s, her shirt flashing. Every night starts
  with "night n, get ready" (3 s, or fire).
- **Step 5: Kim redrawn.** All 21 rows of the sprite, a face
  with eyes, black shorts. Walking has 4 frames in every direction, and her
  ponytail swings with them (from the back and the side); shooing has 2,
  the arms waving low and high. To make room for the frames, the screen,
  the charset and the sprites move to the VIC-II's bank 1.
- **Step 6: the vulture.** From first light to the end of
  dawn, one at a time, every 6 s. First only its shadow glides over the sand
  to a nest (about 2 s); then the vulture dives on it, lands and eats an egg
  every 1.5 s. Shooed while diving or eating, it flies away. The eggs it eats
  are gone for good, and a nest it empties costs a turtle.
- **Step 7: brighter (this version).** Three bands of colours: the jungle
  with light leaves and flowers, the beach, and the sea with real water and
  waves that drift. A lighter palette: the sand is light grey at night, in
  the moonlight, and golden from first light. The vulture is brown, with a
  see-through shadow: high in the
  sky the bird is small and far, its shadow big; as it comes down the bird
  grows and the shadow shrinks. Also harder: the shoo reaches 20 pixels
  instead of 24, and a vulture on the nest needs two shoos (at the first it
  hops off and comes back); one is still enough while it dives. Kim no
  longer walks over the turtles: she stops at their shells and slides
  around them.

Controls:

| Key | |
|---|---|
| joystick in port 2, or `W` `A` `S` `D` | walk |
| fire, or `space` | shoo; start the night, go on after a message |
| `N` | next light step; at dawn, the end of the night (for testing) |
| `run/stop` | back to BASIC |

---

# 3. How it is built

## 3.1 The screen

25 rows of 40 multicolour characters. Every kind of row (jungle, its ragged
edge, sand, shore, sea) has 4 characters drawn in `tools/turtles_gfx.py`;
`draw_scene` picks one at random for every cell, from the same seed every
time, so the beach does not look tiled and is always the same.

In multicolour mode a character pixel has 4 values, and only one of the 4
colours belongs to the cell; the other three are shared. To have more than
three shared colours, the screen is cut into three bands, and raster
interrupts change the shared colours between them:

| Pixels | Jungle (rows 1-4) | Beach (rows 5-20) | Sea (rows 21-24) |
|---|---|---|---|
| `%00`: `$D021` | the sand | the sand | the water |
| `%01`: `$D022` | leaves | speckles, tracks, flippers, nests | waves |
| `%10`: `$D023` | flowers | foam, eggs, glints on the shells | glints |
| `%11`: colour RAM | the jungle (green) | the turtles' shells (red); the shallow water of the shore | (unused) |

The colour RAM gives a multicolour cell only the colours 0-7 (bit 3 says
"multicolour"), so the water itself is `$D021` of the sea band.

A colour can only change where no pixel uses it, or the line would show
the change halfway. So the cuts are on lines that are "empty" for the
colours they change: line 90, the last line of the jungle's edge, whose
characters are all sand there (only `$D022` and `$D023` change); line 218,
the last line of the shore, whose characters there have only foam and
shallow water (`$D021` and `$D022` change, `$D023` stays). The characters'
art in `tools/turtles_gfx.py` keeps those rows that way. The interrupts
write the colours first and acknowledge after: the KERNAL's IRQ entry
already takes about 40 of the line's 63 cycles.

The sea moves: every 8 frames `animate_sea` turns its 4 characters one
multicolour pixel to the right (the bits that leave one side come back on
the other), and every 16 frames, on a frame of its own, the shore's
characters one pixel to the left. Waves and glints drift, the foam slides back. Only 64 bytes of the
charset change; the screen stays as it is. So the sea's art must look
right cut at any column: no shapes wider than a pixel or two.

## 3.2 The status line

The status line shows the eggs (× 10: a nest of 6 shows as 60), the nests,
the turtles left (a hires character of ours, green) and the light step. It uses the ROM's letters, copied into our charset with
the beach characters. The strings are written in lowercase in the source:
with `-t c64`, ca65 turns them into PETSCII first, and `scrcode` then gives
the screen codes of the uppercase letters. Its background must be black, but there is only one
`$D021` for the whole screen, so it changes during the frame:

- at raster line 250, below the screen, the interrupt sets `$D021` to black
  for the top of the next frame, then does the work of the frame;
- at line 58, the last line of the status line, a second interrupt waits for
  line 59 and sets `$D021` to the colour of the sand.

Line 59 is a *bad line*: the VIC-II stops the CPU to read the characters of
row 1. The colour is loaded before the wait, so that the store happens in the
first cycles of the line, before the CPU is stopped.

## 3.3 The light

A light step is a column of the `pal_*` tables: the colours of the three
bands (copied to variables that the interrupts write at every frame) and
the colour RAM of the jungle, the shore and the sea. When the step changes,
the main loop rewrites them: the interrupts only move the clock.

## 3.4 Kim

Kim is two sprites at the same position:

| Sprite | Mode | Colours |
|---|---|---|
| 1, the body | multicolour, 12 × 21 double-width pixels | shirt (its own colour, green), skin (`$D025`, light red), hair, eyes and shorts (`$D026`, black) |
| 0, the shoes | hires, on top (a lower number wins) | light blue |

`$D025` and `$D026` are shared by all multicolour sprites: the enemies use
them too (black is a good outline for everyone). Five colours do not fit in
two sprites, so the shorts are black: sand-coloured shorts would need a
third sprite, to be decided when we know how many the enemies need.

There are 24 body frames and the same 24 for the shoes (left is right
mirrored by the script):

| Frames | |
|---|---|
| 0-15 | walking: facing × 4 + step (stand, one leg, stand, the other leg); from the back the ponytail goes middle, left, middle, right, from the side up and down |
| 16-23 | shooing: 16 + facing × 2 + 0 (arms low) or 1 (arms high) |

Kim does not walk over the turtles. Her feet (x + 6 to + 17, y + 15 to +
20) must not overlap a shell (the block's column × 8 + 2 to + 21, t_y + 2 to
+ 11): `move_kim` moves her up or down first and takes the move back if it
puts her feet on a shell, then does the same left or right, so that she
slides around the turtle instead of stopping dead. Only the feet count:
she can stand behind a turtle with her head over its shell. If a turtle
crawls under her feet, she may walk off in any direction.

The step changes every 4 frames while she walks (bits 2-3 of `walk`); while
the arms are up (12 frames after the button) they wave every 4 frames.

## 3.5 Memory

| Address | | |
|---|---|---|
| `$0801`-`$3FFF` | the program | |
| `$4000`-`$43E7` | the screen | VIC-II bank 1 |
| `$43F8`-`$43FF` | the sprite pointers | |
| `$4800`-`$4FFF` | the charset: 64 letters of the ROM, then ours | |
| `$5000`- | the sprite frames (59 now), copied at start | up to `$7FFF`: 192 frames |
| `$C000`-`$C3E7` | the map of the beach | the CPU only |

The VIC-II sees 16 KB at a time, chosen with bits 0-1 of `$DD00`. In bank 0,
where the program is, it sees the character ROM at `$1000`-`$1FFF`, so its
data must avoid that and the program; bank 1 is free. Leaving the game sets
bank 0 again before handing back to BASIC.

## 3.6 The map

The beach is drawn twice at the start: on the screen and in a map in RAM
(`MAP`, 1000 bytes at `$C000`, outside the VIC-II's bank: only the CPU
reads it), the same 40 × 25 characters without the
turtles. Anything that moves over the characters is erased by copying the
map back over it; what stays on the sand (tracks, nests) is written into
the map. When the beach scrolls, the map will be the whole beach and the
screen a window on it.

## 3.7 Turtles

A turtle is a block of 3 × 3 characters, 12 × 14 multicolour pixels of
drawing: the head and flippers in `$D022`, a glint in `$D023`, the shell in
the colour RAM. The colour RAM of all the sand is red (2): the only brown
among the colours 0-7, so the shells need no colour RAM writes as the
turtles move.

Characters move by whole rows (8 pixels), too much for a turtle that crawls.
So the drawing exists in 4 positions inside the block, 0, 2, 4 and 6 pixels
down, each with its own characters, and a turtle moves 2 pixels every 8
frames (12.5 pixels a second). The flippers change at every move: the
drawing at 0 and 4 has them forward, at 2 and 6 back. Facing the sea, the
drawing is upside down. That makes 8 blocks of 9 cells; `tools/turtles_gfx.py`
leaves out the empty cells and draws equal cells with the same character:
54 characters in all. `turtle_cells` gives the 9 characters of each block,
0 for an empty cell, which is not drawn (the sand stays as it is).

A move is: erase the block (from the map), change `t_y`, draw the block
again. Going up, when the block is about to leave a character row, the
characters of its bottom row get the tracks of the flippers in the map.

| State | | Next |
|---|---|---|
| `T_UP` | 2 pixels every 8 frames, up to `t_target` | `T_DIG` |
| `T_DIG` | 150 frames | `T_LAY` |
| `T_LAY` | 200 frames, then the nest goes into the map | `T_DOWN` |
| `T_DOWN` | 2 pixels every 8 frames, down to the shore | `T_NONE`: gone |

Each turtle comes up in one of 8 lanes (columns 1, 6, 11 ... 36), one nest
per lane, and stops with her block at a random row between 6 and 13.

## 3.8 Nests

A nest is two characters: a ring of dug sand (`$D022`) and up to 3 eggs
each (`$D023`, the colour of the foam: light blue at night, white at dawn).
`CH_NEST_L + n` is the left half with n eggs, `CH_NEST_R + n` the right
half with n more. `n_col`, `n_row` and `n_eggs` keep each nest for the
enemies to come.

## 3.9 Crabs

A crab is one multicolour sprite (2 and 3, behind Kim): the shell in its
own colour (orange), the claws and the egg it carries in `$D025` (light
red), eyes and legs in `$D026` (black). These two are Kim's colours too:
all multicolour sprites share them.

| State | | Next |
|---|---|---|
| `C_GO` | 1 pixel a frame in x and in y, to its nest | `C_GRAB` |
| `C_GRAB` | 50 frames, then one egg less in the nest | `C_CARRY` |
| `C_CARRY` | 1 pixel every 2 frames, down to the foam: the egg is lost | `C_NONE` |
| `C_FLEE` | shooed: 2 pixels a frame down to the foam | `C_NONE` |

Kim's shoo reaches 20 pixels in x and in y, from her middle to the crab's.
A shooed crab that carries an egg gives it back: the nest is redrawn, on
the screen and in the map, with one egg more.

## 3.10 The vulture

Two sprites: the vulture (4, multicolour: brown feathers in its own colour,
black outlines in `$D026`, the bare head in `$D025`) and its shadow (5,
hires, dark grey, every other pixel: it looks see-through). Frames: flying
with the wings up and down, seen from above (they flap every 8 frames), and
eating on the ground, head up and down (every 16 frames), and far: small,
wings up and down. While its shadow glides in, and more than 32 pixels above
its nest (diving, or flying away), the bird is far away: its small frames,
and its shadow expanded to twice its size (`$D017`, `$D01D`, 12 pixels to
the left and 3 up so that it stays centred), big and blurred. Lower down the
bird is near: its big frames and a normal shadow. On the nest the shadow is
gone.

| State | | Next |
|---|---|---|
| `V_SHADOW` | only the shadow, 1 pixel a frame from 96 pixels away to the nest | `V_DIVE` |
| `V_DIVE` | the bird comes down 64 pixels onto the nest, over its shadow | `V_EAT` |
| `V_EAT` | an egg every 75 frames, until the nest is empty | `V_FLEE`; shooed the first time, `V_HOP` |
| `V_HOP` | 12 pixels up off the nest, a pause, back down (60 frames) | `V_EAT`, with a full 75 frames to the next egg |
| `V_FLEE` | 2 pixels up and 1 right a frame, out of sight | `V_NONE`: 6 s, then the next |

Shooing reaches the vulture while it dives, eats or hops, with the same 20
pixels as for the crabs (`obj_near` compares Kim with any sprite's
position). Diving, one shoo sends it away. On the nest it takes two
(`v_hits`): at the first it only hops off and comes back. So it pays to
watch the shadow and be at the nest before the bird lands. The
shadow is only a warning: shooing it does nothing, but Kim can run to the
nest and be there when the bird lands.

## 3.11 The game

The game is in one of five phases (`phase`):

| Phase | | Then |
|---|---|---|
| `P_INTRO` | "night n, get ready" | after 3 s or fire: `P_PLAY` |
| `P_PLAY` | the game runs | end of dawn: `P_NIGHTEND`; no turtles left: `P_OVER` |
| `P_NIGHTEND` | "the sun is up", eggs saved, score | after 5 s or fire: the next night |
| `P_OVER` | "game over", score | fire: a new game |
| `P_FROZEN` | nothing moves | the main loop sets the next phase |

The interrupt only moves turtles, crabs and Kim in `P_PLAY`. Everything that
takes long (a new beach, a message) is done by the main loop: the interrupt
sets `event` (the night is over, the game is over) or `advance` (a message
is done), freezes the game, and the main loop does the work and sets the
next phase, last, when everything is ready. Fire ends a message only after
0.5 s, so that a shoo does not skip it by mistake.

Messages are hires characters in white (colour RAM below 8) over the sand,
on rows 6-10. The text has codes for the numbers: the night, the eggs saved
(× 10) and the score (× 10), printed without leading zeros. At the end of
"get ready" the rows go back from the map.

The score is the eggs saved, night after night. A nest is lost when a crab
carries its last egg into the sea (`n_lost`), once: if a shooed crab brings
an egg back to a lost nest, the turtle stays lost.

## 3.12 Performance

![Where the 6502's time goes: the mean frame takes 1,516 cycles, the worst 3,691, against 7,520 for the main interrupt to end in and 18,656 in a whole frame. In the worst frame most of the time goes to the turtles and to Kim.](images/turtles-profile.svg)

`make turtles-profile` runs the game in py65, a 6502 emulator in Python
(`tools/turtles_profile.py`): `start` up to the main loop, then, frame
after frame, the four raster interrupts as the VIC-II would call them, and
the main loop until it waits again. The cycles of every instruction of the
interrupts are added to its routine. An autopilot plays (Kim walks to the
nearest crab or vulture and shoos it), lives are topped up, and the run
goes through 5 nights, the last ones with more nests and quicker crabs. The
summary goes to `docs/images/turtles-profile.json`, the figure above to
`docs/images/turtles-profile.svg`.

The numbers that matter (5 nights, 30,000 frames of play):

| | Mean | Worst |
|---|---|---|
| main interrupt (line 250) | 1,372 | 3,546 |
| all four, with the KERNAL's entry and exit (54 cycles each) | 1,733 (9 %) | 3,907 (21 %) |

A PAL frame has 19,656 cycles, 18,656 without the bad lines. The real limit
is tighter: the main interrupt starts at line 250 and must end before line
58 of the next frame, where `irq_hud` must start: 120 lines, 7,520 cycles.
The worst frame leaves 3,900 of them. It is a frame where several turtles
move at once (each one erases and draws 9 characters) while Kim slides
along a shell (`kim_on_turtle` up to three times). The sea and the foam
turn on different frames, so they never add up.

Scrolling will not fit in there: moving the whole beach by a character
means writing some 760 characters, 7-8,000 cycles. It will have to be
spread over several frames, or the game moved to the main loop.

## 3.13 World coordinates

Kim's position is kept in world coordinates (x 0-511, y 0-255), and the
sprites are placed through a camera: screen x = world x − `cam_x` + 24. On
this fixed screen `cam_x` stays 0; scrolling along the beach will move it,
without touching the game logic.
