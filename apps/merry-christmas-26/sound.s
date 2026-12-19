; ---------------------------------------------------------------------------
; sound.s - the music player of merry-christmas-26
;
; Flappy's player (apps/flappy/sound.s) without the sound effects, with two
; additions for a medley:
;   - every song says how many rows its patterns have (16 for 4/4 with a
;     row per sixteenth, 12 for 3/4);
;   - a song can end with SONG_NEXT n: song n starts at once, at its own
;     speed. The medley is a chain of songs that never ends;
;   - SONG_SPEED s between two patterns changes the speed: the tempo can
;     slow down or speed up bar by bar, so one song flows into the next.
; mus_song tells which song is playing, so the scene can follow the music.
;
; Cells and instruments are those of the SID piano's tracker (see songs.s).
; Runs once per frame from the raster IRQ: music_tick.
; Needs: SID (= $D400). Entry points: sound_init, play_song, music_tick.
; ---------------------------------------------------------------------------

; Zero page pointers (BASIC's temporary pointers, unused while we run)
songptr = $24                   ; the song being played
patptr  = $26                   ; the row of the pattern being played

SID_VOL = SID + $18             ; filter mode and volume

; Start song A (SONG_*) from its first pattern.
play_song:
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
        lda #2                  ; the first pattern number follows
        sta mus_pos
        jsr start_pattern
        lda #1                  ; the first row plays at the next tick
        sta mus_tick
        rts

; Stop the music: no more rows; the three voices go to their release phase.
stop_music:
        lda #0
        sta mus_playing
        ldx #2
@v:     ldy voice_off,x
        lda vctrl,x
        sta SID+4,y             ; gate off
        dex
        bpl @v
        rts

; Start the pattern at position mus_pos of the song, following SONG_LOOP,
; SONG_NEXT or stopping at SONG_STOP; SONG_SPEED changes the speed on the
; way (a ritardando or an accelerando, bar by bar).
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
        tay
        lda (songptr),y
@pattern:
        tax
        lda pattern_lo,x
        sta patptr
        lda pattern_hi,x
        sta patptr+1
        lda #0
        sta mus_row
        lda #1
        sta mus_playing
        rts

; Every frame: every mus_speed frames, play a row and move to the next.
music_tick:
        lda mus_playing
        beq @done
        dec mus_tick
        bne @done
        lda mus_speed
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

; Play the row at patptr: one cell per voice, as in the tracker. A note
; restarts the voice (gate off, its instrument, the note, gate on); $FF
; releases it; 0 lets it go on.
play_row:
        ldx #0                  ; voice
@voice: txa
        asl
        tay                     ; Y = offset of the cell in the row
        lda (patptr),y
        beq @next               ; empty: the voice goes on
        cmp #$FF
        beq @off
        pha                     ; the note (semitone + 1)
        lda vctrl,x             ; gate off first, so the envelope restarts
        ldy voice_off,x
        sta SID+4,y
        txa
        asl
        tay
        iny
        lda (patptr),y          ; its instrument, 1-8
        sec
        sbc #1
        and #7
        jsr load_voice
        pla
        sec
        sbc #1
        jsr play_note
        jmp @next
@off:   ldy voice_off,x
        lda vctrl,x             ; gate off: the release starts
        sta SID+4,y
@next:  inx
        cpx #3
        bne @voice
        rts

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

; Silence the SID and set the volume.
sound_init:
        ldx #$18
        lda #0
@clr:   sta SID,x
        dex
        bpl @clr
        sta mus_playing
        sta vctrl
        sta vctrl+1
        sta vctrl+2
        lda #$0F                ; volume 15, no filter
        sta SID_VOL
        rts

; --- sound data --------------------------------------------------------------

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

        .include "songs.s"

        .segment "BSS"

mus_song:   .res 1              ; the song playing (SONG_*)
mus_playing: .res 1             ; a song is playing
mus_speed:  .res 1              ; frames per row
mus_rows:   .res 1              ; rows per pattern
mus_tick:   .res 1              ; frames left before the next row
mus_pos:    .res 1              ; position in the song (offset of the pattern)
mus_row:    .res 1              ; row in the pattern
vctrl:      .res 3              ; waveform bits of each voice's control register
lv_voice:   .res 1              ; load_voice, play_note
lv_tmp:     .res 1
freq:       .res 2

        .segment "CODE"
