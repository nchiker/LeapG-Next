; For tests/hide.mjs: on every tick it counts, asks for its window to be painted and places a sprite; the test pokes
; ASK: 1 = put a box up, 2 = close my window.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
TICKS   equ $C000
ASK     equ $C002
DRAWS   equ $C004
        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 100 : db 50, 80 : dw 240
        db title_-title
title:  db "Hider"
title_:
init:   xor a
        ld hl,shape
        call G_SHAPE
key:    ret
draw:   ld hl,(DRAWS)
        inc hl
        ld (DRAWS),hl
        ret
tick:   ld hl,(TICKS)
        inc hl
        ld (TICKS),hl
        push ix
        xor a
        ld hl,20
        ld b,20
        ld c,a
        ld d,1
        call K_SPRITE
        pop ix
        ld a,(ASK)
        cp 2
        jr z,.close
        or a
        jr z,.paint
        xor a
        ld (ASK),a
        ld hl,blk
        jp K_DIALOG
.close: xor a
        ld (ASK),a
        jp K_CLOSE
.paint: ld hl,2
        ld de,100
        ld b,20
        ld c,30
        jp K_INVWIN
blk:    dw 200 : db 1 : dw s : db 1,0,0 : dw o : db 0,0
s:      db "Still here",0
o:      db "OK",0
shape:  ds 256,0
        SAVEBIN OUT,$8000,$-$8000
