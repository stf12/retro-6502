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
; Step 5: levels. Training, Normal and Champion, chosen on the title screen,
; each with its best score. Training gets harder every 50 points, up to
; Normal.
; Step 6: parallax. A skyline in rows 16-20 moves at half the speed of the
; pipes (its characters are rotated a pixel to the right every other frame)
; and clouds, sprites behind the pipes, at a quarter of it.
; Step 7: the title logo. "FLAP 64" in big multicolour characters with a
; black outline, crossed by six rainbow stripes: raster interrupts change
; $D023 a few lines apart while the beam draws it.
; Step 8: the title moves. The logo's colours cycle down its stripes, and
; FIRE TO FLY blinks on a line of its own.
; Step 9: HARDER. When Training steps up, HARDER rises over the pipes in
; rainbow colours (sprites 6 and 7), the border flashes, and a fanfare plays
; alone while the music holds.
; Step 10: the best scores on disk. The game reads them at the start from the
; file "flap64-best" on the drive it was loaded from, and writes them when a
; record falls; R on the title screen, pressed twice, resets them.
;
; Controls
;   joystick in port 2: fire or up      flap
;   space                               flap
;   title screen: up / down, 1 2 3      choose the level (up does not flap)
;   S                                   music on / off
;   title screen: R, then R again       reset the best scores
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
SPR3_COL = $D02A                ; the clouds' colours: $D02A-$D02C
SPR6_COL = $D02D                ; HARDER: sprites 6 and 7
SPR7_COL = $D02E
SPR6_X  = $D00C
SPR6_Y  = $D00D
SPR7_X  = $D00E
SPR7_Y  = $D00F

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
K_SETMSG   = $FF90              ; disk I/O through the KERNAL (step 10)
K_SETLFS   = $FFBA
K_SETNAM   = $FFBD
K_OPEN     = $FFC0
K_CLOSE    = $FFC3
K_LOAD     = $FFD5
K_SAVE     = $FFD8
K_DEVICE   = $BA                ; the last device used: the one we came from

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
NCLOUDS  = 3                    ; sprites 3, 4, 5, behind the characters
CLOUDDATA = SCOREDATA + 64      ; their frames, copied here at start
HARDERDATA = CLOUDDATA + 3*64   ; HARDER: two sprites, built from the charset
CLOUDPTR = SCOREPTR + 1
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
CH_SKY0  = 72                   ; the skyline: 40 characters from here
BAND_ROW = 16                   ; screen rows 16-20
BAND_ROWS = 5
TILE_W   = 8                    ; the skyline repeats every 8 columns
SKYCHARS = CHARSET + CH_SKY0*8
CH_LOGO0 = 112                  ; the logo: NLOGOCHARS characters from here
LOGOCHARS = CHARSET + CH_LOGO0*8
LOGO_ROW = 1                    ; screen rows 1-4 ...
LOGO_COL = 10                   ; ... columns 10-29
LOGO_TOP = 51 + LOGO_ROW*8      ; raster line of its first pixel line
.assert C_TEXT = 0, error, "do_ready's blink needs C_TEXT = 0"
CYCLE_FRAMES = 6                ; the logo's colours move a stripe every 6 frames
FIRE_ROW = 17                   ; FIRE TO FLY, blinking, below the menu
FIRE_LEN = 11

; Colours
C_BLACK  = 0
C_WHITE  = 1
C_BLUE   = 6
C_CYAN   = 3
C_GREEN  = 5
C_YELLOW = 7
C_ORANGE = 8
C_LGREY  = 15
C_RED    = 2
C_PURPLE = 4
C_LGREEN = 13
MC       = 8                    ; colour RAM bit 3: multicolour character

C_SKY    = C_CYAN
C_SHINE  = C_WHITE              ; multicolour %01 ($D022): the pipes' shine,
                                ; the skyline, the grass; white like the
                                ; clouds, which show through it (see
                                ; docs/flappy.md, Parallax)
C_TEXT   = C_BLACK              ; < 8: a normal (hires) character
C_MENU   = C_BLUE               ; the levels not chosen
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
Y_START  = 92                   ; where the bird hovers before the start
DEAD_WAIT = 40                  ; frames before a press restarts (0.8 s)
MSG_ROW  = 10                   ; game over: rows MSG_ROW..MSG_ROW+4 (above
                                ; the skyline)

SPEED    = 2                    ; scrolling, pixels per frame (1-7)
PLAY_ROWS = GROUND_ROW          ; rows 0-20 scroll with the pipes
PIPE_W   = 3                    ; pipe width, columns
FIRST_PIPE = 4                  ; empty columns before the first pipe
GAP_MIN  = 2                    ; at least 2 rows of pipe above the gap
                                ; (and below it: see pick_gap)

; The bird's hit box: the drawn bird is 24 x 18 pixels; the box leaves a
; margin of 3 or 4 pixels on every side (see the stages), so a wing tip or
; the beak touching a pipe edge is forgiven.
BIRD_SX  = BIRD_X - 24          ; the bird's left edge in screen X (72)

; A pipe is a point when its right column reaches SCORE_COL after a coarse
; scroll: it is then shown at x = 8 * 7 + 6 .. + 13 = 62 .. 69, left of the
; hit box (which starts at x = 75 or 76).
SCORE_COL = 7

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

; Levels and difficulty stages (see the stage_* tables)
L_TRAINING = 0
L_NORMAL   = 1
L_CHAMPION = 2
NLEVELS    = 3
TRAINING_TOP = 2                ; Training climbs from stage 0 to stage 2
FLASH_FRAMES = 50               ; the score flashes for 1 s at a stage up
HARDER_FRAMES = 60              ; HARDER is shown 1.2 s ...
HARDER_Y = 118                  ; ... rising from this sprite Y
HARDER_X = 24 + 160 - 48        ; two expanded sprites, 96 pixels, centred
HOLD_FRAMES = 40                ; the music waits for the fanfare

; Messages (index into the msg_* tables)
M_NONE   = $FF
M_READY  = 0
M_OVER   = 1

BEST_FILE_LEN = 11              ; "F64", version, 3 x best lo, 3 x best hi, sum
LOADBUF = $C000                 ; the file is loaded here and checked first
RESET_FRAMES = 150              ; 3 s to press R a second time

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
        ldx #NLEVELS-1          ; no best scores yet ...
@best:  sta best_lo,x
        sta best_hi,x
        dex
        bpl @best
        sta best_dirty
        sta rconfirm
        sta rkey
        jsr K_SETMSG            ; (A = 0) the KERNAL prints no messages
        jsr load_best           ; ... unless the disk has them
        lda #0
        sta joyprev
        sta flash
        sta logo_on             ; no logo yet
        sta cyc_off
        sta cyc_timer
        lda #L_NORMAL           ; the level chosen at the start
        sta level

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
        lda #C_SHINE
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
        sta SPR_MC              ; bird multicolour, score and clouds hires
        lda #%11111110
        sta SPR_XEXP            ; score sprites, clouds, HARDER double size
        sta SPR_YEXP
        lda #%111000
        sta SPR_PRIO            ; the clouds behind the characters
        lda #0
        sta SPR_XMSB
        lda #BIRD_X
        sta SPR0_X
        lda #HARDER_X           ; HARDER: sprites 6 and 7, side by side
        sta SPR6_X
        lda #HARDER_X + 48
        sta SPR7_X
        lda #CLOUDPTR + 3
        sta SPRPTR+6
        lda #CLOUDPTR + 4
        sta SPRPTR+7
        jsr make_harder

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

        ; the clouds: frames, pointers, colour, height, where they start
        ldx #NCLOUDS*64-1
@cf:    lda cloud_frames,x
        sta CLOUDDATA,x
        dex
        cpx #$FF
        bne @cf
        ldx #NCLOUDS-1
@cl:    txa
        clc
        adc #CLOUDPTR
        sta SPRPTR+3,x
        lda #C_WHITE
        sta SPR3_COL,x
        ldy cloud_reg,x
        lda cloud_y,x
        sta SPR0_Y,y
        lda cloud_x0,x
        sta cloud_xl,x
        lda #0
        sta cloud_xh,x
        dex
        bpl @cl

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
        beq @save
        jsr show_message
        jmp main
@save:  lda best_dirty          ; a new record, or a reset: on the disk,
        beq @menu               ; never while flying
        lda state
        cmp #ST_PLAY
        beq @menu
        jsr save_best
        jmp main
@menu:  lda msg_shown           ; the title: redraw the menu when the level
        cmp #M_READY            ; changes, and the hint line when R asks
        bne main                ; for its confirmation
        ldx #5                  ; line 5: the hints; 6: "press r again"
        lda rconfirm
        beq @hint
        inx
@hint:  cpx rshown
        beq @level
        stx rshown
        jsr print
@level: lda level
        cmp menu_shown
        beq main
        jsr draw_menu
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
        ldx #0                  ; the skyline, 320 bytes
@sky:   lda skyline_chars,x
        sta SKYCHARS,x
        lda skyline_chars+160,x
        sta SKYCHARS+160,x
        inx
        cpx #160
        bne @sky
        ldx #0                  ; the logo
@logo:  lda logo_chars,x
        sta LOGOCHARS,x
        lda a:logo_chars+NLOGOCHARS*4,x
        sta a:LOGOCHARS+NLOGOCHARS*4,x
        inx
        cpx #NLOGOCHARS*4
        bne @logo
        rts

; --- interrupt ------------------------------------------------------------------

irq:
        lda #$01
        sta VIC_IRQFLAG         ; acknowledge the raster interrupt
        jsr frame
        lda logo_on             ; the logo on screen: its stripes this frame
        beq @exit
        ldx cyc_off             ; the colours of this frame: the first now
        lda rainbow,x           ; (in the border), the others into
        sta VIC_BGCOL2          ; stripe_col for logo_irq, then green
        ldy #0
@col:   inx
        lda rainbow,x
        sta stripe_col,y
        iny
        cpy #5
        bne @col
        lda #C_GREEN
        sta stripe_col+5
        lda #0
        sta stripe
        lda stripe_line
        sta VIC_RASTER
        lda #<logo_irq
        sta IRQ_VECTOR
        lda #>logo_irq
        sta IRQ_VECTOR+1
@exit:  jmp IRQ_EXIT            ; skips the KERNAL keyboard scan

; The logo's stripes: an interrupt on the line before each stripe changes
; $D023. Between the raster interrupt and the store go the KERNAL's entry
; (about 29 cycles), the 7 of the interrupt and the instructions below:
; the colour changes near cycle 60 of the line, in the right border, and
; never later than the first columns of the next line, far from the logo
; (columns 10-29). The lines before a stripe are never bad lines. After
; the last stripe, $D023 is green again and the next interrupt is irq.
logo_irq:
        lda #$01
        sta VIC_IRQFLAG
        ldx stripe
        lda stripe_col,x
        sta VIC_BGCOL2
        inx
        stx stripe
        lda stripe_line,x
        beq @last
        sta VIC_RASTER
        jmp IRQ_EXIT
@last:  lda #250                ; back to the frame interrupt
        sta VIC_RASTER
        lda #<irq
        sta IRQ_VECTOR
        lda #>irq
        sta IRQ_VECTOR+1
        jmp IRQ_EXIT

; One frame of work, below the visible screen.
frame:
        inc tick
        lda state
        cmp #ST_PLAY
        bne @noscroll
        jsr scroll              ; first, while the beam is in the border
        lda xscroll             ; every other frame, never with a coarse
        and #3                  ; scroll (fine scroll 4 and 0): the skyline
        bne @noscroll           ; moves a pixel back
        jsr rotate_skyline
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
@sound: jsr move_clouds
        jsr update_harder
        jsr update_sprite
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
        jmp band_column
@newpipe:
        ldx pipe_space          ; sky columns after this pipe, + 1
        inx
        stx pipe_wait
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
        pha
        txa
        clc
        adc gap_rows
        tax
        pla
        sta colbuf,x            ; ... and just below it
        lda #CH_SPACE           ; and the gap itself
        ldx gap_top
        ldy gap_rows
@gap:   sta colbuf,x
        inx
        dey
        bne @gap
        ; (falls through)

; In rows 16-20 the sky of the new column is the skyline: its tile column
; bg_tcol, which then moves on (0-7).
band_column:
        ldx #BAND_ROWS-1
@row:   lda colbuf+BAND_ROW,x
        cmp #CH_SPACE
        bne @next               ; a pipe stays a pipe
        lda band_first,x
        clc
        adc bg_tcol
        sta colbuf+BAND_ROW,x
@next:  dex
        bpl @row
        lda bg_tcol
        clc
        adc #1
        and #TILE_W-1
        sta bg_tcol
        rts

; Rotate the whole skyline tile one multicolour pixel (2 bits) to the right:
; each line of each band row is 8 bytes (characters 0-7) taken as one
; 64-bit number, and the bits that fall off the right come back on the
; left. Called on frames without a coarse scroll, it makes the skyline move
; 2 pixels less than the screen every other frame: half the speed.
; About 5,200 cycles.
rotate_skyline:
.repeat BAND_ROWS, row
        ldx #7                  ; line
:
  .repeat 2
        lda SKYCHARS + row*TILE_W*8 + (TILE_W-1)*8,x
        lsr                     ; the rightmost bit of the line -> carry
    .repeat TILE_W, ch
        ror SKYCHARS + row*TILE_W*8 + ch*8,x
    .endrepeat
  .endrepeat
        dex
        bpl :-
.endrepeat
        rts

; Rows 16-20 of every column: the skyline, column c showing tile column
; c mod 8. The next column to come in (logical column 40) is tile column 0.
draw_band:
        ldx #39
@col:   txa
        and #TILE_W-1
.repeat BAND_ROWS, r
        clc
        adc #(r = 0) * CH_SKY0 + (r > 0) * TILE_W
        sta SCREEN + (BAND_ROW + r)*40,x
.endrepeat
        dex
        bpl @col
        lda #0
        sta bg_tcol
        rts

; The next gap_top: random, between GAP_MIN and the lowest that leaves 2
; rows of pipe under the gap, and at most gap_jump rows away from the last
; one (the jumps from top to bottom are what makes the game hard).
pick_gap:
        lda #PLAY_ROWS - 2      ; gap_hi = min(PLAY_ROWS - 2 - gap_rows,
        sec                     ;              gap_top + gap_jump)
        sbc gap_rows
        sta gap_hi
        lda gap_top
        clc
        adc gap_jump
        cmp gap_hi
        bcs @lo
        sta gap_hi
@lo:    lda gap_top             ; gap_lo = max(GAP_MIN, gap_top - gap_jump)
        sec
        sbc gap_jump
        bcc @min                ; below 0
        cmp #GAP_MIN
        bcs @setlo
@min:   lda #GAP_MIN
@setlo: sta gap_lo
        lda gap_hi              ; a random value in gap_lo .. gap_hi
        sec                     ; (at most 16 of them)
        sbc gap_lo
        sta tmp
@again: jsr random
        and #$0F
        cmp tmp
        beq @ok
        bcs @again
@ok:    clc
        adc gap_lo
        sta gap_top
        rts

; Stage A: copy its parameters (stage_* tables) into the variables the game
; uses, and work out the hit box from its margin.
set_stage:
        sta stage
        tax
        lda stage_gap,x
        sta gap_rows
        lda stage_space,x
        sta pipe_space
        lda stage_jump,x
        sta gap_jump
        lda stage_margin,x
        sta hit_y0              ; top: the margin
        clc
        adc #BIRD_SX
        sta hit_xl              ; left: the bird's edge + the margin
        lda #BIRD_SX + 23       ; right: the bird's last column - the margin
        sec
        sbc stage_margin,x
        sta hit_xr
        lda #17                 ; bottom: the bird's last line - the margin
        sec
        sbc stage_margin,x
        sta hit_y1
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

; press = 1 for one frame when a flap button goes down; quit = 1 while
; run/stop is down; S switches the music; on the title screen, the menu.
; Flap buttons: fire and space, and joystick up except on the title screen,
; where up and down move in the menu.
read_controls:
        ; joystick 2: with every keyboard column released, port A shows
        ; the stick (0 = pressed): bit 0 up, bit 1 down, bit 4 fire
        lda #$FF
        sta CIA1_PRA
        lda CIA1_PRA
        eor #$FF
        and #$13
        sta joy
        ; keyboard column 7: 1 is row 0, 2 row 3, space row 4, run/stop row 7
        lda #$7F
        sta CIA1_PRA
        lda CIA1_PRB            ; dummy read: let the lines settle
        lda CIA1_PRB
        eor #$FF
        sta col7
        ; keyboard column 1: 3 is row 0, S row 5
        lda #$FD
        sta CIA1_PRA
        lda CIA1_PRB
        lda CIA1_PRB
        eor #$FF
        sta col1
        ; keyboard column 2: R is row 1
        lda #$FB
        sta CIA1_PRA
        lda CIA1_PRB
        lda CIA1_PRB
        eor #$FF
        sta col2
        lda #$FF
        sta CIA1_PRA            ; release the columns again
        lda col7
        and #$80
        beq @noquit
        sta quit
@noquit:
        jsr reset_key
        lda col1                ; S went down: music on / off
        and #$20
        tax
        eor skey
        beq @nos
        stx skey
        txa
        beq @nos
        jsr toggle_music
@nos:   lda col7                ; the flap buttons
        and #$10                ; space
        sta tmp
        lda joy
        and #$10                ; fire
        ora tmp
        sta tmp
        lda state
        cmp #ST_READY
        beq @buttons
        lda joy                 ; up, except on the title screen
        and #$01
        ora tmp
        sta tmp
@buttons:
        lda tmp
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
        lda state
        cmp #ST_READY
        bne @done
        jmp menu_input
@done:  rts

; The level menu: joystick up / down (when pushed, not while held) or the
; keys 1, 2, 3.
menu_input:
        lda joy
        and #$03
        tax
        eor joyprev             ; bits that changed ...
        stx joyprev
        and joyprev             ; ... and are down now: just pushed
        sta tmp
        lsr tmp                 ; up
        bcc @down
        lda level
        beq @keys
        dec level
        jmp @keys
@down:  lsr tmp
        bcc @keys
        lda level
        cmp #NLEVELS-1
        beq @keys
        inc level
@keys:  lda col7
        lsr                     ; 1: row 0
        bcc @k2
        lda #L_TRAINING
        sta level
@k2:    lda col7
        and #$08                ; 2: row 3
        beq @k3
        lda #L_NORMAL
        sta level
@k3:    lda col1
        lsr                     ; 3: row 0 of column 1
        bcc @kd
        lda #L_CHAMPION
        sta level
@kd:    rts

.ifdef AUTOPLAY
; Demo mode: flap whenever the bird is below its target and not climbing,
; starting the game and restarting it by itself. The target keeps the bird
; in the gap of the next pipe to pass (or mid screen when there is none):
; next_column queues every new gap_top in gaps, add_point takes it off.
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
        lda gap_rows            ; target = 50 + 8 * gap_top + 4 * gap_rows + 8
        asl                     ; (see docs/flappy.md)
        asl
        adc #50 + 8
        sta ap_tmp
        lda gaps,x
        asl
        asl
        asl
        adc ap_tmp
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
        sta harder              ; no HARDER, and the border black again
        sta VIC_BORDER
        lda #C_TEXT
        jsr clear_playfield
        lda #M_READY
        sta msg
        lda #%111001            ; the bird and the clouds: the title is on
                                ; screen, no score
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
        dec cyc_timer           ; the logo's colours move down a stripe
        bpl @blink
        lda #CYCLE_FRAMES-1
        sta cyc_timer
        dec cyc_off
        bpl @blink
        lda #5
        sta cyc_off
@blink: lda tick                ; FIRE TO FLY: 16 frames in black, 16 in
        and #$10                ; the colour of the sky (hidden)
        beq @on                 ; A = 0 = C_TEXT
        lda #C_SKY
@on:    ldx #FIRE_LEN-1
@fire:  sta COLORRAM + FIRE_ROW*40 + (40-FIRE_LEN)/2,x
        dex
        bpl @fire
        lda press
        beq @wait
        jsr start_play
@wait:  rts

; The first flap: clear the texts, colour the sky for the pipes, prepare
; the scenery, show the score.
start_play:
        lda #ST_PLAY
        sta state
        lda #0                  ; no logo, no stripes, no reset to confirm
        sta logo_on
        sta rconfirm
        lda #M_NONE
        sta msg
        lda #C_PIPE
        jsr clear_playfield
        jsr draw_band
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
        sta flash
        ldx level               ; the level's first stage
        lda level_stage,x
        jsr set_stage
        lda #6                  ; the gap before the first: mid screen
        sta gap_top
        lda seed                ; mix in the time of the first flap
        eor tick
        bne @seed
        lda #1
@seed:  sta seed
        jsr next_column
        jsr render_score
        lda #%111111            ; bird, score, its shadow, the clouds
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
        ldx level               ; the level's best = max(best, score); BCD
        lda score+1             ; compares like binary
        cmp best_hi,x
        bcc @msg
        bne @new
        lda score
        cmp best_lo,x
        bcc @msg
        beq @msg                ; the same score is no record
@new:   lda score
        sta best_lo,x
        lda score+1
        sta best_hi,x
        lda #1                  ; main writes it on the disk
        sta best_dirty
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

; --- best scores on disk (step 10) -------------------------------------------------

; The file "flap64-best", 11 bytes: "F64", version 1, the best scores (lo of
; the three levels, then hi, BCD as in best_lo/best_hi), then the sum of the
; first 10 bytes. It goes on the drive the game was loaded from ($BA), or 8.

; Which drive: the last one used, if it is a disk drive, else 8.
disk_device:
        lda K_DEVICE
        cmp #8
        bcs @ok
        lda #8
@ok:    sta disk_dev
        rts

; At the start, still with the KERNAL's interrupt: load the file at LOADBUF
; and take the scores only if it is ours (length, "F64", version, sum).
; No drive, no file, an error: the scores stay 0.
load_best:
        jsr disk_device
        tax
        lda #1
        ldy #0                  ; secondary address 0: load at X/Y
        jsr K_SETLFS
        lda #BEST_NAME_LEN
        ldx #<best_name
        ldy #>best_name
        jsr K_SETNAM
        lda #0                  ; 0 = load (not verify)
        ldx #<LOADBUF
        ldy #>LOADBUF
        jsr K_LOAD
        bcs @no                 ; an error
        cpx #<(LOADBUF + BEST_FILE_LEN)
        bne @no                 ; X/Y = the end: the length must be ours
        cpy #>(LOADBUF + BEST_FILE_LEN)
        bne @no
        ldx #3
@magic: lda LOADBUF,x
        cmp best_magic,x
        bne @no
        dex
        bpl @magic
        jsr best_sum            ; A = sum of LOADBUF[0..9]
        cmp LOADBUF + BEST_FILE_LEN - 1
        bne @no
        ldx #NLEVELS*2 - 1      ; best_lo and best_hi follow each other
@copy:  lda LOADBUF + 4,x
        sta best_lo,x
        dex
        bpl @copy
@no:    rts

; A = the sum of the first 10 bytes at LOADBUF (save_best adds its own).
best_sum:
        lda #0
        clc
        ldx #BEST_FILE_LEN - 2
@add:   adc LOADBUF,x
        dex
        bpl @add
        rts

; Write the file. Called by main (never in flight): our interrupt stops,
; the sound goes quiet, the KERNAL talks to the drive, then all goes on.
; With the Kung Fu Flash or an SD2IEC it takes a moment; with a 1541 a few
; seconds, the screen still. Errors (no drive, a full disk) are ignored:
; the scores stay in memory.
save_best:
        lda #0
        sta best_dirty
        ldx #3                  ; the buffer: magic, scores, sum
@magic: lda best_magic,x
        sta savebuf,x
        dex
        bpl @magic
        ldx #NLEVELS*2 - 1
@copy:  lda best_lo,x
        sta savebuf + 4,x
        dex
        bpl @copy
        lda #0
        clc
        ldx #BEST_FILE_LEN - 2
@add:   adc savebuf,x
        dex
        bpl @add
        sta savebuf + BEST_FILE_LEN - 1
        sei                     ; our interrupt off, the sound quiet
        lda #0
        sta VIC_IRQMASK
        sta SID_VOL
        lda #$FF
        sta VIC_IRQFLAG
        cli                     ; (no interrupt source is left on)
        jsr disk_device
        ; scratch the old file ("@0:" has a bug on the 1541): open 15,dev,15
        lda #SCRATCH_LEN
        ldx #<scratch_cmd
        ldy #>scratch_cmd
        jsr K_SETNAM
        lda #15
        ldx disk_dev
        ldy #15
        jsr K_SETLFS
        jsr K_OPEN
        lda #15
        jsr K_CLOSE
        ; save savebuf
        lda #BEST_NAME_LEN
        ldx #<best_name
        ldy #>best_name
        jsr K_SETNAM
        lda #1
        ldx disk_dev
        ldy #0
        jsr K_SETLFS
        lda #<savebuf
        sta dst
        lda #>savebuf
        sta dst+1
        lda #dst                ; A = zero page pointer to the start
        ldx #<(savebuf + BEST_FILE_LEN)
        ldy #>(savebuf + BEST_FILE_LEN)
        jsr K_SAVE
        sei                     ; all back on
        lda #$0F
        sta SID_VOL
        lda #$FF
        sta VIC_IRQFLAG
        lda #$01
        sta VIC_IRQMASK
        cli
        rts

; R on the title screen (from read_controls, every frame): the first press
; asks for a confirmation for RESET_FRAMES frames, the second resets the
; best scores of the three levels and has them written on the disk.
reset_key:
        lda col2
        and #$02
        tax
        eor rkey
        beq @tick               ; no change
        stx rkey
        txa
        beq @tick               ; released
        lda state
        cmp #ST_READY
        bne @tick
        lda msg_shown
        cmp #M_READY
        bne @tick
        lda rconfirm
        bne @reset
        lda #RESET_FRAMES       ; first press: ask
        sta rconfirm
        rts
@reset: lda #0
        sta rconfirm
        ldx #NLEVELS*2 - 1
@zero:  sta best_lo,x
        dex
        bpl @zero
        lda #$FF                ; the menu shows the new scores
        sta menu_shown
        lda #1
        sta best_dirty
        lda #SFX_POINT
        jmp play_sfx
@tick:  lda rconfirm            ; the confirmation runs out
        beq @done
        dec rconfirm
@done:  rts

; --- collisions and score ---------------------------------------------------------

; C = 1 if one of the four corners of the hit box is on a pipe character.
; Column of a screen X: the VIC draws column c from x = 8c + xscroll, so
; c = (x - xscroll) / 8. Row of a sprite Y: (y - 50) / 8; above the screen
; (in the top border) counts as row 0, where the pipes reach up to the top.
check_hit:
        lda hit_xl
        sec
        sbc xscroll
        lsr
        lsr
        lsr
        sta hit_cl
        lda hit_xr
        sec
        sbc xscroll
        lsr
        lsr
        lsr
        sta hit_cr
        lda ypos                ; top corners
        clc
        adc hit_y0
        jsr test_row
        bcs @done
        lda ypos                ; bottom corners
        clc
        adc hit_y1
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
        lda level               ; Training: one stage up every 50 points,
        bne @point              ; up to TRAINING_TOP
        ldx #2                  ; the stage for this score: 2 from 100,
        lda score+1             ; 1 from 50, else 0
        bne @want
        dex
        lda score
        cmp #$50
        bcs @want
        dex
@want:  cpx stage
        beq @point
        txa
        jsr set_stage
        lda #FLASH_FRAMES
        sta flash
        jsr start_harder
        lda #HOLD_FRAMES        ; the music waits: the fanfare sounds alone
        jsr hold_music
        lda #SFX_LEVELUP
        bne @sfx
@point: lda #SFX_POINT
@sfx:   jsr play_sfx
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

; The clouds drift a pixel left every other frame: a quarter of the pipes'
; speed. One gone past the left edge comes back from the right, a little
; further each time. Their X is 16 bits, signed; the VIC-II (PAL) shows a
; sprite at X = -1 ... -24 when given 503 ... 480, so a cloud slides out
; of the left border instead of vanishing.
move_clouds:
        lda tick
        lsr
        bcc @write              ; odd frames only
        ldx #NCLOUDS-1
@move:  lda cloud_xl,x
        sec
        sbc #1
        sta cloud_xl,x
        lda cloud_xh,x
        sbc #0
        sta cloud_xh,x
        bpl @next               ; still 0 or more
        lda cloud_xl,x          ; below -48 (xl < $D0): gone, start again
        cmp #<-48               ; off the right edge, 344 + 0..63
        bcs @next
        jsr random
        and #63
        clc
        adc #<344
        sta cloud_xl,x
        lda #>344
        adc #0
        sta cloud_xh,x
@next:  dex
        bpl @move
@write: lda #0
        sta xmsb
        ldx #NCLOUDS-1
@reg:   ldy cloud_reg,x
        lda cloud_xh,x
        bmi @neg
        lda cloud_xl,x          ; 0-511: bit 8 is cloud_xh
        sta SPR0_X,y
        lda cloud_xh,x
        beq @low
        bne @msb
@neg:   lda cloud_xl,x          ; -48 ... -1: the VIC-II wants 504 + x
        clc                     ; = 256 + ($F8 + xl)
        adc #$F8
        sta SPR0_X,y
@msb:   lda msb_bit,x
        ora xmsb
        sta xmsb
@low:   dex
        bpl @reg
        lda xmsb                ; the bird and the score are below 256
        sta SPR_XMSB
        rts

update_sprite:
        lda flash               ; a stage up: the score flashes yellow
        beq @white
        dec flash
        and #4
        beq @white
        lda #C_YELLOW
        bne @colour
@white: lda #C_WHITE
@colour:
        sta SPR1_COL
        lda ypos
        sta SPR0_Y
        lda wing
        clc
        adc #SPRBASE
        sta SPRPTR
        rts

; --- sound -------------------------------------------------------------------------

        .include "sound.s"

; --- HARDER -----------------------------------------------------------------------

; Build the two HARDER sprites from the charset's letters (8 lines each, 3
; letters a sprite, one per byte column), made bold: each line ORed with
; itself a pixel to the right. Called once, after make_charset.
make_harder:
        lda #0
        ldx #127
@clr:   sta HARDERDATA,x
        dex
        bpl @clr
        ldx #5
@letter:
        stx hk
        lda harder_code,x       ; the letter's glyph in the charset
        asl
        asl
        asl
        tay
        lda harder_off,x        ; where it goes in the sprites
        tax
        lda #8
        sta hrow
@row:   lda CHARSET,y
        sta hb
        lsr
        ora hb
        sta HARDERDATA,x
        iny
        inx
        inx
        inx
        dec hrow
        bne @row
        ldx hk
        dex
        bpl @letter
        rts

; A stage up: show HARDER from its first frame.
start_harder:
        lda #HARDER_FRAMES
        sta harder
        lda #HARDER_Y
        sta harder_y
        lda SPR_ENABLE
        ora #%11000000
        sta SPR_ENABLE
        rts

; Every frame while HARDER is shown: it rises a pixel every other frame, its
; colour runs through the rainbow and at the end fades into the sky; the
; border is white for its first frames.
update_harder:
        lda harder
        beq @done
        dec harder
        beq @off
        ldx harder
        txa
        and #1
        bne @y
        dec harder_y
@y:     lda harder_y
        sta SPR6_Y
        sta SPR7_Y
        cpx #6                  ; the last frames: fading out
        bcs @rainbow
        lda harder_fade,x
        bcc @col
@rainbow:
        txa
        lsr
        lsr
        and #7
        tay
        lda harder_cols,y
@col:   sta SPR6_COL
        sta SPR7_COL
        lda #C_BLACK            ; the border flashes white at the start
        cpx #HARDER_FRAMES - 4
        bcc @border
        lda #C_WHITE
@border:
        sta VIC_BORDER
@done:  rts
@off:   lda SPR_ENABLE
        and #%00111111
        sta SPR_ENABLE
        lda #C_BLACK
        sta VIC_BORDER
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

; Print message A (its lines, see msg_first and msg_lines), then the
; numbers: the menu with its best scores, or the score and best line.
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
        cmp #M_READY
        bne @over
        lda #5                  ; the hint line is on screen
        sta rshown
        jsr draw_logo
        jmp draw_menu
@over:  cmp #M_OVER
        bne @done
        lda #<SCORE_LINE        ; the numbers in the "score ... best" line
        sta dst
        lda #>SCORE_LINE
        sta dst+1
        lda #C_TEXT
        sta numcol
        ldy #SCORE_AT
        lda score
        ldx score+1
        jsr put_number
        ldx level
        lda best_lo,x
        pha
        lda best_hi,x
        tax
        pla
        ldy #BEST_AT
        jsr put_number
@done:  rts

; The title logo (logo.s): rows LOGO_ROW..+3, columns LOGO_COL..+19, in
; multicolour with black %11 pixels; then the stripes can start.
draw_logo:
        ldx #19
@col:
.repeat 4, r
        lda logo_map + r*20,x
        cmp #$FF
        bne :+
        lda #CH_SPACE
:       sta SCREEN + (LOGO_ROW+r)*40 + LOGO_COL,x
        lda #MC | C_BLACK
        sta COLORRAM + (LOGO_ROW+r)*40 + LOGO_COL,x
.endrepeat
        dex
        bpl @col
        lda #1
        sta logo_on
        rts

; The level menu: an arrow before the chosen level, which is black, the
; others blue, and each level's best score.
draw_menu:
        lda level
        sta menu_shown
        ldx #0
@line:  stx menu_k
        lda menu_lo,x
        sta dst
        lda menu_hi,x
        sta dst+1
        lda #C_MENU
        ldy #CH_SPACE
        cpx level
        bne @colour
        lda #C_TEXT
        ldy #'>'
@colour:
        sta numcol
        tya
        ldy #0
        sta (dst),y             ; the arrow, or a space
        lda dst+1               ; the line's colour, in the colour RAM
        pha
        clc
        adc #>(COLORRAM - SCREEN)
        sta dst+1
        lda numcol
        ldy #MENU_W - 1
@paint: sta (dst),y
        dey
        bpl @paint
        pla
        sta dst+1
        ldx menu_k              ; the level's best
        lda best_lo,x
        pha
        lda best_hi,x
        tax
        pla
        ldy #MENU_NUM
        jsr put_number
        ldx menu_k
        inx
        cpx #NLEVELS
        bne @line
        rts

; Print the BCD number X:A (hundreds in X) at (dst) + Y in colour numcol,
; three characters, leading zeros as spaces. Returns Y after the last one.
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
@put:   sta (dst),y
        lda dst+1               ; the same place in the colour RAM
        pha
        clc
        adc #>(COLORRAM - SCREEN)
        sta dst+1
        lda numcol
        sta (dst),y
        pla
        sta dst+1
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
msg_first: .byte 0, 7
msg_lines: .byte 6, 3

L0_TXT: scrcode "fire to fly"
        .byte 0

L1_TXT: scrcode "choose your level"
        .byte 0
L2_TXT: scrcode "  training     best"
        .byte 0
L3_TXT: scrcode "  normal       best"
        .byte 0
L4_TXT: scrcode "  champion     best"
        .byte 0
L5_TXT: scrcode "1-3: level  s: music  r: clear best"
        .byte 0
L6_TXT: scrcode "press r again to clear best scores "
        .byte 0
L7_TXT: scrcode "game over"
        .byte 0
L8_TXT: scrcode "score 000   best 000"
        .byte 0
L9_TXT: scrcode "fire or space to try again"
        .byte 0

; The title screen: the menu is MENU_W characters wide, from MENU_COL
MENU_ROW = 11                   ; rows 11, 13, 15
MENU_COL = 8
MENU_W   = 23                   ; arrow, name, "best", the number
MENU_NUM = 20                   ; where the best score goes in the line

; centred: column = (40 - length) / 2
L1_SCR = SCREEN + 9*40 + (40-17)/2
L2_SCR = SCREEN + MENU_ROW*40 + MENU_COL
L3_SCR = SCREEN + (MENU_ROW+2)*40 + MENU_COL
L4_SCR = SCREEN + (MENU_ROW+4)*40 + MENU_COL
L5_SCR = SCREEN + 19*40 + (40-35)/2
L6_SCR = L5_SCR                 ; in place of the hints, same length
L0_SCR = SCREEN + FIRE_ROW*40 + (40-FIRE_LEN)/2
L7_SCR = SCREEN + MSG_ROW*40 + (40-9)/2
L8_SCR = SCREEN + (MSG_ROW+2)*40 + (40-20)/2
L9_SCR = SCREEN + (MSG_ROW+4)*40 + (40-26)/2
SCORE_LINE = L8_SCR             ; put_number writes the numbers here
SCORE_AT = 6                    ; "score " is 6 characters
BEST_AT  = 17                   ; "score 000   best " is 17

lines_scr_lo: .byte <L0_SCR, <L1_SCR, <L2_SCR, <L3_SCR, <L4_SCR
              .byte <L5_SCR, <L6_SCR, <L7_SCR, <L8_SCR, <L9_SCR
lines_scr_hi: .byte >L0_SCR, >L1_SCR, >L2_SCR, >L3_SCR, >L4_SCR
              .byte >L5_SCR, >L6_SCR, >L7_SCR, >L8_SCR, >L9_SCR
lines_txt_lo: .byte <L0_TXT, <L1_TXT, <L2_TXT, <L3_TXT, <L4_TXT
              .byte <L5_TXT, <L6_TXT, <L7_TXT, <L8_TXT, <L9_TXT
lines_txt_hi: .byte >L0_TXT, >L1_TXT, >L2_TXT, >L3_TXT, >L4_TXT
              .byte >L5_TXT, >L6_TXT, >L7_TXT, >L8_TXT, >L9_TXT
menu_lo:      .byte <L2_SCR, <L3_SCR, <L4_SCR
menu_hi:      .byte >L2_SCR, >L3_SCR, >L4_SCR

; The best scores file
best_name:    .byte "flap64-best"   ; ca65 -t c64 makes it PETSCII: FLAP64-BEST
BEST_NAME_LEN = * - best_name
scratch_cmd:  .byte "s0:flap64-best"
SCRATCH_LEN = * - scratch_cmd
best_magic:   .byte "F64", 1        ; checked when loading: our file, version 1

; Difficulty stages. Training starts at stage 0 and climbs every 50 points
; up to stage 2 (= Normal); Normal is stage 2; Champion stage 3.
;                    0   1   2   3
stage_gap:    .byte  9,  8,  8,  7  ; gap height, rows
stage_space:  .byte 13, 12, 12, 10  ; sky columns between two pipes
stage_jump:   .byte  3,  4,  5, 15  ; largest change of gap_top, rows
stage_margin: .byte  4,  4,  3,  3  ; hit box margin, pixels
level_stage:  .byte  0,  2,  3      ; first stage of Training, Normal, Champion

; The clouds: register offset of their X ($D006, $D008, $D00A), bit 8 of
; it in $D010, height and first X
cloud_reg:    .byte 6, 8, 10
msb_bit:      .byte %1000, %10000, %100000
cloud_y:      .byte 58, 74, 52
cloud_x0:     .byte 40, 160, 250
; the first character of each skyline row
band_first:   .byte CH_SKY0, CH_SKY0+8, CH_SKY0+16, CH_SKY0+24, CH_SKY0+32

        .include "scenery.s"
        .include "logo.s"

; The logo's six stripes, as in the old rainbow logo. stripe_line: the
; raster line of each interrupt, one before the stripe; 0 ends the list.
; The colours: rainbow from cyc_off; twice, so cyc_off+5 needs no wrap.
stripe_line:
        .byte LOGO_TOP+5, LOGO_TOP+10, LOGO_TOP+15, LOGO_TOP+21, LOGO_TOP+26
        .byte LOGO_TOP+31, 0
; HARDER: screen codes of its letters, their place in the two sprites (byte
; offset of their first line), the colours while it rises, then its fading.
harder_code:  .byte 8, 1, 18, 4, 5, 18          ; H A R D E R
harder_off:   .byte 0, 1, 2, 64, 65, 66
harder_cols:  .byte C_YELLOW, C_WHITE, C_BLUE, C_PURPLE, C_RED, C_ORANGE ; read
              .byte C_YELLOW, C_ORANGE          ; backwards; no green (the pipes)
harder_fade:  .byte C_SKY, C_SKY, C_LGREY, C_LGREY, C_WHITE, C_WHITE

rainbow:
        .byte C_GREEN, C_YELLOW, C_ORANGE, C_RED, C_PURPLE, C_BLUE
        .byte C_GREEN, C_YELLOW, C_ORANGE, C_RED, C_PURPLE, C_BLUE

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
;   . = %00 sky ($D021)          L = %01 white ($D022), the shine
;   G = %10 green ($D023)        K = %11 colour RAM: black
; The sand is a normal (hires) character, all pixels in its colour RAM's
; colour (yellow).
;
;   pipe body (x8 rows)    pipe end              grass
;   .KLL GGGG GGK.         KKKK KKKK KKKK        KKKK
;                          KLLL GGGG GGGK        GGGG
;                          (x6 rows)             GLGG
;                          KKKK KKKK KKKK        GGGG
;                                                GGLG
;                                                GGGG
;                                                GGGG
;                                                GGGG
our_chars:
        .byte $35, $35, $35, $35, $35, $35, $35, $35    ; 64 body left
        .byte $AA, $AA, $AA, $AA, $AA, $AA, $AA, $AA    ; 65 body middle
        .byte $AC, $AC, $AC, $AC, $AC, $AC, $AC, $AC    ; 66 body right
        .byte $FF, $D5, $D5, $D5, $D5, $D5, $D5, $FF    ; 67 end left
        .byte $FF, $AA, $AA, $AA, $AA, $AA, $AA, $FF    ; 68 end middle
        .byte $FF, $AB, $AB, $AB, $AB, $AB, $AB, $FF    ; 69 end right
        .byte $FF, $AA, $A6, $AA, $9A, $AA, $AA, $AA    ; 70 grass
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
best_lo:    .res NLEVELS        ; best score of each level since the start
best_hi:    .res NLEVELS
level:      .res 1              ; L_TRAINING, L_NORMAL or L_CHAMPION
stage:      .res 1              ; difficulty stage, 0-3 (stage_* tables)
gap_rows:   .res 1              ; ... its gap height, rows
pipe_space: .res 1              ; ... sky columns between pipes
gap_jump:   .res 1              ; ... largest change of gap_top
hit_xl:     .res 1              ; ... hit box: screen X of its sides,
hit_xr:     .res 1
hit_y0:     .res 1              ; ... and lines from the sprite's top
hit_y1:     .res 1
gap_lo:     .res 1              ; pick_gap
gap_hi:     .res 1
flash:      .res 1              ; frames left of the score's flashing
joy:        .res 1              ; joystick 2: up, down, fire (1 = pushed)
joyprev:    .res 1              ; up and down in the frame before
col7:       .res 1              ; keyboard column 7, 1 = key down
col1:       .res 1              ; keyboard column 1
col2:       .res 1              ; keyboard column 2
rkey:       .res 1              ; R was down
rconfirm:   .res 1              ; frames left to press R again (0: not asked)
rshown:     .res 1              ; hint line on screen: 5 hints, 6 "press r again"
best_dirty: .res 1              ; 1: the best scores must go to the disk
disk_dev:   .res 1
savebuf:    .res BEST_FILE_LEN
menu_shown: .res 1              ; the level the menu shows
menu_k:     .res 1
numcol:     .res 1              ; put_number's colour
bg_tcol:    .res 1              ; skyline tile column of the next new column
cloud_xl:   .res NCLOUDS        ; clouds' X, 16 bits signed
cloud_xh:   .res NCLOUDS
xmsb:       .res 1
logo_on:    .res 1              ; 1: the logo is on screen, with its stripes
stripe:     .res 1              ; logo_irq: the next stripe
stripe_col: .res 6              ; this frame's colours of stripes 2-6, then green
cyc_off:    .res 1              ; colour cycling: rainbow index of stripe 1
cyc_timer:  .res 1
harder:     .res 1              ; frames left of HARDER (0: not shown)
harder_y:   .res 1
hk:         .res 1              ; make_harder: letter
hrow:       .res 1              ; make_harder: line
hb:         .res 1              ; make_harder: the line being made bold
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
ap_tmp:     .res 1
.endif
