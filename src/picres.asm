; API 14, the resident part (docs/PAINT.md): what must be reachable without the PICT overlay (src/pic.asm). The view's
; window 2 closed again when the program returns, the program's own palette, and where a draw is going on.
INDRAW: db 0                    ; not 0: a program's draw is being called (K_VIEW then asks nothing)
V2OPEN: db 0                    ; window 2 is open (K_VDRAW): closed when the call returns
PALWIN: db 0                    ; the window + 1 whose palette it is, 0 none
PALNOW: db 0                    ; what is applied
PALBUF: ds 33                   ; entries 4-14

; window 2 shut: its width 0
v2close:ld a,2
        call winoff
        xor a
        ld (V2OPEN),a
        ret
; A = a chip window (2-7): shut; window 0 selected after
winoff: push af
        push bc
        ld c,a
        ld b,$53
        call setreg
        REG $54,2
        REG $55,0
        REG $53,0
        pop bc
        pop af
        ret

; after BREAK (recover): the chip stopped (a fill), no window left open
picrec: REG $52,0
        ld b,4
        ld a,2
.w:     call winoff
        inc a
        djnz .w
        xor a
        ld (INDRAW),a
        ld (V2OPEN),a
        ld a,(PWHO)             ; the stopped program's palette goes; another's stays
        inc a
        ld hl,PALWIN
        cp (hl)
        ret nz
        ld (hl),0
        ret

; the palette of the front window's program, or the desk's (entries 4-14 only: 0-3 and 15 stay)
palsync:ld a,(ZCNT)
        or a
        jr z,.std
        ld a,(ZLIST)
        inc a
        ld hl,PALWIN
        cp (hl)
        jr z,.go
.std:   xor a
.go:    ld hl,PALNOW
        cp (hl)
        ret z
        ld (hl),a
        ld hl,palette+12
        or a
        jr z,.send
        ld hl,PALBUF
.send:  REG $42,4
        ld a,$43
        out (SELECT),a
        ld bc,33*256+DATA
        otir
        ret

; HL = 48 bytes (RGB for entries 0-15), or 0 for none: applied while my window is in front. IX = my window.
K_PALETTE:
        ld a,h
        or l
        jr z,.none
        ld de,12
        add hl,de
        ld de,PALBUF
        ld bc,33
        ldir
        ld a,(PWHO)
        inc a
.set:   ld (PALWIN),a
        ld a,255
        ld (PALNOW),a
        jp palsync
.none:  ld a,(PWHO)             ; only the owner takes its palette away
        inc a
        ld hl,PALWIN
        cp (hl)
        ret nz
        xor a
        jr .set
