; Write: pictures, the resident part (the rest is write/pict.asm in code page 2). A picture is a character of the text:
; byte PICCH + slot, attribute PICATT (a number no style or ruler has). Its dots are in data pages taken while running
; (K_PGTAKE): PICHD bytes (the palette, 48), then rows of stride bytes, rpp of them to a page.

; DE = a position: Z = a picture; A = its character. Keeps B, DE, HL.
ispic:  call getc
        inc c
        ret
; A = a picture's character: IX = its entry. Keeps BC, DE, HL.
picent: push hl
        push de
        and $0F
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld ix,PICT
        add ix,de
        pop de
        pop hl
        ret
; DE = a picture's position: A = the units its row is high (the dots and one of room). Keeps BC, DE, HL, IX.
picunits:
        push bc
        push hl
        push ix
        call getc
        call picent
        ld l,(ix+4)
        ld h,(ix+5)
        inc hl
        srl h
        rr l
        ld a,l
        inc a
        pop ix
        pop hl
        pop bc
        ret
; HL = a line: A = the height of its letters' room in units (a picture's line says 0 in the table). Keeps BC, DE, HL.
lunits: call lineflags
        and LH_UNITS
        ret nz
        push de
        call start
        call picunits
        pop de
        ret
; DE = a position, BC = how many: HL = the slots its pictures are in, a bit each. Keeps nothing else.
picmask:ld hl,0
.l:     ld a,b
        or c
        ret z
        call busy
        push bc
        call ispic
        jr nz,.no
        call picbit
.no:    pop bc
        inc de
        dec bc
        jr .l
picbit_n: push bc             ; (the same, BC kept)
        call picbit
        pop bc
        ret
; A = a picture's character: its slot's bit set in HL. Keeps DE.
picbit: and $0F
        ld b,a
        ld c,a
        push de
        ld de,1
        jr z,.set
.s:     sla e
        rl d
        djnz .s
.set:   ld a,l
        or e
        ld l,a
        ld a,h
        or d
        ld h,a
        pop de
        ret

; pages taken and given back from a code page: the kernel wants the call from below $A000, and slot 5 put back
pgtake: call K_PGTAKE
        jr pgback
pggive: call K_PGGIVE
pgback: push af
        ld a,(OVL)
        call K_BANK
        pop af
        ret

; the row's picture, for drawrow: line set up (LX0, RST), RY its top, RH its units, RAA/RBB the selection
picrow: ld de,(RST)
        call getc
        call picent             ; IX
        ld a,(AREAH)            ; the screen lines there are down to the status line
        add a,TY
        ld hl,RY
        sub (hl)
        ret c
        ret z
        ld l,a
        ld h,0
        add hl,hl
        ld e,(ix+4)
        ld d,(ix+5)
        call umin
        ld (PLEFT),hl
        ld (PHIGH),hl
        ld hl,(LX0)
        res 0,l
        ld de,TX
        add hl,de
        ld (PXW),hl             ; x in the window
        ld e,(ix+2)
        ld d,(ix+3)
        ld (PWIDE),de
        add hl,de
        ld de,10                ; the scroll bar and the frame
        add hl,de
        ex de,hl
        ld iy,(WINP)
        ld l,(iy+WIN_W)
        ld h,(iy+WIN_W+1)
        or a
        sbc hl,de
        jp c,.narrow
        ld l,(iy+WIN_X)
        ld h,(iy+WIN_X+1)
        ld de,(PXW)
        add hl,de
        res 0,l
        ld (PSX),hl
        ld a,(RY)
        add a,(iy+WIN_Y)
        ld (PSY),a
        ld a,(ix+0)
        ld (PPG),a
        ld a,(ix+6)
        ld (PSTR),a
        ld a,(ix+7)
        ld (PRPP),a
.l:     ld hl,(PLEFT)
        ld a,h
        or l
        jr z,.done
        ld a,(PRPP)
        ld e,a
        ld d,0
        call umin
        push hl                 ; this page's lines
        ld a,(PPG)
        call K_BANK
        pop hl
        ld (GA+6),hl
        push hl
        ld hl,(PSX)
        ld (GA),hl
        ld a,(PSY)
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,(PWIDE)
        ld (GA+4),hl
        ld hl,$A000+PICHD
        ld a,(PMIX)
        or a
        jr z,.plain
        call mixrows
        jr .drawn
.plain: call G_IMAGE
.drawn: pop de
        ld hl,(PLEFT)
        or a
        sbc hl,de
        ld (PLEFT),hl
        ld hl,PPG
        inc (hl)
        ld a,(PRPP)
        srl a
        ld hl,PSY
        add a,(hl)
        ld (hl),a
        jr .l
.done:  ld a,(OVL)
        call K_BANK
        jr .frame
.narrow:ld iy,(WINP)            ; a window too narrow for it: its place, and what it is
        ld l,(iy+WIN_W)
        ld h,(iy+WIN_W+1)
        ld de,-10
        add hl,de
        ld de,(PXW)
        or a
        sbc hl,de
        ret c
        ret z
        ld (PWIDE),hl
        ex de,hl                ; DE = width, HL = x
        ld a,(RY)
        ld c,a
        ld a,(PHIGH)
        inc a
        srl a
        ld b,a
        ld a,14
        call ui_fill
        ld hl,(PXW)
        ld a,(RY)
        inc a
        ld c,a
        ld de,s_pic
        xor a
        call G_SETPAIR
        call ui_text
.frame: ld hl,(RBB)             ; chosen: a frame in the selection's blue
        ld de,(RAA)
        or a
        sbc hl,de
        ret z
        ld a,(PHIGH)
        inc a
        srl a
        ld b,a
        ld a,(RY)
        ld c,a
        ld hl,(PXW)
        ld de,(PWIDE)
        push bc
        push de
        push hl
        ld a,8
        call ui_frame
        pop hl
        pop de
        pop bc
        ld a,b                  ; too small for a second frame inside it (height under 3 units, width under 6)
        cp 3
        ret c
        ld a,d
        or a
        jr nz,.in
        ld a,e
        cp 6
        ret c
.in:    inc hl
        inc hl
        dec de
        dec de
        dec de
        dec de
        inc c
        dec b
        dec b
        ld a,8
        jp ui_frame
s_pic:  db "Picture",0
; a page's piece of a picture that has colours of its own (picmix, layview.asm): HL = its rows (the page shown), GA set
; as for G_IMAGE. Two lines, a unit, at a time through the tables into IOBUF; only the units being painted.
mixrows:ex de,hl                ; DE = the rows
        ld a,(GA+6)             ; (under 256, as GA+7 and GA+3 stay 0)
        ld (PNL),a
        ld a,(GA+2)
        ld (PUY),a
.u:     ld a,(PNL)
        or a
        ret z
        ld c,2
        cp c
        jr nc,.n
        dec c                   ; a last odd line
.n:     sub c
        ld (PNL),a
        ld a,c
        ld (GA+6),a
        ld a,(PUY)
        ld (GA+2),a
        ld hl,PUY
        inc (hl)
        ld hl,PIXTOP
        cp (hl)
        jr c,.skip
        inc hl
        cp (hl)
        ret nc                  ; below: so is the rest
        ld hl,IOBUF
        ld b,NEWBUF/256
        call .conv
        dec c
        jr z,.go
        inc b
        call .conv
.go:    push de
        ld hl,IOBUF
        call G_IMAGE
        pop de
        jr .u
.skip:  ld a,(PSTR)
        ld l,a
        ld h,0
        add hl,hl
        add hl,de
        ex de,hl
        jr .u
.conv:  push bc                 ; a line from DE to HL through the table at page B
        ld a,(PSTR)
        add a,e
        ld (.end+1),a
.c:     ld a,(de)
        ld c,a
        ld a,(bc)
        ld (hl),a
        inc hl
        inc de
        ld a,e
.end:   cp 0
        jr nz,.c
        pop bc
        ret
PLEFT:  dw 0
PHIGH:  dw 0
PXW:    dw 0
PSX:    dw 0
PWIDE:  dw 0
PSY:    db 0
PPG:    db 0
PSTR:   db 0
PRPP:   db 0
