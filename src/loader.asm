; HOME.ROM of the desktop set (docs/DRAWING.md): checks the parts, copies the command banks of BANKS.BIN into added
; RAM from bank 0, maps banks 0-3 (the kernel; 2 is the SYS overlay) in slots 0-3 and jumps to $0040. From then on nothing runs from a ROM, so no ROM hook is armed.
        DEVICE NOSLOT64K
SELECT  equ $27
DATA    equ $2F
        IFNDEF NBANKS
        DEFINE NBANKS 4         ; command banks to copy (the desktop: 14)
        ENDIF

        MACRO REG r, v
        ld bc,r*256+v
        call setreg
        ENDM

        org $0000
        di
        ld sp,$FF00
        jp start
        ds $38-$,0
        ei
        reti

start:  call present
        jp nz,absent
        xor a
.bank:  push af
        ld c,a
        ld b,$14                ; slot 4: the added bank to fill
        call setreg
        ld b,$32                ; slot 1: the command bank
        call setreg
        ld hl,$2000
        ld de,$8000
        ld bc,$2000
        ldir
        pop af
        inc a
        cp NBANKS
        jr c,.bank
        REG $32,$FF
        REG $14,$FF
        ld hl,stub              ; slot 0 changes under the code that changes it: do that from RAM
        ld de,$C000
        ld bc,stubend-stub
        ldir
        jp $C000

        MACRO OUTREG r, v
        ld a,r
        out (SELECT),a
        ld a,v
        out (DATA),a
        ENDM
stub:   OUTREG $10,0
        OUTREG $11,1
        OUTREG $12,2
        OUTREG $13,3
        OUTREG $19,3            ; slots 0 and 1 write protected
        jp $0040
stubend:

present:xor a
        out (SELECT),a
        in a,(DATA)
        cp $4C
        ret nz
        ld a,4
        out (SELECT),a
        in a,(DATA)
        and $13                 ; added memory, new video, the DMA (part bit 4)
        cp $13
        ret nz
        ld a,$35                ; command banks in the set
        out (SELECT),a
        in a,(DATA)
        cp NBANKS
        jr c,.few
        xor a
        ret
.few:   or 1
        ret

absent: ld hl,nohw
        ld de,$4000
.line:  ld a,(hl)
        or a
        jr z,.stop
        push de
.chr:   ld a,(hl)
        inc hl
        or a
        jr z,.eol
        push hl
        push de
        sub 32
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,FONT_GLYPHS
        add hl,bc
        ld b,8
.g:     ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz .g
        pop de
        inc de
        pop hl
        jr .chr
.eol:   pop de
        ld a,e
        add a,64                ; two character rows down
        ld e,a
        jr .line
.stop:  di
        halt
nohw:   db "LeapG: hardware not found.",0
        db "Needs video, memory and DMA:",0
        db "the set must have BANKS.BIN.",0,0

setreg: ld a,b
        out (SELECT),a
        ld a,c
        out (DATA),a
        ret

        INCLUDE "font.inc"
        ASSERT $ <= $2000       ; the command banks show at $2000
        ds $4000-$,0
        SAVEBIN "build/HOME.ROM",0,$4000
