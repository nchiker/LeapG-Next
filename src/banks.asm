; Bigger programs (API 12, docs/LOADING.md): a file read in pieces, the clipboard's bank, a program's pages (K_BANK,
; K_MOVE) and the DMA (Hardware-IDE docs/DMA.md). The DMA is never used by the interrupt, which puts $27 back.
LXHEAD  equ 57
LX_CODE equ 53                  ; in an "LX" header: code pages, data pages, the base image's length (word)
LX_LEN  equ 55
        ASSERT (PAGES&255) == 0 && NWIN*NPAGE <= 256

; The variables, in slot 3 with the code
LHEAD:  ds LXHEAD               ; the header of the file being loaded
LGOT:   dw 0                    ; bytes of it read
LWIN:   db 0                    ; the window being filled
LNC:    dw 0                    ; its code pages, data pages
LTAIL:  db 0
MVS:    ds 3                    ; K_MOVE: 3 bytes a position
MVD:    ds 3
MVLEN:  dw 0
MVSL:   dw 0                    ; each end's list of banks
MVDL:   dw 0
MVRUN:  dw 0
DMAD:   ds 12                   ; the DMA's 12 bytes

; ---- a file read in pieces -----------------------------------------------------------------------------------------
; HL = name: opened for reading. Carry = could not (absent, no card, or one is open already).
K_ROPEN:ld e,1
        call fopen
        ret c
        ld a,2
        ld (FOPEN),a
        ret
; DE = a buffer, BC = the bytes wanted: BC = those read, fewer only at the end of the file. Carry = failed, and the file
; is given up (or none is open for reading).
K_READ: ld (BUFP),de
        ld (LEFT),bc
        ld bc,0
        ld (GOT),bc
        ld a,(FOPEN)
        cp 2
        scf
        ret nz
.l:     ld hl,(LEFT)
        ld a,h
        or l
        jr z,.done
        call cwait
        jr c,.fail
        call avail              ; DE = bytes ready
        ld a,d
        or e
        jr nz,.some
        ld a,$C1
        call creg
        and ST_EOF
        jr z,.l
.done:  ld bc,(GOT)
        or a
        ret
.some:  call piece              ; B = how many of them are wanted (0 = 256); the rest wait in the part
        ld a,$C7
        out (SELECT),a
        ld c,DATA
        ld hl,(BUFP)
        inir
        ld (BUFP),hl
        jr .l
.fail:  call fdrop
        ld bc,(GOT)
        scf
        ret
; Carry = none was open for reading, or the card failed
K_RCLOSE:
        ld a,(FOPEN)
        cp 2
        scf
        ret nz
        jp fclose

; ---- the clipboard, in a bank of its own, shown in slot 2 (where an overlay is) while it is copied -------------------
; HL = bytes, BC = how many
K_CLIPPUT:
        push hl
        ld hl,CLIPMAX
        or a
        sbc hl,bc
        jr nc,.fits
        ld bc,CLIPMAX
.fits:  pop hl
        ld (CLIPLEN),bc
        ld a,b
        or c
        ret z
        ld de,$4000
        jr clipcopy
; HL = buffer, BC = its size: BC = bytes copied
K_CLIPGET:
        ex de,hl
        ld hl,(CLIPLEN)
        push hl
        or a
        sbc hl,bc
        pop hl
        jr nc,.all
        ld b,h
        ld c,l
.all:   ld a,b
        or c
        ret z
        push bc
        ld hl,$4000
        call clipcopy
        pop bc
        ret
; ldir with the clipboard's bank in slot 2; what was there is shown again (BREAK's way out shows SYS)
clipcopy:
        ld a,(OVBANK)
        push af
        ld a,CLIPBNK
        call ovmap
        ldir
        pop af
        jp ovmap

; ---- a program's pages ---------------------------------------------------------------------------------------------
; A = window: HL = its entry in PAGES. Keeps BC, DE.
pagerec:add a,a
        add a,a
        add a,a
        add a,a
        ld l,a
        ld h,PAGES/256
        ret
; A = window: B = how many pages it has, HL = its entry
pagecount:
        call pagerec
        push hl
        ld b,0
.c:     ld a,(hl)
        or a
        jr z,.n
        inc hl
        inc b
        ld a,b
        cp NPAGE
        jr c,.c
.n:     pop hl
        ret

; A = one of my pages: shown in slot 5 ($A000-$BFFF) until my routine returns; 255 = my own code there again.
; Carry = I have no such page (slot 5 as it was).
K_BANK: ld c,a
        ld a,(PWHO)
        ld e,a
        ld a,c
        cp 255
        jr z,.base
        ld a,e
        call pagecount
        ld a,c
        cp b
        ccf
        ret c
        add a,l
        ld l,a
        jr .show
.base:  ld a,e
        call progrec
        inc hl
.show:  ld a,(hl)
; A = a bank: in slot 5
show5:  ld c,a
        ld b,$15
        call setreg
        or a
        ret

; HL = db from page : dw from : db to page : dw to : dw length. A page and an offset in it (0-8191; the length may run
; on into the pages after it), or page 255 and an address of mine, $8000-$DFFF (my own banks, whatever slot 5 shows).
; Overlaps come out as if all had been read first. Carry = refused (not all mine; nothing moved) or the DMA failed.
K_MOVE: ld de,MVS               ; the block, kept
        ld bc,3
        ldir
        ld de,MVD
        ld c,3
        ldir
        ld de,MVLEN
        ld c,2
        ldir
        ld ix,MVS
        call mvend
        ret c
        ld (MVSL),de
        ld ix,MVD
        call mvend
        ret c
        ld (MVDL),de
        ld hl,(MVLEN)
        ld a,h
        or l
        ret z
        ; downwards only if the target starts inside the source, in the same memory
        ld hl,(MVSL)
        or a
        sbc hl,de
        jr nz,.up
        ld hl,(MVD)             ; to - from
        ld de,(MVS)
        or a
        sbc hl,de
        ld a,(MVD+2)
        ld b,a
        ld a,(MVS+2)
        ld c,a
        ld a,b
        sbc a,c
        jr c,.up                ; to below from
        or a
        jr nz,.up               ; 64K apart or more: further than any length
        ld a,h
        or l
        ret z                   ; onto itself
        ld de,(MVLEN)
        sbc hl,de               ; (carry is clear)
        jr c,.down
.up:    ld ix,MVS               ; run = the least of what is left and what is left of each end's bank
        call torun              ; HL = 8192 - the offset
        ex de,hl
        ld hl,(MVLEN)
        call umin
        push hl
        ld ix,MVD
        call torun
        pop de
        call umin
        ld (MVRUN),hl
        call mvdma
        ret c
        ld ix,MVS
        call mvadd
        ld ix,MVD
        call mvadd
        call mvtook
        jr nz,.up
        or a
        ret
.down:  ld ix,MVS               ; both ends to past the last byte
        ld de,(MVLEN)
        call adde
        ld ix,MVD
        call adde
.d:     ld ix,MVS
        call inrun              ; HL = the bytes of the bank below the position (1-8192)
        ex de,hl
        ld hl,(MVLEN)
        call umin
        push hl
        ld ix,MVD
        call inrun
        pop de
        call umin
        ld (MVRUN),hl
        ld ix,MVS
        call mvsub
        ld ix,MVD
        call mvsub
        call mvdma
        ret c
        call mvtook
        jr nz,.d
        or a
        ret
; take the run from what is left: Z = none left
mvtook: ld hl,(MVLEN)
        ld de,(MVRUN)
        or a
        sbc hl,de
        ld (MVLEN),hl
        ret
; IX = a position (3 bytes): HL = 8192 - (it mod 8192)
torun:  ld a,(ix+1)
        and $1F
        ld d,a
        ld e,(ix+0)
        ld hl,$2000
        or a
        sbc hl,de
        ret
; HL = ((it - 1) mod 8192) + 1
inrun:  ld l,(ix+0)
        ld a,(ix+1)
        ld h,a
        dec hl
        ld a,h
        and $1F
        ld h,a
        inc hl
        ret
mvadd:  ld de,(MVRUN)
adde:   ld a,(ix+0)
        add a,e
        ld (ix+0),a
        ld a,(ix+1)
        adc a,d
        ld (ix+1),a
        ret nc
        inc (ix+2)
        ret
mvsub:  ld de,(MVRUN)
        ld a,(ix+0)
        sub e
        ld (ix+0),a
        ld a,(ix+1)
        sbc a,d
        ld (ix+1),a
        ret nc
        dec (ix+2)
        ret

; IX = an end as given (page, offset): checked against MVLEN, and made a position from the start of its memory (3 bytes,
; low first). DE = that memory's list of banks. Carry = not mine.
mvend:  ld a,(ix+0)
        cp 255
        ld l,(ix+1)
        ld h,(ix+2)
        jr nz,.page
        ; an address: $8000 <= it, it + length <= $E000
        ld de,$8000
        or a
        sbc hl,de
        ret c
        push hl                 ; the position
        ld de,(MVLEN)
        add hl,de
        jr c,.no
        ld de,$6000
        ex de,hl
        sbc hl,de               ; (carry is clear)
        jr c,.no
        pop hl
        ld (ix+0),l
        ld (ix+1),h
        ld (ix+2),0
        ld a,(PWHO)
        call progrec
        ex de,hl
        or a
        ret
.page:  ld c,a                  ; C = the page
        ld a,h
        cp $20
        ccf
        ret c                   ; the offset is inside the page
        push hl
        ld a,(PWHO)
        call pagecount          ; B = pages, HL = the list
        ex de,hl
        pop hl
        ld a,c
        cp b
        ccf
        ret c
        ; position = page * 8192 + offset, as A:HL
        ld a,c
        rrca
        rrca
        rrca
        ld c,a
        and $E0
        or h
        ld h,a
        ld a,c
        and $1F
        ld (ix+0),l
        ld (ix+1),h
        ld (ix+2),a
        ; its end no further than pages * 8192
        push de
        ld de,(MVLEN)
        add hl,de
        adc a,0
        ex de,hl                ; A:DE = the end
        ld c,a
        ld a,b
        rrca
        rrca
        rrca
        ld b,a
        and $E0
        ld h,a
        ld l,0
        ld a,b
        and $1F                 ; A:HL = the limit
        or a
        sbc hl,de
        sbc a,c
        pop de
        ret                     ; carry = past it
.no:    pop hl
        scf
        ret

; IX = a position, DE = its list: A HL = where that is in added memory (24 bits: A the top)
mvphys: ld a,(ix+1)             ; which bank: the position / 8192
        rlca
        rlca
        rlca
        and 7
        ld l,a
        ld a,(ix+2)
        add a,a
        add a,a
        add a,a
        add a,l
        ld l,a
        ld h,0
        add hl,de
        ld c,(hl)               ; the bank
        ld a,c
        rrca
        rrca
        rrca
        ld b,a
        and $E0
        ld h,a
        ld a,(ix+1)
        and $1F
        or h
        ld h,a
        ld l,(ix+0)
        ld a,b
        and $1F
        ret
; the DMA moves MVRUN bytes from MVS to MVD
mvdma:  ld ix,MVS
        ld de,(MVSL)
        call mvphys
        ld (DMAD+1),hl
        ld (DMAD+3),a
        ld ix,MVD
        ld de,(MVDL)
        call mvphys
        ld (DMAD+5),hl
        ld (DMAD+7),a
        ld hl,(MVRUN)
        ld (DMAD+8),hl
        ld a,1                  ; from added memory
        jr dmago
; A = a bank: filled with zeros. Carry = the DMA refused.
dmazero:ld c,a
        rrca
        rrca
        rrca
        ld b,a
        and $E0
        ld h,a
        ld l,0
        ld (DMAD+5),hl
        ld a,b
        and $1F
        ld (DMAD+7),a
        ld hl,0                 ; the value
        ld (DMAD+1),hl
        ld (DMAD+2),hl
        ld hl,$2000
        ld (DMAD+8),hl
        ld a,4                  ; from: fill
; A = the source's place; the rest of DMAD filled: to added memory, under 64K. Carry = refused.
dmago:  ld (DMAD),a
        ld a,1
        ld (DMAD+4),a
        xor a
        ld (DMAD+10),a
        ld (DMAD+11),a
        REG $F2,0
        ld a,$F3
        out (SELECT),a
        ld hl,DMAD
        ld bc,12*256+DATA
        otir
.go:    REG $F1,1
        in a,(DATA)             ; $F1 is still selected: bit 0 more, bit 1 error
        bit 1,a
        scf
        ret nz
        rra
        jr c,.go
        or a
        ret
