; The two test programs of phase 2a: one source, assembled twice. Each counts the keys it is given and the seconds its
; window has been open, in its own data bank.
KEYS    equ $C000
SECONDS equ $C002
BUF     equ $C004
WINP    equ $C010               ; the window being drawn (the drawing calls use IX)

        MACRO COUNTER name, words
        org $8000
        jp .init
        jp .draw
        jp .key
        jp .tick
.init:  ret
.draw:  ld (WINP),ix
        xor a
        call G_SETPAIR
        ld hl,(KEYS)
        ld de,BUF
        call K_NUM
        ld hl,.keys
        ld b,.keys_-.keys
        ld c,14
        call .label
        ld hl,(SECONDS)
        ld de,BUF
        call K_NUM
        ld hl,.secs
        ld b,.secs_-.secs
        ld c,24
        call .label
        ld hl,.own
        ld b,.own_-.own
        ld c,38
        call .line
        ld hl,.l2
        ld b,.l2_-.l2
        ld c,48
        call .line
        ld hl,.l3
        ld b,.l3_-.l3
        ld c,58
        jp .line
; HL = text, B = length, C = units below the window's top: at its left edge + 12
.line:  ld ix,(WINP)
        ld (GA+4),hl
        ld a,b
        ld (GA+6),a
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld de,12
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,c
        ld l,a
        ld h,0
        ld (GA+2),hl
        jp G_TEXTC
.label: call .line              ; then the number after it
        ld (GA),hl
        ld hl,BUF
        ld (GA+4),hl
        ld a,5
        ld (GA+6),a
        jp G_TEXTC
.key:   ld hl,(KEYS)
        inc hl
        ld (KEYS),hl
        jr .number14
.tick:  or a
        ret z
        ld e,a
        ld d,0
        ld hl,(SECONDS)
        add hl,de
        ld (SECONDS),hl
        ld b,24
        ld c,32
        jr .dirty
.number14:
        ld b,14
        ld c,22
.dirty: ld hl,2
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        jp K_INVWIN
.keys:  db "Keys given to me: "
.keys_:
.secs:  db "Seconds open: "
.secs_:
.own:   db words
.own_:
.l2:    db "The quick brown fox jumps over the lazy dog."
.l2_:
.l3:    db "Sphinx of black quartz, judge my vow. 0123456789"
.l3_:
        ASSERT $ <= $C000
        ds $C000-$,0
        SAVEBIN name,$8000,$4000
        ENDM

        MODULE one
        COUNTER "build/desk/prog0.bin", "This window is the first program's."
        ENDMODULE
        MODULE two
        COUNTER "build/desk/prog1.bin", "And this is the second's, with its own memory."
        ENDMODULE
