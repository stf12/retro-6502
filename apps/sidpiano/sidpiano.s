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
;   return            the next screen: piano, tracker, song, piano...
;   run/stop          back to BASIC
;
; Up to three notes sound at once, one per SID voice. A note is played with an
; instrument: waveform, ADSR and pulse width, 8 of them, edited on the piano
; screen. The filter is the same for every voice.
;
; The tracker screen edits one of 32 patterns of 16 to 64 rows by 3 voices
; (one voice per column), and plays it in a loop, 6 frames per row to start
; with. Pattern 00 starts as a copy of the one in the data (pattern_init).
;   space             play / stop
;   : ;               the previous / next pattern
;   cursor keys       move the cursor in the pattern (with SHIFT: up / left)
;   piano keys        write that note at the cursor and go down one row
;   =                 write a note off     del  clear the cell
;   + -               octave of the notes written
;   ctrl + 1-8        the instrument used for the notes written (also on the piano)
;   f1 f3             faster / slower (frames per row, 1-16)
;   f5 f7             shorter / longer patterns (16, 32, 48 or 64 rows)
;
; The song screen puts the patterns in order: up to 64 positions, each a
; pattern and, if wanted, a new speed from there on; at the end the song
; loops back to a position, or stops.
;   space             play / stop the song, from the cursor's position
;   cursor keys       move the cursor (with SHIFT: up / left)
;   + -               the pattern, or the speed (-- = no change), at the cursor
;   del  inst         delete the position / insert a copy of it
;   f1 f3  f5 f7      faster / slower;  fewer / more positions
;   l                 the loop goes back to the cursor's position (again: stop)
;   e                 edit the cursor's pattern on the tracker screen
;
; The tracker and the song play through lib/sidplay.s, the music player of
; the games and demos of this repo: what is heard here is what they play.
;
; Structure
;   - A raster IRQ at line 250 (once per PAL frame, 50 Hz) replaces the KERNAL
;     IRQ: it scans the keyboard, handles the controls and drives the SID.
;     While a pattern or the song plays it also calls the player's
;     music_tick.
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
STATUS     = $90                ; KERNAL: I/O status (bit 6 end of file, bit 7 no device)
SETLFS     = $FFBA
SETNAM     = $FFBD
OPEN       = $FFC0
CLOSE      = $FFC3
CHKIN      = $FFC6
CHKOUT     = $FFC9
CLRCHN     = $FFCC
CHRIN      = $FFCF
CHROUT     = $FFD2
DEVICE     = 8                  ; the disk drive
LF_CMD     = 15                 ; logical file: the command / error channel
LF_FILE    = 2                  ; logical file: the song (secondary address 2)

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
NPAT    = 32                    ; patterns
PAT_BYTES = MAX_ROWS*6          ; the room of one pattern
MAX_POS = 64                    ; positions in the song
SROW0   = 3                     ; screen row of the first song position
SCR_PIANO = 0                   ; the screens
SCR_TRACKER = 1
SCR_SONG = 2
NAME_MAX = 16                   ; characters of a file name
ERR_MAX = 38                    ; characters of the drive's message
H_SPEED = 4                     ; the song file's header: after "spt1" ...
H_PAGES = 5
H_LEN   = 6
H_LOOP  = 7
H_NPAT  = 8                     ; ... the number of patterns saved
M_SAVED = 1                     ; the messages of the song screen
M_LOADED = 2
M_NOTSONG = 3
M_SHORT = 4
M_NODRIVE = 5
M_DRIVE = 6
MSG_ROW = 20                    ; their row
C_TEXT  = 13                    ; light green
C_HELP  = 12                    ; grey: the help lines recede

; --- code ---------------------------------------------------------------------

        .segment "CODE"

; BASIC's SYS jumps here: this must stay the first code of the program. The
; player comes next (its scope must be known before the code that uses it).
        jmp start

; --- the music player ------------------------------------------------------------

; lib/sidplay.s, in a scope of its own (sidplay::play_song, ...): its names
; do not clash with the piano's (load_voice, play_note, vctrl...). Its
; instruments are ours (inst_tab, the same 6 bytes), its patterns ours, its
; songs song_buf and pat_song.
songptr = $22                   ; BASIC's temporary pointers, unused here
patptr  = $24
SIDPLAY_ON_NOTE = 1             ; the player lights the keys (on_note)
instruments = inst_tab
        .segment "CODE"
        .scope sidplay
        .include "sidplay.s"
        .endscope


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
        lda #<pats              ; 32 empty patterns ...
        sta dst
        lda #>pats
        sta dst+1
        ldx #>(NPAT*PAT_BYTES)  ; 48 pages
        lda #0
        tay
@c1:    sta (dst),y
        iny
        bne @c1
        inc dst+1
        dex
        bne @c1
        ldx #PAGE_ROWS*6-1      ; ... pattern 00 with the one in ROM
@pat:   lda pattern_init,x
        sta pats,x
        dex
        bpl @pat
        lda #0                  ; pattern 00 on the tracker screen
        sta cur_pat
        jsr set_base
        ldx #MAX_POS-1          ; the song: one position, pattern 00, loop
@ord:   lda #0
        sta ord_pat,x
        sta ord_speed,x
        dex
        bpl @ord
        lda #1
        sta song_len
        lda #0
        sta song_loop
        sta spos
        sta scol
        sta spos_play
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
        jsr sidplay::sound_init ; the player's state (and a silent SID) ...
        jsr draw_screen
        jsr apply_patch         ; ... then our filter and volume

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
        lda disk_req            ; save or open, asked on the song screen
        beq @nodisk
        jsr do_disk
@nodisk:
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
        cmp #SCR_TRACKER
        beq @tracker
        cmp #SCR_SONG
        beq @song
        jsr draw_params
        jsr draw_voices
        jsr draw_keys
        jmp main
@tracker:
        jsr draw_tracker
        jmp main
@song:  jsr draw_song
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
        lda prompt              ; a file name is being typed: only that
        beq @normal
        jsr handle_prompt
        jmp @edge
@normal:
        jsr handle_global
        lda screen
        cmp #SCR_TRACKER
        beq @tracker
        cmp #SCR_SONG
        beq @song
        jsr handle_ui
        jsr scan_piano
        jsr update_voices
        jmp @edge
@tracker:
        jsr handle_tracker
        jmp @seq
@song:  jsr handle_song
@seq:   jsr sequencer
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
        ldx screen              ; piano -> tracker -> song -> piano
        inx
        cpx #3
        bcc @scr
        ldx #SCR_PIANO
@scr:   stx screen
        lda #0
        sta msg
        jsr stop_voices         ; nothing keeps sounding across screens
        lda #1
        sta redraw
        sta patchdirty          ; the piano plays the instrument being edited
@noreturn:
        SKIP_UNLESS_NEW 7, $80, @nostop          ; run/stop: back to BASIC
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
        jsr play_pattern
        jmp @chg
@stop:  jsr stop_voices
@chg:   lda #1
        sta dirty
@nospace:
        SKIP_UNLESS_NEW 5, $20, @nocolon        ; ':' the previous pattern
        lda cur_pat
        beq @nocolon
        dec cur_pat
        jsr pattern_changed
@nocolon:
        SKIP_UNLESS_NEW 6, $04, @nosemi         ; ';' the next pattern
        lda cur_pat
        cmp #NPAT-1
        bcs @nosemi
        inc cur_pat
        jsr pattern_changed
@nosemi:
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

; Speed is the number of frames per row: faster means fewer. A pattern
; playing follows at once (the song takes it at its next start).
faster:
        lda speed
        cmp #2
        bcc @r
        dec speed
        jmp new_speed
@r:     rts

slower:
        lda speed
        cmp #MAX_SPEED
        bcc @up
        rts
@up:    inc speed
new_speed:
        lda playing
        cmp #1
        bne @d
        lda speed
        sta sidplay::mus_speed
@d:     lda #1
        sta dirty
        rts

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

; plen = rows in every pattern. The cursor stays inside; a pattern or the
; song playing stops (the player counts on the old length).
set_length:
        jsr stop_voices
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
        lda rowoff_lo,x
        clc
        adc cur_base
        sta pp
        lda rowoff_hi,x
        adc cur_base+1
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

; --- playing: through the shared player (lib/sidplay.s) -------------------------

; Every frame: while a pattern (playing = 1) or the song (2) plays, the
; player's tick; then the row being played (prow) and, for the song, its
; position (spos_play), for the screen.
sequencer:
        lda playing
        bne @tick
        rts
@tick:  jsr sidplay::music_tick
        lda sidplay::mus_playing
        bne @on
        lda #0                  ; the song stopped by itself (no loop)
        sta playing
        lda #1
        sta dirty
        rts
@on:    lda sidplay::mus_row    ; the row played last: the one before mus_row
        bne @r
        lda sidplay::mus_rows
@r:     sec
        sbc #1
        cmp prow
        beq @pos
        sta prow
        lda #1
        sta dirty
@pos:   lda playing
        cmp #2
        bne @done
        ldx #0                  ; the position whose pattern is at mus_pos
@f:     lda pat_off,x
        cmp sidplay::mus_pos
        beq @got
        inx
        cpx song_len
        bcc @f
        rts
@got:   cpx spos_play
        beq @done
        stx spos_play
        lda #1
        sta dirty
@done:  rts

; Play the tracker's pattern in a loop: song 1 of the player is made of it
; (speed, rows, the pattern, back to it).
play_pattern:
        lda speed
        sta pat_song
        lda plen
        sta pat_song+1
        lda cur_pat
        sta pat_song+2
        lda #sidplay::SONG_LOOP
        sta pat_song+3
        lda #0
        sta pat_song+4
        lda #1
        jsr sidplay::play_song  ; the first row plays in this frame
        lda #1
        sta playing
        rts

; The tracker shows another pattern.
pattern_changed:
        jsr set_base
        lda #1
        sta dirty
        lda playing             ; playing: go on with the new one
        beq @r
        jmp play_pattern
@r:     rts

; cur_base = where pattern cur_pat starts.
set_base:
        ldx cur_pat
        lda pattern_lo,x
        sta cur_base
        lda pattern_hi,x
        sta cur_base+1
        rts

; The player calls these (SIDPLAY_ON_NOTE): a row starts note A on voice X,
; or releases voice X. They light the keys and the voices on the screen.
; Keep A and X.
on_note:
        sta voicenote,x
        pha
        lda #0
        sta voicekey,x          ; busy (the tracker has no piano key)
        lda #1
        sta dirty
        pla
        rts

on_note_off:
        pha
        lda #$FF
        sta voicekey,x
        lda #1
        sta dirty
        pla
        rts

; Gate off on the three voices, forget what they played, stop the player.
stop_voices:
        jsr sidplay::stop_music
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

; --- song -------------------------------------------------------------------------

; The song is ord_pat / ord_speed: for each of song_len positions, a pattern
; and a new speed (0: no change). song_loop is the position the end goes
; back to, $FF: the song stops. Its speed at the start is the tracker's
; (speed), its rows per pattern the tracker's too (plen).

; Song screen controls.
handle_song:
        SKIP_UNLESS_NEW 7, $10, @nospace        ; space: play / stop
        lda playing
        beq @play
        jsr stop_voices
        jmp @chg
@play:  jsr start_song
@chg:   lda #1
        sta dirty
@nospace:
        jsr song_cursor
        SKIP_UNLESS_NEW 5, $01, @noplus         ; + and -: the value at the cursor
        lda #1
        jsr song_value
@noplus:
        SKIP_UNLESS_NEW 5, $08, @nominus
        lda #$FF
        jsr song_value
@nominus:
        SKIP_UNLESS_NEW 0, $01, @nodel          ; del: delete, inst: insert
        lda shiftflag
        beq @del
        jsr insert_pos
        jmp @nodel
@del:   jsr delete_pos
@nodel:
        SKIP_UNLESS_NEW 0, $10, @nof1           ; f1 f3: speed, f5 f7: positions
        jsr faster
@nof1:  SKIP_UNLESS_NEW 0, $20, @nof3
        jsr slower
@nof3:  SKIP_UNLESS_NEW 0, $40, @nof5
        jsr fewer_pos
@nof5:  SKIP_UNLESS_NEW 0, $08, @nof7
        jsr more_pos
@nof7:  SKIP_UNLESS_NEW 5, $04, @nol            ; l: the loop
        jsr song_edit
        lda song_loop
        cmp spos
        bne @setl
        lda #$FF                ; already there: the song stops instead
        bne @l
@setl:  lda spos
@l:     sta song_loop
@nol:   SKIP_UNLESS_NEW 1, $20, @nos            ; s: save, o: open
        lda #1
        bne @prompt
@nos:   SKIP_UNLESS_NEW 4, $40, @noo
        lda #2
@prompt:
        sta prompt
        jsr stop_voices
        lda #0
        sta msg
        lda #1
        sta dirty
        rts
@noo:   SKIP_UNLESS_NEW 1, $40, @noe            ; e: edit the pattern
        jsr stop_voices
        ldx spos
        lda ord_pat,x
        sta cur_pat
        jsr set_base
        lda #SCR_TRACKER
        sta screen
        lda #1
        sta redraw
@noe:   rts

; Any change to the song stops it (the player has a copy of it).
song_edit:
        lda playing
        beq @r
        jsr stop_voices
@r:     lda #1
        sta dirty
        rts

; Cursor keys, with auto repeat: up/down the positions, left/right the two
; columns (pattern, speed).
song_cursor:
        lda keys
        and #$84
        beq @done
        sta tmp
        lda prev
        and #$84
        eor #$FF
        and tmp
        beq @held
        lda #15
        sta repeat
        bne @fire
@held:  dec repeat
        bne @done
        lda #3
        sta repeat
@fire:  lda keys
        and #$80
        beq @lr
        lda shiftflag
        bne @up
        ldx spos                ; down: the last position goes to the first
        inx
        cpx song_len
        bcc @st
        ldx #0
        beq @st
@up:    ldx spos                ; up: the first goes to the last
        bne @dec
        ldx song_len
@dec:   dex
@st:    stx spos
        jmp @moved
@lr:    lda scol
        eor #1
        sta scol
@moved: lda #1
        sta dirty
@done:  rts

; Add A (+1 or -1) to the pattern (0 to NPAT-1) or the speed (0 = no
; change, to MAX_SPEED) at the cursor.
song_value:
        sta tmp
        jsr song_edit
        ldx spos
        lda scol
        bne @speed
        lda ord_pat,x
        clc
        adc tmp
        bmi @r                  ; below 0
        cmp #NPAT
        bcs @r
        sta ord_pat,x
@r:     rts
@speed: lda ord_speed,x
        clc
        adc tmp
        bmi @r
        cmp #MAX_SPEED+1
        bcs @r
        sta ord_speed,x
        rts

; Delete the cursor's position (a song keeps one at least).
delete_pos:
        jsr song_edit
        lda song_len
        cmp #2
        bcc @r
        ldx spos
@sh:    lda ord_pat+1,x         ; the following ones move up
        sta ord_pat,x
        lda ord_speed+1,x
        sta ord_speed,x
        inx
        cpx song_len
        bcc @sh
        dec song_len
        lda song_loop           ; the loop follows its position
        cmp #$FF
        beq @fix
        cmp spos
        beq @fix
        bcc @fix
        dec song_loop
@fix:   jmp fix_song
@r:     rts

; Insert a copy of the cursor's position before it.
insert_pos:
        jsr song_edit
        lda song_len
        cmp #MAX_POS
        bcs @r
        ldx song_len
@sh:    lda ord_pat-1,x         ; the following ones move down
        sta ord_pat,x
        lda ord_speed-1,x
        sta ord_speed,x
        dex
        cpx spos
        beq @done
        bcs @sh
@done:  inc song_len
        lda song_loop
        cmp #$FF
        beq @r
        cmp spos
        bcc @r
        inc song_loop
@r:     rts

; f5: one position less, at the end. f7: one more, the pattern after the
; last one.
fewer_pos:
        jsr song_edit
        lda song_len
        cmp #2
        bcc @r
        dec song_len
        jmp fix_song
@r:     rts

more_pos:
        jsr song_edit
        ldx song_len
        cpx #MAX_POS
        bcs @r
        lda ord_pat-1,x
        clc
        adc #1
        cmp #NPAT
        bcc @p
        lda #NPAT-1
@p:     sta ord_pat,x
        lda #0
        sta ord_speed,x
        inc song_len
@r:     rts

; The cursor and the loop stay inside the song.
fix_song:
        lda spos
        cmp song_len
        bcc @l
        ldx song_len
        dex
        stx spos
@l:     lda song_loop
        cmp #$FF
        beq @r
        cmp song_len
        bcc @r
        ldx song_len
        dex
        stx song_loop
@r:     rts

; Build the song for the player in song_buf: speed, rows per pattern, the
; positions (SONG_SPEED and the speed where it changes), and the end:
; SONG_LOOP or SONG_STOP. If the speed changes anywhere, the loop's
; position also says its speed, so that every turn sounds the same.
; ent_off[i] is where position i starts in song_buf, pat_off[i] where its
; pattern is, eff_speed[i] its speed.
build_song:
        lda speed
        sta song_buf
        sta effsp
        lda plen
        sta song_buf+1
        lda #0                  ; any change of speed?
        ldx song_len
        dex
@any:   ora ord_speed,x
        dex
        bpl @any
        sta changes
        ldy #2
        ldx #0
@p:     tya
        sta ent_off,x
        lda ord_speed,x
        beq @nosp
        sta effsp
        bne @emit               ; always taken
@nosp:  lda changes
        beq @pat
        cpx song_loop
        bne @pat
@emit:  lda #sidplay::SONG_SPEED
        sta song_buf,y
        iny
        lda effsp
        sta song_buf,y
        iny
@pat:   lda effsp
        sta eff_speed,x
        tya
        sta pat_off,x
        lda ord_pat,x
        sta song_buf,y
        iny
        inx
        cpx song_len
        bne @p
        lda song_loop
        cmp #$FF
        beq @stop
        tax
        lda #sidplay::SONG_LOOP
        sta song_buf,y
        iny
        lda ent_off,x           ; the player counts from the first pattern
        sec
        sbc #2
        sta song_buf,y
        rts
@stop:  lda #sidplay::SONG_STOP
        sta song_buf,y
        rts

; Play the song from the cursor's position.
start_song:
        jsr build_song
        lda #0
        jsr sidplay::play_song
        ldx spos                ; jump to the cursor's position, at its speed
        stx spos_play
        lda ent_off,x
        sta sidplay::mus_pos
        lda eff_speed,x
        sta sidplay::mus_speed
        jsr sidplay::start_pattern
        lda #2
        sta playing
        rts

; --- disk ---------------------------------------------------------------------------

; On the song screen `s` saves and `o` opens a song: a SEQ file on drive 8
; (a disk, the Kung Fu Flash, an SD2IEC) with everything the tracker has:
;
;   12 bytes  "spt1" (the mark of a song file), speed, length in pages of
;             16 rows, positions, loop ($FF: stop), patterns saved, 3 zeros
;   64 + 64   the positions' patterns and speeds
;   48        the 8 instruments
;   then the patterns 00 ... (patterns saved - 1), rows x 6 bytes each
;
; Only the patterns up to the last one that is not empty are saved.
; tools/sidpiano/song.py turns such a file into a songs.s, and back.
;
; The name is typed on the song screen (handle_prompt, in the IRQ); the
; disk work is done by the main loop (do_disk), with the raster interrupt
; off: the KERNAL's serial bus needs no interrupt, and nothing else may
; touch the keyboard, the SID or the song meanwhile.

; Write / read len bytes of addr to / from the open file.
.macro WRITE addr, len
        lda #<addr
        sta src
        lda #>addr
        sta src+1
        lda #<(len)
        sta cnt
        lda #>(len)
        sta cnt+1
        jsr write_block
.endmacro

.macro READ addr, len
        lda #<addr
        sta dst
        lda #>addr
        sta dst+1
        lda #<(len)
        sta cnt
        lda #>(len)
        sta cnt+1
        jsr read_block
.endmacro

; The IRQ while the name is typed: letters, digits, space, - and .;
; del removes the last one, return does it, run/stop gives up.
handle_prompt:
        SKIP_UNLESS_NEW 0, $02, @noret          ; return
        lda fname_len
        beq @noret
        lda prompt
        sta disk_req
        lda #0
        sta prompt
        lda #1
        sta dirty
        rts
@noret: SKIP_UNLESS_NEW 7, $80, @nostop         ; run/stop: no
        lda #0
        sta prompt
        sta msg
        lda #1
        sta dirty
        rts
@nostop:
        SKIP_UNLESS_NEW 0, $01, @nodel          ; del
        lda fname_len
        beq @nodel
        dec fname_len
        lda #1
        sta dirty
@nodel: ldx #NTYPE-1            ; a new key of the table: its character
@k:     ldy type_col,x
        lda keys,y
        and type_mask,x
        beq @next
        lda prev,y
        and type_mask,x
        bne @next
        ldy fname_len
        cpy #NAME_MAX
        bcs @next
        lda type_char,x
        sta fname,y
        inc fname_len
        lda #1
        sta dirty
@next:  dex
        bpl @k
        rts

; The main loop: the disk work asked by the prompt (1 save, 2 open).
do_disk:
        lda disk_req
        sta disk_op
        lda #0
        sta disk_req
        sta VIC_IRQMASK         ; no raster interrupt meanwhile
        lda #$FF
        sta VIC_IRQFLAG
        jsr stop_voices
        lda disk_op
        cmp #1
        bne @open
        jsr save_song
        jmp @done
@open:  jsr load_song
@done:  jsr close_all
        lda #$FF
        sta VIC_IRQFLAG
        lda #$01
        sta VIC_IRQMASK
        lda #1
        sta redraw              ; all of the screen again
        rts

; Save: scratch the old file, write the new one, read the drive's answer.
save_song:
        jsr pack_header
        lda #0                  ; "s0:" + name: the old one goes
        sta fcmd_len
        lda #<s_scratch
        ldy #>s_scratch
        ldx #3
        jsr fcmd_add
        jsr fcmd_name
        jsr open_cmd
        bcc @drive
        jmp not_answering
@drive: jsr read_err            ; (62: there was none, fine)
        jsr fcmd_name_only      ; name + ",s,w"
        lda #<s_write
        ldy #>s_write
        ldx #4
        jsr fcmd_add
        jsr open_file
        bcc @o
        jmp not_answering
@o:     jsr read_err
        bcc @w
        jmp show_err
@w:     ldx #LF_FILE
        jsr CHKOUT
        bcc @w2
        jmp not_answering
@w2:    WRITE hdr, 12
        WRITE ord_pat, MAX_POS
        WRITE ord_speed, MAX_POS
        WRITE inst_tab, NINST*INST_SIZE
        ldx #0                  ; the patterns: plen rows of 6 bytes each
@p:     cpx hdr+H_NPAT
        beq @end
        stx pnum
        lda pattern_lo,x
        sta src
        lda pattern_hi,x
        sta src+1
        jsr pat_bytes
        jsr write_block
        ldx pnum
        inx
        bne @p
@end:   jsr CLRCHN
        lda #LF_FILE
        jsr CLOSE
        jsr read_err
        bcc @ok
        jmp show_err
@ok:    lda #M_SAVED
        sta msg
        rts

; Open: read the header first; only a song file replaces the song.
load_song:
        lda #0                  ; the command channel, no command
        sta fcmd_len
        jsr open_cmd
        bcc @drive
        jmp not_answering
@drive: lda #$53                ; SEQ first ...
        sta rtype
@again: jsr fcmd_name_only      ; name + ",s,r" (or ",p,r")
        lda #$2C
        sta rmode
        sta rmode+2
        lda rtype
        sta rmode+1
        lda #$52
        sta rmode+3
        lda #<rmode
        ldy #>rmode
        ldx #4
        jsr fcmd_add
        jsr open_file
        bcc @o
        jmp not_answering
@o:     jsr read_err
        bcc @r
        lda errbuf              ; 64, file type mismatch: a PRG. A file
        cmp #$36                ; copied from the Mac to the SD card of the
        bne @err                ; Kung Fu Flash or an SD2IEC has no type,
        lda errbuf+1            ; and the drive lists it as PRG; one saved
        cmp #$34                ; there by the tracker too.
        bne @err
        lda rtype
        cmp #$50
        beq @err
        lda #LF_FILE            ; ... then PRG
        jsr CLOSE
        lda #$50
        sta rtype
        jmp @again
@err:   jmp show_err            ; 62, file not found...
@r:     ldx #LF_FILE
        jsr CHKIN
        bcc @r2
        jmp not_answering
@r2:    lda #0
        sta STATUS
        READ hdr, 12
        bcc @h
        jmp load_bad
@h:     jsr check_header
        bcc @rd
        jmp load_bad
@rd:    jsr clear_pats          ; from here on the song is replaced
        READ ord_pat, MAX_POS
        bcs @sh
        READ ord_speed, MAX_POS
        bcs @sh
        READ inst_tab, NINST*INST_SIZE
        bcc @pp
@sh:    jmp load_short
@pp:
        lda hdr+H_PAGES         ; the length of the patterns, for pat_bytes
        sta npages
        asl
        asl
        asl
        asl
        sta plen
        ldx #0
@p:     cpx hdr+H_NPAT
        beq @end
        stx pnum
        lda pattern_lo,x
        sta dst
        lda pattern_hi,x
        sta dst+1
        jsr pat_bytes
        jsr read_block
        bcs load_short
        ldx pnum
        inx
        bne @p
@end:   jsr unpack_header
        lda #M_LOADED
        sta msg
        rts
load_bad:
        lda #M_NOTSONG
        sta msg
        rts
load_short:
        jsr unpack_header       ; what was read is kept
        lda #M_SHORT
        sta msg
        rts

; cnt = plen * 6: the bytes of a pattern in the file.
pat_bytes:
        lda plen
        asl
        sta cnt
        lda #0
        rol
        sta cnt+1               ; plen * 2 ...
        lda cnt
        asl
        sta tmp2
        lda cnt+1
        rol
        sta tmp2+1              ; ... plen * 4
        lda cnt
        clc
        adc tmp2
        sta cnt
        lda cnt+1
        adc tmp2+1
        sta cnt+1
        rts

; The header of the song in memory, and the last pattern that is used.
pack_header:
        ldx #3
@m:     lda song_mark,x
        sta hdr,x
        dex
        bpl @m
        lda speed
        sta hdr+H_SPEED
        lda npages
        sta hdr+H_PAGES
        lda song_len
        sta hdr+H_LEN
        lda song_loop
        sta hdr+H_LOOP
        lda #0
        sta hdr+9
        sta hdr+10
        sta hdr+11
        ldx #NPAT               ; patterns saved: up to the last non-empty
@pat:   dex
        bmi @none
        stx pnum
        lda pattern_lo,x
        sta src
        lda pattern_hi,x
        sta src+1
        jsr pat_bytes
        ldy #0
@b:     lda (src),y
        bne @found
        inc src
        bne @c
        inc src+1
@c:     lda cnt
        bne @d
        dec cnt+1
@d:     dec cnt
        lda cnt
        ora cnt+1
        bne @b
        ldx pnum
        jmp @pat
@found: ldx pnum
        inx
        stx hdr+H_NPAT
        rts
@none:  lda #0
        sta hdr+H_NPAT
        rts

; C = 1 if hdr is not the header of a song file.
check_header:
        ldx #3
@m:     lda hdr,x
        cmp song_mark,x
        bne @bad
        dex
        bpl @m
        lda hdr+H_SPEED         ; speed 1-16
        beq @bad
        cmp #MAX_SPEED+1
        bcs @bad
        lda hdr+H_PAGES         ; 1-4 pages
        beq @bad
        cmp #MAX_PAGES+1
        bcs @bad
        lda hdr+H_LEN           ; 1-64 positions
        beq @bad
        cmp #MAX_POS+1
        bcs @bad
        lda hdr+H_LOOP          ; a position, or $FF
        cmp #$FF
        beq @l
        cmp hdr+H_LEN
        bcs @bad
@l:     lda hdr+H_NPAT          ; 0-32 patterns
        cmp #NPAT+1
        bcs @bad
        clc
        rts
@bad:   sec
        rts

; The song read: its speed, length, positions, loop; the tracker on
; pattern 00, the instrument being edited loaded again.
unpack_header:
        lda hdr+H_SPEED
        sta speed
        lda hdr+H_PAGES
        sta npages
        lda hdr+H_LEN
        sta song_len
        lda hdr+H_LOOP
        sta song_loop
        jsr set_length          ; plen, the cursor inside
        lda #0
        sta cur_pat
        sta spos
        sta crow
        jsr set_base
        jsr load_inst           ; param_val = instrument inst_cur
        lda #1
        sta patchdirty
        rts

clear_pats:
        lda #<pats
        sta dst
        lda #>pats
        sta dst+1
        ldx #>(NPAT*PAT_BYTES)
        lda #0
        tay
@c:     sta (dst),y
        iny
        bne @c
        inc dst+1
        dex
        bne @c
        rts

; Write cnt bytes from (src) to the open file.
write_block:
        ldy #0
@l:     lda cnt
        ora cnt+1
        beq @r
        lda (src),y
        jsr CHROUT
        inc src
        bne @s
        inc src+1
@s:     lda cnt
        bne @d
        dec cnt+1
@d:     dec cnt
        jmp @l
@r:     rts

; Read cnt bytes from the open file to (dst). C = 1 if the file ends first.
read_block:
        ldy #0
@l:     lda cnt
        ora cnt+1
        beq @ok
        lda STATUS              ; the end was the byte before: short
        bne @short
        jsr CHRIN
        ldy #0
        sta (dst),y
        inc dst
        bne @s
        inc dst+1
@s:     lda cnt
        bne @d
        dec cnt+1
@d:     dec cnt
        jmp @l
@ok:    clc
        rts
@short: sec
        rts

; fcmd: what goes to SETNAM. fcmd_add appends X bytes from A/Y (low/high).
fcmd_add:
        sta src
        sty src+1
        stx tmp
        ldy #0
@c:     cpy tmp
        beq @r
        lda (src),y
        ldx fcmd_len
        sta fcmd,x
        inc fcmd_len
        iny
        bne @c
@r:     rts

fcmd_name_only:
        lda #0
        sta fcmd_len
fcmd_name:
        lda #<fname
        ldy #>fname
        ldx fname_len
        jmp fcmd_add

; Open the command channel (15) with fcmd as its command. C = 1: no drive.
open_cmd:
        lda #LF_CMD
        ldx #DEVICE
        ldy #15
        jsr SETLFS
        jmp open_named

; Open fcmd as file 2 (secondary address 2). C = 1: no drive.
open_file:
        lda #LF_FILE
        ldx #DEVICE
        ldy #2
        jsr SETLFS
open_named:
        lda fcmd_len
        ldx #<fcmd
        ldy #>fcmd
        jsr SETNAM
        jsr OPEN
        bcs @no
        lda STATUS
        bmi @no                 ; bit 7: device not present
        clc
        rts
@no:    sec
        rts

; The drive's message ("62,FILE NOT FOUND,00,00") into errbuf, as screen
; codes. C = 1 if it is an error (20 or more) or there is no answer.
read_err:
        ldx #LF_CMD
        jsr CHKIN
        bcs @none
        lda #0
        sta STATUS
        ldx #0
@c:     jsr CHRIN
        cmp #$0D
        beq @end
        cmp #$40                ; PETSCII letters -> screen codes
        bcc @s
        and #$3F
@s:     sta errbuf,x
        inx
        lda STATUS
        bne @end
        cpx #ERR_MAX
        bcc @c
@end:   stx err_len
        jsr CLRCHN
        lda err_len
        cmp #2
        bcc @none
        lda errbuf              ; the first digit: 2 or more is an error
        and #$0F
        cmp #2
        rts
@none:  jsr CLRCHN
        lda #0
        sta err_len
        sec
        rts

close_all:
        jsr CLRCHN
        lda #LF_FILE
        jsr CLOSE
        lda #LF_CMD
        jmp CLOSE

not_answering:
        lda #M_NODRIVE
        sta msg
        rts

show_err:
        lda err_len
        beq not_answering
        lda #M_DRIVE            ; the drive's own words
        sta msg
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
        cmp #SCR_TRACKER
        beq @tracker
        cmp #SCR_SONG
        beq @song
        jmp draw_static
@tracker:
        jmp draw_static_tracker
@song:  jmp draw_static_song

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
        HELP 24, 1, k_return, 6, a_song
        HELP 24, 15, k_plus, 3, a_oct
        HELP 24, 24, k_eq, 1, a_off
        HELP 24, 31, k_stop, 4, a_quit
        HELP 11, 30, k_f1, 2, a_faster
        HELP 12, 30, k_f3, 2, a_slower
        HELP 13, 30, k_f5, 2, a_shorter
        HELP 14, 30, k_f7, 2, a_longer
        HELP 15, 30, k_ctrl, 4, a_18
        PUTS 16, 30, s_instrument
        HELP 17, 30, k_colon, 3, a_pat
        lda #C_HELP             ; the keys of the panel are passive too
        ldx #9
@g:     sta COLORRAM+11*40+30,x
        sta COLORRAM+12*40+30,x
        sta COLORRAM+13*40+30,x
        sta COLORRAM+14*40+30,x
        sta COLORRAM+15*40+30,x
        sta COLORRAM+16*40+30,x
        sta COLORRAM+17*40+30,x
        dex
        bpl @g
        jmp draw_kbd

; Everything that never changes on the song screen.
draw_static_song:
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
        ldx #3
@val:   sta COLORRAM+5*40+36,x
        sta COLORRAM+6*40+36,x
        sta COLORRAM+7*40+36,x
        sta COLORRAM+8*40+36,x
        dex
        bpl @val
        PUTS 0, 7, s_stitle
        PUTS 2, 1, s_shead
        PUTS 5, 28, s_speed
        PUTS 6, 28, s_rows
        PUTS 7, 28, s_length
        PUTS 8, 28, s_loop
        lda #C_HELP             ; the help: rows 22 to 24, and the panel's keys
        ldx #119
@h:     sta COLORRAM+22*40,x
        dex
        bpl @h
        ldx #11
@g:     sta COLORRAM+11*40+28,x
        sta COLORRAM+12*40+28,x
        sta COLORRAM+13*40+28,x
        sta COLORRAM+14*40+28,x
        dex
        bpl @g
        HELP 11, 28, k_f1, 2, a_faster
        HELP 12, 28, k_f3, 2, a_slower
        HELP 13, 28, k_f5, 2, a_fewer
        HELP 14, 28, k_f7, 2, a_more
        HELP 22, 1, k_space, 5, a_playstop
        HELP 22, 18, k_crsr, 4, a_move
        HELP 22, 29, k_plus, 3, a_value
        HELP 23, 1, k_instdel, 8, a_pos
        HELP 23, 15, k_l, 1, a_loop
        HELP 23, 23, k_e, 1, a_edit
        HELP 24, 1, k_return, 6, a_piano
        HELP 24, 15, k_s, 1, a_save
        HELP 24, 22, k_o, 1, a_open
        HELP 24, 31, k_stop, 4, a_quit
        rts

; The song screen: the positions, a page of 16, and the side panel.
draw_song:
        lda spos                ; the page of the cursor, or of the
        ldx playing             ; position playing while the song plays
        cpx #2
        bne @page
        lda spos_play
@page:  and #$F0
        sta dbase
        lda #0
        sta pidx
@row:   lda dbase
        clc
        adc pidx
        sta prr
        lda pidx
        clc
        adc #SROW0
        tay
        lda row_lo,y
        sta dst
        sta cdst
        lda row_hi,y
        sta dst+1
        clc
        adc #>(COLORRAM - SCREEN)
        sta cdst+1
        lda #0                  ; a clean line, columns 1 to 25
        sta cvs
        sta lock
        lda #C_TEXT
        sta ccol
        ldy #1
@cl:    lda #$20
        jsr putc
        cpy #26
        bne @cl
        lda prr
        cmp song_len
        bcc @pos
        bne @nextj
        jmp @end                ; the line after the last position
@nextj: jmp @next

@pos:   lda #0                  ; the position playing: a yellow band
        sta rvs
        lda playing
        cmp #2
        bne @num
        lda prr
        cmp spos_play
        bne @num
        lda #$80
        sta rvs
        sta cvs
        lda #KEY_ON
        sta lock
        ldy #1
@band:  lda #$20
        jsr putc
        cpy #13
        bne @band
@num:   lda rvs                 ; the position's number, white
        sta cvs
        lda #1
        sta ccol
        lda prr
        jsr dec2
        pha
        txa
        ldy #1
        jsr putc
        pla
        jsr putc
        lda #0                  ; the pattern, column 0 of the cursor
        jsr field
        ldx prr
        lda ord_pat,x
        jsr dec2
        pha
        txa
        ldy #6
        jsr putc
        pla
        jsr putc
        lda #1                  ; the speed, column 1: "--" if no change
        jsr field
        ldy #10
        ldx prr
        lda ord_speed,x
        bne @sp
        lda #$2D
        jsr putc
        lda #$2D
        jsr putc
        jmp @loopm
@sp:    jsr dec2
        pha
        txa
        jsr putc
        pla
        jsr putc
@loopm: lda prr                 ; "<- loop" where the end goes back to
        cmp song_loop
        bne @next
        lda #0
        sta cvs
        sta lock
        lda #3
        sta ccol
        ldx #0
        ldy #14
@lm:    lda s_loopmark,x
        beq @next
        jsr putc
        inx
        bne @lm
        jmp @next

@end:   lda #0                  ; "end  loop" or "end  stop", grey
        sta cvs
        sta lock
        lda #C_HELP
        sta ccol
        ldx #0
        ldy #1
@e:     lda s_endline,x
        beq @e2
        jsr putc
        inx
        bne @e
@e2:    lda song_loop
        cmp #$FF
        bne @next
        ldx #0
        ldy #6
@e3:    lda s_endstop,x
        beq @next
        jsr putc
        inx
        bne @e3

@next:  inc pidx
        lda pidx
        cmp #PAGE_ROWS
        beq @panel
        jmp @row

@panel: lda playing             ; "> play" in yellow, "  stop" in grey
        cmp #2
        beq @on
        PUTS 3, 28, s_stop
        lda #C_HELP
        bne @pc                 ; always taken
@on:    PUTS 3, 28, s_play
        lda #KEY_ON
@pc:    ldx #5
@pcl:   sta COLORRAM+3*40+28,x
        dex
        bpl @pcl
        lda speed
        jsr dec2
        stx SCREEN+5*40+37
        sta SCREEN+5*40+38
        lda plen
        jsr dec2
        stx SCREEN+6*40+37
        sta SCREEN+6*40+38
        lda song_len
        jsr dec2
        stx SCREEN+7*40+37
        sta SCREEN+7*40+38
        lda song_loop
        cmp #$FF
        bne @lp
        lda #$2D                ; no loop: "--"
        sta SCREEN+8*40+37
        sta SCREEN+8*40+38
        jmp draw_msg
@lp:    jsr dec2
        stx SCREEN+8*40+37
        sta SCREEN+8*40+38
        jmp draw_msg

; The message row: the name being typed, or what the disk did.
draw_msg:
        lda row_lo+MSG_ROW
        sta dst
        sta cdst
        lda row_hi+MSG_ROW
        sta dst+1
        clc
        adc #>(COLORRAM - SCREEN)
        sta cdst+1
        lda #0
        sta cvs
        sta lock
        lda #1                  ; white
        sta ccol
        ldy #1
@cl:    lda #$20
        jsr putc
        cpy #39
        bne @cl
        ldy #1
        lda prompt
        beq @msg
        cmp #1                  ; "save as: " or "open: ", the name, a block
        bne @po
        ldx #<p_save
        lda #>p_save
        bne @pt                 ; always taken
@po:    ldx #<p_open
        lda #>p_open
@pt:    jsr putstr
        ldx #0
@n:     cpx fname_len
        beq @cur
        lda fname,x
        cmp #$40                ; PETSCII letters -> screen codes
        bcc @nc
        and #$3F
@nc:    jsr putc
        inx
        bne @n
@cur:   lda #$A0                ; the cursor: a reverse space
        jsr putc
        rts
@msg:   ldx msg
        beq @r
        lda msg_hi-1,x          ; putstr: X low, A high
        pha
        lda msg_lo-1,x
        tax
        pla
        jsr putstr
        lda msg
        cmp #M_DRIVE
        bne @r
        ldx #0                  ; the drive's own words
@e:     cpx err_len
        beq @r
        lda errbuf,x
        jsr putc
        inx
        bne @e
@r:     rts

; Put the zero terminated string at X (low) / A (high) with putc, from
; column Y on.
putstr:
        stx src
        sta src+1
        sty dtmp
        ldy #0
@c:     lda (src),y
        beq @r
        sty pnum2
        ldy dtmp
        jsr putc
        sty dtmp
        ldy pnum2
        iny
        bne @c
@r:     ldy dtmp
        rts

; Before drawing column A of the row prr: the cursor makes it a white block,
; the band of the position playing a yellow one, else plain (ccol).
field:
        sta dtmp
        lda rvs
        sta cvs
        beq @plain
        lda #KEY_ON
@plain: sta lock
        lda #C_TEXT
        sta ccol
        lda prr
        cmp spos
        bne @r
        lda dtmp
        cmp scol
        bne @r
        lda #$80
        sta cvs
        lda #1
        sta lock
@r:     rts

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

; Side panel: play state, speed, current row; the pattern's number in the
; title.
draw_panel:
        lda cur_pat
        jsr dec2
        stx SCREEN+29
        sta SCREEN+30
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
        lda rowoff_lo,x
        clc
        adc cur_base
        sta dpp
        lda rowoff_hi,x
        adc cur_base+1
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

rowoff_lo:                      ; where each row starts in a pattern
        .repeat MAX_ROWS, r
        .byte <(r*6)
        .endrepeat
rowoff_hi:
        .repeat MAX_ROWS, r
        .byte >(r*6)
        .endrepeat

; For the player (lib/sidplay.s): the address of each pattern, and the two
; songs it plays: 0 the song (built in song_buf), 1 one pattern in a loop.
pattern_lo:
        .repeat NPAT, n
        .byte <(pats + n*PAT_BYTES)
        .endrepeat
pattern_hi:
        .repeat NPAT, n
        .byte >(pats + n*PAT_BYTES)
        .endrepeat
song_lo:
        .byte <song_buf, <pat_song
song_hi:
        .byte >song_buf, >pat_song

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
        STR a_song, "song"
        STR k_colon, ":/;"
        STR a_pat, "pat"
        STR s_stitle, "sid tracker - song"
        STR s_shead, "pos  pat  speed"
        STR s_rows, "rows"
        STR s_loop, "loop"
        STR s_loopmark, "<- loop"
        STR s_endline, "end"
        STR s_endstop, "stop"
        STR a_fewer, "fewer"
        STR a_more, "more"
        STR a_value, "value"
        STR k_instdel, "inst/del"
        STR a_pos, "pos"
        STR k_l, "l"
        STR a_loop, "loop"
        STR k_e, "e"
        STR k_s, "s"
        STR a_save, "save"
        STR k_o, "o"
        STR a_open, "open"
        STR p_save, "save as: "
        STR p_open, "open: "
        STR m_saved, "saved"
        STR m_loaded, "loaded"
        STR m_notsong, "not a song file"
        STR m_short, "the file is too short: read in part"
        STR m_nodrive, "drive 8 is not answering"
        STR m_disk, "disk: "
msg_lo: .byte <m_saved, <m_loaded, <m_notsong, <m_short, <m_nodrive, <m_disk
msg_hi: .byte >m_saved, >m_loaded, >m_notsong, >m_short, >m_nodrive, >m_disk

; The song file: its mark, and the words for the drive (PETSCII)
song_mark:
        .byte $53, $50, $54, $31        ; "SPT1"
s_scratch:
        .byte $53, $30, $3A             ; "S0:"
s_write:
        .byte $2C, $53, $2C, $57        ; ",S,W"

; The keys of a file name: matrix column, row mask, PETSCII character
NTYPE = 39
type_col:
        .byte 1, 3, 2, 2, 1, 2, 3, 3, 4, 4, 4, 5, 4, 4, 4, 5    ; a-p
        .byte 7, 2, 1, 2, 3, 3, 1, 2, 3, 1                      ; q-z
        .byte 4, 7, 7, 1, 1, 2, 2, 3, 3, 4                      ; 0-9
        .byte 7, 5, 5                                           ; space - .
type_mask:
        .byte $04, $10, $10, $04, $40, $20, $04, $20, $02, $04, $20, $04, $10, $80, $40, $02
        .byte $40, $02, $20, $40, $40, $80, $02, $80, $02, $10
        .byte $08, $01, $08, $01, $08, $01, $08, $01, $08, $01
        .byte $10, $08, $10
type_char:
        .byte $41, $42, $43, $44, $45, $46, $47, $48, $49, $4A, $4B, $4C, $4D, $4E, $4F, $50
        .byte $51, $52, $53, $54, $55, $56, $57, $58, $59, $5A
        .byte $30, $31, $32, $33, $34, $35, $36, $37, $38, $39
        .byte $20, $2D, $2E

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

cur_pat:    .res 1              ; the pattern on the tracker screen ...
cur_base:   .res 2              ; ... and where it starts
npages:     .res 1              ; the patterns' length in pages of 16 rows ...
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

; The disk
prompt:     .res 1              ; a name is being typed: 1 save, 2 open
disk_req:   .res 1              ; ... and is done: the main loop's work
disk_op:    .res 1
msg:        .res 1              ; the message of the song screen (M_*)
fname:      .res NAME_MAX       ; the file name (PETSCII) ...
fname_len:  .res 1
fcmd:       .res NAME_MAX+4     ; ... what goes to SETNAM ("s0:" + name...)
fcmd_len:   .res 1
errbuf:     .res ERR_MAX        ; the drive's message, as screen codes
err_len:    .res 1
hdr:        .res 12             ; the header of the song file
rmode:      .res 4              ; ",S,R" or ",P,R"
rtype:      .res 1              ; $53 S or $50 P
cnt:        .res 2              ; bytes to read or write
tmp2:       .res 2
pnum:       .res 1
pnum2:      .res 1

; The song
song_len:   .res 1              ; positions
song_loop:  .res 1              ; the position the end goes back to, $FF: stop
spos:       .res 1              ; cursor: position ...
scol:       .res 1              ; ... and column (0 pattern, 1 speed)
spos_play:  .res 1              ; the position playing
changes:    .res 1              ; build_song: the speed changes somewhere
effsp:      .res 1              ; build_song: the speed so far
ord_pat:    .res MAX_POS        ; each position's pattern ...
ord_speed:  .res MAX_POS        ; ... and its new speed (0: no change)
ent_off:    .res MAX_POS        ; where each position starts in song_buf ...
pat_off:    .res MAX_POS        ; ... where its pattern is ...
eff_speed:  .res MAX_POS        ; ... and its speed
song_buf:   .res 2 + MAX_POS*3 + 2 ; the song for the player: song 0
pat_song:   .res 5              ; one pattern in a loop: song 1

; The 32 patterns: rows of 3 cells of 2 bytes, PAT_BYTES each (64 rows)
pats:       .res NPAT*PAT_BYTES
