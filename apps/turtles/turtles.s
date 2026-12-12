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
;
; Controls
;   joystick in port 2, or W A S D      walk
;   N                                   next light step (for testing)
;   run/stop                            back to BASIC
;
; Structure
;   - Two raster interrupts per frame replace the KERNAL IRQ. At line 250,
;     below the screen, the background turns black for the status line at
;     the top, then the controls are read, Kim moves and the clock runs.
;     At line 58, the last line of the status line, the background turns
;     back to the colour of the sand.
;   - The main loop only redraws the colours when the light step changes.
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
C_GREEN = 5
C_YELLOW = 7
C_LTRED = 10
C_LTBLUE = 14

; Free zero page: $FB-$FE (BASIC does not use them).
ptr     = $FB

; Memory for the VIC-II, all in bank 0 ($0000-$3FFF). The VIC sees the
; character ROM at $1000-$1FFF instead of RAM, so its data must be elsewhere.
SPRDATA = $3000                 ; Kim's frames, copied here at start
SPRBASE = SPRDATA / 64          ; pointer of the first frame
CHARSET = $3800                 ; our charset: 64 ROM characters, then ours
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

; Kim's limits, in world coordinates of her top left corner
X_MAX   = 320 - 24
Y_MIN   = 30                    ; her head may cover the edge of the jungle
Y_MAX   = 148                   ; her feet may reach the foam
KIM_X0  = 148
KIM_Y0  = 90

STEP_FRAMES = 1500              ; 30 s per light step (step 1: to see them)
NSTEPS  = 4                     ; night, pre-dawn, first light, dawn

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

        ; Kim: sprite 1 the body (multicolour), sprite 0 the shoes (hires, on
        ; top: a lower sprite number wins)
        ldx #0
@copy:  lda kim_frames,x
        sta SPRDATA,x
        lda kim_frames+$100,x
        sta SPRDATA+$100,x
        lda kim_frames+$200,x
        sta SPRDATA+$200,x
        lda kim_frames+$300,x
        sta SPRDATA+$300,x
        inx
        bne @copy
        lda #%00000010
        sta SPR_MC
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
        lda #%00000011
        sta SPR_ENABLE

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
        lda step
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
        ldx #NOURCHARS*8-1
@ours:  lda our_chars,x
        sta CHARSET + NROMCHARS*8,x
        dex
        cpx #$FF
        bne @ours
        rts

; Fill the screen, row by row, with the characters of each kind of row: every
; kind has 4 variants, picked at random so that the beach does not look tiled.
; The random sequence starts from the same seed, so the beach is always the same.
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
        ldy #39
@col:   jsr rand
        and mask
        clc
        adc base
        sta (ptr),y
        dey
        bpl @col
        inx
        cpx #25
        bne @row
        rts

; The status line: the title in yellow, the light step in white.
draw_hud:
        ldx #39
@clr:   lda #C_WHITE
        sta COLORRAM,x
        dex
        bpl @clr
        ldx #title_end - title - 1
@t:     lda title,x
        sta SCREEN+1,x
        lda #C_YELLOW
        sta COLORRAM+1,x
        dex
        bpl @t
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
        lda #8                  ; the sand: no %11 pixels, any colour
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
@nn:    ; column 7: run/stop row 7
        lda #%01111111
        jsr read_column
        and #%10000000
        beq @nq
        sta quit
@nq:    lda #$FF
        sta CIA1_PRA            ; release the columns again
        rts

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
        lda joy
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
        lda facing
        asl
        sta tmp
        lda walk
        lsr
        lsr
        lsr
        and #1
        ora tmp
        clc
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
@lo:    sta SPR_XMSB
        lda kim_y
        clc
        adc #50
        sta SPR0_Y
        sta SPR1_Y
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

title:
        scrcode "defend the turtles"
title_end:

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
