; ---------------------------------------------------------------------------
; sound.s - the music of merry-christmas-26, included by merry.s and by
; merry-sid.s
;
; The player is lib/sidplay.s, shared by the programs of this repo: its
; songs say how many rows their patterns have (12 for the 3/4 of the waltz),
; SONG_SPEED changes the tempo bar by bar and SONG_NEXT chains the songs of
; the medley; mus_song tells the scene which song is playing. Here: the
; pointers it needs and the songs (songs.s, from compose.py).
;
; Runs once per frame from the raster IRQ: music_tick.
; Needs: SID (= $D400). Entry points: sound_init, play_song, music_tick.
; ---------------------------------------------------------------------------

; Zero page pointers (BASIC's temporary pointers, unused while we run)
songptr = $24                   ; the song being played
patptr  = $26                   ; the row of the pattern being played

        .include "sidplay.s"

        .segment "RODATA"
        .include "songs.s"

        .segment "CODE"
