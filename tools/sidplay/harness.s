; ---------------------------------------------------------------------------
; harness.s - a test bench for a music player (sound.s and songs.s of an app)
;
; Built by sidplay_check.py with -I <the app's folder> and -D APP_FLAPPY,
; APP_TURTLES or APP_MERRY. Two entry points, as in a PSID file:
;   $1000 init  A = the song
;   $1003 play  once per frame: the app's ticks, and a script of events
;               (sound effects, hold, layers, rush) at fixed frames, so that
;               every part of the player runs.
; ---------------------------------------------------------------------------

        .setcpu "6502"

SID     = $D400

        .segment "CODE"

        jmp init
        jmp play

init:   sta song
        lda #0
        sta frame
        sta frame+1
        jsr sound_init
.ifndef APP_MERRY
        lda #1
        sta music_on
.endif
.ifdef APP_TURTLES
        lda song
        sta cur_song
.endif
        lda song
        jmp play_song

play:   inc frame
        bne @f
        inc frame+1
@f:
.ifndef APP_MERRY
        ; every 256 frames, at frame 160 of the page: an effect
        lda frame
        cmp #160
        bne @nosfx
        lda frame+1
        and #3                  ; effects 0-3
.ifdef APP_TURTLES
        clc
        adc #3                  ; ... and 3-6 for the turtles
.endif
        cmp #3
.ifdef APP_FLAPPY
        bne @sfx
        lda #50                 ; the fanfare: the music holds, as in Flappy
        jsr hold_music
        lda #3
.endif
@sfx:   jsr play_sfx
@nosfx:
.endif
.ifdef APP_TURTLES
        ; the layers and the rush come and go with the pages
        lda frame
        bne @nolayer
        lda frame+1
        and #1
        sta mus_want_tense
        lda frame+1
        lsr
        and #1
        sta mus_want_jag
        lda frame+1
        lsr
        lsr
        and #1
        sta mus_rush
@nolayer:
.endif
.ifndef APP_MERRY
        jsr sfx_tick
.endif
        jmp music_tick

        .include "sound.s"

        .segment "BSS"
song:   .res 1
frame:  .res 2
.ifdef APP_TURTLES
cur_song: .res 1
.endif
