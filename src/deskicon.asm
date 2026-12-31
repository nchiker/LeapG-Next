; The desktop's icons (docs/DESKTOP.md): Card, Programs, Trash down the right side, under every window. In the SYS overlay:
; deskdraw calls x_deskicons for each piece of desk it paints, so damage repaints them like the pattern. Also a file
; dragged to the Trash (K_DRAG). Chip commands only for drawing; the art is put in picture 1 once, at the start.

DESKX   equ 424                 ; the column: x, width (pixels, even)
DESKW   equ 80
DESKY0  equ 14                  ; the first cell's top, the step, its height (y units)
DSTEP   equ 38
DCELLH  equ 34
DN      equ 3                   ; 1 Card, 2 Programs, 3 Trash (as DSEL counts)
TRASH   equ 3

DSEL    equ $F0E8               ; the chosen icon, 0 none
DLIT    equ $F0E9               ; the pointer, dragging, is over the Trash
DLAST   equ $F0EA               ; the last press on an icon, and its frame: a double click
DLAT    equ $F0EB               ; word
DSRC    equ $F0ED               ; the window + 1 the dragged file is from
DI      equ $F0EE               ; the icon being drawn (0 up)
DON     equ $F0EF               ; it is highlighted
        ASSERT SHFRAME+8 <= DSEL && DON < $F100

GHOST   equ SPR+17*8            ; the dragged file's sprite record (the last program sprite: under the pointer)
GSHAPE  equ 34                  ; its shape, after the pointer's two
; picture 1, lines 272-303 (the icons of G_ICON are at x 0-159): the 48 x 48 art in two parts, the top 32 lines at
; x 160 + 48 i, the other 16 at x 304 + 48 i
ARTTOP  equ 160
ARTBOT  equ 304

; ---- the art to video memory, once -----------------------------------------------------------------------------------
deskinit:
        call vopen
        ld hl,deskart
        ld c,ARTTOP/2           ; byte in the line
        ld b,DN
.i:     push bc
        ld b,32
        call artrows
        ld a,c
        add a,(ARTBOT-ARTTOP)/2
        ld c,a
        ld b,16
        call artrows
        pop bc
        ld a,c
        add a,24
        ld c,a
        djnz .i
        jp vclose
; HL = pixels, 24 bytes a line, B lines to line ICONY on at byte C. HL = after them; keeps C.
artrows:ld de,ICONY
.r:     push bc
        push de
        push hl
        ld h,d
        ld l,e
        add hl,hl
        add hl,hl
        add hl,hl               ; H = line / 32
        ld a,$48
        out (SELECT),a
        ld a,h
        add a,PICC
        out (DATA),a
        ld a,e
        and 31
        or $80
        ld d,a
        ld e,c
        pop hl
        ld bc,24
        ldir
        pop de
        inc de
        pop bc
        djnz .r
        ret

; ---- drawing -----------------------------------------------------------------------------------------------------------
; the icons where the clip is (deskdraw, after the pattern)
deskicons:
        ld hl,(CX1)
        ld de,DESKX+1
        or a
        sbc hl,de
        ret c
        xor a
.i:     ld (DI),a
        call cell
        ld a,(DI)
        inc a
        cp DN
        jr c,.i
        ret

; A = icon 0 up: A = its cell's top (y units)
celly:  ld b,a
        ld a,DESKY0
        inc b
        jr .t
.a:     add a,DSTEP
.t:     djnz .a
        ret

; A = DI: its cell
cell:   inc a
        ld b,a
        ld a,(DSEL)
        cp b
        ld c,1
        jr z,.on
        ld c,0
        ld a,b
        cp TRASH
        jr nz,.on
        ld a,(DRAG)
        cp 5
        jr nz,.on
        ld a,(DLIT)
        ld c,a
.on:    ld a,c
        ld (DON),a
        or a
        jr z,.art
        ld a,6                  ; chosen: pale blue behind, framed
        call G_SETCOL
        call .box
        call G_FILL
        ld a,5
        call G_SETCOL
        call .box
        call G_FRAME
.art:   ld a,(DI)               ; SX for the top part: ARTTOP + 48 i
        add a,a
        add a,a
        add a,a
        add a,a                 ; 16 i
        ld e,a
        add a,a                 ; 32 i
        add a,e                 ; 48 i
        ld e,a
        ld d,0
        ld hl,ARTTOP
        add hl,de
        ld (SX),hl
        push de
        ld a,(DI)
        call celly
        inc a
        ld l,a
        ld h,0
        add hl,hl               ; screen lines
        push hl
        ld bc,32
        call .copy
        pop hl
        ld de,32
        add hl,de
        pop de
        push hl
        ld hl,ARTBOT
        add hl,de
        ld (SX),hl
        pop hl
        ld bc,16
        call .copy
        jr .label
; HL = the screen line, BC = lines, SX set: a see-through copy
.copy:  ld (RY),hl
        ld (RH),bc
        ld hl,ICONY
        ld (SY),hl
        ld hl,DESKX+(DESKW-48)/2
        ld (RX),hl
        ld hl,48
        ld (RW),hl
        ld a,1
        ld e,$81
        call tail
        ld a,6
        ld (CMDB),a
        jp blit
.label: ld a,(DI)
        add a,a
        ld e,a
        ld d,0
        ld hl,dnames
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,(de)
        ld (GA+6),a
        inc de
        ld (GA+4),de
        call G_TEXTW            ; HL = its width
        push hl
        ex de,hl
        ld hl,DESKW
        or a
        sbc hl,de
        srl h
        rr l
        res 0,l
        ld de,DESKX
        add hl,de               ; HL = the words' x
        ld (TLEFT),hl
        pop de                  ; DE = their width
        ld a,(DON)
        or a
        jr nz,.text
        push de
        ld a,15                 ; on the pattern: a white label
        call G_SETCOL
        pop de
        ld hl,8
        add hl,de
        ld bc,(GA+4)
        push bc
        ld a,(GA+6)
        push af
        ld (GA+4),hl
        ld hl,(TLEFT)
        ld de,-4
        add hl,de
        ld (GA),hl
        call .ly
        ld hl,8
        ld (GA+6),hl
        call G_FILL
        pop af
        ld (GA+6),a
        pop bc
        ld (GA+4),bc
.text:  ld a,(DON)
        add a,a                 ; pair 0 black on white, or 2 blue on pale blue
        call G_SETPAIR
        ld hl,(TLEFT)
        ld (GA),hl
        call .ly
        jp G_TEXT
; GA+2 = the label's y
.ly:    ld a,(DI)
        call celly
        add a,25
        ld l,a
        ld h,0
        ld (GA+2),hl
        ret
.box:   ld hl,DESKX
        ld (GA),hl
        ld a,(DI)
        call celly
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,DESKW
        ld (GA+4),hl
        ld hl,DCELLH
        ld (GA+6),hl
        ret

dnames: dw n_card, n_progs, n_trash
n_card: db 4,"Card"
n_progs:db 8,"Programs"
n_trash:db 5,"Trash"

; ---- the pointer ---------------------------------------------------------------------------------------------------------
; HL = x, C = y (units): A = the icon there (1 up), 0 none
iconat: ld de,DESKX
        or a
        sbc hl,de
        jr c,.no
        ld de,DESKW
        sbc hl,de
        jr nc,.no
        ld e,0
.i:     ld a,e
        call celly
        ld d,a
        ld a,c
        sub d
        jr c,.no
        inc e
        cp DCELLH
        jr c,.yes
        ld a,e
        cp DN
        jr c,.i
.no:    xor a
        ret
.yes:   ld a,e
        ret

; A = icon 1 up (0 none): its cell is painted again
damcell:or a
        ret z
        dec a
        call celly
        ld b,a
        add a,DCELLH
        ld c,a
        ld hl,DESKX
        ld de,DESKX+DESKW
        jp damage

; A = the icon to be chosen, 0 none
select: ld hl,DSEL
        cp (hl)
        ret z
        ld b,(hl)
        ld (hl),a
        push bc
        call damcell
        pop bc
        ld a,b
        jp damcell

; a press inside a window: nothing on the desk stays chosen. Keeps BC.
deskoff:push bc
        xor a
        ld (DLAST),a
        call select
        pop bc
        ret

; a press on the desk (no window there), C = y (units): an icon is chosen, a second press on it opens it
deskpress:
        ld hl,(CX)
        call iconat
        or a
        jr nz,.on
        ld (DLAST),a
        jp select
.on:    ld e,a
        ld a,(DLAST)
        cp e
        jr nz,.first
        ld hl,(FRAMES)
        ld bc,(DLAT)
        or a
        sbc hl,bc
        ld bc,30                ; half a second
        or a
        sbc hl,bc
        jr nc,.first
        xor a
        ld (DLAST),a
        push de
        ld a,e
        call select
        pop de
        ld a,e
        dec a
        jr z,.card
        dec a
        jp z,openfiles
        ld hl,m_trash
        jp msgshow
.first: ld a,e
        ld (DLAST),a
        ld hl,(FRAMES)
        ld (DLAT),hl
        jp select
; Files: opened as K_RUN does, at once, so that a failure can be said in the desktop's words
.card:  ld hl,n_files
        call K_RUN
        call pending
        ret nc
        ld hl,(MSG)
        ld de,m_read+1
        or a
        sbc hl,de
        ret nz                  ; (no memory, no window: its own line stays)
        ld hl,m_nofiles
        jp msgshow
n_files:db "FILES",0

; ---- a file dragged ----------------------------------------------------------------------------------------------------
; API 21. HL = 256 bytes, 16 x 16, a byte a pixel, colour 1 see-through: the picture that follows the pointer. For the
; front window's program while the button that went down inside its window is still held. Let go over the Trash, the
; program gets KEY_TRASH; anywhere else, nothing. Carry = refused.
K_DRAG: ld a,(DRAG)
        ld b,a
        ld a,(DLG)
        or b
        ld b,a
        ld a,(MENU)
        or b
        jr nz,.no
        ld a,(BTN)
        or a
        jr z,.no
        ld a,(PWHO)
        inc a
        ld c,a
        ld a,(PDRAG)
        cp c
        jr nz,.no
        ld a,(ZLIST)
        inc a
        cp c
        jr nz,.no
        ld a,c
        ld (DSRC),a
        ld de,VBUF              ; (the shape may lie in slot 4, where video memory is about to be)
        ld bc,256
        ldir
        call vopen
        REG $48,49
        ld hl,VBUF
        ld de,$8000+(GSHAPE-32)*256
        ld bc,256
        ldir
        call vclose
        xor a
        ld (DLIT),a
        ld (DLAST),a
        call select
        ld hl,GHOST+4
        ld (hl),GSHAPE
        inc hl
        ld (hl),0               ; not shown until its place is written (the interrupt may copy the records)
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        ld a,5
        ld (DRAG),a
        ld hl,(PX)
        ld (ATX),hl
        ld hl,(PY)
        ld (ATY),hl
        call ghost
        ld a,1
        ld (GHOST+5),a
        ld (SDIRTY),a
        or a
        ret
.no:    scf
        ret

; the sprite beside the pointer at ATX, ATY
ghost:  ld hl,(ATX)
        ld de,8
        add hl,de
        ld (GHOST),hl
        ld hl,(ATY)
        ld de,6
        add hl,de
        ld (GHOST+2),hl
        ld a,1
        ld (SDIRTY),a
        ret

; a turn with a file held (dragstep): DBTN, ATX, ATY are set
dragfile:
        ld a,(GHOST+5)          ; the sprites were hidden: windows changed under the drag, which is given up
        or a
        jp z,dragend
        ld a,(ZLIST)
        inc a
        ld hl,DSRC
        cp (hl)
        jp nz,dragend
        call overtrash
        ld b,a
        ld a,(DBTN)
        or a
        jr z,.drop
        ld a,b
        call lit
        jp ghost
.drop:  push bc
        call dragend
        pop bc
        ld a,b
        or a
        ret z
        ld c,api.KEY_TRASH
        jp tokey

; A = 1: the pointer (ATX, ATY) is on the Trash, with no window over that point
overtrash:
        ld hl,(ATY)
        srl h
        rr l
        ld c,l
        ld hl,(ATX)
        call iconat
        cp TRASH
        jr nz,.no
        ld a,(ZCNT)
        or a
        jr z,.yes
        ld b,a
        ld de,ZLIST
.w:     ld a,(de)
        inc de
        call winrec
        ld hl,(ATX)
        push de
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        or a
        sbc hl,de
        jr c,.n
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        sbc hl,de
        jr nc,.n
        ld a,c
        sub (ix+WIN_Y)
        jr c,.n
        cp (ix+WIN_H)
        jr nc,.n
        pop de
.no:    xor a
        ret
.n:     pop de
        djnz .w
.yes:   ld a,1
        ret

; A = 0 or 1: the Trash lit or not
lit:    ld hl,DLIT
        cp (hl)
        ret z
        ld (hl),a
        ld a,TRASH
        jp damcell

; the drag is over: no sprite, the Trash as it is
dragend:xor a
        ld (GHOST+5),a
        inc a
        ld (SDIRTY),a
        xor a
        call lit
        xor a
        ld (DRAG),a
        ret

; a key while a file is held (keys): a new one gives the drag up, and does no more. B = the key as it was, C = as it is
dragkey:ld a,c
        cp b
        ret z
        ld a,1
        ld (SWALLOW),a
        jr dragend

deskart:INCBIN "build/icons/desk.bin"
