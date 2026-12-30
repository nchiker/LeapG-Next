; Dialog boxes (API 11, docs/API11.md): one modal box drawn by the kernel, centred, double framed. Two kinds: a box made
; from a block in the program's memory (text, up to 3 buttons, check boxes and radio buttons, a text field), and the file
; box (Open / Save As: src/filedlg.asm in a box of its own). A call only asks: the box opens when the program has returned
; and its windows are painted. While it is up no program runs and nothing under it is repainted. The answer is key 5,
; then K_DLGSEL. The block (docs/PROGRAMS.md):
;       dw width                            ; 160-496 pixels
;       db lines (0-4; +128 a caution mark) : dw line, ...
;       db buttons (1-3), default, cancel (255 none) : dw label, ...          ; left to right
;       db items (0-4) : (db group, value : dw label), ...    ; group 0 a check box, else radio buttons of that group
;       db fmax (0 none, else the field's most letters) [: dw buffer]         ; buffer: fmax + 1 bytes, zero ended
; Values and the buffer are changed in place. All strings end with a zero.

DLG     equ $E520               ; 0 none; asked for: 1 a box, 2 a file box; up: 3 a box, 4 a file box
DWHO    equ $E521               ; the program's window
DBLK    equ $E522               ; word
DANS    equ $E524
DARMED  equ $E525               ; the button has been up long enough: clicks count
DARMAT  equ $E526               ; word: the frame it will have been
DHOT    equ $E528               ; 0 none, else the button held + 1; 255 the file box's bottom line
DHOTIN  equ $E529               ; the pointer is still on it
DBX     equ $E52A               ; word: the box
DBY     equ $E52C
DBH     equ $E52D
DBW     equ $E52E               ; word
DFY     equ $E530               ; the field's, the items' and the buttons' tops, in the box
DIY     equ $E531
DBTY    equ $E532
DTX     equ $E533               ; the text's left, in the box
DI_     equ $E534               ; a counter
ORGX    equ $E536               ; word: what the drawing below is measured from
ORGY    equ $E538
BX      equ $E539               ; word: the button being drawn, and its width
BW      equ $E53B               ; word
BY      equ $E53D
BFL     equ $E53E               ; bit 0 default, bit 1 pressed
BLAB    equ $E53F               ; word
DXS     equ $E541               ; 3 words: the buttons' left
DWS     equ $E547               ; 3 words: and widths
FBMODE  equ $E54D               ; the file box asked for: mode, extension, name, the text's own name
FBEXT   equ $E54E               ; word
FBNAME  equ $E550               ; word
FBOWN   equ $E552               ; word
DBRK    equ $E554               ; word: FRAMES when BREAK was first seen held, 0 not held
DBWAIT  equ $E556               ; not 0: this hold of BREAK has stopped a program; nothing more until it is let go
DREC    equ $E560               ; the file box's window record (16)
        ASSERT LUT+4 <= DLG && FBOWN+2 <= DBRK && DBRK+2 <= DBWAIT && DBWAIT+1 <= DREC && DREC+16 <= ZOOMT

DARM    equ 30                  ; frames the button must be up before the box takes a click
KEY_DLG equ api.KEY_DIALOG
FBOXW     equ 440                 ; the file box
FBOXH     equ 145
FBOXY     equ 8+(184-FBOXH)/2
FBOXX     equ (512-FBOXW)/2

; ---- the calls ------------------------------------------------------------------------------------------------------
; HL = the block. Carry = one is already asked for or up.
K_DIALOG:
        ld a,(DLG)
        or a
        scf
        ret nz
        ld (DBLK),hl
        inc a
.set:   ld (DLG),a
        ld a,(PWHO)
        ld (DWHO),a
        or a
        ret
; A = 0 Open, 1 Save As; HL = the extension; DE = the name offered; BC = the text's own name, which Save writes over
; without asking (0 = none)
K_FILEBOX:
        push af                 ; a refused call changes nothing of the box asked for, and DLG is not written to find out
        ld a,(DLG)              ; (BREAK's interrupt may come at any point)
        or a
        jr z,.free
        pop af
        scf
        ret
.free:  pop af
        ld (FBMODE),a
        ld (FBEXT),hl
        ld (FBNAME),de
        ld (FBOWN),bc
        ld a,2
        jr K_DIALOG.set
K_DLGSEL:
        ld a,(DANS)
        ret

; ---- opening --------------------------------------------------------------------------------------------------------
; from the main loop, everything painted
dlgopen:
        ld a,(DLG)
        or a
        ret z
        cp 3
        ret nc
        ld a,(DWHO)
        call winrec
        ld a,(ix+WIN_OPEN)
        or a
        jr nz,.go
        ld (DLG),a
        ret
.go:    call msgclear
        call flush
        call sprites_off
        call G_NOCLIP
        xor a
        ld (CLICK),a
        ld (DRAG),a
        ld (PDRAG),a
        ld (DHOT),a
        ld (DHOTIN),a
        ld (DARMED),a
        call disarm
        ld a,(DWHO)
        call mapprog
        ld a,(DLG)
        cp 2
        jr z,.file
        call layout
        ld a,3
        ld (DLG),a
        jp boxdraw
.file:  ld hl,DREC
        ld de,DREC+1
        ld bc,15
        ld (hl),0
        ldir
        ld ix,DREC
        ld (ix+WIN_X),FBOXX+6
        ld (ix+WIN_Y),FBOXY-8
        ld (ix+WIN_H),FBOXH+2
        ld (ix+WIN_W),(FBOXW-12)&255
        ld (ix+WIN_W+1),(FBOXW-12)/256
        ld (ix+WIN_OPEN),1
        ld hl,FBOXX
        ld (DBX),hl
        ld hl,FBOXW
        ld (DBW),hl
        ld a,FBOXY
        ld (DBY),a
        ld a,FBOXH
        ld (DBH),a
        ld hl,(FBEXT)
        ld de,(FBNAME)
        ld a,(FBMODE)
        call fd_open
        ld hl,(FBOWN)           ; only the text's own file is written over without a question
        ld de,FD_OLD
        ld b,12
        ld a,h
        or l
        jr z,.none
.c:     ld a,(hl)
        or a
        jr z,.none
        ld (de),a
        inc hl
        inc de
        djnz .c
.none:  xor a
        ld (de),a
        ld (DCNT),a
        ld a,4
        ld (DLG),a
        jp boxdraw

disarm: xor a
        ld (DARMED),a
        ld (DHOT),a             ; and a button held does not count
        ld hl,(FRAMES)
        ld de,DARM
        add hl,de
        ld (DARMAT),hl
        ret

; a turn of the main loop with a box up: the file list may want painting again
dlgflush:
        ld a,(DCNT)
        or a
        ret z
        xor a
        ld (DCNT),a
        ld a,(DLG)
        cp 4
        ret nz
        ld a,(DWHO)
        call mapprog
        jp filedraw

; all of the box again, for K_PAINTALL (the tests' reference)
dlgredraw:
        ld a,(DLG)
        cp 3
        ret c
        ld a,(DWHO)
        call mapprog
        call G_NOCLIP
        jp boxdraw

; ---- the block ------------------------------------------------------------------------------------------------------
; A = the lines' byte, HL at the first line
blines: ld hl,(DBLK)
        inc hl
        inc hl
        ld a,(hl)
        inc hl
        ret
; HL at the buttons' count
bbtns:  call blines
        and 7
        add a,a
        jr addhl
; HL at the items' count
bitems: call bbtns
        ld a,(hl)
        add a,a
        add a,3
        jr addhl
; HL at the field's size
bfield: call bitems
        ld a,(hl)
        add a,a
        add a,a
        inc a
addhl:  add a,l
        ld l,a
        ret nc
        inc h
        ret
; A = an item: HL = it
bitem:  push af
        call bitems
        inc hl
        pop af
        add a,a
        add a,a
        jr addhl
; HL = the A-th word from HL
bword:  add a,a
        call addhl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret

; where everything goes
layout: ld hl,(DBLK)
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld de,160
        call umax
        ld de,496
        call umin
        res 0,l
        ld (DBW),hl
        ex de,hl
        ld hl,512
        or a
        sbc hl,de
        srl h
        rr l
        res 0,l
        ld (DBX),hl
        call blines
        ld c,24
        bit 7,a
        jr z,.ni
        ld c,60
.ni:    and 7
        ld b,a                  ; 10 units a line, from 8
        add a,a
        add a,a
        add a,b
        add a,a
        add a,8
        ld b,a
        ld a,c
        ld (DTX),a
        cp 24
        jr z,.f
        ld a,b
        cp 25
        jr nc,.f
        ld b,25                 ; under the mark
.f:     push bc
        call bfield
        pop bc
        ld a,(hl)
        or a
        jr z,.items
        ld a,b
        add a,2
        ld (DFY),a
        add a,13
        ld b,a
.items: push bc
        call bitems
        pop bc
        ld a,(hl)
        or a
        jr z,.btns
        ld c,a
        ld a,b
        add a,2
        ld (DIY),a
        ld b,a
        ld a,c
        add a,a
        add a,a
        add a,c
        add a,a
        add a,b
        ld b,a
.btns:  ld a,b
        add a,5
        ld (DBTY),a
        add a,11+7
        ld (DBH),a
        ld c,a
        ld a,184
        sub c
        srl a
        add a,8
        ld (DBY),a
        call bbtns              ; the buttons, from the right
        ld a,(hl)
        ld (DI_),a
        ld hl,(DBW)
        ld de,-16
        add hl,de
        push hl                 ; the right edge of the next
.b:     ld a,(DI_)
        dec a
        ld (DI_),a
        call blabel
        ex de,hl
        call dwidth
        ld de,24
        add hl,de
        ld de,64
        call umax
        set 0,l
        inc hl
        ex de,hl                ; DE = its width
        ld a,(DI_)
        add a,a
        ld c,a
        ld b,0
        ld hl,DWS
        add hl,bc
        ld (hl),e
        inc hl
        ld (hl),d
        pop hl
        or a
        sbc hl,de
        ex de,hl
        ld hl,DXS
        add hl,bc
        ld (hl),e
        inc hl
        ld (hl),d
        ld hl,-16
        add hl,de
        push hl
        ld a,(DI_)
        or a
        jr nz,.b
        pop hl
        ret
; A = a button: HL = its label
blabel: push af
        call bbtns
        inc hl
        inc hl
        inc hl
        pop af
        jp bword

; ---- drawing, from ORGX, ORGY ---------------------------------------------------------------------------------------
; C = colour, HL = x, DE = width, A = y, B = height (units)
dfill:  push af
        push bc
        push de
        push hl
        ld a,c
        call G_SETCOL
        pop hl
        pop de
        pop bc
        pop af
        call drect
        jp G_FILL
dframe: push af
        push bc
        push de
        push hl
        ld a,c
        call G_SETCOL
        pop hl
        pop de
        pop bc
        pop af
        call drect
        jp G_FRAME
drect:  ld (GA+4),de
        ld de,(ORGX)
        add hl,de
        ld (GA),hl
        ld hl,ORGY
        add a,(hl)
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld l,b
        ld (GA+6),hl
        ret
; DE = a string: A = its length (GA's text set up)
dstr:   ld (GA+4),de
        ld b,0
.l:     ld a,(de)
        or a
        jr z,.e
        inc de
        inc b
        jr nz,.l
        dec b
.e:     ld a,b
        ld (GA+6),a
        ret
; DE = a string: HL = its width
dwidth: call dstr
        or a
        ld hl,0
        ret z
        jp G_TEXTW
; DE = a string, HL = x, A = y: written in the pair set
dtext:  push de
        ld de,(ORGX)
        add hl,de
        ld (GA),hl
        ld hl,ORGY
        add a,(hl)
        ld l,a
        ld h,0
        ld (GA+2),hl
        pop de
        call dstr
        or a
        ret z
        jp G_TEXT
; white at the four corners of the box HL = x, DE = width, A = y, B = height: rounded
corners:ld (BLAB),hl
        ld c,a
        ex de,hl
        dec hl
        dec hl
        add hl,de               ; HL = the right pair's x
        ex de,hl
        call .two
        ld a,b
        dec a
        add a,c
        ld c,a
.two:   push bc
        push de
        ld hl,(BLAB)
        ld a,c
        call .one
        pop de
        pop bc
        push bc
        push de
        ex de,hl
        ld a,c
        call .one
        pop de
        pop bc
        ret
.one:   ld de,2
        ld bc,$010F
        jp dfill

; a button: BX, BY, BW, BLAB..., BFL (and ORGX, ORGY)
button: ld de,(BLAB)
        push de
        ld a,(BFL)
        rra
        jr nc,.face
        ld hl,(BX)              ; the default: a heavy border round it
        ld de,-6
        add hl,de
        push hl
        ld hl,(BW)
        ld de,12
        add hl,de
        ex de,hl
        pop hl
        ld a,(BY)
        sub 2
        ld bc,$0F00
        push hl
        push de
        push af
        call dfill
        pop af
        pop de
        pop hl
        ld b,15
        call corners
        ld hl,(BX)
        ld de,-4
        add hl,de
        push hl
        ld hl,(BW)
        ld de,8
        add hl,de
        ex de,hl
        pop hl
        ld a,(BY)
        dec a
        ld bc,$0D0F
        call dfill
.face:  ld a,(BFL)
        and 2
        ld c,15
        jr z,.c
        ld c,6
.c:     call .rect
        call dfill
        ld c,0
        call .rect
        call dframe
        call .rect
        call corners
        ld a,(BFL)
        and 2                   ; pair 0, or 2 while it is held
        call G_SETPAIR
        pop de
        push de
        call dwidth
        ex de,hl
        ld hl,(BW)
        or a
        sbc hl,de
        sra h
        rr l
        ld de,(BX)
        add hl,de
        pop de
        ld a,(BY)
        add a,2
        jp dtext
.rect:  ld hl,(BX)
        ld de,(BW)
        ld a,(BY)
        ld b,11
        ret

; A = a button of the box
btndraw:ld (DI_),a
        add a,a
        ld c,a
        ld b,0
        ld hl,DXS
        add hl,bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (BX),de
        ld hl,DWS
        add hl,bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (BW),de
        ld a,(DI_)
        call blabel
        ld (BLAB),hl
        ld a,(DBTY)
        ld (BY),a
        call bbtns
        inc hl
        ld a,(DI_)
        cp (hl)
        ld c,0
        jr nz,.nd
        inc c
.nd:    inc a
        ld hl,DHOT
        cp (hl)
        jr nz,.np
        ld a,(DHOTIN)
        or a
        jr z,.np
        set 1,c
.np:    ld a,c
        ld (BFL),a
        ; (the label's address is in BLAB, which button uses first)
        call boxorg
        jp button
boxorg: ld hl,(DBX)
        ld (ORGX),hl
        ld a,(DBY)
        ld (ORGY),a
        ret

; A = an item: its mark and label
itemdraw:
        ld (DI_),a
        call boxorg
        ld a,(DI_)
        call bitem
        ld a,(hl)
        or a
        jr nz,.radio
        ld c,15                 ; a check box: black, white inside, a black heart when on
        call .row
        ld bc,$0600
        ld de,12
        call dfill
        call .row
        inc hl
        inc hl
        inc a
        ld de,8
        ld bc,$040F
        call dfill
        call .on
        jp z,.label
        call .row
        ld de,4
        add hl,de
        add a,2
        ld bc,$0200
        call dfill
        jr .label
.radio: call .row               ; a radio button: the chip's circle (command 14), two inside it and a middle when on
        ld de,13
        ld bc,$070F
        call dfill
        ld c,6
        call .circ
        call .on
        jr z,.label
        ld c,3
        call .circ
        ld c,2
        call .circ
        call .row
        ld de,4
        add hl,de
        ld de,5
        add a,2
        ld bc,$0200
        call dfill
        jr .label
.on:    ld a,(DI_)
        call bitem
        inc hl
        ld a,(hl)
        or a
        ret
; C = the radius: a black ring round the mark's middle. The chip takes the ink from window 0.
.circ:  push bc
        xor a
        call G_SETCOL
        REG $50,28              ; no OVER, no INVERSE (the last letter's stay otherwise)
        REG $51,0
        call .row
        ld de,(ORGX)
        add hl,de
        ld de,6
        add hl,de
        ld (PBX),hl
        ld hl,ORGY
        add a,(hl)
        ld l,a
        ld h,0
        add hl,hl
        add hl,de
        ld (PBY),hl
        pop hl
        ld h,0
        ld (PBW),hl
        xor a
        ld e,a
        call tail
        ld a,14
        jp send
.label: xor a
        call G_SETPAIR
        ld a,(DI_)
        call bitem
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        call .row
        ld bc,18
        add hl,bc
        dec a
        jp dtext
.row:   ld a,(DTX)              ; HL = x, A = the mark's top
        ld l,a
        ld h,0
        ld a,(DI_)
        ld b,a
        add a,a
        add a,a
        add a,b
        add a,a
        ld b,a
        ld a,(DIY)
        add a,b
        inc a
        ret

fielddraw:
        call boxorg
        ld c,15
        call .rect
        call dfill
        ld c,0
        call .rect
        call dframe
        xor a
        call G_SETPAIR
        call .rect
        ld bc,4
        add hl,bc
        add a,2
        call .buf
        push hl
        push de
        call dtext
        pop de
        call dwidth
        pop de
        add hl,de               ; the caret
        ld de,2
        ld a,(DFY)
        add a,2
        ld bc,$0800
        jp dfill
.rect:  ld a,(DTX)              ; HL = x, DE = width, A = y, B = height
        ld e,a
        ld d,0
        ld hl,(DBW)
        or a
        sbc hl,de
        ld de,-24
        add hl,de
        ex de,hl
        ld l,a
        ld h,0
        ld a,(DFY)
        ld b,12
        ret
.buf:   push af
        push hl
        call bfield
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        pop af
        ret

; the whole box
boxdraw:call boxorg
        ld c,0                  ; shadow, paper, the double frame
        ld hl,8
        ld de,(DBW)
        ld a,(DBH)
        ld b,a
        ld a,4
        call dfill
        ld c,15
        ld hl,0
        call .whole
        call dfill
        ld c,0
        ld hl,0
        call .whole
        call dframe
        ld c,0
        ld hl,4
        ld de,(DBW)
        ld a,e
        sub 8
        ld e,a
        jr nc,.a
        dec d
.a:     ld a,(DBH)
        sub 4
        ld b,a
        ld a,2
        call dfill
        ld c,15
        ld hl,6
        ld de,(DBW)
        ld a,e
        sub 12
        ld e,a
        jr nc,.b
        dec d
.b:     ld a,(DBH)
        sub 6
        ld b,a
        ld a,3
        call dfill
        ld a,(DLG)
        cp 4
        jp z,filedraw
        call blines
        bit 7,a
        call nz,caution
        xor a
        call G_SETPAIR
        xor a
.l:     ld (DI_),a
        call blines
        and 7
        ld c,a
        ld a,(DI_)
        cp c
        jr nc,.lines
        call bword
        ex de,hl
        ld a,(DTX)
        ld l,a
        ld h,0
        ld a,(DI_)
        ld b,a
        add a,a
        add a,a
        add a,b
        add a,a
        add a,8
        call dtext
        ld a,(DI_)
        inc a
        jr .l
.lines: call bfield
        ld a,(hl)
        or a
        call nz,fielddraw
        xor a
.i:     ld (DI_),a
        call bitems
        ld a,(DI_)
        cp (hl)
        jr nc,.items
        call itemdraw
        ld a,(DI_)
        inc a
        jr .i
.items: xor a
.k:     ld (DI_),a
        call bbtns
        ld a,(DI_)
        cp (hl)
        ret nc
        call btndraw
        ld a,(DI_)
        inc a
        jr .k
.whole: ld de,(DBW)
        ld a,(DBH)
        ld b,a
        xor a
        ret

; a warning triangle with its mark
caution:ld a,13
.t:     ld (DI_),a
        ld e,a
        ld d,0
        ld hl,30
        or a
        sbc hl,de
        inc e
        sla e
        ld c,0
        add a,8
        ld b,1
        call dfill
        ld a,(DI_)
        dec a
        jp p,.t
        ld c,15
        ld hl,29
        ld de,3
        ld a,12
        ld b,5
        call dfill
        ld c,15
        ld hl,29
        ld de,3
        ld a,18
        ld b,2
        jp dfill

; the file box's contents, inside its own window record
filedraw:
        ld ix,DREC
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld (CX0),hl
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        add hl,de
        ld (CX1),hl
        ld hl,2*(FBOXY-8+12)
        ld (CY0),hl
        ld hl,2*(FBOXY+FBOXH-4)
        ld (CY1),hl
        ld a,15
        call G_SETCOL
        ld hl,0
        ld (GA),hl
        ld (GA+2),hl
        ld hl,512
        ld (GA+4),hl
        ld hl,192
        ld (GA+6),hl
        call G_FILL
        ld ix,DREC
        call fd_draw
        jp G_NOCLIP

; ---- keys -----------------------------------------------------------------------------------------------------------
; A = a new key
dlgkeys:ld c,a
        ld a,(DWHO)
        push bc
        call mapprog
        pop bc
        ld a,(DLG)
        cp 3
        jp z,dlgbox
        ld a,c
; A = a key for the file list
filekey:ld c,a
        ld a,(FD_ON)
        ld b,a
        ld a,c
        push bc
        ld ix,DREC
        call fd_key
        pop bc
        or a
        jp nz,dlgclose
        ld a,(FD_ON)            ; it has just asked "Replace?": no click for a while
        cp 2
        ret nz
        cp b
        ret z
        jp disarm
dlgbox: ld a,c
        cp 13
        jr z,.default
        cp 160
        jr z,.cancel
        push bc
        call bfield
        pop bc
        ld a,(hl)
        or a
        jr nz,.field
        ld a,(DARMED)           ; letters wait as clicks do: a key typed as the box appears answers nothing
        or a
        ret z
        ld a,c                  ; a button's or an item's first letter
        cp "a"
        ret c
        cp "z"+1
        ret nc
        xor a
.b:     ld (DI_),a
        push bc
        call bbtns
        pop bc
        ld a,(DI_)
        cp (hl)
        jr nc,.items
        push bc
        call blabel
        pop bc
        ld a,(hl)
        or 32
        cp c
        ld a,(DI_)
        jp z,dlgclose
        inc a
        jr .b
.items: xor a
.i:     ld (DI_),a
        push bc
        call bitems
        pop bc
        ld a,(DI_)
        cp (hl)
        ret nc
        push bc
        call bitem
        pop bc
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,(de)
        or 32
        cp c
        ld a,(DI_)
        jp z,toggle
        inc a
        jr .i
.default:
        call bbtns
        inc hl
        ld a,(hl)
        jr dlgclose
.cancel:call bbtns
        inc hl
        inc hl
        ld a,(hl)
        cp 255
        ret z
        jr dlgclose
; HL at the field's size, A = it, C = the key
.field: ld b,a                  ; B = the most
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld h,d
        ld l,e
        ld d,0                  ; D = how many there are
.len:   ld a,(hl)
        or a
        jr z,.end
        inc hl
        inc d
        jr .len
.end:   ld a,c
        cp 12
        jr z,.del
        cp 176
        jr z,.del
        cp "a"+128              ; CAPS SHIFT and a letter: the capital
        jr c,.ch
        cp "z"+129
        ret nc
        sub 128+32
.ch:    cp 32
        ret c
        cp 127
        ret nc
        ld c,a
        ld a,d
        cp b
        ret nc
        ld (hl),c
        inc hl
        ld (hl),0
        jp fielddraw
.del:   ld a,d
        or a
        ret z
        dec hl
        ld (hl),0
        jp fielddraw

; A = the answer: the box goes, what it covered is damaged, and the program gets key 5
dlgclose:
        ld (DANS),a
        xor a
        ld (DLG),a
        ld (DHOT),a
        ld (CLICK),a
        ld (DRAG),a
        ld (PDRAG),a
        ld hl,(DBX)
        ld de,(DBW)
        add hl,de
        ld de,8
        add hl,de
        ex de,hl
        ld a,(DBY)
        ld b,a
        ld hl,DBH
        add a,(hl)
        add a,4
        ld c,a
        ld hl,(DBX)
        call damage
        ld a,(DWHO)
        call winrec
        ld a,(ix+WIN_OPEN)
        or a
        ret z
        ld a,(DWHO)
        push af
        call mapprog
        pop af
        call winrec
        ld a,KEY_DLG
        ld hl,$8006
        jp callprog

; A = an item: a check box turns over, a radio button takes its group's mark
toggle: ld (DI_),a
        call bitem
        ld a,(hl)
        or a
        jr nz,.radio
        inc hl
        ld a,(hl)
        or a
        ld a,0
        jr nz,.put
        inc a
.put:   ld (hl),a
        ld a,(DI_)
        jp itemdraw
.radio: ld c,a                  ; C = the group
        ld a,(DI_)
        ld (BFL),a              ; the chosen one
        xor a
.r:     ld (DI_),a
        push bc
        call bitems
        pop bc
        ld a,(DI_)
        cp (hl)
        ret nc
        push bc
        call bitem
        pop bc
        ld a,(hl)
        cp c
        jr nz,.n
        inc hl
        ld a,(DI_)
        ld b,(hl)
        ld (hl),0
        ld e,a
        ld a,(BFL)
        cp e
        jr nz,.z
        ld (hl),1
.z:     ld a,(hl)
        cp b
        jr z,.n
        push bc
        ld a,(DI_)
        call itemdraw
        pop bc
.n:     ld a,(DI_)
        inc a
        jr .r

; ---- the pointer ----------------------------------------------------------------------------------------------------
dlgstep:ld a,(DARMED)
        or a
        jr nz,.armed
        ld hl,CLICK             ; not yet: a press, or the button still down, starts the wait again
        ld a,(BTN)
        or (hl)
        jr z,.wait
        ld (hl),0
        jp disarm
.wait:  ld hl,(FRAMES)
        ld de,(DARMAT)
        or a
        sbc hl,de
        ret m
        ld a,1
        ld (DARMED),a
        ret
.armed: ld a,(DWHO)
        call mapprog
        ld a,(DHOT)
        or a
        jp nz,.held
        ld a,(CLICK)
        or a
        ret z
        xor a
        ld (CLICK),a
        ld a,(DLG)
        cp 4
        jr z,.file
        ld hl,(CX)
        ld de,(CY)
        call btnat
        jr c,.item
        inc a
        ld (DHOT),a
        ld a,1
        ld (DHOTIN),a
        ld a,(DHOT)
        dec a
        jp btndraw
.item:  ld hl,(CX)              ; a row of the items
        ld de,(CY)
        call boxrel
        ret c
        push af
        ld a,(DTX)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        pop bc                  ; B = y in the box
        ret c
        ld de,220
        sbc hl,de
        ret nc
        ld a,(DIY)
        ld c,a
        ld a,b
        sub c
        ret c
        ld c,-1
.d:     inc c
        sub 10
        jr nc,.d
        push bc
        call bitems
        pop bc
        ld a,c
        cp (hl)
        ret nc
        jp toggle
.file:  ld hl,(CX)
        ld de,(CY)
        call boxrel
        ret c
        cp FBOXH-19               ; a button of the bottom line acts when let go on it
        jr c,.list
        call fbtn
        ld (DHOT),a
        ret
.list:  ld hl,(CX)
        ld de,(CY)
        jp fileclick
.held:  call heldat
        ld a,(DLG)
        cp 4
        jr z,.fheld
        ld hl,(ATX)
        ld de,(ATY)
        call btnat
        ld b,0
        jr c,.out
        inc a
        ld hl,DHOT
        cp (hl)
        jr nz,.out
        inc b
.out:   ld hl,DHOTIN
        ld a,(hl)
        cp b
        jr z,.same
        ld (hl),b
        ld a,(DHOT)
        dec a
        call btndraw
.same:  ld a,(DBTN)
        or a
        ret nz
        ld a,(DHOT)
        ld c,a
        xor a
        ld (DHOT),a
        ld a,(DHOTIN)
        or a
        ret z
        ld a,c
        dec a
        jp dlgclose
.fheld: ld a,(DBTN)
        or a
        ret nz
        ld hl,(ATX)
        ld de,(ATY)
        call boxrel
        jr c,.fout
        cp FBOXH-19
        jr c,.fout
        call fbtn
        ld hl,DHOT
        cp (hl)
        ld (hl),0
        ret nz
        ld hl,(ATX)
        ld de,(ATY)
        jp fileclick
.fout:  xor a
        ld (DHOT),a
        ret
; HL = x in the box, on its bottom line: A = the button there, 0 none (the places are fd_click's, 6 in from the box)
fbtn:   ld a,h
        or a
        jr nz,.none
        ld a,l
        sub 14
        jr c,.none
        ld b,1
        cp 60
        jr c,.got
        sub 70
        jr c,.none
        inc b
        cp 62
        jr c,.got
        sub 66
        jr c,.none
        inc b
        cp 72
        jr nc,.none
.got:   ld a,b
        ret
.none:  xor a
        ret
; HL = x, DE = screen line: a click in the file list's window
fileclick:
        ld bc,FBOXX+6
        or a
        sbc hl,bc
        ret c
        ld (MOUSEX),hl
        ex de,hl
        srl h
        rr l
        ld a,l
        sub FBOXY-8
        ret c
        ld (MOUSEY),a
        ld a,2
        jp filekey

; BREAK held for 3 s with a box asked for or up, however often it is asked again: its program is stuck (the interrupt's
; way out does not see it: nothing of the program's is running). A hold that has already stopped a program is spent, and
; time with no box does not count: it would close a program that has done nothing.
dbreak: ld a,$FE
        in a,($FE)
        rra
        jr c,.up
        ld a,$7F
        in a,($FE)
        rra
        jr c,.up
        ld a,(DBWAIT)
        or a
        jr nz,.no
        ld a,(DLG)
        or a
        jr z,.no
        ld hl,(FRAMES)
        ld de,(DBRK)
        ld a,d
        or e
        jr nz,.held
        ld (DBRK),hl
        ret
.held:  sbc hl,de               ; (carry is clear)
        ld de,180
        sbc hl,de
        ret c
        ld a,(DWHO)
        ld (PWHO),a
        jp recover
.up:    xor a
        ld (DBWAIT),a
.no:    ld hl,0
        ld (DBRK),hl
        ret

; HL = x, DE = screen line: HL = x in the box, A = y in it (units); carry = outside
boxrel: srl d
        rr e
        ld bc,(DBX)
        or a
        sbc hl,bc
        ret c
        ld bc,(DBW)
        or a
        sbc hl,bc
        ccf
        ret c
        add hl,bc
        ld a,(DBY)
        ld b,a
        ld a,e
        sub b
        ret c
        ld b,a
        ld a,(DBH)
        dec a
        cp b
        ld a,b
        ret
; the same: A = the button there; carry = none
btnat:  call boxrel
        ret c
        ld c,a
        ld a,(DBTY)
        ld b,a
        ld a,c
        sub b
        ret c
        cp 11
        ccf
        ret c
        push hl
        call bbtns
        ld b,(hl)
        pop hl
        ld c,0
        ld ix,DXS
.b:     ld e,(ix+0)
        ld d,(ix+1)
        or a
        sbc hl,de
        jr c,.n
        ld e,(ix+6)
        ld d,(ix+7)
        or a
        sbc hl,de
        jr c,.got
        add hl,de
        ld e,(ix+0)
        ld d,(ix+1)
.n:     add hl,de
        inc ix
        inc ix
        inc c
        djnz .b
        scf
        ret
.got:   ld a,c
        or a
        ret
