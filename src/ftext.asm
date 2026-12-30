; G_FTEXT and G_FTEXTW (docs/API7.md): text in four sizes, bold, underline, italic, inverse. The glyphs are in command
; banks of the set (tools/ffonts.mjs), read where slot 1 shows them; nothing of them is copied at boot. While a command
; bank is shown slot 1 does not hold the kernel, so the code that reads it is here, below $2000, and the interrupt puts
; the bank away while it runs (it keeps register $32). The chip fills the paper; the processor writes the ink (the chip has no command
; for letters of these sizes).
FT_BOLD equ 4
FT_ULINE equ 8
FT_ITAL equ 16
FT_INV  equ 32
FT_BARE equ 64                  ; no paper: the ink only, over what is there
CMDBANK equ $32                 ; the register of the command hardware: the bank over slot 1, $FF = none

; A = the font
G_FTEXT:ld c,0                  ; the ink: black
        bit 5,a
        jr z,.ink
        ld c,$FF                ; white
.ink:   ld b,a
        ld a,c
        ld (FINK),a
        ld a,b
; as G_FTEXT, FINK already set (the kernel's grey rows)
ftext:  ld (FSTYLE),a
        call fface
        ld hl,fglyph
        ld (FHOOK),hl
; and as ftext with the face set up already, FHOOK its letters' routine (src/txt.asm)
ftextin:
        ld a,(GA+6)             ; the string, put by: it is where slot 4 will be video memory
        ld (FCNT),a
        or a
        jr z,.copied
        ld c,a
        ld b,0
        ld hl,(GA+4)
        ld de,VBUF
        ldir
.copied:
        ld hl,VBUF
        call fsum               ; HL = the width
        ld (FWID),hl
        ld de,(GA)
        ld (FPEN),de
        add hl,de
        ld (FEND),hl
        ld hl,(GA+2)
        add hl,hl
        ld (FTOP),hl
; the rows that show: FR0 to FR1
        ex de,hl                ; DE = the top line
        ld hl,(CY0)
        ld bc,0
        call fclamp             ; A = CY0 - top, held to 0..height
        ld (FR0),a
        ld hl,(CY1)
        call fclamp
        ld (FR1),a
        ld hl,FR0
        sub (hl)
        jr z,.done
        jr c,.done
        ld (FRN),a
        ld a,(FSTYLE)
        and FT_BARE
        jr nz,.bare
        ld a,(FWID)
        ld hl,FWID+1
        or (hl)
        jr z,.done
        ld a,(CURCOL)           ; the paper, by the chip; the caller's colour is put back
        push af
        ld a,(FSTYLE)
        and FT_INV
        ld a,15
        jr z,.paper
        ld a,8                  ; the selection blue
.paper: call G_SETCOL
        ld hl,(GA)
        ld (RX),hl
        ld hl,(FTOP)
        ld (RY),hl
        ld hl,(FWID)
        ld (RW),hl
        ld a,(FH)
        ld l,a
        ld h,0
        ld (RH),hl
        call box
        pop af
        call G_SETCOL
.bare:  ld a,(FCNT)
        or a
        jr z,.done
        call vopen
        ld a,$FF
        ld (FVB),a
        ld hl,VBUF
.letter:push hl
        ld a,(hl)
        call glyph
        call fhook
        pop hl
        inc hl
        ld a,(FCNT)
        dec a
        ld (FCNT),a
        jr nz,.letter
        call vclose
.done:  ld hl,(FEND)
        ret
fhook:  ld hl,(FHOOK)
        jp (hl)

; A = the font: HL = the width of GA's string
G_FTEXTW:
        ld (FSTYLE),a
        call fface
ftextwin:
        ld hl,(GA+4)
        ld a,(GA+6)
        ld (FCNT),a
; HL = a string of FCNT: HL = the sum of its advances (FCNT kept)
fsum:   ex de,hl
        ld hl,0
        ld a,(FCNT)
        or a
        ret z
        ld b,a
.c:     ld a,(de)
        inc de
        call glyph
        push hl
        call fadvance
        pop hl
        add a,l
        ld l,a
        jr nc,.n
        inc h
.n:     djnz .c
        ret

; A = glyph: A = its advance in the face
fadvance:
        ld hl,(FWTAB)
        add a,l
        ld l,a
        jr nc,.a
        inc h
.a:     ld a,(hl)
        ret

; the face of FSTYLE: its record to FACE, its advances to FWTAB
fface:  ld a,(FSTYLE)
        and 3
        add a,a
        ld b,a
        ld a,(FSTYLE)
        and FT_BOLD
        ld a,b
        jr z,.r
        inc a
.r:     push af
        ld b,a
        ld hl,fwidths
        ld de,96
        inc b
        jr .w1
.w:     add hl,de
.w1:    djnz .w
        ld (FWTAB),hl
        pop af
        add a,a                 ; 10 bytes a record
        ld l,a
        add a,a
        add a,a
        add a,l
        ld l,a
        ld h,0
        ld de,faces
        add hl,de
        ld de,FACE
        ld bc,10
        ldir
        ret

; HL = a clip line, DE = the text's top: A = HL - DE held to 0..height. Keeps DE.
fclamp: or a
        sbc hl,de
        bit 7,h
        jr z,.p
        xor a
        ret
.p:     ld a,h
        or a
        ld a,(FH)
        ret nz
        cp l
        ret c
        ld a,l
        ret

; HL = a pixel column of the mask (signed, from BX): A = it held to 0..24
fcol:   ld de,(FBX)
        or a
        sbc hl,de
        bit 7,h
        jr z,.p
        xor a
        ret
.p:     ld a,h
        or a
        ld a,24
        ret nz
        cp l
        ret c
        ld a,l
        ret

; B = from, C = to (0..24): HLB.. the 24 pixels from..to-1 set, to FM, DE points at it (3 bytes, leftmost first)
frange: push de
        ld a,b
        call .from
        ld (FM),hl
        ld (FM+2),a
        ld a,c
        call .from
        cpl
        ld c,a
        ld a,l
        cpl
        ld l,a
        ld a,h
        cpl
        ld h,a
        ld a,(FM)
        and l
        ld (FM),a
        ld a,(FM+1)
        and h
        ld (FM+1),a
        ld a,(FM+2)
        and c
        ld (FM+2),a
        pop de
        ret
; A = n: pixels n..23 set: L = the first byte, H the second, A the third
.from:  ld hl,$FFFF
        ld e,$FF
        or a
        jr z,.out
        ld d,a
.s:     srl l
        rr h
        rr e
        dec d
        jr nz,.s
.out:   ld a,e
        ret

; A = glyph: drawn at FPEN, which moves on
fglyph:
fletter:ld (FG),a
        call fadvance
        ld (FADV),a
        ld e,a
        ld d,0
        ld hl,(FPEN)
        ld (FPEN0),hl
        push hl
        add hl,de
        ld (FPEN),hl
        pop hl
; x0 = pen - lean
        ld a,(FSTYLE)
        and FT_ITAL
        jr z,.up
        ld a,(FK)
        ld e,a
        or a
        sbc hl,de
.up:    call fpos
        ret c                   ; wholly outside
; the rows FR0..FR1-1 of the glyph from its bank
        ld a,(FG)
        ld e,a
        ld d,0
        ld hl,0
        ld a,(FSTR)
        ld b,8
.mul:   add hl,hl
        rla
        jr nc,.m0
        add hl,de
.m0:    djnz .mul
        ld de,(FADDR)
        add hl,de
        ld a,(FROWB)
        dec a
        ld a,(FR0)
        jr z,.one
        add a,a
.one:   ld e,a
        ld d,0
        add hl,de
        ld a,(FRN)
        ld c,a
        ld b,0
        ld a,(FROWB)
        dec a
        jr z,.len
        sla c
.len:   ld a,(FBANK)
        call fload
; each row
        ld a,(FR0)
        ld (FROW),a
        ld a,(FRN)
        ld iyl,a
        ld hl,(FROWB)          ; (one byte or two)
        ld h,0
        ld (FSTRD),hl
        ld ix,GBUF
; IYL rows from row FROW: IX their bytes (FROWB of them, 1 or 2), FSTRD from one row to the next
frows:
.row:   ld h,(ix+0)
        ld l,0
        ld a,(FROWB)
        dec a
        jr z,.r1
        ld l,(ix+1)
.r1:    ld de,(FSTRD)
        add ix,de
        ld a,(FSMEAR)
        or a
        jr z,.ns
        ld d,h
        ld e,l
        srl d
        rr e
        ld a,h
        or d
        ld h,a
        ld a,l
        or e
        ld l,a
.ns:    ld c,0                  ; HLC: 24 pixels from BX
        ld a,(FSTYLE)
        and FT_ITAL
        jr z,.noit
        ld a,(FROW)             ; (height - 1 - row) / 4
        ld e,a
        ld a,(FH)
        dec a
        sub e
        rrca
        rrca
        and 63
.noit:  ld e,a
        ld a,(FODD)
        add a,e
        jr z,.shifted
        ld b,a
.sh:    srl h
        rr l
        rr c
        djnz .sh
.shifted:
        ld a,(FSTYLE)
        and FT_ULINE
        jr z,.noul
        ld a,(FUROW)
        ld e,a
        ld a,(FROW)
        sub e
        jr c,.noul
        ld e,a
        ld a,(FUTH)
        dec a
        cp e
        jr c,.noul
        ld a,(FUL)
        or h
        ld h,a
        ld a,(FUL+1)
        or l
        ld l,a
        ld a,(FUL+2)
        or c
        ld c,a
.noul:  ld a,(FCLIP)
        and h
        ld h,a
        ld a,(FCLIP+1)
        and l
        ld l,a
        ld a,(FCLIP+2)
        and c
        ld c,a
        or h
        or l
        jr z,.next
        push hl
        ld a,(FROW)             ; the line = top + row
        ld e,a
        ld d,0
        ld hl,(FTOP)
        add hl,de
        ld a,l
        and 31
        or $80
        ld d,a                  ; D = its place in the bank
        add hl,hl
        add hl,hl
        add hl,hl               ; H = line / 32
        ld a,(FVB)
        cp h
        jr z,.same
        ld a,h
        ld (FVB),a
        ld a,$48
        out (SELECT),a
        ld a,h
        out (DATA),a
.same:  ld hl,(FBX)
        sra h
        rr l
        ld e,l                  ; DE = the byte of BX (before the line's start wraps: its pixels are masked off)
        pop hl
        ld a,(FINK)
        ld b,a
.px:    ld a,h
        and $C0
        jr z,.skip
        cp $C0
        jr nz,.half
        ld a,b
        ld (de),a
        jr .skip
.half:  cp $80
        ld a,(de)
        jr nz,.right
        xor b
        and $0F
        xor b
        ld (de),a
        jr .skip
.right: xor b
        and $F0
        xor b
        ld (de),a
.skip:  inc e
        sla c
        rl l
        rl h
        sla c
        rl l
        rl h
        ld a,h
        or l
        or c
        jr nz,.px
.next:  ld hl,FROW
        inc (hl)
        dec iyl
        jp nz,frows
        ret

; HL = the leftmost pixel of the 24 that are drawn from (FBX = it made even, FODD): their clip to FCLIP, and the
; underline (from FPEN0 to FPEN) to FUL. Carry = wholly clipped away.
fpos:   ld a,l
        and 1
        ld (FODD),a
        res 0,l
        ld (FBX),hl
; the clip, as a mask of the 24 pixels from BX
        ld hl,(CX0)
        call fcol
        ld b,a
        push bc
        ld hl,(CX1)
        call fcol
        pop bc
        ld c,a
        cp b
        jr z,.none              ; wholly outside
        ret c
        call frange
        ld hl,(FM)
        ld (FCLIP),hl
        ld a,(FM+2)
        ld (FCLIP+2),a
; the underline: the whole advance, never leaning
        ld a,(FSTYLE)
        and FT_ULINE
        ret z                   ; (carry clear)
        ld hl,(FPEN0)
        call fcol
        ld b,a
        push bc
        ld hl,(FPEN)
        call fcol
        pop bc
        ld c,a
        call frange
        ld hl,(FM)
        ld (FUL),hl
        ld a,(FM+2)
        ld (FUL+2),a
        or a
        ret
.none:  scf
        ret

; A = command bank, HL = an address in it as slot 1 shows it, BC = a length: to GBUF. Interrupts stay on.
fload:  ld de,GBUF
; the same to DE
floadto:push af
        ld a,CMDBANK
        out (SELECT),a
        pop af
        out (DATA),a
        ldir
        ld a,CMDBANK
        out (SELECT),a
        ld a,$FF
        out (DATA),a
        ret
        ASSERT $ <= $2000       ; a command bank covers slot 1
faces:  INCLUDE "build/ffont.inc"
fwidths:INCBIN "build/fwidth.bin"
