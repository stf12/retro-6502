; ---------------------------------------------------------------------------
; chiplab/photo.s - draw a picture on the Chiplab's GFX chip
;
; The picture is the file chiplab/photo.gfx, made from any image by
; tools/img2gfx.py (make photo-data IMG=picture.png). It holds the picture
; as horizontal strips of one colour; this program reads them one by one
; and draws each with the graphics library:
;
;       set_pen   (the colour of the strip)
;       fill_rect (x, y, width, height)
;
; Format of photo.gfx (the full 320x200 screen):
;   h, rows              height of a strip row in pixels, number of rows
;   then, for each row, strips from left to right until x reaches 320:
;   width, colour        width 1-255 pixels, colour 0-15
;
; The strips never overlap and the library keeps the gfx_* variables as they
; are, so gfx_x is also used to count along the row, gfx_y to go down, and
; gfx_h (the height) is set once. Nothing is copied: the variables ARE the
; chip's registers.
;
; Cost: about 91 cycles per strip (measured on an emulator), so a 160x100
; picture with dithering (about 9500 strips) takes about 17 minutes on the
; board (0.86 kHz).
; Run it without a cycle limit, and add GFX_PNG=build/photo.png to save the
; picture:  make run PROG=photo CYCLES=0 GFX_PNG=build/photo.png
; ---------------------------------------------------------------------------

        .setcpu "65C02"
        .include "gfx.inc"

EXIT    = $F000
SCREEN_W = 320                  ; a row ends when x reaches this (= $0140)

        .segment "ZEROPAGE"
ptr:    .res 2                  ; next strip in the picture data
rows:   .res 1                  ; strip rows still to draw
row_h:  .res 1                  ; height of a strip row

        .segment "CODE"         ; starts at $8000 (see chiplab.cfg)

reset:
        cld
        ldx #$FF                ; stack at $01FF: needed for JSR/RTS
        txs
        jsr gfx_init            ; pen, mode and clip to their defaults
        bcs finish              ; C=1: no graphics chip, nothing to draw

        lda image               ; h: height of every strip row
        sta row_h
        sta gfx_h
        stz gfx_h+1
        lda image+1             ; number of rows
        sta rows
        lda #<(image+2)         ; the strips start after the two header bytes
        sta ptr
        lda #>(image+2)
        sta ptr+1
        stz gfx_y               ; y = 0 (high bytes stay 0: coordinates < 256)
        stz gfx_y+1
        stz gfx_w+1             ; strip width < 256

next_row:
        stz gfx_x               ; x = 0
        stz gfx_x+1

next_strip:
        lda (ptr)               ; width
        sta gfx_w
        ldy #1
        lda (ptr),y             ; colour
        jsr set_pen
        jsr fill_rect           ; the strip: gfx_x, gfx_y, gfx_w, gfx_h

        clc                     ; x = x + width
        lda gfx_x
        adc gfx_w
        sta gfx_x
        bcc :+
        inc gfx_x+1
:       clc                     ; ptr = ptr + 2: on to the next strip
        lda ptr
        adc #2
        sta ptr
        bcc :+
        inc ptr+1

:       lda gfx_x+1             ; end of the row? (x = 320 = $0140)
        beq next_strip          ; x < 256: no
        lda gfx_x
        cmp #<SCREEN_W
        bne next_strip

        clc                     ; y = y + h: next row
        lda gfx_y
        adc row_h
        sta gfx_y
        dec rows
        bne next_row

finish:
        lda #0
        sta EXIT                ; tell the host we're finished
halt:
        bra halt

nmi_irq:
        rti

        .segment "RODATA"
image:
        .incbin "photo.gfx"

        .segment "VECTORS"      ; $FFFA-$FFFF
        .word nmi_irq           ; NMI
        .word reset             ; RESET
        .word nmi_irq           ; IRQ/BRK
