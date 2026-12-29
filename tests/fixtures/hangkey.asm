; A faulty loaded program: CAPS SHIFT + H makes key never return (tests/load.mjs). api.inc only.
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
draw:
tick:   ret
key:    cp 'h'+128
stuck:  jr z,stuck
        ret
        SAVEBIN OUT,$8000,$-$8000
