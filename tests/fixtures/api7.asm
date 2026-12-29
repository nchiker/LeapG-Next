; The test program of API 7 (tests/api7.mjs), and an example of its use: api.inc only. -DSECOND: another, with one menu.
; $C000 the code last chosen, $C001 how many choices, $C002 K_VERSION; the test sets $C004.. for the clipboard:
; $C004 source, $C006 length, $C008 destination, $C00A its size, $C00C bytes got. $C020 a string that draw shows.
; The menu block is copied to $C100 at init (the test changes it: it is read each time a menu is drawn).
; Keys: t, u new titles; m no menus, n menus again; b puts to the clipboard, g gets; r repaints.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
MENUS   equ $C100
CODE    equ $C000

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        IFNDEF SECOND
        dw 40 : db 40, 100 : dw 300
        db title_-title
title:  db "Seven"
title_:
        ELSE
        dw 120 : db 60, 80 : dw 250
        db title_-title
title:  db "Other"
title_:
        ENDIF

init:   ld hl,block
        ld de,MENUS
        ld bc,block_-block
        ldir
        call K_VERSION          ; (registers are not kept)
        ld (CODE+2),a
        ld hl,hello
        ld de,$C020
        ld bc,hello_-hello
        ldir
        jr menus
menus:  ld hl,MENUS
        jp K_MENU               ; IX = my window record
tick:   ret

key:    cp 3
        jr z,chosen
        cp 't'
        jr z,.t
        cp 'u'
        jr z,.u
        cp 'm'
        jr z,.m
        cp 'n'
        jr z,menus
        cp 'b'
        jr z,.put
        cp 'g'
        jr z,.get
        cp 'r'
        jr z,again
        ret
.t:     ld hl,short
        jp K_TITLE
.u:     ld hl,long
        jp K_TITLE
.m:     ld hl,0
        jp K_MENU
.put:   ld hl,($C004)
        ld bc,($C006)
        jp K_CLIPPUT
.get:   ld hl,($C008)
        ld bc,($C00A)
        call K_CLIPGET
        ld ($C00C),bc
        ret
chosen: push ix
        call K_MENUSEL
        pop ix
        ld (CODE),a
        ld hl,CODE+1
        inc (hl)
again:  ld hl,0
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ld b,0
        ld c,(ix+WIN_H)
        jp K_INVWIN

; four lines, one a size, the string at $C020 (zero ended)
draw:   ld hl,$C020
        ld bc,0
.len:   ld a,(hl)
        or a
        jr z,.got
        inc hl
        inc c
        jr .len
.got:   ld a,c
        ld ($C003),a
        ld a,(ix+WIN_Y)
        add a,14
        ld c,a                  ; C = the line's top
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld de,8
        add hl,de
        ld ($C010),hl
        ld hl,fonts
        ld b,4
.line:  push bc
        push hl
        push hl
        ld hl,($C010)
        ld (GA),hl
        ld l,c
        ld h,0
        ld (GA+2),hl
        ld hl,$C020
        ld (GA+4),hl
        ld a,($C003)
        ld (GA+6),a
        pop hl
        ld a,(hl)
        call G_FTEXT
        pop hl
        pop bc
        inc hl                  ; next: under it (units = half the height)
        ld a,(hl)
        inc hl
        add a,c
        ld c,a
        djnz .line
        ret
fonts:  db 0,6, F_ITALIC+1,8, F_BOLD+F_ULINE+2,12, F_INVERSE+3,16

short:  db "Changed *",0
long:   db "A title far too long to be kept whole",0
hello:  db "Quick fox, Big dog: AaGg 0189 _|",0
hello_:

        IFNDEF SECOND
block:  db 3
        db 4,"File"
        db 5
        db 1,0,3,"New"
        db 2,0,7,"Open..."
        db 0,0,0
        db 3,1,4,"Save"                         ; greyed
        db 4,0,10,"Save As..."
        db 4,"Edit"
        db 3
        db 10,0,3,"Cut"
        db 11,1,5,"Paste"                       ; greyed
        db 12,2,4,"Wrap"                        ; ticked
        db 5,"Style"
        db 3
        db 20,2,4,"Bold"
        db 21,3,9,"Both ways"                   ; greyed and ticked
        db 255,0,6,"Italic"
block_:
        ELSE
block:  db 1
        db 4,"Toys"
        db 1
        db 77,0,3,"Run"
block_:
        ENDIF
        SAVEBIN OUT,$8000,$-$8000
