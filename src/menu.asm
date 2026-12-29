; Pull-down menus (docs/MENUS.md). A menu is modal: while one is open no program runs and nothing is repainted; closing
; it damages what it covered. A press on a title opens it; letting go over a row chooses it, as does a later click.
MENU    equ $E7E0               ; 0 none, else 1-4
MSEL    equ $E7E1               ; the row under the pointer, 255 none
MFIRST  equ $E7E2               ; the button that opened it is still its first
MHELD   equ $E7E3               ; the button as last seen
MN      equ $E7E4               ; rows
SWALLOW equ $E7EA               ; the key that put a menu away is still down
MX0     equ $E7E6               ; word
MW      equ $E7E8               ; word
MITEMS  equ $F080               ; NROWS x 4: the label's address, its length, what it does
NROWS   equ 20
        ASSERT MITEMS+NROWS*4 <= $F0E0 && 1+NWIN <= NROWS
NMENU   equ 4
A_OPEN  equ 1
A_CLOSE equ 2
A_THEME equ 3
A_WIN   equ $10                 ; + window: raise or open it

titlex: dw 16, 68, 114, 163, 216        ; where each title starts, and the end of the last
titles: dw t_leap, t_file, t_edit, t_view
t_leap: db 4,"Leap"
t_file: db 4,"File"
t_edit: db 4,"Edit"
t_view: db 4,"View"
i_open: db 15,"Open a program."
i_close:db 12,"Close window"
i_none: db 11,"Nothing yet"
i_theme:db 11,"Desk colour"

; A = 0-3: its title at its place, in the pair set
drawtitle:
        add a,a
        ld e,a
        ld d,0
        ld hl,titlex
        add hl,de
        ld c,(hl)
        inc hl
        ld b,(hl)
        ld (GA),bc
        ld hl,titles
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,(de)
        ld (GA+6),a
        inc de
        ld (GA+4),de
        ld hl,0
        ld (GA+2),hl
        jp G_TEXT

; C = y units, HL = x: A = the title there (0-3), carry = none. A title's space is from 8 before it to 8 before the next.
titleat:ld a,c
        cp 8
        ccf
        ret c
        ld de,8
        add hl,de               ; x + 8, against where the letters start
        ld ix,titlex
        ld b,0
.t:     ld e,(ix+0)
        ld d,(ix+1)
        or a
        sbc hl,de
        add hl,de
        jr c,.left
        inc ix
        inc ix
        inc b
        ld a,b
        cp NMENU+1
        jr c,.t
        scf                     ; past the last
        ret
.left:  ld a,b
        or a
        scf
        ret z                   ; before the first
        dec a
        or a
        ret

; ---- the rows -------------------------------------------------------------------------------------------------------
; HL = a label (length, letters), C = what it does
item:   push ix
        ld a,(MN)
        ld e,a
        ld d,0
        inc a
        ld (MN),a
        ld ix,MITEMS
        add ix,de
        add ix,de
        add ix,de
        add ix,de
        ld a,(hl)
        inc hl
        ld (ix+0),l
        ld (ix+1),h
        ld (ix+2),a
        ld (ix+3),c
        pop ix
        ret
; A = window: a row with its title
winitem:push af
        call winrec
        ld a,(MN)
        ld e,a
        ld d,0
        inc a
        ld (MN),a
        ld hl,MITEMS
        add hl,de
        add hl,de
        add hl,de
        add hl,de
        ld a,(ix+WIN_TTL)
        ld (hl),a
        inc hl
        ld a,(ix+WIN_TTL+1)
        ld (hl),a
        inc hl
        ld a,(ix+WIN_LEN)
        ld (hl),a
        inc hl
        pop af
        add a,A_WIN
        ld (hl),a
        ret

; A = 0-3: open that menu
menuopen:
        push af
        xor a
        ld (MN),a
        ld (DRAG),a
        pop af
        push af
        or a
        jr nz,.file
        ld hl,i_open
        ld c,A_OPEN
        call item
        xor a
        call winitem
        ld a,1
        call winitem
        jr .size
.file:  cp 1
        jr nz,.edit
        ld hl,i_close
        ld c,A_CLOSE
        ld a,(ZCNT)
        or a
        jr nz,.f
        ld c,0
.f:     call item
        jr .size
.edit:  cp 2
        jr nz,.view
        ld hl,i_none
        ld c,0
        call item
        jr .size
.view:  ld hl,i_theme
        ld c,A_THEME
        call item
        ld b,0                  ; the open windows, front first
.v:     ld a,(ZCNT)
        cp b
        jr z,.size
        ld hl,ZLIST
        ld e,b
        ld d,0
        add hl,de
        ld a,(hl)
        push bc
        call winitem
        pop bc
        inc b
        jr .v
.size:  ld hl,0                 ; the widest label
        ld (MW),hl
        ld ix,MITEMS
        ld a,(MN)
        ld b,a
.w:     push bc
        ld l,(ix+0)
        ld h,(ix+1)
        ld (GA+4),hl
        ld a,(ix+2)
        ld (GA+6),a
        push ix
        call G_TEXTW
        pop ix
        ld de,(MW)
        call umax
        ld (MW),hl
        ld de,4
        add ix,de
        pop bc
        djnz .w
        ld hl,(MW)
        ld de,33
        add hl,de
        res 0,l
        ld (MW),hl
        pop af
        push af
        add a,a
        ld e,a
        ld d,0
        ld hl,titlex
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,-8
        add hl,de
        ld (MX0),hl
        pop af
        inc a
        ld (MENU),a
        ld a,255
        ld (MSEL),a
        call sprites_off
        call flush              ; nothing stale may come over it later
        call G_NOCLIP
        xor a                   ; the shadow
        call G_SETCOL
        call .box
        ld hl,(GA)
        ld de,8
        add hl,de
        ld (GA),hl
        ld hl,12
        ld (GA+2),hl
        call G_FILL
        ld a,15
        call G_SETCOL
        call .box
        call G_FILL
        xor a
        call G_SETCOL
        call .box
        call G_FRAME
        ld a,2
        call G_SETPAIR
        ld a,(MENU)
        dec a
        call drawtitle
        xor a
.r:     ld hl,MN
        cp (hl)
        ret nc
        push af
        call drawrow
        pop af
        inc a
        jr .r
; GA = the menu's box
.box:   ld hl,(MX0)
        ld (GA),hl
        ld hl,8
        ld (GA+2),hl
        ld hl,(MW)
        ld (GA+4),hl
        call menuh
        ld (GA+6),hl
        ret
; HL = the menu's height
menuh:  ld a,(MN)
        add a,a
        add a,a
        add a,a
        add a,4
        ld l,a
        ld h,0
        ret

; A = row
drawrow:push af
        call G_NOCLIP
        pop af
        push af
        ld hl,MSEL
        cp (hl)
        ld a,15
        jr nz,.c
        ld a,6
.c:     call G_SETCOL
        ld hl,(MX0)
        inc hl
        inc hl
        ld (GA),hl
        ld hl,(MW)
        ld de,-4
        add hl,de
        ld (GA+4),hl
        pop af
        push af
        add a,a
        add a,a
        add a,a
        add a,10
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,8
        ld (GA+6),hl
        call G_FILL
        pop af
        push af
        ld hl,MSEL
        cp (hl)
        ld a,0
        jr nz,.p
        ld a,2
.p:     call G_SETPAIR
        ld hl,(MX0)
        ld de,16
        add hl,de
        ld (GA),hl
        pop af
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,MITEMS
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (GA+4),de
        ld a,(hl)
        ld (GA+6),a
        jp G_TEXT

menuclose:
        ld a,(MENU)
        or a
        ret z
        xor a
        ld (MENU),a
        ld hl,0                 ; the bar, for its title
        ld de,512
        ld bc,8
        call damage
        call menuh
        ld a,l
        add a,12
        ld c,a
        ld b,8
        ld hl,(MX0)
        ld de,(MW)
        add hl,de
        ld de,8
        add hl,de
        ex de,hl
        ld hl,(MX0)
        jp damage

; A = the row under the pointer that does something, 255 none
rowat:  ld hl,(PY)
        srl h
        rr l
        ld a,l
        sub 10
        jr c,.no
        rrca
        rrca
        rrca
        and 31
        ld c,a
        ld a,(MN)
        cp c
        jr c,.no
        jr z,.no
        ld hl,(PX)
        ld de,(MX0)
        or a
        sbc hl,de
        jr c,.no
        ld de,(MW)
        sbc hl,de
        jr nc,.no
        ld l,c
        ld h,0
        add hl,hl
        add hl,hl
        ld de,MITEMS+3
        add hl,de
        ld a,(hl)
        or a
        jr z,.no
        ld a,c
        ret
.no:    ld a,255
        ret

; a turn of the main loop with a menu open
menustep:
        ld a,(CLICK)
        or a
        jr z,.move
        xor a
        ld (CLICK),a
        ld a,(MFIRST)           ; the press that opened it is not seen again here
        or a
        jr nz,.move
        ld hl,(CY)              ; on a title: that menu, or away with this one's own
        srl h
        rr l
        ld c,l
        ld hl,(CX)
        call titleat
        jr c,.row0
        ld b,a
        ld a,(MENU)
        dec a
        cp b
        jp z,menuclose
        push bc
        call menuclose
        pop bc
        ld a,1
        ld (MFIRST),a
        ld (MHELD),a
        ld a,b
        jp menuopen
.row0:  call rowat
        cp 255
        jr nz,.move
        jp menuclose            ; a press anywhere else
.move:  ld hl,(PY)              ; over another title with the button down: that menu
        srl h
        rr l
        ld c,l
        ld hl,(PX)
        call titleat
        jr c,.row
        ld b,a
        ld a,(BTN)
        or a
        jr z,.row
        ld a,(MENU)
        dec a
        cp b
        jr z,.row
        push bc
        call menuclose
        pop bc
        ld a,b
        jp menuopen
.row:   call rowat
        ld hl,MSEL
        cp (hl)
        jr z,.same
        ld b,(hl)
        ld (hl),a
        push af
        ld a,b
        cp 255
        call nz,drawrow
        pop af
        cp 255
        call nz,drawrow
.same:  ld a,(BTN)
        ld hl,MHELD
        ld b,(hl)
        ld (hl),a
        or a
        ret nz
        ld a,b
        or a
        ret z                   ; no release just now
        ld a,(MSEL)
        cp 255
        jr nz,.choose
        ld a,(MFIRST)
        or a
        jp z,menuclose
        xor a                   ; the opening press let go on no row: it stays open
        ld (MFIRST),a
        ld a,(PY+1)
        or a
        jp nz,menuclose
        ld a,(PY)
        cp 16
        ret c
        jp menuclose
.choose:ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,MITEMS+3
        add hl,de
        ld a,(hl)
        push af
        call menuclose
        pop af
        cp A_OPEN
        jp z,openfiles
        cp A_CLOSE
        jp z,k_close
        cp A_THEME
        jp z,nexttheme
        sub A_WIN
        ret c
        jp k_open