; Write: Find and Change (code page 3, with the pages). The patterns, the boxes and Undo's facts are resident.
; A search is a scan of the document's cache for the first letter (either case), then a comparison.
; Change and Change All are one rewrite: first the matches are counted (nothing is touched: a change that will not fit,
; or cannot be undone, is refused here), then each match's gap from the one before and its old pairs are put at the far
; end of the document's pages (where deleted text waits), then the text is written once, and laid out once.
; Undo (UKIND 6) runs the same rewrite backwards from those records.

c_find: ld a,10
        ld hl,findbox
        jr fbox
c_next: call prep
        jr c,c_find
        call findnext
        jp update
c_prev: call prep
        jr c,c_find
        call findprev
        jp update
c_chg:  call prep
        jr c,c_find
; the Change box, over what is to be changed
chgopen:ld a,(FPL)
        ld (SHOWN),a
.try:   ld hl,s_chg1
        ld de,QBUF
        call ui_cat
        ld hl,FPAT
        ld a,(SHOWN)
        ld c,a
        ld b,0
        ldir
        ld hl,FPL
        cp (hl)
        ld hl,s_chg2
        jr z,.whole
        ld hl,s_chg3
.whole: call ui_cat
        ld hl,QBUF
        ld (GA+4),hl
        call strlen
        ld (GA+6),a
        call G_TEXTW
        ld de,CHGW+1
        or a
        sbc hl,de
        jr c,.fits
        ld hl,SHOWN             ; (a letter is far narrower than the box: never down to none)
        dec (hl)
        jr .try
.fits:
        ld a,11
        ld hl,chgbox
fbox:   ld (MODE),a
        push af
        push hl
        ld hl,FPAT              ; the box edits these in place: Cancel puts them back
        ld de,KEPT
        ld bc,64
        ldir
        ld a,(FCASE)
        ld (de),a
        inc de
        ld a,(FWORD)
        ld (de),a
        pop hl
        pop af
        xor a
        ld (DRAGON),a
        ld (RKEY),a
        call K_DIALOG
        ret nc
        xor a
        ld (MODE),a
        ret

; A box's answer: A = its MODE (10 Find, 11 Change), C = the button
findans:ld b,a
        ld a,c                  ; the buttons are [Change.../All][Cancel][the action]: Cancel to 0, the other to 1
        cp 2
        jr nc,.got
        xor 1
        ld c,a
.got:   or a
        jr z,.cancel
        push bc
        call prep
        pop bc
        ret c                   ; nothing to look for
        ld a,b
        cp 11
        jr z,.chg
        dec c
        jp z,chgopen
        call findnext
        jp update
.cancel:ld hl,KEPT
        ld de,FPAT
        ld bc,64
        ldir
        ld a,(hl)
        ld (FCASE),a
        inc hl
        ld a,(hl)
        ld (FWORD),a
        ret
.chg:   dec c
        jr z,.all
        ; Change: the match that is selected, and on to the next; with none selected, only the next is found
        call ismatch
        jr nz,.find
        ld de,(SELA)
        ld h,d
        ld l,e
        inc hl
        ld (FLAST),hl
        call change
        ret c
        ld de,(CUR)
        call seek
        ld hl,m_changed
        ld (MSG),hl
        jp update
.find:  call findnext
        jp update
.all:   ld hl,$FFFF
        ld (FLAST),hl
        ld de,0
        call change
        ret c
        ld hl,s_changedn
        ld de,STMSG
        call ui_cat
        ld hl,(UNN)
        call ui_dec
        xor a
        ld (de),a
        ld hl,STMSG
        ld (MSG),hl
        ld hl,$FFFF
        ld (STSIG+6),hl
        jp update

; the patterns as they are now: FPL, FRL, FC1, FC2 (the first letter's two cases). Carry = nothing to look for.
prep:   ld hl,FRPL
        call strlen
        ld (FRL),a
        ld hl,FPAT
        call strlen
        ld (FPL),a
        cp 1
        ret c
        ld a,(FPAT)
        ld (FC1),a
        ld (FC2),a
        ld c,a
        ld a,(FCASE)
        or a
        ret nz                  ; (carry clear)
        ld a,c
        or 32
        cp "a"
        jr c,.no
        cp "z"+1
        jr nc,.no
        ld (FC1),a
        sub 32
        ld (FC2),a
.no:    or a
        ret
strlen: ld b,0
.l:     ld a,(hl)
        or a
        ld a,b
        ret z
        inc hl
        inc b
        jr .l

; A = a character: its capital, when case is not matched
fold:   cp "a"
        ret c
        cp "z"+1
        ret nc
        push hl
        ld hl,FCASE
        bit 0,(hl)
        pop hl
        ret nz
        sub 32
        ret
; A = a character: carry = a letter or a digit
isword: cp "0"
        jr c,.no
        cp "9"+1
        ret c
        or 32
        cp "a"
        jr c,.no
        cp "z"+1
        ret
.no:    or a
        ret

; DE = a position with room for the pattern before LEN: Z = it is there. Keeps BC, DE.
matchat:push bc
        push de
        ld hl,FPAT
        ld a,(FPL)
        ld b,a
.l:     call getc
        call fold
        ld c,a
        ld a,(hl)
        call fold
        cp c
        jr nz,.no
        inc hl
        inc de
        djnz .l
        ld a,(FWORD)
        or a
        jr z,.yes
        call getc               ; the one after (at LEN, the end's return)
        call isword
        jr c,.no
        pop de
        push de
        ld a,d
        or e
        jr z,.yes
        dec de
        call getc
        call isword
        jr c,.no
.yes:   pop de
        pop bc
        xor a
        ret
.no:    pop de
        pop bc
        or 1
        ret

; DE = from, BC = where a start must be below: DE = the first match, or carry. FPL at least 1.
findfwd:call K_BUSY
        push de
        ld hl,(LEN)
        ld a,(FPL)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        jr c,.short
        inc hl                  ; past the last start there can be
        ld d,b
        ld e,c
        call umin
        ld (FLIM),hl
        pop de
.blk:   call K_BUSY            ; (every candidate comes back here: a run of the first letter is long work)
        ld hl,(FLIM)
        or a
        sbc hl,de
        jr c,.none
        jr z,.none
        call getc               ; its block into the cache
        ld a,e
        neg
        ld c,a                  ; C = what is left of the block (0 = 256)
        ld a,h
        or a
        jr nz,.full
        ld a,c
        dec a
        cp l
        jr c,.full
        ld c,l
.full:  ld b,c
        push de
        ld l,e
        ld h,0
        add hl,hl
        ld a,h
        add a,DCACHE/256
        ld h,a
        ld a,(FC1)
        ld d,a
        ld a,(FC2)
        ld e,a
.s:     ld a,(hl)
        inc hl
        inc hl
        cp d
        jr z,.cand
        cp e
        jr z,.cand
        djnz .s
        pop de
        ld a,c                  ; on by C
        dec a
        ld l,a
        ld h,0
        inc hl
        add hl,de
        ex de,hl
        call K_BUSY
        jr .blk
.cand:  pop de
        ld bc,-DCACHE
        add hl,bc
        srl h
        rr l
        dec hl                  ; the character's place in the block
        ld e,0
        add hl,de
        ex de,hl
        call matchat
        ret z                   ; (carry clear)
        inc de
        jr .blk
.short: pop de
.none:  scf
        ret

; Z = the selection is a match: SELA, SELB set either way
ismatch:call range
        jr z,.no
        ld hl,(SELB)
        ld de,(SELA)
        or a
        sbc hl,de
        ld a,(FPL)
        ld c,a
        ld b,0
        or a
        sbc hl,bc
        ret nz
        jp matchat
.no:    or 1
        ret

; the next match from the selection (after it, if it is one) or the caret, round to the top
findnext:
        call ismatch
        ld de,(SELB)
        jr z,seek
        call range
        ld de,(SELA)
        jr nz,seek
        ld de,(CUR)
; DE = from: the next match shown, and what to say
seek:   ld (FFROM),de
        ld bc,$FFFF
        call findfwd
        ld hl,0
        jr nc,found
        ld de,0
        ld bc,(FFROM)
        call findfwd
        ld hl,m_fromtop
        jr nc,found
notfound:
        ld hl,m_notfound
        ld (MSG),hl
        ret
; DE = a match, HL = what to say: selected and brought into view
found:  push hl
        ld (ANCH),de
        ld a,(FPL)
        ld l,a
        ld h,0
        add hl,de
        ld (CUR),hl
        ld a,1
        ld (SELON),a
        xor a
        ld (GOALON),a
        FARC 0, endrun
        call cursty
        call visible
        pop hl
        ld (MSG),hl
        ret

; the last match that starts before the selection or the caret, round to the end
findprev:
        call range
        ld hl,(SELA)
        jr nz,.p
        ld hl,(CUR)
.p:     ld (FFROM),hl
        ld hl,$FFFF
        ld (FBEF),hl
        ld (FEND),hl
        ld de,0
.l:     ld bc,$FFFF
        call findfwd
        jr c,.done
        ld (FEND),de
        ld hl,(FFROM)
        scf
        sbc hl,de               ; carry: at or past it
        jr c,.n
        ld (FBEF),de
.n:     inc de
        jr .l
.done:  ld de,(FBEF)
        ld hl,0
        ld a,d
        and e
        inc a
        jr nz,found
        ld de,(FEND)
        ld hl,m_fromend
        ld a,d
        and e
        inc a
        jr nz,found
        jr notfound

; DE = from, FLAST = where a match must start below: every match changed. Carry = none was (and it is said).
change: ld (FFROM),de
        xor a                   ; ---- counted: nothing is touched
        ld h,a
        ld l,a
        ld (NN),hl
        ld (RSZ),hl
        ld hl,(LEN)
        ld (NEWL),hl
.c:     ld bc,(FLAST)
        call findfwd
        jr c,.counted
        ld hl,(NN)
        ld a,h
        or l
        jr nz,.nf
        ld (FIRST),de
.nf:    inc hl
        ld (NN),hl
        ld a,(FPL)
        ld l,a
        ld h,0
        add hl,de
        ld (LASTE),hl
        ld hl,(RSZ)
        ld a,(FPL)
        inc a
        ld c,a
        ld b,0
        add hl,bc
        ld (RSZ),hl
        ld bc,CAP
        or a
        sbc hl,bc
        jr nc,.many
        ld hl,(NEWL)
        ld a,(FRL)
        ld c,a
        ld b,0
        add hl,bc
        ld a,(FPL)
        ld c,a
        or a
        sbc hl,bc
        ld (NEWL),hl
        ld bc,MAX+1
        or a
        sbc hl,bc
        ld hl,m_chgfull
        jr nc,.refuse
        ld de,(LASTE)
        jr .c
.counted:
        ld hl,(NN)
        ld a,h
        or l
        jr nz,.some
        call notfound
        call update
        scf
        ret
.some:  ld hl,(LEN)             ; the longer of the two texts, its end and the records: all must fit the pages
        ld de,(NEWL)
        or a
        sbc hl,de
        add hl,de
        jr nc,.big
        ex de,hl
.big:   inc hl
        ld de,(RSZ)
        add hl,de
        jr c,.many
        ld de,CAP+1
        or a
        sbc hl,de
        jr c,.go
.many:  ld hl,m_chgmany
.refuse:ld (MSG),hl
        call update
        FARC 255, alert
        scf
        ret
.go:    xor a                   ; ---- the records (Undo's room is theirs from here)
        ld (UKIND),a
        ld hl,CAP
        ld de,(RSZ)
        or a
        sbc hl,de
        ld (REC),hl
        ld (SLOT),hl
        ld de,(FIRST)
        ld (PREVE),de
        ld hl,(NN)
        ld (LEFTN),hl
.r:     ld bc,(FLAST)
        call findfwd
        push de
        ld hl,(PREVE)
        ex de,hl
        or a
        sbc hl,de
        ld (IOBUF),hl
        ld hl,IOBUF
        ld de,(SLOT)
        ld bc,1
        call dput
        pop de
        push de
        ld hl,(SLOT)
        inc hl
        ld a,(FPL)
        ld c,a
        ld b,0
        call docmove
        pop hl
        ld a,(FPL)
        ld c,a
        ld b,0
        add hl,bc
        ld (PREVE),hl
        ld hl,(SLOT)
        add hl,bc
        inc hl
        ld (SLOT),hl
        ld hl,LEFTN
        call decw
        ld de,(PREVE)           ; (decw uses DE)
        jr nz,.r
        ; ---- the facts Undo needs, and the text written
        ld hl,(FIRST)
        ld (UFIRST),hl
        ld hl,(NN)
        ld (UNN),hl
        ld hl,(RSZ)
        ld (URSZ),hl
        ld a,(FPL)
        ld (UM),a
        ld (RA),a
        ld a,(FRL)
        ld (URL),a
        ld (RB),a
        ld hl,(NEWL)
        ld de,(LEN)
        or a
        sbc hl,de
        ld (UDLT),hl
        ld (DLT),hl
        ld de,(LASTE)
        ex de,hl
        ld bc,(FIRST)
        or a
        sbc hl,bc
        ld (UOSP),hl            ; from the first match's start to the last one's end, as it was
        ld (OSPAN),hl
        add hl,de
        ld (NSPAN),hl           ; and as it is now
        xor a
        ld (BACK),a
        call rewrite
        ld a,6
        ld (UKIND),a
        call relaid
        or a
        ret

; Undo of it (from page 0's undo)
chundo: xor a
        ld (UKIND),a
        ld hl,(UFIRST)
        ld (FIRST),hl
        ld hl,(UNN)
        ld (NN),hl
        ld hl,CAP
        ld de,(URSZ)
        or a
        sbc hl,de
        ld (REC),hl
        ld a,(URL)
        ld (RA),a
        ld a,(UM)
        ld (RB),a
        ld hl,0
        ld de,(UDLT)
        or a
        sbc hl,de
        ld (DLT),hl
        ld hl,(UOSP)
        ld (NSPAN),hl
        add hl,de
        ld (OSPAN),hl
        ld a,1
        ld (BACK),a
        call rewrite

; one layout from the first match's paragraph to where the lines agree again
relaid: ld hl,(FIRST)
        ld (E_POS),hl
        call parastart
        call lineof
        ld (E_FROM),hl
        ld a,1
        ld (RLSCAN),a
        ld hl,(OSPAN)
        ld (E_DEL),hl
        ld hl,(NSPAN)
        ld (E_INS),hl
        call relay
        jp cursty

; The text from FIRST written again, once: NN matches of RA characters each become RB (the records' old pairs when
; BACK, else FRPL in the first old letter's style); DLT = what the text grows by (may be below 0).
rewrite:ld hl,(REC)
        ld (SLOT),hl
        ld hl,(NN)
        ld (LEFTN),hl
        ld hl,(FIRST)
        ld (WR),hl
        ld (RD),hl
        ld hl,(LEN)             ; where the text (with its end's return) stops
        inc hl
        ld (TEND),hl
        ld hl,(DLT)
        ld a,h
        or l
        jr z,.r
        bit 7,h
        jr nz,.r
        ld hl,(FIRST)           ; it grows: the rest goes up first, so that writing never catches reading
        ld de,(DLT)
        add hl,de
        ld (RD),hl
        push hl
        ld hl,(TEND)
        ld de,(FIRST)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        pop hl
        call docmove
        ld hl,(TEND)
        ld de,(DLT)
        add hl,de
        ld (TEND),hl
.r:     call K_BUSY
        ld hl,IOBUF
        ld de,(SLOT)
        ld bc,1
        call dget
        ld bc,(IOBUF)           ; the gap
        push bc
        call slide
        pop bc
        ld hl,(RD)
        add hl,bc
        ld (RD),hl
        ld hl,(WR)
        add hl,bc
        ld (WR),hl
        ld a,(BACK)
        or a
        jr z,.new
        ld a,(RB)
        ld c,a
        ld b,0
        ld de,(SLOT)
        inc de
        ld hl,(WR)
        call docmove
        jr .on
.new:   ld a,(RB)
        or a
        jr z,.on
        ld hl,IOBUF             ; the first old letter's style
        ld de,(SLOT)
        inc de
        ld bc,1
        call dget
        ld a,(IOBUF+1)
        ld c,a
        ld a,(RB)
        ld b,a
        ld hl,FRPL
        ld de,IOBUF
.f:     ld a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,c
        ld (de),a
        inc de
        djnz .f
        ld a,(RB)
        ld c,a
        ld b,0
        ld hl,IOBUF
        ld de,(WR)
        call dput
.on:    ld a,(RA)
        ld c,a
        ld b,0
        ld hl,(RD)
        add hl,bc
        ld (RD),hl
        ld a,(RB)
        ld c,a
        ld hl,(WR)
        add hl,bc
        ld (WR),hl
        ld a,(UM)
        inc a
        ld c,a
        ld hl,(SLOT)
        add hl,bc
        ld (SLOT),hl
        ld hl,LEFTN
        call decw
        jp nz,.r
        ld hl,(TEND)            ; the tail
        ld de,(RD)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        call slide
        ld hl,(LEN)
        ld de,(DLT)
        add hl,de
        ld (LEN),hl
        jp inval
; BC characters from RD to WR, if they differ
slide:  ld de,(RD)
        ld hl,(WR)
        or a
        sbc hl,de
        ret z
        add hl,de
        jp docmove
; HL = a word, not 0: one less; Z = none left
decw:   ld e,(hl)
        inc hl
        ld d,(hl)
        dec de
        ld (hl),d
        dec hl
        ld (hl),e
        ld a,d
        or e
        ret

FPL:    db 0
FRL:    db 0
FC1:    db 0
FC2:    db 0
FLIM:   dw 0
FFROM:  dw 0
FLAST:  dw 0
FBEF:   dw 0
FEND:   dw 0
NN:     dw 0
RSZ:    dw 0
NEWL:   dw 0
FIRST:  dw 0
LASTE:  dw 0
REC:    dw 0
SLOT:   dw 0
PREVE:  dw 0
LEFTN:  dw 0
WR:     dw 0
RD:     dw 0
TEND:   dw 0
DLT:    dw 0
OSPAN:  dw 0
NSPAN:  dw 0
RA:     db 0
RB:     db 0
BACK:   db 0
s_chg1: db "Change ",34,0
s_chg2: db 34," to:",0
s_chg3: db "...",34," to:",0
CHGW    equ 312                 ; the Change box's line
SHOWN:  db 0                    ; letters of the pattern it shows
KEPT:   ds 66                   ; the patterns and marks as they were when the box opened
s_changedn: db "Changed ",0
