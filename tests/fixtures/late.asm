; asks for one box, at its TK-th tick (tests/dialog.mjs)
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
title:  db "Nagger"
title_:
init:
draw:
key:    ret
tick:   ld hl,(cnt)
        inc hl
        ld (cnt),hl
        ld de,TK
        or a
        sbc hl,de
        ret nz
        ld hl,blk
        jp K_DIALOG
cnt:    dw 0
blk:    dw 200 : db 1 : dw s : db 1,0,0 : dw o : db 0,0
s:      db "Again",0
o:      db "OK",0
        SAVEBIN OUT,$8000,$-$8000
