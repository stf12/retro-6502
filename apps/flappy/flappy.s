; ---------------------------------------------------------------------------
; flappy.s - a Flappy Bird style game for the Commodore 64 (PAL)
;
; Step 1: the bird. It hovers on the title screen, falls under gravity once
; the game starts, flaps when a button is pressed and dies on the ground.
; Step 2: the pipes. They scroll in from the right, smoothly, with a random
; gap.
; Step 3: collisions and score. Touching a pipe makes the bird fall; every
; pipe passed is a point, shown at the top by a sprite; the game over screen
; shows the score and the best score.
; Step 4: music and sound. Three original tunes (title, game, game over) in
; the format of the SID piano's tracker, and sound effects on voice 3 (flap,
; point, crash): see sound.s and songs.s.
;
; Controls
;   joystick in port 2: fire or up      flap
;   space                               flap
;   S                                   music on / off
;   run/stop                            back to BASIC
;
; Structure
;   - A raster IRQ at line 250 (once per PAL frame, 50 Hz) replaces the KERNAL
;     IRQ. First it scrolls the screen, racing the raster beam to the top of
;     the next frame; then it reads the controls, moves the bird, tests the
;     collisions and updates the sprites.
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
; Collisions are tested in software: the characters under four points of
; the bird (the corners of a box a little smaller than the sprite) are read
; from screen memory. The score is in sprite 1 (white) over sprite 2 (black,
; its shadow): sprites ignore the fine scroll, so the score stays still.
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
SPR1_COL = $D028
SPR2_COL = $D029
SPR1_X  = $D002
SPR1_Y  = $D003
SPR2_X  = $D004
SPR2_Y  = $D005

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

; Free zero page locations: $FB-$FE for print (main loop), $22-$23 for the
; collision test (IRQ), $24-$29 for the sound (IRQ, see sound.s). $22-$29
; are BASIC's temporary pointers, unused while the program runs.
dst     = $FB
src     = $FD
rowptr  = $22

; Memory for the VIC-II, all in bank 0 ($0000-$3FFF). The VIC sees the
; character ROM at $1000-$1FFF instead of RAM, so its data must be elsewhere.
SPRDATA = $3000                 ; sprite frames, copied here at start
SPRBASE = SPRDATA / 64          ; pointer of the first frame
NFRAMES = 2                     ; bird frames: SPRBASE, SPRBASE+1
SCOREDATA = SPRDATA + NFRAMES*64 ; the score sprite, drawn by render_score
SCOREPTR = SPRBASE + NFRAMES
CHARSET = $3800                 ; our charset (2 KB at most)
MEMSETUP = ((SCREEN / $0400) << 4) | ((CHARSET / $0800) << 1)  ; for $D018

; Characters (screen codes). 0-63 are copied from the ROM (letters, digits,
; punctuation), the rest are ours.
CH_SPACE = 32
CH_ZERO  = 48                   ; digits 0-9 are screen codes 48-57
CH_BODY  = 64                   ; pipe body: left, middle, right
CH_CAP   = 67                   ; pipe end: left, middle, right
CH_GRASS = 70
CH_SAND  = 71
NROMCHARS = 64
NOURCHARS = 8

; Colours
C_BLACK  = 0
C_WHITE  = 1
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
MSG_ROW  = 12                   ; messages use rows MSG_ROW..MSG_ROW+6

SPEED    = 2                    ; scrolling, pixels per frame (1-7)
PLAY_ROWS = GROUND_ROW          ; rows 0-20 scroll with the pipes
PIPE_W   = 3                    ; pipe width, columns
PIPE_SPACE = 10                 ; empty columns between two pipes
FIRST_PIPE = 4                  ; empty columns before the first pipe
GAP_ROWS = 7                    ; height of the gap, rows (56 pixels)
GAP_MIN  = 2                    ; at least 2 rows of pipe above the gap...
GAP_MAX  = PLAY_ROWS - 2 - GAP_ROWS  ; ... and below it (first gap row)

; The bird's hit box, in pixels from the top left of its sprite. The drawn
; bird is 24 x 18; the box leaves 3 pixels on every side, so a wing tip or
; the beak touching a pipe edge is forgiven.
HIT_X0   = 3
HIT_X1   = 20
HIT_Y0   = 3
HIT_Y1   = 14
HIT_XL   = BIRD_X - 24 + HIT_X0 ; screen X of the box's left side (75)
HIT_XR   = BIRD_X - 24 + HIT_X1 ; ... and of its right side (92)

; A pipe is a point when its right column reaches SCORE_COL after a coarse
; scroll: it is then shown at x = 8 * SCORE_COL + 6 .. + 13, left of the
; hit box.
SCORE_COL = (HIT_XL - 8 - (8 - SPEED)) / 8

; The score: sprite 1 (white) and its shadow, sprite 2 (black), both
; expanded to double size: 3 digits of 16 x 16 pixels.
SCORE_X  = 24 + 160 - 24        ; centred with 3 digits
SCORE_Y  = 58
SHADOW   = 2                    ; shadow offset, pixels right and down

; Game states
ST_READY = 0                    ; hovering, waiting for the first flap
ST_PLAY  = 1
ST_DEAD  = 2
ST_FALL  = 3                    ; hit a pipe: falling to the ground

; Messages (index into the msg_* tables)
M_NONE   = $FF
M_READY  = 0
M_OVER   = 1

; --- code ---------------------------------------------------------------------

        .segment "CODE"

; BASIC's SYS jumps here: this must stay the first code of the program.
start:
        jsr sound_init          ; SID silent, volume up
        lda #1
        sta music_on

        ; program state
        lda #0
        sta quit
        sta tick
        sta button
        sta skey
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
        lda #0                  ; an empty score sprite
        ldx #63
@clr:   sta SCOREDATA,x
        dex
        bpl @clr
        sta score
        sta score+1
        sta best
        sta best+1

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
        sta SPR_MC              ; bird multicolour, score hires
        lda #%110
        sta SPR_XEXP            ; score sprites double size
        sta SPR_YEXP
        lda #0
        sta SPR_PRIO
        sta SPR_XMSB
        lda #BIRD_X
        sta SPR0_X

        ; the score: sprite 1 white, in front of sprite 2, its black shadow
        lda #C_WHITE
        sta SPR1_COL
        lda #C_BLACK
        sta SPR2_COL
        lda #SCOREPTR
        sta SPRPTR+1
        sta SPRPTR+2
        lda #SCORE_Y
        sta SPR1_Y
        lda #SCORE_Y + SHADOW
        sta SPR2_Y

        jsr new_game
        jsr set_scroll
        jsr update_sprite       ; (new_game showed only the bird)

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
        jsr sound_init          ; silence ...
        lda #0
        sta SID_VOL             ; ... and volume 0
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
        cmp #ST_FALL
        beq @fall
        jsr do_ready
        jmp @sound
@play:  jsr do_play
        jmp @sound
@fall:  jsr do_fall
        jmp @sound
@dead:  jsr do_dead
@sound: jsr update_sprite
        jsr sfx_tick            ; voice 3, when an effect has it
        jmp music_tick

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
        jsr next_column         ; prepare the column for the next time
        ; a pipe's right column just reached SCORE_COL: one more point
        ; (row 0 is always pipe body, never a gap or an end)
        lda SCREEN + SCORE_COL
        cmp #CH_BODY + PIPE_W - 1
        bne @nopoint
        jmp add_point
@nopoint:
        rts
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
.ifdef AUTOPLAY
        ldx gaps_in             ; remember the gap for the autopilot
        sta gaps,x
        inx
        txa
        and #3
        sta gaps_in
.endif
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
        sta tmp
        ; keyboard column 1: S is row 5 (music on / off)
        lda #$FD
        sta CIA1_PRA
        lda CIA1_PRB
        lda CIA1_PRB
        eor #$FF
        and #$20
        tax
        eor skey                ; went down now: toggle the music
        and #$20
        beq @nos
        stx skey
        txa
        beq @nos2
        jsr toggle_music
        jmp @nos2
@nos:   stx skey
@nos2:  lda tmp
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
; Demo mode: flap whenever the bird is below its target and not climbing,
; starting the game and restarting it by itself. The target keeps the bird
; in the gap of the next pipe to pass (or mid screen when there is none):
; next_column queues every new gap_top in gaps, add_point takes it off.
AP_GAP_OFF = 36                 ; target = gap top + this (see docs/flappy.md)
autopilot:
        lda state
        cmp #ST_PLAY
        beq @fly
        lda tick                ; other states: press now and then
        and #$20
        rts
@fly:   lda #Y_START            ; no pipe coming: mid screen
        ldx gaps_out
        cpx gaps_in
        beq @aim
        lda gaps,x              ; target = 50 + 8 * gap_top + AP_GAP_OFF
        asl
        asl
        asl
        adc #50 + AP_GAP_OFF
@aim:   cmp ypos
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
        lda #%001               ; only the bird: the title is on screen
        sta SPR_ENABLE
        lda #SONG_TITLE
        jmp play_song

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
; the scenery, show the score.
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
        sta score
        sta score+1
.ifdef AUTOPLAY
        sta gaps_in
        sta gaps_out
.endif
        lda seed                ; mix in the time of the first flap
        eor tick
        bne @seed
        lda #1
@seed:  sta seed
        jsr next_column
        jsr render_score
        lda #%111               ; bird, score and its shadow
        sta SPR_ENABLE
        lda #SONG_GAME
        jsr play_song
        jmp flap

; Flying: flaps, gravity, ceiling, pipes and ground.
do_play:
        lda press
        beq @nopress
        jsr flap
@nopress:
        jsr fall_step
        bcs @ground
        ; the ceiling stops the bird and its climb
        lda ypos
        cmp #Y_TOP
        bcs @below_top
        lda #Y_TOP
        sta ypos
        lda #0
        sta yfrac
        sta vel
        sta vel+1
@below_top:
        jsr check_hit
        bcc @alive
        lda #ST_FALL            ; hit a pipe: stop and drop
        sta state
        lda #0
        sta vel
        sta vel+1
        lda #1                  ; wing down from now on
        sta wing
        jsr stop_music
        lda #SFX_HIT
        jmp play_sfx
@alive: jmp animate_wings
@ground:
        jmp game_over

; After hitting a pipe: no control, no scrolling, gravity only.
do_fall:
        jsr fall_step
        bcc @still
        jmp game_over
@still: rts

; One frame of gravity: vel += GRAVITY (at most MAX_FALL downwards), then
; ypos.yfrac += vel (8.8 fixed point, vel signed). Returns C = 1 when the
; bird has reached the ground (and leaves it there).
fall_step:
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
@move:  clc
        lda yfrac
        adc vel
        sta yfrac
        lda ypos
        adc vel+1
        sta ypos
        cmp #Y_DEAD             ; C = 1: at or below the ground
        bcc @air
        lda #Y_DEAD
        sta ypos
@air:   rts

; The bird is on the ground: keep the best score, show the game over.
game_over:
        lda state               ; straight into the ground: the crash now
        cmp #ST_PLAY
        bne @fell
        lda #SFX_HIT
        jsr play_sfx
@fell:  lda #SONG_OVER
        jsr play_song
        lda #ST_DEAD
        sta state
        lda #DEAD_WAIT
        sta deadwait
        lda #1                  ; lying on the ground, wing down
        sta wing
        lda score+1             ; best = max(best, score), BCD compares
        cmp best+1              ; like binary
        bcc @msg
        bne @new
        lda score
        cmp best
        bcc @msg
@new:   lda score
        sta best
        lda score+1
        sta best+1
@msg:   lda #M_OVER
        sta msg
        rts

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

; --- collisions and score ---------------------------------------------------------

; C = 1 if one of the four corners of the hit box is on a pipe character.
; Column of a screen X: the VIC draws column c from x = 8c + xscroll, so
; c = (x - xscroll) / 8. Row of a sprite Y: (y - 50) / 8; above the screen
; (in the top border) counts as row 0, where the pipes reach up to the top.
check_hit:
        lda #HIT_XL
        sec
        sbc xscroll
        lsr
        lsr
        lsr
        sta hit_cl
        lda #HIT_XR
        sec
        sbc xscroll
        lsr
        lsr
        lsr
        sta hit_cr
        lda ypos                ; top corners
        clc
        adc #HIT_Y0
        jsr test_row
        bcs @done
        lda ypos                ; bottom corners
        clc
        adc #HIT_Y1
        jsr test_row
@done:  rts

; A = sprite Y of a line of the hit box: test its two corners.
test_row:
        sec
        sbc #50
        bcs @onscreen
        lda #0                  ; in the top border: row 0
@onscreen:
        lsr
        lsr
        lsr
        tax
        lda row_lo,x
        sta rowptr
        lda row_hi,x
        sta rowptr+1
        ldy hit_cl
        jsr @pipe
        bcs @hit
        ldy hit_cr
@pipe:  lda (rowptr),y          ; C = 1 if CH_BODY <= char < CH_BODY + 6
        sec
        sbc #CH_BODY
        cmp #2 * PIPE_W
        bcs @no
        sec
@hit:   rts
@no:    clc
        rts

; One more point (decimal mode: score is BCD, 0-999).
add_point:
        sed
        clc
        lda score
        adc #1
        sta score
        lda score+1
        adc #0
        sta score+1
        cld
        lda #SFX_POINT
        jsr play_sfx
.ifdef AUTOPLAY
        lda gaps_out            ; this pipe is behind: aim at the next
        clc
        adc #1
        and #3
        sta gaps_out
.endif
        ; (falls through)

; Draw the score into its sprite with our digits (score_font): 3 digits
; side by side, 8 x 8 each, in rows 0-7 of the sprite (3 bytes per row).
; Leading zeros are left blank, and the sprites move right so that the
; digits stay centred.
render_score:
        lda score+1             ; the three digits, hundreds first
        and #$0F
        sta digits
        lda score
        lsr
        lsr
        lsr
        lsr
        sta digits+1
        lda score
        and #$0F
        sta digits+2
        ldx #0                  ; blank the leading zeros (at most 2)
@lead:  lda digits,x
        bne @centre
        lda #10                 ; the blank glyph
        sta digits,x
        inx
        cpx #2
        bne @lead
@centre:
        txa                     ; 8 pixels right per blank digit
        asl
        asl
        asl
        clc
        adc #SCORE_X
        sta SPR1_X
        adc #SHADOW
        sta SPR2_X
.repeat 3, k
        lda digits + k          ; Y = 8 * glyph
        asl
        asl
        asl
        tay
  .repeat 8, row
        lda score_font + row,y
        sta SCOREDATA + row*3 + k
  .endrepeat
.endrepeat
        rts

; S: music on and off (the sound effects stay), then the song of the moment.
toggle_music:
        lda music_on
        eor #1
        sta music_on
        bne @on
        jmp stop_music
@on:    lda state
        cmp #ST_READY
        bne @game
        lda #SONG_TITLE
        jmp play_song
@game:  cmp #ST_PLAY
        bne @none
        lda #SONG_GAME
        jmp play_song
@none:  rts

flap:
        lda #<FLAP_VEL
        sta vel
        lda #>FLAP_VEL
        sta vel+1
        lda #SFX_FLAP
        jmp play_sfx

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

; --- sound -------------------------------------------------------------------------

        .include "sound.s"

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
        lda msg_shown
        cmp #M_OVER
        bne @done
        ldy #SCORE_AT           ; the numbers in the "score ... best" line
        lda score
        ldx score+1
        jsr put_number
        ldy #BEST_AT
        lda best
        ldx best+1
        jsr put_number
@done:  rts

; Print the BCD number X:A (hundreds in X) at SCORE_LINE + Y, three
; characters, leading zeros as spaces. Returns Y after the last character.
put_number:
        sta numlo
        stx numhi
        lda #0
        sta started
        lda numhi
        and #$0F
        jsr @digit
        lda numlo
        lsr
        lsr
        lsr
        lsr
        jsr @digit
        inc started             ; the last digit, even if 0
        lda numlo
        and #$0F
@digit: bne @num
        ldx started
        bne @num
        lda #CH_SPACE
        bne @put
@num:   ldx #1
        stx started
        ora #CH_ZERO
@put:   sta SCORE_LINE,y
        lda #C_TEXT
        sta SCORE_LINE + (COLORRAM - SCREEN),y
        iny
        rts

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
msg_first: .byte 0, 4
msg_lines: .byte 4, 3

L0_TXT: scrcode "f l a p   6 4"
        .byte 0
L1_TXT: scrcode "get ready!"
        .byte 0
L2_TXT: scrcode "fire or space to flap"
        .byte 0
L3_TXT: scrcode "s: music on/off"
        .byte 0
L4_TXT: scrcode "game over"
        .byte 0
L5_TXT: scrcode "score 000   best 000"
        .byte 0
L6_TXT: scrcode "fire or space to try again"
        .byte 0

; centred: column = (40 - length) / 2
L0_SCR = SCREEN + 2*40 + (40-13)/2
L1_SCR = SCREEN + MSG_ROW*40 + (40-10)/2
L2_SCR = SCREEN + (MSG_ROW+2)*40 + (40-21)/2
L3_SCR = SCREEN + (MSG_ROW+6)*40 + (40-15)/2
L4_SCR = SCREEN + MSG_ROW*40 + (40-9)/2
L5_SCR = SCREEN + (MSG_ROW+2)*40 + (40-20)/2
L6_SCR = SCREEN + (MSG_ROW+4)*40 + (40-26)/2
SCORE_LINE = L5_SCR             ; put_number writes the numbers here
SCORE_AT = 6                    ; "score " is 6 characters
BEST_AT  = 17                   ; "score 000   best " is 17

lines_scr_lo: .byte <L0_SCR, <L1_SCR, <L2_SCR, <L3_SCR, <L4_SCR, <L5_SCR, <L6_SCR
lines_scr_hi: .byte >L0_SCR, >L1_SCR, >L2_SCR, >L3_SCR, >L4_SCR, >L5_SCR, >L6_SCR
lines_txt_lo: .byte <L0_TXT, <L1_TXT, <L2_TXT, <L3_TXT, <L4_TXT, <L5_TXT, <L6_TXT
lines_txt_hi: .byte >L0_TXT, >L1_TXT, >L2_TXT, >L3_TXT, >L4_TXT, >L5_TXT, >L6_TXT

; Start of each scrolling row in screen memory, for check_hit
row_lo:
.repeat PLAY_ROWS, r
        .byte <(SCREEN + r*40)
.endrepeat
row_hi:
.repeat PLAY_ROWS, r
        .byte >(SCREEN + r*40)
.endrepeat

; Our digits for the score, 8 x 8, drawn bold so that they stay readable
; when the sprite is expanded (the ROM zero has a slash and looks like a 9).
;   .XXXXX.  ...XX..  .XXXXX.  .XXXXX.  ....XX.
;   XX...XX  ..XXX..  XX...XX  XX...XX  ...XXX.
;   XX...XX  .XXXX..  .....XX  .....XX  ..XXXX.
;   XX...XX  ...XX..  ..XXXX.  ...XXX.  .XX.XX.
;   XX...XX  ...XX..  .XX....  .....XX  XXXXXXX
;   XX...XX  ...XX..  XX.....  XX...XX  ....XX.
;   .XXXXX.  .XXXXXX  XXXXXXX  .XXXXX.  ....XX.
;
;   XXXXXXX  ..XXXX.  XXXXXXX  .XXXXX.  .XXXXX.
;   XX.....  .XX....  .....XX  XX...XX  XX...XX
;   XXXXXX.  XX.....  ....XX.  XX...XX  XX...XX
;   .....XX  XXXXXX.  ...XX..  .XXXXX.  .XXXXXX
;   .....XX  XX...XX  ..XX...  XX...XX  .....XX
;   XX...XX  XX...XX  ..XX...  XX...XX  ....XX.
;   .XXXXX.  .XXXXX.  ..XX...  .XXXXX.  .XXXX..
score_font:
        .byte $7C, $C6, $C6, $C6, $C6, $C6, $7C, $00    ; 0
        .byte $18, $38, $78, $18, $18, $18, $7E, $00    ; 1
        .byte $7C, $C6, $06, $3C, $60, $C0, $FE, $00    ; 2
        .byte $7C, $C6, $06, $1C, $06, $C6, $7C, $00    ; 3
        .byte $0C, $1C, $3C, $6C, $FE, $0C, $0C, $00    ; 4
        .byte $FE, $C0, $FC, $06, $06, $C6, $7C, $00    ; 5
        .byte $3C, $60, $C0, $FC, $C6, $C6, $7C, $00    ; 6
        .byte $FE, $06, $0C, $18, $30, $30, $30, $00    ; 7
        .byte $7C, $C6, $C6, $7C, $C6, $C6, $7C, $00    ; 8
        .byte $7C, $C6, $C6, $7E, $06, $0C, $78, $00    ; 9
        .byte $00, $00, $00, $00, $00, $00, $00, $00    ; blank (a leading zero)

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
score:      .res 2              ; BCD, lo (tens, units) and hi (hundreds)
best:       .res 2              ; best score since the program started
digits:     .res 3              ; render_score: glyphs to draw (10 = blank)
hit_cl:     .res 1              ; check_hit: columns of the box's sides
hit_cr:     .res 1
numlo:      .res 1              ; put_number
numhi:      .res 1
started:    .res 1
skey:       .res 1              ; S was down (bit 5)
.ifdef AUTOPLAY
gaps:       .res 4              ; gap_top of the pipes not yet passed
gaps_in:    .res 1              ; ring buffer: next free entry
gaps_out:   .res 1              ; ... and the next pipe to pass
.endif
