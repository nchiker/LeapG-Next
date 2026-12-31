; Write: files, printing and the boxes (the base image's half of slot 5).

init:   ld (WINP),ix
        ld (UI_WIN),ix
        call enter
        call takedoc            ; opened with a document: loaded at the first tick
        ld a,2
        call K_GRAB
        ld a,255
        ld (CHI),a
        ld hl,$FFFF
        ld (LBASE),hl
        ld (WPOS),hl
        call widthsinit
        call newstyles
        call newtables
        ld a,DEFATT
        ld (CURSTY),a
        ld hl,$FFFF
        ld (DROPP),hl
        ld hl,ONE
        ld (hl),CR
        inc hl
        ld (hl),0
        dec hl
        ld de,0
        ld bc,1
        call dput
        ld a,255
        ld (CLICKT),a
        call measure
        call layout0
        call effect
        call allsigs
        FARC 0, flags
        ld ix,(WINP)
        ld hl,menus
        jp K_MENU

; FONTW's pages are filled as widths are wanted (fpage)
widthsinit:
        ld a,$FF
        ld (FKEY),a
        ld (FSLOTK),a
        ld (FSLOTK+1),a
        ld (FSLOTK+2),a
        ld (FSLOTK+3),a
        ld a,3
        ld (FNEXT),a
        xor a
        ld (GFACE),a
        ld (EFFF),a
        ld (EFFFM),a
        ret

; The tables as a new text has them: a style for each font byte (0-31: style = font), and ruler 0 with today's look.
newtables:
        ld hl,HDR               ; no header, no footer
        ld de,HDR+1
        ld bc,2*HFSZ-1
        ld (hl),0
        ldir
        ld hl,RBUF
        ld de,RBUF+1
        ld bc,31
        ld (hl),0
        ldir
        ld a,DEFATT
        ld (RBUF),a
        xor a
        ld (RCOK),a
        dec a
        ld (PFOFF),a            ; (no change set)
        xor a
        call putrul
        ld a,1
        ld (NRUL),a
        ret
; the styles of a new program: 0-31 the font bytes in the system face
newstyles:
        xor a
        ld (SFULL),a
        ld hl,STYF
        ld de,STYF+1
        ld bc,255
        ld (hl),0
        ldir
        ld hl,STYX
        ld de,STYX+1
        ld bc,255
        ld (hl),0
        ldir
        ld hl,STYF
        ld b,32
        xor a
.s:     ld (hl),a
        inc l
        inc a
        djnz .s
        ld a,32
        ld (NSTY),a
        ret

; an empty, unnamed text
newdoc: call newtables
        ld hl,0
        ld (LEN),hl
        xor a
        ld (NAME),a
        ld (EOL),a
        call endmark
fresh:  ld hl,0
        ld (CUR),hl
        ld (TOP),hl
        ld (MSG),hl
        ld (WORDS),hl
        xor a
        ld (SELON),a
        ld (DRAGON),a
        ld (DIRTY),a
        ld (UKIND),a
        ld (GOALON),a
        ld (MFAIL),a
        ld (RKEY),a
        ld (CHANGED),a
        ld (ASVNAME),a
        ld (AFAIL),a            ; another text: its copy is tried afresh
        ld (NEWPIC),a
        ld (NEWPIC+1),a
        inc a
        ld (WDIRTY),a
        FARC 2, picgc           ; pictures nothing refers to are let go
        call measure            ; (the paper may be another)
        call cursty
        call layout0
        call retitle
        jp repaint
; the pair at LEN: a return with ruler 0
endmark:ld hl,ONE
        ld (hl),CR
        inc hl
        ld (hl),0
        dec hl
        ld de,(LEN)
        ld bc,1
        jp dput

setname:ld de,NAME
        ld bc,13
        ldir
        ret

; HL = a name: Z = it ends in the three letters at DE
isext:  ld a,(hl)
        or a
        jr z,.no
        inc hl
        cp "."
        jr nz,isext
        ld b,3
.c:     ld a,(de)
        cp (hl)
        ret nz
        inc de
        inc hl
        djnz .c
        ld a,(hl)
        or a
        ret
.no:    or 1
        ret

; ---- reading ---------------------------------------------------------------------------------------------------------
; FD_NAME read; a failure says why and leaves the text, but for a card that stops while it is being read the second time.
; What the file is, its first bytes say: "WRI1" or "WRI2", whatever its name. The first reading checks all of it (the
; card, the size, a text's length with its line ends made returns); only then is the text there thrown away.
load:   xor a
        ld (PLATE),a
        ld hl,FD_NAME
        call fd_find
        dec a
        ld hl,m_nocard
        jp z,.no
        dec a
        ld hl,m_notfound
        jp z,.no
        ld a,(FD_SIZE+3)
        or a
        ld hl,m_big
        jp nz,.no
        ld hl,(FD_SIZE)
        ld (SIZEB),hl
        ld a,(FD_SIZE+2)        ; an emptied autosave copy (dropcopy: its text has been saved) is not a text to load
        or h
        or l
        jr nz,.full
        ld hl,FD_NAME
        call isasv
        ld hl,m_emptycopy
        jp z,.no
.full:  ld hl,FD_NAME           ; the name, put by
        ld de,PSNAME
        ld bc,13
        ldir
        ld hl,HEAD
        ld de,HEAD+1
        ld bc,11
        ld (hl),0
        ldir
        ld hl,PSNAME
        call K_ROPEN
        ld hl,m_read
        jp c,.no
        ld de,HEAD
        ld bc,12
        call kread
        ld hl,m_read
        jp c,.no
        ld (GOT_),bc
        call iswri
        ld a,(ISWRI)
        or a
        jr z,.plain
        call checkwri           ; HL = what is wrong, or 0
        ld a,h
        or l
        jp nz,.close
        ld a,(ISWRI)
        dec a
        jp z,.drain
        ld a,(HEAD+10)
        or a
        jp z,.drain
        FARC 2, picscan         ; to the end of the file, and room for them, before anything goes
        ld a,h
        or l
        jp nz,.close
        jp .second
.plain: call foreign
        ld hl,m_notwri
        jp z,.close
        ld hl,PSNAME
        ld de,s_wri
        call isext
        jr nz,.txt
        ld hl,m_notwri
        jp .close
.txt:   ld a,(FD_SIZE+2)        ; 64K or more cannot fit
        or a
        ld hl,m_big
        jp nz,.close
        xor a
        ld (ISWRI),a
        call txstart            ; counted only
        ld hl,HEAD
        ld bc,(GOT_)
        call txbytes
.tl:    ld de,RUNBUF
        ld bc,256
        call kread
        ld hl,m_read
        jp c,.no
        ld a,b
        or c
        jr z,.tend
        ld hl,RUNBUF
        call txbytes
        ld hl,(TXLEN)
        ld de,MAX+1
        or a
        sbc hl,de
        jr c,.tl
        ld hl,m_big
        jp .close
.tend:  ld hl,(TXLEN)
        ld de,MAX+1
        or a
        sbc hl,de
        ld hl,m_big
        jp nc,.close
        jr .second
.drain: ld de,RUNBUF            ; the rest of a Write file read through: the card can give it all
        ld bc,256
        call kread
        ld hl,m_read
        jp c,.no
        ld a,b
        or c
        jr nz,.drain
.second:call K_RCLOSE
        ld hl,m_read
        jp c,.no
        ld hl,PSNAME
        call K_ROPEN
        ld hl,m_read
        jp c,.no
        xor a                   ; from here the old text goes
        ld (UKIND),a
        ld a,(PLATE)
        or a
        jr z,.tables
        FARC 2, picswap         ; (picscan saw that it fits)
        jr c,.lost
.tables:call newtables
        ld a,(ISWRI)
        or a
        jr z,.ltxt
        call loadwri
        jr c,.lost
        xor a
        ld (EOL),a
        jr .ok
.ltxt:  call loadtxt
        jr c,.lost
.ok:    call K_RCLOSE
        ld ix,(WINP)
        ld (UI_WIN),ix
        xor a
        ld (FD_ON),a
        ld hl,PSNAME
        call setname
        call fresh
        call opened
        ld a,(LTRUNC)           ; (more lines than are shown: say that instead)
        or a
        jr z,.no
        ld hl,m_lines
        jr .no
.lost:  call newdoc
        ld hl,m_lost_read
        jr .no
.close: push hl
        call K_RCLOSE
        pop hl
.no:    ld (MSG),hl
        ret

; a picture given as the document: Z. As text it could be saved over, and spoilt.
foreign:ld a,(DOCL)
        dec a
        ret nz
        ld hl,(HEAD)
        ld de,"P"+256*"N"
        or a
        sbc hl,de
        ret nz
        ld hl,(HEAD+2)
        ld de,"T"+256*"1"
        sbc hl,de               ; (no carry after equal)
        ret
; HEAD's first bytes: ISWRI = 1 (WRI1), 2 (WRI2), 0
iswri:  xor a
        ld (ISWRI),a
        ld hl,HEAD
        ld de,s_magic
        ld b,3
.m:     ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz .m
        ld a,(hl)
        cp "1"
        ld a,1
        jr z,.s
        ld a,(hl)
        cp "2"
        ret nz
        ld a,2
.s:     ld (ISWRI),a
        ret
; the header against the file's size: HL = 0 it is right, else what to say
checkwri:
        ld bc,(HEAD+6)          ; the characters
        ld hl,MAX
        or a
        sbc hl,bc
        jp c,.bad
        ld hl,8
        ld a,(ISWRI)
        dec a
        jr z,.len
        ld a,(HEAD+5)           ; 0, 1: rulers an older Write would not lay out; 2: header, footer, page breaks
        cp 4
        jp nc,.bad
        ld a,(HEAD+11)          ; pictures (the word at 10): only with header byte 5 = 3
        or a
        jp nz,.bad
        ld a,(HEAD+10)
        or a
        jr z,.nop
        cp PICN_+1
        jp nc,.bad
        ld a,(HEAD+5)
        cp 3
        jp nz,.bad
.nop:
        ld hl,8
        ld a,(HEAD+8)
        or a
        jp z,.bad
        ld a,(HEAD+9)
        or a
        jr z,.bad
        cp MAXRUL+1
        jr nc,.bad
        ld a,(HEAD+9)           ; 12 + styles * 4 + rulers * 32
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(HEAD+8)
        ld e,a
        ld d,0
        add hl,de
        add hl,hl
        add hl,hl
        ld de,12
        add hl,de
.len:   xor a                   ; + 2 * characters + 1, in A:HL
        add hl,bc
        adc a,0
        add hl,bc
        adc a,0
        ld de,1
        add hl,de
        adc a,0
        ld e,a
        ld a,(ISWRI)
        cp 2
        ld a,e
        jr nz,.nohf
        ld a,(HEAD+5)
        cp 2
        ld a,e
        jr c,.nohf
        ld de,2*HFSZ            ; the header and footer at the end
        add hl,de
        adc a,0
.nohf:  ld (PBASE),hl
        ld (PBASE+2),a
        ld e,a
        ld a,(ISWRI)
        dec a
        jr z,.exact
        ld a,(HEAD+10)
        or a
        jr z,.exact
        ld a,(FD_SIZE+2)        ; pictures follow: at least this much (picscan checks the rest)
        ld c,a
        push hl
        ld hl,(FD_SIZE)
        ex de,hl
        ld b,l                  ; B = the need's top
        pop hl                  ; HL = the need
        ex de,hl
        or a
        sbc hl,de
        ld a,c
        sbc a,b
        jr c,.bad
        jr .right
.exact: ld a,e
        ld de,(FD_SIZE)
        or a
        sbc hl,de
        jr nz,.bad
        ld hl,FD_SIZE+2
        cp (hl)
        jr nz,.bad
.right: ld hl,0
        ret
.bad:   ld hl,m_notwri
        ret
; C:HL = a Write file's length without its pictures
pbase:  ld hl,(PBASE)
        ld a,(PBASE+2)
        ld c,a
        ret
PBASE:  ds 3

; K_READ and K_WRITE for Write's loops (each certain to end): bytes moved = busy, not stuck
kread:  call K_READ
        ret c
        ld a,b
        or c                    ; (carry clear)
        call nz,K_BUSY
        ret
kwrite: call K_WRITE
        ret c
        jp K_BUSY

; BC bytes to DE from the file, all of them: carry if it ends first or fails
rd:     push bc
        call kread
        pop hl
        ret c
        or a
        sbc hl,bc
        ret z
        scf
        ret

; a Write file, from its start: tables, text, attributes. Carry = failed.
loadwri:ld de,HEAD
        ld bc,8
        ld a,(ISWRI)
        cp 1
        jr z,.h
        ld bc,12
.h:     call rd
        ret c
        ld bc,(HEAD+6)
        ld (LEN),bc
        ld a,(HEAD+4)
        and 1
        ld (PAGE),a
        ld a,(ISWRI)
        dec a
        call nz,loadtabs
        ret c
        ; the characters, 256 at a time
        ld hl,0
        ld (CRI),hl
.t:     ld hl,(LEN)
        ld de,(CRI)
        or a
        sbc hl,de
        jr z,.atts
        call upto256
        push bc
        ld de,RUNBUF
        call rd
        pop bc
        ret c
        push bc
        ld hl,RUNBUF
        ld de,IOBUF
        ld a,c
.p:     push af
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        xor a
        ld (de),a
        inc de
        pop af
        dec a
        jr nz,.p
        pop bc
        push bc
        ld hl,IOBUF
        ld de,(CRI)
        call dput
        pop bc
        ld hl,(CRI)
        add hl,bc
        ld (CRI),hl
        jr .t
.atts:  call endmark            ; (the end's return, its ruler to come)
        ld hl,0
        ld (CRI),hl
.a:     ld hl,(LEN)
        inc hl
        ld de,(CRI)
        or a
        sbc hl,de
        jr nz,.a1
        ld a,(ISWRI)
        cp 2
        jr nz,.nhf
        ld a,(HEAD+5)
        cp 2
        jr c,.nhf
        ld de,HDR
        ld bc,2*HFSZ
        call rd
        ret c
        ld hl,HDR
        call hfsane
        ld hl,FTR
        call hfsane
.nhf:   ld a,(ISWRI)
        cp 2
        jr nz,.npic
        ld a,(HEAD+10)
        or a
        jr z,.npic
        FARC 2, picload
        ret
.npic:  or a
        ret
.a1:    call upto256
        push bc
        ld de,RUNBUF
        call rd
        pop bc
        ret c
        push bc
        ld hl,IOBUF
        ld de,(CRI)
        call dget
        pop bc
        push bc
        ld ix,IOBUF
        ld hl,RUNBUF
        ld b,c                  ; (0 = 256)
.f:     push bc
        ld e,(hl)
        ld a,(ISWRI)
        cp 2
        jr z,.two
        ld a,e                  ; WRI1: the font byte, on a return also the alignment
        and $7F
        ld e,a
        and ALMASK
        cp ALMASK
        jr nz,.al
        ld a,e
        and $FF-ALMASK
        ld e,a
.al:    ld a,(ix+0)
        cp CR
        jr z,.ret
        ld a,e
        and STYMASK
        jr .set
.ret:   push hl
        push bc
        ld a,e
        and STYMASK
        ld (PFTMP),a
        ld a,e
        rlca
        rlca
        rlca
        and 3
        ld (PFTMP+1),a
        ld hl,PFTMP
        ld bc,2                 ; (mark and alignment)
        call pfset
        ld d,0
        call rulmod
        pop bc
        pop hl
        jr .set
.two:   ld a,(ix+0)             ; WRI2: an index, held to the table; a style's becomes Write's number for it
        cp CR
        jr z,.tworet
        ld a,e                  ; a picture's: its number in the file becomes its slot
        inc a
        jr nz,.text_
        ld a,(HEAD+10)
        ld d,a
        ld a,(ix+0)
        sub PICCH
        jr c,.text_
        cp d
        jr nc,.text_
        push hl
        add a,SMAP&255
        ld l,a
        ld h,SMAP/256
        ld a,(hl)
        pop hl
        add a,PICCH
        ld (ix+0),a
        ld a,PICATT
        jr .set
.text_:
        ld a,(HEAD+8)
        ld d,a
        ld a,e
        cp d
        jr c,.tw1
        xor a
.tw1:   push hl
        ld l,a
        ld h,FMAP/256
        ld a,(hl)
        pop hl
        jr .set
.tworet:ld a,(NRUL)
        ld d,a
        ld a,e
        cp d
        jr c,.set
        xor a
.set:   ld (ix+1),a
        inc hl
        inc ix
        inc ix
        pop bc
        dec b
        jp nz,.f
        pop bc
        push bc
        ld hl,IOBUF
        ld de,(CRI)
        call dput
        pop bc
        ld hl,(CRI)
        add hl,bc
        ld (CRI),hl
        jp .a
; HL = a header or footer read: its length held to what there is
hfsane: ld a,(hl)
        cp HFMAX+1
        ret c
        ld (hl),0
        ret
; HL = how many are left (not 0): BC = up to 256 of them
upto256:ld b,h
        ld c,l
        ld a,h
        or a
        ret z
        ld bc,256
        ret
; a WRI2 file's styles and rulers into the table page. Carry = failed.
loadtabs:
        ld a,(HEAD+8)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl               ; bytes of styles
        ld de,0                 ; where in the page
        call .block
        ret c
        ld a,(HEAD+8)
        ld b,a
        ld hl,0
        ld (CRI),hl
        xor a
        ld (SFULL),a
.s:     push bc                 ; the fonts to STYF
        ld hl,(CRI)
        add hl,hl
        add hl,hl
        ld de,RUNBUF
        ld bc,4
        ld a,TABP
        call frompage
        ld c,0                  ; C = the face: only a file that says it has faces
        ld a,(HEAD+5)
        cp 3
        jr nz,.nf
        ld a,(RUNBUF+2)
        and 3
        add a,a
        add a,a
        ld c,a
        ld a,(RUNBUF+1)
        and 3
        or c
        ld c,a
.nf:    ld a,(RUNBUF)
        ld b,a
        call findsty
        ld hl,(CRI)
        ld h,FMAP/256
        ld (hl),a
        ld hl,CRI
        inc (hl)
        pop bc
        djnz .s
        ld a,(SFULL)            ; (kept: the status line may be drawn, and take SFULL, before the file is open)
        ld (LSFULL),a
        ld a,(HEAD+9)
        ld (NRUL),a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,TABRUL
        call .block
        ret c
        ld a,(HEAD+9)
        ld c,a
        ld b,0
.r:     push bc
        ld a,b
        call getrul
        pop bc
        ld l,b
        ld h,RMARK/256
        ld a,(RBUF)
        ld e,a
        ld a,(HEAD+8)
        ld d,a
        ld a,e
        cp d
        jr c,.ok
        xor a
.ok:    ld l,a
        ld h,FMAP/256
        ld a,(hl)
        ld (RBUF),a
        call sane
        push bc
        ld a,b
        call putrul
        pop bc
        inc b
        ld a,b
        cp c
        jr c,.r
        or a
        ret
; HL = bytes of the file, to the table page from DE: 512 at a time
.block: ld a,h
        or l
        ret z                   ; (carry clear)
        ld bc,512
        push hl
        or a
        sbc hl,bc
        pop hl
        jr nc,.full
        ld b,h
        ld c,l
.full:  push hl
        push de
        push bc
        ld de,NEWBUF
        call rd
        pop bc
        pop de
        pop hl
        ret c
        push hl
        push bc
        push de
        ex de,hl
        ld de,NEWBUF
        ld a,TABP
        call topage
        pop de
        pop bc
        ex de,hl
        add hl,bc
        ex de,hl
        pop hl
        or a
        sbc hl,bc
        jr .block

; RBUF's alignment, spacing and tabs held to what there is
sane:   ld hl,RBUF+1
        ld a,(hl)
        cp 4
        jr c,.a
        ld (hl),0
.a:     inc hl
        ld a,(hl)
        cp 3
        jr c,.s
        ld (hl),0
.s:     inc hl
        ld a,(hl)
        cp 11
        jr c,.n
        ld (hl),10
.n:     ld hl,RBUF+RULFLAG
        ld a,(hl)
        and 1
        ld (hl),a
        inc hl
        ld (hl),0
        ld hl,RBUF+12           ; a tab far off would not be reached in a sitting: held
        push bc                 ; (the caller's count)
        ld b,10
.t:     inc hl
        ld a,(hl)
        cp 4
        jr c,.ok
        ld (hl),3
        dec hl
        ld (hl),$FF
        inc hl
.ok:    inc hl
        djnz .t
        pop bc
        ret
; ---- a text file: its line ends made returns ------------------------------------------------------------------------
txstart:ld hl,0
        ld (TXLEN),hl
        ld (TXCR),hl
        ld (TXLF),hl
        ld (TXCRLF),hl
        xor a
        ld (TXPREV),a
        ld (TXN),a
        ret
; HL = bytes, BC = how many
txbytes:ld a,b
        or c
        ret z
        ld a,(hl)
        inc hl
        dec bc
        push hl
        push bc
        call txbyte
        pop bc
        pop hl
        jr txbytes
txbyte: ld e,a
        ld a,(TXPREV)
        or a
        jr z,.n
        xor a
        ld (TXPREV),a
        ld a,e
        cp LF
        jr nz,.n
        ld hl,TXCRLF            ; CR LF: one return
        call incw
        ld hl,(TXCR)
        dec hl
        ld (TXCR),hl
        ret
.n:     ld a,e
        cp CR
        jr nz,.lf
        ld a,1
        ld (TXPREV),a
        ld hl,TXCR
        call incw
        ld e,CR
        jr .emit
.lf:    cp LF
        jr nz,.emit
        ld hl,TXLF
        call incw
        ld e,CR
.emit:  ld a,(ISWRI)            ; 0: counted only; else (3) stored
        or a
        jr z,.count
        ld a,(TXN)
        ld l,a
        ld h,0
        add hl,hl
        ld bc,IOBUF
        add hl,bc
        ld (hl),e
        inc hl
        ld a,e
        cp CR
        ld a,DEFATT
        jr nz,.a
        xor a
.a:     ld (hl),a
        ld hl,TXN
        inc (hl)
        jr nz,.count
        ld hl,(TXLEN)
        ld de,-255
        add hl,de
        ex de,hl
        ld hl,IOBUF
        ld bc,256
        call dput
.count: ld hl,TXLEN
        jp incw
; the text from its start. Carry = failed.
loadtxt:ld a,3
        ld (ISWRI),a
        call txstart
.l:     ld de,RUNBUF
        ld bc,256
        call kread
        ret c
        ld a,b
        or c
        jr z,.end
        ld hl,RUNBUF
        call txbytes
        jr .l
.end:   ld a,(TXN)
        or a
        jr z,.len
        ld c,a
        ld b,0
        ld hl,(TXLEN)
        or a
        sbc hl,bc
        ex de,hl
        ld hl,IOBUF
        call dput
.len:   ld hl,(TXLEN)
        ld (LEN),hl
        call endmark
        ; the commonest line end: 0 LF, 1 CR, 2 CR LF
        ld hl,(TXCRLF)
        ld de,(TXCR)
        ld a,2
        or a
        sbc hl,de
        add hl,de
        jr nc,.two
        ex de,hl
        ld a,1
.two:   ex de,hl                ; DE = the most of the two
        ld hl,(TXLF)
        or a
        sbc hl,de
        jr c,.k
        xor a
.k:     ld (EOL),a
        or a
        ret

; ---- writing ---------------------------------------------------------------------------------------------------------
; ---- writing in pieces ----------------------------------------------------------------------------------------------
; HL = name: opened. Carry = could not
oopen:  push hl
        ld hl,0
        ld (OPTR),hl
        xor a
        ld (OERR),a
        ld (PSCOL),a
        pop hl
        jp K_WOPEN
; A = a byte. Keeps BC, DE, HL.
oput:   push hl
        push de
        push bc
        ld hl,(OPTR)
        ld de,PSB
        add hl,de
        ld (hl),a
        ld hl,(OPTR)
        inc hl
        ld (OPTR),hl
        ld a,l
        cp PSBN
        call z,oflush
        pop bc
        pop de
        pop hl
        ret
oflush: ld bc,(OPTR)
        ld hl,0
        ld (OPTR),hl
        ld a,b
        or c
        ret z
        ld a,(OERR)
        or a
        ret nz
        ld de,PSB
        call kwrite
        ret nc
        ld a,1
        ld (OERR),a
        ret
; carry = something failed
oclose: call oflush
        call K_WCLOSE
        ret c
        ld a,(OERR)
        or a
        ret z
        scf
        ret
; HL = a zero-ended string: written
ostr:   ld a,(hl)
        or a
        ret z
        call oput
        inc hl
        jr ostr

; the document as a Write file to the name HL. Carry = failed
writewri:
        push hl
        ld hl,s_magic2
        ld de,HEAD
        ld bc,4
        ldir
        ld a,(PAGE)
        ld (HEAD+4),a
        FARC 2, picmap
        call usesfaces
        ld (FACED),a
        call extended
        ld hl,FACED
        bit 0,(hl)
        jr z,.ext
        ld a,3
.ext:   ld (HEAD+5),a
        ld hl,(LEN)
        ld (HEAD+6),hl
        ld a,(FACED)            ; with no faces: the 32 styles of before
        or a
        ld a,32
        jr z,.ns
        ld a,(NSTY)
.ns:    ld (HEAD+8),a
        ld a,(NRUL)
        ld (HEAD+9),a
        ld a,(NPICF)            ; pictures: an older Write refuses the word set
        ld l,a
        ld h,0
        ld (HEAD+10),hl
        pop hl
        call K_WOPEN
        ret c
        ld de,HEAD
        ld bc,12
        call kwrite
        ret c
        call wstyles
        ret c
        ld a,(NRUL)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,TABRUL
        call wtable
        ret c
        ld bc,(LEN)
        ld a,0
        call wpairs
        ret c
        ld bc,(LEN)
        inc bc
        ld a,1
        call wpairs
        ret c
        ld a,(HEAD+5)
        cp 2
        jr c,.nhf
        ld de,HDR
        ld bc,2*HFSZ
        call kwrite
        ret c
.nhf:   ld a,(NPICF)
        or a
        jr z,.cl
        FARC 2, picsave
        ret c
.cl:    jp K_WCLOSE

; A = 1 if a letter or a paragraph mark is in another face
usesfaces:
        ld hl,(LEN)
        inc hl
        ld de,0
.l:     call busy
        call getc
        cp CR
        ld a,c
        jr nz,.st
        push hl
        ld l,c
        ld h,RMARK/256
        ld a,(hl)
        pop hl
.st:    cp 32                   ; the styles from 32 are those with faces
        ld a,1
        ret nc
        inc de
        dec hl
        ld a,h
        or l
        jr nz,.l
        ret

; the file's styles: HEAD+8 of them, 4 bytes each (the font byte, typeface, 1 outline + 2 shadow, 0). Carry = failed.
wstyles:ld a,(HEAD+8)
        ld b,a                  ; B = left
        ld c,0                  ; C = the style
.chunk: ld de,NEWBUF
        push bc
        ld a,b
        cp 128
        jr c,.n
        ld a,128
.n:     ld b,a
        ld l,c
.e:     ld h,STYF/256
        ld a,(hl)
        ld (de),a
        inc de
        ld h,STYX/256
        ld a,(hl)
        and 3
        ld (de),a
        inc de
        ld a,(hl)
        rrca
        rrca
        and 3
        ld (de),a
        inc de
        xor a
        ld (de),a
        inc de
        inc l
        djnz .e
        ld a,l
        pop bc
        push af                 ; (the next style)
        ex de,hl
        ld de,NEWBUF
        or a
        sbc hl,de
        push bc
        ld b,h
        ld c,l
        call kwrite
        pop bc
        pop de                  ; D = the next style
        ret c
        ld a,d
        sub c                   ; (how many went)
        ld c,d
        neg
        add a,b
        ld b,a
        or a
        jr nz,.chunk
        ret

; A = 2 with a header, a footer or a page break; else 1 if a paragraph is justified or has spacing, margins, an indent
; or tabs; else 0
extended:
        xor a
        ld (.ext),a
        ld a,(HDR)
        ld hl,FTR
        or (hl)
        ld a,2
        ret nz
        ld hl,(LEN)
        inc hl
        ld b,h
        ld c,l
        ld de,0
.l:     call busy
        push bc
        call getc
        cp CR
        ld a,c
        pop bc
        jr nz,.n
        push bc
        push de
        call getrul
        pop de
        pop bc
        ld a,(RBUF+RULFLAG)
        or a
        ld a,2
        ret nz
        ld a,(RBUF+1)
        cp 3
        jr z,.yes
        push bc
        ld hl,RBUF+2
        ld b,30
        xor a
.z:     or (hl)
        inc hl
        djnz .z
        pop bc
        or a
        jr nz,.yes
.n:     inc de
        dec bc
        ld a,b
        or c
        jr nz,.l
        ld a,(.ext)
        ret
.yes:   ld a,1
        ld (.ext),a
        jr .n
.ext:   db 0

; the document to NAME. Z = saved, with everything in it
save:   ld hl,NAME
        call fd_find
        cp 1
        ld hl,m_nocard
        jp z,.say
        ld a,(EOL)
        ld (SEOL),a
        ld hl,NAME
        ld de,s_wri
        call isext
        jp nz,.txt
        ld hl,NAME
        call writewri
        jp c,.fail
        jp .saved
.txt:   ld hl,NAME
        call oopen
        jp c,.fail
        ld hl,0
        ld (CRI),hl
.c:     ld hl,(LEN)
        ld de,(CRI)
        or a
        sbc hl,de
        jr z,.end
        call upto256
        push bc
        ld hl,IOBUF
        ld de,(CRI)
        call dget
        pop bc
        push bc
        ld hl,IOBUF
        ld b,c
.p:     inc hl                  ; (a text file has no pictures)
        ld a,(hl)
        dec hl
        inc a
        jr z,.skip
        ld a,(hl)
        cp CR
        jr nz,.put
        ld a,(SEOL)
        cp 1
        ld a,CR
        jr z,.put
        ld a,(SEOL)
        cp 2
        ld a,LF
        jr nz,.put
        ld a,CR
        call oput
        ld a,LF
.put:   call oput
.skip:  inc hl
        inc hl
        djnz .p
        pop bc
        ld hl,(CRI)
        add hl,bc
        ld (CRI),hl
        jr .c
.end:   call oclose
        jr c,.fail
        call plaindoc
        jr z,.saved
        call setdirty           ; written, but the styles are only here: still changed
        FARC 2, picmap
        ld a,(NPICF)
        or a
        ld hl,m_lost
        jr z,.say
        ld hl,m_lostp
        jr .say
.saved: call dropcopy           ; the copy this document wrote is out of date
        xor a
        ld (AFAIL),a            ; the card is written again
        ld (DIRTY),a
        ld (CHANGED),a
        call retitle
        ld hl,m_saved
        ld (MSG),hl
        xor a
        ret
.fail:  ld hl,m_nosave
.say:   ld (MSG),hl
        or 1
        ret
; this document's own autosave copy emptied: an empty copy counts as none. Never the file just saved.
dropcopy:
        ld a,(ASVNAME)
        or a
        ret z
        ld hl,ASVNAME
        ld de,NAME
.c:     ld a,(de)
        cp (hl)
        jr nz,.other
        inc hl
        inc de
        or a
        jr nz,.c
        ret
.other: ld hl,ASVNAME
        call K_WOPEN
        ret c
        call K_WCLOSE
        ret c
        xor a
        ld (ASVNAME),a
        ret
; after fd_find found a file: Z = it is empty
isempty:push hl
        ld hl,FD_SIZE
        ld a,(hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        pop hl
        ret

; HL = bytes of the table page from DE: written. Carry = failed.
wtable: ld a,h
        or l
        ret z
        ld bc,512
        push hl
        or a
        sbc hl,bc
        pop hl
        jr nc,.full
        ld b,h
        ld c,l
.full:  push hl
        push de
        push bc
        ex de,hl
        ld de,NEWBUF
        ld a,TABP
        call frompage
        pop bc
        push bc
        ld de,NEWBUF
        call kwrite
        pop bc
        pop de
        pop hl
        ret c
        ex de,hl
        add hl,bc
        ex de,hl
        or a
        sbc hl,bc
        jr wtable
; BC = how many, A = 0 the characters, 1 the attributes: written. Carry = failed.
wpairs: ld (TMP+4),a
        ld (TMP+6),bc
        ld hl,0
        ld (CRI),hl
.c:     ld hl,(TMP+6)
        ld de,(CRI)
        or a
        sbc hl,de
        ret z                   ; (carry clear)
        call upto256
        push bc
        ld hl,IOBUF
        ld de,(CRI)
        call dget
        pop bc
        push bc
        ld a,(TMP+4)
        or a
        jr nz,.ren
        ld a,(NPICF)
        or a
        jr z,.ren
        FARC 2, picren
.ren:   pop bc
        push bc
        ld hl,IOBUF
        ld a,(TMP+4)
        or a
        jr z,.s
        inc hl
.s:     ld de,RUNBUF
        ld b,c
.m:     ld a,(hl)
        ld (de),a
        inc hl
        inc hl
        inc de
        djnz .m
        pop bc
        push bc
        ld de,RUNBUF
        call kwrite
        pop bc
        ret c
        ld hl,(CRI)
        add hl,bc
        ld (CRI),hl
        jr .c

; Z = no character has anything but the usual style
plaindoc:
        ld a,(HDR)
        ld hl,FTR
        or (hl)
        ret nz
        ld hl,(LEN)
        inc hl
        ld b,h
        ld c,l
        ld de,0
.l:     push bc
        call getl
        pop bc
        cp DEFATT
        ret nz
        ld a,(GFACE)
        or a
        ret nz
        push bc
        call getc
        cp CR
        ld a,c
        pop bc
        jr nz,.nx
        call plainrul
        ret nz
.nx:    inc de
        dec bc
        ld a,b
        or c
        jr nz,.l
        ret

; A = a ruler: Z = it has nothing but the usual (left, single, no margins, no tabs; any mark style). Keeps BC, DE.
plainrul:
        push bc
        push de
        call getrul
        ld hl,RBUF+1
        ld b,31
        xor a
.z:     or (hl)
        inc hl
        djnz .z
        or a
        pop de
        pop bc
        ret

; ---- printing -----------------------------------------------------------------------------------------------------
; NAME.PS from NAME (write/pages.asm writes it, a line at a time: K_PRSTART and on)
psname: ld hl,NAME
        ld a,(hl)
        or a
        jr nz,.n
        ld hl,s_untitled8
.n:     ld de,PSNAME
        ld b,8
.c:     ld a,(hl)
        or a
        jr z,.e
        cp "."
        jr z,.e
        ld (de),a
        inc hl
        inc de
        djnz .c
.e:     ld hl,s_ps
        jp ui_cat

print:  call psname
        ld hl,PSNAME            ; never over the text's own file
        ld de,NAME
.same:  ld a,(de)
        cp (hl)
        jr nz,.other
        inc hl
        inc de
        or a
        jr nz,.same
        ld hl,m_psself
        ld (MSG),hl
        jp alert
.other: ld a,(PAGE)             ; the paper: a radio button each
        ld (pb_a4),a
        xor 1
        ld (pb_letter),a
        ld hl,s_printto
        ld de,QBUF
        call ui_cat
        ld hl,PSNAME
        call ui_cat
        ld a,4
        ld hl,printbox
        jp box
; Print was chosen in that box
.chosen:ld a,(pb_a4)
        call c_page
        ld hl,PSNAME
        call fd_find
        or a
        jr nz,.go
        ld hl,s_replace         ; there already: ask
        call qline
        ld a,3
        ld hl,repbox
        jp box
.go:    FARC 2, doprint          ; A = 0 done, 1 cancelled, 2 failed
        push af
        call repaint
        pop af
        or a
        jr nz,.fail
        ld hl,s_printed
        ld de,STMSG
        call ui_cat
        ld hl,PSNAME
        call ui_cat
        ld hl,STMSG
        ld (MSG),hl
        ld hl,$FFFF
        ld (STSIG+6),hl
        ret
.fail:  dec a                   ; 1: cancelled
        jr nz,.failed
        ld hl,m_cancel
        ld (MSG),hl
        ret
.failed:ld hl,m_noprint
        ld (MSG),hl
        call update
        jp alert
; "HL NAME.PS?" for the box
qline:  ld de,QBUF
        call ui_cat
        ld hl,PSNAME
        call ui_cat
        ld hl,s_q
        jp ui_cat


; ---- a document from another program (docs/PROGRAMS.md, "Files and documents") ----------------------------------------
; Taken at once, its name in capitals (the endings are looked for so). A newer one replaces one still waiting for the
; idle turn. None arrives while a box is up (the kernel holds K_RUNDOC): the test of PEND 4 is only a safeguard. A header
; being typed is done with first.
takedoc:ld hl,DOCN
        call K_DOCGET
        ret c
        ld hl,DOCN
.u:     ld a,(hl)
        or a
        jr z,.got
        cp "a"
        jr c,.n
        cp "z"+1
        jr nc,.n
        sub 32
        ld (hl),a
.n:     inc hl
        jr .u
.got:   ld a,(MODE)
        cp 8
        jr c,.nhf
        cp 10
        jr nc,.nhf
        FARC 2, hfdone
.nhf:   ld a,(MODE)
        or a
        jr z,.wait
        ld a,(PEND)
        cp 4
        ret z
.wait:  ld a,1
        ld (DOCW),a
        ret
; idle, and a document waits: as Open
godoc:  xor a
        ld (DOCW),a
        ld (DRAGON),a
        ld (RKEY),a
        ld hl,$FFFF             ; no dragged text's place to show
        ld (DROPP),hl
        ld a,(DIRTY)
        or a
        jr z,loaddoc
        ld a,4
        call ask
        ld a,(MODE)
        or a
        jp nz,fflags
        inc a                   ; no box could be had: again next turn
        ld (DOCW),a
        jp fflags
; DOCN loaded, as a name chosen in the file box
loaddoc:ld hl,DOCN
        ld de,FD_NAME
        ld bc,13
        ldir
        xor a
        ld (UKIND),a            ; (as Open)
        inc a
        ld (DOCL),a
        call load
        xor a
        ld (DOCL),a
        jp fbdone.said

do_new: ld a,(DIRTY)
        or a
        jp z,newdoc
        ld a,1
        jr ask
do_open:ld a,(DIRTY)
        or a
        jr z,openlist
        ld a,2
ask:    ld (PEND),a
        ld de,QBUF              ; "Save the changes to NAME?"
        ld hl,s_ask
        call ui_cat
        ld hl,NAME
        ld a,(hl)
        or a
        jr nz,.n
        ld hl,s_untitled
.n:     call ui_cat
        ld hl,s_q
        call ui_cat
        ld a,2
        ld hl,askbox
; a dialog: A = the MODE that waits for its answer, HL = its block
box:    ld (MODE),a
        xor a
        ld (DRAGON),a
        call K_DIALOG
        ret nc
; a box could not be had (another is up): nothing is asked, nothing done
refused:xor a
        ld (MODE),a
        ld (PEND),a
        ret
; what failed is also said in a box: MSG, if it is one of the failures
alert:  ld a,(MODE)
        or a
        ret nz
        ld hl,(MSG)
        ld de,m_fail
        or a
        sbc hl,de
        ret c
        add hl,de
        ld de,m_fail_end
        or a
        sbc hl,de
        ret nc
        add hl,de
        ld (al_line),hl
        ld a,5
        ld hl,alertbox
        jr box
openlist:
        ld a,1
        ld (MODE),a
        xor a
        ld (DRAGON),a
        ld (PEND),a
        ld (UKIND),a
        ld hl,s_wri
        ld de,NAME
        ld bc,0                 ; (A = 0: Open)
        call K_FILEBOX
        jr c,refused
        ret
do_save:ld a,(NAME)
        or a
        jr z,do_saveas
        ld hl,NAME              ; an autosave copy is not saved over: give it a name
        call isasv
        jr z,do_saveas
        ld hl,NAME              ; styles in a file that is not .WRI would be lost: ask for a name
        ld de,s_wri
        call isext
        jr z,.go
        call plaindoc
        jr nz,do_saveas
.go:    call save
        call update
        jp alert
do_saveas:
        xor a                   ; (the list takes Undo's room)
        ld (UKIND),a
        inc a
        ld (MODE),a
        ld hl,NAME              ; the name offered
        ld a,(hl)
        or a
        ld de,s_newname
        jr z,.open
        ld de,PSNAME
        ld bc,13
        ldir
        ld hl,NAME
        call isasv
        jr z,.styled
        call plaindoc
        jr z,.asis
.styled:ld hl,PSNAME
        ld de,s_wri
        call isext
        jr z,.asis
        ld hl,PSNAME             ; styled: NAME.WRI
.dot:   ld a,(hl)
        or a
        jr z,.add
        inc hl
        cp "."
        jr nz,.dot
        jr .ext
.add:   ld (hl),"."
        inc hl
.ext:   ex de,hl
        ld hl,s_wri
        ld bc,4
        ldir
.asis:  ld de,PSNAME
.open:  ld a,1
        ld hl,s_wri
        ld bc,NAME              ; only the file that was opened is "the same file": a suggested name asks before replacing
        call K_FILEBOX
        jp c,refused
        ret

; the question's buttons: 0 Don't save, 1 Cancel, 2 Save
askdone:inc a
        cp 3
        jr c,answer
        xor a
; A = the answer: 0 Save, 1 Don't, 2 Cancel
answer: cp 1
        jr z,.go
        jr nc,.cancel
        xor a
        ld (MODE),a
        ld a,(NAME)
        or a
        jr z,.as
        ld hl,NAME
        call isasv
        jr z,.as
        ld hl,NAME
        ld de,s_wri
        call isext
        jr z,.sv
        call plaindoc
        jr nz,.as
.sv:    call save
        jr nz,.fail
.go:    xor a
        ld (MODE),a
        ld a,(PEND)
        ld b,a
        xor a
        ld (PEND),a
        ld a,b
        dec a
        jp z,newdoc
        dec a
        jp z,openlist
        dec a
        jp nz,loaddoc           ; 4: the document
        jp shut
.as:    ld a,(PEND)             ; Save As first, then on
        push af
        call do_saveas
        pop bc
        ld a,(MODE)             ; no file box was to be had: nothing is to follow
        or a
        ret z
        ld a,b
        ld (PEND),a
        ret
.fail:  call .cancel
        jp alert
.cancel:xor a
        ld (PEND),a
        ld (MODE),a
        jp repaint

shut:   xor a
        ld (MODE),a
        call K_ASKCLOSE
        jp K_CLOSE
closing:ld a,(DIRTY)
        or a
        jr z,shut
        ld a,3
        jp ask

c_revert:
        ld a,(NAME)
        or a
        ret z
        ld a,(DIRTY)
        or a
        ret z
        ld hl,s_revert
        ld de,QBUF
        call ui_cat
        ld hl,NAME
        call ui_cat
        ld hl,s_q
        call ui_cat
        ld a,6
        ld hl,revbox
        jp box
c_auto: ld a,(AUTO)
        xor 1
        ld (AUTO),a
        FARC 0, flags
        ret
c_about:ld a,7
        ld hl,aboutbox
        jp box
revert: ld hl,NAME
        ld de,FD_NAME
        ld bc,13
        ldir
        call load
        call repaint
        jp alert
; the autosave copy: NAME.ASV, else NAME.AS2 to AS9: the first name that is free. Only the one this document wrote itself is
; written again, so a copy left by a crash, or by another document, is never lost.
autosave:
        ld hl,NAME
        call isasv              ; a copy is not copied
        jr z,.none
        ld a,(ASVNAME)
        or a
        jr z,.find
        ld hl,ASVNAME
        ld de,PSNAME
        ld bc,13
        ldir
        jr .go
.find:  call asvbase
.f:     ld hl,PSNAME
        call fd_find
        cp 1
        jr z,.fail              ; no card
        or a
        jr nz,.go               ; free
        call isempty
        jr z,.go
        call asvnext
        jr nz,.f
        ld hl,m_asvfull
        jr .say
.go:    ld hl,PSNAME
        call writewri
        jr c,.fail
        xor a
        ld (AFAIL),a
        ld hl,PSNAME
        ld de,ASVNAME
        ld bc,13
        ldir
        ld hl,m_autosaved
.say:   ld (MSG),hl
        call .none
        jp status
.none:  xor a
        ld (CHANGED),a
        ret
.fail:  ld a,1
        ld (AFAIL),a
        xor a                   ; (tried again after as long again)
        ld (IDLE),a
        ld hl,m_asvfail
        ld (MSG),hl
        jp status
; PSNAME = the first name for a copy of NAME
asvbase:ld hl,NAME
        ld a,(hl)
        or a
        jr nz,.n
        ld hl,s_untitled8
.n:     ld de,PSNAME
        ld b,8
.c:     ld a,(hl)
        or a
        jr z,.e
        cp "."
        jr z,.e
        ld (de),a
        inc hl
        inc de
        djnz .c
.e:     ex de,hl
        ld (hl),"."
        inc hl
        ex de,hl
        ld hl,s_asv
        ld bc,4
        ldir
        ret
; PSNAME's ASV, AS2 .. AS9 to the next. Z = there is none
asvnext:ld hl,PSNAME
.l:     ld a,(hl)
        inc hl
        or a
        jr nz,.l
        dec hl
        dec hl
        ld a,(hl)
        cp "9"
        ret z
        cp "V"
        jr nz,.i
        ld a,"1"
.i:     inc a
        ld (hl),a
        or a
        ret
; HL = a name: Z = it is an autosave copy's (.ASV, .AS2 to .AS9)
isasv:  ld a,(hl)
        or a
        jr z,.no
        inc hl
        cp "."
        jr nz,isasv
        ld a,(hl)
        cp "A"
        ret nz
        inc hl
        ld a,(hl)
        cp "S"
        ret nz
        inc hl
        ld a,(hl)
        inc hl
        cp "V"
        jr z,.end
        cp "2"
        jr c,.no
        cp "9"+1
        jr nc,.no
.end:   ld a,(hl)
        or a
        ret
.no:    or 1
        ret
; what is said of a file opened: HL = the message, which names a copy kept beside it if there is one
opened: ld hl,NAME
        call isasv
        jr z,.plain
        xor a
        ld (STBUF),a
        call asvbase
.l:     ld hl,PSNAME
        call fd_find
        or a
        jr nz,.n
        call isempty
        jr z,.n
        ld hl,PSNAME
        ld de,STBUF
        ld bc,13
        ldir
.n:     call asvnext
        jr nz,.l
        ld a,(STBUF)
        or a
        jr z,.plain
        ld hl,s_opencopy
        ld de,STMSG
        call ui_cat
        ld hl,STBUF
        call ui_cat
        ld hl,STMSG
        ret
.plain: ld hl,m_opened
        ld a,(LSFULL)
        or a
        ret z
        ld hl,m_styles          ; faces were lost: said instead
        ret

c_print:call print
        jp update
c_letter:
        xor a
        jr c_page
c_a4:   ld a,1
c_page: ld hl,PAGE
        cp (hl)
        ret z
        ld (hl),a
        call setdirty
        call measure
        call layout0
        call keeptop
        call visible
        call repaint
        jp update
; the boxes' answers
dialog: call K_DLGSEL
        ld c,a
        ld a,(MODE)
        cp 1
        jr z,fbdone
        cp 2
        jr nz,.n2
        ld a,c
        call askdone
        FARC 0, flags
        ret
.n2:    cp 10
        jr c,.n4
        push bc                 ; Find or Change
        push af
        xor a
        ld (MODE),a
        call repaint
        pop af
        pop bc
        FARC 2, findans
        jp fflags
.n4:    ld b,a
        xor a
        ld (MODE),a
        push bc
        call repaint
        pop bc
        ld a,b
        cp 6                    ; Revert: the first button
        jr nz,.n3
        ld a,c
        or a
        call z,revert
        jr .done
.n3:    ld a,c
        dec a                   ; the second button: Replace, Print
        jr nz,.done
        ld a,b
        cp 3
        jr z,.rep
        cp 4
        jr nz,.done
        call print.chosen
        jr .done
.rep:   call print.go
.done:  jp fflags

; C = the file box's: 1 a name, 2 cancelled
fbdone: xor a
        ld (MODE),a
        push bc
        ld hl,(MAXW)            ; the window resized while the list was up: lay out
        ld de,(LAIDW)
        or a
        sbc hl,de
        call nz,layout0
        pop bc
        ld a,(PICOPEN)
        or a
        jr z,.doc
        xor a
        ld (PICOPEN),a
        push bc
        call repaint
        pop bc
        ld a,c
        dec a
        jp nz,.back
        FARC 2, loadpnt
        jp fflags
.doc:   ld a,c
        dec a
        jp nz,.cancel
        ld a,(FD_MODE)
        or a
        jr nz,.save
        call load
        jr .said
.save:  ld hl,NAME              ; keep the old name if it does not work
        ld de,STBUF
        ld bc,13
        ldir
        ld hl,FD_NAME
        call setname
        call save
        jr nz,.failed
        ld hl,NAME              ; another name: the copy written was not this file's
        ld de,STBUF
        ld b,13
.same:  ld a,(de)
        cp (hl)
        jr nz,.other
        or a
        jr z,.kept
        inc hl
        inc de
        djnz .same
        jr .kept
.other: xor a
        ld (ASVNAME),a
.kept:  ld a,(PEND)
        ld b,a
        xor a
        ld (PEND),a
        ld a,b
        or a
        jr z,.back
        dec a
        jr z,.new
        dec a
        jr z,.open
        dec a
        jp nz,loaddoc
        call shut
        jp fflags
.new:   call newdoc
        jr .back
.open:  call openlist
        jp fflags

.failed:ld hl,(MSG)             ; (saved as text, styles lost: the file is there, the name stays)
        ld de,m_lost
        or a
        sbc hl,de
        jr z,.keep
        ld de,m_lost-m_lostp
        add hl,de
        ld a,h
        or l
        jr z,.keep
        ld hl,STBUF
        call setname
.keep:  call retitle
        xor a
        ld (PEND),a
.said:  call repaint
        call alert
        jp fflags
.cancel:xor a
        ld (PEND),a
.back:  call repaint
        jp fflags

fflags: FARC 0, flags
        ret
s_magic2: db "WRI2",0
