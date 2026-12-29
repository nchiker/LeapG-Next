; The desktop as the owner left it, in LEAPG.CFG (version 2, docs/LOADING.md): "LG", 2, desk colour, the number of open
; windows, the number of entries, then 14 bytes each: the name (8; 1-3 and zeros for a built-in), x, y, h, w. The open
; ones come first, front first; the built-ins that are closed follow. Saved a few seconds after a change; read at start,
; and ignored whole if anything is wrong.
ENTLEN  equ 14
        ASSERT 6+ENTLEN*NWIN <= $100

dirty:  ld a,3
        ld (DIRTY),a
        ret

; C = seconds gone by: save when the last change is old enough
autosave:
        ld a,(DIRTY)
        or a
        ret z
        sub c
        jr z,.go
        jr c,.go
        ld (DIRTY),a
        ret
.go:    xor a
        ld (DIRTY),a
        ld hl,"G"*256+"L"
        ld (CFG),hl
        ld a,2
        ld (CFG+2),a
        ld a,(THEME)
        ld (CFG+3),a
        ld a,(ZCNT)
        ld (CFG+4),a
        ld (CFG+5),a
        ld de,CFG+6
        ld hl,ZLIST
        ld b,a
        or a
        jr z,.shut
.o:     ld a,(hl)
        inc hl
        push hl
        push bc
        call putent
        pop bc
        pop hl
        djnz .o
.shut:  xor a                   ; the closed built-ins keep their places
.c:     push af
        call winrec
        ld a,(ix+WIN_OPEN)
        or a
        jr nz,.cn
        pop af
        push af
        call putent
        ld hl,CFG+5
        inc (hl)
.cn:    pop af
        inc a
        cp NPROG
        jr c,.c
        ex de,hl
        ld de,CFG
        or a
        sbc hl,de
        ld b,h
        ld c,l                  ; the length
        ld hl,cfgname
        jp K_SAVE               ; a failure (no card) is let be

; A = window: its entry to DE
putent: push af
        cp NPROG
        jr nc,.name
        inc a
        ld (de),a
        inc de
        ld b,7
        xor a
.z:     ld (de),a
        inc de
        djnz .z
        jr .geo
.name:  call progrec
        inc hl
        inc hl
        inc hl
        ld bc,8
        ldir
.geo:   pop af
        call winrec
        push ix
        pop hl
        ld bc,6                 ; x, y, h, w
        ldir
        ret

loadcfg:ld hl,cfgname
        ld de,CFG
        ld bc,$100
        call K_LOAD
        ret c
        ld hl,5
        or a
        sbc hl,bc
        ret nc
        ld hl,(CFG)
        ld de,"G"*256+"L"
        or a
        sbc hl,de
        ret nz
        ld a,(CFG+2)
        cp 2
        ret nz
        ld a,(CFG+3)
        cp NTHEME
        ret nc
        ld a,(CFG+5)            ; entries
        cp NWIN+1
        ret nc
        ld d,a
        ld a,(CFG+4)            ; open: no more than entries
        ld e,a
        ld a,d
        cp e
        ret c
        ld l,d                  ; the length must be 6 + 14 * entries
        ld h,0
        add hl,hl
        ld e,l
        ld d,h                  ; 2n
        add hl,hl
        add hl,hl
        add hl,hl               ; 16n
        or a
        sbc hl,de
        ld de,6
        add hl,de
        or a
        sbc hl,bc
        ret nz
        ; every entry
        ld iy,CFG+6
        ld c,0                  ; the built-ins seen
        ld a,(CFG+5)
        or a
        jp z,.apply
        ld b,a
.g:     ld a,(iy+0)
        cp 33
        jr nc,.named
        or a                    ; a built-in: 1-NPROG, once, zeros after
        ret z
        cp NPROG+1
        ret nc
        ld d,a
        ld a,$80
.bit:   rlca
        dec d
        jr nz,.bit
        ld d,a
        and c
        ret nz
        ld a,c
        or d
        ld c,a
        ld a,(iy+1)
        or (iy+2)
        ret nz
        jr .geo
.named: push iy                 ; a name: letters, then zeros
        pop hl
        ld d,8
        ld e,0                  ; a zero seen
.ch:    ld a,(hl)
        inc hl
        or a
        jr z,.zero
        cp 33
        ret c
        cp 127
        ret nc
        cp "."
        ret z
        inc e
        dec e
        ret nz
        jr .nx
.zero:  ld e,1
.nx:    dec d
        jr nz,.ch
.geo:   bit 0,(iy+8)            ; x even
        ret nz
        ld l,(iy+12)            ; w >= 96, x + w <= 504
        ld h,(iy+13)
        ld de,96
        or a
        sbc hl,de
        ret c
        ld l,(iy+8)
        ld h,(iy+9)
        ld de,505
        or a
        sbc hl,de
        ret nc
        add hl,de
        ld e,(iy+12)
        ld d,(iy+13)
        add hl,de
        ret c
        ld de,505
        or a
        sbc hl,de
        ret nc
        ld a,(iy+10)            ; y >= 8, h >= 24, y + h <= 180
        cp 8
        ret c
        ld d,a
        ld a,(iy+11)
        cp 24
        ret c
        add a,d
        ret c
        cp 181
        ret nc
        ld de,ENTLEN
        add iy,de
        dec b
        jp nz,.g
.apply: ld a,(CFG+3)            ; all good
        ld (THEME),a
        xor a
        ld (ZCNT),a
.shut:  push af
        call winrec
        ld (ix+WIN_OPEN),0
        pop af
        inc a
        cp NPROG
        jr c,.shut
        ld a,(CFG+5)            ; back first, so that the front one comes last
.e:     or a
        jp z,settheme
        dec a
        ld (RIDX),a
        push af
        ld l,a
        ld h,0
        add hl,hl
        ld e,l
        ld d,h
        add hl,hl
        add hl,hl
        add hl,hl
        or a
        sbc hl,de               ; 14 * i
        ld de,CFG+6
        add hl,de
        ld a,(hl)
        cp 33
        jr nc,.lname
        dec a                   ; a built-in
        push af
        ld de,8
        add hl,de
        call winrec
        push ix
        pop de
        ld bc,6
        ldir
        pop bc                  ; B = window
        pop af                  ; A = entry
        push af
        ld hl,CFG+4
        cp (hl)
        jr nc,.next
        ld a,b
        push af
        call winrec
        ld (ix+WIN_OPEN),1
        pop af
        call zfront
        jr .next
.lname: pop af
        push af
        ld de,CFG+4             ; only open ones are loaded
        ex de,hl
        cp (hl)
        ex de,hl
        jr nc,.next
        ld de,PNAME
        ld bc,8
        ldir
        push hl
        call launch             ; a file that is gone is passed over (the line says so)
        pop hl
        jr c,.next
        push hl
        call winrec
        pop hl
        push ix
        pop de
        ld bc,6
        ldir
.next:  pop af
        jr .e

; the desk's colours: palette entry 1 the border (a quarter dark, three quarters light, as the pattern looks), 2 and 3
; the pattern's two
settheme:
        REG $42,1
        ld a,(THEME)
        ld e,a
        add a,a
        add a,a
        add a,a
        add a,e                 ; 9 bytes a colour
        ld e,a
        ld d,0
        ld hl,themes
        add hl,de
        ld a,$43
        out (SELECT),a
        ld bc,9*256+DATA
        otir
        ret

nexttheme:
        ld a,(THEME)
        inc a
        cp NTHEME
        jr c,.ok
        xor a
.ok:    ld (THEME),a
        call settheme
        jp dirty

NTHEME  equ 4
themes: db 87,131,183, 34,72,130, 104,150,200    ; blue
        db 93,153,125, 40,100,80, 110,170,140    ; green
        db 143,143,153, 90,90,100, 160,160,170   ; grey
        db 143,103,163, 90,50,110, 160,120,180   ; plum
cfgname:db "LEAPG.CFG",0
