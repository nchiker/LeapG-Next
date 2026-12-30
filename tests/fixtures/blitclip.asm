; K_BLIT to the screen, inside and wholly clipped away (B), and K_PALETTE 0 without owning one (N) (tests/paint.mjs).
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
RES     equ $C000               ; in my data bank: 6 results
        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 100 : db 50, 80 : dw 240
        db title_-title
title:  db "Blits"
title_:
init:   ld hl,RES
        ld de,RES+1
        ld bc,5
        ld (hl),$55
        ldir
        ret
draw:
tick:   ret
key:    cp 'n'
        jr z,none
        cp 'b'
        ret nz
        ld hl,view
        ld de,GA
        ld bc,8
        ldir
        call K_VIEW
        call note
        ld hl,inside
        call blit
        ld hl,right
        call blit
        ld hl,below
        call blit
        ld hl,left
        call blit
        ld hl,above
blit:   call K_BLIT
note:   sbc a,a                 ; 255 = carry
        ld hl,(next)
        ld (hl),a
        inc hl
        ld (next),hl
        ret
none:   ld hl,0
        jp K_PALETTE
        MACRO BLOCK x, line
        db BL_MINE, BL_SCREEN
        dw pixels : db 0
        dw 4
        dw x, line, 0, 4, 4
        ENDM
view:   dw 112, 128, 64, 32
inside: BLOCK 112, 128
right:  BLOCK 600, 128
below:  BLOCK 112, 1000
left:   BLOCK -100, 128
above:  BLOCK 112, -100
pixels: ds 16,$99
next:   dw RES
        SAVEBIN OUT,$8000,$-$8000
