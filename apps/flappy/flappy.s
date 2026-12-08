; ---------------------------------------------------------------------------
; flappy.s - a Flappy Bird style game for the Commodore 64 (PAL)
;
; Step 1: the bird. It hovers on the title screen, falls under gravity once
; the game starts, flaps when a button is pressed and dies on the ground.
; Step 2: the pipes. They scroll in from the right, smoothly, with a random
; gap. The bird does not hit them yet: collisions and score are step 3.
;
; Controls
;   joystick in port 2: fire or up      flap
;   space                               flap
;   run/stop                            back to BASIC
;
; Structure
;   - A raster IRQ at line 250 (once per PAL frame, 50 Hz) replaces the KERNAL
;     IRQ. First it scrolls the screen, racing the raster beam to the top of
;     the next frame; then it reads the controls, moves the bird and updates
;     the sprite.
;   - The main loop only prints the messages when they change.
;
; The bird is sprite 0, multicolour, 12 x 9 double-width pixels with every
; row drawn twice (24 x 18 screen pixels). Its height is kept in 8.8 fixed
; point (pixel + 1/256ths), and so is its speed, so that gravity can add a
; fraction of a pixel per frame.
;
; The pipes and the grass are multicolour characters of our own charset.
; Scrolling: the VIC-II moves the whole screen 0-7 pixels ($D016, fine
; scroll); every 8 pixels the program moves the characters of rows 0-20 one
; column to the left (coarse scroll) and draws a new column on the right.
; The 38 column mode hides the columns that come and go at the edges.
;
; Build: make flappy  ->  build/flappy.prg   (then RUN in BASIC)
;        make flappy-demo  ->  build/flappy-demo.prg, plays by itself (AUTOPLAY)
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
VIC_CTRL2 = $D016               ; bits 0-2 fine scroll, bit 3 40/38 columns,
                                ; bit 4 multicolour characters
VIC_MEMORY = $D018              ; screen and charset addresses
VIC_IRQFLAG = $D019
VIC_IRQMASK = $D01A
VIC_BORDER = $D020
VIC_BACKGROUND = $D021          ; character pixels %00
VIC_BGCOL1 = $D022              ; multicolour character pixels %01
VIC_BGCOL2 = $D023              ; multicolour character pixels %10

SID     = $D400

CIA1_PRA = $DC00                ; keyboard columns (out) / joystick 2 (in)
CIA1_PRB = $DC01                ; keyboard rows (in) / joystick 1
CIA1_DDRA = $DC02
CIA1_DDRB = $DC03
CIA1_ICR  = $DC0D

CPU_PORT = $01                  ; memory configuration: $37 normal,
                                ; $33 = character ROM at $D000 instead of I/O
CHARROM = $D000

IRQ_VECTOR = $0314              ; KERNAL IRQ vector (RAM)
IRQ_EXIT   = $EA81              ; KERNAL: pull Y, X, A and RTI
K_CLRSCR   = $E544
K_IOINIT   = $FF84
K_RESTOR   = $FF8A
K_CINT     = $FF81

; Free zero page locations for the print routine
dst     = $FB
src     = $FD

; Memory for the VIC-II, all in bank 0 ($0000-$3FFF). The VIC sees the
; character ROM at $1000-$1FFF instead of RAM, so its data must be elsewhere.
SPRDATA = $3000                 ; sprite frames, copied here at start
SPRBASE = SPRDATA / 64          ; pointer of the first frame
NFRAMES = 2
CHARSET = $3800                 ; our charset (2 KB at most)
MEMSETUP = ((SCREEN / $0400) << 4) | ((CHARSET / $0800) << 1)  ; for $D018

; Characters (screen codes). 0-63 are copied from the ROM (letters, digits,
; punctuation), the rest are ours.
CH_SPACE = 32
CH_BODY  = 64                   ; pipe body: left, middle, right
CH_CAP   = 67                   ; pipe end: left, middle, right
CH_GRASS = 70
CH_SAND  = 71
NROMCHARS = 64
NOURCHARS = 8

; Colours
C_BLACK  = 0
C_CYAN   = 3
C_GREEN  = 5
C_YELLOW = 7
C_ORANGE = 8
C_LGREEN = 13
MC       = 8                    ; colour RAM bit 3: multicolour character

C_SKY    = C_CYAN
C_TEXT   = C_BLACK              ; < 8: a normal (hires) character
C_PIPE   = MC | C_BLACK         ; multicolour, %11 pixels black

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

SPEED    = 2                    ; scrolling, pixels per frame (1-7)
PLAY_ROWS = GROUND_ROW          ; rows 0-20 scroll with the pipes
PIPE_W   = 3                    ; pipe width, columns
PIPE_SPACE = 10                 ; empty columns between two pipes
FIRST_PIPE = 4                  ; empty columns before the first pipe
GAP_ROWS = 7                    ; height of the gap, rows (56 pixels)
GAP_MIN  = 2                    ; at least 2 rows of pipe above the gap...
GAP_MAX  = PLAY_ROWS - 2 - GAP_ROWS  ; ... and below it (first gap row)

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
        lda #1
        sta seed                ; the random generator must not start at 0

        ; copy the sprite frames where the VIC can see them
        ldx #NFRAMES*64-1
@spr:   lda bird_frames,x
        sta SPRDATA,x
        dex
        cpx #$FF
        bne @spr

        jsr make_charset

        ; keyboard matrix: port A drives the columns, port B reads the rows
        lda #$FF
        sta CIA1_DDRA
        lda #$00
        sta CIA1_DDRB

        ; screen: sky, ground, our charset, multicolour characters
        lda #C_BLACK
        sta VIC_BORDER
        lda #C_SKY
        sta VIC_BACKGROUND
        lda #C_LGREEN
        sta VIC_BGCOL1
        lda #C_GREEN
        sta VIC_BGCOL2
        jsr K_CLRSCR
        lda #MEMSETUP
        sta VIC_MEMORY
        jsr draw_ground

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
        jsr set_scroll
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

; The IRQ does the work: here we only print the message when asked.
main:
        lda quit
        bne leave
        lda msg
        cmp msg_shown
        beq main
        jsr show_message
        jmp main

; Back to BASIC: stop our IRQ, hide the bird, let the KERNAL reset the CIAs,
; its vectors and the screen (CINT also restores $D016 and $D018).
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
; digits, punctuation) for the text, then the pipe and ground characters.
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
        bpl @ours
        rts

; --- interrupt ------------------------------------------------------------------

irq:
        lda #$01
        sta VIC_IRQFLAG         ; acknowledge the raster interrupt
        jsr frame
        jmp IRQ_EXIT            ; skips the KERNAL keyboard scan

; One frame of work, below the visible screen.
frame:
        inc tick
        lda state
        cmp #ST_PLAY
        bne @noscroll
        jsr scroll              ; first, while the beam is in the border
@noscroll:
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

; --- scrolling ------------------------------------------------------------------

; Move the screen SPEED pixels to the left. The fine scroll goes 7..0; when
; it passes 0 it starts again from 7 and the characters move one column.
scroll:
        lda xscroll
        sec
        sbc #SPEED
        bcs @fine               ; still 0 or more: only the fine scroll
        adc #8
        sta xscroll
        jsr set_scroll
        jsr shift_playfield
        jmp next_column         ; prepare the column for the next time
@fine:  sta xscroll
        ; (falls through)

set_scroll:
        lda xscroll
        ora #$10                ; multicolour characters, 38 columns
        sta VIC_CTRL2
        rts

; Move rows 0-20 one column to the left and put colbuf in column 39.
; About 13,000 cycles: called right after line 250, it stays ahead of the
; beam, which starts drawing row 0 about 110 lines later and then needs
; 8 lines per row, while the copy needs about 10 per row.
; The ground needs no copying: all its columns are the same.
shift_playfield:
.repeat PLAY_ROWS, row
        ldx #0
:       lda SCREEN + row*40 + 1,x
        sta SCREEN + row*40,x
        inx
        cpx #39
        bne :-
.endrepeat
.repeat PLAY_ROWS, row
        lda colbuf + row
        sta SCREEN + row*40 + 39
.endrepeat
        rts

; Fill colbuf with the next column of the scenery: sky, or one of the
; columns of a pipe (its body, with an end above and below the gap).
next_column:
        lda pipe_part
        bne @pipe               ; in the middle of a pipe
        dec pipe_wait
        beq @newpipe
        lda #CH_SPACE           ; a column of sky
        ldx #PLAY_ROWS-1
@sky:   sta colbuf,x
        dex
        bpl @sky
        rts
@newpipe:
        lda #PIPE_SPACE + 1     ; sky columns after this pipe, + 1
        sta pipe_wait
        jsr pick_gap
@pipe:  ldx pipe_part           ; pipe column to draw: 0 left, 1, 2 right
        txa
        clc
        adc #CH_BODY
        inx                     ; the next one, or 0 when the pipe is done
        cpx #PIPE_W
        bne @next
        ldx #0
@next:  stx pipe_part
        ldx #PLAY_ROWS-1
@body:  sta colbuf,x            ; the whole column: pipe body
        dex
        bpl @body
        clc
        adc #CH_CAP - CH_BODY   ; then the two ends...
        ldx gap_top
        sta colbuf-1,x          ; ... just above the gap
        sta colbuf+GAP_ROWS,x   ; ... and just below it
        lda #CH_SPACE           ; and the gap itself
        ldy #GAP_ROWS
@gap:   sta colbuf,x
        inx
        dey
        bne @gap
        rts

; gap_top = a random row between GAP_MIN and GAP_MAX
pick_gap:
@again: jsr random
        and #$0F
        cmp #GAP_MAX - GAP_MIN + 1
        bcs @again
        adc #GAP_MIN
        sta gap_top
        rts

; An 8-bit linear feedback shift register: 255 different values, never 0.
random:
        lda seed
        asl
        bcc @nofb
        eor #$1D
@nofb:  sta seed
        rts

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
.ifdef AUTOPLAY
        jsr autopilot
.endif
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

.ifdef AUTOPLAY
; Demo mode: flap whenever the bird is below the middle of the next gap
; (or of the screen), starting the game and restarting it by itself.
autopilot:
        lda state
        cmp #ST_PLAY
        beq @fly
        lda tick                ; READY and DEAD: press now and then
        and #$20
        rts
@fly:   lda gap_top
        asl                     ; gap centre in sprite Y:
        asl                     ; 50 + 8 * (gap_top + GAP_ROWS/2) - BIRD_H/2
        asl
        adc #50 + 8*GAP_ROWS/2 - BIRD_H/2
        cmp ypos
        lda #0
        bcs @done               ; bird above the target: no flap
        lda vel+1
        bmi @no                 ; still climbing: wait
        lda #1
        rts
@no:    lda #0
@done:  rts
.endif

; --- game states ------------------------------------------------------------------

; A new round: empty sky, the bird hovers at the start height.
new_game:
        lda #ST_READY
        sta state
        lda #Y_START
        sta ypos
        lda #0
        sta yfrac
        sta vel
        sta vel+1
        sta xscroll
        lda #C_TEXT
        jsr clear_playfield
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
        jsr start_play
@wait:  rts

; The first flap: clear the texts, colour the sky for the pipes, prepare
; the scenery.
start_play:
        lda #ST_PLAY
        sta state
        lda #M_NONE
        sta msg
        lda #C_PIPE
        jsr clear_playfield
        lda #FIRST_PIPE + 1
        sta pipe_wait
        lda #0
        sta pipe_part
        lda seed                ; mix in the time of the first flap
        eor tick
        bne @seed
        lda #1
@seed:  sta seed
        jsr next_column
        jmp flap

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
        jsr set_scroll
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

; Rows 0-20: spaces, with colour A in the colour RAM (C_TEXT for the texts,
; C_PIPE for the pipes). 840 cells: $0400-$0747 and $D800-$DB47.
clear_playfield:
        tay
        ldx #0
@page:  lda #CH_SPACE
        sta SCREEN,x
        sta SCREEN+$100,x
        sta SCREEN+$200,x
        tya
        sta COLORRAM,x
        sta COLORRAM+$100,x
        sta COLORRAM+$200,x
        inx
        bne @page
        ldx #PLAY_ROWS*40 - $300 - 1
@last:  lda #CH_SPACE
        sta SCREEN+$300,x
        tya
        sta COLORRAM+$300,x
        dex
        bpl @last
        rts

; Rows GROUND_ROW..24: a strip of grass over sand. Every column is the same,
; so the ground scrolls with the fine scroll alone.
draw_ground:
        ldx #39
@col:   lda #CH_GRASS
        sta SCREEN + GROUND_ROW*40,x
        lda #CH_SAND
        sta SCREEN + (GROUND_ROW+1)*40,x
        sta SCREEN + (GROUND_ROW+2)*40,x
        sta SCREEN + (GROUND_ROW+3)*40,x
        lda #MC | C_BLACK
        sta COLORRAM + GROUND_ROW*40,x
        lda #C_YELLOW
        sta COLORRAM + (GROUND_ROW+1)*40,x
        sta COLORRAM + (GROUND_ROW+2)*40,x
        sta COLORRAM + (GROUND_ROW+3)*40,x
        dex
        bpl @col
        rts

; Print message A (its lines, see msg_first and msg_lines).
show_message:
        sta msg_shown
        cmp #M_NONE
        beq @done
        tax
        lda msg_lines,x
        sta count
        lda msg_first,x
        tax
@line:  jsr print
        inx
        dec count
        bne @line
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

; Messages: first text line and number of lines
msg_first: .byte 0, 3
msg_lines: .byte 3, 2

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

; Our characters, from screen code 64. Multicolour: four double-width
; pixels per row, two bits each:
;   . = %00 sky ($D021)          L = %01 light green ($D022)
;   G = %10 green ($D023)        K = %11 colour RAM: black
; The sand is a normal (hires) character, all pixels in its colour RAM's
; colour (yellow).
;
;   pipe body (x8 rows)    pipe end              grass
;   .KLL GGGG GGK.         KKKK KKKK KKKK        KKKK
;                          KLLL GGGG GGGK        LLGG
;                          (x6 rows)             GLLG
;                          KKKK KKKK KKKK        GGLL
;                                                LGGL
;                                                LLGG
;                                                GLLG
;                                                GGGG
our_chars:
        .byte $35, $35, $35, $35, $35, $35, $35, $35    ; 64 body left
        .byte $AA, $AA, $AA, $AA, $AA, $AA, $AA, $AA    ; 65 body middle
        .byte $AC, $AC, $AC, $AC, $AC, $AC, $AC, $AC    ; 66 body right
        .byte $FF, $D5, $D5, $D5, $D5, $D5, $D5, $FF    ; 67 end left
        .byte $FF, $AA, $AA, $AA, $AA, $AA, $AA, $FF    ; 68 end middle
        .byte $FF, $AB, $AB, $AB, $AB, $AB, $AB, $FF    ; 69 end right
        .byte $FF, $5A, $96, $A5, $69, $5A, $96, $AA    ; 70 grass
        .byte $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF    ; 71 sand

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
count:      .res 1
tmp:        .res 1
xscroll:    .res 1              ; fine scroll, 0-7
seed:       .res 1              ; random generator state, never 0
pipe_wait:  .res 1              ; sky columns left before the next pipe
pipe_part:  .res 1              ; pipe column to draw next (0 = none or left)
gap_top:    .res 1              ; first row of the current pipe's gap
colbuf:     .res PLAY_ROWS      ; the next column to enter on the right
