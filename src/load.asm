; Programs loaded from the card (docs/LOADING.md): K_RUN, K_DIR, the bank pool and the line at the bottom.

; HL = a file's name, up to its dot or zero: that program is opened when the caller has returned
K_RUN:  ld de,RNAME             ; not PNAME: the start loads the programs through that, and their init may call this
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

pending:ld a,(PEND)             ; 1 = K_RUN, 2 = K_RUNDOC
        or a
        ret z
        dec a
        jr z,.run
        ld a,(DLG)              ; a document waits until no box is asked for: its program may want one
        or a
        ret nz
        inc a
        ld (DOCREQ),a
.run:   xor a
        ld (PEND),a
        ld hl,RNAME
        ld de,PNAME
        ld bc,8
        ldir
        call msgclear
        call launch
        ld hl,DOCREQ            ; 1 still: it was open already (a new one has taken it, docnew)
        ld e,(hl)
        ld (hl),0
        ret c                   ; refused: the document is forgotten
        dec e
        ret nz
        ld a,(ZLIST)            ; raised: tell it
        call mapprog
        ld a,($800E)
        cp DOCAPI
        ret c
        ld a,(ZLIST)
        inc a
        ld (DOCWIN),a
        ld c,api.KEY_DOC
        jp tokey
DOCAPI  equ 18                  ; the first API with K_DOCGET
; the program just loaded into LWIN, before its init: a document that came with it is its own
docnew: ld a,(DOCREQ)
        or a
        ret z
        xor a
        ld (DOCREQ),a
        ld a,(LHEAD+14)
        cp DOCAPI
        ret c
        ld a,(LWIN)
        inc a
        ld (DOCWIN),a
        ret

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
.win:   ld a,c                  ; (nothing is taken until the header has been read and the banks counted)
        ld (LWIN),a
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
        call K_ROPEN
        ld hl,m_read
        jp c,msgfail
        ld de,LHEAD
        ld bc,LXHEAD
        call K_READ
        ld hl,m_read
        jp c,msgfail
        ld (LGOT),bc
        ld a,(LHEAD+14)         ; bit 7 of the version: an icon block follows the first 57 bytes (docs/LAUNCHER.md)
        ld e,a
        and $80
        ld (LFLAG),a
        ld a,e
        and $7F                 ; (the program sees its version as it was)
        ld (LHEAD+14),a
        ld hl,21                ; the header whole, the mark, a version this kernel has
        or a
        sbc hl,bc
        ld hl,m_not
        jp nc,.refuse
        ld a,(LHEAD+12)
        cp "L"
        jp nz,.refuse
        ld a,(LHEAD+14)
        cp api.API_VER+1
        jp nc,.refuse
        ld de,0                 ; E = code pages, D = data pages
        ld a,(LHEAD+13)
        cp "G"
        jr z,.count
        cp "X"
        jp nz,.refuse
        ld a,(LGOT)
        cp LXHEAD
        jp c,.refuse
        ld bc,(LHEAD+LX_LEN)    ; the base image: the header to 16K
        push hl
        ld hl,$4000
        or a
        sbc hl,bc
        jr c,.badlen
        ld hl,LXHEAD-1
        or a
        sbc hl,bc
        jr nc,.badlen
        pop hl
        ld de,(LHEAD+LX_CODE)
        ld a,e
        cp NPAGE+1
        jp nc,.refuse
        ld a,d
        cp NPAGE+1
        jp nc,.refuse
        add a,e
        cp NPAGE+1
        jp nc,.refuse
        jr .count
.badlen:pop hl
        jp .refuse
.count: ld (LNC),de
        ld hl,LBLK              ; no block: the name shown is the file's
        ld (hl),0
        ld a,(LFLAG)
        or a
        jr z,.nob
        ld hl,(LGOT)
        ld de,LXHEAD
        or a
        sbc hl,de
        ld hl,m_not
        jp nz,.refuse
        ld de,LBLK
        ld bc,LBLKH
        call exact
        ld hl,m_read
        jp c,.refuse
        ld hl,(LBLK)
        ld de,"C"*256+"I"
        or a
        sbc hl,de
        ld hl,m_not
        jp nz,.refuse
        ld hl,(LBLK+2)          ; the block's length, this head included: the icon at least, 8K at most
        ld de,LBLKH+1152
        or a
        sbc hl,de
        ld hl,m_not
        jp c,.refuse
        ld hl,(LBLK+2)
        ld de,$2001
        or a
        sbc hl,de
        ld hl,m_not
        jp nc,.refuse
.nob:   ld de,(LNC)
        ld a,d                  ; C = banks wanted, B = free ones
        add a,e
        add a,3
        ld c,a
        ld hl,BMAP+POOL
        ld e,NBANK-POOL
        ld b,0
.fr:    ld a,(hl)
        or a
        jr nz,.used
        inc b
.used:  inc hl
        dec e
        jr nz,.fr
        ld a,b
        cp c
        ld hl,m_mem
        jp c,.refuse
        ; all that can be checked has been: say so (at once: the card is slow), and take them
        call opening
        ld a,(LWIN)
        call progrec
        ld b,3
.base:  call take
        ld (hl),a
        inc hl
        djnz .base
        ld de,PNAME
        ex de,hl
        ld bc,8
        ldir
        ld a,(LWIN)
        call pagerec            ; (its entry is zeros)
        ld de,(LNC)
        ld a,(LWIN)             ; how many it was loaded with (K_PGGIVE)
        ld c,a
        ld b,0
        push hl
        ld hl,PGBASE
        add hl,bc
        ld a,e
        add a,d
        ld (hl),a
        pop hl
        or a
        jr z,.taken
        ld b,a
.pg:    call take
        ld (hl),a
        inc hl
        djnz .pg
        ld a,d                  ; the data pages start as zeros
        or a
        jr z,.taken
        ld b,a
.zp:    dec hl
        push bc
        push hl
        ld a,(hl)
        call dmazero
        pop hl
        pop bc
        jp c,.lost
        djnz .zp
.taken: ld a,(LWIN)
        call mapprog
        ld hl,$8000             ; a short file leaves zeros behind it
        ld de,$8001
        ld bc,$3FFF
        ld (hl),0
        ldir
        ld hl,LHEAD
        ld de,$8000
        ld bc,(LGOT)
        ldir                    ; DE = where the rest goes
        ld a,(LFLAG)            ; the rest of the icon block is not the program's: read away into its data (startprog
        or a                    ; clears that)
        jr z,.plain
        push de
        ld hl,(LBLK+2)
        ld de,-LBLKH
        add hl,de
        ld b,h
        ld c,l
        ld de,$C000
        call exact
        pop de
        jp c,.lost
.plain:
        ld a,(LHEAD+13)
        cp "X"
        jr z,.lx
        ld hl,$C000             ; "LG": the rest, 16K in all at most
        or a
        sbc hl,de
        ld b,h
        ld c,l
        call K_READ
        jr c,.lost
        jr .end
.lx:    ld hl,(LHEAD+LX_LEN)    ; "LX": exactly the rest of the base image ...
        ld bc,-LXHEAD
        add hl,bc
        ld b,h
        ld c,l
        call exact
        jr c,.lost
        ld a,(LWIN)             ; ... and each code page whole, loaded through slot 5
        call pagerec
        ld a,(LNC)
        or a
        jr z,.end
        ld b,a
.code:  push bc
        push hl
        ld a,(hl)
        call show5
        ld de,$A000
        ld bc,$2000
        call exact
        pop hl
        pop bc
        jr c,.lost
        inc hl
        djnz .code
        ld a,(LWIN)
        call mapprog
.end:   ld de,LTAIL             ; nothing may follow
        ld bc,1
        call K_READ
        jr c,.lost
        ld a,b
        or c
        jr nz,.lost
        call K_RCLOSE
        ld a,(LWIN)
        push af
        call header
        pop af
        push af
        call winrec
        call fitwin
        call docnew
        pop af
        push af
        call startprog
        pop af
        push af
        call k_open
        call opened
        pop af
        or a
        ret
.lost:  ld a,(FOPEN)            ; after the banks were taken: given back
        or a
        call nz,fdrop
        ld a,(LWIN)
        call unload
        ld hl,m_read
        jp msgfail
.refuse:push hl                 ; before: only the file is open
        ld a,(FOPEN)
        or a
        call nz,fdrop
        pop hl
msgfail:call msgshow
        scf
        ret

; "Opening <name>..." on the bottom line, painted at once (no program is called: a file is open). What the line said
; before (a program that could not be put back at the start) comes back when the program is in.
opening:ld hl,(MSG)
        ld (LOLD),hl
        ld a,(MSGLEN)
        ld (LOLDLEN),a
        ld hl,o_open
        ld de,OPENMSG+1
        ld bc,8
        ldir
        ld hl,LBLK+4            ; the block's name, else the file's
        ld b,15
        ld a,(LBLK)
        or a
        jr z,.file
        ld a,(hl)
        or a
        jr nz,.n
.file:  ld hl,PNAME
        ld b,8
.n:     ld a,(hl)
        or a
        jr z,.d
        ld (de),a
        inc hl
        inc de
        djnz .n
.d:     ld a,"."
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld hl,-(OPENMSG+1)
        add hl,de
        ld a,l
        ld (OPENMSG),a
        ld hl,OPENMSG
        call msgshow
        ld hl,0
        ld de,512
        ld bc,184*256+192
        call msgstrip
        jp G_NOCLIP
; the program is in: the line goes, or says again what it said
opened: ld hl,(LOLD)
        ld a,h
        or l
        jp z,msgclear
        ld (MSG),hl
        ld a,(LOLDLEN)
        ld (MSGLEN),a
        jp msgdmg
; the line, if it still says "Opening ..." (BREAK while the program started)
openclr:ld hl,(MSG)
        ld de,OPENMSG+1
        or a
        sbc hl,de
        ret nz
        jp msgclear
o_open: db "Opening "
OPENMSG:ds 1+8+15+3
LOLD:   dw 0
LOLDLEN:db 0
LFLAG:  db 0                    ; the file has an icon block
LBLKH   equ 20                  ; "IC", its length, the name shown (16)
LBLK:   ds LBLKH

; BC bytes to DE from the file, all of them: carry if it ends first or fails
exact:  push bc
        call K_READ
        pop hl
        ret c
        or a
        sbc hl,bc
        ret z
        scf
        ret
; A = a free bank, marked as window LWIN's. There is one. Keeps BC, DE, HL.
take:   push hl
        push bc
        ld hl,BMAP+POOL
        ld c,POOL
.f:     ld a,(hl)
        or a
        jr z,.got
        inc hl
        inc c
        jr .f
.got:   ld a,(LWIN)
        inc a
        ld (hl),a
        ld a,c
        pop bc
        pop hl
        ret

; A = a loaded program, its window closed: its banks back, its entry, pages and record empty
unload: push af
        ld c,a
        inc c
        ld hl,PALWIN            ; its palette goes with it: the number may be given out again
        ld a,c
        cp (hl)
        jr nz,.pal
        ld (hl),0
.pal:   ld hl,DOCWIN            ; and a document it never took
        cp (hl)
        jr nz,.doc
        ld (hl),0
.doc:   call x_floatoff           ; and its float picture (slot 1), while the banks still say whose
        ld hl,BMAP+POOL
        ld b,NBANK-POOL
.f:     ld a,(hl)
        cp c
        jr nz,.n
        ld (hl),0
.n:     inc hl
        djnz .f
        pop af
        push af
        call progrec
        ld b,16
        call .z
        pop af
        push af
        call pagerec
        ld b,NPAGE
        call .z
        pop af
        push af
        call unzoomw            ; the next one in this window has not been zoomed
        pop af
        call winrec
        push ix
        pop hl
        ld b,16
.z:     ld (hl),0
        inc hl
        djnz .z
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
K_DIR:  ld a,(FOPEN)            ; a file open (K_ROPEN, K_WOPEN) has the card
        or a
        scf
        ret nz
        ld (BUFP),de
        push hl
        ld a,4
        call creg
        and $80                 ; fitted?
        pop hl
        scf
        ret z
        xor a
        ld (DEAD),a
        call fpay
        call nc,cidle           ; a command still running would have ours ignored
        ret c
        REG $C4,0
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
; the desktop icons' lines (src/deskicon.asm): resident, as MSG points at them
m_trash:  db m_nofiles-m_trash-1
        db "Drag a file from Files here to delete it."
m_nofiles:db dotlgp-m_nofiles-1
        db "Cannot open Files: is the card in, with FILES.LGP?"
dotlgp: db ".LGP",0
