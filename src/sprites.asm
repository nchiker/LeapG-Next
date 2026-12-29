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
