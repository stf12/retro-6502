; ---------------------------------------------------------------------------
; sound.s - Defender of the Turtles' music and sound effects, included by
; turtles.s and by the intro (apps/turtles/intro/intro.s)
;
; The player is lib/sidplay.s, shared by the programs of this repo, with
; its sound effects (they take voice 3 while they play: the melody and the
; bass never stop), hold_music and the rush (mus_rush: the rows a frame
; quicker). Here: the pointers it needs, and the layers.
;
; Layers (songs.s, from tools/turtles/turtles_music.py): while the game sets
; mus_want_tense, voice 3 plays layer_tense_night or layer_tense_day (by
; cur_song) instead of the pattern's cells; while it sets mus_want_jag,
; voice 1 plays layer_jag_bass. A change waits for the next pattern
; (on_pattern), so that it falls on a bar.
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

SIDPLAY_MUSIC_ON   = 1
SIDPLAY_SFX        = 1
SIDPLAY_HOLD       = 1
SIDPLAY_RUSH       = 1
SIDPLAY_ON_PLAY    = 1
SIDPLAY_ON_PATTERN = 1
SIDPLAY_GET_CELL   = 1
        .include "sidplay.s"

; play_song: a new song has no layers and no rush (the game asks for them
; again, in play).
on_play:
        ldx #0
        stx mus_want_tense
        stx mus_want_jag
        stx mus_tense
        stx mus_jag
        stx mus_rush
        rts

; A pattern starts: the layers asked for play from this bar. Keeps X.
on_pattern:
        lda mus_want_tense
        sta mus_tense
        lda mus_want_jag
        sta mus_jag
        rts

; Voice X's cell of this row: A = its note (flags set by it), cell_inst its
; instrument. From the pattern (Y = X * 2: the cell's offset in the row), or
; from a layer: voice 1 the jaguar's bass, voice 3 the tense drums. Keeps X.
; (SIDPLAY_GET_CELL: the player calls it for every cell.)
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
@pat:   jmp pattern_cell

; --- sound data --------------------------------------------------------------

        .segment "RODATA"

; Sound effects: attack/decay, sustain/release, pulse width, then frames of
; (control register, frequency high byte), then 0. Generated with the songs
; by tools/turtles/turtles_music.py: see songs.s.
        .include "songs.s"

        .segment "BSS"

mus_want_tense: .res 1          ; the game: 1 = the tense drums, please
mus_want_jag: .res 1            ; the game: 1 = the jaguar's bass, please
mus_tense:  .res 1              ; ... as they play, from the bar's start
mus_jag:    .res 1

        .segment "CODE"
