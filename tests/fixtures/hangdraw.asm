; A faulty loaded program: after the key D, draw never returns (-DATOPEN: the first draw) (tests/load.mjs). api.inc only.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
FLAG    equ $C000
        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 100 : db 50, 80 : dw 240
        db title_-title
title:  db "Faulty"
title_:
init:
tick:   ret
draw:
        IFDEF ATOPEN
atopen: jr atopen
        ELSE
        ld a,(FLAG)
        or a
stuck:  jr nz,stuck
        ret
        ENDIF
key:    cp 'd'
        ret nz
        ld (FLAG),a
        ld hl,2
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld b,14
        ld c,30
        jp K_INVWIN
        SAVEBIN OUT,$8000,$-$8000
