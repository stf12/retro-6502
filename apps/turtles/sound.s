; ---------------------------------------------------------------------------
; sound.s - Defender of the Turtles' music player and sound effects,
; included by turtles.s and by the intro (apps/turtles/intro/intro.s)
;
; Flappy's player (apps/flappy/sound.s), with the turtles' effects and other
; zero page pointers. It reads the format of the SID piano's tracker (cells
; of a note and an instrument byte, instruments of 6 bytes; see songs.s) and
; adds songs: lists of 16-row patterns played one after the other. It is
; meant to move to lib/ one day, shared by both games and the tracker.
;
; Voices: the music uses all three; a sound effect takes voice 3 for itself
; while it plays (the music's voice 3 notes are skipped meanwhile), so the
; melody and the bass never stop for an effect.
;
; Layers (songs.s, from tools/turtles/turtles_music.py): while the game sets
; mus_want_tense, voice 3 plays layer_tense_night or layer_tense_day (by
; cur_song) instead of the pattern's cells; while it sets mus_want_jag,
; voice 1 plays layer_jag_bass. A change waits for the next pattern
; (start_pattern), so that it falls on a bar. mus_rush plays the rows a
; frame quicker.
;
; Both run once per frame from the raster IRQ: sfx_tick, then music_tick.
; Needs: SID (= $D400). Entry points: sound_init, play_song, stop_music,
; hold_music, music_tick, play_sfx, sfx_tick; music_on switches the songs on
; and off.
; ---------------------------------------------------------------------------

; Zero page pointers, free while the game runs: $F7-$FA (RS-232's buffer
; pointers) and $28-$29 (a BASIC temporary). The game has $22-$27.
songptr = $F7                   ; the song being played
patptr  = $F9                   ; the row of the pattern being played
sfxptr  = $28                   ; the sound effect being played

SID_VOL = SID + $18             ; filter mode and volume
V3      = SID + 14              ; voice 3 registers

; Start song A (SONG_*) from its first pattern; nothing if the music is off.
play_song:
        ldx #0
        stx mus_hold            ; a new song is never held, and has no layers
        stx mus_want_tense      ; (the game asks for them again, in play)
        stx mus_want_jag
        stx mus_tense
        stx mus_jag
        stx mus_rush
        ldx music_on
        beq stop_music
        tax
        lda song_lo,x
        sta songptr
        lda song_hi,x
        sta songptr+1
        ldy #0
        lda (songptr),y         ; speed: frames per row
        sta mus_speed
        lda #1                  ; the first pattern number follows the speed
        sta mus_pos
        jsr start_pattern
        lda #1                  ; the first row plays at the next tick
        sta mus_tick
        rts

; Stop the music: no more rows; voices 1 and 2 (and 3 if no effect has it)
; go to their release phase.
stop_music:
        lda #0
        sta mus_playing
        ldx #2
@v:     cpx #2
        bne @off
        lda sfx_active
        bne @next
@off:   ldy voice_off,x
        lda vctrl,x
        sta SID+4,y             ; gate off
@next:  dex
        bpl @v
        rts

; Start the pattern at position mus_pos of the song, following SONG_LOOP
; or stopping at SONG_STOP.
start_pattern:
        ldy mus_pos
        lda (songptr),y
        cmp #SONG_STOP
        beq stop_music
        cmp #SONG_LOOP
        bne @pattern
        iny
        lda (songptr),y         ; the position to go back to (0 = first)
        clc
        adc #1
        sta mus_pos
        tay
        lda (songptr),y
@pattern:
        tax
        lda mus_want_tense      ; the layers asked for: from this bar
        sta mus_tense
        lda mus_want_jag
        sta mus_jag
        lda pattern_lo,x
        sta patptr
        lda pattern_hi,x
        sta patptr+1
        lda #0
        sta mus_row
        lda #1
        sta mus_playing
        rts

; Hold the music for A frames: voices 1 and 2 (and 3 if no effect has it)
; are released, and the song waits, then goes on from the row where it was.
; A fanfare effect sounds alone this way.
hold_music:
        sta mus_hold
        lda mus_playing
        beq @done
        ldx #2
@v:     cpx #2
        bne @off
        lda sfx_active
        bne @next
@off:   ldy voice_off,x
        lda vctrl,x
        sta SID+4,y             ; gate off
@next:  dex
        bpl @v
@done:  rts

; Every frame: every mus_speed frames, play a row and move to the next.
music_tick:
        lda mus_playing
        beq @done
        lda mus_hold            ; held: wait
        beq @run
        dec mus_hold
        rts
@run:   dec mus_tick
        bne @done
        lda mus_speed           ; (a frame quicker in a rush)
        sec
        sbc mus_rush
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
        cmp #16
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
        cpx #2
        bne @cell
        lda sfx_active          ; voice 3 belongs to a sound effect now
        bne @next
@cell:  jsr get_cell            ; the pattern's, or a layer's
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
        jsr play_note
        jmp @next
@off:   ldy voice_off,x
        lda vctrl,x             ; gate off: the release starts
        sta SID+4,y
@next:  inx
        cpx #3
        bne @voice
        rts

; Voice X's cell of this row: A = its note (flags set by it), cell_inst its
; instrument. From the pattern (Y = X * 2: the cell's offset in the row), or
; from a layer: voice 1 the jaguar's bass, voice 3 the tense drums. Keeps X.
get_cell:
        cpx #0
        bne @v3
        lda mus_jag
        beq @pat
        lda mus_row
        asl
        tay
        lda layer_jag_bass+1,y
        sta cell_inst
        lda layer_jag_bass,y
        rts
@v3:    cpx #2
        bne @pat
        lda mus_tense
        beq @pat
        lda mus_row
        asl
        tay
        lda cur_song
        cmp #SONG_DAY
        beq @day
        lda layer_tense_night+1,y
        sta cell_inst
        lda layer_tense_night,y
        rts
@day:   lda layer_tense_day+1,y
        sta cell_inst
        lda layer_tense_day,y
        rts
@pat:   iny
        lda (patptr),y
        sta cell_inst
        dey
        lda (patptr),y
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

; --- sound effects ------------------------------------------------------------------

; Start effect A (SFX_*) on voice 3. This frame: gate off (so the envelope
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

; Silence the SID and set the volume.
sound_init:
        ldx #$18
        lda #0
@clr:   sta SID,x
        dex
        bpl @clr
        sta mus_playing
        sta mus_hold
        sta sfx_active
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

; Sound effects: attack/decay, sustain/release, pulse width, then frames of
; (control register, frequency high byte), then 0. Generated with the songs
; by tools/turtles/turtles_music.py: see songs.s.
        .include "songs.s"

        .segment "BSS"

music_on:   .res 1              ; 1: play_song plays; 0: it stops the music
mus_playing: .res 1             ; a song is playing
mus_speed:  .res 1              ; frames per row
mus_tick:   .res 1              ; frames left before the next row
mus_hold:   .res 1              ; frames left of a hold (hold_music)
mus_pos:    .res 1              ; position in the song (offset of the pattern)
mus_row:    .res 1              ; row in the pattern, 0-15
vctrl:      .res 3              ; waveform bits of each voice's control register
lv_voice:   .res 1              ; load_voice, play_note
lv_tmp:     .res 1
freq:       .res 2
sfx_active: .res 1              ; an effect has voice 3
cell_inst:  .res 1              ; get_cell: the cell's instrument
mus_want_tense: .res 1          ; the game: 1 = the tense drums, please
mus_want_jag: .res 1            ; the game: 1 = the jaguar's bass, please
mus_tense:  .res 1              ; ... as they play, from the bar's start
mus_jag:    .res 1
mus_rush:   .res 1              ; 1: a frame a row quicker
sfx_pos:    .res 1              ; offset of its next frame
sfx_ctrl:   .res 1              ; its last control register value

        .segment "CODE"
