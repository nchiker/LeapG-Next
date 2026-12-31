; Pull-down menus (docs/MENUS.md). A menu is modal: while one is open no program runs and nothing is repainted; closing
; it damages what it covered. A press on a title opens it; letting go over a row chooses it, as does a later click.
; (its equates are resident, src/api7.asm; the SYS overlay holds the rest)


; A = a title in the bar (barbuild): at its place, in the pair set
drawtitle:
        add a,a
        ld e,a
        ld d,0
        ld hl,BARX
        add hl,de
        ld c,(hl)
        inc hl
        ld b,(hl)
        ld (GA),bc
        ld hl,BARS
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

; C = y units, HL = x: A = the title there, carry = none. A title's space is from 8 before it to 8 before the next.
titleat:ld a,c
        cp 8
        ccf
        ret c
        push hl
        push bc
        call barbuild
        pop bc
        pop hl
        ld de,8
        add hl,de               ; x + 8, against where the letters start
        ld ix,BARX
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
        ld a,(NTITLE)
        cp b
        jr nc,.t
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
; a dividing line
divide: ld a,(MN)
        ld e,a
        ld d,0
        ld hl,RFLAG
        add hl,de
        ld (hl),4
        ld hl,i_blank
        ld c,0
        jr item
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

; A = a title in the bar: open its menu
menuopen:
        push af
        xor a
        ld (MN),a
        ld (DRAG),a
        ld hl,RFLAG
        ld b,NROWS
.rf:    ld (hl),a
        inc hl
        djnz .rf
        pop af
        push af
        or a
        jr nz,.other
        ld hl,i_open
        ld c,A_OPEN
        call item
        call hasboard           ; "Return to board menu", under a line: only where the board can (src/boardmenu.asm)
        jp nz,.size
        call divide
        ld hl,i_board
        ld c,A_BOARD
        call item
        jp .size
.other: ld b,a
        ld a,(NTITLE)           ; View is last
        dec a
        cp b
        jr z,.view
        ld a,(BARPROG)
        or a
        jr z,.file
        ld a,b                  ; between Leap and View, the program's own
        dec a
        call progrows
        jp .size
.file:  ld hl,i_close           ; the kernel's File: there only with a window open
        ld c,A_CLOSE
        call item
        ld hl,i_hide
        ld c,A_HIDE
        call item
        jp .size
.view:  ld hl,i_theme
        ld c,A_THEME
        call item
        ld b,0                  ; the open windows, front first
.v:     ld a,(ZCNT)
        cp b
        jr z,.hidden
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
.hidden:ld a,(ZCNT)             ; then the hidden ones, under a line if any are shown
        ld c,a
        ld b,0
.h:     ld a,b
        call winrec
        ld a,(ix+WIN_OPEN)
        cp 2
        jr nz,.hn
        ld a,c
        or a
        jr z,.row
        push bc
        call divide
        pop bc
        ld c,0
.row:   ld a,b
        call winitem
.hn:    inc b
        ld a,b
        cp NWIN
        jr c,.h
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
        ld hl,BARX
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,-8
        add hl,de
        ex de,hl
        ld hl,504               ; kept on the screen, with its shadow
        ld bc,(MW)
        or a
        sbc hl,bc
        call umin
        ld (MX0),hl
        pop af
        inc a
        ld (MENU),a
        ld a,255
        ld (MSEL),a
        call sprites_off
        call flush              ; nothing stale may come over it later
        call G_NOCLIP
        call mssave             ; what the menu will cover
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
        ld e,a
        ld d,0
        ld hl,RFLAG
        add hl,de
        ld a,(hl)
        or a
        jr z,.text
        bit 2,a                 ; a dividing line
        jp nz,.divider
        ld c,a
        bit 1,c
        jr z,.nt
        pop af
        push af
        push bc
        call drawtick
        pop bc
.nt:    bit 0,c                 ; greyed: the same face, in grey
        jp nz,.grey
.text:  pop af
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
.divider:
        pop af
        call rowy
        ld de,4
        add hl,de               ; the row's middle
        push hl
        ld a,14
        call G_SETCOL
        ld hl,(MX0)
        ld de,8
        add hl,de
        push hl
        ld hl,(MW)
        ld de,-16
        add hl,de
        ld b,h
        ld c,l
        pop hl
        pop de
        jp G_HLINE
.grey:  pop af
        push af
        call rowy
        ld (GA+2),hl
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
        ld a,$EE                ; colour 14
        ld (FINK),a
        ld a,1+FT_BOLD+FT_BARE
        jp ftext

; A = row: HL = its top in y units
rowy:   add a,a
        add a,a
        add a,a
        add a,10
        ld l,a
        ld h,0
        ret

; A = row: a tick left of its label, C = the row's flags (bit 0 greyed)
drawtick:
        push af
        bit 0,c
        ld c,0
        jr z,.col
        ld c,14
.col:   call rowy
        add hl,hl               ; screen lines
        push hl
        ld a,c
        call G_SETCOL
        pop hl
        ld ix,tickxy
        ld b,7
.s:     push bc
        push hl
        ld c,(ix+1)
        ld b,0
        add hl,bc
        ld (GA+2),hl
        ld hl,(MX0)
        ld c,(ix+0)
        add hl,bc
        ld (GA),hl
        ld hl,2
        ld (GA+4),hl
        ld hl,3
        ld (GA+6),hl
        push ix
        call G_FILLN
        pop ix
        inc ix
        inc ix
        pop hl
        pop bc
        djnz .s
        pop af
        call rowy               ; the label's place again
        ld (GA+2),hl
        ret
; x from the menu's left, line from the row's top
tickxy: db 4,7, 6,9, 7,10, 8,9, 9,7, 10,5, 11,3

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
        ld a,(MSAVED)           ; copied back; else painted again
        or a
        jr z,.paint
        ld a,1
        call mscopy
        ret nc
.paint: call menuh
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

; ---- the screen under the menu, kept in video banks 50-61 while it is open ----------------------------------------
; Those banks are otherwise unused while a menu is up (48 and 49 are the sprites' shapes, 56-61 FILL's work maps, and no
; program runs to fill). By DMA, a line at a go: nothing is painted under an open menu, so it comes back as it was.
MSHIGH  equ 6                   ; video address $064000 (bank 50) holds line 16 on, 256 bytes a line
; the rectangle: from line 16 to the shadow's foot, the box and the shadow across. Keeps it for the way back.
mssave: ld hl,(MX0)
        srl h
        rr l
        ld a,l
        ld (MSX),a
        ld hl,(MX0)
        ld de,(MW)
        add hl,de
        ld de,8+1
        add hl,de
        ld de,512
        call umin
        srl h
        rr l                    ; past the last byte (up to 256)
        ld a,(MSX)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        ld (MSLEN),hl
        call menuh
        add hl,hl
        ld de,8
        add hl,de               ; 2 * (12 + the height) - 16
        ld de,384-16
        call umin
        ld (MSLINES),hl
        xor a
        call mscopy
        ld a,0
        jr c,.no
        inc a
.no:    ld (MSAVED),a
        ret
; A = 0 keep, 1 bring back. Carry = the DMA refused.
mscopy: ld (MSDIR),a
        call G_SYNC
        ld a,2                  ; video to video
        ld (DMAD),a
        ld (DMAD+4),a
        ld a,(MSX)
        ld (DMAD+1),a
        ld (DMAD+5),a
        ld hl,(MSLEN)
        ld (DMAD+8),hl
        xor a
        ld (DMAD+10),a
        ld (DMAD+11),a
        ld hl,16                ; HL = the screen line
        ld bc,(MSLINES)
.l:     push bc
        push hl
        ld de,MSHIGH*256+$40-16 ; DE = the kept line's address / 256
        ex de,hl
        add hl,de
        ex de,hl                ; DE = kept, HL = screen
        ld a,(MSDIR)
        or a
        jr z,.to
        ex de,hl
.to:    ld (DMAD+2),hl          ; from
        ld (DMAD+6),de          ; to
        call dmarun
        pop hl
        pop bc
        ret c
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,.l
        ret
MSAVED: db 0
MSDIR:  db 0
MSX:    db 0
MSLEN:  dw 0
MSLINES:dw 0

; A = the row at ATX, ATY that does something, 255 none
rowat:  ld hl,(ATY)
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
        ld hl,(ATX)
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
.row0:  ld hl,(CX)              ; where it was pressed
        ld (ATX),hl
        ld hl,(CY)
        ld (ATY),hl
        call rowat
        cp 255
        jp z,menuclose          ; a press anywhere else
        ld a,1                  ; it went down, even if it is up again already
        ld (MHELD),a
.move:  ld a,(MHELD)            ; held, or only just let go: where; else the pointer just hovers
        or a
        push af
        call z,curat
        pop af
        call nz,heldat
        ld hl,(ATY)              ; over another title with the button down: that menu
        srl h
        rr l
        ld c,l
        ld hl,(ATX)
        call titleat
        jr c,.row
        ld b,a
        ld a,(DBTN)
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
.same:  ld a,(DBTN)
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
        ld a,(ATY+1)
        or a
        jp nz,menuclose
        ld a,(ATY)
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
        cp A_PROG
        jp z,progpick
        cp A_OPEN
        jp z,openfiles
        cp A_CLOSE
        jp z,k_close
        cp A_HIDE
        jp z,k_hide
        cp A_THEME
        jp z,nexttheme
        cp A_BOARD
        jp z,boardask
        sub A_WIN
        ret c
        jp k_open