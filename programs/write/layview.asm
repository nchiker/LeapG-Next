; Write: layout and view (code page 1, slot 5): the lines laid out, the rows shown, what changed, and their painting.
; Its entry points are called through the doors in layout.asm.

; ---- layout ----------------------------------------------------------------------------------------------------------
_layout0:ld hl,0
        call layout
        jp paginate
_relayout:
        call relay_
        jp paginate
; which lines start a page, and how many pages (NPG). A page takes what fits its height; a paragraph that asks ends it.
paginate:
        ld a,(PAGE)
        or a
        ld hl,PGH_LET
        jr z,.p
        ld hl,PGH_A4
.p:     ld (.max+1),hl
        ld hl,1
        ld (NPG),hl
        dec hl
        ld (PGL),hl             ; the block's first line
        ld d,h
        ld e,l                  ; DE = how high the page is so far (0 only before the first line)
        ld c,l                  ; C = the byte of the line before (its break)
.blk:   push de
        push bc
        ld hl,(PGL)
        call linerec
        inc hl
        inc hl
        push hl
        ld hl,(NL)
        ld de,(PGL)
        or a
        sbc hl,de               ; lines left
        ld a,h
        or a
        ld a,64
        jr nz,.cnt
        ld a,l
        cp 64
        jr c,.cnt
        ld a,64
.cnt:   pop hl
        pop bc
        pop de
        ld b,a
        xor a
        ld (PGCH),a
.l:     ld a,(hl)
        and $FF-LH_PAGE
        ld ixl,a
        ld a,d
        or e
        jr z,.first
        bit 7,c
        jr nz,.new
        call .units
        add a,e
        ld e,a
        jr nc,.sum
        inc d
.sum:   push hl
.max:   ld hl,PGH_LET
        or a
        sbc hl,de
        pop hl
        jr nc,.same
.new:   push hl
        ld hl,NPG
        call incw
        pop hl
        ld a,ixl
        or LH_PAGE
        ld ixl,a
.first: call .units
        ld e,a
        ld d,0
.same:  ld a,ixl
        ld c,a
        cp (hl)
        jr z,.u
        ld (hl),a
        ld a,1
        ld (PGCH),a
.u:     inc hl
        inc hl
        inc hl
        inc hl
        djnz .l
        ld a,(PGCH)
        or a
        jr z,.next
        push de                 ; the block back to its page
        push bc
        ld hl,(LBASE)
        call lineaddr
        ld de,LCACHE
        ld bc,256
        call topage
        pop bc
        pop de
.next:  ld hl,(PGL)
        push bc
        ld bc,64
        add hl,bc
        ld (PGL),hl
        ld bc,(NL)
        or a
        sbc hl,bc
        pop bc
        jp c,.blk
        ret
; IXL = the line's height byte, HL -> it: A = its units. Keeps DE, HL.
.units: ld a,ixl
        and LH_UNITS
        ret nz
        push de
        push hl
        dec hl
        ld d,(hl)
        dec hl
        ld e,(hl)
        call picunits
        pop hl
        pop de
        ret
PGL:    dw 0
PGCH:   db 0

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
.line:  call _oneline
        ld a,(NBUF)
        cp 128
        call z,flushl
        call keepline
        ld a,(ONEL)
        or a
        jp nz,flushl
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
        ld a,(PRUL)
        call currul
        ld de,(LSTART)
        call ispic              ; a picture's line: 0 units, its height is its own
        ld e,0
        jr z,.spic
        ld a,(LSIZE)
        call unitsof
        ld e,a
        ld a,(CRB+2)            ; spacing: one, one and a half, two
        or a
        ld a,e
        jr z,.sp1
        ld a,(CRB+2)
        cp 2
        ld a,e
        jr z,.sp2
        srl a
        add a,e
        jr .sp1
.sp2:   add a,a
.sp1:   ld e,a
.spic:  ld a,(ONER)             ; a paragraph's last line, and it asks for a page break
        or a
        jr z,.nbk
        ld a,(CRB+RULFLAG)
        and 1
        jr z,.nbk
        set 7,e
.nbk:   ld (hl),e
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
_oneline:ld (LSTART),de
        xor a
        ld (LSIZE),a
        ld (SPSIZE),a
        ld (ONEL),a
        ld (ONER),a
        ld hl,0
        ld (SPACEP),hl
        ld a,(PRUL)
        call lgeom
        ld hl,(LEND)
        ld bc,(LMARG)
        or a
        sbc hl,bc
        push hl
        pop iy                  ; IY = the room left
.c:     call busy
        ld hl,(LEN)
        or a
        sbc hl,de
        jp z,.atend
        call ispic
        jr nz,.text
        ld hl,(LSTART)          ; a picture is a line of its own: the line before it ends
        or a
        sbc hl,de
        ret nz
        inc de
        ld hl,(LEN)
        or a
        sbc hl,de
        jr z,.picend
        call getc               ; a return after it belongs to its line
        cp CR
        ret nz
        jp .r1
.picend:ld a,1
        ld (ONEL),a
        ret
.text:  call getl               ; A = font, C = char
        ld b,a
        ld a,c
        cp CR
        jp z,.ret
        cp 9
        jr z,.tab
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
        call fpage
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
        jp .c
; a tab: to the next stop, and like a blank it can hang over the edge and be broken after
.tab:   push de
        ld hl,(LEND)
        push iy
        pop de
        or a
        sbc hl,de               ; where it stands
        push hl
        call tabstop
        pop de
        or a
        sbc hl,de               ; its width
        ex de,hl
        push iy
        pop hl
        or a
        sbc hl,de
        jr nc,.tab1
        ld hl,0
.tab1:  push hl
        pop iy
        pop de
        jr .sp2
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
relay_: ld a,(LTRUNC)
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
.line:  call _oneline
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

; EFF, EFFMIX: the style the menus and the toolbar show
_effect: xor a
        ld (EFFMIX),a
        call range
        jr nz,.sel
        ld hl,(CUR)
        call alignat
        push af
        ld a,(CURSTY)
        ld l,a
        ld h,STYX/256
        ld a,(hl)
        ld (EFFF),a
        xor a
        ld (EFFFM),a
        ld h,STYF/256
        pop af
        or (hl)
        ld (EFF),a
        ld hl,(CUR)
        jp .spc
.sel:   ld de,(SELA)
        ld hl,(SELB)
        or a
        sbc hl,de
        ld (CNT),hl
        xor a
        ld (EFFFM),a
.skip:  call ispic              ; pictures have no style
        jr nz,.first
        inc de
        ld hl,(CNT)
        dec hl
        ld (CNT),hl
        ld a,h
        or l
        jr nz,.skip
        dec de
.first: call getl
        and 3
        ld h,a                  ; H = the size
        ld l,$1C                ; L = what all have
        ld a,(GFACE)
        ld (EFFF),a
.l:     call busy
        call ispic
        jr z,.s
        call getl
        ld b,a
        and l
        ld l,a
        push bc
        ld a,(EFFF)             ; the typeface of the first, and the outline and shadow all have
        ld c,a
        ld a,(GFACE)
        xor c
        and 3
        jr z,.tf
        ld a,1
        ld (EFFFM),a
.tf:    ld a,(GFACE)
        or 3
        and c
        ld (EFFF),a
        pop bc
        ld a,b
        and 3
        cp h
        jr z,.s
        ld a,1
        ld (EFFMIX),a
        ld a,(EFFFM)            ; mixed, and nothing shared: it can change no more
        dec a
        jr nz,.s
        ld a,(EFFF)
        and 12
        or l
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
        ld hl,(SELA)
.spc:   call rulat
        call currul
        ld a,(CRB+2)
        ld (ESPC),a
        ret

; CURSTY from the letter before the caret, or, first in its paragraph, the one after
_cursty: ld hl,(CUR)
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
.set:   cp PICATT
        jr nz,.sty
        ld a,DEFATT
.sty:   ld (CURSTY),a
        ret

; Write: the rows on the screen, what changed on them, what the chip can move, and the rows' painting (resident).
_findcl: ld a,(DRAGON)
        cp 4
        jr nz,.c
        ld a,(DMOVED)
        or a
        jr z,.c
        ld hl,(DROPP)          ; where the caret shows: dragged text's new place, or the caret
        ld a,h
        and l
        inc a
        jr nz,.d
.c:     ld hl,(CUR)
.d:     ld (CARET),hl
        call lineof
        ld (CL),hl
        ret

; NEW = what row RI shows: line RLINE at RY; or, past the last row, nothing
rowsig: ld hl,NEW
        ld de,NEW+1
        ld bc,SIGLEN-1
        ld (hl),0
        ldir
        ld a,(RI)
        ld hl,NR
        cp (hl)
        ret nc
        call rowinfo
        ld a,(RY)
        ld (NEW),a
        ld a,(RH)
        ld (NEW+1),a
        ld hl,(RAA)
        ld (NEW+2),hl
        ld hl,(RBB)
        ld (NEW+4),hl
        ld hl,$FFFF             ; the caret, from the line's first
        ld de,(RLINE)
        push hl
        ld hl,(CL)
        or a
        sbc hl,de
        pop hl
        jr nz,.c
        ld hl,(CARET)
        ld de,(RST)
        or a
        sbc hl,de
.c:     ld (NEW+6),hl
        ld hl,(RLINE)
        call xstart
        ld (NEW+8),bc
        ld a,(LRUL)
        ld (NEW+14),a
        ld a,(LJP)
        ld (NEW+15),a
        ; a hash of the text and the attributes, the return with them
        ld hl,(RLINE)
        inc hl
        ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        ld de,(LEN)
        jr nc,.e
        call start
.e:     ex de,hl                ; HL = the line's end
        ld de,(RST)
        or a
        sbc hl,de
        ld b,h
        ld c,l                  ; BC = its length
        ld (NEW+10),bc
        call hashtext           ; HL, IY
        push hl                 ; what the row shows of the pages: the page bits, and in a gap the numbers
        push iy
        ld hl,(RLINE)
        call pagesig            ; DE
        pop iy
        pop hl
        ld a,l
        xor e
        ld l,a
        ld a,h
        xor d
        ld h,a
        ld (NEW+12),hl
        push iy                 ; (folded into the selection's high byte and the length's)
        pop de
        ld a,(NEW+11)
        xor d
        ld (NEW+11),a
        ld a,(NEW+3)
        xor e
        ld (NEW+3),a
        ret
; HL = a line: DE = what its row says of the pages (its page bits, its page, the count)
pagesig:call lineflags
        and LH_PAGE|LH_BREAK
        ld b,a
        ld a,(RGAP)
        ld c,a
        ld a,(RFOOT)
        or c
        or b
        ld d,a
        ld e,a
        ret z
        call pageof             ; DE = its page
        ld a,(NPG)
        rrca
        rrca
        rrca
        xor b
        xor d
        ld d,a
        ld a,h
        or l
        ret z
        dec hl
        call lineflags          ; the break before it asked for, or not
        inc hl
        and LH_BREAK
        rlca
        xor d
        ld d,a
        ret

; DE = a position, BC = how many: HL = a hash of the characters and attributes, IY = a second one (the sum of the sums)
hashtext:
        ld hl,0
        ld iy,0
.h:     ld a,b
        or c
        ret z
        call busy
        push bc
        call getc
        call hmix
        ld a,c
        call hmix
        pop bc
        inc de
        dec bc
        jr .h
; A into HL (turned left, added) and HL into IY
hmix:   add hl,hl
        jr nc,.n
        inc l
.n:     add a,l
        ld l,a
        jr nc,.m
        inc h
.m:     ex de,hl
        add iy,de
        ex de,hl
        ret

; RI's row: RLINE, RY, RH, RST, RLN and the selection in it (RAA, RBB, from RST)
rowinfo:ld a,(RI)
        ld l,a
        ld h,0
        ld de,(TOP)
        add hl,de
        ld (RLINE),hl
        ld a,TY
        ld (RY),a
        ld a,(RI)
        or a
        jr z,.h
        ld b,a
        ld hl,(TOP)
.y:     push bc
        push hl
        call lineh
        ld hl,RY
        add a,(hl)
        ld (hl),a
        pop hl
        pop bc
        inc hl
        djnz .y
.h:     ld hl,(RLINE)
        call lineh
        ld (RH),a
        call gaps
        ld a,d
        ld (RGAP),a
        ld a,e
        ld (RFOOT),a
        ld hl,(RLINE)
        call extent
        ld (RST),de
        ld (RLN),bc
        call range
        ld hl,(SELA)
        call .clip
        ld (RAA),hl
        ld hl,(SELB)
        call .clip
        ld (RBB),hl
        ld de,(RAA)
        or a
        sbc hl,de
        ret nz
        ld (RAA),hl
        ld (RBB),hl
        ret
; HL = a position: HL = it from the line's first, 0 to its length and one (the return)
.clip:  ld de,(RST)
        or a
        sbc hl,de
        jr nc,.lo
        ld hl,0
.lo:    ld de,(RLN)
        inc de
        jp umin

; NR: how many lines from TOP fit (the first always)
_rows:   ld hl,(TOP)
        ld bc,0                 ; B = rows, C = units used
.l:     ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        jr nc,.done
        push hl
        push bc
        call lineh
        pop bc
        pop hl
        add a,c
        jr c,.done
        ld c,a
        ld a,b
        or a
        jr z,.take
        ld a,(AREAH)
        cp c
        jr c,.done
.take:  inc b
        inc hl
        ld a,b
        cp MAXR
        jr c,.l
.done:  ld a,b
        ld (NR),a
        ret

; HL = a line: HL = the first line that can be at the top with it still shown
fittop: ld a,(AREAH)
        ld c,a                  ; C = units left
        push hl
        call lineh
        ld b,a
        ld a,c
        sub b
        pop hl
        ret c
        ld c,a
.l:     ld a,h
        or l
        ret z
        dec hl
        push hl
        push bc
        call lineh
        pop bc
        pop hl
        ld b,a
        ld a,c
        sub b
        jr c,.back
        ld c,a
        jr .l
.back:  inc hl
        ret
; HL = the last TOP worth having
_lasttop:ld hl,(NL)
        dec hl
        jp fittop

; A = row: IX = its kept signature
sigat:  ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; x16
        ld de,SIGS
        add hl,de
        push hl
        pop ix
        ret

; every row as it is now (no painting asked)
_allsigs:call _findcl
        call _rows
        xor a
.r:     ld (RI),a
        call rowsig
        ld a,(RI)
        call sigat
        push ix
        pop de
        ld hl,NEW
        ld bc,SIGLEN
        ldir
        ld a,(RI)
        inc a
        cp MAXR
        jr c,.r
        ret

; after anything: the rows that changed, the toolbar, the scroll bar, the status line
_update: ld a,(MODE)
        or a
        ret nz
        call _findcl
        call _rows
        call _effect
        call shift              ; rows that only moved: by the chip
        ld a,255
        ld (FIRSTY),a
        xor a
        ld (LASTY),a
.r:     ld (RI),a
        call rowsig
        ld a,(RI)
        call sigat
        push ix
        pop hl
        ld de,NEW
        ld b,SIGLEN
.cmp:   ld a,(de)
        cp (hl)
        jr nz,.diff
        inc hl
        inc de
        djnz .cmp
        jr .next
.diff:  ld a,(RI)
        call sigat
        ld a,(COPIED)           ; (after a copy an old place is under a new row, or below them all)
        or a
        ld c,(ix+0)             ; where it was
        ld b,(ix+1)
        call z,.band
        ld a,(NEW)
        ld c,a
        ld a,(NEW+1)
        ld b,a
        call .band
        push ix
        pop de
        ld hl,NEW
        ld bc,SIGLEN
        ldir
.next:  ld a,(RI)
        inc a
        cp MAXR
        jr c,.r
        ld a,(COPIED)
        or a
        jr z,.one
        call newend             ; A = the foot of the last row now
        ld c,a
        ld a,(OLDEND)
        sub c
        jr c,.one
        ld b,a
        call .band
.one:   ld a,(LASTY)
        ld c,a
        ld a,(FIRSTY)
        ld b,a
        cp c
        call c,ui_band
        ; the toolbar
        call tbsig
        ld de,(TBSIG)
        or a
        sbc hl,de
        jr z,.sb
        add hl,de
        ld (TBSIG),hl
        ld b,TBY
        ld c,RULY
        call ui_band
        FARC 0, flags
.sb:    call curpara            ; another paragraph's ruler: the ruler again
        ld hl,RSHOWN
        cp (hl)
        jr z,.sb2
        ld (hl),a
        ld b,RULY
        ld c,TY
        call ui_band
.sb2:    call _lasttop            ; (line heights move the thumb too)
        ld (TMP),hl
        ld de,(SBSIG+4)
        or a
        sbc hl,de
        jp nz,.bar
        ld hl,(TOP)
        ld de,(SBSIG)
        or a
        sbc hl,de
        jp nz,.bar
        ld hl,(NL)
        ld de,(SBSIG+2)
        or a
        sbc hl,de
        jp z,.st
.bar:   ld hl,(TOP)
        ld (SBSIG),hl
        ld hl,(NL)
        ld (SBSIG+2),hl
        ld hl,(TMP)
        ld (SBSIG+4),hl
        ld ix,(WINP)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-10               ; the bar's own columns: draw then leaves the rows alone
        add hl,de
        push hl
        ld de,6
        add hl,de
        ex de,hl
        ld a,(AREAH)
        add a,TY
        ld c,a
        ld b,TY
        pop hl
        call K_INVWIN
.st:    jp _status
; C = a top, B = a height: into FIRSTY..LASTY
.band:  ld a,b
        or a
        ret z
        ld a,(FIRSTY)
        cp c
        jr c,.b1
        ld a,c
        ld (FIRSTY),a
.b1:    ld a,c
        add a,b
        ld hl,LASTY
        cp (hl)
        ret c
        ld (hl),a
        ret

; the status line, if what it says has changed
_status: ld hl,(MSG)             ; what must be said whatever else was
        ld a,(LTRUNC)
        or a
        jr z,.n1
        ld a,h
        or l
        jr nz,.n1
        ld hl,m_lines
.n1:    ld a,(RFULL)
        or a
        jr z,.n2
        xor a
        ld (RFULL),a
        ld hl,m_rulers
.n2:    ld a,(SFULL)
        or a
        jr z,.n4
        xor a
        ld (SFULL),a
        ld hl,m_styles
.n4:    ld a,h                  ; (a later message, "Not saved" say, goes first)
        or l
        jr nz,.n3
        ld a,(MFAIL)
        or a
        jr z,.n3
        ld hl,m_move
.n3:    ld (MSG),hl
        ld hl,(CL)              ; where the line starts: the column
        call start
        ld hl,(STLINE)
        or a
        sbc hl,de
        jr nz,.new
        ld hl,STSIG
        ld de,(CL)
        call .w
        jr nz,.new
        ld de,(CUR)
        call .w
        jr nz,.new
        ld de,(WORDS)
        call .w
        jr nz,.new
        ld de,(MSG)
        call .w
        jr nz,.new
        ld hl,(CL)
        call pageof
        ld hl,(STPG)
        or a
        sbc hl,de
        jr nz,.new
        ld hl,(STNPG)
        ld de,(NPG)
        or a
        sbc hl,de
        ret z
.new:   ld hl,(CL)
        call start
        ld (STLINE),de
        ld (STSIG),hl
        ld hl,(CUR)
        ld (STSIG+2),hl
        ld hl,(WORDS)
        ld (STSIG+4),hl
        ld hl,(MSG)
        ld (STSIG+6),hl
        ld hl,(CL)
        call pageof
        ld (STPG),de
        ld hl,(NPG)
        ld (STNPG),hl
.stb:   ld ix,(WINP)
        ld a,(ix+WIN_H)
        dec a
        ld c,a
        sub STH-1
        ld b,a
        jp ui_band
.w:     ld a,(hl)
        inc hl
        cp e
        jr nz,.no
        ld a,(hl)
        inc hl
        cp d
        ret
.no:    inc hl
        ret

; Rows that are on the screen already, at another height (the text scrolled, or a line came or went), are moved by the
; chip (K_SCROLL) and their signatures written for the new places. A block of rows that stand one under another, old and
; new alike but for the height, moved whole. COPIED = 1 if it was: update then knows the old places are covered.
shift:  xor a
        ld (COPIED),a
        ld hl,(TOP)             ; only where the lines on show can have moved
        ld de,(SBSIG)
        or a
        sbc hl,de
        jr nz,.may
        ld hl,(NL)
        ld de,(SBSIG+2)
        or a
        sbc hl,de
        ret z
.may:   ld ix,(WINP)            ; and the window is as it was painted
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,(LASTW)
        or a
        sbc hl,de
        ret nz
        ld a,(LASTH)
        cp (ix+WIN_H)
        ret nz
        xor a                   ; the first row that differs
.f:     ld (SHA),a
        ld hl,NR
        cp (hl)
        ret nc
        call newsig
        ld a,(SHA)
        call sigat
        ld a,(NEW)
        cp (ix+0)
        jr nz,.a
        call alike
        jr nz,.a
        ld a,(SHA)
        inc a
        jr .f
.a:                             ; that row or one after it: an old row elsewhere that shows the same
.anchor:ld a,(SHA)
        call newsig
        ld hl,(NEW+10)          ; (empty lines are all alike: they say nothing about where a block went)
        ld de,2
        or a
        sbc hl,de
        jr c,.nexta
        xor a
.k:     ld (SHK),a
        call sigat
        ld a,(NEW)
        cp (ix+0)
        jr z,.nextk             ; (where it is: nothing to move)
        call alike
        jr z,.got
.nextk: ld a,(SHK)
        inc a
        cp MAXR
        jr c,.k
.nexta: ld hl,SHA
        inc (hl)
        ld a,(hl)
        ld hl,NR
        cp (hl)
        jr c,.anchor
        ret
.got:   ld a,(ix+0)
        ld (SHY0),a             ; from
        ld c,a
        ld a,(NEW)
        ld (SHY1),a             ; to
        sub c
        ld (SHDY),a
        ld a,(NEW+1)
        ld (SHH),a
        ld a,1                  ; how far the two go on alike
        ld (SHN),a
.more:  ld a,(SHN)
        ld hl,SHK
        add a,(hl)
        cp MAXR
        jr nc,.go
        ld a,(SHN)
        ld hl,SHA
        add a,(hl)
        ld hl,NR
        cp (hl)
        jr nc,.go
        call newsig
        ld a,(SHN)
        ld hl,SHK
        add a,(hl)
        call sigat
        call alike
        jr nz,.go
        ld a,(NEW)
        sub (ix+0)
        ld hl,SHDY
        cp (hl)
        jr nz,.go
        ld a,(NEW+1)
        ld hl,SHH
        add a,(hl)
        ld (hl),a
        ld hl,SHN
        inc (hl)
        jr .more
.go:    ld a,(AREAH)            ; both inside the text's room
        add a,TY
        ld c,a
        ld a,(SHY0)
        ld hl,SHH
        add a,(hl)
        ret c
        ld b,a
        ld a,c
        cp b
        ret c
        ld a,(SHY1)
        add a,(hl)
        ret c
        ld b,a
        ld a,c
        cp b
        ret c
        ld c,TY                 ; the foot of the rows on the screen now
        xor a
.old:   push af
        call sigat
        ld a,(ix+1)
        or a
        jr z,.o
        add a,(ix+0)
        cp c
        jr c,.o
        ld c,a
.o:     pop af
        inc a
        cp MAXR
        jr c,.old
        ld a,c
        ld (OLDEND),a
        ld ix,(WINP)            ; left of the scroll bar, then the strip right of it
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-10
        add hl,de
        ex de,hl
        ld hl,0                 ; (the frame's columns are the same in every row: whole bytes)
        call .copy
        ret c
        ld ix,(WINP)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ld hl,-4
        add hl,de
        push hl
        push de
        call .copy
        pop de
        pop hl
        jr nc,.sigs
        ld a,(SHY1)
        ld b,a
        ld a,(SHH)
        add a,b
        ld c,a
        ld ix,(WINP)
        call K_INVWIN
.sigs:  ld a,1
        ld (COPIED),a
.s:     ld hl,SHN               ; the rows moved: as they are now
        dec (hl)
        ld a,(hl)
        ld hl,SHA
        add a,(hl)
        push af
        call newsig
        pop af
        call sigat
        push ix
        pop de
        ld hl,NEW
        ld bc,SIGLEN
        ldir
        ld a,(SHN)
        or a
        jr nz,.s
        ret
; HL = x0, DE = x1: the block from SHY0 to SHY1. Carry = not done.
.copy:  ld a,(SHY0)
        ld b,a
        ld a,(SHH)
        add a,b
        ld c,a
        ld a,(SHY1)
        ld ix,(WINP)
        jp K_SCROLL
; A = a row: NEW = what it shows now
newsig: ld (RI),a
        jp rowsig
; IX = a kept row: Z = it shows what NEW shows, wherever it stands
alike:  push ix
        pop hl
        inc hl
        ld a,(hl)               ; (no row: its height 0)
        or a
        jr z,.no
        ld de,NEW+1
        ld b,SIGLEN-1
.c:     ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz .c
        ret
.no:    or 1
        ret
; A = the foot of the last row as it is now
newend: ld a,(NR)
        or a
        ld a,TY
        ret z
        ld a,(NR)
        dec a
        call newsig
        ld a,(NEW)
        ld hl,NEW+1
        add a,(hl)
        ret
SHA:    db 0                    ; the row it goes to
SHK:    db 0                    ; the row it was
SHN:    db 0                    ; how many
SHY0:   db 0                    ; from, to, down by
SHY1:   db 0
SHDY:   db 0
SHH:    db 0
OLDEND: db 0
COPIED: db 0

; TOP moved so that the caret's line shows
_visible:call _findcl
        ld hl,(CL)
        ld de,(TOP)
        or a
        sbc hl,de
        jr c,.up
        ld hl,(CL)
        call fittop             ; the least TOP that shows it
        ex de,hl
        ld hl,(TOP)
        or a
        sbc hl,de
        ret nc
        ld (TOP),de
        ret
.up:    ld hl,(CL)
        ld (TOP),hl
        ret

; row RI
; the letters' height without the spacing (the room it adds is above them): RBASE from RH and the ruler set up
rbase:  ld a,(CRB+2)
        ld c,a
        ld a,(RH)
        dec c
        jr z,.three
        dec c
        jr nz,.base
        srl a
        jr .base
.three: add a,a                 ; h * 2 / 3
        ld b,0
.d3:    sub 3
        jr c,.d3e
        inc b
        jr .d3
.d3e:   ld a,b
.base:  ld (RBASE),a
        ret
; A = RBASE's size: 0-3
rbsize: ld a,(RBASE)            ; (units to size: 6 8 12 16)
        cp 8
        ld c,0
        jr c,.s0
        inc c
        cp 12
        jr c,.s0
        inc c
        cp 16
        jr c,.s0
        inc c
.s0:    ld a,c
        ret

; the row's picture (RST): its map read from its first page. A colour that is not the desk's own is a checkerboard of two
; of them: PMIX, and at NEWBUF two tables that turn a byte of the picture into a byte of the screen, the first for even
; lines (the left dot takes the first colour, the right the second), 256 on the one for odd lines (the other way round)
picmix: ld de,(RST)
        call getc
        call picent             ; IX
        ld a,(ix+0)
        ld (MVB),a
        ld a,255
        ld (MVB+3),a
        ld hl,PICMAP
        ld (MVB+1),hl
        ld hl,IOBUF
        ld (MVB+4),hl
        ld hl,16
        ld (MVB+6),hl
        call kmove
        ld hl,IOBUF
        xor a                   ; n * $11 = the desk's own colour n
.same:  cp (hl)
        jr nz,.mix
        inc hl
        add a,$11
        jr nc,.same             ; (after $FF)
        xor a
        ld (PMIX),a
        ret
.mix:   ld a,1
        ld (PMIX),a
        ld ix,(WINP)
        ld a,(PY0)
        add a,(ix+WIN_Y)
        ld (PIXTOP),a
        ld a,(PY1)
        add a,(ix+WIN_Y)
        ld (PIXTOP+1),a
        ld de,NEWBUF
        call .tab
        ld hl,IOBUF             ; the two of each the other way round: the odd lines'
        ld b,16
.swap:  ld a,(hl)
        rrca
        rrca
        rrca
        rrca
        ld (hl),a
        inc hl
        djnz .swap
.tab:   ld hl,IOBUF             ; 256 bytes to DE
.p:     ld a,(hl)
        and $F0
        ld c,a
        push hl
        ld hl,IOBUF
        ld b,16
.q:     ld a,(hl)
        and $0F
        or c
        ld (de),a
        inc hl
        inc de
        djnz .q
        pop hl
        inc hl
        ld a,l
        cp (IOBUF+16)&255
        jr nz,.p
        ret

drawrow:xor a
        ld (PRN),a
        call rowinfo
        ld a,(RGAP)             ; the page's marks and gaps, then the letters' room
        ld b,a
        ld a,(RFOOT)
        or b
        jr nz,.deco
        ld hl,(RLINE)
        call lineflags
        and LH_PAGE
        jr z,.nodeco
.deco:  call deco
.nodeco:ld a,(RGAP)
        ld b,a
        ld a,(RY)
        add a,b
        ld (RY),a
        ld a,(RFOOT)
        add a,b
        ld b,a
        ld a,(RH)
        sub b
        ld (RH),a
        ld hl,(RLINE)
        call lsetup
        call rbase
        ld de,(RST)
        ld a,(RLN)
        or a
        jr z,.words
        call ispic
        jr nz,.words
        call picmix
        call picrow
        jp drawrow.marks
.words: ; the selection's ground
        ld hl,(RBB)
        ld de,(RAA)
        or a
        sbc hl,de
        jr z,.text
        ld hl,(RAA)
        call xat
        push hl                 ; its left
        ld hl,(RBB)
        call xat
        ld de,(RBB)             ; the return chosen too: a small box for it
        push hl
        ld hl,(RLN)
        or a
        sbc hl,de
        pop hl
        jr nc,.w
        ld de,6
        add hl,de
.w:     pop de                  ; DE = left, HL = right
        or a
        sbc hl,de
        jr z,.text
        jr c,.text
        push hl                 ; width
        ld hl,TX
        add hl,de
        pop de
        ld a,(RY)
        ld c,a
        ld a,(RH)
        ld b,a
        ld a,8
        call ui_fill
.text:
; the line set up, RST, RLN, RAA, RBB: its runs, drawn (or, PRN, printed)
runs:   ld hl,0
        ld (RK),hl
        call xreset
        ; runs of one style, in or out of the selection; a tab ends one, and a widened blank
.run:   ld hl,(RK)
        ld de,(RLN)
        or a
        sbc hl,de
        jp nc,drawrow.marks
        ld hl,(RST)
        ld de,(RK)
        add hl,de
        ex de,hl
        call getc
        cp 9
        jr nz,.ink
        call xstep
        ld hl,RK
        call incw
        jr .run
.ink:   ld hl,(RK)
        call drawrow.style      ; A = style and F_INVERSE
        ld (RF),a
        ld a,(GFACE)
        ld (RFACE),a
        call xcur
        ld (RX),hl
        ld a,1
        ld (RN),a
        ld hl,(RST)
        ld de,(RK)
        add hl,de
        ex de,hl
        call getc
        ld c,a
        call xstep
.more:  ld a,c                  ; C = the run's last character
        cp " "
        jr nz,.m1
        ld a,(LJ)
        or a
        jr nz,.go
        ld a,(PRN)              ; printing: a word at a time, each where it stands (underlined runs stay whole)
        or a
        jr z,.m1
        ld a,(RF)
        and F_ULINE
        jr z,.go
.m1:    ld hl,(RK)
        ld a,(RN)
        ld e,a
        ld d,0
        add hl,de
        ld de,(RLN)
        or a
        sbc hl,de
        add hl,de
        jr nc,.go
        push hl
        call drawrow.style
        pop hl
        ld e,a
        ld a,(RF)
        cp e
        jr nz,.go
        ld a,(GFACE)
        ld e,a
        ld a,(RFACE)
        cp e
        jr nz,.go
        ld de,(RST)
        add hl,de
        ex de,hl
        call getc
        cp 9
        jr z,.go
        ld c,a
        call xstep
        ld hl,RN
        inc (hl)
        ld a,(hl)
        cp 250
        jr c,.more
.go:    ld hl,(RST)             ; the run's characters to RUNBUF
        ld de,(RK)
        add hl,de
        ex de,hl
        ld hl,RUNBUF
        ld a,(RN)
        ld b,a
.cp:    call getc
        ld (hl),a
        inc hl
        inc de
        djnz .cp
        ld a,(PRN)
        or a
        jr z,.screen
        call prrun
        jr .done
.screen:ld hl,RUNBUF
        ld (GA+4),hl
        ld a,(RN)
        ld (GA+6),a
        ld ix,(WINP)
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld de,TX
        add hl,de
        ld de,(RX)
        add hl,de
        ld (GA),hl
        ; the letters' foot on the line's: down by (line's ascent - theirs + 1) / 2 units
        call rbsize
        ld c,a
        ld b,0
        ld hl,t_asc
        add hl,bc
        ld a,(RF)
        and 3
        ld c,a
        ld a,(hl)
        ld hl,t_asc
        add hl,bc
        sub (hl)
        inc a
        srl a
        ld hl,RBASE
        sub (hl)
        ld hl,RH
        add a,(hl)              ; + what the spacing adds
        ld hl,RY
        add a,(hl)
        add a,(ix+WIN_Y)
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld a,(RFACE)
        ld e,a
        ld a,(RF)
        or F_BARE
        call G_XTEXT
.done:  ld hl,(RK)
        ld a,(RN)
        ld e,a
        ld d,0
        add hl,de
        ld (RK),hl
        jp .run
drawrow.marks:
        ld a,(PRN)
        or a
        ret nz
        ld a,(MARKS)
        or a
        call nz,marks
drawrow.caret: ld hl,(RLINE)
        ld de,(CL)
        or a
        sbc hl,de
        ret nz
        ld hl,(CARET)
        ld de,(RST)
        or a
        sbc hl,de
        jr nc,.ci
        ld hl,0
.ci:    call xat
        ld a,(LTRUNC)           ; (past the lines that are shown: not past the text's edge)
        or a
        jr z,.cx
        ld de,(MAXW)
        call umin
.cx:    ld de,TX-1
        add hl,de
        ld a,(RY)
        ld c,a
        ld a,(RH)
        ld b,a
        ld de,2
        ld a,0
        jp ui_fill
; HL = a character of the row: A = its style, with F_INVERSE if it is chosen. Keeps BC.
drawrow.style:
        push bc
        push hl
        ld de,(RST)
        add hl,de
        ex de,hl
        call getc
        cp CR
        ld a,c
        jr nz,.st
        ld h,RMARK/256
        ld l,c
        ld a,(hl)
.st:    ld l,a
        ld h,STYX/256
        ld a,(hl)
        ld (GFACE),a
        ld h,STYF/256
        ld c,(hl)
        pop hl
        ld de,(RAA)
        or a
        sbc hl,de
        add hl,de
        jr c,.no
        ld de,(RBB)
        or a
        sbc hl,de
        jr nc,.no
        ld a,c
        or F_INVERSE
        pop bc
        ret
.no:    ld a,c
        pop bc
        ret

; the row's tabs (arrows) and its paragraph mark, where Show marks asks
marks:  ld a,8
        call G_SETCOL
        ld a,(RY)
        ld hl,RH
        add a,(hl)
        ld l,a
        ld h,0
        ld ix,(WINP)
        ld e,(ix+WIN_Y)
        ld d,h
        add hl,de
        add hl,hl               ; screen lines: the row's foot
        ld de,-12
        add hl,de
        ld (MKY),hl
        call xreset
        ld bc,0
.t:     ld hl,(RLN)
        or a
        sbc hl,bc
        jr z,.end
        ld hl,(RST)
        add hl,bc
        ex de,hl
        push bc
        call getc
        pop bc
        cp 9
        jr nz,.n
        push bc
        push de
        call xcur
        ld (MKX),hl
        call mbox
        dw 1,6,7,1
        call mbox
        dw 5,4,2,5
        pop de
        pop bc
.n:     push bc
        call xstep
        pop bc
        inc bc
        jr .t
.end:   ld hl,(RST)             ; a paragraph's end: a return after the line, or the text's end
        ld de,(RLN)
        add hl,de
        ld de,(LEN)
        or a
        sbc hl,de
        add hl,de
        jr nc,.mark
        ex de,hl
        call getc
        cp CR
        ret nz
.mark:  call xcur
        ld (MKX),hl
        call mbox
        dw 2,1,3,4
        call mbox
        dw 4,1,1,10
        call mbox
        dw 6,1,1,10
        call mbox
        dw 4,1,3,1
        ret
; inline: dw x, y, width, height, from (MKX + TX, MKY) in the window's x and screen lines; filled in the colour set
mbox:   pop hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ld hl,(MKX)
        add hl,de
        ld de,TX
        add hl,de
        ld ix,(WINP)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ld (GA),hl
        pop hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ld hl,(MKY)
        add hl,de
        ld (GA+2),hl
        pop hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (GA+4),de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (GA+6),de
        push hl
        jp G_FILLN
prrun:  FARC 2, _prrun
        ret
; HL = a line: printed
_prline1:
        ld (RLINE),hl
        call lunits
        ld (RH),a
        call lsetup
        call rbase
        ld hl,(LNS)
        ld (RST),hl
        ld hl,(LNC)
        ld (RLN),hl
        ld a,h
        or l
        ret z
        ld hl,0
        ld (RAA),hl
        ld (RBB),hl
        call rbsize
        FARC 2, prbegin
        call runs
        FARC 2, prflush
        ret
MKX:    dw 0
MKY:    dw 0

; Carry = only the scroll bar's own columns are being painted, within its height: no row need be drawn (the bar lies over
; whatever a row would put there)
baronly:ld ix,(WINP)
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        add hl,de
        ld de,-10
        add hl,de
        ex de,hl                ; DE = the bar's left
        ld hl,(PCL)
        or a
        sbc hl,de
        jr c,.no
        ld hl,6
        add hl,de
        ld de,(PCR)
        or a
        sbc hl,de
        jr c,.no
        ld a,(PY0)
        cp TY
        jr c,.no
        ld a,(AREAH)
        add a,TY
        ld hl,PY1
        cp (hl)
        jr c,.no
        scf
        ret
.no:    or a
        ret
PCL:    dw 0                    ; the screen's x being painted
PCR:    dw 0


_drawbody:
        call _findcl
        call _rows
        call K_PAINTING         ; B to C of the screen: from the window's top
        ld (PCL),hl
        ld (PCR),de
        ld ix,(WINP)
        ld a,b
        sub (ix+WIN_Y)
        jr nc,.p0
        xor a
.p0:    ld (PY0),a
        ld a,c
        sub (ix+WIN_Y)
        jr nc,.p1
        xor a
.p1:    ld (PY1),a
        call baronly
        jp c,.bar
        ld a,TY                 ; A = the row's top
        ld (RY),a
        xor a
        ld (RI),a
.r:     ld a,(RI)
        ld hl,NR
        cp (hl)
        jr nc,.bar
        ld l,a
        ld h,0
        ld de,(TOP)
        add hl,de
        call lineh
        ld c,a
        ld a,(RY)
        ld b,a                  ; B = its top, C = its height
        add a,c
        ld (RY),a
        ld hl,PY0
        cp (hl)
        jr c,.skip              ; wholly above what is painted
        jr z,.skip
        ld a,(PY1)
        cp b
        jr c,.bar               ; and below it: so are the rest
        jr z,.bar
        ld a,(RY)
        push af
        call drawrow
        pop af
        ld (RY),a
.skip:  ld hl,RI
        inc (hl)
        jr .r
.bar:   ld hl,(NL)
        ld (UI_TOTAL),hl
        ld hl,(TOP)
        ld (UI_FIRST),hl
        call _lasttop
        ex de,hl
        ld hl,(NL)
        or a
        sbc hl,de
        ld (UI_SHOWN),hl
        ld ix,(WINP)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-10
        add hl,de
        ld a,(AREAH)
        ld b,a
        ld c,TY
        call ui_bar
        FARC 0, chrome
        ret

