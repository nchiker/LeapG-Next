; Keys of a chord let go one at a time, and BREAK in a program behind (src/card.asm, src/desk.asm): resident part 2.

; C = a code: Z = a typing key, not a chord (right Ctrl, CAPS SHIFT + a digit or SPACE, arrows). Keeps C.
ktype:  ld a,c
        cp 176                  ; the PC's Delete
        jr z,.key
        cp 12
        jr z,.key
        cp 13
        jr z,.key
        cp 32
        ret c
        cp 127
        jr c,.key
        cp "a"+128
        ret c
        cp "z"+128+1
        jr c,.key
        or a
        ret
.key:   ld a,(HASKEYS)
        or a
        ret z
        ld a,$22
        call creg
        and 2                   ; right Ctrl: a shortcut, not typing
        ret

; C = the code of what is held: as if it had been pressed, and looked after
kspend: ld a,c
        ld (LASTKEY),a
        ld (CODEWAS),a
        ld a,(RAWK)
        ld (RAWWAS),a
        ret

; the desktop's loop, C = the code: Z = it is what is left of a chord put by in a card wait, and spent here
krej:   ld a,(RAWK)
        or a
        jr nz,.held
        ld (KREJ),a
        inc a
        ret
.held:  ld hl,KREJ
        cp (hl)
        ret nz
        call ktype
        ret nz
        call kspend
        xor a
        ret

; From the interrupt: BREAK has been held a second in a program's routine. The front one is stopped. One behind that is
; at the card keeps running: its card calls fail, so it is not unloaded with what it holds; held 4 s, it is stopped too.
bghold: ld a,(BCARD)
        or a
        jp z,recover
        ld a,(ZCNT)
        or a
        jr z,.behind
        ld a,(PWHO)
        ld hl,ZLIST
        cp (hl)
        jp z,recover
.behind:ld a,(BRKN)
        cp 240
        jp nc,recover
        ld a,2
        ld (BCARD),a
        ret
