; G_XTEXT, G_XTEXTW and K_WIDTHS (API 16, docs/API16.md): G_FTEXT with a face. Overlay bank 7 (slot 2). The drawing
; is ftext's (src/ftext.asm): this sets the face up and hands it letters as rows in a buffer, drawn in strips of 16
; pixels, so a letter may be wider than G_FTEXT's. Its buffers are in the overlay's own bank.
; The face byte: bits 0-1 the typeface (0 the system's, 1 serif, 2 sans, 3 typewriter), bit 2 outline, bit 3 shadow.
XW      equ 6                   ; bytes of a row of a letter

; A = the font, E = the face: GA as G_FTEXT
G_XTEXT:ld c,a
        ld a,e
        and 15
        ld a,c
        jp z,G_FTEXT
        ld c,0
        bit 5,a
        jr z,.ink
        ld c,$FF
.ink:   ld b,a
        ld a,c
        ld (FINK),a
        ld a,b
        call setup
        ld hl,xletter
        ld (FHOOK),hl
        jp ftextin

; A = the font, E = the face: HL = the width of GA's string
G_XTEXTW:
        ld c,a
        ld a,e
        and 15
        ld a,c
        jp z,G_FTEXTW
        call setup
        jp ftextwin

; A = the font, E = the face, HL = 96 bytes of yours: the advances of codes 32-127 there
K_WIDTHS:
        push hl
        call setup
        pop de
        ld hl,WBUF
        ld bc,96
        ldir
        ret

; FSTYLE, the face's height, underline and lean, WBUF (the advances, outline and shadow counted), FWTAB
setup:  ld (FSTYLE),a
        ld a,e
        and 15
        ld (XFACE),a
        ld c,0                  ; C = what outline or shadow adds to a letter
        bit 2,a
        jr z,.no
        ld c,2
.no:    bit 3,a
        jr z,.ns
        ld c,3
.ns:    ld a,c
        ld (XADD),a
        ld a,(XFACE)
        and 3
        jr nz,.other
        ; the system face: G_FTEXT's own record and advances
        call fface
        ld a,(FROWB)
        ld (TRB),a
        ld a,(FSMEAR)
        ld (TSMEAR),a
        ld hl,(FWTAB)
        ld de,WBUF
        ld bc,96
        ldir
        jr .add
.other: dec a                   ; (typeface - 1) * 4 + size, * 2 + bold
        add a,a
        add a,a
        ld b,a
        ld a,(FSTYLE)
        and 3
        add a,b
        add a,a
        ld b,a
        ld a,(FSTYLE)
        and FT_BOLD
        ld a,b
        jr z,.r
        inc a
.r:     ld l,a                  ; 7 bytes a record
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,hl
        add hl,hl
        or a
        sbc hl,de
        ld de,xfaces
        add hl,de
        ld a,(hl)
        ld (XBANK),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (XHEAD),de
        inc hl
        ld a,(hl)
        ld (FH),a
        inc hl
        ld a,(hl)
        ld (FUROW),a
        inc hl
        ld a,(hl)
        ld (FUTH),a
        inc hl
        ld a,(hl)
        ld (FK),a
        ld a,(XBANK)
        ld hl,(XHEAD)
        ld de,WBUF
        ld bc,96
        call floadto
.add:   ld hl,WBUF
        ld (FWTAB),hl
        ld a,(XADD)
        or a
        ret z
        ld c,a
        ld b,96
.a:     ld a,(hl)
        add a,c
        ld (hl),a
        inc hl
        djnz .a
        ret

; A = glyph: drawn at FPEN, which moves on (ftext's FHOOK)
xletter:ld (FG),a
        call fadvance
        ld (FADV),a
        ld e,a
        ld d,0
        ld hl,(FPEN)
        ld (FPEN0),hl
        add hl,de
        ld (FPEN),hl
        ld a,(XFACE)
        and $0C
        ld a,0
        jr z,.e
        inc a
.e:     ld (XEFF),a
        ld a,(XFACE)
        and 3
        jr z,.term
        ; the face's record of the letter
        ld a,(FG)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,96
        add hl,de
        ld de,(XHEAD)
        add hl,de
        ld a,(XBANK)
        ld de,REC
        ld bc,8
        call floadto
        ld a,(REC+5)            ; its rows
        ld (XNR),a
        ld a,(REC+4)
        ld (XR0),a
        ld a,(REC+6)
        ld (XRB),a
        ld a,(XEFF)
        add a,2
        ld hl,REC+3
        add a,(hl)              ; (the left may be -2: not below 0)
        ld (XCOL),a
        ld hl,REC+7
        add a,(hl)
        ld (XINK),a             ; the column past the ink
        ld a,(XNR)
        or a
        jr z,.got
        ld c,a                  ; rows * bytes
        ld b,a
        ld a,(XRB)
        ld e,a
        xor a
.m:     add a,e
        djnz .m
        ld c,a
        ld b,0
        ld hl,(REC+1)
        ld de,RAW
        ld a,(REC)
        call floadto
        jr .got
.term:  xor a
        ld (XR0),a
        ld a,(FH)
        ld (XNR),a
        ld a,(TRB)
        ld (XRB),a
        ld a,(XEFF)
        add a,2
        ld (XCOL),a
        ld a,(TRB)
        add a,a
        add a,a
        add a,a
        ld hl,XCOL
        add a,(hl)
        ld (XINK),a
        ld a,(FG)
        ld e,a
        ld d,0
        ld hl,0
        ld a,(FSTR)
        ld b,8
.mul:   add hl,hl
        rla
        jr nc,.m0
        add hl,de
.m0:    djnz .mul
        ld de,(FADDR)
        add hl,de
        ld a,(FSTR)
        ld c,a
        ld b,0
        ld de,RAW
        ld a,(FBANK)
        call floadto
.got:   call place
        ; the bytes of a row to draw: the ink (and 3 for the shadow and a smear), and the underline's span
        ld a,(XINK)
        add a,3
        ld b,a
        ld a,(FADV)
        add a,6
        cp b
        jr nc,.w
        ld a,b
.w:     add a,7
        rrca
        rrca
        rrca
        and 31
        cp XW+1
        jr c,.w1
        ld a,XW
.w1:    ld (XBYTES),a
        ld hl,PBUF
        ld a,(XEFF)
        or a
        jr z,.src
        call effects
        ld hl,OBUF
.src:   ld (XSRC),hl
        ; the rows to draw: the letter's (and the effect's round it), all of them under a line; within FR0 and FRN
        ld a,(FSTYLE)
        and FT_ULINE
        ld a,(FH)
        ld c,a
        ld b,0                  ; B to C
        jr nz,.clip
        ld a,(XNR)
        or a
        ret z
        ld hl,XEFF
        ld a,(XR0)
        sub (hl)
        jr nc,.lo
        xor a
.lo:    ld b,a
        ld a,(XR0)
        ld e,a
        ld a,(XNR)
        add a,e
        add a,(hl)
        add a,(hl)
        cp c
        jr nc,.clip
        ld c,a
.clip:  ld a,(FR0)
        cp b
        jr c,.c1
        ld b,a
.c1:    ld a,(FR0)
        ld hl,FRN
        add a,(hl)
        cp c
        jr nc,.c2
        ld c,a
.c2:    ld a,c
        sub b
        ret z
        ret c
        ld (XCOUNT),a
        ld a,b
        ld (XFIRST),a
        ; the strips
        ld hl,(FPEN0)
        ld a,(FSTYLE)
        and FT_ITAL
        jr z,.up
        ld a,(FK)
        ld e,a
        ld d,0
        or a
        sbc hl,de
.up:    dec hl
        dec hl
        ld (XX),hl
        xor a
        ld (XAT),a
.strip: ld hl,(XX)
        call fpos
        jr c,.next
        ld a,(XBYTES)
        ld hl,XAT
        sub (hl)
        cp 2
        jr c,.one
        ld a,2
.one:   ld (FROWB),a
        xor a
        ld (FSMEAR),a
        ld hl,XW
        ld (FSTRD),hl
        ld a,(XFIRST)
        ld (FROW),a
        add a,a                 ; row * 6
        ld l,a
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,de
        ld a,(XAT)
        ld e,a
        ld d,0
        add hl,de
        ld de,(XSRC)
        add hl,de
        push hl
        pop ix
        ld a,(XCOUNT)
        ld iyl,a
        call frows
.next:  ld hl,(XX)
        ld de,16
        add hl,de
        ld (XX),hl
        ld hl,XAT
        inc (hl)
        inc (hl)
        ld a,(XBYTES)
        cp (hl)
        jr z,.done
        jr nc,.strip
.done:  ret

; RAW's XNR rows of XRB bytes into PBUF from row XR0, moved right XCOL bits (a smeared face smeared); the rest clear
place:  ld hl,PBUF
        ld de,PBUF+1
        ld bc,32*XW-1
        ld (hl),0
        ldir
        ld a,(XNR)
        or a
        ret z
        ld b,a
        ld a,(XR0)
        add a,a
        ld l,a
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,de
        ld de,PBUF
        add hl,de
        ex de,hl                ; DE = the row in PBUF
        ld hl,RAW
.row:   push bc
        push de
        ld a,(XRB)
        ld c,a
        ld b,0
        ldir
        pop de
        push hl                 ; RAW's next row
        ld a,(XFACE)
        and 3
        jr nz,.shift
        ld a,(TSMEAR)
        or a
        jr z,.shift
        ld l,e
        ld h,d
        ld b,(hl)
        inc hl
        ld c,(hl)
        ld h,b
        ld l,c
        srl b
        rr c
        ld a,h
        or b
        ld (de),a
        inc de
        ld a,l
        or c
        ld (de),a
        dec de
.shift: ld a,(XCOL)
        or a
        jr z,.n
        ld b,a
        ld h,d
        ld l,e
.s:     push hl
        srl (hl)
        inc hl
        rr (hl)
        inc hl
        rr (hl)
        inc hl
        rr (hl)
        inc hl
        rr (hl)
        inc hl
        rr (hl)
        pop hl
        djnz .s
.n:     ld hl,XW
        add hl,de
        ex de,hl
        pop hl
        pop bc
        djnz .row
        ret

; OBUF = PBUF's outline: every dot next to a dot of the letter that is not one, and with a shadow those again one right
; and one down. Only the rows round the letter are made; the rest are clear.
effects:ld hl,OBUF
        ld de,OBUF+1
        ld bc,32*XW-1
        ld (hl),0
        ldir
        ld hl,PREVD
        ld b,XW
.z:     ld (hl),0
        inc hl
        djnz .z
        ld a,(XNR)
        or a
        ret z
        ld hl,XR0               ; to the row past the last made: the letter's last and two below it
        add a,(hl)
        add a,2
        ld hl,FH
        cp (hl)
        jr c,.hi
        ld a,(hl)
.hi:    ld (XEND),a
        ld a,(XR0)              ; from the row above the letter
        sub 1
        jr nc,.lo
        xor a
.lo:    ld (XAT),a              ; the row being made
.row:   ld a,(XAT)
        ld hl,XEND
        cp (hl)
        ret nc
        ld a,(XAT)
        add a,a
        ld l,a
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,de
        ld (XOFF),hl
        ; VBUF_ = the rows above, this one and below, together
        ld de,PBUF
        add hl,de
        ld de,VROW
        ld bc,XW
        ldir
        ld a,(XAT)
        or a
        jr z,.noup
        ld hl,(XOFF)
        ld de,PBUF-XW
        add hl,de
        call orrow
.noup:  ld a,(XAT)
        cp 31
        jr nc,.nodn
        ld hl,(XOFF)
        ld de,PBUF+XW
        add hl,de
        call orrow
.nodn:  ; DROW = VROW, and it moved left and right
        ld a,(XBYTES)
        dec a
        ld c,a
        ld b,0
        ld hl,VROW
        add hl,bc
        ld de,DROW
        ex de,hl
        add hl,bc
        ex de,hl
        ld a,(XBYTES)
        ld b,a
        ld c,0                  ; C bit 0: the bit that comes in from the right
.left:  ld a,(hl)
        rr c
        rla
        rl c
        or (hl)
        ld (de),a
        dec hl
        dec de
        djnz .left
        ld hl,VROW
        ld de,DROW
        ld a,(XBYTES)
        ld b,a
        ld c,0
.right: ld a,(hl)
        rr c
        rra
        rl c
        ex de,hl
        or (hl)
        ld (hl),a
        ex de,hl
        inc hl
        inc de
        djnz .right
        ; the outline: DROW (and the last DROW moved right) less the letter
        ld hl,(XOFF)
        ld de,OBUF
        add hl,de
        ex de,hl                ; DE = the row made
        ld hl,(XOFF)
        ld bc,PBUF
        add hl,bc
        ld (XPTR),hl
        ld ix,DROW
        ld iy,PREVD
        ld a,(XBYTES)
        ld b,a
        ld c,0                  ; (the shadow's carry)
.o:     ld a,(XFACE)
        and 8
        jr z,.plain
        ld a,(iy+0)
        rr c
        rra
        rl c
        or (ix+0)
        jr .have
.plain: ld a,(ix+0)
.have:  ld l,a
        push hl
        ld hl,(XPTR)
        ld a,(hl)
        inc hl
        ld (XPTR),hl
        pop hl
        cpl
        and l
        ld (de),a
        ld a,(ix+0)
        ld (iy+0),a
        inc ix
        inc iy
        inc de
        djnz .o
        ld hl,XAT
        inc (hl)
        jp .row
orrow:  ld de,VROW
        ld a,(XBYTES)
        ld b,a
.l:     ld a,(de)
        or (hl)
        ld (de),a
        inc hl
        inc de
        djnz .l
        ret

xfaces: INCLUDE "build/xfont.inc"
XFACE:  db 0
XADD:   db 0
XEFF:   db 0
XBANK:  db 0
XHEAD:  dw 0
TRB:    db 0
TSMEAR: db 0
XNR:    db 0
XR0:    db 0
XRB:    db 0
XCOL:   db 0
XINK:   db 0
XBYTES: db 0
XSRC:   dw 0
XCOUNT: db 0
XFIRST: db 0
XX:     dw 0
XAT:    db 0
XEND:   db 0
XOFF:   dw 0
XPTR:   dw 0
REC:    ds 8
VROW:   ds XW
DROW:   ds XW
PREVD:  ds XW
WBUF:   ds 96
RAW:    ds 32*XW
PBUF:   ds 32*XW
OBUF:   ds 32*XW
