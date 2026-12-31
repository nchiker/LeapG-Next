; The pointer (docs/POINTER.md): the mouse or the arrow keys (new-keys registers) move it; the left mouse button, Alt or F1
; is its button. The interrupt
; moves it and is the only writer of the sprite registers: everything else writes the records' shadow (SPR).
PX      equ $E730               ; word, pixels
PY      equ $E732               ; word, screen lines
HELD    equ $E734               ; frames an arrow has been held
BTN     equ $E735               ; the button is down
        ASSERT BTN == api.V_BUTTON
CLICK   equ $E736               ; it has gone down, at CX, CY
CX      equ $E737
CY      equ $E739
HASKEYS equ $E73B               ; the new-keys registers are fitted
SDIRTY  equ $E73C               ; SPR has changed
DRAG    equ $E73D               ; 0 none, 1 moving, 2 sizing, 3 the close box is held
GRABX   equ $E73E               ; words: what the pointer holds, from the window's corner
GRABY   equ $E740
MOUSEX  equ $E742               ; a click inside a window, from its corner (pixels, units)
MOUSEY  equ $E744
MHAVE   equ $E746               ; a mouse was there at the last interrupt
MLASTX  equ $E747               ; its counters then
MLASTY  equ $E748
MBTN    equ $E749               ; not 0: its left button is down
EDARROWS equ $E74A              ; not 0: the arrows are the front program's (K_GRAB 2), the pointer stays
PDRAG   equ $E74B               ; the window + 1 the button went down inside, while held (K_POINTER)
REPCODE equ $E74C               ; an editor's key held, and the frame it acts again
REPAT   equ $E74D               ; word
MOUSEB  equ $FADF               ; the mouse ports: buttons (0 = held, bit 1 left), x, y (grows upwards); all $FF: no mouse
UX      equ $E720               ; word: PX where the button was last let go
UY      equ $E722               ; word: PY there
DBTN    equ $E7EB               ; the button as heldat last saw it
ATX      equ $E7EC               ; word: where the pointer is for the main loop (heldat)
ATY      equ $E7EE               ; word
SPR     equ $E750               ; 18 records of 8: the pointer's two, then the programs' sixteen
SPRN    equ 18
PSHAPE  equ 32                  ; its shapes: video bank 49
        ASSERT SPR+SPRN*8 <= $E800
; $E700-$E7EF is laid out by hand, here and in desk.asm and menu.asm: nothing may run into the next
        ASSERT PEND == $E700 && PEND+1 <= PNAME && PNAME+8 <= FNAME && FNAME+13 <= MSG && MSG+2 <= MSGLEN && MSGLEN+1 <= BOOTING
        ASSERT BOOTING+1 <= RIDX && RIDX+1 <= UX && UX+2 <= UY && UY+2 <= RAWK && RAWK+1 <= RAWWAS
        ASSERT RAWWAS+1 <= CODEWAS && CODEWAS+1 <= PX && PX+2 <= PY && PY+2 <= HELD && HELD+1 <= BTN && BTN+1 <= CLICK
        ASSERT CLICK+1 <= CX && CX+2 <= CY && CY+2 <= HASKEYS && HASKEYS+1 <= SDIRTY && SDIRTY+1 <= DRAG && DRAG+1 <= GRABX
        ASSERT GRABX+2 <= GRABY && GRABY+2 <= MOUSEX && MOUSEX+2 <= MOUSEY && MOUSEY+2 <= MHAVE && MHAVE+1 <= MLASTX
        ASSERT MLASTX+1 <= MLASTY && MLASTY+1 <= MBTN && MBTN+1 <= EDARROWS && EDARROWS+1 <= PDRAG && PDRAG+1 <= REPCODE
        ASSERT REPCODE+1 <= REPAT && REPAT+2 <= SPR && SPR+SPRN*8 <= MENU && MENU+1 <= MSEL && MSEL+1 <= MFIRST
        ASSERT MFIRST+1 <= MHELD && MHELD+1 <= MN && MN+1 <= MX0 && MX0+2 <= MW && MW+2 <= SWALLOW && SWALLOW+1 <= DBTN
        ASSERT DBTN+1 <= ATX && ATX+2 <= ATY && ATY+2 <= $E7F0

ptrinit:call vopen
        REG $48,49
        ld hl,arrow
        ld de,$8000
        ld bc,512
        ldir
        call vclose
        ld a,4
        call creg
        and 8                   ; the new keys
        ret z
        ld (HASKEYS),a
        xor a
        ld (MHAVE),a
        ld (MBTN),a
        REG $24,1               ; they press no stock key
        ld hl,256
        ld (PX),hl
        ld hl,192
        ld (PY),hl
        jp ptrspr

; the pointer's two records at PX, PY
ptrspr: ld ix,SPR
        ld hl,(PX)
        ld (ix+0),l
        ld (ix+1),h
        ld (ix+8),l
        ld (ix+9),h
        ld hl,(PY)
        ld (ix+2),l
        ld (ix+3),h
        ld de,16
        add hl,de
        ld (ix+10),l
        ld (ix+11),h
        ld (ix+4),PSHAPE
        ld (ix+12),PSHAPE+1
        ld (ix+5),1
        ld (ix+13),1
        ld a,1
        ld (SDIRTY),a
        ret

; from the interrupt (AF and HL already kept)
ptrisr: push bc
        push de
        push ix
        in a,(SELECT)
        push af
        ld a,(HASKEYS)
        or a
        jp z,.spr
        call mouse
        ld a,$20
        call creg
        ld c,a                  ; arrows in 0-3, F1 in 4
        ld a,$21
        call creg
        and $80                 ; left Alt
        ld b,a
        ld a,$22
        call creg
        and 1                   ; right Alt
        or b
        ld b,a
        ld a,c
        and $10
        or b
        ld hl,MBTN
        or (hl)
        ld hl,BTN
        jr z,.up
        ld a,(hl)
        or a
        jr nz,.move
        ld (hl),1
        ld a,1
        ld (CLICK),a
        ld hl,(PX)
        ld (CX),hl
        ld hl,(PY)
        ld (CY),hl
        jr .move
.up:    ld a,(hl)
        or a
        jr z,.move
        ld (hl),0               ; just let go: where, for a main loop that looks later
        ld hl,(PX)
        ld (UX),hl
        ld hl,(PY)
        ld (UY),hl
.move:  ld a,(EDARROWS)
        or a
        jr z,.arrows
        ld c,0
.arrows:ld a,c
        and 15
        ld hl,HELD
        jr nz,.held
        ld (hl),a
        jr .spr
.held:  ld a,(hl)
        cp 30
        jr nc,.sp
        inc (hl)
.sp:    ld a,(hl)
        ld de,2
        cp 10
        jr c,.go
        ld e,4
        cp 24
        jr c,.go
        ld e,8
.go:    ld hl,(PX)
        bit 0,c                 ; left
        jr z,.r
        or a
        sbc hl,de
        jr nc,.r
        ld hl,0
.r:     bit 1,c
        jr z,.x
        add hl,de
        push hl
        push de
        ld de,512
        or a
        sbc hl,de
        pop de
        pop hl
        jr c,.x
        ld hl,511
.x:     ld (PX),hl
        ld hl,(PY)
        bit 2,c                 ; up
        jr z,.d
        or a
        sbc hl,de
        jr nc,.d
        ld hl,0
.d:     bit 3,c
        jr z,.y
        add hl,de
        push hl
        ld de,384
        or a
        sbc hl,de
        pop hl
        jr c,.y
        ld hl,383
.y:     ld (PY),hl
        call ptrspr
.spr:   ld a,(SDIRTY)
        or a
        jr z,.done
        xor a
        ld (SDIRTY),a
        REG $60,0
        ld a,$61
        out (SELECT),a
        ld hl,SPR
        ld bc,SPRN*8*256+DATA
        otir
        REG $64,11              ; shown, take the records; on all 384 lines (bit 3)
.done:  pop af
        out (SELECT),a
        pop ix
        pop de
        pop bc
        ret

; from the interrupt: the pointer moves by what the mouse's counters have changed; MBTN. A mouse that has just appeared
; only gives its place, so the pointer does not jump.
mouse:  ld bc,MOUSEB
        in a,(c)
        cpl
        and 2
        ld (MBTN),a
        ld b,$FB
        in d,(c)                ; x
        ld b,$FF
        in e,(c)                ; y: never $FF with a mouse
        ld a,e
        inc a
        jr nz,.has
        xor a
        ld (MHAVE),a
        ld (MBTN),a
        ret
.has:   ld hl,(MLASTX)          ; L = x, H = y as they were
        ld a,d
        ld (MLASTX),a
        ld a,e
        ld (MLASTY),a
        ld a,(MHAVE)
        or a
        ld a,1
        ld (MHAVE),a
        ret z
        ld a,d
        sub l
        ld d,a                  ; D = counts to the right
        ld a,h
        sub e
        ld e,a                  ; E = counts down the screen
        or d
        ret z
        push de
        ld a,d
        ld hl,(PX)
        ld bc,511
        call mstep
        ld (PX),hl
        pop de
        ld a,e
        ld hl,(PY)
        ld bc,383
        call mstep
        ld (PY),hl
        jp ptrspr

; HL = a place, A = a change in counts (signed), BC = the last place: HL = the new place, 0 to BC
mstep:  ld e,a
        add a,a
        sbc a,a
        ld d,a
        ex de,hl
        add hl,hl               ; two pixels, or screen lines, a count
        add hl,de
        bit 7,h
        jr z,.p
        ld hl,0
        ret
.p:     push hl
        or a
        sbc hl,bc
        pop hl
        ret c
        ld h,b
        ld l,c
        ret

; a program's call: HL = x, B = y (units) of the last click inside its window
K_MOUSE:ld hl,(MOUSEX)
        ld a,(MOUSEY)
        ld b,a
        ret

; ---- the main loop's part ------------------------------------------------------------------------------------------
pointer:ld a,(MENU)
        or a
        jp nz,x_menustep
        ld a,(DLG)
        cp 3
        jp nc,x_dlgstep
        ld a,(CLICK)
        or a
        jr z,dragstep
        call dragstep           ; what was held was let go before this press: that first
        xor a
        ld (CLICK),a
        call msgclear
        call press
dragstep:
        ld a,(BTN)
        or a
        jr nz,.held
        ld (PDRAG),a
.held:  ld a,(DRAG)
        or a
        ret z
        ld a,(ZCNT)
        or a
        jp z,.stop
        ld a,(ZLIST)
        call winrec
        call heldat
        ld a,(DRAG)
        cp 5
        jp z,x_dragfile
        dec a
        jr z,.move
        dec a
        jr z,.size
        ld a,(DBTN)             ; the close or zoom box: acts if let go inside it
        or a
        ret nz
        ld a,(DRAG)
        ld b,a
        xor a
        ld (DRAG),a
        push bc
        ld hl,(ATY)
        srl h
        rr l
        ld c,l
        ld hl,(ATX)
        pop de
        ld a,d
        cp 4
        jr z,.zoom
        call inclose
        jp c,k_close
        ret
.zoom:  call inzoom
        jp c,zoom
        ret
.move:  ld hl,(ATY)
        srl h
        rr l
        ld de,(GRABY)
        or a
        sbc hl,de
        ex de,hl
        ld hl,(ATX)
        ld bc,(GRABX)
        or a
        sbc hl,bc
        call moveto
        jr .rel
.size:  ld hl,(ATY)
        srl h
        rr l
        ld de,(GRABY)
        add hl,de
        ld e,(ix+WIN_Y)
        ld d,0
        or a
        sbc hl,de
        ex de,hl
        ld hl,(ATX)
        ld bc,(GRABX)
        add hl,bc
        ld c,(ix+WIN_X)
        ld b,(ix+WIN_X+1)
        or a
        sbc hl,bc
        call sizeto
.rel:   ld a,(DBTN)
        or a
        ret nz
.stop:  ld a,(DRAG)
        cp 5                    ; a file held and no window left: the Trash is unlit and painted again
        jp z,x_dragend
        xor a
        ld (DRAG),a
        ret

; DBTN, ATX, ATY: the button, and where the pointer is for what it holds: where it was let go, once it has been (a press not
; yet looked at means it was), else where it is now. Read in one piece: the interrupt moves all of them.
heldat: di
        ld a,(CLICK)
        or a
        jr nz,.up
        ld a,(BTN)
        or a
        jr nz,curat.now
.up:    xor a
        ld (DBTN),a
        ld hl,(UX)
        ld (ATX),hl
        ld hl,(UY)
        ld (ATY),hl
        ei
        ret
; the same, but where the pointer is now whether the button is down or not
curat:  di
        ld a,(BTN)
.now:   ld (DBTN),a
        ld hl,(PX)
        ld (ATX),hl
        ld hl,(PY)
        ld (ATY),hl
        ei
        ret

; the same for the zoom box: 28 from the right edge, as the close box is 12 from the left
inzoom: ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        or a
        sbc hl,de
        ld de,40
        add hl,de
; IX = the front window, HL = x, C = y (units): carry = inside its close box
inclose:ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        or a
        sbc hl,de
        ccf
        ret nc
        ld de,-12
        add hl,de
        ld a,h
        or a
        jr nz,.no
        ld a,l
        cp 16
        ret nc
        ld a,c
        sub (ix+WIN_Y)
        sub 3
        cp 6
        ret
.no:    or a
        ret

; the button has gone down at CX, CY: the front-most window there is raised; its title bar is held to move it, its corner
; to size it, its close box to close it (if it was in front already), and a click inside goes to the program (API 5)
press:  ld hl,(CY)
        srl h
        rr l
        ld c,l                  ; C = y in units
        ld a,c
        cp 8                    ; the menu bar
        jr nc,.win
        ld hl,(CX)
        call x_titleat
        ret c
        ld hl,MFIRST
        ld (hl),1
        ld hl,MHELD
        ld (hl),1
        jp x_menuopen
.win:   ld b,0                  ; the place in the list
.w:     ld a,(ZCNT)
        cp b
        jp z,x_deskpress        ; no window there: the desk's icons
        jp c,x_deskpress
        ld hl,ZLIST
        ld e,b
        ld d,0
        add hl,de
        ld a,(hl)
        push af
        call winrec
        ld hl,(CX)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        or a
        sbc hl,de
        jr c,.n                 ; left of it
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        or a
        sbc hl,de
        jr nc,.n
        ld a,c
        sub (ix+WIN_Y)
        jr c,.n
        cp (ix+WIN_H)
        jr c,.hit
.n:     pop af
        inc b
        jr .w
.hit:   call x_deskoff          ; no icon stays chosen
        pop af                  ; A = window, B = its place
        push bc
        push af
        ld a,b
        or a
        jr z,.front
        pop af
        push af
        call k_open
.front: pop af
        push af
        call winrec
        pop de                  ; D = window
        pop bc                  ; B = the place it had, C = y
        ld a,c
        sub (ix+WIN_Y)          ; A = units down the window
        cp 12
        jr nc,.body
        ld a,b
        or a
        jr nz,.title
        push de
        ld hl,(CX)
        call inclose
        pop de
        jr nc,.title
        ld a,3
        ld (DRAG),a
        ret
.title: ld a,b
        or a
        jr nz,.dbl
        push de
        push bc
        ld hl,(CX)
        call inzoom
        pop bc
        pop de
        jr nc,.dbl
        ld a,4
        ld (DRAG),a
        ret
.dbl:   push bc
        push de
        call doubled
        pop de
        pop bc
        jp c,zoom
        ld hl,(CX)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        or a
        sbc hl,de
        ld (GRABX),hl
        ld a,c
        sub (ix+WIN_Y)
        ld l,a
        ld h,0
        ld (GRABY),hl
        ld a,1
        ld (DRAG),a
        ret
.body:  ld a,(ix+WIN_X)         ; the grow box: the last 12 pixels of the last 6 units
        add a,(ix+WIN_W)
        ld l,a
        ld a,(ix+WIN_X+1)
        adc a,(ix+WIN_W+1)
        ld h,a
        push de
        ld de,(CX)
        or a
        sbc hl,de               ; HL = right edge - x, over 0
        pop de
        ld a,h
        or a
        jr nz,.content
        ld a,l
        cp 13
        jr nc,.content
        ld a,(ix+WIN_Y)
        add a,(ix+WIN_H)
        sub c                   ; bottom - y, over 0
        cp 7
        jr nc,.content
        ld (GRABX),hl
        ld l,a
        ld h,0
        ld (GRABY),hl
        ld a,2
        ld (DRAG),a
        ret
.content:
        ld a,b
        or a
        ret nz                  ; a click on a window behind only raises it
        ld hl,(CX)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        or a
        sbc hl,de
        ld (MOUSEX),hl
        ld a,c
        sub (ix+WIN_Y)
        ld (MOUSEY),a
        ld a,(ZLIST)
        call mapprog
        ld a,($800E)
        cp 5                    ; a program from before clicks does not get them
        ret c
        ld a,(ZLIST)
        inc a
        ld (PDRAG),a
        ld c,2
        jp tokey
; a press on a title bar, D = the window, C = y: carry = the second of a double click
doubled:ld a,(LTWIN)
        dec a
        cp d
        jr nz,.first
        ld hl,(FRAMES)
        ld de,(LTAT)
        or a
        sbc hl,de
        ld de,30                ; half a second
        or a
        sbc hl,de
        jr nc,.first
        ld hl,(CX)
        ld de,(LTX)
        call .near
        jr nc,.first
        ld hl,(CY)
        ld de,(LTY)
        call .near
        jr nc,.first
        xor a
        ld (LTWIN),a
        scf
        ret
.first: ld a,(ZLIST)            ; (the window pressed is in front by now)
        inc a
        ld (LTWIN),a
        ld hl,(FRAMES)
        ld (LTAT),hl
        ld hl,(CX)
        ld (LTX),hl
        ld hl,(CY)
        ld (LTY),hl
        or a
        ret
.near:  or a                    ; carry = HL within 6 of DE
        sbc hl,de
        ld de,6
        add hl,de
        ld de,13
        or a
        sbc hl,de
        ret
arrow:  INCBIN "build/pointer.bin"
