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
        jp z,x_savecfg
        jp c,x_savecfg
        ld (DIRTY),a
        ret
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
