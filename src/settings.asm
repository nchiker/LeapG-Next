; The desktop as the owner left it, in LEAPG.CFG: "LG", 1, desk colour, the open windows front first, and each
; window's place and size. Saved a few seconds after a change; read at start, and ignored whole if anything is wrong.
CFGLEN  equ 5+NWIN+6*NWIN
        ASSERT CFG+CFGLEN <= $F100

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
        ld a,1
        ld (CFG+2),a
        ld a,(THEME)
        ld (CFG+3),a
        ld a,(ZCNT)
        ld (CFG+4),a
        ld hl,ZLIST
        ld de,CFG+5
        ld bc,NWIN
        ldir
        ld ix,WINS
        ld b,NWIN
.w:     push bc
        push ix
        pop hl
        ld bc,6                 ; x, y, h, w
        ldir
        ld bc,16
        add ix,bc
        pop bc
        djnz .w
        ld hl,cfgname
        ld de,CFG
        ld bc,CFGLEN
        jp K_SAVE               ; a failure (no card) is let be

loadcfg:ld hl,cfgname
        ld de,CFG
        ld bc,CFGLEN
        call K_LOAD
        ret c
        ld hl,CFGLEN
        or a
        sbc hl,bc
        ret nz
        ld hl,(CFG)
        ld de,"G"*256+"L"
        sbc hl,de
        ret nz
        ld a,(CFG+2)
        cp 1
        ret nz
        ld a,(CFG+3)
        cp NTHEME
        ret nc
        ld a,(CFG+4)
        cp NWIN+1
        ret nc
        ld b,a                  ; the list: numbers in range, none twice
        ld c,0                  ; those seen
        ld hl,CFG+5
        or a
        jr z,.geo
.z:     ld a,(hl)
        inc hl
        cp NWIN
        ret nc
        inc a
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
        djnz .z
.geo:   ld iy,CFG+5+NWIN
        ld b,NWIN
.g:     bit 0,(iy+0)            ; x even
        ret nz
        ld l,(iy+4)             ; w >= 96, x + w <= 504
        ld h,(iy+5)
        ld de,96
        or a
        sbc hl,de
        ret c
        ld l,(iy+0)
        ld h,(iy+1)
        ld de,505
        or a
        sbc hl,de
        ret nc
        add hl,de
        ld e,(iy+4)
        ld d,(iy+5)
        add hl,de
        ld de,505
        sbc hl,de               ; (no carry from the add)
        ret nc
        ld a,(iy+2)             ; y >= 8, h >= 24, y + h <= 180
        cp 8
        ret c
        ld c,a
        ld a,(iy+3)
        cp 24
        ret c
        add a,c
        ret c
        cp 181
        ret nc
        ld de,6
        add iy,de
        djnz .g
        ; all good
        ld a,(CFG+3)
        ld (THEME),a
        ld hl,CFG+5+NWIN
        ld de,WINS
        ld b,NWIN
.cp:    push bc
        push de
        ld bc,6
        ldir
        pop de
        xor a
        push hl
        ld hl,9                 ; WIN_OPEN
        add hl,de
        ld (hl),a
        ld hl,16
        add hl,de
        ex de,hl
        pop hl
        pop bc
        djnz .cp
        xor a
        ld (ZCNT),a
        ld a,(CFG+4)
.open:  or a
        jr z,settheme
        dec a
        push af
        ld e,a
        ld d,0
        ld hl,CFG+5
        add hl,de
        ld a,(hl)
        push af
        call winrec
        ld (ix+WIN_OPEN),1
        pop af
        call zfront             ; the last in the list goes in first
        pop af
        jr .open

; the desk's two colours: palette entries 2 and 3
settheme:
        REG $42,2
        ld a,(THEME)
        ld e,a
        add a,a
        add a,e
        add a,a
        ld e,a
        ld d,0
        ld hl,themes
        add hl,de
        ld a,$43
        out (SELECT),a
        ld bc,6*256+DATA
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
themes: db 34,72,130, 104,150,200       ; blue
        db 40,100,80, 110,170,140       ; green
        db 90,90,100, 160,160,170       ; grey
        db 90,50,110, 160,120,180       ; plum
cfgname:db "LEAPG.CFG",0
