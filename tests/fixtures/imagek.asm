; G_IMAGEK at its edges (tests/launcher.mjs), 32 x 16. As built: pixels the DMA cannot take ($7000). INSIDE: its own, in
; the window. OUTSIDE: its own, wholly right of the window. api.inc only.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
        org $8000
        jp none
        jp draw
        jp none
        jp none
        db "LG", API_VER
        dw 40 : db 40, 80 : dw 200
        db title_-title
title:  db "Edges"
title_:
none:   ret
draw:   ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        IFDEF OUTSIDE
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        add hl,de
        ld de,8
        ELSE
        ld de,12
        ENDIF
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,14
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,32
        ld (GA+4),hl
        ld hl,16
        ld (GA+6),hl
        IFDEF INSIDE
        ld hl,art
        ELSE
        IFDEF OUTSIDE
        ld hl,art
        ELSE
        ld hl,$7000
        ENDIF
        ENDIF
        ld a,1
        jp G_IMAGEK
art:    ds 256,$9A
        SAVEBIN OUT,$8000,$-$8000
