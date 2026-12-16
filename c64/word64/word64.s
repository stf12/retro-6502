; ---------------------------------------------------------------------------
; word64.s - Word64, a word processor for the Commodore 64
;
; Step 1: the text engine. Type, move the cursor, insert and delete; the
; lines wrap on whole words at 39 columns, the screen scrolls with the cursor.
;
; Keys
;   letters, digits, signs   insert at the cursor (SHIFT: capitals)
;   return                   new paragraph
;   del                      delete the character before the cursor
;   inst (shift + del)       delete the character under the cursor
;   cursor keys              move (up / down keep the column)
;   home                     start of the line
;   clr  (shift + home)      end of the line
;   f1 / f7                  page up / page down
;   f2 / f8                  start / end of the text
;   run/stop                 quit (asks first)
;
; The text
;   The text is kept in a *gap buffer*: one block of RAM from the end of the
;   program up to $CFFF, with a hole (the gap) at the cursor:
;
;       BUFBEG        gs           ge             BUF_END ($D000)
;       | text before | ...gap...  | text after   |
;
;   Typing writes at gs and moves it up; del moves gs down; inst moves ge up.
;   Moving the cursor moves one character across the gap. So an edit never
;   shifts the rest of the text, whatever its length. BASIC's ROM is switched
;   off ($01 = $36) to read the RAM under it: about 42 KB of text.
;   Characters are stored in PETSCII, as GETIN returns them; return is $0D.
;
; The screen
;   Row 0 is the status line, rows 1-24 show 24 lines of text. A line holds
;   up to 39 characters; it breaks after the last space that fits. The space
;   (or the return) that ends a line is drawn in column 39 (as a blank), so
;   the cursor can always be shown on it. A word longer than 39 characters
;   is cut at column 39.
;
;   The whole screen is laid out again from the top line (`top`) after a
;   key, by scan_line, one line at a time. Keys typed faster than that are
;   all handled before the next redraw.
;
; Positions
;   A *physical* position is an address in the buffer, never inside the gap
;   (an address equal to gs is moved to ge: see `advance`). The cursor is at
;   ge, $D000 at the end of the text. Physical positions keep their order,
;   but they change when the gap moves, so `top` is kept as a *logical*
;   position: the number of characters before it.
;
; Build: make word64  ->  build/word64.prg   (then RUN in BASIC)
; ---------------------------------------------------------------------------

        .setcpu "6502"
        .macpack cbm            ; scrcode: ASCII -> screen codes

        .import __BSS_RUN__, __BSS_SIZE__

; --- hardware and KERNAL --------------------------------------------------------

SCREEN   = $0400
COLORRAM = $D800
VIC_MEM  = $D018                ; $17 = lowercase / uppercase charset
VIC_BORDER = $D020
VIC_BACKGROUND = $D021
CPU_PORT = $01                  ; $37 = BASIC + KERNAL + I/O, $36 = no BASIC

NDX      = $C6                  ; KERNAL: keys waiting in the keyboard buffer
JIFFY    = $A2                  ; KERNAL: jiffy clock, low byte (60 Hz)
RPTFLG   = $028A                ; KERNAL: $80 = every key repeats
MODE     = $0291                ; KERNAL: $80 = SHIFT + C= does not switch charset
BLNSW    = $CC                  ; KERNAL: 0 = blink the KERNAL cursor

GETIN    = $FFE4
K_CLRSCR = $E544

; --- the buffer -------------------------------------------------------------------

BUFBEG  = __BSS_RUN__ + __BSS_SIZE__    ; first byte of the text
BUF_END = $D000                         ; one past the last byte

; --- the screen layout ------------------------------------------------------------

TEXT_ROWS = 24                  ; rows of text, screen rows 1-24
WIDTH   = 39                    ; characters of a line, before its last space
COLS    = 40

COL_BORDER = 14                 ; light blue
COL_BACK   = 6                  ; blue
COL_TEXT   = 1                  ; white
COL_STATUS = 14                 ; light blue (reversed: a light bar)

; PETSCII
CR      = $0D
K_DEL   = $14
K_INST  = $94
K_RIGHT = $1D
K_LEFT  = $9D
K_DOWN  = $11
K_UP    = $91
K_HOME  = $13
K_CLR   = $93
K_F1    = $85
K_F2    = $89
K_F7    = $88
K_F8    = $8C
K_STOP  = $03
NONE    = $FF               ; "no row / no column / no line" ($FFFF for a position)

; --- zero page ----------------------------------------------------------------------
; $F7-$FE are free (RS232 buffers, unused); $22-$27 are BASIC's scratch bytes,
; free while the program runs.

gs      = $F7                   ; gap start = the cursor, in the text before
ge      = $F9                   ; gap end   = the cursor, in the text after
rp      = $FB                   ; scan_line: the character being read
dst     = $FD                   ; the screen row being drawn
tp      = $22                   ; move_gap_to: the target, as an address
qp      = $24                   ; line_start_of: the position going back
cp      = $26                   ; the cursor cell on the screen

; ------------------------------------------------------------------------------------

        .segment "CODE"

start:
        lda #$36                ; BASIC off: RAM at $A000-$BFFF
        sta CPU_PORT
        lda #$17                ; lowercase + uppercase charset
        sta VIC_MEM
        lda #$80
        sta MODE                ; SHIFT + C= keeps it
        sta RPTFLG              ; every key repeats (letters, del...)
        lda #1
        sta BLNSW               ; no KERNAL cursor: we draw our own
        lda #0
        sta NDX                 ; forget the keys typed before RUN
        lda #COL_BORDER
        sta VIC_BORDER
        lda #COL_BACK
        sta VIC_BACKGROUND

        jsr clear_bss
        jsr make_petscr
        jsr init_colors

        ; an empty text: the gap is the whole buffer
        lda #<BUFBEG
        sta gs
        lda #>BUFBEG
        sta gs+1
        lda #<BUF_END
        sta ge
        lda #>BUF_END
        sta ge+1
        lda #0
        sta top_off
        sta top_off+1
        sta para
        sta para+1
        sta fixtop
        sta vertical
        lda #1
        sta dirty

; --- the main loop --------------------------------------------------------------------
; Handle every key waiting; redraw when none is left; blink the cursor while
; waiting for the next one.

main:
        lda NDX
        bne @key
        lda dirty
        beq @wait
        jsr refresh
@wait:  jsr blink
        lda NDX
        beq @wait
@key:   jsr GETIN
        beq main
        jsr do_key
        lda quit
        beq main

        ; back to BASIC
        lda #$37
        sta CPU_PORT
        lda #$15                ; uppercase + graphics charset
        sta VIC_MEM
        lda #0
        sta MODE
        sta RPTFLG
        sta NDX
        jsr K_CLRSCR
        rts

; --- keys -----------------------------------------------------------------------------
; do_key: A = the PETSCII code of a key.

do_key:
        sta key
        ; up and down remember the column they started from
        cmp #K_UP
        beq @vert
        cmp #K_DOWN
        beq @vert
        lda #0
        sta vertical
@vert:
        ldx #0
@find:  lda key_codes,x
        beq @text               ; not a command
        cmp key
        beq @cmd
        inx
        bne @find
@cmd:   lda key_hi,x
        pha
        lda key_lo,x
        pha
        rts                     ; jump to the command (address - 1 in the tables)

@text:  lda key
        cmp #$A0                ; shifted space: a plain space
        bne @t1
        lda #' '
@t1:    cmp #$20
        bcc @ignore             ; control codes
        cmp #$80
        bcc @ins
        cmp #$A0
        bcc @ignore             ; colours, function keys...
@ins:   jmp cmd_insert
@ignore:
        rts

; the command keys and their routines
key_codes:
        .byte CR, $8D, K_DEL, K_INST, K_LEFT, K_RIGHT, K_UP, K_DOWN
        .byte K_HOME, K_CLR, K_F1, K_F7, K_F2, K_F8, K_STOP, 0
        ; (address - 1: rts adds the 1)
key_lo: .lobytes cmd_return-1, cmd_return-1, cmd_del-1, cmd_inst-1, cmd_left-1, cmd_right-1, cmd_up-1, cmd_down-1
        .lobytes cmd_home-1, cmd_end-1, cmd_pgup-1, cmd_pgdn-1, cmd_top-1, cmd_bottom-1, cmd_quit-1
key_hi: .hibytes cmd_return-1, cmd_return-1, cmd_del-1, cmd_inst-1, cmd_left-1, cmd_right-1, cmd_up-1, cmd_down-1
        .hibytes cmd_home-1, cmd_end-1, cmd_pgup-1, cmd_pgdn-1, cmd_top-1, cmd_bottom-1, cmd_quit-1

cmd_return:
        lda #CR
cmd_insert:
        jsr insert_char
        bcs full
edited:
        lda #1
        sta dirty
        lda crow                ; an edit on the top row may move where it starts
        beq @fix
        cmp #NONE
        bne @done
@fix:   lda #1
        sta fixtop
@done:  rts

full:   inc VIC_BORDER          ; buffer full: a flash in the border
        ldy #20
        ldx #0
@w:     dex
        bne @w
        dey
        bne @w
        dec VIC_BORDER
        rts

cmd_del:
        jsr backspace
        bcc edited
        rts

cmd_inst:
        jsr delete_fwd
        bcc edited
        rts

cmd_left:
        jsr gap_left
        lda #1
        sta dirty
        rts

cmd_right:
        jsr gap_right
        lda #1
        sta dirty
        rts

; up / down: the same column on the line above / below
cmd_up:
        jsr need_layout
        lda crow
        cmp #NONE
        beq @out
        jsr start_vertical
        ldx crow
        beq @scroll
        dex
        lda row_lo,x
        sta rp
        lda row_hi,x
        sta rp+1
        jmp goto_col
@scroll:
        lda row_lo              ; the line above the screen
        sta rp
        lda row_hi
        sta rp+1
        jsr prev_line_start
        bcs @out                ; already on the first line
        jmp goto_col
@out:   rts

cmd_down:
        jsr need_layout
        ldx crow
        cpx #NONE
        beq @out
        jsr start_vertical
        ldx crow
        lda next_hi,x
        cmp #NONE               ; the last line of the text
        beq @out
        sta rp+1
        lda next_lo,x
        sta rp
        jmp goto_col
@out:   rts

; The first up / down of a run takes the cursor's column as the one to keep.
start_vertical:
        lda vertical
        bne @keep
        lda ccol
        sta want_col
        lda #1
        sta vertical
@keep:  rts

cmd_home:
        jsr need_layout
        ldx crow
        cpx #NONE
        beq @out
        lda #0
        sta want_col
        lda row_lo,x
        sta rp
        lda row_hi,x
        sta rp+1
        jmp goto_col
@out:   rts

cmd_end:
        jsr need_layout
        ldx crow
        cpx #NONE
        beq @out
        lda #COLS
        sta want_col
        lda row_lo,x
        sta rp
        lda row_hi,x
        sta rp+1
        jmp goto_col
@out:   rts

; page down: the line after the last row goes to the top
cmd_pgdn:
        jsr need_layout
        lda next_hi+TEXT_ROWS-1
        cmp #NONE
        beq cmd_bottom          ; the end is on the screen: go there
        sta rp+1
        lda next_lo+TEXT_ROWS-1
        sta rp
        jsr log_of_rp
        sta top_off
        stx top_off+1
        jmp same_row

; page up: 24 lines back
cmd_pgup:
        jsr need_layout
        lda row_lo
        sta rp
        lda row_hi
        sta rp+1
        lda #TEXT_ROWS
        sta count
@back:  jsr prev_line_start
        bcs @set                ; the first line: stop there
        dec count
        bne @back
@set:   jsr log_of_rp
        sta top_off
        stx top_off+1
        jmp same_row

; After a page: the cursor on the same row and column of the new screen.
same_row:
        lda crow
        sta tmp_row
        jsr start_vertical
        jsr layout              ; draws the new page, the cursor still elsewhere
        ldx tmp_row
@find:  lda row_hi,x            ; the last row with text, if the page is short
        cmp #NONE
        bne @ok
        dex
        bne @find
@ok:    lda row_lo,x
        sta rp
        lda row_hi,x
        sta rp+1
        jmp goto_col

cmd_top:
        lda #0
        sta tp
        sta tp+1
        jmp move_cursor

cmd_bottom:
        jsr text_length
        sta tp
        stx tp+1
move_cursor:
        jsr move_gap_to
        lda #1
        sta dirty
        rts

cmd_quit:
        jsr status_quit
@wait:  jsr GETIN
        beq @wait
        cmp #$59                ; y (PETSCII, unshifted)
        beq @yes
        cmp #$D9                ; Y
        bne @no
@yes:
        lda #1
        sta quit
        rts
@no:    lda #1
        sta dirty
        rts

; need_layout: up, down, home... use the rows of the screen: redraw first if
; keys typed since the last redraw changed them.
need_layout:
        lda dirty
        beq @ok
        jsr refresh
@ok:    rts

; goto_col: put the cursor on the line that starts at rp, in column want_col
; (or the last column of that line, if it is shorter).
goto_col:
        jsr scan_line
        ldx sl_n
        lda sl_next+1
        cmp #NONE
        beq @last               ; the last line: the end of the text is a column too
        dex                     ; else the last column is the line's last character
@last:  cpx want_col
        bcc @short
        ldx want_col
@short: cpx sl_n
        bcs @end                ; column n of the last line: the end of the text
        lda poslo,x
        sta rp
        lda poshi,x
        sta rp+1
        jmp @go
@end:   lda #<BUF_END
        sta rp
        lda #>BUF_END
        sta rp+1
@go:    jsr log_of_rp
        sta tp
        stx tp+1
        jmp move_cursor

; --- the gap buffer --------------------------------------------------------------------
; Each routine returns C = 1 if it could not do it (start / end of the text,
; buffer full). `para` counts the returns before the cursor: the paragraph.

; insert_char: A at the cursor
insert_char:
        ldx gs
        cpx ge
        bne @room
        ldx gs+1
        cpx ge+1
        bne @room
        sec                     ; the gap is empty: the buffer is full
        rts
@room:  ldy #0
        sta (gs),y
        inc gs
        bne @1
        inc gs+1
@1:     cmp #CR
        bne @2
        inc para
        bne @2
        inc para+1
@2:     clc
        rts

; backspace: delete the character before the cursor
backspace:
        jsr at_start
        bcs @out
        lda gs
        bne @1
        dec gs+1
@1:     dec gs
        ldy #0
        lda (gs),y
        jsr para_down
        clc
@out:   rts

; delete_fwd: delete the character at the cursor
delete_fwd:
        lda ge+1
        cmp #>BUF_END
        beq @out                ; C = 1: at the end
        inc ge
        bne @1
        inc ge+1
@1:     clc
@out:   rts

; gap_left: the character before the gap moves after it
gap_left:
        jsr at_start
        bcs @out
        lda gs
        bne @1
        dec gs+1
@1:     dec gs
        lda ge
        bne @2
        dec ge+1
@2:     dec ge
        ldy #0
        lda (gs),y
        sta (ge),y
        jsr para_down
        clc
@out:   rts

; gap_right: the character after the gap moves before it
gap_right:
        lda ge+1
        cmp #>BUF_END
        beq @out                ; C = 1: at the end
        ldy #0
        lda (ge),y
        sta (gs),y
        inc gs
        bne @1
        inc gs+1
@1:     inc ge
        bne @2
        inc ge+1
@2:     cmp #CR
        bne @3
        inc para
        bne @3
        inc para+1
@3:     clc
@out:   rts

; a return left the text before the cursor
para_down:
        cmp #CR
        bne @out
        lda para
        bne @1
        dec para+1
@1:     dec para
@out:   rts

; at_start: C = 1 if the cursor is at the start of the text (gs = BUFBEG)
at_start:
        lda gs
        cmp #<BUFBEG
        bne @no
        lda gs+1
        cmp #>BUFBEG
        bne @no
        sec
        rts
@no:    clc
        rts

; move_gap_to: the cursor to logical position tp
move_gap_to:
        clc                     ; tp: the address gs will have
        lda tp
        adc #<BUFBEG
        sta tp
        lda tp+1
        adc #>BUFBEG
        sta tp+1
@left:  lda tp                  ; while gs > tp: one to the left
        cmp gs
        lda tp+1
        sbc gs+1
        bcs @right
        jsr gap_left
        jmp @left
@right: lda gs                  ; while gs < tp: one to the right
        cmp tp
        lda gs+1
        sbc tp+1
        bcs @done
        jsr gap_right
        bcc @right
@done:  rts

; text_length -> A/X: characters in the text
text_length:
        sec                     ; (gs - BUFBEG) + (BUF_END - ge)
        lda gs
        sbc #<BUFBEG
        sta tmp
        lda gs+1
        sbc #>BUFBEG
        sta tmp+1
        sec
        lda #<BUF_END
        sbc ge
        tay
        lda #>BUF_END
        sbc ge+1
        tax
        tya
        clc
        adc tmp
        pha
        txa
        adc tmp+1
        tax
        pla
        rts

; --- positions ----------------------------------------------------------------------------

; log_of_rp -> A/X: the logical position of the physical position rp
log_of_rp:
        lda rp                  ; before the gap?
        cmp gs
        lda rp+1
        sbc gs+1
        bcs @after
        sec                     ; rp - BUFBEG
        lda rp
        sbc #<BUFBEG
        pha
        lda rp+1
        sbc #>BUFBEG
        tax
        pla
        rts
@after: sec                     ; rp - (ge - gs) - BUFBEG = rp - ge + gs - BUFBEG
        lda rp
        sbc ge
        sta tmp
        lda rp+1
        sbc ge+1
        sta tmp+1
        clc
        lda tmp
        adc gs
        sta tmp
        lda tmp+1
        adc gs+1
        sta tmp+1
        sec
        lda tmp
        sbc #<BUFBEG
        pha
        lda tmp+1
        sbc #>BUFBEG
        tax
        pla
        rts

; phys_of_top -> rp: the physical position of top_off
phys_of_top:
        clc                     ; top_off + BUFBEG
        lda top_off
        adc #<BUFBEG
        sta rp
        lda top_off+1
        adc #>BUFBEG
        sta rp+1
        lda rp                  ; before the gap: that is it
        cmp gs
        lda rp+1
        sbc gs+1
        bcc @done
        sec                     ; else jump the gap: + (ge - gs)
        lda ge
        sbc gs
        sta tmp
        lda ge+1
        sbc gs+1
        sta tmp+1
        clc
        lda rp
        adc tmp
        sta rp
        lda rp+1
        adc tmp+1
        sta rp+1
@done:  rts

; prev_pos: qp one character back (qp must not be the start of the text)
prev_pos:
        lda qp
        cmp ge
        bne @dec
        lda qp+1
        cmp ge+1
        bne @dec
        lda gs                  ; just after the gap: the character before it
        sta qp
        lda gs+1
        sta qp+1
@dec:   lda qp
        bne @1
        dec qp+1
@1:     dec qp
        rts

; qp_at_start: C = 1 if qp is the first position of the text
qp_at_start:
        lda qp
        cmp #<BUFBEG
        bne @gap
        lda qp+1
        cmp #>BUFBEG
        beq @yes
@gap:   jsr at_start            ; the text before the gap is empty and qp = ge
        bcc @no
        lda qp
        cmp ge
        bne @no
        lda qp+1
        cmp ge+1
        bne @no
@yes:   sec
        rts
@no:    clc
        rts

; line_start_of: rp -> rp, the start of the screen line that holds rp.
; Back to the start of the paragraph, then lines forward from there.
line_start_of:
        lda rp
        sta qp
        sta target
        lda rp+1
        sta qp+1
        sta target+1
@back:  jsr qp_at_start
        bcs @fwd
        lda qp                  ; the start of the paragraph: after a return
        sta tmp
        lda qp+1
        sta tmp+1
        jsr prev_pos
        ldy #0
        lda (qp),y
        cmp #CR
        bne @back
        lda tmp                 ; the position after the return
        sta qp
        lda tmp+1
        sta qp+1
@fwd:   lda qp
        sta rp
        lda qp+1
        sta rp+1
@line:  lda rp                  ; this line starts at rp...
        sta qp
        lda rp+1
        sta qp+1
        jsr scan_line
        lda sl_next+1           ; ... and holds target if target < next
        cmp #NONE
        beq @found
        lda target
        cmp sl_next
        lda target+1
        sbc sl_next+1
        bcc @found
        lda sl_next
        sta rp
        lda sl_next+1
        sta rp+1
        jmp @line
@found: lda qp
        sta rp
        lda qp+1
        sta rp+1
        rts

; prev_line_start: rp (the start of a line) -> rp, the start of the line
; before. C = 1 if rp is the first line.
prev_line_start:
        lda rp
        sta qp
        lda rp+1
        sta qp+1
        jsr qp_at_start
        bcs @out
        jsr prev_pos            ; the last character of the line before
        lda qp
        sta rp
        lda qp+1
        sta rp+1
        jsr line_start_of
        clc
@out:   rts

; --- one line -------------------------------------------------------------------------------
; scan_line: the screen line that starts at rp.
;   linebuf     its characters, poslo/poshi their positions
;   sl_n        how many characters it takes (the ending space or return included)
;   sl_next     where the next line starts; $FFxx if this is the last line
;   sl_ccol     the column of the cursor, if it is in the characters read; else NONE
; The cursor is on this line if sl_ccol < sl_n, or sl_ccol = sl_n on the last line.

scan_line:
        lda #NONE
        sta sl_ccol
        sta sl_last
        ldx #0
@loop:  lda rp                  ; the cursor here?
        cmp ge
        bne @nc
        lda rp+1
        cmp ge+1
        bne @nc
        stx sl_ccol
@nc:    lda rp+1
        cmp #>BUF_END
        beq @eof                ; rp = $D000: the end of the text
        sta poshi,x
        lda rp
        sta poslo,x
        ldy #0
        lda (rp),y
        sta linebuf,x
        jsr advance
        lda linebuf,x
        cmp #CR
        beq @cr
        cmp #' '
        bne @ns
        stx sl_last             ; a place to break the line
@ns:    inx
        cpx #WIDTH
        bne @loop

        ; 39 characters: a space or a return after them stays on this line
        lda rp
        sta poslo,x
        cmp ge
        bne @nc2
        lda rp+1
        cmp ge+1
        bne @nc2
        stx sl_ccol
@nc2:   lda rp+1
        sta poshi,x
        cmp #>BUF_END
        beq @eof
        ldy #0
        lda (rp),y
        cmp #' '
        beq @keep
        cmp #CR
        beq @keep
        ldy sl_last             ; else break after the last space
        cpy #NONE
        beq @cut
        iny
        sty sl_n
        lda poslo,y
        sta sl_next
        lda poshi,y
        sta sl_next+1
        rts
@cut:   stx sl_n                ; no space: cut the word at 39
        jmp @next
@keep:  sta linebuf,x
        jsr advance
@cr:    inx                     ; the space or return is part of the line
        stx sl_n
@next:  lda rp
        sta sl_next
        lda rp+1
        sta sl_next+1
        rts
@eof:   stx sl_n
        lda #NONE
        sta sl_next
        sta sl_next+1
        rts

; advance: rp to the next position, over the gap. Keeps A, X.
advance:
        inc rp
        bne @1
        inc rp+1
@1:     pha
        lda rp
        cmp gs
        bne @2
        lda rp+1
        cmp gs+1
        bne @2
        lda ge
        sta rp
        lda ge+1
        sta rp+1
@2:     pla
        rts

; --- the screen --------------------------------------------------------------------------

; refresh: redraw, scrolling so that the cursor is on the screen
refresh:
        jsr cursor_log          ; the top line cannot be after the cursor
        cpx top_off+1
        bne @cmp
        cmp top_off
@cmp:   bcs @top_ok
        sta top_off
        stx top_off+1
        lda #1
        sta fixtop
@top_ok:
        lda fixtop              ; after an edit on the top row, or a jump: put
        beq @draw               ; top back on the start of a line
        jsr phys_of_top
        jsr line_start_of
        jsr log_of_rp
        sta top_off
        stx top_off+1
        lda #0
        sta fixtop
@draw:  jsr layout
        lda crow
        cmp #NONE
        bne @shown
        ; the cursor is below the screen: one line down...
        lda row_lo+1
        sta rp
        lda row_hi+1
        sta rp+1
        jsr log_of_rp
        sta top_off
        stx top_off+1
        jsr layout
        lda crow
        cmp #NONE
        bne @shown
        ; ... or, if it is further, its line in the middle of the screen
        lda ge
        sta rp
        lda ge+1
        sta rp+1
        jsr line_start_of
        lda #TEXT_ROWS/2
        sta count
@up:    jsr prev_line_start
        bcs @upped
        dec count
        bne @up
@upped: jsr log_of_rp
        sta top_off
        stx top_off+1
        jsr layout
@shown: jsr show_cursor
        jsr status
        lda #0
        sta dirty
        rts

; cursor_log -> A/X: the logical position of the cursor (gs - BUFBEG)
cursor_log:
        sec
        lda gs
        sbc #<BUFBEG
        pha
        lda gs+1
        sbc #>BUFBEG
        tax
        pla
        rts

; layout: draw the 24 text rows from top_off, fill row_*, next_*, and find the
; cursor: crow / ccol (crow = NONE if it is not on the screen).
layout:
        jsr phys_of_top
        lda #<(SCREEN+COLS)
        sta dst
        lda #>(SCREEN+COLS)
        sta dst+1
        lda #NONE
        sta crow
        ldx #0
@row:   stx row
        lda rp+1
        sta row_hi,x
        cmp #NONE
        bne @text
        sta next_hi,x           ; no more text: an empty row
        lda #0
        sta sl_n
        beq @draw
@text:  lda rp
        sta row_lo,x
        jsr scan_line
        ldx row
        lda sl_next
        sta next_lo,x
        lda sl_next+1
        sta next_hi,x
        lda sl_ccol             ; the cursor on this row?
        cmp #NONE
        beq @draw
        cmp sl_n
        bcc @here
        lda sl_next+1           ; column n: only on the last line
        cmp #NONE
        bne @draw
@here:  stx crow
        lda sl_ccol
        sta ccol
@draw:  ldy #0                  ; the characters, then blanks
@ch:    cpy sl_n
        bcs @blank
        ldx linebuf,y
        lda petscr,x
        jmp @put
@blank: lda #' '
@put:   sta (dst),y
        iny
        cpy #COLS
        bne @ch
        clc                     ; next screen row
        lda dst
        adc #COLS
        sta dst
        bcc @1
        inc dst+1
@1:     ldx row
        lda row_hi,x            ; an empty row: the next ones are empty too
        cmp #NONE
        beq @2
        lda sl_next             ; else the next line
        sta rp
        lda sl_next+1
        sta rp+1
@2:     inx
        cpx #TEXT_ROWS
        beq @end
        jmp @row
@end:   rts

; show_cursor: remember the cursor cell (cp, under) for blink
show_cursor:
        lda crow                ; cp = SCREEN + 40 * (crow + 1) + ccol
        cmp #NONE
        beq @none
        tax
        inx
        lda #<SCREEN
        sta cp
        lda #>SCREEN
        sta cp+1
@mul:   clc
        lda cp
        adc #COLS
        sta cp
        bcc @1
        inc cp+1
@1:     dex
        bne @mul
        ldy ccol
        cpy #COLS
        bcc @in
        ldy #COLS-1             ; (never: the line's last cell is column 39)
@in:    sty ccell
        lda (cp),y
        sta under
        lda #NONE
        sta blinkon             ; force a draw
@none:  rts

; blink: the cursor cell reversed half of the time (about 4 times a second)
blink:
        lda crow
        cmp #NONE
        beq @out
        lda JIFFY
        and #$08
        cmp blinkon
        beq @out
        sta blinkon
        ldy ccell
        lda under
        ldx blinkon
        bne @put
        eor #$80                ; reversed
@put:   sta (cp),y
@out:   rts

; clear_bss: the variables start at 0 (the loader does not clear them)
clear_bss:
        lda #<__BSS_RUN__
        sta dst
        lda #>__BSS_RUN__
        sta dst+1
        ldx #>__BSS_SIZE__ + 1  ; whole pages, a bit past the end: the text
        lda #0                  ; buffer is empty anyway
        tay
@1:     sta (dst),y
        iny
        bne @1
        inc dst+1
        dex
        bne @1
        rts

; colours: the status line reversed, the text in white
init_colors:
        ldx #0
@1:     lda #COL_TEXT
        sta COLORRAM,x
        sta COLORRAM+$100,x
        sta COLORRAM+$200,x
        sta COLORRAM+$2E8,x
        inx
        bne @1
        ldx #COLS-1
        lda #COL_STATUS
@2:     sta COLORRAM,x
        dex
        bpl @2
        rts

; make_petscr: the table PETSCII -> screen code
;   $20-$3F same   $40-$5F -$40   $60-$7F -$20   $A0-$BF -$40   $C0-$FF -$80
;   control codes (return) -> a blank
make_petscr:
        ldx #0
@1:     txa
        lsr
        lsr
        lsr
        lsr
        lsr
        tay                     ; Y = the code / 32
        txa
        clc
        adc petscr_add,y
        cpy #0
        beq @blank
        cpy #4
        bne @put
@blank: lda #' '
@put:   sta petscr,x
        inx
        bne @1
        rts

petscr_add:
        .byte 0, 0, $C0, $E0, 0, $C0, $80, $80

; --- the status line -----------------------------------------------------------------------

status:
        ldx #COLS-1
@1:     lda status_text,x
        ora #$80
        sta SCREEN,x
        dex
        bpl @1
        lda para                ; paragraph (line) number, from 1
        clc
        adc #1
        sta num
        lda para+1
        adc #0
        sta num+1
        ldx #STATUS_LINE
        jsr put_num
        lda ccol                ; column, from 1
        clc
        adc #1
        sta num
        lda #0
        adc #0
        sta num+1
        ldx #STATUS_COL
        jsr put_num
        sec                     ; free bytes: the size of the gap
        lda ge
        sbc gs
        sta num
        lda ge+1
        sbc gs+1
        sta num+1
        ldx #STATUS_FREE
        jmp put_num

status_quit:
        ldx #COLS-1
@1:     lda quit_text,x
        ora #$80
        sta SCREEN,x
        dex
        bpl @1
        rts

status_text:
        scrcode " Word64    Line       Col     Free      "
STATUS_LINE = 16
STATUS_COL  = 26
STATUS_FREE = 35
quit_text:
        scrcode " Quit? The text will be lost.  (Y/N)    "

; put_num: num (16 bits) in decimal on the status line from column X,
; reversed, without leading zeros
put_num:
        stx tmp_row
        ldy #0                  ; digits, most significant first, into digits
@pow:   lda #0
        sta digit
@sub:   lda num                 ; num -= 10^k while it can
        sec
        sbc pow_lo,y
        pha
        lda num+1
        sbc pow_hi,y
        bcc @done
        sta num+1
        pla
        sta num
        inc digit
        bne @sub
@done:  pla
        lda digit
        sta digits,y
        iny
        cpy #5
        bne @pow
        ldy #0                  ; skip the leading zeros (not the last digit)
@skip:  lda digits,y
        bne @show
        iny
        cpy #4
        bne @skip
@show:  ldx tmp_row
@put:   lda digits,y
        ora #'0' | $80          ; screen code of the digit, reversed
        sta SCREEN,x
        inx
        iny
        cpy #5
        bne @put
        rts

pow_lo: .lobytes 10000, 1000, 100, 10, 1
pow_hi: .hibytes 10000, 1000, 100, 10, 1

; ------------------------------------------------------------------------------------------

        .segment "BSS"

key:        .res 1
quit:       .res 1
dirty:      .res 1              ; the screen must be drawn again
fixtop:     .res 1              ; top_off may not be the start of a line any more
vertical:   .res 1              ; the last key was up or down
want_col:   .res 1              ; ... and this is the column they keep
top_off:    .res 2              ; the first line on the screen (logical position)
para:       .res 2              ; returns before the cursor
target:     .res 2
tmp:        .res 2
count:      .res 1
row:        .res 1
tmp_row:    .res 1
crow:       .res 1              ; the cursor on the screen: text row 0-23 or NONE
ccol:       .res 1              ; ... and column
ccell:      .res 1
under:      .res 1              ; the character under the cursor
blinkon:    .res 1
num:        .res 2
digit:      .res 1
digits:     .res 5
row_lo:     .res TEXT_ROWS      ; where each text row starts (row_hi = NONE: empty)
row_hi:     .res TEXT_ROWS
next_lo:    .res TEXT_ROWS      ; where the line after it starts
next_hi:    .res TEXT_ROWS
sl_n:       .res 1
sl_next:    .res 2
sl_ccol:    .res 1
sl_last:    .res 1
linebuf:    .res COLS+1
poslo:      .res COLS+1
poshi:      .res COLS+1
petscr:     .res 256
; the text starts here (BUFBEG) and goes up to $CFFF
