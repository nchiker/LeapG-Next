; Phase 0 spike: the shell's screen drawn natively at 512 x 384 (tools/gen-screen.mjs) in SCLD 2 mode 5, with the arrow as
; two hardware sprites.  A PICTURE of the desktop, not yet a working one.  Keys 1-3: how much colour.
        DEVICE NOSLOT64K

SELECT  equ $27
DATA    equ $2F
SLOT5   equ $15
MODE    equ $41
PALI    equ $42
PALD    equ $43
WBASE   equ $48
PINDEX  equ $50
PDATA   equ $51
CMD     equ $52
WSEL    equ $53
RINDEX  equ $54
RDATA   equ $55
SSEL    equ $60
SDATA   equ $61
SSEE    equ $62
SCTL    equ $64

DONE    equ $C000               ; $A5 when the scene is drawn
PTRX    equ $C002
PTRY    equ $C004

        MACRO REG r, v
        ld bc,r*256+v
        call setreg
        ENDM
        MACRO BOX x, y, w, h, c
        call box
        dw x, y, w, h
        db c
        ENDM
        MACRO TEXT col, row, ink, paper, str
        call text
        db col, row, ink, paper, str, 0
        ENDM

        org $0000
        di
        ld sp,$FF00
        jp start
        ds $38-$,0
        ei
        reti

start:  im 1
        xor a
        ld (DONE),a
        ld a,7                  ; white border, as LeapG's
        ld (border),a
        out ($FE),a
        ld hl,$4000             ; the stock screen: clear, black on white
        ld de,$4001
        ld bc,$17FF
        ld (hl),0
        ldir
        inc hl
        inc de
        ld bc,$02FF
        ld (hl),$38
        ldir
        call present
        jp nz,absent
        call shadow
        REG MODE,5
        ld a,2
        call level
        call picture
        call shapes
        ld a,$A5
        ld (DONE),a
        ld hl,300
        ld (PTRX),hl
        ld hl,150
        ld (PTRY),hl
        REG SSEE,1
        ei
.loop:  halt
        call keys
        call pointer
        ld a,$7F                ; key B: the next border colour (the stock chip's 8)
        in a,($FE)
        bit 4,a
        jr nz,.nob
        ld a,(border)
        inc a
        and 7
        ld (border),a
        out ($FE),a
.held:  halt
        ld a,$7F
        in a,($FE)
        bit 4,a
        jr z,.held
.nob:   ld a,$FE
        in a,($FE)
        rra
        jr nc,.loop
        ld a,$F7                ; keys 1, 2, 3: how much colour
        in a,($FE)
        ld c,a
        ld b,0
.k:     rr c
        jr nc,.set
        inc b
        ld a,b
        cp 3
        jr c,.k
        jr .loop
.set:   ld a,b
        call level
        jr .loop

; The picture: 512 x 384, a bit a pixel, packed as (count, byte) pairs, to 12 banks of 32 lines, 4 bits a pixel.  Each part
; of the screen gets its own ink and paper numbers (region r: ink 2r, paper 2r+1), so a palette alone changes the colouring.
picture:ld hl,packed
        ld (src),hl
        xor a
        ld (run),a
        ld (bank),a
        ld hl,0
        ld (liney),hl
.bank:  ld a,(bank)             ; banks 0-5 show at $E0-$E5 with window base 0, 6-11 with base 6
        ld c,0
        cp 6
        jr c,.low
        sub 6
        ld c,6
.low:   add a,$E0
        ld e,a
        ld b,WBASE
        call setreg
        ld c,e
        ld b,SLOT5
        call setreg
        ld de,$A000
.line:  push de
        call regions
        call unpack
        pop de
        ld ix,linebuf
        ld hl,bits
        ld b,64
.byte:  push bc
        push hl
        ld a,(ix+0)             ; region -> its four pair bytes
        inc ix
        add a,a
        add a,a
        ld c,a
        ld b,0
        ld hl,pairs
        add hl,bc
        ld (pairat),hl
        pop hl
        ld a,(hl)
        inc hl
        push hl
        ld b,4
.pair:  rlca                    ; the next two pixels, left first
        rlca
        push af
        and 3
        ld hl,(pairat)
        add a,l
        ld l,a
        jr nc,.nc
        inc h
.nc:    ld a,(hl)
        ld (de),a
        inc de
        pop af
        djnz .pair
        pop hl
        pop bc
        djnz .byte
        ld hl,(liney)
        inc hl
        ld (liney),hl
        ld a,l
        and 31
        jr nz,.line
        ld a,(bank)
        inc a
        ld (bank),a
        cp 12
        jr nz,.bank
        REG SLOT5,$FF
        REG WBASE,0
        ret

; 64 bytes of the packed picture into bits
unpack: ld de,bits
        ld b,64
.n:     ld a,(run)
        or a
        jr nz,.have
        ld hl,(src)
        ld a,(hl)
        ld (run),a
        inc hl
        ld a,(hl)
        ld (value),a
        inc hl
        ld (src),hl
.have:  ld hl,run
        dec (hl)
        ld a,(value)
        ld (de),a
        inc de
        djnz .n
        ret

; the region of each of the 64 bytes of line (liney): desk, then every rectangle that holds it, the last one winning
regions:ld hl,linebuf
        ld de,linebuf+1
        ld bc,63
        ld (hl),2
        ldir
        ld ix,rects
.r:     ld a,(ix+0)             ; region, $FF ends
        cp $FF
        ret z
        ld c,a
        ld hl,(liney)           ; the rectangles count in pairs of lines
        srl h
        rr l
        ld a,l
        cp (ix+1)
        jr c,.n
        cp (ix+2)
        jr nc,.n
        ld a,(ix+3)
        ld e,a
        ld d,0
        ld hl,linebuf
        add hl,de
        ld b,(ix+4)
.f:     ld (hl),c
        inc hl
        djnz .f
.n:     ld de,5
        add ix,de
        jr .r
; region, first line, line after, first byte, bytes
rects:  db 1,0,8,0,64            ; menu bar
        db 0,24,105,4,48         ; the window
        db 3,25,33,4,48          ; its title bar
        db 5,40,56,8,4           ; Calculator
        db 6,40,56,17,4          ; Key Caps
        db 6,40,56,26,4          ; Notepad
        db 7,40,56,35,4          ; Paint
        db 5,40,56,44,4          ; Puzzle
        db 4,57,66,5,10          ; the selected name
        db $FF
        MACRO PAIRS r
        db (r*2+1)*17, (r*2+1)*16+r*2, r*2*16+r*2+1, r*2*17
        ENDM
pairs:  PAIRS 0
        PAIRS 1
        PAIRS 2
        PAIRS 3
        PAIRS 4
        PAIRS 5
        PAIRS 6
        PAIRS 7
linebuf equ $C100
border  equ $C03A
bits    equ $C140
liney   equ $C030
bank    equ $C032
pairat  equ $C034
src     equ $C036
run     equ $C038
value   equ $C039

; A = level 0-2: the 16 colours, 48 bytes each
level:  ld hl,levels
        or a
        jr z,.go
        ld de,48
.m:     add hl,de
        dec a
        jr nz,.m
.go:    push hl
        REG PALI,0
        ld a,PALD
        out (SELECT),a
        pop hl
        ld b,48
.c:     ld a,(hl)
        inc hl
        out (DATA),a
        djnz .c
        ret
        ; ink, paper (red, green, blue) for: window, menu, desk, title, selection, and three icon colours
        MACRO RGB2 r,g,b, x,y,z
        db r,g,b, x,y,z
        ENDM
levels:
        ; 1: black and white
        DUP 8
        RGB2 0,0,0, 255,255,255
        EDUP
        ; 2: a touch of colour
        RGB2 0,0,0, 255,255,255
        RGB2 0,0,0, 255,255,255
        RGB2 92,112,150, 214,222,236
        RGB2 40,62,110, 255,255,255
        RGB2 30,80,180, 255,255,255
        RGB2 0,0,0, 255,255,255
        RGB2 0,0,0, 255,255,255
        RGB2 0,0,0, 255,255,255
        ; 3: more colour
        RGB2 0,0,0, 255,255,255
        RGB2 0,0,0, 248,244,230
        RGB2 34,72,130, 104,150,200
        RGB2 30,72,160, 220,232,255
        RGB2 30,80,190, 255,255,255
        RGB2 170,48,32, 255,255,255
        RGB2 20,115,70, 255,255,255
        RGB2 125,45,155, 255,255,255

; shapes 0 and 1: the arrow's top and bottom, written through slot 5 into video bank 48
shapes: REG WBASE,48
        REG SLOT5,$E0
        ld hl,arrow
        ld de,$A000
        ld bc,512
        ldir
        REG SLOT5,$FF
        REG WBASE,0
        ret
arrow:  INCBIN "build/arrow.bin"

; CAPS SHIFT + 5 6 7 8, held inside the picture (sprites are not shown in the last 16 lines, modes 5 and 6)
keys:   ld a,$FE
        in a,($FE)
        rra
        ret c
        ld a,$F7                ; 5 left
        in a,($FE)
        bit 4,a
        ld a,0
        jr nz,.nl
        ld hl,(PTRX)
        ld de,-6
        add hl,de
        jr c,.sl
        ld hl,0
.sl:    ld (PTRX),hl
.nl:    ld a,$EF                ; 6 down, 7 up, 8 right
        in a,($FE)
        ld c,a
        bit 2,c
        jr nz,.nr
        ld hl,(PTRX)
        ld de,6
        add hl,de
        ld a,h
        cp 2
        jr c,.sr
        ld hl,511
.sr:    ld (PTRX),hl
.nr:    ld hl,(PTRY)
        bit 4,c
        jr nz,.nd
        ld de,6
        add hl,de
        ld de,361
        or a
        sbc hl,de
        add hl,de
        jr c,.nd
        ld hl,360
.nd:    bit 3,c
        jr nz,.nu
        ld de,-6
        add hl,de
        jr c,.nu
        ld hl,0
.nu:    ld (PTRY),hl
        ret

pointer:REG SSEL,0
        ld a,SDATA
        out (SELECT),a
        ld hl,(PTRY)
        ld bc,0                 ; shape 0 at PTRY, shape 1 16 lines below
        call record
        ld hl,(PTRY)
        ld de,16
        add hl,de
        ld bc,1
        call record
        REG SCTL,3
        ret
; a sprite record: x, the line of the top (HL), shape C, visible, two spare
record: ld de,(PTRX)
        ld a,e
        out (DATA),a
        ld a,d
        out (DATA),a
        ld a,l
        out (DATA),a
        ld a,h
        out (DATA),a
        ld a,c
        out (DATA),a
        ld a,1
        out (DATA),a
        xor a
        out (DATA),a
        out (DATA),a
        ret

; NZ if the register pair or the video chip and memory are not there (docs/HARDWARE_CONTROL.md)
present:xor a
        out (SELECT),a
        in a,(DATA)
        cp $4C
        ret nz
        ld a,4
        out (SELECT),a
        in a,(DATA)
        and 3                   ; added memory, new video
        cp 3
        ret

; Run from a RAM copy of this ROM in slot 0. A set with command banks arms hooks at fixed addresses of the HOME ROM
; (a fetch at $0D31 resets every new part); with a memory bank in slot 0 they do nothing.
shadow: REG SLOT5,0
        ld hl,$0000
        ld de,$A000
        ld bc,$2000
        ldir
        REG SLOT5,$FF
        REG $10,0
        REG $19,1               ; write protected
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
        db "Needs the video chip and memory:",0
        db "the set must have BANKS.BIN.",0,0

setreg: ld a,b
        out (SELECT),a
        ld a,c
        out (DATA),a
        ret

        INCLUDE "font.inc"
        ASSERT $ <= $1000       ; the picture follows
        ds $1000-$,0
packed: INCBIN "build/screen.rle"
        ASSERT $ <= $4000
        ds $4000-$,0
        SAVEBIN "build/HOME.ROM",0,$4000
