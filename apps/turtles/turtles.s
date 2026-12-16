; ---------------------------------------------------------------------------
; turtles.s - Defender of the Turtles, a game for the Commodore 64 (PAL)
;
; Kim watches over the sea turtles that come up a black sand beach at night
; to lay their eggs, and keeps crabs, vultures and the jaguar away from the
; nests until dawn. The design is in docs/turtles.md.
;
; Step 1: the beach and Kim. A fixed screen: the jungle at the top, the sand,
; the shore and the sea at the bottom, in multicolour characters. Kim walks
; in 8 directions. The night turns into dawn in four steps, by changing a few
; colour registers and the colour RAM of the jungle and the sea.
; Step 2: turtles and nests. Four turtles a night come out of the sea, one
; at a time, crawl up the beach leaving their tracks, dig, lay 6 eggs and go
; back. The turtles are characters too: a block of 3 x 3 that moves 2 pixels
; at a time. The status line counts the eggs (x 10) and the nests.
; Step 3: the small crab. Up to two at a time (sprites 2 and 3) come out of
; the sea from night to first light, run to a nest, take an egg in 1 s and
; carry it slowly to the sea. Kim shoos them with the button: a crab within
; reach runs back to the sea, and drops the egg, which goes back to its nest.
; Step 4: the rules. Instead of lives, 3 turtles in the status line (up to
; 5): a nest emptied by the crabs costs one, and the game is over when none
; is left. A night ends at the end of dawn: the eggs still in the nests go to
; the score, every BONUS_EGGS eggs saved give a turtle back, and the next night has
; one nest more and quicker crabs. A crab's pinch slows Kim down for 1 s.
; Step 5: Kim redrawn. 21 rows, a face, black shorts; 4 walking frames in
; every direction (her ponytail swings with them, seen from the back and the
; side) and 2 for shooing, the arms waving low and high. The screen, the
; charset and the sprites move to the VIC-II's bank 1 ($4000-$7FFF), where
; there is room for all the frames.
; Step 6: the vulture. From first light, one at a time: its shadow (sprite
; 5) glides over the sand to a nest, then the vulture (sprite 4) dives on it,
; lands and eats an egg every 1.5 s. Shooed while diving, it flies away; on
; the nest it takes two shoos: at the first it hops off and comes back. The
; eggs it eats are gone; a nest it empties costs a turtle.
; Step 7: brighter. The screen has three bands of colours: raster interrupts
; change $D021-$D023 between the jungle (leaves and flowers), the beach and
; the sea (water with waves). The palette is lighter. The vulture is brown,
; with a see-through shadow; high in the sky it is small and its shadow big.
; The sand is light grey at night, golden by day, and the sea moves.
; Step 8: music and sound. Flappy's SID player (sound.s) plays a calm night
; theme, a calypso from first light, and short tunes for "get ready", "the
; sun is up" and "game over"; voice 3 gives way to the effects: the shoo, an
; egg taken and given back, a new nest, the vulture's cry, a pinch, a nest
; lost. M switches the music off and on.
; Step 9: scrolling. The beach grows with the nights: one screen on the
; first, two on the second, three from the third. The screen is a window on
; the map that follows Kim: the VIC-II scrolls it pixel by pixel ($D016, 38
; columns); every 8 pixels the main loop has copied the next window into a
; second screen, and the interrupt shows that one instead ($D018). Turtles,
; crabs and the vulture go on living out of sight.
;
; Step 10: the radar. The whole beach in 12 multicolour characters of the
; status line, drawn one frame in four into a second set and then shown:
; nests in yellow, crabs and the vulture in red, Kim and the window in
; white. The light step is a small picture instead of its name.
;
; Step 11: the enemies that were missing. The medium crab (from night 2):
; red and slower, it eats on the spot and takes 4 shoos. The jaguar (once
; a night from night 3): out of the jungle, it digs a nest out in 4 s; two
; shoos send it back, but too close it knocks Kim down for 3 s. The vulture
; pecks Kim from in front and pushes her when it lands next to her.
;
; Step 13: the pace. Each light step has a character (night: build-up,
; pre-dawn: the peak, first light: a breath, dawn: the vultures' finale),
; each night a row of numbers in pacing.
;
; Step 14: Kim's movement. She sets off slowly, walks, and runs after half a
; second the same way (speeds in quarters of a pixel); a shooed crab
; tumbles away from her.
;
; Step 15: who meets whom. Kim stops at crabs; crabs walk around turtles
; and each other, turtles push them; the jaguar scares crabs and vultures;
; a vulture waits while a crab is at its nest.
;
; Step 16: warnings. Bubbles in the foam before a crab, the jaguar's eyes in
; the jungle before it comes, a nest under attack blinking.
;
; Step 17: lighter. The radar in two halves, a new screen's turtles drawn
; after line 58, turtles' x in pixels kept: the worst frame from 71 % to
; 54 % of the CPU, the game unchanged.
;
; Step 18: the music follows the game. Drums when two enemies or more are
; on the beach, the jaguar's bass, a rush at the end of dawn, a chord after
; Kim's yell (layers: see sound.s).
;
; Step 24: the vulture redrawn (seen from above in flight, with the long
; fingers of its wings; a landing frame) and its shadow its own outline,
; smaller when it is high; harder to chase off: VULT_HITS shoos (diving it
; pulls up), the first egg EAT_FIRST after it lands, and chased off it
; comes back once to the same nest.
;
; Step 23: the 5th night's beach 160 columns wide (four screens: the map
; 163 columns, up to $CFEB), and a turtle back only every 60 eggs saved.
;
; Step 22: the yell's charge as a battery in the status line (multicolour,
; 3 bars: an egg taken back from a small crab each; full and green: ready).
;
; Step 20: the radar shows the nests in danger, not the enemies: red while
; an enemy is on its way to a nest, blinking while it eats there or a crab
; carries one of its eggs off.
;
; Step 19: dawn's reward. The hatchlings run from the nests saved to the
; sea; then the night's points, line by line: eggs saved x 10, eggs taken
; back x 5, 100 without a nest lost; the best score at game over.
;
; Step 12: Kim's yell. Fire held, the stick left-right-left-right: she
; stops and yells "non si fa!" (a 4-bit sample through $D418, one an NMI of
; CIA 2), the beach flashes, then the enemies stand still for 10 s.
;
; Controls
;   joystick in port 2, or W A S D      walk
;   fire, or space                      shoo; start, go on
;   N                                   next light step (for testing)
;   M                                   music off / on
;   J                                   the jaguar, now (for testing)
;   run/stop                            back to BASIC
;
; Structure
;   - Four raster interrupts per frame replace the KERNAL IRQ. At line 250,
;     below the screen, the background turns black for the status line at
;     the top, then the controls are read, Kim and the camera move; then,
;     with interrupts on again (so that the colour changes below happen on
;     time), the turtles, the crabs, the vulture, the clock, the sprites.
;     At line 58, the last line of the status line, the colours of the
;     jungle; at line 90 those of the beach; at line 218 those of the sea.
;   - The main loop only redraws the colours when the light step changes,
;     and the counters of the status line when they change. It also does
;     the slow work between two phases of the game (phase): the messages,
;     a new night, a new game. The interrupt asks for it through event
;     (the night is over, the game is over) and advance (a message is done).
;
; The beach is also kept in a map in RAM (MAP), the same 40 x 25 characters
; as the screen without the turtles: a turtle is erased by copying the map
; back over her block. Tracks and nests are written into the map.
;
; Positions are kept in world coordinates (x 0-1023, y 0-255) and turned
; into screen coordinates through the camera (cam_x), the world x of the
; window's left edge.
;
; Kim is two sprites. Sprite 1 is the multicolour body: the shirt in its own
; colour, skin and shorts in $D025, hair and belt in $D026 (black). Sprite 0,
; hires and on top, adds the light blue shoes.
;
; Build: make turtles  ->  build/turtles.prg   (then RUN in BASIC)
; ---------------------------------------------------------------------------

        .setcpu "6502"
        .macpack cbm            ; scrcode: ASCII -> screen codes

        .import __HIDATA_LOAD__, __HIDATA_RUN__, __HIDATA_SIZE__
        .import __RODATA_RUN__, __RODATA_SIZE__
        .import __BSS_RUN__, __BSS_SIZE__

; --- hardware ---------------------------------------------------------------

SCREEN  = $4000                 ; in the VIC-II's bank 1, see below
SCREEN2 = $4400                 ; the second screen, for the coarse scroll
COLORRAM = $D800
SPRPTR  = SCREEN + $3F8         ; sprite pointers: data address / 64
SPRPTR2 = SCREEN2 + $3F8        ; (both screens have them)

SPR0_X  = $D000
SPR0_Y  = $D001
SPR1_X  = $D002
SPR1_Y  = $D003
SPR_XMSB = $D010                ; bit 8 of the X coordinates
SPR_ENABLE = $D015
SPR_YEXP = $D017
SPR_PRIO = $D01B                ; 1 = behind the characters
SPR_MC  = $D01C                 ; 1 = multicolour
SPR_XEXP = $D01D
SPR_MC0 = $D025                 ; colour of the %01 pixels (all sprites)
SPR_MC1 = $D026                 ; colour of the %11 pixels (all sprites)
SPR0_COL = $D027
SPR1_COL = $D028
SPR2_COL = $D029                ; the crabs: sprites 2 and 3
SPR3_COL = $D02A
SPR4_COL = $D02B                ; the vulture
SPR5_COL = $D02C                ; its shadow
SPR6_COL = $D02D                ; the jaguar: sprites 6 and 7
SPR7_COL = $D02E

VIC_CTRL1 = $D011               ; bit 7 = raster line bit 8
VIC_RASTER = $D012
VIC_CTRL2 = $D016               ; bit 3 40 columns, bit 4 multicolour
VIC_MEMORY = $D018              ; screen and charset addresses
VIC_IRQFLAG = $D019
VIC_IRQMASK = $D01A
VIC_BORDER = $D020
VIC_BACKGROUND = $D021          ; character pixels %00
VIC_BGCOL1 = $D022              ; multicolour character pixels %01
VIC_BGCOL2 = $D023              ; multicolour character pixels %10

SID     = $D400

CIA1_PRA = $DC00                ; keyboard columns (out) / joystick 2 (in)
CIA1_PRB = $DC01                ; keyboard rows (in)
CIA1_DDRA = $DC02
CIA1_DDRB = $DC03
CIA1_ICR  = $DC0D

CPU_PORT = $01                  ; $37 normal, $33 = character ROM at $D000
CHARROM = $D000

IRQ_VECTOR = $0314              ; KERNAL IRQ vector (RAM)
IRQ_EXIT   = $EA81              ; KERNAL: pull Y, X, A and RTI
K_IOINIT   = $FF84
K_RESTOR   = $FF8A
K_CINT     = $FF81

; colours
C_BLACK = 0
C_WHITE = 1
C_RED   = 2
C_CYAN  = 3
C_GREEN = 5
C_YELLOW = 7
C_ORANGE = 8
C_BROWN = 9
C_DKGREY = 11
C_LTRED = 10
C_LTBLUE = 14

; Free zero page: $FB-$FE for the main loop, $22-$25 for the interrupt
; ($22-$29 are BASIC's temporary pointers, unused while the game runs).
ptr     = $FB
cptr    = $FD                   ; main loop: colour RAM
iptr    = $22                   ; a turtle's block on the screen
mptr    = $24                   ; ... and in the map
src     = $26                   ; main loop: a message, a row of the map

; Memory for the VIC-II: bank 1, $4000-$7FFF (CIA2 port A, bits 0-1 = %10).
; Bank 0 has the character ROM where the VIC would look at $1000-$1FFF and
; the program in the rest; bank 1 is all ours: room for the sprite frames.
VIC_BANK = $4000
CIA2_PRA = $DD00                ; bits 0-1: the VIC bank, inverted
CIA2_TALO = $DD04               ; timer A: Kim's voice, one sample an NMI
CIA2_TAHI = $DD05
CIA2_ICR = $DD0D
CIA2_CRA = $DD0E
NMI_VECTOR = $0318              ; the KERNAL's NMI jumps through it
SPRDATA = $5000                 ; the sprite frames, copied here at start
SPRBASE = (SPRDATA - VIC_BANK) / 64 ; pointer of the first frame
CHARSET = $4800                 ; our charset: 64 ROM characters, then ours
MAP     = $C000                 ; the beach without the turtles: 25 rows of
                                ; MAPW (4075 bytes; the CPU only)
MAPW    = 163                   ; the map's row: the beach's columns + 1, and
                                ; 25 rows must end before the I/O at $D000
        .assert MAP + 25 * MAPW <= $D000, error, "the map runs into the I/O"
NROMCHARS = 64
MEMSETUP = (((SCREEN - VIC_BANK) / $400) << 4) | (((CHARSET - VIC_BANK) / $800) << 1)
MEMSETUP2 = (((SCREEN2 - VIC_BANK) / $400) << 4) | (((CHARSET - VIC_BANK) / $800) << 1)

; --- the screen ---------------------------------------------------------------

; what each of the 25 rows holds
K_HUD    = 0                    ; the status line: text on black
K_JUNGLE = 1
K_EDGE   = 2                    ; the bottom of the jungle over the sand
K_SAND   = 3
K_FOAM   = 4                    ; the shore
K_SEA    = 5                    ; K_FOAM and K_SEA must stay the last two

HUD_END_LINE = 58               ; row 0 is raster lines 51-58
BEACH_LINE = 90                 ; the last line of row 4 (83-90): the edge of
                                ; the jungle, empty there
SEA_LINE = 218                  ; the last line of row 20 (211-218): the
                                ; shore, without %00 and %01 pixels there
EGGS_COL = 6                    ; the eggs, 3 digits (x 10)
NESTS_COL = 16                  ; the nests, 1 digit
LIVES_COL = 18                  ; the turtles left, up to LIVES_MAX
RADAR_COL = 24                  ; the radar: RADAR_W characters
SKY_COL = 37                    ; the light step: 2 characters (CH_SKY)
YELL_COL = 36                   ; Kim's yell: a battery charging (CH_BATTERY)

; The radar: the whole beach in RADAR_W multicolour characters of the status
; line, RADAR_PX pixels wide and 8 high. Two sets of characters after ours:
; draw_radar draws into the one not shown, the interrupt then shows it.
RADAR_W = 12
RADAR_PX = RADAR_W * 4
CH_RADAR = NROMCHARS + NOURCHARS
RADAR_CHARS = CHARSET + CH_RADAR * 8
RADAR_BYTES = RADAR_W * 8       ; one set: 96 bytes
.assert CH_RADAR + 2 * RADAR_W <= 256, error, "no room for the radar's characters"

; Kim's limits, in world coordinates of her top left corner (x: from 0 to
; x_max, which depends on the beach)
Y_MIN   = 30                    ; her head may cover the edge of the jungle
Y_MAX   = 148                   ; her feet may reach the foam
CAM_KIM = 140                   ; the camera keeps Kim this far from its left
WINDOW  = 305                   ; pixels of the beach in the 38 column window
KIM_Y0  = 90

STEP_FRAMES = 1500              ; 30 s per light step (step 1: to see them)
NSTEPS  = 4                     ; night, pre-dawn, first light, dawn

; turtles
NTURTLES = 4                    ; on the beach at the same time, at most
NESTS_MAX = 8                   ; turtles (and nests) in a night, at most
NLANES  = 32                    ; columns where a turtle can come up: 8 a
                                ; screen, nlanes of them tonight
EGGS_NEST = 6
T_NONE  = 0                     ; in the sea
T_UP    = 1                     ; crawling up the beach
T_DIG   = 2
T_LAY   = 3
T_DOWN  = 4                     ; back to the sea
MOVE_FRAMES = 8                 ; 2 pixels every 8 frames: 12.5 pixels/s (each
                                ; turtle on its own frame of the 8: slot_frame)
DIG_FRAMES = 150                ; 3 s
LAY_FRAMES = 200                ; 4 s
SPAWN_FIRST = 100               ; the first turtle after 2 s ...
SPAWN_FRAMES = 400              ; ... then one every 8 s
T_START_Y = 17*8                ; her block starts on rows 17-19, above the shore
TARGET_ROW = 6                  ; she stops with her block at row 6-13

; crabs
NCRABS  = 2                     ; on the beach at the same time
C_NONE  = 0                     ; in the sea
C_GO    = 1                     ; running to a nest
C_GRAB  = 2                     ; taking an egg
C_CARRY = 3                     ; carrying it to the sea
C_FLEE  = 4                     ; shooed: running to the sea
; (the crabs' pace, night by night and light step by light step: pacing)

; pacing's columns (the table is with the other tables, below)
P_WIDTH  = 0                    ; the beach, in columns (at most MAPW - 1)
P_LANES  = 1                    ; turtles' lanes: width / 5
P_MASK   = 2                    ; the next power of 2, - 1 (for rand)
P_TURTLE = 3                    ; a turtle every n * 4 frames
P_CRAB0  = 4                    ; night: a crab every n frames, ...
P_CMAX0  = 5                    ; ... at most n on the beach
P_CRAB1  = 6                    ; pre-dawn: the same
P_CMAX1  = 7
P_VULT3  = 8                    ; dawn: a vulture every n * 4 frames
P_FLAGS  = 9                    ; PF_MEDIUM: every other crab is medium,
PF_MEDIUM = 1                   ; PF_JAGUAR: a jaguar at pre-dawn
PF_JAGUAR = 2
PACE_SIZE = 10
NPACE = 5
GRAB_FRAMES = 30                ; 0.6 s to take an egg
CRAB_Y0 = 154                   ; it comes out of the foam
CRAB_GONE_Y = 158               ; ... and goes back into it
CRAB_LAST_STEP = 1              ; crabs come up to pre-dawn; from first light
                                ; those on the beach go back to the sea
SHOO_FRAMES = 12                ; Kim's arms stay up
SHOO_REACH = 20                 ; pixels between Kim and a crab or the vulture,
                                ; in x and in y
PINCH_X = 10                    ; a crab this close to Kim's feet pinches
PINCH_Y = 8
PINCH_FRAMES = 100              ; 2 s at half speed

; Kim's speed, in quarters of a pixel a frame (kim_speed, by run_frames:
; how long she has gone the same way): she sets off slowly, walks, and
; after half a second runs. Turning back starts her again from slow.
SPEED_START = 2                 ; the first 4 frames: half a pixel a frame
SPEED_WALK = 4                  ; then a pixel a frame
SPEED_RUN = 5                   ; from RUN_FRAMES: a pixel and a quarter
START_FRAMES = 4
RUN_FRAMES = 25
BUBBLE_FRAMES = 50              ; bubbles in the foam 1 s before a crab
JAG_EYES_FRAMES = 100           ; the jaguar's eyes in the jungle 2 s before it
J_EYES  = 6                     ; (its state meanwhile: not on the beach yet)
D_SAFE  = 0                     ; a nest on the radar: yellow
D_WANTED = 1                    ; an enemy on its way to it: red
D_EATEN = 2                     ; being eaten, or an egg carried off: blinking
NEST_BLINK = 15                 ; a nest under attack: its eggs on and off,
                                ; every 16 frames
TENSE_COUNT = 2                 ; enemies on the beach (a crab, the vulture
                                ; coming down or eating, the jaguar) for the
                                ; tense drums
RUSH_CLOCK = STEP_FRAMES - 500  ; the last 10 s of dawn: the music quicker
MUS_SURPRISE = 20               ; after the yell: the chord, then the song
FEAR_X = 56                     ; the jaguar this close (middles) scares the
FEAR_Y = 40                     ; crabs back to the sea, and the vulture away
CRAB_GAP = 12                   ; two crabs no closer than this in x (when
                                ; within 8 in y): the second steps aside
KICK_FRAMES = 6                 ; a shooed crab tumbles away from Kim, 2
                                ; pixels a frame: 12 pixels
PECK_X = 26                     ; Kim this close in front of an eating
PECK_Y = 14                     ; vulture (on its left): it pecks her
PECK_FRAMES = 150               ; 3 s at half speed, and no shooing
LAND_X = 24                     ; the vulture lands this close to Kim: it
LAND_Y = 20                     ; pushes her away
LAND_FRAMES = 75                ; 1.5 s at half speed
PUSH_FRAMES = 8                 ; 2 pixels a frame: 16 pixels

; the vulture (one at a time)
V_NONE  = 0                     ; up in the sky
V_SHADOW = 1                    ; its shadow glides to a nest
V_DIVE  = 2                     ; it dives on the nest
V_EAT   = 3                     ; on the nest, eating
V_FLEE  = 4                     ; flying away
V_HOP   = 5                     ; shooed once on the nest: hops off, comes back
HOP_FRAMES = 40                 ; the hop: 12 frames up, a pause, 12 down
HOP_UP  = 12                    ; pixels
VULT_FIRST_STEP = 2             ; from first light
VULT_FRAMES = 250               ; first light: 5 s between two vultures,
VULT_PASS_FRAMES = 150          ; 3 s between two passing shadows (the first
VULT_PASS_CLOCK = 3             ; 15 s: clock+1 below 3, 768 frames)
VULT_SHADOW_FROM = 96           ; the shadow starts this far from the nest
VULT_DIVE = 64                  ; it dives from this high
EAT_FRAMES = 60                 ; 1.2 s an egg
EAT_FIRST = 25                  ; the first, 0.5 s after it lands (or hops back)
VULT_HIGH = 32                  ; higher than this above its nest: its shadow
                                ; is the small one
VULT_LAND = 12                  ; the last pixels of the dive: wings up, legs out
VULT_HITS = 3                   ; shoos to chase it off: diving it pulls up,
                                ; on the nest it hops off, the 3rd time it goes
VULT_PULL = 24                  ; diving, shooed: it pulls up this much
VULT_BACK_FRAMES = 100          ; chased off, it comes back to the same nest
                                ; 2 s after it is gone (once)
VULT_BIT = %00010000            ; sprite 4
SHADOW_BIT = %00100000          ; sprite 5
JAG_BITS = %11000000            ; sprites 6 and 7

                                ; every other crab can be a medium one (pacing):
MCRAB_HITS = 4                  ; big and hard, it takes 4 shoos
                                ; at each of the first 3 it tumbles away
MEAT_FRAMES = 75                ; and it eats on the spot: an egg every 1.5 s

J_NONE  = 0                     ; in the jungle
J_COME  = 1                     ; walking to a nest
J_DIG   = 2                     ; digging it out
J_BACK  = 3                     ; shooed once: backs off, then comes again
J_FLEE  = 4                     ; shooed twice, or the nest is empty: back
J_DONE  = 5                     ; into the jungle, for the rest of the night
JAG_STEP = 1                    ; a jaguar a night (pacing), at pre-dawn
JAG_WAIT = 150                  ; 3-13 s into pre-dawn
JAG_Y0 = 12                     ; it comes out of the jungle
JAG_DIG_FRAMES = 33             ; an egg every 0.66 s: a nest in 4 s
JAG_BACK_FRAMES = 40
JAG_HITS = 2                    ; shoos to send it away
JAG_SHOO_X = 32                 ; Kim's shoo reaches it this far (middles) ...
JAG_SHOO_Y = 20
JAG_HIT_X = 18                  ; ... but closer than this it knocks her down
JAG_HIT_Y = 12
KNOCK_FRAMES = 150              ; 3 s on the sand
KNOCK_GUARD = 50                ; then 1 s before it can again

; Kim's yell, "non si fa!": fire held, the stick left, right, left, right
; (or right first), each change within YELL_WINDOW frames of the last. One
; a night; YELL_EGGS eggs taken back from crabs give it back.
YELL_WINDOW = 25
YELL_FRAMES = 60                ; 1.2 s: Kim stops, the beach flashes, her
                                ; voice (0.8 s); the rest of the game waits
FREEZE_FRAMES = 500             ; then 10 s: the enemies stand still; touched,
                                ; they go as if shooed
YELL_EGGS = 3
VOICE_TIMER = 985248 / VOICE_RATE - 1   ; CIA 2 timer A: PAL cycles a sample

; the game
LIVES0  = 3                     ; turtles in the status line at the start
LIVES_MAX = 5
BONUS_EGGS = 60                 ; eggs saved for a turtle more
BORDER_FLASH = 25               ; frames of red border when a nest is lost
P_PLAY  = 0                     ; phase: the game runs
P_INTRO = 1                     ; "night 1, get ready"
P_NIGHTEND = 2                  ; "the sun is up"
P_OVER  = 3                     ; "game over"
P_FROZEN = 4                    ; waiting for the main loop
EV_NIGHT_END = 1                ; event: for the main loop
EV_GAME_OVER = 2
INTRO_FRAMES = 150              ; the messages: 3 s, ...
NIGHTEND_FRAMES = 250           ; ... 5 s (fire goes on sooner)
LOCK_FRAMES = 25                ; fire is ignored for 0.5 s at first
MSG_ROW0 = 6                    ; messages use rows 6-10
MSG_ROW1 = 10
MSG_EOL = $FE                   ; in a message: end of a line,
MSG_END = $FF                   ; end of the message,
F_NIGHT = $F0                   ; the night,
F_SAVED = $F1                   ; the eggs saved x 10,
F_SCORE = $F2                   ; the score
F_EGGS  = $F3                   ; the eggs saved tonight
F_EGGPTS = $F4                  ; ... x 10: their points
F_BACK  = $F5                   ; the eggs taken back from crabs tonight
F_BACKPTS = $F6                 ; ... x 5
F_NPTS  = $F7                   ; tonight's points
F_BEST  = $F8                   ; the best score

P_HATCH = 5                     ; phase: the hatchlings run to the sea
HATCH_FRAMES = 250              ; ... 5 s (fire goes on sooner)
TALLY_FRAMES = 250              ; the night's points, line by line, 5 s
TALLY_GAP = 20                  ; frames between two lines
NHATCH = 6                      ; groups of hatchlings: sprites 2-7
HATCH_GAP = 12                  ; frames between two groups setting off
HATCH_SEA = 160                 ; where they reach the water (y)
PTS_EGG = 10                    ; an egg saved
PTS_BACK = 5                    ; an egg taken back from a crab
PTS_CLEAN = 100                 ; a night without a nest lost

; --- program ---------------------------------------------------------------------

        .segment "CODE"

start:
        lda #$36                ; BASIC's ROM off: RAM at $A000-$BFFF
        sta CPU_PORT
        jsr copy_hidata         ; graphics and music to $8000, first of all
        lda #P_FROZEN
        sta phase
        lda #0
        sta quit
        sta nprev
        sta fprev
        sta cam_x
        sta cam_x+1
        sta event
        sta advance
        sta border_timer
        sta busy
        sta v_state             ; no vulture ...
        ldx #NCRABS-1           ; ... and no crab yet for update_sprites
@nc:    sta c_state,x
        dex
        bpl @nc

        jsr sound_init
        lda #1
        sta music_on
        lda #$FF
        sta song_req
        lda #0
        sta mprev

        jsr make_charset

        ; keyboard matrix: port A drives the columns, port B reads the rows
        lda #$FF
        sta CIA1_DDRA
        lda #$00
        sta CIA1_DDRB

        ; screen: our charset, multicolour characters, 40 columns
        lda #C_BLACK
        sta VIC_BORDER
        sta VIC_BACKGROUND
        lda CIA2_PRA            ; the VIC to bank 1 (DDR bits 0-1 are outputs
        and #%11111100          ; from the KERNAL already)
        ora #%00000010
        sta CIA2_PRA
        lda #MEMSETUP
        sta VIC_MEMORY
        lda #$18
        sta VIC_CTRL2

        ; the sprite frames
        lda #<sprite_frames
        sta ptr
        lda #>sprite_frames
        sta ptr+1
        lda #<SPRDATA
        sta mptr
        lda #>SPRDATA
        sta mptr+1
        ldx #(NFRAMES*64 + 255) / 256
        ldy #0
@copy:  lda (ptr),y
        sta (mptr),y
        iny
        bne @copy
        inc ptr+1
        inc mptr+1
        dex
        bne @copy
        .assert SPRDATA + NFRAMES*64 <= $6900, error, "the sprites run into the variables (turtles.cfg)"

        ; Kim: sprite 1 the body (multicolour), sprite 0 the shoes (hires, on
        ; top: a lower sprite number wins). The crabs: sprites 2 and 3,
        ; multicolour, behind Kim.
        jsr sprites_play
        lda #C_LTRED            ; skin and shorts
        sta SPR_MC0
        lda #C_BLACK            ; hair, belt
        sta SPR_MC1
        lda #C_GREEN            ; the shirt
        sta SPR1_COL
        lda #C_LTBLUE           ; the shoes
        sta SPR0_COL
        jsr new_game            ; the beach, Kim, "night 1"
        jsr update_sprites

        ; take over the IRQ: raster interrupts only, no CIA timer
        ; (the KERNAL keyboard scan would also fight us for CIA1 port A)
        sei
        lda #$7F
        sta CIA1_ICR            ; CIA1 interrupts off
        lda CIA1_ICR            ; acknowledge a pending one
        lda #<irq
        sta IRQ_VECTOR
        lda #>irq
        sta IRQ_VECTOR+1
        lda #$1B                ; screen on, 25 rows, raster bit 8 = 0
        sta VIC_CTRL1
        lda #250
        sta VIC_RASTER
        lda #$FF
        sta VIC_IRQFLAG
        lda #$01
        sta VIC_IRQMASK         ; raster interrupt on
        cli

; The interrupts do the work: here we redraw the colours when the light step
; changes, the counters when they change, and go from one phase to the next.
main:
        lda quit
        beq @play
        jmp leave
@play:  jsr prepare_back
        lda hud_dirty
        beq @light
        lda #0
        sta hud_dirty
        jsr print_counts
@light: lda step
        cmp step_shown
        beq @event
        sta step_shown
        jsr set_colours
        lda step                ; first light: the day's music
        cmp #VULT_FIRST_STEP
        bne @event
        lda phase
        bne @event
        lda #SONG_DAY
        sta song_req
@event: lda phase               ; the night's points, line by line
        cmp #P_NIGHTEND
        bne @ev
        jsr tally_tick
@ev:    lda event
        beq @adv
        ldx #0
        stx event
        cmp #EV_NIGHT_END
        bne @over
        jsr end_night
        jmp main
@over:  jsr game_over
        jmp main
@adv:   lda advance             ; a message is done: its phase
        beq main
        ldx #0
        stx advance
        cmp #P_INTRO
        bne @a2
        jsr clear_msg           ; play
        lda #SONG_NIGHT
        sta song_req
        lda #P_PLAY
        sta phase
        jmp main
@a2:    cmp #P_HATCH
        bne @a2b
        jsr start_tally         ; the hatchlings are in the sea: the points
        jmp main
@a2b:   cmp #P_NIGHTEND
        bne @a3
        jsr start_night
        jmp main
@a3:    jsr new_game            ; P_OVER
        jmp main

; --- the game ---------------------------------------------------------------------

; The enemies' sprites as the game wants them (at start, and every night:
; the hatchlings change them).
sprites_play:
        lda #%11011110          ; the vulture and the jaguar too; the
        sta SPR_MC              ; vulture's shadow is hires
        lda #C_YELLOW           ; the jaguar's coat
        sta SPR6_COL
        sta SPR7_COL
        lda #C_ORANGE
        sta SPR2_COL
        sta SPR3_COL
        lda #C_BROWN            ; the vulture's feathers
        sta SPR4_COL
        lda #C_DKGREY           ; its shadow
        sta SPR5_COL
        lda #JAG_BITS           ; the jaguar: behind the jungle's leaves (it
        sta SPR_PRIO            ; comes out of them), twice as high
        sta SPR_YEXP
        lda #0
        sta SPR_XEXP
        rts

; A new game: 3 turtles, score 0, then the first night.
new_game:
        lda #LIVES0
        sta lives
        lda #0
        sta score
        sta score+1
        sta bank
        sta night
        ; and on into start_night

; A new night: a clean beach, as wide as the night says, Kim in the
; middle, no turtles, no crabs; one nest more than the night before (at
; most NESTS_MAX) and quicker crabs.
; Then "night n, get ready". The interrupt only moves things in P_PLAY, so
; nothing moves until the message is gone.
start_night:
        jsr sprites_play
        lda #P_FROZEN
        sta phase
        inc night
        lda #0
        sta step
        sta clock
        sta clock+1
        sta walk
        sta nests
        sta eggs
        sta spawned
        sta shoo_timer
        sta pinch_timer
        sta arm_timer
        sta push_timer
        sta down_timer
        sta down_guard
        sta crab_kind
        sta j_state             ; (J_NONE = 0)
        sta jag_force
        sta night_back
        sta h_count
        sta rescued
        sta g_count
        sta g_last
        sta freeze_timer
        sta freeze_timer+1
        sta frozen
        sta yell_timer
        jsr stop_voice          ; (in case)
        lda #1                  ; a yell for the night
        sta yells
        lda #0
        jsr rand                ; the jaguar: JAG_WAIT + 0-510 frames into
        sta j_timer             ; pre-dawn
        lda #0
        sta j_timer+1
        asl j_timer
        rol j_timer+1
        lda j_timer
        clc
        adc #<JAG_WAIT
        sta j_timer
        lda j_timer+1
        adc #>JAG_WAIT
        sta j_timer+1
        lda #0
        ldx #NTURTLES-1
@nt:    sta t_state,x           ; (T_NONE = 0)
        dex
        bpl @nt
        ldx #NLANES-1
@nl:    sta lane_used,x
        dex
        bpl @nl
        ldx #NCRABS-1
@nc:    sta c_state,x           ; (C_NONE = 0)
        sta c_wait,x
        dex
        bpl @nc
        sta v_state             ; (V_NONE = 0)
        ldx #NESTS_MAX-1
@nn:    sta n_lost,x
        sta n_blink,x
        dex
        bpl @nn
        lda #<SPAWN_FIRST
        sta spawn_timer
        lda #>SPAWN_FIRST
        sta spawn_timer+1
        jsr beach_size          ; the beach, Kim in its middle, the camera
        jsr radar_scale
        lda #KIM_Y0
        sta kim_y
        lda #F_DOWN
        sta facing
        lda night               ; nests tonight: 3 + night, at most NESTS_MAX
        clc
        adc #3
        cmp #NESTS_MAX+1
        bcc @n
        lda #NESTS_MAX
@n:     sta tonight
        lda pace+P_CRAB0        ; crabs: the night's pace (pacing)
        sta crab_period
        sta crab_timer
        lda pace+P_CMAX0
        sta crab_max
        lda #<VULT_FRAMES
        sta vult_timer
        lda #>VULT_FRAMES
        sta vult_timer+1
        lda #0
        sta v_back

        jsr draw_scene
        jsr draw_hud
        jsr print_counts
        lda #SONG_INTRO
        sta song_req
        lda #0
        sta step_shown
        jsr set_colours         ; before the message: it sets the colour RAM
        lda #<msg_intro
        ldy #>msg_intro
        jsr print_msg
        lda #INTRO_FRAMES
        sta phase_timer
        lda #LOCK_FRAMES
        sta lock
        lda #P_INTRO            ; the last: now the interrupt may go on
        sta phase
        rts

; The night is over (the interrupt has frozen the game): the eggs in the
; nests go to the score, every BONUS_EGGS saved give a turtle back.
end_night:
        lda #0                  ; tonight's points: eggs saved x 10 ...
        sta npts+1
        lda eggs
        sta npts
        jsr npts_x10
        lda night_back          ; ... + eggs taken back x 5 ...
        sta mtmp
        asl
        asl
        clc
        adc mtmp
        clc
        adc npts
        sta npts
        bcc @nl
        inc npts+1
@nl:    lda #0                  ; ... + 100 with no nest lost
        sta clean
        ldx nests
        beq @cl
@lost:  dex
        lda n_lost,x
        bne @dirty
        txa
        bne @lost
@cl:    inc clean
        lda npts
        clc
        adc #PTS_CLEAN
        sta npts
        bcc @dirty
        inc npts+1
@dirty: lda score               ; into the score, and the best
        clc
        adc npts
        sta score
        lda score+1
        adc npts+1
        sta score+1
        jsr keep_best
        lda bank                ; every BONUS_EGGS eggs saved, a turtle back
        clc
        adc eggs
        sta bank
@b:     lda bank
        cmp #BONUS_EGGS
        bcc @nb
        sbc #BONUS_EGGS
        sta bank
        lda lives
        cmp #LIVES_MAX
        bcs @b
        inc lives
        jmp @b
@nb:    jsr print_counts
        ldx #NCRABS-1           ; the beach is the hatchlings' now
        lda #0
@ce:    sta c_state,x
        sta c_wait,x
        dex
        bpl @ce
        sta v_state
        sta j_state
        lda #SONG_SUNUP
        sta song_req
        jsr start_hatch
        lda #HATCH_FRAMES
        sta phase_timer
        lda #LOCK_FRAMES
        sta lock
        lda #P_HATCH
        sta phase
        rts

; A = a field (F_SCORE ... F_BEST): its value in A (low), X (high).
field_value:
        cmp #F_SCORE
        bne @1
        lda score
        ldx score+1
        rts
@1:     cmp #F_EGGS
        bne @2
        lda eggs
        ldx #0
        rts
@2:     cmp #F_EGGPTS
        bne @3
        lda npts                ; (x 10 through npts, kept)
        pha
        lda npts+1
        pha
        lda eggs
        sta npts
        lda #0
        sta npts+1
        jsr npts_x10
        lda npts
        sta num
        lda npts+1
        sta num+1
        pla
        sta npts+1
        pla
        sta npts
        lda num
        ldx num+1
        rts
@3:     cmp #F_BACK
        bne @4
        lda night_back
        ldx #0
        rts
@4:     cmp #F_BACKPTS
        bne @5
        lda night_back          ; x 5
        asl
        asl
        clc
        adc night_back
        ldx #0
        rts
@5:     cmp #F_NPTS
        bne @6
        lda npts
        ldx npts+1
        rts
@6:     lda best                ; F_BEST
        ldx best+1
        rts

; npts = npts x 10 (x 8 + x 2)
npts_x10:
        asl npts
        rol npts+1
        lda npts
        sta mtmp
        lda npts+1
        sta mtmp+1
        asl npts
        rol npts+1
        asl npts
        rol npts+1
        lda npts
        clc
        adc mtmp
        sta npts
        lda npts+1
        adc mtmp+1
        sta npts+1
        rts

; best = score, if it is more
keep_best:
        lda best
        cmp score
        lda best+1
        sbc score+1
        bcs @r
        lda score
        sta best
        lda score+1
        sta best+1
@r:     rts

; After the hatchlings: the night's points, a line every TALLY_GAP frames
; (tally_tick, from the main loop), then the next night.
start_tally:
        lda #0
        sta tally_line
        lda #1
        sta tally_timer
        lda #<TALLY_FRAMES
        sta phase_timer
        lda #LOCK_FRAMES
        sta lock
        lda #P_NIGHTEND
        sta phase
        rts

tally_tick:
        lda tally_timer
        bne @r
        ldx tally_line
        cpx #NTALLY
        bcs @r
        inc tally_line
        lda #TALLY_GAP
        sta tally_timer
        cpx #3                  ; "no nest lost": only if none was
        bne @p
        lda clean
        beq @r
@p:     lda tally_lo,x
        ldy tally_hi,x
        jsr print_msg
        lda #SFX_LAY            ; a little bell a line
        jmp sound_fx
@r:     rts

; No turtles left: "game over" until fire.
game_over:
        jsr keep_best
        jsr print_counts
        lda #SONG_OVER
        sta song_req
        lda #<msg_over
        ldy #>msg_over
        jsr print_msg
        lda #0                  ; no automatic restart
        sta phase_timer
        lda #LOCK_FRAMES
        sta lock
        lda #P_OVER
        sta phase
        rts

; Print the message at A (low), Y (high): lines of row, column, characters,
; MSG_EOL; MSG_END at the end. F_ codes print numbers. White, hires (colour
; RAM below 8), over the sand.
print_msg:
        sta src
        sty src+1
        ldy #0
@line:  lda (src),y
        cmp #MSG_END
        beq @done
        tax                     ; the row
        iny
        lda (src),y             ; the column
        iny
        sty sy
        clc
        adc row_lo,x
        sta ptr
        sta cptr
        lda row_hi,x
        adc #0
        sta cptr+1              ; (the screen shown: scr_hi)
        sec
        sbc #>SCREEN
        clc
        adc scr_hi
        sta ptr+1
        lda cptr+1
        clc
        adc #>(COLORRAM - SCREEN)
        sta cptr+1
        lda #0
        sta pos
@ch:    ldy sy
        lda (src),y
        iny
        sty sy
        cmp #MSG_EOL
        beq @eol
        cmp #F_NIGHT
        bcs @field
        jsr put_char
        jmp @ch
@field: cmp #F_NIGHT
        bne @f1
        lda night
        ldx #0
        jsr put_num
        jmp @ch
@f1:    cmp #F_SAVED
        bne @f2
        lda eggs
        ldx #0
        jsr put_num10
        jmp @ch
@f2:    jsr field_value         ; F_SCORE ... F_BEST
        jsr put_num
        jmp @ch
@eol:   ldy sy
        jmp @line
@done:  rts

; Put character A in the message line, in white (Y kept).
put_char:
        sty sy2
        ldy pos
        sta (ptr),y
        lda #C_WHITE
        sta (cptr),y
        inc pos
        ldy sy2
        rts

; The number A (low), X (high) x 10: its digits and a 0, or 0 alone.
put_num10:
        sta num
        stx num+1
        ora num+1
        php
        lda num
        jsr put_num
        plp
        beq @z
        lda #48
        jsr put_char
@z:     rts

; The number A (low), X (high), without leading zeros.
put_num:
        sta num
        stx num+1
        lda #0
        sta lead
        ldy #0
@d:     ldx #0                  ; how many times pow[y] fits
@s:     lda num
        sec
        sbc pow_lo,y
        sta mtmp
        lda num+1
        sbc pow_hi,y
        bcc @put
        sta num+1
        lda mtmp
        sta num
        inx
        jmp @s
@put:   txa
        ora lead
        beq @skip
        txa
        ora #48
        jsr put_char
        lda #1
        sta lead
@skip:  iny
        cpy #4
        bne @d
        lda num
        ora #48
        jmp put_char

; Remove the "get ready" message: the rows from the map's window, the
; colours of the sand.
clear_msg:
        ldx #MSG_ROW0
@r:     lda map_lo,x
        clc
        adc front_coarse
        sta src
        lda map_hi,x
        adc #0
        sta src+1
        lda row_lo,x
        sta ptr
        sta cptr
        lda row_hi,x
        sec
        sbc #>SCREEN
        clc
        adc scr_hi
        sta ptr+1
        lda row_hi,x
        clc
        adc #>(COLORRAM - SCREEN)
        sta cptr+1
        ldy #39
@c:     lda (src),y
        sta (ptr),y
        lda #8 | C_RED
        sta (cptr),y
        dey
        bpl @c
        inx
        cpx #MSG_ROW1+1
        bne @r
        rts

; Back to BASIC: stop our IRQ, hide Kim, let the KERNAL reset the CIAs, its
; vectors and the screen (CINT also restores $D016 and $D018).
leave:
        sei
        lda #0
        sta VIC_IRQMASK
        sta SPR_ENABLE
        lda #$FF
        sta VIC_IRQFLAG
        lda CIA2_PRA            ; the VIC back to bank 0
        ora #%00000011
        sta CIA2_PRA
        jsr sound_init          ; silence ...
        lda #0
        sta SID_VOL             ; ... and volume 0
        lda #$37                ; BASIC's ROM back
        sta CPU_PORT
        jsr K_IOINIT
        jsr K_RESTOR
        jsr K_CINT
        cli
        rts

; The HIDATA segment (graphics, music) from where the file loaded it, right
; after the program, to $8000 where it runs (see turtles.cfg). The two do
; not overlap: the load image ends below $8000.
copy_hidata:
        lda #<__HIDATA_LOAD__
        sta src
        lda #>__HIDATA_LOAD__
        sta src+1
        lda #<__HIDATA_RUN__
        sta ptr
        lda #>__HIDATA_RUN__
        sta ptr+1
        ldx #>(__HIDATA_SIZE__ + 255)   ; whole pages: a little more is fine
        ldy #0
@copy:  lda (src),y
        sta (ptr),y
        iny
        bne @copy
        inc src+1
        inc ptr+1
        dex
        bne @copy
        lda #<__BSS_RUN__       ; then the variables, all 0: the copy's last
        sta ptr                 ; page runs into them, and nothing else
        lda #>__BSS_RUN__       ; clears them (the radar's set needs it)
        sta ptr+1
        lda #0
        tay
        ldx #>__BSS_SIZE__
        beq @part
@page:  sta (ptr),y
        iny
        bne @page
        inc ptr+1
        dex
        bne @page
@part:  cpy #<__BSS_SIZE__
        beq @done
        sta (ptr),y
        iny
        bne @part
@done:  rts

; Our charset at CHARSET: the first 64 characters of the ROM (uppercase,
; digits, punctuation) for the status line, then the beach.
make_charset:
        sei                     ; no interrupt while the I/O is switched off
        lda CPU_PORT
        pha
        lda #$33                ; character ROM visible at $D000
        sta CPU_PORT
        ldx #0
@rom:   lda CHARROM,x
        sta CHARSET,x
        lda CHARROM+$100,x
        sta CHARSET+$100,x
        inx
        bne @rom
        pla
        sta CPU_PORT
        cli
        ldx #0                  ; ours: 4 pages
@ours:  lda our_chars,x
        sta CHARSET + NROMCHARS*8,x
        lda our_chars+$100,x
        sta CHARSET + NROMCHARS*8 + $100,x
        lda our_chars+$200,x
        sta CHARSET + NROMCHARS*8 + $200,x
        lda our_chars+$300,x
        sta CHARSET + NROMCHARS*8 + $300,x
        inx
        bne @ours
        rts
        .assert NOURCHARS*8 <= $400, error, "make_charset copies 4 pages"

; Fill the map, row by row, with the characters of each kind of row (its
; first beach_cols + 1 columns): every kind has 4 variants, picked at random
; so that the beach does not look tiled. The random sequence starts from the
; same seed, so the beach is always the same. Then the window on the screen.
draw_scene:
        lda #1
        sta seed
        ldx #1                  ; (row 0, the status line, is not in the map)
@row:   ldy row_kind,x
        lda kind_char,y
        sta base
        lda kind_mask,y
        sta mask
        lda map_lo,x
        sta mptr
        lda map_hi,x
        sta mptr+1
        ldy beach_cols
@col:   jsr rand
        and mask
        clc
        adc base
        sta (mptr),y
        dey
        cpy #$FF
        bne @col
        inx
        cpx #25
        bne @row
        lda scr_hi              ; the window: on the screen shown
        ldx front_coarse
        jmp copy_window

; Copy the window of the map from column X onto the screen whose high byte
; is A: rows 1-24, 40 columns (row 0, the status line, is in both screens).
; About 15,000 cycles: the main loop does it.
copy_window:
        sta cw_hi
        stx cw_col
        ldx #1
@row:   lda map_lo,x
        clc
        adc cw_col
        sta src
        lda map_hi,x
        adc #0
        sta src+1
        lda row_lo,x
        sta ptr
        lda row_hi,x
        sec
        sbc #>SCREEN
        clc
        adc cw_hi
        sta ptr+1
        ldy #39
@col:   lda (src),y
        sta (ptr),y
        dey
        bpl @col
        inx
        cpx #25
        bne @row
        rts

; Tonight's row of pacing into pace, and the width of the beach (40
; columns on the first night, up to 160 on the 5th); and what follows from
; it: Kim's limit, the
; lanes, the camera (only when it is wider than the screen: then 38 columns
; and the fine scroll), Kim in the middle, the camera on her.
beach_size:
        lda night               ; tonight's row of pacing into pace
        cmp #NPACE+1
        bcc @w
        lda #NPACE
@w:     tax
        lda #0
@m:     dex
        beq @r
        clc
        adc #PACE_SIZE
        bne @m
@r:     tax
        ldy #0
@cp:    lda pacing,x
        sta pace,y
        inx
        iny
        cpy #PACE_SIZE
        bne @cp
        lda pace+P_WIDTH
        sta beach_cols
        lda pace+P_LANES
        sta nlanes
        lda pace+P_MASK
        sta lane_mask
        lda #0                  ; the width in pixels: cols * 8
        sta mtmp+1
        lda beach_cols
        asl
        rol mtmp+1
        asl
        rol mtmp+1
        asl
        rol mtmp+1
        sta mtmp
        sec                     ; x_max = width - 24
        sbc #24
        sta x_max
        lda mtmp+1
        sbc #0
        sta x_max+1
        lda mtmp                 ; Kim in the middle: width / 2 - 12
        sta kim_x
        lda mtmp+1
        lsr
        ror kim_x
        sta kim_x+1
        lda kim_x
        sec
        sbc #12
        sta kim_x
        bcs @k
        dec kim_x+1
@k:     lda #0
        sta cam_x
        sta cam_x+1
        sta cam_max
        sta cam_max+1
        sta xscroll
        lda #24
        sta spr_off
        lda #$18                ; one screen: 40 columns, no scroll
        sta d016
        lda beach_cols
        cmp #41
        bcc @fixed
        lda mtmp                 ; wider: cam_max = width - WINDOW
        sec
        sbc #<WINDOW
        sta cam_max
        lda mtmp+1
        sbc #>WINDOW
        sta cam_max+1
        lda #31                 ; 38 columns: the window starts 7 pixels in
        sta spr_off
        lda #$10
        sta d016
        jsr camera_target       ; the camera on Kim
        lda cam_t
        sta cam_x
        lda cam_t+1
        sta cam_x+1
        lda cam_x
        and #7
        eor #7
        sta xscroll
@fixed: lda #0                  ; the screen shown: the first, on the camera
        sta front
        lda #>SCREEN
        sta scr_hi
        lda #MEMSETUP
        sta VIC_MEMORY
        jsr cam_coarse
        sta front_coarse
        lda #$FF
        sta back_coarse
        sta want_coarse
        lda d016
        sta VIC_CTRL2
        rts

; A = cam_x / 8, the first column of the window.
cam_coarse:
        lda cam_x+1
        sta cc_hi
        lda cam_x
        lsr cc_hi
        ror
        lsr cc_hi
        ror
        lsr cc_hi
        ror
        rts

; The status line: the labels in yellow, the numbers and the light step in
; white.
draw_hud:
        ldx #39
@clr:   lda #C_WHITE
        sta COLORRAM,x
        lda #32                 ; spaces: the map has no row 0, so nothing
        sta SCREEN,x            ; else clears it, on either screen
        sta SCREEN2,x
        dex
        bpl @clr
        ldx #hud_text_end - hud_text - 1
@t:     lda hud_text,x
        sta SCREEN+1,x          ; the status line is on both screens
        sta SCREEN2+1,x
        cmp #32
        beq @sp
        cmp #48                 ; letters (codes 1-26) in yellow
        bcs @sp
        lda #C_YELLOW
        sta COLORRAM+1,x
@sp:    dex
        bpl @t
        ldx #2 * RADAR_BYTES - 1 ; the radar: both sets empty, ...
        lda #0
@rc:    sta RADAR_CHARS,x
        dex
        cpx #$FF
        bne @rc
        ldx #RADAR_W - 1        ; ... its cells multicolour, %11 in white
@rw:    lda #8 | C_WHITE
        sta COLORRAM+RADAR_COL,x
        dex
        bpl @rw
        jsr draw_yell
        jmp show_radar

; The eggs saved, x 10 (6 eggs show as 060), and the nests.
print_counts:
        lda eggs
        ldx #0                  ; tens of eggs = hundreds on the screen
@ten:   cmp #10
        bcc @one
        sbc #10
        inx
        bne @ten
@one:   ora #48
        sta SCREEN+EGGS_COL+1
        sta SCREEN2+EGGS_COL+1
        txa
        ora #48
        sta SCREEN+EGGS_COL
        sta SCREEN2+EGGS_COL
        lda #48
        sta SCREEN+EGGS_COL+2
        sta SCREEN2+EGGS_COL+2
        lda nests
        ora #48
        sta SCREEN+NESTS_COL
        sta SCREEN2+NESTS_COL
        ldx #0                  ; a green turtle for every life
@life:  lda #32
        cpx lives
        bcs @sp
        lda #CH_ICON
@sp:    sta SCREEN+LIVES_COL,x
        sta SCREEN2+LIVES_COL,x
        lda #C_GREEN
        sta COLORRAM+LIVES_COL,x
        inx
        cpx #LIVES_MAX
        bne @life
        rts

; Colours of the light step: the registers, the colour RAM of the jungle and
; of the sea (their %11 pixels; in multicolour mode only colours 0-7 fit
; there, bit 3 set means multicolour), and the name in the status line.
; The sand's own colour, $D021, is written by irq_hud at every frame.
set_colours:
        ldx step
        lda pal_jungle,x
        ora #8
        sta col_jungle
        lda pal_sea,x
        ora #8
        sta col_sea
        lda pal_shallow,x
        ora #8
        sta col_shallow
        lda pal_sand,x          ; the bands' colours, for the interrupts
        sta sand_col
        lda pal_mc1,x
        sta beach_mc1
        lda pal_mc2,x
        sta beach_mc2
        lda pal_leaves,x
        sta jungle_mc1
        lda pal_flowers,x
        sta jungle_mc2
        lda pal_water,x
        sta water_col
        lda pal_waves,x
        sta water_mc1

        ldx #1                  ; rows 1-24 (row 0 is the status line)
@row:   ldy row_kind,x
        lda #8 | C_RED          ; the sand: the turtles' shells
        cpy #K_SAND
        beq @have
        lda col_sea
        cpy #K_SEA
        beq @have
        lda col_shallow
        cpy #K_FOAM
        beq @have
        lda col_jungle          ; the jungle and its edge
@have:  sta mtmp
        lda row_lo,x
        sta ptr
        lda row_hi,x
        clc
        adc #>(COLORRAM - SCREEN)
        sta ptr+1
        lda mtmp
        ldy #39
@col:   sta (ptr),y
        dey
        bpl @col
        inx
        cpx #25
        bne @row

        ldx step                ; the light step: its 2 characters
        lda sky_colours,x
        sta COLORRAM+SKY_COL
        sta COLORRAM+SKY_COL+1
        txa
        asl
        adc #CH_SKY
        sta SCREEN+SKY_COL
        sta SCREEN2+SKY_COL
        adc #1
        sta SCREEN+SKY_COL+1
        sta SCREEN2+SKY_COL+1
        rts

; 8-bit Galois LFSR: a new random number in A and seed (X and Y kept)
rand:
        lda seed
        asl
        bcc @no
        eor #$1D
@no:    sta seed
        rts

; --- interrupts -------------------------------------------------------------------

; Line 250, below the screen: black background for the status line of the
; next frame, then the work of the frame.
irq:
        lda #$01
        sta VIC_IRQFLAG         ; acknowledge the raster interrupt
        lda #C_BLACK
        sta VIC_BACKGROUND
        lda d016                ; the status line does not scroll
        sta VIC_CTRL2
        ldx #C_BLACK            ; the border: red for a while when a nest is lost
        lda border_timer
        beq @b
        dec border_timer
        ldx #C_RED
@b:     stx VIC_BORDER
        lda #C_LTRED            ; the radar's colours, until line 58: %01
        sta VIC_BGCOL1          ; nests in danger, %10 the nests and the
                                ; yell's bars
        lda #C_YELLOW
        sta VIC_BGCOL2
        lda radar_ready         ; a new radar drawn: show it
        beq @nrad
        lda #0
        sta radar_ready
        lda radar_set
        eor #1
        sta radar_set
        jsr show_radar
@nrad:  jsr read_controls
        jsr yell_tick           ; Kim's yell: its end, the beach's flashes
        lda song_req            ; a song asked for by the main loop
        bmi @ns
        ldx #$FF
        stx song_req
        sta cur_song
        jsr play_song
        lda mus_surprise        ; after Kim's yell: a chord, then the song
        beq @ns
        lda #0
        sta mus_surprise
        lda #SFX_SURPRISE
        jsr sound_fx
        lda #MUS_SURPRISE
        jsr hold_music
@ns:    lda yell_timer          ; (her voice has the SID's volume)
        bne @nsnd
        jsr sfx_tick
        jsr music_tick
@nsnd:  lda phase               ; Kim and the camera first: a new screen must
        bne @next               ; be shown before line 58 (irq_hud's fine
        lda yell_timer          ; scroll belongs to it). Yelling, she stands
        bne @cam
        jsr check_gesture
        lda yell_timer
        bne @cam
        lda fire_edge
        beq @nf
        lda arm_timer           ; pecked: her arm hurts, no shooing; knocked
        ora down_timer          ; down: neither
        bne @nf
        jsr shoo
@nf:    jsr move_kim
@cam:   jsr camera
@next:  lda #HUD_END_LINE
        sta VIC_RASTER
        lda #<irq_hud
        sta IRQ_VECTOR
        lda #>irq_hud
        sta IRQ_VECTOR+1
        lda busy                ; the rest with interrupts on: the colour
        bne @exit               ; changes interrupt it on time, however long
        inc busy                ; it takes (busy: if it still runs from the
        cli                     ; last frame, not again)
        lda redraw_req          ; a new screen: its turtles first (well
        beq @nrd                ; before the raster reaches the beach)
        lda #0
        sta redraw_req
        jsr redraw_turtles
@nrd:   jsr animate_sea
        lda phase
        bne @wait
        lda yell_timer          ; yelling: the rest of the game waits
        bne @spr
        jsr freeze_tick
        jsr tick_clock          ; P_PLAY: the game
        jsr spawn_turtle
        jsr update_turtles
        lda frozen              ; no one new while they stand still
        bne @nsp
        jsr spawn_crab
        jsr spawn_vulture
        jsr spawn_jaguar
@nsp:   jsr update_crabs
        jsr update_vulture
        jsr update_jaguar
        jsr nests_attacked
        jsr music_mood
        jsr check_pinch
        jmp @spr
@wait:  lda phase               ; at dawn: the hatchlings, the points
        cmp #P_HATCH
        bne @wt
        jsr update_hatch
@wt:    lda tally_timer
        beq @wt2
        dec tally_timer
@wt2:   jsr wait_phase
@spr:   jsr update_sprites
        lda sea_tick            ; the radar, on the frames without turtles: 1
        and #3                  ; frame in 4 the window and the nests, the
        cmp #1                  ; next but one the animals
        beq @dr1
        cmp #3
        bne @nodr
        jsr draw_radar2
        jmp @nodr
@dr1:   jsr draw_radar
@nodr:  sei
        dec busy
@exit:  jmp IRQ_EXIT            ; skips the KERNAL keyboard scan

; Line 58, the last line of the status line: wait for line 59, then the sand.
; The colour is loaded before the wait, so that it is written in the first
; cycles of line 59, before the VIC-II stops the CPU to read the characters
; of row 1 (a "bad line").
irq_hud:
        lda #$01
        sta VIC_IRQFLAG
        lda jungle_mc1          ; the jungle's leaves and flowers: the status
        sta VIC_BGCOL1          ; line's hires letters do not use them
        lda jungle_mc2
        sta VIC_BGCOL2
        lda d016                ; the beach scrolls: from row 1 on
        ora xscroll
        sta hud_d016
        ldx #HUD_END_LINE
        lda beach_col           ; the sand, or a flash of Kim's yell
        ldy hud_d016
@wait:  cpx VIC_RASTER
        beq @wait
        sta VIC_BACKGROUND
        sty VIC_CTRL2
        lda #BEACH_LINE
        sta VIC_RASTER
        lda #<irq_beach
        sta IRQ_VECTOR
        lda #>irq_beach
        sta IRQ_VECTOR+1
        jmp IRQ_EXIT

; Line 90, the last line of the jungle's edge, where its characters are
; empty (sand only): the beach's speckles and eggs.
; The colours first, the acknowledge after: the KERNAL's entry has already
; taken some 40 cycles of the line's 63.
irq_beach:
        lda beach_mc1
        sta VIC_BGCOL1
        lda beach_mc2
        sta VIC_BGCOL2
        lda #$01
        sta VIC_IRQFLAG
        lda #SEA_LINE
        sta VIC_RASTER
        lda #<irq_sea
        sta IRQ_VECTOR
        lda #>irq_sea
        sta IRQ_VECTOR+1
        jmp IRQ_EXIT

; Line 218, the last line of the shore, whose characters there use only
; the foam (%10) and the shallow water (%11): the sea's water and waves.
; The glints are %10, the foam's colour, which stays.
irq_sea:
        lda water_col
        sta VIC_BACKGROUND
        lda water_mc1
        sta VIC_BGCOL1
        lda #$01
        sta VIC_IRQFLAG
        lda #250
        sta VIC_RASTER
        lda #<irq
        sta IRQ_VECTOR
        lda #>irq
        sta IRQ_VECTOR+1
        jmp IRQ_EXIT

; The sea moves: every 8 frames its characters turn one pixel to the right
; (the waves and glints drift), every 16 frames the shore's turn one pixel
; to the left (the foam slides back), on a frame of its own. Bits that leave
; one side come back on the other; the characters stay in their place.
animate_sea:
        inc sea_tick
        lda sea_tick
        and #15
        beq @go
        cmp #8
        beq @go
        cmp #4                  ; the foam on another frame than the sea
        beq @shore
        rts
@go:    ldx #N_SEA*8 - 1
@sea:   lda a:CHARSET + CH_SEA*8,x ; right by 2 bits: 1 multicolour pixel
        lsr
        bcc @s1
        ora #$80
@s1:    lsr
        bcc @s2
        ora #$80
@s2:    sta a:CHARSET + CH_SEA*8,x
        dex
        bpl @sea
        rts
@shore: ldx #N_FOAM*8 - 1
@foam:  lda a:CHARSET + CH_FOAM*8,x ; left by 2 bits
        asl
        adc #0
        asl
        adc #0
        sta a:CHARSET + CH_FOAM*8,x
        dex
        bpl @foam
@done:  rts

; --- controls ---------------------------------------------------------------------

; joy: bit 0 up, 1 down, 2 left, 3 right, 4 fire, from the joystick in port 2
; and from W A S D. N goes to the next light step; quit = 1 on run/stop.
read_controls:
        ; joystick 2: with every keyboard column released, port A shows
        ; the stick (0 = pressed)
        lda #$FF
        sta CIA1_PRA
        lda CIA1_PRA
        eor #$FF
        and #$1F
        sta joy
        ; column 1: W row 1, A row 2, S row 5
        lda #%11111101
        jsr read_column
        tax
        and #%00000010
        beq @nw
        lda #$01                ; W: up
        ora joy
        sta joy
@nw:    txa
        and #%00000100
        beq @na
        lda #$04                ; A: left
        ora joy
        sta joy
@na:    txa
        and #%00100000
        beq @ns
        lda #$02                ; S: down
        ora joy
        sta joy
@ns:    ; column 2: D row 2
        lda #%11111011
        jsr read_column
        and #%00000100
        beq @nd
        lda #$08                ; D: right
        ora joy
        sta joy
@nd:    ; column 4: M row 4, N row 7, J row 2, when they go down
        lda #%11101111
        jsr read_column
        sta tmp
        and #%00010000
        tax
        eor mprev
        beq @nm
        stx mprev
        txa
        beq @nm
        jsr toggle_music
@nm:    lda tmp
        and #%10000000
        tax
        eor nprev
        beq @nn
        stx nprev
        txa
        beq @nn
        lda phase
        bne @nn
        jsr next_step
@nn:    lda tmp
        and #%00000100
        tax
        eor jprev
        beq @nj
        stx jprev
        txa
        beq @nj
        lda phase
        bne @nj
        jsr call_jaguar
@nj:    ; column 7: space row 4, run/stop row 7
        lda #%01111111
        jsr read_column
        tax
        and #%00010000
        beq @nsp
        lda #$10                ; space: fire
        ora joy
        sta joy
@nsp:   txa
        and #%10000000
        beq @nq
        sta quit
@nq:    lda #$FF
        sta CIA1_PRA            ; release the columns again
        lda #0                  ; fire_edge = 1 when fire goes down
        sta fire_edge
        lda joy
        and #$10
        tax
        eor fprev
        beq @nf
        stx fprev
        txa
        beq @nf
        lda #1
        sta fire_edge
@nf:    rts

; Between two phases: after LOCK_FRAMES, fire ends the message; so does the
; end of phase_timer (0: never). Then the main loop does the next phase.
wait_phase:
        lda phase
        cmp #P_FROZEN
        beq @done
        lda lock
        beq @free
        dec lock
        jmp @timer
@free:  lda fire_edge
        bne @adv
@timer: lda phase_timer
        beq @done
        dec phase_timer
        bne @done
@adv:   lda phase
        sta advance
        lda #P_FROZEN           ; until the main loop has done it
        sta phase
@done:  rts

; M: the music off, or on again with the song of the moment from its start.
toggle_music:
        lda music_on
        eor #1
        sta music_on
        bne @on
        jmp stop_music
@on:    lda cur_song
        sta song_req
        rts

; Effect A on voice 3, from anywhere in the interrupt (X and Y kept).
sound_fx:
        stx fx_x
        sty fx_y
        jsr play_sfx
        ldx fx_x
        ldy fx_y
        rts

; A = the column to drive low; returns the rows in A, 1 = key down
read_column:
        sta CIA1_PRA
        lda CIA1_PRB            ; dummy read: let the lines settle
        lda CIA1_PRB
        eor #$FF
        rts

; --- the radar ----------------------------------------------------------------------

; The radar's characters in the status line: the set radar_set (both screens).
show_radar:
        ldx #RADAR_W - 1
        lda radar_set           ; 0: CH_RADAR, 1: CH_RADAR + RADAR_W
        beq @a
        lda #RADAR_W
@a:     clc
        adc #CH_RADAR + RADAR_W - 1
@c:     sta SCREEN+RADAR_COL,x
        sta SCREEN2+RADAR_COL,x
        sec
        sbc #1
        dex
        bpl @c
        rts

; The column of the beach -> the radar's pixel: col_px[c] = c * RADAR_PX /
; beach_cols. For every night, after beach_size.
radar_scale:
        lda #0
        sta mtmp                ; the remainder
        sta mtmp+1              ; the pixel
        tax
@c:     lda mtmp+1
        sta col_px,x
        lda mtmp
        clc
        adc #RADAR_PX
@d:     cmp beach_cols
        bcc @s
        sbc beach_cols
        inc mtmp+1
        bne @d
@s:     sta mtmp
        inx
        cpx beach_cols
        bne @c
        rts

; Draw the radar into the set not shown, then ask the interrupt to show it.
; Row 7: the window, what the screen shows, in white; above it, at their
; place on the beach (rows 0-6: rowtab, 3 rows high), the nests and Kim
; (white). The enemies are not drawn: the nests they want are. A nest is
; yellow; red while an enemy is on its way to it (from the crab's bubbles,
; the vulture's shadow, the jaguar's eyes); blinking red while it is being
; eaten, or while a crab carries one of its eggs to the sea (an empty nest
; then too: the egg can still come back). nest_danger says which.
; Called from the interrupt's second part, with no zero page.
draw_radar:
        lda radar_ready         ; the last one is not shown yet
        beq @go
        rts
@go:    ldy #0                  ; roff = 0 or RADAR_BYTES: the set not shown
        lda radar_set
        bne @r0
        ldy #RADAR_BYTES
@r0:    sty roff
        ldx #8                  ; empty: 8 rows of its 12 characters
        lda #0
@clr:   .repeat RADAR_W, i
        sta RADAR_CHARS + i * 8,y
        .endrepeat
        iny
        dex
        bne @clr

        lda cam_x+1             ; the window: from the camera's column ...
        sta rx+1
        lda cam_x
        ldx #3
@cc:    lsr rx+1
        ror
        dex
        bne @cc
        tax
        lda col_px,x
        sta rp
        lda #RADAR_PX - 1       ; ... to the last column shown
        ldy beach_cols
        cpy #41
        bcc @wl
        lda col_px+37,x
@wl:    sta rp_end          ; row 7 of its characters, a byte at a time:
        lsr                     ; full ones, and parts at the two ends
        lsr
        sta rx+1                ; the last character
        lda rp
        lsr
        lsr
        sta rx                  ; the first
        tax
@wc:    lda #$FF
        sta rc                  ; (the byte)
        cpx rx
        bne @nf
        lda rp
        and #3
        tay
        lda win_left,y
        sta rc
@nf:    cpx rx+1
        bne @nl
        lda rp_end
        and #3
        tay
        lda win_right,y
        and rc
        sta rc
@nl:    txa
        asl
        asl
        asl
        adc #7                  ; (no carry: at most 95)
        adc roff
        tay
        lda rc
        sta RADAR_CHARS,y
        inx
        cpx rx+1
        bcc @wc
        beq @wc

        jsr nest_danger
        ldx nests
        beq @half
@n:     dex
        lda n_lost,x
        bne @nn
        lda n_danger,x
        beq @yel                ; safe: yellow, if it has eggs
        cmp #D_EATEN
        bcc @red
        lda sea_tick            ; eaten: red and yellow by turns, as its
        and #NEST_BLINK+1       ; eggs blink on the beach
        bne @red
@yel:   lda n_eggs,x
        beq @nn
        lda #2
        bne @col
@red:   lda #1
@col:   sta rc
        lda n_row,x
        asl
        asl
        asl
        jsr rrow_of
        lda n_col,x
        jsr rplot_col
@nn:    txa
        bne @n
@half:  inc radar_half          ; half done: draw_radar2 goes on
        rts

; The radar's second half, 2 frames later, in the same set: Kim; then it
; is ready to be shown.
draw_radar2:
        lda radar_half
        bne @go
        rts
@go:    lda #0
        sta radar_half
        lda #3                  ; Kim, in white
        sta rc
        lda kim_y
        clc
        adc #16
        jsr rrow_of
        lda kim_x
        ldy kim_x+1
        jsr rplot_x
        inc radar_ready
        rts

; n_danger for every nest: D_SAFE, D_WANTED (an enemy on its way to it),
; D_EATEN (being eaten, or a crab carrying one of its eggs). The highest
; wins when two enemies want the same nest. A passing vulture wants none.
; X, Y not kept.
nest_danger:
        ldx nests
        beq @crabs
        lda #D_SAFE
@clr:   dex
        sta n_danger,x
        bne @clr
@crabs: ldx #NCRABS-1
@c:     lda c_state,x
        bne @con
        lda c_wait,x            ; the bubbles: it has chosen its nest
        beq @cn
        lda #D_WANTED
        bne @cmark
@con:   cmp #C_FLEE
        beq @cn
        cmp #C_GO
        beq @cgo
        lda #D_EATEN            ; C_GRAB, C_CARRY
        bne @cmark
@cgo:   lda #D_WANTED
@cmark: ldy c_nest,x
        jsr mark_danger
@cn:    dex
        bpl @c
        lda v_state             ; the vulture
        cmp #V_SHADOW
        bne @v1
        lda v_pass              ; only passing
        bne @jag
        lda #D_WANTED
        bne @vmark
@v1:    cmp #V_DIVE
        beq @vw
        cmp #V_EAT
        beq @ve
        cmp #V_HOP
        bne @jag
@ve:    lda #D_EATEN
        bne @vmark
@vw:    lda #D_WANTED
@vmark: ldy v_nest
        jsr mark_danger
@jag:   lda j_state             ; the jaguar
        cmp #J_DIG
        beq @jd
        cmp #J_EYES
        beq @jw
        cmp #J_COME
        beq @jw
        cmp #J_BACK
        bne @none
@jw:    lda #D_WANTED
        bne @jmark
@jd:    lda #D_EATEN
@jmark: ldy j_nest
        jmp mark_danger
@none:  rts

; n_danger of nest Y = A, if higher. X kept.
mark_danger:
        cmp n_danger,y
        bcc @r
        sta n_danger,y
@r:     rts

; rrow = the radar's row (0-4) of the world's y in A, by y / 8 (rowtab); a
; dot there covers that row and the next two
rrow_of:
        lsr
        lsr
        lsr
        cmp #31
        bcc @ok
        lda #31
@ok:    stx rx
        tax
        lda rowtab,x
        sta rrow
        ldx rx
        rts

; A pixel of colour rc (1-3) on row rrow at world x A (low), Y (high), + 12:
; the middle of a sprite (X kept).
rplot_x:
        clc
        adc #12
        bcc @h
        iny
@h:     sty rx+1
        lsr rx+1
        ror
        lsr rx+1
        ror
        lsr rx+1
        ror                     ; the column, < 160
        ; fall through
; ... at the beach's column A.
rplot_col:
        cmp beach_cols
        bcc @in
        rts
@in:    stx rx
        tax
        lda col_px,x
        sta rp
        ldx rx
        ; fall through
; ... at the radar's pixel rp (0-47).
rplot_px:
        stx rx
        lda rp
        and #3                  ; the bits: 7-6 for pixel 0, 1-0 for pixel 3
        sta rx+1
        lda rc
        asl
        asl
        ora rx+1
        tax
        lda rp                  ; the byte: (pixel / 4) * 8 + row + roff
        and #$FC
        asl
        adc rrow
        adc roff
        tay                     ; the pixel replaced: a crab on a nest is red
        lda RADAR_CHARS,y
        and rkeep,x
        ora rpat,x
        sta RADAR_CHARS,y
        lda rrow                ; 3 pixels high, but the window (row 7)
        cmp #7
        beq @one
        lda RADAR_CHARS+1,y
        and rkeep,x
        ora rpat,x
        sta RADAR_CHARS+1,y
        lda RADAR_CHARS+2,y
        and rkeep,x
        ora rpat,x
        sta RADAR_CHARS+2,y
@one:   ldx rx
        rts

; --- Kim --------------------------------------------------------------------------

; One pixel per frame in each direction pressed, inside the beach. She faces
; left or right when walking sideways (diagonals too), else up or down.
move_kim:
        lda down_timer          ; knocked down: she lies there
        beq @nd0
        lda #0
        sta dirs
        sta walk
        rts
@nd0:   lda shoo_timer
        beq @ns
        dec shoo_timer
@ns:    lda push_timer          ; pushed by the vulture: 2 pixels a frame
        beq @np
        dec push_timer
        jsr push_kim
@np:    lda joy
        and #$0F
        sta dirs
        bne @walk
        lda #0                  ; standing: the first frame, and from slow
        sta walk                ; again
        sta run_frames
        sta kim_sub
        rts
@walk:  lda last_dirs           ; turning back (left <-> right, up <-> down):
        and #%0101              ; from slow again
        asl
        sta tmp
        lda last_dirs
        and #%1010
        lsr
        ora tmp
        and dirs
        beq @same
        lda #0
        sta run_frames
@same:  lda dirs
        sta last_dirs
        ldx #SPEED_START        ; the speed, by how long she has gone this way
        lda run_frames
        cmp #START_FRAMES
        bcc @sp
        ldx #SPEED_WALK
        cmp #RUN_FRAMES
        bcc @sp
        ldx #SPEED_RUN
        bcs @sp1
@sp:    inc run_frames
@sp1:   lda pinch_timer         ; pinched: half speed
        beq @sp2
        txa
        lsr
        tax
@sp2:   txa                     ; quarters of a pixel: whole pixels now,
        clc                     ; the rest for the next frame
        adc kim_sub
        tax
        and #3
        sta kim_sub
        txa
        lsr
        lsr
        sta kim_steps           ; 0, 1 or 2
        beq @face0
        jsr kim_step            ; all of them at once
        lda walk                ; a step of her legs every 8 pixels
        clc
        adc kim_steps
        sta walk
@face0: jmp kim_face

; Kim's walk this frame: kim_steps pixels (1 or 2) the way the stick says.
kim_step:
        jsr kim_on_turtle         ; already on one (a turtle crawled under
        lda #0                  ; her feet): she may walk off any way
        rol
        sta was_on
        lda kim_y               ; up or down, then left or right: a move that
        sta old_y               ; puts her feet on a shell is taken back, so
        lda dirs                ; she slides around the turtle
        and #$01                ; up: kim_steps pixels, not above Y_MIN
        beq @nu
        lda kim_y
        sec
        sbc kim_steps
        cmp #Y_MIN
        bcs @u
        lda #Y_MIN
@u:     sta kim_y
@nu:    lda dirs
        and #$02                ; down, not below Y_MAX
        beq @nd
        lda kim_y
        clc
        adc kim_steps
        cmp #Y_MAX+1
        bcc @d
        lda #Y_MAX
@d:     sta kim_y
@nd:    jsr blocked
        bcc @yok
        lda old_y
        sta kim_y
@yok:   lda kim_x
        sta old_x
        lda kim_x+1
        sta old_x+1
        lda dirs
        and #$04                ; left, not past 0
        beq @nl
        lda kim_x
        sec
        sbc kim_steps
        tax
        lda kim_x+1
        sbc #0
        bcs @l
        lda #0
        tax
@l:     stx kim_x
        sta kim_x+1
@nl:    lda dirs
        and #$08                ; right, not past x_max
        beq @nr
        lda kim_x
        clc
        adc kim_steps
        sta kim_x
        bcc @r0
        inc kim_x+1
@r0:    lda x_max
        cmp kim_x
        lda x_max+1
        sbc kim_x+1
        bcs @nr
        lda x_max
        sta kim_x
        lda x_max+1
        sta kim_x+1
@nr:    jsr blocked
        bcc @xok
        lda old_x
        sta kim_x
        lda old_x+1
        sta kim_x+1
@xok:   rts

; Which way she faces, by the stick.
kim_face:
        ldx #F_LEFT
        lda dirs
        and #$04
        bne @face
        ldx #F_RIGHT
        lda dirs
        and #$08
        bne @face
        ldx #F_UP
        lda dirs
        and #$01
        bne @face
        ldx #F_DOWN
@face:  stx facing
        rts

; Kim pushed 2 pixels left (push_dir 0) or right, inside the beach.
push_kim:
        lda push_dir
        bne @right
        lda kim_x
        sec
        sbc #2
        tax
        lda kim_x+1
        sbc #0
        bcs @setl
        lda #0                  ; the left edge
        tax
@setl:  stx kim_x
        sta kim_x+1
        rts
@right: lda kim_x
        clc
        adc #2
        sta tmp
        lda kim_x+1
        adc #0
        sta tmp+1
        lda x_max               ; no further than x_max
        cmp tmp
        lda x_max+1
        sbc tmp+1
        bcs @setr
        lda x_max
        sta tmp
        lda x_max+1
        sta tmp+1
@setr:  lda tmp
        sta kim_x
        lda tmp+1
        sta kim_x+1
        rts

; C = 1 if Kim's move must be taken back: her feet are now on a shell, and
; they were not before the move.
blocked:
        lda was_on
        bne @free
        jmp kim_on_turtle
@free:  clc
        rts

; C = 1 if Kim's feet are on a turtle's shell, or on a crab (kim_on_crab)
; (X changed). Her feet: x + 6
; to x + 17, y + 15 to y + 20; the shell: column * 8 + 2 to + 21, t_y + 2 to
; t_y + 11. They overlap when d = kim_x - column * 8 is between -15 and 15,
; and e = kim_y - t_y between -18 and -4.
kim_on_turtle:
        ldx #NTURTLES-1
@t:     lda t_state,x
        beq @next
        lda kim_y               ; y first: 8 bits, and most turtles fail it
        sec
        sbc t_y,x
        cmp #$EE                ; -18 ...
        bcc @next
        cmp #$FD                ; ... -4
        bcs @next
        lda kim_x               ; d = kim_x - column * 8 (t_px)
        sec
        sbc t_px,x
        sta tmp
        lda kim_x+1
        sbc t_pxh,x
        beq @pos
        cmp #$FF
        bne @next
        lda tmp                 ; d < 0: from -15 ($F1) on
        cmp #$F1
        bcs @yes
        bcc @next
@pos:   lda tmp                 ; d >= 0: up to 15
        cmp #16
        bcs @next
@yes:   sec
        rts
@next:  dex
        bpl @t
        ; fall through: the crabs
; C = 1 if Kim's feet are on a crab walking, eating or carrying (not one
; running away or tumbling): her feet against its body, x + 4 to + 19,
; y + 2 to + 9: d = kim_x - c_x between -15 and 15, e = kim_y - c_y between
; -18 and -6. X changed.
kim_on_crab:
        ldx #NCRABS-1
@c:     lda c_state,x
        beq @next
        cmp #C_FLEE
        beq @next
        lda c_kick,x
        bne @next
        lda kim_x
        sec
        sbc c_x,x
        sta tmp
        lda kim_x+1
        sbc c_xh,x
        beq @pos
        cmp #$FF
        bne @next
        lda tmp
        cmp #$F1
        bcc @next
        bcs @y
@pos:   lda tmp
        cmp #16
        bcs @next
@y:     lda kim_y
        sec
        sbc c_y,x
        cmp #$EE                ; -18 ...
        bcc @next
        cmp #$FB                ; ... -6
        bcs @next
        sec
        rts
@next:  dex
        bpl @c
        clc
        rts

; Frames and positions of the sprites. Sprite x = world x - cam_x + spr_off
; (24, the left border; 31 in 38 columns), sprite y = world y + 50 (the top
; border). The pointers go to both screens. Sprites out of the window are
; switched off.
update_sprites:
        lda shoo_timer          ; shooing: arms low and high, 4 frames each
        beq @walkf
        lsr
        lsr
        and #1
        sta tmp
        lda facing
        asl
        ora tmp
        ora #F_SHOO             ; F_SHOO + facing * 2 + 0/1
        bne @setf
@walkf: lda facing              ; walking: facing * 4 + step, a step every
        asl                     ; 4 frames
        asl
        sta tmp
        lda walk
        lsr
        lsr
        and #3
        ora tmp
@setf:  pha
        ldx #C_GREEN            ; the shirt: flashing while pinched
        lda pinch_timer
        and #4
        beq @shirt
        ldx #C_LTRED
@shirt: stx SPR1_COL
        pla
        clc
        adc #SPRBASE
        sta SPRPTR+1            ; the body
        sta SPRPTR2+1
        adc #NKIMFRAMES
        sta SPRPTR+0            ; the shoes
        sta SPRPTR2+0
        lda down_timer          ; knocked down: lying on the sand
        beq @up
        lda #SPRBASE + FR_KIMDOWN
        sta SPRPTR+1
        sta SPRPTR2+1
        lda #SPRBASE + FR_KIMDOWN + 1
        sta SPRPTR+0
        sta SPRPTR2+0
@up:
        lda kim_x
        ldx kim_x+1
        jsr sprite_x            ; (Kim is always in the window)
        sta SPR0_X
        sta SPR1_X
        lda sxh
        beq @lo
        lda #%00000011          ; bit 8 of both sprites
@lo:    sta msb
        lda kim_y
        clc
        adc #50
        sta SPR0_Y
        sta SPR1_Y
        lda phase               ; the night's points or "game over" written
        cmp #P_NIGHTEND         ; over the beach: Kim steps aside (hidden),
        beq @hide               ; so as not to cover them
        cmp #P_OVER
        beq @hide
        lda #%00000011
        bne @kim
@hide:  lda #0
@kim:   sta ena

        ; the crabs: sprite 2 + X, frame: walking or carrying, legs every
        ; 4 frames
        ldx #NCRABS-1
@crab:  lda c_state,x
        bne @con
        lda c_wait,x            ; bubbles where it will come out
        bne @bub
        jmp @off
@bub:   lsr
        lsr
        lsr
        and #1
        clc
        adc #SPRBASE + FR_BUBBLE
        sta SPRPTR+2,x
        sta SPRPTR2+2,x
        lda #C_WHITE
        sta SPR2_COL,x
        txa
        asl
        sta tx2
        jmp @pos
@con:   txa
        asl
        sta tx2                 ; 2 X: its registers from SPR0_X + 4
        tay
        lda #C_ORANGE           ; small: orange, medium: red
        ldy c_big,x
        beq @col
        lda #C_RED
@col:   sta SPR2_COL,x
        ldy tx2
        lda c_anim,x
        lsr
        lsr
        and #1
        sta tmp
        lda c_state,x
        cmp #C_CARRY
        beq @c2
        cmp #C_GRAB             ; (eating: the medium crab's frames 2, 3)
        bne @nc
        lda c_big,x
        beq @nc
@c2:    lda tmp
        ora #2
        sta tmp
@nc:    lda c_big,x
        beq @small
        lda tmp
        clc
        adc #FR_MCRAB - FR_CRAB
        sta tmp
@small: lda c_kick,x            ; tumbling: upside down
        beq @up2
        lda #FR_FLIP - FR_CRAB
        ldy c_big,x
        beq @f2
        lda #FR_FLIP + 1 - FR_CRAB
@f2:    sta tmp
@up2:   lda tmp
        clc
        adc #SPRBASE + FR_CRAB
        sta SPRPTR+2,x
        sta SPRPTR2+2,x
@pos:   stx tx
        lda c_x,x
        pha
        lda c_xh,x
        tax
        pla
        jsr sprite_x
        ldx tx
        cpy #0
        bne @off                ; out of the window
        ldy tx2
        sta SPR0_X+4,y
        lda sxh
        beq @cy
        lda msb
        ora crab_bit,x
        sta msb
@cy:    ldy tx2
        lda c_y,x
        clc
        adc #50
        sta SPR0_Y+4,y
        lda ena
        ora crab_bit,x
        sta ena
@off:   dex
        bmi @cdone
        jmp @crab
@cdone:

        ; the vulture (sprite 4) and its shadow (sprite 5), under it on the
        ; sand. High up (gliding in, or more than VULT_HIGH above its nest) the
        ; shadow is the small one; lower down, the bird's own size. The bird:
        ; flying, wings up and out to land, eating on the nest.
        lda v_state
        bne @von
        jmp @vdone
@von:   ldx #0                  ; vhigh: 1 if high up
        cmp #V_SHADOW
        beq @hi
        cmp #V_EAT
        beq @near
        lda v_y
        clc
        adc #VULT_HIGH
        bcs @near
        cmp v_ty
        bcs @near
@hi:    inx
@near:  stx vhigh
        lda #0                  ; nothing expanded but the jaguar
        sta SPR_XEXP
        lda #JAG_BITS
        sta SPR_YEXP
        lda v_state
        cmp #V_EAT
        beq @eat
        cmp #V_DIVE             ; the end of the dive: landing
        bne @fly
        lda v_y
        clc
        adc #VULT_LAND
        bcs @land
        cmp v_ty
        bcc @fly
@land:  lda #4
        bne @vf
@fly:   lda v_anim              ; flying: wings every 8 frames
        lsr
        lsr
        lsr
        and #1
        bpl @vf
@eat:   lda v_anim              ; eating: head every 16 frames
        lsr
        lsr
        lsr
        lsr
        and #1
        ora #2
@vf:    clc
        adc #SPRBASE + FR_VULT
        sta SPRPTR+4
        sta SPRPTR2+4
        lda v_state
        cmp #V_SHADOW
        beq @shadow             ; gliding in: only the shadow shows
        lda v_x
        ldx v_x+1
        jsr sprite_x
        cpy #0
        bne @shadow             ; out of the window
        sta SPR0_X+8
        lda sxh
        beq @vy
        lda msb
        ora #VULT_BIT
        sta msb
@vy:    lda v_y
        clc
        adc #50
        sta SPR0_Y+8
        lda ena
        ora #VULT_BIT
        sta ena
@shadow: lda v_state
        cmp #V_DIVE+1
        bcs @vdone              ; landed or flying away: no shadow
        lda #SPRBASE + FR_SHADOW
        ldy vhigh
        beq @sp
        lda #SPRBASE + FR_VULT + 5
@sp:    sta SPRPTR+5
        sta SPRPTR2+5
        lda s_x
        ldx s_x+1
        jsr sprite_x
        cpy #0
        bne @vdone              ; out of the window
        sta SPR0_X+10
        lda sxh
        beq @sy
        lda msb
        ora #SHADOW_BIT
        sta msb
@sy:    lda s_y
        clc
        adc #50
        sta SPR0_Y+10
        lda ena
        ora #SHADOW_BIT
        sta ena
@vdone: jsr jaguar_sprites
        jsr hatch_sprites
        lda msb
        sta SPR_XMSB
        lda ena
        sta SPR_ENABLE
        rts

; World x in A (low), X (high) -> sprite x: A = its low 8 bits, sxh = bit
; 8; Y = 0 if it is in the window (sprite x 0-343), 1 if not.
sprite_x:
        sec
        sbc cam_x
        sta tmp
        txa
        sbc cam_x+1
        sta tmp+1
        lda tmp
        clc
        adc spr_off
        sta tmp
        lda tmp+1
        adc #0
        bmi @out                ; left of the window
        cmp #2
        bcs @out
        sta sxh
        cmp #1
        bne @in
        lda tmp
        cmp #<344
        bcs @out
@in:    lda tmp
        ldy #0
        rts
@out:   ldy #1
        rts

; --- the camera -------------------------------------------------------------------

; cam_t = where the camera should be: Kim CAM_KIM pixels from the window's
; left edge, between 0 and cam_max.
camera_target:
        lda kim_x
        sec
        sbc #CAM_KIM
        sta cam_t
        lda kim_x+1
        sbc #0
        sta cam_t+1
        bpl @pos
        lda #0
        sta cam_t
        sta cam_t+1
        rts
@pos:   lda cam_max             ; more than cam_max: cam_max
        cmp cam_t
        lda cam_max+1
        sbc cam_t+1
        bcs @ok
        lda cam_max
        sta cam_t
        lda cam_max+1
        sta cam_t+1
@ok:    rts

; Every frame of play on a wide beach: the camera moves up to 2 pixels
; towards its target. Within a column of 8 pixels only the fine scroll
; changes (xscroll = 7 - cam_x and 7, written by irq_hud); to go into the
; next column, the other screen must hold that window already (back_coarse):
; then it is shown and the turtles drawn on it. If it does not yet, the
; camera waits at the edge of its column and asks the main loop for it
; (want_coarse). It also asks ahead, when it comes within 2 pixels of an
; edge with Kim walking that way, so that it seldom has to wait.
camera:
        lda d016
        cmp #$10
        beq @wide
        rts                     ; one screen: no camera
@wide:  jsr camera_target
        ldx #2                  ; two steps of 1 pixel
@step:  lda cam_x
        cmp cam_t
        bne @move
        lda cam_x+1
        cmp cam_t+1
        beq @fine               ; there
@move:  lda cam_x
        sta old_x               ; (to go back if the column is not ready)
        lda cam_x+1
        sta old_x+1
        lda cam_x
        cmp cam_t
        lda cam_x+1
        sbc cam_t+1
        bcs @left
        inc cam_x               ; right
        bne @col
        inc cam_x+1
        jmp @col
@left:  lda cam_x
        bne @l
        dec cam_x+1
@l:     dec cam_x
@col:   jsr cam_coarse          ; a new column?
        cmp front_coarse
        beq @same
        cmp back_coarse
        beq @swap
        sta want_coarse         ; not ready: wait at the edge
        lda old_x
        sta cam_x
        lda old_x+1
        sta cam_x+1
        jmp @fine
@swap:  jsr show_back
@same:  dex
        bne @step
@fine:  lda cam_x               ; ask ahead: 2 pixels from an edge, Kim
        and #7                  ; walking that way
        cmp #6
        bcc @nr
        lda dirs
        and #$08                ; right
        beq @scroll
        ldx front_coarse
        inx
        stx want_coarse
        jmp @scroll
@nr:    cmp #2
        bcs @scroll
        lda dirs
        and #$04                ; left
        beq @scroll
        ldx front_coarse
        beq @scroll
        dex
        stx want_coarse
@scroll: lda cam_x
        and #7
        eor #7
        sta xscroll
        rts

; Show the other screen, which holds the window from column back_coarse;
; the turtles are drawn on it at the start of the interrupt's second part
; (redraw_req), out of the part that must end by line 58, and still long
; before the raster comes down to the beach.
show_back:
        txa
        pha
        lda front
        eor #1
        sta front
        beq @a
        lda #>SCREEN2
        sta scr_hi
        lda #MEMSETUP2
        bne @set
@a:     lda #>SCREEN
        sta scr_hi
        lda #MEMSETUP
@set:   sta VIC_MEMORY
        lda back_coarse
        sta front_coarse
        lda #$FF
        sta back_coarse
        inc redraw_req          ; its turtles: in the interrupt's second part
        pla
        tax
        rts

; Main loop: when the camera asks for a window, copy it into the screen not
; shown. back_coarse is $FF while it is being copied, so that the interrupt
; does not show it halfway.
prepare_back:
        lda want_coarse
        cmp #$FF
        beq @done
        cmp back_coarse
        beq @done
        cmp front_coarse
        beq @done
        tax
        lda #$FF
        sta back_coarse
        lda front               ; the other screen
        bne @a
        lda #>SCREEN2
        bne @copy
@a:     lda #>SCREEN
@copy:  stx cw_want
        ldx #0
        stx map_dirty
        ldx cw_want
        jsr copy_window
        lda map_dirty           ; the map changed meanwhile: copy again, at
        bne @done               ; the next turn of the main loop
        lda cw_want
        sta back_coarse
@done:  rts

; --- the light ----------------------------------------------------------------

; The clock moves the light on every STEP_FRAMES frames; at the end of dawn
; the night is over.
tick_clock:
        inc clock
        bne @c
        inc clock+1
@c:     lda clock
        cmp #<STEP_FRAMES
        bne @done
        lda clock+1
        cmp #>STEP_FRAMES
        beq next_step
@done:  rts

; N (in play): the next light step now; after dawn, the end of the night.
next_step:
        lda #0
        sta clock
        sta clock+1
        ldx step
        inx
        cpx #NSTEPS
        beq night_over
        stx step
        cpx #1                  ; pre-dawn: its pace for the crabs
        bne @done
        lda pace+P_CRAB1
        sta crab_period
        lda pace+P_CMAX1
        sta crab_max
@done:  rts

night_over:
        lda #EV_NIGHT_END
        sta event
        lda #P_FROZEN
        sta phase
        rts

; A nest is lost: one turtle less, a red border; none left: game over.
lose_life:
        lda #SFX_LOST
        jsr sound_fx
        lda #BORDER_FLASH
        sta border_timer
        lda #1
        sta hud_dirty
        dec lives
        bne @ok
        lda #EV_GAME_OVER
        sta event
        lda #P_FROZEN
        sta phase
@ok:    rts

; --- turtles -----------------------------------------------------------------------

; Every SPAWN_FRAMES a turtle comes out of the sea, in a free slot and a lane
; that has no nest yet, up to tonight's number. She will stop with her
; block at a random row between TARGET_ROW and TARGET_ROW+7.
spawn_turtle:
        lda step                ; none from first light
        cmp #2
        bcs @none
        lda spawned
        cmp tonight
        bne @go
@none:  rts
@go:
        lda spawn_timer
        bne @dec
        dec spawn_timer+1
@dec:   dec spawn_timer
        lda spawn_timer
        ora spawn_timer+1
        beq @now
        rts
@now:   ldx #NTURTLES-1         ; a free slot
@slot:  lda t_state,x
        beq @free
        dex
        bpl @slot
        inc spawn_timer         ; none: try again at the next frame
        rts
@free:  jsr rand                ; a lane, 0 to nlanes - 1 ...
        and lane_mask
        cmp nlanes
        bcs @free
        tay
@lane:  lda lane_used,y         ; ... that is free (there is one: tonight is
        beq @lfree              ; less than nlanes)
        iny
        cpy nlanes
        bcc @lane
        ldy #0
        beq @lane
@lfree: lda #1
        sta lane_used,y
        sty tmp                 ; its left column: lane * 5 + 1
        tya
        asl
        asl
        clc
        adc tmp
        adc #1
        sta t_col,x
        sta t_px,x              ; and in pixels: column * 8
        lda #0
        sta t_pxh,x
        asl t_px,x
        rol t_pxh,x
        asl t_px,x
        rol t_pxh,x
        asl t_px,x
        rol t_pxh,x
        jsr rand
        and #7
        clc
        adc #TARGET_ROW
        asl
        asl
        asl
        sta t_target,x
        lda #T_START_Y
        sta t_y,x
        lda #T_UP
        sta t_state,x
        jsr draw_turtle
        inc spawned
        lda pace+P_TURTLE       ; the next one: tonight's pace * 4 frames
        sta spawn_timer
        lda #0
        sta spawn_timer+1
        asl spawn_timer
        rol spawn_timer+1
        asl spawn_timer
        rol spawn_timer+1
@done:  rts

; Every turtle on the beach: crawl up, dig, lay, turn, crawl down.
update_turtles:
        ldx #NTURTLES-1
@t:     lda t_state,x
        bne @on
        jmp @next
@on:    cmp #T_DIG
        beq @wait
        cmp #T_LAY
        beq @wait
        lda sea_tick            ; crawling: 2 pixels every 8 frames, each
        and #7                  ; turtle on a frame of her own (her slot * 2),
        cmp slot_frame,x        ; so that two never move in the same frame
        beq @move
        jmp @next
@move:  lda t_state,x
        cmp #T_UP
        beq @up
        jsr erase_turtle        ; T_DOWN: 2 pixels down, into the sea
        lda t_y,x
        clc
        adc #2
        sta t_y,x
        cmp #T_START_Y+1
        bcc @draw
        lda #T_NONE             ; gone
        sta t_state,x
        jmp @next
@draw:  jsr draw_turtle
        jmp @next
@up:    jsr leave_tracks        ; 2 pixels up
        jsr erase_turtle
        dec t_y,x
        dec t_y,x
        jsr draw_turtle
        lda t_y,x
        cmp t_target,x
        bne @next
        lda #T_DIG              ; arrived
        sta t_state,x
        lda #DIG_FRAMES
        sta t_timer,x
        jmp @next
@wait:  dec t_timer,x
        bne @next
        lda t_state,x
        cmp #T_LAY
        beq @lay
        lda #T_LAY              ; dug: she lays
        sta t_state,x
        lda #LAY_FRAMES
        sta t_timer,x
        jmp @next
@lay:   jsr make_nest
        lda #T_DOWN             ; she turns where she is
        sta t_state,x
        jsr draw_turtle
@next:  dex
        bmi @end
        jmp @t
@end:   rts

; mptr = the top left cell of turtle X's block in the map, iptr the same
; cell on the screen shown, wherever it is (the block may be partly or
; wholly out of the window); vmask = which of its 3 columns are in the
; window (bits 0-2), 0 if none.
block_addr:
        stx tx
        lda t_col,x
        sta wcol
        lda t_y,x
        lsr
        lsr
        lsr
        tax
        jsr cell_addr
        ldx tx
        rts

; mptr, iptr and vmask for the cell at world column wcol and row X.
cell_addr:
        lda map_lo,x
        clc
        adc wcol
        sta mptr
        lda map_hi,x
        adc #0
        sta mptr+1
        lda wcol                ; its column on the screen, -81 to 119
        sec
        sbc front_coarse
        sta scol
        lda row_hi,x            ; iptr = the row on the screen shown ...
        sec
        sbc #>SCREEN
        clc
        adc scr_hi
        sta iptr+1
        lda row_lo,x
        sta iptr
        lda scol                ; ... + scol, with its sign
        bpl @pos
        dec iptr+1
@pos:   clc
        adc iptr
        sta iptr
        bcc @c
        inc iptr+1
@c:
        lda #0                  ; the columns 0-39 of the screen: 3 of them
        sta vmask
        lda scol
        ldy #0
@m:     cmp #40                 ; (negative = 128 and more: out too)
        bcs @out
        pha
        lda vmask
        ora colbit,y
        sta vmask
        pla
@out:   clc
        adc #1
        iny
        cpy #3
        bne @m
        rts

; The next row of the block: mptr one row of the map down, iptr one of the
; screen.
next_row:
        lda mptr
        clc
        adc #MAPW
        sta mptr
        bcc @m
        inc mptr+1
@m:     lda iptr
        clc
        adc #40
        sta iptr
        bcc @i
        inc iptr+1
@i:     rts

; A lasting change of the beach (a nest, tracks): character A at world
; column wcol, row X, in the map, and on both screens where they show it.
; The other screen may already hold the next window (back_coarse): it gets
; the change too. If the main loop is copying it right now, map_dirty tells
; it to copy again. X and Y kept.
put_cell:
        sta pc_char
        stx pc_x
        sty pc_y
        jsr cell_addr
        lda #1
        sta map_dirty
        ldy #0
        lda pc_char
        sta (mptr),y
        lsr vmask               ; the screen shown
        bcc @back
        sta (iptr),y
@back:  ldx pc_x
        lda back_coarse         ; the other one, if ready
        cmp #$FF
        beq @done
        lda wcol
        sec
        sbc back_coarse
        cmp #40
        bcs @done
        clc                     ; the cell on SCREEN ...
        adc row_lo,x
        sta iptr
        lda row_hi,x
        adc #0
        sta iptr+1
        lda front               ; ... or on SCREEN2, if that is the other one
        bne @b2
        lda iptr+1
        clc
        adc #>(SCREEN2 - SCREEN)
        sta iptr+1
@b2:    ldy #0
        lda pc_char
        sta (iptr),y
@done:  ldx pc_x
        ldy pc_y
        rts

; Erase turtle X: copy the map back over her block, where it is in the
; window.
erase_turtle:
        jsr block_addr
        lda vmask
        beq @done
        lda #3
        sta rows
@row:   ldy #2
@col:   lda vmask
        and colbit,y
        beq @skip
        lda (mptr),y
        sta (iptr),y
@skip:  dey
        bpl @col
        jsr next_row
        dec rows
        bne @row
@done:  rts

; Draw turtle X: the 9 characters of her direction and of her position in
; the character row (t_y and 7: 0, 2, 4, 6), where they are in the window;
; empty cells are left alone.
draw_turtle:
        jsr block_addr
        lda vmask
        beq @done
        lda t_y,x
        and #7
        lsr                     ; 0-3
        ldy t_state,x
        cpy #T_DOWN
        bne @up
        ora #4                  ; facing the sea: the second half
@up:    sta tmp
        asl
        asl
        asl
        adc tmp                 ; x 9 (no carry: at most 63)
        sta tcell
        stx tx
        lda #3
        sta rows
@row:   ldy #2
@col:   lda vmask
        and colbit,y
        beq @skip
        tya
        clc
        adc tcell
        tax
        lda turtle_cells,x
        beq @skip
        sta (iptr),y
@skip:  dey
        bpl @col
        lda tcell
        clc
        adc #3
        sta tcell
        jsr next_row
        dec rows
        bne @row
        ldx tx
@done:  rts

; After a coarse scroll: every turtle on the beach drawn on the new screen,
; which was copied from the map without them.
redraw_turtles:
        ldx #NTURTLES-1
@t:     lda t_state,x
        beq @next
        lda t_col,x             ; out of the window (its 3 columns from
        clc                     ; t_col, the window's 40 from front_coarse):
        adc #3                  ; nothing to draw
        sec
        sbc front_coarse
        bcc @next
        beq @next
        cmp #43
        bcs @next
        jsr draw_turtle
@next:  dex
        bpl @t
        rts

; Going up, when turtle X is about to leave a character row (t_y at the top
; of a row), the bottom row of her block gets the tracks of her flippers.
leave_tracks:
        lda t_y,x
        and #7
        bne @no
        stx tx
        lda t_y,x               ; the bottom row of her block
        lsr
        lsr
        lsr
        clc
        adc #2
        pha
        lda t_col,x             ; left cell
        sta wcol
        pla
        tax
        lda #CH_TRAIL
        jsr put_cell
        inc wcol                ; right cell
        inc wcol
        lda #CH_TRAIL+1
        jsr put_cell
        ldx tx
@no:    rts

; Turtle X has laid: a nest of 6 eggs under her, on the second row of her
; block (it shows when she leaves).
make_nest:
        lda #SFX_LAY
        jsr sound_fx
        ldy nests
        lda t_col,x
        sta n_col,y
        lda t_y,x
        lsr
        lsr
        lsr
        clc
        adc #1
        sta n_row,y
        lda #EGGS_NEST
        sta n_eggs,y
        jsr draw_nest           ; (under her: draw_turtle covers it)
        inc nests
        lda eggs
        clc
        adc #EGGS_NEST
        sta eggs
        lda #1
        sta hud_dirty
        rts

; --- crabs ---------------------------------------------------------------------------

; Every crab_period, from night to first light, a crab comes out of the foam
; at a random x, in a free slot, and runs to a nest that still has eggs.
spawn_crab:
        lda step
        cmp #CRAB_LAST_STEP+1
        bcs @done
        dec crab_timer
        bne @done
        lda crab_period
        sta crab_timer
        ldy #0                  ; no more than crab_max on the beach
        ldx #NCRABS-1
@cnt:   lda c_state,x           ; (one in the bubbles counts)
        ora c_wait,x
        beq @cn
        iny
@cn:    dex
        bpl @cnt
        cpy crab_max
        bcs @done
        cpy #0                  ; the beach free of crabs, and room for two:
        bne spawn_one           ; two at once, to two nests, from two sides
        lda crab_max
        cmp #2
        bcc spawn_one
        jsr spawn_one
        jmp spawn_one           ; the second
@done:  rts

; One crab more, in a free slot, to a nest with eggs.
spawn_one:
        ldx #NCRABS-1           ; a free slot
@slot:  lda c_state,x
        ora c_wait,x
        beq @free
        dex
        bpl @slot
        rts
@free:  jsr pick_nest
        bcs @got
@done:  rts                     ; no eggs anywhere
@got:   tya
        sta c_nest,x
        lda #0                  ; where it stops: its sprite over the nest,
        sta c_txh,x             ; x = column * 8 - 4, y = row * 8 - 2
        lda n_col,y
        asl                     ; column * 8: up to 952 on the widest beach
        rol c_txh,x
        asl
        rol c_txh,x
        asl
        rol c_txh,x
        sec
        sbc #4
        sta c_tx,x
        bcs @nb
        dec c_txh,x
@nb:    lda n_row,y
        asl
        asl
        asl
        sec
        sbc #2
        sta c_ty,x
        jsr rand                ; where it comes out: below its nest, 16
        and #31                 ; pixels to the left to 15 to the right
        sec
        sbc #16
        sta tmp                 ; (-16 to 15)
        clc
        adc c_tx,x
        sta c_x,x
        lda c_txh,x
        ldy tmp
        bpl @p
        sbc #0                  ; (C: from the add; -1 for a negative tmp)
        jmp @h
@p:     adc #0
@h:     sta c_xh,x
        bpl @in                 ; left of 0: at 0
        lda #0
        sta c_x,x
        sta c_xh,x
@in:
        lda #CRAB_Y0
        sta c_y,x
        lda #0
        sta c_anim,x
        sta c_hits,x
        lda pace+P_FLAGS        ; every other one is medium, from night 2
        and #PF_MEDIUM
        beq @kind
        lda crab_kind
        eor #1
        sta crab_kind
@kind:  sta c_big,x
        lda #BUBBLE_FRAMES      ; first the bubbles (c_state still C_NONE:
        sta c_wait,x            ; update_crabs lets it out)
        lda #SFX_BUBBLE
        jmp sound_fx

; Every crab on the beach: run to the nest, take an egg, carry it away;
; shooed, run back to the sea.
update_crabs:
        ldx #NCRABS-1
@c:     lda c_state,x
        bne @on
        lda c_wait,x            ; bubbles: out when they are done (none from
        beq @nw                 ; first light)
        dec c_wait,x
        bne @nw
        lda step
        cmp #CRAB_LAST_STEP+1
        bcs @nw
        lda #C_GO
        sta c_state,x
@nw:    jmp @next
@on:    lda c_kick,x            ; tumbling: 2 pixels a frame away from Kim
        beq @nk
        dec c_kick,x
        jsr crab_tumble
        jmp @next
@nk:    jsr crab_pushed         ; a turtle crawled onto it: pushed away
        lda c_state,x
        cmp #C_CARRY            ; from first light, back to the sea (with
        bcs @stay               ; the egg, if it has one)
        ldy step
        cpy #CRAB_LAST_STEP+1
        bcc @stay
        lda #C_FLEE
        sta c_state,x
@stay:  ldy frozen              ; standing still, unless shooed
        beq @nfz
        cmp #C_FLEE
        beq @nfz
        jmp @next
@nfz:   inc c_anim,x
        cmp #C_GO
        beq @go
        cmp #C_GRAB
        bne @ng
        jmp @grab
@ng:    cmp #C_CARRY
        bne @fl
        jmp @carry
@fl:    inc c_y,x               ; C_FLEE: 2 pixels a frame (medium: 1), to
        lda c_big,x             ; the sea
        bne @fs
        inc c_y,x
@fs:    jmp @sea
@go:    lda c_big,x             ; medium: half speed
        beq @gs
        lda c_anim,x
        and #1
        bne @gn
@gs:    jsr crab_step
        bcs @at
@gn:    jmp @next
@at:
        lda #C_GRAB             ; arrived
        sta c_state,x
        lda #GRAB_FRAMES
        ldy c_big,x
        beq @gt
        lda #MEAT_FRAMES
@gt:    sta c_timer,x
        jmp @next
@grab:  dec c_timer,x
        bne @next
        ldy c_nest,x
        lda n_eggs,y
        beq @empty              ; another crab took the last one
        sec
        sbc #1
        sta n_eggs,y
        jsr draw_nest
        dec eggs
        lda #1
        sta hud_dirty
        lda #SFX_STEAL
        jsr sound_fx
        lda c_big,x
        bne @ate
        lda #C_CARRY
        sta c_state,x
        jmp @next
@ate:   lda #MEAT_FRAMES        ; medium: eaten on the spot, the next one
        sta c_timer,x
        lda n_eggs,y            ; the last: the nest is lost
        ora n_lost,y
        bne @next
        lda #1
        sta n_lost,y
        jsr lose_life
@empty: lda #C_FLEE
        sta c_state,x
        jmp @next
@carry: lda c_anim,x            ; 1 pixel every 2 frames: it can be caught
        and #1
        bne @next
        inc c_y,x
@sea:   lda c_y,x
        cmp #CRAB_GONE_Y
        bcc @next
        lda c_state,x           ; in the sea: an egg it carries is lost ...
        cmp #C_CARRY
        bne @gone
        ldy c_nest,x            ; ... and if it was the last of its nest,
        lda n_eggs,y            ; the nest is lost
        ora n_lost,y
        bne @gone
        lda #1
        sta n_lost,y
        jsr lose_life
@gone:  lda #C_NONE
        sta c_state,x
@next:  dex
        bmi @end
        jmp @c
@end:   jmp crabs_apart

; C = 1 if crab X's middle (x + 12, y + 5) is on a turtle's shell or near
; it (the shell, column * 8 + 2 to + 21, t_y + 2 to + 11, 6 pixels wider at
; each side, 3 higher and lower); Y = that turtle. X kept.
crab_on_turtle:
        ldy #NTURTLES-1
@t:     lda t_state,y
        beq @next
        lda c_y,x               ; dy = c_y + 5 - (t_y + 2 - 3) = c_y + 6 - t_y:
        clc                     ; 0 to 15 on it (first: 8 bits)
        adc #6
        sec
        sbc t_y,y
        cmp #16
        bcs @next
        lda c_x,x               ; dx = c_x + 12 - (column * 8 + 2 - 6)
        clc                     ;    = c_x + 16 - column * 8: 0 to 31 on it
        adc #16
        sta ct
        lda c_xh,x
        adc #0
        sta ct+1
        lda ct
        sec
        sbc t_px,y
        sta ct
        lda ct+1
        sbc t_pxh,y
        bne @next               ; (negative or 256 and more)
        lda ct
        cmp #32
        bcs @next
        sec
        rts
@next:  dey
        bpl @t
        clc
        rts

; Crab X on a turtle (one crawled onto it, often one going back to the
; sea while the crab comes out of it): it steps aside, 2 pixels a frame,
; away from her middle, to let her pass. C = 1 if it was.
crab_pushed:
        jsr crab_on_turtle
        bcc @r
        lda t_px,y              ; her middle, column * 8 + 12, against the
        cmp c_x,x               ; crab's, c_x + 12
        lda t_pxh,y
        sbc c_xh,x
        lda #0                  ; C = 1: she is right of it (or level): left
        rol
        eor #1
        sta c_kdir,x            ; 1 right, 0 left
        jsr crab_tumble         ; (2 pixels that way, inside the beach)
        sec
@r:     rts

; One pixel toward the nest of crab X, in y, then in x, each taken back if
; it puts the crab on a turtle; blocked in y with nothing to do in x, it
; steps aside, away from the turtle's middle. C = 1 when it is there.
crab_step:
        lda c_y,x
        sta cy_old
        lda c_x,x
        sta cx_old
        lda c_xh,x
        sta cx_old+1
        jsr crab_step0          ; one pixel in x and y, as if alone
        bcc @moved
        rts                     ; there
@moved: lda c_x,x               ; first y alone: x as it was
        sta cx_new
        lda c_xh,x
        sta cx_new+1
        lda cx_old
        sta c_x,x
        lda cx_old+1
        sta c_xh,x
        lda #0
        sta cy_block
        jsr crab_on_turtle
        bcc @x
        lda cy_old              ; on a shell: y back
        sta c_y,x
        inc cy_block
@x:     lda cx_new              ; then x
        sta c_x,x
        lda cx_new+1
        sta c_xh,x
        jsr crab_on_turtle
        bcc @xok
        lda cx_old              ; on a shell: x back
        sta c_x,x
        lda cx_old+1
        sta c_xh,x
        jmp @side
@xok:   lda c_x,x               ; moved in x: on its way
        cmp cx_old
        bne @r
        lda c_xh,x
        cmp cx_old+1
        bne @r
@side:  lda cy_block            ; stuck in y, not moving in x: aside
        beq @r
        jsr crab_aside
@r:     clc
        rts

; Crab X steps 1 pixel left or right, away from the middle of the turtle
; in front of it (the one at 1 pixel further on in y).
crab_aside:
        lda c_y,x
        pha
        lda c_ty,x              ; one pixel towards the nest in y
        cmp c_y,x
        bcc @up
        inc c_y,x
        bne @f
@up:    dec c_y,x
@f:     jsr crab_on_turtle
        pla
        sta c_y,x
        bcc @r                  ; no turtle there after all
        lda t_px,y              ; her middle, column * 8 + 12, against the
        cmp c_x,x               ; crab's, c_x + 12
        lda t_pxh,y
        sbc c_xh,x
        bcc @right              ; the turtle is left of the crab: right
        lda c_x,x
        bne @l
        lda c_xh,x
        beq @r
        dec c_xh,x
@l:     dec c_x,x
        rts
@right: inc c_x,x
        bne @r
        inc c_xh,x
@r:     rts

; Two crabs too close: the second steps 1 pixel aside, away from the first.
crabs_apart:
        lda c_state
        beq @r
        lda c_state+1
        beq @r
        lda c_y+1
        sec
        sbc c_y
        clc
        adc #8                  ; within 8 in y: 0-15
        cmp #16
        bcs @r
        lda c_x+1
        sec
        sbc c_x
        sta ct
        lda c_xh+1
        sbc c_xh
        sta ct+1
        bmi @neg
        bne @r
        lda ct
        cmp #CRAB_GAP
        bcs @r
        inc c_x+1               ; the second on the right: further right
        bne @r
        inc c_xh+1
@r:     rts
@neg:   cmp #$FF
        bne @r
        lda ct
        cmp #256 - CRAB_GAP + 1
        bcc @r
        lda c_x+1               ; on the left: further left
        bne @d
        lda c_xh+1
        beq @r
        dec c_xh+1
@d:     dec c_x+1
        rts

; The jaguar scares the others: crabs within FEAR_X / FEAR_Y of its middle
; run back to the sea (one carrying an egg goes on carrying it); a vulture
; over a nest that near flies away.
jag_scares:
        lda j_x                 ; its middle: j_x + 24
        clc
        adc #24
        sta ct
        lda j_x+1
        adc #0
        sta ct+1
        ldx #NCRABS-1
@c:     lda c_state,x
        cmp #C_GO
        beq @cc
        cmp #C_GRAB
        bne @cn
@cc:    lda c_x,x               ; the crab's middle, c_x + 12, against it
        clc
        adc #12
        sta ct2
        lda c_xh,x
        adc #0
        sta ct2+1
        jsr fear_x
        bcc @cn
        lda c_y,x
        jsr fear_y
        bcc @cn
        lda #C_FLEE
        sta c_state,x
@cn:    dex
        bpl @c
        lda v_state             ; the vulture
        beq @r
        cmp #V_FLEE
        beq @r
        lda v_tx                ; its nest's x + 12
        clc
        adc #12
        sta ct2
        lda v_tx+1
        adc #0
        sta ct2+1
        jsr fear_x
        bcc @r
        lda v_ty
        jsr fear_y
        bcc @r
        lda #V_FLEE
        sta v_state
@r:     rts

; C = 1 if ct2 (an x) is within FEAR_X of ct (the jaguar's middle).
fear_x:
        lda ct2
        sec
        sbc ct
        sta ct2
        lda ct2+1
        sbc ct+1
        bmi @neg
        bne @no
        lda ct2
        cmp #FEAR_X
        bcs @no
@yes:   sec
        rts
@neg:   cmp #$FF
        bne @no
        lda ct2
        cmp #256 - FEAR_X
        bcs @yes
@no:    clc
        rts

; C = 1 if A (a y) is within FEAR_Y of the jaguar's middle (j_y + 10).
fear_y:
        sec
        sbc j_y
        clc
        adc #FEAR_Y - 10
        cmp #2 * FEAR_Y
        bcc @y
        clc
        rts
@y:     sec
        rts

; One pixel toward the nest of crab X, in x and in y (no turtles). C = 1
; when it is there.
crab_step0:
        lda #0
        sta moved
        lda c_x,x               ; x: 16 bits
        cmp c_tx,x
        lda c_xh,x
        sbc c_txh,x
        bcc @right              ; c_x < c_tx
        lda c_x,x
        cmp c_tx,x
        bne @left
        lda c_xh,x
        cmp c_txh,x
        beq @y
@left:  lda c_x,x
        bne @l
        dec c_xh,x
@l:     dec c_x,x
        inc moved
        jmp @y
@right: inc c_x,x
        bne @r
        inc c_xh,x
@r:     inc moved
@y:     lda c_y,x
        cmp c_ty,x
        beq @done
        bcc @down
        dec c_y,x
        inc moved
        jmp @done
@down:  inc c_y,x
        inc moved
@done:  lda moved
        bne @moving
        sec                     ; there
        rts
@moving: clc
        rts

; Fire: Kim's arms go up, and every crab within SHOO_REACH of her, in x
; and in y (from her middle to its middle), runs to the sea. If it carries an
; egg, the egg goes back to its nest.
shoo:
        lda #SFX_SHOO
        jsr sound_fx
        lda #SHOO_FRAMES
        sta shoo_timer
shoo_enemies:                   ; (Kim's touch, while they stand still)
        lda #SHOO_REACH
        sta reach_x
        sta reach_y
        lda #6
        sta dy_off
        ldx #NCRABS-1
@c:     lda c_state,x
        beq @next
        cmp #C_FLEE
        beq @next
        jsr crab_near
        bcc @next
        jsr crab_kick           ; it tumbles away from Kim
        lda c_big,x             ; medium: the 4th time it flees
        beq @sm
        inc c_hits,x
        lda c_hits,x
        cmp #MCRAB_HITS
        bcs @flee
        lda #C_GO               ; (and walks back to its nest)
        sta c_state,x
        bne @next
@sm:    lda c_state,x
        cmp #C_CARRY
        bne @flee
        ldy c_nest,x            ; the egg goes back
        lda n_eggs,y
        clc
        adc #1
        sta n_eggs,y
        jsr draw_nest
        inc eggs
        lda #1
        sta hud_dirty
        lda #SFX_BACK
        jsr sound_fx
        jsr egg_rescued
@flee:  lda #C_FLEE
        sta c_state,x
@next:  dex
        bpl @c
        lda v_state             ; the vulture: diving, eating or hopping
        cmp #V_DIVE
        beq @v
        cmp #V_EAT
        beq @v
        cmp #V_HOP
        bne @done
@v:     lda v_x
        sta ox
        lda v_x+1
        sta ox+1
        lda v_y
        sta oy
        lda #3                  ; its middle is 6 rows down, Kim's 9
        sta dy_off
        jsr obj_near
        bcc @done
        inc v_hits              ; the VULT_HITS-th shoo: it flies away
        lda v_hits
        cmp #VULT_HITS
        bcs @away
        lda v_state
        cmp #V_DIVE
        bne @hop
        lda v_y                 ; diving: it pulls up, and comes down again
        sec
        sbc #VULT_PULL
        bcc @top
        cmp #8
        bcs @py
@top:   lda #8
@py:    sta v_y
        jmp shoo_jaguar
@hop:   lda #V_HOP              ; on the nest: it hops off, and back
        sta v_state
        lda #HOP_FRAMES
        sta v_timer
        jmp shoo_jaguar
@away:  lda #V_FLEE
        sta v_state
        lda v_back              ; chased off the first time: it comes back
        bne @done               ; to the same nest, soon
        lda #1
        sta v_back
        lda #<VULT_BACK_FRAMES
        sta vult_timer
        lda #>VULT_BACK_FRAMES
        sta vult_timer+1
@done:  jmp shoo_jaguar

; A crab at Kim's feet pinches her: half speed for PINCH_FRAMES, and no
; other pinch meanwhile.
check_pinch:
        lda down_guard
        beq @g
        dec down_guard
@g:     lda down_timer          ; knocked down: nothing else meanwhile
        beq @up
        dec down_timer
        bne @rts
        lda #KNOCK_GUARD
        sta down_guard
@rts:   rts
@up:    lda arm_timer
        beq @arm
        dec arm_timer
@arm:   lda frozen              ; standing still: they hurt no one, and
        beq @hurt               ; touched they go as if shooed
        lda pinch_timer
        beq @t
        dec pinch_timer
@t:     jmp shoo_enemies
@hurt:  jsr check_knock
        bcc @nk
        rts
@nk:    lda pinch_timer
        beq @check
        dec pinch_timer
        rts
@check: jsr check_peck
        bcc @crabs
        rts
@crabs: lda #PINCH_X
        sta reach_x
        lda #PINCH_Y
        sta reach_y
        lda #12                 ; her feet: 12 pixels below the crab's top
        sta dy_off
        ldx #NCRABS-1
@c:     lda c_state,x
        beq @next
        cmp #C_FLEE
        beq @next
        lda c_kick,x            ; tumbling: it pinches no one
        bne @next
        jsr crab_near
        bcc @next
        lda #SFX_PINCH
        jsr sound_fx
        lda #PINCH_FRAMES
        sta pinch_timer
        rts
@next:  dex
        bpl @c
        rts

; An eating vulture pecks Kim if she comes in front of it, from its left
; (it faces left): half speed and no shooing for PECK_FRAMES. C = 1 if so.
check_peck:
        lda v_state
        cmp #V_EAT
        bne @no
        lda v_x
        sta ox
        lda v_x+1
        sta ox+1
        lda v_y
        sta oy
        lda #PECK_X
        sta reach_x
        lda #PECK_Y
        sta reach_y
        lda #3
        sta dy_off
        jsr obj_near
        bcc @no
        lda kim_x               ; in front: kim_x + 8 < v_x (from above or
        clc                     ; below, she may still shoo it)
        adc #8
        sta tmp
        lda kim_x+1
        adc #0
        sta tmp+1
        lda tmp
        cmp v_x
        lda tmp+1
        sbc v_x+1
        bcs @no
        lda #SFX_CAW
        jsr sound_fx
        lda #PECK_FRAMES
        sta pinch_timer
        sta arm_timer
        sec
        rts
@no:    clc
        rts

; The vulture has landed: if Kim is close (she did not shoo it in its dive,
; or missed it), it pushes her away (PUSH_FRAMES in move_kim) and slows her
; down.
land_push:
        lda v_x
        sta ox
        lda v_x+1
        sta ox+1
        lda v_y
        sta oy
        lda #LAND_X
        sta reach_x
        lda #LAND_Y
        sta reach_y
        lda #3
        sta dy_off
        jsr obj_near
        bcc @no
        lda kim_x               ; away from it: left if she is on its left
        cmp v_x
        lda kim_x+1
        sbc v_x+1
        lda #0
        rol
        sta push_dir            ; 0 left, 1 right
        lda #PUSH_FRAMES
        sta push_timer
        lda #LAND_FRAMES
        sta pinch_timer
        lda #SFX_PINCH
        jsr sound_fx
@no:    rts

; --- Kim's yell ------------------------------------------------------------------

; In the interrupt, P_PLAY: fire held, count the stick's changes between
; left and right; the 4th within the window starts the yell.
check_gesture:
        lda joy
        and #$10
        bne @held
@reset: lda #0
        sta g_count
        sta g_last
        rts
@held:  lda g_window            ; too slow: start again
        beq @w
        dec g_window
        beq @reset
@w:     lda joy
        and #$0C                ; left ($04) or right ($08), not both
        cmp #$04
        beq @h
        cmp #$08
        bne @r
@h:     cmp g_last
        beq @r
        sta g_last
        lda #YELL_WINDOW
        sta g_window
        inc g_count
        lda g_count
        cmp #4
        bcc @r
        lda #0
        sta g_count
        sta g_last
        jmp start_yell
@r:     rts

; "Non si fa!": if she has one, Kim stops with her arms up, the music and
; the effects stop, and CIA 2's timer A plays her voice, a sample an NMI.
start_yell:
        lda yells
        beq @r
        dec yells
        jsr draw_yell
        lda #YELL_FRAMES
        sta yell_timer
        sta shoo_timer          ; arms up, all along
        lda #0
        sta sfx_active
        sta SID+4               ; every voice off
        sta SID+11
        sta SID+18
        jsr stop_music
        lda NMI_VECTOR          ; the NMI is ours for a while
        sta old_nmi
        lda NMI_VECTOR+1
        sta old_nmi+1
        lda #<voice
        sta vp+1
        lda #>voice
        sta vp+2
        lda #<nmi_voice
        sta NMI_VECTOR
        lda #>nmi_voice
        sta NMI_VECTOR+1
        lda #<VOICE_TIMER
        sta CIA2_TALO
        lda #>VOICE_TIMER
        sta CIA2_TAHI
        lda CIA2_ICR            ; (a pending one away)
        lda #$81                ; timer A's NMI on
        sta CIA2_ICR
        lda #$11                ; load it, run, again and again
        sta CIA2_CRA
@r:     rts

; NMI (via the KERNAL's $FE43: sei, jmp ($0318)): the next sample into the
; volume register. About 50 cycles of every 126, while the game waits.
nmi_voice:
        pha
        lda CIA2_ICR            ; acknowledge
vp:     lda voice               ; (the address moves on: self-modified)
        sta SID_VOL
        inc vp+1
        bne @e
        inc vp+2
@e:     lda vp+1
        cmp #<voice_end
        bne @x
        lda vp+2
        cmp #>voice_end
        bne @x
        lda #$7F                ; the end: no more NMIs, the volume back
        sta CIA2_ICR
        lda #0
        sta CIA2_CRA
        lda #$0F
        sta SID_VOL
@x:     pla
        rti

; The voice off (if it plays) and the NMI vector back to the KERNAL's.
stop_voice:
        lda #$7F
        sta CIA2_ICR
        lda #0
        sta CIA2_CRA
        lda CIA2_ICR
        lda old_nmi+1           ; (0: never taken)
        beq @v
        sta NMI_VECTOR+1
        lda old_nmi
        sta NMI_VECTOR
        lda #0
        sta old_nmi+1
@v:     lda #$0F
        sta SID_VOL
        rts

; Every frame, at the top of the interrupt: the beach's colour (a white
; flash every 4 frames while she yells), and the yell's end: the enemies
; stand still, the music again.
yell_tick:
        ldx sand_col
        lda yell_timer
        beq @col
        and #4
        beq @col
        ldx #C_WHITE
@col:   stx beach_col
        lda yell_timer
        beq @r
        dec yell_timer
        bne @r
        jsr stop_voice
        lda #0                  ; arms down
        sta shoo_timer
        lda #<FREEZE_FRAMES
        sta freeze_timer
        lda #>FREEZE_FRAMES
        sta freeze_timer+1
        lda #1
        sta frozen
        lda music_on
        beq @r
        lda cur_song
        sta song_req
        lda #1
        sta mus_surprise
@r:     rts

; In the second part of the interrupt, P_PLAY: frozen = 1 while the enemies
; stand still.
freeze_tick:
        lda freeze_timer
        ora freeze_timer+1
        sta frozen
        beq @r
        lda freeze_timer
        bne @d
        dec freeze_timer+1
@d:     dec freeze_timer
@r:     rts

; A small crab's egg taken back: a bar of the yell's battery; YELL_EGGS
; of them give the yell back.
egg_rescued:
        inc night_back          ; (for the night's points)
        lda yells
        bne @r
        inc rescued
        lda rescued
        cmp #YELL_EGGS
        bcc draw_yell
        lda #0
        sta rescued
        lda #1
        sta yells
        jmp draw_yell
@r:     rts

; The yell's battery in the status line, on both screens: full and green
; when the yell is ready, else as many bars as the eggs taken back, white.
        .assert YELL_EGGS = 3, error, "the battery has 3 bars"
draw_yell:
        ldx #C_WHITE|8          ; (8: a multicolour cell)
        lda rescued
        ldy yells
        beq @s
        ldx #C_GREEN|8
        lda #3
@s:     stx COLORRAM+YELL_COL
        clc
        adc #CH_BATTERY
        sta SCREEN+YELL_COL
        sta SCREEN2+YELL_COL
        rts

; --- the hatchlings ---------------------------------------------------------------

; At dawn: from every nest with eggs in the window (up to NHATCH of them),
; a group of hatchlings, one sprite (2-7), as many as its eggs, sets off for
; the sea, one group every HATCH_GAP frames.
start_hatch:
        lda #%11111110          ; sprites 2-7: multicolour, not expanded, in
        sta SPR_MC              ; front of everything
        lda #0
        sta SPR_PRIO
        sta SPR_XEXP
        sta SPR_YEXP
        sta h_count
        ldx #NHATCH-1           ; their shells: brown
        lda #C_BROWN
@c:     sta SPR2_COL,x
        dex
        bpl @c
        ldy #0
@n:     cpy nests
        bcs @done
        lda n_eggs,y
        beq @next
        lda n_lost,y
        bne @next
        lda n_col,y             ; in the window: column - front_coarse 0-38
        sec
        sbc front_coarse
        cmp #39
        bcs @next
        ldx h_count
        tya
        sta h_nest,x
        lda n_eggs,y
        sta h_n,x
        lda #0                  ; x = column * 8 - 4
        sta h_xh,x
        lda n_col,y
        asl
        rol h_xh,x
        asl
        rol h_xh,x
        asl
        rol h_xh,x
        sec
        sbc #4
        sta h_x,x
        bcs @nb
        dec h_xh,x
@nb:    lda n_row,y             ; y = row * 8 - 4
        asl
        asl
        asl
        sec
        sbc #4
        sta h_y,x
        txa                     ; it sets off after (its number + 1) * HATCH_GAP
        clc
        adc #1
        sta mtmp
        lda #0
@g:     clc
        adc #HATCH_GAP
        dec mtmp
        bne @g
        sta h_wait,x
        lda #0
        sta h_anim,x
        inc h_count
        lda h_count
        cmp #NHATCH
        bcs @done
@next:  iny
        bne @n
@done:  rts

; Every frame of P_HATCH: each group waits for its turn (then its nest is
; empty, and a blip), then runs down a pixel a frame until the water.
update_hatch:
        ldx h_count
        bne @g
        rts
@g:     dex
        lda h_n,x
        beq @next               ; in the sea already
        lda h_wait,x
        beq @run
        dec h_wait,x
        bne @next
        ldy h_nest,x            ; off: the nest is empty
        lda #0
        sta n_eggs,y
        jsr draw_nest
        lda #SFX_BACK
        jsr sound_fx
        jmp @next
@run:   inc h_anim,x
        inc h_y,x
        lda h_y,x
        cmp #HATCH_SEA
        bcc @next
        lda #0                  ; in the water
        sta h_n,x
@next:  txa
        bne @g
        rts

; In update_sprites, in P_HATCH: the running groups, sprite 2 + their
; number, the frame for their size, flippers every 8 frames.
hatch_sprites:
        lda phase
        cmp #P_HATCH
        bne @r
        ldx h_count
        bne @g
@r:     rts
@g:     dex
        stx hx
        lda h_n,x
        beq @next
        lda h_wait,x
        bne @next
        lda h_n,x               ; frame: (n - 1) * 2 + flippers
        sec
        sbc #1
        asl
        sta tmp
        lda h_anim,x
        lsr
        lsr
        lsr
        and #1
        ora tmp
        clc
        adc #SPRBASE + FR_HATCH
        sta SPRPTR+2,x
        sta SPRPTR2+2,x
        lda h_x,x
        pha
        lda h_xh,x
        tax
        pla
        jsr sprite_x
        ldx hx
        cpy #0
        bne @next               ; out of the window
        pha
        txa
        asl
        tay                     ; its registers from SPR0_X + 4
        pla
        sta SPR0_X+4,y
        lda h_y,x
        clc
        adc #50
        sta SPR0_Y+4,y
        lda ena
        ora hatch_bit,x
        sta ena
        lda sxh
        beq @next
        lda msb
        ora hatch_bit,x
        sta msb
@next:  ldx hx
        txa
        bne @g
        rts

hatch_bit:  .byte %00000100, %00001000, %00010000, %00100000, %01000000, %10000000

; --- the music's mood -----------------------------------------------------------

; Every frame of play: what the music should do (sound.s applies it at the
; next bar): the tense drums with TENSE_COUNT enemies on the beach or more,
; the jaguar's bass while it is out, quicker in the last 10 s of dawn.
music_mood:
        ldy #0                  ; the enemies
        ldx #NCRABS-1
@c:     lda c_state,x
        beq @cn
        cmp #C_FLEE
        beq @cn
        iny
@cn:    dex
        bpl @c
        lda v_state
        cmp #V_DIVE
        bcc @nv
        cmp #V_FLEE
        beq @nv
        iny
@nv:    lda #0
        sta mus_want_jag
        jsr jag_active
        bcs @nj
        iny
        inc mus_want_jag
@nj:    lda #0
        cpy #TENSE_COUNT
        bcc @t
        lda #1
@t:     sta mus_want_tense
        lda #0                  ; the rush: dawn, its last 10 s
        ldx step
        cpx #3
        bne @r
        ldx clock+1
        cpx #>RUSH_CLOCK
        bcc @r
        bne @rush
        ldx clock
        cpx #<RUSH_CLOCK
        bcc @r
@rush:  lda #1
@r:     sta mus_rush
        rts

; --- warnings ------------------------------------------------------------------

; Every frame of play: a nest an enemy is eating or digging blinks, its
; eggs on and off every 16 frames (n_blink: off now); when the enemy goes,
; its eggs come back.
nests_attacked:
        lda sea_tick            ; only every 16 frames, when they blink
        and #NEST_BLINK
        beq @go
        rts
@go:    ldy nests
        bne @n
        rts
@n:     dey
        jsr nest_attacked
        bcs @att
        lda n_blink,y           ; no longer: eggs back
        beq @next
        lda #0
        sta n_blink,y
        jsr draw_nest
        jmp @next
@att:   lda n_blink,y           ; on <-> off
        eor #1
        sta n_blink,y
        beq @on
        lda n_eggs,y            ; off: drawn as if empty
        pha
        lda #0
        sta n_eggs,y
        jsr draw_nest
        pla
        sta n_eggs,y
        jmp @next
@on:    jsr draw_nest
@next:  cpy #0
        bne @n
        rts

; C = 1 if nest Y (with eggs) is being eaten or dug: a crab at it (C_GRAB),
; the vulture on it (V_EAT, V_HOP), the jaguar digging it. Y kept.
nest_attacked:
        lda n_eggs,y
        beq @no
        tya
        ldx #NCRABS-1
@c:     ldy c_state,x
        cpy #C_GRAB
        bne @cn
        cmp c_nest,x
        beq @yes
@cn:    dex
        bpl @c
        ldy v_state
        cpy #V_EAT
        beq @v
        cpy #V_HOP
        bne @j
@v:     cmp v_nest
        beq @yes
@j:     ldy j_state
        cpy #J_DIG
        bne @no2
        cmp j_nest
        beq @yes
@no2:   tay
@no:    clc
        rts
@yes:   tay
        sec
        rts

; --- the jaguar ----------------------------------------------------------------

; ox, oy: the jaguar for obj_near: its middle against Kim's (24 of its 48
; pixels, 12 of hers), its body's top half against hers
jag_obj:
        lda j_x
        clc
        adc #12
        sta ox
        lda j_x+1
        adc #0
        sta ox+1
        lda j_y
        sta oy
        lda #0
        sta dy_off
        rts

; C = 1 if the jaguar is on the beach, near enough to matter: walking to a
; nest, digging or backing off
jag_active:
        lda j_state
        cmp #J_COME
        bcc @no
        cmp #J_BACK+1
        rts                     ; C = 0: J_COME to J_BACK
@no:    sec
        rts

; Once a night if tonight's pace says so (PF_JAGUAR), at pre-dawn, j_timer
; frames into it: out of the jungle, towards a nest with eggs. It comes from the
; side it faces, so that its head ends over the nest.
spawn_jaguar:
        lda j_state
        bne @r
        lda jag_force           ; called with J: now
        bne @go
        lda pace+P_FLAGS
        and #PF_JAGUAR
        beq @r
        lda step
        cmp #JAG_STEP
        bne @r
        lda j_timer
        bne @d
        lda j_timer+1
        beq @go
        dec j_timer+1
@d:     dec j_timer
@r:     rts
@go:    jsr pick_nest
        bcs @got
        lda #50                 ; no eggs: again in 1 s
        sta j_timer
        rts
@got:   sty j_nest
        lda #0
        sta jag_force
        jsr rand
        and #1
        sta j_face              ; 0 right, 1 left
        lda #0                  ; the nest's x, + 2 (left) or - 34 (right):
        sta j_tx+1              ; the head over it
        lda n_col,y
        asl
        rol j_tx+1
        asl
        rol j_tx+1
        asl
        rol j_tx+1
        ldx j_face
        clc
        adc jag_head,x
        sta j_tx
        lda j_tx+1
        adc jag_head_h,x
        sta j_tx+1
        bpl @x0                 ; not left of 0, ...
        lda #0
        sta j_tx
        sta j_tx+1
@x0:    jsr jag_xmax            ; ... nor right of the beach
        lda tmp
        cmp j_tx
        lda tmp+1
        sbc j_tx+1
        bcs @x1
        lda tmp
        sta j_tx
        lda tmp+1
        sta j_tx+1
@x1:    lda n_row,y             ; its feet by the nest's bottom
        asl
        asl
        asl
        sec
        sbc #10
        sta j_ty
        lda j_tx                ; it starts 48 pixels behind, up in the
        sec                     ; jungle (within the beach)
        sbc jag_from,x
        sta j_x
        lda j_tx+1
        sbc jag_from_h,x
        sta j_x+1
        bpl @s0
        lda #0
        sta j_x
        sta j_x+1
@s0:    lda tmp
        cmp j_x
        lda tmp+1
        sbc j_x+1
        bcs @s1
        lda tmp
        sta j_x
        lda tmp+1
        sta j_x+1
@s1:    lda #JAG_Y0
        sta j_y
        lda #0
        sta j_hits
        sta j_anim
        lda #J_EYES             ; first its eyes in the jungle, and a growl
        sta j_state
        lda #JAG_EYES_FRAMES
        sta j_timer
        lda #SFX_GROWL
        jmp sound_fx

; J (for testing): the jaguar now, whatever the night and the light, if it
; is not on the beach already.
call_jaguar:
        jsr jag_active
        bcc @r
        lda #J_NONE
        sta j_state
        sta j_timer
        sta j_timer+1
        lda #1
        sta jag_force
@r:     rts

; tmp = the jaguar's largest x: the beach's width - 48 = x_max - 24
jag_xmax:
        lda x_max
        sec
        sbc #24
        sta tmp
        lda x_max+1
        sbc #0
        sta tmp+1
        rts

; The jaguar on the beach: to its nest, dig, back off, flee.
update_jaguar:
        lda frozen              ; standing still, unless shooed
        beq @nfz
        lda j_state
        cmp #J_BACK
        bcs @nfz
        rts
@nfz:   jsr jag_active
        bcc @on
        lda j_state
        cmp #J_EYES
        beq @eyes
        cmp #J_FLEE
        beq @fl
        rts
@fl:    jmp @flee
@eyes:  inc j_anim              ; the eyes: then out of the jungle
        dec j_timer
        bne @er
        lda #J_COME
        sta j_state
@er:    rts
@on:    jsr jag_scares
        lda j_state
        inc j_anim
        cmp #J_COME
        bne @nc
        jsr jag_step            ; a pixel towards the nest, in x and in y
        bcc @r
        lda #J_DIG
        sta j_state
        lda #JAG_DIG_FRAMES
        sta j_timer
@r:     rts
@nc:    cmp #J_DIG
        bne @back
        ldy j_nest
        lda n_eggs,y
        beq @go                 ; nothing left there
        dec j_timer
        bne @r
        lda #JAG_DIG_FRAMES
        sta j_timer
        lda n_eggs,y            ; an egg less
        sec
        sbc #1
        sta n_eggs,y
        jsr draw_nest
        dec eggs
        lda #1
        sta hud_dirty
        lda #SFX_STEAL
        jsr sound_fx
        lda n_eggs,y
        bne @r
        lda n_lost,y            ; dug out: the nest is lost
        bne @go
        lda #1
        sta n_lost,y
        jsr lose_life
@go:    lda #J_FLEE
        sta j_state
        rts
@back:  lda j_y                 ; J_BACK: up, for JAG_BACK_FRAMES
        cmp #JAG_Y0+1
        bcc @bt
        dec j_y
@bt:    dec j_timer
        bne @r
        lda #J_COME
        sta j_state
        rts
@flee:  inc j_anim              ; 2 pixels a frame, into the jungle
        lda j_y
        sec
        sbc #2
        sta j_y
        bcc @gone
        cmp #JAG_Y0
        bcs @r2
@gone:  lda #J_DONE
        sta j_state
@r2:    rts

; One pixel towards the jaguar's target, in x and in y; it faces the way it
; walks. C = 1 when it is there.
jag_step:
        lda #0
        sta moved
        lda j_x
        cmp j_tx
        lda j_x+1
        sbc j_tx+1
        bcc @right
        lda j_x
        cmp j_tx
        bne @left
        lda j_x+1
        cmp j_tx+1
        beq @y
@left:  lda j_x
        bne @l
        dec j_x+1
@l:     dec j_x
        lda #1
        sta j_face
        inc moved
        bne @y
@right: inc j_x
        bne @r
        inc j_x+1
@r:     lda #0
        sta j_face
        inc moved
@y:     lda j_y
        cmp j_ty
        beq @done
        bcc @down
        dec j_y
        inc moved
        bne @done
@down:  inc j_y
        inc moved
@done:  lda moved
        bne @moving
        sec
        rts
@moving: clc
        rts

; Fire, at the end of shoo: the jaguar within JAG_SHOO_X backs off; the
; second time it goes back into the jungle.
shoo_jaguar:
        jsr jag_active
        bcs @r
        jsr jag_obj
        lda #JAG_SHOO_X
        sta reach_x
        lda #JAG_SHOO_Y
        sta reach_y
        jsr obj_near
        bcc @r
        inc j_hits
        lda j_hits
        cmp #JAG_HITS
        bcs @flee
        lda #J_BACK
        sta j_state
        lda #JAG_BACK_FRAMES
        sta j_timer
        rts
@flee:  lda #J_FLEE
        sta j_state
@r:     rts

; Kim too close to the jaguar: knocked down for KNOCK_FRAMES (no walking,
; no shooing). C = 1 if so.
check_knock:
        lda down_guard
        bne @no
        jsr jag_active
        bcs @no
        jsr jag_obj
        lda #JAG_HIT_X
        sta reach_x
        lda #JAG_HIT_Y
        sta reach_y
        jsr obj_near
        bcc @no
        lda #KNOCK_FRAMES
        sta down_timer
        lda #0
        sta shoo_timer
        sta push_timer
        lda #SFX_PINCH
        jsr sound_fx
        sec
        rts
@no:    clc
        rts

; The jaguar's two sprites (6, the left half, and 7), in update_sprites:
; walking or digging, legs every 8 frames, facing right or left.
jaguar_sprites:
        lda j_state
        beq @out
        cmp #J_DONE
        bne @in
@out:   rts
@in:    cmp #J_EYES
        bne @body
        lda #JAG_BITS & $80     ; the eyes: sprite 6, in front of the leaves
        sta SPR_PRIO
        lda j_anim              ; open, but closed 4 frames in 32
        and #31
        cmp #4
        bcc @out
        lda #SPRBASE + FR_EYES
        sta SPRPTR+6
        sta SPRPTR2+6
        lda j_y
        clc
        adc #52
        sta SPR0_Y+12
        lda j_face              ; over its head: right 30, left -4
        tay
        lda j_x
        clc
        adc eyes_dx,y
        pha
        lda j_x+1
        adc eyes_dxh,y
        tax
        pla
        jsr sprite_x
        cpy #0
        bne @out
        sta SPR0_X+12
        lda sxh
        beq @ee
        lda msb
        ora #%01000000
        sta msb
@ee:    lda ena
        ora #%01000000
        sta ena
        rts
@body:  lda #JAG_BITS           ; the body: behind the leaves
        sta SPR_PRIO
        lda j_anim
        lsr
        lsr
        lsr
        and #1
        sta tmp
        lda j_state
        cmp #J_DIG
        bne @w
        lda tmp
        ora #2
        sta tmp
@w:     lda j_face
        beq @f
        lda tmp
        ora #4
        sta tmp
@f:     lda tmp                 ; 2 frames each: left half, right half
        asl
        clc
        adc #SPRBASE + FR_JAG
        sta SPRPTR+6
        sta SPRPTR2+6
        adc #1
        sta SPRPTR+7
        sta SPRPTR2+7
        lda j_y
        clc
        adc #50
        sta SPR0_Y+12
        sta SPR0_Y+14
        lda j_x
        ldx j_x+1
        jsr sprite_x
        cpy #0
        bne @h2
        sta SPR0_X+12
        lda sxh
        beq @e1
        lda msb
        ora #%01000000
        sta msb
@e1:    lda ena
        ora #%01000000
        sta ena
@h2:    lda j_x
        clc
        adc #24
        pha
        lda j_x+1
        adc #0
        tax
        pla
        jsr sprite_x
        cpy #0
        bne @r
        sta SPR0_X+14
        lda sxh
        beq @e2
        lda msb
        ora #%10000000
        sta msb
@e2:    lda ena
        ora #%10000000
        sta ena
@r:     rts

; Crab X tumbling: 2 pixels left or right, inside the beach.
crab_tumble:
        lda c_kdir,x
        bne @r
        lda c_x,x               ; left, not past 0
        sec
        sbc #2
        tay
        lda c_xh,x
        sbc #0
        bcc @r0
        sta c_xh,x
        tya
        sta c_x,x
@r0:    rts
@r:     lda c_x,x               ; right, not past x_max
        clc
        adc #2
        sta tmp
        lda c_xh,x
        adc #0
        sta tmp+1
        lda x_max
        cmp tmp
        lda x_max+1
        sbc tmp+1
        bcc @r1
        lda tmp
        sta c_x,x
        lda tmp+1
        sta c_xh,x
@r1:    rts

; Crab X shooed: it tumbles KICK_FRAMES frames away from Kim, right if her
; middle is left of its middle, else left (update_crabs moves it).
crab_kick:
        lda #KICK_FRAMES
        sta c_kick,x
        lda kim_x
        cmp c_x,x
        lda kim_x+1
        sbc c_xh,x
        lda #0                  ; C = 0: Kim on its left, it goes right
        rol
        eor #1
        sta c_kdir,x            ; 1 right, 0 left
        rts

; C = 1 if crab X is within reach_x of Kim in x and within reach_y in y,
; comparing kim_y + dy_off with the crab's y.
crab_near:
        lda c_x,x
        sta ox
        lda c_xh,x
        sta ox+1
        lda c_y,x
        sta oy
        ; and on into obj_near

; C = 1 if the sprite at ox, oy is within reach_x of Kim in x and within
; reach_y in y, comparing kim_y + dy_off with oy.
obj_near:
        lda kim_x               ; |kim_x - ox|
        sec
        sbc ox
        sta tmp
        lda kim_x+1
        sbc ox+1
        bpl @px
        eor #$FF                ; negative: negate the 16 bits
        sta tmp+1
        lda tmp
        eor #$FF
        clc
        adc #1
        sta tmp
        lda tmp+1
        adc #0
@px:    bne @far                ; 256 or more
        lda tmp
        cmp reach_x
        bcs @far
        lda kim_y               ; |kim_y + dy_off - oy|
        clc
        adc dy_off
        sec
        sbc oy
        bpl @py
        eor #$FF
        clc
        adc #1
@py:    cmp reach_y
        bcs @far
        sec
        rts
@far:   clc
        rts

; C = 1 and Y = a nest that still has eggs, looking from a random one on;
; C = 0 if there is none.
pick_nest:
        lda nests
        beq @none
        jsr rand                ; a nest at random, 0 to nests - 1 (not
        and #NESTS_MAX-1        ; 0-7 then on to the next with eggs: that
@mod:   cmp nests               ; picked the first nest 7 times in 8
        bcc @in                 ; with 2 nests)
        sbc nests
        bcs @mod
@in:    tay
        lda #NESTS_MAX
        sta tmp
@nest:  cpy nests
        bcs @skip
        lda n_eggs,y
        bne @got
@skip:  iny
        tya
        and #NESTS_MAX-1
        tay
        dec tmp
        bne @nest
@none:  clc
        rts
@got:   sec
        rts

; --- the vulture ----------------------------------------------------------------------

; Every VULT_FRAMES from first light, if there is no vulture, a new one picks
; a nest with eggs; its shadow starts VULT_SHADOW_FROM pixels to the left or
; to the right of the nest.
spawn_vulture:
        lda step
        cmp #VULT_FIRST_STEP
        bcc @no
        lda v_state
        bne @no
        lda vult_timer
        bne @dec
        dec vult_timer+1
@dec:   dec vult_timer
        lda vult_timer
        ora vult_timer+1
        beq @spawn
@no:    rts
@spawn: lda #0                  ; the next one: first light, a pass
        sta v_pass              ; every VULT_PASS_FRAMES in the first 15 s,
        lda step                ; then VULT_FRAMES; dawn: tonight's pace
        cmp #3
        bcs @dawn
        lda clock+1
        cmp #VULT_PASS_CLOCK
        bcs @land
        inc v_pass
        lda #<VULT_PASS_FRAMES
        sta vult_timer
        lda #>VULT_PASS_FRAMES
        sta vult_timer+1
        jmp @pick
@land:  lda #<VULT_FRAMES
        sta vult_timer
        lda #>VULT_FRAMES
        sta vult_timer+1
        jmp @pick
@dawn:  lda pace+P_VULT3
        sta vult_timer
        lda #0
        sta vult_timer+1
        asl vult_timer
        rol vult_timer+1
        asl vult_timer
        rol vult_timer+1
@pick:  lda v_back              ; back after being chased off: the same nest,
        cmp #1                  ; if it still has eggs (once: then v_back 2)
        bne @fresh
        inc v_back
        lda #0
        sta v_pass
        ldy v_nest
        lda n_eggs,y
        beq @fresh
        lda n_lost,y
        beq @pk
@fresh: lda #0
        sta v_back
        jsr pick_nest
        bcs @pk
        rts
@pk:    sty v_nest
        lda #0                  ; where it lands: x = column * 8 - 4, y = its
        sta v_tx+1              ; feet on the nest's row
        lda n_col,y
        asl                     ; column * 8: up to 952 on the widest beach
        rol v_tx+1
        asl
        rol v_tx+1
        asl
        rol v_tx+1
        sec
        sbc #4
        sta v_tx
        bcs @nb
        dec v_tx+1
@nb:    lda n_row,y
        asl
        asl
        asl
        sec
        sbc #10
        sta v_ty
        clc                     ; the shadow, on the ground: 8 pixels lower
        adc #8
        sta s_y
        jsr rand                ; from the left or from the right
        bmi @right
        lda v_tx                ; left: tx - VULT_SHADOW_FROM, at least 0
        sec
        sbc #VULT_SHADOW_FROM
        sta s_x
        lda v_tx+1
        sbc #0
        sta s_x+1
        bcs @go
        lda #0
        sta s_x
        sta s_x+1
        beq @go
@right: lda v_tx                ; right: tx + VULT_SHADOW_FROM, at most x_max
        clc
        adc #VULT_SHADOW_FROM
        sta s_x
        lda v_tx+1
        adc #0
        sta s_x+1
        lda s_x
        cmp x_max
        lda s_x+1
        sbc x_max+1
        bcc @go
        lda x_max
        sta s_x
        lda x_max+1
        sta s_x+1
@go:    lda #SFX_CAW            ; its cry: the shadow is coming
        jsr sound_fx
        lda #0
        sta v_hits
        lda #V_SHADOW
        sta v_state
@done:  rts

; The vulture: the shadow glides to the nest, the bird dives, eats, flies away.
update_vulture:
        lda v_state
        bne @on
@out:   rts
@on:    ldy frozen              ; standing still (in the air too), unless
        beq @nfz                ; shooed
        cmp #V_FLEE
        bne @out
@nfz:   inc v_anim
        cmp #V_SHADOW
        bne @nsh
        jmp @shadow
@nsh:   cmp #V_DIVE
        bne @ndv
        jmp @dive
@ndv:   cmp #V_EAT
        bne @nheat
        jmp @eat
@nheat: cmp #V_HOP
        bne @flee
        dec v_timer             ; V_HOP: up HOP_UP pixels, a pause, down
        lda v_timer
        beq @back
        cmp #HOP_FRAMES - HOP_UP
        bcc @hdown
        dec v_y
        rts
@hdown: cmp #HOP_UP+1
        bcs @hr
        inc v_y
@hr:    rts
@back:  lda #V_EAT              ; on the nest again: at once
        sta v_state
        lda #EAT_FIRST
        sta v_timer
        rts
@flee:  lda v_y                 ; V_FLEE: up and to the right, out of sight
        sec
        sbc #2
        sta v_y
        bcc @gone
        cmp #4
        bcc @gone
        inc v_x
        bne @r
        inc v_x+1
@r:     rts
@gone:  lda #V_NONE
        sta v_state
        rts
@shadow: lda s_x                ; one pixel a frame towards the nest
        cmp v_tx
        bne @move
        lda s_x+1
        cmp v_tx+1
        beq @over
@move:  lda s_x
        cmp v_tx
        lda s_x+1
        sbc v_tx+1
        bcc @sr
        lda s_x                 ; s_x > v_tx: left
        bne @sl
        dec s_x+1
@sl:    dec s_x
        rts
@sr:    inc s_x
        bne @r2
        inc s_x+1
@r2:    rts
@over:  ldx #NCRABS-1           ; a crab on its nest: it circles, waits
@wc:    lda c_state,x
        cmp #C_GO
        beq @wc1
        cmp #C_GRAB
        bne @wn
@wc1:   lda c_nest,x
        cmp v_nest
        bne @wn
        lda s_x                 ; 8 pixels on: it glides back, and again
        clc
        adc #8
        sta s_x
        bcc @wr
        inc s_x+1
@wr:    rts
@wn:    dex
        bpl @wc
        lda v_pass              ; only passing: it flies on, away
        beq @dive0
        lda #0
        sta v_pass
        lda s_x
        sta v_x
        lda s_x+1
        sta v_x+1
        lda #20
        sta v_y
        lda #V_FLEE
        sta v_state
        rts
@dive0: lda v_tx                ; over the nest: the bird comes down
        sta v_x
        lda v_tx+1
        sta v_x+1
        lda v_ty
        sec
        sbc #VULT_DIVE
        bcc @top
        cmp #8
        bcs @y0
@top:   lda #8
@y0:    sta v_y
        lda #V_DIVE
        sta v_state
        rts
@dive:  inc v_y                 ; one pixel a frame
        lda v_y
        cmp v_ty
        bcc @r3
        lda #V_EAT              ; landed: an egg at once
        sta v_state
        lda #EAT_FIRST
        sta v_timer
        jmp land_push
@r3:    rts
@eat:   ldy v_nest
        lda n_eggs,y
        beq @fly                ; nothing left: off it goes
        dec v_timer
        bne @r3
        lda #EAT_FRAMES
        sta v_timer
        lda n_eggs,y            ; one egg less, for good
        sec
        sbc #1
        sta n_eggs,y
        jsr draw_nest
        dec eggs
        lda #1
        sta hud_dirty
        lda #SFX_STEAL
        jsr sound_fx
        lda n_eggs,y
        ora n_lost,y
        bne @r3
        lda #1                  ; the last one: the nest is lost
        sta n_lost,y
        jsr lose_life
@fly:   lda #V_FLEE
        sta v_state
        rts

; Draw nest Y with its eggs, in the map and on the screens (X and Y kept).
draw_nest:
        stx tx
        sty ni
        lda n_col,y
        sta wcol
        lda n_eggs,y            ; left: 0-3 eggs
        cmp #4
        bcc @l
        lda #3
@l:     clc
        adc #CH_NEST_L
        ldx n_row,y
        jsr put_cell
        inc wcol
        lda n_eggs,y            ; right: the 4th to 6th
        sec
        sbc #3
        bcs @r
        lda #0
@r:     clc
        adc #CH_NEST_R
        jsr put_cell
        ldx tx
        rts

; --- sound ----------------------------------------------------------------------------

        .include "sound.s"

; --- data -------------------------------------------------------------------------

        .segment "RODATA"

; the kind of each row: status line, 3 rows of jungle and its edge, 15 of
; sand, the shore and 4 rows of sea
row_kind:
        .byte K_HUD
        .byte K_JUNGLE, K_JUNGLE, K_JUNGLE, K_EDGE
        .byte K_SAND, K_SAND, K_SAND, K_SAND, K_SAND
        .byte K_SAND, K_SAND, K_SAND, K_SAND, K_SAND
        .byte K_SAND, K_SAND, K_SAND, K_SAND, K_SAND
        .byte K_FOAM
        .byte K_SEA, K_SEA, K_SEA, K_SEA

; first character and mask of the variants, by kind (the status line: spaces)
kind_char:
        .byte 32, CH_JUNGLE, CH_EDGE, CH_SAND, CH_FOAM, CH_SEA
kind_mask:
        .byte 0, N_JUNGLE-1, N_EDGE-1, N_SAND-1, N_FOAM-1, N_SEA-1

; the frame (of 8) when each turtle crawls
; rpat[colour * 4 + pixel]: the colour's bits at the pixel of the byte
rpat:       .byte $00, $00, $00, $00
            .byte $40, $10, $04, $01
            .byte $80, $20, $08, $02
            .byte $C0, $30, $0C, $03
; rkeep[colour * 4 + pixel]: the other pixels of the byte
; rowtab[y / 8]: the radar's row; the beach's y 24-151 -> 0-4
rowtab:     .byte 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4
win_left:   .byte $FF, $3F, $0F, $03 ; the window from pixel 0-3 of a character
win_right:  .byte $C0, $F0, $FC, $FF ; ... to pixel 0-3
rkeep:
            .byte $3F, $CF, $F3, $FC
            .byte $3F, $CF, $F3, $FC
            .byte $3F, $CF, $F3, $FC
            .byte $3F, $CF, $F3, $FC

; the light step's colour (colour RAM, hires): night, pre-dawn, first
; light, dawn
sky_colours: .byte C_WHITE, C_CYAN, C_YELLOW, C_YELLOW

slot_frame:
        .byte 0, 2, 4, 6

; the bits of a block's 3 columns in vmask
colbit:
        .byte 1, 2, 4

; the bit of each crab's sprite (2 and 3)
; the jaguar facing right (0) or left (1): its x from the nest's, so that
; its head is over it, and where it starts from
eyes_dx:    .byte <30, <-4          ; the eyes from j_x: facing right, left
eyes_dxh:   .byte >30, >-4
jag_head:   .byte <-34, <2
jag_head_h: .byte >-34, >2
jag_from:   .byte <48, <-48
jag_from_h: .byte >48, >-48

crab_bit:
        .byte %00000100, %00001000

; The pace of the game: a row per night (after the 5th, as the 5th), copied
; into pace by beach_size. A night has four light steps of 30 s, each with
; a character of its own:
;   night        the turtles come up; a few small crabs
;   pre-dawn     the peak: more crabs, medium ones, the jaguar
;   first light  a breath: no more turtles or crabs (those on the beach go
;                back to the sea), vultures' shadows pass, then one lands
;   dawn         the finale: the vultures
pacing:     ;      width lanes mask turtle  crabs at night  at pre-dawn  vultures  flags
            .byte  40,    8,   7,  100,    150, 1,         110, 2,      50,       0
            .byte  60,   12,  15,   88,    130, 2,          95, 2,      45,       PF_MEDIUM
            .byte  80,   16,  15,   75,    115, 2,          85, 2,      40,       PF_MEDIUM | PF_JAGUAR
            .byte 100,   20,  31,   75,    100, 2,          75, 2,      36,       PF_MEDIUM | PF_JAGUAR
            .byte 160,   32,  31,   62,     80, 2,          55, 2,      28,       PF_MEDIUM | PF_JAGUAR

; the rows of the map: MAP + row * MAPW
map_lo:
        .repeat 25, i
        .byte <(MAP + i*MAPW)
        .endrepeat
map_hi:
        .repeat 25, i
        .byte >(MAP + i*MAPW)
        .endrepeat

row_lo:
        .repeat 25, i
        .byte <(SCREEN + i*40)
        .endrepeat
row_hi:
        .repeat 25, i
        .byte >(SCREEN + i*40)
        .endrepeat

; The light, by step: night, pre-dawn, first light, dawn.
;   sand    $D021 of the jungle and the beach: the sand (%00)
;   mc1     $D022 of the beach: speckles, tracks, flippers (%01)
;   mc2     $D023 of the beach and the sea: foam, eggs, glints (%10)
;   leaves  $D022 of the jungle (%01)
;   flowers $D023 of the jungle (%10)
;   water   $D021 of the sea (%00)
;   waves   $D022 of the sea (%01)
;   jungle  colour RAM of the jungle (%11), colours 0-7 only
;   shallow colour RAM of the shore (%11), colours 0-7 only: the water
;   sea     colour RAM of the sea (%11), colours 0-7 only: darker patches
pal_sand:   .byte 15, 15,  7,  7    ; light grey (moonlight), golden by day
pal_mc1:    .byte 12, 12,  8,  8    ; grey, grey, orange, orange
pal_mc2:    .byte  1,  1,  1,  1    ; white
pal_leaves: .byte  9,  9, 13, 13    ; brown, brown, light green, light green
pal_flowers: .byte 10, 10, 7,  7    ; pink, pink, yellow, yellow
pal_water:  .byte  6,  6,  3,  3    ; blue, blue, cyan, cyan
pal_waves:  .byte 14, 14, 14, 14    ; light blue
pal_jungle: .byte  5,  5,  5,  5    ; green
pal_shallow: .byte 6,  6,  3,  3    ; colour RAM of the shore: like the water
pal_sea:    .byte  6,  6,  6,  6    ; colour RAM of the sea: deeper patches

hud_text:
        scrcode "eggs 000 nests 0"
hud_text_end:

; the messages: row, column, text, MSG_EOL ... MSG_END
msg_intro:
        .byte 7, 16
        scrcode "night "
        .byte F_NIGHT, MSG_EOL
        .byte 9, 15
        scrcode "get ready"
        .byte MSG_EOL, MSG_END
; the night's points, a line at a time (tally_tick)
NTALLY = 5
tally_lo:   .byte <tally0, <tally1, <tally2, <tally3, <tally4
tally_hi:   .byte >tally0, >tally1, >tally2, >tally3, >tally4
tally0: .byte 6, 13
        scrcode "the sun is up"
        .byte MSG_EOL, MSG_END
tally1: .byte 8, 10
        scrcode "hatchlings "
        .byte F_EGGS
        scrcode " = "
        .byte F_EGGPTS, MSG_EOL, MSG_END
tally2: .byte 9, 10
        scrcode "eggs back "
        .byte F_BACK
        scrcode " = "
        .byte F_BACKPTS, MSG_EOL, MSG_END
tally3: .byte 10, 10
        scrcode "no nest lost = 100"
        .byte MSG_EOL, MSG_END
tally4: .byte 12, 10
        scrcode "night "
        .byte F_NPTS
        scrcode "  score "
        .byte F_SCORE, MSG_EOL, MSG_END
msg_over:
        .byte 6, 15
        scrcode "game over"
        .byte MSG_EOL
        .byte 8, 15
        scrcode "score "
        .byte F_SCORE, MSG_EOL
        .byte 9, 15
        scrcode "best "
        .byte F_BEST, MSG_EOL
        .byte 11, 11
        scrcode "fire to play again"
        .byte MSG_EOL, MSG_END

pow_lo: .byte <10000, <1000, <100, <10
pow_hi: .byte >10000, >1000, >100, >10

        .include "gfx.s"
        .include "voice.s"

; --- variables ----------------------------------------------------------------

        .segment "BSS"

kim_x:      .res 2              ; world coordinates of Kim's top left corner
kim_y:      .res 1
cam_x:      .res 2              ; the camera: world x of the window's left edge
cam_max:    .res 2              ; its largest value tonight
x_max:      .res 2              ; Kim's largest x tonight
beach_cols: .res 1              ; the beach's width tonight: 40 to 160
nlanes:     .res 1              ; lanes tonight: 8 to 32
lane_mask:  .res 1
spr_off:    .res 1              ; sprite x of the window's left edge: 24, 31
d016:       .res 1              ; $D016 of the status line: $18, or $10 when
                                ; the beach scrolls (38 columns)
xscroll:    .res 1              ; the fine scroll below it: 7 - (cam_x and 7)
hud_d016:   .res 1              ; irq_hud
front:      .res 1              ; the screen shown: 0 SCREEN, 1 SCREEN2
scr_hi:     .res 1              ; its high byte
front_coarse: .res 1            ; the first map column of its window
back_coarse: .res 1             ; the same for the other screen; $FF: not ready
want_coarse: .res 1             ; the window the camera asks for; $FF: none
cw_hi:      .res 1              ; copy_window
cw_col:     .res 1
cw_want:    .res 1              ; prepare_back
wcol:       .res 1              ; cell_addr: a world column ...
scol:       .res 1              ; ... and on the screen shown
vmask:      .res 1              ; ... which of 3 cells are in the window
rows:       .res 1              ; erase_turtle, draw_turtle
tx2:        .res 1              ; update_sprites
sxh:        .res 1              ; sprite_x: bit 8
cc_hi:      .res 1              ; cam_coarse
pc_char:    .res 1              ; put_cell
pc_x:       .res 1
pc_y:       .res 1
map_dirty:  .res 1              ; put_cell changed the map
facing:     .res 1              ; F_DOWN, F_UP, F_RIGHT, F_LEFT
walk:       .res 1              ; frames walked: bits 2-3 = the step of the legs
dirs:       .res 1
was_on:     .res 1              ; move_kim: her feet were on a shell already
old_x:      .res 2              ; move_kim: where she was
old_y:      .res 1
joy:        .res 1              ; see read_controls
nprev:      .res 1              ; N was down at the last frame
quit:       .res 1
step:       .res 1              ; the light: 0 night ... 3 dawn
step_shown: .res 1              ; the step whose colours are on the screen
clock:      .res 2              ; frames into the light step
sand_col:   .res 1              ; $D021 below the status line
sea_tick:   .res 1              ; animate_sea: frames
jungle_mc1: .res 1              ; the colours of the bands, for the interrupts
jungle_mc2: .res 1
beach_mc1:  .res 1
beach_mc2:  .res 1
water_col:  .res 1
water_mc1:  .res 1
col_jungle: .res 1
col_sea:    .res 1
col_shallow: .res 1
seed:       .res 1
base:       .res 1
mask:       .res 1
tmp:        .res 2              ; scratch for the interrupt
mtmp:       .res 2              ; scratch for the main loop
radar_set:  .res 1              ; the radar's set of characters shown: 0, 1
radar_ready: .res 1             ; draw_radar has drawn the other one
redraw_req: .res 1              ; show_back: the turtles to draw again
radar_half: .res 1
mus_surprise: .res 1            ; the yell is over: the surprise chord
night_back: .res 1              ; eggs taken back from crabs tonight
npts:       .res 2              ; tonight's points
best:       .res 2              ; the best score (since the program started)
clean:      .res 1              ; 1: no nest lost tonight
tally_line: .res 1              ; the next line of the night's points
tally_timer: .res 1             ; frames to it
h_count:    .res 1              ; groups of hatchlings
h_nest:     .res NHATCH         ; ... from which nest
h_n:        .res NHATCH         ; ... how many (0: in the sea)
h_x:        .res NHATCH         ; ... where
h_xh:       .res NHATCH
h_y:        .res NHATCH
h_wait:     .res NHATCH         ; ... frames before it sets off
h_anim:     .res NHATCH
hx:         .res 1              ; hatch_sprites: the group              ; draw_radar has drawn its first half
roff:       .res 1              ; draw_radar: 0 or RADAR_BYTES, the set drawn
rx:         .res 2              ; draw_radar's scratch
rp:         .res 1              ; its pixel (0 - RADAR_PX-1) ...
rp_end:     .res 1
rrow:       .res 1              ; ... its row (0-7) ...
rc:         .res 1              ; ... and its colour (1-3)
col_px:     .res MAPW           ; radar_scale: the beach's column -> pixel
cam_t:      .res 2              ; camera_target
tx:         .res 1              ; X saved by the turtle routines
tcell:      .res 1

; turtles: on the beach at the same time
t_state:    .res NTURTLES       ; T_NONE ... T_DOWN
t_col:      .res NTURTLES       ; the left column of her block
t_y:        .res NTURTLES       ; the top of her block, in pixels from the
                                ; top of the screen (row 0 = 0)
t_px:       .res NTURTLES       ; column * 8, low and high
t_pxh:      .res NTURTLES
t_target:   .res NTURTLES       ; t_y where she stops to lay
t_timer:    .res NTURTLES       ; frames to the next move or phase
lane_used:  .res NLANES
spawned:    .res 1              ; turtles come out tonight
spawn_timer: .res 2

; nests
n_col:      .res NESTS_MAX      ; the left of its two characters
n_row:      .res NESTS_MAX
n_eggs:     .res NESTS_MAX
n_lost:     .res NESTS_MAX      ; emptied: its turtle is gone
nests:      .res 1
eggs:       .res 1              ; in all the nests
hud_dirty:  .res 1              ; the counters must be printed
ni:         .res 1              ; draw_nest: the nest

; crabs
c_state:    .res NCRABS         ; C_NONE ... C_FLEE
c_x:        .res NCRABS         ; world coordinates of its sprite's corner
c_xh:       .res NCRABS
c_y:        .res NCRABS
c_tx:       .res NCRABS         ; where it stops over its nest
c_txh:      .res NCRABS
c_ty:       .res NCRABS
c_nest:     .res NCRABS
c_timer:    .res NCRABS
c_anim:     .res NCRABS         ; frames: bit 2 = the legs
crab_timer: .res 1
moved:      .res 1
shoo_timer: .res 1              ; frames of Kim's arms up
fprev:      .res 1              ; fire was down at the last frame
msb:        .res 1              ; update_sprites: $D010 ...
ena:        .res 1              ; ... and $D015
pinch_timer: .res 1             ; frames of half speed
arm_timer:  .res 1              ; frames without shooing: pecked
push_timer: .res 1              ; frames of being pushed by the vulture
push_dir:   .res 1              ; 0 left, 1 right
song_req:   .res 1              ; a song for the interrupt to start, $FF none
cur_song:   .res 1              ; the song playing (or to play again after M)
mprev:      .res 1              ; M was down at the last frame
fx_x:       .res 1              ; sound_fx
fx_y:       .res 1
vhigh:      .res 1              ; 1: the vulture is far up, its shadow big
ox:         .res 2              ; obj_near: the other sprite's world x ...
oy:         .res 1              ; ... and y

; the vulture
v_state:    .res 1              ; V_NONE ... V_FLEE
v_x:        .res 2              ; world coordinates of the bird
v_y:        .res 1
v_tx:       .res 2              ; where it lands over its nest
v_ty:       .res 1
s_x:        .res 2              ; its shadow
s_y:        .res 1
v_nest:     .res 1
v_timer:    .res 1              ; frames to the next egg
v_anim:     .res 1
v_hits:     .res 1
v_back:     .res 1              ; 1: chased off, it will come back to its
                                ; nest; 2: it has (0: a new one)
c_big:      .res NCRABS         ; 1: a medium crab
c_hits:     .res NCRABS         ; shoos it has taken
c_kick:     .res NCRABS         ; frames of tumbling left
c_wait:     .res NCRABS         ; frames of bubbles before it comes out
n_blink:    .res NESTS_MAX      ; 1: a nest under attack, its eggs off now
n_danger:   .res NESTS_MAX      ; for the radar: D_SAFE, D_WANTED, D_EATEN
c_kdir:     .res NCRABS         ; 0 left, 1 right
run_frames: .res 1              ; Kim: frames the same way (up to RUN_FRAMES)
last_dirs:  .res 1              ; the stick, last frame
kim_sub:    .res 1              ; quarters of a pixel not walked yet
kim_steps:  .res 1              ; pixels to walk this frame
ct:         .res 2              ; crabs and the jaguar: scratch
ct2:        .res 2
cy_old:     .res 1              ; crab_step: where it was
cx_old:     .res 2
cx_new:     .res 2              ; ... where it would go
cy_block:   .res 1              ; ... and whether a turtle stopped it in y
crab_kind:  .res 1              ; the last crab: 0 small, 1 medium
j_state:    .res 1              ; J_NONE ... J_DONE
j_x:        .res 2              ; world coordinates of its left sprite
j_y:        .res 1
j_tx:       .res 2              ; where it digs
j_ty:       .res 1
j_nest:     .res 1
j_timer:    .res 2              ; frames to its coming; then to the next egg
j_hits:     .res 1
j_face:     .res 1              ; 0 right, 1 left
j_anim:     .res 1
pace:       .res PACE_SIZE      ; tonight's row of pacing
crab_max:   .res 1              ; crabs on the beach at most, now
v_pass:     .res 1              ; 1: this vulture only passes
jag_force:  .res 1              ; J pressed: the jaguar now
jprev:      .res 1              ; J's last state
down_timer: .res 1              ; frames on the sand: knocked down
down_guard: .res 1              ; frames before she can be again
yells:      .res 1              ; Kim's yell ready: 1
yell_timer: .res 1              ; frames of the yell left
freeze_timer: .res 2            ; frames the enemies still stand still
frozen:     .res 1              ; 1: they do
rescued:    .res 1              ; eggs taken back towards a new yell
g_count:    .res 1              ; the gesture: changes of direction so far,
g_last:     .res 1              ; the last direction ($04, $08),
g_window:   .res 1              ; frames left for the next one
old_nmi:    .res 2              ; the KERNAL's NMI vector
beach_col:  .res 1              ; $D021 for the beach: sand_col, or a flash              ; shoos on the nest: 1 = it has hopped
vult_timer: .res 2              ; frames to the next vulture
reach_x:    .res 1              ; crab_near
reach_y:    .res 1
dy_off:     .res 1

; the game
phase:      .res 1              ; P_PLAY ... P_FROZEN
busy:       .res 1              ; irq: the game's work is running
phase_timer: .res 1             ; frames to the end of a message, 0 = never
lock:       .res 1              ; frames before fire ends a message
advance:    .res 1              ; for the main loop: the phase that is done
event:      .res 1              ; for the main loop: EV_NIGHT_END, EV_GAME_OVER
fire_edge:  .res 1              ; fire went down at this frame
border_timer: .res 1
lives:      .res 1
night:      .res 1              ; 1, 2, ...
tonight:    .res 1              ; turtles (nests) this night
crab_period: .res 1             ; frames between two crabs this night
score:      .res 2              ; points
bank:       .res 1              ; eggs saved towards the next turtle
num:        .res 2              ; put_num
lead:       .res 1
pos:        .res 1              ; print_msg: column in the line
sy:         .res 1
sy2:        .res 1
bss_end:
        .assert __RODATA_RUN__ + __RODATA_SIZE__ <= VIC_BANK, lderror, "the program runs into the VIC's bank"
        .assert bss_end <= VIC_BANK + $4000, lderror, "the variables leave the VIC's bank"
