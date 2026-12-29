; Notepad, a program for the desktop: type, click to place the caret, DELETE; a name, Save and Open (a file on the card).
; 4K of text, wrapped at words. api.inc only.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"

MAX     equ 4096
TX      equ 8                   ; the text's left, in the window
TY      equ 27                  ; and top
LH      equ 8                   ; a line's height
MAXL    equ 512

LEN     equ $C000               ; bytes of text
CUR     equ $C002               ; the caret
TOP     equ $C004               ; the first line shown
NL      equ $C006               ; lines
WINP    equ $C008
MAXW    equ $C00A               ; the widest a line may be
FIELD   equ $C00C               ; 1 = typing goes to the name
NAMEN   equ $C00D
NAME    equ $C00E               ; 12 characters and a zero
STATE   equ $C01C               ; 0 nothing, 1 saved, 2 opened, 3 could not
CL      equ $C01E               ; the caret's line
ROWS    equ $C020               ; rows that fit
POS     equ $C022               ; layout: the character, the line's start, its width, the last space
LS      equ $C024
XW      equ $C026
SP_     equ $C028
ONE     equ $C02A               ; one character, to be measured
CNT     equ $C02C
ROW     equ $C02E
OLDN    equ $C030               ; before an edit: lines, the caret's line, the next line's start
OLDL    equ $C032
OLDS    equ $C034
DELTA   equ $C036
OLDLS   equ $C038               ; before an edit: where the caret's line started
WIDTH   equ $C100               ; by character: its advance
LINES   equ $C200               ; MAXL words: where each line starts
BUF     equ $C600               ; to $D5FF

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 56 : db 20, 156 : dw 392
        db title_-title
title:  db "Notepad"
title_:

init:   ld (WINP),ix
        ld a,1
        call K_GRAB
        ld a," "                ; the widths, once
.w:     ld (ONE),a
        push af
        ld hl,ONE
        ld (GA+4),hl
        ld a,1
        ld (GA+6),a
        call G_TEXTW
        pop af
        push af
        ld e,a
        ld d,0
        ld a,l
        ld hl,WIDTH
        add hl,de
        ld (hl),a
        pop af
        inc a
        cp 127
        jr c,.w
        ld hl,defname
        ld de,NAME
        ld bc,9
        ldir
        ld a,8
        ld (NAMEN),a
        ld ix,(WINP)
        call measure
        jp layout
defname:db "NOTE.TXT",0
tick:   ld a,(WINP+1)           ; a change of size: wrap again
        or a
        ret z
        ld (WINP),ix
        ld hl,(MAXW)
        push hl
        ld a,(ROWS)
        push af
        call measure
        pop af
        ld hl,ROWS
        cp (hl)
        pop de
        jr nz,.new
        ld hl,(MAXW)
        or a
        sbc hl,de
        ret z
.new:   call layout
        call visible
        jp whole

; IX = the window: what fits in it
measure:ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-(2*TX+4)
        add hl,de
        ld (MAXW),hl
        ld a,(ix+WIN_H)
        sub TY+2
        jr nc,.r
        xor a
.r:     rrca
        rrca
        rrca
        and 31
        jr nz,.s
        inc a
.s:     ld (ROWS),a
        ret

; ---- the lines ------------------------------------------------------------------------------------------------------
layout: ld hl,0
        ld (LINES),hl
        ld (LS),hl
        ld (POS),hl
        ld (XW),hl
        ld hl,$FFFF
        ld (SP_),hl
        ld hl,1
        ld (NL),hl
.c:     ld hl,(POS)
        ld de,(LEN)
        or a
        sbc hl,de
        ret nc
        ld hl,(POS)
        ld de,BUF
        add hl,de
        ld a,(hl)
        cp 13
        jr nz,.ch
        ld hl,(POS)
        inc hl
        ld (POS),hl
        call newline
        jr .c
.ch:    ld e,a
        ld d,0
        ld hl,WIDTH
        add hl,de
        ld c,(hl)
        ld b,0
        ld hl,(XW)
        add hl,bc
        ld (XW),hl
        cp " "                  ; a space may hang past the edge
        jr z,.sp
        ex de,hl
        ld hl,(MAXW)
        or a
        sbc hl,de
        jr nc,.next
        ld hl,(SP_)             ; too wide: after the last space, or here
        ld a,h
        and l
        inc a
        jr z,.hard
        inc hl
        ld (POS),hl
        call newline
        jr .c
.hard:  ld hl,(POS)
        ld de,(LS)
        or a
        sbc hl,de
        jr z,.next              ; not even one fits
        call newline
        jr .c
.sp:    ld hl,(POS)
        ld (SP_),hl
.next:  ld hl,(POS)
        inc hl
        ld (POS),hl
        jr .c
; a new line starts at I
newline:ld hl,(NL)
        ld de,MAXL
        or a
        sbc hl,de
        jr nc,.full             ; no more are kept, but the count of the width must start again all the same
        ld hl,(NL)
        add hl,hl
        ld de,LINES
        add hl,de
        ld de,(POS)
        ld (hl),e
        inc hl
        ld (hl),d
        ld hl,(NL)
        inc hl
        ld (NL),hl
.full:  ld hl,(POS)
        ld (LS),hl
        ld hl,0
        ld (XW),hl
        ld hl,$FFFF
        ld (SP_),hl
        ret

; HL = a line: DE = where it starts
start:  add hl,hl
        ld de,LINES
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ret
; HL = a line: BC = its characters to show (no return), DE = where it starts
extent: push hl
        inc hl
        ld bc,(NL)
        or a
        sbc hl,bc
        add hl,bc
        jr c,.mid
        pop hl
        call start
        ld hl,(LEN)
        jr .len
.mid:   call start
        ex de,hl                ; HL = the next start
        ex (sp),hl
        call start
        pop hl
.len:   or a
        sbc hl,de
        ld b,h
        ld c,l
        ld a,b
        or c
        ret z
        ld hl,BUF-1
        add hl,de
        add hl,bc
        ld a,(hl)
        cp 13
        ret nz
        dec bc
        ret

; CL = the caret's line
findcl: ld hl,(NL)
        dec hl
.f:     push hl
        call start
        ld hl,(CUR)
        or a
        sbc hl,de
        pop hl
        jr nc,.got
        dec hl
        jr .f
.got:   ld (CL),hl
        ret

; TOP moved so that the caret's line shows. Z = it did not have to move
visible:call findcl
        ld hl,(CL)
        ld de,(TOP)
        or a
        sbc hl,de
        jr c,.up
        ld a,h
        or a
        jr nz,.down
        ld a,(ROWS)
        dec a
        cp l
        jr c,.down
        xor a
        ret
.up:    ld hl,(CL)
        jr .set
.down:  ld a,(ROWS)
        dec a
        ld e,a
        ld d,0
        ld hl,(CL)
        or a
        sbc hl,de
.set:   ld (TOP),hl
        or 1
        ret

; ---- editing --------------------------------------------------------------------------------------------------------
key:    ld (WINP),ix
        cp 2
        jp z,click
        cp 176
        jr nz,.k0
        ld a,12
.k0:    cp "a"+128              ; CAPS SHIFT and a letter: the capital
        jr c,.k1
        cp "z"+129
        ret nc
        sub 128+32
.k1:    ld c,a
        ld a,(FIELD)
        or a
        jp nz,namekey
        ld a,c
        cp 13
        jr z,insert
        cp 12
        jr z,delete
        cp 32
        ret c
        cp 127
        ret nc
insert: push af
        ld hl,(LEN)
        ld de,MAX
        or a
        sbc hl,de
        jr c,.room
        pop af
        ret
.room:  call before
        ld hl,(LEN)             ; the tail up by one
        ld de,(CUR)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld a,b
        or c
        jr z,.put
        ld hl,(LEN)
        ld de,BUF-1
        add hl,de
        ld d,h
        ld e,l
        inc de
        lddr
.put:   ld hl,(CUR)
        ld de,BUF
        add hl,de
        pop af
        ld (hl),a
        ld hl,(CUR)
        inc hl
        ld (CUR),hl
        ld hl,(LEN)
        inc hl
        ld (LEN),hl
        ld hl,1
        jr after
delete: ld hl,(CUR)
        ld a,h
        or l
        ret z
        call before
        ld hl,(CUR)
        dec hl
        ld (CUR),hl
        ld hl,(LEN)
        ld de,(CUR)
        or a
        sbc hl,de
        dec hl
        ld b,h
        ld c,l
        ld a,b
        or c
        jr z,.cut
        ld hl,(CUR)
        ld de,BUF
        add hl,de
        ld d,h
        ld e,l
        inc hl
        ldir
.cut:   ld hl,(LEN)
        dec hl
        ld (LEN),hl
        ld hl,-1
after:  ld (DELTA),hl
        ld hl,STATE             ; "Saved" and the like go: the toolbar too, then
        ld a,(hl)
        ld (hl),0
        push af
        call layout
        call visible
        pop bc
        jp nz,whole
        ld a,b
        or a
        jp nz,whole
        ; if the lines below stand as they were (moved by one character), only the caret's line has changed
        ld hl,(NL)
        ld de,(OLDN)
        or a
        sbc hl,de
        jp nz,whole
        ld hl,(CL)
        ld de,(OLDL)
        or a
        sbc hl,de
        jp nz,whole
        ld hl,(CL)              ; a word that moved up to the line above
        call start
        ld hl,(OLDLS)
        or a
        sbc hl,de
        jp nz,whole
        ld hl,(CL)
        inc hl
        ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        jr nc,.one
        call start
        ld hl,(OLDS)
        ld bc,(DELTA)
        add hl,bc
        or a
        sbc hl,de
        jp nz,whole
.one:   ld hl,(CL)              ; one row
        ld de,(TOP)
        or a
        sbc hl,de
        ld a,l
        add a,a
        add a,a
        add a,a
        add a,TY
        ld b,a
        add a,LH
        ld c,a
        jp part
before: call findcl
        ld hl,(CL)
        ld (OLDL),hl
        call start
        ld (OLDLS),de
        ld hl,(NL)
        ld (OLDN),hl
        ld hl,(CL)
        inc hl
        ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        ret nc
        call start
        ld (OLDS),de
        ret

; B, C = from and to, inside the window: paint that band again
part:   ld ix,(WINP)
        ld hl,2
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        jp K_INVWIN
whole:  ld ix,(WINP)
        ld a,(ix+WIN_H)
        dec a
        ld c,a
        ld b,12
        jr part

namekey:ld a,c
        cp 13
        jr z,.done
        cp 12
        jr z,.del
        call upper
        cp "."
        jr z,.add
        cp "-"
        jr z,.add
        cp "_"
        jr z,.add
        cp "0"
        ret c
        cp "9"+1
        jr c,.add
        cp "A"
        ret c
        cp "Z"+1
        ret nc
.add:   ld e,a
        ld a,(NAMEN)
        cp 12
        ret nc
        ld l,a
        ld h,0
        ld bc,NAME
        add hl,bc
        ld (hl),e
        inc hl
        ld (hl),0
        inc a
        ld (NAMEN),a
        jr toolbar
.del:   ld a,(NAMEN)
        or a
        ret z
        dec a
        ld (NAMEN),a
        ld l,a
        ld h,0
        ld bc,NAME
        add hl,bc
        ld (hl),0
        jr toolbar
.done:  xor a
        ld (FIELD),a
toolbar:ld b,12
        ld c,TY-1
        jr part
upper:  cp "a"
        ret c
        cp "z"+1
        ret nc
        sub 32
        ret

; ---- the pointer ----------------------------------------------------------------------------------------------------
click:  call K_MOUSE            ; HL = x, B = y in the window
        ld a,b
        cp TY-1
        jr nc,.text
        ld a,h
        or a
        jr nz,.right
        ld a,l
        cp 140
        jr nc,.right
        ld a,1                  ; the name
        ld (FIELD),a
        jr toolbar
.right: ld de,200
        or a
        sbc hl,de
        ret c
        ld de,48
        sbc hl,de
        jp c,save
        ld de,12
        sbc hl,de
        ret c
        ld de,48
        sbc hl,de
        ret nc
        jp open
.text:  push hl
        xor a
        ld (FIELD),a
        ld a,b
        sub TY
        jr nc,.r
        xor a
.r:     rrca
        rrca
        rrca
        and 31
        ld e,a
        ld d,0
        ld hl,(TOP)
        add hl,de
        ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        jr c,.l
        ld hl,(NL)
        dec hl
.l:     call extent             ; DE = start, BC = length
        pop hl                  ; x
        push de
        ld de,-TX
        add hl,de
        bit 7,h
        jr z,.x
        ld hl,0
.x:     pop de
.w:     ld a,b
        or c
        jr z,.set
        push hl
        ld hl,BUF
        add hl,de
        ld a,(hl)
        ld l,a
        ld h,0
        push de
        ld de,WIDTH
        add hl,de
        pop de
        ld a,(hl)               ; this letter's width
        pop hl
        push af
        srl a
        ld (ONE),a
        ld a,h
        or a
        jr nz,.on
        ld a,(ONE)
        cp l
        jr c,.on
        pop af
        jr .set                 ; left of its middle
.on:    pop af
        push bc
        ld c,a
        ld b,0
        or a
        sbc hl,bc
        jr nc,.p
        ld hl,0
.p:     pop bc
        inc de
        dec bc
        jr .w
.set:   ld (CUR),de
        call visible
        jp whole

save:   xor a
        ld (FIELD),a
        ld a,(NAMEN)
        or a
        ret z
        ld hl,NAME
        ld de,BUF
        ld bc,(LEN)
        call K_SAVE
        ld a,1
        jr nc,.s
        ld a,3
.s:     ld (STATE),a
        jp whole
open:   xor a
        ld (FIELD),a
        ld a,(NAMEN)
        or a
        ret z
        ld hl,NAME              ; (a failed read may leave part of a file: the text is then empty)
        ld de,BUF
        ld bc,MAX
        call K_LOAD
        ld a,2
        jr nc,.got
        ld bc,0
        ld a,3
.got:   ld (STATE),a
        ld (LEN),bc
        ld hl,0
        ld (CUR),hl
        ld (TOP),hl
        call layout
        jp whole

; ---- drawing --------------------------------------------------------------------------------------------------------
draw:   ld (WINP),ix
        call measure
        ld a,(FIELD)            ; the name, boxed
        or a
        ld a,0
        jr z,.p
        ld a,2
.p:     call G_SETPAIR
        ld hl,TX
        ld c,15
        ld de,NAME
        ld a,(NAMEN)
        call text
        xor a
        call G_SETPAIR
        xor a
        call G_SETCOL
        ld hl,4
        ld c,14
        ld de,136
        ld b,11
        call box
        ld hl,200
        ld c,14
        ld de,48
        ld b,11
        call box
        ld hl,260
        ld c,14
        ld de,48
        ld b,11
        call box
        ld hl,212
        ld c,15
        ld de,s_save
        ld a,4
        call text
        ld hl,272
        ld c,15
        ld de,s_open
        ld a,4
        call text
        ld a,(STATE)
        or a
        jr z,.lines
        dec a
        ld de,s_saved
        ld b,5
        jr z,.say
        dec a
        ld de,s_opened
        ld b,6
        jr z,.say
        ld de,s_failed
        ld b,6
.say:   ld a,b
        ld hl,320
        ld c,15
        call text
.lines: xor a
        ld (ROW),a
.r:     ld a,(ROW)
        ld l,a
        ld h,0
        ld de,(TOP)
        add hl,de
        ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        jr nc,.caret
        call extent
        ld a,b                  ; (spaces hang: a line can be longer than a call can draw)
        or a
        jr z,.short
        ld bc,255
.short: ld a,b
        or c
        jr z,.n
        ld hl,BUF
        add hl,de
        ex de,hl
        ld a,c
        push af
        call rowy
        pop af
        ld hl,TX
        call text
.n:     ld hl,ROW
        inc (hl)
        ld a,(ROWS)
        cp (hl)
        jr nz,.r
.caret: call findcl
        ld hl,(CL)
        ld de,(TOP)
        or a
        sbc hl,de
        ret c
        ld a,h
        or a
        ret nz
        ld a,(ROWS)
        cp l
        ret z
        ret c
        ld a,l
        ld (ROW),a
        ld hl,(CL)
        call start
        ld hl,TX
.x:     push hl                 ; the widths up to the caret
        ld hl,(CUR)
        or a
        sbc hl,de
        pop hl
        jr z,.at
        push hl
        ld hl,BUF
        add hl,de
        ld c,(hl)
        ld b,0
        ld hl,WIDTH
        add hl,bc
        ld c,(hl)
        pop hl
        add hl,bc
        inc de
        jr .x
.at:    push hl
        xor a
        call G_SETCOL
        pop hl
        call xpos
        call rowy
        ld l,c
        ld h,0
        ld (GA+2),hl
        ld hl,1
        ld (GA+4),hl
        ld hl,LH
        ld (GA+6),hl
        jp G_FILL

; C = the screen y of row ROW
rowy:   ld a,(ROW)
        add a,a
        add a,a
        add a,a
        add a,TY
        ld ix,(WINP)
        add a,(ix+WIN_Y)
        ld c,a
        ret
; HL = x in the window: GA x set
xpos:   ld ix,(WINP)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ld (GA),hl
        ret
; HL = x in the window, C = screen y (or, from the toolbar, units below the window's top), DE = string, A = length
text:   or a
        ret z
        ld (GA+6),a
        ld (GA+4),de
        call xpos
        ld a,c
        cp TY-1
        jr nc,.y
        add a,(ix+WIN_Y)
.y:     ld l,a
        ld h,0
        ld (GA+2),hl
        jp G_TEXT
; HL = x, C = y, DE = width, B = height, all in the window: an outline
box:    ld (GA+4),de
        call xpos
        ld a,c
        add a,(ix+WIN_Y)
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld l,b
        ld (GA+6),hl
        jp G_FRAME

s_save: db "Save"
s_open: db "Open"
s_saved:db "Saved"
s_opened:db "Opened"
s_failed:db "Failed"
        ASSERT $ <= $C000
        ds $C000-$,0
        SAVEBIN OUT,$8000,$4000