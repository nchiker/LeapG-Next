; The banked program (BANKS.BIN, run from added RAM in slots 0-3). Phase 1: a screen drawn by the drawing layer, and on
; key 1 the text timing page (docs/DRAWING.md, docs/DESIGN.md 4).
        DEVICE NOSLOT64K
SELECT  equ $27
DATA    equ $2F

FRAMES  equ $E044
DONE    equ $E046
STR     equ $E600               ; a number being printed

        MACRO REG r, v
        ld bc,r*256+v
        call setreg
        ENDM
        MACRO RECT x, y, w, h
        call setga
        dw x, y, w, h
        ENDM
        MACRO FILL x, y, w, h, c
        ld a,c
        call G_SETCOL
        RECT x, y, w, h
        call G_FILL
        ENDM
        MACRO FILLN x, y, w, h, c
        ld a,c
        call G_SETCOL
        RECT x, y, w, h
        call G_FILLN
        ENDM
        MACRO FRAME x, y, w, h, c
        ld a,c
        call G_SETCOL
        RECT x, y, w, h
        call G_FRAME
        ENDM
        MACRO TEXT x, y, pair, str, strend
        ld a,pair
        call G_SETPAIR
        RECT x, y, str, strend-str
        call G_TEXT
        ENDM

        org $0000
        di
        ld sp,$FF00
        jp start
        ds $38-$,0
        jp isr
        ds $40-$,0
        jp start
isr:    push af
        push hl
        ld hl,(FRAMES)
        inc hl
        ld (FRAMES),hl
        pop hl
        pop af
        ei
        reti

start:  di
        ld sp,$FF00
        im 1
        xor a
        ld (DONE),a
        out ($FE),a
        call G_INIT
        call demo
        ld a,$A5
        ld (DONE),a
        ei
IDLE:   halt
        ld a,$F7                ; key 1: time the text
        in a,($FE)
        bit 0,a
        jr nz,.no1
        call bench
        jr IDLE
.no1:   ld a,$7F                ; SPACE: the screen again
        in a,($FE)
        rra
        jr c,IDLE
        call demo
        jr IDLE

setreg: ld a,b
        out (SELECT),a
        ld a,c
        out (DATA),a
        ret

; the eight bytes after the call into GA x, y, w, h
setga:  pop hl
        ld de,GA
        ld bc,8
        ldir
        jp (hl)

demo:   call G_NOCLIP
        RECT 0, 8, 512, 176
        call G_DESK
        FILL 0, 0, 512, 8, 4            ; menu bar
        FILLN 0, 15, 512, 1, 0
        TEXT 16, 0, 3, menus, menus_
        FILL 0, 184, 512, 8, 4          ; the strip under the desk
        FILL 72, 32, 384, 128, 0        ; the window: shadow, body, frame
        FILL 64, 28, 384, 128, 15
        FRAME 64, 28, 384, 128, 0
        FILL 65, 29, 382, 10, 6         ; title bar, its stripes
        ld a,5
        call G_SETCOL
        ld b,4
        ld hl,62
.stripe:push bc
        push hl
        ld (GA+2),hl
        ld hl,70
        ld (GA),hl
        ld hl,372
        ld (GA+4),hl
        ld hl,1
        ld (GA+6),hl
        call G_FILLN
        pop hl
        ld de,4
        add hl,de
        pop bc
        djnz .stripe
        FILL 214, 29, 84, 10, 6
        TEXT 228, 30, 2, title, title_
        FILLN 65, 77, 382, 1, 0
        ld b,0                          ; five icons with their names
.icon:  push bc
        ld a,b
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,de                       ; (8 b) x 9 = 72 apart
        ld de,88
        add hl,de
        ld (GA),hl
        ld hl,50
        ld (GA+2),hl
        ld a,b
        call G_ICON
        pop bc
        inc b
        ld a,b
        cp 5
        jr c,.icon
        TEXT 68, 70, 1, n0, n0_
        TEXT 146, 70, 0, n1, n1_
        TEXT 220, 70, 0, n2, n2_
        TEXT 302, 70, 0, n3, n3_
        TEXT 370, 70, 0, n4, n4_
        TEXT 80, 100, 0, l1, l1_
        TEXT 80, 112, 0, l2, l2_
        TEXT 81, 124, 0, l3, l3_
        ret

; A window of 18 lines of 60 characters, ten times each way: opaque; on paper just cleared (the clear included); and a
; strip 16 pixels wide of it, as dragging a window uncovers. Times are ms for one window.
bench:  call G_NOCLIP
        call white
        ld hl,G_TEXT
        ld (STR+26),hl
        xor a
        call timed
        ld (STR+16),hl
        ld hl,G_TEXTC
        ld (STR+26),hl
        ld a,1                  ; each window is cleared first
        call timed
        ld (STR+18),hl
        ld hl,G_TEXT
        ld (STR+26),hl
        RECT 240, 0, 16, 192
        call G_SETCLIP
        xor a
        call timed
        ld (STR+20),hl
        call G_NOCLIP
        call white
        ld hl,G_TEXTC
        ld (STR+26),hl
        call page
        FILL 40, 156, 432, 34, 4
        FRAME 40, 156, 432, 34, 0
        TEXT 56, 160, 3, r1, r1_
        ld hl,(STR+16)
        call number
        ld a,8                          ; the speed in effect: 0-3 = 1x, 2x, 4x, 8x
        out (SELECT),a
        in a,(DATA)
        and 3
        ld b,a
        ld a,'1'
        inc b
        jr .sp2
.sp:    add a,a                         ; '1' -> '2' -> '4' -> '8' as digits
        sub '0'
.sp2:   djnz .sp
        ld (STR+9),a
        ld hl,speed
        ld de,STR
        ld bc,9
        ldir
        ld a,'x'
        ld (STR+10),a
        ld hl,(PEN)
        ld (GA),hl
        ld hl,STR
        ld (GA+4),hl
        ld a,11
        ld (GA+6),a
        call G_TEXT
        TEXT 56, 169, 3, r2, r2_
        ld hl,(STR+18)
        call number
        TEXT 56, 178, 3, r3, r3_
        ld hl,(STR+20)
        call number
        ret

white:  ld a,15
        call G_SETCOL
        RECT 0, 0, 512, 156
        jp G_FILL

; A = 1: clear before each window. HL = ms for one (ten are timed; 60 frames a second: ms = frames x 5 / 3)
timed:  ld (STR+22),a
        call G_SYNC
        halt
        ld hl,0
        ld (FRAMES),hl
        ld b,10
.p:     push bc
        ld a,(STR+22)
        or a
        call nz,white
        call page
        pop bc
        djnz .p
        call G_SYNC
        ld hl,(FRAMES)
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de               ; x 5
        ld de,3
        ld bc,-1
.d:     inc bc
        or a
        sbc hl,de
        jr nc,.d
        ld h,b
        ld l,c
        ret

; the window of text, by the routine in STR+26
page:   xor a
        call G_SETPAIR
        ld hl,16
        ld (GA),hl
        ld hl,6
        ld (GA+2),hl
        ld hl,sample
        ld (GA+4),hl
        ld hl,sample_-sample
        ld (GA+6),hl
        ld b,18
.l:     push bc
        ld hl,.back
        push hl
        ld hl,(STR+26)
        jp (hl)
.back:  ld hl,(GA+2)
        ld de,8
        add hl,de
        ld (GA+2),hl
        pop bc
        djnz .l
        ret

; HL printed after the last text, in pair 3
number: ld (GA),hl              ; keep the value while x is read
        ld de,(PEN)
        ld hl,(GA)
        ld (GA),de
        ld ix,STR
        ld de,-1000
        call .digit
        ld de,-100
        call .digit
        ld de,-10
        call .digit
        ld de,-1
        call .digit
        ld (ix+0),' '
        ld (ix+1),'m'
        ld (ix+2),'s'
        ld hl,STR
        ld (GA+4),hl
        ld a,7
        ld (GA+6),a
        jp G_TEXT
.digit: ld a,'0'-1
.d:     inc a
        add hl,de
        jr c,.d
        or a
        sbc hl,de
        ld (ix+0),a
        inc ix
        ret

        MACRO STRING name, text
name:   db text
name_:
        ENDM
menus:  db "Leap    File    Edit    View"
menus_:
title:  db "Leap Desktop"
title_:
n0:     db "Calculator"
n0_:
n1:     db "Key Caps"
n1_:
n2:     db "Notepad"
n2_:
n3:     db "Paint"
n3_:
n4:     db "Puzzle"
n4_:
l1:     db "Drawn by the desktop's own drawing calls."
l1_:
l2:     db "Press 1 to time text. SPACE draws this again."
l2_:
l3:     db "Sphinx of black quartz, judge my vow. (odd x)"
l3_:
r1:     db "One window of text, painted:  "
r1_:
speed:  db "   speed "
r2:     db "On paper just cleared, with the clear:  "
r2_:
r3:     db "A strip of it 16 pixels wide:  "
r3_:
sample: db "The quick brown fox jumps over the lazy dog. 0123456789 ABCD"
sample_:

        INCLUDE "draw.asm"
        ASSERT $ <= $8000
        ds $8000-$,0
        SAVEBIN "build/BANKS.BIN",0,$8000
