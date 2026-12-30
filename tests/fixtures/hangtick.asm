; its tick hangs once a box has been asked for, its own or not (tests/dialog.mjs)
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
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
key:    ret
tick:   ld a,($E520)
        cp 1
stuck:  jr z,stuck
        ret
        SAVEBIN OUT,$8000,$-$8000
