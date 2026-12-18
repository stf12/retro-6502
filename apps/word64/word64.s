; ---------------------------------------------------------------------------
; word64.s - Word64, a word processor for the Commodore 64
;
; Step 1: the text engine. Type, move the cursor, insert and delete; the
; lines wrap on whole words at 39 columns, the screen scrolls with the cursor.
; Step 2: the disk. Load and save SEQ files, the directory, a new text.
; Step 3: the menu bar. A tap on the C= key opens it; C= + a letter is a
; shortcut, like the Command key of a Mac.
; Step 4: blocks (mark, copy, cut, paste) and search (find, replace).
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
;   C= + O                   open a text: choose it in the list of the disk
;   C= + S                   save the text
;   C= + D                   the directory of the disk
;   C= + N                   a new, empty text
;   C= + Q                   quit (asks first if the text is not saved)
;   C= + B                   selection on / off: a block from here to the cursor
;   C= + C / X / V           copy / cut the block, paste
;   C= + A                   select all
;   C= + F / G               find, find the next one
;   C= + R                   replace
;   (f3 - f6 are free, kept for later)
;   C= (a tap), run/stop     the menu bar (run/stop while selecting: selection off)
;   f3                       graphics on / off: C= + a key types its graphic
;                            character (the status line turns green; no menu
;                            and no C= shortcuts until f3 again)
;
; The menu bar
;   It takes the place of the status line; a menu opens below it, over the
;   text. Left / right: another menu; up / down: an item; return: do it;
;   C= or run/stop: close. Every item is a key: choosing it is the same as
;   pressing that key (menu_key).
;
;   The clipboard is the RAM under the KERNAL, $E000 up (CLIP_MAX bytes):
;   writes go there even with the KERNAL ROM on; to read it the program
;   switches the ROM off for a moment ($01 = $35), interrupts off.
;
;   A tap on C= is seen in $028D, where the KERNAL keeps SHIFT / C= / CTRL:
;   C= pressed and released with no key in between (cbm_tap). With a key it
;   is not a tap: C= + a letter gives a graphic character, $A1-$BF, which
;   Word64 takes as a shortcut (or ignores) instead of typing it.
;
; The text
;   The text is kept in a *gap buffer*: one block of RAM from the end of the
;   program up to $CFFF, with a hole (the gap) at the cursor:
;
;       BUFBEG        gs           ge             BUF_END ($D000)
;       | text before | ...gap...  | text after   |
;
;   Typing writes at gs and moves it up; del moves gs down; inst moves ge up.
;   Moving the cursor moves characters across the gap. So an edit never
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
; The disk
;   A text is a SEQ file on device 8, in PETSCII, one return at the end of
;   each paragraph: what is in the buffer, as it is. The KERNAL does the
;   talking (OPEN, CHKIN, CHRIN...); the drive's error channel (15) is read
;   after each step, and its message shown on the status line.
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
SHFLAG   = $028D                ; KERNAL: keys held: 1 SHIFT, 2 C=, 4 CTRL

STATUS   = $90                 ; KERNAL: I/O status (bit 6 end of file, bit 7 no device)

READST   = $FFB7
SETLFS   = $FFBA
SETNAM   = $FFBD
OPEN     = $FFC0
CLOSE    = $FFC3
CHKIN    = $FFC6
CHKOUT   = $FFC9
CLRCHN   = $FFCC
CHRIN    = $FFCF
CHROUT   = $FFD2
GETIN    = $FFE4
K_CLRSCR = $E544

DEVICE   = 8                    ; the disk drive
LF_CMD   = 15                   ; logical file: the command / error channel
LF_FILE  = 2                    ; logical file: the text file (secondary address 2)
NAME_MAX = 16                   ; a CBM file name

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
COL_MENU   = 1                  ; white: the menu items (reversed)
COL_CHOSEN = 7                  ; yellow: the chosen item and the open menu's title
COL_GFX    = 13                 ; light green: the status line while graphics are on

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
K_F3    = $86
CB_N    = $AA                   ; C= + N, as GETIN gives it
CB_O    = $B9                   ; C= + O
CB_S    = $AE                   ; C= + S
CB_D    = $AC                   ; C= + D
CB_Q    = $AB                   ; C= + Q
CB_B    = $BF                   ; C= + B
CB_C    = $BC                   ; C= + C
CB_X    = $BD                   ; C= + X
CB_V    = $BE                   ; C= + V
CB_A    = $B0                   ; C= + A
CB_F    = $BB                   ; C= + F
CB_G    = $A5                   ; C= + G
CB_R    = $B2                   ; C= + R

CLIP     = $E000                ; the clipboard: RAM under the KERNAL
CLIP_MAX = 8000                 ; (below the vectors at $FFFA)
EDIT_MAX = 30                   ; a line typed on the status line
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
mp      = $28                   ; messages: the text being written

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
        lda #<nmi_rti           ; RESTORE while the KERNAL ROM is off (paste):
        sta $FFFA               ; the NMI vector in the RAM under it
        lda #>nmi_rti
        sta $FFFB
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
        jsr cbm_tap             ; a tap on C=: the menu (not with graphics on)
        bcc @nokey
        lda gfx_on
        bne @nokey
        jsr cmd_menu
        jmp @quit
@nokey: lda NDX
        beq @wait
@key:   jsr GETIN
        beq main
        ldx #1                  ; C= + a key is not a tap
        stx cbm_spoil
        ldx msg_on              ; a message on the status line stays until a key
        beq @k
        ldx #0
        stx msg_on
        ldx #1
        stx dirty
@k:     jsr do_key
@quit:  lda quit
        bne @bye
        jmp main
@bye:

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
        lda gfx_on              ; graphics on: C= + a key is its character,
        beq @cmds               ; run/stop does nothing
        lda key
        cmp #K_STOP
        bne @g1
        rts
@g1:    cmp #$A1
        bcc @cmds
        cmp #$C0
        bcs @cmds
        jmp cmd_insert
@cmds:  ldx #0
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
        cmp #$C0
        bcc @ignore             ; colours, function keys, C= + key
@ins:   jmp cmd_insert
@ignore:
        rts

; the command keys and their routines
key_codes:
        .byte CR, $8D, K_DEL, K_INST, K_LEFT, K_RIGHT, K_UP, K_DOWN
        .byte K_HOME, K_CLR, K_F1, K_F7, K_F2, K_F8, K_STOP
        .byte CB_O, CB_S, CB_D, CB_N, CB_Q
        .byte CB_B, CB_C, CB_X, CB_V, CB_A, CB_F, CB_G, CB_R
        .byte K_F3, 0
        ; (address - 1: rts adds the 1)
key_lo: .lobytes cmd_return-1, cmd_return-1, cmd_del-1, cmd_inst-1, cmd_left-1, cmd_right-1, cmd_up-1, cmd_down-1
        .lobytes cmd_home-1, cmd_end-1, cmd_pgup-1, cmd_pgdn-1, cmd_top-1, cmd_bottom-1, cmd_stop-1
        .lobytes cmd_load-1, cmd_save-1, cmd_dir-1, cmd_new-1, cmd_quit-1
        .lobytes cmd_mark-1, cmd_copy-1, cmd_cut-1, cmd_paste-1, cmd_selall-1, cmd_find-1, cmd_next-1, cmd_replace-1
        .lobytes cmd_gfx-1
key_hi: .hibytes cmd_return-1, cmd_return-1, cmd_del-1, cmd_inst-1, cmd_left-1, cmd_right-1, cmd_up-1, cmd_down-1
        .hibytes cmd_home-1, cmd_end-1, cmd_pgup-1, cmd_pgdn-1, cmd_top-1, cmd_bottom-1, cmd_stop-1
        .hibytes cmd_load-1, cmd_save-1, cmd_dir-1, cmd_new-1, cmd_quit-1
        .hibytes cmd_mark-1, cmd_copy-1, cmd_cut-1, cmd_paste-1, cmd_selall-1, cmd_find-1, cmd_next-1, cmd_replace-1
        .hibytes cmd_gfx-1

cmd_return:
        lda #CR
cmd_insert:
        jsr insert_char
        bcs full
edited:
        lda #0                  ; an edit ends the block
        sta mark_on
        lda #1
        sta dirty
        sta modified
        lda crow                ; an edit on the top row may move where it starts
        beq @fix
        cmp #NONE
        beq @fix
        jsr cursor_log          ; an edit above the top line (keys typed faster
        cpx top_off+1           ; than a redraw: f2, then letters, then f8)
        bne @cmp                ; moves the text under top_off: start again
        cmp top_off             ; from the cursor
@cmp:   bcc @above
        beq @above
        rts
@above: sta top_off
        stx top_off+1
@fix:   lda #1
        sta fixtop
        rts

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
        lda modified            ; nothing to lose: quit at once
        beq @yes
        lda #<m_quit
        ldy #>m_quit
        jsr confirm
        bcc @no
@yes:   lda #1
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
        lda tp                  ; tp >= gs: the gap moves right
        cmp gs
        lda tp+1
        sbc gs+1
        bcs @right
        ; left: the tmp characters before the cursor, [tp, gs), go to the
        ; end of the gap, [ge - tmp, ge)
        sec
        lda gs
        sbc tp
        sta tmp
        lda gs+1
        sbc tp+1
        sta tmp+1
        lda tp
        sta rp
        sta gs
        lda tp+1
        sta rp+1
        sta gs+1
        sec
        lda ge
        sbc tmp
        sta dst
        sta ge
        lda ge+1
        sbc tmp+1
        sta dst+1
        sta ge+1
        jmp copy_down
@right: ; right: the tmp characters after the cursor, [ge, ge + tmp), go to
        ; the start of the gap, [gs, gs + tmp)
        sec
        lda tp
        sbc gs
        sta tmp
        lda tp+1
        sbc gs+1
        sta tmp+1
        ora tmp
        beq @done               ; already there
        lda ge
        sta rp
        lda ge+1
        sta rp+1
        lda gs
        sta dst
        lda gs+1
        sta dst+1
        clc
        lda ge
        adc tmp
        sta ge
        lda ge+1
        adc tmp+1
        sta ge+1
        lda tp
        sta gs
        lda tp+1
        sta gs+1
        jmp copy_up
@done:  rts

; copy_up: tmp bytes from rp to dst, the first one first (dst < rp is safe).
; Counts the returns: they move to before the cursor.
copy_up:
        ldy #0
        ldx tmp+1               ; whole pages
        beq @part
@page:  lda (rp),y
        sta (dst),y
        cmp #CR
        beq @cr1
@n1:    iny
        bne @page
        inc rp+1
        inc dst+1
        dex
        bne @page
@part:  ldx tmp                 ; the rest
        beq @done
@byte:  lda (rp),y
        sta (dst),y
        cmp #CR
        beq @cr2
@n2:    iny
        dex
        bne @byte
@done:  rts
@cr1:   inc para
        bne @n1
        inc para+1
        jmp @n1
@cr2:   inc para
        bne @n2
        inc para+1
        jmp @n2

; copy_down: tmp bytes from rp to dst, the last one first (dst > rp is safe).
; Counts the returns: they move to after the cursor.
copy_down:
        clc                     ; the part beyond the whole pages first
        lda rp+1
        adc tmp+1
        sta rp+1
        clc
        lda dst+1
        adc tmp+1
        sta dst+1
        ldy tmp
        beq @pages
@byte:  dey
        lda (rp),y
        sta (dst),y
        cmp #CR
        beq @cr1
@n1:    cpy #0
        bne @byte
@pages: ldx tmp+1               ; then the whole pages, from the last
        beq @done
@page:  dec rp+1
        dec dst+1
        ldy #0
@b2:    dey
        lda (rp),y
        sta (dst),y
        cmp #CR
        beq @cr2
@n2:    cpy #0
        bne @b2
        dex
        bne @page
@done:  rts
@cr1:   jsr para_dec
        jmp @n1
@cr2:   jsr para_dec
        jmp @n2

para_dec:
        lda para
        bne @1
        dec para+1
@1:     dec para
        rts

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
        lda top_off
        ldx top_off+1
; log2phys: A/X (a logical position) -> rp (physical)
log2phys:
        clc                     ; + BUFBEG
        adc #<BUFBEG
        sta rp
        txa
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
        lda msg_on              ; a message keeps the status line until a key
        bne @nostat
        jsr status
@nostat:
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
        lda #0                  ; the block, as physical positions
        sta blk_act
        jsr block_range
        bcs @noblk
        lda blk_lo_l
        ldx blk_lo_l+1
        jsr log2phys
        lda rp
        sta blk_lo
        lda rp+1
        sta blk_lo+1
        lda blk_hi_l
        ldx blk_hi_l+1
        jsr log2phys
        lda rp
        sta blk_hi
        lda rp+1
        sta blk_hi+1
        inc blk_act
@noblk: jsr phys_of_top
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
        ldx blk_act
        beq @put
        sta tmpc                ; in the block (blk_lo <= pos < blk_hi)?
        lda poslo,y             ; then reversed
        cmp blk_lo
        lda poshi,y
        sbc blk_lo+1
        bcc @out
        lda poslo,y
        cmp blk_hi
        lda poshi,y
        sbc blk_hi+1
        bcs @out
        lda tmpc
        ora #$80
        jmp @put
@out:   lda tmpc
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

STATUS_MOD  = 17
STATUS_LINE = 20
STATUS_COL  = 27
STATUS_FREE = 35

; status: name (or Word64), * if not saved, line, column, free bytes
;   " letter-to-anna  * L12    C5  Free 42562"
status:
        ldx #COLS-1             ; its colour: green while graphics are on
        lda #COL_STATUS
        ldy gfx_on
        beq @c
        lda #COL_GFX
@c:     sta COLORRAM,x
        dex
        bpl @c
        lda mark_on             ; selecting: say so, and how to get out
        beq @plain
        ldx #COLS-1
@s:     lda select_bar,x
        ora #$80
        sta SCREEN,x
        dex
        bpl @s
        rts
@plain: ldx #COLS-1             ; a reversed blank bar
        lda #' ' | $80
@1:     sta SCREEN,x
        dex
        bpl @1
        ldx name_len
        beq @noname
        dex
@2:     ldy name,x              ; the file name, PETSCII -> screen code
        lda petscr,y
        ora #$80
        sta SCREEN+1,x
        dex
        bpl @2
        jmp @mod
@noname:
        ldx #5
@3:     lda prog_name,x
        ora #$80
        sta SCREEN+1,x
        dex
        bpl @3
@mod:   lda modified
        beq @nums
        lda #'*' | $80
        sta SCREEN+STATUS_MOD
@nums:  ldx #3
@4:     lda free_label,x
        ora #$80
        sta SCREEN+STATUS_FREE-5,x
        dex
        bpl @4
        lda #$4C | $80          ; L
        sta SCREEN+STATUS_LINE-1
        lda #$43 | $80          ; C
        sta SCREEN+STATUS_COL-1
        lda #<SCREEN
        sta dst
        lda #>SCREEN
        sta dst+1
        lda #$80
        sta rev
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

prog_name:  scrcode "Word64"
select_bar: scrcode " SELECT  C=C copy  C=X cut  RUN/STOP end"
free_label: scrcode "Free"

; put_num: num (16 bits) in decimal at (dst) + X, without leading zeros,
; ORed with rev ($80: reversed). Returns X = the column after the number.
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
        ora #'0'                ; screen code of the digit
        ora rev
        sty digit
        pha
        txa
        tay
        pla
        sta (dst),y
        ldy digit
        inx
        iny
        cpy #5
        bne @put
        rts

pow_lo: .lobytes 10000, 1000, 100, 10, 1
pow_hi: .hibytes 10000, 1000, 100, 10, 1


; --- the menu bar -------------------------------------------------------------------------

; cbm_tap: C = 1 when C= has just been released after a press with no other
; key in between (main sets cbm_spoil for every key).
cbm_tap:
        lda SHFLAG
        and #$02
        beq @up
        lda cbm_down            ; C= is down
        bne @no
        lda #1
        sta cbm_down
        lda #0
        sta cbm_spoil           ; a new press: no key yet
@no:    clc
        rts
@up:    lda cbm_down            ; C= is up: was it down?
        beq @no
        lda #0
        sta cbm_down
        lda cbm_spoil
        bne @no
        sec
        rts

; cmd_menu: the menu bar. The chosen item becomes a key for do_key.
cmd_menu:
        lda #0                  ; always File, its first item
        sta menu_cur
        sta menu_item
@draw:  jsr draw_menu
@key:   jsr cbm_tap             ; C= again: close
        bcs @close
        jsr GETIN
        beq @key
        ldx #1
        stx cbm_spoil
        cmp #K_STOP
        beq @close
        cmp #K_LEFT
        beq @left
        cmp #K_RIGHT
        beq @right
        cmp #K_UP
        beq @up
        cmp #K_DOWN
        beq @down
        cmp #CR
        bne @key
        ; return: close, redraw the text, then the item's key
        ldx menu_cur
        lda menu_first,x
        clc
        adc menu_item
        tax
        lda item_key,x
        pha
        jsr menu_closed
        jsr refresh
        pla
        jmp do_key
@close: jmp menu_closed
@left:  dec menu_cur
        bpl @new
        lda #MENUS-1
        sta menu_cur
@new:   jsr menu_closed         ; another menu: draw the text again under it
        jsr refresh
        lda #0
        sta menu_item
        jmp @draw
@right: inc menu_cur
        lda menu_cur
        cmp #MENUS
        bcc @new
        lda #0
        sta menu_cur
        beq @new
@up:    dec menu_item
        bpl @redraw
        ldx menu_cur
        lda menu_items,x
        sta menu_item
        dec menu_item
        jmp @draw
@down:  inc menu_item
        ldx menu_cur
        lda menu_item
        cmp menu_items,x
        bcc @redraw
        lda #0
        sta menu_item
@redraw:
        jmp @draw

; menu_closed: back to the text (the next refresh draws it all again)
menu_closed:
        lda #0
        sta msg_on
        lda #1
        sta dirty
        jmp init_colors         ; the menu's colours away

; draw_menu: the bar on row 0, the open menu below its title. Everything is
; reversed; the open menu's title and the chosen item are in COL_CHOSEN.
draw_menu:
        ldx #COLS-1             ; the bar: titles in reverse
@1:     lda bar_text,x
        ora #$80
        sta SCREEN,x
        dex
        bpl @1
        ldx #COLS-1             ; the bar's colour, then the open menu's title
        lda #COL_STATUS         ; in the colour of the chosen one
@c:     sta COLORRAM,x
        dex
        bpl @c
        ldx menu_cur
        lda title_col,x
        tay
        lda title_len,x
        sta count
        lda #COL_CHOSEN
@2:     sta COLORRAM,y
        iny
        dec count
        bne @2
        ldx menu_cur            ; the items
        lda menu_first,x
        sta tmp_row             ; the first item of this menu
        lda menu_items,x
        sta count
        lda #0
        sta row
@item:  ldx row                 ; dst = screen row (row + 1), column title_col
        inx
        lda scr_lo,x
        clc
        ldy menu_cur
        adc title_col,y
        sta dst
        lda scr_hi,x
        adc #0
        sta dst+1
        clc                     ; qp = the same place in the colour RAM
        adc #>(COLORRAM - SCREEN)
        sta qp+1
        lda dst
        sta qp
        lda tmp_row             ; mp = the item's text
        clc
        adc row
        tax
        lda item_lo,x
        sta mp
        lda item_hi,x
        sta mp+1
        lda #COL_MENU           ; all reversed: white, the chosen one yellow
        ldx row
        cpx menu_item
        bne @3
        lda #COL_CHOSEN
@3:     sta tmpc
        ldy #ITEM_W+1           ; its colour, margins included
@col:   sta (qp),y
        dey
        bpl @col
        ldy #0
        lda #' ' | $80
        sta (dst),y
@ch:    lda (mp),y
        ora #$80
        iny
        sta (dst),y
        cpy #ITEM_W
        bne @ch
        iny
        lda #' ' | $80
        sta (dst),y
        inc row
        lda row
        cmp count
        bne @item
        rts

; screen rows
scr_lo:
        .repeat 25, I
        .byte <(SCREEN + I * COLS)
        .endrep
scr_hi:
        .repeat 25, I
        .byte >(SCREEN + I * COLS)
        .endrep

; The menus. Each item is a key: what it does is what that key does.
MENUS  = 4
ITEM_W = 18                     ; characters of an item, without the margins
bar_text:  scrcode " File  Edit  Search  Go                 "
title_col:  .byte 0, 6, 12, 20  ; where each title starts (with its spaces)
title_len:  .byte 6, 6, 8, 4
menu_first: .byte 0, 5, 10, 13  ; its first item
menu_items: .byte 5, 5, 3, 4    ; how many

.define ITEMS it_new, it_open, it_save, it_dir, it_quit, it_mark, it_copy, it_cut, it_paste, it_all, it_find, it_next, it_repl, it_top, it_end, it_pgup, it_pgdn
item_lo:    .lobytes ITEMS
item_hi:    .hibytes ITEMS
item_key:   .byte CB_N, CB_O, CB_S, CB_D, CB_Q
            .byte CB_B, CB_C, CB_X, CB_V, CB_A
            .byte CB_F, CB_G, CB_R
            .byte K_F2, K_F8, K_F1, K_F7
it_new:     scrcode "New          C=N "
            scrcode " "
it_open:    scrcode "Open...      C=O "
            scrcode " "
it_save:    scrcode "Save...      C=S "
            scrcode " "
it_dir:     scrcode "Directory    C=D "
            scrcode " "
it_quit:    scrcode "Quit         C=Q "
            scrcode " "
it_mark:    scrcode "Mark block   C=B "
            scrcode " "
it_copy:    scrcode "Copy         C=C "
            scrcode " "
it_cut:     scrcode "Cut          C=X "
            scrcode " "
it_paste:   scrcode "Paste        C=V "
            scrcode " "
it_all:     scrcode "Select all   C=A "
            scrcode " "
it_find:    scrcode "Find...      C=F "
            scrcode " "
it_next:    scrcode "Find next    C=G "
            scrcode " "
it_repl:    scrcode "Replace...   C=R "
            scrcode " "
it_top:     scrcode "Start of text  F2"
            scrcode " "
it_end:     scrcode "End of text    F8"
            scrcode " "
it_pgup:    scrcode "Page up        F1"
            scrcode " "
it_pgdn:    scrcode "Page down      F7"
            scrcode " "

; --- blocks ---------------------------------------------------------------------------------
; The block runs from the mark (mark_off, a logical position) to the cursor,
; whichever comes first. Moves keep it; an edit, copy, cut, C= + B and
; run/stop end it. While it is on, the status line says SELECT.

; block_range: blk_lo_l / blk_hi_l = the block, logical. C = 1: no block.
block_range:
        lda mark_on
        beq @none
        jsr cursor_log
        sta tmp2
        stx tmp2+1
        cmp mark_off            ; cursor < mark?
        txa
        sbc mark_off+1
        bcc @cur_first
        lda mark_off            ; mark .. cursor
        sta blk_lo_l
        lda mark_off+1
        sta blk_lo_l+1
        lda tmp2
        sta blk_hi_l
        lda tmp2+1
        sta blk_hi_l+1
        jmp @size
@cur_first:
        lda tmp2                ; cursor .. mark
        sta blk_lo_l
        lda tmp2+1
        sta blk_lo_l+1
        lda mark_off
        sta blk_hi_l
        lda mark_off+1
        sta blk_hi_l+1
@size:  sec                     ; blk_size = hi - lo; 0 is no block
        lda blk_hi_l
        sbc blk_lo_l
        sta blk_size
        lda blk_hi_l+1
        sbc blk_lo_l+1
        sta blk_size+1
        ora blk_size
        beq @none
        clc
        rts
@none:  sec
        rts

; C= + B: selection on, the mark at the cursor; again: selection off.
; (Also off: run/stop, an edit, copy, cut, paste.)
cmd_mark:
        lda #1
        sta dirty
        lda mark_on
        beq @on
        lda #0
        sta mark_on
        rts
@on:    inc mark_on
        jsr cursor_log
        sta mark_off
        stx mark_off+1
        rts

; f3: graphics on / off. With graphics on, C= + a key types the graphic
; character on its key ($A1-$BF): no menu, no C= shortcuts. A selection
; ends (its keys are graphics now).
cmd_gfx:
        lda gfx_on
        eor #1
        sta gfx_on
        lda #0
        sta mark_on
        lda #1
        sta dirty
        rts

; run/stop: no block, or the menu
cmd_stop:
        lda mark_on
        beq @menu
        lda #0
        sta mark_on
        lda #1
        sta dirty
        rts
@menu:  jmp cmd_menu

; C= + A: the whole text
cmd_selall:
        lda #1
        sta mark_on
        lda #0
        sta mark_off
        sta mark_off+1
        jmp cmd_bottom

; clip_block: the block into the clipboard. C = 1 (and a message) if there
; is no block or it is too big. Counts its returns in cr_cnt.
clip_block:
        jsr block_range
        bcc @1
        lda #<m_noblock
        ldy #>m_noblock
        jsr message
        sec
        rts
@1:     lda blk_size            ; size <= CLIP_MAX?
        cmp #<(CLIP_MAX+1)
        lda blk_size+1
        sbc #>(CLIP_MAX+1)
        bcc @2
        lda #<m_big
        ldy #>m_big
        jsr message
        sec
        rts
@2:     lda blk_lo_l
        ldx blk_lo_l+1
        jsr log2phys            ; rp: the first character
        lda #<CLIP
        sta dst
        lda #>CLIP
        sta dst+1
        lda blk_size
        sta count16
        lda blk_size+1
        sta count16+1
        lda #0
        sta cr_cnt
        sta cr_cnt+1
@copy:  ldy #0
        lda (rp),y
        sta (dst),y             ; (a write goes to the RAM under the ROM)
        cmp #CR
        bne @3
        inc cr_cnt
        bne @3
        inc cr_cnt+1
@3:     jsr advance             ; over the gap
        inc dst
        bne @4
        inc dst+1
@4:     lda count16
        bne @5
        dec count16+1
@5:     dec count16
        lda count16
        ora count16+1
        bne @copy
        lda blk_size
        sta clip_len
        lda blk_size+1
        sta clip_len+1
        clc
        rts

; C= + C: copy
cmd_copy:
        jsr clip_block
        bcs @out
        lda #0                  ; copied: the selection is over
        sta mark_on
        lda #<m_copied
        ldy #>m_copied
        jsr msg_bytes
@out:   rts

; C= + X: cut. Copy, then delete: the cursor to the end of the block, and
; the block goes into the gap.
cmd_cut:
        jsr clip_block
        bcs @out
        lda blk_hi_l
        sta tp
        lda blk_hi_l+1
        sta tp+1
        jsr move_gap_to
        sec                     ; gs -= size
        lda gs
        sbc blk_size
        sta gs
        lda gs+1
        sbc blk_size+1
        sta gs+1
        sec                     ; para -= the returns it held
        lda para
        sbc cr_cnt
        sta para
        lda para+1
        sbc cr_cnt+1
        sta para+1
        jsr edited
        lda #<m_cut
        ldy #>m_cut
        jsr msg_bytes
@out:   rts

; C= + V: paste at the cursor
cmd_paste:
        lda clip_len
        ora clip_len+1
        bne @1
        lda #<m_noclip
        ldy #>m_noclip
        jmp message
@1:     sec                     ; room: clip_len <= ge - gs
        lda ge
        sbc gs
        tax
        lda ge+1
        sbc gs+1
        cpx clip_len
        sbc clip_len+1
        bcs @2
        lda #<m_noroom
        ldy #>m_noroom
        jmp message
@2:     lda #<CLIP
        sta rp
        lda #>CLIP
        sta rp+1
        lda clip_len
        sta count16
        lda clip_len+1
        sta count16+1
        sei                     ; the KERNAL ROM off: read the RAM under it
        lda #$35
        sta CPU_PORT
        ldy #0
@copy:  lda (rp),y
        sta (gs),y
        cmp #CR
        bne @3
        inc para
        bne @3
        inc para+1
@3:     inc gs
        bne @4
        inc gs+1
@4:     inc rp
        bne @5
        inc rp+1
@5:     lda count16
        bne @6
        dec count16+1
@6:     dec count16
        lda count16
        ora count16+1
        bne @copy
        lda #$36                ; the ROM back on
        sta CPU_PORT
        cli
        jmp edited

nmi_rti:
        rti

; msg_bytes: the string at A/Y, the block size, " bytes"
msg_bytes:
        pha
        tya
        pha
        jsr msg_clear
        pla
        tay
        pla
        jsr msg_str
        lda blk_size
        sta num
        lda blk_size+1
        sta num+1
        jsr msg_num
        lda #<m_bytes
        ldy #>m_bytes
        jsr msg_str
        jmp keep_msg

; --- search ---------------------------------------------------------------------------------
; Upper and lower case are the same: the letters with SHIFT ($C1-$DA) are
; compared as the ones without ($41-$5A).

; fold: A -> A without SHIFT on letters
fold:
        cmp #$C1
        bcc @1
        cmp #$DB
        bcs @1
        and #$7F
@1:     rts

; C= + F: find, from the cursor
cmd_find:
        jsr ask_find
        bcs @out
        jsr cursor_log
        jmp find_go
@out:   rts

; C= + G: find the next one, after the cursor
cmd_next:
        lda find_len
        beq cmd_find
        jsr cursor_log
        clc
        adc #1
        bcc find_go
        inx
; find_go: search from A/X (wrapping to the start), select what is found
find_go:
        sta s_from
        stx s_from+1
        lda #1
        sta s_wrap
        jsr search
        bcs @no
        jsr select_found
        lda s_wrapped
        beq @out
        lda #<m_fromtop
        ldy #>m_fromtop
        jmp message
@out:   rts
@no:    jsr msg_clear
        lda #<m_notfound
        ldy #>m_notfound
        jsr msg_str
        lda #<find_buf
        ldy #>find_buf
        ldx find_len
        jsr msg_pet
        jmp keep_msg

; ask_find: "Find: " on the status line, starting from the last search.
; C = 1: cancelled.
ask_find:
        lda #<m_find
        ldy #>m_find
ask_find_prompt:
        pha
        tya
        pha
        ldx find_len
        stx elen
        dex
        bmi @2
@1:     lda find_buf,x
        sta ename,x
        dex
        bpl @1
@2:     lda #EDIT_MAX
        sta ask_max
        lda #0
        sta ask_kind
        sta ask_empty
        pla
        tay
        pla
        jsr ask_line
        bcs @out
        ldx elen                ; keep it, and its folded copy
        stx find_len
        dex
@3:     lda ename,x
        sta find_buf,x
        jsr fold
        sta find_fold,x
        dex
        bpl @3
        clc
@out:   rts

; select_found: the cursor on what was found, the block over it
select_found:
        lda found
        sta tp
        lda found+1
        sta tp+1
        jsr move_gap_to
        clc
        lda found
        adc find_len
        sta mark_off
        lda found+1
        adc #0
        sta mark_off+1
        lda #1
        sta mark_on
        sta dirty
        rts

; search: find_fold from logical position s_from up to the end, then (if
; s_wrap) from the start. C = 0: found at logical position found.
search:
        lda #0
        sta s_wrapped
        jsr text_length         ; the last place a match can start:
        sec                     ; s_last = length - find_len
        sbc find_len
        sta s_last
        txa
        sbc #0
        sta s_last+1
        bcc @fail               ; the text is shorter than what we look for
        lda s_from
        ldx s_from+1
        jsr scan
        bcc @out
        lda s_wrap              ; again, from the start
        beq @fail
        lda s_from
        ora s_from+1
        beq @fail
        inc s_wrapped
        lda #0
        tax
        jsr scan
@out:   rts
@fail:  sec
        rts

; scan: from logical position A/X to s_last. C = 0: found.
scan:
        sta found
        stx found+1
        jsr log2phys            ; rp walks the text
        lda find_fold
        sta tmpc
@next:  lda s_last              ; past the last place?
        cmp found
        lda s_last+1
        sbc found+1
        bcc @fail
        ldy #0                  ; the first character first: fast
        lda (rp),y
        jsr fold
        cmp tmpc
        bne @skip
        lda rp                  ; then the others, with qp
        sta qp
        lda rp+1
        sta qp+1
        ldx #0
@cmp:   inx
        cpx find_len
        beq @found
        jsr advance_q
        ldy #0
        lda (qp),y
        jsr fold
        cmp find_fold,x
        beq @cmp
@skip:  jsr advance
        inc found
        bne @next
        inc found+1
        jmp @next
@found: clc
        rts
@fail:  sec
        rts

; advance_q: as advance, for qp
advance_q:
        inc qp
        bne @1
        inc qp+1
@1:     lda qp
        cmp gs
        bne @2
        lda qp+1
        cmp gs+1
        bne @2
        lda ge
        sta qp
        lda ge+1
        sta qp+1
@2:     rts

; C= + R: replace, from the cursor to the end of the text, asking each time
; (Y, N, A for all the others, run/stop to stop)
cmd_replace:
        lda #<m_replace
        ldy #>m_replace
        jsr ask_find_prompt
        bcc @with
        rts
@with:  ldx repl_len            ; then what goes in its place (may be empty)
        stx elen
        dex
        bmi @2
@1:     lda repl_buf,x
        sta ename,x
        dex
        bpl @1
@2:     lda #1
        sta ask_empty
        lda #<m_with
        ldy #>m_with
        jsr ask_line
        bcc @keep
        rts
@keep:  ldx elen
        stx repl_len
        dex
        bmi @4
@3:     lda ename,x
        sta repl_buf,x
        dex
        bpl @3
@4:     lda #0
        sta rcount
        sta rcount+1
        sta r_all
        sta s_wrap
        jsr cursor_log
        sta s_from
        stx s_from+1
@loop:  jsr search
        bcc @hit
        jmp @done
@hit:   jsr select_found
        lda r_all
        bne @do
        jsr refresh             ; show it, and ask
        lda #<m_rq
        ldy #>m_rq
        jsr message
@ask:   jsr wait_key
        cmp #$59                ; y
        beq @do
        cmp #$D9
        beq @do
        cmp #$41                ; a
        beq @all
        cmp #$C1
        beq @all
        cmp #K_STOP
        bne @n
        jmp @done
@n:     cmp #$4E                ; n
        beq @skip
        cmp #$CE
        bne @ask
@skip:  clc                     ; not this one: from the next character
        lda found
        adc #1
        sta s_from
        lda found+1
        adc #0
        sta s_from+1
        jmp @loop
@all:   lda #1
        sta r_all
@do:    sec                     ; room for the new text?
        lda ge
        sbc gs
        sta tmp2
        lda ge+1
        sbc gs+1
        sta tmp2+1
        clc
        lda tmp2
        adc find_len
        sta tmp2
        bcc @5
        inc tmp2+1
@5:     lda tmp2+1
        bne @room
        lda tmp2
        cmp repl_len
        bcs @room
        lda #<m_noroom
        ldy #>m_noroom
        jsr message
        jmp @end
@room:  clc                     ; the found text goes into the gap...
        lda ge
        adc find_len
        sta ge
        bcc @6
        inc ge+1
@6:     lda #0                  ; ... the new one is typed in
        sta tmpc
@ins:   ldx tmpc
        cpx repl_len
        beq @inserted
        lda repl_buf,x
        jsr insert_char         ; (it changes X)
        inc tmpc
        bne @ins
@inserted:
        inc rcount
        bne @7
        inc rcount+1
@7:     clc                     ; on, after the new text
        lda found
        adc repl_len
        sta s_from
        lda found+1
        adc #0
        sta s_from+1
        jmp @loop
@done:  jsr msg_clear
        lda #<m_replaced
        ldy #>m_replaced
        jsr msg_str
        lda rcount
        sta num
        lda rcount+1
        sta num+1
        jsr msg_num
        jsr keep_msg
@end:   lda #0
        sta mark_on
        lda rcount
        ora rcount+1
        beq @out
        lda #1
        sta modified
        sta fixtop
@out:   lda #1
        sta dirty
        rts

; --- messages on the status line ----------------------------------------------------------

; msg_clear: an empty reversed bar, mcol = 1
msg_clear:
        ldx #COLS-1
        lda #' ' | $80
@1:     sta SCREEN,x
        dex
        bpl @1
        lda #1
        sta mcol
        rts

; msg_str: the screen-code string at A/Y (ends with 0) from mcol
msg_str:
        sta mp
        sty mp+1
        ldy #0
@1:     lda (mp),y
        beq @done
        ldx mcol
        cpx #COLS
        bcs @done
        ora #$80
        sta SCREEN,x
        inc mcol
        iny
        bne @1
@done:  rts

; msg_pet: X bytes of PETSCII at A/Y from mcol
msg_pet:
        sta mp
        sty mp+1
        stx count
        ldy #0
@1:     cpy count
        beq @done
        ldx mcol
        cpx #COLS
        bcs @done
        lda (mp),y
        tax
        lda petscr,x
        ora #$80
        ldx mcol
        sta SCREEN,x
        inc mcol
        iny
        bne @1
@done:  rts

; msg_num: num in decimal from mcol
msg_num:
        lda #<SCREEN
        sta dst
        lda #>SCREEN
        sta dst+1
        lda #$80
        sta rev
        ldx mcol
        jsr put_num
        stx mcol
        rts

; message: the string at A/Y as the whole status line; it stays there until
; the next key
message:
        pha
        tya
        pha
        jsr msg_clear
        pla
        tay
        pla
        jsr msg_str
keep_msg:
        lda #1
        sta msg_on
        sta dirty
        rts

; confirm: the question at A/Y, then a key. C = 1 for Y.
confirm:
        pha
        tya
        pha
        jsr msg_clear
        pla
        tay
        pla
        jsr msg_str
        jsr wait_key
        cmp #$59                ; y (PETSCII, unshifted)
        beq @yes
        cmp #$D9                ; Y
        beq @yes
        clc
        rts
@yes:   sec
        rts

; wait_key -> A: the next key
wait_key:
        jsr GETIN
        beq wait_key
        rts

; ask_name: type a file name on the status line, after the prompt at A/Y.
; Starts from name (ename = name). return: C = 0, the name in ename / elen;
; run/stop (or return with no name): C = 1.
ask_name:
        sta prompt
        sty prompt+1
        ldx name_len            ; start from the current name
        stx elen
        dex
        bmi @go
@cp:    lda name,x
        sta ename,x
        dex
        bpl @cp
@go:    ldx #NAME_MAX
        stx ask_max
        ldx #1
        stx ask_kind            ; a file name
        dex
        stx ask_empty           ; not empty
        lda prompt
        ldy prompt+1
; ask_line: type a line on the status line after the prompt at A/Y, starting
; from ename / elen. ask_max: the longest; ask_kind: 1 a file name, 0 any
; text; ask_empty: 1 if an empty line is fine. return: C = 0; run/stop: C = 1.
ask_line:
        sta prompt
        sty prompt+1
@draw:  jsr msg_clear
        lda prompt
        ldy prompt+1
        jsr msg_str
        lda #<ename
        ldy #>ename
        ldx elen
        jsr msg_pet
        ldx mcol                ; the cursor: a hole in the bar
        lda #' '
        sta SCREEN,x
@key:   jsr wait_key
        cmp #CR
        beq @ok
        cmp #K_STOP
        beq @cancel
        cmp #K_DEL
        beq @del
        ldx ask_kind
        beq @text
        jsr name_char           ; allowed in a name?
        bcs @key
        bcc @add
@text:  jsr text_char
        bcs @key
@add:   ldx elen
        cpx ask_max
        bcs @key
        sta ename,x
        inc elen
        bne @draw
@del:   lda elen
        beq @key
        dec elen
        jmp @draw
@ok:    lda elen
        ora ask_empty
        beq @key                ; nothing typed yet: keep asking
        clc
        rts
@cancel:
        lda #1
        sta dirty
        sec
        rts

; name_char: C = 0 if A may go into a file name: letters, digits, signs;
; not , : * ? = " (they mean something to the drive)
name_char:
        cmp #$C1                ; SHIFT + letter
        bcc @1
        cmp #$DB
        bcc @ok
        bcs @no
@1:     cmp #$20
        bcc @no
        cmp #$60
        bcs @no
        ldx #5
@2:     cmp bad_chars,x
        beq @no
        dex
        bpl @2
@ok:    clc
        rts
@no:    sec
        rts

bad_chars: .byte $2C, $3A, $2A, $3F, $3D, $22     ; , : * ? = "

; text_char: C = 0 if A can be typed in a search: what can be typed in the text
text_char:
        cmp #$20
        bcc @no
        cmp #$80
        bcc @ok
        cmp #$C0
        bcc @no
@ok:    clc
        rts
@no:    sec
        rts

; --- the disk ----------------------------------------------------------------------------

; set_fname: fname = the bytes at A/Y (X of them) + ename
; (or, with C = 1, ename + the bytes)
fname_pre:
        jsr fname_bytes
        jmp fname_name
fname_post:
        pha
        tya
        pha
        txa
        pha
        lda #0
        sta fname_len
        jsr fname_name
        pla
        tax
        pla
        tay
        pla
        jmp fname_add
fname_bytes:
        pha
        lda #0
        sta fname_len
        pla
fname_add:                      ; append X bytes from A/Y
        sta mp
        sty mp+1
        stx count
        ldy #0
@1:     cpy count
        beq @done
        lda (mp),y
        ldx fname_len
        sta fname,x
        inc fname_len
        iny
        bne @1
@done:  rts
fname_name:                     ; append ename
        lda #<ename
        ldy #>ename
        ldx elen
        jmp fname_add

; open_cmd: open the command channel (15) with fname as its command.
; C = 1 if the drive does not answer.
open_cmd:
        lda #LF_CMD
        ldx #DEVICE
        ldy #15
        jsr SETLFS
        lda fname_len
        ldx #<fname
        ldy #>fname
        jsr SETNAM
        jsr OPEN
        bcs @no
        lda STATUS
        bmi @no                 ; bit 7: device not present
        clc
        rts
@no:    lda #LF_CMD
        jsr CLOSE
        sec
        rts

; open_file: open fname as file 2 with secondary address Y.
; C = 1 if the drive does not answer.
open_file:
        lda #LF_FILE
        ldx #DEVICE
        jsr SETLFS
        lda fname_len
        ldx #<fname
        ldy #>fname
        jsr SETNAM
        jsr OPEN
        bcs @no
        lda STATUS
        bmi @no
        clc
        rts
@no:    lda #LF_FILE
        jsr CLOSE
        sec
        rts

; read_err: the drive's message into errbuf ("62, FILE NOT FOUND,00,00").
; Returns A = its number; C = 1 if it is an error (20 or more) or the drive
; does not answer (then A = $FF).
read_err:
        ldx #LF_CMD
        jsr CHKIN
        bcs @none
        lda #0                  ; STATUS may still say "end of file" from
        sta STATUS              ; the last read: start clean
        ldx #0
@1:     jsr CHRIN
        cmp #CR
        beq @end
        sta errbuf,x
        inx
        lda STATUS
        bne @end
        cpx #38
        bcc @1
@end:   stx err_len
        jsr CLRCHN
        lda err_len
        cmp #2
        bcc @none
        lda errbuf              ; two digits -> a number
        and #$0F
        asl
        sta tmp
        asl
        asl
        clc
        adc tmp                 ; tens * 10
        sta tmp
        lda errbuf+1
        and #$0F
        clc
        adc tmp
        cmp #20
        rts                     ; C = 1 if >= 20
@none:  jsr CLRCHN
        lda #$FF
        sec
        rts

; close_all: the text file and the command channel
close_all:
        jsr CLRCHN
        lda #LF_FILE
        jsr CLOSE
        lda #LF_CMD
        jmp CLOSE

; show_err: "Disk: <the drive's message>", or "Drive 8 is not answering"
show_err:
        cmp #20                 ; a KERNAL error (1-9) or $FF: no answer
        bcc not_answering
        cmp #$FF
        beq not_answering
        jsr msg_clear
        lda #<m_disk
        ldy #>m_disk
        jsr msg_str
        lda #<errbuf
        ldy #>errbuf
        ldx err_len
        jsr msg_pet
        jmp keep_msg
not_answering:
        lda #<m_noans
        ldy #>m_noans
        jmp message

; msg_working: "Saving name..." / "Loading name..." while the drive works
msg_working:
        pha
        tya
        pha
        jsr msg_clear
        pla
        tay
        pla
        jsr msg_str
        lda #<ename
        ldy #>ename
        ldx elen
        jsr msg_pet
        lda #<m_dots
        ldy #>m_dots
        jmp msg_str

; --- save (C= + S) ---------------------------------------------------------------------------
; Scratch the old file, then write the new one. (Not "@0:", the replace
; command, which has a bug on some 1541s.)

cmd_save:
        lda #<m_save
        ldy #>m_save
        jsr ask_name
        bcc @go
        rts
@go:    lda #<m_saving
        ldy #>m_saving
        jsr msg_working
        lda #<scratch_cmd       ; "s0:name" on the command channel
        ldy #>scratch_cmd
        ldx #3
        jsr fname_pre
        jsr open_cmd
        bcc @1
        jmp not_answering
@1:     jsr read_err            ; "01, files scratched" (or 62 if new: fine)
        bcc @open
        cmp #62
        beq @open
        pha
        jsr close_all
        pla
        jmp show_err
@open:  lda #<write_seq         ; "name,s,w"
        ldy #>write_seq
        ldx #4
        jsr fname_post
        ldy #2
        jsr open_file
        bcc :+
        jmp @fail
:
        jsr read_err
        bcc :+
        jmp @fail
:
        ldx #LF_FILE
        jsr CHKOUT
        bcs @fail
        lda #<BUFBEG            ; the text before the gap...
        sta rp
        lda #>BUFBEG
        sta rp+1
@w1:    lda rp
        cmp gs
        bne @put1
        lda rp+1
        cmp gs+1
        beq @after
@put1:  ldy #0
        lda (rp),y
        jsr CHROUT
        inc rp
        bne @w1
        inc rp+1
        bne @w1
@after: lda ge                  ; ... and after it
        sta rp
        lda ge+1
        sta rp+1
@w2:    lda rp+1
        cmp #>BUF_END
        beq @wrote
        ldy #0
        lda (rp),y
        jsr CHROUT
        inc rp
        bne @w2
        inc rp+1
        bne @w2
@wrote: jsr CLRCHN
        lda #LF_FILE
        jsr CLOSE
        jsr read_err
        bcs @fail
        lda #LF_CMD
        jsr CLOSE
        jsr take_name           ; saved: this is the text's name now
        lda #0
        sta modified
        jsr msg_clear
        lda #<m_saved
        ldy #>m_saved
        jsr msg_str
        jsr text_length
        sta num
        stx num+1
        jsr msg_num
        lda #<m_bytes
        ldy #>m_bytes
        jsr msg_str
        jmp keep_msg
@fail:  pha
        jsr close_all
        pla
        jmp show_err

; take_name: name = ename
take_name:
        ldx elen
        stx name_len
        dex
        bmi @done
@1:     lda ename,x
        sta name,x
        dex
        bpl @1
@done:  rts

; --- open (C= + O) ---------------------------------------------------------------------------
; The text in memory is replaced only once the drive says the file is there.

cmd_load:
        lda modified
        beq @ask
        lda #<m_lose_load
        ldy #>m_lose_load
        jsr confirm
        bcs @ask
        lda #1
        sta dirty
        rts
@ask:   lda #$53                ; a typed name: SEQ first
        sta open_type
        jsr file_list           ; the texts on the disk, to choose from
        bcs @out                ; (no drive: it said so)
        jsr choose_file
        bcs @back               ; run/stop
        bne @go                 ; a file was chosen
        lda #<m_load            ; "type a name"
        ldy #>m_load
        jsr ask_name
        bcc @go
@back:  lda #1
        sta dirty
@out:   rts
@go:    lda #<m_loading
        ldy #>m_loading
        jsr msg_working
        lda #0                  ; the command channel, no command
        sta fname_len
        jsr open_cmd
        bcc @1
        jmp not_answering
@1:     ldx #3                  ; "name,s,r" or "name,p,r"
@rm:    lda read_seq,x
        sta read_mode,x
        dex
        bpl @rm
        lda open_type
        sta read_mode+1
        lda #<read_mode
        ldy #>read_mode
        ldx #4
        jsr fname_post
        ldy #2
        jsr open_file
        bcc :+
        jmp @fail
:
        jsr read_err            ; 62, file not found...
        bcc @found
        cmp #64                 ; 64, file type mismatch: a PRG file, typed as
        bne @err                ; a name; once more as a PRG
        lda open_type
        cmp #$50
        beq @err
        lda #LF_FILE
        jsr CLOSE
        lda #$50                ; p
        sta open_type
        jmp @1
@err:   jmp @fail
@found:
        ldx #LF_FILE
        jsr CHKIN
        bcc :+
        jmp @fail
:
        jsr clear_text          ; now the old text goes
        lda #0
        sta mark_on
        lda #0
        sta truncated
        sta STATUS
@read:  lda gs+1                ; the buffer is full
        cmp #>BUF_END
        beq @full
        jsr CHRIN
        ldy #0
        sta (gs),y
        inc gs
        bne @2
        inc gs+1
@2:     cmp #CR
        bne @3
        inc para
        bne @3
        inc para+1
@3:     lda STATUS              ; end of file (or a read error: the drive's
        beq @read               ; message will tell)
        jmp @eof
@full:  lda #1
        sta truncated
@eof:   jsr CLRCHN
        lda #LF_FILE
        jsr CLOSE
        jsr read_err
        php
        pha
        lda #LF_CMD
        jsr CLOSE
        pla
        plp
@after: php                     ; C = 1: an error to show
        pha
        lda #0                  ; the cursor at the start
        sta tp
        sta tp+1
        jsr move_gap_to
        lda #0
        sta top_off
        sta top_off+1
        sta modified
        jsr take_name
        pla
        plp
        bcc @ok
        jmp show_err
@ok:    jsr msg_clear
        lda truncated
        beq @all
        lda #<m_toolong
        ldy #>m_toolong
        jsr msg_str
        jmp @n
@all:   lda #<m_loaded
        ldy #>m_loaded
        jsr msg_str
@n:     jsr text_length
        sta num
        stx num+1
        jsr msg_num
        lda #<m_bytes
        ldy #>m_bytes
        jsr msg_str
        jmp keep_msg
@fail:  pha
        jsr close_all
        pla
        jmp show_err

; --- the file browser (open) ------------------------------------------------------------------
; The directory is read into the gap, which is free memory: one entry of
; ENTRY_SIZE bytes per SEQ or PRG file (the name's length, the name, the
; blocks, the type),
; as many as fit (at most 255). The list shows them with "(type a name)"
; first; up / down choose, return opens, run/stop goes back.

ENTRY_SIZE = 20                 ; 1 length + 16 name + 2 blocks + 1 type
ENTRY_TYPE = 19                 ; s or p (PETSCII)
LIST_ROWS  = TEXT_ROWS

; file_list: the SEQ files of the disk -> list_n entries from list_base.
; C = 1 if the drive does not answer (the message is on the status line).
file_list:
        lda gs                  ; the list goes in the gap
        sta list_base
        lda gs+1
        sta list_base+1
        sec                     ; how many fit: (ge - gs) / ENTRY_SIZE, max 255
        lda ge
        sbc gs
        sta tmp2
        lda ge+1
        sbc gs+1
        sta tmp2+1
        lda #0
        sta list_cap
        sta list_n
@cap:   lda tmp2
        sec
        sbc #ENTRY_SIZE
        tax
        lda tmp2+1
        sbc #0
        bcc @capped
        stx tmp2
        sta tmp2+1
        inc list_cap
        lda list_cap
        cmp #255
        bne @cap
@capped:
        lda #<dollar            ; LOAD"$": the directory, as a program
        ldy #>dollar
        ldx #1
        jsr fname_bytes
        ldy #0
        jsr open_file
        bcc @1
        jsr not_answering
        sec
        rts
@1:     ldx #LF_FILE
        jsr CHKIN
        bcc @2
        jsr close_all
        jsr not_answering
        sec
        rts
@2:     lda list_base         ; mp: where the next entry goes (fname_bytes
        sta mp                  ; used it)
        lda list_base+1
        sta mp+1
        lda #0
        sta STATUS
        jsr CHRIN               ; the load address
        jsr CHRIN
        jsr dir_line            ; the header (the disk's name): skipped
        bcs @end
@line:  jsr dir_line
        bcs @end
        jsr seq_entry           ; a SEQ file? into the list
        jmp @line
@end:   jsr CLRCHN
        lda #LF_FILE
        jsr CLOSE
        clc
        rts

; dir_line: one line of the directory into errbuf (err_len bytes), the
; blocks into num. C = 1 at the end.
dir_line:
        jsr CHRIN               ; the link: 0 0 = the end
        sta tmp
        jsr CHRIN
        ora tmp
        beq @end
        lda STATUS
        bne @end
        jsr CHRIN
        sta num
        jsr CHRIN
        sta num+1
        ldx #0
@ch:    stx err_len
        jsr CHRIN
        ldx err_len
        cmp #0
        beq @done
        ldy STATUS
        bne @end
        cpx #38
        bcs @ch                 ; too long: the rest is dropped
        sta errbuf,x
        inx
        bne @ch
@done:  clc
        rts
@end:   sec
        rts

; seq_entry: if the line in errbuf is a SEQ or a PRG file ( 12  "NAME"  SEQ ),
; its name, blocks and type (s or p) become the next entry at mp (while there
; is room). PRG too: the Kung Fu Flash and an SD2IEC call PRG a file that came
; from an SD card without a type, as Word64's texts do once saved there.
seq_entry:
        lda list_n
        cmp list_cap
        bcc @room
@none:  rts                     ; the list is full (or not a file)
@room:  ldx #0                  ; the first quote
@q1:    cpx err_len
        bcs @none
        lda errbuf,x
        inx
        cmp #$22
        bne @q1
        stx tmp_row             ; the name starts here...
@q2:    cpx err_len
        bcs @none
        lda errbuf,x
        cmp #$22
        beq @q3
        inx
        bne @q2
@q3:    txa                     ; ... and is this long
        sec
        sbc tmp_row
        beq @no                 ; (an empty name)
        cmp #NAME_MAX+1
        bcs @no
        sta count
        inx
@sp:    cpx err_len             ; the type, after the spaces
        bcs @no
        lda errbuf,x
        cmp #' '
        bne @type
        inx
        bne @sp
@type:  lda errbuf,x            ; "SEQ" or "PRG" (a splat file, "*SEQ", is not)
        sta tmp
        cmp #$53
        bne @prg
        lda errbuf+1,x
        cmp #$45
        bne @no2
        lda errbuf+2,x
        cmp #$51
        bne @no2
        beq @ok
@no2:   rts
@prg:   cmp #$50
        bne @no2
        lda errbuf+1,x
        cmp #$52
        bne @no2
        lda errbuf+2,x
        cmp #$47
        bne @no2
@ok:    ldy #ENTRY_TYPE         ; the entry: type, length, name, blocks
        lda tmp
        sta (mp),y
        ldy #0
        lda count
        sta (mp),y
        ldx tmp_row
@cp:    iny
        lda errbuf,x
        sta (mp),y
        inx
        cpy count
        bne @cp
        ldy #NAME_MAX+1
        lda num
        sta (mp),y
        iny
        lda num+1
        sta (mp),y
        clc
        lda mp
        adc #ENTRY_SIZE
        sta mp
        bcc @n
        inc mp+1
@n:     inc list_n
@no:    rts

; entry_addr: mp = the address of entry A (0 = the first file)
entry_addr:
        sta mp
        lda #0
        sta mp+1
        asl mp                  ; * 4
        rol mp+1
        asl mp
        rol mp+1
        lda mp                  ; tmp2 = * 4
        sta tmp2
        lda mp+1
        sta tmp2+1
        asl mp                  ; * 16
        rol mp+1
        asl mp
        rol mp+1
        clc                     ; * 20 + list_base
        lda mp
        adc tmp2
        sta mp
        lda mp+1
        adc tmp2+1
        sta mp+1
        clc
        lda mp
        adc list_base
        sta mp
        lda mp+1
        adc list_base+1
        sta mp+1
        rts

; choose_file: the list on the screen. Item 0 is "(type a name)", item k
; the file k - 1. C = 1: run/stop. Else Z = 1 for "(type a name)", Z = 0 for
; a file, its name in ename / elen.
choose_file:
        lda #0
        sta list_sel
        sta list_top
@draw:  jsr draw_list
@key:   jsr wait_key
        cmp #K_DOWN
        beq @down
        cmp #K_UP
        beq @up
        cmp #K_STOP
        beq @stop
        cmp #CR
        bne @key
        jsr init_colors         ; return: the list goes
        lda #1
        sta dirty
        lda list_sel
        beq @typed              ; Z = 1: type a name
        sec
        sbc #1
        jsr entry_addr
        ldy #ENTRY_TYPE         ; open it with its type
        lda (mp),y
        sta open_type
        ldy #0
        lda (mp),y
        sta elen
        tax
@cp:    lda (mp),y              ; (y = 1..len -> ename 0..len-1)
        iny
        lda (mp),y
        sta ename-1,y
        dex
        bne @cp
        lda #1                  ; Z = 0
@typed: clc
        rts
@stop:  jsr init_colors
        lda #1
        sta dirty
        sec
        rts
@down:  lda list_sel
        cmp list_n              ; the last item is list_n
        bcs @key
        inc list_sel
        lda list_sel            ; below the screen: scroll
        sec
        sbc list_top
        cmp #LIST_ROWS
        bcc @draw
        inc list_top
        jmp @draw
@up:    lda list_sel
        beq @key
        dec list_sel
        lda list_sel
        cmp list_top
        bcs @draw
        dec list_top
        jmp @draw

; draw_list: the status line, and the items from list_top
draw_list:
        ldx #COLS-1
@bar:   lda open_bar,x
        ora #$80
        sta SCREEN,x
        dex
        bpl @bar
        lda #0
        sta row
@row:   ldx row                 ; dst / qp: the screen row and its colours
        inx
        lda scr_lo,x
        sta dst
        sta qp
        lda scr_hi,x
        sta dst+1
        clc
        adc #>(COLORRAM - SCREEN)
        sta qp+1
        lda #' '                ; an empty row first
        ldy #COLS-1
@clr:   sta (dst),y
        dey
        bpl @clr
        lda row                 ; the item on this row
        clc
        adc list_top
        sta tmpc
        lda list_n
        cmp tmpc
        bcs @item
        jmp @color              ; past the last one: empty
@item:  lda tmpc
        bne @file
        ldy #0                  ; item 0
@t:     lda m_typename,y
        beq @color
        iny
        sta (dst),y
        bne @t
@file:  sec
        sbc #1
        jsr entry_addr
        ldy #0
        lda (mp),y
        sta count
@n:     iny                     ; the name from column 1
        lda (mp),y
        tax
        lda petscr,x
        sta (dst),y
        cpy count
        bne @n
        ldy #NAME_MAX+1         ; its blocks at column 20
        lda (mp),y
        sta num
        iny
        lda (mp),y
        sta num+1
        lda #0
        sta rev
        ldx #20
        jsr put_num
        ldy #ENTRY_TYPE         ; and its type at column 26: seq / prg
        lda (mp),y
        ldx #0
        cmp #$53
        beq @ty
        ldx #3
@ty:    ldy #26
@tc:    lda type_names,x
        sta (dst),y
        inx
        iny
        cpy #29
        bne @tc
@color: lda tmpc                ; the chosen one: reversed, yellow
        cmp list_sel
        bne @plain
        ldy #COLS-1
@r1:    lda (dst),y
        ora #$80
        sta (dst),y
        lda #COL_CHOSEN
        sta (qp),y
        dey
        bpl @r1
        bmi @next
@plain: ldy #COLS-1
        lda #COL_TEXT
@r2:    sta (qp),y
        dey
        bpl @r2
@next:  inc row
        lda row
        cmp #LIST_ROWS
        beq @done
        jmp @row
@done:  rts

open_bar:   scrcode " Open a text  RETURN open  RUN/STOP back"
type_names: scrcode "seqprg"
m_typename: scrcode " (type a name)"
            .byte 0

; clear_text: an empty buffer, cursor at the start
clear_text:
        lda #<BUFBEG
        sta gs
        lda #>BUFBEG
        sta gs+1
        lda #<BUF_END
        sta ge
        lda #>BUF_END
        sta ge+1
        lda #0
        sta para
        sta para+1
        sta top_off
        sta top_off+1
        sta fixtop
        sta vertical
        lda #1
        sta dirty
        rts

; --- new (C= + N) ----------------------------------------------------------------------------

cmd_new:
        lda modified
        beq @go
        lda #<m_lose_new
        ldy #>m_lose_new
        jsr confirm
        bcs @go
        lda #1
        sta dirty
        rts
@go:    jsr clear_text
        lda #0
        sta name_len
        sta modified
        sta mark_on
        rts

; --- directory (C= + D) ----------------------------------------------------------------------
; LOAD"$",8 sends the directory as a BASIC program: a load address, then for
; each line a link (2 bytes, 0 0 at the end), the blocks (2 bytes) and the
; text up to a 0. Shown over the text, a page at a time.

cmd_dir:
        lda #<dollar
        ldy #>dollar
        ldx #1
        jsr fname_bytes
        ldy #0                  ; secondary address 0: as a program
        jsr open_file
        bcc @1
        jmp not_answering
@1:     ldx #LF_FILE
        jsr CHKIN
        bcc @2
        jsr close_all
        jmp not_answering
@2:     lda #0
        sta STATUS
        jsr CHRIN               ; the load address
        jsr CHRIN
        jsr dir_page
@line:  jsr CHRIN               ; the link: 0 0 = the end
        sta tmp
        jsr CHRIN
        ora tmp
        beq @end
        lda STATUS
        bne @end
        jsr CHRIN               ; blocks
        sta num
        jsr CHRIN
        sta num+1
        lda #0
        sta rev
        ldx #0
        jsr put_num
        inx                     ; a space
@ch:    stx mcol
        jsr CHRIN
        tay
        beq @eol
        ldx STATUS
        bne @end
        ldx mcol
        cpy #$20                ; no control codes (the header is reversed)
        bcc @ch
        cpy #$80
        bcc @show
        cpy #$A0
        bcc @ch
@show:  lda petscr,y
        cpx #COLS
        bcs @skip
        stx tmp
        ldy tmp
        sta (dst),y
@skip:  inx
        jmp @ch
@eol:   jsr dir_next_row
        bcc @line
        jsr CLRCHN              ; run/stop: back to the text at once
        lda #LF_FILE
        jsr CLOSE
        jmp @back
@end:   jsr CLRCHN
        lda #LF_FILE
        jsr CLOSE
        jsr msg_clear           ; the end: how big is the text
        lda #<m_text
        ldy #>m_text
        jsr msg_str
        jsr text_length
        sta num
        stx num+1
        jsr msg_num
        lda #<m_free
        ldy #>m_free
        jsr msg_str
        sec
        lda ge
        sbc gs
        sta num
        lda ge+1
        sbc gs+1
        sta num+1
        jsr msg_num
        lda #<m_anykey
        ldy #>m_anykey
        jsr msg_str
        jsr wait_key
@back:  lda #0
        sta msg_on
        lda #1
        sta dirty
        rts

; dir_page: clear the text rows, dst = the first one
dir_page:
        ldx #0
        lda #' '
@1:     sta SCREEN+COLS,x
        sta SCREEN+COLS+$100,x
        sta SCREEN+COLS+$200,x
        sta SCREEN+$2E8,x
        inx
        bne @1
        lda #<(SCREEN+COLS)
        sta dst
        lda #>(SCREEN+COLS)
        sta dst+1
        lda #0
        sta dir_row
        rts

; dir_next_row: dst to the next row; after 24 rows, wait for a key and start
; a new page. C = 1 if run/stop was pressed.
dir_next_row:
        clc
        lda dst
        adc #COLS
        sta dst
        bcc @1
        inc dst+1
@1:     inc dir_row
        lda dir_row
        cmp #TEXT_ROWS
        bcc @ok
        lda #<m_more
        ldy #>m_more
        jsr message
        jsr wait_key
        cmp #K_STOP
        beq @stop
        jsr dir_page
@ok:    clc
        rts
@stop:  sec
        rts

; the bytes for the drive (PETSCII)
scratch_cmd: .byte $53, $30, $3A         ; s0:
write_seq:   .byte $2C, $53, $2C, $57    ; ,s,w
read_seq:    .byte $2C, $53, $2C, $52    ; ,s,r
dollar:      .byte $24                   ; $

; the messages (screen codes, 0 at the end)
m_load:      scrcode "Open: "
             .byte 0
m_save:      scrcode "Save: "
             .byte 0
m_loading:   scrcode "Loading "
             .byte 0
m_saving:    scrcode "Saving "
             .byte 0
m_dots:      scrcode "..."
             .byte 0
m_saved:     scrcode "Saved "
             .byte 0
m_loaded:    scrcode "Loaded "
             .byte 0
m_toolong:   scrcode "Too long! Loaded the first "
             .byte 0
m_bytes:     scrcode " bytes"
             .byte 0
m_disk:      scrcode "Disk: "
             .byte 0
m_noans:     scrcode "Drive 8 is not answering"
             .byte 0
m_more:      scrcode "More: any key (run/stop: stop)"
             .byte 0
m_text:      scrcode "Text "
             .byte 0
m_free:      scrcode " bytes, free "
             .byte 0
m_anykey:    scrcode ". Any key"
             .byte 0
m_quit:      scrcode "Text not saved. Quit anyway? (Y/N)"
             .byte 0
m_lose_load: scrcode "Text not saved. Open anyway? (Y/N)"
             .byte 0
m_lose_new:  scrcode "Text not saved. Clear it? (Y/N)"
             .byte 0
m_noblock:   scrcode "No block: mark one with C=B"
             .byte 0
m_big:       scrcode "Block too big (8000 bytes at most)"
             .byte 0
m_copied:    scrcode "Copied "
             .byte 0
m_cut:       scrcode "Cut "
             .byte 0
m_noclip:    scrcode "Nothing to paste"
             .byte 0
m_noroom:    scrcode "Not enough room"
             .byte 0
m_find:      scrcode "Find: "
             .byte 0
m_replace:   scrcode "Replace: "
             .byte 0
m_with:      scrcode "With: "
             .byte 0
m_notfound:  scrcode "Not found: "
             .byte 0
m_fromtop:   scrcode "Found, from the top"
             .byte 0
m_rq:        scrcode "Replace? Y/N, A: all, RUN/STOP: stop"
             .byte 0
m_replaced:  scrcode "Replaced "
             .byte 0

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
modified:   .res 1              ; the text changed since it was loaded or saved
msg_on:     .res 1              ; a message is on the status line
mcol:       .res 1              ; messages: the next column
rev:        .res 1              ; put_num: $80 reversed, 0 normal
name:       .res NAME_MAX       ; the text's file name (PETSCII)
name_len:   .res 1
ename:      .res EDIT_MAX       ; the line being typed (a name, a search)
elen:       .res 1
fname:      .res NAME_MAX+4     ; what goes to SETNAM: "s0:" + name, name + ",s,w"...
fname_len:  .res 1
errbuf:     .res 40             ; the drive's last message
err_len:    .res 1
truncated:  .res 1              ; load: the file did not fit
dir_row:    .res 1
cbm_down:   .res 1              ; C= is held (as last seen)
cbm_spoil:  .res 1              ; a key came while C= was held: not a tap
menu_cur:   .res 1              ; the open menu
menu_item:  .res 1              ; its chosen item
ask_max:    .res 1              ; ask_line: the longest line
ask_kind:   .res 1              ; ... 1 a file name, 0 text
ask_empty:  .res 1              ; ... 1 an empty line is fine
mark_on:    .res 1              ; a block is marked
mark_off:   .res 2              ; ... from here (logical) to the cursor
blk_act:    .res 1              ; layout: a block to show
blk_lo:     .res 2              ; ... physical, from
blk_hi:     .res 2              ; ... up to (not included)
blk_lo_l:   .res 2              ; the block, logical
blk_hi_l:   .res 2
blk_size:   .res 2
clip_len:   .res 2              ; bytes in the clipboard
cr_cnt:     .res 2
count16:    .res 2
tmp2:       .res 2
tmpc:       .res 1
find_buf:   .res EDIT_MAX       ; what to find, as typed
find_fold:  .res EDIT_MAX       ; ... without SHIFT on letters
find_len:   .res 1
repl_buf:   .res EDIT_MAX       ; what goes in its place
repl_len:   .res 1
found:      .res 2              ; where it was found (logical)
s_from:     .res 2
s_last:     .res 2
s_wrap:     .res 1
s_wrapped:  .res 1
rcount:     .res 2
r_all:      .res 1
prompt:     .res 2
list_base:  .res 2              ; the file browser: where the list is (in the gap)
list_cap:   .res 1              ; ... how many entries fit
list_n:     .res 1              ; ... how many files
list_sel:   .res 1              ; ... the chosen item (0: type a name)
list_top:   .res 1              ; ... the item on the first row
gfx_on:     .res 1              ; f3: C= + a key types graphics
open_type:  .res 1              ; open: s or p, the type of the file to read
read_mode:  .res 4              ; ... ",s,r" or ",p,r"
; the text starts here (BUFBEG) and goes up to $CFFF
