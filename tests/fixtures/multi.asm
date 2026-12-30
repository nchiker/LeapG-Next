; A program with pages ("LX", docs/LOADING.md) for tests/banks.mjs: it does what the test puts in its data and notes what
; came of it. -DNC, -DND: code and data pages. -DFILL: added to the code pages' fill. -DHANGI: init never returns.
; -DSMALL: a base image under 8K.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
        IFNDEF NC
        DEFINE NC 2
        ENDIF
        IFNDEF ND
        DEFINE ND 3
        ENDIF
        IFNDEF FILL
        DEFINE FILL 0
        ENDIF
DONE    equ $C000               ; $5A when init has run
CARRY   equ $C001               ; of the call last asked for
DIRTY0  equ $C010               ; a byte a data page: not 0 = it did not start as zeros
SAID    equ $C030               ; what each code page's routine gave
MARK    equ $C050               ; 5 bytes of slot 5 after K_BANK 255
REFUSE  equ $C060               ; see init
ARG     equ $C100               ; K_BANK's page
SHOWN   equ $C110               ; 16 bytes of slot 5 after it
BLOCK   equ $C120               ; K_MOVE's
CHUNK   equ $C130               ; word: the stream read's piece
TOPAGE  equ $C132               ; its target page
TOTAL   equ $C134               ; word
FLAGS   equ $C138               ; refusals seen while a file was open
NAME    equ $C140
CADR    equ $C150               ; the clipboard's: address, length, page shown, got
CLEN    equ $C152
CPAGE   equ $C154
CGOT    equ $C156
BUF     equ $C800               ; 2K

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LX", API_VER
        dw 40 : db 40, 60 : dw 240
        db 5, "Multi"
        ds $8035-$,0
        db NC, ND
        dw BASE_END-$8000

init:
        IFDEF HANGI
        xor a
        call K_BANK
        jr $
        ENDIF
        ld c,0                  ; each data page: all zeros?
.d:     ld a,c
        cp ND
        jr nc,.code
        push bc
        add a,NC
        call K_BANK
        ld hl,$A000
        ld bc,$2000
        ld d,0
.z:     ld a,(hl)
        or d
        ld d,a
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,.z
        pop bc
        ld hl,DIRTY0
        ld b,0
        add hl,bc
        ld (hl),d
        inc c
        jr .d
.code:  ld c,0
.c:     ld a,c
        cp NC
        jr nc,.done
        push bc
        call K_BANK
        call $A000
        pop bc
        ld hl,SAID
        ld b,0
        add hl,bc
        ld (hl),a
        inc c
        jr .c
.done:  ld a,NC+ND              ; no such pages: carry, and slot 5 as it was
        call K_BANK
        sbc a,a
        ld (REFUSE),a
        ld a,254
        call K_BANK
        sbc a,a
        ld (REFUSE+1),a
        ld a,255
        call K_BANK
        sbc a,a
        ld (REFUSE+2),a
        IFNDEF SMALL
        ld hl,$A000
        ld de,MARK
        ld bc,5
        ldir
        ENDIF
        ld a,$5A
        ld (DONE),a
        ret

draw:   ld c,(ix+WIN_X)
        ld b,(ix+WIN_X+1)
        ld hl,8
        add hl,bc
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,16
        ld l,a
        ld h,0
        ld (GA+2),hl
        xor a                   ; the text is in a page
        call K_BANK
        ld hl,$A100
        ld (GA+4),hl
        ld a,6
        ld (GA+6),a
        jp G_TEXT

tick:   ret

key:    cp "b"
        jr z,bank
        cp "m"
        jp z,move
        cp "r"
        jp z,stream
        cp "l"
        jp z,leave
        cp "c"
        jp z,put
        cp "v"
        jp z,get
        cp "h"
        jp z,hang
        cp "t"
        jp z,takep
        cp "g"
        jp z,givep
        ret

takep:  ld a,(ARG)              ; K_PGTAKE: what it gave, and carry
        call K_PGTAKE
        ld (SHOWN),a
        jp carry
givep:  ld a,(ARG)
        call K_PGGIVE
        jp carry

bank:   ld a,(ARG)
        call K_BANK
        call carry
        ld hl,$A000
        ld de,SHOWN
        ld bc,16
        ldir
        ret
carry:  sbc a,a
        and 1
        ld (CARRY),a
        ret
move:   ld hl,BLOCK
        call K_MOVE
        jr carry

hang:   xor a
        call K_BANK
        ld hl,NAME              ; and a file open
        call K_ROPEN
        jr $

leave:  ld hl,NAME
        call K_ROPEN
        jr carry

; NAME read CHUNK bytes at a time into page TOPAGE, from its start
stream: ld hl,NAME
        call K_ROPEN
        call carry
        ret c
        ld hl,NAME              ; while it is open: these are all refused
        call K_ROPEN
        ld hl,FLAGS
        rl (hl)
        ld de,BUF
        ld bc,1
        call K_WRITE
        ld hl,FLAGS
        rl (hl)
        call K_WCLOSE
        ld hl,FLAGS
        rl (hl)
        ld de,BUF
        ld hl,0
        call K_DIR
        ld hl,FLAGS
        rl (hl)
        ld hl,0
        ld (TOTAL),hl
.l:     ld de,BUF
        ld bc,(CHUNK)
        call K_READ
        jp c,carry
        ld a,b
        or c
        jr z,.end
        push bc
        ld (mv+6),bc
        ld a,(TOPAGE)
        ld (mv+3),a
        ld hl,(TOTAL)           ; the offset runs on into the next pages: page and offset
        ld a,h
        and $E0
        rlca
        rlca
        rlca
        ld c,a
        ld a,(TOPAGE)
        add a,c
        ld (mv+3),a
        ld a,h
        and $1F
        ld h,a
        ld (mv+4),hl
        ld hl,mv
        call K_MOVE
        pop bc
        jp c,carry
        ld hl,(TOTAL)
        add hl,bc
        ld (TOTAL),hl
        jr .l
.end:   call K_RCLOSE
        call carry
        ld de,BUF               ; closed: refused
        ld bc,1
        call K_READ
        ld hl,FLAGS
        rl (hl)
        call K_RCLOSE
        ld hl,FLAGS
        rl (hl)
        ret
mv:     db PG_MINE : dw BUF : db 0 : dw 0 : dw 0

put:    ld a,(CPAGE)
        call K_BANK
        ld hl,(CADR)
        ld bc,(CLEN)
        jp K_CLIPPUT
get:    ld a,(CPAGE)
        call K_BANK
        ld hl,(CADR)
        ld bc,(CLEN)
        call K_CLIPGET
        ld (CGOT),bc
        ret

        IFNDEF SMALL
        ds $A000-$,0
        db "BASE5"
        ENDIF
BASE_END:
PG = 0
        DUP NC
        DISP $A000
        ld a,PG*16+7+FILL      ; what tests/banks.mjs expects
PG = PG+1
        ret
        ds $A100-$,(PG*$11+FILL)&255
        db "Page! "
        ds $C000-$,(PG*$11+FILL)&255
        ENT
        EDUP
        SAVEBIN OUT,$8000,BASE_END-$8000+NC*$2000
