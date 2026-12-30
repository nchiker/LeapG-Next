; Write: the rows on the screen, what changed on them, what the chip can move, and the rows' painting (resident).
findcl: ld hl,(CUR)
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
        ld hl,(CUR)
        ld de,(RST)
        or a
        sbc hl,de
.c:     ld (NEW+6),hl
        ld hl,(RLINE)
        call xstart
        ld (NEW+8),bc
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

; the same over memory (the clipboard): DE = bytes, BC = how many; HL, IY as below
hashon: ld a,b
        or c
        ret z
        push de
.h:     add hl,hl
        jr nc,.n
        inc l
.n:     ld a,(de)
        add a,l
        ld l,a
        jr nc,.m
        inc h
.m:     ex de,hl
        add iy,de               ; the sum of the sums
        ex de,hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,.h
        pop de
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
rows:   ld hl,(TOP)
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
lasttop:ld hl,(NL)
        dec hl
        jp fittop

; A = row: IX = its kept signature
sigat:  ld l,a
        ld h,0
        add hl,hl
        ld d,h
        ld e,l                  ; x2
        add hl,hl
        add hl,hl
        add hl,hl               ; x16
        or a
        sbc hl,de               ; x14
        ld de,SIGS
        add hl,de
        push hl
        pop ix
        ret

; every row as it is now (no painting asked)
allsigs:call findcl
        call rows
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
update: ld a,(MODE)
        or a
        ret nz
        call findcl
        call rows
        call effect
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
        ld hl,(EFF)             ; EFF, EFFMIX
        ld a,(PAGE)
        add a,a
        or h
        ld h,a
        ld de,(TBSIG)
        or a
        sbc hl,de
        jr z,.sb
        add hl,de
        ld (TBSIG),hl
        ld b,TBY
        ld c,TY-1
        call ui_band
        FARC 0, flags
.sb:    call lasttop            ; (line heights move the thumb too)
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
.st:    jp status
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
status: ld hl,(MSG)             ; what must be said whatever else was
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
.n2:    ld a,h                  ; (a later message, "Not saved" say, goes first)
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
        ld ix,(WINP)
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
visible:call findcl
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
drawrow:call rowinfo
        ld hl,(RLINE)
        call xstart
        ld (RX),bc
        ; the selection's ground
        ld hl,(RBB)
        ld de,(RAA)
        or a
        sbc hl,de
        jr z,.text
        ld de,(RST)
        ld bc,(RAA)
        ld a,b                  ; (a return counts no width)
        or c
        ld hl,0
        jr z,.a
        call widths
.a:     ld bc,(RX)
        add hl,bc
        push hl                 ; its left
        ld de,(RST)
        ld bc,(RBB)
        ld hl,(RLN)             ; to the text's end at most
        or a
        sbc hl,bc
        jr nc,.in
        ld bc,(RLN)
.in:    call widths
        ld bc,(RX)
        add hl,bc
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
.text:  ld hl,0
        ld (RK),hl
        ; runs of one style, in or out of the selection
.run:   ld hl,(RK)
        ld de,(RLN)
        or a
        sbc hl,de
        jp nc,.caret
        ld hl,(RK)
        call .style             ; A = style and F_INVERSE
        ld (RF),a
        ld a,1
        ld (RN),a
.more:  ld hl,(RK)
        ld a,(RN)
        ld e,a
        ld d,0
        add hl,de
        ld de,(RLN)
        or a
        sbc hl,de
        add hl,de
        jr nc,.go
        call .style
        ld hl,RF
        cp (hl)
        jr nz,.go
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
        ld hl,RUNBUF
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
        ld a,(RH)               ; (units to size: 6 8 12 16)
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
.s0:    ld b,0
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
        ld hl,RY
        add a,(hl)
        add a,(ix+WIN_Y)
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld a,(RF)
        or F_BARE
        call G_FTEXT            ; HL = the x after
        ld ix,(WINP)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        or a
        sbc hl,de
        ld de,-TX
        add hl,de
        ld (RX),hl
        ld hl,(RK)
        ld a,(RN)
        ld e,a
        ld d,0
        add hl,de
        ld (RK),hl
        jp .run
.caret: ld hl,(RLINE)
        ld de,(CL)
        or a
        sbc hl,de
        ret nz
        ld hl,(CUR)
        call xof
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
; HL = a character of the row: A = its style, with F_INVERSE if it is chosen
.style: push hl
        ld de,(RST)
        add hl,de
        ex de,hl
        call getl
        and STYMASK
        ld c,a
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
        ret
.no:    ld a,c
        ret

