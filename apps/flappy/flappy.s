; ---------------------------------------------------------------------------
; flappy.s - a Flappy Bird style game for the Commodore 64 (PAL)
;
; Step 1: the bird. It hovers on the title screen, falls under gravity once
; the game starts, flaps when a button is pressed and dies on the ground.
; Pipes, collisions with them, score and sound come in the next steps.
;
; Controls
;   joystick in port 2: fire or up      flap
;   space                               flap
;   run/stop                            back to BASIC
;
; Structure
;   - A raster IRQ at line 250 (once per PAL frame, 50 Hz) replaces the KERNAL
;     IRQ: it reads the controls, moves the bird and updates the sprite.
;   - The main loop only redraws the messages when they change.
;
; The bird is sprite 0, multicolour, 12 x 9 double-width pixels with every
; row drawn twice (24 x 18 screen pixels). Its height is kept in 8.8 fixed
; point (pixel + 1/256ths), and so is its speed, so that gravity can add a
; fraction of a pixel per frame.
;
; Build: make flappy  ->  build/flappy.prg   (then RUN in BASIC)
; ---------------------------------------------------------------------------

        .setcpu "6502"
        .macpack cbm            ; scrcode: ASCII -> screen codes

; --- hardware ---------------------------------------------------------------

SCREEN  = $0400
COLORRAM = $D800
SPRPTR  = SCREEN + $3F8         ; sprite pointers: data address / 64

SPR0_X  = $D000
SPR0_Y  = $D001
SPR_XMSB = $D010                ; bit 8 of the X coordinates
SPR_ENABLE = $D015
SPR_XEXP = $D01D
SPR_YEXP = $D017
SPR_PRIO = $D01B                ; 1 = behind the characters
SPR_MC  = $D01C                 ; 1 = multicolour
SPR_MC0 = $D025                 ; colour of the %01 pixels (all sprites)
SPR_MC1 = $D026                 ; colour of the %11 pixels (all sprites)
SPR0_COL = $D027                ; colour of the %10 pixels (sprite 0)

VIC_CTRL1 = $D011               ; bit 7 = raster line bit 8
VIC_RASTER = $D012
VIC_IRQFLAG = $D019
VIC_IRQMASK = $D01A
VIC_BORDER = $D020
VIC_BACKGROUND = $D021

SID     = $D400

CIA1_PRA = $DC00                ; keyboard columns (out) / joystick 2 (in)
CIA1_PRB = $DC01                ; keyboard rows (in) / joystick 1
CIA1_DDRA = $DC02
CIA1_DDRB = $DC03
CIA1_ICR  = $DC0D

IRQ_VECTOR = $0314              ; KERNAL IRQ vector (RAM)
IRQ_EXIT   = $EA81              ; KERNAL: pull Y, X, A and RTI
K_CLRSCR   = $E544
K_IOINIT   = $FF84
K_RESTOR   = $FF8A
K_CINT     = $FF81

; Free zero page locations for the print routine
dst     = $FB
src     = $FD

; Where the sprite frames are copied. The VIC (bank 0) sees the character ROM
; at $1000-$1FFF instead of RAM, so sprites must live elsewhere: $3000 is
; above the program and leaves room for more frames later.
SPRDATA = $3000
SPRBASE = SPRDATA / 64          ; pointer of the first frame
NFRAMES = 2

; Colours
C_BLACK  = 0
C_CYAN   = 3
C_GREEN  = 5
C_YELLOW = 7
C_ORANGE = 8
C_BROWN  = 9
C_LGREEN = 13

C_SKY    = C_CYAN
C_TEXT   = C_BLACK

; --- game tuning ------------------------------------------------------------

GRAVITY  = $0028                ; speed added each frame: 0.16 pixel/frame
FLAP_VEL = $10000 - $0380       ; speed after a flap: -3.5 pixel/frame (up)
MAX_FALL = 5                    ; fastest fall, whole pixels per frame

BIRD_X   = 96                   ; sprite X (24 = left edge of the screen)
BIRD_H   = 18                   ; height of the drawn bird, in pixels
GROUND_ROW = 21                 ; first screen row of the ground
GROUND_Y = 50 + GROUND_ROW*8    ; its top line in sprite Y coordinates
Y_DEAD   = GROUND_Y - BIRD_H    ; the bird touches the ground here
Y_TOP    = 30                   ; highest the bird can go (in the border)
Y_START  = 110                  ; where the bird hovers before the start
DEAD_WAIT = 40                  ; frames before a press restarts (0.8 s)
MSG_ROW  = 12                   ; messages use rows MSG_ROW..MSG_ROW+2

; Game states
ST_READY = 0                    ; hovering, waiting for the first flap
ST_PLAY  = 1
ST_DEAD  = 2

; Messages (index into the msg_* tables)
M_NONE   = $FF
M_READY  = 0
M_OVER   = 1

; --- code ---------------------------------------------------------------------

        .segment "CODE"

; BASIC's SYS jumps here: this must stay the first code of the program.
start:
        ; silence the SID (it is not used yet, but may be playing)
        ldx #$18
        lda #0
@sid:   sta SID,x
        dex
        bpl @sid

        ; program state
        sta quit
        sta tick
        sta button
        lda #M_NONE
        sta msg_shown

        ; copy the sprite frames where the VIC can see them
        ldx #NFRAMES*64-1
@spr:   lda bird_frames,x
        sta SPRDATA,x
        dex
        cpx #$FF
        bne @spr

        ; keyboard matrix: port A drives the columns, port B reads the rows
        lda #$FF
        sta CIA1_DDRA
        lda #$00
        sta CIA1_DDRB

        ; screen: sky, ground, title
        lda #C_BLACK
        sta VIC_BORDER
        lda #C_SKY
        sta VIC_BACKGROUND
        jsr K_CLRSCR
        jsr draw_ground
        ldx #0
        jsr print               ; the title, always on screen

        ; the bird: sprite 0, multicolour, not expanded, in front of the text
        lda #C_BLACK
        sta SPR_MC0
        lda #C_ORANGE
        sta SPR_MC1
        lda #C_YELLOW
        sta SPR0_COL
        lda #$01
        sta SPR_MC
        lda #0
        sta SPR_XEXP
        sta SPR_YEXP
        sta SPR_PRIO
        sta SPR_XMSB
        lda #BIRD_X
        sta SPR0_X

        jsr new_game
        jsr update_sprite
        lda #$01
        sta SPR_ENABLE

        ; take over the IRQ: one raster interrupt per frame, no CIA timer
        ; (the KERNAL keyboard scan would also fight us for CIA1 port A)
        sei
        lda #$7F
        sta CIA1_ICR            ; CIA1 interrupts off
        lda CIA1_ICR            ; acknowledge a pending one
        lda #<irq
        sta IRQ_VECTOR
        lda #>irq
        sta IRQ_VECTOR+1
        lda VIC_CTRL1
        and #$7F                ; raster line bit 8 = 0
        sta VIC_CTRL1
        lda #250
        sta VIC_RASTER          ; just below the visible screen
        lda #$FF
        sta VIC_IRQFLAG
        lda #$01
        sta VIC_IRQMASK         ; raster interrupt on
        cli

; The IRQ does the work: here we only change the message when asked.
main:
        lda quit
        bne leave
        lda msg
        cmp msg_shown
        beq main
        jsr show_message
        jmp main

; Back to BASIC: stop our IRQ, hide the bird, let the KERNAL reset the CIAs,
; its vectors and the screen.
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

; --- interrupt ------------------------------------------------------------------

irq:
        lda #$01
        sta VIC_IRQFLAG         ; acknowledge the raster interrupt
        jsr frame
        jmp IRQ_EXIT            ; skips the KERNAL keyboard scan

; One frame of work. Below the visible screen, so the sprite never moves
; while it is being drawn.
frame:
        inc tick
        jsr read_controls
        lda state
        cmp #ST_PLAY
        beq @play
        cmp #ST_DEAD
        beq @dead
        jsr do_ready
        jmp update_sprite
@play:  jsr do_play
        jmp update_sprite
@dead:  jsr do_dead
        jmp update_sprite

; --- controls -------------------------------------------------------------------

; press = 1 for one frame when a flap button goes down (fire, up or space);
; quit = 1 while run/stop is down.
read_controls:
        ; joystick 2: with every keyboard column released, port A shows
        ; the stick (0 = pressed): bit 0 up, bit 4 fire
        lda #$FF
        sta CIA1_PRA
        lda CIA1_PRA
        eor #$FF
        and #$11
        sta tmp
        ; keyboard column 7: space is row 4, run/stop row 7
        lda #$7F
        sta CIA1_PRA
        lda CIA1_PRB            ; dummy read: let the lines settle
        lda CIA1_PRB
        eor #$FF
        tax
        and #$80
        beq @noquit
        sta quit
@noquit:
        txa
        and #$10
        ora tmp                 ; non zero: some flap button is down
        ldx #$FF
        stx CIA1_PRA            ; release the column again
        ldx #0
        cmp #0
        beq @up
        lda button
        bne @held               ; still down from before: no new press
        inx
@held:  lda #1
@up:    sta button
        stx press
        rts

; --- game states ------------------------------------------------------------------

; A new round: the bird hovers at the start height.
new_game:
        lda #ST_READY
        sta state
        lda #Y_START
        sta ypos
        lda #0
        sta yfrac
        sta vel
        sta vel+1
        lda #M_READY
        sta msg
        rts

; Hovering: bob up and down gently until the first flap.
do_ready:
        lda tick
        lsr
        lsr
        and #$0F
        tax
        lda bob,x
        clc
        adc #Y_START
        sta ypos
        jsr animate_wings
        lda press
        beq @wait
        lda #ST_PLAY
        sta state
        lda #M_NONE
        sta msg
        jsr flap
@wait:  rts

; Flying: gravity, flaps, ceiling and ground.
do_play:
        lda press
        beq @nopress
        jsr flap
@nopress:
        ; vel += GRAVITY, but never faster than MAX_FALL downwards
        clc
        lda vel
        adc #<GRAVITY
        sta vel
        lda vel+1
        adc #>GRAVITY
        sta vel+1
        bmi @move               ; going up: no limit
        cmp #MAX_FALL
        bcc @move
        lda #MAX_FALL
        sta vel+1
        lda #0
        sta vel
@move:
        ; ypos.yfrac += vel (8.8 fixed point, vel signed)
        clc
        lda yfrac
        adc vel
        sta yfrac
        lda ypos
        adc vel+1
        sta ypos
        ; the ceiling stops the bird and its climb
        cmp #Y_TOP
        bcs @below_top
        lda #Y_TOP
        sta ypos
        lda #0
        sta yfrac
        sta vel
        sta vel+1
@below_top:
        ; the ground ends the round
        lda ypos
        cmp #Y_DEAD
        bcc @alive
        lda #Y_DEAD
        sta ypos
        lda #ST_DEAD
        sta state
        lda #DEAD_WAIT
        sta deadwait
        lda #M_OVER
        sta msg
        lda #1                  ; lying on the ground, wing down
        sta wing
        rts
@alive:
        jmp animate_wings

; On the ground: wait a moment, then a press goes back to the start.
do_dead:
        lda deadwait
        beq @ready
        dec deadwait
        rts
@ready: lda press
        beq @wait
        jsr new_game
@wait:  rts

flap:
        lda #<FLAP_VEL
        sta vel
        lda #>FLAP_VEL
        sta vel+1
        rts

; Wing up / wing down, changing every 4 frames.
animate_wings:
        lda tick
        lsr
        lsr
        and #$01
        sta wing
        rts

update_sprite:
        lda ypos
        sta SPR0_Y
        lda wing
        clc
        adc #SPRBASE
        sta SPRPTR
        rts

; --- screen -----------------------------------------------------------------------

; Rows GROUND_ROW..24: a strip of grass over brown earth, made of reversed
; spaces (solid blocks) in the colour RAM's colour.
draw_ground:
        ldx #39
@col:   lda #$A0                ; reversed space: a solid 8x8 block
        sta SCREEN + GROUND_ROW*40,x
        sta SCREEN + (GROUND_ROW+1)*40,x
        sta SCREEN + (GROUND_ROW+2)*40,x
        sta SCREEN + (GROUND_ROW+3)*40,x
        lda #C_LGREEN
        sta COLORRAM + GROUND_ROW*40,x
        lda #C_GREEN
        sta COLORRAM + (GROUND_ROW+1)*40,x
        lda #C_BROWN
        sta COLORRAM + (GROUND_ROW+2)*40,x
        sta COLORRAM + (GROUND_ROW+3)*40,x
        dex
        bpl @col
        rts

; Replace the message in the middle of the screen with message msg.
show_message:
        sta msg_shown
        ldx #39                 ; clear the message rows
@clr:   lda #' '
        sta SCREEN + MSG_ROW*40,x
        sta SCREEN + MSG_ROW*40+40,x
        sta SCREEN + MSG_ROW*40+80,x
        dex
        bpl @clr
        lda msg_shown
        cmp #M_NONE
        beq @done
        asl                     ; two lines per message
        clc
        adc #1                  ; line 0 is the title
        tax
        jsr print
        inx
        jsr print
@done:  rts

; Print text line X (table lines_*) in C_TEXT. Keeps X.
print:
        lda lines_scr_lo,x
        sta dst
        lda lines_scr_hi,x
        sta dst+1
        lda lines_txt_lo,x
        sta src
        lda lines_txt_hi,x
        sta src+1
        ldy #0
@ch:    lda (src),y
        beq @done
        sta (dst),y
        lda dst+1               ; the same place in the colour RAM
        pha
        clc
        adc #>(COLORRAM - SCREEN)
        sta dst+1
        lda #C_TEXT
        sta (dst),y
        pla
        sta dst+1
        iny
        bne @ch
@done:  rts

; --- data -------------------------------------------------------------------------

        .segment "RODATA"

; Gentle bobbing while waiting: a coarse sine, -3..+3 pixels
bob:    .byte 0, 1, 2, 3, 3, 3, 2, 1, 0, <-1, <-2, <-3, <-3, <-3, <-2, <-1

; Text lines: screen position and text. Line 0 is the title; message m uses
; lines 2m+1 and 2m+2.

L0_TXT: scrcode "f l a p   6 4"
        .byte 0
L1_TXT: scrcode "get ready!"
        .byte 0
L2_TXT: scrcode "fire or space to flap"
        .byte 0
L3_TXT: scrcode "game over"
        .byte 0
L4_TXT: scrcode "fire or space to try again"
        .byte 0

; centred: column = (40 - length) / 2
L0_SCR = SCREEN + 2*40 + (40-13)/2
L1_SCR = SCREEN + MSG_ROW*40 + (40-10)/2
L2_SCR = SCREEN + (MSG_ROW+2)*40 + (40-21)/2
L3_SCR = SCREEN + MSG_ROW*40 + (40-9)/2
L4_SCR = SCREEN + (MSG_ROW+2)*40 + (40-26)/2

lines_scr_lo: .byte <L0_SCR, <L1_SCR, <L2_SCR, <L3_SCR, <L4_SCR
lines_scr_hi: .byte >L0_SCR, >L1_SCR, >L2_SCR, >L3_SCR, >L4_SCR
lines_txt_lo: .byte <L0_TXT, <L1_TXT, <L2_TXT, <L3_TXT, <L4_TXT
lines_txt_hi: .byte >L0_TXT, >L1_TXT, >L2_TXT, >L3_TXT, >L4_TXT

; The bird, an original design. Multicolour pixels, two bits each:
;   . = %00 sky (transparent)   K = %01 black ($D025)
;   Y = %10 yellow (sprite 0)   O = %11 orange ($D026)
; Each row is drawn twice so that the double-width pixels look square.
.macro ROW b0, b1, b2
        .byte b0, b1, b2
        .byte b0, b1, b2
.endmacro

bird_frames:
        ; frame 0: wing up
        ROW $01, $55, $00       ; ...KKKKK....
        ROW $16, $AA, $50       ; .KKYYYYYKK..
        ROW $65, $A9, $A4       ; KYKKYYYKYYK.
        ROW $6A, $69, $A4       ; KYYYKYYKYYK.
        ROW $6A, $6A, $BD       ; KYYYKYYYYOOK
        ROW $55, $AA, $FF       ; KKKKYYYYOOOO
        ROW $6A, $AA, $BD       ; KYYYYYYYYOOK
        ROW $1A, $AA, $A4       ; .KYYYYYYYYK.
        ROW $05, $55, $50       ; ..KKKKKKKK..
        .res 64 - 18*3, 0
        ; frame 1: wing down
        ROW $01, $55, $00       ; ...KKKKK....
        ROW $16, $AA, $50       ; .KKYYYYYKK..
        ROW $6A, $A9, $A4       ; KYYYYYYKYYK.
        ROW $6A, $A9, $A4       ; KYYYYYYKYYK.
        ROW $55, $6A, $BD       ; KKKKKYYYYOOK
        ROW $6A, $6A, $FF       ; KYYYKYYYOOOO
        ROW $69, $AA, $BD       ; KYYKYYYYYOOK
        ROW $16, $AA, $A4       ; .KKYYYYYYYK.
        ROW $05, $55, $50       ; ..KKKKKKKK..
        .res 64 - 18*3, 0

; --- variables --------------------------------------------------------------------

        .segment "BSS"

state:      .res 1              ; ST_READY, ST_PLAY or ST_DEAD
ypos:       .res 1              ; bird height: sprite Y (whole pixels) ...
yfrac:      .res 1              ; ... and 1/256ths of a pixel
vel:        .res 2              ; speed, 8.8 signed, + = down (lo, hi)
wing:       .res 1              ; sprite frame: 0 wing up, 1 wing down
tick:       .res 1              ; frame counter
button:     .res 1              ; a flap button is down
press:      .res 1              ; ... and went down this frame
deadwait:   .res 1
quit:       .res 1
msg:        .res 1              ; message wanted (M_*)
msg_shown:  .res 1              ; message on screen
tmp:        .res 1
