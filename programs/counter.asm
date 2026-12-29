; The test program of phase 2a, and the example of how a program is written: it includes api.inc and nothing else of the
; kernel. Built twice (-DSECOND for the second). It counts the keys it is given and the seconds its window has been open.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"

KEYS    equ $C000
SECONDS equ $C002
BUF     equ $C004
HANGDRAW equ $C012
WINP    equ $C010               ; the window being drawn (the drawing calls use IX)

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        IFNDEF SECOND
        dw 48 : db 24, 100 : dw 288
        db title_-title
title:  db "Counter"
title_:
        ELSE
        dw 200 : db 72, 96 : dw 272
        db title_-title
title:  db "Second Counter"
title_:
        ENDIF

init:   ret
draw:   ld a,(HANGDRAW)
        or a
stuck:  jr nz,stuck
        ld (WINP),ix
        xor a
        call G_SETPAIR
        ld hl,(KEYS)
        ld de,BUF
        call K_NUM
        ld hl,keys
        ld b,keys_-keys
        ld c,14
        call label
        ld hl,(SECONDS)
        ld de,BUF
        call K_NUM
        ld hl,secs
        ld b,secs_-secs
        ld c,24
        call label
        ld hl,own
        ld b,own_-own
        ld c,38
        call line
        ld hl,l2
        ld b,l2_-l2
        ld c,48
        call line
        ld hl,l3
        ld b,l3_-l3
        ld c,58
        jp line
; HL = text, B = length, C = units below the window's top: at its left edge + 12
line:   ld ix,(WINP)
        ld (GA+4),hl
        ld a,b
        ld (GA+6),a
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld de,12
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,c
        ld l,a
        ld h,0
        ld (GA+2),hl
        jp G_TEXTC
label:  call line               ; then the number after it
        ld (GA),hl
        ld hl,BUF
        ld (GA+4),hl
        ld a,5
        ld (GA+6),a
        jp G_TEXTC
; CAPS SHIFT + H hangs here and CAPS SHIFT + J in the next draw, on purpose: to try the way out (hold BREAK)
key:    cp 2                    ; a click: not a key
        ret z
        cp 'h'+128
hang:   jr z,hang
        cp 's'+128              ; CAPS SHIFT + S keeps the count on the card, CAPS SHIFT + L brings it back
        jr z,save
        cp 'l'+128
        jr z,load
        cp 'j'+128
        jr nz,count
        ld (HANGDRAW),a
        ld b,14
        ld c,22
        jr dirty
save:   ld hl,fname
        ld de,KEYS
        ld bc,2
        jp K_SAVE
load:   push ix
        ld hl,fname
        ld de,KEYS
        ld bc,2
        call K_LOAD
        pop ix
        ret c
        ld b,14
        ld c,22
        jr dirty
        IFNDEF SECOND
fname:  db "COUNT1.DAT",0
        ELSE
fname:  db "COUNT2.DAT",0
        ENDIF
count:  ld hl,(KEYS)
        inc hl
        ld (KEYS),hl
        ld b,14
        ld c,22
        jr dirty
tick:   or a
        ret z
        ld e,a
        ld d,0
        ld hl,(SECONDS)
        add hl,de
        ld (SECONDS),hl
        ld b,24
        ld c,32
dirty:  ld hl,2
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        jp K_INVWIN
keys:   db "Keys given to me: "
keys_:
secs:   db "Seconds open: "
secs_:
        IFNDEF SECOND
own:    db "This window is the first program's."
        ELSE
own:    db "And this is the second's, with its own memory."
        ENDIF
own_:
l2:     db "The quick brown fox jumps over the lazy dog."
l2_:
l3:     db "Sphinx of black quartz, judge my vow. 0123456789"
l3_:
        ASSERT $ <= $C000
        ds $C000-$,0
        SAVEBIN OUT,$8000,$4000
