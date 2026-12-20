; ---------------------------------------------------------------------------
; sound.s - Flappy's music and sound effects, included by flappy.s and by
; flappy-sid.s
;
; The player is lib/sidplay.s, shared by the programs of this repo, with
; its sound effects (they take voice 3 while they play: the melody and the
; bass never stop) and hold_music (a fanfare sounds alone). Here: the
; pointers it needs, the effects and the songs (songs.s).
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

SIDPLAY_MUSIC_ON = 1
SIDPLAY_SFX      = 1
SIDPLAY_HOLD     = 1
        .include "sidplay.s"

; --- sound data --------------------------------------------------------------

        .segment "RODATA"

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

        .segment "CODE"
