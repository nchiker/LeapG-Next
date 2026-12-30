; The editors' shared code that programs call while they draw: resident (the Open / Save As list itself is in the BOX
; overlay, src/filedlg.asm). Its data: src/fdvars.inc.
        INCLUDE "fdvars.inc"
CR       equ 13
LF       equ 10
KEY_LEFT equ api.KEY_LEFT
KEY_RIGHT equ api.KEY_RIGHT
KEY_UP   equ api.KEY_UP
KEY_DOWN equ api.KEY_DOWN
KEY_PGUP equ api.KEY_PGUP
KEY_PGDN equ api.KEY_PGDN
KEY_HOME equ api.KEY_HOME
KEY_END  equ api.KEY_END
; ---- drawing, at a place in the window (IX = ui_win) ----------------------------------------------------------------
; the program sets UI_WIN (word) before any of these
; HL = x, C = y in the window: GA x, y
ui_at:  ld ix,(UI_WIN)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ld (GA),hl
        ld a,c
        add a,(ix+WIN_Y)
        ld l,a
        ld h,0
        ld (GA+2),hl
        ret
; HL = x, C = y, DE = width, B = height (units): filled with colour A (nothing if the width or height is 0)
ui_fill:push hl
        push de
        push bc
        call G_SETCOL
        pop bc
        pop de
        pop hl
        call ui_rect
        ret z
        jp G_FILL
; the same, an outline
ui_frame:
        push hl
        push de
        push bc
        call G_SETCOL
        pop bc
        pop de
        pop hl
        call ui_rect
        ret z
        jp G_FRAME
ui_rect:ld (GA+4),de
        ld a,d
        or e
        ret z
        ld a,b
        or a
        ret z
        ld (GA+6),a
        xor a
        ld (GA+7),a
        push bc
        call ui_at
        pop bc
        or 1
        ret
; HL = x, C = y, DE = a zero-ended string: written. HL = the x after it (from the window)
ui_text:ld b,0
        push de
.len:   ld a,(de)
        or a
        jr z,.got
        inc de
        inc b
        jr .len
.got:   pop de
; B = length
ui_textn:
        ld (GA+4),de
        ld a,b
        ld (GA+6),a
        or a
        ret z
        call ui_at
        call G_TEXT
        ld ix,(UI_WIN)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        or a
        sbc hl,de
        ret
; a band of the window painted again: B to C (units), the whole width
ui_band:ld ix,(UI_WIN)
        ld hl,1
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        jp K_INVWIN

; HL = HL x DE / BC (BC under 32768, the answer under 65536)
ui_muldiv:
        push bc
        ld b,h
        ld c,l
        ld hl,0
        ld a,16                 ; DE x BC, 32 bits in DE:HL
.m:     add hl,hl
        rl e
        rl d
        jr nc,.s
        add hl,bc
        jr nc,.s
        inc de
.s:     dec a
        jr nz,.m
        pop bc
        ld a,16                 ; by BC: the remainder in DE, the quotient shifts into HL
.d:     add hl,hl
        rl e
        rl d
        push hl
        ld h,d
        ld l,e
        or a
        sbc hl,bc
        jr c,.no
        ex de,hl
        pop hl
        inc l
        jr .n
.no:    pop hl
.n:     dec a
        jr nz,.d
        ret

; a scroll bar: HL = x, C = y, B = height (units), and UI_TOTAL, UI_FIRST, UI_SHOWN (words): the track and its thumb
ui_bar: ld (UI_X),hl
        ld a,c
        ld (UI_Y),a
        ld a,b
        ld (UI_H),a
        ld (UI_TH),a
        ld de,6
        ld a,6                  ; the track, pale
        call ui_fill
        ld c,0                  ; C = the thumb's place in it
        ld hl,(UI_TOTAL)
        ld de,(UI_SHOWN)
        or a
        sbc hl,de
        ret c                   ; all of it shows: no thumb
        ret z
        ld a,(UI_H)             ; its height: track x shown / total, 4 at least
        ld l,a
        ld h,0
        ld bc,(UI_TOTAL)
        call ui_muldiv
        ld a,l
        cp 4
        jr nc,.th
        ld a,4
.th:    ld (UI_TH),a
        ld b,a
        ld a,(UI_H)             ; its place: (track - thumb) x first / (total - shown)
        sub b
        ld l,a
        ld h,0
        push hl                 ; track - thumb
        ld hl,(UI_TOTAL)
        ld bc,(UI_SHOWN)
        or a
        sbc hl,bc
        ld b,h
        ld c,l                  ; BC = total - shown
        ld de,(UI_FIRST)        ; (kept inside the track: the view may be scrolled past the end)
        or a
        sbc hl,de
        jr nc,.in
        ld d,b
        ld e,c
.in:    pop hl
        call ui_muldiv
        ld c,l
.put:   ld a,(UI_Y)
        add a,c
        ld c,a
        ld a,(UI_TH)
        ld b,a
        ld hl,(UI_X)
        ld de,6
        ld a,5
        jp ui_fill

; HL = a number: its decimal form, zero ended, at DE; DE = the zero
ui_dec: push de
        ld de,FD_NUM
        call K_NUM
        pop de
        ld hl,FD_NUM
        ld b,4
.z:     ld a,(hl)
        cp "0"
        jr nz,.c
        inc hl
        djnz .z
.c:     inc b
.cp:    ld a,(hl)
        ld (de),a
        inc hl
        inc de
        djnz .cp
        xor a
        ld (de),a
        ret

; append the zero-ended string HL to DE (DE left on the new zero)
ui_cat: ld a,(hl)
        ld (de),a
        or a
        ret z
        inc hl
        inc de
        jr ui_cat

; the list's words (src/filedlg.asm, BOX): resident, as FD_MSG keeps a pointer to one in the program's data
fd_s_open:     db "Open",0
fd_s_saveas:   db "Save as",0
fd_s_dot:      db "- .",0
fd_s_files:    db " files",0
fd_s_all:      db "- all files",0
fd_s_name:     db "Name",0
fd_s_bopen:    db "Open",0
fd_s_bsave:    db "Save",0
fd_s_replace:  db "Replace",0
fd_s_cancel:   db "Cancel",0
fd_s_showall:  db "All files",0
fd_s_showkind: db "One kind",0
fd_s_nocard:   db "No card in the machine",0
fd_s_none:     db "No files of this kind",0
fd_s_cut:      db "List cut at 96: type a name",0
fd_s_notfound: db "Not found",0
fd_s_badname:  db "Not a name: 8 letters, dot, 3",0
fd_s_exists:   db "That file is there. Replace it?",0

; HL = text, BC = length: CR LF and LF to CR, in place. BC = the new length; A = the commonest kind (EOL); of
; kinds as common as each other, LF before CR LF before CR.
K_ENDINGS:ld a,b
        or c
        ret z
        push hl
        exx
        ld hl,0                 ; HL' = LF, DE' = CR, BC' = CR LF
        ld d,h
        ld e,l
        ld b,h
        ld c,l
        exx
        ld d,h
        ld e,l
.l:     ld a,(hl)
        cp LF
        jr nz,.n
        exx
        inc hl
        exx
        ld a,CR
        jr .put
.n:     cp CR
        jr nz,.put
        ld a,c
        dec a
        or b
        jr z,.lone              ; the last one
        inc hl
        ld a,(hl)
        dec hl
        cp LF
        jr nz,.lone
        inc hl                  ; CR LF: one CR
        dec bc
        exx
        inc bc
        exx
        ld a,CR
        jr .put
.lone:  exx
        inc de
        exx
        ld a,CR
.put:   ld (de),a
        inc de
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,.l
        ex de,hl
        pop de
        or a
        sbc hl,de
        push hl                 ; the new length
        exx
        push bc
        push de
        push hl
        exx
        pop de                  ; DE = LF
        pop bc                  ; BC = CR
        pop hl                  ; HL = CR LF
        ld a,2
        or a
        sbc hl,bc
        add hl,bc
        jr nc,.two              ; CR LF no fewer than CR
        ld h,b
        ld l,c
        ld a,1
.two:   ex de,hl                ; HL = LF, DE = the other's most
        or a
        sbc hl,de
        jr c,.k
        xor a
.k:     pop bc
        ret

; a program's call: my window at least HL wide and C units high (a question must be seen), moved in from the edges if need
; be. The program finds the new size at its next tick.
K_ROOM: push bc
        push hl
        ld a,(PWHO)
        call winrec
        pop de                  ; DE = the width wanted
        pop bc
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        or a
        sbc hl,de
        jr c,.grow
        ld a,(ix+WIN_H)
        cp c
        ret nc
        ld e,(ix+WIN_W)         ; wide enough already
        ld d,(ix+WIN_W+1)
        jr .high
.grow:  ld (ix+WIN_W),e
        ld (ix+WIN_W+1),d
.high:  ld a,(ix+WIN_H)
        cp c
        jr nc,.x
        ld (ix+WIN_H),c
.x:     ld hl,512               ; X no further right than 512 - W
        or a
        sbc hl,de
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        call umin
        res 0,l
        ld (ix+WIN_X),l
        ld (ix+WIN_X+1),h
        ld a,192
        sub (ix+WIN_H)
        cp (ix+WIN_Y)
        jr nc,.all
        ld (ix+WIN_Y),a
.all:   call sprites_off
        call dirty
        ld hl,0
        ld de,512
        ld bc,192
        jp damage
