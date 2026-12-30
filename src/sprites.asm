; Pictures from a program's memory, and hardware sprites (Hardware-IDE docs/SCLD2_REGISTERS.md). Video memory is seen in
; slot 4, which is also program code, so bytes pass through VBUF in slot 7.
VBUF    equ $E600               ; 256 bytes
SHAPEB  equ 48                  ; video bank of sprite shapes 0-31

; GA x, y, w (pixels, even), h (screen lines); HL = the pixels, two a byte, w/2 bytes a line. x even. Clipped.
G_IMAGE:ld (ISRC),hl
        ld hl,(GA+4)
        srl h
        rr l
        ld (ISTRIDE),hl
        ld hl,(CX0)             ; left = max(x, CX0 made even)
        inc hl
        res 0,l
        ld de,(GA)
        call umax
        ld (ILEFT),hl
        ld hl,(GA)
        ld de,(GA+4)
        add hl,de
        ld de,(CX1)
        call umin
        res 0,l
        ld de,(ILEFT)
        or a
        sbc hl,de
        ret c
        ret z
        srl h
        rr l
        ld (ICOUNT),hl          ; bytes a line
        ld hl,(ILEFT)
        ld de,(GA)
        or a
        sbc hl,de
        srl h
        rr l
        ld de,(ISRC)
        add hl,de
        ld (ISRC),hl
        ld hl,(GA+2)
        add hl,hl
        ld (ILINE),hl
        ld bc,(GA+6)
        ld a,b
        or c
        ret z
        call vopen
        ld a,(OLD14)
        call .slot
        ld a,(OLD14)            ; the banks of slots 4-6: the DMA goes by bank, not by what the processor sees
        ld (IBANK),a
        ld a,$15
        out (SELECT),a
        in a,(DATA)
        ld (IBANK+1),a
        ld a,$16
        out (SELECT),a
        in a,(DATA)
        ld (IBANK+2),a
        ld bc,(GA+6)
.row:   push bc
        ld hl,(ILINE)
        ld de,(CY0)
        or a
        sbc hl,de
        jr c,.next
        ld hl,(ILINE)
        ld de,(CY1)
        or a
        sbc hl,de
        jr nc,.next
        call idma               ; pixels in $8000-$DFFF: one go, straight to the screen
        jr nc,.next
        ld hl,(ISRC)
        ld de,VBUF
        ld bc,(ICOUNT)
        ldir
        ld a,$E0
        call .slot
        ld hl,(ILINE)           ; the bank is line / 32, the place $8000 + (line & 31) * 256 + left / 2
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,$48
        out (SELECT),a
        ld a,h
        out (DATA),a
        ld hl,(ILEFT)
        srl h
        rr l
        ld e,l
        ld a,(ILINE)
        and 31
        or $80
        ld d,a
        ld hl,VBUF
        ld bc,(ICOUNT)
        ldir
        ld a,(OLD14)
        call .slot
.next:  ld hl,(ISRC)
        ld de,(ISTRIDE)
        add hl,de
        ld (ISRC),hl
        ld hl,(ILINE)
        inc hl
        ld (ILINE),hl
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,.row
        jp vclose
.slot:  ld e,a
        ld a,$14
        out (SELECT),a
        ld a,e
        out (DATA),a
        ret

; As G_IMAGE, but pixels of colour A are left as they are: the picture goes by DMA to picture 1's spare lines
; (ICLINE on) and the chip's see-through copy puts it on the screen. GA w even up to 512, h up to 64 lines; HL in
; $8000-$DFFF. Carry = refused (a bad size) and nothing drawn. Pixels the DMA cannot take (elsewhere) are drawn as
; G_IMAGE does, colour A too.
ICLINE  equ 320                 ; lines 320-383 (304-311 are Paint's pattern strip)
G_IMAGEK:
        ld (IKEY),a
        ld (ISRC),hl
        ld (IKSRC),hl
        ld hl,(GA+4)
        ld de,513
        or a
        sbc hl,de
        ccf
        ret c
        add hl,de
        srl h
        rr l
        ld a,h
        or l
        scf
        ret z
        ld (ICOUNT),hl
        ld hl,(GA+6)
        ld a,h
        or a
        scf
        ret nz
        ld a,l
        dec a
        cp 64
        ccf
        ret c
        inc a
        ld (IH),a
        ; nothing to upload for a box wholly outside the clip
        ld hl,(GA)
        ld de,(CX1)
        call less
        jp nc,.out
        ld de,(GA+4)
        add hl,de
        ex de,hl                ; DE = its right edge
        ld hl,(CX0)
        call less
        jp nc,.out
        ld hl,(GA+2)
        add hl,hl
        ld de,(CY1)
        call less
        jp nc,.out
        ld de,(GA+6)
        add hl,de
        ex de,hl
        ld hl,(CY0)
        call less
        jp nc,.out
        call G_SYNC             ; (the copy before this one may still be reading)
        ld a,$14
        out (SELECT),a
        in a,(DATA)
        ld (IBANK),a
        ld a,$15
        out (SELECT),a
        in a,(DATA)
        ld (IBANK+1),a
        ld a,$16
        out (SELECT),a
        in a,(DATA)
        ld (IBANK+2),a
        ld hl,PICC*32+ICLINE    ; (idma counts lines from the start of video memory: picture 1 begins at bank PICC)
        ld (ILINE),hl
        ld hl,0
        ld (ILEFT),hl
.row:   call idma
        jr c,.opaque
        ld hl,(ISRC)
        ld de,(ICOUNT)
        add hl,de
        ld (ISRC),hl
        ld hl,(ILINE)
        inc hl
        ld (ILINE),hl
        ld hl,IH
        dec (hl)
        jr nz,.row
        ld hl,0
        ld (SX),hl
        ld hl,ICLINE
        ld (SY),hl
        ld hl,(GA)
        ld (RX),hl
        ld hl,(GA+2)
        add hl,hl
        ld (RY),hl
        ld hl,(GA+4)
        ld (RW),hl
        ld hl,(GA+6)
        ld (RH),hl
        ld a,(IKEY)
        ld e,$81
        call tail
        ld a,6
        ld (CMDB),a
        call blit
.out:   or a
        ret
; the DMA cannot: drawn all the same, see-through colour and all
.opaque:ld hl,(IKSRC)
        call G_IMAGE
        or a
        ret

; The line at ISRC (ICOUNT bytes) to screen line ILINE from ILEFT by DMA, a go for each 8K bank it lies in. Carry = not
; done, or not all (not in slots 4-6, or no added memory there): the caller copies it through VBUF.
idma:   ld hl,(ISRC)
        ld a,h
        cp $80
        ret c
        ld de,(ICOUNT)
        ld (ILEN),de
        add hl,de
        ret c                   ; past the end of the memory
        ld de,$E001
        sbc hl,de               ; (carry is clear)
        ccf
        ret c
        ld a,1                  ; from added memory to video memory
        ld (DMAD),a
        inc a
        ld (DMAD+4),a
        ld hl,(ILEFT)
        srl h
        rr l
        ld a,l
        ld (DMAD+5),a
        ld hl,(ILINE)
        ld (DMAD+6),hl
        xor a
        ld (DMAD+10),a
        ld (DMAD+11),a
        ld hl,(ISRC)
.go:    ld a,h                  ; the slot: (address / 8192) - 4
        rlca
        rlca
        rlca
        and 3
        ld e,a
        ld d,0
        push hl
        ld hl,IBANK
        add hl,de
        ld c,(hl)
        pop hl
        ld a,c
        cp NBANK
        ccf
        ret c
        ld a,l
        ld (DMAD+1),a
        ld a,c                  ; bank * 8192 + the place in it
        rrca
        rrca
        rrca
        ld b,a
        and $E0
        ld e,a
        ld a,h
        and $1F
        or e
        ld (DMAD+2),a
        ld a,b
        and $1F
        ld (DMAD+3),a
        push hl
        ld a,h                  ; the part: what is left, or to the bank's end
        and $1F
        ld d,a
        ld e,l
        ld hl,$2000
        or a
        sbc hl,de
        ld de,(ILEN)
        call umin
        ld (DMAD+8),hl
        push hl
        call dmarun
        pop de                  ; DE = the part
        pop hl
        ret c
        add hl,de
        push hl
        ld hl,(ILEN)
        or a
        sbc hl,de
        ld (ILEN),hl
        ld a,h
        or l
        ld hl,(DMAD+5)          ; (the target on by the part: under a line)
        add hl,de
        ld (DMAD+5),hl
        pop hl
        jr nz,.go
        or a
        ret
; A = shape 0-31, HL = 256 bytes, 16 x 16, a byte a pixel; colour 1 is see-through
G_SHAPE:and 31
        push af
        ld de,VBUF
        ld bc,256
        ldir
        call vopen
        REG $48,SHAPEB
        pop af
        add a,$80
        ld d,a
        ld e,0
        ld hl,VBUF
        ld bc,256
        ldir
        jp vclose

; IX = window record, A = sprite 0-15, HL = x and B = y (units) inside the window, C = shape, D = 1 to show, 0 to hide.
; Done only for the front window's program; a sprite not wholly inside the contents is hidden. Written to the records'
; shadow (after the pointer's two, so the pointer is on top); the interrupt sends it.
K_SPRITE:
        and 15
        add a,2
        ld e,a
        ld a,(ZCNT)
        or a
        ret z
        ld a,(PWHO)
        push hl
        ld hl,ZLIST
        cp (hl)
        pop hl
        ret nz
        dec d
        jr nz,.hide
        inc d
        ld a,h                  ; 2 <= x <= w - 18
        or a
        jr nz,.x1
        ld a,l
        cp 2
        jr c,.hide
.x1:    push hl
        push de
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ex de,hl
        push bc
        ld bc,-18
        add hl,bc
        pop bc
        or a
        sbc hl,de
        pop de
        pop hl
        jr c,.hide
        ld a,b                  ; 12 <= y <= h - 9
        cp 12
        jr c,.hide
        ld a,(ix+WIN_H)
        sub 9
        cp b
        jr c,.hide
        jr .write
.hide:  ld d,0
.write: push de                 ; D = shown
        ld d,(ix+WIN_X+1)
        ld a,e                  ; the sprite
        ld e,(ix+WIN_X)
        add hl,de
        push hl                 ; x on the screen
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,SPR
        add hl,de
        pop de
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,(ix+WIN_Y)
        add a,b
        add a,a                 ; units to lines
        ld (hl),a
        inc hl
        ld a,0
        adc a,a
        ld (hl),a
        inc hl
        ld (hl),c
        inc hl
        pop de
        ld (hl),d
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        ld a,1
        ld (SDIRTY),a
        ret

; every program's sprite gone: the front window is changing
sprites_off:
        push af
        push bc
        push de
        push hl
        ld hl,SPR+16
        ld de,SPR+17
        ld bc,(SPRN-2)*8-1
        ld (hl),0
        ldir
        ld a,1
        ld (SDIRTY),a
        pop hl
        pop de
        pop bc
        pop af
        ret
