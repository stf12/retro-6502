; ---------------------------------------------------------------------------
; turtles.s - Defend the Turtles, a game for the Commodore 64 (PAL)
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
;
; Controls
;   joystick in port 2, or W A S D      walk
;   fire, or space                      shoo
;   N                                   next light step (for testing)
;   run/stop                            back to BASIC
;
; Structure
;   - Two raster interrupts per frame replace the KERNAL IRQ. At line 250,
;     below the screen, the background turns black for the status line at
;     the top, then the controls are read, Kim moves and the clock runs.
;     At line 58, the last line of the status line, the background turns
;     back to the colour of the sand.
;   - The main loop only redraws the colours when the light step changes,
;     and the counters of the status line when they change.
;
; The beach is also kept in a map in RAM (MAP), the same 40 x 25 characters
; as the screen without the turtles: a turtle is erased by copying the map
; back over her block. Tracks and nests are written into the map.
;
; Positions are kept in world coordinates (x 0-511, y 0-255) and turned
; into sprite coordinates through a camera (cam_x), which stays at 0 on
; this fixed screen: scrolling along the beach can come later without
; changing the game logic.
;
; Kim is two sprites. Sprite 1 is the multicolour body: the shirt in its own
; colour, skin and shorts in $D025, hair and belt in $D026 (black). Sprite 0,
; hires and on top, adds the light blue shoes.
;
; Build: make turtles  ->  build/turtles.prg   (then RUN in BASIC)
; ---------------------------------------------------------------------------

        .setcpu "6502"
        .macpack cbm            ; scrcode: ASCII -> screen codes

; --- hardware ---------------------------------------------------------------

SCREEN  = $0400
COLORRAM = $D800
SPRPTR  = SCREEN + $3F8         ; sprite pointers: data address / 64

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
C_GREEN = 5
C_YELLOW = 7
C_ORANGE = 8
C_LTRED = 10
C_LTBLUE = 14

; Free zero page: $FB-$FE for the main loop, $22-$25 for the interrupt
; ($22-$29 are BASIC's temporary pointers, unused while the game runs).
ptr     = $FB
iptr    = $22                   ; a turtle's block on the screen
mptr    = $24                   ; ... and in the map

; Memory for the VIC-II, all in bank 0 ($0000-$3FFF). The VIC sees the
; character ROM at $1000-$1FFF instead of RAM, so its data must be elsewhere.
SPRDATA = $3000                 ; the sprite frames, copied here at start
SPRBASE = SPRDATA / 64          ; pointer of the first frame
CHARSET = $3800                 ; our charset: 64 ROM characters, then ours
MAP     = $2000                 ; the beach without the turtles (1000 bytes)
NROMCHARS = 64
MEMSETUP = ((SCREEN / $400) << 4) | ((CHARSET / $800) << 1)

; --- the screen ---------------------------------------------------------------

; what each of the 25 rows holds
K_HUD    = 0                    ; the status line: text on black
K_JUNGLE = 1
K_EDGE   = 2                    ; the bottom of the jungle over the sand
K_SAND   = 3
K_FOAM   = 4                    ; the shore
K_SEA    = 5                    ; K_FOAM and K_SEA must stay the last two

HUD_END_LINE = 58               ; row 0 is raster lines 51-58
NAME_COL = 28                   ; where the light step is written
EGGS_COL = 6                    ; the eggs, 3 digits (x 10)
NESTS_COL = 17                  ; the nests, 1 digit

; Kim's limits, in world coordinates of her top left corner
X_MAX   = 320 - 24
Y_MIN   = 30                    ; her head may cover the edge of the jungle
Y_MAX   = 148                   ; her feet may reach the foam
KIM_X0  = 148
KIM_Y0  = 90

STEP_FRAMES = 1500              ; 30 s per light step (step 1: to see them)
NSTEPS  = 4                     ; night, pre-dawn, first light, dawn

; turtles
NTURTLES = 4                    ; on the beach at the same time, at most
NESTS_NIGHT = 4                 ; turtles (and nests) in a night
NLANES  = 8                     ; columns where a turtle can come up
EGGS_NEST = 6
T_NONE  = 0                     ; in the sea
T_UP    = 1                     ; crawling up the beach
T_DIG   = 2
T_LAY   = 3
T_DOWN  = 4                     ; back to the sea
MOVE_FRAMES = 8                 ; 2 pixels every 8 frames: 12.5 pixels/s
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
CRAB_FRAMES = 250               ; a new crab every 5 s, if a slot is free
GRAB_FRAMES = 50                ; 1 s to take an egg
CRAB_Y0 = 154                   ; it comes out of the foam
CRAB_GONE_Y = 158               ; ... and goes back into it
CRAB_LAST_STEP = 2              ; crabs come up to first light
SHOO_FRAMES = 12                ; Kim's arms stay up
SHOO_REACH = 24                 ; pixels between Kim and a crab, in x and y

; --- program ---------------------------------------------------------------------

        .segment "CODE"

start:
        lda #0
        sta step
        sta clock
        sta clock+1
        sta walk
        sta quit
        sta nprev
        sta cam_x
        sta cam_x+1
        lda #$FF
        sta step_shown          ; draw the colours at the first look
        lda #<KIM_X0
        sta kim_x
        lda #>KIM_X0
        sta kim_x+1
        lda #KIM_Y0
        sta kim_y
        lda #F_DOWN
        sta facing
        ldx #NTURTLES-1
@nt:    lda #T_NONE
        sta t_state,x
        dex
        bpl @nt
        ldx #NLANES-1
@nl:    lda #0
        sta lane_used,x
        dex
        bpl @nl
        lda #0
        sta nests
        sta eggs
        sta spawned
        lda #<SPAWN_FIRST
        sta spawn_timer
        lda #>SPAWN_FIRST
        sta spawn_timer+1
        lda #1
        sta hud_dirty
        ldx #NCRABS-1
@nc:    lda #C_NONE
        sta c_state,x
        dex
        bpl @nc
        lda #CRAB_FRAMES
        sta crab_timer
        lda #0
        sta shoo_timer
        sta fprev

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
        lda #MEMSETUP
        sta VIC_MEMORY
        lda #$18
        sta VIC_CTRL2
        jsr draw_scene
        jsr draw_hud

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
        .assert SPRDATA + NFRAMES*64 <= CHARSET, error, "the sprites run into the charset"

        ; Kim: sprite 1 the body (multicolour), sprite 0 the shoes (hires, on
        ; top: a lower sprite number wins). The crabs: sprites 2 and 3,
        ; multicolour, behind Kim.
        lda #%00001110
        sta SPR_MC
        lda #C_ORANGE
        sta SPR2_COL
        sta SPR3_COL
        lda #0
        sta SPR_PRIO
        sta SPR_XEXP
        sta SPR_YEXP
        lda #C_LTRED            ; skin and shorts
        sta SPR_MC0
        lda #C_BLACK            ; hair, belt
        sta SPR_MC1
        lda #C_GREEN            ; the shirt
        sta SPR1_COL
        lda #C_LTBLUE           ; the shoes
        sta SPR0_COL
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

; The interrupts do the work: here we only redraw the colours when the light
; step changes.
main:
        lda quit
        bne leave
        lda hud_dirty
        beq @light
        lda #0
        sta hud_dirty
        jsr print_counts
@light: lda step
        cmp step_shown
        beq main
        sta step_shown
        jsr set_colours
        jmp main

; Back to BASIC: stop our IRQ, hide Kim, let the KERNAL reset the CIAs, its
; vectors and the screen (CINT also restores $D016 and $D018).
leave:
        sei
        lda #0
        sta VIC_IRQMASK
        sta SPR_ENABLE
        lda #$FF
        sta VIC_IRQFLAG
        jsr K_IOINIT
        jsr K_RESTOR
        jsr K_CINT
        cli
        rts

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
        ldx #0                  ; ours: 3 pages, more than enough
@ours:  lda our_chars,x
        sta CHARSET + NROMCHARS*8,x
        lda our_chars+$100,x
        sta CHARSET + NROMCHARS*8 + $100,x
        lda our_chars+$200,x
        sta CHARSET + NROMCHARS*8 + $200,x
        inx
        bne @ours
        rts
        .assert NOURCHARS*8 <= $300, error, "make_charset copies 3 pages"

; Fill the screen and the map, row by row, with the characters of each kind
; of row: every kind has 4 variants, picked at random so that the beach does
; not look tiled. The random sequence starts from the same seed, so the beach
; is always the same.
draw_scene:
        lda #1
        sta seed
        ldx #0
@row:   ldy row_kind,x
        lda kind_char,y
        sta base
        lda kind_mask,y
        sta mask
        lda row_lo,x
        sta ptr
        lda row_hi,x
        sta ptr+1
        clc
        adc #>(MAP - SCREEN)
        sta mptr+1
        lda ptr
        sta mptr
        ldy #39
@col:   jsr rand
        and mask
        clc
        adc base
        sta (ptr),y
        sta (mptr),y
        dey
        bpl @col
        inx
        cpx #25
        bne @row
        rts

; The status line: the labels in yellow, the numbers and the light step in
; white.
draw_hud:
        ldx #39
@clr:   lda #C_WHITE
        sta COLORRAM,x
        dex
        bpl @clr
        ldx #hud_text_end - hud_text - 1
@t:     lda hud_text,x
        sta SCREEN+1,x
        cmp #32
        beq @sp
        cmp #48                 ; letters (codes 1-26) in yellow
        bcs @sp
        lda #C_YELLOW
        sta COLORRAM+1,x
@sp:    dex
        bpl @t
        rts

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
        txa
        ora #48
        sta SCREEN+EGGS_COL
        lda #48
        sta SCREEN+EGGS_COL+2
        lda nests
        ora #48
        sta SCREEN+NESTS_COL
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
        lda pal_sand,x
        sta sand_col
        lda pal_mc1,x
        sta VIC_BGCOL1
        lda pal_mc2,x
        sta VIC_BGCOL2

        ldx #1                  ; rows 1-24 (row 0 is the status line)
@row:   ldy row_kind,x
        lda #8 | C_RED          ; the sand: the turtles' shells
        cpy #K_SAND
        beq @have
        lda col_sea
        cpy #K_FOAM
        bcs @have               ; the foam and the sea
        lda col_jungle          ; the jungle and its edge
@have:  sta tmp
        lda row_lo,x
        sta ptr
        lda row_hi,x
        clc
        adc #>(COLORRAM - SCREEN)
        sta ptr+1
        lda tmp
        ldy #39
@col:   sta (ptr),y
        dey
        bpl @col
        inx
        cpx #25
        bne @row

        lda step                ; the name: 11 characters
        asl
        asl
        asl                     ; step * 8 ...
        clc
        adc step
        adc step
        adc step                ; ... + step * 3 = step * 11
        tax
        ldy #0
@name:  lda step_names,x
        sta SCREEN+NAME_COL,y
        inx
        iny
        cpy #11
        bne @name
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
        jsr read_controls
        jsr move_kim
        jsr update_sprites
        jsr tick_clock
        jsr spawn_turtle
        jsr update_turtles
        jsr spawn_crab
        jsr update_crabs
        lda #HUD_END_LINE
        sta VIC_RASTER
        lda #<irq_hud
        sta IRQ_VECTOR
        lda #>irq_hud
        sta IRQ_VECTOR+1
        jmp IRQ_EXIT            ; skips the KERNAL keyboard scan

; Line 58, the last line of the status line: wait for line 59, then the sand.
; The colour is loaded before the wait, so that it is written in the first
; cycles of line 59, before the VIC-II stops the CPU to read the characters
; of row 1 (a "bad line").
irq_hud:
        lda #$01
        sta VIC_IRQFLAG
        ldx #HUD_END_LINE
        lda sand_col
@wait:  cpx VIC_RASTER
        beq @wait
        sta VIC_BACKGROUND
        lda #250
        sta VIC_RASTER
        lda #<irq
        sta IRQ_VECTOR
        lda #>irq
        sta IRQ_VECTOR+1
        jmp IRQ_EXIT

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
@nd:    ; column 4: N row 7, when it goes down
        lda #%11101111
        jsr read_column
        and #%10000000
        tax
        eor nprev
        beq @nn
        stx nprev
        txa
        beq @nn
        jsr next_step
@nn:    ; column 7: space row 4, run/stop row 7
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
        lda joy                 ; fire went down: shoo
        and #$10
        tax
        eor fprev
        beq @nf
        stx fprev
        txa
        beq @nf
        lda #SHOO_FRAMES
        sta shoo_timer
        jsr shoo_crabs
@nf:    rts

; A = the column to drive low; returns the rows in A, 1 = key down
read_column:
        sta CIA1_PRA
        lda CIA1_PRB            ; dummy read: let the lines settle
        lda CIA1_PRB
        eor #$FF
        rts

; --- Kim --------------------------------------------------------------------------

; One pixel per frame in each direction pressed, inside the beach. She faces
; left or right when walking sideways (diagonals too), else up or down.
move_kim:
        lda shoo_timer
        beq @ns
        dec shoo_timer
@ns:    lda joy
        and #$0F
        sta dirs
        bne @walk
        lda #0                  ; standing: the first frame
        sta walk
        rts
@walk:  and #$01                ; up
        beq @nu
        lda kim_y
        cmp #Y_MIN
        beq @nu
        dec kim_y
@nu:    lda dirs
        and #$02                ; down
        beq @nd
        lda kim_y
        cmp #Y_MAX
        beq @nd
        inc kim_y
@nd:    lda dirs
        and #$04                ; left
        beq @nl
        lda kim_x
        ora kim_x+1
        beq @nl
        lda kim_x
        bne @dl
        dec kim_x+1
@dl:    dec kim_x
@nl:    lda dirs
        and #$08                ; right
        beq @nr
        lda kim_x
        cmp #<X_MAX
        bne @ir
        lda kim_x+1
        cmp #>X_MAX
        beq @nr
@ir:    inc kim_x
        bne @nr
        inc kim_x+1
@nr:    ldx #F_LEFT             ; which way she faces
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
        inc walk                ; a step every 8 frames
        rts

; Frame and position of Kim's two sprites. Screen x = world x - cam_x + 24
; (the left border), screen y = world y + 50 (the top border).
update_sprites:
        lda shoo_timer
        beq @walkf
        lda facing              ; shooing: arms up
        ora #F_SHOO
        bne @setf
@walkf: lda facing
        asl
        sta tmp
        lda walk
        lsr
        lsr
        lsr
        and #1
        ora tmp
@setf:  clc
        adc #SPRBASE
        sta SPRPTR+1            ; the body
        adc #NKIMFRAMES
        sta SPRPTR+0            ; the shoes
        lda kim_x
        sec
        sbc cam_x
        sta tmp
        lda kim_x+1
        sbc cam_x+1
        sta tmp+1
        lda tmp
        clc
        adc #24
        sta SPR0_X
        sta SPR1_X
        lda tmp+1
        adc #0
        beq @lo
        lda #%00000011          ; bit 8 of both sprites
@lo:    sta msb
        lda kim_y
        clc
        adc #50
        sta SPR0_Y
        sta SPR1_Y
        lda #%00000011
        sta ena

        ; the crabs: sprite 2 + X, frame: walking or carrying, legs every
        ; 4 frames
        ldx #NCRABS-1
@crab:  lda c_state,x
        beq @off
        txa
        asl
        tay                     ; Y = 2 X: its registers from SPR0_X + 4
        lda c_anim,x
        lsr
        lsr
        and #1
        sta tmp
        lda c_state,x
        cmp #C_CARRY
        bne @nc
        lda tmp
        ora #2
        sta tmp
@nc:    lda tmp
        clc
        adc #SPRBASE + FR_CRAB
        sta SPRPTR+2,x
        lda c_x,x
        sec
        sbc cam_x
        sta tmp
        lda c_xh,x
        sbc cam_x+1
        sta tmp+1
        lda tmp
        clc
        adc #24
        sta SPR0_X+4,y
        lda tmp+1
        adc #0
        beq @cy
        lda msb
        ora crab_bit,x
        sta msb
@cy:    lda c_y,x
        clc
        adc #50
        sta SPR0_Y+4,y
        lda ena
        ora crab_bit,x
        sta ena
@off:   dex
        bpl @crab
        lda msb
        sta SPR_XMSB
        lda ena
        sta SPR_ENABLE
        rts

; --- the light ----------------------------------------------------------------

; The clock moves the light on every STEP_FRAMES frames, up to dawn.
tick_clock:
        lda step
        cmp #NSTEPS-1
        beq @done               ; dawn stays
        inc clock
        bne @c
        inc clock+1
@c:     lda clock
        cmp #<STEP_FRAMES
        bne @done
        lda clock+1
        cmp #>STEP_FRAMES
        bne @done
        inc step
        lda #0
        sta clock
        sta clock+1
@done:  rts

; N: the next light step now (after dawn, night again)
next_step:
        lda #0
        sta clock
        sta clock+1
        ldx step
        inx
        cpx #NSTEPS
        bne @s
        ldx #0
@s:     stx step
        rts

; --- turtles -----------------------------------------------------------------------

; Every SPAWN_FRAMES a turtle comes out of the sea, in a free slot and a lane
; that has no nest yet, up to NESTS_NIGHT a night. She will stop with her
; block at a random row between TARGET_ROW and TARGET_ROW+7.
spawn_turtle:
        lda spawned
        cmp #NESTS_NIGHT
        beq @done
        lda spawn_timer
        bne @dec
        dec spawn_timer+1
@dec:   dec spawn_timer
        lda spawn_timer
        ora spawn_timer+1
        bne @done
        ldx #NTURTLES-1         ; a free slot
@slot:  lda t_state,x
        beq @free
        dex
        bpl @slot
        inc spawn_timer         ; none: try again at the next frame
        rts
@free:  jsr rand                ; a free lane (there is one: NESTS_NIGHT < NLANES)
        and #NLANES-1
        tay
@lane:  lda lane_used,y
        beq @lfree
        iny
        tya
        and #NLANES-1
        tay
        jmp @lane
@lfree: lda #1
        sta lane_used,y
        lda lane_col,y
        sta t_col,x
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
        lda #MOVE_FRAMES
        sta t_timer,x
        jsr draw_turtle
        inc spawned
        lda #<SPAWN_FRAMES
        sta spawn_timer
        lda #>SPAWN_FRAMES
        sta spawn_timer+1
@done:  rts

; Every turtle on the beach: crawl up, dig, lay, turn, crawl down.
update_turtles:
        ldx #NTURTLES-1
@t:     lda t_state,x
        beq @next
        dec t_timer,x
        bne @next
        lda t_state,x
        cmp #T_UP
        beq @up
        cmp #T_DIG
        beq @dig
        cmp #T_LAY
        beq @lay
        lda #MOVE_FRAMES        ; T_DOWN: 2 pixels down, into the sea
        sta t_timer,x
        jsr erase_turtle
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
@up:    lda #MOVE_FRAMES        ; 2 pixels up
        sta t_timer,x
        jsr leave_tracks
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
@dig:   lda #T_LAY
        sta t_state,x
        lda #LAY_FRAMES
        sta t_timer,x
        jmp @next
@lay:   jsr make_nest
        lda #T_DOWN             ; she turns where she is
        sta t_state,x
        lda #MOVE_FRAMES
        sta t_timer,x
        jsr draw_turtle
@next:  dex
        bmi @end
        jmp @t
@end:   rts

; iptr and mptr = the top left cell of turtle X's block, on the screen and in
; the map. Her cells are then at cell_off from there.
block_addr:
        lda t_y,x
        lsr
        lsr
        lsr
        tay
        lda row_lo,y
        clc
        adc t_col,x
        sta iptr
        sta mptr
        lda row_hi,y
        adc #0
        sta iptr+1
        clc
        adc #>(MAP - SCREEN)
        sta mptr+1
        rts

; Erase turtle X: copy the map back over her block.
erase_turtle:
        jsr block_addr
        stx tx
        ldx #8
@e:     ldy cell_off,x
        lda (mptr),y
        sta (iptr),y
        dex
        bpl @e
        ldx tx
        rts

; Draw turtle X: the 9 characters of her direction and of her position in
; the character row (t_y and 7: 0, 2, 4, 6); empty cells are left alone.
draw_turtle:
        jsr block_addr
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
        ldx #8
@d:     txa
        clc
        adc tcell
        tay
        lda turtle_cells,y
        beq @skip
        ldy cell_off,x
        sta (iptr),y
@skip:  dex
        bpl @d
        ldx tx
        rts

; Going up, when turtle X is about to leave a character row (t_y at the top
; of a row), the bottom row of her block gets the tracks of her flippers, in
; the map: erase_turtle then shows them.
leave_tracks:
        lda t_y,x
        and #7
        bne @no
        jsr block_addr
        ldy #80                 ; bottom row, left cell
        lda #CH_TRAIL
        sta (mptr),y
        ldy #82                 ; bottom row, right cell
        lda #CH_TRAIL+1
        sta (mptr),y
@no:    rts

; Turtle X has laid: a nest of 6 eggs under her, on the second row of her
; block, in the map (it shows when she leaves).
make_nest:
        jsr block_addr
        ldy #40
        lda #CH_NEST_L + 3
        sta (mptr),y
        iny
        lda #CH_NEST_R + EGGS_NEST - 3
        sta (mptr),y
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
        inc nests
        lda eggs
        clc
        adc #EGGS_NEST
        sta eggs
        lda #1
        sta hud_dirty
        rts

; --- crabs ---------------------------------------------------------------------------

; Every CRAB_FRAMES, from night to first light, a crab comes out of the foam
; at a random x, in a free slot, and runs to a nest that still has eggs.
spawn_crab:
        lda step
        cmp #CRAB_LAST_STEP+1
        bcs @done
        dec crab_timer
        bne @done
        lda #CRAB_FRAMES
        sta crab_timer
        ldx #NCRABS-1           ; a free slot
@slot:  lda c_state,x
        beq @free
        dex
        bpl @slot
        rts
@free:  lda nests               ; a nest with eggs, from a random one on
        beq @done
        jsr rand
        and #NESTS_NIGHT-1
        tay
        lda #NESTS_NIGHT
        sta tmp
@nest:  cpy nests
        bcs @skip
        lda n_eggs,y
        bne @got
@skip:  iny
        tya
        and #NESTS_NIGHT-1
        tay
        dec tmp
        bne @nest
@done:  rts                     ; no eggs anywhere
@got:   tya
        sta c_nest,x
        lda #0                  ; where it stops: its sprite over the nest,
        sta c_txh,x             ; x = column * 8 - 4, y = row * 8 - 2
        lda n_col,y
        asl
        asl
        asl                     ; column < 64: only the last shift carries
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
        jsr rand                ; where it comes out: x = 20-275
        clc
        adc #20
        sta c_x,x
        lda #0
        adc #0
        sta c_xh,x
        lda #CRAB_Y0
        sta c_y,x
        lda #0
        sta c_anim,x
        lda #C_GO
        sta c_state,x
        rts

; Every crab on the beach: run to the nest, take an egg, carry it away;
; shooed, run back to the sea.
update_crabs:
        ldx #NCRABS-1
@c:     lda c_state,x
        beq @next
        inc c_anim,x
        cmp #C_GO
        beq @go
        cmp #C_GRAB
        beq @grab
        cmp #C_CARRY
        beq @carry
        inc c_y,x               ; C_FLEE: 2 pixels a frame, to the sea
        inc c_y,x
        jmp @sea
@go:    jsr crab_step
        bcc @next
        lda #C_GRAB             ; arrived
        sta c_state,x
        lda #GRAB_FRAMES
        sta c_timer,x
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
        lda #C_CARRY
        sta c_state,x
        jmp @next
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
        lda #C_NONE             ; in the sea: an egg it carries is lost
        sta c_state,x
@next:  dex
        bpl @c
        rts

; One pixel toward the nest of crab X, in x and in y. C = 1 when it is there.
crab_step:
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

; Fire: every crab within SHOO_REACH of Kim, in x and in y, runs to the sea.
; If it carries an egg, the egg goes back to its nest.
shoo_crabs:
        ldx #NCRABS-1
@c:     lda c_state,x
        beq @next
        cmp #C_FLEE
        beq @next
        lda kim_x               ; |kim_x - c_x|
        sec
        sbc c_x,x
        sta tmp
        lda kim_x+1
        sbc c_xh,x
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
@px:    bne @next               ; 256 or more
        lda tmp
        cmp #SHOO_REACH
        bcs @next
        lda kim_y               ; |kim_y + 6 - c_y|: their middles
        clc
        adc #6
        sec
        sbc c_y,x
        bpl @py
        eor #$FF
        clc
        adc #1
@py:    cmp #SHOO_REACH
        bcs @next
        lda c_state,x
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
@flee:  lda #C_FLEE
        sta c_state,x
@next:  dex
        bpl @c
        rts

; Draw nest Y with its eggs, on the screen and in the map (X and Y kept).
draw_nest:
        stx tx
        sty ni
        ldx n_row,y
        lda row_lo,x
        clc
        adc n_col,y
        sta iptr
        sta mptr
        lda row_hi,x
        adc #0
        sta iptr+1
        clc
        adc #>(MAP - SCREEN)
        sta mptr+1
        lda n_eggs,y            ; left: 0-3 eggs
        cmp #4
        bcc @l
        lda #3
@l:     clc
        adc #CH_NEST_L
        ldy #0
        sta (iptr),y
        sta (mptr),y
        ldy ni                  ; right: the 4th to 6th
        lda n_eggs,y
        sec
        sbc #3
        bcs @r
        lda #0
@r:     clc
        adc #CH_NEST_R
        ldy #1
        sta (iptr),y
        sta (mptr),y
        ldy ni
        ldx tx
        rts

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

; the 9 cells of a turtle's block, from its top left cell
cell_off:
        .byte 0, 1, 2, 40, 41, 42, 80, 81, 82

; the bit of each crab's sprite (2 and 3)
crab_bit:
        .byte %00000100, %00001000

; the left column of a turtle's block in each lane
lane_col:
        .byte 1, 6, 11, 16, 21, 26, 31, 36

row_lo:
        .repeat 25, i
        .byte <(SCREEN + i*40)
        .endrepeat
row_hi:
        .repeat 25, i
        .byte >(SCREEN + i*40)
        .endrepeat

; The light, by step: night, pre-dawn, first light, dawn.
;   sand    $D021: the sand (%00)
;   mc1     $D022: speckles on the sand, texture of the jungle (%01)
;   mc2     $D023: the foam (%10)
;   jungle  colour RAM of the jungle (%11), colours 0-7 only
;   sea     colour RAM of the sea (%11), colours 0-7 only: the light blue of
;           the drafts (14) does not fit there, so dawn has a cyan sea
pal_sand:   .byte 11, 11, 12, 12    ; dark grey, dark grey, grey, grey
pal_mc1:    .byte  0, 12, 11, 11    ; black, grey, dark grey, dark grey
pal_mc2:    .byte 14, 14, 15,  1    ; light blue, light blue, light grey, white
pal_jungle: .byte  0,  0,  5,  5    ; black, black, green, green
pal_sea:    .byte  6,  6,  6,  3    ; blue, blue, blue, cyan

; lowercase here: with -t c64 the strings go through PETSCII first, and
; scrcode then turns lowercase into the uppercase letters of the screen
step_names:
        scrcode "night      "
        scrcode "pre-dawn   "
        scrcode "first light"
        scrcode "dawn       "

hud_text:
        scrcode "eggs 000   nests 0"
hud_text_end:

        .include "gfx.s"

; --- variables ----------------------------------------------------------------

        .segment "BSS"

kim_x:      .res 2              ; world coordinates of Kim's top left corner
kim_y:      .res 1
cam_x:      .res 2              ; the camera: world x of the screen's left edge
facing:     .res 1              ; F_DOWN, F_UP, F_RIGHT, F_LEFT
walk:       .res 1              ; frames walked: bit 3 = the step of the legs
dirs:       .res 1
joy:        .res 1              ; see read_controls
nprev:      .res 1              ; N was down at the last frame
quit:       .res 1
step:       .res 1              ; the light: 0 night ... 3 dawn
step_shown: .res 1              ; the step whose colours are on the screen
clock:      .res 2              ; frames into the light step
sand_col:   .res 1              ; $D021 below the status line
col_jungle: .res 1
col_sea:    .res 1
seed:       .res 1
base:       .res 1
mask:       .res 1
tmp:        .res 2
tx:         .res 1              ; X saved by the turtle routines
tcell:      .res 1

; turtles: on the beach at the same time
t_state:    .res NTURTLES       ; T_NONE ... T_DOWN
t_col:      .res NTURTLES       ; the left column of her block
t_y:        .res NTURTLES       ; the top of her block, in pixels from the
                                ; top of the screen (row 0 = 0)
t_target:   .res NTURTLES       ; t_y where she stops to lay
t_timer:    .res NTURTLES       ; frames to the next move or phase
lane_used:  .res NLANES
spawned:    .res 1              ; turtles come out tonight
spawn_timer: .res 2

; nests
n_col:      .res NESTS_NIGHT    ; the left of its two characters
n_row:      .res NESTS_NIGHT
n_eggs:     .res NESTS_NIGHT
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
bss_end:
        .assert bss_end <= MAP, lderror, "the program runs into the map"
