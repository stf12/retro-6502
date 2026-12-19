; ---------------------------------------------------------------------------
; merry-sid.s - the music of merry-christmas-26 as a PSID file
; (build/merry-christmas-26.sid), for any SID player: sidplayfp, VICE's VSID,
; a SID player on the C64. Also what `make merry-wav` renders to audio.
;
; The same player and songs as the demo (sound.s, songs.s): init starts the
; medley from Jingle Bells, play runs 50 times a second. One song only: the
; medley chains its parts by itself and never ends.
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
        .byte $00, $01          ; 1 song
        .byte $00, $01          ; start with song 1
        .byte $00, $00, $00, $00 ; speed: vertical blank (50 Hz)
name:   .byte "Merry Christmas 26"
        .res 32 - 18, 0
author: .byte "Claude for stf12 retro-6502"
        .res 32 - 27, 0
released:
        .byte "2026 Little Computer Museum"
        .res 32 - 27, 0
        .byte $00, $14          ; flags: PAL, MOS6581
        .byte $00, $00, $00, $00 ; start page, page length, second SID, reserved

        .segment "LOADADDR"
        .word init              ; little-endian load address

        .segment "CODE"

init:   jsr sound_init
        lda #SONG_JINGLE
        jmp play_song

play:   jmp music_tick

        .include "sound.s"
