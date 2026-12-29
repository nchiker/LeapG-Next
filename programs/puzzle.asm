; The 15-tile puzzle, a program for the desktop. Click a tile in the gap's row or column to slide it (and those between);
; I J K L slide the tile below, right of, above or left of the gap; N deals again. The rules are LeapG's (docs/PUZZLE.md).
        DEVICE NOSLOT64K
        INCLUDE "api.inc"

BOARD   equ $C000               ; 16 cells: 1-15, 0 the gap
GAP     equ $C010
MOVES   equ $C012               ; word
SEED    equ $C014               ; word
WINP    equ $C016
CELL    equ $C018               ; the cell being drawn
TEXT    equ $C020

BX      equ 12                  ; the board
BY      equ 17
CW      equ 54
CH      equ 17
STEPX   equ 56
STEPY   equ 18

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 24 : db 60, 104 : dw 248
        db title_-title
title:  db "Puzzle"
title_:

init:   ld a,r
        ld h,a
        ld l,$A7
        ld (SEED),hl
        jp deal
tick:   ret

key:    ld (WINP),ix
        cp 2
        jp z,click
        cp "n"
        jr nz,.d
        call deal
        jp all
.d:     push af                 ; (solved uses the registers)
        call solved
        pop bc
        ret z                   ; done: only N does anything now
        ld a,b
        ld b,4                  ; I J K L: the gap moves the other way
        cp "i"
        jr z,.go
        ld b,-4
        cp "k"
        jr z,.go
        ld b,1
        cp "j"
        jr z,.go
        ld b,-1
        cp "l"
        ret nz
.go:    ld a,(GAP)
        call neighbour          ; A = the cell beside the gap in direction B, carry = none
        ret c
        call slide
        call count
        jp all

; A = a cell, B = +-1 or +-4: A = the cell that way, carry = off the board
neighbour:
        ld c,a
        ld a,b
        cp 4
        jr z,.down
        cp -4
        jr z,.up
        cp 1
        jr z,.right
        ld a,c
        and 3
        scf
        ret z
        ld a,c
        dec a
        or a
        ret
.right: ld a,c
        and 3
        cp 3
        scf
        ret z
        ld a,c
        inc a
        or a
        ret
.down:  ld a,c
        add a,4
        cp 16
        ccf
        ret
.up:    ld a,c
        sub 4
        ret

; A = a cell beside the gap: its tile goes into the gap
slide:  ld e,a
        ld d,0
        ld hl,BOARD
        add hl,de
        ld c,(hl)
        ld (hl),0
        ld a,(GAP)
        push af
        ld a,e
        ld (GAP),a
        pop af
        ld e,a
        ld hl,BOARD
        add hl,de
        ld (hl),c
        ret
count:  ld hl,(MOVES)
        inc hl
        ld (MOVES),hl
        ret

deal:   ld hl,BOARD
        ld b,15
        ld a,1
.s:     ld (hl),a
        inc hl
        inc a
        djnz .s
        ld (hl),0
        ld a,15
        ld (GAP),a
        ld b,200                ; legal moves from the solved board, so it can always be solved
.m:     push bc
        call random
        and 3
        ld hl,dirs
        ld e,a
        ld d,0
        add hl,de
        ld b,(hl)
        ld a,(GAP)
        call neighbour
        call nc,slide
        pop bc
        djnz .m
        call solved
        jr z,deal
        ld hl,0
        ld (MOVES),hl
        ret
dirs:   db 1,-1,4,-4

random: ld hl,(SEED)
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de               ; x 5
        ld de,$3711
        add hl,de
        ld (SEED),hl
        ld a,h
        ret

; Z = the tiles are in order
solved: ld hl,BOARD
        ld b,15
        ld c,1
.s:     ld a,(hl)
        cp c
        ret nz
        inc hl
        inc c
        djnz .s
        xor a
        ret

; a click: the tile there, and those between it and the gap, slide toward the gap
click:  call solved
        ret z
        call K_MOUSE            ; HL = x, B = y in the window
        ld a,b
        sub BY
        ret c
        ld c,-4
.row:   ld b,a
        ld a,c
        add a,4
        ld c,a
        ld a,b
        sub STEPY
        jr nc,.row
        add a,STEPY
        cp CH                   ; in the gap under a row
        ret nc
        ld a,c
        cp 16
        ret nc
        ld a,h
        or a
        ret nz
        ld a,l
        sub BX
        ret c
        dec c
.col:   inc c
        sub STEPX
        jr nc,.col
        add a,STEPX
        cp CW
        ret nc
        ld a,l
        cp BX+4*STEPX
        ret nc
        ld a,(GAP)              ; C = the cell clicked
        cp c
        ret z
        ld d,a
        xor c
        and $0C
        jr nz,.notrow
        ld b,1                  ; same row
        ld a,c
        cp d
        jr nc,.go
        ld b,-1
        jr .go
.notrow:ld a,d
        xor c
        and 3
        ret nz
        ld b,4                  ; same column
        ld a,c
        cp d
        jr nc,.go
        ld b,-4
.go:    ld a,(GAP)
        push bc
        call neighbour
        pop bc
        ret c
        push bc
        call slide
        pop bc
        ld a,(GAP)
        cp c
        jr nz,.go
        call count
all:    ld ix,(WINP)            ; the whole inside
        ld hl,2
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld a,(ix+WIN_H)
        dec a
        ld c,a
        ld b,12
        jp K_INVWIN

draw:   ld (WINP),ix
        xor a
        call G_SETPAIR
        xor a
.c:     ld (CELL),a
        ld e,a
        ld d,0
        ld hl,BOARD
        add hl,de
        ld a,(hl)
        or a
        call nz,tile
        ld a,(CELL)
        inc a
        cp 16
        jr c,.c
        ld hl,(MOVES)           ; "Moves: nnnnn" or "Solved! Moves: nnnnn"
        ld de,TEXT+15
        call K_NUM
        ld hl,words
        ld de,TEXT
        ld bc,15
        ldir
        ld hl,TEXT+15           ; leading zeros off
        ld b,5
.z:     ld a,(hl)
        cp "0"
        jr nz,.nz
        ld a,b
        cp 1
        jr z,.nz
        inc hl
        dec b
        jr .z
.nz:    ld c,b                  ; the digits
        ld b,0
        ld de,TEXT+15
        push bc
        ldir
        pop bc
        push bc                 ; (C: the digits)
        call solved
        pop bc
        ld a,c
        jr nz,.open
        add a,15
        ld hl,TEXT
        ld b,a
        jr .say
.open:  add a,7
        ld hl,TEXT+8
        ld b,a
.say:   ld ix,(WINP)
        ld (GA+4),hl
        ld a,b
        ld (GA+6),a
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld de,BX
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,BY+4*STEPY+3
        ld l,a
        ld h,0
        ld (GA+2),hl
        jp G_TEXT
words:  db "Solved! Moves: "

; A = the tile on it, (CELL) = where
tile:   ld l,a
        ld h,0
        ld de,TEXT+24
        call K_NUM              ; five digits: the last two are the number
        xor a
        call G_SETCOL
        ld ix,(WINP)
        ld a,(CELL)
        and 3
        ld b,a
        inc b
        ld hl,BX-STEPX
        ld de,STEPX
.x:     add hl,de
        djnz .x
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ld (GA),hl
        ld a,(CELL)
        rrca
        rrca
        and 3
        ld b,a
        inc b
        ld a,(ix+WIN_Y)
        add a,BY-STEPY
.y:     add a,STEPY
        djnz .y
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,CW
        ld (GA+4),hl
        ld hl,CH
        ld (GA+6),hl
        call G_FRAME
        ld hl,(GA)
        ld de,CW/2-9
        add hl,de
        ld (GA),hl
        ld hl,GA+2
        ld a,(hl)
        add a,5
        ld (hl),a
        ld hl,TEXT+27
        ld b,2
        ld a,(hl)
        cp "0"
        jr nz,.two
        inc hl
        dec b
        ld de,(GA)
        inc de
        inc de
        inc de
        inc de
        ld (GA),de
.two:   ld (GA+4),hl
        ld a,b
        ld (GA+6),a
        jp G_TEXT

        ASSERT $ <= $C000
        ds $C000-$,0
        SAVEBIN OUT,$8000,$4000
