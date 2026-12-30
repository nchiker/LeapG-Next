; Board check of bigger programs (API 12, docs/LOADING.md): PROBE12.LGP, built by tools/probe12.mjs, tested by
; tests/probe12.mjs. All of it runs in init; the window shows PASS or FAIL and a time for each line. Pages 0 and 1 are
; code, 2-9 data (2-5 the move tests, 6-9 where the 32K goes). The data pages are left full of $A5, so that opening it
; again checks that they are zeroed. The base image is under 8K and nothing in it changes: line 6 compares it with the file.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
SELECT  equ $27
DATA    equ $2F
NC      equ 2
ND      equ 8
NLINE   equ 7
DIRT    equ $A5
BUF     equ $C400               ; 1000 bytes read, or the own-memory block
BUF2    equ $D000
CHUNK   equ 1000

; variables, in the data bank (zero at start)
RES     equ $C000               ; a line: 0 not run, 1 PASS, 2 FAIL
TIMES   equ $C008               ; a word a line: raster lines
FRAME0  equ $C018
LINE0   equ $C019
LINE    equ $C01B               ; the line being checked
BASEP   equ $C01C               ; verify: the first page
VLO     equ $C01E               ; verify: in [VLO, VHI) a byte is pat(pos + VDELTA) xor VXOR, elsewhere pat(pos)
VHI     equ $C020
VDELTA  equ $C022
VXOR    equ $C024
POS     equ $C025
FPOS    equ $C027               ; the stream: bytes compared
LEFT    equ $C029
SHOWN   equ $C02B               ; the page the stream has in slot 5, +1
TEXT    equ $C030               ; 8 letters
NUM     equ $C040
ALL     equ $C048

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LX", API_VER
        dw 70 : db 30, 104 : dw 300
        db 11, "API 12 test"
        ds $8035-$,0
        db NC, ND
        dw BASE_END-$8000

key:
tick:   ret

        MACRO CHECK n, routine
        ld a,n
        ld (LINE),a
        call tstart
        call routine
        call verdict
        ENDM

init:   CHECK 0, codepages
        CHECK 1, zeros
        CHECK 2, moveup
        CHECK 3, movedown
        CHECK 4, across
        CHECK 5, stream
        call big                ; times only its move
        call verdict
        ; dirty the data pages for the next open
        ld c,NC
.d:     push bc
        ld a,c
        call K_BANK
        ld hl,$A000
        ld de,$A001
        ld bc,$1FFF
        ld (hl),DIRT
        ldir
        pop bc
        inc c
        ld a,c
        cp NC+ND
        jr c,.d
        ret

; carry = the check failed
verdict:ld a,(LINE)
        ld e,a
        ld d,0
        ld hl,RES
        push af
        add hl,de
        pop af
        ld (hl),1
        ret nc
        ld (hl),2
        ret

; ---- time: the frame ($65) and the line ($66, $67; 262 a frame)
reg:    out (SELECT),a
        in a,(DATA)
        ret
; HL = the line, A = the frame, read without the frame turning between
now:    ld a,$65
        call reg
        ld c,a
        ld a,$66
        call reg
        ld l,a
        ld a,$67
        call reg
        and 1
        ld h,a
        ld a,$65
        call reg
        cp c
        jr nz,now
        ret
tstart: call now
        ld (FRAME0),a
        ld (LINE0),hl
        ret
; the lines since tstart into this check's time (kept from the first call)
tstop:  push af
        call now
        ld de,(LINE0)
        or a
        sbc hl,de
        ld c,a
        ld a,(FRAME0)
        ld b,a
        ld a,c
        sub b
        jr z,.n
        ld b,a
        ld de,262
.f:     add hl,de
        djnz .f
.n:     ex de,hl
        ld a,(LINE)
        add a,a
        ld l,a
        ld h,0
        ld bc,TIMES
        add hl,bc
        ld (hl),e
        inc hl
        ld (hl),d
        pop af
        ret

; ---- 1: each code page runs and holds its own bytes
codepages:
        ld c,0
.p:     push bc
        ld a,c
        call K_BANK
        jr c,.bad
        call $A000
        pop bc
        push bc
        ld b,a
        ld a,c
        add a,$5A
        cp b
        jr nz,.bad
        ld a,c                  ; its filler: page * $11 + $31
        add a,a
        add a,a
        add a,a
        add a,a
        add a,c
        add a,$31
        ld e,a
        ld hl,$A003
        ld bc,$2000-3
.b:     ld a,(hl)
        cp e
        jr nz,.bad
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,.b
        pop bc
        inc c
        ld a,c
        cp NC
        jr c,.p
        call tstop
        or a
        ret
.bad:   pop bc
        call tstop
        scf
        ret

; ---- 2: the data pages came zeroed
zeros:  ld c,NC
.p:     push bc
        ld a,c
        call K_BANK
        jr c,.bad
        ld hl,$A000
        ld bc,$2000
.b:     ld a,(hl)
        or a
        jr nz,.bad
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,.b
        pop bc
        inc c
        ld a,c
        cp NC+ND
        jr c,.p
        call tstop
        or a
        ret
.bad:   pop bc
        call tstop
        scf
        ret

; A = pat(HL): a byte that says where it is
pat:    ld a,h
        add a,a
        add a,a
        add a,a
        sub h
        add a,l
        ret

; pages 2-5 filled with pat of their position
fill:   ld hl,0
.p:     call page2
        ld de,$A000
.b:     call pat
        ld (de),a
        inc hl
        inc de
        ld a,d
        cp $C0
        jr c,.b
        ld a,h
        cp $80
        jr c,.p
        ret
; HL = a position at a page's start: page 2 + HL/8192 in slot 5
page2:  ld a,h
        rlca
        rlca
        rlca
        and 7
        add a,NC
        push hl
        call K_BANK
        pop hl
        ret

; 32K from page BASEP against the rule at VLO; carry = a byte is wrong
verify: ld hl,0
.p:     ld a,h
        rlca
        rlca
        rlca
        and 7
        ld c,a
        ld a,(BASEP)
        add a,c
        push hl
        call K_BANK
        pop hl
        ret c
        ld de,$A000
.b:     push de
        ld de,(VLO)
        or a
        sbc hl,de
        add hl,de
        jr c,.out
        ld de,(VHI)
        or a
        sbc hl,de
        add hl,de
        jr nc,.out
        push hl
        ld de,(VDELTA)
        add hl,de
        call pat
        pop hl
        ld e,a
        ld a,(VXOR)
        xor e
        jr .cmp
.out:   call pat
.cmp:   pop de
        ex de,hl
        cp (hl)
        ex de,hl
        jr nz,.bad
        inc hl
        inc de
        ld a,d
        cp $C0
        jr c,.b
        ld a,h
        cp $80
        jr c,.p
        or a
        ret
.bad:   scf
        ret

; HL = a K_MOVE block: the move, timed
move:   push hl
        call tstart
        pop hl
        call K_MOVE
        jp tstop

; ---- 3, 4: 20000 bytes moved one up and one down, over themselves and three pages
moveup: ld hl,101
        ld de,20101
        ld bc,-1
        ld ix,UP
        jr overlap
movedown:
        ld hl,100
        ld de,20100
        ld bc,1
        ld ix,DOWN
overlap:ld (VLO),hl
        ld (VHI),de
        ld (VDELTA),bc
        xor a
        ld (VXOR),a
        ld a,NC
        ld (BASEP),a
        push ix
        call fill
        pop hl
        call move
        ret c
        jp verify
UP:     db 2 : dw 100 : db 2 : dw 101 : dw 20000
DOWN:   db 2 : dw 101 : db 2 : dw 100 : dw 20000

; ---- 5: own memory to the end of page 3 and into page 4, and back
across: call fill
        ld hl,0                 ; the block: pat(i) xor $FF
        ld de,BUF
.f:     call pat
        cpl
        ld (de),a
        inc de
        inc hl
        ld a,h
        cp CHUNK/256
        jr nz,.f
        ld a,l
        cp CHUNK&255
        jr nz,.f
        ld hl,8192+8000
        ld (VLO),hl
        ld hl,8192+8000+CHUNK
        ld (VHI),hl
        ld hl,-(8192+8000)
        ld (VDELTA),hl
        ld a,$FF
        ld (VXOR),a
        ld a,NC
        ld (BASEP),a
        call tstart
        ld hl,OUTB
        call K_MOVE
        ret c
        ld hl,BACK
        call K_MOVE
        call tstop
        ret c
        call verify
        ret c
        ld hl,BUF
        ld de,BUF2
        ld bc,CHUNK
.c:     ld a,(de)
        cpi
        jr nz,.bad
        inc de
        jp pe,.c
        or a
        ret
.bad:   scf
        ret
OUTB:   db PG_MINE : dw BUF : db 3 : dw 8000 : dw CHUNK
BACK:   db 3 : dw 8000 : db PG_MINE : dw BUF2 : dw CHUNK

; ---- 6: this program's file read in pieces, against what was loaded from it
stream: ld hl,0
        ld (FPOS),hl
        xor a
        ld (SHOWN),a
        ld hl,NAME
        call K_ROPEN
        ret c
.r:     ld de,BUF
        ld bc,CHUNK
        call K_READ
        jr c,.fail
        ld a,b
        or c
        jr z,.end
        ld (LEFT),bc
        ld de,BUF
.b:     ld hl,(FPOS)
        ld bc,BASE_END-$8000+NC*$2000
        or a
        sbc hl,bc
        jr nc,.bad              ; longer than it should be
        add hl,bc
        ld bc,BASE_END-$8000
        or a
        sbc hl,bc
        jr nc,.page
        add hl,bc
        set 7,h                 ; $8000 + position
        jr .cmp
.page:  ld a,h
        rlca
        rlca
        rlca
        and 7
        inc a
        ld c,a
        ld a,(SHOWN)
        cp c
        jr z,.in
        ld a,c
        ld (SHOWN),a
        dec a
        push hl
        push de
        call K_BANK
        pop de
        pop hl
.in:    ld a,h
        and $1F
        or $A0
        ld h,a
.cmp:   ld a,(de)
        cp (hl)
        jr nz,.bad
        inc de
        ld hl,(FPOS)
        inc hl
        ld (FPOS),hl
        ld hl,(LEFT)
        dec hl
        ld (LEFT),hl
        ld a,h
        or l
        jr nz,.b
        jr .r
.end:   call K_RCLOSE
        call tstop
        ret c
        ld hl,(FPOS)
        ld de,BASE_END-$8000+NC*$2000
        or a
        sbc hl,de
        ret z                   ; (carry clear)
        scf
        ret
.bad:   call K_RCLOSE
.fail:  call tstop
        scf
        ret
NAME:   db "PROBE12.LGP",0

; ---- 7: 32K from pages 2-5 to 6-9, timed
big:    ld a,6
        ld (LINE),a
        call fill
        ld hl,BIG
        call move
        ret c
        ld hl,0
        ld (VLO),hl
        ld (VHI),hl
        ld a,NC+4
        ld (BASEP),a
        jp verify
BIG:    db 2 : dw 0 : db 6 : dw 0 : dw $8000

; ---- the window
; HL = text (zero ended), at x offset DE, y offset C
put:    ld (GA+4),hl
        ld b,0
.n:     ld a,(hl)
        or a
        jr z,.len
        inc hl
        inc b
        jr .n
.len:   ld a,b
        ld (GA+6),a
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,c
        ld l,a
        ld h,0
        ld (GA+2),hl
        push ix
        call G_TEXT
        pop ix
        ret

draw:   ld a,1
        ld (ALL),a
        xor a
        call G_SETPAIR
        ld b,0
.l:     push bc
        ld a,b
        add a,a                 ; y = 16 + 10 * line
        ld c,a
        add a,a
        add a,a
        add a,c
        add a,16
        ld c,a
        push bc
        ld a,b
        add a,a
        ld l,a
        ld h,0
        ld de,NAMES
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld de,10
        call put
        pop bc
        ld e,b
        ld d,0
        ld hl,RES
        add hl,de
        ld a,(hl)
        cp 1
        ld hl,PASS
        jr z,.v
        xor a
        ld (ALL),a
        ld hl,FAIL
.v:     ld de,150
        push bc
        call put
        pop bc
        push bc
        ld a,b
        call mstext
        pop bc
        ld hl,TEXT
        ld de,210
        call put
        pop bc
        inc b
        ld a,b
        cp NLINE
        jr c,.l
        ld a,(ALL)
        or a
        ld hl,ALLPASS
        jr nz,.a
        ld hl,ALLFAIL
.a:     ld de,10
        ld c,90
        jp put

; A = a line: TEXT = its time as milliseconds with one decimal. A line is 63.5 us: tenths = lines * 163 / 256.
mstext: add a,a
        ld l,a
        ld h,0
        ld de,TIMES
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,0
        xor a                   ; A:HL = DE * 163
        ld b,8
        ld c,163
.m:     add hl,hl
        adc a,a
        sla c
        jr nc,.s
        add hl,de
        adc a,0
.s:     djnz .m
        ld l,h
        ld h,a
        ld de,NUM
        push ix
        call K_NUM              ; 5 digits
        pop ix
        ld hl,NUM
        ld de,TEXT
        ld b,3                  ; no leading zeros before the units
.z:     ld a,(hl)
        cp "0"
        jr nz,.c
        inc hl
        djnz .z
.c:     ld a,b
        inc a                   ; the digits before the point
        ld c,a
        ld b,0
        ldir
        ld a,"."
        ld (de),a
        inc de
        ldi
        ld hl,MS
        ld bc,4
        ldir
        ret
MS:     db " ms",0

NAMES:  dw n0, n1, n2, n3, n4, n5, n6
n0:     db "1 Code pages",0
n1:     db "2 Data pages zero",0
n2:     db "3 Move up",0
n3:     db "4 Move down",0
n4:     db "5 Across pages",0
n5:     db "6 Read in pieces",0
n6:     db "7 Move 32K",0
PASS:   db "PASS",0
FAIL:   db "FAIL",0
ALLPASS:db "ALL PASS",0
ALLFAIL:db "SOMETHING FAILED",0
BASE_END:
        ASSERT BASE_END <= $A000
PG = 0
        DUP NC
        DISP $A000
        ld a,PG+$5A
        ret
        ds $C000-$,(PG*$11+$31)&255
        ENT
PG = PG+1
        EDUP
        SAVEBIN OUT,$8000,BASE_END-$8000+NC*$2000
