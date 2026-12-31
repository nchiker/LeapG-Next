; "Programs": the card's *.LGP files as a grid of icons with their names (docs/LAUNCHER.md). A click selects, a double
; click or ENTER opens; J and K (and, with a mouse, the arrows) move; Page Up / Down; R reads the card again, and so does
; coming to the front (nothing is painted if the list is the same). A built-in;
; it uses api.inc only. The kernel sends it key 1 when its window is asked for.
;
; The card is read a file at a time, from tick, after the window is on the screen: names first (the directory), then each
; program's header, name and icon. What has been read is kept (by name and size) until R. Icons are kept in pages (7 a
; page, K_PGTAKE); only as many as are needed.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"

NAMES   equ 96
ROWP    equ 42                  ; a row's pitch in y units; a cell is 38 high, its icon at 2, its name at 28
CELLMIN equ 86                  ; the window's width - 8 holds this many columns
TOPY    equ 14                  ; the first row, from the window's top
ICW     equ 48
ICBYTES equ 1152
PERPAGE equ 7                   ; icons in a page of 8K
KEY     equ 1                   ; the icons' see-through colour
SLOTSZ  equ 32                  ; a slot: name (8), size (2), state, used, icon, 3 spare, the name shown (16)
S_SIZE  equ 8
S_STATE equ 10                  ; 0 not read, 1 its icon is kept, 2 it has none, 3 it failed (read at the next asking)
S_USED  equ 11
S_ICON  equ 12                  ; its icon's number + 1, once it has had one (kept when the slot changes hands)
S_DNAME equ 16

COUNT   equ $C000
SEL     equ $C001
STATE   equ $C002               ; 0 not read, 1 read, 2 no card
BUSY    equ $C003               ; 1 while something of the card is still to be read (the tests wait on it)
WINP    equ $C004
TOP     equ $C006               ; the first row shown
LASTH   equ $C007
LASTW   equ $C008               ; word
SCAN    equ $C00A               ; turns until the directory is read, 0 none
NPAGES  equ $C00B               ; pages of icons taken
LCLICK  equ $C00C               ; the last click's cell + 1
LTIME   equ $C00D               ; word: its K_FRAMES
COLS    equ $C00F
CELLW   equ $C010
FIT     equ $C011               ; rows that fit
TOTAL   equ $C012               ; rows there are
NC      equ $C013               ; entries found by this scan
FIRST   equ $C014               ; word: K_DIR's entry
PB0     equ $C016               ; what is being painted: y units from, to
PB1     equ $C017
CELL    equ $C018               ; the cell being worked on (its place in the list)
CX      equ $C019               ; word
CY      equ $C01B
SLOT    equ $C01C
NICONS  equ $C01D               ; icon numbers given out
WASFRONT equ $C04D              ; K_FRONT, the last answer
NAMEZ   equ $C020               ; 9 bytes
NAMEBUF equ $C030               ; 24 bytes: a file name, or the name being drawn
SELNAME equ $C050               ; 8: the chosen file's name, over a reading of the directory
NLEN    equ $C04A
NWID    equ $C04B               ; word
LIST    equ $C100               ; NAMES slots
ORDER   equ $CD00               ; by place in the list: its slot
DIRBUF  equ $CE00               ; 256
HEAD    equ $CF00               ; 57
ICBUF   equ $D000               ; 1152
TEMP    equ $D600               ; NAMES x 10: a scan's name (8) and size (2)
        ASSERT LIST+NAMES*SLOTSZ <= ORDER && TEMP+NAMES*10 <= $E000

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 76 : db 34, 116 : dw 360
        db title_-title
title:  db "Programs"
title_:

init:   ld a,3                  ; with a mouse the arrows are mine; the plain keys stay the desktop's
        call K_GRAB
.give:  ld a,1                  ; started afresh (BREAK): the pages from before are given back
        call K_PGGIVE
        jr nc,.give
        ret

; ---- the layout ------------------------------------------------------------------------------------------------------
; COLS, CELLW, FIT, TOTAL from the window at WINP; TOP kept in range
layout: ld ix,(WINP)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,8
        or a
        sbc hl,de
        ld de,CELLMIN
        call divw
        or a
        jr nz,.c
        inc a
.c:     ld (COLS),a
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,12
        or a
        sbc hl,de
        ld e,a
        ld d,0
        call divw
        and $FE
        ld (CELLW),a
        ld a,(ix+WIN_H)
        sub TOPY
        jr nc,.h
        xor a
.h:     ld c,ROWP
        call div8
        ld a,b
        or a
        jr nz,.f
        inc a
.f:     ld (FIT),a
        ld a,(COLS)
        ld c,a
        ld a,(COUNT)
        add a,c
        dec a
        call div8
        ld a,b
        ld (TOTAL),a
        ld hl,FIT               ; TOP <= max(0, TOTAL - FIT)
        sub (hl)
        jr nc,.m
        xor a
.m:     ld hl,TOP
        cp (hl)
        ret nc
        ld (hl),a
        ret
; A / C: B = the quotient, A = what is left
div8:   ld b,0
.l:     cp c
        ret c
        sub c
        inc b
        jr .l
; HL / DE: A = the quotient (under 256)
divw:   ld b,0
.l:     or a
        sbc hl,de
        jr c,.d
        inc b
        jr .l
.d:     ld a,b
        ret

; scroll so that the chosen one shows: carry = TOP changed
ensure: ld a,(COLS)
        ld c,a
        ld a,(SEL)
        call div8               ; B = its row
        ld hl,TOP
        ld a,b
        cp (hl)
        jr c,.set
        ld a,(FIT)
        ld c,a
        ld a,(hl)
        add a,c                 ; the first row below
        dec a
        cp b
        ret nc                  ; (carry clear)
        ld a,b
        sub c
        inc a
.set:   ld (hl),a
        scf
        ret

; A = a place in the list, within what shows: CX, CY = its cell on the screen. Carry = it does not show.
cellat: ld c,a
        ld a,(COLS)
        ld b,a
        ld a,(TOP)
        ld d,0
        or a
        jr z,.z
.m:     push af
        ld a,d
        add a,b
        ld d,a
        pop af
        dec a
        jr nz,.m
.z:     ld a,c
        sub d                   ; the place among what shows
        ret c
        ld c,b
        call div8               ; B = row, A = column
        ld e,a
        ld a,(FIT)
        ld c,a
        ld a,b
        cp c
        ccf
        ret c
        ld ix,(WINP)
        ld a,(ix+WIN_Y)
        add a,TOPY
        inc b
        jr .y
.yl:    add a,ROWP
.y:     djnz .yl
        ld (CY),a
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        inc hl
        inc hl
        ld a,(CELLW)
        ld c,a
        ld b,0
        inc e
        jr .x
.xl:    add hl,bc
.x:     dec e
        jr nz,.xl
        ld (CX),hl
        or a
        ret

; ---- painting again ---------------------------------------------------------------------------------------------------
redraw: ld ix,(WINP)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld a,(ix+WIN_H)
        dec a
        ld c,a
        ld b,12
        ld hl,2
        jp K_INVWIN
; A = a place: its cell again, if it shows
invcell:call cellat
        ret c
        ld ix,(WINP)
        ld hl,(CX)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        or a
        sbc hl,de
        push hl
        ld a,(CELLW)
        ld e,a
        ld d,0
        add hl,de
        ex de,hl
        pop hl
        ld a,(CY)
        sub (ix+WIN_Y)
        ld b,a
        add a,40
        ld c,a
        cp (ix+WIN_H)
        jr c,.ok
        ld c,(ix+WIN_H)
        dec c
.ok:    jp K_INVWIN

; ---- keys and clicks -------------------------------------------------------------------------------------------------
key:    ld (WINP),ix
        cp 1
        jp z,ask
        cp "r"
        jp z,reread
        push af
        call layout
        pop af
        cp 13
        jp z,enter
        cp 2
        jp z,click
        cp "j"
        jr z,.next
        cp KEY_RIGHT
        jr z,.next
        cp "k"
        jr z,.prev
        cp KEY_LEFT
        jr z,.prev
        cp KEY_UP
        jr z,.up
        cp KEY_DOWN
        jr z,.down
        cp KEY_PGUP
        jr z,.pgup
        cp KEY_PGDN
        jr z,.pgdn
        ret
.next:  ld a,(SEL)
        inc a
        jr .to
.prev:  ld a,(SEL)
        or a
        ret z
        dec a
        jr .to
.up:    ld a,(COLS)
        ld c,a
        ld a,(SEL)
        sub c
        ret c
        jr .to
.down:  ld a,(COLS)
        ld c,a
        ld a,(SEL)
        add a,c
        ld hl,COUNT
        cp (hl)
        jr c,.to
        ld a,(SEL)              ; a shorter last row: to its last, from the row above
        call div8
        ld a,(TOTAL)
        dec a
        cp b
        ret z
        ld a,(COUNT)
        dec a
        jr .to
.pgup:  call page
        ld a,(SEL)
        sub c
        jr nc,.to
        xor a
        jr .to
.pgdn:  call page
        ld a,(SEL)
        add a,c
        jr c,.last
        ld hl,COUNT
        cp (hl)
        jr c,.to
.last:  ld a,(COUNT)
        or a
        ret z
        dec a
.to:    ld hl,COUNT
        cp (hl)
        ret nc
; A = a place: chosen, and shown
select: ld hl,SEL
        cp (hl)
        jr z,.same
        ld c,(hl)
        ld (hl),a
        push bc
        call ensure
        pop bc
        jp c,redraw
        ld a,c
        call invcell
        ld a,(SEL)
        jp invcell
.same:  call ensure
        jp c,redraw
        ret
; C = the cells that show
page:   ld a,(COLS)
        ld c,a
        ld a,(FIT)
        ld b,a
        xor a
.l:     add a,c
        djnz .l
        ld c,a
        ret

click:  call K_MOUSE            ; HL = x, B = y, from the window's corner
        ld ix,(WINP)
        ld a,(FIT)
        ld c,a
        ld a,(TOTAL)
        cp c
        jr c,.grid
        jr z,.grid
        push hl
        ld e,(ix+WIN_W)         ; the scroll bar: the last 10 pixels
        ld d,(ix+WIN_W+1)
        ex de,hl
        push bc
        ld bc,10
        or a
        sbc hl,bc
        pop bc
        or a
        sbc hl,de               ; (w - 10) - x
        pop hl
        jr c,.bar
.grid:  ld a,b
        sub TOPY
        ret c
        ld c,ROWP
        call div8               ; B = the row, A = how far down it
        cp 40
        ret nc
        ld a,(FIT)
        ld c,a
        ld a,b
        cp c
        ret nc
        dec hl
        dec hl
        bit 7,h
        ret nz
        ld a,(CELLW)
        ld e,a
        ld d,0
        push bc
        call divw               ; A = the column
        pop bc
        ld e,a
        ld a,(COLS)
        ld c,a
        ld a,e
        cp c
        ret nc
        ld a,(TOP)
        add a,b
        ld b,a
        ld a,e
        inc b
        jr .m
.ml:    add a,c
.m:     djnz .ml
        ld hl,COUNT
        cp (hl)
        ret nc
        ld e,a                  ; the place
        inc a
        ld d,a
        call K_FRAMES
        push hl
        ld a,(LCLICK)
        cp d
        jr nz,.first
        ld bc,(LTIME)
        or a
        sbc hl,bc
        ld a,h
        or a
        jr nz,.first
        ld a,l
        cp 30                   ; half a second
        jr nc,.first
        pop hl
        xor a
        ld (LCLICK),a
        ld a,e
        ld (SEL),a
        jp open
.first: pop hl
        ld (LTIME),hl
        ld a,d
        ld (LCLICK),a
        ld a,e
        jp select
.bar:   push bc
        call thumb              ; A = the thumb's top, from the window's
        pop bc
        ld c,a
        ld a,(FIT)
        ld d,a
        ld a,b
        cp c
        ld hl,TOP
        jr c,.back
        ld a,(hl)
        add a,d
        ld (hl),a
        jr .moved
.back:  ld a,(hl)
        sub d
        jr nc,.s
        xor a
.s:     ld (hl),a
.moved: call layout             ; (clamps)
        jp redraw

enter:  call ensure             ; (the scroll bar may have moved it out of sight)
        call c,redraw
open:   ld a,(COUNT)
        or a
        ret z
        ld a,(SEL)
        call slotof
        call slotat
        ld de,NAMEZ
        ld bc,8
        ldir
        xor a
        ld (de),a
        ld hl,NAMEZ
        jp K_RUN

; A = a place: A = its slot
slotof: ld l,a
        ld h,ORDER/256
        ld a,(hl)
        ret
; A = a slot: HL = it
slotat: ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,LIST
        add hl,de
        ret

; ---- reading the card -------------------------------------------------------------------------------------------------
ask:    ld hl,LIST+S_STATE      ; what failed is tried again
        ld de,SLOTSZ
        ld b,NAMES
.f:     ld a,(hl)
        cp 3
        jr nz,.n
        ld (hl),0
.n:     add hl,de
        djnz .f
        ld a,2                  ; (the window is painted first, with what is known)
        ld (SCAN),a
        ld a,1
        ld (BUSY),a
        ret
reread: ld hl,LIST+S_STATE      ; everything again: generic icons at once, then the card
        ld de,SLOTSZ
        ld b,NAMES
.z:     ld (hl),0
        add hl,de
        djnz .z
        call ask
        jp redraw

tick:   ld (WINP),ix
        call K_FRONT            ; come to the front: the directory again
        ld hl,WASFRONT
        cp (hl)
        ld (hl),a
        jr z,.sized
        or a
        call nz,ask
.sized: ld ix,(WINP)
        ld a,(LASTH)            ; the grid follows the size, which the kernel does not repaint whole
        cp (ix+WIN_H)
        jr nz,.size
        ld hl,(LASTW)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        or a
        sbc hl,de
        jr z,.same
.size:  ld a,(ix+WIN_H)
        ld (LASTH),a
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld (LASTW),hl
        call layout
        call ensure
        jp redraw
.same:  ld a,(SCAN)
        or a
        jr z,.load
        dec a
        ld (SCAN),a
        ret nz
        jp scan
.load:  ld a,(STATE)            ; put back open at the start, not asked for: read all the same
        or a
        jp z,ask
        ld a,(BUSY)
        or a
        ret z
        call layout
        call page               ; first what shows
        ld a,(TOP)
        ld b,a
        ld a,(COLS)
        ld e,a
        xor a
        inc b
        jr .m
.ml:    add a,e
.m:     djnz .ml
        ld b,c
.v:     ld hl,COUNT
        cp (hl)
        jr nc,.all
        ld (CELL),a
        call unread
        jr z,.one
        ld a,(CELL)
        inc a
        djnz .v
.all:   xor a
.a:     ld hl,COUNT
        cp (hl)
        jr nc,.none
        ld (CELL),a
        call unread
        jr z,.one
        ld a,(CELL)
        inc a
        jr .a
.none:  xor a
        ld (BUSY),a
        ret
.one:   call K_FRAMES
        push hl
        call load
        call K_FRAMES
        pop de
        or a
        sbc hl,de
        ld a,h                  ; a wait given up takes 768 frames or more: the card is not answering. A shorter turn that
        cp 3                    ; got no icon had its answer
        jr c,.did
        ld a,(SLOT)
        call slotat
        ld de,S_STATE
        add hl,de
        ld a,(hl)
        cp 1
        jr z,.did
        ld (hl),0               ; not read: the next ask tries again
        xor a
        ld (BUSY),a
.did:   ld a,(CELL)
        jp invcell
; A = a place: Z = its slot is not read yet. SLOT set. Keeps BC.
unread: call slotof
        ld (SLOT),a
        push bc
        call slotat
        ld de,S_STATE
        add hl,de
        pop bc
        ld a,(hl)
        or a
        ret

; SLOT: its file's header, name and icon read and kept
load:   ld a,(SLOT)             ; shown by the file's name until the block says otherwise
        call slotat
        ld d,h
        ld e,l
        push hl
        ld bc,S_DNAME
        add hl,bc
        ex de,hl
        ld bc,8
        ldir
        ld b,8
        xor a
.dz:    ld (de),a
        inc de
        djnz .dz
        pop hl
        ld de,NAMEBUF
        ld b,8
.n:     ld a,(hl)
        or a
        jr z,.ext
        ld (de),a
        inc hl
        inc de
        djnz .n
.ext:   ld hl,dotlgp
        ld bc,5
        ldir
        ld hl,NAMEBUF
        call K_ROPEN
        jp c,failed
        ld de,HEAD
        ld bc,57
        call exact
        jp c,.bad
        ld a,(HEAD+12)
        cp "L"
        jp nz,.no
        ld a,(HEAD+14)
        rla
        jp nc,.no               ; no icon block
        ld de,HEAD
        ld bc,20
        call exact
        jp c,.bad
        ld hl,(HEAD)
        ld de,"C"*256+"I"
        or a
        sbc hl,de
        jp nz,.no
        ld hl,(HEAD+2)
        ld de,20+ICBYTES
        or a
        sbc hl,de
        jp c,.no
        ld hl,(HEAD+2)
        ld de,$2001
        or a
        sbc hl,de
        jp nc,.no
        ld de,ICBUF
        ld bc,ICBYTES
        call exact
        jp c,.bad
        call K_RCLOSE
        ld a,(HEAD+4)           ; its name, if it has one
        or a
        jr z,.icon
        ld a,(SLOT)
        call slotat
        ld de,S_DNAME
        add hl,de
        ex de,hl
        ld hl,HEAD+4
        ld bc,15
        ldir
        xor a
        ld (de),a
.icon:  ld a,(SLOT)             ; a place for its icon: its slot's number, or the next one
        call slotat
        ld de,S_ICON
        add hl,de
        ld a,(hl)
        or a
        jr nz,.num
        ld a,(NICONS)
        inc a
        ld (NICONS),a
        ld (hl),a
.num:   dec a                   ; page: number / 7
        ld c,PERPAGE
        call div8
        inc b
.pg:    ld a,(NPAGES)
        cp b
        jr nc,.have
        push bc
        ld a,1
        call K_PGTAKE
        pop bc
        jp c,failed             ; no memory: the generic icon
        ld hl,NPAGES
        inc (hl)
        jr .pg
.have:  ld a,(SLOT)
        call iconat             ; HL = where, its page shown
        ex de,hl
        ld hl,ICBUF
        ld bc,ICBYTES
        ldir
        ld a,255
        call K_BANK
        ld c,1
        jr state
.bad:   call K_RCLOSE
        jr failed
.no:    call K_RCLOSE
none:   ld c,2
        jr state
failed: ld c,3
; C = the state of SLOT
state:  ld a,(SLOT)
        call slotat
        ld de,S_STATE
        add hl,de
        ld (hl),c
        ret
dotlgp: db ".LGP",0

; BC bytes to DE: carry = not all (a failed file is given up by the kernel; K_RCLOSE then does nothing)
exact:  push bc
        call K_READ
        pop hl
        ret c
        or a
        sbc hl,bc
        ret z
        scf
        ret

; A = a slot with an icon number: its page shown at $A000, HL = its icon there
iconat: call slotat
        ld de,S_ICON
        add hl,de
        ld a,(hl)
        dec a
        ld c,PERPAGE
        call div8               ; B = page, A = which in it
        push af
        ld a,b
        call K_BANK
        pop af
        ld hl,$A000
        ld de,ICBYTES
        inc a
        jr .x
.l:     add hl,de
.x:     dec a
        jr nz,.l
        ret

; ---- the directory ------------------------------------------------------------------------------------------------------
scan:   xor a
        ld (NC),a
        ld (FIRST),a
        ld (FIRST+1),a
.page:  ld hl,(FIRST)
        ld de,DIRBUF
        call K_DIR
        jr c,.fail
        ld c,a
        or a
        jr z,.read
        ld b,a
        ld hl,DIRBUF
.e:     push bc
        push hl
        call take
        pop hl
        ld de,16
        add hl,de
        pop bc
        djnz .e
        ld a,c
        cp 16
        jr c,.read
        ld hl,(FIRST)
        ld de,16
        add hl,de
        ld (FIRST),hl
        jr .page
.fail:  call keep               ; before COUNT goes (it does nothing once nothing is listed)
        ld a,(STATE)
        push af
        ld a,2
        ld (STATE),a
        xor a
        ld (COUNT),a
        ld (BUSY),a
        ld (SEL),a
        ld (TOP),a
        pop af
        cp 2                    ; it said so already
        ret z
        jp redraw
.read:  call keep
        call sort
        call differs            ; the same names and sizes: nothing to paint (BUSY stays, for what is still to be read)
        ret z
        call assign
        ld a,(NC)
        ld (COUNT),a
        ld a,1
        ld (STATE),a
        ld (BUSY),a
        call find
        ld a,(COUNT)
        ld hl,SEL
        or a
        jr z,.zero
        dec a
        cp (hl)
        jr nc,.ok
.zero:  ld (hl),a
.ok:    call layout
        call ensure
        jp redraw

; Z = the card was read before and TEMP is the list as it stands
differs:ld a,(STATE)
        cp 1
        ret nz
        ld a,(NC)
        ld hl,COUNT
        cp (hl)
        ret nz
        or a
        ret z
        ld b,a
        ld c,0
.e:     ld a,c
        call tempat
        push hl
        ld a,c
        call slotof
        call slotat
        pop de
        push bc
        ld b,10                 ; name and size
.c:     ld a,(de)
        cp (hl)
        jr nz,.no
        inc hl
        inc de
        djnz .c
.no:    pop bc
        ret nz
        inc c
        djnz .e
        xor a
        ret

; the chosen file's name put by (the last one, while nothing is listed)
keep:   ld a,(COUNT)
        or a
        ret z
        ld a,(SEL)
        call slotof
        call slotat
        ld de,SELNAME
        ld bc,8
        ldir
        ret
; SEL = that file's place in the new list, if it is there
find:   ld a,(COUNT)
        ld b,a
        ld c,0
        or a
        ret z
.f:     ld a,c
        call slotof
        push bc
        call slotat
        ld de,SELNAME
        ld b,8
.c:     ld a,(de)
        cp (hl)
        jr nz,.no
        inc hl
        inc de
        djnz .c
        pop bc
        ld a,c
        ld (SEL),a
        ret
.no:    pop bc
        inc c
        djnz .f
        ret

; HL = a directory entry: kept in TEMP if it is a NAME.LGP and there is room
take:   ld a,(NC)
        cp NAMES
        ret nc
        push hl
        ld b,9                  ; the dot
.dot:   ld a,(hl)
        cp "."
        jr z,.ext
        or a
        jr z,.no
        inc hl
        djnz .dot
.no:    pop hl
        ret
.ext:   ld c,b                  ; 1: the name is 8 letters, so no zero follows the extension
        inc hl
        ld de,dotlgp+1
        ld b,3
.x:     ld a,(de)
        cp (hl)
        jr nz,.no
        inc hl
        inc de
        djnz .x
        dec c
        jr z,.keep
        ld a,(hl)
        or a
        jr nz,.no
.keep:  ld a,(NC)
        call tempat
        ex de,hl
        ld h,d
        ld l,e
        ld b,8                  ; zero first
        xor a
.z:     ld (hl),a
        inc hl
        djnz .z
        pop hl
        push hl
        push de
        ld b,8
.c:     ld a,(hl)
        cp "."
        jr z,.done
        ld (de),a
        inc hl
        inc de
        djnz .c
.done:  pop de
        ld hl,8
        add hl,de
        ex de,hl
        pop hl
        ld bc,12                ; the size's low word
        add hl,bc
        ldi
        ldi
        ld hl,NC
        inc (hl)
        ret
; A = an index: HL = its TEMP record
tempat: ld l,a
        ld h,0
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de               ; 10 x
        ld de,TEMP
        add hl,de
        ret

; by name: neighbours swapped until none is out of order
sort:   ld a,(NC)
        cp 2
        ret c
        dec a
        ld b,a                  ; pairs
        ld c,0                  ; swapped
        ld hl,TEMP
.p:     push bc
        push hl
        ld d,h
        ld e,l
        ld bc,10
        add hl,bc
        ex de,hl                ; HL = this, DE = the next
        ld b,8
.cmp:   ld a,(de)
        cp (hl)
        jr c,.swap
        jr nz,.ok
        inc hl
        inc de
        djnz .cmp
.ok:    pop hl
        pop bc
        jr .next
.swap:  pop hl
        push hl
        ld d,h
        ld e,l
        ld bc,10
        add hl,bc
        ex de,hl
        ld b,10
.s:     ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz .s
        pop hl
        pop bc
        ld c,1
.next:  ld de,10
        add hl,de
        djnz .p
        ld a,c
        or a
        jr nz,sort
        ret

; every entry of TEMP to a slot: the one with its name and size (what was read is kept), else a free one
assign: ld hl,LIST+S_USED
        ld de,SLOTSZ
        ld b,NAMES
.u:     ld (hl),0
        add hl,de
        djnz .u
        ld a,(NC)
        or a
        ret z
        xor a
.f:     ld (CELL),a
        call .find
        ld a,(CELL)
        inc a
        ld hl,NC
        cp (hl)
        jr c,.f
        xor a
        ld (SLOT),a             ; the next free one to look at
        xor a
.g:     ld (CELL),a
        ld l,a
        ld h,ORDER/256
        ld a,(hl)
        cp 255
        call z,.new
        ld a,(CELL)
        inc a
        ld hl,NC
        cp (hl)
        jr c,.g
        ret
.find:  ld l,a
        ld h,ORDER/256
        ld (hl),255
        call tempat
        ex de,hl                ; DE = the entry
        ld hl,LIST
        ld c,0
.s:     push hl
        push de
        ld b,10                 ; name and size
.c:     ld a,(de)
        cp (hl)
        jr nz,.no
        inc hl
        inc de
        djnz .c
        inc hl                  ; (the state)
        ld a,(hl)               ; used
        or a
        jr nz,.no
        ld (hl),1
        pop de
        pop hl
        ld a,(CELL)
        ld l,a
        ld h,ORDER/256
        ld (hl),c
        ret
.no:    pop de
        pop hl
        push de
        ld de,SLOTSZ
        add hl,de
        pop de
        inc c
        ld a,c
        cp NAMES
        jr c,.s
        ret
.new:   ld a,(SLOT)             ; (there are as many slots as entries)
        call slotat
        ld de,S_USED
        add hl,de
        ld a,(hl)
        or a
        jr z,.got
        ld hl,SLOT
        inc (hl)
        jr .new
.got:   ld (hl),1
        ld a,(CELL)
        ld l,a
        ld h,ORDER/256
        ld a,(SLOT)
        ld (hl),a
        ld a,(CELL)
        call tempat
        push hl
        ld a,(SLOT)
        call slotat
        ex de,hl
        pop hl
        push hl
        ld bc,10
        ldir
        xor a
        ld (de),a               ; not read
        ld hl,S_DNAME-10
        add hl,de
        ex de,hl
        pop hl                  ; shown by its file name until it says otherwise
        ld bc,8
        ldir
        ld b,8
        xor a
.z:     ld (de),a
        inc de
        djnz .z
        ret

; ---- painting ---------------------------------------------------------------------------------------------------------
draw:   ld (WINP),ix
        call layout
        call K_PAINTING
        ld a,b
        ld (PB0),a
        ld a,c
        ld (PB1),a
        ld ix,(WINP)
        ld a,(STATE)
        cp 2
        ld hl,nocard
        ld b,nocard_-nocard
        jr z,.say
        ld a,(COUNT)
        or a
        jr nz,.list
        ld a,(STATE)
        or a
        ld hl,reading
        ld b,reading_-reading
        jr z,.say
        ld hl,empty
        ld b,empty_-empty
.say:   ld (GA+4),hl
        ld a,b
        ld (GA+6),a
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld de,12
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,TOPY
        ld l,a
        ld h,0
        ld (GA+2),hl
        xor a
        call G_SETPAIR
        jp G_TEXT
.list:  call page               ; C = the cells that show
        push bc
        ld a,(COLS)
        ld e,a
        ld a,(TOP)
        ld b,a
        xor a
        inc b
        jr .m
.ml:    add a,e
.m:     djnz .ml
        pop bc
        ld b,c
.c:     ld hl,COUNT
        cp (hl)
        jr nc,.bar
        ld (CELL),a
        push bc
        call onecell
        pop bc
        ld a,(CELL)
        inc a
        djnz .c
.bar:   ld a,255
        call K_BANK
        ld a,(FIT)
        ld c,a
        ld a,(TOTAL)
        cp c
        ret c
        ret z
        ld ix,(WINP)            ; the scroll bar: track and thumb
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        add hl,de
        ld de,-9
        add hl,de
        ld (GA),hl
        ld hl,6
        ld (GA+4),hl
        ld a,(ix+WIN_Y)
        add a,TOPY
        ld l,a
        ld h,0
        ld (GA+2),hl
        call track
        ld l,a
        ld h,0
        ld (GA+6),hl
        ld a,6
        call G_SETCOL
        call G_FILL
        call thumb              ; A = its top from the window's, E = its height
        ld ix,(WINP)
        add a,(ix+WIN_Y)
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld d,0
        ld (GA+6),de
        ld a,5
        call G_SETCOL
        jp G_FILL

; A = the track's height: it stops above the grow box
track:  ld ix,(WINP)
        ld a,(ix+WIN_H)
        sub TOPY+9
        ret nc
        xor a
        ret
; A = the thumb's top (from the window's), E = its height
thumb:  call track
        ld (NLEN),a             ; the track
        ld e,a
        ld d,0
        ld a,(FIT)
        call mul                ; HL = track x fit
        ld a,(TOTAL)
        ld e,a
        ld d,0
        call divw
        cp 4
        jr nc,.h
        ld a,4
.h:     ld c,a                  ; C = the height
        ld a,(NLEN)
        sub c
        jr nc,.p
        xor a
.p:     ld e,a
        ld d,0
        push bc
        ld a,(TOP)
        call mul
        ld a,(FIT)
        ld c,a
        ld a,(TOTAL)
        sub c
        ld e,a
        ld d,0
        call divw
        pop bc
        add a,TOPY
        ld e,c
        ret
; HL = DE x A
mul:    ld hl,0
        or a
        ret z
.l:     add hl,de
        dec a
        jr nz,.l
        ret

; the cell at place CELL, if what is being painted reaches it
onecell:call cellat
        ret c
        ld hl,PB1
        ld a,(CY)
        cp (hl)
        ret nc
        add a,40
        dec hl                  ; PB0
        cp (hl)
        ret c
        ret z
        ld a,(CELL)
        ld hl,SEL
        cp (hl)
        jr nz,.icon
        ld a,6                  ; the chosen one: pale blue behind
        call G_SETCOL
        ld hl,(CX)
        inc hl
        inc hl
        ld (GA),hl
        ld a,(CELLW)
        sub 2
        ld l,a
        ld h,0
        ld (GA+4),hl
        ld a,(CY)
        ld l,a
        ld (GA+2),hl
        ld l,38
        ld (GA+6),hl
        call G_FILL
.icon:  ld a,(CELL)
        call slotof
        ld (SLOT),a
        call slotat
        ld de,S_STATE
        add hl,de
        ld a,(hl)
        cp 1
        ld hl,generic
        jr nz,.img
        ld a,(SLOT)
        call iconat
.img:   push hl
        ld a,(CELLW)
        sub ICW
        srl a
        ld e,a
        ld d,0
        ld hl,(CX)
        add hl,de
        ld (GA),hl
        ld a,(CY)
        add a,2
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,ICW
        ld (GA+4),hl
        ld (GA+6),hl
        pop hl
        ld a,KEY
        call G_IMAGEK
        ; the name, cut to the cell
        ld a,(SLOT)
        call slotat
        ld de,S_DNAME
        add hl,de
        ld de,NAMEBUF
        ld b,0
.len:   ld a,(hl)
        or a
        jr z,.fit
        ld (de),a
        inc hl
        inc de
        inc b
        ld a,b
        cp 15
        jr c,.len
.fit:   ld a,b
        ld (NLEN),a
.w:     ld hl,NAMEBUF
        ld (GA+4),hl
        ld a,(NLEN)
        ld (GA+6),a
        call G_TEXTW
        ld (NWID),hl
        ex de,hl
        ld a,(CELLW)
        sub 4
        ld l,a
        ld h,0
        or a
        sbc hl,de
        jr nc,.text
        ld hl,NLEN
        dec (hl)
        jr nz,.w
        ret
.text:  ld hl,(NWID)
        ex de,hl
        ld a,(CELLW)
        ld l,a
        ld h,0
        or a
        sbc hl,de
        srl h
        rr l
        ld de,(CX)
        add hl,de
        ld (GA),hl
        ld a,(CY)
        add a,28
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,NAMEBUF
        ld (GA+4),hl
        ld a,(NLEN)
        ld (GA+6),a
        ld a,(CELL)
        ld hl,SEL
        cp (hl)
        ld a,0
        jr nz,.pair
        ld a,2                  ; blue on pale blue
.pair:  call G_SETPAIR
        jp G_TEXT

reading:db "Reading the card..."
reading_:
empty:  db "No programs (*.LGP) on the card"
empty_:
nocard: db "The card cannot be read"
nocard_:
generic:INCBIN "build/icons/generic.bin"
        ASSERT $ <= $A000       ; a page of icons is shown there
        ds $C000-$,0
        SAVEBIN OUT,$8000,$4000
