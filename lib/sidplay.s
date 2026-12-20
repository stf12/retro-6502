; ---------------------------------------------------------------------------
; sidplay.s - the music player of the C64 programs of this repo
;
; One player for the games, the demos and (one day) the SID piano's tracker,
; whose format it reads:
;   a cell        = 2 bytes: note (0 empty: the voice goes on, $FF note off,
;                   else octave * 12 + semitone + 1, C0 = 1, top C7 = 85)
;                   and instrument (1-8);
;   a row         = 3 cells, one per voice: 6 bytes;
;   an instrument = 6 bytes: waveform (0 triangle, 1 sawtooth, 2 pulse,
;                   3 noise), attack, decay, sustain, release, pulse width
;                   (0-15: the high 4 bits of 12; 8 = square);
;   a song        = speed (frames per row), rows per pattern, then pattern
;                   numbers, and at the end SONG_LOOP n (back to position n,
;                   0 = the first pattern), SONG_STOP or SONG_NEXT s (song s
;                   starts at once). SONG_SPEED f between two patterns
;                   changes the speed from there on.
;
; The program that includes it gives, before the .include:
;   SID                 the chip ($D400)
;   songptr, patptr     two zero page pointers (and sfxptr with SIDPLAY_SFX)
; and somewhere (usually songs.s, after it):
;   instruments         8 instruments of 6 bytes
;   song_lo, song_hi    the address of each song
;   pattern_lo, pattern_hi  the address of each pattern
;   sfx_lo, sfx_hi      with SIDPLAY_SFX: the address of each effect
;
; Options: define these symbols (= 1) before the .include to have them.
;   SIDPLAY_MUSIC_ON    play_song plays only while music_on is 1
;   SIDPLAY_SFX         sound effects on voice 3: play_sfx, sfx_tick. While
;                       an effect plays, the music's voice 3 is skipped, so
;                       the melody and the bass never stop for an effect.
;                       An effect: attack/decay, sustain/release, pulse
;                       width, then frames of (control register, frequency
;                       high byte), then 0.
;   SIDPLAY_HOLD        hold_music: the music waits A frames
;   SIDPLAY_RUSH        mus_rush = 1 plays the rows a frame quicker
;   SIDPLAY_ON_PLAY     the program's on_play is called by play_song first
;   SIDPLAY_ON_PATTERN  the program's on_pattern is called when a pattern
;                       starts (on the bar: e.g. to switch layers)
;   SIDPLAY_GET_CELL    the program's get_cell gives each voice's cell
;                       instead of the pattern (layers); it can end with a
;                       jmp to pattern_cell for the pattern's own
;   SIDPLAY_ON_NOTE     the program's on_note (A = the semitone, X = the
;                       voice) is called when a row starts a note, and
;                       on_note_off (X = the voice) when it releases one;
;                       both keep A and X (e.g. to light the keys of a
;                       piano on the screen)
;
; Entry points: sound_init, play_song (A = song), stop_music, music_tick
; (once per frame); with options hold_music, play_sfx (A = effect),
; sfx_tick (once per frame, before music_tick). mus_song is the song
; playing (it changes at a SONG_NEXT).
; ---------------------------------------------------------------------------

SONG_LOOP  = $FF                ; followed by the position to go back to
SONG_STOP  = $FE
SONG_NEXT  = $FD                ; followed by the next song
SONG_SPEED = $FC                ; followed by the new frames per row

SID_VOL = SID + $18             ; filter mode and volume
V3      = SID + 14              ; voice 3 registers

        .segment "CODE"

; Start song A from its first pattern (with SIDPLAY_MUSIC_ON: nothing, and
; the music stops, if music_on is 0).
play_song:
.ifdef SIDPLAY_ON_PLAY
        jsr on_play
.endif
.ifdef SIDPLAY_HOLD
        ldx #0
        stx mus_hold            ; a new song is never held
.endif
.ifdef SIDPLAY_MUSIC_ON
        ldx music_on
        beq stop_music
.endif
        sta mus_song
        tax
        lda song_lo,x
        sta songptr
        lda song_hi,x
        sta songptr+1
        ldy #0
        lda (songptr),y         ; speed: frames per row
        sta mus_speed
        iny
        lda (songptr),y         ; rows per pattern
        sta mus_rows
        lda #2                  ; the first pattern follows
        sta mus_pos
        jsr start_pattern
        lda #1                  ; the first row plays at the next tick
        sta mus_tick
        rts

; Stop the music: no more rows; the voices go to their release phase
; (voice 3 not, if an effect has it).
stop_music:
        lda #0
        sta mus_playing
release_voices:
        ldx #2
@v:
.ifdef SIDPLAY_SFX
        cpx #2
        bne @off
        lda sfx_active
        bne @next
.endif
@off:   ldy voice_off,x
        lda vctrl,x
        sta SID+4,y             ; gate off
@next:  dex
        bpl @v
        rts

; Start the pattern at position mus_pos of the song, following SONG_SPEED,
; SONG_LOOP and SONG_NEXT, or stopping at SONG_STOP.
start_pattern:
        ldy mus_pos
        lda (songptr),y
        cmp #SONG_SPEED
        bne @stop
        iny
        lda (songptr),y         ; the new speed, from the next row on
        sta mus_speed
        iny
        sty mus_pos
        jmp start_pattern
@stop:  cmp #SONG_STOP
        beq stop_music
        cmp #SONG_NEXT
        bne @loop
        iny
        lda (songptr),y         ; the next song
        jmp play_song
@loop:  cmp #SONG_LOOP
        bne @pattern
        iny
        lda (songptr),y         ; the position to go back to (0 = first)
        clc
        adc #2
        sta mus_pos
        jmp start_pattern       ; (it can start with a SONG_SPEED)
@pattern:
        tax
.ifdef SIDPLAY_ON_PATTERN
        jsr on_pattern          ; keeps X
.endif
        lda pattern_lo,x
        sta patptr
        lda pattern_hi,x
        sta patptr+1
        lda #0
        sta mus_row
        lda #1
        sta mus_playing
        rts

.ifdef SIDPLAY_HOLD
; Hold the music for A frames: the voices are released (voice 3 not, if an
; effect has it), and the song waits, then goes on from the row where it
; was. A fanfare effect sounds alone this way.
hold_music:
        sta mus_hold
        lda mus_playing
        bne release_voices
        rts
.endif

; Every frame: every mus_speed frames, play a row and move to the next.
music_tick:
        lda mus_playing
        beq @done
.ifdef SIDPLAY_HOLD
        lda mus_hold            ; held: wait
        beq @run
        dec mus_hold
        rts
@run:
.endif
        dec mus_tick
        bne @done
        lda mus_speed
.ifdef SIDPLAY_RUSH
        sec                     ; (a frame quicker in a rush)
        sbc mus_rush
.endif
        sta mus_tick
        jsr play_row
        lda patptr              ; next row: 6 bytes further
        clc
        adc #6
        sta patptr
        bcc @same
        inc patptr+1
@same:  inc mus_row
        lda mus_row
        cmp mus_rows
        bne @done
        inc mus_pos             ; next pattern of the song
        jmp start_pattern
@done:  rts

; Play the row at patptr: one cell per voice. A note restarts the voice
; (gate off, its instrument, the note, gate on); $FF releases it; 0 lets it
; go on.
play_row:
        ldx #0                  ; voice
@voice: txa
        asl
        tay                     ; Y = offset of the cell in the row
.ifdef SIDPLAY_SFX
        cpx #2
        bne @cell
        lda sfx_active          ; voice 3 belongs to a sound effect now
        bne @next
.endif
@cell:  jsr get_cell
        beq @next               ; empty: the voice goes on
        cmp #$FF
        beq @off
        pha                     ; the note (semitone + 1)
        lda vctrl,x             ; gate off first, so the envelope restarts
        ldy voice_off,x
        sta SID+4,y
        lda cell_inst           ; its instrument, 1-8
        sec
        sbc #1
        and #7
        jsr load_voice
        pla
        sec
        sbc #1
.ifdef SIDPLAY_ON_NOTE
        jsr on_note
.endif
        jsr play_note
        jmp @next
@off:
.ifdef SIDPLAY_ON_NOTE
        jsr on_note_off
.endif
        ldy voice_off,x
        lda vctrl,x             ; gate off: the release starts
        sta SID+4,y
@next:  inx
        cpx #3
        bne @voice
        rts

; The pattern's cell of voice X (Y = X * 2, its offset in the row): A = the
; note (and the flags), cell_inst = the instrument. Keeps X.
pattern_cell:
        iny
        lda (patptr),y
        sta cell_inst
        dey
        lda (patptr),y
        rts
.ifndef SIDPLAY_GET_CELL
get_cell = pattern_cell
.endif

; Instrument A (0-7) on voice X: waveform, envelope, pulse width. Keeps X.
load_voice:
        stx lv_voice
        asl                     ; A * 6 = A * 4 + A * 2
        sta lv_tmp
        asl
        clc
        adc lv_tmp
        tax                     ; X = offset in instruments
        ldy lv_voice
        lda instruments,x       ; waveform 0-3 -> control register bits
        sty lv_tmp
        tay
        lda wave_ctrl,y
        ldy lv_tmp
        sta vctrl,y
        lda voice_off,y
        tay
        lda instruments+1,x     ; attack, decay
        asl
        asl
        asl
        asl
        ora instruments+2,x
        sta SID+5,y
        lda instruments+3,x     ; sustain, release
        asl
        asl
        asl
        asl
        ora instruments+4,x
        sta SID+6,y
        lda #0
        sta SID+2,y
        lda instruments+5,x     ; pulse width (high 4 bits of 12)
        sta SID+3,y
        ldx lv_voice
        rts

; Note A (semitones above C0, up to C7) on voice X, gate on. As in the
; tracker: the frequency of the note in octave 7, shifted right once per
; octave below. Keeps X.
play_note:
        stx lv_voice
        ldy #0                  ; Y = octave
@div:   cmp #12
        bcc @pc
        sbc #12
        iny
        bne @div
@pc:    asl
        tax
        lda freq_tab,x
        sta freq
        lda freq_tab+1,x
        sta freq+1
        sty lv_tmp
        lda #7
        sec
        sbc lv_tmp
        tax
        beq @write
@shift: lsr freq+1
        ror freq
        dex
        bne @shift
@write: ldx lv_voice
        ldy voice_off,x
        lda freq
        sta SID,y
        lda freq+1
        sta SID+1,y
        lda vctrl,x
        ora #$01                ; gate on: the attack starts
        sta SID+4,y
        rts

.ifdef SIDPLAY_SFX
; Start effect A on voice 3. This frame: gate off (so the envelope
; restarts), its envelope and pulse width; from the next frame sfx_tick
; plays its frames.
play_sfx:
        tax
        lda sfx_lo,x
        sta sfxptr
        lda sfx_hi,x
        sta sfxptr+1
        lda #0
        sta V3+4                ; gate off, no waveform
        sta V3                  ; frequency low byte: the frames set the high
        sta V3+2
        ldy #0
        lda (sfxptr),y          ; attack, decay
        sta V3+5
        iny
        lda (sfxptr),y          ; sustain, release
        sta V3+6
        iny
        lda (sfxptr),y          ; pulse width, high 4 bits
        sta V3+3
        iny
        sty sfx_pos
        lda #1
        sta sfx_active
        rts

; Every frame: the next frame of the effect, a control register value and a
; frequency high byte; a control value of 0 ends it with the gate off.
sfx_tick:
        lda sfx_active
        beq @done
        ldy sfx_pos
        lda (sfxptr),y
        beq @end
        sta sfx_ctrl
        iny
        lda (sfxptr),y
        sta V3+1
        lda sfx_ctrl
        sta V3+4
        iny
        sty sfx_pos
@done:  rts
@end:   lda sfx_ctrl
        and #$FE                ; gate off: the release phase
        sta V3+4
        lda #0
        sta sfx_active
        rts
.endif

; Silence the SID and set the volume.
sound_init:
        ldx #$18
        lda #0
@clr:   sta SID,x
        dex
        bpl @clr
        sta mus_playing
.ifdef SIDPLAY_HOLD
        sta mus_hold
.endif
.ifdef SIDPLAY_SFX
        sta sfx_active
.endif
.ifdef SIDPLAY_RUSH
        sta mus_rush
.endif
        sta vctrl
        sta vctrl+1
        sta vctrl+2
        lda #$0F                ; volume 15, no filter
        sta SID_VOL
        rts

        .segment "RODATA"

voice_off:
        .byte 0, 7, 14
; control register waveform bits: triangle, sawtooth, pulse, noise
wave_ctrl:
        .byte $10, $20, $40, $80
; PAL SID frequency register values for C7 ... B7 (B7 is clipped to 65535;
; the top note is C7). register = Hz * 2^24 / 985248. Same as the tracker.
freq_tab:
        .word 35641, 37760, 40005, 42384, 44904, 47574
        .word 50403, 53401, 56576, 59940, 63504, 65535

        .segment "BSS"

.ifdef SIDPLAY_MUSIC_ON
music_on:   .res 1              ; 1: play_song plays; 0: it stops the music
.endif
mus_song:   .res 1              ; the song playing
mus_playing: .res 1             ; a song is playing
mus_speed:  .res 1              ; frames per row
mus_rows:   .res 1              ; rows per pattern
mus_tick:   .res 1              ; frames left before the next row
mus_pos:    .res 1              ; position in the song (offset in it)
mus_row:    .res 1              ; row in the pattern
vctrl:      .res 3              ; waveform bits of each voice's control register
cell_inst:  .res 1              ; get_cell: the cell's instrument
lv_voice:   .res 1              ; load_voice, play_note
lv_tmp:     .res 1
freq:       .res 2
.ifdef SIDPLAY_HOLD
mus_hold:   .res 1              ; frames left of a hold (hold_music)
.endif
.ifdef SIDPLAY_RUSH
mus_rush:   .res 1              ; 1: a frame a row quicker
.endif
.ifdef SIDPLAY_SFX
sfx_active: .res 1              ; an effect has voice 3
sfx_pos:    .res 1              ; offset of its next frame
sfx_ctrl:   .res 1              ; its last control register value
.endif

        .segment "CODE"
