; Write: a paragraph's ruler, and where its letters stand (resident): margins, first-line indent, tabs, justifying.
; A ruler (32 bytes): 0 mark style, 1 alignment (0 left, 1 centred, 2 right, 3 justified), 2 spacing (0 single, 1 one
; and a half, 2 double), 3 how many tabs, 4 left margin, 6 right margin (in from the text's right), 8 first-line indent
; (signed, from the left margin), 10 0, 12 ten tab places (from the text's left), in order. All words in pixels.
CRBN:   db $FF                  ; which ruler CRB holds ($FF none)
CRB:    ds 32
LNS:    dw 0                    ; the line set up: its start, characters (no return), those without the blanks at the end
LNC:    dw 0
LNT:    dw 0
LX0:    dw 0                    ; where its first letter stands
LMARG:  dw 0                    ; its margin (with the indent), its right end
LEND:   dw 0
LTAB:   dw 0                    ; only the blanks after the last tab are widened
LJP:    dw 0                    ; justified: added to each blank, and one more to the first LJR
LJR:    dw 0
LJ:     db 0
LRUL:   db 0
CARET:  dw 0                    ; where the caret shows (findcl), and where dragged text would go ($FFFF none)
DROPP:  dw $FFFF
MARKS:  db 0                    ; paragraph marks and tabs shown
RKEY:   db 0                    ; the ruler has the keys: the marker chosen
RCOAL:  db 0                    ; the ruler's keys have already kept what Undo needs
RSHOWN: db $FF                  ; the ruler last drawn
ESPC:   db 0                    ; the spacing at the caret
IDLE:   db 0                    ; seconds since a key
ASVNAME:ds 13,0                 ; the autosave copy this document has written (none: 0 first)
CHANGED:db 0                    ; changed since the last autosave copy
AUTO:   db 1
AFAIL:  db 0                    ; the last autosave copy failed
CLICKN: db 0                    ; clicks in one place
DPOS:   dw 0                    ; where dragged text was taken, and from where on the screen
DPX:    dw 0
DPY:    dw 0
DMOVED: db 0
LNW:    dw 0
NATX:   dw 0                    ; the stepper: the place without shifting and widening, what those add, blanks widened
XTRA:   dw 0
SPI:    dw 0

; A = a ruler: CRB = it. Keeps BC, DE, HL.
currul: push hl
        ld hl,CRBN
        cp (hl)
        jr z,.x
        ld (hl),a
        push bc
        push de
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,TABRUL
        add hl,de
        ld de,CRB
        ld bc,32
        ld a,TABP
        call frompage
        pop de
        pop bc
.x:     pop hl
        ret

; A = the ruler of the caret's paragraph (the selection's first)
curpara:ld hl,(CUR)
        push hl
        call range
        pop hl
        jr z,.r
        ld hl,(SELA)
.r:     jp rulat

; DE = a line's start, A = its ruler: LMARG and LEND (from the text's left). Keeps BC, DE.
lgeom:  call currul
        push bc
        ld hl,(CRB+4)
        ld a,d
        or e
        jr z,.first
        push de
        dec de
        call getc
        pop de
        cp CR
        jr nz,.margin
.first: ld bc,(CRB+8)
        add hl,bc
.margin:bit 7,h
        jr z,.pos
        ld hl,0
.pos:   push de
        push hl
        ld hl,(MAXW)
        ld bc,-16
        add hl,bc
        ex de,hl                ; DE = the furthest a line can start
        pop hl
        call umin
        ld (LMARG),hl
        ld bc,16
        add hl,bc
        ld b,h
        ld c,l                  ; BC = the least right end
        ld hl,(MAXW)
        ld de,(CRB+6)
        or a
        sbc hl,de
        jr c,.least
        ld d,h
        ld e,l
        or a
        sbc hl,bc
        ex de,hl
        jr nc,.end
.least: ld h,b
        ld l,c
.end:   ld (LEND),hl
        pop de
        pop bc
        ret

; HL = a place: HL = the next tab stop past it (every 40 where the ruler has none). Keeps BC, DE.
tabstop:push bc
        push de
        ld de,CRB+12
        ld a,(CRB+3)
.t:     or a
        jr z,.def
        push af
        ex de,hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ex de,hl
        ld a,l
        sub c
        ld a,h
        sbc a,b
        jr c,.found
        pop af
        dec a
        jr .t
.found: pop af
        ld h,b
        ld l,c
        jr .x
.def:   push hl                 ; the next multiple of 40: by division (a line may hold thousands of tabs)
        ld b,16
        xor a
.dv:    add hl,hl
        rla
        cp 40
        jr c,.nx
        sub 40
.nx:    djnz .dv
        ld c,a
        pop hl
        ld a,40
        sub c
        ld c,a
        ld b,0
        add hl,bc
        jr nc,.x
        ld hl,$FFFF             ; (past any place there is)
.x:     pop de
        pop bc
        ret

; DE = a position, at place NATX: HL = its width there, A = the character. Keeps BC, DE.
stepadv:push bc
        call getc
        inc c
        pop bc
        jr z,.pic
        cp 9
        jr z,.tab
        push af
        call charw
        ld l,a
        ld h,0
        pop af
        ret
.tab:   push de
        ld hl,(NATX)
        call tabstop
        ld de,(NATX)
        or a
        sbc hl,de
        pop de
        ld a,9
        ret
.pic:   push ix
        call picent
        ld l,(ix+2)
        ld h,(ix+3)
        pop ix
        ret

; HL = a line: ready for xreset. Keeps HL.
lsetup: push hl
        call extent             ; DE = start, BC = characters
        ld (LNS),de
        ld (LNC),bc
        pop hl
        push hl
        call linerul
        ld (LRUL),a
        call lgeom
        ld hl,(LMARG)
        ld (NATX),hl
        ld (LNW),hl             ; the place after the last thing that is no blank
        ld hl,0
        ld (LNT),hl
        ld (LTAB),hl
        ld (SPI),hl             ; blanks so far
        ld (XTRA),hl            ; blanks before that last thing
        ld (LJP),hl
        ld (LJR),hl
        xor a
        ld (LJ),a
        ld hl,0                 ; HL = how far
.w:     ld de,(LNC)
        or a
        sbc hl,de
        add hl,de
        jr nc,.done
        push hl
        ld de,(LNS)
        add hl,de
        ex de,hl
        call busy
        call stepadv
        ld de,(NATX)
        add hl,de
        ld (NATX),hl
        pop hl
        inc hl
        cp " "
        jr nz,.ink
        push hl
        ld hl,SPI
        call incw
        pop hl
        jr .w
.ink:   ld (LNT),hl
        ld de,(NATX)
        ld (LNW),de
        ld de,(SPI)
        ld (XTRA),de
        cp 9
        jr nz,.w
        ld (LTAB),hl
        ld de,0
        ld (SPI),de
        ld (XTRA),de
        jr .w
.done:  ld hl,(LEND)            ; the room left over
        ld de,(LNW)
        or a
        sbc hl,de
        jr nc,.free
        ld hl,0
.free:  ex de,hl                ; DE = it
        ld hl,(LMARG)
        ld a,(CRB+1)
        dec a
        jr z,.centre
        dec a
        jr z,.right
        dec a
        jr z,.just
        jr .x0
.centre:srl d
        rr e
.right: add hl,de
        jr .x0
.just:  push de                 ; not the paragraph's last line, and blanks to widen
        ld hl,(LNS)
        ld de,(LNC)
        add hl,de
        ld de,(LEN)
        or a
        sbc hl,de
        add hl,de
        jr nc,.last
        ex de,hl
        call getc
        inc c                   ; (a picture next: the line was cut short for it)
        jr z,.last
        cp CR
        jr z,.last
        ld bc,(XTRA)
        ld a,b
        or c
        jr z,.last
        pop hl                  ; free / blanks
        ld de,0
.div:   or a
        sbc hl,bc
        jr c,.rem
        inc de
        jr .div
.rem:   add hl,bc
        ld (LJR),hl
        ld (LJP),de
        ld a,1
        ld (LJ),a
        jr .xm
.last:  pop de
.xm:    ld hl,(LMARG)
.x0:    ld (LX0),hl
        pop hl
        ret

; the stepper at the start of the line set up
xreset: ld hl,(LMARG)
        ld (NATX),hl
        ld hl,(LX0)
        ld de,(LMARG)
        or a
        sbc hl,de
        ld (XTRA),hl
        ld hl,0
        ld (SPI),hl
        ret
; DE = the position it stands at: on past it. Keeps BC, DE.
xstep:  call stepadv
        push de
        ld de,(NATX)
        add hl,de
        ld (NATX),hl
        pop de
        cp " "
        ret nz
        ld a,(LJ)
        or a
        ret z
        ld hl,(LNS)             ; its place in the line: after the last tab and before the blanks at the end
        push de
        ex de,hl
        or a
        sbc hl,de
        ex de,hl                ; DE = index
        ld hl,(LNT)
        scf
        sbc hl,de               ; index >= LNT: carry
        jr c,.no
        ld hl,(LTAB)
        ex de,hl
        or a
        sbc hl,de
        jr c,.no
        ld hl,(SPI)
        ld de,(LJR)
        or a
        sbc hl,de               ; carry: one of the first LJR
        ld hl,(XTRA)
        ld de,(LJP)
        adc hl,de
        ld (XTRA),hl
        ld hl,SPI
        call incw
.no:    pop de
        ret
; HL = the stepper's place
xcur:   push de
        ld hl,(NATX)
        ld de,(XTRA)
        add hl,de
        pop de
        ret
; HL = characters from the line's start (more than it has: all of them): HL = the place there
xat:    ld de,(LNC)
        call umin
        ld b,h
        ld c,l
        call xreset
        ld de,(LNS)
.l:     ld a,b
        or c
        jr z,xcur
        call busy
        call xstep
        inc de
        dec bc
        jr .l

; HL = a line: BC = the x where its text starts. Keeps HL.
xstart: call lsetup
        ld bc,(LX0)
        ret

; HL = a position on line CL: HL = its x from the text's left
xof:    push hl
        ld hl,(CL)
        call lsetup
        pop hl
        ld de,(LNS)
        or a
        sbc hl,de
        jr nc,xat
        ld hl,0
        jr xat

; HL = a line, BC = x from the text's left: DE = the position there (the nearest; on the line)
posat:  ld (PX),bc
        push hl
        call lsetup
        call xreset
        pop hl
        ld bc,(LNC)
        inc hl                  ; a wrapped line ends before the next one's first
        ld de,(NL)
        or a
        sbc hl,de
        jr nc,.go
        ld a,b
        or c
        jr z,.go
        ld hl,(LNS)
        add hl,bc
        ex de,hl
        push bc
        call getc
        pop bc
        cp CR
        jr z,.go
        dec bc
.go:    ld de,(LNS)
.w:     ld a,b
        or c
        ret z
        call busy
        call xcur
        push hl                 ; its left
        call xstep
        call xcur
        push de
        ld d,h
        ld e,l
        pop hl                  ; (HL = position, DE = its right)
        ex (sp),hl              ; HL = its left, (sp) = position
        ex de,hl                ; DE = left, HL = right
        or a
        sbc hl,de
        srl h
        rr l                    ; HL = half its width
        add hl,de               ; its middle: left of it, here
        ex de,hl
        ld hl,(PX)
        bit 7,h
        jr nz,.here
        or a
        sbc hl,de
        jr c,.here
        pop de
        inc de
        dec bc
        jr .w
.here:  pop de
        ret
PX:     dw 0
