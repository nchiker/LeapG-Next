; The test program of the dialog boxes and the file box (tests/dialog.mjs), and an example of their use: api.inc only.
; $C000 the last answer, $C001 how many, $C002 K_DIALOG's carry. The blocks are copied to $C100 (the test reads and changes
; them there), the field's buffer is at $C300. Keys: a the question, b the paper box, c the field, d a second call while
; one is up, o Open, s Save As; u as s with the name its own.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
ANS     equ $C000
COUNT   equ $C001
CARRY   equ $C002
WINP    equ $C004
MODE    equ $C006
BLOCKS  equ $C100
FIELD   equ $C300
FD_NAME equ $DF08

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 16 : db 14, 40 : dw 200
        db title_-title
title:  db "Asker"
title_:

init:   ld hl,store
        ld de,BLOCKS
        ld bc,store_-store
        ldir
        ld a,1
        jp K_GRAB
tick:   ret
draw:   ret

key:    ld (WINP),ix
        cp KEY_DIALOG
        jr nz,.k
        call K_DLGSEL
        ld (ANS),a
        ld hl,COUNT
        inc (hl)
        ret
.k:     cp "a"
        ld hl,BLOCKS+ask-store
        jr z,.open
        cp "b"
        ld hl,BLOCKS+paper-store
        jr z,.open
        cp "c"
        ld hl,BLOCKS+name-store
        jr z,.open
        cp "d"
        jr z,.twice
        cp "e"
        jr z,.both
        cp "o"
        jr z,.fopen
        cp "s"
        jr z,.save
        cp "u"
        jr z,.own
        ret
.open:  call K_DIALOG
        sbc a,a
        ld (CARRY),a
        ret
.twice: ld hl,BLOCKS+ask-store
        call K_DIALOG
        ld hl,BLOCKS+paper-store
        jr .open
.both:  ld a,1                  ; Save As, then an Open that is refused
        ld bc,0
        call .file
.fopen: xor a
        ld bc,0
        jr .file
.save:  ld a,1
        ld bc,0
        jr .file
.own:   ld a,1
        ld bc,sname
.file:  ld ix,(WINP)
        ld hl,ext
        ld de,sname
        jp K_FILEBOX

ext:    db "TXT",0
sname:  db "NOTE.TXT",0

; strings are in the program, the blocks where the test can reach them
store:  
ask:    dw 320
        db 2+128 : dw l1, l2
        db 3, 2, 1 : dw b_dont, b_cancel, b_save
        db 0
        db 0
paper:  dw 300
        db 1 : dw l3
        db 2, 1, 0 : dw b_cancel, b_print
        db 4
        db 1, 1 : dw i_letter
        db 1, 0 : dw i_a4
        db 0, 0 : dw i_fit
        db 0, 1 : dw i_odd
        db 0
name:   dw 340
        db 1 : dw l4
        db 2, 1, 0 : dw b_cancel, b_ok
        db 0
        db 12 : dw FIELD
store_:
l1:     db "Save the changes to NOTE.TXT?",0
l2:     db "They are lost if you do not.",0
l3:     db "Print to NOTE.PS",0
l4:     db "A name:",0
b_dont: db "Don't save",0
b_cancel: db "Cancel",0
b_save: db "Save",0
b_print: db "Print",0
b_ok:   db "OK",0
i_letter: db "Letter",0
i_a4:   db "A4",0
i_fit:  db "Fit to page",0
i_odd:  db "Odd pages",0
        ASSERT $ <= $C000
        ds $C000-$,0
        SAVEBIN OUT,$8000,$4000
