; Key Caps: the keyboard, with the keys that are down lit, what each types on this desktop, and what has been typed.
; After LeapG's Key Caps (docs/PROVENANCE.md): its rows of caps and its three planes (plain, CAPS SHIFT, SYMBOL SHIFT: held,
; or chosen by clicking). Added here: the PC keys the machine reports apart from the 2068's (registers $20-$23), and a line
; of the characters typed. Built from api.inc alone; all drawing is by the chip.
; The two groups of keys are read by this program itself: the 2068's eight half rows (port $FE) and the machine's new-keys
; registers. The kernel's interrupt keeps the register selector, so reading a register from a program is safe.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"

SELECT  equ $27
DATA    equ $2F
NROWS   equ 12                  ; 8 half rows, then $20-$23
TMAX    equ 40                  ; characters of the typed line kept

NOW     equ $C000               ; NROWS: the keys down (1 = down)
SHOWN   equ $C010               ; NROWS: as painted
PLANE   equ $C020               ; 0 plain, 1 CAPS SHIFT, 2 SYMBOL SHIFT, as painted
SEL     equ $C021               ; the plane clicked
HASNK   equ $C022               ; the new-keys registers are there
LAST    equ $C023               ; the last key's code, 0 = none yet
TLEN    equ $C024
WINP    equ $C025               ; word
CAP     equ $C027               ; word: the cap being drawn
RECT    equ $C029               ; x (word), y, w, h: from the window's corner
PB      equ $C030               ; the screen being painted: y from, y to (units), x from, x to
PC1     equ $C031
PX0     equ $C032               ; word
PX1     equ $C034               ; word
LBL     equ $C036               ; word: a label
TYPED   equ $C040               ; "Typed: " and TMAX characters and the caret
STAT    equ $C080               ; the last line

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 32 : db 14, 166 : dw 448
        db title_-title
title:  db "Key Caps"
title_:

init:   ld a,4
        call reg
        and 8
        ld (HASNK),a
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
        ret

tick:   ld (WINP),ix
        call scan
        ld a,(NOW+0)            ; CAPS SHIFT held
        and 1
        ld a,1
        jr nz,.p
        ld a,(NOW+7)            ; SYMBOL SHIFT held
        and 2
        ld a,2
        jr nz,.p
        ld a,(SEL)
.p:     ld hl,PLANE
        cp (hl)
        jr z,.same
        ld (hl),a
        call keep
        ld b,13                 ; the plane buttons
        ld c,26
        call band
        ld b,38                 ; and every cap
        ld c,152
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
.cap:   ld a,(hl)
        inc a
        jp z,keep               ; $FF: the end
        dec a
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

; ---- the caps. A record: x (word), y, w, h, where (0-11 the byte of NOW; $80 = BREAK), its bit, three labels
CAPLEN  equ 13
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
        ld c,(hl)               ; C = its bit
        cp $80
        jr z,.brk
        call .byte
        and c
        ret z
        ld a,1
        ret
.brk:   xor a                   ; BREAK: CAPS SHIFT and SPACE
        call .byte
        and 1
        ret z
        ld a,7
        call .byte
        and 1
        ret
.byte:  ld l,a
        ld h,0
        add hl,de
        push de
        ld de,NOW
        add hl,de
        pop de
        ld a,(hl)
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
        ; the typed line and the last key
        call line1
        call line2
        ; the caps
        ld hl,caps
.cap:   ld a,(hl)
        inc a
        ret z
        ld (CAP),hl
        call rectof
        ld a,(RECT+2)
        cp 118
        jr c,.shown
        ld a,(HASNK)            ; no PC keys on this machine: their rows are left out
        or a
        ret z
.shown: ld de,SHOWN-NOW
        call isdown.at
        push af
        ld hl,(CAP)
        ld de,7
        add hl,de
        ld a,(PLANE)
        add a,a
        ld e,a
        ld d,0
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (LBL),de
        pop af
        call box
        ld hl,(CAP)
        ld de,CAPLEN
        add hl,de
        jr .cap

; RECT = a cap, LBL = its zero-ended label, A = 1 lit: painted, unless outside what is being painted
box:    ld c,a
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
        ld a,c
        push af
        call place
        pop af
        push af
        or a
        jr z,.frame
        ld a,6                  ; lit: pale blue under it, a blue edge
        call G_SETCOL
        call place
        call G_FILL
        ld a,8
        jr .edge
.frame: xor a
.edge:  call G_SETCOL
        call place
        call G_FRAME
        pop af
        or a
        ld a,0
        jr z,.pair
        ld a,2
.pair:  call G_SETPAIR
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
        call G_TEXTW            ; HL = its width: centred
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
        ld a,(RECT+4)
        sub 8
        srl a
        ld b,a
        ld a,(RECT+2)
        add a,b
        add a,(ix+WIN_Y)
        ld l,a
        ld h,0
        ld (GA+2),hl
        jp G_TEXT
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
        ld c,28
        jr say
line2:  ld hl,STAT+1
        ld a,(STAT)
        ld b,a
        ld c,153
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
        ld c,37
        call band
        ld b,152
        ld c,163
        jp band
click:  call K_MOUSE            ; HL = x, B = y
        ld a,b
        sub 14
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
hint:   db "Press a key. Hold a shift, or click a plane, to see its signs.",0
lastw:  db "Last key: ",0
ctrlw:  db "right Ctrl + ",0
capsw:  db "Caps Shift + ",0
codew:  db "  (code ",0
names:  db 12,"Delete",0, 13,"Enter",0, KEY_LEFT,"Left",0, KEY_RIGHT,"Right",0, KEY_UP,"Up",0, KEY_DOWN,"Down",0
        db KEY_PGUP,"Page Up",0, KEY_PGDN,"Page Down",0, KEY_HOME,"Home",0, KEY_END,"End",0, 32,"Space",0, 0

; x, y, w, h, label
buttons:dw 8 : db 14, 56, 11 : dw b0
        dw 70 : db 14, 96, 11 : dw b1
        dw 172 : db 14, 112, 11 : dw b2
b0:     db "Plain",0
b1:     db "Caps Shift",0
b2:     db "Symbol Shift",0

        MACRO CAPK x, y, w, h, where, bit, l0, l1, l2
        dw x : db y, w, h, where, 1<<(bit) : dw l0, l1, l2
        ENDM
caps:
        ; 1 2 3 4 5 6 7 8 9 0
        CAPK 8,40,36,15, 3,0, n1,none,s1
        CAPK 46,40,36,15, 3,1, n2,none,s2
        CAPK 84,40,36,15, 3,2, n3,none,s3
        CAPK 122,40,36,15, 3,3, n4,none,s4
        CAPK 160,40,36,15, 3,4, n5,mv,s5
        CAPK 198,40,36,15, 4,4, n6,mv,s6
        CAPK 236,40,36,15, 4,3, n7,mv,s7
        CAPK 274,40,36,15, 4,2, n8,mv,s8
        CAPK 312,40,36,15, 4,1, n9,none,s9
        CAPK 350,40,36,15, 4,0, n0,del,s0
        ; q w e r t y u i o p
        CAPK 17,56,36,15, 2,0, lq,uq,none
        CAPK 55,56,36,15, 2,1, lw,uw,none
        CAPK 93,56,36,15, 2,2, le,ue,none
        CAPK 131,56,36,15, 2,3, lr,ur,lt
        CAPK 169,56,36,15, 2,4, lt_,ut,gt
        CAPK 207,56,36,15, 5,4, ly,uy,none
        CAPK 245,56,36,15, 5,3, lu,uu,none
        CAPK 283,56,36,15, 5,2, li,ui,none
        CAPK 321,56,36,15, 5,1, lo,uo,semi
        CAPK 359,56,36,15, 5,0, lp,up,quote
        ; a s d f g h j k l Enter
        CAPK 26,72,36,15, 1,0, la,ua,none
        CAPK 64,72,36,15, 1,1, ls,us,none
        CAPK 102,72,36,15, 1,2, ld_,ud,none
        CAPK 140,72,36,15, 1,3, lf,uf,none
        CAPK 178,72,36,15, 1,4, lg,ug,none
        CAPK 216,72,36,15, 6,4, lh,uh,hat
        CAPK 254,72,36,15, 6,3, lj,uj,minus
        CAPK 292,72,36,15, 6,2, lk,uk,plus
        CAPK 330,72,36,15, 6,1, ll,ul,equals
        CAPK 368,72,70,15, 6,0, enter,enter,enter
        ; Caps z x c v b n m Symbol Break Caps
        CAPK 8,88,43,15, 0,0, cs,cs,cs
        CAPK 53,88,36,15, 0,1, lz,uz,colon
        CAPK 91,88,36,15, 0,2, lx,ux,none
        CAPK 129,88,36,15, 0,3, lc,uc,query
        CAPK 167,88,36,15, 0,4, lv,uv,slash
        CAPK 205,88,36,15, 7,4, lb,ub,star
        CAPK 243,88,36,15, 7,3, ln,un,comma
        CAPK 281,88,36,15, 7,2, lm,um,dot
        CAPK 319,88,36,15, 7,1, ss,ss,ss
        CAPK 357,88,36,15, $80,0, brk,brk,brk
        CAPK 395,88,43,15, 0,0, cs,cs,cs
        CAPK 96,104,254,13, 7,0, space,brk,space
        ; the PC keys: register $20 is byte 8 of NOW
        CAPK 8,119,26,15, 8,4, f1,f1,f1
        CAPK 36,119,26,15, 8,5, f2,f2,f2
        CAPK 64,119,26,15, 8,6, f3,f3,f3
        CAPK 92,119,26,15, 8,7, f4,f4,f4
        CAPK 120,119,26,15, 9,0, f5,f5,f5
        CAPK 150,119,38,15, 9,1, tab,tab,tab
        CAPK 190,119,42,15, 9,3, lock,lock,lock
        CAPK 234,119,42,15, 9,4, pgup,pgup,pgup
        CAPK 278,119,42,15, 9,5, pgdn,pgdn,pgdn
        CAPK 322,119,38,15, 9,2, bksp,bksp,bksp
        CAPK 362,119,38,15, 9,6, win,win,win
        CAPK 8,135,20,15, 10,2, minus,under,minus
        CAPK 30,135,20,15, 10,3, equals,plus,equals
        CAPK 52,135,20,15, 10,4, lbra,lcur,lbra
        CAPK 74,135,20,15, 10,5, rbra,rcur,rbra
        CAPK 96,135,20,15, 10,6, bslash,bar,bslash
        CAPK 118,135,20,15, 10,7, semi,colon,semi
        CAPK 140,135,20,15, 11,0, apos,quote,apos
        CAPK 162,135,20,15, 11,1, comma,lt,comma
        CAPK 184,135,20,15, 11,2, dot,gt,dot
        CAPK 206,135,20,15, 11,3, slash,query,slash
        CAPK 232,135,22,15, 8,0, al,al,al
        CAPK 256,135,22,15, 8,1, ar,ar,ar
        CAPK 280,135,22,15, 8,2, au,au,au
        CAPK 304,135,22,15, 8,3, ad,ad,ad
        CAPK 332,135,32,15, 9,7, alt,alt,alt
        CAPK 366,135,32,15, 10,0, alt,alt,alt
        CAPK 400,135,40,15, 10,1, ctrl,ctrl,ctrl
        db $FF

        MACRO STR name, text
name:   db text,0
        ENDM
none:   db 0
        STR n1,"1" : STR n2,"2" : STR n3,"3" : STR n4,"4" : STR n5,"5"
        STR n6,"6" : STR n7,"7" : STR n8,"8" : STR n9,"9" : STR n0,"0"
        STR s1,"!" : STR s2,"@" : STR s3,"#" : STR s4,"$" : STR s5,"%"
        STR s6,"&" : STR s7,"'" : STR s8,"(" : STR s9,")" : STR s0,"_"
        STR mv,"Move"
        STR lq,"q" : STR lw,"w" : STR le,"e" : STR lr,"r" : STR lt_,"t" : STR ly,"y" : STR lu,"u" : STR li,"i"
        STR lo,"o" : STR lp,"p" : STR la,"a" : STR ls,"s" : STR ld_,"d" : STR lf,"f" : STR lg,"g" : STR lh,"h"
        STR lj,"j" : STR lk,"k" : STR ll,"l" : STR lz,"z" : STR lx,"x" : STR lc,"c" : STR lv,"v" : STR lb,"b"
        STR ln,"n" : STR lm,"m"
        STR uq,"Q" : STR uw,"W" : STR ue,"E" : STR ur,"R" : STR ut,"T" : STR uy,"Y" : STR uu,"U" : STR ui,"I"
        STR uo,"O" : STR up,"P" : STR ua,"A" : STR us,"S" : STR ud,"D" : STR uf,"F" : STR ug,"G" : STR uh,"H"
        STR uj,"J" : STR uk,"K" : STR ul,"L" : STR uz,"Z" : STR ux,"X" : STR uc,"C" : STR uv,"V" : STR ub,"B"
        STR un,"N" : STR um,"M"
        STR lt,"<" : STR gt,">" : STR semi,";" : STR quote,34 : STR hat,"^" : STR minus,"-" : STR plus,"+"
        STR equals,"=" : STR colon,":" : STR query,"?" : STR slash,"/" : STR star,"*" : STR comma,"," : STR dot,"."
        STR under,"_" : STR lbra,"[" : STR rbra,"]" : STR lcur,"{" : STR rcur,"}" : STR bslash,92 : STR bar,"|"
        STR apos,"'"
        STR enter,"Enter" : STR cs,"Caps" : STR ss,"Sym" : STR brk,"Brk" : STR space,"Space"
        STR f1,"F1" : STR f2,"F2" : STR f3,"F3" : STR f4,"F4" : STR f5,"F5"
        STR tab,"Tab" : STR lock,"Lock" : STR pgup,"PgUp" : STR pgdn,"PgDn" : STR del,"Del" : STR bksp,"Bksp" : STR win,"Win"
        STR al,"<" : STR ar,">" : STR au,"^" : STR ad,"v"
        STR alt,"Alt" : STR ctrl,"Ctrl"

        ASSERT $ <= $C000
        ds $C000-$,0
        SAVEBIN OUT,$8000,$4000
