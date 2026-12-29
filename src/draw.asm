; The drawing layer (docs/DRAWING.md). Logical coordinates: x 0-511, y 0-191; a y unit is two lines of SCLD 2 mode 5.
; The chip draws: every command is sent with all sixteen parameter bytes (PB), so none is left over from another call.

GA      equ $E000               ; words x, y, w, h, tx, ty
CX0     equ $E010               ; the clip, in pixels and lines, right and bottom excluded
CY0     equ $E012
CX1     equ $E014
CY1     equ $E016
RX      equ $E020               ; a destination box in pixels and lines
RY      equ $E022
RW      equ $E024
RH      equ $E026
DX      equ $E028               ; what clipping took off its left and top
DY      equ $E02A
SX      equ $E02C               ; its source
SY      equ $E02E
PB      equ $E030               ; the chip's parameters 0-15
PBX     equ PB
PBY     equ PB+2
PBW     equ PB+4
PBH     equ PB+6
PBTX    equ PB+8
PBTY    equ PB+10
PBKEY   equ PB+12
PBFROM  equ PB+14
PBOPT   equ PB+15
PAIRN    equ $E040
TXTCMD  equ $E041               ; 5 = plain copy (normal), 6 = keyed (the timing page)
CMDB    equ $E042
OLD14   equ $E043
PEN     equ $E048
TY      equ $E04A
TPTR    equ $E04C
TCNT    equ $E04E
INSIDE  equ $E04F               ; 1 = the text line is wholly inside the clip, top and bottom
RSH     equ $E050
RCNT    equ $E051
RLINE   equ $E052
RXB     equ $E054
RBASE   equ $E055
RG      equ $E056
; by slot n = glyph * 2 + shift, a page each:
TSXL    equ $E800               ; its source x, low and high
TSXH    equ $E900
TSY     equ $EA00               ; its source line, without the pair's
TW      equ $EB00               ; the width to copy (even)
TADV    equ $EC00               ; the pen's advance
PAIRY   equ $E058               ; pair x 64
LUT     equ $E500               ; 4 bytes: the two-pixel bytes of the pair

PICC    equ 24                  ; picture 1's first video bank
DESKY   equ 256
ICONY   equ 272

G_INIT: REG $41,5
        REG $42,0
        ld a,$43
        out (SELECT),a
        ld hl,palette
        ld bc,48*256+DATA
        otir
        REG $47,0
        REG $46,0
        REG $53,0
        ld a,5
        ld (TXTCMD),a
        call G_NOCLIP
        xor a
        ld (PAIRN),a
        call G_SETCOL
        call mkslots
        call atlas
        call mkdesk
        call mkicons
        ld a,15                 ; a white screen
        call G_SETCOL
        ld hl,0
        ld (RX),hl
        ld (RY),hl
        ld hl,512
        ld (RW),hl
        ld hl,384
        ld (RH),hl
        call box
        xor a
        jp G_SETCOL

G_SYNC: ld a,$52
        out (SELECT),a
.w:     in a,(DATA)
        rla
        jr c,.w
        ret

; A = colour: window 0's ink, which the box command draws with
G_SETCOL:
        push af
        REG $53,0
        REG $54,6
        ld a,$55
        out (SELECT),a
        pop af
        out (DATA),a
        ret

G_SETPAIR:
        ld (PAIRN),a
        ret

G_NOCLIP:
        ld hl,0
        ld (CX0),hl
        ld (CY0),hl
        ld hl,512
        ld (CX1),hl
        ld hl,384
        ld (CY1),hl
        ret

G_SETCLIP:
        call G_NOCLIP
        call galog
        call clip               ; against the whole screen
        jr nc,.ok
        ld hl,0
        ld (CX0),hl
        ld (CY0),hl
        ld (CX1),hl
        ld (CY1),hl
        ret
.ok:    ld hl,(RX)
        ld (CX0),hl
        ld de,(RW)
        add hl,de
        ld (CX1),hl
        ld hl,(RY)
        ld (CY0),hl
        ld de,(RH)
        add hl,de
        ld (CY1),hl
        ret

; R = GA x, 2y, w, 2h
galog:  ld hl,(GA)
        ld (RX),hl
        ld hl,(GA+2)
        add hl,hl
        ld (RY),hl
        ld hl,(GA+4)
        ld (RW),hl
        ld hl,(GA+6)
        add hl,hl
        ld (RH),hl
        ret

; carry = HL < DE, signed. Keeps HL, DE.
less:   push hl
        or a
        sbc hl,de
        ld a,h
        jp po,.nv
        xor $80
.nv:    rla
        pop hl
        ret
smax:   call less
        ret nc
        ex de,hl
        ret
smin:   call less
        ret c
        ex de,hl
        ret

; R cut to the clip; DX, DY = what came off the left and top. Carry = nothing left.
clip:   ld ix,RX
        ld iy,CX0
        call axis
        ret c
        ld (DX),bc
        ld ix,RY
        ld iy,CY0
        call axis
        ret c
        ld (DY),bc
        ret
; IX -> start, size at +4; IY -> clip start, end at +4. BC = cut off the start.
axis:   ld l,(ix+0)
        ld h,(ix+1)
        ld e,(ix+4)
        ld d,(ix+5)
        add hl,de               ; end
        ld e,(iy+4)
        ld d,(iy+5)
        call smin
        push hl                 ; the end
        ld l,(ix+0)
        ld h,(ix+1)
        ld e,(iy+0)
        ld d,(iy+1)
        call smax               ; the start
        pop de                  ; the end
        call less
        jr nc,.none             ; start >= end
        push hl
        ex de,hl
        or a
        sbc hl,de               ; the size
        ld (ix+4),l
        ld (ix+5),h
        pop hl
        ld e,(ix+0)
        ld d,(ix+1)
        ld (ix+0),l
        ld (ix+1),h
        or a
        sbc hl,de
        ld b,h
        ld c,l
        or a
        ret
.none:  scf
        ret

; the parameters to the chip, then command A
send:   ld (CMDB),a
        REG $50,0
        ld a,$51
        out (SELECT),a
        ld hl,PB
        ld bc,16*256+DATA
        otir
        ld a,$52
        out (SELECT),a
        ld a,(CMDB)
        out (DATA),a
        ret

; parameters 12-15: A = key, E = copy from
tail:   ld (PBKEY),a
        xor a
        ld (PBKEY+1),a
        ld (PBOPT),a
        ld a,e
        ld (PBFROM),a
        ret

; fill R with the window's ink
box:    call clip
        ret c
        ld hl,RX
        ld de,PBX
        ld bc,8
        ldir
        xor a
        ld e,a
        call tail
        ld a,4
        jp send

G_FILL: call galog
        jp box
G_FILLN:ld hl,GA
        ld de,RX
        ld bc,8
        ldir
        jp box

; HL = x, DE = y, BC = w: line 2y
G_HLINE:ld (RX),hl
        ex de,hl
        add hl,hl
        ld (RY),hl
        ld (RW),bc
        ld hl,1
        ld (RH),hl
        jp box

G_FRAME:ld hl,(GA+4)            ; nothing for an empty box
        ld de,1
        call less
        ret c
        ld hl,(GA+6)
        call less
        ret c
        call galog              ; top
        ld hl,1
        ld (RH),hl
        call box
        call galog              ; bottom
        ld hl,(RY)
        ld de,(RH)
        add hl,de
        dec hl
        ld (RY),hl
        ld hl,1
        ld (RH),hl
        call box
        call galog              ; left
        ld hl,1
        ld (RW),hl
        call box
        call galog              ; right
        ld hl,(RX)
        ld de,(RW)
        add hl,de
        dec hl
        ld (RX),hl
        ld hl,1
        ld (RW),hl
        jp box

; copy (SX, SY) to the box R, clipped there. CMDB and parameters 12-15 are set.
blit:   call clip
        ret c
        ld hl,(SX)
        ld de,(DX)
        add hl,de
        ld (PBX),hl
        ld hl,(SY)
        ld de,(DY)
        add hl,de
        ld (PBY),hl
        ld hl,(RW)
        ld (PBW),hl
        ld hl,(RH)
        ld (PBH),hl
        ld hl,(RX)
        ld (PBTX),hl
        ld hl,(RY)
        ld (PBTY),hl
        ld a,(CMDB)
        jp send

G_COPY: ld hl,(GA)
        ld (SX),hl
        ld hl,(GA+2)
        add hl,hl
        ld (SY),hl
        ld hl,(GA+8)
        ld (RX),hl
        ld hl,(GA+10)
        add hl,hl
        ld (RY),hl
        ld hl,(GA+4)
        ld (RW),hl
        ld hl,(GA+6)
        add hl,hl
        ld (RH),hl
        xor a
        ld e,a
        call tail
        ld a,5
        ld (CMDB),a
        jp blit

G_DESK: call galog
        call clip
        ret c
        ld hl,(RX)
        ld (PBX),hl
        ld (PBTX),hl
        ld hl,(RW)
        ld (PBW),hl
        xor a
        ld e,$81
        call tail
.band:  ld a,(RY)
        and 15
        ld l,a
        ld h,DESKY/256
        ld (PBY),hl
        ld b,a
        ld a,16
        sub b                   ; lines to the tile's end
        ld l,a
        ld h,0
        ld de,(RH)
        call smin
        ld (PBH),hl
        push hl
        ld de,(RY)
        ld (PBTY),de
        ld a,5
        call send
        pop de
        ld hl,(RY)
        add hl,de
        ld (RY),hl
        ld hl,(RH)
        or a
        sbc hl,de
        ld (RH),hl
        ld a,h
        or l
        jr nz,.band
        ret

; A = icon
G_ICON: ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld (SX),hl
        ld hl,ICONY
        ld (SY),hl
        ld hl,(GA)
        ld (RX),hl
        ld hl,(GA+2)
        add hl,hl
        ld (RY),hl
        ld hl,32
        ld (RW),hl
        ld (RH),hl
        ld a,1                  ; the key colour
        ld e,$81
        call tail
        ld a,6
        ld (CMDB),a
        jp blit

; ---- text ------------------------------------------------------------------------------------------------------
; A = a code: A = the glyph (0-95)
glyph:  cp 32
        jr c,.sp
        cp 127
        jr c,.ok
.sp:    ld a,32
.ok:    sub 32
        ret

G_TEXTW:ld de,(GA+4)
        ld a,(GA+6)
        ld b,a
        ld hl,0
        or a
        ret z
.c:     ld a,(de)
        inc de
        call glyph
        push de
        ld e,a
        ld d,0
        push hl
        ld hl,font
        add hl,de
        ld e,(hl)
        pop hl
        add hl,de
        pop de
        djnz .c
        ret

; the text's start, from GA
tsetup: ld hl,(GA)
        ld (PEN),hl
        ld hl,(GA+2)
        add hl,hl
        ld (TY),hl
        ld hl,(GA+4)
        ld (TPTR),hl
        ld a,(GA+6)
        ld (TCNT),a
        ret

; the next character: carry = none; else A = glyph, E = its advance
tnext:  ld a,(TCNT)
        or a
        scf
        ret z
        dec a
        ld (TCNT),a
        ld hl,(TPTR)
        ld a,(hl)
        inc hl
        ld (TPTR),hl
        call glyph
        ld e,a
        ld d,0
        ld hl,font
        add hl,de
        ld d,(hl)
        ld a,e
        ld e,d
        or a
        ret

pairink:db 0,15, 15,8, 5,6, 0,4 ; ink, paper

G_TEXT: call tsetup
        ld a,(PAIRN)
        add a,a
        ld e,a
        ld d,0
        ld hl,pairink+1
        add hl,de
        ld a,(hl)               ; the paper: the key of a keyed copy
        ld e,$81
        call tail
        ld a,(TXTCMD)
        ld (CMDB),a
        ld a,(PAIRN)
        rrca
        rrca
        ld (PAIRY),a
        ; is the whole string inside the clip? then no letter needs looking at
        ld hl,(TY)
        ld de,(CY0)
        call less
        jr c,.clipped
        ld de,16
        add hl,de
        ex de,hl
        ld hl,(CY1)
        call less               ; CY1 < TY+16
        jr c,.clipped
        ld hl,(PEN)
        ld a,l
        and $FE
        ld l,a
        ld de,(CX0)
        call less
        jr c,.clipped
        call G_TEXTW
        ld de,(PEN)
        add hl,de
        inc hl                  ; a letter's width is rounded up to even
        ex de,hl
        ld hl,(CX1)
        call less
        jr nc,fast
.clipped:
.next:  call tnext
        jr c,textend
        ld d,a                  ; D = glyph, E = advance
        ld a,(PEN)
        and 1
        ld c,a
        ld a,d
        add a,a
        or c
        ld l,a                  ; L = the slot
        ld h,TSXL/256
        ld a,(hl)
        ld (SX),a
        inc h
        ld a,(hl)
        ld (SX+1),a
        inc h
        ld a,(PAIRY)
        add a,(hl)
        ld (SY),a
        xor a
        ld (SY+1),a
        inc h
        ld a,(hl)
        ld (RW),a
        xor a
        ld (RW+1),a
        ld hl,(PEN)
        ld a,l
        and $FE
        ld l,a
        ld (RX),hl
        ld hl,(PEN)
        ld d,0
        add hl,de
        ld (PEN),hl
        ld hl,(TY)
        ld (RY),hl
        ld hl,16
        ld (RH),hl
        call blit
        jp .next
textend:ld hl,(PEN)
        ret

; the fast way: what does not change is sent once, then six source and size bytes, x and the command for each letter.
; DE = the string, B = letters, IX = the pen, C = the pair's line
fast:   ld a,(TCNT)
        or a
        jr z,textend
        ld hl,16
        ld (PBH),hl
        ld hl,(TY)
        ld (PBTY),hl
        REG $50,0
        ld a,$51
        out (SELECT),a
        ld hl,PB
        ld bc,16*256+DATA
        otir
        ld a,(TCNT)
        ld b,a
        ld de,(TPTR)
        ld ix,(PEN)
        ld a,(PAIRY)
        ld c,a
.g:     ld a,(de)
        inc de
        sub 32
        cp 95
        jr c,.ok
        xor a                   ; a code with no letter: a space
.ok:    add a,a
        ld l,a
        ld a,ixl
        and 1
        or l
        ld l,a                  ; the slot
        ld h,TSXL/256
        ld a,$50
        out (SELECT),a
        xor a
        out (DATA),a
        ld a,$51
        out (SELECT),a
        ld a,(hl)
        out (DATA),a            ; source x
        inc h
        ld a,(hl)
        out (DATA),a
        inc h
        ld a,(hl)
        add a,c
        out (DATA),a            ; source line
        xor a
        out (DATA),a
        inc h
        ld a,(hl)
        out (DATA),a            ; width
        xor a
        out (DATA),a
        ld a,$50
        out (SELECT),a
        ld a,8
        out (DATA),a
        ld a,$51
        out (SELECT),a
        ld a,ixl
        and $FE
        out (DATA),a            ; to x
        ld a,ixh
        out (DATA),a
        ld a,$52
        out (SELECT),a
        ld a,(CMDB)
        out (DATA),a
        inc h
        ld a,(hl)               ; the advance
        add a,ixl
        ld ixl,a
        jr nc,.nc
        inc ixh
.nc:    djnz .g
        ld (PEN),ix
        jp textend

; ---- glyphs written by the processor (the atlas, and the timing page) ------------------------------------------
; A = pair: its four two-pixel bytes
mklut:  add a,a
        ld e,a
        ld d,0
        ld hl,pairink
        add hl,de
        ld d,(hl)               ; ink
        inc hl
        ld e,(hl)               ; paper
        ld hl,LUT
        ld a,e
        call .pp
        ld a,e
        ld b,d
        call .pb
        ld a,d
        ld b,e
        call .pb
        ld a,d
.pp:    ld b,a
.pb:    add a,a
        add a,a
        add a,a
        add a,a
        or b
        ld (hl),a
        inc hl
        ret

; glyph RG, shift RSH, 10 x 16 pixels at line RLINE, byte RXB of the picture whose first bank is RBASE, through slot 4.
; The chip must be idle, and slot 4's bank is $E0.
render: ld hl,(RLINE)
        ld a,l
        and 31
        or $80
        ld b,a
        ld a,(RXB)
        ld c,a                  ; BC = the address
        add hl,hl
        add hl,hl
        add hl,hl               ; H = line / 32
        ld a,(RBASE)
        add a,h
        ld e,a
        ld a,$48
        out (SELECT),a
        ld a,e
        out (DATA),a
        ld a,(RG)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,font+96
        add hl,de
        push hl
        pop ix
        ld a,16
        ld (RCNT),a
.row:   ld h,(ix+0)
        inc ix
        ld l,0
        ld a,(RSH)
        or a
        jr z,.ns
        srl h
        rr l
.ns:    push bc
        ld d,LUT/256
        DUP 5
        xor a
        add hl,hl
        rla
        add hl,hl
        rla
        ld e,a
        ld a,(de)
        ld (bc),a
        inc c
        EDUP
        pop bc
        inc b
        ld hl,RCNT
        dec (hl)
        jr nz,.row
        ret

; video memory in slot 4, and back
vopen:  call G_SYNC
        ld a,$14
        out (SELECT),a
        in a,(DATA)
        ld (OLD14),a
        REG $14,$E0
        ret
vclose: REG $48,0
        ld a,$14
        out (SELECT),a
        ld a,(OLD14)
        out (DATA),a
        ret

mkslots:ld l,0                  ; the slot
        ld de,0                 ; x
        ld c,0                  ; line
.n:     ld h,TSXL/256
        ld (hl),e
        inc h
        ld (hl),d
        inc h
        ld (hl),c
        push de
        ld a,l
        srl a                   ; the glyph
        ld e,a
        ld d,0
        push hl
        ld hl,font
        add hl,de
        ld a,(hl)               ; its advance
        pop hl
        ld h,TADV/256
        ld (hl),a
        ld b,a
        ld a,l
        and 1                   ; the shift
        add a,b
        inc a
        and $FE
        ld h,TW/256
        ld (hl),a
        pop de
        ld a,e
        add a,10
        ld e,a
        jr nc,.nc
        inc d
.nc:    ld a,d                  ; past 500 (x = 510): the next row
        cp 510/256
        jr nz,.on
        ld a,e
        cp 510&255
        jr nz,.on
        ld de,0
        ld a,c
        add a,16
        ld c,a
.on:    inc l
        ld a,l
        cp 192
        jr c,.n
        ret

atlas:  call vopen
        ld a,PICC
        ld (RBASE),a
        xor a
.pair:  push af
        push af
        call mklut
        pop af
        rrca
        rrca
        ld (TCNT),a             ; the pair's first line
        xor a
.slot:  push af
        ld c,a
        and 1
        ld (RSH),a
        ld a,c
        srl a
        ld (RG),a
        ld l,c
        ld h,TSXL/256
        ld e,(hl)
        inc h
        ld d,(hl)
        srl d
        rr e
        ld a,e
        ld (RXB),a
        inc h
        ld a,(TCNT)
        add a,(hl)
        ld (RLINE),a
        xor a
        ld (RLINE+1),a
        call render
        pop af
        inc a
        cp 192
        jr c,.slot
        pop af
        inc a
        cp 4
        jr c,.pair
        jp vclose

; lines 256-271 of picture 1: the desk
mkdesk: call vopen
        REG $48,PICC+DESKY/32
        ld hl,$8000
        ld c,0
.line:  ld de,$2333             ; even lines: dark at x = 0 mod 4
        bit 0,c
        jr z,.ev
        ld de,$3323
.ev:    ld b,128
.p:     ld (hl),d
        inc hl
        ld (hl),e
        inc hl
        djnz .p
        inc c
        ld a,c
        cp 16
        jr c,.line
        jp vclose

iconink:db 9,10,10,11,9

; lines 272-303: the icons, 32 x 32, colour 1 where they are clear
mkicons:call vopen
        ld iy,icons
        xor a                   ; icon
.icon:  ld (RG),a
        ld e,a
        ld d,0
        ld hl,iconink
        add hl,de
        ld a,(hl)
        ld (RSH),a              ; its ink
        ld hl,ICONY
        ld (RLINE),hl
        ld a,32
        ld (RCNT),a
.row:   ld hl,(RLINE)
        ld a,l
        and 31
        or $80
        ld d,a
        ld a,(RG)
        add a,a
        add a,a
        add a,a
        add a,a                 ; 16 bytes an icon
        ld e,a
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,$48
        out (SELECT),a
        ld a,h
        add a,PICC
        out (DATA),a
        ld b,4
.byte:  push bc
        ld c,(iy+0)
        inc iy
        ld b,4
.two:   call .px
        add a,a
        add a,a
        add a,a
        add a,a
        ld l,a
        call .px
        or l
        ld (de),a
        inc de
        djnz .two
        pop bc
        djnz .byte
        ld hl,(RLINE)
        inc hl
        ld (RLINE),hl
        ld hl,RCNT
        dec (hl)
        jr nz,.row
        ld a,(RG)
        inc a
        cp 5
        jr c,.icon
        jp vclose
.px:    sla c
        ld a,1
        ret nc
        ld a,(RSH)
        ret

; the timing page's third way: GA's string drawn by the processor. vopen first.
cputext:call tsetup
        ld a,(PAIRN)
        call mklut
        xor a
        ld (RBASE),a
.next:  call tnext
        ret c
        ld (RG),a
        push de
        ld hl,(PEN)
        ld a,l
        and 1
        ld (RSH),a
        srl h
        rr l
        ld a,l
        ld (RXB),a
        ld hl,(TY)
        ld (RLINE),hl
        call render
        pop de
        ld hl,(PEN)
        ld d,0
        add hl,de
        ld (PEN),hl
        jr .next

palette:db 0,0,0, 80,124,178, 34,72,130, 104,150,200, 248,244,230, 30,72,160, 220,232,255, 80,80,90
        db 30,80,190, 170,48,32, 20,115,70, 125,45,155, 235,130,30, 245,205,50, 170,170,180, 255,255,255

font:   INCBIN "build/font.bin"
icons:  INCBIN "build/icons.bin"
