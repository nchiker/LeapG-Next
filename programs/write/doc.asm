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
        jr nc,.ok
        ld a,1                  ; refused: said, and it stays said (status)
        ld (MFAIL),a
.ok:
        pop iy
        pop ix
        pop hl
        pop de
        pop bc
        ret

; in a long loop that is certain to end: every 256th position in DE, say so. Keeps all but AF.
busy:   ld a,e
        or a
        ret nz
        jp K_BUSY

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

; DE = a position: A = its font byte (a return's is its paragraph mark's), C = its character. Keeps B, DE, HL.
getl:   push hl
        call getc
        ld l,c
        cp CR
        jr z,.ret
        ld c,a
        ld h,STYX/256
        ld a,(hl)
        ld (GFACE),a
        ld h,STYF/256
        ld a,(hl)
        pop hl
        ret
.ret:   ld h,RMARK/256
        ld l,(hl)
        ld h,STYX/256
        ld a,(hl)
        ld (GFACE),a
        ld h,STYF/256
        ld a,(hl)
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
.l:     call K_BUSY
        call chunk              ; BC = ROTK = min(4096, what is left)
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
putrul: ld c,$FF
        ld hl,CRBN
        ld (hl),c
        ld c,a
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

; B = a font byte, C = a face byte: A = their style, added if new. In the system face a style is its font byte; the
; others are given numbers from 32 as they are wanted, and keep them while Write is open (so the clipboard's styles and
; Undo's stay good in another document). Keeps BC, DE, HL.
findsty:ld a,c
        and 15
        ld a,b
        jr z,.plain
        push hl
        push de
        and STYMASK
        ld d,a                  ; D = the font, E = the face
        ld a,c
        and 15
        ld e,a
        ld l,32
.s:     ld a,(NSTY)
        cp l
        jr z,.add
        ld h,STYF/256
        ld a,(hl)
        cp d
        jr nz,.n
        ld h,STYX/256
        ld a,(hl)
        cp e
        jr z,.got
.n:     inc l
        jr .s
.add:   cp MAXSTY
        jr z,.full
        inc a
        ld (NSTY),a
        ld h,STYF/256
        ld (hl),d
        ld h,STYX/256
        ld (hl),e
.got:   ld a,l
        pop de
        pop hl
        ret
.full:  ld a,1                  ; no room for another: the letters are plain, and _status says so (MSG would be cleared
        ld (SFULL),a            ; by what called: a restyle, a file being opened)
        ld a,d
        pop de
        pop hl
        ret
.plain: and STYMASK
        ret

; A = a font byte: H = the page of FONTW with its widths in the face GFACE (a letter's at its code, bold at code + 128).
; Four pages hold the faces and sizes used last. Keeps BC, DE, L, IX, IY.
fpage:  and 3
        push bc
        ld b,a
        ld a,(GFACE)
        add a,a
        add a,a
        or b
        ld c,a                  ; C = what is wanted
        ld a,(FKEY)
        cp c
        jr nz,.find
        ld a,(FPGE)
        ld h,a
        pop bc
        ret
.find:  push de
        push hl
        ld hl,FSLOTK
        ld b,4
.s:     ld a,(hl)
        cp c
        jr z,.hit
        inc hl
        djnz .s
        ld a,(FNEXT)            ; the slots in turn
        inc a
        and 3
        ld (FNEXT),a
        ld e,a
        ld d,0
        ld hl,FSLOTK
        add hl,de
        ld (hl),c
        add a,FONTW/256
        push af
        ld h,a
        ld l,32
        call .load
        ld a,c
        and 3
        or F_BOLD
        ld l,160
        call .load2
        pop af
        jr .set
.hit:   ld a,4+FONTW/256
        sub b
.set:   ld (FPGE),a
        ld d,a
        ld a,c
        ld (FKEY),a
        ld a,d
        pop hl
        ld h,a
        pop de
        pop bc
        ret
.load:  ld a,c
        and 3
.load2: push bc
        push hl
        push ix
        push iy
        ld b,a
        ld a,c
        rrca
        rrca
        and 15
        ld e,a
        ld a,b
        call K_WIDTHS
        pop iy
        pop ix
        pop hl
        pop bc
        ret

; RBUF = a ruler wanted: A = it in the table (found, else added; full: in the place of one nothing uses). Carry = there
; is none. Keeps nothing.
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
        or a
        ret
.no:    pop bc
.n:     inc c
        jr .l
.add:   ld a,c
        cp MAXRUL
        jr c,.a
        call freerul
        ret c
        jr .put
.a:     ld hl,NRUL
        inc (hl)
.put:   push af
        call putrul
        pop af
        or a
        ret
; A = a ruler nothing refers to (the text, what Undo holds, what is being changed). Carry = none. Keeps RBUF.
freerul:ld hl,RUSED
        ld de,RUSED+1
        ld bc,MAXRUL-1
        ld (hl),0
        ldir
        ld de,0
        ld bc,(LEN)
        inc bc                  ; (the end's)
        call .text
        ld a,(UKIND)
        or a
        jr z,.hand
        cp 5
        jr z,.hand
        cp 6                    ; (a change's records hold no returns)
        jr z,.hand
        cp 4
        jr z,.runs
        ld hl,CAP               ; what was taken away
        ld de,(UDEL)
        or a
        sbc hl,de
        ex de,hl
        ld bc,(UDEL)
        call .text
        jr .hand
.runs:  ld hl,0                 ; the old attributes, (count, attribute)
.r:     ld de,(URUNS)
        or a
        sbc hl,de
        add hl,de
        jr nc,.hand
        push hl
        add hl,hl
        ld de,RLEOFF
        add hl,de
        ld de,RBUF2
        ld bc,2
        ld a,SCRP
        call frompage
        ld a,(RBUF2+1)
        call .mark
        pop hl
        inc hl
        call K_BUSY
        jr .r
.hand:  ld hl,IOBUF+1           ; pairs on their way
        ld b,0
.h:     ld a,(hl)
        call .mark2
        inc hl
        inc hl
        djnz .h
        ld a,(ONE+1)
        call .mark
        ld a,(PASTER)
        call .mark
        ld a,(PRUL)
        call .mark
        ld hl,RUSED
        ld bc,MAXRUL
        xor a
        cpir
        scf
        ret nz
        xor a
        ld (RCOK),a             ; the slot's old meaning is gone: nothing found before holds
        ld a,l
        dec a
        or a
        ret
.text:  ld a,b
        or c
        ret z
        call busy
        push bc
        call getc
        cp CR
        ld a,c
        call z,.mark
        pop bc
        inc de
        dec bc
        jr .text
.mark2: push hl
        call .mark
        pop hl
        ret
.mark:  cp MAXRUL
        ret nc
        ld l,a
        ld h,RUSED/256
        ld (hl),1
        ret

; ---- a ruler with some of its bytes changed --------------------------------------------------------------------------
; B = the offset in a ruler, C = how many bytes (up to 22), HL = what they become: for rulmod. Keeps BC.
pfset:  ld a,(PFOFF)
        cp b
        jr nz,.new
        ld a,(PFLEN)
        cp c
        jr nz,.new
        push bc
        push hl
        ld de,PFVAL
        ld a,c
        and $7F
        ld b,a
.c:     ld a,(de)
        cp (hl)
        jr nz,.ne
        inc de
        inc hl
        djnz .c
.ne:    pop hl
        pop bc
        ret z                   ; the same change as before: what was found holds
.new:   push bc
        ld a,b
        ld (PFOFF),a
        ld a,c
        ld (PFLEN),a
        and $7F
        ld c,a
        ld b,0
        ld de,PFVAL
        ldir
        xor a
        ld (RCOK),a
        pop bc
        ret
; D = a ruler: A = it with the change set by pfset (found in the table, else added). Table full: A = D, and it is said.
; Keeps BC, HL.
rulmod: push bc
        push hl
        ld a,(RCOK)
        or a
        jr z,.new
        ld a,(RC)
        cp d
        jr nz,.new
        ld a,(RC+1)
        jr .done
.new:   ld a,d
        ld (RC),a
        call getrul
        call pfapply
        call findrul
        jr nc,.have
        ld a,1                  ; no room for another: the paragraph keeps the one it has
        ld (RFULL),a
        xor a
        ld (RCOK),a
        ld a,(RC)
        jr .done
.have:  ld (RC+1),a
        push af
        ld a,1
        ld (RCOK),a
        pop af
.done:  pop hl
        pop bc
        ret
; the change set, in RBUF
pfapply:ld a,(PFLEN)
        bit 7,a
        jr nz,.tabs
        ld c,a
        ld b,0
        ld a,(PFOFF)
        ld e,a
        ld d,0
        ld hl,RBUF
        add hl,de
        ex de,hl
        ld hl,PFVAL
        ldir
        ret
.tabs:  ld a,(PFVAL)
        ld (RBUF+3),a
        ld hl,PFVAL+1
        ld de,RBUF+12
        ld bc,20
        ldir
        ret
; D = a ruler, E = a style: A = the ruler with that mark style. Keeps BC, HL.
rulmark:push bc
        push hl
        push de
        ld a,e
        ld (PFTMP),a
        ld hl,PFTMP
        ld bc,1                 ; (offset 0)
        call pfset
        pop de
        pop hl
        pop bc
        jp rulmod
