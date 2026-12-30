; Programs loaded from the card (docs/LOADING.md): K_RUN, K_DIR, the bank pool and the line at the bottom.

; HL = a file's name, up to its dot or zero: that program is opened when the caller has returned
K_RUN:  ld de,PNAME
        ld b,8
.c:     ld a,(hl)
        or a
        jr z,.pad
        cp "."
        jr z,.pad
        ld (de),a
        inc hl
        inc de
        djnz .c
        jr .set
.pad:   xor a
.z:     ld (de),a
        inc de
        djnz .z
.set:   ld a,1
        ld (PEND),a
        ret

pending:ld a,(PEND)
        or a
        ret z
        xor a
        ld (PEND),a
        call msgclear
        jp launch

; PNAME = the name. Its window is raised if it is loaded, else it is loaded. A = the window, carry = could not (and a
; line says why). Count first, then take: a refusal changes nothing.
launch: ld a,(PNAME)
        or a
        ret z
        ld a,NPROG              ; loaded already?
.f:     push af
        call progrec
        ld a,(hl)
        or a
        jr z,.fn
        inc hl
        inc hl
        inc hl
        ld de,PNAME
        ld b,8
.cmp:   ld a,(de)
        cp (hl)
        jr nz,.fn
        inc hl
        inc de
        djnz .cmp
        pop af
        push af
        call k_open
        pop af
        or a
        ret
.fn:    pop af
        inc a
        cp NWIN
        jr c,.f
        ld c,NPROG              ; a free window
.s:     ld a,c
        call progrec
        ld a,(hl)
        or a
        jr z,.win
        inc c
        ld a,c
        cp NWIN
        jr c,.s
        ld hl,m_wins
        jp msgfail
.win:   ld hl,BMAP+POOL         ; three free banks
        ld de,LBANKS
        ld b,3
        ld a,POOL
.b:     ex af,af'
        ld a,(hl)
        or a
        jr nz,.bn
        ex af,af'
        ld (de),a
        inc de
        dec b
        jr z,.got
        ex af,af'
.bn:    ex af,af'
        inc hl
        inc a
        cp NBANK
        jr c,.b
        ld hl,m_mem
        jp msgfail
.got:   ld a,c                  ; take them, and fill the entry
        push af
        call progrec
        ex de,hl                ; DE = the entry
        ld hl,LBANKS
        ld b,3
.take:  ld a,(hl)
        ld (de),a
        push hl
        ld l,a
        ld h,0
        push de
        ld de,BMAP
        add hl,de
        pop de
        ld (hl),1
        pop hl
        inc hl
        inc de
        djnz .take
        ld hl,PNAME
        ld bc,8
        ldir
        pop af
        push af
        call mapprog
        ld hl,$8000             ; a short file leaves zeros behind it
        ld de,$8001
        ld bc,$3FFF
        ld (hl),0
        ldir
        ld hl,PNAME
        ld de,FNAME
        ld b,8
.n:     ld a,(hl)
        or a
        jr z,.ext
        ld (de),a
        inc hl
        inc de
        djnz .n
.ext:   ld hl,dotlgp
        ld bc,5
        ldir
        ld hl,FNAME
        ld de,$8000
        ld bc,$4000
        call K_LOAD
        ld hl,m_read
        jr c,.undo
        ld hl,21                ; the header whole, the mark, a version this kernel has
        or a
        sbc hl,bc
        ld hl,m_not
        jr nc,.undo
        ld a,($800C)
        cp "L"
        jr nz,.undo
        ld a,($800D)
        cp "G"
        jr nz,.undo
        ld a,($800E)
        cp api.API_VER+1
        jr nc,.undo
        pop af
        push af
        call header
        pop af
        push af
        call winrec
        call fitwin
        pop af
        push af
        call startprog
        pop af
        push af
        call k_open
        pop af
        or a
        ret
.undo:  pop af
        push hl
        call unload
        pop hl
msgfail:call msgshow
        scf
        ret

; A = a loaded program, its window closed: its banks back, its entry and record empty
unload: push af
        call progrec
        ld b,3
.f:     ld e,(hl)
        ld (hl),0
        inc hl
        ld d,0
        push hl
        ld hl,BMAP
        add hl,de
        ld a,e
        cp POOL
        jr c,.kept
        ld (hl),0
.kept:  pop hl
        djnz .f
        ld b,13
.z:     ld (hl),0
        inc hl
        djnz .z
        pop af
        push af
        call unzoomw            ; the next one in this window has not been zoomed
        pop af
        call winrec
        push ix
        pop hl
        ld b,16
.r:     ld (hl),0
        inc hl
        djnz .r
        ret

; IX = a record: its place and size made ones the desktop allows
fitwin: res 0,(ix+WIN_X)
        res 0,(ix+WIN_W)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,96
        call umax
        ld de,512
        call umin
        ld (ix+WIN_W),l
        ld (ix+WIN_W+1),h
        ex de,hl
        ld hl,512
        or a
        sbc hl,de               ; the rightmost x
        ex de,hl
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        call umin
        ld (ix+WIN_X),l
        ld (ix+WIN_X+1),h
        ld a,(ix+WIN_H)
        cp 24
        jr nc,.h0
        ld a,24
.h0:    cp 185
        jr c,.h1
        ld a,184
.h1:    ld (ix+WIN_H),a
        ld b,a
        ld a,192
        sub b                   ; the lowest y
        ld b,a
        ld a,(ix+WIN_Y)
        cp 8
        jr nc,.y0
        ld a,8
.y0:    cp b
        jr c,.y1
        ld a,b
.y1:    ld (ix+WIN_Y),a
        ret

; HL = the first entry wanted, DE = a 256-byte buffer: up to 16 directory entries (12 of name, 4 of size) into it.
; A = how many, carry = the card could not be read. Fewer than 16 is the end.
K_DIR:  ld (BUFP),de
        push hl
        ld a,4
        call creg
        and $80                 ; fitted?
        pop hl
        scf
        ret z
        REG $C4,0
        push hl
        call cwait
        pop hl
        ld a,$C8                ; the entry to start at, four bytes
        out (SELECT),a
        ld a,l
        out (DATA),a
        ld a,$C9
        out (SELECT),a
        ld a,h
        out (DATA),a
        REG $CA,0
        REG $CB,0
        REG $C2,7
        ld a,1
        ld (FOPEN),a
        call cwait
        jr c,.fail
        call avail              ; DE = bytes, 0 to 256
        ld a,d
        or e
        jr z,.got
        push de
        ld a,$C7
        out (SELECT),a
        ld c,DATA
        ld b,e
        ld hl,(BUFP)
        inir
        pop de
.got:   push de
        call fclose
        pop de
        ld a,e
        rrca
        rrca
        rrca
        rrca
        and 15
        bit 0,d
        jr z,.n
        ld a,16
.n:     or a
        ret
.fail:  call fdrop
        scf
        ret

; ---- the line at the bottom ----------------------------------------------------------------------------------------
; HL = a length and the letters
msgshow:ld a,(hl)
        ld (MSGLEN),a
        inc hl
        ld (MSG),hl
msgdmg: ld hl,0
        ld de,512
        ld bc,184*256+192
        jp damage
msgclear:
        push af
        push bc
        push de
        push hl
        ld hl,(MSG)
        ld a,h
        or l
        jr z,.n
        ld hl,0
        ld (MSG),hl
        push ix
        call msgdmg
        pop ix
.n:     pop hl
        pop de
        pop bc
        pop af
        ret

m_wins: db m_mem-m_wins-1
        db "No room for another window."
m_mem:  db m_read-m_mem-1
        db "Not enough memory for another program."
m_read: db m_not-m_read-1
        db "That file cannot be read."
m_not:  db m_end-m_not-1
        db "That is not a program for this desktop."
m_end:
dotlgp: db ".LGP",0
