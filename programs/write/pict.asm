; Write: pictures (code page 2 of slot 5): from Paint's picture clipboard or a .PNT file into the text, their pages,
; in a .WRI file, and on paper. A picture is made once, at the size it is shown (no more than PICW x PICH_).

; ---- the commands ---------------------------------------------------------------------------------------------------
; carry = the text has no room for one more
picfull:call range
        jr nz,.ok               ; (over a selection there is)
        ld hl,(LEN)
        ld de,MAX
        or a
        sbc hl,de
        jr c,.ok
        ld hl,m_full
        ld (MSG),hl
        call status
        scf
        ret
.ok:    or a
        ret
c_ipic: call picfull
        ret c
        xor a                   ; (the list takes Undo's room, as for Open)
        ld (UKIND),a
        ld (DRAGON),a
        inc a
        ld (MODE),a
        ld (PICOPEN),a
        xor a                   ; Open
        ld hl,s_pnt
        ld de,s_nil
        ld bc,0
        call K_FILEBOX
        ret nc
        xor a
        ld (MODE),a
        ld (PICOPEN),a
        ret

; Paint's picture clipboard into the text
c_ppic: call picfull
        ret c
        xor a
        ld bc,RUSED             ; (its palette)
        call K_PICINFO          ; HL = width, DE = lines
        jr nc,.have
        ld hl,m_nopicc
        jp picsay
.have:  push hl
        srl h
        rr l
        ld (PSSTR),hl           ; its bytes a line (1-256)
        pop hl
        call picfit             ; PFW, PFH, PFF
        ld hl,(PFW)
        ld de,(PFH)
        call picalloc
        ld hl,m_picmem
        jp c,picsay
        call picpal
        ; the block for K_BLIT: a row of the clipboard to RUNBUF
        ld hl,PSB
        ld de,PSB+1
        ld bc,16
        ld (hl),0
        ldir
        ld a,BL_CLIP
        ld (PSB),a
        ld hl,RUNBUF
        ld (PSB+7),hl
        ld hl,(PSSTR)
        ld (PSB+5),hl
        ld (PSB+11),hl
        ld (PSB+13),hl
        ex de,hl                ; DE = a row's bytes
        ld a,(PFF)
        ld b,a
        ld hl,0
.m:     add hl,de               ; (8 x 256 at most)
        djnz .m
        ld (PSTEP),hl
        ld hl,1
        ld (PSB+15),hl
        call rowsgo
.row:   ld hl,PSB
        call K_BLIT
        jr c,.lost
        ld hl,RUNBUF
        call putrow_
        ld hl,(PSB+2)
        ld de,(PSTEP)
        add hl,de
        ld (PSB+2),hl
        jr nc,.nc
        ld hl,PSB+4
        inc (hl)
.nc:    ld hl,(PFH)
        dec hl
        ld (PFH),hl
        ld a,h
        or l
        jr nz,.row
        jp picput
.lost:  call picdrop
        ld hl,m_picread
        jp picsay

; a failure: said, in a box too
picsay: ld (MSG),hl
        call status
        FARC 255, alert
        ret
; what was taken for a picture that did not come goes back
picdrop:ld hl,0
        ld (NEWPIC),hl
        jp picgc

; the slot PNEW into the text, at the caret or over the selection
picput: ld a,(PNEW)
        add a,PICCH
        ld (ONE),a
        ld a,PICATT
        ld (ONE+1),a
        call range
        jr z,.plain
        call selected
        jr .go
.plain: ld hl,(CUR)
        ld (E_POS),hl
        ld hl,0
        ld (E_DEL),hl
.go:    ld hl,1
        ld (E_INS),hl
        ld a,3
        ld (E_KIND),a
        call edit
        jr c,.no
        ld hl,0
        ld (NEWPIC),hl
        call cursty
        call visible
        jp update
.no:    call picdrop
        jp status

; ---- its size ------------------------------------------------------------------------------------------------------
; HL = width (even), DE = lines: PFF = the least whole number that makes it fit PICW x PICH_, PFW x PFH = it then
picfit: ld (PSW),hl
        ld (PSH),de
        xor a
.f:     inc a
        ld (PFF),a
        ld hl,(PSW)
        call .div
        ld a,l
        and $FE
        ld l,a
        or h
        jr nz,.w2
        ld l,2
.w2:    ld (PFW),hl
        ld de,PICW+1
        or a
        sbc hl,de
        jr nc,.again
        ld hl,(PSH)
        call .div
        ld a,h
        or l
        jr nz,.h1
        inc l
.h1:    ld (PFH),hl
        ld de,PICH_+1
        or a
        sbc hl,de
        ret c
.again: ld a,(PFF)
        jr .f
; HL = HL / PFF
.div:   ld a,(PFF)
        ld e,a
        ld d,0
        ld bc,-1
        or a
.d:     inc bc
        sbc hl,de
        jr nc,.d
        ld h,b
        ld l,c
        ret

; ---- pages ---------------------------------------------------------------------------------------------------------
; HL = width, DE = lines of a picture as kept: PAW, PAH, PASTR, PARPP, and A = PANP = its pages
picsize:
        ld (PAW),hl
        ld (PAH),de
        srl h
        rr l
        ld a,l
        ld (PASTR),a            ; stride (1-224)
        ld e,l
        ld d,0
        ld hl,8192-PICHD
        ld bc,0
        or a
.d:     sbc hl,de
        jr c,.dn
        inc bc
        jr .d
.dn:    ld a,b
        or a
        ld a,c
        jr z,.cap
        ld a,254
.cap:   and $FE                 ; (even: the screen is drawn by whole units)
        jr nz,.r
        ld a,2
.r:     ld (PARPP),a
        ld e,a                  ; pages = lines / rpp, up
        ld d,0
        ld hl,(PAH)
        ld b,0
.p:     inc b
        or a
        sbc hl,de
        jr z,.pn
        jr nc,.p
.pn:    ld a,b
        ld (PANP),a
        ret
; HL = width, DE = lines of a picture as kept: a slot with its pages. A = PNEW = the slot, IX = its entry; carry = none
picalloc:
        call picsize
        call picgc
        xor a
.s:     ld (PNEW),a
        add a,PICCH
        call picent
        ld a,(ix+0)
        or a
        jr z,.free
        ld a,(PNEW)
        inc a
        cp PICN_
        jr c,.s
        scf
        ret
.free:  ld a,(PANP)
        ld c,a
        ld a,(PICPGS)
        add a,c
        cp PICMAXP+1
        ccf
        ret c
        ld a,c
        push ix
        call pgtake             ; A = the first one
        pop ix
        ret c
        ld (ix+0),a
        ld a,(PANP)
        ld (ix+1),a
        ld hl,PICPGS
        add a,(hl)
        ld (hl),a
        ld hl,(PAW)
        ld (ix+2),l
        ld (ix+3),h
        ld hl,(PAH)
        ld (ix+4),l
        ld (ix+5),h
        ld a,(PASTR)
        ld (ix+6),a
        ld a,(PARPP)
        ld (ix+7),a
        ld a,(PNEW)
        add a,PICCH
        ld hl,(NEWPIC)
        call picbit_n
        ld (NEWPIC),hl
        ld a,(PNEW)
        or a
        ret

; slots nothing refers to (the text, what Undo holds, the clipboard, what is coming in) are freed, the other pictures'
; pages moved down, and the pages over given back
picgc:  ld de,0
        ld bc,(LEN)
        call picmask
        ld (GCM),hl
        ld a,(UKIND)
        dec a
        cp 3                    ; typing, deleting, other: what was taken away waits at the end
        jr nc,.nu
        ld bc,(UDEL)
        ld hl,CAP
        or a
        sbc hl,bc
        ex de,hl
        call picmask
        call .or
.nu:    ld hl,(CLIPPIC)
        call .or
        ld hl,(NEWPIC)
        call .or
        ld c,0                  ; C = slot
        ld hl,(GCM)
.fr:    ld a,c
        add a,PICCH
        call picent
        srl h
        rr l
        jr c,.kept
        ld (ix+0),0
.kept:  inc c
        ld a,c
        cp PICN_
        jr c,.fr
        ; down, in page order
        ld a,PICPAGE
        ld (GNEXT),a
.cl:    ld d,255                ; D = the lowest page from GNEXT on, E = its slot
        ld c,0
.f:     ld a,c
        add a,PICCH
        call picent
        ld a,(GNEXT)
        ld b,a
        ld a,(ix+0)
        or a
        jr z,.n
        cp b
        jr c,.n
        cp d
        jr nc,.n
        ld d,a
        ld e,c
.n:     inc c
        ld a,c
        cp PICN_
        jr c,.f
        ld a,d
        inc a
        jr z,.end
        ld a,e
        add a,PICCH
        call picent
        ld a,(GNEXT)
        cp d
        jr z,.there
        ld b,(ix+1)
        ld c,a                  ; D = from, C = to
.mv:    ld a,d
        ld (MVB),a
        ld a,c
        ld (MVB+3),a
        ld hl,0
        ld (MVB+1),hl
        ld (MVB+4),hl
        ld hl,8192
        ld (MVB+6),hl
        call kmove
        inc c
        inc d
        djnz .mv
        ld a,(GNEXT)
        ld (ix+0),a
.there: ld a,(GNEXT)
        add a,(ix+1)
        ld (GNEXT),a
        jr .cl
.end:   ld a,(GNEXT)
        sub PICPAGE
        ld c,a                  ; C = pages in use
        ld a,(PICPGS)
        sub c
        ret z
        ld b,a
        ld a,c
        ld (PICPGS),a
        ld a,b
        jp pggive
.or:    ld a,(GCM)
        or l
        ld (GCM),a
        ld a,(GCM+1)
        or h
        ld (GCM+1),a
        ret

; the palette at RUSED to the new picture (IX)
picpal: ld hl,RUSED
        ld (MVB+1),hl
        ld a,255
        ld (MVB),a
        ld a,(ix+0)
        ld (MVB+3),a
        ld hl,0
        ld (MVB+4),hl
        ld hl,48
        ld (MVB+6),hl
        call kmove
        ld hl,RUSED
; HL = a picture's palette (48 bytes): its map into its first page (IX). A colour that is the desk's own of the same
; number stays it. Any other is the pair, of the desk's colours 0 and 4-15 (1-3 follow the desk's colour), whose mean is
; nearest, a pair of like colours first: distance(colour, mean) + distance(a, b) / 16, squares of components / 4.
; Keeps IX. The map is made in RUNBUF.
PCS     equ RUNBUF+16           ; 48: the desk's colours, components / 4
PCC     equ RUNBUF+64           ; 3: the colour looked at
piccol: push ix
        ld (PCPAL),hl
        ld hl,stdpal
        ld de,PCS
        ld b,48
.s:     ld a,(hl)
        srl a
        srl a
        ld (de),a
        inc hl
        inc de
        djnz .s
        xor a
.n:     ld (PCN),a
        call K_BUSY
        ld a,(PCN)
        ld e,a
        add a,a
        add a,e
        ld e,a
        ld d,0
        ld hl,stdpal
        add hl,de
        ex de,hl                ; DE = the desk's, HL = 3 n
        ld bc,(PCPAL)
        add hl,bc               ; HL = the picture's
        push hl
        ld b,3
.cmp:   ld a,(de)
        cp (hl)
        jr nz,.other
        inc de
        inc hl
        djnz .cmp
        pop hl
        ld a,(PCN)
        ld e,a
        add a,a
        add a,a
        add a,a
        add a,a
        or e
        jr .put
.other: pop hl
        ld de,PCC
        ld b,3
.c4:    ld a,(hl)
        srl a
        srl a
        ld (de),a
        inc hl
        inc de
        djnz .c4
        ld hl,$FFFF
        ld (PCBEST),hl
        xor a                   ; A = the first of a pair, C = the second (no smaller)
.a:     ld (PCA),a
        ld c,a
        call .at
        push hl
        pop ix
.b:     ld a,c
        call .at
        push hl
        pop iy
        call score
        ld de,(PCBEST)
        or a
        sbc hl,de
        jr nc,.worse
        add hl,de
        ld (PCBEST),hl
        ld a,(PCA)
        add a,a
        add a,a
        add a,a
        add a,a
        or c
        ld (PCPAIR),a
.worse: ld a,c
        call .next
        ld c,a
        jr c,.b
        ld a,(PCA)
        call .next
        jr c,.a
        ld a,(PCPAIR)
.put:   ld c,a
        ld a,(PCN)
        ld e,a
        ld d,0
        ld hl,RUNBUF
        add hl,de
        ld (hl),c
        inc a
        cp 16
        jp c,.n
        pop ix
        ld hl,RUNBUF
        ld (MVB+1),hl
        ld a,255
        ld (MVB),a
        ld a,(ix+0)
        ld (MVB+3),a
        ld hl,PICMAP
        ld (MVB+4),hl
        ld hl,16
        ld (MVB+6),hl
        jp kmove
; A = a colour: HL = its components in PCS. Keeps BC.
.at:    ld e,a
        add a,a
        add a,e
        ld e,a
        ld d,0
        ld hl,PCS
        add hl,de
        ret
; A = a colour: A = the next that may be picked (0, then 4-15); no carry = there is none
.next:  inc a
        cp 1
        jr nz,.nx
        ld a,4
.nx:    cp 16
        ret
; IX, IY = two colours, PCC the one wanted: HL = how far their checkerboard is from it
score:  ld hl,0
        MACRO PCAB k
        ld a,(ix+k)
        sub (iy+k)
        call addsq
        ENDM
        MACRO PCMEAN k
        ld a,(ix+k)
        add a,(iy+k)
        srl a
        ld e,a
        ld a,(PCC+k)
        sub e
        call addsq
        ENDM
        PCAB 0
        PCAB 1
        PCAB 2
        DUP 4
        srl h
        rr l
        EDUP
        PCMEAN 0
        PCMEAN 1
        PCMEAN 2
        ret
; HL + the square of A, a difference (carry = below zero), of two numbers under 64
addsq:  jr nc,.p
        neg
.p:     push hl
        ld l,a
        ld h,0
        add hl,hl
        ld de,squares
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        add hl,de
        ret
squares:
.n = 0
        DUP 64
        dw .n*.n
.n = .n+1
        EDUP
; the desk's standard palette (src/draw.asm)
stdpal: db 0,0,0, 80,124,178, 34,72,130, 104,150,200, 248,244,230, 30,72,160, 220,232,255, 80,80,90
        db 30,80,190, 170,48,32, 20,115,70, 125,45,155, 235,130,30, 245,205,50, 170,170,180, 255,255,255
PCPAL:  dw 0
PCBEST: dw 0
PCN:    db 0
PCA:    db 0
PCPAIR: db 0

; ---- rows into a new picture ----------------------------------------------------------------------------------------
; IX = its entry: the next row is the first
rowsgo: ld a,(ix+0)
        ld (ROWPG),a
        ld hl,PICHD
        ld (ROWOFF),hl
        ld a,(ix+7)
        ld (ROWLEFT),a
        ld (ROWRPP),a
        ld a,(ix+6)
        ld (ROWSTR),a
        ret
; HL = a source row (two dots a byte): made PFF times narrower, the picture's next row
putrow_:call K_BUSY
        ld de,IOBUF
        ld a,(ROWSTR)
        ld b,a
        ld a,(PFF)
        cp 2
        jr c,.one
        jr z,.two
        ; any other: dot by dot
        ld (RSRC),hl
        ld hl,0                 ; HL = the source dot
.g:     call .dot
        rlca
        rlca
        rlca
        rlca
        ld c,a
        call .dot
        or c
        ld (de),a
        inc de
        djnz .g
        jr .store
.one:   ld c,b
        ld b,0
        ldir
        jr .store
.two:   ld a,(hl)
        and $F0
        ld c,a
        inc hl
        ld a,(hl)
        rrca
        rrca
        rrca
        rrca
        and $0F
        or c
        ld (de),a
        inc hl
        inc de
        djnz .two
.store: ld hl,IOBUF
        ld (MVB+1),hl
        ld a,255
        ld (MVB),a
        ld a,(ROWPG)
        ld (MVB+3),a
        ld hl,(ROWOFF)
        ld (MVB+4),hl
        ld a,(ROWSTR)
        ld e,a
        ld d,0
        add hl,de
        ld (ROWOFF),hl
        ld (MVB+6),de
        call kmove
        ld hl,ROWLEFT
        dec (hl)
        ret nz
        ld a,(ROWRPP)
        ld (hl),a
        ld hl,ROWPG
        inc (hl)
        ld hl,PICHD
        ld (ROWOFF),hl
        ret
; HL = a source dot: A = it (0-15), HL on by PFF. Keeps BC, DE.
.dot:   push de
        push hl
        srl h
        rr l
        ld de,(RSRC)
        add hl,de
        ld a,(hl)
        pop hl
        bit 0,l
        jr nz,.low
        rrca
        rrca
        rrca
        rrca
.low:   and $0F
        push af
        ld a,(PFF)
        ld e,a
        ld d,0
        add hl,de
        pop af
        pop de
        ret

; ---- a .PNT file (docs/PAINT.md) -------------------------------------------------------------------------------------
HIST    equ FD_RAM              ; 8 rows of 256, where the list was
; FD_NAME: its picture into the text
loadpnt:ld hl,FD_NAME
        ld de,PSNAME
        ld bc,13
        ldir
        ld hl,PSNAME
        call K_ROPEN
        ld hl,m_picread
        jp c,picsay
        ld hl,0
        ld (BLEFT),hl
        ld hl,pnthead
        ld b,9
.h:     call gb
        jp c,.short
        cp (hl)
        jr z,.ok
        ld a,b
        cp 1                    ; (the last: flags)
        jr nz,.bad
.ok:    inc hl
        djnz .h
        ld hl,RUSED
        ld b,48
.pal:   call gb
        jr c,.short
        ld (hl),a
        inc hl
        djnz .pal
        ld b,128                ; Paint's patterns: not wanted
.pat:   call gb
        jr c,.short
        djnz .pat
        ld hl,512
        ld de,384
        call picfit
        ld hl,(PFW)
        ld de,(PFH)
        call picalloc
        ld hl,m_picmem
        jr c,.fail
        call picpal
        call rowsgo
        ld hl,0
        ld (PY_),hl
        ld a,1
        ld (PSKIP),a            ; rows until one is wanted (the first is)
.row:   call pntrow             ; HL = the row, carry = the file is not right
        jr c,.short
        push hl
        ld hl,PSKIP
        dec (hl)
        pop hl
        jr nz,.no
        ld a,(PFF)
        ld (PSKIP),a
        ld de,(PFH)
        ld a,d
        or e
        jr z,.no
        dec de
        ld (PFH),de
        call putrow_
.no:    ld hl,(PY_)
        inc hl
        ld (PY_),hl
        ld de,384
        or a
        sbc hl,de
        jr c,.row
        call K_RCLOSE
        jp picput
.bad:   ld hl,m_notpnt
        jr .fail
.short: ld hl,m_picread
.fail:  push hl
        call K_RCLOSE
        call picdrop
        pop hl
        jp picsay
pnthead:db "PNT1", 0,2, $80,1, 0
; row PY_ decoded into the ring: HL = it. Carry = the file ends or is wrong
pntrow: ld a,(PY_)
        and 7
        add a,HIST/256
        ld h,a
        ld l,0
        ld (PROWAT),hl
        call gb
        ret c
        or a
        jr z,.packed
        cp 2
        jr z,.out               ; as 8 above: it is there
        jr nc,.wrong
        ld a,(PY_)              ; (1) as the one above
        dec a
        and 7
        add a,HIST/256
        ld h,a
        ld l,0
        ld de,(PROWAT)
        ld bc,256
        ldir
.out:   ld hl,(PROWAT)
        or a
        ret
.packed:ld bc,256               ; BC = left
.p:     ld a,b
        or c
        jr z,.out
        call gb
        ret c
        cp 128
        jr z,.wrong
        jr nc,.run
        inc a
        ld e,a                  ; E = as they are
.l:     ld a,b
        or c
        jr z,.wrong
        call gb
        ret c
        ld (hl),a
        inc hl
        dec bc
        dec e
        jr nz,.l
        jr .p
.run:   neg
        inc a                   ; 257 - n
        ld e,a
        call gb
        ret c
        ld d,a
.r:     ld a,b
        or c
        jr z,.wrong
        ld (hl),d
        inc hl
        dec bc
        dec e
        jr nz,.r
        jr .p
.wrong: scf
        ret
; A = the file's next byte, through NEWBUF; carry = none. Keeps BC, DE, HL.
gb:     push hl
        ld hl,(BLEFT)
        ld a,h
        or l
        jr nz,.get
        push bc
        push de
        ld de,NEWBUF
        ld bc,512
        call K_READ
        ld (BLEFT),bc
        pop de
        jr c,.end
        ld a,b
        or c
        jr z,.end
        call K_BUSY
        ld hl,NEWBUF
        ld (BAT),hl
        pop bc
.get:   ld hl,(BLEFT)
        dec hl
        ld (BLEFT),hl
        ld hl,(BAT)
        ld a,(hl)
        inc hl
        ld (BAT),hl
        pop hl
        or a
        ret
.end:   pop bc
        pop hl
        scf
        ret

; ---- in a .WRI file (docs/API7.md) -----------------------------------------------------------------------------------
; SMAP = each slot's number in the file (from 1; 0 not in the text), in the order they stand; NPICF = how many
picmap: ld hl,SMAP
        ld de,SMAP+1
        ld bc,PICN_-1
        ld (hl),0
        ldir
        xor a
        ld (NPICF),a
        ld de,0
        ld bc,(LEN)
.l:     ld a,b
        or c
        ret z
        call busy
        push bc
        call ispic
        jr nz,.no
        call smapat
        ld a,(hl)
        or a
        jr nz,.no
        ld a,(NPICF)
        inc a
        ld (NPICF),a
        ld (hl),a
.no:    pop bc
        inc de
        dec bc
        jr .l
; A = a picture's character: HL = its slot's place in SMAP. Keeps BC, DE.
smapat: and $0F
        add a,SMAP&255
        ld l,a
        ld h,SMAP/256
        ret
; C pairs of IOBUF (0 = 256): the pictures' characters numbered as in the file
picren: ld hl,IOBUF
        ld b,c
.l:     inc hl
        ld a,(hl)
        dec hl
        inc a
        jr nz,.n
        ld a,(hl)
        push hl
        call smapat
        ld a,(hl)
        pop hl
        add a,PICCH-1
        ld (hl),a
.n:     inc hl
        inc hl
        djnz .l
        ret
; the pictures after all else: width, height, palette, rows. Carry = failed
picsave:ld a,1
.k:     ld (PK),a
        ld c,a
        ld a,(NPICF)
        cp c
        jp c,.done
        ld b,0                  ; the slot that is number C
.f:     ld a,b
        add a,SMAP&255
        ld l,a
        ld h,SMAP/256
        ld a,(hl)
        cp c
        jr z,.got
        inc b
        ld a,b
        cp PICN_
        jr c,.f
        scf
        ret
.got:   ld a,b
        add a,PICCH
        call picent
        push ix
        pop hl
        inc hl
        inc hl
        ld de,NEWBUF
        ld bc,4
        ldir
        ld hl,0
        ld (ROWOFF),hl
        ld a,(ix+0)
        ld (ROWPG),a
        ld hl,48
        ld de,NEWBUF+4
        call frompg
        ld de,NEWBUF
        ld bc,52
        push ix
        call K_WRITE
        pop ix
        ret c
        ld e,(ix+4)
        ld d,(ix+5)
        ld (PY_),de             ; rows left
.pg:    call pagepart           ; HL = bytes of this page, ROWOFF at them
        jr z,.nxt
.ch:    call upto512            ; BC
        push hl
        push bc
        ld h,b
        ld l,c
        ld de,NEWBUF
        call frompg
        pop bc
        push bc
        push ix
        ld de,NEWBUF
        call K_WRITE
        pop ix
        pop bc
        pop hl
        ret c
        call K_BUSY
        or a
        sbc hl,bc
        jr nz,.ch
        ld a,(ROWPG)
        inc a
        ld (ROWPG),a
        jr .pg
.nxt:   ld a,(PK)
        inc a
        jp .k
.done:  or a
        ret
; PY_ rows left of the picture IX: HL = the bytes of the next page's rows, ROWOFF at their start, PY_ less; Z = none
pagepart:
        ld hl,PICHD
        ld (ROWOFF),hl
        ld hl,(PY_)
        ld a,h
        or l
        ret z
        ld e,(ix+7)
        ld d,0
        call umin
        ex de,hl                ; DE = rows here
        ld hl,(PY_)
        or a
        sbc hl,de
        ld (PY_),hl
        ld c,(ix+6)
        ld b,0
        ld hl,0
.m:     add hl,bc
        dec de
        ld a,d
        or e
        jr nz,.m
        ld a,h
        or l
        ret
; HL = bytes left: BC = up to 512 of them
upto512:ld b,h
        ld c,l
        ld a,h
        cp 2
        ret c
        ld bc,512
        ret
; HL = bytes, DE = where in the data: from ROWPG at ROWOFF, which moves on
frompg: ld (MVB+4),de
        ld (MVB+6),hl
        ld a,(ROWPG)
        ld (MVB),a
        ld a,255
        ld (MVB+3),a
        ld de,(ROWOFF)
        ld (MVB+1),de
        add hl,de
        ld (ROWOFF),hl
        jp kmove
; the same into the pages
topg:   ld (MVB+1),de
        ld (MVB+6),hl
        ld a,255
        ld (MVB),a
        ld a,(ROWPG)
        ld (MVB+3),a
        ld de,(ROWOFF)
        ld (MVB+4),de
        add hl,de
        ld (ROWOFF),hl
        jp kmove

; The file open and its first 12 bytes read: the pictures at its end checked, to the file's end, and pages taken for
; them (SMAP = their slots). HL = 0, or what to say.
picscan:ld hl,0
        ld (NEWPIC),hl
        ld a,(HEAD+10)
        ld (NPICF),a
        FARC 255, pbase         ; C:HL = the file without them
        ld de,12
        or a
        sbc hl,de
        ld a,c
        sbc a,0
        ld c,a
        call skipf
        jp c,.read
        ld b,0
.k:     push bc
        ld de,NEWBUF
        ld bc,4
        FARC 255, rd
        pop bc
        jp c,.read
        ld a,b                  ; width and height kept: RUSED + 4 k
        add a,a
        add a,a
        add a,RUSED&255
        ld e,a
        ld d,RUSED/256
        ld hl,NEWBUF
        push bc
        ld bc,4
        ldir
        pop bc
        ld hl,(NEWBUF)          ; 2 to PICW and even, 1 to PICH_
        bit 0,l
        jp nz,.bad
        ld a,h
        or l
        jp z,.bad
        ld de,PICW+1
        or a
        sbc hl,de
        jp nc,.bad
        ld hl,(NEWBUF+2)
        ld a,h
        or l
        jp z,.bad
        ld de,PICH_+1
        or a
        sbc hl,de
        jp nc,.bad
        push bc
        ld hl,(NEWBUF)
        srl h
        rr l
        ex de,hl
        ld bc,(NEWBUF+2)
        ld hl,48                ; 48 + stride * height (under 64K)
.m:     add hl,de
        dec bc
        ld a,b
        or c
        jr nz,.m
        ld c,0
        call skipf
        pop bc
        jr c,.read
        inc b
        ld a,(NPICF)
        cp b
        jr nz,.k
        ld de,NEWBUF            ; and nothing more
        ld bc,1
        FARC 255, kread
        jr c,.read
        ld a,b
        or c
        jr nz,.bad
        call picall
        jr c,.mem
        ld hl,0
        ret
.mem:   call picdrop
        call picroom            ; would there be room with the old text's pictures gone?
        ld hl,m_picmem
        ret c
        ld a,1                  ; yes: they go when the old text does (picswap)
        ld (PLATE),a
        ld hl,0
        ret
.read:  ld hl,m_read
        ret
.bad:   ld hl,m_notwri
        ret
; pages for the file's pictures (sizes at RUSED), SMAP = their slots. Carry = no room
picall: ld b,0
.a:     push bc
        call picwant
        call picalloc
        pop bc
        ret c
        ld a,b
        add a,SMAP&255
        ld l,a
        ld h,SMAP/256
        ld a,(PNEW)
        ld (hl),a
        inc b
        ld a,(NPICF)
        cp b
        jr nz,.a
        or a
        ret
; B = which of the file's pictures: HL = its width, DE = its lines. Keeps BC.
picwant:ld a,b
        add a,a
        add a,a
        add a,RUSED&255
        ld l,a
        ld h,RUSED/256
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push de
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        ret
; would the file's pictures fit with only the clipboard's kept (after picgc)? Slots, pages, and the banks for the pages
; over those held now (taken and given back to see). Nothing changes. Carry = no
picroom:ld hl,(CLIPPIC)
        ld c,0                  ; C = slot
        ld de,0                 ; D = slots kept, E = pages kept
.c:     ld a,c
        add a,PICCH
        call picent
        srl h
        rr l
        jr nc,.cn
        ld a,(ix+0)
        or a
        jr z,.cn
        inc d
        ld a,(ix+1)
        add a,e
        ld e,a
.cn:    inc c
        ld a,c
        cp PICN_
        jr c,.c
        ld a,(NPICF)
        add a,d
        cp PICN_+1
        ccf
        ret c
        ld b,0
.n:     push bc
        push de
        call picwant
        call picsize
        pop de
        pop bc
        add a,e
        ld e,a
        cp PICMAXP+1
        ccf
        ret c
        inc b
        ld a,(NPICF)
        cp b
        jr nz,.n
        ld a,(PICPGS)
        ld c,a
        ld a,e
        sub c                   ; more than are held now
        jr c,.yes
        jr z,.yes
        push af
        call pgtake
        pop bc                  ; B = how many
        ret c
        ld a,b
        call pggive
.yes:   or a
        ret
; the old text is about to go (UKIND is 0): if picscan left the file's pictures for now, the old ones go and these are
; taken. Carry = failed
picswap:ld hl,0
        ld (LEN),hl
        ld (NEWPIC),hl
        call picgc
        jp picall
; C:HL = bytes of the file read and dropped. Carry = it ends or fails
skipf:  ld a,c
        or h
        or l
        ret z                   ; (carry clear)
        ld a,c
        or a
        jr nz,.full
        ld a,h
        cp 2
        jr nc,.full
        ld d,h
        ld e,l
        jr .go
.full:  ld de,512
.go:    push bc
        push hl
        push de
        ld b,d
        ld c,e
        ld de,NEWBUF
        FARC 255, rd
        pop de
        pop hl
        pop bc
        ret c
        or a
        sbc hl,de
        ld a,c
        sbc a,0
        ld c,a
        jr skipf

; the pictures' dots into the pages taken (the file stands at the first). Carry = failed
picload:xor a
.k:     ld (PK),a
        add a,SMAP&255
        ld l,a
        ld h,SMAP/256
        ld a,(hl)
        add a,PICCH
        call picent
        push ix
        ld de,NEWBUF
        ld bc,52
        FARC 255, rd
        pop ix
        ret c
        push ix                 ; the size must be what was seen
        pop hl
        inc hl
        inc hl
        ld de,NEWBUF
        ld b,4
.s:     ld a,(de)
        cp (hl)
        scf
        ret nz
        inc hl
        inc de
        djnz .s
        ld a,(ix+0)
        ld (ROWPG),a
        ld hl,0
        ld (ROWOFF),hl
        ld de,NEWBUF+4
        ld hl,48
        call topg
        ld hl,NEWBUF+4
        call piccol
        ld e,(ix+4)
        ld d,(ix+5)
        ld (PY_),de
.pg:    call pagepart
        jr z,.next
.ch:    call upto512
        push hl
        push bc
        push ix
        ld de,NEWBUF
        FARC 255, rd
        pop ix
        pop bc
        pop hl
        ret c
        push hl
        push bc
        ld h,b
        ld l,c
        ld de,NEWBUF
        call topg
        pop bc
        pop hl
        or a
        sbc hl,bc
        jr nz,.ch
        ld a,(ROWPG)
        inc a
        ld (ROWPG),a
        jr .pg
.next:  ld a,(PK)
        inc a
        ld hl,NPICF
        cp (hl)
        jp c,.k
        or a
        ret

; ---- on paper --------------------------------------------------------------------------------------------------------
; The line PLINE is a picture, PY units down the page: written into the kernel's PostScript file, after what it has
prpic:  ld hl,(PLINE)
        call lsetup             ; LX0, LNS
        call prflushk
        ld de,(LNS)
        call getc
        call picent
        xor a
        ld (OUTN),a
        ld (HEXN),a
        ld hl,ps_i1             ; gsave x M add PH bottom sub translate w h scale
        call pst
        ld hl,(LX0)
        call pnum
        ld hl,ps_i2
        call pst
        ld hl,(PY)
        add hl,hl
        ld de,72
        add hl,de
        ld e,(ix+4)
        ld d,(ix+5)
        add hl,de
        call pnum
        ld hl,ps_i3
        call pst
        call .w
        call .h
        ld hl,ps_i4             ; ... the colours
        call pst
        ld a,(ix+0)
        ld (ROWPG),a
        ld hl,0
        ld (ROWOFF),hl
        ld de,NEWBUF
        ld hl,48
        call frompg
        ld hl,NEWBUF
        ld b,48
.pal:   ld a,(hl)
        inc hl
        call phex
        djnz .pal
        ld hl,ps_i5
        call pst
        call .w
        ld hl,ps_i6
        call pst
        call .h
        ld hl,ps_i7
        call pst
        call .w
        ld hl,ps_i8             ; 0 0 -h 0 h] ...
        call pst
        call .h
        ld hl,ps_i9
        call pst
        call .h
        ld hl,ps_i10
        call pst
        ld e,(ix+4)
        ld d,(ix+5)
        ld (PY_),de
.pg:    call pagepart
        jr z,.end
.ch:    ld b,h                  ; 64 bytes at a time, a line of hex each
        ld c,l
        ld a,h
        or a
        jr nz,.f
        ld a,l
        cp 65
        jr c,.p
.f:     ld bc,64
.p:     push hl
        push bc
        ld h,b
        ld l,c
        ld de,NEWBUF
        call frompg
        pop bc
        push bc
        ld hl,NEWBUF
.x:     ld a,(hl)
        inc hl
        call phex
        dec c
        jr nz,.x
        ld a,10
        call pch
        ld hl,HEXN              ; BREAK is looked for every 2K
        inc (hl)
        ld a,(hl)
        and 31
        jr nz,.nb
        call pflush_
        call prflushk
.nb:    pop bc
        pop hl
        or a
        sbc hl,bc
        jr nz,.ch
        ld a,(ROWPG)
        inc a
        ld (ROWPG),a
        jr .pg
.end:   ld hl,ps_i11
        call pst
        jp pflush_
.w:     ld l,(ix+2)
        ld h,(ix+3)
        jp pnum
.h:     ld l,(ix+4)
        ld h,(ix+5)
        jp pnum
; what the kernel has of the file written out; BREAK or a failure ends the printing
prflushk:
        push ix
        call K_PRFLUSH
        pop ix
        ret nc
        jp prfail
; A = a byte: two hex digits
phex:   push af
        rrca
        rrca
        rrca
        rrca
        call .n
        pop af
.n:     and 15
        cp 10
        jr c,.d
        add a,"a"-10-"0"
.d:     add a,"0"
; A = a byte to the file, through RUNBUF. Keeps BC, DE, HL.
pch:    push hl
        push de
        ld hl,OUTN
        ld e,(hl)
        inc (hl)
        ld d,0
        ld hl,RUNBUF
        add hl,de
        ld (hl),a
        ld a,e
        inc a
        jr nz,.x
        push bc
        ld bc,256
        call pwr
        pop bc
.x:     pop de
        pop hl
        ret
; what waits in RUNBUF written
pflush_:ld a,(OUTN)
        or a
        ret z
        push bc
        push de
        push hl
        ld c,a
        ld b,0
        xor a
        ld (OUTN),a
        call pwr
        pop hl
        pop de
        pop bc
        ret
pwr:    push ix
        ld de,RUNBUF
        call K_WRITE
        pop ix
        jr c,.no
        jp K_BUSY
.no:    ld a,2
        jp prfail
pst:    ld a,(hl)
        or a
        ret z
        call pch
        inc hl
        jr pst
; HL = a number, in decimal, and a space
pnum:   ld de,STBUF
        call ui_dec
        xor a
        ld (de),a
        ld hl,STBUF
        call pst
        ld a," "
        jp pch
ps_i1:  db "gsave ",0
ps_i2:  db "M add PH ",0
ps_i3:  db "sub translate ",0
ps_i4:  db "scale [/Indexed /DeviceRGB 15 <",0
ps_i5:  db ">] setcolorspace",10,"<</ImageType 1 /Width ",0
ps_i6:  db "/Height ",0
ps_i7:  db "/BitsPerComponent 4 /Decode [0 15] /ImageMatrix [",0
ps_i8:  db "0 0 -",0
ps_i9:  db "0 ",0
ps_i10: db "] /DataSource currentfile /ASCIIHexDecode filter>> image",10,0
ps_i11: db ">",10,"grestore",10,0

PSSTR:  dw 0
PSTEP:  dw 0
PSW:    dw 0
PSH:    dw 0
PFF:    db 0
PFW:    dw 0
PFH:    dw 0
PAW:    dw 0
PAH:    dw 0
PASTR:  db 0
PARPP:  db 0
PANP:   db 0
PNEW:   db 0
PK:     db 0
GCM:    dw 0
GNEXT:  db 0
ROWPG:  db 0
ROWOFF: dw 0
ROWLEFT: db 0
ROWRPP: db 0
ROWSTR: db 0
RSRC:   dw 0
PY_:    dw 0
PSKIP:  db 0
PROWAT: dw 0
BLEFT:  dw 0
BAT:    dw 0
OUTN:   db 0
HEXN:   db 0
