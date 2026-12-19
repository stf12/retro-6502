; ---------------------------------------------------------------------------
; merry.s - merry-christmas-26, a Christmas demo for the Commodore 64 (PAL)
;
; A Nordic village by the sea, in the snow. Santa's sleigh, pulled by two
; reindeer, flies back and forth over the sea; the snow falls on the sky and
; on the sea; three big flakes drift in front of everything; at the bottom
; BUON NATALE DAL LITTLE COMPUTER MUSEUM scrolls in changing colours; the
; SID plays Jingle Bells and We Wish You a Merry Christmas (sound.s,
; songs.s), forever.
;
; RUN/STOP resets the machine.
;
; Memory: the VIC-II looks at bank 3 ($C000-$FFFF), which leaves the RAM
; from $0801 to the program:
;   $C000  screen            $C800  charset (2 KB)
;   $E000  sprites (under the KERNAL ROM: the VIC-II sees the RAM there,
;          and the CPU's writes go to the RAM)
; The charset: 0-63 the ROM's letters (copied at start, for the scroller),
; 64-95 the snow, 96-255 the scene (scene.s, drawn by scene.py).
;
; Structure: two raster interrupts per frame replace the KERNAL's.
;   line 241 (just above the last text row): the scroller's band, dark
;            blue, 38 columns, its fine scroll;
;   line 251 (below it): back to the scene's colours, then the work of the
;            frame: music, snow, sleigh, flakes, scroller.
; The main loop only watches RUN/STOP.
;
; The falling snow: every column of cells over the sky and the sea is a
; stack of the same 4 characters, i.e. 32 bytes of the charset; rolling
; those 32 bytes down by one makes every flake in that column fall a pixel.
; 8 kinds of column (small slow flakes, bigger fast ones; sky and sea): 256
; bytes rolled, half of them every frame and half every other frame.
;
; Build: make merry  ->  build/merry-christmas-26.prg   (then RUN)
; ---------------------------------------------------------------------------

        .setcpu "6502"
        .macpack cbm            ; scrcode: ASCII -> screen codes

; --- hardware and memory -------------------------------------------------------

SCREEN  = $C000
CHARSET = $C800
SPRITES = $E000
SPRPTR  = SCREEN + $3F8         ; sprite pointers: (address - bank) / 64
SPR_BASE = (SPRITES - $C000) / 64
COLORRAM = $D800
ROW24   = SCREEN + 24*40        ; the scroller's row
COL24   = COLORRAM + 24*40
SNOWMEM = CHARSET + SNOW_BASE*8 ; the 8 columns of snow, 32 bytes each

SID     = $D400
SPR_X   = $D000                 ; sprite n: X at $D000 + 2n, Y at $D001 + 2n
SPR_XMSB = $D010
SPR_ENABLE = $D015
SPR_YEXP = $D017
SPR_MC  = $D01C
SPR_XEXP = $D01D
SPR_MC0 = $D025
SPR_MC1 = $D026
SPR_COL = $D027                 ; sprite n's colour at $D027 + n

; colours
C_BLACK = 0
C_WHITE = 1
C_RED   = 2
C_BLUE  = 6
C_BROWN = 9
C_DGREY = 11
C_LBLUE = 14

SPLIT_LINE = 241                ; the scroller's band starts
FRAME_LINE = 251                ; and ends: the frame's work

; zero page
src     = $22                   ; copy: from
dst     = $FD                   ; copy: to
textptr = $FB                   ; the scroller's next character

RIGHT_END = 345                 ; sprites at or past it are off the screen

; Copy len bytes from 'from' to 'to' (see copy).
.macro COPY from, to, len
        lda #<(from)
        sta src
        lda #>(from)
        sta src+1
        lda #<(to)
        sta dst
        lda #>(to)
        sta dst+1
        lda #<(len)
        sta cnt
        lda #>(len)
        sta cnt+1
        jsr copy
.endmacro

; --- start --------------------------------------------------------------------

        .segment "CODE"

start:  sei
        lda #$7F                ; no CIA interrupts: only the raster's
        sta $DC0D
        sta $DD0D
        lda $DC0D
        lda $DD0D
        lda #0
        sta SPR_ENABLE
        jsr sound_init

        ; the ROM's first 64 characters (letters, digits) for the scroller
        lda #$33                ; the character ROM at $D000 for the CPU
        sta $01
        ldx #0
@rom:   lda $D000,x
        sta CHARSET,x
        lda $D100,x
        sta CHARSET+$100,x
        inx
        bne @rom
        lda #$37
        sta $01

        ; the snow, the scene's characters, the screen, its colours, the sprites
        COPY snow_chars, SNOWMEM, 256
        COPY scene_chars, CHARSET + SCENE_FIRST*8, SCENE_CHARS*8
        COPY scene_screen, SCREEN, 1000
        COPY scene_colours, COLORRAM, 1000
        COPY sprite_data, SPRITES, sprite_data_end - sprite_data

        ; the VIC-II: bank 3, screen $C000, charset $C800, multicolour
        lda $DD02
        ora #3
        sta $DD02
        lda $DD00
        and #$FC                ; %00: bank 3
        sta $DD00
        lda #(((SCREEN & $3FFF) / $0400) << 4) | (((CHARSET & $3FFF) / $0800) << 1)
        sta $D018
        lda #$18                ; multicolour, 40 columns
        sta $D016
        lda #$1B
        sta $D011
        lda #C_BLUE
        sta $D020
        lda #C_LBLUE            ; the sky (and the windows)
        sta $D021
        lda #C_WHITE            ; 01: snow
        sta $D022
        lda #C_DGREY            ; 10: roofs, doors, rocks
        sta $D023

        ; the sprites: 0-2 the sleigh and the reindeer (multicolour),
        ; 5-7 the big flakes (hires, white; 6 is doubled: the nearest)
        lda #%00000111
        sta SPR_MC
        lda #C_WHITE
        sta SPR_MC0
        lda #C_BLACK
        sta SPR_MC1
        lda #C_RED
        sta SPR_COL
        lda #C_BROWN
        sta SPR_COL+1
        sta SPR_COL+2
        lda #C_WHITE
        sta SPR_COL+5
        sta SPR_COL+6
        sta SPR_COL+7
        lda #%01000000
        sta SPR_XEXP
        sta SPR_YEXP
        lda #0
        sta $D01B               ; all sprites in front of the scene
        lda #SPR_BASE + SPR_FLAKE_SMALL
        sta SPRPTR+5
        sta SPRPTR+7
        lda #SPR_BASE + SPR_FLAKE_BIG
        sta SPRPTR+6

        ; the sleigh starts off the left edge, going right, at middle depth
        lda #0
        sta sdir
        sta frame
        sta pass
        lda depth_seq
        sta depth
        tax
        lda ch_left_lo,x
        sta sx
        lda ch_left_hi,x
        sta sx+1
        lda #66
        sta sy
        lda #0                  ; the first gift
        sta gdone
        jsr arm_gift
        ; the flakes start at different heights
        ldx #2
@fl:    lda flake_y0,x
        sta fy,x
        jsr new_flake_x
        dex
        bpl @fl
        lda #$A7
        sta seed

        ; the scroller
        lda #<text
        sta textptr
        lda #>text
        sta textptr+1
        lda #7
        sta scroll_x

        ; the music
        lda #SONG_JINGLE
        jsr play_song

        ; the raster interrupt
        lda #<irq_split
        sta $0314
        lda #>irq_split
        sta $0315
        lda #SPLIT_LINE
        sta $D012
        lda $D011
        and #$7F
        sta $D011
        lda #1
        sta $D01A
        lda #$FF
        sta $D019
        cli

; The main loop: RUN/STOP resets the machine.
main:   lda #$7F                ; keyboard row 7
        sta $DC00
        lda $DC01
        and #$80                ; column 7: RUN/STOP
        bne main
        sei
        jmp ($FFFC)

; --- copying ------------------------------------------------------------------


; Copy cnt bytes from (src) to (dst).
copy:   ldy #0
@loop:  lda cnt
        ora cnt+1
        beq @done
        lda (src),y
        sta (dst),y
        inc src
        bne @s
        inc src+1
@s:     inc dst
        bne @d
        inc dst+1
@d:     lda cnt
        bne @c
        dec cnt+1
@c:     dec cnt
        jmp @loop
@done:  rts

; --- the raster interrupts -------------------------------------------------------

; Line 241: the scroller's band. Dark blue background, 38 columns (the
; characters that come and go at the edges are hidden), its fine scroll.
irq_split:
        lda #C_BLUE
        sta $D021
        lda scroll_x
        ora #$10                ; multicolour on (its cells are hires anyway)
        sta $D016
        lda #<irq_frame
        sta $0314
        lda #>irq_frame
        sta $0315
        lda #FRAME_LINE
        sta $D012
        lda #$FF
        sta $D019
        jmp $EA81               ; the KERNAL's end of interrupt: Y, X, A, RTI

; Line 251: the scene's colours again, then the frame's work.
irq_frame:
        lda #C_LBLUE
        sta $D021
        lda #$18
        sta $D016
        lda #<irq_split
        sta $0314
        lda #>irq_split
        sta $0315
        lda #SPLIT_LINE
        sta $D012
        lda #$FF
        sta $D019
        jsr music_tick
        jsr snow_tick
        jsr sleigh_tick
        jsr gift_tick
        jsr flakes_tick
        jsr scroller_tick
        jsr star_tick
        inc frame
        jmp $EA81

; --- the falling snow --------------------------------------------------------------

; Roll the 32 bytes of a column of snow down by one: the last byte goes to
; the top.
.macro ROLL addr
        .local loop
        ldy addr+31
        ldx #30
loop:   lda addr,x
        sta addr+1,x
        dex
        bpl loop
        sty addr
.endmacro

; Kinds 0, 1 (sky) and 4, 5 (sea): small flakes, far, every 4th frame
; (12.5 pixels a second); kinds 2, 3 and 6, 7: bigger flakes, near, every
; other frame. Gentle snow.
snow_tick:
        lda frame
        and #1
        beq @move
        rts
@move:  lda frame
        and #3
        bne snow_near
        ROLL SNOWMEM + 0*32
        ROLL SNOWMEM + 1*32
        ROLL SNOWMEM + 4*32
        ROLL SNOWMEM + 5*32
snow_near:
        ROLL SNOWMEM + 2*32
        ROLL SNOWMEM + 3*32
        ROLL SNOWMEM + 6*32
        ROLL SNOWMEM + 7*32
        rts

; --- the sleigh ---------------------------------------------------------------------

; The sleigh crosses the sky at one of three depths (scene.py draws them
; and writes their tables, ch_*): far (half-size drawings, slow, low on
; the horizon), middle, near (big detailed drawings: the sleigh 2 x 2
; sprites, each reindeer 2; fast and high). The size and the speed give
; the depth. Each crossing it turns round off the screen and comes back at
; the next depth of depth_seq: middle, near, middle, far, ...
; Near, the chain takes all 8 sprites: the big flakes wait.
;
; sx is the chain's left edge (signed); each sprite of the chain is at
; sx + its offset (- CH_BIAS), sy + its offset + the bob of its object, and
; is shown only while it is on the screen.
sleigh_tick:
        ldy depth
        lda ch_speed,y          ; 0: a pixel every other frame
        bne @step
        lda frame
        and #1
        bne @place
        lda #1
@step:  sta step
        lda sdir
        bne @left
        lda sx                  ; going right
        clc
        adc step
        sta sx
        bcc @r1
        inc sx+1
@r1:    lda sx+1
        bmi @place
        cmp #>RIGHT_END
        bcc @place
        lda sx
        cmp #<RIGHT_END
        bcc @place
        lda #1                  ; off the right edge: turn round
        sta sdir
        jsr next_pass
        jmp @place
@left:  lda sx                  ; going left
        sec
        sbc step
        sta sx
        bcs @l1
        dec sx+1
@l1:    lda sx                  ; sx < the left end of this depth?
        cmp ch_left_lo,y
        lda sx+1
        sbc ch_left_hi,y
        bvc @l2
        eor #$80
@l2:    bpl @place
        lda #0                  ; off the left edge: turn round
        sta sdir
        jsr next_pass
        ldy depth               ; start just off the left edge
        lda ch_left_lo,y
        sta sx
        lda ch_left_hi,y
        sta sx+1

@place: ldx depth
        lda ch_mc,x
        sta SPR_MC
        lda ch_xexp,x
        sta SPR_XEXP
        lda ch_yexp,x
        sta SPR_YEXP
        lda ch_count,x
        sta count
        lda frame               ; the reindeer's step: frame >> ch_anim
        ldy ch_anim,x
@an:    lsr
        dey
        bne @an
        and #1
        sta anim
        lda frame               ; Santa's wave: every 16 frames
        lsr
        lsr
        lsr
        lsr
        and #1
        sta wave
        txa
        asl
        asl
        asl
        sta base                ; depth * 8: the slot tables
        asl
        sta bobbase             ; depth * 16: the bob table
        lda #0
        sta enable
        sta msb
        ldx #0                  ; slot
@slot:  txa
        clc
        adc base
        tay                     ; Y = the slot's index in the tables
        lda ch_rate,y           ; frame A or B: the gallop's or the wave's
        beq @gal
        lda wave
        jmp @sel
@gal:   lda anim
@sel:   sta sel
        lda sdir                ; its picture
        bne @pl
        lda sel
        bne @prb
        lda ch_pra,y
        jmp @ptr
@prb:   lda ch_prb,y
        jmp @ptr
@pl:    lda sel
        bne @plb
        lda ch_pla,y
        jmp @ptr
@plb:   lda ch_plb,y
@ptr:   sta SPRPTR,x
        lda ch_col,y
        sta SPR_COL,x
        lda sdir                ; its X: sx + offset - CH_BIAS
        bne @dxl
        lda ch_dxr,y
        jmp @dx
@dxl:   lda ch_dxl,y
@dx:    clc
        adc sx
        sta hx
        lda sx+1
        adc #0
        sta hx+1
        lda hx
        sec
        sbc #CH_BIAS
        sta hx
        lda hx+1
        sbc #0
        sta hx+1
        lda ch_dy,y             ; its Y: sy + offset + bob
        clc
        adc sy
        sta ty
        lda ch_phase,y
        clc
        adc frame
        lsr
        lsr
        lsr
        and #15
        ora bobbase
        tay
        lda ch_bob,y
        clc
        adc ty
        sta ty
        cpx #0                  ; slot 0 is the sleigh: the gift needs it
        bne @y
        sta sl_y
        lda hx
        sta sl_x
        lda hx+1
        sta sl_x+1
@y:     txa
        asl
        tay                     ; Y = 2 * sprite
        lda ty
        sta SPR_X+1,y
        lda hx+1
        beq @on                 ; 0-255: on the screen
        cmp #1
        bne @next               ; negative, or far right: hidden
        lda hx
        cmp #<RIGHT_END
        bcs @next
        lda bitmask,x
        ora msb
        sta msb
@on:    lda hx
        sta SPR_X,y
        lda bitmask,x
        ora enable
        sta enable
@next:  inx
        cpx count
        beq @done
        jmp @slot

@done:  lda depth
        cmp #2
        beq @near
        lda SPR_XMSB            ; keep the flakes' bits
        and #%11101000
        ora msb
        sta SPR_XMSB
        lda enable
        ora #%11100000          ; and the flakes
        sta SPR_ENABLE
        rts
@near:  lda msb
        sta SPR_XMSB
        lda enable
        sta SPR_ENABLE
        rts

; The next crossing: the next depth of depth_seq, a height of that depth.
; A gift still falling lands at once; at middle depth a new gift waits for
; its house.
next_pass:
        lda gstate
        cmp #2
        bne @nofall
        jsr land_gift
@nofall:
        lda #0
        sta gstate
        inc pass
        lda pass
        and #3
        tax
        lda depth_seq,x
        sta depth
        asl
        asl
        sta tmp
        jsr random
        and #3
        clc
        adc tmp
        tax
        lda ch_y,x
        sta sy
        lda depth
        cmp #1
        bne @done
        jsr arm_gift
@done:  rts

; --- the gifts ------------------------------------------------------------------------

; At middle depth the sleigh drops a gift over a house (scene.py lists the
; houses: gift_*). It falls, bounces once on the snow and stops in front of
; the door; there it becomes a character of the screen (GIFT_CHAR, in its
; colour), so the gifts stay without using sprites. One house after the
; other; when every house has its gift, they all go and it starts again.
; gstate: 0 nothing, 1 waiting for the house, 2 falling (sprite 3).
GRAVITY = $20                   ; 1/8 pixel per frame, every frame

arm_gift:
        lda gdone
        cmp #GIFTS
        bcc @next
        jsr clear_gifts
@next:  ldx gdone
        stx gtarget
        lda gift_colours,x
        sta gcolour
        lda #1
        sta gstate
        rts

gift_tick:
        lda gstate
        bne @on
        rts
@on:    cmp #1
        bne @fall
        ldx gtarget             ; waiting: is the sleigh over the house?
        lda sl_x
        cmp gift_rel_lo,x
        bne @wait
        lda sl_x+1
        cmp gift_rel_hi,x
        beq @drop
@wait:  rts
@drop:  lda #2                  ; drop it, just under the sleigh
        sta gstate
        lda sl_y
        clc
        adc #12
        sta gy+1
        lda #0
        sta gy
        sta vy
        sta vy+1
        sta gbounce
@fall:  lda vy                  ; gravity
        clc
        adc #GRAVITY
        sta vy
        lda vy+1
        adc #0
        sta vy+1
        lda gy                  ; fall (8.8 fixed point)
        clc
        adc vy
        sta gy
        lda gy+1
        adc vy+1
        sta gy+1
        ldx gtarget
        cmp gift_land,x
        bcc @show
        lda gbounce             ; on the snow: the second time it stays
        beq @bounce
        jmp land_gift
@bounce:
        inc gbounce
        lda gift_land,x
        sta gy+1
        lda #0
        sta gy
        lsr vy+1                ; up again at a quarter of the speed
        ror vy
        lsr vy+1
        ror vy
        lda #0
        sec
        sbc vy
        sta vy
        lda #0
        sbc vy+1
        sta vy+1
@show:  lda #SPR_BASE + SPR_GIFT
        sta SPRPTR+3
        lda gcolour
        sta SPR_COL+3
        lda gift_x,x
        sta SPR_X+6
        lda gy+1
        sta SPR_X+7
        lda SPR_XMSB
        and #%11110111
        sta SPR_XMSB
        lda SPR_ENABLE
        ora #%00001000
        sta SPR_ENABLE
@done:  rts

; The gift stops: it becomes the character in front of the door.
land_gift:
        ldx gtarget
        lda gift_cell_lo,x
        sta dst
        lda gift_cell_hi,x
        clc
        adc #>SCREEN
        sta dst+1
        ldy #0
        lda #GIFT_CHAR
        sta (dst),y
        lda dst+1
        clc
        adc #>(COLORRAM - SCREEN)
        sta dst+1
        lda gcolour
        ora #8                  ; multicolour
        sta (dst),y
        lda #0
        sta gstate
        lda SPR_ENABLE
        and #%11110111
        sta SPR_ENABLE
        inc gdone
        rts

; Every house has its gift: put the scene back as it was.
clear_gifts:
        ldx #GIFTS - 1
@c:     lda gift_cell_hi,x
        sta tmp
        lda gift_cell_lo,x
        sta dst
        clc
        adc #<scene_screen
        sta src
        lda tmp
        adc #>scene_screen
        sta src+1
        lda tmp
        clc
        adc #>SCREEN
        sta dst+1
        ldy #0
        lda (src),y
        sta (dst),y
        lda gift_cell_lo,x
        clc
        adc #<scene_colours
        sta src
        lda tmp
        adc #>scene_colours
        sta src+1
        lda dst+1
        clc
        adc #>(COLORRAM - SCREEN)
        sta dst+1
        lda (src),y
        sta (dst),y
        dex
        bpl @c
        lda #0
        sta gdone
        rts

; --- the big flakes ------------------------------------------------------------------

; Sprites 5 and 7 fall a pixel every other frame, sprite 6 (the big one,
; the nearest) a pixel every frame; all sway. Past the bottom they start
; again from the top, somewhere else.
flakes_tick:
        lda depth
        cmp #2
        bne @mine
        rts                     ; near: the sleigh has all the sprites
@mine:  lda #SPR_BASE + SPR_FLAKE_SMALL
        sta SPRPTR+5
        sta SPRPTR+7
        lda #SPR_BASE + SPR_FLAKE_BIG
        sta SPRPTR+6
        lda #C_WHITE
        sta SPR_COL+5
        sta SPR_COL+6
        sta SPR_COL+7
        ldx #2
@f:     lda frame
        and flake_slow,x        ; 1: only on even frames
        bne @sway
        inc fy,x
        lda fy,x
        cmp #252
        bcc @sway
        lda #30
        sta fy,x
        jsr new_flake_x
@sway:  txa                     ; X position: base + sway(frame / 2 + 11 x)
        asl
        asl
        asl
        adc fx_phase,x
        sta tmp
        lda frame
        lsr
        clc
        adc tmp
        and #31
        tay
        lda sway,y
        clc
        adc fxl,x
        sta hx
        lda fxh,x
        adc #0
        sta hx+1
        txa
        asl
        tay
        lda hx
        sta SPR_X+10,y
        lda fy,x
        sta SPR_X+11,y
        lda SPR_XMSB
        and flake_clear,x
        ldy hx+1
        beq @lo
        ora flake_bit,x
@lo:    sta SPR_XMSB
        dex
        bpl @f
        rts

; A new X for flake X: 24 + r + r / 4 (24 to 342). Keeps X.
new_flake_x:
        jsr random
        sta tmp
        lsr
        lsr
        clc
        adc tmp
        sta fxl,x
        lda #0
        adc #0
        sta fxh,x
        lda fxl,x
        clc
        adc #24
        sta fxl,x
        bcc @n
        inc fxh,x
@n:     rts

; An 8-bit pseudo-random number in A (a linear feedback shift register).
random: lda seed
        asl
        bcc @n
        eor #$1D
@n:     sta seed
        rts

; --- the scroller -------------------------------------------------------------------

; One pixel per frame: the band's fine scroll goes 7 ... 0; then the row
; moves a character to the left and the next character of the text comes
; in on the right. The colours run along the row.
scroller_tick:
        dec scroll_x
        bpl @colours
        lda #7
        sta scroll_x
        ldx #0
@shift: lda ROW24+1,x
        sta ROW24,x
        inx
        cpx #39
        bne @shift
        ldy #0
        lda (textptr),y
        bne @char
        lda #<text              ; the end: from the start again
        sta textptr
        lda #>text
        sta textptr+1
        lda (textptr),y
@char:  sta ROW24+39
        inc textptr
        bne @colours
        inc textptr+1
@colours:
        lda frame
        and #3
        bne @done
        inc cphase
        ldx #39
@c:     txa
        clc
        adc cphase
        and #15
        tay
        lda text_colours,y
        sta COL24,x
        dex
        bpl @c
@done:  rts

; --- the Christmas tree's star ------------------------------------------------------

; Every 8 frames the star's cells take the next colour: it twinkles.
star_tick:
        lda frame
        and #7
        bne @done
        lda frame
        lsr
        lsr
        lsr
        and #7
        tax
        lda star_colours,x
        ora #8                  ; multicolour
        sta tmp
        ldx #STAR_CELLS - 1
@c:     lda star_lo,x
        sta dst
        lda star_hi,x
        clc
        adc #>COLORRAM
        sta dst+1
        ldy #0
        lda tmp
        sta (dst),y
        dex
        bpl @c
@done:  rts

; --- data ---------------------------------------------------------------------------

        .segment "RODATA"

star_colours:                   ; yellow, white, yellow, ... a red flash
        .byte 7, 7, 1, 7, 7, 1, 7, 2
gift_colours:                   ; one per gift (colour RAM 0-7)
        .byte 2, 5, 7, 4, 3, 2, 7, 5, 4, 3, 2, 5, 7, 4, 3, 2
bitmask:
        .byte 1, 2, 4, 8, 16, 32, 64, 128

flake_y0:
        .byte 40, 120, 200
flake_slow:
        .byte 1, 0, 1
fx_phase:
        .byte 0, 11, 22
flake_bit:
        .byte $20, $40, $80
flake_clear:
        .byte $DF, $BF, $7F
sway:                           ; 0-12, a slow swing
        .byte 6, 7, 8, 9, 10, 11, 11, 12, 12, 12, 11, 11, 10, 9, 8, 7
        .byte 6, 5, 4, 3, 2, 1, 1, 0, 0, 0, 1, 1, 2, 3, 4, 5

text_colours:                   ; hires cells: colours 0-7 only
        .byte 1, 7, 7, 1, 3, 3, 1, 7, 7, 1, 5, 5, 1, 7, 3, 1

; the text, in lower case: scrcode turns it into the screen codes 1-26,
; which the upper case charset shows as capitals
text:   scrcode "buon natale dal little computer museum   *   "
        scrcode "e felice 2027!   *   merry christmas 26 on the c64   *   "
        .byte 0

        .segment "CODE"

        .include "sound.s"
        .include "scene.s"

        .segment "BSS"

cnt:    .res 2                  ; copy
frame:  .res 1                  ; frames since the start
seed:   .res 1                  ; random
tmp:    .res 1
sx:     .res 2                  ; the chain's left edge (signed)
sy:     .res 1                  ; its height (sprite Y)
sdir:   .res 1                  ; 0 right, 1 left
depth:  .res 1                  ; 0 far, 1 middle, 2 near
pass:   .res 1                  ; crossings so far (depth_seq)
step:   .res 1                  ; pixels per frame
count:  .res 1                  ; sprites in the chain
anim:   .res 1                  ; the reindeer's step, 0 or 1
base:   .res 1                  ; depth * 8
bobbase: .res 1                 ; depth * 16
ty:     .res 1
wave:   .res 1                  ; Santa's arm, 0 or 1
sel:    .res 1                  ; frame A or B of the slot
sl_x:   .res 2                  ; the sleigh sprite's X and Y
sl_y:   .res 1
gstate: .res 1                  ; the gift: 0 none, 1 waiting, 2 falling
gtarget: .res 1                 ; its house
gcolour: .res 1
gdone:  .res 1                  ; gifts delivered
gbounce: .res 1
gy:     .res 2                  ; its Y and speed, 8.8 fixed point
vy:     .res 2
hx:     .res 2
enable: .res 1
msb:    .res 1
fy:     .res 3                  ; the flakes
fxl:    .res 3
fxh:    .res 3
scroll_x: .res 1                ; the scroller's fine scroll, 7 ... 0
cphase: .res 1                  ; its colours
