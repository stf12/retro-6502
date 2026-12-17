; ---------------------------------------------------------------------------
; intro.s - Defender of the Turtles: the intro (Commodore 64, PAL)
;
; The first program on the disk. It shows the poster (a multicolour bitmap,
; tools/turtles/turtles_poster.py) until space or fire, then two pages of
; instructions, with the game's sprites walking beside the enemies; the
; night's song plays all along. At the last page's space it loads TURTLES
; from the same drive over itself and runs it, as RUN would.
;
; Memory: the program from $0801; the VIC-II in bank 3: the two screens,
; 128 characters copied from the ROM (upper and lower case) and the
; sprites at $C000-$CFFF, the bitmap at $E000. The loader runs from the
; screen RAM of the poster, $C000 (intro.cfg). The music player and the songs are the
; game's (apps/turtles/sound.s, songs.s).
;
; Controls: space, or fire on a joystick in port 2: the next page.
; ---------------------------------------------------------------------------

        .macpack cbm
        .import __LOADER_LOAD__, __LOADER_RUN__, __LOADER_SIZE__
        .import __BSS_RUN__, __BSS_SIZE__

; --- hardware ----------------------------------------------------------------------

SID     = $D400
VIC     = $D000
SPR_X   = $D000                 ; + 2 * n
SPR_Y   = $D001
SPR_XHI = $D010
VIC_CTRL1 = $D011               ; bit 5 bitmap, bit 4 display on, bit 7 raster bit 8
RASTER  = $D012
SPR_ENA = $D015
VIC_CTRL2 = $D016               ; bit 4 multicolour, bit 3 40 columns
SPR_YEXP = $D017
VIC_MEM = $D018                 ; the screen (bits 7-4), characters / bitmap
IRQ_FLAG = $D019
IRQ_MASK = $D01A
SPR_MCOL = $D01C                ; 1 = multicolour
SPR_XEXP = $D01D
BORDER  = $D020
BGCOL   = $D021
SPR_MC0 = $D025                 ; colour of the %01 pixels (all sprites)
SPR_MC1 = $D026                 ; colour of the %11 pixels (all sprites)
SPR0_COL = $D027
COLRAM  = $D800
CIA1_PRA = $DC00                ; keyboard columns out / joystick 2 in
CIA1_PRB = $DC01                ; keyboard rows in
CIA1_ICR = $DC0D
CIA2_PRA = $DD00                ; bits 0-1: the VIC bank, inverted
CIA2_DDRA = $DD02
CIA2_ICR = $DD0D
IRQ_VECTOR = $0314
KERNAL_IRQ_END = $EA81          ; the KERNAL's IRQ exit: registers back, rti

C_BLACK = 0
C_WHITE = 1
C_RED   = 2
C_CYAN  = 3
C_GREEN = 5
C_BLUE  = 6
C_YELLOW = 7
C_ORANGE = 8
C_BROWN = 9
C_LTRED = 10
C_GREY  = 12
C_LTGREEN = 13
C_LTBLUE = 14
C_LTGREY = 15

; --- memory -------------------------------------------------------------------------

BMSCREEN = $C000                ; the poster's %01 / %10 colours
TXSCREEN = $C400                ; the pages
CHARS   = $C800                 ; 128 characters from the ROM's lower case set
SPRITES = $CC00                 ; the sprite frames: up to 16
BITMAP  = $E000                 ; the poster
SPR_BASE = (SPRITES - $C000) / 64
SPR_PTRS = TXSCREEN + $3F8      ; the sprites are only on the pages

VMEM_POSTER = $08               ; $D018: screen $C000, bitmap at +$2000
VMEM_PAGE = $12                 ; screen $C400, characters at +$0800

PAGE_BG = C_BLUE                ; the pages: the sea at night
PAGE_BORDER = C_BLACK

; zero page: $FB-$FE are free for programs; the music player has $F7-$FA
; and $28-$29 (sound.s)
ptr     = $FB
ptr2    = $FD

; Text of the pages, as screen codes for the upper / lower case characters:
; the strings come in as PETSCII (ca65's c64 target).
.macro text str
        .repeat .strlen(str), i
          .if .strat(str, i) >= $C1 .and .strat(str, i) <= $DA
            .byte .strat(str, i) - $80     ; A-Z: 65-90
          .elseif .strat(str, i) >= $41 .and .strat(str, i) <= $5A
            .byte .strat(str, i) - $40     ; a-z: 1-26
          .else
            .byte .strat(str, i)           ; space, digits, signs: the same
          .endif
        .endrepeat
.endmacro

; A line of a page: row, column, colour, text.
.macro line row, col, colour, str
        .byte row, col, colour
        text str
        .byte 0
.endmacro

        .segment "CODE"

start:
        sei
        cld
        ldx #$FF
        txs
        lda #$7F                ; the CIAs' interrupts off: only ours
        sta CIA1_ICR
        sta CIA2_ICR
        lda CIA1_ICR
        lda CIA2_ICR
        lda #0                  ; the screen off while we fill memory
        sta VIC_CTRL1
        sta SPR_ENA
        sta BORDER

        lda #<__BSS_RUN__       ; the variables: 0
        sta ptr
        lda #>__BSS_RUN__
        sta ptr+1
        ldx #>(__BSS_SIZE__ + 255)
        lda #0
        tay
@bss:   sta (ptr),y
        iny
        bne @bss
        inc ptr+1
        dex
        bne @bss

        ; the ROM's characters: 128 of the upper / lower case set ($D800)
        lda $01
        pha
        lda #$33                ; the character ROM at $D000, no I/O
        sta $01
        lda #<$D800
        sta ptr
        lda #>$D800
        sta ptr+1
        lda #<CHARS
        sta ptr2
        lda #>CHARS
        sta ptr2+1
        ldx #4                  ; 1 KB
        jsr copy_pages
        pla
        sta $01

        lda #<sprite_art        ; the sprites
        sta ptr
        lda #>sprite_art
        sta ptr+1
        lda #<SPRITES
        sta ptr2
        lda #>SPRITES
        sta ptr2+1
        ldx #(NSPRITES * 64 + 255) / 256
        jsr copy_pages
        .assert NSPRITES <= 16, error, "too many sprite frames for $CC00-$CFFF"

        lda #<poster_bitmap     ; the poster's bitmap (the writes go to the
        sta ptr                 ; RAM under the KERNAL)
        lda #>poster_bitmap
        sta ptr+1
        lda #<BITMAP
        sta ptr2
        lda #>BITMAP
        sta ptr2+1
        ldx #32                 ; 8 KB (8000 bytes and a little more)
        jsr copy_pages

        lda CIA2_DDRA           ; the VIC-II to bank 3: bits 0-1 = %00
        ora #%00000011
        sta CIA2_DDRA
        lda CIA2_PRA
        and #%11111100
        sta CIA2_PRA

        jsr sound_init
        lda #1
        sta music_on
        lda #SONG_NIGHT
        jsr play_song

        lda #<irq               ; a raster interrupt a frame, below the
        sta IRQ_VECTOR          ; picture
        lda #>irq
        sta IRQ_VECTOR+1
        lda #250
        sta RASTER
        lda #$1B                ; (raster bit 8 = 0; text, display on)
        sta VIC_CTRL1
        lda #1
        sta IRQ_MASK
        sta IRQ_FLAG
        cli

        jsr show_poster
        jsr wait_key
        lda #0
        jsr show_page
        jsr wait_key
        lda #1
        jsr show_page
        jsr wait_key
        jmp load_game

; Copy X pages (256 bytes each) from (ptr) to (ptr2).
copy_pages:
        ldy #0
@c:     lda (ptr),y
        sta (ptr2),y
        iny
        bne @c
        inc ptr+1
        inc ptr2+1
        dex
        bne @c
        rts

; Wait for space or fire to be let go, then pressed.
wait_key:
@up:    jsr key_down
        bne @up
@down:  jsr key_down
        beq @down
        rts

; A != 0 if space or fire (joystick 2) is down. The KERNAL does not scan
; the keyboard: our interrupt does not call it.
key_down:
        lda #$7F                ; the keyboard's column 7: space is row 4
        sta CIA1_PRA
        lda CIA1_PRB
        and CIA1_PRA            ; fire (port 2) pulls bit 4 of port A low
        and #$10
        eor #$10
        rts

; --- the poster ------------------------------------------------------------------------

show_poster:
        lda #0
        sta showing             ; the interrupt animates no sprites
        sta SPR_ENA
        lda VIC_CTRL1           ; blank while the colours change
        and #%11101111
        sta VIC_CTRL1
        lda #<poster_screen
        sta ptr
        lda #>poster_screen
        sta ptr+1
        lda #<BMSCREEN
        sta ptr2
        lda #>BMSCREEN
        sta ptr2+1
        ldx #4
        jsr copy_pages
        lda #<poster_colour
        sta ptr
        lda #>poster_colour
        sta ptr+1
        lda #<COLRAM
        sta ptr2
        lda #>COLRAM
        sta ptr2+1
        ldx #4
        jsr copy_pages
        lda #C_BLACK
        sta BORDER
        lda #POSTER_BG
        sta BGCOL
        lda #VMEM_POSTER
        sta VIC_MEM
        lda #$18                ; multicolour, 40 columns
        sta VIC_CTRL2
        lda #$3B                ; bitmap, display on, 25 rows
        sta VIC_CTRL1
        rts

; --- the pages --------------------------------------------------------------------------

; Show page A: its lines of text, its sprites.
show_page:
        pha
        lda #0
        sta showing
        sta SPR_ENA
        lda #$0B                ; blank, text mode
        sta VIC_CTRL1
        ldx #0                  ; empty: spaces; the colour RAM white
@clr:   lda #$20
        sta TXSCREEN,x
        sta TXSCREEN+$100,x
        sta TXSCREEN+$200,x
        sta TXSCREEN+$2E8,x
        lda #C_WHITE
        sta COLRAM,x
        sta COLRAM+$100,x
        sta COLRAM+$200,x
        sta COLRAM+$2E8,x
        inx
        bne @clr

        pla
        tax
        lda page_lines_lo,x
        sta ptr
        lda page_lines_hi,x
        sta ptr+1
        txa
        pha
@line:  ldy #0
        lda (ptr),y             ; the row, or $FF: the end
        cmp #$FF
        beq @sprites
        tax
        lda row_lo,x
        sta ptr2
        lda row_hi,x
        sta ptr2+1
        iny
        lda (ptr),y             ; the column
        clc
        adc ptr2
        sta ptr2
        bcc @c
        inc ptr2+1
@c:     iny
        lda (ptr),y             ; the colour
        sta colour
        lda ptr                 ; ptr to the text
        clc
        adc #3
        sta ptr
        bcc @t
        inc ptr+1
@t:     ldy #0
@ch:    lda (ptr),y
        beq @eol
        sta (ptr2),y
        lda ptr2+1              ; the colour RAM: the same place, at $D800
        pha
        clc
        adc #>(COLRAM - TXSCREEN)
        sta ptr2+1
        lda colour
        sta (ptr2),y
        pla
        sta ptr2+1
        iny
        bne @ch
@eol:   iny                     ; past the 0
        tya
        clc
        adc ptr
        sta ptr
        bcc @line
        inc ptr+1
        bne @line

@sprites:
        pla                     ; the page's sprites: n, then for each x, y,
        tax                     ; frame, step, colour, flags (bit 0 multi-
        lda page_sprites_lo,x   ; colour, bit 1 twice as high, bit 2 x + 256)
        sta ptr
        lda page_sprites_hi,x
        sta ptr+1
        ldy #0
        lda (ptr),y
        sta nspr
        lda #0
        sta mcol
        sta yexp
        sta xhi
        ldx #0
        iny
@s:     cpx nspr
        bcs @on
        txa
        asl
        sta tmp
        lda (ptr),y             ; x
        iny
        sty tmp+1
        ldy tmp
        sta SPR_X,y
        ldy tmp+1
        lda (ptr),y             ; y
        iny
        sty tmp+1
        ldy tmp
        sta SPR_Y,y
        ldy tmp+1
        lda (ptr),y             ; the first frame
        sta spr_frame,x
        iny
        lda (ptr),y             ; frames between the two steps (0: still)
        sta spr_step,x
        iny
        lda (ptr),y             ; colour
        sta SPR0_COL,x
        iny
        lda (ptr),y             ; flags
        iny
        lsr                     ; each flag into bit 7, the earlier ones down
        ror mcol
        lsr
        ror yexp
        lsr
        ror xhi
        inx
        bne @s
@on:    cpx #8                  ; the flag bytes down: sprite 0 at bit 0
        beq @set
        lsr mcol
        lsr yexp
        lsr xhi
        inx
        bne @on
@set:   lda mcol
        sta SPR_MCOL
        lda yexp
        sta SPR_YEXP
        lda xhi
        sta SPR_XHI
        lda #0
        sta SPR_XEXP
        lda #C_LTRED            ; the game's shared sprite colours
        sta SPR_MC0
        lda #C_BLACK
        sta SPR_MC1
        jsr set_pointers
        ldx nspr                ; on: the first nspr sprites
        lda #0
@e:     dex
        bmi @en
        sec
        rol
        bne @e
        beq @e
@en:    sta SPR_ENA
        lda #1
        sta showing

        lda #PAGE_BORDER
        sta BORDER
        lda #PAGE_BG
        sta BGCOL
        lda #VMEM_PAGE
        sta VIC_MEM
        lda #$08                ; hires characters, 40 columns
        sta VIC_CTRL2
        lda #$1B                ; text, display on
        sta VIC_CTRL1
        rts

; The sprites' pointers for this frame of the walk (anim: 0 or 1).
set_pointers:
        ldx nspr
@p:     dex
        bmi @done
        lda spr_step,x
        ldy anim
        bne @a
        lda #0
@a:     clc
        adc spr_frame,x
        adc #SPR_BASE
        sta SPR_PTRS,x
        jmp @p
@done:  rts

; --- the interrupt ------------------------------------------------------------------------

; Once a frame, at line 250: the music, and every 16 frames the next step
; of the sprites' walk.
irq:
        lda #1
        sta IRQ_FLAG
        jsr sfx_tick
        jsr music_tick
        inc frames
        lda frames
        and #15
        bne @done
        lda anim
        eor #1
        sta anim
        lda showing
        beq @done
        jsr set_pointers
@done:  jmp KERNAL_IRQ_END

; --- loading the game ---------------------------------------------------------------------

; The music off, the interrupt back to the KERNAL's; the loader to the
; poster's screen RAM ($C000: the game's file never reaches it), and there.
load_game:
        sei
        lda #0
        sta IRQ_MASK
        sta SPR_ENA
        lda #$FF
        sta IRQ_FLAG
        jsr sound_init          ; silence
        lda #0
        sta SID+$18
        ldx #0
@c:     lda __LOADER_LOAD__,x
        sta __LOADER_RUN__,x
        inx
        cpx #<__LOADER_SIZE__
        bne @c
        .assert __LOADER_SIZE__ <= $100, error, "the loader is more than a page"
        jmp loader

        .segment "LOADER"

; Runs at $C000: the intro's memory is about to be loaded over. The KERNAL
; as at power on (its I/O, vectors and screen), then "TURTLES" from the
; drive the intro came from, read byte by byte with the border's stripes,
; and RUN.
loader:
        lda #$37
        sta $01
        jsr $FF84               ; IOINIT: the CIAs, the VIC bank back to 0
        jsr $FF8A               ; RESTOR: the KERNAL's vectors
        jsr $FF81               ; CINIT: the screen editor, the VIC-II
        cli
        lda #C_BLACK
        sta BORDER
        sta BGCOL
        ldx #0
@m:     lda msg_loading,x
        beq @load
        jsr $FFD2               ; CHROUT
        inx
        bne @m
@load:  lda #msg_name_end - msg_name
        ldx #<msg_name
        ldy #>msg_name
        jsr $FFBD               ; SETNAM
        ldx $BA                 ; the last drive used, 8 if none
        cpx #8
        bcs @dev
        ldx #8
@dev:   lda #2
        tay                     ; secondary address 2: a data channel, the
        jsr $FFBA               ; file's bytes, its address first (SETLFS)
        jsr $FFC0               ; OPEN
        bcs @error
        ldx #2
        jsr $FFC6               ; CHKIN: read from it
        bcs @error
        jsr $FFCF               ; CHRIN: the address, $0801
        sta ptr
        jsr $FFCF
        sta ptr+1
        jsr $FFB7               ; READST: not there, or empty?
        and #$FF                ; (the flags of A, whatever READST leaves)
        bne @error
; The bytes one by one, as LOAD would, but each into the border too: the
; stripes of the old loaders while the drive works. (A byte is 2.5 ms on a
; standard 1541: some 8 a frame, so a stripe is a few raster lines.)
@byte:  jsr $FFCF               ; CHRIN
        ldy #0
        sta (ptr),y
        sta BORDER
        inc ptr
        bne @st
        inc ptr+1
@st:    jsr $FFB7               ; READST: 0 more to come, $40 the end
        and #$FF
        beq @byte
        cmp #$40
        bne @error
        jsr close
        lda ptr                 ; the end of the program: the variables start
        sta $2D
        lda ptr+1
        sta $2E
        jsr $A659               ; BASIC: from the start, variables cleared
        jmp $A7AE               ; ... and run
@error: jsr close
        ldx #0
@e:     lda msg_error,x
        beq @basic
        jsr $FFD2
        inx
        bne @e
@basic: jmp ($A002)             ; BASIC's warm start: READY.

close:  jsr $FFCC               ; CLRCHN: the keyboard and screen again
        lda #2
        jsr $FFC3               ; CLOSE
        lda #C_BLACK
        sta BORDER
        rts

msg_loading:
        .byte $05, $93, $0D     ; white, clear the screen
        .byte "loading defender of the turtles...", $0D, 0
msg_name:
        .byte "turtles"
msg_name_end:
msg_error:
        .byte $0D, "load error: is the disk in the drive?", $0D, 0

; --- data -------------------------------------------------------------------------------

        .segment "RODATA"

row_lo:
        .repeat 25, r
        .byte <(TXSCREEN + r * 40)
        .endrepeat
row_hi:
        .repeat 25, r
        .byte >(TXSCREEN + r * 40)
        .endrepeat

page_lines_lo: .byte <page1, <page2
page_lines_hi: .byte >page1, >page2
page_sprites_lo: .byte <sprites1, <sprites2
page_sprites_hi: .byte >sprites1, >sprites2

; Sprite x = 24 + column * 8, y = 50 + row * 8 (the screen's top left).
SPRX = 24
SPRY = 50

page1:
        line  0,  8, C_YELLOW,  "DEFENDER OF THE TURTLES"
        line  2,  1, C_WHITE,   "Sea turtles come up the beach at night"
        line  3,  1, C_WHITE,   "to lay their eggs. Keep the hungry"
        line  4,  1, C_WHITE,   "animals away from the nests till dawn."
        line  5,  1, C_LTBLUE,  "An empty nest costs a turtle: with no"
        line  6,  1, C_LTBLUE,  "turtles left, the game is over."
        line  8,  8, C_ORANGE,  "SMALL CRAB"
        line  9,  8, C_WHITE,   "Grabs an egg, runs to the sea:"
        line 10,  8, C_WHITE,   "shoo it before the water."
        line 12,  8, C_LTRED,   "MEDIUM CRAB"
        line 13,  8, C_WHITE,   "Eats the eggs on the spot. It"
        line 14,  8, C_WHITE,   "takes four shoos to send it off."
        line 16,  8, C_LTGREY,  "VULTURE"
        line 17,  8, C_WHITE,   "Its shadow comes first. Three"
        line 18,  8, C_WHITE,   "shoos chase it off, but not from"
        line 19,  8, C_WHITE,   "the front: its beak hurts!"
        line 21,  8, C_YELLOW,  "JAGUAR"
        line 22,  8, C_WHITE,   "Digs a nest out. Two shoos, but"
        line 23,  8, C_WHITE,   "too close, it knocks Kim down."
        line 24, 25, C_GREY,    "SPACE: next"
        .byte $FF

sprites1:
        .byte 5
        ;     x,             y,              frame,     step, colour,   flags
        .byte SPRX + 1 * 8,  SPRY + 8 * 8 - 3,  SP_CRAB,  1, C_ORANGE, 1
        .byte SPRX + 0 * 8,  SPRY + 12 * 8 - 4, SP_MCRAB, 1, C_RED,    1
        .byte SPRX + 0 * 8,  SPRY + 16 * 8 - 2, SP_VULT,  1, C_BROWN,  1
        .byte SPRX + 0 * 8 - 6,  SPRY + 21 * 8 - 2, SP_JAG,   2, C_YELLOW, 3
        .byte SPRX + 3 * 8 - 6,  SPRY + 21 * 8 - 2, SP_JAG+1, 2, C_YELLOW, 3

page2:
        line  0, 14, C_YELLOW,  "HOW TO PLAY"
        line  3,  1, C_LTGREEN, "WALK"
        line  3,  8, C_WHITE,   "joystick in port 2, or W A S D"
        line  4,  8, C_WHITE,   "(hold a direction: Kim runs)"
        line  5,  1, C_LTGREEN, "SHOO"
        line  5,  8, C_WHITE,   "fire, or space"
        line  5, 27, C_LTGREEN, "MUSIC"
        line  5, 34, C_WHITE,   "M"
        line  7,  1, C_LTRED,   "KIM'S YELL"
        line  8,  1, C_WHITE,   "Fire held, the stick left, right, left,"
        line  9,  1, C_WHITE,   "right: Kim yells NON SI FA! and every"
        line 10,  1, C_WHITE,   "animal stands still for 10 seconds."
        line 11,  1, C_WHITE,   "One a night, one more for every 3 eggs"
        line 12,  1, C_WHITE,   "taken back: see the battery at the top."
        line 14,  1, C_LTBLUE,  "THE NIGHT"
        line 15,  1, C_WHITE,   "Night, pre-dawn, first light, dawn:"
        line 16,  1, C_WHITE,   "crabs and the jaguar in the dark,"
        line 17,  1, C_WHITE,   "vultures at dawn. The radar at the top"
        line 18,  1, C_WHITE,   "shows the whole beach: red nests are"
        line 19,  1, C_WHITE,   "in danger."
        line 21,  1, C_YELLOW,  "POINTS"
        line 22,  1, C_WHITE,   "10 an egg saved, 5 an egg taken back,"
        line 23,  1, C_WHITE,   "100 for a night with no nest lost."
        line 24, 25, C_GREY,    "SPACE: play"
        .byte $FF

sprites2:
        .byte 2                 ; Kim walking: her shoes (hires, on top), her body
        .byte <(SPRX + 33 * 8), SPRY, SP_KIM+1, 2, C_LTBLUE, 4
        .byte <(SPRX + 33 * 8), SPRY, SP_KIM,   2, C_GREEN,  5

; --- sound -------------------------------------------------------------------------------

        .segment "CODE"
        .include "sound.s"

        .segment "RODATA"
        .include "art.s"

; --- variables -----------------------------------------------------------------------------

        .segment "BSS"
showing:    .res 1              ; 1: a page with sprites is on the screen
frames:     .res 1
anim:       .res 1              ; the walk's step: 0, 1
nspr:       .res 1              ; sprites on this page
spr_frame:  .res 8              ; their first frame
spr_step:   .res 8              ; frames to the second step (0: still)
colour:     .res 1
mcol:       .res 1
yexp:       .res 1
xhi:        .res 1
tmp:        .res 2
cur_song:   .res 1              ; sound.s: the day's tense drums or the night's
