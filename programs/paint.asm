; Paint (docs/PAINT.md, stage 6): a painter in 16 colours on a 512 x 384 canvas kept in video memory. The chip does the
; drawing (API 14: K_VIEW, K_VDRAW, K_VFLOOD, K_PATTERN) and the DMA the moving (K_BLIT).
; The master picture is in video banks 12-23 or 36-47 (CURB), the other holds Undo. The screen shows master plus any
; preview; a freehand stroke is committed (screen to master) at the end of every turn.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"

; ---- data, zero at start ---------------------------------------------------------------------------------------------
D       equ $C000
WINP    equ D+0
WX      equ D+2
WY      equ D+4
WH      equ D+5
WW      equ D+6
VX      equ D+8
VY      equ D+10
VW      equ D+12
VH      equ D+14
BARY    equ D+16
TX      equ D+18
TY      equ D+20
SW      equ D+22
SIG     equ D+24
TOOL    equ D+30
INK     equ D+31
PAPER   equ D+32
WIDTH   equ D+33
PAT     equ D+34
BRUSH   equ D+35
MIRX    equ D+36
MIRY    equ D+37
FILLED  equ D+38
FAT     equ D+39
SCX     equ D+40
SCY     equ D+42
CURB    equ D+44
UNDOK   equ D+45
DIRTY   equ D+46
OP      equ D+47
OPCOL   equ D+48
CAPS    equ D+49
MODE    equ D+50
PEND    equ D+51
PEDIT   equ D+52
PROW    equ $C1E0               ; 4 bytes: a pattern row as screen bytes (patfix)
SEL     equ D+53
FLOAT   equ D+54
SELX    equ D+55
SELY    equ D+57
SELW    equ D+59
SELH    equ D+61
FX0     equ D+63
FY0     equ D+65
SX0     equ D+67
SY0     equ D+69
LSX     equ D+71
LSY     equ D+73
PTX     equ D+75
PTY     equ D+77
PSX     equ D+79
PSY     equ D+81
PTF     equ D+83
BX0     equ D+84
BY0     equ D+86
BX1     equ D+88
BY1     equ D+90
HANDX   equ D+92
HANDY   equ D+94
SEED    equ D+96
NAME    equ D+98
TITLE   equ D+112
QBUF    equ D+148
BLK     equ D+196
PUT     equ D+213
HEX     equ D+226
INPOS   equ D+234
INLEN   equ D+236
OUTP    equ D+238
FAILED  equ D+240
A85N    equ D+241
A85V    equ D+242
COL85   equ D+246
PSPAPER equ D+247
RY      equ D+248
DOCN    equ D+250               ; 13: a document to open (K_DOCGET)
DOCW    equ D+263               ; 1 = it waits until the program is idle (tick)
VAREND  equ D+264

ROW0    equ $C200               ; 256 each
ROW1    equ $C300
ROW2    equ $C400
PAL     equ $C500               ; 48
PATS    equ $C530               ; 16 x 8
SW_IMG  equ $C600               ; 14 x 16: a pattern swatch
IBUF    equ $CC00               ; 1024: file in
OBUF    equ $D000               ; 2048: file out
OLIM    equ $D500               ; past this, written
NTOOL   equ 12
RNDS    equ $C1F0
        ASSERT VAREND <= RNDS && IBUF >= SW_IMG+224 && OBUF+1800 <= FD_RAM

T_PENCIL equ 0
T_BRUSH equ 1
T_SPRAY equ 2
T_ERASE equ 3
T_LINE  equ 4
T_RECT  equ 5
T_CIRC  equ 6
T_FILL  equ 7
T_SEL   equ 8
T_HAND  equ 9
T_PICK  equ 10
T_FAT   equ 11

O_FREE  equ 1                   ; OP: freehand
O_SHAPE equ 2
O_MARQ  equ 3
O_MOVE  equ 4
O_HAND  equ 5
O_FAT   equ 6

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 0 : db 8, 184 : dw 512
        db title_-title
title:  db "Paint"
title_:

; ---- start ------------------------------------------------------------------------------------------------------------
init:   ld (WINP),ix
        call takedoc            ; opened with a document: loaded at the first tick
        ld hl,stdpal
        ld de,PAL
        ld bc,48
        ldir
        ld hl,stdpats
        ld de,PATS
        ld bc,128
        ldir
        ld a,15
        ld (PAPER),a
        ld a,1
        ld (WIDTH),a
        ld hl,$ACE1
        ld (RNDS),hl
        ld a,15                 ; both buffers white
        call wholefill
        ld a,1
        ld (CURB),a
        ld a,15
        call wholefill
        xor a
        ld (CURB),a
        call applypal
        ld hl,menus
        ld ix,(WINP)
        call K_MENU
        ld a,2
        call K_GRAB
        jp retitle

applypal:
        ld hl,PAL
        ld ix,(WINP)
        jp K_PALETTE

; A = colour: the whole of buffer CURB
wholefill:
        ld c,a
        add a,a
        add a,a
        add a,a
        add a,a
        or c
        ld hl,ROW0
        ld de,ROW0+1
        ld bc,255
        ld (hl),a
        ldir
        ld hl,0
        ld (BLK+2),hl
        ld hl,0
        ld bc,0
        call maddr              ; canvas 0, 0: A:HL
        ld (BLK+7),hl
        ld (BLK+9),a
        xor a
        ld (BLK),a
        ld a,1
        ld (BLK+1),a
        ld hl,ROW0
        ld (BLK+2),hl
        xor a
        ld (BLK+4),a
        ld hl,0
        ld (BLK+5),hl
        ld hl,256
        ld (BLK+11),hl
        ld (BLK+13),hl
        ld hl,384
        ld (BLK+15),hl
        ld hl,BLK
        jp K_BLIT

; HL = x, BC = y on the canvas: A:HL = its address in the master buffer
maddr:  srl h
        rr l                    ; x / 2
        ld h,c
        ld a,b
        ld b,a
        ld a,h
        add a,$80
        ld h,a
        ld a,b
        adc a,1
        ld b,a
        ld a,(CURB)
        or a
        ld a,b
        ret z
        add a,3
        ret
; the same for the other buffer
uaddr:  ld a,(CURB)
        xor 1
        ld (CURB),a
        call maddr
        push af
        ld a,(CURB)
        xor 1
        ld (CURB),a
        pop af
        ret

; ---- the layout, from the window --------------------------------------------------------------------------------------
layout: ld ix,(WINP)
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld (WX),hl
        ld a,(ix+WIN_Y)
        ld (WY),a
        ld a,(ix+WIN_H)
        ld (WH),a
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld (WW),hl
        ld hl,(WX)
        ld de,4
        add hl,de
        ld (TX),hl
        ld hl,(WX)              ; view x: the first cell past the tools
        ld de,56+7
        add hl,de
        ld a,l
        and $F8
        ld l,a
        ld (VX),hl
        ld a,(WY)
        add a,12
        ld l,a
        ld h,0
        add hl,hl
        push hl
        ld de,4
        add hl,de
        ld (TY),hl
        pop hl
        ld de,7
        add hl,de
        ld a,l
        and $F8
        ld l,a
        ld (VY),hl
        ld hl,(WX)
        ld de,(WW)
        add hl,de
        dec hl
        dec hl
        ld de,(VX)
        or a
        sbc hl,de
        jr c,.no
        ld a,l
        and $F8
        ld l,a
        ld de,448
        call umin
        ld (VW),hl
        ld a,(WY)
        ld hl,WH
        add a,(hl)
        dec a
        ld l,a
        ld h,0
        add hl,hl
        ld de,-32
        add hl,de
        ld (BARY),hl
        ld de,(VY)
        or a
        sbc hl,de
        jr c,.no
        ld a,l
        and $F8
        ld l,a
        ld de,288
        call umin
        ld (VH),hl
        ld hl,(VW)
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ld a,l
        and $FE
        ld l,a
        ld (SW),hl
        jp clampsc
.no:    ld hl,0
        ld (VW),hl
        ld (VH),hl
        ret
umin:   or a
        sbc hl,de
        add hl,de
        ret c
        ex de,hl
        ret

; signed compare: carry = HL < DE; keeps HL, DE
less:   push hl
        or a
        sbc hl,de
        ld a,h
        jp po,.n
        xor $80
.n:     rla
        pop hl
        ret
smin:   call less
        ret c
        ex de,hl
        ret
smax:   call less
        ret nc
        ex de,hl
        ret
; HL = |HL|
abs16:  bit 7,h
        ret z
neg16:  ld a,l
        cpl
        ld l,a
        ld a,h
        cpl
        ld h,a
        inc hl
        ret

clampsc:ld hl,512
        ld de,(VW)
        or a
        sbc hl,de
        ex de,hl
        ld hl,(SCX)
        call smin
        ld de,0
        call smax
        ld a,l
        and $F8
        ld l,a
        ld (SCX),hl
        ld hl,384
        ld de,(VH)
        or a
        sbc hl,de
        ex de,hl
        ld hl,(SCY)
        call smin
        ld de,0
        call smax
        ld a,l
        and $F8
        ld l,a
        ld (SCY),hl
        ; the fat view's origin inside the canvas (even x)
        ld hl,(VW)
        call div8
        ld de,512
        ex de,hl
        or a
        sbc hl,de
        ex de,hl
        ld hl,(FX0)
        call smin
        ld de,0
        call smax
        res 0,l
        ld (FX0),hl
        ld hl,(VH)
        call div8
        ld de,384
        ex de,hl
        or a
        sbc hl,de
        ex de,hl
        ld hl,(FY0)
        call smin
        ld de,0
        call smax
        ld (FY0),hl
        ret
div8:   srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ret

; GA = the view
gaview: ld hl,VX
        ld de,GA
        ld bc,8
        ldir
        ret
; the view asked for; carry = may not draw now
mayview:call layout
        call gaview
        jp K_VIEW

; ---- rectangles ----------------------------------------------------------------------------------------------------
; HL = x, DE = line, BC = width, A = height: GA for G_FILLN
rect:   ld (GA),hl
        ld (GA+2),de
        ld (GA+4),bc
        ld l,a
        ld h,0
        ld (GA+6),hl
        ret
; the same, filled with colour IXL. Keeps nothing.
fillc:  call rect
        ld a,ixl
        call G_SETCOL
        jp G_FILLN

; ---- draw -------------------------------------------------------------------------------------------------------------
draw:   ld (WINP),ix
        call layout
        ld hl,WX                ; what is shown, to see a move
        ld de,SIG
        ld bc,6
        ldir
        ; the margin, grey, around the view and the tools
        ld hl,(WY)
        ld h,0
        ld a,(WY)
        add a,12
        ld l,a
        add hl,hl
        ex de,hl                ; DE = content top line
        ld hl,(WX)
        inc hl
        inc hl
        push de
        ld bc,(VX)
        push hl
        ex de,hl
        ld h,b
        ld l,c
        or a
        sbc hl,de
        ld b,h
        ld c,l                  ; left margin width
        pop hl
        pop de
        call .margin
        ; top strip over the view
        call .top
        call .right
        call .bottom
        call drawtools
        call drawbar
        jp drawview
; HL = x, DE = top, BC = w: down to the bar's foot
.margin:push hl
        ld hl,(BARY)
        push de
        ld de,32
        add hl,de
        pop de
        or a
        sbc hl,de
        ld a,h
        or l
        ld a,l
        ld (RY),hl
        pop hl
        jp bigfill
.top:   ld a,(WY)
        add a,12
        ld l,a
        ld h,0
        add hl,hl
        ex de,hl                ; DE = top
        ld hl,(VY)
        or a
        sbc hl,de
        ret z
        ld (RY),hl
        ld hl,(VX)
        ld bc,(VW)
        jp bigfill
.right: ld a,(WY)
        add a,12
        ld l,a
        ld h,0
        add hl,hl
        ex de,hl
        ld hl,(BARY)
        ld bc,32
        add hl,bc
        or a
        sbc hl,de
        ld (RY),hl
        ld hl,(WX)
        ld bc,(WW)
        add hl,bc
        dec hl
        dec hl
        ld bc,(VX)
        or a
        sbc hl,bc
        ld bc,(VW)
        or a
        sbc hl,bc
        ret z
        ld b,h
        ld c,l
        ld hl,(VX)
        push de
        ld de,(VW)
        add hl,de
        pop de
        jp bigfill
.bottom:ld hl,(VY)
        ld bc,(VH)
        add hl,bc
        ex de,hl
        ld hl,(BARY)
        or a
        sbc hl,de
        ret z
        ld (RY),hl
        ld hl,(VX)
        ld bc,(VW)
        jp bigfill
; HL = x, DE = line, BC = w, RY = height (word), colour IXL
bigfill:ld (GA),hl
        ld (GA+2),de
        ld (GA+4),bc
        ld hl,(RY)
        ld (GA+6),hl
        ld a,14
        call G_SETCOL
        jp G_FILLN

; a black 1-line frame around HL, DE, BC, A
frame:  ld (FR),hl
        ld (FR+2),de
        ld (FR+4),bc
        ld (FR+6),a
        ld a,0
        call G_SETCOL
        ld hl,(FR)
        ld de,(FR+2)
        ld bc,(FR+4)
        ld a,1
        call rect
        call G_FILLN
        ld hl,(FR+2)
        ld a,(FR+6)
        dec a
        ld e,a
        ld d,0
        add hl,de
        ex de,hl
        ld hl,(FR)
        ld bc,(FR+4)
        ld a,1
        call rect
        call G_FILLN
        ld hl,(FR)
        ld de,(FR+2)
        ld bc,1
        ld a,(FR+6)
        call rect
        call G_FILLN
        ld hl,(FR)
        ld bc,(FR+4)
        add hl,bc
        dec hl
        ld de,(FR+2)
        ld bc,1
        ld a,(FR+6)
        call rect
        jp G_FILLN
FR:     ds 7

; ---- the tools ---------------------------------------------------------------------------------------------------------
; A = button 0-11: HL = x, DE = line
toolpos:ld c,a
        and 1
        ld hl,(TX)
        jr z,.l
        ld de,24
        add hl,de
.l:     push hl
        ld a,c
        srl a
        call times24
        ld de,(TY)
        add hl,de
        ex de,hl
        pop hl
        ret
times24:ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld e,l
        ld d,h
        add hl,hl
        add hl,de
        ret
drawtools:
        xor a
.t:     push af
        call onetool
        pop af
        inc a
        cp NTOOL
        jr c,.t
        xor a                   ; the line widths, 1 2 4 8
.w:     push af
        add a,NTOOL
        call toolpos
        pop af
        push af
        push hl
        push de
        ld bc,24
        ld l,a
        ld h,0
        ld de,widths
        add hl,de
        ld e,(hl)               ; E = the width
        ld a,(WIDTH)
        cp e
        ld ixl,15
        jr nz,.wb
        ld ixl,6
.wb:    pop de
        pop hl
        push hl
        push de
        ld bc,24
        ld a,24
        call fillc
        pop de
        pop hl
        push hl
        push de
        ld bc,24
        ld a,24
        call frame
        pop de
        pop hl
        pop af
        push af
        push hl
        ld hl,widths
        ld c,a
        ld b,0
        add hl,bc
        ld a,(hl)               ; the bar's height
        pop hl
        ld bc,4
        add hl,bc
        push af
        ld b,a
        ld a,12
        srl b
        sub b
        ld c,a
        ld b,0
        ex de,hl
        add hl,bc
        ex de,hl
        pop af
        ld bc,16
        ld ixl,0
        call fillc
        pop af
        inc a
        cp 4
        jr c,.w
        ; ink and paper
        ld a,NTOOL+4
        call toolpos
        ld a,(PAPER)
        ld ixl,a
        push hl
        push de
        ld bc,48
        ld a,24
        call fillc
        pop de
        pop hl
        push hl
        push de
        ld bc,48
        ld a,24
        call frame
        pop de
        pop hl
        ld bc,6
        add hl,bc
        ex de,hl
        ld bc,4
        add hl,bc
        ex de,hl
        ld a,(INK)
        ld ixl,a
        ld bc,24
        push hl
        push de
        ld a,16
        call fillc
        pop de
        pop hl
        ld bc,24
        ld a,16
        jp frame
widths: db 1,2,4,8

; A = tool button
onetool:push af
        call toolpos
        pop af
        push af
        push hl
        push de
        ld c,a
        ld a,(TOOL)
        cp c
        ld ixl,15
        jr z,.sel
        ld a,c
        cp T_FAT
        jr nz,.n
        ld a,(FAT)
        or a
        jr z,.n
.sel:   ld ixl,6
.n:     ld a,ixl
        ld (.bg+1),a
        ld bc,24
        ld a,24
        call fillc
        pop de
        pop hl
        push hl
        push de
        ld bc,24
        ld a,24
        call frame
        pop de
        pop hl
        ld bc,4
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        ld (GA),hl
        ex de,hl
        srl h
        rr l                    ; (G_IMAGE takes y in units: lines / 2)
        ld (GA+2),hl
        ld hl,16
        ld (GA+4),hl
        ld (GA+6),hl
        pop af
        cp T_BRUSH
        jr nz,.plain
        ld a,(BRUSH)
        add a,NTOOL             ; the brush shows its shape
.plain: ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,icons
        add hl,de               ; 32 bytes: 16 rows of 16 dots
        ld de,ROW0
        ld b,32
.bg:    ld c,15                 ; patched: the paper
.byte:  push bc
        ld a,(hl)
        inc hl
        ld b,4
.two:   add a,a
        ld c,a
        ld a,0
        jr c,.i1
        ld a,(.bg+1)
.i1:    add a,a
        add a,a
        add a,a
        add a,a
        ld (.hi+1),a
        ld a,c
        add a,a
        ld c,a
        ld a,0
        jr c,.i2
        ld a,(.bg+1)
.i2:
.hi:    or 0
        ld (de),a
        inc de
        ld a,c
        djnz .two
        pop bc
        djnz .byte
        ld hl,ROW0
        jp G_IMAGE

; ---- the bar ------------------------------------------------------------------------------------------------------------
drawbar:ld hl,(SW)
        ld a,h
        or l
        ret z
        xor a
.c:     push af
        call swx
        ld de,(BARY)
        ld bc,(SW)
        pop af
        push af
        ld ixl,a
        ld a,16
        call fillc
        pop af
        push af
        call swx
        ld de,(BARY)
        ld bc,(SW)
        ld a,16
        call frame
        pop af
        push af
        ld hl,INK
        cp (hl)
        jr nz,.np
        call swx
        ld de,4
        add hl,de
        ld de,(BARY)
        inc de
        inc de
        inc de
        inc de
        ld bc,(SW)
        ld a,c
        sub 8
        ld c,a
        ld ixl,15
        ld a,8
        call fillc
        pop af
        push af
        call swx
        ld de,4
        add hl,de
        ld de,(BARY)
        inc de
        inc de
        inc de
        inc de
        ld bc,(SW)
        ld a,c
        sub 8
        ld c,a
        ld a,8
        call frame
.np:    pop af
        inc a
        cp 16
        jr c,.c
        xor a
.p:     push af
        call mkswatch
        pop af
        push af
        call swx
        ld (GA),hl
        ld hl,(BARY)
        ld de,16
        add hl,de
        srl h
        rr l
        ld (GA+2),hl
        ld hl,(SW)
        ld (GA+4),hl
        ld hl,16
        ld (GA+6),hl
        ld hl,SW_IMG
        call G_IMAGE
        pop af
        push af
        call swx
        ld de,(BARY)
        ex de,hl
        ld bc,16
        add hl,bc
        ex de,hl
        ld bc,(SW)
        ld a,16
        call frame
        pop af
        push af
        ld hl,PAT
        cp (hl)
        jr nz,.nm
        call swx
        inc hl
        inc hl
        ld de,(BARY)
        ex de,hl
        ld bc,18
        add hl,bc
        ex de,hl
        ld bc,(SW)
        dec c
        dec c
        dec c
        dec c
        ld a,12
        call frame
.nm:    pop af
        inc a
        cp 16
        jr c,.p
        ret
; A = swatch: HL = its x
swx:    ld hl,(VX)
        or a
        ret z
        ld b,a
        ld de,(SW)
.m:     add hl,de
        djnz .m
        ret
; A = pattern: SW_IMG, SW/2 bytes a line, 16 lines of the pattern in the current colours
mkswatch:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,PATS
        add hl,de
        ex de,hl                ; DE = the pattern
        ld hl,SW_IMG
        ld c,0                  ; row
.r:     ld a,c
        and 7
        push de
        add a,e
        ld e,a
        jr nc,.nc
        inc d
.nc:    ld a,(de)
        pop de
        push de
        ld e,a                  ; E = the row's dots
        ld a,(SW)
        srl a
        ld b,a
.b:     push bc
        ld c,0
        call .dot
        ld a,c
        add a,a
        add a,a
        add a,a
        add a,a
        ld c,a
        call .dot
        ld (hl),c
        inc hl
        pop bc
        djnz .b
        pop de
        inc c
        ld a,c
        cp 16
        jr c,.r
        ret
.dot:   rlc e
        ld a,(PAPER)
        jr nc,.p
        ld a,(INK)
.p:     or c
        ld c,a
        ret

; ---- the view -----------------------------------------------------------------------------------------------------------
; The view repainted (from draw, or after mayview): the master or the fat view, then the float, the marquee and the
; pattern editor.
drawview:
        call gaview
        call K_VIEW
        ret c
        ld hl,(VW)
        ld a,h
        or l
        ret z
        ld a,(FAT)
        or a
        jp nz,.fat
        ld hl,0
        ld (BX0),hl
        ld (BY0),hl
        ld hl,(VW)
        ld (BX1),hl
        ld hl,(VH)
        ld (BY1),hl
        call show
        ld a,(FLOAT)
        or a
        call nz,showfloat
        ld a,(SEL)
        or a
        call nz,marquee
        jr .ped
.fat:   call drawfat
.ped:   ld a,(PEDIT)
        or a
        jp nz,drawpedit
        ret

; BX0..BY1 (view) clipped to the view and widened to even x; carry = nothing
clipbb: ld hl,(BX0)
        ld de,0
        call smax
        res 0,l
        ld (BX0),hl
        ld hl,(BX1)
        inc hl
        res 0,l
        ld de,(VW)
        call smin
        ld (BX1),hl
        ld de,(BX0)
        ex de,hl
        call less               ; BX0 < BX1
        ccf
        ret c
        ld hl,(BY0)
        ld de,0
        call smax
        ld (BY0),hl
        ld hl,(BY1)
        ld de,(VH)
        call smin
        ld (BY1),hl
        ld de,(BY0)
        ex de,hl
        call less
        ccf
        ret

; master to the screen over BB
show:   call clipbb
        ret c
        call bbmaster           ; A:HL = the master's address of BB's corner
        ld (BLK+2),hl
        ld (BLK+4),a
        ld a,1
        ld (BLK),a
        ld a,2
        ld (BLK+1),a
        ld hl,256
        ld (BLK+5),hl
        ld (BLK+11),hl
        call bbsize
        ld hl,(VX)
        ld de,(BX0)
        add hl,de
        ld (BLK+7),hl
        ld hl,(VY)
        ld de,(BY0)
        add hl,de
        ld (BLK+9),hl
        ld hl,BLK
        jp K_BLIT
bbsize: ld hl,(BX1)
        ld de,(BX0)
        or a
        sbc hl,de
        srl h
        rr l
        ld (BLK+13),hl
        ld hl,(BY1)
        ld de,(BY0)
        or a
        sbc hl,de
        ld (BLK+15),hl
        ret
bbmaster:
        ld hl,(SCY)
        ld de,(BY0)
        add hl,de
        ld b,h
        ld c,l
        ld hl,(SCX)
        ld de,(BX0)
        add hl,de
        jp maddr

; screen to master over BB
commit: call clipbb
        ret c
        ld a,1
        ld (BLK),a
        ld (BLK+1),a
        ld hl,(VX)
        ld de,(BX0)
        add hl,de
        srl h
        rr l
        ld a,l
        ld (BLK+2),a
        ld hl,(VY)
        ld de,(BY0)
        add hl,de
        ld a,l
        ld (BLK+3),a
        ld a,h
        ld (BLK+4),a
        call bbmaster
        ld (BLK+7),hl
        ld (BLK+9),a
        ld hl,256
        ld (BLK+5),hl
        ld (BLK+11),hl
        call bbsize
        ld hl,BLK
        call K_BLIT
        jp mkdirty
; the picture has changed: the title says so, and closing asks
mkdirty:ld a,(DIRTY)
        or a
        ret nz
        inc a
        ld (DIRTY),a
        push bc
        push de
        push hl
        push ix
        call retitle
        pop ix
        pop hl
        pop de
        pop bc
        ret

; the master copied to the other buffer, for Undo
saveundo:
        ld a,1
        ld (BLK),a
        ld (BLK+1),a
        ld hl,0
        ld bc,0
        call maddr
        ld (BLK+2),hl
        ld (BLK+4),a
        ld hl,0
        ld bc,0
        call uaddr
        ld (BLK+7),hl
        ld (BLK+9),a
        ld hl,256
        ld (BLK+5),hl
        ld (BLK+11),hl
        ld (BLK+13),hl
        ld hl,384
        ld (BLK+15),hl
        ld hl,BLK
        call K_BLIT
        ld a,1
        ld (UNDOK),a
        jp menuflags

undo:   ld a,(UNDOK)
        or a
        ret z
        ld a,(FLOAT)
        or a
        call nz,dropfloat
        xor a
        ld (SEL),a
        ld a,(CURB)
        xor 1
        ld (CURB),a
        ld a,1
        ld (DIRTY),a
        call retitle
        jp refresh

; the view again: straight away if it may be, else by a repaint
refresh:call mayview
        jp nc,drawview
inval:  ld ix,(WINP)
        ld hl,0
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ld b,12
        ld c,(ix+WIN_H)
        dec c
        jp K_INVWIN

; ---- the pattern strip -------------------------------------------------------------------------------------------------
setpattern:
        ld a,(PAT)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,PATS
        add hl,de
        ld a,(INK)
        ld d,a
        ld a,(PAPER)
        ld e,a
        jp K_PATTERN

; ---- shapes, mirrored, and their bounding box ------------------------------------------------------------------------------
; emit: CMD, COL, EX EY EZ EW (view, signed): box/pattern x y w h; line x y x1 y1; point x y; circle cx cy r.
CMD:    db 0
COL:    db 0
EX:     dw 0
EY:     dw 0
EZ:     dw 0
EW:     dw 0
MM:     db 0
bbreset:ld hl,$7FFF
        ld (BX0),hl
        ld (BY0),hl
        ld hl,$8000
        ld (BX1),hl
        ld (BY1),hl
        ret
; add the box HL..DE across (x0, x1 exclusive), and B C: B = y0 word in BC, y1 in IX
bbadd:  push de
        ld de,(BX0)
        call smin
        ld (BX0),hl
        pop hl
        ld de,(BX1)
        call smax
        ld (BX1),hl
        ld h,b
        ld l,c
        ld de,(BY0)
        call smin
        ld (BY0),hl
        push ix
        pop hl
        ld de,(BY1)
        call smax
        ld (BY1),hl
        ret

emit:   xor a
        ld (MM),a
.m:     ld a,(MM)
        rra
        jr nc,.nx
        ld a,(MIRX)
        or a
        jr z,.next
.nx:    ld a,(MM)
        and 2
        jr z,.ny
        ld a,(MIRY)
        or a
        jr z,.next
.ny:    call oneemit
.next:  ld a,(MM)
        inc a
        ld (MM),a
        cp 4
        jr c,.m
        ret
; EX etc. through mirror MM, into GA, the box, and the chip
oneemit:ld hl,(EX)
        ld (GA),hl
        ld hl,(EY)
        ld (GA+2),hl
        ld hl,(EZ)
        ld (GA+4),hl
        ld hl,(EW)
        ld (GA+6),hl
        ld a,(MM)
        and 1
        jr z,.y
        ld a,(CMD)
        cp 7
        jr z,.lx
        cp 4
        jr z,.bx
        cp 5
        jr z,.bx
        ld hl,511
        ld de,(EX)
        call mir
        ld (GA),hl
        jr .y
.bx:    ld hl,512               ; 512 - (x + scroll) - w
        ld de,(EZ)
        or a
        sbc hl,de
        ld de,(EX)
        call mir
        ld (GA),hl
        jr .y
.lx:    ld hl,511
        ld de,(EX)
        call mir
        ld (GA),hl
        ld hl,511
        ld de,(EZ)
        call mir
        ld (GA+4),hl
.y:     ld a,(MM)
        and 2
        jr z,.go
        ld a,(CMD)
        cp 7
        jr z,.ly
        cp 4
        jr z,.by
        cp 5
        jr z,.by
        ld hl,383
        ld de,(EY)
        call miry
        ld (GA+2),hl
        jr .go
.by:    ld hl,384
        ld de,(EW)
        or a
        sbc hl,de
        ld de,(EY)
        call miry
        ld (GA+2),hl
        jr .go
.ly:    ld hl,383
        ld de,(EY)
        call miry
        ld (GA+2),hl
        ld hl,383
        ld de,(EW)
        call miry
        ld (GA+6),hl
.go:    ld a,(CMD)
        cp 7
        jr nz,.nl
        ld hl,(GA+4)
        ld (GA+8),hl
        ld hl,(GA+6)
        ld (GA+10),hl
.nl:    call gabox
        ld a,(CMD)
        ld e,a
        ld a,(COL)
        ld d,a
        ld a,e
        ld e,d
        jp K_VDRAW
; HL = K, DE = a coordinate: K - (coordinate + scroll) - scroll
mir:    or a
        sbc hl,de
        ld de,(SCX)
        or a
        sbc hl,de
        or a
        sbc hl,de
        ret
miry:   or a
        sbc hl,de
        ld de,(SCY)
        or a
        sbc hl,de
        or a
        sbc hl,de
        ret
; GA's shape into the bounding box
gabox:  ld a,(CMD)
        cp 4
        jr z,.box
        cp 5
        jr z,.box
        cp 7
        jr z,.line
        cp 14
        jr z,.circ
        ld hl,(GA+2)            ; a point
        ld b,h
        ld c,l
        inc hl
        push hl
        pop ix
        ld hl,(GA)
        ld d,h
        ld e,l
        inc de
        jp bbadd
.box:   ld hl,(GA+2)
        ld b,h
        ld c,l
        ld de,(GA+6)
        add hl,de
        push hl
        pop ix
        ld hl,(GA)
        ld d,h
        ld e,l
        push hl
        ld hl,(GA+4)
        add hl,de
        ex de,hl
        pop hl
        jp bbadd
.line:  ld hl,(GA+2)
        ld de,(GA+10)
        call smin
        ld b,h
        ld c,l
        ld hl,(GA+2)
        ld de,(GA+10)
        call smax
        inc hl
        push hl
        pop ix
        ld hl,(GA)
        ld de,(GA+8)
        call smax
        inc hl
        push hl
        ld hl,(GA)
        ld de,(GA+8)
        call smin
        pop de
        jp bbadd
.circ:  ld hl,(GA+2)
        ld de,(GA+4)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld hl,(GA+2)
        add hl,de
        inc hl
        push hl
        pop ix
        ld hl,(GA)
        add hl,de
        inc hl
        push hl
        ld hl,(GA)
        or a
        sbc hl,de
        pop de
        jp bbadd

; ---- the pointer ------------------------------------------------------------------------------------------------------
; A = 0 now, 1 the press: PSX, PSY (screen), PTX, PTY (view), PTF (held, CAPS)
getptr: call K_POINTERL
        ld (PTF),a
        push de
        ld de,(WX)
        add hl,de
        ld (PSX),hl
        ld de,(VX)
        or a
        sbc hl,de
        ld (PTX),hl
        ld a,(WY)
        ld l,a
        ld h,0
        add hl,hl
        pop de
        add hl,de
        ld (PSY),hl
        ld de,(VY)
        or a
        sbc hl,de
        ld (PTY),hl
        ret
; carry = PTX, PTY inside the view
inview: ld hl,(PTX)
        ld de,(VW)
        or a
        sbc hl,de
        ret nc
        ld hl,(PTY)
        ld de,(VH)
        or a
        sbc hl,de
        ret

; ---- a click ------------------------------------------------------------------------------------------------------------
click:  call layout
        ld a,1
        call getptr
        ld a,(PEDIT)
        or a
        jp nz,pedclick
        call inview
        jp c,viewclick
        ; the tools
        ld hl,(PSX)
        ld de,(TX)
        or a
        sbc hl,de
        jp c,.bar
        ld de,48
        call less
        jp nc,.bar
        ld (FR),hl
        ld hl,(PSY)
        ld de,(TY)
        or a
        sbc hl,de
        ret c
        ld de,216
        call less
        jr nc,.bar
        ; row = y / 24
        ld b,0
.row:   ld de,24
        call less
        jr c,.got
        or a
        sbc hl,de
        inc b
        jr .row
.got:   ld a,b
        add a,a
        ld c,a
        ld a,(FR)
        cp 24
        ld a,c
        jr c,.col
        inc a
.col:   cp NTOOL
        jr c,picktool
        cp NTOOL+4
        jr c,.wid
        ; the ink and paper boxes swap
        ld a,(INK)
        ld b,a
        ld a,(PAPER)
        ld (INK),a
        ld a,b
        ld (PAPER),a
        jr changed
.wid:   sub NTOOL
        ld e,a
        ld d,0
        ld hl,widths
        add hl,de
        ld a,(hl)
        ld (WIDTH),a
        jr changed
.bar:   ld hl,(PSY)
        ld de,(BARY)
        or a
        sbc hl,de
        ret c
        ld de,32
        call less
        ret nc
        ld a,l
        ld (FR+1),a             ; line in the bar
        ld hl,(PSX)
        ld de,(VX)
        or a
        sbc hl,de
        ret c
        ld a,0
        ld de,(SW)
.s:     or a
        sbc hl,de
        jr c,.sw
        inc a
        cp 16
        jr c,.s
        ret
.sw:    ld c,a
        ld a,(FR+1)
        cp 16
        jr nc,.pat
        ld a,(PTF)
        and 2
        ld a,c
        jr nz,.pap
        ld (INK),a
        jr changed
.pap:   ld (PAPER),a
        jr changed
.pat:   ld a,c
        ld (PAT),a
changed:jp inval                ; the tools and the bar again
picktool:
        ld c,a
        cp T_FAT
        jp z,fatbits
        ld a,(FLOAT)
        or a
        jr z,.nf
        push bc
        call dropfloat
        pop bc
.nf:    ld a,(TOOL)
        cp c
        jr nz,.set
        cp T_BRUSH
        jr nz,.set
        ld a,(BRUSH)            ; the brush again: its next shape
        inc a
        and 7
        ld (BRUSH),a
.set:   ld a,c
        ld (TOOL),a
        cp T_SEL
        jp z,inval
        xor a
        ld (SEL),a
        jp inval

; ---- in the view --------------------------------------------------------------------------------------------------------
viewclick:
        call mayview
        ret c
        ld hl,(PTX)
        ld (SX0),hl
        ld (LSX),hl
        ld hl,(PTY)
        ld (SY0),hl
        ld (LSY),hl
        ld a,(PTF)
        and 2
        ld (CAPS),a
        ld a,(TOOL)
        cp T_HAND
        jp z,handstart
        cp T_PICK
        jp z,pick
        ld a,(FAT)
        or a
        jp nz,fatstart
        ld a,(TOOL)
        cp T_SEL
        jp z,selstart
        cp T_FILL
        jp z,fill
        call saveundo
        call retitle
        ld a,(PAT)
        or a
        call nz,setpattern
        call mayview            ; (the copy and the strip: once more)
        ret c
        ld a,(TOOL)
        cp T_LINE
        jr z,.shape
        cp T_RECT
        jr z,.shape
        cp T_CIRC
        jr z,.shape
        ld a,O_FREE
        ld (OP),a
        ld a,(INK)
        ld (OPCOL),a
        ld a,(TOOL)
        cp T_ERASE
        jr nz,.ne
        ld a,(PAPER)
        ld (OPCOL),a
.ne:    ld a,(TOOL)
        cp T_PENCIL
        jr nz,.first
        ld hl,(PTX)             ; starting on the ink draws paper
        ld de,(PTY)
        call dotat
        ld hl,INK
        cp (hl)
        jr nz,.first
        ld a,(PAPER)
        ld (OPCOL),a
.first: call bbreset
        ld hl,(PTX)
        ld de,(PTY)
        call stamp
        call commit
        jp release
.shape: ld a,O_SHAPE
        ld (OP),a
        call bbreset
        call shape
        jp release
; if the button is already up, the operation ends here
release:ld a,(PTF)
        rra
        ret c
        ld a,(OP)
        or a
        ret z
        ld a,0
        call getptr
        jp finish

; A = colour of the canvas dot at view HL, DE
dotat:  push hl
        ld hl,(SCY)
        add hl,de
        ld b,h
        ld c,l
        pop hl
        ld de,(SCX)
        add hl,de
; HL = x, BC = y on the canvas: A = its colour
dotc:   push hl
        call maddr
        ld (BLK+2),hl
        ld (BLK+4),a
        ld a,1
        ld (BLK),a
        xor a
        ld (BLK+1),a
        ld hl,ROW2
        ld (BLK+7),hl
        ld (BLK+9),a
        ld hl,1
        ld (BLK+5),hl
        ld (BLK+11),hl
        ld (BLK+13),hl
        ld (BLK+15),hl
        ld hl,BLK
        call K_BLIT
        pop hl
        ld a,l
        rra
        ld a,(ROW2)
        jr c,.r
        rrca
        rrca
        rrca
        rrca
.r:     and 15
        ret

pick:   call inview
        ret nc
        ld a,(FAT)
        or a
        jr z,.n
        call fatdot             ; HL, BC = the canvas dot
        jr .c
.n:     ld hl,(PTY)
        ld de,(SCY)
        add hl,de
        ld b,h
        ld c,l
        ld hl,(PTX)
        ld de,(SCX)
        add hl,de
.c:     call dotc
        ld c,a
        ld a,(CAPS)
        or a
        ld a,c
        jr nz,.p
        ld (INK),a
        jp inval
.p:     ld (PAPER),a
        jp inval

; ---- freehand ------------------------------------------------------------------------------------------------------------
; one stamp of the tool at view HL, DE
stamp:  ld (SPX),hl
        ld (SPY),de
        ld a,(OPCOL)
        ld (COL),a
        ld a,(TOOL)
        cp T_PENCIL
        jr z,.dot
        cp T_ERASE
        jr z,.erase
        cp T_SPRAY
        jp z,spray
        ; the brush: its boxes
        ld a,(BRUSH)
        add a,a
        ld e,a
        ld d,0
        ld hl,shapes
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld b,(hl)
        inc hl
.b:     push bc
        push hl
        ld e,(hl)
        call sext
        push hl
        ld hl,(SPX)
        add hl,de
        ld (EX),hl
        pop hl
        inc hl
        ld e,(hl)
        call sext
        push hl
        ld hl,(SPY)
        add hl,de
        ld (EY),hl
        pop hl
        inc hl
        ld e,(hl)
        ld d,0
        ld (EZ),de
        inc hl
        ld e,(hl)
        ld (EW),de
        ld a,4
        ld e,a
        ld a,(PAT)
        or a
        jr z,.cm
        ld e,5
.cm:    ld a,e
        ld (CMD),a
        call emit
        pop hl
        ld de,4
        add hl,de
        pop bc
        djnz .b
        ret
.dot:   ld hl,(SPX)
        ld (EX),hl
        ld hl,(SPY)
        ld (EY),hl
        ld a,8
        ld (CMD),a
        jp emit
.erase: ld hl,(SPX)
        ld de,-8
        add hl,de
        ld (EX),hl
        ld hl,(SPY)
        add hl,de
        ld (EY),hl
        ld hl,16
        ld (EZ),hl
        ld (EW),hl
        ld a,4
        ld (CMD),a
        jp emit
SPX:    dw 0
SPY:    dw 0
sext:   ld a,e
        add a,a
        sbc a,a
        ld d,a
        ret

; 24 dots about SPX, SPY
spray:  ld b,24
.s:     push bc
        call rnd
        and 31
        sub 16
        ld c,a                  ; dx
        call rnd
        and 31
        sub 16
        ld b,a                  ; dy
        ld a,c
        call absa
        ld e,a
        ld a,b
        call absa
        add a,e
        cp 20
        jr nc,.skip
        ld e,c
        call sext
        ld hl,(SPX)
        add hl,de
        ld (EX),hl
        ld e,b
        call sext
        ld hl,(SPY)
        add hl,de
        ld (EY),hl
        ld a,8
        ld (CMD),a
        call emit
.skip:  pop bc
        djnz .s
        ret
absa:   or a
        ret p
        neg
        ret
rnd:    ld hl,(RNDS)
        ld a,h
        rra
        ld a,l
        rra
        xor h
        ld h,a
        ld a,l
        rra
        ld a,h
        rra
        xor l
        ld l,a
        xor h
        ld h,a
        ld (RNDS),hl
        ret

; from LSX, LSY to PTX, PTY: the stamps along it
stroke: ld a,(TOOL)
        cp T_SPRAY
        jr nz,.n
        ld hl,(PTX)
        ld de,(PTY)
        call stamp
        jp .done
.n:     cp T_PENCIL
        jr nz,.path
        ld hl,(PTX)             ; a line from the last place
        ld de,(LSX)
        or a
        sbc hl,de
        jr nz,.pl
        ld hl,(PTY)
        ld de,(LSY)
        or a
        sbc hl,de
        ret z
.pl:    ld a,(OPCOL)
        ld (COL),a
        ld hl,(LSX)
        ld (EX),hl
        ld hl,(LSY)
        ld (EY),hl
        ld hl,(PTX)
        ld (EZ),hl
        ld hl,(PTY)
        ld (EW),hl
        ld a,7
        ld (CMD),a
        call emit
        jp .done
.path:  ld hl,(PTX)             ; steps: the longer side / 3, at least 1
        ld de,(LSX)
        or a
        sbc hl,de
        ld (DXS),hl
        call abs16
        push hl
        ld hl,(PTY)
        ld de,(LSY)
        or a
        sbc hl,de
        ld (DYS),hl
        call abs16
        pop de
        call smax
        ld a,h
        or l
        ret z
        ld de,3
        ld b,0
.dv:    inc b
        jr z,.cap
        or a
        sbc hl,de
        jr z,.go
        jr nc,.dv
        jr .go
.cap:   ld b,255
.go:    ld a,b
        ld (STEPS),a
        ld a,1
.st:    ld (STEP),a             ; LSX + dx * step / STEPS, and y alike
        ld hl,(DXS)
        call scale
        ld de,(LSX)
        add hl,de
        push hl
        ld a,(STEP)
        ld hl,(DYS)
        call scale
        ld de,(LSY)
        add hl,de
        ex de,hl
        pop hl
        call stamp
        ld a,(STEPS)
        ld hl,STEP
        cp (hl)
        ld a,(hl)
        jr z,.done
        inc a
        jr .st
.done:  ld hl,(PTX)
        ld (LSX),hl
        ld hl,(PTY)
        ld (LSY),hl
        ret
DXS:    dw 0
DYS:    dw 0
STEPS:  db 0
STEP:   db 0
; HL = signed delta, A = step: HL = delta * A / STEPS
scale:  ld c,a
        push hl
        call abs16
        ld e,l
        ld d,h
        ld hl,0                 ; 24-bit product in A:HL
        xor a
        ld b,8
.m:     add hl,hl
        adc a,a
        sla c
        jr nc,.z
        add hl,de
        adc a,0
.z:     djnz .m
        ld e,a                  ; A:HL / STEPS
        ld a,(STEPS)
        ld c,a
        ld a,e
        ld b,16
        ; the quotient is under 65536 since delta*step/steps <= delta
.d:     add hl,hl
        rla
        jr c,.sub
        cp c
        jr c,.nx
.sub:   sub c
        inc l
.nx:    djnz .d
        pop de
        bit 7,d
        ret z
        jp neg16

; ---- shapes (preview until the button is let go) --------------------------------------------------------------------------
; the previous preview out, the shape from SX0, SY0 to PTX, PTY in
shape:  call show
        call bbreset
        ld a,(PTF)
        and 2
        jr z,.free
        ld a,(TOOL)
        cp T_LINE
        jr nz,.free
        call constrain
.free:  ld a,(INK)
        ld (COL),a
        ld a,(TOOL)
        cp T_LINE
        jp z,lines
        cp T_RECT
        jp z,rects
        jp circles
; snap the end to 0, 45 or 90 degrees
constrain:
        ld hl,(PTX)
        ld de,(SX0)
        or a
        sbc hl,de
        push hl
        call abs16
        ld b,h
        ld c,l                  ; |dx|
        ld hl,(PTY)
        ld de,(SY0)
        or a
        sbc hl,de
        push hl
        call abs16              ; |dy|
        ld d,h
        ld e,l
        add hl,hl
        or a
        sbc hl,bc               ; 2|dy| < |dx| : flat
        jr c,.flat
        ld h,b
        ld l,c
        add hl,hl
        or a
        sbc hl,de               ; 2|dx| < |dy| : upright
        jr c,.up
        ld h,b
        ld l,c
        push de
        call umax16
        pop de
        ld b,h
        ld c,l                  ; the longer
        pop hl                  ; dy
        ld d,h
        ld h,b
        ld l,c
        bit 7,d
        call nz,neg16
        ld de,(SY0)
        add hl,de
        ld (PTY),hl
        pop de                  ; dx
        ld h,b
        ld l,c
        bit 7,d
        call nz,neg16
        ld de,(SX0)
        add hl,de
        ld (PTX),hl
        ret
.flat:  pop hl
        pop hl
        ld hl,(SY0)
        ld (PTY),hl
        ret
.up:    pop hl
        pop hl
        ld hl,(SX0)
        ld (PTX),hl
        ret
umax16: or a                    ; HL = max(HL, DE)
        sbc hl,de
        add hl,de
        ret nc
        ex de,hl
        ret

; width n: n lines offset on the minor axis
lines:  ld hl,(PTX)
        ld de,(SX0)
        or a
        sbc hl,de
        call abs16
        push hl
        ld hl,(PTY)
        ld de,(SY0)
        or a
        sbc hl,de
        call abs16
        pop de
        or a
        sbc hl,de               ; |dy| - |dx|: carry or zero = flat line
        ld a,0
        jr c,.f
        jr z,.f
        inc a
.f:     ld (FLATL),a            ; 0: offset y, 1: offset x
        ld a,(WIDTH)
        ld b,a
        srl a
        neg
        ld c,a                  ; first offset
.l:     push bc
        ld e,c
        call sext
        ld (OFF),de
        ld hl,(SX0)
        ld (EX),hl
        ld hl,(SY0)
        ld (EY),hl
        ld hl,(PTX)
        ld (EZ),hl
        ld hl,(PTY)
        ld (EW),hl
        ld a,(FLATL)
        or a
        jr z,.oy
        ld hl,EX
        call addoff
        ld hl,EZ
        call addoff
        jr .go
.oy:    ld hl,EY
        call addoff
        ld hl,EW
        call addoff
.go:    ld a,8                  ; the first dot, which the line command leaves out
        ld (CMD),a
        call emit
        ld a,7
        ld (CMD),a
        call emit
        pop bc
        inc c
        djnz .l
        ret
FLATL:  db 0
OFF:    dw 0
addoff: ld e,(hl)
        inc hl
        ld d,(hl)
        push hl
        ld hl,(OFF)
        add hl,de
        ex de,hl
        pop hl
        ld (hl),d
        dec hl
        ld (hl),e
        ret

; the box's corners in order: RX0, RY0, RW, RH
RX0:    dw 0
RY0:    dw 0
RW:     dw 0
RH:     dw 0
corners:ld hl,(SX0)
        ld de,(PTX)
        call smin
        ld (RX0),hl
        ld hl,(SX0)
        ld de,(PTX)
        call smax
        ld de,(RX0)
        or a
        sbc hl,de
        inc hl
        ld (RW),hl
        ld hl,(SY0)
        ld de,(PTY)
        call smin
        ld (RY0),hl
        ld hl,(SY0)
        ld de,(PTY)
        call smax
        ld de,(RY0)
        or a
        sbc hl,de
        inc hl
        ld (RH),hl
        ret
; box: x HL, y DE, w BC, h IX
ebox:   ld (EX),hl
        ld (EY),de
        ld (EZ),bc
        ld (EW),ix
        ld a,4
        ld (CMD),a
        ld a,(PAT)
        or a
        jr z,.g
        ld a,(FILLED)
        or a
        jr z,.g
        ld a,5
        ld (CMD),a
.g:     jp emit
rects:  call corners
        ld a,(FILLED)
        or a
        jr z,.out
        ld hl,(RX0)
        ld de,(RY0)
        ld bc,(RW)
        ld ix,(RH)
        jp ebox
.out:   ld a,(WIDTH)
        ld l,a
        ld h,0
        ld (OFF),hl
        ld hl,(RX0)             ; top
        ld de,(RY0)
        ld bc,(RW)
        ld ix,(OFF)
        call ebox
        ld hl,(RY0)
        ld de,(RH)
        add hl,de
        ld de,(OFF)
        or a
        sbc hl,de
        ex de,hl
        ld hl,(RX0)
        ld bc,(RW)
        ld ix,(OFF)
        call ebox
        ld hl,(RX0)
        ld de,(RY0)
        ld bc,(OFF)
        ld ix,(RH)
        call ebox
        ld hl,(RX0)
        ld de,(RW)
        add hl,de
        ld de,(OFF)
        or a
        sbc hl,de
        ld de,(RY0)
        ld bc,(OFF)
        ld ix,(RH)
        jp ebox

; the radius: the longer side + half the shorter, 0-255
circles:ld hl,(PTX)
        ld de,(SX0)
        or a
        sbc hl,de
        call abs16
        push hl
        ld hl,(PTY)
        ld de,(SY0)
        or a
        sbc hl,de
        call abs16
        pop de
        call umax16             ; HL = longer
        push hl
        ld hl,(PTX)
        ld de,(SX0)
        or a
        sbc hl,de
        call abs16
        push hl
        ld hl,(PTY)
        ld de,(SY0)
        or a
        sbc hl,de
        call abs16
        pop de
        call umin
        srl h
        rr l
        pop de
        add hl,de
        ld de,255
        call umin
        ld a,l
        ld (RAD),a
        ld a,(FILLED)
        or a
        jr nz,disc
        ld a,(WIDTH)
        ld b,a
        ld a,(RAD)
.r:     push bc
        push af
        ld l,a
        ld h,0
        ld (EZ),hl
        ld hl,(SX0)
        ld (EX),hl
        ld hl,(SY0)
        ld (EY),hl
        ld a,14
        ld (CMD),a
        call emit
        pop af
        pop bc
        or a
        ret z
        dec a
        djnz .r
        ret
RAD:    db 0
RR:     dw 0
DXC:    db 0
DYC:    dw 0
; a filled circle: a span a line
disc:   ld a,(RAD)
        ld e,a
        call mul8               ; HL = r * r
        ld (RR),hl
        xor a
        ld (DXC),a
        ld a,(RAD)
        ld l,a
        ld h,0
        call neg16
        ld (DYC),hl
.l:     ld hl,(DYC)
        call abs16
        ld e,l
        call mul8               ; y^2
        ex de,hl
        ld hl,(RR)
        or a
        sbc hl,de
        ld (REM),hl             ; r^2 - y^2: the greatest x with x^2 <= it
.up:    ld a,(DXC)
        inc a
        jr z,.dn
        ld e,a
        call mul8
        ex de,hl
        ld hl,(REM)
        or a
        sbc hl,de
        jr c,.dn
        ld hl,DXC
        inc (hl)
        jr .up
.dn:    ld a,(DXC)
        ld e,a
        call mul8
        ex de,hl
        ld hl,(REM)
        or a
        sbc hl,de
        jr nc,.ok
        ld hl,DXC
        dec (hl)
        jr .dn
.ok:    ld a,(DXC)
        ld c,a
        ld b,0
        ld hl,(SX0)
        or a
        sbc hl,bc
        ld (EX),hl
        ld h,b
        ld l,c
        add hl,hl
        inc hl
        ld (EZ),hl
        ld hl,1
        ld (EW),hl
        ld hl,(SY0)
        ld de,(DYC)
        add hl,de
        ld (EY),hl
        ld a,4
        ld (CMD),a
        ld a,(PAT)
        or a
        jr z,.p
        ld a,5
        ld (CMD),a
.p:     call emit
        ld hl,(DYC)
        inc hl
        ld (DYC),hl
        ld a,(RAD)
        ld e,a
        ld d,0
        ex de,hl
        call less               ; r < y: done
        jp nc,.l
        ret
REM:    dw 0
; HL = E * E (E unsigned)
mul8:   ld hl,0
        ld d,0
        ld a,e
        ld b,8
.m:     add hl,hl
        add a,a
        jr nc,.z
        add hl,de
.z:     djnz .m
        ret

; ---- the bucket ------------------------------------------------------------------------------------------------------------
fill:   ld a,(PAT)
        or a
        jr nz,.do
        ld hl,(PTX)
        ld de,(PTY)
        call dotat
        ld hl,INK
        cp (hl)
        ret z
.do:    call saveundo
        call retitle
        ld a,(PAT)
        or a
        call nz,setpattern
        call mayview
        ret c
        ld hl,(PTX)
        ld de,(PTY)
        call dotat
        ld (SEED),a
        ld c,a
        ld a,(PAT)
        or a
        jr nz,.pat
        ld a,(INK)
        ld hl,(PTX)
        ld de,(PTY)
        call K_VFLOOD
        jr .all
.pat:   ld a,c                  ; in a colour unlike the seed's, then the pattern where the screen changed
        xor 1
        ld hl,(PTX)
        ld de,(PTY)
        call K_VFLOOD
        call patfix
.all:   call bbview
        jp commit
bbview: ld hl,0
        ld (BX0),hl
        ld (BY0),hl
        ld hl,(VW)
        ld (BX1),hl
        ld hl,(VH)
        ld (BY1),hl
        ret
; where the screen differs from the master (in the view), the pattern's colour
PY:     dw 0
patfix: ld hl,0
        ld (PY),hl
.row:   ld hl,(PY)              ; screen row to ROW0, master row to ROW1
        ld de,(VY)
        add hl,de
        ex de,hl                ; DE = line
        ld hl,(VX)
        srl h
        rr l
        ld a,l
        ld (BLK+2),a
        ld a,e
        ld (BLK+3),a
        ld a,d
        ld (BLK+4),a
        ld a,1
        ld (BLK),a
        xor a
        ld (BLK+1),a
        ld hl,ROW0
        call .mine
        ld hl,(PY)
        ld de,(SCY)
        add hl,de
        ld b,h
        ld c,l
        ld hl,(SCX)
        call maddr
        ld (BLK+2),hl
        ld (BLK+4),a
        ld hl,ROW1
        call .mine
        ld hl,(PY)              ; the pattern's row
        ld a,l
        and 7
        ld e,a
        ld a,(PAT)
        add a,a
        add a,a
        add a,a
        add a,e
        ld e,a
        ld d,0
        ld hl,PATS
        add hl,de
        ld a,(hl)
        ld c,a                  ; the four bytes it makes, in turn along the row
        ld hl,PROW
        ld b,4
.mk:    ld a,(PAPER)
        rl c
        jr nc,.l
        ld a,(INK)
.l:     add a,a
        add a,a
        add a,a
        add a,a
        ld d,a
        ld a,(PAPER)
        rl c
        jr nc,.r
        ld a,(INK)
.r:     or d
        ld (hl),a
        inc l
        djnz .mk
        ld hl,(VW)
        srl h
        rr l
        ld b,l                  ; bytes
        ld hl,ROW0
        ld de,ROW1
        ld ixl,0                ; which of the four
.b:     ld a,(de)
        xor (hl)
        jr z,.next
        ld c,$FF                ; C = the dots that changed: take the pattern's there
        cp $10
        jr nc,.h
        ld c,$0F
        jr .get
.h:     and $0F
        jr nz,.get
        ld c,$F0
.get:   ld a,ixl
        and 3
        add a,low PROW
        push hl
        ld l,a
        ld h,high PROW
        ld a,(hl)
        pop hl
        xor (hl)
        and c
        xor (hl)
        ld (hl),a
.next:  inc hl
        inc de
        inc ixl
        djnz .b
        xor a                   ; back to the screen
        ld (BLK),a
        ld hl,ROW0
        ld (BLK+2),hl
        ld (BLK+4),a
        ld a,1
        ld (BLK+1),a
        ld hl,(PY)
        ld de,(VY)
        add hl,de
        ex de,hl
        ld hl,(VX)
        srl h
        rr l
        ld a,l
        ld (BLK+7),a
        ld a,e
        ld (BLK+8),a
        ld a,d
        ld (BLK+9),a
        ld hl,BLK
        call K_BLIT
        ld hl,(PY)
        inc hl
        ld (PY),hl
        ld de,(VH)
        or a
        sbc hl,de
        jp c,.row
        ret
; one row (VW/2 bytes) from BLK's source into HL
.mine:  ld (BLK+7),hl
        ld hl,(VW)
        srl h
        rr l
        ld (BLK+13),hl
        ld (BLK+5),hl
        ld (BLK+11),hl
        ld hl,1
        ld (BLK+15),hl
        xor a
        ld (BLK+9),a
        ld (BLK+1),a
        ld hl,BLK
        jp K_BLIT

; ---- the hand, the arrows -----------------------------------------------------------------------------------------------
handstart:
        ld a,O_HAND
        ld (OP),a
        ld a,(FAT)
        or a
        jr nz,.f
        ld hl,(SCX)
        ld (HANDX),hl
        ld hl,(SCY)
        ld (HANDY),hl
        jp release
.f:     ld hl,(FX0)
        ld (HANDX),hl
        ld hl,(FY0)
        ld (HANDY),hl
        jp release
; the scroll from the drag: HANDX - (PTX - SX0), in whole cells (fat: dots)
hand:   ld a,(FAT)
        or a
        jr nz,.fat
        ld hl,(SCX)
        push hl
        ld hl,(SCY)
        push hl
        ld hl,(SX0)
        ld de,(PTX)
        or a
        sbc hl,de
        ld de,(HANDX)
        add hl,de
        ld (SCX),hl
        ld hl,(SY0)
        ld de,(PTY)
        or a
        sbc hl,de
        ld de,(HANDY)
        add hl,de
        ld (SCY),hl
        call clampsc
        pop de
        ld hl,(SCY)
        or a
        sbc hl,de
        jr nz,.moved
        pop de
        ld hl,(SCX)
        or a
        sbc hl,de
        ret z
        jp drawview
.moved: pop de
        jp drawview
.fat:   ld hl,(FX0)
        push hl
        ld hl,(FY0)
        push hl
        ld hl,(SX0)
        ld de,(PTX)
        or a
        sbc hl,de
        call sdiv8
        ld de,(HANDX)
        add hl,de
        ld (FX0),hl
        ld hl,(SY0)
        ld de,(PTY)
        or a
        sbc hl,de
        call sdiv8
        ld de,(HANDY)
        add hl,de
        ld (FY0),hl
        call clampsc
        pop de
        ld hl,(FY0)
        or a
        sbc hl,de
        jr nz,.moved
        pop de
        ld hl,(FX0)
        or a
        sbc hl,de
        ret z
        jp drawview
sdiv8:  sra h
        rr l
        sra h
        rr l
        sra h
        rr l
        ret

; A = 16-19 (left, right, up, down)
arrows: ld c,a
        call layout
        ld a,(FAT)
        or a
        ld a,c
        jr nz,.fat
        ld de,8
        cp 16
        jr z,.l
        cp 17
        jr z,.r
        cp 18
        jr z,.u
.d:     ld hl,(SCY)
        add hl,de
        ld (SCY),hl
        jr .go
.l:     ld hl,(SCX)
        or a
        sbc hl,de
        ld (SCX),hl
        jr .go
.r:     ld hl,(SCX)
        add hl,de
        ld (SCX),hl
        jr .go
.u:     ld hl,(SCY)
        or a
        sbc hl,de
        ld (SCY),hl
.go:    call clampsc
        jp refresh
.fat:   ld de,4
        cp 16
        jr z,.fl
        cp 17
        jr z,.fr
        cp 18
        jr z,.fu
        ld hl,(FY0)
        add hl,de
        ld (FY0),hl
        jr .go
.fl:    ld hl,(FX0)
        or a
        sbc hl,de
        ld (FX0),hl
        jr .go
.fr:    ld hl,(FX0)
        add hl,de
        ld (FX0),hl
        jr .go
.fu:    ld hl,(FY0)
        or a
        sbc hl,de
        ld (FY0),hl
        jr .go

; ---- tick ----------------------------------------------------------------------------------------------------------------
tick:   ld (WINP),ix
        ld a,(OP)
        or a
        jr nz,.op
        call layout             ; moved or sized: paint it all again
        ld a,(DOCW)             ; a document waits until no question or list is up
        or a
        jr z,.nodoc
        ld a,(MODE)
        or a
        jp z,godoc
.nodoc: ld hl,WX
        ld de,SIG
        ld b,6
.c:     ld a,(de)
        cp (hl)
        jr nz,.moved
        inc hl
        inc de
        djnz .c
        ret
.moved: ld hl,WX
        ld de,SIG
        ld bc,6
        ldir
        jp inval
.op:    call mayview
        ret c
        ld a,0
        call getptr
        ld a,(PTF)
        rra
        jr nc,finish
        jp move
; the button is up
finish: call move
        ld a,(OP)
        ld c,a
        xor a
        ld (OP),a
        ld a,c
        cp O_SHAPE
        jp z,commit
        cp O_MARQ
        jp z,marqdone
        ret
move:   ld a,(OP)
        cp O_FREE
        jr z,.free
        cp O_SHAPE
        jr z,.shape
        cp O_MARQ
        jp z,marqmove
        cp O_MOVE
        jp z,floatmove
        cp O_HAND
        jp z,hand
        cp O_FAT
        jp z,fatmove
        ret
.free:  call bbreset
        call stroke
        ld hl,(BX0)
        ld a,h
        cp $7F
        ret z
        jp commit
.shape: ld hl,(PTX)             ; only when the end moved
        ld de,(LSX)
        or a
        sbc hl,de
        jr nz,.sm
        ld hl,(PTY)
        ld de,(LSY)
        or a
        sbc hl,de
        ret z
.sm:    ld hl,(PTX)
        ld (LSX),hl
        ld hl,(PTY)
        ld (LSY),hl
        jp shape

; ---- selection -------------------------------------------------------------------------------------------------------------
; the canvas point under PTX, PTY, clipped to the canvas: HL = x, DE = y
canpt:  ld hl,(PTY)
        ld de,(SCY)
        add hl,de
        ld de,0
        call smax
        ld de,383
        call smin
        push hl
        ld hl,(PTX)
        ld de,(SCX)
        add hl,de
        ld de,0
        call smax
        ld de,511
        call smin
        pop de
        ret
; carry = PT inside the selection: SELX <= x < SELX+SELW, the same for y; signed (a float may hang off any side)
insel:  call canpt
        push de                 ; y
        ld de,(SELX)
        call less
        jr c,.no
        ld bc,(SELW)
        ex de,hl
        add hl,bc
        ex de,hl                ; DE = the right edge
        call less
        jr nc,.no
        pop hl
        ld de,(SELY)
        call less
        jr c,.above
        ld bc,(SELH)
        ex de,hl
        add hl,bc
        ex de,hl
        jp less
.no:    pop hl
.above: or a
        ret
selstart:
        ld a,(SEL)
        or a
        jr z,.new
        call insel
        jr c,.drag
        ld a,(FLOAT)
        or a
        call nz,dropfloat
        xor a
        ld (SEL),a
        call mayview
        ret c
        call refreshv
.new:   call canpt
        res 0,l
        ld (SELX),hl
        ld (FX0+0),hl           ; (the anchor, in HANDX/Y below)
        ld (HANDX),hl
        ld (HANDY),de
        ld (SELY),de
        ld hl,2
        ld (SELW),hl
        ld hl,1
        ld (SELH),hl
        ld a,O_MARQ
        ld (OP),a
        ld a,1
        ld (SEL),a
        call marquee
        jp release
.drag:  ld a,(FLOAT)
        or a
        jr nz,.moving
        call lift
        ret c
.moving:ld a,O_MOVE
        ld (OP),a
        ld hl,(SELX)
        ld (HANDX),hl
        ld hl,(SELY)
        ld (HANDY),hl
        jp release
refreshv:
        jp drawview
marqmove:
        ld hl,(PTX)
        ld de,(LSX)
        or a
        sbc hl,de
        jr nz,.m
        ld hl,(PTY)
        ld de,(LSY)
        or a
        sbc hl,de
        ret z
.m:     ld hl,(PTX)
        ld (LSX),hl
        ld hl,(PTY)
        ld (LSY),hl
        call unmarq
        call canpt
        push de                 ; y
        inc hl
        inc hl
        res 0,l                 ; x1 even, past the point
        ld de,512
        call smin
        ld de,(HANDX)
        push hl
        call smin               ; x0 = min(anchor, x1)
        ld (SELX),hl
        pop hl
        call smax
        ld de,(SELX)
        or a
        sbc hl,de
        ld a,h
        or l
        jr nz,.w
        ld hl,2
.w:     ld (SELW),hl
        pop de
        ld hl,(HANDY)
        push de
        call smin
        ld (SELY),hl
        pop de
        ld hl,(HANDY)
        call smax
        inc hl
        ld de,(SELY)
        or a
        sbc hl,de
        ld (SELH),hl
        jp marquee
marqdone:
        ld hl,(SELW)
        ld de,3
        call less
        ret nc
        ld hl,(SELH)
        ld de,2
        call less
        ret nc
        call unmarq
        xor a
        ld (SEL),a
        ret
; the view rectangle of the selection into BB
selbb:  ld hl,(SELX)
        ld de,(SCX)
        or a
        sbc hl,de
        ld (BX0),hl
        ld de,(SELW)
        add hl,de
        ld (BX1),hl
        ld hl,(SELY)
        ld de,(SCY)
        or a
        sbc hl,de
        ld (BY0),hl
        ld de,(SELH)
        add hl,de
        ld (BY1),hl
        ret
; a marquee of black and white lines, inside the view (by the box command, clipped here)
marquee:call selbb
        ld ixl,0
        call .edges
        ld hl,(BX0)
        inc hl
        ld (BX0),hl
        ld hl,(BY0)
        inc hl
        ld (BY0),hl
        ld hl,(BX1)
        dec hl
        ld (BX1),hl
        ld hl,(BY1)
        dec hl
        ld (BY1),hl
        ld ixl,15
.edges: ld a,ixl
        call G_SETCOL
        ld hl,(BX0)             ; top
        ld de,(BY0)
        ld bc,(BX1)
        ld ix,(BY0)
        inc ix
        call vfill
        ld hl,(BX0)
        ld de,(BY1)
        dec de
        ld bc,(BX1)
        ld ix,(BY1)
        call vfill
        ld hl,(BX0)
        ld de,(BY0)
        ld bc,(BX0)
        inc bc
        ld ix,(BY1)
        call vfill
        ld hl,(BX1)
        dec hl
        ld de,(BY0)
        ld bc,(BX1)
        ld ix,(BY1)
        jp vfill
; fill view x0 = HL, y0 = DE, x1 = BC, y1 = IX with the current colour, inside the view
vfill:  push bc
        push de
        ld de,0
        call smax
        ld (VF0),hl
        pop de
        pop hl                  ; x1
        push de
        ld de,(VW)
        call smin
        ld de,(VF0)
        or a
        sbc hl,de
        jp m,.no                ; (signed: wholly outside the view)
        jr z,.no
        ld (GA+4),hl
        ld hl,(VF0)
        ld de,(VX)
        add hl,de
        ld (GA),hl
        pop hl                  ; y0
        ld de,0
        call smax
        ld (VF0),hl
        push ix
        pop hl
        ld de,(VH)
        call smin
        ld de,(VF0)
        or a
        sbc hl,de
        ret m
        ret z
        ld (GA+6),hl
        ld hl,(VF0)
        ld de,(VY)
        add hl,de
        ld (GA+2),hl
        jp G_FILLN
.no:    pop hl
        ret
VF0:    dw 0
; put the picture back under the marquee (and the float if any)
unmarq: call selbb
        ld hl,(BX0)
        ld (SAV),hl
        ld hl,(BY0)
        ld (SAV+2),hl
        ld hl,(BX1)
        ld (SAV+4),hl
        ld hl,(BY1)
        ld (SAV+6),hl
        ld hl,(BY0)             ; top and bottom
        inc hl
        inc hl
        ld (BY1),hl
        call show
        call .reload
        ld hl,(BY1)
        dec hl
        dec hl
        ld (BY0),hl
        call show
        call .reload
        ld hl,(BX0)
        inc hl
        inc hl
        ld (BX1),hl
        call show
        call .reload
        ld hl,(BX1)
        dec hl
        dec hl
        ld (BX0),hl
        jp show
.reload:ld hl,SAV
        ld de,BX0
        ld bc,8
        ldir
        ret
SAV:    ds 8

; ---- the float ------------------------------------------------------------------------------------------------------------
; the selection's pixels into slot 1; unless CAPS they are cleared from the master. Carry = no memory
lift:   call saveundo
        call retitle
        ld a,1
        ld b,a
        call putsel             ; slot B from the master's selection
        jr c,.no
        ld a,1
        ld (FLOAT),a
        call mkdirty            ; a copy (CAPS SHIFT) is a change too
        ld a,(CAPS)
        or a
        call z,clearsel
        call mayview
        ret c
        call showfloat
        call marquee
        or a
        ret
.no:    ld hl,s_nomem
        call alert
        scf
        ret
; B = slot: the selection from the master
putsel: ld a,b
        ld (PUT),a
        ld a,1
        ld (PUT+1),a
        ld hl,(SELY)
        ld b,h
        ld c,l
        ld hl,(SELX)
        call maddr
        ld (PUT+2),hl
        ld (PUT+4),a
        ld hl,256
        ld (PUT+5),hl
        ld hl,(SELW)
        ld (PUT+7),hl
        ld hl,(SELH)
        ld (PUT+9),hl
        ld hl,PAL
        ld (PUT+11),hl
        ld hl,PUT
        jp K_PICPUT
; the selection in the master filled with paper
clearsel:
        ld a,(PAPER)
        ld c,a
        add a,a
        add a,a
        add a,a
        add a,a
        or c
        ld hl,ROW0
        ld de,ROW0+1
        ld bc,255
        ld (hl),a
        ldir
        ld a,0
        ld (BLK),a
        ld a,1
        ld (BLK+1),a
        ld hl,ROW0
        ld (BLK+2),hl
        xor a
        ld (BLK+4),a
        ld hl,0
        ld (BLK+5),hl
        ld hl,256
        ld (BLK+11),hl
        ld hl,(SELY)
        ld b,h
        ld c,l
        ld hl,(SELX)
        call maddr
        ld (BLK+7),hl
        ld (BLK+9),a
        ld hl,(SELW)
        srl h
        rr l
        ld (BLK+13),hl
        ld hl,(SELH)
        ld (BLK+15),hl
        ld hl,BLK
        call K_BLIT
        jp mkdirty
; the float on the screen, clipped to the view
showfloat:
        ld a,3
        ld (BLK),a
        ld a,2
        ld (BLK+1),a
        ld hl,0
        ld (BLK+2),hl
        xor a
        ld (BLK+4),a
        ld hl,(SELW)
        srl h
        rr l
        ld (BLK+5),hl
        ld (BLK+13),hl
        ld hl,(SELH)
        ld (BLK+15),hl
        ld hl,(SELX)
        ld de,(SCX)
        or a
        sbc hl,de
        ld de,(VX)
        add hl,de
        ld (BLK+7),hl
        ld hl,(SELY)
        ld de,(SCY)
        or a
        sbc hl,de
        ld de,(VY)
        add hl,de
        ld (BLK+9),hl
        ld hl,256
        ld (BLK+11),hl
        ld hl,BLK
        jp K_BLIT
floatmove:
        ld hl,(PTX)
        ld de,(LSX)
        or a
        sbc hl,de
        jr nz,.m
        ld hl,(PTY)
        ld de,(LSY)
        or a
        sbc hl,de
        ret z
.m:     ld hl,(PTX)
        ld (LSX),hl
        ld hl,(PTY)
        ld (LSY),hl
        call selbb              ; take the old one off: the picture under it
        call show
        ld hl,(PTX)
        ld de,(SX0)
        or a
        sbc hl,de
        ld de,(HANDX)
        add hl,de
        res 0,l
        ld (SELX),hl
        ld hl,(PTY)
        ld de,(SY0)
        or a
        sbc hl,de
        ld de,(HANDY)
        add hl,de
        ld (SELY),hl
        call showfloat
        jp marquee
; the float written into the master (clipped to the canvas) and dropped
dropfloat:
        ld a,(FLOAT)
        or a
        ret z
        ld hl,(SELX)            ; clip: left = max(x, 0), right = min(x + w, 512)
        ld de,0
        call smax
        ld (RX0),hl
        ld hl,(SELX)
        ld de,(SELW)
        add hl,de
        ld de,512
        call smin
        ld de,(RX0)
        or a
        sbc hl,de
        jp m,.none            ; (signed: wholly left of or above the canvas is negative)
        jp z,.none
        ld (RW),hl
        ld hl,(SELY)
        ld de,0
        call smax
        ld (RY0),hl
        ld hl,(SELY)
        ld de,(SELH)
        add hl,de
        ld de,384
        call smin
        ld de,(RY0)
        or a
        sbc hl,de
        jp m,.none
        jp z,.none
        ld (RH),hl
        ; the source: (left - x) / 2 + (top - y) * w / 2
        ld hl,(RX0)
        ld de,(SELX)
        or a
        sbc hl,de
        srl h
        rr l
        push hl
        ld hl,(RY0)
        ld de,(SELY)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld de,(SELW)
        srl d
        rr e
        pop hl
        xor a
.mul:   inc b
        dec b
        jr nz,.add
        inc c
        dec c
        jr z,.done
.add:   add hl,de
        adc a,0
        dec bc
        jr .mul
.done:  ld (BLK+2),hl
        ld (BLK+4),a
        ld a,3
        ld (BLK),a
        ld a,1
        ld (BLK+1),a
        ld hl,(SELW)
        srl h
        rr l
        ld (BLK+5),hl
        ld hl,256
        ld (BLK+11),hl
        ld hl,(RY0)
        ld b,h
        ld c,l
        ld hl,(RX0)
        call maddr
        ld (BLK+7),hl
        ld (BLK+9),a
        ld hl,(RW)
        srl h
        rr l
        ld (BLK+13),hl
        ld hl,(RH)
        ld (BLK+15),hl
        ld hl,BLK
        call K_BLIT
        call mkdirty
        ld hl,(RX0)             ; a selection left behind is what was written: never past the canvas (cut, copy, invert)
        ld (SELX),hl
        ld hl,(RY0)
        ld (SELY),hl
        ld hl,(RW)
        ld (SELW),hl
        ld hl,(RH)
        ld (SELH),hl
        jr .gone
.none:  xor a                   ; wholly off the canvas: no selection left
        ld (SEL),a
.gone:  xor a
        ld (FLOAT),a
        ld (PUT),a
        inc a
        ld (PUT),a
        ld hl,0
        ld (PUT+9),hl
        ld hl,PUT
        jp K_PICPUT             ; slot 1 emptied

; ---- the Edit menu --------------------------------------------------------------------------------------------------------
copy:   ld a,(FLOAT)
        or a
        call nz,dropfloat
        ld a,(SEL)
        or a
        ret z
        ld b,0
        call putsel
        jr c,.no
        jp menuflags
.no:    ld hl,s_big
        jp alert
cut:    ld a,(FLOAT)
        or a
        call nz,dropfloat
        ld a,(SEL)
        or a
        ret z
        ld b,0
        call putsel
        jr c,copy.no
        call saveundo
        call clearsel
        call retitle
        call menuflags
        jp refresh
clear:  ld a,(SEL)
        or a
        ret z
        ld a,(FLOAT)
        or a
        jr z,.n
        xor a                   ; a float is just thrown away
        ld (FLOAT),a
        ld a,1
        ld (PUT),a
        ld hl,0
        ld (PUT+9),hl
        ld hl,PUT
        call K_PICPUT
        ld a,1
        ld (DIRTY),a
        xor a
        ld (SEL),a
        call retitle
        jp refresh
.n:     call saveundo
        call clearsel
        call retitle
        jp refresh
paste:  ld a,0
        ld bc,0
        call K_PICINFO
        ret c
        push hl
        push de
        ld a,(FLOAT)
        or a
        call nz,dropfloat
        call saveundo
        call retitle
        pop de
        pop hl
        ld (SELW),hl
        ld (SELH),de
        ld a,1
        ld (PUT),a
        ld a,2
        ld (PUT+1),a
        ld hl,0
        ld (PUT+2),hl
        xor a
        ld (PUT+4),a
        ld hl,(SELW)
        ld (PUT+7),hl
        srl h
        rr l
        ld (PUT+5),hl
        ld hl,(SELH)
        ld (PUT+9),hl
        ld hl,PAL
        ld (PUT+11),hl
        ld hl,PUT
        call K_PICPUT
        ld hl,s_nomem
        jp c,alert
        ld hl,(SCX)
        ld de,16
        add hl,de
        ld (SELX),hl
        ld hl,(SCY)
        add hl,de
        ld (SELY),hl
        ld a,T_SEL
        ld (TOOL),a
        xor a
        ld (FAT),a
        inc a
        ld (SEL),a
        ld (FLOAT),a
        call mkdirty
        jp inval
selall: ld a,(FLOAT)
        or a
        call nz,dropfloat
        ld hl,0
        ld (SELX),hl
        ld (SELY),hl
        ld hl,512
        ld (SELW),hl
        ld hl,384
        ld (SELH),hl
        ld a,T_SEL
        ld (TOOL),a
        ld a,1
        ld (SEL),a
        xor a
        ld (FAT),a
        jp inval
invert: ld a,(FLOAT)
        or a
        jr z,.go
        call dropfloat
        ld a,(SEL)              ; a float wholly off the canvas is gone: not "everything"
        or a
        jp z,refresh
.go:
        call saveundo
        ld hl,0                 ; the selection, or everything
        ld (RX0),hl
        ld (RY0),hl
        ld hl,256
        ld (RW),hl
        ld hl,384
        ld (RH),hl
        ld a,(SEL)
        or a
        jr z,.all
        ld hl,(SELX)
        ld (RX0),hl
        ld hl,(SELY)
        ld (RY0),hl
        ld hl,(SELW)
        srl h
        rr l
        ld (RW),hl
        ld hl,(SELH)
        ld (RH),hl
.all:
.row:   ld hl,(RY0)
        ld b,h
        ld c,l
        ld hl,(RX0)
        call maddr
        ld (BLK+2),hl
        ld (BLK+4),a
        ld (BLK+9),a            ; (kept for the way back)
        push hl
        push af
        ld a,1
        ld (BLK),a
        xor a
        ld (BLK+1),a
        ld hl,ROW0
        ld (BLK+7),hl
        ld (BLK+9),a
        ld hl,(RW)
        ld (BLK+5),hl
        ld (BLK+11),hl
        ld (BLK+13),hl
        ld hl,1
        ld (BLK+15),hl
        ld hl,BLK
        call K_BLIT
        ld hl,ROW0
        ld a,(RW)
        ld b,a                  ; (0 = 256)
.x:     ld a,(hl)
        cpl
        ld (hl),a
        inc hl
        djnz .x
        xor a
        ld (BLK),a
        ld a,1
        ld (BLK+1),a
        ld hl,ROW0
        ld (BLK+2),hl
        xor a
        ld (BLK+4),a
        pop af
        ld (BLK+9),a
        pop hl
        ld (BLK+7),hl
        ld hl,BLK
        call K_BLIT
        ld hl,(RY0)
        inc hl
        ld (RY0),hl
        ld hl,(RH)
        dec hl
        ld (RH),hl
        ld a,h
        or l
        jr nz,.row
        ld a,1
        ld (DIRTY),a
        call retitle
        jp refresh

; ---- FatBits ---------------------------------------------------------------------------------------------------------------
fatbits:ld a,(FAT)
        or a
        jr nz,.off
        ld a,(FLOAT)
        or a
        call nz,dropfloat
        xor a
        ld (SEL),a
        call layout
        ld hl,(VW)              ; about the middle of what is seen
        srl h
        rr l
        ld de,(SCX)
        add hl,de
        push hl
        ld hl,(VW)
        call div8
        srl h
        rr l
        ex de,hl
        pop hl
        or a
        sbc hl,de
        ld (FX0),hl
        ld hl,(VH)
        srl h
        rr l
        ld de,(SCY)
        add hl,de
        push hl
        ld hl,(VH)
        call div8
        srl h
        rr l
        ex de,hl
        pop hl
        or a
        sbc hl,de
        ld (FY0),hl
        call clampsc
        ld a,1
        jr .set
.off:   xor a
.set:   ld (FAT),a
        call menuflags
        jp inval

; the fat view: a box for each run of one colour, 8 x 8 a canvas dot
drawfat:ld hl,0
        ld (RY),hl
.row:   call K_PAINTING         ; B..C = the units being painted
        ld hl,(RY)
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,(VY)
        add hl,de               ; the row's top line
        srl h
        rr l                    ; in units
        ld a,l
        add a,4
        cp b
        jp c,.next              ; above what is painted
        jp z,.next
        ld a,c
        cp l
        jp c,.next
        jp z,.next
        ld hl,(FY0)
        ld de,(RY)
        add hl,de
        ld b,h
        ld c,l
        ld hl,(FX0)
        call maddr
        ld (BLK+2),hl
        ld (BLK+4),a
        ld a,1
        ld (BLK),a
        xor a
        ld (BLK+1),a
        ld hl,ROW1
        ld (BLK+7),hl
        ld (BLK+9),a
        ld hl,(VW)
        call div8
        inc hl
        srl h
        rr l                    ; bytes: dots / 2, rounded up (an odd view width)
        ld (BLK+5),hl
        ld (BLK+11),hl
        ld (BLK+13),hl
        ld hl,1
        ld (BLK+15),hl
        ld hl,BLK
        call K_BLIT
        xor a
        ld (FRUN),a             ; dot
.dot:   ld a,(FRUN)
        call nib
        ld c,a                  ; its colour
        ld a,(FRUN)
        ld b,a
.same:  inc b
        ld hl,(VW)
        call div8
        ld a,b
        cp l
        jr nc,.end
        push bc
        call nib
        pop bc
        cp c
        jr z,.same
.end:   push bc
        ld a,c
        call G_SETCOL
        pop bc
        ld a,(FRUN)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,(VX)
        add hl,de
        ld (GA),hl
        ld a,b
        ld hl,FRUN
        sub (hl)
        ld (hl),b
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld (GA+4),hl
        ld hl,(RY)
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,(VY)
        add hl,de
        ld (GA+2),hl
        ld hl,8
        ld (GA+6),hl
        call G_FILLN
        ld hl,(VW)
        call div8
        ld a,(FRUN)
        cp l
        jr c,.dot
.next:  ld hl,(RY)
        inc hl
        ld (RY),hl
        ld de,(VH)
        ex de,hl
        call div8
        ex de,hl
        or a
        sbc hl,de
        jp c,.row
        ret
FRUN:   db 0
; A = dot of ROW1: A = its colour
nib:    ld e,a
        srl e
        ld d,0
        ld hl,ROW1
        add hl,de
        rra
        ld a,(hl)
        jr c,.r
        rrca
        rrca
        rrca
        rrca
.r:     and 15
        ret

; the canvas dot under PT: HL = x, BC = y
fatdot: ld hl,(PTY)
        call div8
        ld de,(FY0)
        add hl,de
        ld b,h
        ld c,l
        ld hl,(PTX)
        call div8
        ld de,(FX0)
        add hl,de
        ret
FCX:    dw 0
FCY:    dw 0
FLX:    dw 0
FLY:    dw 0
fatstart:
        ld a,(TOOL)
        cp T_FILL
        jp z,fatfill
        cp T_PENCIL
        jr z,.ok
        cp T_ERASE
        ret nz
.ok:    call saveundo
        call retitle
        call mayview
        ret c
        call fatdot
        ld (FLX),hl
        ld (FLY),bc
        ld a,(INK)
        ld (OPCOL),a
        ld a,(TOOL)
        cp T_ERASE
        jr nz,.p
        ld a,(PAPER)
        ld (OPCOL),a
        jr .go
.p:     call dotc
        ld hl,INK
        cp (hl)
        jr nz,.go
        ld a,(PAPER)
        ld (OPCOL),a
.go:    call fatdot
        ld (FCX),hl
        ld (FCY),bc
        call fatput
        call mkdirty
        ld a,O_FAT
        ld (OP),a
        jp release
; the dots from FLX, FLY to the one under PT (steps of one)
fatmove:call inview
        ret nc
        call fatdot
        ld (FCX),hl
        ld (FCY),bc
.s:     ld hl,(FCX)
        ld de,(FLX)
        or a
        sbc hl,de
        jr nz,.x
        ld hl,(FCY)
        ld de,(FLY)
        or a
        sbc hl,de
        ret z
.x:     ld hl,(FCX)
        ld de,(FLX)
        call toward
        ld (FLX),hl
        ld hl,(FCY)
        ld de,(FLY)
        call toward
        ld (FLY),hl
.d:     ld hl,(FCX)
        push hl
        ld hl,(FCY)
        push hl
        ld hl,(FLX)
        ld (FCX),hl
        ld hl,(FLY)
        ld (FCY),hl
        call fatput
        pop hl
        ld (FCY),hl
        pop hl
        ld (FCX),hl
        jr .s
; HL = where to, DE = where from: HL = one step on
toward: call less
        ex de,hl                ; HL = from, DE = to
        jr c,.down
        or a
        sbc hl,de
        add hl,de
        ret z
        inc hl
        ret
.down:  dec hl
        ret
; canvas dot FCX, FCY set to OPCOL (with the mirrors), and shown if seen. Eraser: 4 x 4
fatput: ld a,(TOOL)
        cp T_ERASE
        jp nz,mirput
        ld b,4
        ld c,0
.ey:    push bc
        ld b,4
.ex:    push bc
        ld hl,(FCX)
        push hl
        ld hl,(FCY)
        push hl
        ld a,c
        ld e,a
        ld d,0
        ld hl,(FCY)
        add hl,de
        ld (FCY),hl
        ld a,4
        sub b
        ld e,a
        ld hl,(FCX)
        add hl,de
        ld (FCX),hl
        call mirput
        pop hl
        ld (FCY),hl
        pop hl
        ld (FCX),hl
        pop bc
        djnz .ex
        pop bc
        inc c
        djnz .ey
        ret
mirput: ld a,0
        ld (MM),a
.m:     ld a,(MM)
        rra
        jr nc,.nx
        ld a,(MIRX)
        or a
        jr z,.next
.nx:    ld a,(MM)
        and 2
        jr z,.ny
        ld a,(MIRY)
        or a
        jr z,.next
.ny:    ld hl,(FCX)
        ld a,(MM)
        rra
        jr nc,.x
        ld de,511
        ex de,hl
        or a
        sbc hl,de
.x:     ld (DOTX),hl
        ld hl,(FCY)
        ld a,(MM)
        and 2
        jr z,.y
        ld de,383
        ex de,hl
        or a
        sbc hl,de
.y:     ld (DOTY),hl
        call onedot
.next:  ld a,(MM)
        inc a
        ld (MM),a
        cp 4
        jr c,.m
        ret
DOTX:   dw 0
DOTY:   dw 0
onedot: ld hl,(DOTX)
        ld de,512
        or a
        sbc hl,de
        ret nc                  ; off the canvas (negative too)
        ld hl,(DOTY)
        ld de,384
        or a
        sbc hl,de
        ret nc
        ld hl,(DOTX)
        ld bc,(DOTY)
        push hl
        call maddr
        ld (BLK+2),hl
        ld (BLK+4),a
        push af
        push hl
        ld a,1
        ld (BLK),a
        xor a
        ld (BLK+1),a
        ld hl,ROW2
        ld (BLK+7),hl
        ld (BLK+9),a
        ld hl,1
        ld (BLK+5),hl
        ld (BLK+11),hl
        ld (BLK+13),hl
        ld (BLK+15),hl
        ld hl,BLK
        call K_BLIT
        pop hl
        ld (BLK+7),hl
        pop af
        ld (BLK+9),a
        pop hl                  ; x
        ld a,l
        rra
        ld a,(OPCOL)
        ld c,a
        ld a,(ROW2)
        jr c,.r
        and $0F
        ld b,a
        ld a,c
        add a,a
        add a,a
        add a,a
        add a,a
        or b
        jr .s
.r:     and $F0
        or c
.s:     ld (ROW2),a
        xor a
        ld (BLK),a
        ld (BLK+4),a
        ld a,1
        ld (BLK+1),a
        ld hl,ROW2
        ld (BLK+2),hl
        ld hl,BLK
        call K_BLIT
        call mkdirty
        ; the screen: if it is in the fat view
        ld hl,(DOTX)
        ld de,(FX0)
        or a
        sbc hl,de
        ret c
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,(VW)
        call less
        ret nc
        ld de,(VX)
        add hl,de
        push hl
        ld hl,(DOTY)
        ld de,(FY0)
        or a
        sbc hl,de
        jr c,.no
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,(VH)
        call less
        jr nc,.no
        ld de,(VY)
        add hl,de
        ld (GA+2),hl
        pop hl
        ld (GA),hl
        ld hl,8
        ld (GA+4),hl
        ld (GA+6),hl
        ld a,(OPCOL)
        call G_SETCOL
        jp G_FILLN
.no:    pop hl
        ret
; the bucket in FatBits: the 1:1 picture there, filled, and back
fatfill:call fatdot
        ld (FCX),hl
        ld (FCY),bc
        ld a,(PAT)
        or a
        jr nz,.do
        call dotc               ; (HL, BC: the dot)
        ld hl,INK
        cp (hl)
        ret z
.do:    call saveundo
        call retitle
        ld a,(PAT)
        or a
        call nz,setpattern
        ld hl,(FCX)             ; scroll so that the dot is seen 1:1
        ld de,(SCX)
        push de
        ld de,(SCY)
        push de
        ld de,-64
        add hl,de
        ld (SCX),hl
        ld hl,(FCY)
        add hl,de
        ld (SCY),hl
        call clampsc
        xor a
        ld (FAT),a
        call mayview
        jr c,.back
        call bbview
        call show
        ld hl,(FCX)
        ld de,(SCX)
        or a
        sbc hl,de
        ld (PTX),hl
        ld hl,(FCY)
        ld de,(SCY)
        or a
        sbc hl,de
        ld (PTY),hl
        call dofill
.back:  ld a,1
        ld (FAT),a
        pop hl
        ld (SCY),hl
        pop hl
        ld (SCX),hl
        jp refresh
; the bucket at PT, the view showing the master (no undo copy made here)
dofill: ld hl,(PTX)
        ld de,(PTY)
        call dotat
        ld c,a
        ld a,(PAT)
        or a
        jr nz,.pat
        ld a,(INK)
        ld hl,(PTX)
        ld de,(PTY)
        call K_VFLOOD
        jp fill.all
.pat:   ld a,c
        xor 1
        ld hl,(PTX)
        ld de,(PTY)
        call K_VFLOOD
        call patfix
        jp fill.all

; ---- the pattern editor ----------------------------------------------------------------------------------------------------
PEDS    equ 16                  ; a dot's size
drawpedit:
        ld hl,(VX)
        ld de,16
        add hl,de
        ld (PEX),hl
        ld hl,(VY)
        add hl,de
        ld (PEY),hl
        ld ixl,14
        ld hl,(PEX)
        ld de,-8
        add hl,de
        push hl
        ld hl,(PEY)
        add hl,de
        ex de,hl
        pop hl
        ld bc,8*PEDS+16
        ld a,8*PEDS+48
        call fillc
        xor a
        ld (PI),a
.r:     xor a
        ld (PJ),a
.c:     call pedrow
        ld c,a
        ld a,(PJ)
        ld b,a
        inc b
        ld a,c
.s:     rlca
        djnz .s
        ld ixl,15
        jr nc,.p
        ld ixl,0
.p:     call pedpos
        ld bc,PEDS-1
        ld a,PEDS-1
        call fillc
        ld a,(PJ)
        inc a
        ld (PJ),a
        cp 8
        jr c,.c
        ld a,(PI)
        inc a
        ld (PI),a
        cp 8
        jr c,.r
        ld hl,(PEX)             ; Done
        ld de,(PEY)
        push hl
        ld hl,8*PEDS+8
        add hl,de
        ex de,hl
        pop hl
        ld ixl,6
        push hl
        push de
        ld bc,8*PEDS
        ld a,24
        call fillc
        pop de
        pop hl
        ld (GA),hl
        ex de,hl
        ld de,4
        add hl,de
        srl h
        rr l
        ld (GA+2),hl
        ld hl,s_done
        ld (GA+4),hl
        ld a,s_done_-s_done
        ld (GA+6),a
        xor a
        call G_SETPAIR
        jp G_TEXT
PEX:    dw 0
PEY:    dw 0
PI:     db 0
PJ:     db 0
s_done: db "      Done"
s_done_:
; A = the edited pattern's row PI
pedrow: ld a,(PAT)
        add a,a
        add a,a
        add a,a
        ld e,a
        ld a,(PI)
        add a,e
        ld e,a
        ld d,0
        ld hl,PATS
        add hl,de
        ld a,(hl)
        ret
pedpos: ld a,(PJ)
        add a,a
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,(PEX)
        add hl,de
        push hl
        ld a,(PI)
        add a,a
        add a,a
        add a,a
        add a,a
        ld e,a
        ld hl,(PEY)
        add hl,de
        ex de,hl
        pop hl
        ret
pedclick:
        ld hl,(VX)
        ld de,16
        add hl,de
        ex de,hl
        ld hl,(PSX)
        or a
        sbc hl,de
        ret c
        ld a,h
        or a
        ret nz
        ld a,l
        cp 8*PEDS
        ret nc
        rrca
        rrca
        rrca
        rrca
        and 15
        ld (PJ),a
        ld hl,(VY)
        ld de,16
        add hl,de
        ex de,hl
        ld hl,(PSY)
        or a
        sbc hl,de
        ret c
        ld a,h
        or a
        ret nz
        ld a,l
        cp 8*PEDS
        jr nc,.done
        rrca
        rrca
        rrca
        rrca
        and 15
        ld (PI),a
        ld a,(PJ)
        ld b,a
        inc b
        ld a,1
.m:     rrca
        djnz .m                 ; bit 7 for dot 0
        ld c,a
        call pedrow
        xor c
        ld (hl),a
        call mkdirty
        jp inval
.done:  cp 8*PEDS+8
        ret c
        cp 8*PEDS+32
        ret nc
        xor a
        ld (PEDIT),a
        call retitle
        jp inval

; ---- colours ----------------------------------------------------------------------------------------------------------------
editcol:ld a,(INK)
        cp 4
        jr c,.no
        cp 15
        jr nc,.no
        ld e,a
        add a,a
        add a,e
        ld e,a
        ld d,0
        ld hl,PAL
        add hl,de
        ld de,HEX
        ld b,3
.h:     ld a,(hl)
        inc hl
        push af
        rrca
        rrca
        rrca
        rrca
        call hexd
        pop af
        call hexd
        djnz .h
        xor a
        ld (de),a
        ld a,5
        ld (MODE),a
        ld hl,colbox
        call K_DIALOG
        ret nc
        xor a
        ld (MODE),a
        ret
.no:    ld hl,s_fixed
        jp alert
hexd:   and 15
        cp 10
        sbc a,$69
        daa
        ld (de),a
        inc de
        ret
coldone:ld hl,HEX
        ld b,3
        ld de,QBUF
.b:     call hexv
        ret c
        add a,a
        add a,a
        add a,a
        add a,a
        ld c,a
        call hexv
        ret c
        or c
        ld (de),a
        inc de
        djnz .b
        ld a,(INK)
        ld e,a
        add a,a
        add a,e
        ld e,a
        ld d,0
        ld hl,PAL
        add hl,de
        ex de,hl
        ld hl,QBUF
        ld bc,3
        ldir
newpal: call applypal
        ld a,1
        ld (DIRTY),a
        call retitle
        jp inval
hexv:   ld a,(hl)
        inc hl
        sub "0"
        ret c
        cp 10
        ccf
        ret nc
        and $DF                 ; (letters: after the digits)
        sub "A"-"0"
        ret c
        add a,10
        cp 16
        ccf
        ret
stdcols:ld hl,stdpal
        ld de,PAL
        ld bc,48
        ldir
        jr newpal

; ---- keys and menus -----------------------------------------------------------------------------------------------------------
key:    ld (WINP),ix
        ld c,a
        call layout
        ld a,c
        cp KEY_DIALOG
        jp z,dialog
        cp KEY_DOC
        jp z,takedoc
        ld a,(MODE)
        or a
        ret nz
        ld a,(OP)               ; a key, a press or the close box while dragging: the drag ends first
        or a
        jr z,.k
        push bc
        call mayview
        call nc,finish
        xor a
        ld (OP),a
        pop bc
.k:     ld a,c
        cp KEY_CLOSE
        jp z,closing
        cp 2
        jp z,click
        ld a,c
        cp 3
        jp z,menukey
        cp "f"
        jp z,fatbits
        and $7F
        cp 16
        jr c,.ctl
        cp 20
        jp c,arrows
.ctl:   ld a,c
        cp 12
        jp z,clear
        cp "0"+128              ; the PC's Delete key (CAPS SHIFT + 0)
        jp z,clear
        cp KEY_CTRL+1
        jp z,selall
        cp KEY_CTRL+3
        jp z,copy
        cp KEY_CTRL+14
        jp z,wantnew
        cp KEY_CTRL+15
        jp z,wantopen
        cp KEY_CTRL+16
        jp z,wantprint
        cp KEY_CTRL+19
        jp z,dosave
        cp KEY_CTRL+22
        jp z,paste
        cp KEY_CTRL+24
        jp z,cut
        cp KEY_CTRL+26
        jp z,undo
        ret
menukey:call K_MENUSEL
        dec a
        add a,a
        ld e,a
        ld d,0
        ld hl,mtab
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        jp (hl)
mtab:   dw wantnew, wantopen, dosave, dosaveas, wantprint, undo, cut, copy, paste, clear, selall, invert
        dw fatbits, tmirx, tmiry, tfill, editcol, editpat, stdcols
tmirx:  ld hl,MIRX
        jr toggle
tmiry:  ld hl,MIRY
        jr toggle
tfill:  ld hl,FILLED
toggle: ld a,(hl)
        xor 1
        ld (hl),a
        jp menuflags
editpat:ld a,(PAT)
        or a
        jr nz,.n
        inc a
        ld (PAT),a
.n:     ld a,(FLOAT)
        or a
        call nz,dropfloat
        xor a
        ld (SEL),a
        ld (FAT),a
        inc a
        ld (PEDIT),a
        jp inval

; ticks and greyed items, from the state
menuflags:
        ld a,(FAT)
        add a,a
        ld (f_fat),a
        ld a,(MIRX)
        add a,a
        ld (f_mx),a
        ld a,(MIRY)
        add a,a
        ld (f_my),a
        ld a,(FILLED)
        add a,a
        ld (f_fill),a
        ld a,(UNDOK)
        xor 1
        ld (f_undo),a
        ret

; ---- the file, New, Open ----------------------------------------------------------------------------------------------------
wantnew:ld a,1
        jr want
wantopen:
        ld a,2
want:   ld (PEND),a
        ld a,(DIRTY)
        or a
        jr nz,ask
        jr goon
closing:ld a,(DIRTY)
        or a
        jr z,shut
        ld a,3
        ld (PEND),a
ask:    ld a,3
        ld (MODE),a
        ld hl,askbox
        call K_DIALOG
        ret nc
refused:xor a
        ld (MODE),a
        ld (PEND),a
        ret
; the question answered, or not needed: do what was asked
goon:   ld a,(PEND)
        ld c,a
        xor a
        ld (PEND),a
        ld (MODE),a
        ld a,c
        dec a
        jp z,newpic
        dec a
        jp z,openbox
        dec a
        jr z,shut
        dec a
        ret nz
        jp loaddoc              ; 4: the document
shut:   xor a
        ld (MODE),a
        call K_ASKCLOSE
        jp K_CLOSE
newpic: ld a,(FLOAT)
        or a
        call nz,dropfloat
        xor a
        ld (SEL),a
        call saveundo
        ld a,15
        call wholefill
        xor a
        ld (NAME),a
        ld (DIRTY),a
        ld hl,0
        ld (SCX),hl
        ld (SCY),hl
        call retitle
        jp inval
; ---- a document from another program (docs/PROGRAMS.md, "Files and documents") ----------------------------------------
; Taken at once, its name in capitals as the file box gives them. A newer one replaces one still waiting for the idle
; turn. None arrives while a box is up (the kernel holds K_RUNDOC): the test of PEND 4 is only a safeguard.
takedoc:ld hl,DOCN
        call K_DOCGET
        ret c
        ld hl,DOCN
.u:     ld a,(hl)
        or a
        jr z,.got
        cp "a"
        jr c,.n
        cp "z"+1
        jr nc,.n
        sub 32
        ld (hl),a
.n:     inc hl
        jr .u
.got:   ld a,(MODE)
        or a
        jr z,.wait
        ld a,(PEND)
        cp 4
        ret z
.wait:  ld a,1
        ld (DOCW),a
        ret
; idle, and a document waits: as Open
godoc:  xor a
        ld (DOCW),a
        ld a,4
        ld (PEND),a
        ld a,(DIRTY)
        or a
        jp z,goon
        call ask
        ld a,(MODE)
        or a
        ret nz
        inc a                   ; no box could be had: again next turn
        ld (DOCW),a
        ret
; DOCN loaded, as a name chosen in the file box
loaddoc:ld hl,DOCN
        ld de,FD_NAME
        ld bc,13
        ldir
        jp load
openbox:ld a,1
        ld (MODE),a
        ld a,0
        ld hl,s_ext
        ld de,NAME
        ld bc,0
        call K_FILEBOX
        jp c,refused
        ret
dosave: ld a,(NAME)
        or a
        jr z,dosaveas
        jp save
dosaveas:
        ld a,2
        ld (MODE),a
        ld de,NAME
        ld a,(de)
        or a
        jr nz,.n
        ld de,s_new
.n:     ld a,1
        ld hl,s_ext
        ld bc,NAME
        call K_FILEBOX
        jp c,refused
        ret
dialog: call K_DLGSEL
        ld c,a
        ld a,(MODE)
        cp 1
        jr z,.opened
        cp 2
        jr z,.saved
        cp 3
        jr z,.asked
        cp 4
        jp z,printans
        cp 7
        jp z,replans
        cp 5
        jr z,.col
        xor a                   ; an alert's OK
        ld (MODE),a
        jp inval
.col:   xor a
        ld (MODE),a
        ld a,c
        dec a                   ; OK is button 1
        ret nz
        jp coldone
.opened:xor a
        ld (MODE),a
        ld a,c
        dec a
        jp nz,inval
        jp load                 ; (NAME is taken from FD_NAME only when the file is a picture)
.saved: xor a
        ld (MODE),a
        ld a,c
        dec a
        jr nz,.nosave
        call fdname
        call save
        ld a,(FAILED)
        or a
        ret nz
        ld a,(PEND)             ; (a save that was asked for on the way somewhere)
        or a
        jp nz,goon
        ret
.nosave:xor a
        ld (PEND),a
        ret
.asked: xor a
        ld (MODE),a
        ld a,c                  ; 0 Don't save, 1 Cancel, 2 Save
        or a
        jp z,goon
        dec a
        jr z,.nosave
        ld a,(NAME)
        or a
        jr z,.as
        call save
        ld a,(FAILED)
        or a
        ret nz
        jp goon
.as:    jp dosaveas
; FD_NAME to NAME
fdname: ld hl,FD_NAME
        ld de,NAME
        ld bc,13
        ldir
        ret

; an alert with HL as its line
alert:  ld (al_line),hl
        ld a,6
        ld (MODE),a
        ld hl,alertbox
        call K_DIALOG
        ret nc
        xor a
        ld (MODE),a
        ret

retitle:ld hl,s_paint
        ld de,TITLE
        call cat
        ld a,(NAME)
        or a
        jr z,.n
        ld hl,s_dash
        call cat
        ld hl,NAME
        call cat
.n:     ld a,(DIRTY)
        or a
        jr z,.d
        ld hl,s_star
        call cat
.d:     xor a
        ld (de),a
        ld a,(DIRTY)
        ld ix,(WINP)
        call K_ASKCLOSE
        ld ix,(WINP)
        ld hl,TITLE
        jp K_TITLE
; copy the zero-ended HL to DE, DE left at the zero's place
cat:    ld a,(hl)
        ld (de),a
        or a
        ret z
        inc hl
        inc de
        jr cat

        INCLUDE "paintio.inc"

; ---- data --------------------------------------------------------------------------------------------------------------------
FD_RAM  equ $D800
FD_NAME equ $D800+1792+8
s_paint:db "Paint",0
s_dash: db " - ",0
s_star: db " *",0
s_new:  db "PICTURE.PNT",0
s_ext:  db "PNT",0
s_q1:   db "Save the changes to this picture?",0
s_q2:   db "They are lost if you don't.",0
s_dont: db "Don't save",0
s_canc: db "Cancel",0
s_save: db "Save",0
s_ok:   db "OK",0
s_nomem:db "Not enough memory.",0
s_big:  db "Too big to copy.",0
s_fixed:db "Black, white and the desk's colours stay.",0
s_coltx:db "The ink colour as RRGGBB (hex):",0
s_nofile:db "Cannot read that picture.",0
s_nowrite:db "Cannot write the file.",0
s_print:db "Print to a .PS file on the card",0
s_prn:  db "Print",0
s_repq: db "Replace the file on the card?",0
s_repl: db "Replace",0
s_letter:db "Letter",0
s_a4:   db "A4",0
askbox: dw 320
        db 2+128 : dw s_q1, s_q2
        db 3, 2, 1 : dw s_dont, s_canc, s_save
        db 0
        db 0
alertbox:
        dw 320
        db 1+128
al_line:dw 0
        db 1, 0, 0 : dw s_ok
        db 0
        db 0
colbox: dw 320
        db 1 : dw s_coltx
        db 2, 1, 0 : dw s_canc, s_ok
        db 0
        db 6 : dw HEX
repbox: dw 320
        db 2+128 : dw s_repq, QBUF
        db 2, 1, 0 : dw s_canc, s_repl
        db 0
        db 0
printbox:
        dw 320
        db 1 : dw s_print
        db 2, 1, 0 : dw s_canc, s_prn
        db 2
        db 1
pr_l:   db 1 : dw s_letter
        db 1
pr_a:   db 0 : dw s_a4
        db 0

menus:  db 3
        db 4,"File"
        db 5
        MACRO MI code, text
        db code,0 : db .e-.s
.s:     db text
.e:
        ENDM
        MI 1,"New   (Ctrl N)"
        MI 2,"Open...   (Ctrl O)"
        MI 3,"Save   (Ctrl S)"
        MI 4,"Save As..."
        MI 5,"Print...   (Ctrl P)"
        db 4,"Edit"
        db 7
f_undo  equ $+1
        MI 6,"Undo   (Ctrl Z)"
        MI 7,"Cut   (Ctrl X)"
        MI 8,"Copy   (Ctrl C)"
        MI 9,"Paste   (Ctrl V)"
        MI 10,"Clear   (Delete)"
        MI 11,"Select All   (Ctrl A)"
        MI 12,"Invert"
        db 7,"Options"
        db 7
f_fat   equ $+1
        MI 13,"FatBits   (F)"
f_mx    equ $+1
        MI 14,"Mirror left-right"
f_my    equ $+1
        MI 15,"Mirror top-bottom"
f_fill  equ $+1
        MI 16,"Filled shapes"
        MI 17,"Edit colour..."
        MI 18,"Edit pattern..."
        MI 19,"Standard colours"

stdpal: db 0,0,0, 80,124,178, 34,72,130, 104,150,200, 248,244,230, 30,72,160, 220,232,255, 80,80,90
        db 30,80,190, 170,48,32, 20,115,70, 125,45,155, 235,130,30, 245,205,50, 170,170,180, 255,255,255
stdpats:db $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        db $AA,$55,$AA,$55,$AA,$55,$AA,$55
        db $88,$22,$88,$22,$88,$22,$88,$22
        db $80,$00,$08,$00,$80,$00,$08,$00
        db $EE,$BB,$EE,$BB,$EE,$BB,$EE,$BB
        db $FF,$00,$00,$00,$FF,$00,$00,$00
        db $88,$88,$88,$88,$88,$88,$88,$88
        db $88,$44,$22,$11,$88,$44,$22,$11
        db $11,$22,$44,$88,$11,$22,$44,$88
        db $FF,$80,$80,$80,$80,$80,$80,$80
        db $FF,$80,$80,$80,$FF,$08,$08,$08
        db $81,$42,$24,$18,$18,$24,$42,$81
        db $00,$22,$00,$00,$00,$22,$00,$00
        db $F8,$74,$22,$47,$8F,$17,$22,$71
        db $F0,$F0,$F0,$F0,$0F,$0F,$0F,$0F
        db $80,$80,$41,$3E,$08,$08,$14,$E3

; the brushes: how many boxes, then dx, dy (from the pointer), w, h
shapes: dw sh0, sh1, sh2, sh3, sh4, sh5, sh6, sh7
sh0:    db 1, -2,-2,4,4
sh1:    db 1, -4,-4,8,8
sh2:    db 1, -8,-8,16,16
sh3:    db 3, -2,-4,4,8, -4,-2,8,4, -3,-3,6,6
sh4:    db 1, -8,-1,16,2
sh5:    db 1, -1,-8,2,16
sh6:    db 4, -4,-4,2,2, -2,-2,2,2, 0,0,2,2, 2,2,2,2
sh7:    db 4, 2,-4,2,2, 0,-2,2,2, -2,0,2,2, -4,2,2,2

        INCLUDE "painticons.inc"
        ASSERT $ <= $C000
        DISPLAY "paint: code to ", /H, $
        SAVEBIN OUT,$8000,$4000
