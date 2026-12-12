; ---------------------------------------------------------------------------
; sound.s - Flappy's music player and sound effects, included by flappy.s
;
; The music player reads the format of the SID piano's tracker (cells of a
; note and an instrument byte, instruments of 6 bytes; see songs.s) and adds
; songs: lists of 16-row patterns played one after the other. It is meant to
; move to lib/ one day, shared with the tracker.
;
; Voices: the music uses all three; a sound effect takes voice 3 for itself
; while it plays (the music's voice 3 notes are skipped meanwhile), so the
; melody and the bass never stop for an effect.
;
; Both run once per frame from the raster IRQ: sfx_tick, then music_tick.
; Needs: SID (= $D400). Entry points: sound_init, play_song, stop_music,
; hold_music, music_tick, play_sfx, sfx_tick; music_on switches the songs on
; and off.
; ---------------------------------------------------------------------------

; Zero page pointers (BASIC's temporary pointers, unused while we run)
songptr = $24                   ; the song being played
patptr  = $26                   ; the row of the pattern being played
sfxptr  = $28                   ; the sound effect being played

SID_VOL = SID + $18             ; filter mode and volume
V3      = SID + 14              ; voice 3 registers

; Start song A (SONG_*) from its first pattern; nothing if the music is off.
play_song:
        ldx #0
        stx mus_hold            ; a new song is never held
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
@cell:  lda (patptr),y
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
; (control register, frequency high byte), then 0.
SFX_FLAP  = 0
SFX_POINT = 1
SFX_HIT   = 2
SFX_LEVELUP = 3
sfx_lo: .byte <sfx_flap, <sfx_point, <sfx_hit, <sfx_levelup
sfx_hi: .byte >sfx_flap, >sfx_point, >sfx_hit, >sfx_levelup

; A short whoosh: noise sweeping up, 6 frames.
sfx_flap:
        .byte $03, $00, $08
        .byte $81, $06,  $81, $0A,  $81, $10,  $81, $18,  $81, $22,  $81, $2E
        .byte 0

; Ding-ding: a square wave, B5 for 4 frames, then E6, ringing out.
sfx_point:
        .byte $09, $00, $08
        .byte $41, $41,  $41, $41,  $41, $41,  $41, $41
        .byte $41, $57,  $41, $57,  $41, $57,  $41, $57,  $41, $57,  $41, $57
        .byte $41, $57,  $41, $57,  $41, $57,  $41, $57,  $41, $57,  $41, $57
        .byte 0

; The crash: a burst of noise falling in pitch, then a whistle falling with
; the bird, fading on a long decay.
sfx_hit:
        .byte $0A, $00, $08
        .byte $81, $48,  $81, $40,  $81, $30,  $81, $24,  $81, $1C,  $81, $14
        .byte $81, $10,  $81, $0C
        .byte $11, $30,  $11, $2E,  $11, $2C,  $11, $2A,  $11, $28,  $11, $26
        .byte $11, $24,  $11, $22,  $11, $20,  $11, $1E,  $11, $1C,  $11, $1A
        .byte $11, $18,  $11, $16,  $11, $14,  $11, $12,  $11, $10,  $11, $0F
        .byte $11, $0E,  $11, $0D,  $11, $0C,  $11, $0B,  $11, $0A,  $11, $09
        .byte 0

; Level up: a quick arpeggio C6 E6 G6, then C7 ringing out.
; HARDER: a short fanfare on a sawtooth, brighter than the point's square
; wave. C6 E6 G6 C7, each note struck again (a frame with the gate off), then
; E7 held with a slight vibrato, ringing out. The music holds meanwhile
; (hold_music), so it sounds alone.
sfx_levelup:
        .byte $0A, $A9, $08
        .byte $20, $45,  $21, $45,  $21, $45
        .byte $20, $57,  $21, $57,  $21, $57
        .byte $20, $68,  $21, $68,  $21, $68
        .byte $20, $8B,  $21, $8B,  $21, $8B,  $21, $8B
        .byte $20, $AF,  $21, $AF,  $21, $AF,  $21, $B0,  $21, $B0
        .byte $21, $AF,  $21, $AF,  $21, $B0,  $21, $B0,  $21, $AF,  $21, $AF
        .byte $21, $B0,  $21, $B0,  $21, $AF,  $21, $AF,  $21, $AF
        .byte 0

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
sfx_pos:    .res 1              ; offset of its next frame
sfx_ctrl:   .res 1              ; its last control register value

        .segment "CODE"
