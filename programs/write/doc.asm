; Write's document store (resident). The text lives in the program's data pages, a (character, attribute) pair each:
; 4096 to a page. No page is ever shown for it: K_MOVE (DMA) brings pieces to the data and takes them back, so code in any
; overlay may call these. The end of the text always holds a return (the end's paragraph ruler), so searches need no
; bound. An attribute is an index: of a style (STYF) for a character, of a ruler (RMARK, RALN) for a return.

; ---- K_MOVE ---------------------------------------------------------------------------------------------------------
; MVB filled: moved. Keeps every register but AF
kmove:  push bc
        push de
        push hl
        push ix
        push iy
        ld hl,MVB
        call K_MOVE
        pop iy
        pop ix
        pop hl
        pop de
        pop bc
        ret

; HL = a position: A = its page, DE = its offset there. Keeps BC, HL.
docaddr:ld a,h
        and $0F
        ld d,a
        ld e,l
        sla e
        rl d
        ld a,h
        rrca
        rrca
        rrca
        rrca
        and $0F
        add a,DOCP
        ret

inval:  ld a,$FF
        ld (CHI),a
        ret

; DE = from, HL = to (positions), BC = how many characters: moved, overlaps right
docmove:ld a,b
        or c
        ret z
        push hl
        ex de,hl
        call docaddr            ; from
        ld (MVB),a
        ld (MVB+1),de
        pop hl
        call docaddr            ; to
        ld (MVB+3),a
        ld (MVB+4),de
        ld h,b
        ld l,c
        add hl,hl
        ld (MVB+6),hl
        call kmove
        jp inval

; DE = the position, BC = how many, HL = a buffer in the data: the pairs to it
dget:   ld a,b
        or c
        ret z
        ld (MVB+4),hl
        ld a,255
        ld (MVB+3),a
        ex de,hl
        call docaddr
        ld (MVB),a
        ld (MVB+1),de
        ld h,b
        ld l,c
        add hl,hl
        ld (MVB+6),hl
        jp kmove

; HL = a buffer of pairs, DE = the position, BC = how many: into the document
dput:   ld a,b
        or c
        ret z
        ld (MVB+1),hl
        ld a,255
        ld (MVB),a
        ex de,hl
        call docaddr
        ld (MVB+3),a
        ld (MVB+4),de
        ld h,b
        ld l,c
        add hl,hl
        ld (MVB+6),hl
        call kmove
        jp inval

; DE = a position: A = its character, C = its attribute. Keeps B, DE, HL.
getc:   push hl
        ld a,(CHI)
        cp d
        call nz,cfill
        ld a,e
        add a,a
        ld l,a
        ld a,DCACHE/256
        adc a,0
        ld h,a
        ld a,(hl)
        inc l
        ld c,(hl)
        pop hl
        ret
cfill:  push bc
        push de
        ld a,d
        ld (CHI),a
        ld e,0
        ex de,hl
        call docaddr            ; the block's first
        ld (MVB),a
        ld (MVB+1),de
        ld a,255
        ld (MVB+3),a
        ld hl,DCACHE
        ld (MVB+4),hl
        ld hl,512
        ld (MVB+6),hl
        call kmove
        pop de
        pop bc
        ret

; DE = a position: A = its style as it was in WRI1 (the font byte; on a return or the end also the alignment in bits
; 5-6), C = its character. Keeps B, DE, HL.
getl:   push hl
        call getc
        ld l,c
        cp CR
        jr z,.ret
        ld h,STYF/256
        ld c,a
        ld a,(hl)
        pop hl
        ret
.ret:   ld h,RALN/256
        ld a,(hl)
        rrca
        rrca
        rrca
        and ALMASK
        push bc
        ld c,a
        ld h,RMARK/256
        ld l,(hl)
        ld h,STYF/256
        ld a,(hl)
        or c
        pop bc
        ld c,CR
        pop hl
        ret

; DE = a place, BC = how many (up to CAP): the first of [DE, DE+BC) ... moved as a block to the end of the region, the
; rest of the region closing up: rotl = [DE, ROTE) left by BC. rotr = right by BC (the last BC come to the front). Both
; through the scratch page, 4096 characters at a time.
; DE = the region's start, HL = its end, BC = by how many
rotl:   ld (ROTS),de
        ld (ROTE),hl
        ld (ROTD),bc
.l:     call chunk              ; BC = ROTK = min(4096, what is left)
        ret z
        ld de,(ROTS)
        ld hl,0
        call toscr              ; the first k aside
        ld hl,(ROTE)            ; the rest down by k
        ld de,(ROTS)
        or a
        sbc hl,de
        ld bc,(ROTK)
        or a
        sbc hl,bc
        ld b,h
        ld c,l                  ; BC = how many stay
        ld hl,(ROTK)
        add hl,de
        ex de,hl                ; DE = from, HL = to
        call docmove
        ld hl,(ROTE)
        ld bc,(ROTK)
        or a
        sbc hl,bc
        ex de,hl
        ld hl,0
        call fromscr            ; and they go to the end
        jr .l
; the next chunk: ROTK = min(4096, ROTD), taken off; BC = it; Z = none
chunk:  ld hl,(ROTD)
        ld a,h
        or l
        ret z
        ld de,4096
        or a
        sbc hl,de
        jr nc,.full
        add hl,de
        ex de,hl
        ld hl,0
.full:  ld (ROTD),hl
        ld (ROTK),de
        ld b,d
        ld c,e
        or 1
        ret
; DE = a position, HL = an offset in the scratch page, BC = characters: copied there
toscr:  ld (MVB+4),hl
        ld a,SCRP
        ld (MVB+3),a
        ex de,hl
        call docaddr
        ld (MVB),a
        ld (MVB+1),de
        ld h,b
        ld l,c
        add hl,hl
        ld (MVB+6),hl
        jp kmove
; HL = an offset in the scratch page, DE = a position, BC = characters: copied back
fromscr:ld (MVB+1),hl
        ld a,SCRP
        ld (MVB),a
        ex de,hl
        call docaddr
        ld (MVB+3),a
        ld (MVB+4),de
        ld h,b
        ld l,c
        add hl,hl
        ld (MVB+6),hl
        call kmove
        jp inval

; ---- pieces between a page and the data: HL = offset in the page, DE = a buffer, BC = bytes, A = page -------------------
topage: ld (MVB+3),a
        ld (MVB+4),hl
        ld a,255
        ld (MVB),a
        ld (MVB+1),de
        ld (MVB+6),bc
        jp kmove
frompage:
        ld (MVB),a
        ld (MVB+1),hl
        ld a,255
        ld (MVB+3),a
        ld (MVB+4),de
        ld (MVB+6),bc
        jp kmove

; ---- the clipboard by way of the scratch page, shown in slot 5 for the call -------------------------------------------
scrshow:ld a,SCRP
        jp K_BANK
scrhide:push af
        ld a,(OVL)
        call K_BANK
        pop af
        ret

; ---- the tables: styles and rulers (docs/API7.md, "Write") ---------------------------------------------------------
; A = a ruler: RBUF = its 32 bytes
getrul: ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,TABRUL
        add hl,de
        ld de,RBUF
        ld bc,32
        ld a,TABP
        jp frompage
; A = a ruler: RBUF written there, its caches set
putrul: ld c,a
        ld b,0
        ld hl,RMARK
        add hl,bc
        push af
        ld a,(RBUF)
        ld (hl),a
        ld hl,RALN
        add hl,bc
        ld a,(RBUF+1)
        ld (hl),a
        pop af
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,TABRUL
        add hl,de
        ld de,RBUF
        ld bc,32
        ld a,TABP
        jp topage

; B = a font byte: A = a style with it (found, else added). Keeps BC, DE, HL.
findsty:push hl
        push de
        ld l,b
        ld h,STYF/256
        ld a,(NSTY)
        ld e,a
        ld a,b
        cp e
        jr nc,.scan
        ld a,(hl)
        cp b
        jr nz,.scan
        ld a,b
        jr .done
.scan:  ld hl,STYF
        ld a,(NSTY)
        ld e,a
        ld d,0
.l:     ld a,(hl)
        cp b
        jr z,.got
        inc hl
        inc d
        dec e
        jr nz,.l
        ld a,(NSTY)             ; a new one
        cp MAXSTY
        jr c,.add
        ld a,b
        and $1F
        jr .done                ; (cannot happen with the fonts there are)
.add:   ld e,a
        ld (hl),b
        inc a
        ld (NSTY),a
        push bc
        ld a,b
        ld hl,RBUF2             ; four bytes of scratch
        ld (hl),a
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        ld l,e
        ld h,0
        add hl,hl
        add hl,hl
        push de
        ld de,RBUF2
        ld bc,4
        ld a,TABP
        call topage
        pop de
        pop bc
        ld a,e
        jr .done
.got:   ld a,d
.done:  pop de
        pop hl
        ret

; RBUF = a ruler wanted: A = it in the table (found, else added; full: ruler 0). Keeps nothing.
findrul:ld c,0
.l:     ld a,(NRUL)
        cp c
        jr z,.add
        ld b,0
        ld hl,RMARK
        add hl,bc
        ld a,(RBUF)
        cp (hl)
        jr nz,.n
        ld hl,RALN
        add hl,bc
        ld a,(RBUF+1)
        cp (hl)
        jr nz,.n
        push bc
        ld l,c
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,TABRUL
        add hl,de
        ld de,RBUF2
        ld bc,32
        ld a,TABP
        call frompage
        ld hl,RBUF
        ld de,RBUF2
        ld b,32
.c:     ld a,(de)
        cp (hl)
        jr nz,.no
        inc hl
        inc de
        djnz .c
        pop bc
        ld a,c
        ret
.no:    pop bc
.n:     inc c
        jr .l
.add:   ld a,c
        cp MAXRUL
        jr c,.a
        xor a
        ret
.a:     ld (NRUL),a
        ld hl,NRUL
        inc (hl)
        push af
        call putrul
        pop af
        ret

; D = a ruler, E = a legacy byte (font and alignment) wanted on a return: A = the ruler with that mark and alignment and
; the rest of D's. Keeps BC, HL.
rulfor: push bc
        push hl
        ld a,(RCOK)
        or a
        jr z,.new
        ld a,(RC)
        cp d
        jr nz,.new
        ld a,(RC+1)
        cp e
        jr nz,.new
        ld a,(RC+2)
        jr .done
.new:   ld (RC),de              ; E then D
        ld a,d
        ld (RC),a
        ld a,e
        ld (RC+1),a
        push de
        ld a,d
        call getrul
        pop de
        ld a,e
        and $1F
        ld b,a
        call findsty
        ld (RBUF),a
        ld a,e
        and ALMASK
        rlca
        rlca
        rlca
        ld (RBUF+1),a
        call findrul
        ld (RC+2),a
        push af
        ld a,1
        ld (RCOK),a
        pop af
.done:  pop hl
        pop bc
        ret
