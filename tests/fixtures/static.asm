; A loaded program that never changes by itself: nothing on tick, nothing on a key. api.inc only.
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
        IFDEF LONG
title:  db "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"    ; 31, the most a title may be
        ELSE
title:  db "Still"
        ENDIF
title_:
none:   ret
draw:   ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld de,12
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,14
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,text
        ld (GA+4),hl
        ld a,text_-text
        ld (GA+6),a
        xor a
        call G_SETPAIR
        jp G_TEXT
text:   db "I do not change."
text_:
        SAVEBIN OUT,$8000,$-$8000
