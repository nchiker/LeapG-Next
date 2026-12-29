; A loaded program with two sprites, its first and its last, placed every tick. api.inc only.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
WINP    equ $C000
        org $8000
        jp none
        jp none
        jp none
        jp tick
        db "LG", API_VER
        dw 100 : db 60, 80 : dw 200
        db title_-title
title:  db "Balls"
title_:
none:   ret
tick:   ld (WINP),ix
        xor a
        ld hl,10
        ld b,20
        ld c,3
        ld d,1
        call K_SPRITE
        ld ix,(WINP)
        ld a,15
        ld hl,40
        ld b,30
        ld c,4
        ld d,1
        jp K_SPRITE
        SAVEBIN OUT,$8000,$-$8000
