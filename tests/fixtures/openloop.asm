; A program that opens and closes H.BIN for ever once "h" is pressed, for tests/banks.mjs: BREAK cuts in at any step.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 40 : db 40, 60 : dw 240
        db 5, "Loopo"
        ds 40,0
init:   ret
draw:   ret
tick:   ret
key:    cp "h"
        ret nz
.l:     ld hl,NAME
        call K_ROPEN
        call K_RCLOSE
        jr .l
NAME:   db "H.BIN",0
        SAVEBIN OUT,$8000,$-$8000
