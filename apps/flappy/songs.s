; songs.s - Flappy's music and sound effects, included by flappy.s
;
; Written for Flappy; all original. The patterns use the format of the
; SID piano's tracker (apps/sidpiano, branch feat_sidpiano-tracker):
;   a row = 3 cells, one per voice; a cell = 2 bytes:
;     note:       0 empty (the voice goes on), $FF note off,
;                 else octave * 12 + semitone + 1 (C0 = 1, top C7 = 85)
;     instrument: 1-8
;   an instrument = 6 bytes: waveform (0 triangle, 1 sawtooth, 2 pulse,
;     3 noise), attack, decay, sustain, release (0-15), pulse width (0-15,
;     8 = square).
; Flappy adds songs: a speed (frames per row), a list of 16-row patterns,
; and an end: SONG_LOOP to a position, or SONG_STOP.

.enum
        N_C
        N_CS
        N_D
        N_DS
        N_E
        N_F
        N_FS
        N_G
        N_GS
        N_A
        N_AS
        N_B
.endenum
.macro NOTE oct, pc, inst
        .byte oct*12 + pc + 1, inst
.endmacro
.macro EMPTY
        .byte 0, 0
.endmacro
.macro OFF
        .byte $FF, 0
.endmacro

SONG_LOOP = $FF                 ; followed by the position to go back to
SONG_STOP = $FE

; The 8 instruments: waveform, attack, decay, sustain, release, pulse width
instruments:
        .byte 2, 0, 7, 5, 3, 6       ; 1  bass: pulse, short
        .byte 2, 0, 9, 8, 5, 4       ; 2  lead: pulse 25 %
        .byte 0, 1, 9, 9, 8, 8       ; 3  soft lead: triangle
        .byte 0, 0, 5, 0, 1, 8       ; 4  kick: low triangle thump
        .byte 3, 0, 6, 0, 3, 8       ; 5  snare: noise
        .byte 3, 0, 2, 0, 1, 8       ; 6  hi-hat: short bright noise
        .byte 2, 0, 5, 3, 3, 3       ; 7  arpeggio: thin pulse
        .byte 1, 0, 9, 7, 8, 8       ; 8  jingle: sawtooth

; Songs: speed, then pattern numbers, then the end
SONG_TITLE = 0
SONG_GAME  = 1
SONG_OVER  = 2
song_lo: .byte <song_title, <song_game, <song_over
song_hi: .byte >song_title, >song_game, >song_over
song_title:
        .byte 8                 ; frames per row
        .byte P_T1, P_T2, P_T3, P_T4, P_T1, P_T2, P_T7, P_T8
        .byte SONG_LOOP, 0
song_game:
        .byte 6                 ; frames per row
        .byte P_INTRO1, P_INTRO2, P_A1, P_A2, P_A3, P_A4, P_A1, P_A2
        .byte P_A7, P_A8, P_B1, P_B2, P_B3, P_B4, P_B5, P_B6
        .byte P_B7, P_B8
        .byte SONG_LOOP, 2
song_over:
        .byte 7                 ; frames per row
        .byte P_J1, P_J2
        .byte SONG_STOP

; Pattern numbers and addresses
P_INTRO1  = 0
P_INTRO2  = 1
P_A1      = 2
P_A2      = 3
P_A3      = 4
P_A4      = 5
P_A7      = 6
P_A8      = 7
P_B1      = 8
P_B2      = 9
P_B3      = 10
P_B4      = 11
P_B5      = 12
P_B6      = 13
P_B7      = 14
P_B8      = 15
P_T1      = 16
P_T2      = 17
P_T3      = 18
P_T4      = 19
P_T7      = 20
P_T8      = 21
P_J1      = 22
P_J2      = 23
pattern_lo:
        .byte <pat_intro1, <pat_intro2, <pat_a1, <pat_a2, <pat_a3, <pat_a4
        .byte <pat_a7, <pat_a8, <pat_b1, <pat_b2, <pat_b3, <pat_b4
        .byte <pat_b5, <pat_b6, <pat_b7, <pat_b8, <pat_t1, <pat_t2
        .byte <pat_t3, <pat_t4, <pat_t7, <pat_t8, <pat_j1, <pat_j2
pattern_hi:
        .byte >pat_intro1, >pat_intro2, >pat_a1, >pat_a2, >pat_a3, >pat_a4
        .byte >pat_a7, >pat_a8, >pat_b1, >pat_b2, >pat_b3, >pat_b4
        .byte >pat_b5, >pat_b6, >pat_b7, >pat_b8, >pat_t1, >pat_t2
        .byte >pat_t3, >pat_t4, >pat_t7, >pat_t8, >pat_j1, >pat_j2

; The patterns: 16 rows, voice 1 (bass), 2 (melody), 3 (drums or arpeggio)

pat_intro1:                    ; game
        NOTE 2, N_C, 1        ; 00
        EMPTY
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 02
        EMPTY
        NOTE 7, N_C, 6
        EMPTY                 ; 03
        EMPTY
        EMPTY
        NOTE 2, N_C, 1        ; 04
        EMPTY
        NOTE 2, N_G, 4
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 06
        EMPTY
        NOTE 7, N_C, 6
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_C, 1        ; 08
        EMPTY
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 10
        EMPTY
        NOTE 7, N_C, 6
        EMPTY                 ; 11
        EMPTY
        EMPTY
        NOTE 2, N_G, 1        ; 12
        EMPTY
        NOTE 2, N_G, 4
        EMPTY                 ; 13
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 14
        EMPTY
        NOTE 7, N_C, 6
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_intro2:                    ; game
        NOTE 2, N_G, 1        ; 00
        EMPTY
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 02
        EMPTY
        NOTE 7, N_C, 6
        EMPTY                 ; 03
        EMPTY
        EMPTY
        NOTE 2, N_G, 1        ; 04
        EMPTY
        NOTE 2, N_G, 4
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 06
        EMPTY
        NOTE 7, N_C, 6
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_G, 1        ; 08
        EMPTY
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 10
        EMPTY
        NOTE 7, N_C, 6
        EMPTY                 ; 11
        EMPTY
        EMPTY
        NOTE 3, N_D, 1        ; 12
        EMPTY
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        NOTE 5, N_F, 5
        NOTE 3, N_G, 1        ; 14
        EMPTY
        NOTE 5, N_F, 5
        EMPTY                 ; 15
        EMPTY
        NOTE 5, N_F, 5

pat_a1:                    ; game
        NOTE 2, N_C, 1        ; 00
        NOTE 5, N_E, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 02
        NOTE 5, N_G, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 03
        EMPTY
        EMPTY
        NOTE 2, N_C, 1        ; 04
        NOTE 6, N_C, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 06
        EMPTY
        NOTE 7, N_C, 6
        EMPTY                 ; 07
        NOTE 5, N_B, 2
        EMPTY
        NOTE 2, N_C, 1        ; 08
        NOTE 6, N_C, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 10
        NOTE 5, N_G, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 11
        EMPTY
        EMPTY
        NOTE 2, N_G, 1        ; 12
        NOTE 5, N_E, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 14
        NOTE 5, N_G, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_a2:                    ; game
        NOTE 2, N_A, 1        ; 00
        NOTE 5, N_A, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        NOTE 3, N_A, 1        ; 02
        NOTE 5, N_E, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 03
        EMPTY
        EMPTY
        NOTE 2, N_A, 1        ; 04
        NOTE 5, N_A, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_A, 1        ; 06
        EMPTY
        NOTE 7, N_C, 6
        EMPTY                 ; 07
        NOTE 5, N_G, 2
        EMPTY
        NOTE 2, N_A, 1        ; 08
        NOTE 5, N_A, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        NOTE 3, N_A, 1        ; 10
        NOTE 5, N_E, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 11
        EMPTY
        NOTE 2, N_G, 4
        NOTE 3, N_E, 1        ; 12
        NOTE 5, N_C, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        EMPTY
        NOTE 3, N_A, 1        ; 14
        NOTE 5, N_E, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_a3:                    ; game
        NOTE 2, N_F, 1        ; 00
        NOTE 5, N_F, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        NOTE 3, N_F, 1        ; 02
        NOTE 5, N_A, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 03
        EMPTY
        EMPTY
        NOTE 2, N_F, 1        ; 04
        NOTE 6, N_C, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_F, 1        ; 06
        EMPTY
        NOTE 7, N_C, 6
        EMPTY                 ; 07
        NOTE 5, N_A, 2
        EMPTY
        NOTE 2, N_F, 1        ; 08
        NOTE 6, N_C, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        NOTE 3, N_F, 1        ; 10
        NOTE 6, N_D, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 11
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 12
        NOTE 6, N_C, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        EMPTY
        NOTE 3, N_F, 1        ; 14
        NOTE 5, N_A, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_a4:                    ; game
        NOTE 2, N_G, 1        ; 00
        NOTE 5, N_B, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 02
        OFF
        NOTE 7, N_C, 6
        EMPTY                 ; 03
        EMPTY
        EMPTY
        NOTE 2, N_G, 1        ; 04
        NOTE 5, N_G, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 06
        OFF
        NOTE 7, N_C, 6
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_G, 1        ; 08
        NOTE 5, N_D, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 10
        NOTE 5, N_G, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 11
        EMPTY
        NOTE 2, N_G, 4
        NOTE 3, N_D, 1        ; 12
        NOTE 5, N_B, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 14
        NOTE 6, N_D, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_a7:                    ; game
        NOTE 2, N_F, 1        ; 00
        NOTE 5, N_F, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        NOTE 3, N_F, 1        ; 02
        NOTE 5, N_A, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 03
        EMPTY
        EMPTY
        NOTE 2, N_F, 1        ; 04
        NOTE 6, N_C, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_F, 1        ; 06
        EMPTY
        NOTE 7, N_C, 6
        EMPTY                 ; 07
        NOTE 6, N_D, 2
        EMPTY
        NOTE 2, N_F, 1        ; 08
        NOTE 6, N_E, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        NOTE 3, N_F, 1        ; 10
        NOTE 6, N_D, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 11
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 12
        NOTE 6, N_C, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        EMPTY
        NOTE 3, N_F, 1        ; 14
        NOTE 5, N_A, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_a8:                    ; game
        NOTE 2, N_G, 1        ; 00
        NOTE 5, N_B, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 02
        NOTE 6, N_D, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 03
        EMPTY
        EMPTY
        NOTE 2, N_G, 1        ; 04
        NOTE 6, N_G, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 06
        OFF
        NOTE 7, N_C, 6
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_G, 1        ; 08
        NOTE 6, N_F, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 09
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 10
        NOTE 6, N_D, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 11
        EMPTY
        EMPTY
        NOTE 3, N_D, 1        ; 12
        NOTE 5, N_B, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        NOTE 5, N_F, 5
        NOTE 3, N_G, 1        ; 14
        NOTE 5, N_G, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 15
        EMPTY
        NOTE 5, N_F, 5

pat_b1:                    ; game
        NOTE 2, N_A, 1        ; 00
        NOTE 6, N_C, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        EMPTY                 ; 02
        EMPTY
        NOTE 7, N_C, 6
        NOTE 2, N_A, 1        ; 03
        EMPTY
        EMPTY
        EMPTY                 ; 04
        EMPTY
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_A, 1        ; 06
        NOTE 5, N_B, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_A, 1        ; 08
        NOTE 5, N_A, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        EMPTY                 ; 10
        EMPTY
        NOTE 7, N_C, 6
        NOTE 2, N_A, 1        ; 11
        EMPTY
        EMPTY
        EMPTY                 ; 12
        NOTE 5, N_E, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        EMPTY
        NOTE 3, N_A, 1        ; 14
        NOTE 5, N_A, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_b2:                    ; game
        NOTE 2, N_F, 1        ; 00
        NOTE 6, N_C, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        EMPTY                 ; 02
        EMPTY
        NOTE 7, N_C, 6
        NOTE 2, N_F, 1        ; 03
        EMPTY
        EMPTY
        EMPTY                 ; 04
        NOTE 5, N_A, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_F, 1        ; 06
        NOTE 6, N_C, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_F, 1        ; 08
        NOTE 6, N_F, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        EMPTY                 ; 10
        EMPTY
        NOTE 7, N_C, 6
        NOTE 2, N_F, 1        ; 11
        EMPTY
        EMPTY
        EMPTY                 ; 12
        EMPTY
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        EMPTY
        NOTE 3, N_F, 1        ; 14
        NOTE 6, N_E, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_b3:                    ; game
        NOTE 2, N_C, 1        ; 00
        NOTE 6, N_E, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        EMPTY                 ; 02
        EMPTY
        NOTE 7, N_C, 6
        NOTE 2, N_C, 1        ; 03
        EMPTY
        EMPTY
        EMPTY                 ; 04
        NOTE 6, N_D, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 06
        NOTE 6, N_C, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_C, 1        ; 08
        NOTE 5, N_G, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        EMPTY                 ; 10
        EMPTY
        NOTE 7, N_C, 6
        NOTE 2, N_C, 1        ; 11
        EMPTY
        EMPTY
        EMPTY                 ; 12
        NOTE 5, N_E, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 14
        NOTE 5, N_G, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_b4:                    ; game
        NOTE 2, N_G, 1        ; 00
        NOTE 6, N_D, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        EMPTY                 ; 02
        EMPTY
        NOTE 7, N_C, 6
        NOTE 2, N_G, 1        ; 03
        EMPTY
        EMPTY
        EMPTY                 ; 04
        EMPTY
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 06
        NOTE 5, N_B, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_G, 1        ; 08
        NOTE 5, N_G, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        EMPTY                 ; 10
        NOTE 5, N_A, 2
        NOTE 7, N_C, 6
        NOTE 2, N_G, 1        ; 11
        EMPTY
        EMPTY
        EMPTY                 ; 12
        NOTE 5, N_B, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 14
        NOTE 6, N_D, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_b5:                    ; game
        NOTE 2, N_D, 1        ; 00
        NOTE 6, N_F, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        EMPTY                 ; 02
        EMPTY
        NOTE 7, N_C, 6
        NOTE 2, N_D, 1        ; 03
        EMPTY
        EMPTY
        EMPTY                 ; 04
        NOTE 6, N_E, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_D, 1        ; 06
        NOTE 6, N_D, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_D, 1        ; 08
        NOTE 5, N_A, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        EMPTY                 ; 10
        EMPTY
        NOTE 7, N_C, 6
        NOTE 2, N_D, 1        ; 11
        EMPTY
        EMPTY
        EMPTY                 ; 12
        NOTE 6, N_D, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        EMPTY
        NOTE 3, N_D, 1        ; 14
        NOTE 6, N_F, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_b6:                    ; game
        NOTE 2, N_G, 1        ; 00
        NOTE 5, N_B, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        EMPTY                 ; 02
        EMPTY
        NOTE 7, N_C, 6
        NOTE 2, N_G, 1        ; 03
        EMPTY
        EMPTY
        EMPTY                 ; 04
        NOTE 6, N_D, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 06
        NOTE 6, N_G, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_G, 1        ; 08
        EMPTY
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        EMPTY                 ; 10
        EMPTY
        NOTE 7, N_C, 6
        NOTE 2, N_G, 1        ; 11
        EMPTY
        EMPTY
        EMPTY                 ; 12
        NOTE 6, N_F, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        EMPTY
        NOTE 3, N_G, 1        ; 14
        NOTE 6, N_D, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_b7:                    ; game
        NOTE 2, N_C, 1        ; 00
        NOTE 6, N_E, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        EMPTY                 ; 02
        EMPTY
        NOTE 7, N_C, 6
        NOTE 2, N_C, 1        ; 03
        EMPTY
        EMPTY
        EMPTY                 ; 04
        EMPTY
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 06
        EMPTY
        NOTE 2, N_G, 4
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_C, 1        ; 08
        NOTE 6, N_C, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 09
        EMPTY
        EMPTY
        EMPTY                 ; 10
        EMPTY
        NOTE 7, N_C, 6
        NOTE 2, N_C, 1        ; 11
        EMPTY
        EMPTY
        EMPTY                 ; 12
        NOTE 5, N_G, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 14
        NOTE 5, N_E, 2
        NOTE 7, N_C, 6
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_b8:                    ; game
        NOTE 2, N_C, 1        ; 00
        NOTE 6, N_C, 2
        NOTE 2, N_G, 4
        EMPTY                 ; 01
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 02
        EMPTY
        NOTE 7, N_C, 6
        EMPTY                 ; 03
        EMPTY
        EMPTY
        NOTE 2, N_C, 1        ; 04
        OFF
        NOTE 5, N_F, 5
        EMPTY                 ; 05
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 06
        EMPTY
        NOTE 7, N_C, 6
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_C, 1        ; 08
        EMPTY
        NOTE 5, N_F, 5
        EMPTY                 ; 09
        EMPTY
        EMPTY
        NOTE 3, N_C, 1        ; 10
        EMPTY
        NOTE 5, N_F, 5
        EMPTY                 ; 11
        EMPTY
        EMPTY
        NOTE 2, N_G, 1        ; 12
        NOTE 5, N_C, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 13
        EMPTY
        NOTE 5, N_F, 5
        NOTE 3, N_C, 1        ; 14
        NOTE 5, N_D, 2
        NOTE 5, N_F, 5
        EMPTY                 ; 15
        EMPTY
        NOTE 5, N_F, 5

pat_t1:                    ; title
        NOTE 2, N_C, 1        ; 00
        NOTE 5, N_E, 3
        NOTE 4, N_C, 7
        EMPTY                 ; 01
        EMPTY
        NOTE 4, N_E, 7
        EMPTY                 ; 02
        EMPTY
        NOTE 4, N_G, 7
        EMPTY                 ; 03
        EMPTY
        NOTE 5, N_C, 7
        EMPTY                 ; 04
        NOTE 5, N_G, 3
        NOTE 5, N_E, 7
        EMPTY                 ; 05
        EMPTY
        NOTE 5, N_C, 7
        NOTE 3, N_C, 1        ; 06
        EMPTY
        NOTE 4, N_G, 7
        EMPTY                 ; 07
        EMPTY
        NOTE 4, N_E, 7
        NOTE 2, N_C, 1        ; 08
        NOTE 6, N_C, 3
        NOTE 4, N_C, 7
        EMPTY                 ; 09
        EMPTY
        NOTE 4, N_E, 7
        EMPTY                 ; 10
        EMPTY
        NOTE 4, N_G, 7
        EMPTY                 ; 11
        EMPTY
        NOTE 5, N_C, 7
        EMPTY                 ; 12
        NOTE 5, N_B, 3
        NOTE 5, N_E, 7
        EMPTY                 ; 13
        EMPTY
        NOTE 5, N_C, 7
        NOTE 3, N_C, 1        ; 14
        EMPTY
        NOTE 4, N_G, 7
        EMPTY                 ; 15
        EMPTY
        NOTE 4, N_E, 7

pat_t2:                    ; title
        NOTE 2, N_A, 1        ; 00
        NOTE 5, N_A, 3
        NOTE 3, N_A, 7
        EMPTY                 ; 01
        EMPTY
        NOTE 4, N_C, 7
        EMPTY                 ; 02
        EMPTY
        NOTE 4, N_E, 7
        EMPTY                 ; 03
        EMPTY
        NOTE 4, N_A, 7
        EMPTY                 ; 04
        NOTE 5, N_E, 3
        NOTE 5, N_C, 7
        EMPTY                 ; 05
        EMPTY
        NOTE 4, N_A, 7
        NOTE 3, N_A, 1        ; 06
        EMPTY
        NOTE 4, N_E, 7
        EMPTY                 ; 07
        EMPTY
        NOTE 4, N_C, 7
        NOTE 2, N_A, 1        ; 08
        NOTE 5, N_C, 3
        NOTE 3, N_A, 7
        EMPTY                 ; 09
        EMPTY
        NOTE 4, N_C, 7
        EMPTY                 ; 10
        EMPTY
        NOTE 4, N_E, 7
        EMPTY                 ; 11
        EMPTY
        NOTE 4, N_A, 7
        EMPTY                 ; 12
        EMPTY
        NOTE 5, N_C, 7
        EMPTY                 ; 13
        EMPTY
        NOTE 4, N_A, 7
        NOTE 3, N_A, 1        ; 14
        EMPTY
        NOTE 4, N_E, 7
        EMPTY                 ; 15
        EMPTY
        NOTE 4, N_C, 7

pat_t3:                    ; title
        NOTE 2, N_F, 1        ; 00
        NOTE 5, N_F, 3
        NOTE 3, N_F, 7
        EMPTY                 ; 01
        EMPTY
        NOTE 3, N_A, 7
        EMPTY                 ; 02
        EMPTY
        NOTE 4, N_C, 7
        EMPTY                 ; 03
        EMPTY
        NOTE 4, N_F, 7
        EMPTY                 ; 04
        NOTE 5, N_A, 3
        NOTE 4, N_A, 7
        EMPTY                 ; 05
        EMPTY
        NOTE 4, N_F, 7
        NOTE 3, N_F, 1        ; 06
        EMPTY
        NOTE 4, N_C, 7
        EMPTY                 ; 07
        EMPTY
        NOTE 3, N_A, 7
        NOTE 2, N_F, 1        ; 08
        NOTE 6, N_C, 3
        NOTE 3, N_F, 7
        EMPTY                 ; 09
        EMPTY
        NOTE 3, N_A, 7
        EMPTY                 ; 10
        EMPTY
        NOTE 4, N_C, 7
        EMPTY                 ; 11
        EMPTY
        NOTE 4, N_F, 7
        EMPTY                 ; 12
        NOTE 6, N_D, 3
        NOTE 4, N_A, 7
        EMPTY                 ; 13
        EMPTY
        NOTE 4, N_F, 7
        NOTE 3, N_F, 1        ; 14
        EMPTY
        NOTE 4, N_C, 7
        EMPTY                 ; 15
        EMPTY
        NOTE 3, N_A, 7

pat_t4:                    ; title
        NOTE 2, N_G, 1        ; 00
        NOTE 5, N_B, 3
        NOTE 3, N_G, 7
        EMPTY                 ; 01
        EMPTY
        NOTE 3, N_B, 7
        EMPTY                 ; 02
        EMPTY
        NOTE 4, N_D, 7
        EMPTY                 ; 03
        EMPTY
        NOTE 4, N_G, 7
        EMPTY                 ; 04
        EMPTY
        NOTE 4, N_B, 7
        EMPTY                 ; 05
        EMPTY
        NOTE 4, N_G, 7
        NOTE 3, N_G, 1        ; 06
        EMPTY
        NOTE 4, N_D, 7
        EMPTY                 ; 07
        EMPTY
        NOTE 3, N_B, 7
        NOTE 2, N_G, 1        ; 08
        NOTE 5, N_G, 3
        NOTE 3, N_G, 7
        EMPTY                 ; 09
        EMPTY
        NOTE 3, N_B, 7
        EMPTY                 ; 10
        EMPTY
        NOTE 4, N_D, 7
        EMPTY                 ; 11
        EMPTY
        NOTE 4, N_G, 7
        EMPTY                 ; 12
        EMPTY
        NOTE 4, N_B, 7
        EMPTY                 ; 13
        EMPTY
        NOTE 4, N_G, 7
        NOTE 3, N_G, 1        ; 14
        OFF
        NOTE 4, N_D, 7
        EMPTY                 ; 15
        EMPTY
        NOTE 3, N_B, 7

pat_t7:                    ; title
        NOTE 2, N_F, 1        ; 00
        NOTE 5, N_F, 3
        NOTE 3, N_F, 7
        EMPTY                 ; 01
        EMPTY
        NOTE 3, N_A, 7
        EMPTY                 ; 02
        EMPTY
        NOTE 4, N_C, 7
        EMPTY                 ; 03
        EMPTY
        NOTE 4, N_F, 7
        EMPTY                 ; 04
        NOTE 5, N_A, 3
        NOTE 4, N_A, 7
        EMPTY                 ; 05
        EMPTY
        NOTE 4, N_F, 7
        NOTE 3, N_F, 1        ; 06
        EMPTY
        NOTE 4, N_C, 7
        EMPTY                 ; 07
        EMPTY
        NOTE 3, N_A, 7
        NOTE 2, N_F, 1        ; 08
        NOTE 6, N_C, 3
        NOTE 3, N_F, 7
        EMPTY                 ; 09
        EMPTY
        NOTE 3, N_A, 7
        EMPTY                 ; 10
        NOTE 6, N_D, 3
        NOTE 4, N_C, 7
        EMPTY                 ; 11
        EMPTY
        NOTE 4, N_F, 7
        EMPTY                 ; 12
        NOTE 6, N_E, 3
        NOTE 4, N_A, 7
        EMPTY                 ; 13
        EMPTY
        NOTE 4, N_F, 7
        NOTE 3, N_F, 1        ; 14
        EMPTY
        NOTE 4, N_C, 7
        EMPTY                 ; 15
        EMPTY
        NOTE 3, N_A, 7

pat_t8:                    ; title
        NOTE 2, N_G, 1        ; 00
        NOTE 6, N_D, 3
        NOTE 3, N_G, 7
        EMPTY                 ; 01
        EMPTY
        NOTE 3, N_B, 7
        EMPTY                 ; 02
        EMPTY
        NOTE 4, N_D, 7
        EMPTY                 ; 03
        EMPTY
        NOTE 4, N_G, 7
        EMPTY                 ; 04
        EMPTY
        NOTE 4, N_B, 7
        EMPTY                 ; 05
        EMPTY
        NOTE 4, N_G, 7
        NOTE 3, N_G, 1        ; 06
        EMPTY
        NOTE 4, N_D, 7
        EMPTY                 ; 07
        EMPTY
        NOTE 3, N_B, 7
        NOTE 2, N_G, 1        ; 08
        NOTE 5, N_B, 3
        NOTE 3, N_G, 7
        EMPTY                 ; 09
        EMPTY
        NOTE 3, N_B, 7
        EMPTY                 ; 10
        EMPTY
        NOTE 4, N_D, 7
        EMPTY                 ; 11
        EMPTY
        NOTE 4, N_G, 7
        EMPTY                 ; 12
        NOTE 5, N_G, 3
        NOTE 4, N_B, 7
        EMPTY                 ; 13
        EMPTY
        NOTE 4, N_G, 7
        NOTE 3, N_G, 1        ; 14
        EMPTY
        NOTE 4, N_D, 7
        EMPTY                 ; 15
        EMPTY
        NOTE 3, N_B, 7

pat_j1:                    ; game over
        NOTE 3, N_C, 1        ; 00
        NOTE 5, N_G, 8
        EMPTY
        EMPTY                 ; 01
        EMPTY
        EMPTY
        EMPTY                 ; 02
        NOTE 5, N_E, 8
        EMPTY
        EMPTY                 ; 03
        EMPTY
        EMPTY
        EMPTY                 ; 04
        NOTE 5, N_C, 8
        EMPTY
        EMPTY                 ; 05
        EMPTY
        EMPTY
        EMPTY                 ; 06
        OFF
        EMPTY
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_G, 1        ; 08
        NOTE 5, N_D, 8
        EMPTY
        EMPTY                 ; 09
        EMPTY
        EMPTY
        EMPTY                 ; 10
        NOTE 4, N_B, 8
        EMPTY
        EMPTY                 ; 11
        EMPTY
        EMPTY
        EMPTY                 ; 12
        NOTE 4, N_G, 8
        EMPTY
        EMPTY                 ; 13
        EMPTY
        EMPTY
        EMPTY                 ; 14
        OFF
        EMPTY
        EMPTY                 ; 15
        EMPTY
        EMPTY

pat_j2:                    ; game over
        NOTE 2, N_F, 1        ; 00
        NOTE 4, N_F, 8
        EMPTY
        EMPTY                 ; 01
        EMPTY
        EMPTY
        EMPTY                 ; 02
        NOTE 4, N_E, 8
        EMPTY
        EMPTY                 ; 03
        EMPTY
        EMPTY
        NOTE 2, N_G, 1        ; 04
        NOTE 4, N_D, 8
        EMPTY
        EMPTY                 ; 05
        EMPTY
        EMPTY
        EMPTY                 ; 06
        EMPTY
        EMPTY
        EMPTY                 ; 07
        EMPTY
        EMPTY
        NOTE 2, N_C, 1        ; 08
        NOTE 4, N_C, 8
        EMPTY
        EMPTY                 ; 09
        EMPTY
        EMPTY
        EMPTY                 ; 10
        EMPTY
        EMPTY
        EMPTY                 ; 11
        EMPTY
        EMPTY
        EMPTY                 ; 12
        EMPTY
        EMPTY
        EMPTY                 ; 13
        EMPTY
        EMPTY
        EMPTY                 ; 14
        EMPTY
        EMPTY
        EMPTY                 ; 15
        OFF
        EMPTY
