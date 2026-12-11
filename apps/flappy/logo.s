; logo.s - the title logo, included by flappy.s (step 7)
;
; "FLAP 64" in 4 rows of 20 multicolour characters (80 x 32 pixels),
; screen rows LOGO_ROW..LOGO_ROW+3 from column LOGO_COL. The letters are
; %10 pixels: $D023, changed by raster interrupts into six stripes (see
; logo_irq); the outline is %11, black from the colour RAM.
;   . = %00 sky ($D021)   G = %10 the stripes ($D023)   K = %11 black
;
;   KKKKKKKKKKKKKKKKKK........KKKKKKKK..KKKKKKKKKK............KKKKKKKK..KKKKKKKKKKKK
;   KGGGGGGGGGGKKGGGGK........KGGGGGGK..KGGGGGGGGK............KGGGGGGK..KGGGGKKGGGGK
;   KGGGGGGGGGGKKGGGGK........KGGGGGGK..KGGGGGGGGK............KGGGGGGK..KGGGGKKGGGGK
;   KGGGGGGGGGGKKGGGGK........KGGGGGGK..KGGGGGGGGK............KGGGGGGK..KGGGGKKGGGGK
;   KGGGGGGGGGGKKGGGGK........KGGGGGGK..KGGGGGGGGK............KGGGGGGK..KGGGGKKGGGGK
;   KGGGGGGGGGGKKGGGGK......KKKGGGGGGKKKKGGGGGGGGKKK........KKKGGGGGGK..KGGGGKKGGGGK
;   KGGGGGGGGGGKKGGGGK......KGGGGKKGGGGKKGGGGKKGGGGK........KGGGGKKKKK..KGGGGKKGGGGK
;   KGGGGGGGGGGKKGGGGK......KGGGGKKGGGGKKGGGGKKGGGGK........KGGGGK......KGGGGKKGGGGK
;   KGGGGGGGGGGKKGGGGK......KGGGGKKGGGGKKGGGGKKGGGGK........KGGGGK......KGGGGKKGGGGK
;   KGGGGGGGGGGKKGGGGK......KGGGGKKGGGGKKGGGGKKGGGGK........KGGGGK......KGGGGKKGGGGK
;   KGGGGGGGGGGKKGGGGK......KGGGGKKGGGGKKGGGGKKGGGGK........KGGGGKKKKK..KGGGGKKGGGGK
;   KGGGGKKKKKKKKGGGGK......KGGGGKKGGGGKKGGGGKKGGGGK........KGGGGGGGGK..KGGGGGGGGGGK
;   KGGGGK......KGGGGK......KGGGGKKGGGGKKGGGGKKGGGGK........KGGGGGGGGK..KGGGGGGGGGGK
;   KGGGGK......KGGGGK......KGGGGKKGGGGKKGGGGKKGGGGK........KGGGGGGGGK..KGGGGGGGGGGK
;   KGGGGK......KGGGGK......KGGGGKKGGGGKKGGGGKKGGGGK........KGGGGGGGGK..KGGGGGGGGGGK
;   KGGGGKKKKK..KGGGGK......KGGGGKKGGGGKKGGGGKKGGGGK........KGGGGGGGGKKKKGGGGGGGGGGK
;   KGGGGGGGGK..KGGGGK......KGGGGGGGGGGKKGGGGGGGGKKK........KGGGGKKGGGGKKKKKKKKGGGGK
;   KGGGGGGGGK..KGGGGK......KGGGGGGGGGGKKGGGGGGGGK..........KGGGGKKGGGGK......KGGGGK
;   KGGGGGGGGK..KGGGGK......KGGGGGGGGGGKKGGGGGGGGK..........KGGGGKKGGGGK......KGGGGK
;   KGGGGGGGGK..KGGGGK......KGGGGGGGGGGKKGGGGGGGGK..........KGGGGKKGGGGK......KGGGGK
;   KGGGGGGGGK..KGGGGKKKKKKKKGGGGGGGGGGKKGGGGGGGGK..........KGGGGKKGGGGK......KGGGGK
;   KGGGGKKKKK..KGGGGGGGGGGKKGGGGKKGGGGKKGGGGKKKKK..........KGGGGKKGGGGK......KGGGGK
;   KGGGGK......KGGGGGGGGGGKKGGGGKKGGGGKKGGGGK..............KGGGGKKGGGGK......KGGGGK
;   KGGGGK......KGGGGGGGGGGKKGGGGKKGGGGKKGGGGK..............KGGGGKKGGGGK......KGGGGK
;   KGGGGK......KGGGGGGGGGGKKGGGGKKGGGGKKGGGGK..............KGGGGKKGGGGK......KGGGGK
;   KGGGGK......KGGGGGGGGGGKKGGGGKKGGGGKKGGGGK..............KGGGGKKGGGGK......KGGGGK
;   KGGGGK......KGGGGGGGGGGKKGGGGKKGGGGKKGGGGK..............KKKGGGGGGKKK......KGGGGK
;   KGGGGK......KGGGGGGGGGGKKGGGGKKGGGGKKGGGGK................KGGGGGGK........KGGGGK
;   KGGGGK......KGGGGGGGGGGKKGGGGKKGGGGKKGGGGK................KGGGGGGK........KGGGGK
;   KGGGGK......KGGGGGGGGGGKKGGGGKKGGGGKKGGGGK................KGGGGGGK........KGGGGK
;   KGGGGK......KGGGGGGGGGGKKGGGGKKGGGGKKGGGGK................KGGGGGGK........KGGGGK
;   KKKKKK......KKKKKKKKKKKKKKKKKKKKKKKKKKKKKK................KKKKKKKK........KKKKKK

NLOGOCHARS = 36

; the characters, CH_LOGO0 onwards
logo_chars:
        .byte $FF, $EA, $EA, $EA, $EA, $EA, $EA, $EA   ; 0
        .byte $FF, $AA, $AA, $AA, $AA, $AA, $AA, $AA   ; 1
        .byte $FF, $AB, $AB, $AB, $AB, $AB, $AB, $AB   ; 2
        .byte $F0, $B0, $B0, $B0, $B0, $B0, $B0, $B0   ; 3
        .byte $0F, $0E, $0E, $0E, $0E, $FE, $EA, $EA   ; 4
        .byte $FF, $AA, $AA, $AA, $AA, $AA, $BE, $BE   ; 5
        .byte $F0, $B0, $B0, $B0, $B0, $BF, $AB, $AB   ; 6
        .byte $FF, $AA, $AA, $AA, $AA, $AA, $BF, $B0   ; 7
        .byte $F0, $B0, $B0, $B0, $B0, $B0, $F0, $00   ; 8
        .byte $FF, $BE, $BE, $BE, $BE, $BE, $BE, $BE   ; 9
        .byte $EA, $EA, $EA, $EA, $EA, $EA, $EA, $EA   ; 10
        .byte $AA, $AA, $AA, $BF, $B0, $B0, $B0, $BF   ; 11
        .byte $AB, $AB, $AB, $FF, $00, $00, $00, $F0   ; 12
        .byte $B0, $B0, $B0, $B0, $B0, $B0, $B0, $B0   ; 13
        .byte $BE, $BE, $BE, $BE, $BE, $BE, $BE, $BE   ; 14
        .byte $AB, $AB, $AB, $AB, $AB, $AB, $AB, $AB   ; 15
        .byte $B0, $B0, $BF, $AA, $AA, $AA, $AA, $AA   ; 16
        .byte $00, $00, $F0, $B0, $B0, $B0, $B0, $BF   ; 17
        .byte $BE, $BE, $BE, $AA, $AA, $AA, $AA, $AA   ; 18
        .byte $AA, $AA, $AA, $AA, $AA, $BF, $B0, $B0   ; 19
        .byte $B0, $B0, $B0, $B0, $B0, $F0, $00, $00   ; 20
        .byte $B0, $B0, $B0, $B0, $BF, $AA, $AA, $AA   ; 21
        .byte $00, $00, $00, $00, $FF, $AB, $AB, $AB   ; 22
        .byte $AA, $AA, $AA, $AA, $AA, $BE, $BE, $BE   ; 23
        .byte $BF, $B0, $B0, $B0, $B0, $F0, $00, $00   ; 24
        .byte $FF, $00, $00, $00, $00, $00, $00, $00   ; 25
        .byte $FE, $0E, $0E, $0E, $0E, $0E, $0E, $0E   ; 26
        .byte $EA, $EA, $EA, $EA, $EA, $EA, $EA, $FF   ; 27
        .byte $B0, $B0, $B0, $B0, $B0, $B0, $B0, $F0   ; 28
        .byte $AA, $AA, $AA, $AA, $AA, $AA, $AA, $FF   ; 29
        .byte $AB, $AB, $AB, $AB, $AB, $AB, $AB, $FF   ; 30
        .byte $BE, $BE, $BE, $BE, $BE, $BE, $BE, $FF   ; 31
        .byte $EA, $EA, $FE, $0E, $0E, $0E, $0E, $0F   ; 32
        .byte $BE, $BE, $AA, $AA, $AA, $AA, $AA, $FF   ; 33
        .byte $AB, $AB, $BF, $B0, $B0, $B0, $B0, $F0   ; 34
        .byte $0E, $0E, $0E, $0E, $0E, $0E, $0E, $0F   ; 35

; the screen: character of each cell, row by row; $FF = empty
logo_map:
        .byte CH_LOGO0+0, CH_LOGO0+1, CH_LOGO0+2, CH_LOGO0+0, CH_LOGO0+3, $FF, CH_LOGO0+4, CH_LOGO0+5, CH_LOGO0+6, CH_LOGO0+0, CH_LOGO0+5, CH_LOGO0+6, $FF, $FF, CH_LOGO0+4, CH_LOGO0+7, CH_LOGO0+8, CH_LOGO0+0, CH_LOGO0+9, CH_LOGO0+2
        .byte CH_LOGO0+10, CH_LOGO0+11, CH_LOGO0+12, CH_LOGO0+10, CH_LOGO0+13, $FF, CH_LOGO0+10, CH_LOGO0+14, CH_LOGO0+15, CH_LOGO0+10, CH_LOGO0+14, CH_LOGO0+15, $FF, $FF, CH_LOGO0+10, CH_LOGO0+16, CH_LOGO0+17, CH_LOGO0+10, CH_LOGO0+18, CH_LOGO0+15
        .byte CH_LOGO0+10, CH_LOGO0+19, CH_LOGO0+20, CH_LOGO0+10, CH_LOGO0+21, CH_LOGO0+22, CH_LOGO0+10, CH_LOGO0+23, CH_LOGO0+15, CH_LOGO0+10, CH_LOGO0+19, CH_LOGO0+24, $FF, $FF, CH_LOGO0+10, CH_LOGO0+14, CH_LOGO0+15, CH_LOGO0+25, CH_LOGO0+26, CH_LOGO0+15
        .byte CH_LOGO0+27, CH_LOGO0+28, $FF, CH_LOGO0+27, CH_LOGO0+29, CH_LOGO0+30, CH_LOGO0+27, CH_LOGO0+31, CH_LOGO0+30, CH_LOGO0+27, CH_LOGO0+28, $FF, $FF, $FF, CH_LOGO0+32, CH_LOGO0+33, CH_LOGO0+34, $FF, CH_LOGO0+35, CH_LOGO0+30
