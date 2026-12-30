; The editors' shared code, in the kernel since API 10 (it was programs/filedlg.inc, in each of them): the Open / Save As
; list and its drawing helpers, the line ends of a text, and room for a question. What a program sees: programs/filedlg.inc.
; The list works on the data of the program that calls it (FD_RAM, src/fdvars.inc), which is mapped while it runs.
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

; ---- the card -------------------------------------------------------------------------------------------------------
; A = 0 found, FD_SIZE; 1 no card; 2 not found
fd_find:ld (FD_WANT),hl
        ld hl,0
        ld (FD_FROM),hl
.more:  ld hl,(FD_FROM)
        ld de,FD_DIR
        call K_DIR
        jr c,.nocard
        or a
        jr z,.absent
        ld b,a
        push af
        ld ix,FD_DIR
.e:     push bc
        push ix
        pop hl
        ld de,(FD_WANT)
        ld b,13
.c:     ld a,b
        dec a
        jr z,.end12             ; twelve letters alike: the name's end must be there
        ld a,(de)
        cp (hl)
        jr nz,.no
        or a
        jr z,.yes
        inc hl
        inc de
        djnz .c
.end12: ld a,(de)
        or a
        jr z,.yes
.no:    pop bc
        ld de,16
        add ix,de
        djnz .e
        pop af
        cp 16
        jr c,.absent
        ld hl,(FD_FROM)
        ld de,16
        add hl,de
        ld (FD_FROM),hl
        jr .more
.yes:   pop bc
        pop af
        ld de,12
        add ix,de
        push ix
        pop hl
        ld de,FD_SIZE
        ld bc,4
        ldir
        xor a
        ret
.nocard:ld a,1
        ret
.absent:ld a,2
        ret

; the list read afresh: the files of the kind wanted, sorted
fd_read:xor a
        ld (FD_COUNT),a
        ld (FD_TOP),a
        ld (FD_CUT),a
        ld a,255
        ld (FD_SEL),a
        ld hl,0
        ld (FD_FROM),hl
        ld (FD_MSG),hl
.more:  ld hl,(FD_FROM)
        ld de,FD_DIR
        call K_DIR
        jr c,.nocard
        or a
        jr z,.done
        ld b,a
        push af
        ld hl,FD_DIR
.e:     push bc
        push hl
        call fd_add
        pop hl
        ld de,16
        add hl,de
        pop bc
        djnz .e
        pop af
        cp 16
        jr c,.done
        ld hl,(FD_FROM)
        ld de,16
        add hl,de
        ld (FD_FROM),hl
        jr .more
.done:  ld a,(FD_CUT)
        or a
        ld hl,fd_s_cut
        jr z,.whole
        ld (FD_MSG),hl
        ret
.whole: ld a,(FD_COUNT)
        or a
        ret nz
        ld hl,fd_s_none
        ld (FD_MSG),hl
        ret
.nocard:ld hl,fd_s_nocard
        ld (FD_MSG),hl
        ret

; HL = a directory entry: put into the list if it is of the kind, in its place
fd_add: ld a,(FD_ALL)
        or a
        jr nz,.take
        push hl
        ld b,12                 ; its extension: after the dot
.dot:   ld a,(hl)
        inc hl
        cp "."
        jr z,.have
        or a
        jr z,.not
        djnz .dot
.not:   pop hl
        ret
.have:  ld de,FD_EXT
        ld b,3
.x:     ld a,(de)
        cp (hl)
        jr nz,.not
        inc de
        inc hl
        djnz .x
        pop hl
.take:  ld a,(FD_COUNT)
        cp FD_MAX
        jr c,.fit
        ld a,1
        ld (FD_CUT),a
        ret
.fit:
        ld (FD_WANT),hl
        ld c,0                  ; C = its place: before the first greater
.p:     ld a,(FD_COUNT)
        cp c
        jr z,.ins
        ld a,c
        call fd_entry
        ld de,(FD_WANT)
        ld b,12
.cmp:   ld a,(de)
        cp (hl)
        jr c,.ins
        jr nz,.next
        inc de
        inc hl
        djnz .cmp
.next:  inc c
        jr .p
.ins:   ld a,(FD_COUNT)         ; those from there on move up one
        sub c
        jr z,.put
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        push hl
        ld a,(FD_COUNT)
        call fd_entry
        dec hl
        push hl
        ld de,16
        add hl,de
        ex de,hl                ; DE = where the last byte goes
        pop hl
        pop ix
        push bc
        push ix
        pop bc
        lddr
        pop bc
.put:   ld a,c
        call fd_entry
        ex de,hl
        ld hl,(FD_WANT)
        ld bc,16
        ldir
        ld hl,FD_COUNT
        inc (hl)
        ret
; A = index: HL = its entry
fd_entry:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,FD_LIST
        add hl,de
        ret

; ---- the calls ------------------------------------------------------------------------------------------------------
fd_open:ld (FD_MODE),a
        ld (UI_WIN),ix
        ld (FD_WIN),ix
        push de
        ld de,FD_EXT
        ld bc,4
        ldir
        pop hl
        ld de,FD_NAME
        ld b,0
.n:     ld a,(hl)
        ld (de),a
        or a
        jr z,.e
        inc hl
        inc de
        inc b
        ld a,b
        cp 12
        jr c,.n
        xor a
        ld (de),a
.e:     ld a,b
        ld (FD_LEN),a
        ld hl,FD_NAME
        ld de,FD_OLD
        ld bc,13
        ldir
        xor a
        ld (FD_ALL),a
        inc a
        ld (FD_ON),a
        ld (FD_FRESH),a
        call fd_read
        call fd_measure
        ld a,(FD_MODE)
        or a
        call z,fd_openname
        call fd_match
        call fd_scroll
        jp fd_paint
; in Open the box starts empty
fd_openname:
        xor a
        ld (FD_LEN),a
        ld (FD_NAME),a
        ret

fd_measure:
        ld ix,(UI_WIN)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-24
        add hl,de               ; the list's inside
        push hl
        ld b,0
        ld de,152
.c:     or a
        sbc hl,de
        jr c,.cd
        inc b
        jr .c
.cd:    ld a,b
        or a
        jr nz,.c1
        inc a
.c1:    ld (FD_COLS),a
        ld e,a
        ld d,0
        pop hl
        ld bc,0
.w:     or a
        sbc hl,de
        jr c,.wd
        inc bc
        jr .w
.wd:    ld (FD_COLW),bc
        ld a,(ix+WIN_H)
        sub LISTY+15
        jr nc,.r
        xor a
.r:     rrca
        rrca
        rrca
        and 31
        jr nz,.s
        inc a
.s:     ld (FD_ROWS),a
        ret

; FD_SEL: the file of the name in the box, else that name with the extension, else the first that begins with it
; (none: 255)
fd_match:
        ld a,(FD_LEN)
        or a
        ld a,255
        ld (FD_SEL),a
        ld (FD_ALT),a
        ret z
        ld c,0
        ld a,255
        ld b,a                  ; B = the first to begin with it
.l:     ld a,(FD_COUNT)
        cp c
        jr z,.done
        ld a,c
        call fd_entry
        ld de,FD_NAME
.c:     ld a,(de)
        or a
        jr z,.begins
        cp (hl)
        jr nz,.no
        inc de
        inc hl
        jr .c
.begins:ld a,(hl)
        or a
        jr z,.exact
        call fd_isext
        jr nz,.first
        ld a,c
        ld (FD_ALT),a
.first: ld a,b
        inc a
        jr nz,.no
        ld b,c
.no:    inc c
        jr .l
.exact: ld b,c
        jr .put
.done:  ld a,(FD_ALT)
        cp 255
        jr z,.put
        ld b,a
.put:   ld a,b
        ld (FD_SEL),a
        ret
; HL = what is left of an entry after the typed name: Z = it is "." and the extension
fd_isext:
        ld a,(hl)
        cp "."
        ret nz
        push hl
        push bc
        inc hl
        ld de,FD_EXT
        ld b,3
.x:     ld a,(de)
        cp (hl)
        jr nz,.no
        or a
        jr z,.yes
        inc de
        inc hl
        djnz .x
        ld a,(FD_LEN)           ; (twelve characters have no zero after them)
        cp 8
        jr nc,.yes
        ld a,(hl)
        or a
.no:
.yes:   pop bc
        pop hl
        ret

; the chosen row shown
fd_scroll:
        ld a,(FD_SEL)
        cp 255
        ret z
        ld hl,FD_COLS
        ld c,(hl)
        ld b,255
.d:     inc b
        sub c
        jr nc,.d                ; B = its row
        ld a,(FD_TOP)
        cp b
        jr c,.below
        ld a,b
        ld (FD_TOP),a
        ret
.below: ld hl,FD_ROWS
        add a,(hl)              ; the row under the last
        dec a
        cp b
        ret nc
        ld a,b
        sub (hl)
        inc a
        ld (FD_TOP),a
        ret

fd_paint:
        ld ix,(UI_WIN)
        ld b,12
        ld c,(ix+WIN_H)
        dec c
        jp ui_band

; ---- the picture ----------------------------------------------------------------------------------------------------
fd_draw:ld (UI_WIN),ix
        call fd_measure
        xor a
        call G_SETPAIR
        ld de,fd_s_open
        ld a,(FD_MODE)
        or a
        jr z,.h
        ld de,fd_s_saveas
.h:     ld hl,8
        ld c,13
        call ui_text
        ld bc,12
        add hl,bc
        ld a,(FD_ALL)
        or a
        jr nz,.kind
        ld de,fd_s_dot
        ld c,13
        call ui_text
        ld de,FD_EXT
        ld c,13
        call ui_text
        ld de,fd_s_files
        jr .head
.kind:  ld de,fd_s_all
.head:  ld c,13
        call ui_text
        ld hl,8
        ld c,23
        ld de,fd_s_name
        call ui_text
        ld ix,(UI_WIN)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-60
        add hl,de
        ex de,hl
        ld hl,52
        ld c,22
        ld b,11
        ld a,5
        call ui_frame
        ld hl,56
        ld c,23
        ld de,FD_NAME
        call ui_text
        ld a,(FD_ON)
        cp 2
        ld c,23                 ; the caret
        ld de,1
        ld b,8
        ld a,0
        call nz,ui_fill
.list:  ld hl,6                 ; the frame
        ld c,LISTY-2
        ld ix,(UI_WIN)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        push hl
        ld hl,-12
        add hl,de
        ex de,hl
        pop hl
        ld a,(FD_ROWS)
        add a,a
        add a,a
        add a,a
        add a,3
        ld b,a
        ld a,14
        call ui_frame
        ld a,(FD_COUNT)         ; the bar, in rows
        ld hl,FD_COLS
        add a,(hl)
        dec a
        ld c,(hl)
        ld b,255
.tr:    inc b
        sub c
        jr nc,.tr
        ld a,b
        ld l,a
        ld h,0
        ld (UI_TOTAL),hl
        ld a,(FD_TOP)
        ld l,a
        ld (UI_FIRST),hl
        ld a,(FD_ROWS)
        ld l,a
        ld (UI_SHOWN),hl
        ld ix,(UI_WIN)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-14
        add hl,de
        ld a,(FD_ROWS)
        add a,a
        add a,a
        add a,a
        ld b,a
        ld c,LISTY
        call ui_bar
        ld a,(FD_TOP)           ; the entries, row by row
        ld hl,FD_COLS
        ld c,(hl)
        ld b,a
        xor a
        inc b
        jr .mt
.mul:   add a,c
.mt:    djnz .mul
        ld c,a                  ; C = the first shown
        ld d,0                  ; D = the row, E = the column
        ld e,0
.ent:   ld a,(FD_COUNT)
        cp c
        jr z,.buttons
        jr c,.buttons
        ld a,(FD_ROWS)
        cp d
        jr z,.buttons
        push bc
        push de
        call fd_one
        pop de
        pop bc
        inc c
        inc e
        ld a,(FD_COLS)
        cp e
        jr nz,.ent
        ld e,0
        inc d
        jr .ent
.buttons:
        xor a
        call G_SETPAIR
        ld a,(FD_ON)
        cp 2
        jr nz,.plain
        ld de,fd_s_cancel       ; asking: Cancel is where Save was, so a double click does not write over
        ld hl,8
        ld b,60
        ld c,0
        call fd_button
        ld de,fd_s_replace
        ld hl,78
        ld b,62
        ld c,1                  ; the default
        call fd_button
        jr .msg
.plain:
        ld de,fd_s_bopen
        ld a,(FD_MODE)
        or a
        jr z,.b1
        ld de,fd_s_bsave
.b1:    ld hl,8
        ld b,56
        ld c,1
        call fd_button
        ld de,fd_s_cancel
        ld hl,78
        ld b,56
        ld c,0
        call fd_button
        ld de,fd_s_showall
        ld a,(FD_ALL)
        or a
        jr z,.b3
        ld de,fd_s_showkind
.b3:    ld hl,144
        ld b,72
        ld c,0
        call fd_button
.msg:   ld hl,(FD_MSG)
        ld a,h
        or l
        ret z
        ex de,hl
        ld ix,(UI_WIN)
        ld a,(ix+WIN_H)
        sub 11
        ld c,a
        ld hl,224
        ld a,(FD_ON)
        cp 2
        jr nz,.m
        ld hl,152
.m:     jp ui_text
; DE = label, HL = x, B = width, C = 1 the default: a button on the bottom line, as a dialog's
fd_button:
        ld (BLAB),de
        ld (BX),hl
        ld a,c
        ld (BFL),a
        ld l,b
        ld h,0
        ld (BW),hl
        ld ix,(UI_WIN)
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld (ORGX),hl
        ld a,(ix+WIN_Y)
        ld (ORGY),a
        ld a,(ix+WIN_H)
        sub 13
        ld (BY),a
        jp button
; C = the entry, D = the row, E = the column: its name (and size, where there is room)
fd_one: ld hl,8
        ld a,e
        or a
        jr z,.x
        ld b,a
        push de
        ld de,(FD_COLW)
.a:     add hl,de
        djnz .a
        pop de
.x:     ld (FD_X),hl
        ld a,d
        add a,a
        add a,a
        add a,a
        add a,LISTY
        ld (FD_Y),a
        ld a,c
        call fd_entry
        ld (FD_WANT),hl
        ld a,(FD_SEL)
        cp c
        ld a,0
        jr nz,.pair
        ld hl,(FD_COLW)
        dec hl
        dec hl
        ex de,hl
        ld hl,(FD_X)
        ld a,(FD_Y)
        ld c,a
        ld b,8
        ld a,6
        call ui_fill
        ld a,2
.pair:  call G_SETPAIR
        ld hl,(FD_WANT)
        ld b,0
.len:   ld a,(hl)
        or a
        jr z,.got
        inc hl
        inc b
        ld a,b
        cp 12
        jr c,.len
.got:   ld hl,(FD_X)
        ld de,4
        add hl,de
        ld a,(FD_Y)
        ld c,a
        ld de,(FD_WANT)
        call ui_textn
        ld hl,(FD_COLW)         ; the size, at the column's right
        ld de,-130
        add hl,de
        ret nc
        ld ix,(FD_WANT)
        ld l,(ix+12)
        ld h,(ix+13)
        ld a,(ix+14)
        or (ix+15)
        jr z,.n
        ld hl,65535
.n:     ld de,UI_NUMS
        call ui_dec
        ld hl,(FD_X)
        ld de,(FD_COLW)
        add hl,de
        ld de,-48
        add hl,de
        ld a,(FD_Y)
        ld c,a
        ld de,UI_NUMS
        jp ui_text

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

; ---- keys -----------------------------------------------------------------------------------------------------------
fd_key: ld (UI_WIN),ix
        push af
        call fd_measure
        pop af
        ld c,a
        cp 160                  ; Esc (CAPS SHIFT + SPACE)
        jp z,fd_cancel
        cp 2
        jp z,fd_click
        ld a,(FD_ON)
        cp 2
        ld a,c
        jr nz,.up
        cp 13                   ; asking: Enter or y replaces, anything else goes back
        jp z,fd_yes
        cp "y"
        jp z,fd_yes
        ld a,1
        ld (FD_ON),a
        ld hl,0
        ld (FD_MSG),hl
        jp fd_stay
.up:    cp 13
        jp z,fd_accept
        ld b,a
        and $7F
        cp 16
        jr c,.char
        cp 24
        jr nc,.char
        ld c,a
        ld a,b
        cp 128+32
        jr nc,.char
        ld a,c
        jp fd_move
.char:  ld a,b
        cp 12
        jp z,fd_del
        cp 176
        jp z,fd_del
        cp "a"+128
        jr c,.plain
        cp "z"+129
        jp nc,fd_none
        sub 128
.plain: cp "a"
        jr c,.nl
        cp "z"+1
        jr nc,.nl
        sub 32
.nl:    ld c,a
        call fd_namechar
        jp nz,fd_none
        ld a,(FD_FRESH)
        or a
        jr z,.add
        xor a
        ld (FD_FRESH),a
        ld (FD_LEN),a
.add:   ld a,(FD_LEN)
        cp 12
        jp nc,fd_none
        ld e,a
        ld d,0
        ld hl,FD_NAME
        add hl,de
        ld (hl),c
        inc hl
        ld (hl),d
        inc a
        ld (FD_LEN),a
.typed: ld hl,0
        ld a,(FD_COUNT)
        or a
        jr z,.keep
        ld (FD_MSG),hl
.keep:  call fd_match
        call fd_scroll
        jp fd_stay
; A = a character: Z if a name may hold it
fd_namechar:
        cp "."
        ret z
        cp "-"
        ret z
        cp "_"
        ret z
        cp "0"
        jr c,.no
        cp "9"+1
        jr c,.yes
        cp "A"
        jr c,.no
        cp "Z"+1
        jr c,.yes
.no:    or 1
        ret
.yes:   cp a
        ret
fd_del: xor a
        ld (FD_FRESH),a
        ld a,(FD_LEN)
        or a
        jp z,fd_none
        dec a
        ld (FD_LEN),a
        ld e,a
        ld d,0
        ld hl,FD_NAME
        add hl,de
        ld (hl),d
        jr fd_key.typed
; A = an arrow or a page
fd_move:ld c,a
        ld a,(FD_COUNT)
        or a
        jp z,fd_none
        ld a,(FD_SEL)
        cp 255
        jr nz,.have
        xor a
        jr .set
.have:  ld b,a                  ; B = the chosen
        ld hl,FD_COLS
        ld a,c
        cp KEY_LEFT
        ld d,-1
        jr z,.d
        cp KEY_RIGHT
        ld d,1
        jr z,.d
        ld a,c
        cp KEY_UP
        jr nz,.n1
        ld a,b
        sub (hl)
        jr c,.same
        jr .set
.n1:    cp KEY_DOWN
        jr nz,.n2
        ld a,b
        add a,(hl)
        jr .clip
.n2:    cp KEY_HOME
        jr nz,.n3
        xor a
        jr .set
.n3:    cp KEY_END
        jr nz,.n4
        ld a,254
        jr .clip
.n4:    push bc                 ; a page: rows x columns
        ld a,(FD_ROWS)
        ld b,a
        xor a
.pg:    add a,(hl)
        djnz .pg
        pop bc
        ld d,a
        ld a,c
        cp KEY_PGDN
        jr z,.pd
        ld a,b
        sub d
        jr nc,.set
        xor a
        jr .set
.pd:    ld a,b
        add a,d
        jr .clip
.d:     ld a,b
        add a,d
        cp 255
        jr z,.same
.clip:  ld hl,FD_COUNT
        cp (hl)
        jr c,.set
        ld a,(hl)
        dec a
        jr .set
.same:  ld a,b
.set:   ld (FD_SEL),a
        call fd_take
        call fd_scroll
        jp fd_stay
; the chosen file's name into the box
fd_take:ld a,(FD_SEL)
        call fd_entry
        ld de,FD_NAME
        ld b,0
.c:     ld a,(hl)
        or a
        jr z,.e
        ld (de),a
        inc hl
        inc de
        inc b
        ld a,b
        cp 12
        jr c,.c
.e:     xor a
        ld (de),a
        ld a,b
        ld (FD_LEN),a
        ld a,1
        ld (FD_FRESH),a
        ret

fd_click:
        call K_MOUSE            ; HL = x, B = y
        ld ix,(UI_WIN)
        ld a,(ix+WIN_H)
        sub 13
        ld c,a
        ld a,b
        cp c
        jr c,.list
        ld a,h
        or a
        jp nz,fd_none
        ld a,l
        cp 8
        jp c,fd_none
        cp 68
        jr c,.first
        cp 78
        jp c,fd_none
        ld e,a
        ld a,(FD_ON)
        cp 2
        ld a,e
        jr nz,.second
        cp 140
        jp c,fd_yes
        jp fd_none
.second:cp 134
        jp c,fd_cancel
        cp 144
        jp c,fd_none
        cp 216
        jp nc,fd_none
        ld a,(FD_ON)
        cp 2
        jp z,fd_none
        ld a,(FD_ALL)           ; all files, or one kind
        xor 1
        ld (FD_ALL),a
        call fd_read
        call fd_match
        call fd_scroll
        jp fd_stay
.first: ld a,(FD_ON)
        cp 2
        jp z,fd_cancel          ; (back to the list)
        jp fd_accept
.list:  ld a,(FD_ON)
        cp 2
        jp z,fd_none
        ld a,b
        sub LISTY
        jp c,fd_none
        rrca
        rrca
        rrca
        and 31
        ld c,a                  ; C = the row shown
        ld a,(FD_ROWS)
        cp c
        jp z,fd_none
        jp c,fd_none
        ld ix,(UI_WIN)          ; on the scroll bar: a page up in its top half, down below
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        push hl
        ld hl,-14
        add hl,de
        ex de,hl
        pop hl
        or a
        sbc hl,de
        add hl,de
        jr c,.names
        add a,a
        add a,a
        add a,LISTY
        cp b                    ; carry = below the middle
        ld a,(FD_ROWS)
        ld c,a
        ld a,(FD_TOP)
        jr c,.down
        sub c
        jr nc,.to
        xor a
        jr .to
.down:  add a,c
        ld e,a
        ld a,(FD_COUNT)
        ld hl,FD_COLS
        add a,(hl)
        dec a
        ld d,(hl)
        ld b,255
.rows:  inc b
        sub d
        jr nc,.rows
        ld a,b                  ; the last top: the rows there are, less those shown
        sub c
        jr nc,.last
        xor a
.last:  cp e
        jr c,.to
        ld a,e
.to:    ld (FD_TOP),a
        jp fd_stay
.names: ld de,-8
        add hl,de
        bit 7,h
        jp nz,fd_none
        ld de,(FD_COLW)
        ld b,0                  ; B = the column
.col:   or a
        sbc hl,de
        jr c,.gc
        inc b
        jr .col
.gc:    ld a,(FD_COLS)
        cp b
        jp z,fd_none
        jp c,fd_none
        ld a,(FD_TOP)
        add a,c
        ld c,a
        ld a,(FD_COLS)
        ld e,a
        xor a
        inc c
        jr .mt
.mul:   add a,e
        jp c,fd_none
.mt:    dec c
        jr nz,.mul
        add a,b
        jp c,fd_none
        ld hl,FD_COUNT
        cp (hl)
        jp nc,fd_none
        ld hl,FD_SEL
        cp (hl)
        jr nz,.pick
        ld a,(FD_FRESH)         ; a second click on the chosen one
        or a
        jr z,.pick2
        jp fd_accept
.pick:  ld (hl),a
.pick2: call fd_take
        ld hl,0
        ld (FD_MSG),hl
        jp fd_stay

fd_accept:
        ld a,(FD_MODE)
        or a
        jr nz,.save
        ld a,(FD_LEN)           ; open: the name typed, or the one chosen
        or a
        jr z,.listed
        ld a,(FD_SEL)
        cp 255
        jr z,.look              ; nothing listed matches: the card may still have it
        ld a,(FD_FRESH)         ; typed, and the list is not the whole card
        or a
        jr nz,.listed
        ld a,(FD_CUT)
        or a
        jr z,.listed
.look:  ld a,(FD_LEN)
        ld (FD_KEEP),a
        call fd_complete
        jr nz,.unlook
        ld hl,FD_NAME
        call fd_find
        or a
        jp z,fd_chosen
.unlook:ld a,(FD_KEEP)          ; the box as it was
        ld (FD_LEN),a
        ld e,a
        ld d,0
        ld hl,FD_NAME
        add hl,de
        ld (hl),d
.listed:ld a,(FD_SEL)
        cp 255
        jr nz,.sel
        ld a,(FD_LEN)
        or a
        ld hl,fd_s_notfound
        jr nz,.say
        jp fd_none
.sel:   call fd_take
        ld hl,FD_NAME
        call fd_find
        or a
        jp z,fd_chosen
        ld hl,fd_s_nocard
        dec a
        jr z,.say
        ld hl,fd_s_notfound
        jr .say
.save:  ld a,(FD_LEN)
        or a
        jp z,fd_none
        call fd_complete
        ld hl,fd_s_badname
        jr nz,.say
        ld hl,FD_NAME
        call fd_find
        cp 2
        jp z,fd_chosen
        or a
        ld hl,fd_s_nocard
        jr nz,.say
        ld hl,FD_NAME           ; the same file as before: no question
        ld de,FD_OLD
.same:  ld a,(de)
        cp (hl)
        jr nz,.ask
        inc hl
        inc de
        or a
        jr nz,.same
        jp fd_chosen
.ask:   ld a,2
        ld (FD_ON),a
        ld hl,fd_s_exists
.say:   ld (FD_MSG),hl
        jp fd_stay
fd_yes: jp fd_chosen

; the extension added if there is none; Z = a good 8.3 name
fd_complete:
        ld hl,FD_NAME
        ld b,0                  ; B = letters before the dot
.a:     ld a,(hl)
        or a
        jr z,.nodot
        cp "."
        jr z,.dot
        inc hl
        inc b
        jr .a
.nodot: ld a,b
        cp 9
        jr nc,.bad
        ld (hl),"."
        inc hl
        ex de,hl
        ld hl,FD_EXT
        call ui_cat
        ld hl,-FD_NAME
        add hl,de
        ld a,l
        ld (FD_LEN),a
        jr fd_complete
.dot:   ld a,b
        or a
        jr z,.bad
        cp 9
        jr nc,.bad
        inc hl
        ld b,0
.x:     ld a,(hl)
        or a
        jr z,.end
        cp "."
        jr z,.bad
        inc hl
        inc b
        jr .x
.end:   ld a,b
        or a
        jr nz,.some
        dec hl                  ; "ABC.": the dot goes, and the extension is added
        ld (hl),0
        jr fd_complete
.some:  cp 4
        jr nc,.bad
        cp a
        ret
.bad:   or 1
        ret

fd_chosen:
        xor a
        ld (FD_ON),a
        inc a
        ret
fd_cancel:
        ld a,(FD_ON)
        cp 2
        jr nz,.go
        ld a,1
        ld (FD_ON),a
        ld hl,0
        ld (FD_MSG),hl
        jr fd_stay
.go:    xor a
        ld (FD_ON),a
        ld a,2
        ret
fd_stay:call fd_paint
fd_none:xor a
        ret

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
