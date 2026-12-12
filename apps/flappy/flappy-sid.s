; ---------------------------------------------------------------------------
; flappy-sid.s - Flappy's music as a PSID file (build/flappy.sid), for any SID
; player: sidplayfp, VICE's VSID, a SID player on the C64, HVSC style tools.
;
; The same player and songs as the game (sound.s, songs.s), with the two
; entry points a SID player calls: init (A = song: 0 title, 1 game,
; 2 game over) and play (50 times a second).
; ---------------------------------------------------------------------------

        .setcpu "6502"

SID     = $D400

        .segment "SIDHEADER"
        .byte "PSID"
        .word $0200             ; version 2 (all words big-endian)
        .byte $00, $7C          ; data offset
        .byte $00, $00          ; load address: the first 2 bytes of the data
        .byte >init, <init
        .byte >play, <play
        .byte $00, $03          ; 3 songs
        .byte $00, $02          ; start with song 2, the game theme
        .byte $00, $00, $00, $00 ; speed: vertical blank for every song (50 Hz)
name:   .byte "Flap 64"
        .res 32 - 7, 0
author: .byte "Claude for stf12 retro-6502"
        .res 32 - 27, 0
released:
        .byte "2026"
        .res 32 - 4, 0
        .byte $00, $14          ; flags: PAL, MOS6581
        .byte $00, $00, $00, $00 ; start page, page length, second SID, reserved

        .segment "LOADADDR"
        .word init              ; little-endian load address

        .segment "CODE"

init:   pha
        jsr sound_init
        lda #1
        sta music_on
        pla
        jmp play_song

play:   jmp music_tick

        .include "sound.s"
