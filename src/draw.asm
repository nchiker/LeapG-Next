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
CMDB    equ $E042
OLD14   equ $E043
PEN     equ $E048
TY      equ $E04A
TPTR    equ $E04C
TCNT    equ $E04E
RSH     equ $E050
RCNT    equ $E051
RLINE   equ $E052
RXB     equ $E054
RBASE   equ $E055
RG      equ $E056
RECS    equ $E800               ; by slot n = glyph * 2 + shift, 8 bytes: source x (2), source line without the pair's, the pen's
                                ; advance, the width to copy (even), the glyph's last inked row, 2 spare
PAIRY   equ $E058               ; pair x 64
CLEAR   equ $E059               ; 1 = G_TEXTC
LIM     equ $E05A               ; word: the pen below this = the whole letter is left of the clip's right edge
ADVT    equ $EF00               ; by code: its advance
VIN     equ $E05C               ; 1 = the line is wholly inside the clip, top and bottom
CURCOL  equ $E05E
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
        ld (CURCOL),a           ; (G_FTEXT fills with its own and puts this back)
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

; G_TEXT paints each glyph with its paper. G_TEXTC is for a line the caller has just filled with the pair's paper: it
; draws nothing for a space and copies only the rows from 1 to the glyph's last inked one.
G_TEXT: xor a
        jr tgo
G_TEXTC:ld a,1
tgo:    ld (CLEAR),a
        call tsetup
        ld a,(PAIRN)
        add a,a
        ld e,a
        ld d,0
        ld hl,pairink+1
        add hl,de
        ld a,(hl)               ; the paper: the key, should a keyed copy be wanted
        ld e,$81
        call tail
        ld a,5
        ld (CMDB),a
        ld a,(PAIRN)
        rrca
        rrca
        ld (PAIRY),a
        ld hl,(CX1)
        ld de,-9
        add hl,de
        ld (LIM),hl
        xor a
        ld (VIN),a
        ld hl,(TY)
        ld de,(CY0)
        call less
        jr c,.loop
        ld de,16
        add hl,de
        ex de,hl
        ld hl,(CY1)
        call less               ; CY1 < TY+16
        jr c,.loop
        ld a,1
        ld (VIN),a
.loop:  ld a,(TCNT)
        or a
        jp z,textend
        ld a,(VIN)
        or a
        jr z,.edge
        ld hl,(PEN)             ; a letter wholly inside the sides: the fast way, until one is not
        ld a,l
        and $FE
        ld l,a
        ld de,(CX0)
        call less
        jr c,.edge
        ld hl,(PEN)
        ld de,(LIM)
        call less
        jp c,fast
.edge:  ld hl,(PEN)             ; letters that cannot be seen only move the pen, in a tight loop
        ld de,(CX0)
        or a
        sbc hl,de
        ld de,9
        add hl,de               ; pen + 9 - CX0: negative = wholly left of the clip
        bit 7,h
        jr z,.notleft
        call advopen
.left:  call advance
        dec iyl
        jr z,.leftend
        bit 7,h
        jr nz,.left
.leftend:
        ld bc,(CX0)             ; not DE: that is the string
        add hl,bc
        ld bc,-9
        add hl,bc
        call advclose
        jp .loop
.notleft:
        ld hl,(PEN)
        ld a,l
        and $FE
        ld l,a
        ld de,(CX1)
        call less
        jr c,.seen
        call advopen            ; wholly right of it, and so is all that follows
        ld hl,(PEN)
.right: call advance
        dec iyl
        jr nz,.right
        call advclose
        jp textend
.seen:  call tnext              ; one letter the careful way
        ld d,a                  ; D = glyph, E = advance
        ld hl,(PEN)
        push hl
        ld a,l
        and 1
        ld c,a
        ld a,d
        add a,a
        or c
        ld l,a                  ; the slot
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        add a,RECS/256
        ld h,a
        ld a,(hl)
        ld (SX),a
        inc hl
        ld a,(hl)
        ld (SX+1),a
        inc hl
        ld a,(PAIRY)
        add a,(hl)
        ld (SY),a
        xor a
        ld (SY+1),a
        inc hl
        inc hl
        ld a,(hl)
        ld (RW),a
        xor a
        ld (RW+1),a
        pop hl                  ; the pen
        ld d,0
        push hl
        add hl,de
        ld (PEN),hl
        pop hl
        ld a,l
        and $FE
        ld l,a
        ld (RX),hl
        ld hl,(TY)
        ld (RY),hl
        ld hl,16
        ld (RH),hl
        call blit
        jp .loop
textend:ld hl,(PEN)
        ret

; DE = the string, IYL = letters left, B = the advance table's page; advclose takes HL as the new pen
advopen:ld de,(TPTR)
        ld a,(TCNT)
        ld iyl,a
        ld b,ADVT/256
        ret
advance:ld a,(de)
        inc de
        ld c,a
        ld a,(bc)
        add a,l
        ld l,a
        ret nc
        inc h
        ret
advclose:
        ld (PEN),hl
        ld (TPTR),de
        ld a,iyl
        ld (TCNT),a
        ret

; The fast way. What does not change is sent once; then for each letter ten bytes and the command. The first of them waits
; for the chip, so the letter before is being drawn while the next one is looked up.
; DE = the string, IX = the pen, IYL = letters, IYH = the pair's line, C = the data port
        MACRO FASTLOOP clear
.g:     ld hl,LIM               ; would the letter cross the right edge?
        ld a,ixl
        sub (hl)
        inc hl
        ld a,ixh
        sbc a,(hl)
        jp nc,fastout
        ld a,(de)
        sub 32
        IF clear
        jp z,.space
        cp 95
        jp nc,.space
        ELSE
        cp 95
        jr c,.ok
        xor a                   ; a code with no letter: a space
.ok:
        ENDIF
        inc de
        add a,a
        ld l,a
        ld a,ixl
        and 1
        or l
        ld l,a                  ; the slot
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        add a,RECS/256
        ld h,a                  ; HL = its record
        ld a,$50
        out (SELECT),a
        xor a
        out (c),a               ; index 0
        ld a,$51
        out (SELECT),a
        outi                    ; source x
        outi
        ld a,(hl)
        add a,iyh
        out (c),a               ; source line
        inc hl
        ld a,(hl)
        ex af,af'               ; A' = the advance
        inc hl
        xor a
        out (c),a
        outi                    ; width
        out (c),a
        IF clear
        outi                    ; height: rows 1 to the last inked one
        ELSE
        ld a,16
        out (c),a
        xor a
        ENDIF
        out (c),a
        ld a,ixl
        and $FE
        out (c),a               ; to x
        ld a,ixh
        out (c),a
        ld a,$52
        out (SELECT),a
        ld a,5
        out (c),a
        ex af,af'
.adv:   add a,ixl
        ld ixl,a
        jr nc,.nc
        inc ixh
.nc:    dec iyl
        jp nz,.g
        jp fastout
        IF clear
.space: inc de
        ld a,(RECS+3)           ; the space's advance
        jr .adv
        ENDIF
        ENDM

fast:   ld a,(CLEAR)
        ld hl,(TY)
        ld de,16
        add a,l                 ; TY is even: clear text starts at its row 1
        ld l,a
        ld (PBTY),hl
        ld (PBH),de
        REG $50,0
        ld a,$51
        out (SELECT),a
        ld hl,PB
        ld bc,16*256+DATA
        otir
        ld a,(TCNT)
        ld iyl,a
        ld a,(CLEAR)
        ld b,a
        ld a,(PAIRY)
        add a,b
        ld iyh,a
        ld de,(TPTR)
        ld ix,(PEN)
        ld c,DATA
        ld a,b
        or a
        jp nz,fastclear
        FASTLOOP 0
fastclear:
        FASTLOOP 1
fastout:ld (TPTR),de
        ld (PEN),ix
        ld a,iyl
        ld (TCNT),a
        jp tgo.loop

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

mkslots:ld hl,ADVT
.t:     ld a,l
        call glyph
        ld e,a
        ld d,0
        push hl
        ld hl,font
        add hl,de
        ld a,(hl)
        pop hl
        ld (hl),a
        inc l
        jr nz,.t
        ld ix,RECS
        ld de,0                 ; x
        ld c,0                  ; line
        ld b,0                  ; the slot
.n:     ld (ix+0),e
        ld (ix+1),d
        ld (ix+2),c
        push de
        ld a,b
        srl a                   ; the glyph
        ld e,a
        ld d,0
        ld hl,font
        add hl,de
        ld a,(hl)               ; its advance
        ld (ix+3),a
        ld l,a
        ld a,b
        and 1                   ; the shift
        add a,l
        inc a
        and $FE
        ld (ix+4),a
        ld l,e                  ; its rows: font + 96 + glyph x 16
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,font+96+15
        add hl,de
        ld e,15
.ink:   ld a,(hl)
        or a
        jr nz,.found
        dec hl
        dec e
        jr nz,.ink
.found: ld (ix+5),e             ; the last inked row, 0 = none
        ld (ix+6),0
        ld (ix+7),0
        ld de,8
        add ix,de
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
.on:    inc b
        ld a,b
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
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        add a,RECS/256
        ld h,a
        ld e,(hl)
        inc hl
        ld d,(hl)
        srl d
        rr e
        ld a,e
        ld (RXB),a
        inc hl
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

palette:db 0,0,0, 80,124,178, 34,72,130, 104,150,200, 248,244,230, 30,72,160, 220,232,255, 80,80,90
        db 30,80,190, 170,48,32, 20,115,70, 125,45,155, 235,130,30, 245,205,50, 170,170,180, 255,255,255

font:   INCBIN "build/font.bin"
icons:  INCBIN "build/icons.bin"
