; A faulty loaded program: init never returns (tests/load.mjs). api.inc only.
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
init:   jr init
draw:
key:
tick:   ret
        SAVEBIN OUT,$8000,$-$8000
