; Write: the line table, layout, the selection and the style shown (resident).
; A line: start (word), its height in units, its paragraph's ruler (which has the alignment). The table is in three
; pages; 64 entries of it at a time are copied to LCACHE.

; DE = a size letter's... DE = a position: A = its advance. Keeps BC, DE, HL.
charw:  push hl
        push bc
        call getl
        ld b,a
        and 3
        add a,FONTW/256
        ld h,a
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

; DE = the first position, BC = how many: HL = their width
widths: ld hl,0
        ld a,b
        or c
        ret z
        push de
        push bc
.l:     call busy
        push bc
        call getc
        pop bc
        cp CR
        jr z,.n
        call charw
        add a,l
        ld l,a
        jr nc,.n
        inc h
.n:     inc de
        dec bc
        ld a,b
        or c
        jr nz,.l
        pop bc
        pop de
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
; HL = a line: A = its height in units. Keeps HL, BC.
lineh:  push hl
        call linerec
        inc hl
        inc hl
        ld a,(hl)
        pop hl
        ret
; A = its alignment (0 left, 1 centred, 2 right)
linealign:
        push hl
        call linerul
        ld l,a
        ld h,RALN/256
        ld a,(hl)
        pop hl
        cp 3
        ret c
        xor a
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

; ---- layout ----------------------------------------------------------------------------------------------------------
layout0:ld hl,0
; HL = a line whose start is still right: the lines from there on, again
layout: ld (BLINE),hl
        push hl
        ld hl,(MAXW)
        ld (LAIDW),hl
        pop hl
        xor a
        ld (LTRUNC),a
        ld (NBUF),a
        ld a,h
        or l
        jr nz,.from
        ld de,0
        jr .s
.from:  call start              ; DE = where it starts
.s:     ld hl,(BLINE)
        ld (NL),hl
        push de
        ex de,hl
        call paraend
        call getc
        ld a,c
        ld (PRUL),a
        pop de
.line:  call oneline
        ld a,(NBUF)
        cp 128
        call z,flushl
        call keepline
        ld a,(ONEL)
        or a
        jr nz,flushl
        ld hl,(NL)
        ld bc,NLMAX
        or a
        sbc hl,bc
        jr nc,.full
        ld a,(ONER)
        or a
        call nz,nextrul
        jr .line
.full:  call flushl
        ld a,1
        ld (LTRUNC),a
        ld hl,m_lines
        ld (MSG),hl
        ret
; DE = the start of the next paragraph: PRUL = its ruler. Keeps DE.
nextrul:push de
        ex de,hl
        call paraend
        call getc
        ld a,c
        ld (PRUL),a
        pop de
        ret
; the line LSTART, LSIZE, PRUL into NEWBUF, NL counted. Keeps DE.
keepline:
        push de
        ld a,(NBUF)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld bc,NEWBUF
        add hl,bc
        ld de,(LSTART)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,(LSIZE)
        call unitsof
        ld (hl),a
        inc hl
        ld a,(PRUL)
        ld (hl),a
        ld hl,NBUF
        inc (hl)
        ld hl,(NL)
        inc hl
        ld (NL),hl
        pop de
        ret
; NEWBUF to the table (the last NBUF lines, ending at NL)
flushl: call K_BUSY             ; (every 128 lines of a layout)
        ld a,(NBUF)
        or a
        ret z
        push de
        ld c,a
        ld b,0
        ld hl,(NL)
        or a
        sbc hl,bc
        call putlines           ; HL = the first line, BC = how many
        xor a
        ld (NBUF),a
        pop de
        ret
; HL = the first line, BC = how many, from NEWBUF
putlines:
        call lineaddr           ; A = page, HL = offset
        push af
        ld d,b
        ld e,c
        ex de,hl
        add hl,hl
        add hl,hl
        ld b,h
        ld c,l
        ex de,hl
        pop af
        ld de,NEWBUF
        call topage
        ld hl,$FFFF
        ld (LBASE),hl
        ret

; DE = where a line starts: one line. DE = the next one's start; ONEL = it was the last; ONER = it ended with a return;
; LSTART, LSIZE set.
oneline:ld (LSTART),de
        xor a
        ld (LSIZE),a
        ld (SPSIZE),a
        ld (ONEL),a
        ld (ONER),a
        ld hl,0
        ld (SPACEP),hl
        ld iy,(MAXW)            ; IY = the room left
.c:     call busy
        ld hl,(LEN)
        or a
        sbc hl,de
        jp z,.atend
        call getl               ; A = font, C = char
        ld b,a
        ld a,c
        cp CR
        jp z,.ret
        cp 127                  ; its advance
        jr nc,.nc
        cp 32
        jr nc,.ch
.nc:    ld a," "
.ch:    bit 2,b
        jr z,.nb
        or $80
.nb:    ld l,a
        ld a,b
        and 3
        add a,FONTW/256
        ld h,a
        ld l,(hl)               ; L = its advance
        ld a,c
        cp " "
        jr z,.sp
        ld a,iyl                ; does it fit?
        sub l
        ld iyl,a
        jr nc,.fit
        ld a,iyh
        or a
        jr z,.over
        dec iyh
.fit:   call .size
        inc de
        jr .c
.sp:    ld a,iyl                ; a space may hang past the edge
        sub l
        ld iyl,a
        jr nc,.sp2
        ld a,iyh
        or a
        jr z,.hang
        dec iyh
        jr .sp2
.hang:  ld iyl,0
.sp2:   call .size
        inc de
        ld (SPACEP),de
        ld a,(LSIZE)
        ld (SPSIZE),a
        jr .c
; the line's size grows to the letter whose font is B
.size:  ld a,b
        and 3
        ld hl,LSIZE
        cp (hl)
        ret c
        ld (hl),a
        ret
.over:  ld hl,(SPACEP)          ; after the last space
        ld a,h
        or l
        jr z,.hard
        ex de,hl
        ld a,(SPSIZE)
        ld (LSIZE),a
        ret
.hard:  ld hl,(LSTART)          ; a word wider than the line: broken here
        or a
        sbc hl,de
        ret c
        ld iy,0                 ; not even one fits: it stays
        call .size
        inc de
        jp .c
.ret:   ld hl,(LSTART)          ; an empty line is as high as its return
        or a
        sbc hl,de
        jr nz,.r1
        call .size
.r1:    inc de
        ld a,1
        ld (ONER),a
        ret                     ; (a return at the end: one more, empty line)
.atend: ld hl,(LSTART)
        or a
        sbc hl,de
        jr nz,.last
        call getl               ; (the end's own)
        ld b,a
        call .size
.last:  ld a,1
        ld (ONEL),a
        ret

; The lines from E_FROM on after a change at RLP that put RLI characters for RLD: laid out until a line starts where an
; old one did (moved), and the old ones from there on are kept, their starts moved.
relayout:
        ld a,(LTRUNC)
        or a
        jp nz,.all
        ld hl,(E_FROM)
        call start              ; DE = where it starts
        ld a,(RLSCAN)
        or a
        jr nz,.scan
        call linerul
        ld (PRUL),a
        jr .go
.scan:  push de
        ex de,hl
        call paraend
        call getc
        ld a,c
        ld (PRUL),a
        pop de
.go:    xor a
        ld (NNEW),a
        ld (NBUF),a
        ld hl,(E_FROM)
        inc hl
        ld (KOLD),hl
.line:  call oneline
        push de
        ld hl,(NL)              ; (keepline counts into NL: not now)
        push hl
        call keepline
        pop hl
        ld (NL),hl
        pop de
        ld a,(ONEL)
        or a
        jr nz,.toend
        ld a,(ONER)
        or a
        call nz,nextrul
        ; past the change: an old line starting where this next one does, but moved?
        ld hl,(RLP)
        ld bc,(RLI)
        add hl,bc
        or a
        sbc hl,de
        jr z,.try
        jr nc,.next
.try:   ld h,d                  ; t = next - ins + del
        ld l,e
        ld bc,(RLI)
        or a
        sbc hl,bc
        ld bc,(RLD)
        add hl,bc               ; HL = t
.k:     push de
        push hl
        ld hl,(KOLD)
        ld bc,(NL)
        or a
        sbc hl,bc
        add hl,bc
        jr nc,.nok
        call start              ; DE = an old start
        pop hl
        push hl
        or a
        sbc hl,de               ; t - old
        pop hl
        jr z,.sync
        jr c,.later
        push hl
        ld hl,KOLD
        call incw
        pop hl
        pop de
        jr .k
.later: pop de
        jr .next
.nok:   pop hl
        pop de
        jr .next
.sync:  pop de
        jr .splice
.next:  ld a,(NBUF)
        cp 128
        jr c,.line
.all:   ld hl,(E_FROM)          ; too much to splice: from here on, whole
        jp layout
.toend: ld hl,(NL)
        ld (KOLD),hl
.splice:
        ; NL' = F + n + (NL - k)
        ld a,(NBUF)
        ld l,a
        ld h,0
        ld de,(E_FROM)
        add hl,de
        ld (NKEEP),hl           ; F + n
        ld de,(NL)
        add hl,de
        ld de,(KOLD)
        or a
        sbc hl,de               ; NL'
        push hl
        ld de,NLMAX+1
        or a
        sbc hl,de
        pop hl
        jp nc,.all
        push hl
        ld hl,(NKEEP)
        ld de,(KOLD)
        or a
        sbc hl,de
        jr z,.same
        ; the lines kept: [k, NL) to F + n
        ld hl,(NL)
        ld de,(KOLD)
        or a
        sbc hl,de
        jr z,.same
        add hl,hl
        add hl,hl
        ld (MVB+6),hl
        ld hl,(KOLD)
        call lineaddr
        ld (MVB),a
        ld (MVB+1),hl
        ld hl,(NKEEP)
        call lineaddr
        ld (MVB+3),a
        ld (MVB+4),hl
        call kmove
.same:  ld a,(NBUF)
        ld c,a
        ld b,0
        or a
        jr z,.nn
        ld hl,(E_FROM)
        call putlines
.nn:    pop hl
        ld (NL),hl
        ld hl,$FFFF
        ld (LBASE),hl
        xor a
        ld (NBUF),a
        ld hl,(RLI)             ; the kept ones' starts moved by ins - del
        ld de,(RLD)
        or a
        sbc hl,de
        ret z
        ex de,hl                ; DE = delta
        ld hl,(NKEEP)
.d:     ld bc,(NL)
        or a
        sbc hl,bc
        add hl,bc
        ret nc
        ld a,l                  ; C = how many of the block's entries from line HL on are lines
        and $3F
        ld b,a
        ld a,64
        sub b
        ld c,a
        push hl
        push de
        ex de,hl
        ld hl,(NL)
        or a
        sbc hl,de
        ld a,h
        or a
        jr nz,.all64
        ld a,l
        cp c
        jr nc,.all64
        ld c,l
.all64: pop de
        pop hl
        push hl
        push bc
        call linerec            ; HL = its entry
        ld b,c
.e:     ld a,(hl)
        add a,e
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,d
        ld (hl),a
        inc hl
        inc hl
        inc hl
        djnz .e
        push de
        ld hl,(LBASE)           ; the block back
        call lineaddr
        ld de,LCACHE
        ld bc,256
        call topage
        pop de
        pop bc
        pop hl
        ld b,0
        add hl,bc
        jr .d

; HL = a word: one more
incw:   inc (hl)
        ret nz
        inc hl
        inc (hl)
        ret

; HL = a line: BC = the x where its text starts (from the text's left)
xstart: push hl
        call linealign
        pop hl
        ld bc,0
        or a
        ret z
        push af
        call extent             ; DE = start, BC = characters
.trim:  ld a,b
        or c
        jr z,.w
        ld h,d
        ld l,e
        add hl,bc
        dec hl
        push de
        push bc
        ex de,hl
        call getc
        pop bc
        pop de
        cp " "
        jr nz,.w
        dec bc
        jr .trim
.w:     call widths
        ex de,hl
        ld hl,(MAXW)
        or a
        sbc hl,de
        jr nc,.pos
        ld hl,0
.pos:   pop af
        dec a
        jr nz,.r
        srl h
        rr l
.r:     ld b,h
        ld c,l
        ret

; HL = a position on line CL: HL = its x from the text's left
xof:    push hl
        ld hl,(CL)
        call xstart
        ld hl,(CL)
        push bc
        call start              ; DE = the line's start
        pop bc
        pop hl
        push bc
        or a
        sbc hl,de
        ld b,h
        ld c,l
        call widths
        pop bc
        add hl,bc
        ret

; HL = a line, BC = x from the text's left: DE = the position there (the nearest; on the line)
posat:  push bc
        push hl
        call xstart             ; BC = its left
        pop hl
        ex (sp),hl              ; HL = x, (sp) = line
        or a
        sbc hl,bc
        jr nc,.x
        ld hl,0
.x:     ex (sp),hl              ; HL = line, (sp) = x
        push hl
        call extent             ; DE = start, BC = characters
        pop hl
        inc hl                  ; a wrapped line ends before the next one's first
        push de
        ld de,(NL)
        or a
        sbc hl,de
        pop de
        jr nc,.last
        ld h,d                  ; the one after the line's characters
        ld l,e
        add hl,bc
        push de
        push bc
        ex de,hl
        call getc
        pop bc
        pop de
        cp CR
        jr z,.last
        ld a,b
        or c
        jr z,.last
        dec bc
.last:  pop hl                  ; x
.w:     ld a,b
        or c
        ret z
        call charw
        push af
        srl a
        ld (TMP),a
        ld a,h
        or a
        jr nz,.on
        ld a,(TMP)
        cp l
        jr c,.on
        jr z,.on
        pop af
        ret                     ; left of its middle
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

; EFF, EFFMIX: the style the menus and the toolbar show
effect: xor a
        ld (EFFMIX),a
        call range
        jr nz,.sel
        ld hl,(CUR)
        call alignat
        push af
        ld a,(CURSTY)
        ld l,a
        ld h,STYF/256
        pop af
        or (hl)
        ld (EFF),a
        ret
.sel:   ld de,(SELA)
        ld hl,(SELB)
        or a
        sbc hl,de
        ld (CNT),hl
        call getl
        and 3
        ld h,a                  ; H = the size
        ld l,$1C                ; L = what all have
.l:     call busy
        call getl
        ld b,a
        and l
        ld l,a
        ld a,b
        and 3
        cp h
        jr z,.s
        ld a,1
        ld (EFFMIX),a
        ld a,l                  ; mixed, and nothing shared: it can change no more
        or a
        jr z,.done
.s:     inc de
        push hl
        ld hl,(CNT)
        dec hl
        ld (CNT),hl
        ld a,h
        or l
        pop hl
        jr nz,.l
.done:  push hl
        ld hl,(SELA)
        call alignat
        pop hl
        or h
        or l
        ld (EFF),a
        ret

; CURSTY from the letter before the caret, or, first in its paragraph, the one after
cursty: ld hl,(CUR)
        ld a,h
        or l
        jr z,.at
        dec hl
        ld d,h
        ld e,l
        call getc
        cp CR
        jr nz,.got
.at:    ld de,(CUR)
        call getc
.got:   cp CR                   ; a return: its paragraph mark's
        ld a,c
        jr nz,.set
        ld l,c
        ld h,RMARK/256
        ld a,(hl)
.set:   ld (CURSTY),a
        ret
