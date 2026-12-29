; Calculator, a program for the desktop: api.inc and LeapG's arithmetic (calc_core.inc). Click the buttons, or type the
; digits, + - * /, = or ENTER, DELETE, c (clear), e (clear entry), n (sign). 8 digits.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"

WINP    equ $C100
KEYSAVE equ $C102
BI      equ $C103               ; the button being drawn
CNT     equ $C104

BX      equ 8                   ; the buttons: four to a row, five rows
BY      equ 30
BW      equ 44
BH      equ 12
STEPX   equ 50
STEPY   equ 14

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 272 : db 40, 104 : dw 208
        db title_-title
title:  db "Calculator"
title_:

init:   ld a,1
        call K_GRAB             ; every key is ours while we are in front
        ld a,27
        jp C_KEY                ; "C": the state and the display
tick:   ret

key:    ld (WINP),ix
        cp 2
        jr z,click
        cp 160                  ; BREAK: clear
        jr nz,.k
        ld a,27
.k:     cp 176                  ; CAPS SHIFT + 0
        jr nz,.k2
        ld a,12
.k2:    ld hl,keys
        ld bc,keys_-keys
        cpir
        ret nz
press:  call C_KEY
        ld ix,(WINP)
        ld hl,2                 ; the display alone
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld b,13
        ld c,28
        jp K_INVWIN

click:  call K_MOUSE            ; HL = x, B = y in the window
        ld a,b
        sub BY
        ret c
        ld c,-1
.row:   inc c
        sub STEPY
        jr nc,.row
        add a,STEPY
        cp BH
        ret nc
        ld a,c
        cp 5
        ret nc
        ld a,h
        or a
        ret nz
        ld a,l
        sub BX
        ret c
        ld b,-1
.col:   inc b
        sub STEPX
        jr nc,.col
        add a,STEPX
        cp BW
        ret nc
        ld a,b
        cp 4
        ret nc
        ld a,c
        add a,a
        add a,a
        add a,b
        ld l,a
        ld h,0
        ld de,codes
        add hl,de
        ld a,(hl)
        jr press

draw:   ld (WINP),ix
        xor a                   ; the display's frame
        call G_SETCOL
        ld ix,(WINP)
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld de,BX
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,15
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,3*STEPX+BW
        ld (GA+4),hl
        ld hl,12
        ld (GA+6),hl
        call G_FRAME
        xor a
        call G_SETPAIR
        ld hl,C_DSTR+1          ; right aligned
        ld (GA+4),hl
        ld a,(C_DSTR)
        ld (GA+6),a
        call G_TEXTW
        ex de,hl
        ld ix,(WINP)
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld bc,BX+3*STEPX+BW-6
        add hl,bc
        or a
        sbc hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,17
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,C_DSTR+1
        ld (GA+4),hl
        ld a,(C_DSTR)
        ld (GA+6),a
        call G_TEXT
        xor a
.b:     ld (BI),a
        call button
        ld a,(BI)
        inc a
        cp 20
        jr c,.b
        ret

; A = button 0-19
button: ld c,a
        and 3
        ld e,a
        ld d,0
        ld ix,(WINP)
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld a,BX
        ld b,e
        inc b
        jr .x1
.x0:    add a,STEPX
.x1:    djnz .x0
        ld e,a
        add hl,de
        ld (GA),hl
        ld a,c
        rrca
        rrca
        and 7
        ld b,a
        inc b
        ld a,(ix+WIN_Y)
        add a,BY
        jr .y1
.y0:    add a,STEPY
.y1:    djnz .y0
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,BW
        ld (GA+4),hl
        ld hl,BH
        ld (GA+6),hl
        xor a
        call G_SETCOL
        call G_FRAME
        ld a,(BI)               ; its label: three characters, zero padded
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,labels
        add hl,de
        ld b,0
        push hl
.len:   ld a,(hl)
        or a
        jr z,.got
        inc hl
        inc b
        ld a,b
        cp 4
        jr c,.len
.got:   pop hl
        push hl
        push bc
        ld (GA+4),hl
        ld a,b
        ld (GA+6),a
        ld hl,(GA)
        push hl
        call G_TEXTW            ; HL = its width
        ex de,hl
        ld hl,BW
        or a
        sbc hl,de
        srl h
        rr l
        pop de
        add hl,de
        ld (GA),hl
        ld hl,GA+2
        ld a,(hl)
        add a,2
        ld (hl),a
        pop bc
        pop hl
        ld (GA+4),hl
        ld a,b
        ld (GA+6),a
        jp G_TEXT

codes:  db 27,"en/", "789*", "456-", "123+", "0.",12,"="
labels: db "C",0,0,0, "CE",0,0, "+/-",0, "/",0,0,0
        db "7",0,0,0, "8",0,0,0, "9",0,0,0, "*",0,0,0
        db "4",0,0,0, "5",0,0,0, "6",0,0,0, "-",0,0,0
        db "1",0,0,0, "2",0,0,0, "3",0,0,0, "+",0,0,0
        db "0",0,0,0, ".",0,0,0, "Del",0, "=",0,0,0
keys:   db "0123456789.+-*/=",13,12,27,3,"cen"
keys_:

        INCLUDE "calc_core.inc"
        ASSERT $ <= $C000 && C_VEND <= WINP
        ds $C000-$,0
        SAVEBIN OUT,$8000,$4000
