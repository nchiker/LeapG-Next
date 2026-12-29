; "Open a program": the card's *.LGP files, sorted; J and K move, ENTER opens, R reads the card again. A built-in; it uses
; api.inc only. The kernel sends it key 1 when its window is asked for.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"

NAMES   equ 96
COUNT   equ $C000
SEL     equ $C001
STATE   equ $C002               ; 0 not read, 1 read, 2 no card
WINP    equ $C004
FIRST   equ $C006
NAMEZ   equ $C008               ; 9 bytes: a name and its end
ROW     equ $C012
TOP     equ $C013
LASTH   equ $C014               ; the height last seen
LIST    equ $C100               ; NAMES x 8, zero filled
DIRBUF  equ $C800
ROWH    equ 8                   ; a line of letters, in y units

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 128 : db 32, 112 : dw 256
        db title_-title
title:  db "Open a program"
title_:

init:   ret
; the rows and the help line follow the height, which the kernel does not repaint whole: ask for it
tick:   ld a,(LASTH)
        cp (ix+WIN_H)
        ret z
        ld a,(ix+WIN_H)
        ld (LASTH),a
        ld (WINP),ix
        jp redraw

key:    ld (WINP),ix
        cp 1
        jp z,scan
        cp "r"
        jp z,scan
        cp 13
        jp z,open
        cp 2
        jp z,click
        ld hl,SEL
        cp "j"
        jr nz,.k
        inc (hl)
        ld a,(COUNT)
        cp (hl)
        jr z,.back
        jp nc,shown
.back:  dec (hl)
        ret
.k:     cp "k"
        ret nz
        ld a,(hl)
        or a
        ret z
        dec (hl)
shown:  call rows               ; scroll so that the chosen row shows
        ld b,a
        ld a,(TOP)
        ld c,a
        ld a,(SEL)
        cp c
        jr c,.set
        sub b
        jr c,redraw
        inc a
        cp c
        jr c,redraw
.set:   ld (TOP),a
redraw: ld ix,(WINP)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld a,(ix+WIN_H)
        dec a
        ld c,a
        ld b,12
        ld hl,2
        jp K_INVWIN

; A = the rows that fit
rows:   ld ix,(WINP)
        ld a,(ix+WIN_H)
        sub 24
        jr c,.none
        rrca
        rrca
        rrca
        and 31
        ret
.none:  xor a
        ret

click:  call K_MOUSE
        ld a,b
        sub 14
        ret c
        rrca
        rrca
        rrca
        and 31
        ld c,a
        call rows
        ld b,a
        ld a,c
        cp b
        ret nc
        ld hl,TOP
        add a,(hl)
        ld hl,COUNT
        cp (hl)
        ret nc
        ld hl,SEL
        cp (hl)
        jr z,open
        ld (hl),a
        jp redraw

open:   ld a,(COUNT)
        or a
        ret z
        ld a,(SEL)
        call entry
        ld de,NAMEZ
        ld bc,8
        ldir
        xor a
        ld (de),a
        ld hl,NAMEZ
        jp K_RUN

; A = index: HL = its name
entry:  ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,LIST
        add hl,de
        ret

scan:   xor a
        ld (COUNT),a
        ld (FIRST),a
        ld (FIRST+1),a
        ld a,2
        ld (STATE),a
.page:  ld hl,(FIRST)
        ld de,DIRBUF
        call K_DIR
        jp c,redraw
        ld c,a
        ld a,1
        ld (STATE),a
        ld a,c
        or a
        jr z,.sort
        ld b,a
        ld hl,DIRBUF
.e:     push bc
        push hl
        call take
        pop hl
        ld de,16
        add hl,de
        pop bc
        djnz .e
        ld a,c
        cp 16
        jr c,.sort
        ld hl,(FIRST)
        ld de,16
        add hl,de
        ld (FIRST),hl
        jr .page
.sort:  call sort
        ld hl,SEL
        ld a,(COUNT)
        or a
        jr z,.zero
        dec a
        cp (hl)
        jp nc,shown
        ld (hl),a
        jp shown
.zero:  ld (hl),a
        ld (TOP),a
        jp redraw

; HL = a directory entry: kept if it is a NAME.LGP and there is room
take:   push bc
        call .take
        pop bc
        ret
.take:  ld a,(COUNT)
        cp NAMES
        ret nc
        push hl
        ld b,9                  ; the dot
.dot:   ld a,(hl)
        cp "."
        jr z,.ext
        or a
        jr z,.no
        inc hl
        djnz .dot
.nox:   pop bc
.no:    pop hl
        ret
.ext:   ld c,b                  ; 1: the name is 8 letters, so no zero follows the extension
        push bc
        inc hl
        ld de,ext
        ld b,3
.x:     ld a,(de)
        cp (hl)
        jr nz,.nox
        inc hl
        inc de
        djnz .x
        pop bc
        dec c
        jr z,.keep
        ld a,(hl)
        or a
        jp nz,.no
.keep:  ld a,(COUNT)
        call entry
        ex de,hl
        ld b,8                  ; zero first
        push de
        xor a
.z:     ld (de),a
        inc de
        djnz .z
        pop de
        pop hl
        ld b,8
.c:     ld a,(hl)
        cp "."
        jr z,.done
        ld (de),a
        inc hl
        inc de
        djnz .c
.done:  ld hl,COUNT
        inc (hl)
        ret
ext:    db "LGP"

; by name: neighbours swapped until none is out of order
sort:   ld a,(COUNT)
        cp 2
        ret c
        dec a
        ld b,a                  ; pairs
        ld c,0                  ; swapped
        ld hl,LIST
.p:     push bc
        push hl
        ld d,h
        ld e,l
        ld bc,8
        add hl,bc
        ex de,hl                ; HL = this, DE = the next
        ld b,8
.cmp:   ld a,(de)
        cp (hl)
        jr c,.swap
        jr nz,.ok
        inc hl
        inc de
        djnz .cmp
.ok:    pop hl
        pop bc
        jr .next
.swap:  pop hl
        push hl
        ld d,h
        ld e,l
        ld bc,8
        add hl,bc
        ex de,hl
        ld b,8
.s:     ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz .s
        pop hl
        pop bc
        ld c,1
.next:  ld de,8
        add hl,de
        djnz .p
        ld a,c
        or a
        jr nz,sort
        ret

; the rows that fit, the chosen one in the selection's colours; a line of help at the bottom
draw:   ld (WINP),ix
        ld a,(ix+WIN_H)
        sub 24
        ret c
        rrca
        rrca
        rrca
        and 31
        ret z
        ld (ROW),a              ; rows that fit
        ld a,(ix+WIN_Y)
        add a,(ix+WIN_H)
        sub 9
        ld c,a
        xor a
        call G_SETPAIR
        ld hl,help
        ld b,help_-help
        call line
        ld a,(STATE)
        cp 2
        ld hl,nocard
        ld b,nocard_-nocard
        jr z,.say
        ld a,(COUNT)
        or a
        jr nz,.list
        ld hl,none
        ld b,none_-none
.say:   ld ix,(WINP)
        ld a,(ix+WIN_Y)
        add a,14
        ld c,a
        jp line
.list:  xor a
.r:     ld (FIRST),a            ; the row
        ld hl,TOP
        add a,(hl)
        ld hl,COUNT
        cp (hl)
        ret nc
        ld e,a
        ld hl,SEL
        cp (hl)
        ld a,0
        jr nz,.pair
        ld a,2
.pair:  push de
        call G_SETPAIR
        pop de
        ld a,e
        call entry
        ld de,0                 ; its length
        ld b,8
        push hl
.len:   ld a,(hl)
        or a
        jr z,.got
        inc hl
        inc e
        djnz .len
.got:   pop hl
        ld b,e
        ld a,(FIRST)
        add a,a
        add a,a
        add a,a
        ld ix,(WINP)
        add a,(ix+WIN_Y)
        add a,14
        ld c,a
        call line
        ld hl,ROW
        ld a,(FIRST)
        inc a
        cp (hl)
        jr c,.r
        ret

; HL = text, B = length, C = its y: at the window's left edge + 12
line:   ld ix,(WINP)
        ld (GA+4),hl
        ld a,b
        ld (GA+6),a
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld de,12
        add hl,de
        ld (GA),hl
        ld l,c
        ld h,0
        ld (GA+2),hl
        jp G_TEXT

help:   db "J K move, ENTER opens, R reads"
help_:
none:   db "No programs (*.LGP) on the card"
none_:
nocard: db "The card cannot be read"
nocard_:
        ASSERT $ <= $C000
        ds $C000-$,0
        SAVEBIN OUT,$8000,$4000