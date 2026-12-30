; The editors' shared code, in the kernel since API 10 (it was programs/filedlg.inc, in each of them): the Open / Save As
; list (the BOX overlay, docs/MEMORY_PLAN.md; its drawing helpers are resident, src/ui.asm). What a program sees:
; programs/filedlg.inc. The list works on the data of the program that calls it (FD_RAM, src/fdvars.inc), which is
; mapped while it runs. Its strings are resident (src/ui.asm): FD_MSG keeps a pointer to one.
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

