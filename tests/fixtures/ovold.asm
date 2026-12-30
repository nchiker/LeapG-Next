; A program as one written for API 10, on the kernel's fd_ calls (programs/filedlg.inc), which are in an overlay
; (tests/overlay.mjs). o Open, s Save As, f look for a file, h never comes back (looking for it), d a dialog whose answer
; looks for it. Its data: $C000 init's look, $C001 the list's answer, $C002 the look after the dialog, $C003 f's.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
        org $8000
        jp init
        jp draw
        jp key
        jp none
        db "LG", 10
        dw 40 : db 40, 100 : dw 320
        db title_-title
title:  db "Old"
title_:
        INCLUDE "../../programs/filedlg.inc"
init:   ld a,2
        call K_GRAB
        ld hl,name
        call fd_find
        inc a                   ; 1 found, 2 no card, 3 not there
        ld ($C000),a
none:   ret
draw:   ld a,(FD_ON)
        or a
        ret z
        jp fd_draw
key:    ld c,a
        ld a,(FD_ON)
        or a
        jr z,.own
        ld a,c
        call fd_key
        or a
        ret z
        ld ($C001),a
        ld ix,(FD_WIN)
        ld e,(ix+WIN_W)         ; the whole window again
        ld d,(ix+WIN_W+1)
        ld c,(ix+WIN_H)
        ld b,0
        ld hl,0
        jp K_INVWIN
.own:   ld a,c
        cp KEY_DIALOG
        jr z,.answered
        cp "o"
        ld a,0
        jr z,.open
        ld a,c
        cp "s"
        ld a,1
        jr z,.open
        ld a,c
        cp "f"
        jr z,.look
        cp "h"
        jr z,.stuck
        cp "d"
        ret nz
        ld hl,blk
        jp K_DIALOG
.open:  ld hl,ext
        ld de,name
        jp fd_open
.look:  ld hl,name
        call fd_find
        inc a
        ld ($C003),a
        ret
.stuck: ld hl,name
        call fd_find
        jr .stuck
.answered:
        ld hl,name
        call fd_find
        inc a
        ld ($C002),a
        ret
ext:    db "TXT",0
name:   db "NOTE.TXT",0
blk:    dw 200 : db 1 : dw s : db 1,0,0 : dw s : db 0,0
s:      db "Go",0
        SAVEBIN OUT,$8000,$-$8000
