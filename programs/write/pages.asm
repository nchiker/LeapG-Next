; Write: pages (code page 2 of slot 5): the page's marks and gaps on the screen, the header and footer, the page commands,
; and printing. Printing hands the kernel the lines the window shows, run by run (K_PRSTART, K_PRLINE ...).

; ---- on the screen ----------------------------------------------------------------------------------------------------
; from drawrow: RLINE, RY, RH (with the gaps), RGAP, RFOOT
_deco:  ld a,(PVIEW)
        or a
        jr nz,.page
        ; a line that starts a page: a rule at its top, solid where a paragraph asked for it, else dashed
        ld a,5
        call G_SETCOL
        ld hl,(RLINE)
        dec hl
        call lineflags
        and LH_BREAK
        ld de,16                ; a dash and its gap
        ld bc,8
        jr z,.d
        ld de,(MAXW)
        ld b,d
        ld c,e
.d:     ld (DSTEP),de
        ld (DLEN),bc
        ld hl,0
.dl:    push hl
        ld ix,(WINP)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ld de,TX
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        ld hl,RY
        add a,(hl)
        ld l,a
        ld h,0
        add hl,hl
        ld (GA+2),hl
        ld hl,(DLEN)
        ld (GA+4),hl
        ld hl,1
        ld (GA+6),hl
        call G_FILLN
        pop hl
        ld de,(DSTEP)
        add hl,de
        ld de,(MAXW)
        or a
        sbc hl,de
        add hl,de
        jr c,.dl
        ret
.page:  ld a,(RGAP)
        or a
        jr z,.foot
        ld hl,(RLINE)
        ld a,h
        or l
        jr z,.first
        call pageof             ; DE = this line's page
        dec de
        push de
        ld a,(RY)
        inc a
        ld c,a
        ld hl,FTR
        call hfdraw
        ld a,(RY)
        add a,10
        ld c,a                  ; the paper's edge
        ld ix,(WINP)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ld hl,-11
        add hl,de
        ex de,hl
        ld hl,1
        ld b,2
        ld a,5
        call ui_fill
        pop de
        inc de
        ld a,(RY)
        add a,13
        ld c,a
        ld hl,HDR
        call hfdraw
        jr .foot
.first: ld de,1
        ld a,(RY)
        inc a
        ld c,a
        ld hl,HDR
        call hfdraw
.foot:  ld a,(RFOOT)
        or a
        ret z
        ld a,(RY)
        ld hl,RH
        add a,(hl)
        sub GAPFOOT-1
        ld c,a
        ld de,(NPG)
        ld hl,FTR
        jp hfdraw
DSTEP:  dw 0
DLEN:   dw 0

; HL = HDR or FTR, DE = the page: RUNBUF = it with # as the number; B = its length; Z = there is none
hfbuild:ld (PGN),de
        ld a,(hl)
        or a
        ret z
        ld b,a
        inc hl
        ld de,RUNBUF
.c:     ld a,(hl)
        inc hl
        cp "#"
        jr z,.num
        ld (de),a
        inc de
        jr .n
.num:   push hl
        push bc
        ld hl,(PGN)
        call ui_dec
        pop bc
        pop hl
.n:     djnz .c
        ex de,hl
        ld de,RUNBUF
        or a
        sbc hl,de
        ld b,l
        ld a,b
        or a
        ret
; RUNBUF's first B: HL = its width in the header's font (and GA's string and count set)
hfwidth:ld a,b
        ld (HFN),a
        call hfga
        ld a,DEFATT
        jp G_FTEXTW
hfga:   ld hl,RUNBUF           ; (measuring spends the string and count: set for each call)
        ld (GA+4),hl
        ld a,(HFN)
        ld (GA+6),a
        ret
HFN:    db 0
HFY:    db 0
; HL = HDR or FTR, DE = the page, C = the y in the window: drawn, centred
hfdraw: ld a,c
        ld (HFY),a
        call hfbuild            ; B = the length
        ret z
        call hfwidth
        ex de,hl
        ld hl,(MAXW)
        or a
        sbc hl,de
        jr nc,.c
        ld hl,0
.c:     srl h
        rr l
        ld de,TX
        add hl,de
        ld ix,(WINP)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ld (GA),hl
        ld a,(HFY)
        add a,(ix+WIN_Y)
        ld l,a
        ld h,0
        ld (GA+2),hl
        call hfga
        ld a,DEFATT+F_BARE
        jp G_FTEXT

; ---- the commands ----------------------------------------------------------------------------------------------------
; a page break at the caret: the return before it (one is put in if there is none) asks for a new page after it
c_break:xor a
        ld (SELON),a
        ld hl,(CUR)
        ld a,h
        or l
        jr z,.ins
        dec hl
        ld d,h
        ld e,l
        call getc
        cp CR
        jr nz,.ins
        ld a,c
        call brkof
        jp nz,update            ; there is one
        ld (E_POS),hl
        ld d,c
        ld e,1
        call rulbrk
        call setret
        jp update
.ins:   ld hl,(CUR)
        ld (E_POS),hl
        call rulat
        ld d,a
        ld e,1
        call rulbrk
        ld (ONE+1),a
        ld a,CR
        ld (ONE),a
        ld hl,0
        ld (E_DEL),hl
        inc hl
        ld (E_INS),hl
        ld a,3
        ld (E_KIND),a
        call edit
        call cursty
        jp update

c_header:
        ld a,8
        jr hfstart
c_footer:
        ld a,9
hfstart:ld (MODE),a
        xor a
        ld (DRAGON),a
        ld (RKEY),a
        call hfptr
        ld de,HFBAK
        ld bc,HFSZ
        ldir
        FARC 0, flags
        jp stband_
; HL = the one MODE names
hfptr:  ld a,(MODE)
        cp 8
        ld hl,HDR
        ret z
        ld hl,FTR
        ret
stband_:FARC 1, _status.stb
        ret
; C = a key while one is typed
hfkey:  ld a,c
        cp CR
        jr z,hfdone
        cp 160                  ; Esc: as it was
        jr z,.cancel
        cp 12
        jr z,.del
        cp 176
        jr z,.del
        cp "a"+128
        jr c,.p
        cp "z"+129
        ret nc
        sub 128+32
.p:     cp 32
        ret c
        cp 127
        ret nc
        ld c,a
        call hfptr
        ld a,(hl)
        cp HFMAX
        ret nc
        inc (hl)
        ld e,a
        ld d,0
        add hl,de
        inc hl
        ld (hl),c
        jp stband_
.del:   call hfptr
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ld e,a
        ld d,0
        add hl,de
        ld (hl),0
        jp stband_
.cancel:call hfptr
        ex de,hl
        ld hl,HFBAK
        ld bc,HFSZ
        ldir
; typed (Enter, or the window's close box)
hfdone: call hfptr
        ld de,HFBAK
        ld b,HFSZ
.c:     ld a,(de)
        cp (hl)
        jr nz,.changed
        inc hl
        inc de
        djnz .c
        jr .same
.changed:
        xor a
        ld (MODE),a
        call setdirty
.same:  xor a
        ld (MODE),a
        ld hl,0
        ld (MSG),hl
        call repaint
        FARC 0, flags
        ret
; the status line while one is typed (from draw)
hfline: ld a,(MODE)
        cp 8
        ld hl,s_header
        jr z,.h
        ld hl,s_footer
.h:     ld de,STBUF
        call ui_cat
        push de
        call hfptr
        pop de
        ld a,(hl)
        or a
        jr z,.n
        inc hl
        ld c,a
        ld b,0
        ldir
.n:     ld a,"_"
        ld (de),a
        inc de
        xor a
        ld (de),a
        ld ix,(WINP)
        ld a,(ix+WIN_H)
        sub STH-2
        ld c,a
        ld hl,8
        ld de,STBUF
        jp ui_text
s_header: db "Header (# = page number): ",0
s_footer: db "Footer (# = page number): ",0

c_pnum: ld a,(FTR)
        or a
        jr z,.on
        dec a
        ret nz
        ld a,(FTR+1)
        cp "#"
        ret nz
        xor a
        ld (FTR),a
        ld (FTR+1),a
        jr .done
.on:    ld hl,"#"*256+1
        ld (FTR),hl
.done:  call setdirty
        call repaint
        jp update

c_pview:ld a,(PVIEW)
        xor 1
        ld (PVIEW),a
        jr z,.set
        call pagew              ; wide enough for the paper
        ld de,30
        add hl,de
        ld ix,(WINP)
        ld c,(ix+WIN_H)
        call K_ROOM
        call measure
        ld hl,(MAXW)
        ld de,(LAIDW)
        or a
        sbc hl,de
        call nz,layout0
.set:   call keeptop
        call visible
        call repaint
        jp update

; ---- printing ----------------------------------------------------------------------------------------------------------
; to PSNAME: A = 0 done, 1 cancelled, 2 failed. The lines are those of the window at the paper's width.
doprint:ld hl,(TOP)
        call start
        ld (PTOP),de
        ld hl,(MAXW)
        ld (PWAS),hl
        call pagew
        ld (MAXW),hl
        ld de,(LAIDW)
        or a
        sbc hl,de
        call nz,layout0
        ld (PSP),sp
        ld hl,(FSP)
        ld (PFSP),hl
        ld hl,PSNAME
        ld a,(PAGE)
        call K_PRSTART
        call c,prfail
        ld a,1
        ld (PRN),a
        ld hl,1
        ld (PNO),hl
        ld hl,0
        ld (PY),hl
        ld (PLINE),hl
        call prhead
.l:     ld hl,(PLINE)
        ld de,(NL)
        or a
        sbc hl,de
        jr nc,.end
        ld hl,(PLINE)
        ld a,h
        or l
        jr z,.same
        call lineflags
        and LH_PAGE
        jr z,.same
        call prfoot
        call K_PRPAGE
        call c,prfail
        ld hl,PNO
        call incw
        ld hl,0
        ld (PY),hl
        call prhead
.same:  ld hl,(PLINE)
        call K_BUSY
        call start
        ld a,(LEN)              ; (the end of the text is no picture)
        ld l,a
        ld a,(LEN+1)
        ld h,a
        or a
        sbc hl,de
        jr z,.letters
        call ispic
        jr nz,.letters
        call prpic
        jr .down
.letters:
        ld hl,(PLINE)
        FARC 1, _prline1
.down:  ld hl,(PLINE)
        call lunits
        ld e,a
        ld d,0
        ld hl,(PY)
        add hl,de
        ld (PY),hl
        ld hl,PLINE
        call incw
        jr .l
.end:   call prfoot
        call K_PREND
        call c,prfail
        xor a
.out:   push af                 ; the window's own lines again
        xor a
        ld (PRN),a
        ld hl,(PWAS)
        ld (MAXW),hl
        ld de,(LAIDW)
        or a
        sbc hl,de
        jr z,.kept
        call layout0
        ld hl,(PTOP)
        call lineof
        ld (TOP),hl
.kept:  pop af
        ret
; a kernel call failed, A = 1: cancelled. Out of the whole walk.
prfail: dec a
        ld a,1
        jr z,.c
        ld a,2
.c:     ld sp,(PSP)
        ld hl,(PFSP)
        ld (FSP),hl
        jr doprint.out

; the baseline of the line set up (RH units high, RBASE, A = its letters' size), an empty buffer
prbegin:ld e,a
        ld d,0
        ld hl,t_asc
        add hl,de
        ld e,(hl)
        ld a,(RH)
        ld hl,RBASE
        sub (hl)
        ld l,a
        ld h,d
        add hl,hl
        add hl,de
        ld de,(PY)
        add hl,de
        add hl,de
        ld de,72
        add hl,de
prstart:ld (NEWBUF),hl          ; HL = the baseline
        xor a
        ld (NEWBUF+2),a
        ld hl,NEWBUF+3
        ld (PPTR),hl
        ret
; the runs gathered to the file
prflush:ld a,(NEWBUF+2)
        or a
        ret z
        ld hl,NEWBUF
        call K_PRLINE
        call c,prfail
        ld hl,(NEWBUF)
        jr prstart

; a run of the row: RUNBUF, RN letters in style RF, at RX from the text's left
_prrun: ld a,(RN)
        ld b,a
        ld a,(RF)
        and F_ULINE
        jr nz,.keep             ; (underlined spaces show)
.trim:  ld a,b
        or a
        ret z
        ld e,a
        ld d,0
        ld hl,RUNBUF-1
        add hl,de
        ld a,(hl)
        cp " "
        jr nz,.keep
        dec b
        jr .trim
.keep:  ld a,b
        or a
        ret z
        ; its width, as the window draws it
        ld a,(RFACE)
        ld (GFACE),a
        ld a,(RF)
        ld c,a
        call fpage
        ld d,h
        push bc
        ld hl,RUNBUF
        ld ix,0
.w:     ld a,(hl)
        inc hl
        cp 127
        jr nc,.sp
        cp 32
        jr nc,.ch
.sp:    ld a," "
.ch:    bit 2,c
        jr z,.r
        or $80
.r:     ld e,a
        ld a,(de)
        add a,ixl
        ld ixl,a
        jr nc,.nc
        inc ixh
.nc:    djnz .w
        pop bc
        ld hl,(PPTR)            ; room for it?
        ld e,b
        ld d,0
        add hl,de
        ld de,NEWBUF+512-7
        or a
        sbc hl,de
        jr c,.put
        push bc
        call prflush
        pop bc
.put:   ld hl,(PPTR)
        ld de,(RX)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        push ix
        pop de
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,(RFACE)
        or a
        ld a,(RF)
        jr z,.pf
        or $80                  ; a face byte follows
        ld (hl),a
        inc hl
        ld a,(RFACE)
.pf:    ld (hl),a
        inc hl
        ld (hl),b
        inc hl
        ex de,hl
        ld hl,RUNBUF
        ld c,b
        ld b,0
        ldir
        ld (PPTR),de
        ld hl,NEWBUF+2
        inc (hl)
        ret

prhead: ld de,48
        ld hl,HDR
        jr prhf
prfoot: ld a,(PAGE)
        or a
        ld de,792-36
        jr z,.p
        ld de,842-36
.p:     ld hl,FTR
; HL = HDR or FTR, DE = the baseline: centred on the text's width
prhf:   push de
        ld de,(PNO)
        call hfbuild
        pop de
        ret z
        push bc
        ex de,hl
        call prstart
        pop bc
        ld a,b
        ld (RN),a
        push bc
        call hfwidth
        ex de,hl
        ld hl,(MAXW)
        or a
        sbc hl,de
        jr nc,.c
        ld hl,0
.c:     srl h
        rr l
        ld (RX),hl
        pop bc
        ld a,DEFATT
        ld (RF),a
        xor a
        ld (RFACE),a
        call _prrun
        jp prflush
PTOP:   dw 0
PWAS:   dw 0
PSP:    dw 0
PFSP:   dw 0
PNO:    dw 0
PY:     dw 0                    ; units down the page
PLINE:  dw 0
PPTR:   dw 0
