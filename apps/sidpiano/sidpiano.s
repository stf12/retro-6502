; ---------------------------------------------------------------------------
; sidpiano.s - a live SID piano for the Commodore 64 (PAL)
;
; The C64 keyboard is read straight from the CIA1 key matrix, so several keys
; can be down at once (chords) and a key release is seen immediately. This is
; impossible through the KERNAL (GETIN), which only reports key presses.
;
; Keys
;   lower row   z s x d c v g b h n j m ,      one octave + 1 note
;               (s d g h j are the black keys)
;   upper row   q 2 w 3 e r 5 t 6 y 7 u i      the octave above
;   f1 f3 f5 f7       waveform: triangle, sawtooth, pulse, noise
;   + -               octave up / down
;   cursor up/down    select a parameter     (with SHIFT: the other way)
;   cursor left/right change its value       (with SHIFT: the other way)
;   return            switch between the piano and the tracker screen
;   run/stop          back to BASIC
;
; Up to three notes sound at once, one per SID voice. A note is played with an
; instrument: waveform, ADSR and pulse width, 8 of them, edited on the piano
; screen. The filter is the same for every voice.
;
; The tracker screen plays a pattern of 16 to 64 rows by 3 voices (one voice per
; column), 6 frames per row to start with.  The pattern in RAM starts as a copy of the one in
; the data (pattern_init) and is edited with the keyboard.
;   space             play / stop
;   cursor keys       move the cursor in the pattern (with SHIFT: up / left)
;   piano keys        write that note at the cursor and go down one row
;   =                 write a note off     del  clear the cell
;   + -               octave of the notes written
;   ctrl + 1-8        the instrument used for the notes written (also on the piano)
;   f1 f3             faster / slower (frames per row, 1-16)
;   f5 f7             shorter / longer pattern (16, 32, 48 or 64 rows)
;
; Structure
;   - A raster IRQ at line 250 (once per PAL frame, 50 Hz) replaces the KERNAL
;     IRQ: it scans the keyboard, handles the controls and drives the SID. On
;     the tracker screen it also steps the sequencer, one row every `speed`
;     frames.
;   - The main loop only redraws the current screen when something has changed.
;
; Build: make sidpiano  ->  build/sidpiano.prg   (then RUN in BASIC)
; ---------------------------------------------------------------------------

        .setcpu "6502"
        .macpack cbm            ; scrcode: ASCII -> screen codes
                                ; (write text in lowercase: the standard
                                ; charset shows it as UPPERCASE)

; --- hardware ---------------------------------------------------------------

SCREEN  = $0400
COLORRAM = $D800

SID     = $D400                 ; voice v at SID + 7*v:
                                ;   +0/+1 frequency, +2/+3 pulse width,
                                ;   +4 control, +5 attack/decay, +6 sustain/release
SID_FCLO = $D415                ; filter cutoff, low 3 bits
SID_FCHI = $D416                ; filter cutoff, high 8 bits
SID_RES  = $D417                ; resonance (high nibble), voice routing
SID_MODE = $D418                ; filter mode (bits 4-6), volume (low nibble)

VIC_CTRL1 = $D011               ; bit 7 = raster line bit 8
VIC_RASTER = $D012
VIC_IRQFLAG = $D019
VIC_IRQMASK = $D01A
VIC_BORDER = $D020
VIC_BACKGROUND = $D021

CIA1_PRA = $DC00                ; keyboard matrix: column select (active low)
CIA1_PRB = $DC01                ; keyboard matrix: rows (0 = key down)
CIA1_DDRA = $DC02
CIA1_DDRB = $DC03
CIA1_ICR  = $DC0D

IRQ_VECTOR = $0314              ; KERNAL IRQ vector (RAM)
IRQ_EXIT   = $EA81              ; KERNAL: pull Y, X, A and RTI
K_CLRSCR   = $E544              ; KERNAL: clear the screen
K_IOINIT   = $FF84
K_RESTOR   = $FF8A
K_CINT     = $FF81

; Free zero page locations for the screen pointers
dst     = $FB
src     = $FD
cdst    = $F9                   ; colour RAM pointer (the RS232 buffers are unused)
pp      = $F7                   ; a pattern row, for the IRQ ...
dpp     = $F5                   ; ... and for the drawing (see "Used by the drawing")

; --- parameters (the editable patch) ------------------------------------------

P_INST  = 0                     ; the instrument being edited, 0-7 (shown 1-8)
; the six parameters of an instrument, in this order (they are copied as a block)
P_WAVE  = 1                     ; 0 tri, 1 saw, 2 pulse, 3 noise
P_ATK   = 2
P_DEC   = 3
P_SUS   = 4
P_REL   = 5
P_PW    = 6                     ; pulse width, 8 = 50 %
P_FMODE = 7                     ; 0 off, 1 low pass, 2 band pass, 3 high pass
P_CUT   = 8
P_RES   = 9
P_OCT   = 10                    ; octave of the lower key row, 0-5
NPARAMS = 11
NINST   = 8                     ; instruments
INST_SIZE = 6                   ; bytes of an instrument: P_WAVE to P_PW

NKEYS   = 26                    ; piano keys: 13 + 13
NSEMI   = 25                    ; distinct notes: two octaves and the top C
FIRST_ROW = 3                   ; screen row of the first parameter
VOICE_ROW = 16                  ; screen row of voice 1

; The drawn keyboard: 4 rows high, its top-left cell at row KROW, column KX0.
KROW    = 19
KX0     = 5
KEY_ON  = 7                     ; colour of a key that sounds: yellow

; The tracker screen
PAGE_ROWS = 16                  ; rows on the screen: a page of the pattern
MAX_PAGES = 4
MAX_ROWS = PAGE_ROWS*MAX_PAGES
MAX_SPEED = 16                  ; frames per row, at most
TROW0   = 3                     ; screen row of the first pattern row
C_TEXT  = 13                    ; light green
C_HELP  = 12                    ; grey: the help lines recede

; --- code ---------------------------------------------------------------------

        .segment "CODE"

; BASIC's SYS jumps here: this must stay the first code of the program.
start:
        ; silence the SID
        ldx #$18
        lda #0
@sid:   sta SID,x
        dex
        bpl @sid

        ; clear the program state
        ldx #7
        lda #0
@keys:  sta keys,x
        sta prev,x
        dex
        bpl @keys
        sta quit
        sta sel
        sta nextvoice
        sta patchdirty
        sta screen              ; piano screen first
        sta playing
        sta tick
        sta prow
        sta redraw
        sta crow
        sta cvoice
        sta inst_cur            ; instrument 1
        lda #$FF
        sta audkey
        lda #6
        sta speed               ; frames per pattern row
        lda #1
        sta npages              ; one page of 16 rows
        lda #PAGE_ROWS
        sta plen
        lda #0                  ; an empty pattern ...
        tax
@c1:    sta pat,x
        inx
        bne @c1
        ldx #MAX_ROWS*6-256-1
@c2:    sta pat+256,x
        dex
        bpl @c2
        ldx #PAGE_ROWS*6-1      ; ... with the one in ROM on the first page
@pat:   lda pattern_init,x
        sta pat,x
        dex
        bpl @pat
        lda #1
        sta dirty
        lda #$FF
        sta voicekey
        sta voicekey+1
        sta voicekey+2

        ; the 8 instruments, and the parameters (instrument 1 is being edited)
        ldx #NINST*INST_SIZE-1
@ins:   lda inst_default,x
        sta inst_tab,x
        dex
        bpl @ins
        ldx #NPARAMS-1
@def:   lda param_default,x
        sta param_val,x
        dex
        bpl @def

        ; keyboard matrix: port A drives the columns, port B reads the rows
        lda #$FF
        sta CIA1_DDRA
        lda #$00
        sta CIA1_DDRB

        ; screen
        lda #0
        sta VIC_BORDER
        sta VIC_BACKGROUND
        jsr draw_screen
        jsr apply_patch

        ; take over the IRQ: one raster interrupt per frame, no CIA timer
        sei
        lda IRQ_VECTOR
        sta old_irq
        lda IRQ_VECTOR+1
        sta old_irq+1
        lda #<irq
        sta IRQ_VECTOR
        lda #>irq
        sta IRQ_VECTOR+1
        lda #$7F
        sta CIA1_ICR            ; CIA1 interrupts off
        lda CIA1_ICR            ; acknowledge a pending one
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

; The IRQ does the work: here we only redraw when something has changed.
main:
        lda quit
        bne leave
        lda redraw              ; the screen was switched: start from scratch
        beq @same
        lda #0
        sta redraw
        jsr draw_screen
        lda #1
        sta dirty
@same:  lda dirty
        beq main
        lda #0
        sta dirty
        lda screen
        bne @tracker
        jsr draw_params
        jsr draw_voices
        jsr draw_keys
        jmp main
@tracker:
        jsr draw_tracker
        jmp main

; Back to BASIC: stop our IRQ, silence the SID, let the KERNAL reset the
; CIAs, its vectors and the screen.
leave:
        sei
        lda #0
        sta VIC_IRQMASK
        lda #$FF
        sta VIC_IRQFLAG
        ldx #$18
        lda #0
@sid:   sta SID,x
        dex
        bpl @sid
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

; One frame of work. Kept separate from the IRQ entry so it can be called on
; its own (for example by a test harness).
frame:
        jsr scan_keys
        jsr handle_global
        lda screen
        bne @tracker
        jsr handle_ui
        jsr scan_piano
        jsr update_voices
        jmp @edge
@tracker:
        jsr handle_tracker
        jsr sequencer
@edge:  ldx #7                  ; remember this frame's keys for edge detection
@prev:  lda keys,x
        sta prev,x
        dex
        bpl @prev
        rts

; --- keyboard -------------------------------------------------------------------

; keys[c] gets one bit per row for column c: 1 = key down.
scan_keys:
        ldx #7
@col:   lda col_select,x
        sta CIA1_PRA
        lda CIA1_PRB            ; dummy read: let the lines settle
        lda CIA1_PRB
        eor #$FF
        sta keys,x
        dex
        bpl @col
        lda #$FF
        sta CIA1_PRA
        rts

; pk[k] is non zero when piano key k is down.
scan_piano:
        ldy #NKEYS-1
        lda ctrlflag
        beq @k
        lda #0                  ; CTRL is down: no piano key
@z:     sta pk,y
        dey
        bpl @z
        rts
@k:     ldx key_col,y
        lda keys,x
        and key_mask,y
        sta pk,y
        dey
        bpl @k
        rts

; Skip to <skip> unless the key (column, row mask) went down this frame.
.macro SKIP_UNLESS_NEW col, mask, skip
        lda keys+col
        and #mask
        beq skip
        lda prev+col
        and #mask
        bne skip
.endmacro

; --- controls -------------------------------------------------------------------

; Keys that work on both screens: return switches screen, run/stop leaves.
handle_global:
        ; shiftflag = 1 while either SHIFT key is down
        lda keys+1
        and #$80                ; left shift
        sta tmp
        lda keys+6
        and #$10                ; right shift
        ora tmp
        beq @noshift
        lda #1
@noshift:
        sta shiftflag

        ; ctrlflag = CTRL is down: the keys 1 to 8 choose the instrument and the
        ; piano keys are silent
        lda keys+7
        and #$04
        sta ctrlflag
        beq @noctrl
        ldx #NINST-1
@dig:   ldy digit_col,x
        lda keys,y
        and digit_mask,x
        beq @dnext
        lda prev,y
        and digit_mask,x
        bne @dnext
        txa
        pha                     ; select_inst uses X
        jsr select_inst
        pla
        tax
@dnext: dex
        bpl @dig
@noctrl:
        SKIP_UNLESS_NEW 0, $02, @noreturn
        lda screen
        eor #1
        sta screen
        jsr stop_voices         ; nothing keeps sounding across screens
        lda #1
        sta redraw
        sta patchdirty          ; the piano plays the instrument being edited
@noreturn:
        lda keys+7
        and #$80
        beq @nostop
        lda #1
        sta quit
@nostop:
        rts

handle_ui:
        ; f1 f3 f5 f7 select the waveform
        ldx #3
@wk:    ldy wavekey_col,x
        lda keys,y
        and wavekey_mask,x
        beq @wnext
        lda prev,y
        and wavekey_mask,x
        bne @wnext
        stx param_val+P_WAVE
        jsr changed
@wnext: dex
        bpl @wk

        ; + and - change the octave
        SKIP_UNLESS_NEW 5, $01, @noplus
        lda #1
        ldx #P_OCT
        jsr adjust
@noplus:
        SKIP_UNLESS_NEW 5, $08, @nominus
        lda #$FF
        ldx #P_OCT
        jsr adjust
@nominus:

        ; cursor up/down: select a parameter
        SKIP_UNLESS_NEW 0, $80, @nocud
        lda sel
        ldx shiftflag
        bne @up
        clc
        adc #1
        cmp #NPARAMS
        bcc @store
        lda #0
        beq @store
@up:    sec
        sbc #1
        bpl @store
        lda #NPARAMS-1
@store: sta sel
        jsr changed
@nocud:

        ; cursor left/right: change the selected parameter, with auto repeat
        lda keys
        and #$04
        beq @lrdone             ; not down
        lda prev
        and #$04
        beq @lrnew              ; just went down
        dec repeat
        bne @lrdone
        lda #3                  ; repeat rate
        sta repeat
        bne @lrfire
@lrnew: lda #15                 ; delay before the repeat starts
        sta repeat
@lrfire:
        lda #1
        ldx shiftflag
        beq @right
        lda #$FF
@right: ldx sel
        jsr adjust
@lrdone:

        lda patchdirty
        beq @nopatch
        lda #0
        sta patchdirty
        jsr apply_patch
@nopatch:
        rts

; Add the signed step in A ($01 or $FF) to parameter X, within 0..max.
adjust:
        clc
        adc param_val,x
        bpl @pos
        lda #0                  ; went below zero
        beq @set
@pos:   cmp param_max,x
        bcc @set
        beq @set
        lda param_max,x
@set:   cmp param_val,x
        beq @same
        sta param_val,x
        jsr changed
@same:  rts

changed:
        lda #1
        sta dirty
        sta patchdirty
        rts

; --- instruments ----------------------------------------------------------------

; An instrument is the 6 bytes P_WAVE to P_PW. The 8 are in inst_tab; the one
; being edited is also in param_val, which the piano screen changes. inst_cur is
; the instrument that param_val holds.

; Choose instrument A (0-7).
select_inst:
        sta param_val+P_INST
        jsr sync_inst
        lda #1
        sta dirty
        sta patchdirty
        rts

; Make the instrument in param_val+P_INST the one in param_val: what was edited
; goes back to the table, then the new one is loaded.
sync_inst:
        lda param_val+P_INST
        cmp inst_cur
        beq store_inst          ; the same one: just keep what was edited
        pha
        jsr store_inst
        pla
        sta inst_cur
        ; falls into load_inst

; param_val  <-  instrument inst_cur
load_inst:
        lda inst_cur
        jsr inst_offset
        ldy #0
@l:     lda inst_tab,x
        sta param_val+P_WAVE,y
        inx
        iny
        cpy #INST_SIZE
        bne @l
        rts

; param_val  ->  instrument inst_cur
store_inst:
        lda inst_cur
        jsr inst_offset
        ldy #0
@s:     lda param_val+P_WAVE,y
        sta inst_tab,x
        inx
        iny
        cpy #INST_SIZE
        bne @s
        rts

; X = A * INST_SIZE: where instrument A starts in inst_tab.
inst_offset:
        asl
        sta tmp
        asl
        clc
        adc tmp                 ; * 6
        tax
        rts

; Give voice X the instrument A (0-7): waveform bits, envelope and pulse
; width. Keeps X.
load_voice:
        stx lv
        jsr inst_offset         ; X = offset in inst_tab
        ldy inst_tab,x          ; waveform 0-3
        lda wave_ctrl,y
        ldy lv
        sta vctrl,y
        lda voice_off,y
        sta voff
        ldy voff
        lda inst_tab+1,x        ; attack, decay
        asl
        asl
        asl
        asl
        ora inst_tab+2,x
        sta SID+5,y
        lda inst_tab+3,x        ; sustain, release
        asl
        asl
        asl
        asl
        ora inst_tab+4,x
        sta SID+6,y
        lda #0
        sta SID+2,y
        lda inst_tab+5,x        ; pulse width
        sta SID+3,y
        ldx lv
        rts

; --- tracker --------------------------------------------------------------------

; Tracker screen controls.
handle_tracker:
        jsr scan_piano
        SKIP_UNLESS_NEW 7, $10, @nospace        ; space: play / stop
        lda playing
        bne @stop
        lda #1
        sta playing
        lda plen                ; the first step lands on row 0 ...
        sec
        sbc #1
        sta prow
        lda speed
        sec
        sbc #1
        sta tick                ; ... at once, in this very frame
        jmp @chg
@stop:  jsr stop_voices
@chg:   lda #1
        sta dirty
@nospace:
        jsr handle_cursor

        SKIP_UNLESS_NEW 0, $01, @nodel          ; del: clear the cell
        lda #0
        tay
        jsr put_cell
@nodel:
        SKIP_UNLESS_NEW 6, $20, @nooff          ; =: note off
        lda #$FF
        ldy #0
        jsr put_cell
        jsr cursor_down
@nooff:
        SKIP_UNLESS_NEW 5, $01, @noplus         ; + and -: octave of the notes
        lda #1
        ldx #P_OCT
        jsr adjust
@noplus:
        SKIP_UNLESS_NEW 5, $08, @nominus
        lda #$FF
        ldx #P_OCT
        jsr adjust
@nominus:
        SKIP_UNLESS_NEW 0, $10, @nof1           ; f1 f3: speed, f5 f7: length
        jsr faster
@nof1:  SKIP_UNLESS_NEW 0, $20, @nof3
        jsr slower
@nof3:  SKIP_UNLESS_NEW 0, $40, @nof5
        jsr shorter
@nof5:  SKIP_UNLESS_NEW 0, $08, @nof7
        jsr longer
@nof7:  jmp handle_notes

; Speed is the number of frames per row: faster means fewer.
faster:
        lda speed
        cmp #2
        bcc @r
        dec speed
        lda #1
        sta dirty
@r:     rts

slower:
        lda speed
        cmp #MAX_SPEED
        bcs @r
        inc speed
        lda #1
        sta dirty
@r:     rts

; The pattern is 1 to 4 pages of 16 rows.
shorter:
        lda npages
        cmp #2
        bcc @r
        dec npages
        jmp set_length
@r:     rts

longer:
        lda npages
        cmp #MAX_PAGES
        bcs @r
        inc npages
        jmp set_length
@r:     rts

; plen = rows in the pattern. The cursor and the row being played stay inside.
set_length:
        lda npages
        asl
        asl
        asl
        asl
        sta plen
        lda crow
        cmp plen
        bcc @c
        lda plen
        sec
        sbc #1
        sta crow
@c:     lda prow
        cmp plen
        bcc @p
        lda plen
        sec
        sbc #1
        sta prow
@p:     lda #1
        sta dirty
        rts

; Cursor keys, with auto repeat. Up/down and left/right are two keys of the
; matrix: SHIFT turns them into up and left.
handle_cursor:
        lda keys
        and #$84                ; bit 7: cursor up/down, bit 2: cursor left/right
        beq @done
        sta tmp
        lda prev
        and #$84
        eor #$FF
        and tmp                 ; the keys that went down in this frame
        beq @held
        lda #15                 ; delay before the repeat starts
        sta repeat
        bne @fire               ; always taken
@held:  dec repeat
        bne @done
        lda #3                  ; repeat rate
        sta repeat
@fire:  lda keys
        and #$80
        beq @lr
        lda shiftflag
        bne @up
        jsr cursor_down
        rts
@up:    lda crow                ; row 0 goes to the last row
        bne @dec
        lda plen
@dec:   sec
        sbc #1
        sta crow
        jmp @moved
@lr:    ldx cvoice
        lda shiftflag
        bne @left
        inx
        cpx #3
        bcc @st
        ldx #0
        beq @st                 ; always taken
@left:  dex
        bpl @st
        ldx #2
@st:    stx cvoice
@moved: lda #1
        sta dirty
@done:  rts

cursor_down:
        lda crow
        clc
        adc #1
        cmp plen
        bcc @s
        lda #0                  ; the last row goes to row 0
@s:     sta crow
        lda #1
        sta dirty
        rts

; Write the note byte A and the instrument Y in the cursor's cell.
put_cell:
        sta enote
        sty einst
        ldx crow                ; pp = the cursor's row in the pattern
        lda pat_lo,x
        sta pp
        lda pat_hi,x
        sta pp+1
        lda cvoice              ; a cell is 2 bytes
        asl
        tay
        lda enote
        sta (pp),y
        iny
        lda einst
        sta (pp),y
        lda #1
        sta dirty
        rts

; The piano keys write notes. When the pattern is not playing the new note is
; also heard on the cursor's voice for as long as the key is down.
handle_notes:
        lda audkey              ; release of the note being heard
        bmi @loop
        tay
        lda pk,y
        bne @loop               ; still down
        ldx audvoice
        lda #$FF
        sta voicekey,x
        sta audkey
        ldy voice_off,x
        lda vctrl,x             ; gate off: the release phase starts
        sta SID+4,y
        lda #1
        sta dirty
@loop:  lda ctrlflag            ; CTRL + 1-8 choose the instrument, no notes
        beq @go
        rts
@go:    lda #NKEYS-1
        sta ky
@k:     ldy ky
        ldx key_col,y
        lda keys,x
        and key_mask,y
        beq @next
        lda prev,x
        and key_mask,y
        bne @next               ; not a new key
        ldx param_val+P_OCT     ; the note, in semitones above C0
        lda oct12,x
        clc
        adc key_note,y
        sta esemi
        clc
        adc #1                  ; the pattern stores the semitone + 1
        ldy inst_cur            ; the instrument chosen, shown 1-8
        iny
        jsr put_cell
        lda playing
        bne @step               ; the sequencer plays it: no need to hear it now
        ldx cvoice
        ldy voice_off,x
        lda vctrl,x             ; gate off first, so the envelope restarts
        sta SID+4,y
        lda inst_cur
        jsr load_voice
        lda esemi
        jsr play_note
        lda #0
        sta voicekey,x          ; busy
        stx audvoice
        lda ky
        sta audkey
@step:  jsr cursor_down
@next:  dec ky
        bpl @k
        rts

; Called every frame while the tracker screen is up: count frames, and every
; `speed` frames play the next row.
sequencer:
        lda playing
        beq @done
        inc tick
        lda tick
        cmp speed
        bcc @done
        lda #0
        sta tick
        inc prow
        lda prow
        cmp plen
        bcc @row
        lda #0                  ; back to the top after the last row
@row:   sta prow
        jsr play_row
        lda #1
        sta dirty
@done:  rts

; Play row prow: each of the 3 columns is a voice. A cell is a note byte
; (0 empty, $FF note off, else semitone + 1 above C0) and an instrument byte
; (not used yet: step 4).
play_row:
        ldx prow                ; pp = this row in the pattern
        lda pat_lo,x
        sta pp
        lda pat_hi,x
        sta pp+1
        ldx #0                  ; voice
        ldy #0                  ; offset of its cell in the row
@voice: sty poff
        lda (pp),y
        beq @next               ; empty: the voice goes on
        cmp #$FF
        beq @off
        sec
        sbc #1                  ; absolute semitone
        pha
        ldy voice_off,x
        lda vctrl,x             ; gate off first, so the envelope restarts
        sta SID+4,y
        ldy poff                ; the instrument of the cell goes to the voice
        iny
        lda (pp),y
        sec
        sbc #1
        and #NINST-1
        jsr load_voice
        pla
        jsr play_note
        lda #0
        sta voicekey,x          ; busy (the tracker has no piano key)
        beq @next               ; always taken
@off:   lda #$FF
        sta voicekey,x
        ldy voice_off,x
        lda vctrl,x             ; gate off: the release phase starts
        sta SID+4,y
@next:  ldy poff
        iny
        iny
        inx
        cpx #3
        bne @voice
        rts

; Gate off on the three voices, forget what they played, stop the sequencer.
stop_voices:
        ldx #2
@v:     lda #$FF
        sta voicekey,x
        ldy voice_off,x
        lda vctrl,x
        sta SID+4,y
        dex
        bpl @v
        lda #0
        sta playing
        lda #$FF
        sta audkey
        lda #1
        sta dirty
        rts

; --- SID ------------------------------------------------------------------------

; Write the patch to the SID: envelope, pulse width and control register of
; every voice, then the filter and the volume.
apply_patch:
        jsr sync_inst           ; the instrument chosen is the one being edited
        ldx param_val+P_WAVE
        lda wave_ctrl,x
        sta ctrl_val

        lda param_val+P_ATK     ; attack/decay and sustain/release bytes
        asl
        asl
        asl
        asl
        ora param_val+P_DEC
        sta ad_val
        lda param_val+P_SUS
        asl
        asl
        asl
        asl
        ora param_val+P_REL
        sta sr_val

        ldx #2
@voice: lda ctrl_val
        sta vctrl,x             ; the waveform bits this voice uses
        ldy voice_off,x
        lda ad_val
        sta SID+5,y
        lda sr_val
        sta SID+6,y
        lda #0
        sta SID+2,y             ; pulse width, low byte
        lda param_val+P_PW
        sta SID+3,y             ; pulse width, high nibble
        lda ctrl_val            ; a sounding voice keeps its gate on
        ldy voicekey,x
        bmi @idle
        ora #$01
@idle:  ldy voice_off,x
        sta SID+4,y
        dex
        bpl @voice

        lda #0
        sta SID_FCLO
        lda param_val+P_CUT
        asl
        asl
        asl
        asl
        sta SID_FCHI
        lda param_val+P_RES
        asl
        asl
        asl
        asl
        ldx param_val+P_FMODE
        beq @nofilter
        ora #$07                ; route the three voices through the filter
@nofilter:
        sta SID_RES
        lda fmode_bits,x
        ora #$0F                ; full volume
        sta SID_MODE
        rts

; Voices and keys: release the voices whose key went up, then give a free
; voice to every newly pressed key.
update_voices:
        ldx #2
@rel:   ldy voicekey,x
        bmi @nextrel            ; voice is free
        lda pk,y
        bne @nextrel            ; key still down
        lda #$FF
        sta voicekey,x
        ldy voice_off,x
        lda vctrl,x             ; gate off: the release phase starts
        sta SID+4,y
        lda #1
        sta dirty
@nextrel:
        dex
        bpl @rel

        ldy #0
@key:   lda pk,y
        beq @nextkey
        tya                     ; already playing on a voice?
        ldx #2
@chk:   cmp voicekey,x
        beq @nextkey
        dex
        bpl @chk
        lda #3                  ; look for a free voice, round robin
        sta tmp
        ldx nextvoice
@find:  lda voicekey,x
        bmi @got
        inx
        cpx #3
        bcc @same
        ldx #0
@same:  dec tmp
        bne @find
        beq @nextkey            ; all three voices busy: ignore the key
@got:   tya
        sta voicekey,x
        jsr note_on
        lda #1
        sta dirty
        inx                     ; the next search starts after this voice
        cpx #3
        bcc @keep
        ldx #0
@keep:  stx nextvoice
@nextkey:
        iny
        cpy #NKEYS
        bne @key
        rts

; Start piano key Y on voice X. Keeps X and Y.
note_on:
        stx vtmp
        ldx param_val+P_OCT
        lda oct12,x
        clc
        adc key_note,y          ; absolute semitone, C0 = 0
        ldx vtmp
        ; falls into play_note

; Start the note A (semitones above C0, at most 6 octaves) on voice X. Keeps
; X and Y.
play_note:
        sta voicenote,x         ; kept for the display
        tya
        pha
        txa
        pha
        stx vtmp
        lda voicenote,x
        ldy #0                  ; Y = octave of the note
@div:   cmp #12
        bcc @pc
        sbc #12
        iny
        bne @div
@pc:    asl                     ; A = pitch class * 2
        tax
        lda freq_tab,x          ; frequency in octave 7 ...
        sta fl
        lda freq_tab+1,x
        sta fh
        sty tmp
        lda #7
        sec
        sbc tmp
        tax                     ; ... shifted down 7 - octave times
        beq @write
@shift: lsr fh
        ror fl
        dex
        bne @shift
@write: ldx vtmp
        ldy voice_off,x
        lda fl
        sta SID,y
        lda fh
        sta SID+1,y
        lda vctrl,x
        ora #$01                ; gate on: attack starts
        sta SID+4,y
        pla
        tax
        pla
        tay
        rts

; --- screen -----------------------------------------------------------------------

.macro PUTS row, col, str
        lda #<(SCREEN + row*40 + col)
        sta dst
        lda #>(SCREEN + row*40 + col)
        sta dst+1
        lda #<str
        ldy #>str
        jsr puts
.endmacro

; Copy the zero terminated string at A (low) / Y (high) to dst.
puts:
        sta src
        sty src+1
        ldy #0
@c:     lda (src),y
        beq @done
        sta (dst),y
        iny
        bne @c
@done:  rts

; Same as puts, in reverse video (a key cap in the help lines).
putsr:
        sta src
        sty src+1
        ldy #0
@c:     lda (src),y
        beq @done
        ora #$80
        sta (dst),y
        iny
        bne @c
@done:  rts

; A help item: the key in reverse video, then what it does next to it.
.macro HELP row, col, key, keylen, action
        lda #<(SCREEN + row*40 + col)
        sta dst
        lda #>(SCREEN + row*40 + col)
        sta dst+1
        lda #<key
        ldy #>key
        jsr putsr
        PUTS row, col+keylen+1, action
.endmacro

; The help lines (rows 23 and 24) are passive: grey, so that the live part of
; the screen stands out.
help_colour:
        ldx #79
        lda #C_HELP
@h:     sta COLORRAM+23*40,x
        dex
        bpl @h
        rts

; Clear the screen and draw what never changes on the current screen.
draw_screen:
        jsr K_CLRSCR
        lda screen
        bne @tracker
        jmp draw_static
@tracker:
        jmp draw_static_tracker

; Everything that never changes on the piano screen.
draw_static:
        ldx #0                  ; colour RAM: light green text
        lda #13
@col:   sta COLORRAM,x
        sta COLORRAM+$100,x
        sta COLORRAM+$200,x
        sta COLORRAM+$300,x
        inx
        bne @col
        lda #1                  ; white title
        ldx #39
@title: sta COLORRAM,x
        dex
        bpl @title

        PUTS 0, 7, s_title
        PUTS 2, 3, s_param
        PUTS 15, 3, s_voices
        PUTS 16, 3, s_v1
        PUTS 17, 3, s_v2
        PUTS 18, 3, s_v3
        jsr help_colour
        HELP 23, 1, k_f1f7, 5, a_wave
        HELP 23, 13, k_plus, 3, a_octave
        HELP 23, 25, k_crsr, 4, a_edit
        HELP 24, 1, k_return, 6, a_tracker
        HELP 24, 17, k_stop, 4, a_quit
        HELP 24, 27, k_ctrl, 4, a_inst18
        jmp draw_kbd

; Everything that never changes on the tracker screen.
draw_static_tracker:
        ldx #0                  ; colour RAM: light green text
        lda #C_TEXT
@col:   sta COLORRAM,x
        sta COLORRAM+$100,x
        sta COLORRAM+$200,x
        sta COLORRAM+$300,x
        inx
        bne @col
        lda #1                  ; white title
        ldx #39
@title: sta COLORRAM,x
        dex
        bpl @title
        lda #1                  ; white values in the side panel
        ldx #4
@val:   sta COLORRAM+6*40+34,x
        dex
        bpl @val
        sta COLORRAM+5*40+37
        sta COLORRAM+5*40+38
        sta COLORRAM+7*40+38
        sta COLORRAM+8*40+38
        sta COLORRAM+9*40+37
        sta COLORRAM+9*40+38

        PUTS 0, 7, s_ttitle
        PUTS 2, 1, s_row
        PUTS 2, 5, s_voice1
        PUTS 2, 13, s_voice2
        PUTS 2, 21, s_voice3
        PUTS 5, 30, s_speed
        PUTS 6, 30, s_rowp
        PUTS 6, 36, s_slash
        PUTS 7, 30, s_octave
        PUTS 8, 30, s_instr
        PUTS 9, 30, s_length
        jsr help_colour
        HELP 23, 1, k_space, 5, a_playstop
        HELP 23, 18, k_crsr, 4, a_move
        HELP 23, 29, k_del, 3, a_clear
        HELP 24, 1, k_return, 6, a_piano
        HELP 24, 15, k_plus, 3, a_oct
        HELP 24, 24, k_eq, 1, a_off
        HELP 24, 31, k_stop, 4, a_quit
        HELP 11, 30, k_f1, 2, a_faster
        HELP 12, 30, k_f3, 2, a_slower
        HELP 13, 30, k_f5, 2, a_shorter
        HELP 14, 30, k_f7, 2, a_longer
        HELP 15, 30, k_ctrl, 4, a_18
        PUTS 16, 30, s_instrument
        lda #C_HELP             ; the keys of the panel are passive too
        ldx #9
@g:     sta COLORRAM+11*40+30,x
        sta COLORRAM+12*40+30,x
        sta COLORRAM+13*40+30,x
        sta COLORRAM+14*40+30,x
        sta COLORRAM+15*40+30,x
        sta COLORRAM+16*40+30,x
        dex
        bpl @g
        jmp draw_kbd

; The tracker screen: pattern, side panel and keyboard.
draw_tracker:
        jsr draw_pattern
        jsr draw_panel
        jmp draw_keys

; A = 0..99  ->  X = tens, A = units, as screen codes.
dec2:
        ldx #$30
@t:     cmp #10
        bcc @u
        sbc #10
        inx
        bne @t                  ; always taken
@u:     clc
        adc #$30
        rts

; Side panel: play state, speed, current row.
draw_panel:
        lda playing             ; "> play" in yellow, "  stop" in grey
        bne @on
        PUTS 3, 30, s_stop
        lda #C_HELP
        bne @col                ; always taken
@on:    PUTS 3, 30, s_play
        lda #KEY_ON
@col:   ldx #5
@c:     sta COLORRAM+3*40+30,x
        dex
        bpl @c
        lda speed
        jsr dec2
        stx SCREEN+5*40+37
        sta SCREEN+5*40+38
        lda prow
        jsr dec2
        stx SCREEN+6*40+34
        sta SCREEN+6*40+35
        lda plen                ; "04/16" and the length
        jsr dec2
        stx SCREEN+6*40+37
        sta SCREEN+6*40+38
        stx SCREEN+9*40+37
        sta SCREEN+9*40+38
        lda param_val+P_OCT
        clc
        adc #$30
        sta SCREEN+7*40+38
        lda inst_cur            ; the instrument for the notes written, 1-8
        clc
        adc #$31
        sta SCREEN+8*40+38
        rts

; Put screen code A at column Y of the current row, in the colour ccol; on the
; row being played (yellow) and on the cursor (white) in reverse video and in
; the colour lock instead. Y moves on.
putc:
        ora cvs
        sta (dst),y
        lda lock                ; the played row and the cursor force a colour
        bne @set
        lda ccol
@set:   sta (cdst),y
        iny
        rts

; The pattern. The row being played is a yellow band in reverse video.
draw_pattern:
        lda crow                ; the page that shows the cursor, or the row
        ldx playing             ; being played while it plays
        beq @page
        lda prow
@page:  and #$F0
        sta dbase
        lda #0
        sta pidx
@row:   lda dbase               ; prr = the row of the pattern drawn on this line
        clc
        adc pidx
        sta prr
        lda pidx                ; dst/cdst = this row on the screen / in colour RAM
        clc
        adc #TROW0
        tay
        lda row_lo,y
        sta dst
        sta cdst
        lda row_hi,y
        sta dst+1
        clc
        adc #>(COLORRAM - SCREEN)
        sta cdst+1

        lda #0                  ; rvs = $80 and yellow on the row being played
        sta rvs
        lda #C_TEXT
        sta ccol
        lda playing
        beq @fill
        lda prr
        cmp prow
        bne @fill
        lda #$80
        sta rvs
        lda #KEY_ON
        sta ccol
@fill:  ldy #1                  ; the band: columns 1 to 26
@f:     lda #$20
        ora rvs
        sta (dst),y
        lda ccol
        sta (cdst),y
        iny
        cpy #27
        bne @f

        lda prr                 ; row number, bright every 4th row
        jsr dec2
        pha
        txa
        ora rvs
        ldy #1
        sta (dst),y
        pla
        ora rvs
        iny
        sta (dst),y
        lda rvs
        bne @voices
        lda prr
        and #3
        bne @dim
        lda #1                  ; white
        bne @num
@dim:   lda #15                 ; light grey
@num:   ldy #1
        sta (cdst),y
        iny
        sta (cdst),y

@voices:
        ldx prr                 ; dpp = this row in the pattern
        lda pat_lo,x
        sta dpp
        lda pat_hi,x
        sta dpp+1
        lda #0
        sta dpoff
        sta dvt
@v:     lda rvs                 ; the cell looks like its row ...
        sta cvs
        beq @plain
        lda #KEY_ON
@plain: sta lock
        lda prr                 ; ... unless the cursor is on it: white block
        cmp crow
        bne @nocur
        lda dvt
        cmp cvoice
        bne @nocur
        lda #$80
        sta cvs
        lda #1
        sta lock
@nocur: ldy dpoff
        lda (dpp),y
        sta dnote
        iny
        lda (dpp),y
        sta dinst
        ldx dvt
        ldy vcol,x
        lda dnote
        beq @empty
        cmp #$FF
        beq @off
        sec                     ; octave and pitch class of the semitone
        sbc #1
        ldx #0
@div:   cmp #12
        bcc @pc
        sbc #12
        inx
        bne @div                ; always taken
@pc:    asl
        sta dtmp
        stx dnote               ; the octave
        lda #C_TEXT
        sta ccol
        ldx dtmp
        lda note_names,x
        jsr putc
        lda note_names+1,x
        jsr putc
        lda dnote
        clc
        adc #$30
        jsr putc
        lda #$20
        jsr putc
        lda #3                  ; the instrument is cyan
        sta ccol
        lda dinst
        clc
        adc #$30
        jsr putc
        jmp @next
@empty: lda #C_HELP             ; "--- -" in grey
        sta ccol
        ldx #0
@e:     lda s_empty,x
        jsr putc
        inx
        cpx #5
        bne @e
        jmp @next
@off:   lda #3                  ; "=== -": a cyan bar, the instrument slot grey
        sta ccol
        ldx #3
@o:     lda #$3D
        jsr putc
        dex
        bne @o
        lda #$20
        jsr putc
        lda #C_HELP
        sta ccol
        lda #$2D
        jsr putc
@next:  inc dpoff
        inc dpoff
        inc dvt
        lda dvt
        cmp #3
        beq @voff
        jmp @v                  ; too far for a branch
@voff:
        inc pidx
        lda pidx
        cmp #PAGE_ROWS
        beq @end
        jmp @row
@end:   rts

; The keyboard picture. A white key is one column wide and 4 rows high, with
; the computer key to press written at its foot. A black key is one column
; wide and 2 rows high, it sits in the gap between two white keys, and its
; letter is at its top. The picture is made of reverse video characters, so
; the colour RAM alone decides what colour a key has (see draw_keys).
draw_kbd:
        ldx #NSEMI-1
@semi:  jsr key_ptr
        lda key_black,x
        bne @black
        lda #$A0                ; white key: reverse space on 3 rows ...
        ldy #0
        sta (dst),y
        ldy #40
        sta (dst),y
        ldy #80
        sta (dst),y
        lda key_label,x         ; ... and the letter, in reverse, at the foot
        ora #$80
        ldy #120
        sta (dst),y
        jmp @next
@black: lda key_label,x         ; black key: the letter on top, then a block
        ora #$80
        ldy #0
        sta (dst),y
        lda #$A0
        ldy #40
        sta (dst),y
@next:  dex
        bpl @semi
        rts

; dst = the screen address of the top cell of key X (X = 0..24 semitones above
; the lowest C). X is kept.
key_ptr:
        lda key_x,x
        clc
        adc #<(SCREEN + KROW*40 + KX0)
        sta dst
        lda #>(SCREEN + KROW*40 + KX0)
        adc #0
        sta dst+1
        rts

; Colour the keyboard: yellow for the keys of the notes that sound now, white
; or grey for the others. The picture shows what is sounding, not what is
; pressed: a fourth key with no free voice stays dark, like it stays silent.
draw_keys:
        ldx #NSEMI-1            ; lit[note] = 1 for the notes that sound
        lda #0
@clr:   sta lit,x
        dex
        bpl @clr
        ldx #2
@voice: ldy voicekey,x
        bmi @free               ; this voice is not playing
        lda screen
        bne @pattern
        lda key_note,y          ; note 0..24 above the lowest C
        jmp @mark
@pattern:                       ; the tracker plays absolute semitones
        ldy param_val+P_OCT
        lda voicenote,x
        sec
        sbc oct12,y             ; relative to the lowest C of the picture
        bcc @free               ; below the picture
        cmp #NSEMI
        bcs @free               ; above it
@mark:  tay
        lda #1
        sta lit,y
@free:  dex
        bpl @voice

        ldx #NSEMI-1            ; colour each key once, so it never flickers
@key:   jsr key_ptr
        lda dst+1
        clc
        adc #>(COLORRAM - SCREEN) ; the same cell in colour RAM
        sta dst+1
        lda lit,x
        beq @idle
        lda #KEY_ON
        bne @set                ; always taken: KEY_ON is not zero
@idle:  ldy key_black,x
        lda idle_col,y
@set:   ldy #0
        sta (dst),y
        ldy #40
        sta (dst),y
        ldy key_black,x
        bne @done               ; a black key is only 2 rows high
        ldy #80
        sta (dst),y
        ldy #120
        sta (dst),y
@done:  dex
        bpl @key
        rts

; The parameter list: marker, name and value (text or hex digit and bar).
draw_params:
        lda #0
        sta pidx
@row:   lda pidx
        clc
        adc #FIRST_ROW
        tay
        lda row_lo,y
        sta dst
        lda row_hi,y
        sta dst+1

        ldx pidx                ; selection marker in column 1
        lda #$20
        cpx sel
        bne @nomark
        lda #$3E                ; '>'
@nomark:
        ldy #1
        sta (dst),y

        lda name_off,x          ; name in columns 3-12
        tax
        ldy #3
@name:  lda param_names,x
        sta (dst),y
        inx
        iny
        cpy #13
        bne @name

        ldx pidx
        cpx #P_INST
        beq @inst
        cpx #P_WAVE
        beq @wave
        cpx #P_FMODE
        beq @fmode

        lda param_val,x         ; hex digit in column 14, bar in 16-30
        tax
        lda hexdig,x
        ldy #14
        sta (dst),y
        stx dtmp                ; value: the bar has this many filled cells
        ldx #0
        ldy #16
@bar:   lda #$2E                ; '.' for an empty cell
        cpx dtmp
        bcs @empty
        lda #$A0                ; reverse space for a filled one
@empty: sta (dst),y
        iny
        inx
        cpx #15
        bne @bar
        jmp @next
@inst:  lda param_val+P_INST    ; shown 1-8
        clc
        adc #$31
        ldy #14
        sta (dst),y
        jmp @next
@wave:  ldy param_val+P_WAVE
        ldx wave_off,y
        ldy #14
@w1:    lda wave_names,x
        sta (dst),y
        inx
        iny
        cpy #19
        bne @w1
        jmp @next
@fmode: ldy param_val+P_FMODE
        ldx fmode_off,y
        ldy #14
@f1:    lda fmode_names,x
        sta (dst),y
        inx
        iny
        cpy #19
        bne @f1
@next:  inc pidx
        lda pidx
        cmp #NPARAMS
        beq @end
        jmp @row                ; too far for a branch
@end:   rts

; The three voices: the note each one is playing, or ---.
draw_voices:
        ldx #2
@v:     stx dvt
        txa
        clc
        adc #VOICE_ROW
        tay
        lda row_lo,y            ; the note goes in column 8
        clc
        adc #8
        sta dst
        lda row_hi,y
        adc #0
        sta dst+1
        ldy voicekey,x
        bpl @playing
        lda #$2D                ; '-'
        ldy #0
        sta (dst),y
        iny
        sta (dst),y
        iny
        sta (dst),y
        jmp @next
@playing:
        lda voicenote,x
        ldy #0                  ; Y = octave
@div:   cmp #12
        bcc @pc
        sbc #12
        iny
        bne @div
@pc:    asl                     ; A = pitch class * 2
        tax
        sty dtmp
        ldy #0
        lda note_names,x
        sta (dst),y
        iny
        lda note_names+1,x
        sta (dst),y
        iny
        lda dtmp
        clc
        adc #$30                ; octave digit
        sta (dst),y
@next:  ldx dvt
        dex
        bpl @v
        rts

; --- data -------------------------------------------------------------------------

        .segment "RODATA"

col_select:
        .byte $FE, $FD, $FB, $F7, $EF, $DF, $BF, $7F

; Piano keys: matrix column, row mask and note (semitones above the C of the
; octave). Lower row z s x d c v g b h n j m ',' then upper row q 2 w 3 e r 5 t 6 y 7 u i.
key_col:
        .byte 1, 1, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 5
        .byte 7, 7, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 4
key_mask:
        .byte $10, $20, $80, $04, $10, $80, $04, $10, $20, $80, $04, $10, $80
        .byte $40, $08, $02, $01, $40, $02, $01, $40, $08, $02, $01, $40, $02
key_note:
        .byte 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12
        .byte 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24

; f1 f3 f5 f7 (all in column 0)
wavekey_col:
        .byte 0, 0, 0, 0
wavekey_mask:
        .byte $10, $20, $40, $08

; SID control register waveform bits: triangle, sawtooth, pulse, noise
wave_ctrl:
        .byte $10, $20, $40, $80
; SID mode register filter bits: off, low pass, band pass, high pass
fmode_bits:
        .byte $00, $10, $20, $40

param_max:
        .byte NINST-1, 3, 15, 15, 15, 15, 15, 3, 15, 15, 5
param_default:                  ; (the six of the instrument are those of instrument 1)
        .byte 0, 2, 0, 9, 4, 6, 8, 0, 8, 4, 3

; The 8 instruments: waveform, attack, decay, sustain, release, pulse width.
inst_default:
        .byte 2, 0, 9, 4, 6, 8  ; 1  pulse
        .byte 1, 0, 8, 6, 5, 8  ; 2  sawtooth lead
        .byte 0, 2, 8, 8, 8, 8  ; 3  soft triangle
        .byte 3, 0, 5, 0, 4, 8  ; 4  noise hit
        .byte 2, 0, 6, 0, 5, 3  ; 5  thin, plucked pulse
        .byte 2, 6, 9, 10, 9, 10 ; 6  slow wide pulse
        .byte 1, 0, 7, 8, 4, 8  ; 7  sawtooth bass
        .byte 0, 0, 6, 10, 5, 8 ; 8  triangle bass

; ctrl + 1 ... 8: the matrix position of the keys
digit_col:
        .byte 7, 7, 1, 1, 2, 2, 3, 3
digit_mask:
        .byte $01, $08, $01, $08, $01, $08, $01, $08

voice_off:
        .byte 0, 7, 14
oct12:
        .byte 0, 12, 24, 36, 48, 60

; PAL SID frequency register values for C7 ... A#7 (B7 does not fit in 16 bits
; and is never used: the highest note is C7). Lower octaves shift this right.
; register = Hz * 2^24 / 985248
freq_tab:
        .word 35641, 37760, 40005, 42384, 44904, 47574
        .word 50403, 53401, 56576, 59940, 63504, 65535

hexdig:
        .byte $30, $31, $32, $33, $34, $35, $36, $37, $38, $39
        .byte $01, $02, $03, $04, $05, $06

row_lo:
        .repeat 25, r
        .byte <(SCREEN + r*40)
        .endrepeat
row_hi:
        .repeat 25, r
        .byte >(SCREEN + r*40)
        .endrepeat

pat_lo:                         ; the address of each row of the pattern
        .repeat MAX_ROWS, r
        .byte <(pat + r*6)
        .endrepeat
pat_hi:
        .repeat MAX_ROWS, r
        .byte >(pat + r*6)
        .endrepeat

name_off:
        .repeat NPARAMS, i
        .byte i*10
        .endrepeat
param_names:
        scrcode "instrument"
        scrcode "waveform  "
        scrcode "attack    "
        scrcode "decay     "
        scrcode "sustain   "
        scrcode "release   "
        scrcode "pulse wid "
        scrcode "filter    "
        scrcode "cutoff    "
        scrcode "resonance "
        scrcode "octave    "

wave_off:
        .byte 0, 5, 10, 15
wave_names:
        scrcode "tri  "
        scrcode "saw  "
        scrcode "pulse"
        scrcode "noise"
fmode_off:
        .byte 0, 5, 10, 15
fmode_names:
        scrcode "off  "
        scrcode "low  "
        scrcode "band "
        scrcode "high "

note_names:
        scrcode "c-c#d-d#e-f-f#g-g#a-a#b-"

; The keyboard picture, one entry per note from the lowest C (0) up to the C
; two octaves above (24). Column of each key relative to KX0: the white keys
; are 2 columns apart, a black key sits in the column between its neighbours.
key_x:
        .byte 0, 1, 2, 3, 4, 6, 7, 8, 9, 10, 11, 12
        .byte 14, 15, 16, 17, 18, 20, 21, 22, 23, 24, 25, 26
        .byte 28
key_black:                      ; 1 for C#, D#, F#, G#, A#
        .byte 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 0
        .byte 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 0
        .byte 0
idle_col:
        .byte 1, 12             ; white key: white, black key: grey
; The computer key of each note. The upper C is on both "," and "q": the
; picture shows "q" there.
key_label:
        scrcode "zsxdcvgbhnjm"
        scrcode "q2w3er5t6y7ui"

.macro STR lbl, text
lbl:    scrcode text
        .byte 0
.endmacro

; The starting pattern: 16 rows of 3 cells (one per voice), each cell a note
; byte (0 empty, $FF off, else octave*12 + pitch class + 1) and an instrument
; byte. It is copied to the first page of `pat` in RAM at start.
.enum
        N_C
        N_CS
        N_D
        N_DS
        N_E
        N_F
        N_FS
        N_G
        N_GS
        N_A
        N_AS
        N_B
.endenum
.macro NOTE oct, pc, inst
        .byte oct*12 + pc + 1, inst
.endmacro
.macro EMPTY
        .byte 0, 0
.endmacro
.macro OFF
        .byte $FF, 0
.endmacro

pattern_init:
        NOTE 3, N_C, 1        ; 00
        EMPTY
        NOTE 4, N_E, 2
        EMPTY                 ; 01
        EMPTY
        EMPTY
        EMPTY                 ; 02
        EMPTY
        NOTE 4, N_D, 2
        EMPTY                 ; 03
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 04
        NOTE 3, N_E, 1
        NOTE 4, N_G, 2
        EMPTY                 ; 05
        EMPTY
        EMPTY
        EMPTY                 ; 06
        EMPTY
        NOTE 4, N_E, 2
        OFF                   ; 07
        OFF
        OFF
        NOTE 3, N_G, 1        ; 08
        NOTE 3, N_B, 1
        NOTE 4, N_D, 2
        EMPTY                 ; 09
        EMPTY
        EMPTY
        EMPTY                 ; 10
        NOTE 3, N_G, 1
        NOTE 4, N_C, 2
        EMPTY                 ; 11
        EMPTY
        EMPTY
        NOTE 3, N_A, 1        ; 12
        NOTE 4, N_C, 1
        NOTE 4, N_E, 2
        EMPTY                 ; 13
        EMPTY
        EMPTY
        EMPTY                 ; 14
        EMPTY
        NOTE 4, N_D, 2
        OFF                   ; 15
        OFF
        OFF

vcol:                           ; first screen column of each voice in the pattern
        .byte 5, 13, 21
s_empty:
        .byte $2D, $2D, $2D, $20, $2D  ; "--- -"

        STR s_title, "sid piano - commodore 64 pal"
        STR s_param, "parameter   value"
        STR s_voices, "voices"
        STR s_v1, "1:"
        STR s_v2, "2:"
        STR s_v3, "3:"
        STR s_ttitle, "sid tracker - pattern 00"
        STR s_row, "row"
        STR s_voice1, "voice 1"
        STR s_voice2, "voice 2"
        STR s_voice3, "voice 3"
        STR s_speed, "speed"
        STR s_rowp, "row"
        STR s_slash, "/"
        STR s_octave, "octave"
        STR s_instr, "instr"
        STR s_instrument, "instrument"
        STR s_length, "length"
        STR s_play, "> play"
        STR s_stop, "  stop"

; Help lines: the key cap (printed in reverse video) and what it does
        STR k_f1f7, "f1-f7"
        STR a_wave, "wave"
        STR k_plus, "+/-"
        STR a_octave, "octave"
        STR k_crsr, "crsr"
        STR a_edit, "edit"
        STR k_return, "return"
        STR a_tracker, "tracker"
        STR a_piano, "piano"
        STR k_stop, "stop"
        STR a_quit, "quit"
        STR k_space, "space"
        STR a_playstop, "play/stop"
        STR a_move, "move"
        STR k_del, "del"
        STR a_clear, "clear"
        STR a_oct, "oct"
        STR k_eq, "="
        STR a_off, "off"
        STR k_f1, "f1"
        STR a_faster, "faster"
        STR k_f3, "f3"
        STR a_slower, "slower"
        STR k_f5, "f5"
        STR a_shorter, "shorter"
        STR k_f7, "f7"
        STR a_longer, "longer"
        STR k_ctrl, "ctrl"
        STR a_18, "1-8"
        STR a_inst18, "inst 1-8"

; --- variables --------------------------------------------------------------------

        .segment "BSS"

keys:       .res 8              ; keyboard matrix now
prev:       .res 8              ; ... and in the previous frame
pk:         .res NKEYS          ; piano keys down
lit:        .res NSEMI          ; 1 for the notes that sound (for the picture)
param_val:  .res NPARAMS
voicekey:   .res 3              ; piano key on each voice, $FF = free
voicenote:  .res 3              ; semitone each voice is playing
nextvoice:  .res 1
sel:        .res 1              ; selected parameter
shiftflag:  .res 1
repeat:     .res 1
quit:       .res 1
dirty:      .res 1              ; the screen needs a redraw
patchdirty: .res 1              ; the SID needs the patch again
vctrl:      .res 3              ; waveform bits of the control register of each voice
ctrl_val:   .res 1              ; ... of the instrument being edited
ctrlflag:   .res 1              ; CTRL is down
inst_tab:   .res NINST*INST_SIZE ; the instruments
inst_cur:   .res 1              ; the instrument that param_val holds
lv:         .res 1              ; load_voice: the voice
voff:       .res 1              ; ... and its offset in the SID
ad_val:     .res 1
sr_val:     .res 1
fl:         .res 1
fh:         .res 1
vtmp:       .res 1
tmp:        .res 1
pidx:       .res 1
old_irq:    .res 2
screen:     .res 1              ; 0 piano, 1 tracker
redraw:     .res 1              ; the screen was switched: draw it from scratch
playing:    .res 1              ; the sequencer is running
speed:      .res 1              ; frames per pattern row
tick:       .res 1              ; frames since the last row
prow:       .res 1              ; the row being played
poff:       .res 1              ; play_row: offset of the cell in the pattern

pat:        .res MAX_ROWS*6     ; the pattern being edited: rows of 3 cells of 2 bytes
npages:     .res 1              ; its length in pages of 16 rows ...
plen:       .res 1              ; ... and in rows
crow:       .res 1              ; cursor: pattern row
cvoice:     .res 1              ; cursor: voice (column)
audkey:     .res 1              ; piano key being heard while editing, $FF = none
audvoice:   .res 1              ; ... and its voice
ky:         .res 1              ; handle_notes: piano key being looked at
enote:      .res 1
einst:      .res 1
esemi:      .res 1              ; the note just typed, in semitones above C0

; Used by the drawing routines only (the main loop). The IRQ has tmp and vtmp:
; sharing them would let an interrupt change a value in the middle of a redraw.
dtmp:       .res 1
dvt:        .res 1
dpoff:      .res 1
dbase:      .res 1              ; first pattern row of the page on the screen
prr:        .res 1              ; the pattern row being drawn
dnote:      .res 1
dinst:      .res 1
rvs:        .res 1              ; $80 on the row being played
cvs:        .res 1              ; $80 on a cell shown in reverse video
lock:       .res 1              ; colour forced on a cell (yellow row, white cursor)
ccol:       .res 1              ; colour for putc
