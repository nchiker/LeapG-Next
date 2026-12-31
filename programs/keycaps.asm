; Key Caps: the user's own PC keyboard (USB, US layout): what each key gives on this machine, the keys that are held
; lit, and what has been typed. All drawing is by the chip. Built from api.inc alone.
; What the machine sees of the keyboard (the FPGA's key table, Hardware-IDE fpga/PICO_BRIDGE.md and ts_hidkeys.v, with
; the desktop's $24 = 1): letters, digits, Enter, Space press the 2068's keys (port $FE); a shifted digit is SYMBOL
; SHIFT and a key; either Shift is CAPS SHIFT; left Ctrl is SYMBOL SHIFT; Esc is CAPS SHIFT + SPACE and Delete CAPS
; SHIFT + 0; the rest are bits of the new-keys registers $20-$23 and press nothing.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"

SELECT  equ $27
DATA    equ $2F
NROWS   equ 13                  ; 8 half rows, then $20-$23, then what is worked out from them (V_*)
VROW    equ 12
V_SHIFT equ 1                   ; a PC Shift is held
V_CTRL  equ 2                   ; left Ctrl
V_ESC   equ 4
V_DEL   equ 8
F_GREY  equ 7                   ; a cap's flags: grey in plane 0, 1, 2 (bits 0-2)
TMAX    equ 40                  ; characters of the typed line kept

NOW     equ $C000               ; NROWS: the keys down (1 = down)
SHOWN   equ $C010               ; NROWS: as painted
PLANE   equ $C020               ; 0 plain, 1 Shift, 2 left Ctrl, as painted
SEL     equ $C021               ; the plane clicked
HASNK   equ $C022               ; the new-keys registers are there
LAST    equ $C023               ; the last key's code, 0 = none yet
TLEN    equ $C024
WINP    equ $C025               ; word
CAP     equ $C027               ; word: the cap being drawn
RECT    equ $C029               ; x (word), y, w, h: from the window's corner
HELDM   equ $C02E               ; the modifiers seen going down by themselves: bit 0 Shift, bit 1 left Ctrl
STYLE   equ $C02F               ; the cap being painted: 0 plain, 1 lit, 2 grey
PB      equ $C030               ; the screen being painted: y from, y to (units), x from, x to
PC1     equ $C031
PX0     equ $C032               ; word
PX1     equ $C034               ; word
LBL     equ $C036               ; word: a label
CAPTAB  equ $C038               ; word: the table of caps (for the tests)
TYPED   equ $C040               ; "Typed: " and TMAX characters and the caret
STAT    equ $C080               ; the last line
PREV    equ $C0F0               ; 8 half rows: as read at the last look, before cook

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 4 : db 14, 160 : dw 504
        db title_-title
title:  db "Key Caps"
title_:

init:   ld a,4
        call reg
        and 8
        ld (HASNK),a
        ld hl,caps
        ld (CAPTAB),hl
        ld a,2                  ; every plain key, and (with a mouse) the arrows: they are to be seen, not to move things
        call K_GRAB
        ld hl,typedw
        ld de,TYPED
        ld bc,7
        ldir
        call status
        ; (keys already down, the ENTER that opened us, show at the first tick)
        ret

reg:    out (SELECT),a
        in a,(DATA)
        ret

; NOW: the keyboard as it is
scan:   ld hl,NOW
        ld b,$FE
.row:   ld a,b
        in a,($FE)
        cpl
        and $1F
        ld (hl),a
        inc hl
        rlc b
        jr c,.row
        ld b,4
        ld c,$20
.new:   ld a,(HASNK)
        or a
        jr z,.none
        ld a,c
        call reg
.none:  ld (hl),a
        inc hl
        inc c
        djnz .new
; fall into: what the PC held, from what the 2068 sees. A shifted digit presses SYMBOL SHIFT and its key, as left Ctrl
; and a key do: which modifier was seen to go down on its own tells them apart, with other keys held too. (One that
; arrives in the same look as its key cannot be told: it is read as Shift. H or B already held while Shift + another
; digit is pressed reads as 6 or 7: the machine gets the same for both.)
cook:   ld hl,NOW+1             ; C = any key down besides the two shifts
        ld a,(NOW)
        and $1E
        ld b,6
.or:    or (hl)
        inc hl
        djnz .or
        ld c,a
        ld a,(hl)               ; row 7
        and $1D
        or c
        ld c,a
        ld a,(PREV)             ; B = any of those gone down since the last look; E = the shifts gone down (bit 0, 1)
        cpl
        ld b,a
        ld a,(NOW)
        and b
        ld e,a
        and $1E
        ld b,a
        ld a,e
        and 1
        ld e,a
        ld hl,NOW+1
        ld ix,PREV+1
        ld d,6
.up:    ld a,(ix+0)
        cpl
        and (hl)
        or b
        ld b,a
        inc hl
        inc ix
        dec d
        jr nz,.up
        ld a,(ix+0)
        cpl
        and (hl)
        ld d,a
        and $1D
        or b
        ld b,a
        ld a,d
        and 2
        or e
        ld e,a
        push bc
        push de
        ld hl,NOW
        ld de,PREV
        ld bc,8
        ldir
        pop de
        pop bc
        ld a,(NOW+7)            ; D = the shifts down now
        and 2
        ld d,a
        ld a,(NOW)
        and 1
        or d
        ld d,a
        ld a,c
        or a
        ld a,d                  ; no other key: just what is down
        jr z,.set
        ld a,(HELDM)
        inc b
        dec b
        jr nz,.gone             ; a key arrived: what it presses is not a modifier going down
        or e
.gone:  bit 1,d                 ; SYMBOL SHIFT up: left Ctrl is not held; both up: neither
        jr nz,.set
        and 1
        inc d
        dec d
        jr nz,.set
        xor a
.set:   ld (HELDM),a
        ld c,0                  ; C = V_*
        bit 0,d
        jr z,.nocs
        bit 0,a
        jr nz,.first
        ld hl,NOW+4             ; CAPS SHIFT + 0 with no Shift held first: Delete
        bit 0,(hl)
        jr z,.nodel
        res 0,(hl)
        ld c,V_DEL
        jr .sym
.nodel: ld hl,NOW+7             ; CAPS SHIFT + SPACE: Esc
        bit 0,(hl)
        jr z,.shift
        res 0,(hl)
        ld c,V_ESC
        jr .sym
.shift: ld c,V_SHIFT
.sym:   bit 1,d
        jr z,.done
        set 1,c
        jr .done
.first: ld c,V_SHIFT            ; Shift, and SYMBOL SHIFT with it: a shifted digit (another key keeps CAPS SHIFT down)
        bit 1,d
        jr z,.done
        bit 1,a
        jr nz,.both
        call chords
        jr nz,.done
.both:  set 1,c
        jr .done
.nocs:  bit 1,d
        jr z,.done
        bit 1,a
        jr nz,.ctrl
        call chords
        jr z,.ctrl
        ld c,V_SHIFT
        jr .done
.ctrl:  ld c,V_CTRL
.done:  ld a,c
        ld (NOW+VROW),a
        ret
; The chords of Shift + 1-5, 6 (H), 7 (6), 8 (B), 9 (8), 0 (9): NZ = there is one, and NOW has the digit keys as they
; are on the PC in their place. Keeps C.
chords: ld hl,NOW+4
        ld a,(hl)
        and $16
        ld b,a
        ld a,(NOW+3)
        or b
        ld b,a
        ld a,(NOW+6)
        and $10
        or b
        ld b,a
        ld a,(NOW+7)
        and $10
        or b
        ret z
        ld b,0
        bit 4,(hl)
        jr z,.n7
        set 3,b
.n7:    bit 2,(hl)
        jr z,.n9
        set 1,b
.n9:    bit 1,(hl)
        jr z,.n0
        set 0,b
.n0:    ld (hl),b
        ld a,(NOW+6)
        bit 4,a
        jr z,.n6
        set 4,(hl)
        and $EF
        ld (NOW+6),a
.n6:    ld a,(NOW+7)
        bit 4,a
        jr z,.yes
        set 2,(hl)
        and $EF
        ld (NOW+7),a
.yes:   or 1
        ret

tick:   ld (WINP),ix
        call scan
        ld a,(NOW+VROW)
        ld c,a
        and V_SHIFT
        ld a,1
        jr nz,.p
        ld a,c
        and V_CTRL
        ld a,2
        jr nz,.p
        ld a,(SEL)
.p:     ld hl,PLANE
        cp (hl)
        jr z,.same
        ld (hl),a
        call keep
        ld b,13                 ; the plane buttons
        ld c,25
        call band
        ld b,39                 ; and every cap
        ld c,124
        jp band
.same:  ld hl,NOW               ; anything changed?
        ld de,SHOWN
        ld b,NROWS
.c:     ld a,(de)
        cp (hl)
        jr nz,.some
        inc hl
        inc de
        djnz .c
        ret
.some:  ld hl,caps
.cap:   inc hl                  ; x below 512: a high byte of $FF is the end
        ld a,(hl)
        dec hl
        inc a
        jp z,keep
        ld (CAP),hl
        call isdown             ; A = down now
        push af
        ld de,SHOWN-NOW
        call isdown.at
        pop bc
        cp b
        jr z,.next
        ld hl,(CAP)
        call rectof
        call invrect
.next:  ld hl,(CAP)
        ld de,CAPLEN
        add hl,de
        jr .cap
keep:   ld hl,NOW
        ld de,SHOWN
        ld bc,NROWS
        ldir
        ret

; B, C = y from and to inside the window: the whole width painted again
band:   ld ix,(WINP)
        ld hl,2
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld a,(ix+WIN_H)         ; no further than the window
        dec a
        cp c
        jr nc,.c
        ld c,a
.c:     ld a,b
        cp c
        ret nc
        jp K_INVWIN

; RECT painted again (if it is inside the window)
invrect:ld ix,(WINP)
        ld hl,(RECT)
        ld a,(RECT+3)
        ld e,a
        ld d,0
        ex de,hl
        add hl,de               ; HL = x1
        ex de,hl                ; DE = x1, HL = x0
        push hl
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        dec hl
        or a
        sbc hl,de
        pop hl
        ret c
        ld a,(RECT+2)
        ld b,a
        ld a,(RECT+4)
        add a,b
        ld c,a
        ld a,(ix+WIN_H)
        cp c
        ret c
        jp K_INVWIN

; ---- the caps. A record: x (word), y, w, h, the byte of NOW and the mask in it, flags, three labels (the planes)
CAPLEN  equ 14
; HL -> a record: RECT its rectangle
rectof: ld de,RECT
        ld bc,5
        ldir
        ret
; CAP = the record: A = 1 if down in NOW (isdown), or in the copy DE bytes further on (isdown.at)
isdown: ld de,0
.at:    ld hl,(CAP)
        ld bc,5
        add hl,bc
        ld a,(hl)
        inc hl
        ld c,(hl)               ; C = the mask
        ld l,a
        ld h,0
        add hl,de
        ld de,NOW
        add hl,de
        ld a,(hl)
        and c
        ret z
        ld a,1
        ret

; ---- painting ------------------------------------------------------------------------------------------------------
draw:   ld (WINP),ix
        call K_PAINTING
        ld (PX0),hl
        ld (PX1),de
        ld a,b
        ld (PB),a
        ld a,c
        ld (PC1),a
        ; the plane buttons
        ld hl,buttons
        ld b,3
.btn:   push bc
        push hl
        call rectof             ; (it uses BC)
        pop hl
        pop bc
        push bc
        push hl
        ld a,3
        sub b
        ld c,a
        ld a,(PLANE)
        cp c
        ld a,0
        jr nz,.off
        inc a
.off:   ld de,5
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (LBL),de
        call box
        pop hl
        ld de,7
        add hl,de
        pop bc
        djnz .btn
        ; the typed line, the last key, and what to know
        call line1
        call line2
        ld hl,note1
        ld b,note1_-note1
        ld c,139
        call say
        ld hl,note2
        ld b,note2_-note2
        ld c,148
        call say
        ; the caps
        ld hl,caps
.cap:   inc hl                  ; (the end, as in tick)
        ld a,(hl)
        dec hl
        inc a
        ret z
        ld (CAP),hl
        call rectof
        ld de,SHOWN-NOW
        call isdown.at
        ld c,a                  ; C = lit
        ld hl,(CAP)
        ld de,7
        add hl,de
        ld a,(PLANE)
        ld b,a
        inc b
        ld a,(hl)               ; its flags: grey in this plane?
.bit:   rra
        djnz .bit
        jr nc,.styled
        bit 0,c
        jr nz,.styled           ; held keys light, whatever they give
        ld c,2
.styled:inc hl
        ld a,(PLANE)
        add a,a
        ld e,a
        ld d,0
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (LBL),de
        ld a,c
        call box
        ld hl,(CAP)
        ld de,CAPLEN
        add hl,de
        jr .cap

; RECT = a cap, LBL = its zero-ended label, A = 0 plain, 1 lit, 2 grey: painted, unless outside what is being painted.
; One letter is in the 16-line face, a name in the 12-line one.
box:    ld (STYLE),a
        ld a,(RECT+2)           ; inside the y being painted?
        ld ix,(WINP)
        add a,(ix+WIN_Y)
        ld b,a                  ; B = its top on the screen
        ld a,(PC1)
        dec a
        cp b
        ret c
        ld a,(RECT+4)
        add a,b
        ld b,a                  ; its bottom
        ld a,(PB)
        cp b
        ret nc
        ld hl,(RECT)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ld (GA),hl              ; its x on the screen
        ld de,(PX1)
        or a
        sbc hl,de
        ret nc
        ld hl,(GA)
        ld a,(RECT+3)
        ld e,a
        ld d,0
        add hl,de
        ld de,(PX0)
        or a
        sbc hl,de
        ret c
        ret z
        ld a,(STYLE)
        or a
        ld c,0                  ; the edge: black
        jr z,.edge
        dec a
        ld a,6                  ; lit: pale blue under it, a blue edge
        ld c,8
        jr z,.fill
        ld a,14                 ; grey
        ld c,7
.fill:  push bc
        call G_SETCOL
        call place
        call G_FILL
        pop bc
.edge:  ld a,c
        call G_SETCOL
        call place
        call G_FRAME
        ld hl,(LBL)             ; its length
        ld b,0
.len:   ld a,(hl)
        or a
        jr z,.got
        inc hl
        inc b
        jr .len
.got:   ld a,b
        or a
        ret z
        ld (GA+6),a
        ld hl,(LBL)
        ld (GA+4),hl
        call face
        call G_FTEXTW           ; HL = its width, the gap after it included
        dec hl
        ex de,hl
        ld a,(RECT+3)
        ld l,a
        ld h,0
        or a
        sbc hl,de
        sra h
        rr l
        ld de,(RECT)
        add hl,de
        ld ix,(WINP)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ld (GA),hl
        call face
        cp F_BARE
        ld c,6                  ; the face's height in units
        jr z,.small
        ld c,8
.small: ld a,(RECT+4)
        sub c
        srl a
        ld b,a
        ld a,(RECT+2)
        add a,b
        add a,(ix+WIN_Y)
        ld l,a
        ld h,0
        ld (GA+2),hl
        call face
        jp G_FTEXT
; A = the label's font
face:   ld a,(GA+6)
        dec a
        ld a,F_BARE+1
        ret z
        ld a,F_BARE
        ret
; GA = RECT on the screen
place:  ld ix,(WINP)
        ld hl,(RECT)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ld (GA),hl
        ld a,(RECT+2)
        add a,(ix+WIN_Y)
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld a,(RECT+3)
        ld l,a
        ld (GA+4),hl
        ld a,(RECT+4)
        ld l,a
        ld (GA+6),hl
        ret

; the typed line, and the line of the last key
line1:  ld hl,TYPED
        ld a,(TLEN)
        add a,8                 ; "Typed: " and the caret
        ld b,a
        ld a,(TLEN)
        ld e,a
        ld d,0
        push hl
        ld hl,TYPED+7
        add hl,de
        ld (hl),"_"
        pop hl
        ld c,27
        jr say
line2:  ld hl,STAT+1
        ld a,(STAT)
        ld b,a
        ld c,128
; HL = text, B = length, C = y inside the window
say:    ld (GA+4),hl
        ld a,b
        ld (GA+6),a
        ld ix,(WINP)
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld de,8
        add hl,de
        ld (GA),hl
        ld a,c                  ; inside the window?
        add a,8
        cp (ix+WIN_H)
        ret nc
        ld a,(ix+WIN_Y)
        add a,c
        ld l,a
        ld h,0
        ld (GA+2),hl
        xor a
        call G_SETPAIR
        jp G_TEXT

; ---- keys ----------------------------------------------------------------------------------------------------------
key:    ld (WINP),ix
        cp 2
        jr z,click
        cp 8                    ; 3-7: the desktop's messages, not keys
        ret c
        ld (LAST),a
        call typed
        call status
        ld b,27
        ld c,36
        call band
        ld b,128
        ld c,137
        jp band
click:  call K_MOUSE            ; HL = x, B = y
        ld a,b
        sub 13
        cp 11
        ret nc
        ld ix,buttons
        ld c,0
.b:     ld e,(ix+0)
        ld d,(ix+1)
        push hl
        or a
        sbc hl,de
        jr c,.n
        ld e,(ix+3)
        ld d,0
        or a
        sbc hl,de
        jr c,.hit
.n:     pop hl
        ld de,7
        add ix,de
        inc c
        ld a,c
        cp 3
        jr c,.b
        ret
.hit:   pop hl
        ld a,c
        ld (SEL),a
        ret                     ; the next tick shows it

; A = a key: the typed line changed by it
typed:  cp 12
        jr z,.del
        cp "0"+128              ; CAPS SHIFT + 0 is delete too
        jr z,.del
        cp 13
        jr z,.clear
        cp 32
        ret c
        cp 127
        jr c,.add
        cp "a"+128              ; CAPS SHIFT + a letter: the capital
        ret c
        cp "z"+128+1
        ret nc
        sub 128+32
.add:   ld c,a
        ld a,(TLEN)
        cp TMAX
        jr c,.room
        ld hl,TYPED+8           ; the oldest goes
        ld de,TYPED+7
        push bc
        ld bc,TMAX-1
        ldir
        pop bc
        ld a,TMAX-1
.room:  ld e,a
        ld d,0
        inc a
        ld (TLEN),a
        ld hl,TYPED+7
        add hl,de
        ld (hl),c
        ret
.del:   ld hl,TLEN
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ret
.clear: xor a
        ld (TLEN),a
        ret

; STAT: length and "Last key: <name> (code n)", or the hint
status: ld de,STAT+1
        ld a,(LAST)
        or a
        jr nz,.some
        ld hl,hint
        call copy
        jp .done
.some:  ld hl,lastw
        call copy
        ld a,(LAST)
        cp 128+32
        ld hl,escw
        jr z,.whole
        cp 128+"0"
        ld hl,delw
        jr z,.whole
        cp KEY_CTRL+1
        jr c,.nctrl
        cp KEY_CTRL+27
        jr nc,.nctrl
        ld hl,ctrlw
        call copy
        ld a,(LAST)
        sub KEY_CTRL+1-"a"
        ld (de),a
        inc de
        jr .code
.nctrl: bit 7,a
        jr z,.base
        ld hl,capsw
        call copy
        ld a,(LAST)
        and $7F
        jr .base
.whole: call copy
        jr .code
.base:  ld c,a
        ld hl,names             ; a key with a name?
.n:     ld a,(hl)
        inc hl
        or a
        jr z,.char
        cp c
        jr z,.named
.skip:  ld a,(hl)
        inc hl
        or a
        jr nz,.skip
        jr .n
.named: call copy
        jr .code
.char:  ld a,c
        cp 32
        jr c,.code
        cp 127
        jr nc,.code
        ld (de),a
        inc de
.code:  ld hl,codew
        call copy
        push de
        ld a,(LAST)
        ld l,a
        ld h,0
        ld de,STAT+64
        call K_NUM
        pop de
        ld hl,STAT+64+2         ; three digits, leading zeros off
        ld b,3
.z:     ld a,(hl)
        cp "0"
        jr nz,.d
        ld a,b
        cp 1
        jr z,.d
        inc hl
        djnz .z
.d:     ld c,b
        ld b,0
        ldir
        ld a,")"
        ld (de),a
        inc de
.done:  ld hl,-(STAT+1)
        add hl,de
        ld a,l
        ld (STAT),a
        ret
; HL = a zero-ended string: to DE
copy:   ld a,(hl)
        inc hl
        or a
        ret z
        ld (de),a
        inc de
        jr copy

typedw: db "Typed: "
hint:   db "Press a key, hold Shift or left Ctrl, or click a button above.",0
lastw:  db "Last key: ",0
ctrlw:  db "right Ctrl + ",0
capsw:  db "Shift + ",0
codew:  db "  (code ",0
escw:   db "Esc (or Shift + Space)",0
delw:   db "Delete",0
names:  db 12,"Backspace",0, 13,"Enter",0, KEY_LEFT,"Left",0, KEY_RIGHT,"Right",0, KEY_UP,"Up",0, KEY_DOWN,"Down",0
        db KEY_PGUP,"Page Up",0, KEY_PGDN,"Page Down",0, KEY_HOME,"Home (right Ctrl + Left)",0
        db KEY_END,"End (right Ctrl + Right)",0, 32,"Space",0, 0
note1:  db "Grey: nothing. F1, Alt: pointer button. Right Ctrl: shortcuts."
note1_:
note2:  db "Tab, Caps Lk, Win, F2-F5: unused. Both Shifts look alike."
note2_:

; x, y, w, h, label
buttons:dw 8 : db 13, 56, 11 : dw b0
        dw 70 : db 13, 56, 11 : dw b1
        dw 132 : db 13, 88, 11 : dw b2
b0:     db "Plain",0
b1:     db "Shift",0
b2:     db "Left Ctrl",0

        MACRO CAPK x, y, w, h, where, mask, grey, l0, l1, l2
        dw x : db y, w, h, where, mask, grey : dw l0, l1, l2
        ENDM
caps:
        ; Esc and the function keys
        CAPK 8,39,24,12, 12,4,4, s0,s0,s0
        CAPK 60,39,24,12, 8,16,0, s1,s1,s1
        CAPK 86,39,24,12, 8,32,0, s2,s2,s2
        CAPK 112,39,24,12, 8,64,0, s3,s3,s3
        CAPK 138,39,24,12, 8,128,0, s4,s4,s4
        CAPK 177,39,24,12, 9,1,0, s5,s5,s5
        CAPK 203,39,24,12, 12,0,7, s6,s6,s6
        CAPK 229,39,24,12, 12,0,7, s7,s7,s7
        CAPK 255,39,24,12, 12,0,7, s8,s8,s8
        CAPK 294,39,24,12, 12,0,7, s9,s9,s9
        CAPK 320,39,24,12, 12,0,7, s10,s10,s10
        CAPK 346,39,24,12, 12,0,7, s11,s11,s11
        CAPK 372,39,24,12, 12,0,7, s12,s12,s12
        ; the number row
        CAPK 8,55,24,13, 12,0,7, s13,s13,s13
        CAPK 34,55,24,13, 3,1,0, s14,s15,s15
        CAPK 60,55,24,13, 3,2,0, s16,s17,s17
        CAPK 86,55,24,13, 3,4,0, s18,s19,s19
        CAPK 112,55,24,13, 3,8,0, s20,s21,s21
        CAPK 138,55,24,13, 3,16,0, s22,s23,s23
        CAPK 164,55,24,13, 4,16,0, s24,s25,s26
        CAPK 190,55,24,13, 4,8,0, s27,s26,s28
        CAPK 216,55,24,13, 4,4,0, s29,s30,s31
        CAPK 242,55,24,13, 4,2,0, s32,s31,s33
        CAPK 268,55,24,13, 4,1,0, s34,s33,s35
        CAPK 294,55,24,13, 10,4,0, s36,s35,s36
        CAPK 320,55,24,13, 10,8,0, s37,s38,s37
        CAPK 346,55,50,13, 9,4,0, s39,s39,s39
        CAPK 8,69,37,13, 9,2,0, s40,s40,s40
        CAPK 47,69,24,13, 2,1,4, s41,s42,s41
        CAPK 73,69,24,13, 2,2,4, s43,s44,s43
        CAPK 99,69,24,13, 2,4,4, s45,s46,s45
        CAPK 125,69,24,13, 2,8,0, s47,s48,s49
        CAPK 151,69,24,13, 2,16,0, s50,s51,s52
        CAPK 177,69,24,13, 5,16,4, s53,s54,s53
        CAPK 203,69,24,13, 5,8,4, s55,s56,s55
        CAPK 229,69,24,13, 5,4,4, s57,s58,s57
        CAPK 255,69,24,13, 5,2,0, s59,s60,s61
        CAPK 281,69,24,13, 5,1,0, s62,s63,s64
        CAPK 307,69,24,13, 10,16,0, s65,s66,s65
        CAPK 333,69,24,13, 10,32,0, s67,s68,s67
        CAPK 359,69,37,13, 10,64,0, s69,s70,s69
        CAPK 8,83,44,13, 9,8,0, s71,s71,s71
        CAPK 54,83,24,13, 1,1,4, s72,s73,s72
        CAPK 80,83,24,13, 1,2,4, s74,s75,s74
        CAPK 106,83,24,13, 1,4,4, s76,s77,s76
        CAPK 132,83,24,13, 1,8,4, s78,s79,s78
        CAPK 158,83,24,13, 1,16,4, s80,s81,s80
        CAPK 184,83,24,13, 6,16,0, s82,s83,s25
        CAPK 210,83,24,13, 6,8,0, s84,s85,s36
        CAPK 236,83,24,13, 6,4,0, s86,s87,s38
        CAPK 262,83,24,13, 6,2,0, s88,s89,s37
        CAPK 288,83,24,13, 10,128,0, s61,s90,s61
        CAPK 314,83,24,13, 11,1,0, s28,s64,s28
        CAPK 340,83,56,13, 6,1,4, s91,s91,s91
        CAPK 8,97,57,13, 12,1,0, s92,s92,s92
        CAPK 67,97,24,13, 0,2,0, s93,s94,s90
        CAPK 93,97,24,13, 0,4,4, s95,s96,s95
        CAPK 119,97,24,13, 0,8,0, s97,s98,s99
        CAPK 145,97,24,13, 0,16,0, s100,s101,s102
        CAPK 171,97,24,13, 7,16,0, s103,s104,s30
        CAPK 197,97,24,13, 7,8,0, s105,s106,s107
        CAPK 223,97,24,13, 7,4,0, s108,s109,s110
        CAPK 249,97,24,13, 11,2,0, s107,s49,s107
        CAPK 275,97,24,13, 11,4,0, s110,s52,s110
        CAPK 301,97,24,13, 11,8,0, s102,s99,s102
        CAPK 327,97,69,13, 12,1,0, s92,s92,s92
        CAPK 8,111,31,13, 12,2,0, s111,s111,s111
        CAPK 41,111,30,13, 9,64,0, s112,s112,s112
        CAPK 73,111,31,13, 9,128,0, s113,s113,s113
        CAPK 106,111,160,13, 7,1,4, s114,s115,s114
        CAPK 268,111,31,13, 10,1,0, s113,s113,s113
        CAPK 301,111,30,13, 9,64,0, s112,s112,s112
        CAPK 333,111,31,13, 12,0,7, s116,s116,s116
        CAPK 366,111,30,13, 10,2,0, s111,s111,s111
        ; the navigation keys and the arrows
        CAPK 405,55,29,13, 12,0,7, s117,s117,s117
        CAPK 436,55,29,13, 12,0,7, s118,s118,s118
        CAPK 467,55,29,13, 9,16,0, s119,s119,s119
        CAPK 405,69,29,13, 12,8,0, s120,s120,s35
        CAPK 436,69,29,13, 12,0,7, s121,s121,s121
        CAPK 467,69,29,13, 9,32,0, s122,s122,s122
        CAPK 436,97,29,13, 8,4,0, s123,s123,s123
        CAPK 405,111,29,13, 8,1,0, s124,s124,s124
        CAPK 436,111,29,13, 8,8,0, s125,s125,s125
        CAPK 467,111,29,13, 8,2,0, s126,s126,s126
        dw $FFFF

s0:     db "Esc",0
s1:     db "F1",0
s2:     db "F2",0
s3:     db "F3",0
s4:     db "F4",0
s5:     db "F5",0
s6:     db "F6",0
s7:     db "F7",0
s8:     db "F8",0
s9:     db "F9",0
s10:    db "F10",0
s11:    db "F11",0
s12:    db "F12",0
s13:    db "`",0
s14:    db "1",0
s15:    db "!",0
s16:    db "2",0
s17:    db "@",0
s18:    db "3",0
s19:    db "#",0
s20:    db "4",0
s21:    db "$",0
s22:    db "5",0
s23:    db "%",0
s24:    db "6",0
s25:    db "^",0
s26:    db "&",0
s27:    db "7",0
s28:    db "'",0
s29:    db "8",0
s30:    db "*",0
s31:    db "(",0
s32:    db "9",0
s33:    db ")",0
s34:    db "0",0
s35:    db "_",0
s36:    db "-",0
s37:    db "=",0
s38:    db "+",0
s39:    db "Bksp",0
s40:    db "Tab",0
s41:    db "q",0
s42:    db "Q",0
s43:    db "w",0
s44:    db "W",0
s45:    db "e",0
s46:    db "E",0
s47:    db "r",0
s48:    db "R",0
s49:    db "<",0
s50:    db "t",0
s51:    db "T",0
s52:    db ">",0
s53:    db "y",0
s54:    db "Y",0
s55:    db "u",0
s56:    db "U",0
s57:    db "i",0
s58:    db "I",0
s59:    db "o",0
s60:    db "O",0
s61:    db ";",0
s62:    db "p",0
s63:    db "P",0
s64:    db 34,0
s65:    db "[",0
s66:    db "{",0
s67:    db "]",0
s68:    db "}",0
s69:    db 92,0
s70:    db "|",0
s71:    db "Caps Lk",0
s72:    db "a",0
s73:    db "A",0
s74:    db "s",0
s75:    db "S",0
s76:    db "d",0
s77:    db "D",0
s78:    db "f",0
s79:    db "F",0
s80:    db "g",0
s81:    db "G",0
s82:    db "h",0
s83:    db "H",0
s84:    db "j",0
s85:    db "J",0
s86:    db "k",0
s87:    db "K",0
s88:    db "l",0
s89:    db "L",0
s90:    db ":",0
s91:    db "Enter",0
s92:    db "Shift",0
s93:    db "z",0
s94:    db "Z",0
s95:    db "x",0
s96:    db "X",0
s97:    db "c",0
s98:    db "C",0
s99:    db "?",0
s100:   db "v",0
s101:   db "V",0
s102:   db "/",0
s103:   db "b",0
s104:   db "B",0
s105:   db "n",0
s106:   db "N",0
s107:   db ",",0
s108:   db "m",0
s109:   db "M",0
s110:   db ".",0
s111:   db "Ctrl",0
s112:   db "Win",0
s113:   db "Alt",0
s114:   db "Space",0
s115:   db "Space = Esc",0
s116:   db "Menu",0
s117:   db "Ins",0
s118:   db "Home",0
s119:   db "PgUp",0
s120:   db "Del",0
s121:   db "End",0
s122:   db "PgDn",0
s123:   db "Up",0
s124:   db "Left",0
s125:   db "Down",0
s126:   db "Right",0

        ASSERT $ <= $C000
        ds $C000-$,0
        SAVEBIN OUT,$8000,$4000
