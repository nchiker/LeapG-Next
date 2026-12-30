; Write: reading the line table and measuring (resident). The layout itself is in layview.asm (code page 1).
; Write: the line table, layout, the selection and the style shown (resident).
; A line: start (word), its height in units, its paragraph's ruler (which has the alignment). The table is in three
; pages; 64 entries of it at a time are copied to LCACHE.

; DE = a size letter's... DE = a position: A = its advance. Keeps BC, DE, HL.
charw:  push hl
        push bc
        call getl
        ld b,a
        call fpage
        ld a,c                  ; what is no character is as wide as a space
        cp 127
        jr nc,.sp
        cp 32
        jr nc,.ch
.sp:    ld a," "
.ch:    bit 2,b
        jr z,.r
        or $80
.r:     ld l,a
        ld a,(hl)
        pop bc
        pop hl
        ret

; A = size: A = its height in units
unitsof:push hl
        push bc
        and 3
        ld l,a
        ld h,0
        ld bc,t_units
        add hl,bc
        ld a,(hl)
        pop bc
        pop hl
        ret
t_units: db 6,8,12,16
t_asc:   db 10,12,19,26          ; lines above the letters' foot, with it

; ---- the table ------------------------------------------------------------------------------------------------------
; HL = a line: HL = its entry in LCACHE
linerec:push de
        ld a,l
        and $C0
        ld e,a
        ld d,h
        push hl
        ld hl,(LBASE)
        or a
        sbc hl,de
        pop hl
        call nz,lfill
        ld a,l
        and $3F
        add a,a
        add a,a
        ld l,a
        ld h,LCACHE/256
        pop de
        ret
; DE = the first line of a block of 64: it to LCACHE
lfill:  push bc
        push hl
        ld (LBASE),de
        ex de,hl
        call lineaddr
        ld de,LCACHE
        ld bc,256
        call frompage
        pop hl
        pop bc
        ret
; HL = a line: A = its page, HL = its offset there. Keeps BC, DE.
lineaddr:
        ld a,h
        rrca
        rrca
        rrca
        and $1F
        add a,LINEP
        push af
        ld a,h
        and 7
        ld h,a
        add hl,hl
        add hl,hl
        pop af
        ret

; HL = a line: DE = where it starts. Keeps HL, BC.
start:  push hl
        call linerec
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        ret
; HL = a line: A = the height of its row in units (its letters' room, and in page view the page's gaps). Keeps HL, BC.
lineh:  push de
        call gaps
        call lineflags
        and LH_UNITS
        add a,d
        add a,e
        pop de
        ret
; HL = a line: A = its height byte, with the page bits. Keeps HL, BC, DE.
lineflags:
        push hl
        call linerec
        inc hl
        inc hl
        ld a,(hl)
        pop hl
        ret
; HL = a line: D = the gap above its letters, E = below (page view; else both 0). Keeps HL, BC.
gaps:   ld de,0
        ld a,(PVIEW)
        or a
        ret z
        ld a,h
        or l
        ld d,GAPTOP
        jr z,.foot
        ld d,0
        call lineflags
        and LH_PAGE
        jr z,.foot
        ld d,GAPMID
.foot:  push hl
        inc hl
        push de
        ld de,(NL)
        or a
        sbc hl,de
        pop de
        pop hl
        jr nz,.low
        ld e,GAPFOOT
; a window too low for the top row with its gaps: they are left out, so that its letters do not go under the status line
.low:   push hl
        push de
        ld de,(TOP)
        or a
        sbc hl,de
        add hl,de
        pop de
        jr nz,.x
        call lineflags
        and LH_UNITS
        add a,e
        ld l,a                  ; L = the letters and what is below
        add a,d
        ld h,a
        ld a,(AREAH)
        cp h
        jr nc,.x
        ld d,0
        cp l
        jr nc,.x
        ld e,0
.x:     pop hl
        ret
; HL = a line: DE = its page, from 1. Keeps HL, BC.
pageof: push hl
        push bc
        ld b,h
        ld c,l                  ; BC = lines after the first still to look at
        ld de,1
        ld hl,1
.blk:   ld a,b
        or c
        jr z,.done
        push de
        push hl
        call linerec            ; HL = entry of the line
        inc hl
        inc hl
        pop de                  ; DE = the line
        ld a,e
        and $3F
        neg
        add a,64                ; entries left in the block
        ex de,hl                ; DE = the entry
        push de
        ld e,a
        ld d,0
        ld a,b
        or a
        jr nz,.all
        ld a,c
        cp e
        jr nc,.all
        ld e,c
.all:   add hl,de               ; the line after these
        ld a,c
        sub e
        ld c,a
        ld a,b
        sbc a,d
        ld b,a
        ld a,e                  ; A = how many
        pop de
        ex (sp),hl              ; HL = the pages; (sp) = the next line
        push bc
        ld b,a
.e:     ld a,(de)
        and LH_PAGE
        jr z,.n
        inc hl
.n:     ld a,e
        add a,4
        ld e,a
        jr nc,.m
        inc d
.m:     djnz .e
        pop bc
        ex de,hl                ; DE = the pages
        pop hl
        jr .blk
.done:  pop bc
        pop hl
        ret
; A = a ruler: Z = no page break after its paragraphs. Keeps BC, DE, HL.
brkof:  call currul
        ld a,(CRB+RULFLAG)
        and 1
        ret
; A = a ruler: A = it with no page break (for a new return: the break stays with the paragraph's last one). Keeps BC, DE, HL.
nobreak:push de
        ld d,a
        call brkof
        ld a,d
        pop de
        ret z
        push bc
        push de
        push hl
        ld d,a
        ld e,0
        call rulbrk
        pop hl
        pop de
        pop bc
        ret
; D = a ruler, E = 0 or 1: A = the ruler with that page break flag (found, else added). Keeps BC, HL.
rulbrk: push bc
        push hl
        push de
        ld a,e
        ld (PFTMP),a
        ld hl,PFTMP
        ld bc,RULFLAG*256+1
        call pfset
        pop de
        pop hl
        pop bc
        jp rulmod
; the width of the paper's text: HL
pagew:  ld a,(PAGE)
        or a
        ld hl,PGW_LET
        ret z
        ld hl,PGW_A4
        ret
; A = its alignment (0 left, 1 centred, 2 right)
linealign:
        push hl
        call linerul
        ld l,a
        ld h,RALN/256
        ld a,(hl)
        pop hl
        ret
; A = its paragraph's ruler
linerul:push hl
        call linerec
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        pop hl
        ret
; HL = a line: DE = where it starts, BC = its characters (not its return)
extent: push hl
        inc hl
        ld bc,(NL)
        or a
        sbc hl,bc
        add hl,bc
        jr c,.mid
        pop hl
        call start
        ld a,(LTRUNC)
        or a
        ld hl,(LEN)
        jr z,.len
        push de                 ; more lines than the table holds: the last is what one line takes
        push iy
        call oneline            ; DE = the next one's start
        ld h,d
        ld l,e
        pop iy
        pop de
        jr .len
.mid:   call start
        pop hl
        push de
        call start
        pop hl                  ; HL = the next's start, DE = its own
.len:   or a
        sbc hl,de
        ld b,h
        ld c,l
        ld a,b
        or c
        ret z
        push de
        ld h,d
        ld l,e
        add hl,bc
        dec hl
        ex de,hl
        push bc
        call getc
        pop bc
        pop de
        cp CR
        ret nz
        dec bc
        ret
; HL = a position: HL = its line (the last that starts at or before it). Clobbers DE.
lineof: ld (LNPOS),hl
        ld hl,0
        ld (LNLO),hl
        ld hl,(NL)
        dec hl
        ld (LNHI),hl
.l:     ld hl,(LNHI)
        ld de,(LNLO)
        or a
        sbc hl,de
        jr z,.got
        inc hl
        srl h
        rr l
        add hl,de               ; the middle, upwards
        call start
        push hl
        ld hl,(LNPOS)
        or a
        sbc hl,de
        pop hl
        jr c,.lower
        ld (LNLO),hl
        jr .l
.lower: dec hl
        ld (LNHI),hl
        jr .l
.got:   ld hl,(LNLO)
        ret

; ---- paragraphs -----------------------------------------------------------------------------------------------------
; HL = a position: DE = the next return from it, or LEN
paraend:ex de,hl
.l:     push hl                 ; never past the end, whatever is there
        ld hl,(LEN)
        or a
        sbc hl,de
        pop hl
        jr c,.past
        call busy
        push bc
        call getc
        pop bc
        cp CR
        ret z
        inc de
        jr .l
.past:  ld de,(LEN)
        ret
; HL = a position: HL = where its paragraph starts
parastart:
.l:     ld a,h
        or l
        ret z
        dec hl
        ex de,hl
        call busy
        push bc
        call getc
        pop bc
        ex de,hl
        cp CR
        jr nz,.l
        inc hl
        ret
; HL = a position: A = its paragraph's ruler
rulat:  ld a,(LTRUNC)
        or a
        jr nz,.scan
        push de
        push bc
        call lineof
        call linerul
        pop bc
        pop de
        ret
.scan:  push de
        push bc
        call paraend
        call getc
        ld a,c
        pop bc
        pop de
        ret
; HL = a position: A = the alignment bits (5-6) of its paragraph
alignat:call rulat
        ld l,a
        ld h,RALN/256
        ld a,(hl)
        rrca
        rrca
        rrca
        and ALMASK
        ret

; HL = a word: one more
incw:   inc (hl)
        ret nz
        inc hl
        inc (hl)
        ret

; ---- the selection and the style shown ------------------------------------------------------------------------------
; SELA, SELB = it, sorted; Z = there is none
range:  ld hl,(ANCH)            ; the caret and the other end are kept inside the text
        ld de,(LEN)
        call umin
        ld (ANCH),hl
        ld hl,(CUR)
        ld de,(LEN)
        call umin
        ld (CUR),hl
        ld a,(SELON)
        or a
        jr z,.none
        ld hl,(ANCH)
        ld de,(CUR)
        or a
        sbc hl,de
        add hl,de
        jr z,.none
        jr c,.ok
        ex de,hl
.ok:    ld (SELA),hl
        ld (SELB),de
        or 1
        ret
.none:  ld hl,0
        ld (SELA),hl
        ld (SELB),hl
        xor a
        ret
umin:   or a                    ; HL = min(HL, DE)
        sbc hl,de
        add hl,de
        ret c
        ex de,hl
        ret

; the same over memory (the clipboard): DE = bytes, BC = how many; HL, IY as below
hashon: ld a,b
        or c
        ret z
        push de
.h:     add hl,hl
        jr nc,.n
        inc l
.n:     ld a,(de)
        add a,l
        ld l,a
        jr nc,.m
        inc h
.m:     ex de,hl
        add iy,de               ; the sum of the sums
        ex de,hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,.h
        pop de
        ret
; ---- the layout and view code is in code page 1; these are its doors (far keeps every register and flag)
allsigs: FARC 1, _allsigs
        ret
cursty:  FARC 1, _cursty
        ret
effect:  FARC 1, _effect
        ret
findcl:  FARC 1, _findcl
        ret
lasttop: FARC 1, _lasttop
        ret
layout0: FARC 1, _layout0
        ret
oneline: FARC 1, _oneline
        ret
relayout: FARC 1, _relayout
        ret
rows:    FARC 1, _rows
        ret
status:  FARC 1, _status
        ret
update:  FARC 1, _update
        ret
visible: FARC 1, _visible
        ret
deco:    FARC 2, _deco
        ret

; HL = what the toolbar and the menus' ticks show: EFF, EFFMIX, the spacing, the paper and the face
tbsig:  ld hl,(EFF)             ; EFF, EFFMIX
        ld a,(ESPC)
        add a,a
        ld d,a
        ld a,(PAGE)
        or d
        add a,a
        or h
        ld h,a
        ld a,(EFFF)
        add a,a
        add a,a
        add a,a
        add a,a
        or h
        ld h,a
        ld a,(EFFFM)
        rrca
        or l
        ld l,a
        ret
