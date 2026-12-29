; The showpiece: a 16-colour picture, and balls made of hardware sprites bouncing over its window.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"

NBALL   equ 8
WINP    equ $C000
BALLS   equ $C002               ; NBALL x 6: x (word), y (byte), dx, dy, spare

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 192 : db 40, 100 : dw 208
        db title_-title
title:  db "Harbour"
title_:

init:   ld a,0
        ld hl,shapes
.s:     push af
        push hl
        call G_SHAPE
        pop hl
        pop af
        inc h
        inc a
        cp 4
        jr c,.s
        ld hl,start
        ld de,BALLS
        ld bc,NBALL*6
        ldir
key:    ret

draw:   ld (WINP),ix
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld de,8
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,15
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,192
        ld (GA+4),hl
        ld hl,96
        ld (GA+6),hl
        ld hl,picture
        call G_IMAGE
        xor a
        call G_SETPAIR
        ld ix,(WINP)
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld de,12
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,68
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,words
        ld (GA+4),hl
        ld a,words_-words
        ld (GA+6),a
        jp G_TEXT

; once a frame: each ball on, turned back at the window's edges (whatever its size now), and placed
tick:   ld (WINP),ix
        ld iy,BALLS
        ld b,0
.b:     push bc
        ld ix,(WINP)
        ld e,(ix+WIN_W)         ; right = w - 18
        ld d,(ix+WIN_W+1)
        ld hl,-18
        add hl,de
        ex de,hl
        ld l,(iy+0)
        ld h,(iy+1)
        ld a,(iy+3)
        ld c,a
        rla
        sbc a,a
        ld b,a
        add hl,bc
        bit 7,h
        jr nz,.lo
        ld a,h
        or a
        jr nz,.hi
        ld a,l
        cp 2
        jr nc,.hi
.lo:    ld hl,2
        jr .turnx
.hi:    push hl
        or a
        sbc hl,de
        pop hl
        jr c,.xok
        ex de,hl
.turnx: xor a
        sub (iy+3)
        ld (iy+3),a
.xok:   ld (iy+0),l
        ld (iy+1),h
        ld a,(ix+WIN_H)         ; bottom = h - 9
        sub 9
        ld e,a
        ld a,(iy+2)
        add a,(iy+4)
        cp 12
        jr nc,.ylo
        ld a,12
        jr .turny
.ylo:   cp e
        jr c,.yok
        ld a,e
.turny: ld d,a
        xor a
        sub (iy+4)
        ld (iy+4),a
        ld a,d
.yok:   ld (iy+2),a
        pop bc
        push bc
        ld a,b
        and 3
        ld c,a                  ; the shape
        ld a,b
        ld b,(iy+2)
        ld d,1
        call K_SPRITE
        ld de,6
        add iy,de
        pop bc
        inc b
        ld a,b
        cp NBALL
        jp c,.b
        ret

start:  dw 20 : db 20, 2, 1, 0
        dw 60 : db 40, -2, 1, 0
        dw 100 : db 60, 4, -1, 0
        dw 140 : db 30, -4, 1, 0
        dw 170 : db 70, 2, -1, 0
        dw 40 : db 80, -2, -1, 0
        dw 90 : db 16, 4, 1, 0
        dw 150 : db 50, -2, 2, 0
words:  db "16 colours and sprites"
words_:
picture:INCBIN "build/desk/picture.bin"
        ALIGN 256
shapes: INCBIN "build/desk/balls.bin"
        ASSERT $ <= $C000
        ds $C000-$,0
        SAVEBIN OUT,$8000,$4000
