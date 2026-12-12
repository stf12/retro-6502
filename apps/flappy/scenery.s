; scenery.s - Flappy's background, included by flappy.s (step 6, parallax)
;
; The skyline: a tile 8 characters wide and 5 rows high (32 x 40
; multicolour pixels), repeated along screen rows 16-20. Characters
; CH_SKY0 .. CH_SKY0+39, row by row: row 0 is characters 0-7, row 1 8-15...
;   . = %00 sky ($D021)      L = %01 white ($D022): the buildings
;   G = %10 green ($D023)    K = %11 black (colour RAM): the bushes' rim
;
;   ................................   <- row 16
;   ................................
;   ................................
;   ..................LLLLLL........
;   ..................LLLLLL........
;   ..................LLLLLL........
;   .....LLLL.........L.L.LL........
;   .....LLLL.........L.L.LL........
;   .....LLLL.........LLLLLL........   <- row 17
;   .....L.LL.........LLLLLL....LLLL
;   .....L.LL......LLLL.L.LL....LLLL
;   .....LLLL......LLLL.L.LL....LLLL
;   .....LLLL......LLLLLLLLL....L.LL
;   .....L.LL......L.LLLLLLL....L.LL
;   LLLLLL.LL......L.LL.L.LL....LLLL
;   LLLLLLLLL......LLLL.L.LL....LLLL
;   LLLLLLLLL......LLLLLLLLLLLLLL.LL   <- row 18
;   L.L.LL.LL......L.LLLLLLLLLLLL.LL
;   L.L.LL.LLLLLLLLL.LL.L.LLLLLLLLLL
;   LLLLLLLLLLLLLLLLLLL.L.LLL.LLLLLL
;   LLLLLLLLLLLLLLLLLLLLLLLLL.LLL.LL
;   L.L.LL.LLL.L.LLL.LLLLLLLLLLLL.LL
;   L.L.LL.LLL.L.LLL.LL.L.LLLLLLLLLL
;   LLLLLLLLLLLLLLLLLLL.L.LLL.LLLLLL
;   LLLLLLLLLLLLLLLLLLLLLLLLL.LLL.LL   <- row 19
;   L.L.LL.LLL.L.LLL.LLLLLLLLLLLL.LL
;   L.L.LL.LLL.L.LLL.LL.L.LLLLLLLLLL
;   LLLLLLLLLLLLLLLLLLL.L.LLL.LLLLLL
;   LLLLLLLLLLLLLLLLLLLLLLLLL.LLL.LL
;   L.K.LL.LLLKL.LLL.LKLLLLLLLKLL.LL
;   LKGKLL.LLKGK.LLL.KGKL.LLLKGKLLLL
;   LGGGLLLLLGGGLLLLLGGGL.LLLGGGLLLL
;   KGGGKLLLKGGGKLLLKGGGKLLLKGGGKLLL   <- row 20
;   GGGGGLLLGGGGGLLLGGGGGLLLGGGGGLLL
;   GGGGGKKKGGGGGKKKGGGGGKKKGGGGGKKK
;   GGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGG
;   GGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGG
;   GGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGG
;   GGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGG
;   GGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGG

skyline_chars:
        .byte $00, $00, $00, $00, $00, $00, $00, $00   ; row 0 char 0
        .byte $00, $00, $00, $00, $00, $00, $15, $15   ; row 0 char 1
        .byte $00, $00, $00, $00, $00, $00, $40, $40   ; row 0 char 2
        .byte $00, $00, $00, $00, $00, $00, $00, $00   ; row 0 char 3
        .byte $00, $00, $00, $05, $05, $05, $04, $04   ; row 0 char 4
        .byte $00, $00, $00, $55, $55, $55, $45, $45   ; row 0 char 5
        .byte $00, $00, $00, $00, $00, $00, $00, $00   ; row 0 char 6
        .byte $00, $00, $00, $00, $00, $00, $00, $00   ; row 0 char 7
        .byte $00, $00, $00, $00, $00, $00, $55, $55   ; row 1 char 0
        .byte $15, $11, $11, $15, $15, $11, $51, $55   ; row 1 char 1
        .byte $40, $40, $40, $40, $40, $40, $40, $40   ; row 1 char 2
        .byte $00, $00, $01, $01, $01, $01, $01, $01   ; row 1 char 3
        .byte $05, $05, $54, $54, $55, $15, $14, $54   ; row 1 char 4
        .byte $55, $55, $45, $45, $55, $55, $45, $45   ; row 1 char 5
        .byte $00, $00, $00, $00, $00, $00, $00, $00   ; row 1 char 6
        .byte $00, $55, $55, $55, $45, $45, $55, $55   ; row 1 char 7
        .byte $55, $44, $44, $55, $55, $44, $44, $55   ; row 2 char 0
        .byte $55, $51, $51, $55, $55, $51, $51, $55   ; row 2 char 1
        .byte $40, $40, $55, $55, $55, $51, $51, $55   ; row 2 char 2
        .byte $01, $01, $55, $55, $55, $15, $15, $55   ; row 2 char 3
        .byte $55, $15, $14, $54, $55, $15, $14, $54   ; row 2 char 4
        .byte $55, $55, $45, $45, $55, $55, $45, $45   ; row 2 char 5
        .byte $55, $55, $55, $45, $45, $55, $55, $45   ; row 2 char 6
        .byte $45, $45, $55, $55, $45, $45, $55, $55   ; row 2 char 7
        .byte $55, $44, $44, $55, $55, $4C, $7B, $6A   ; row 3 char 0
        .byte $55, $51, $51, $55, $55, $51, $51, $55   ; row 3 char 1
        .byte $55, $51, $51, $55, $55, $5D, $7B, $6A   ; row 3 char 2
        .byte $55, $15, $15, $55, $55, $15, $15, $55   ; row 3 char 3
        .byte $55, $15, $14, $54, $55, $1D, $3B, $6A   ; row 3 char 4
        .byte $55, $55, $45, $45, $55, $55, $45, $45   ; row 3 char 5
        .byte $45, $55, $55, $45, $45, $5D, $7B, $6A   ; row 3 char 6
        .byte $45, $45, $55, $55, $45, $45, $55, $55   ; row 3 char 7
        .byte $EA, $AA, $AA, $AA, $AA, $AA, $AA, $AA   ; row 4 char 0
        .byte $D5, $95, $BF, $AA, $AA, $AA, $AA, $AA   ; row 4 char 1
        .byte $EA, $AA, $AA, $AA, $AA, $AA, $AA, $AA   ; row 4 char 2
        .byte $D5, $95, $BF, $AA, $AA, $AA, $AA, $AA   ; row 4 char 3
        .byte $EA, $AA, $AA, $AA, $AA, $AA, $AA, $AA   ; row 4 char 4
        .byte $D5, $95, $BF, $AA, $AA, $AA, $AA, $AA   ; row 4 char 5
        .byte $EA, $AA, $AA, $AA, $AA, $AA, $AA, $AA   ; row 4 char 6
        .byte $D5, $95, $BF, $AA, $AA, $AA, $AA, $AA   ; row 4 char 7

; The clouds: three hires sprites (24 x 21, # = white), shown expanded
; behind the characters.
cloud_frames:
        ; cloud 0
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $0E, $00     ; ............###.........
        .byte $00, $7F, $C0     ; .........#########......
        .byte $00, $FF, $E0     ; ........###########.....
        .byte $01, $FF, $F0     ; .......#############....
        .byte $03, $FF, $F0     ; ......##############....
        .byte $0F, $FF, $F0     ; ....################....
        .byte $1F, $FF, $FC     ; ...###################..
        .byte $3F, $FF, $FE     ; ..#####################.
        .byte $3F, $FF, $FF     ; ..######################
        .byte $7F, $FF, $FF     ; .#######################
        .byte $3F, $FF, $FF     ; ..######################
        .byte $3F, $FF, $FF     ; ..######################
        .byte $1F, $FF, $FF     ; ...#####################
        .byte $0F, $FF, $FE     ; ....###################.
        .byte $03, $FF, $FC     ; ......################..
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte 0
        ; cloud 1
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $38, $00     ; ..........###...........
        .byte $00, $FE, $E0     ; ........#######.###.....
        .byte $01, $FF, $F8     ; .......##############...
        .byte $03, $FF, $FC     ; ......################..
        .byte $0F, $FF, $FE     ; ....###################.
        .byte $1F, $FF, $FE     ; ...####################.
        .byte $3F, $FF, $FF     ; ..######################
        .byte $3F, $FF, $FE     ; ..#####################.
        .byte $7F, $FF, $FE     ; .######################.
        .byte $3F, $FF, $FE     ; ..#####################.
        .byte $3F, $FF, $FF     ; ..######################
        .byte $1F, $FF, $FE     ; ...####################.
        .byte $0F, $FF, $1C     ; ....############...###..
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte 0
        ; cloud 2
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $07, $00     ; .............###........
        .byte $00, $1F, $C0     ; ...........#######......
        .byte $03, $FF, $E0     ; ......#############.....
        .byte $07, $FF, $F0     ; .....###############....
        .byte $0F, $FF, $F0     ; ....################....
        .byte $0F, $FF, $F8     ; ....#################...
        .byte $1F, $FF, $FC     ; ...###################..
        .byte $0F, $FF, $FC     ; ....##################..
        .byte $0F, $FF, $FE     ; ....###################.
        .byte $07, $FF, $FC     ; .....#################..
        .byte $03, $E7, $FC     ; ......#####..#########..
        .byte $00, $00, $F8     ; ................#####...
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte $00, $00, $00     ; ........................
        .byte 0
