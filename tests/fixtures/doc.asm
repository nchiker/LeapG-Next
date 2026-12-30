; tests/filecalls.mjs: K_RUNDOC, K_DOCGET, KEY_DOC, and K_FCOPY called by a program. api.inc only.
; $C000 init calls, $C001 init's K_DOCGET carry, $C002 KEY_DOC count, $C003 its carry, $C004 key g's carry, $C005 K_FCOPY's
; carry, $C006 its A, $C007 returns from it; $C010, $C020, $C030: the names got by init, KEY_DOC, g.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
        org $8000
        jp init
        jp none
        jp key
        jp none
        db "LG", API_VER
        dw 40 : db 40, 80 : dw 200
        db 3, "Doc"
init:   ld hl,$C000
        inc (hl)
        IFDEF HANGB
        jr $                    ; stuck before it takes its document
        ENDIF
        ld hl,$C010
        call K_DOCGET
        ld a,0
        adc a,a
        ld ($C001),a
        IFDEF HANG
        jr $
        ENDIF
        IFDEF BOOT
        ld a,($C001)            ; started with no document (the desktop's start): the other is asked for, from init
        or a
        jr z,.own
        ld hl,other
        ld de,one
        call K_RUNDOC
.own:
        ENDIF
        ld a,1
        jp K_GRAB
none:   ret
key:    cp KEY_DOC
        jr nz,.g
        ld hl,$C002
        inc (hl)
        ld hl,$C020
        call K_DOCGET
        ld a,0
        adc a,a
        ld ($C003),a
        ret
.g:     cp "g"
        jr nz,.r
        ld hl,$C030
        call K_DOCGET
        ld a,0
        adc a,a
        ld ($C004),a
        ret
.r:     ld hl,other
        ld de,one
        cp "r"                  ; the other program, a document
        jp z,K_RUNDOC
        cp "t"                  ; twice in a row
        jr nz,.c
        call K_RUNDOC
        ld hl,other
        ld de,two
        jp K_RUNDOC
.c:     cp "c"                  ; and close me
        jr nz,.d
        call K_RUNDOC
        jp K_CLOSE
.d:     cp "d"                  ; and ask a box
        jr nz,.u
        call K_RUNDOC
        ld hl,box
        jp K_DIALOG
.u:     cp "u"                  ; then a plain K_RUN
        jr nz,.s
        call K_RUNDOC
        ld hl,other
        jp K_RUN
.s:     cp "s"                  ; myself
        jr nz,.f
        ld hl,me
        jp K_RUNDOC
.f:     cp "w"                  ; as f, and then forty frames more of work
        jr nz,.f2
        call .copy
        ld b,40
.spin:  halt
        djnz .spin
        ld hl,$C008
        inc (hl)
        ret
.f2:    cp "f"
        ret nz
.copy:  ld hl,from
        ld de,to
        call K_FCOPY
        ld ($C006),a
        ld a,0
        adc a,a
        ld ($C005),a
        ld hl,$C007
        inc (hl)
        ret
other:  db "DOCB", 0
me:     db "DOCA.LGP", 0
one:    db "ONE.TXT", 0
two:    db "TWELVE12.TXT", 0
from:   db "BIG.BIN", 0
to:     db "OUT.BIN", 0
box:    dw 320
        db 0
        db 1, 0, 255 : dw ok_
        db 0, 0
ok_:    db "OK", 0
        SAVEBIN OUT,$8000,$-$8000
