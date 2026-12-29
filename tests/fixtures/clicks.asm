; A loaded program that keeps what it is told: clicks (key 2) with K_MOUSE's place, and other keys. api.inc only.
; $C000 clicks, $C002 the last x, $C004 the last y, $C006 other keys.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
        org $8000
        jp none
        jp none
        jp key
        jp none
        db "LG", API_VER
        dw 100 : db 60, 80 : dw 200
        db title_-title
title:  db "Clicks"
title_:
none:   ret
key:    cp 2
        jr nz,.other
        ld hl,($C000)
        inc hl
        ld ($C000),hl
        call K_MOUSE
        ld ($C002),hl
        ld a,b
        ld ($C004),a
        ret
.other: ld hl,($C006)
        inc hl
        ld ($C006),hl
        ret
        SAVEBIN OUT,$8000,$-$8000
