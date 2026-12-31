; Files (docs/FILES.md): every file on c: in a window, sorted, with an icon for its kind, its name and size, and the
; free space. api.inc only. FILES.LGP; the built-in "Programs" (programs/files.asm) is another thing.
; - A click chooses, a double click or ENTER opens by kind. Arrows (with a mouse), Page Up / Down, right Ctrl + left /
;   right (Home / End) move; a letter or digit goes to the next name that begins with it. Delete deletes.
; - With right Ctrl: O open, D duplicate, R rename, A read the card again, N / K / S sort by name, kind, size.
;   A click on the column heads sorts too.
; - When the window comes to the front the card is looked at again (check); only a difference is painted.
; - The card is read from tick, after the window is painted. Duplicate and Rename are K_FCOPY; Rename deletes the old
;   file only when the copy gave no carry. Whatever changes the card is followed by reading it again.
; - Every question has the harmless button as its default.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"

NMAX    equ 384                 ; files listed
ROWH    equ 9                   ; a row, y units
HDY     equ 13                  ; the column heads
TOPY    equ 22                  ; the first row
STH     equ 11                  ; the status line at the bottom
NAMEX   equ 24                  ; a name, from the window's left
ICONX   equ 4
KEYC    equ 1                   ; the icons' see-through colour

ENT     equ $A000               ; NMAX x 16: name (12, zero filled), size (4). In the program's own 16K
ORDER   equ ENT+NMAX*16         ; by place in the list: its entry's address
DIRBUF  equ ORDER+NMAX*2        ; 256
        ASSERT DIRBUF+256 <= $C000

COUNT   equ $C000               ; word
SEL     equ $C002               ; word
TOP     equ $C004               ; word: the first place shown
STATE   equ $C006               ; 0 not read, 1 read, 2 cannot be read
BUSY    equ $C007               ; 1 while the card is still to be read or changed (the tests wait on it)
SCAN    equ $C008               ; turns until the card is read, 0 none
MODE    equ $C009               ; a box is up: 1 delete?, 2 the name, 3 replace?, 4 a message, 5 a bad name
OPK     equ $C00A               ; 1 delete, 2 duplicate, 3 rename
OPT     equ $C00B               ; turns until it is done, 0 none
FIT     equ $C00C               ; rows that fit
SORT    equ $C00D               ; 0 name, 1 kind, 2 size
MORE    equ $C00E               ; 1 = the card has more files than are listed
FREEOK  equ $C00F
FREE    equ $C010               ; 4
MSGP    equ $C014               ; word: the status line's words, 0 = the counts
LASTH   equ $C016
LASTW   equ $C017               ; word
LCLICK  equ $C019               ; word: the last click's place + 1
LTIME   equ $C01B               ; word: its K_FRAMES
DRAGON  equ $C01D               ; the thumb is held
DRAGOF  equ $C01E               ; where in it
PB0     equ $C01F
PB1     equ $C020
ROWN    equ $C021               ; a row being painted
ROWY    equ $C022
PLACE   equ $C023               ; word
FIRST   equ $C025               ; word: K_DIR's entry
LO      equ $C027               ; word: sorting
HI      equ $C029               ; word
SI      equ $C02B               ; word
SE      equ $C02D               ; word
OLDTOP  equ $C02F               ; word
OLDSEL  equ $C031               ; word
CODE    equ $C033               ; a card call's answer
MOVED   equ $C03A
SRCBIG  equ $C03B               ; the chosen file is 16 MB or more
EXT     equ $C03C               ; 4: an ending being looked at
THH     equ $C034               ; the thumb's height, its place
THP     equ $C035
VAL     equ $C036               ; 4: a number being written
SELNAME equ $C040               ; 13: the chosen file, to find it again
PRESSD  equ $C0D0               ; 1: a row was pressed and may be dragged away (TBUF ends before)
PRX     equ $C0D1               ; word: where, from the window's corner
PRY     equ $C0D3               ; (units)
DNAME   equ $C0D4               ; 13: the file dragged
WASFRONT equ $C04D              ; K_FRONT, the last answer
FRESH   equ $C04E               ; turns until the card is looked at again, 0 none
STALE   equ $C04F               ; 1: the list was read since the last tick: a press waiting was made on the old one
SRC     equ $C050               ; 13: what is opened or changed
DST     equ $C060               ; 13: the new name
FIELD   equ $C070               ; 13: the dialog's field
TBUF    equ $C080               ; 80: the status line
L1      equ $C100               ; 64 each: a box's lines
L2      equ $C140
L3      equ $C180
        ASSERT L3+64 <= FD_RAM

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 32 : db 20, 150 : dw 384
        db title_-title
title:  db "Files"
title_:

        INCLUDE "filedlg.inc"           ; ui_at, ui_fill, ui_text, ui_bar, ui_dec, ui_cat (their data: FD_RAM)

init:   ld (UI_WIN),ix
        ld a,2                          ; every plain key, the arrows with a mouse, Page Up / Down, right Ctrl
        call K_GRAB
        call greys
        call win
        ld hl,menus
        call K_MENU
        jp ask

; ---- the layout ------------------------------------------------------------------------------------------------------
win:    ld ix,(UI_WIN)
        ret
; FIT from the window (changes nothing else: draw uses it)
layout: call win
        ld a,(ix+WIN_H)
        sub TOPY+STH
        jr nc,.h
        xor a
.h:     ld b,0
.d:     cp ROWH
        jr c,.got
        sub ROWH
        inc b
        jr .d
.got:   ld a,b
        or a
        jr nz,.s
        inc a
.s:     ld (FIT),a
        ret
; HL = the last TOP there is: max(0, COUNT - FIT)
maxtop: ld hl,(COUNT)
        ld a,(FIT)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        ret nc
        ld hl,0
        ret
; TOP kept in range
clamp:  call maxtop
        ex de,hl
        ld hl,(TOP)
        or a
        sbc hl,de
        ret c
        ld (TOP),de
        ret
; TOP moved so that SEL shows
ensure: ld hl,(SEL)
        ld de,(TOP)
        or a
        sbc hl,de
        jr nc,.below
        ld hl,(SEL)
        ld (TOP),hl
        ret
.below: ld a,(FIT)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        ret c
        inc hl                          ; SEL - TOP - FIT + 1 rows further
        ld de,(TOP)
        add hl,de
        ld (TOP),hl
        ret

; ---- painting again ---------------------------------------------------------------------------------------------------
redraw: call win
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld c,(ix+WIN_H)
        dec c
        ld b,12
        ld hl,2
        jp K_INVWIN
invstat:call win
        ld a,(ix+WIN_H)
        cp TOPY+STH
        ret c
        ld c,a
        dec c
        sub STH-1
        ld b,a
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ld hl,-12
        add hl,de
        ex de,hl
        ld hl,2
        jp K_INVWIN
; HL = a place: its row again, if it shows
invrow: ld de,(TOP)
        or a
        sbc hl,de
        ret c
        ld a,h
        or a
        ret nz
        ld a,(FIT)
        ld e,a
        ld a,l
        cp e
        ret nc
        call rowtop
        ld b,a
        add a,ROWH
        ld c,a
; B to C: the rows' columns
invband:call win
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ld hl,-10
        add hl,de
        ex de,hl
        ld hl,2
        jp K_INVWIN
; A = a row: A = its top in the window
rowtop: ld e,a
        add a,a
        add a,a
        add a,a
        add a,e
        add a,TOPY
        ret
; the rows and the scroll bar
invlist:ld a,(FIT)
        call rowtop
        ld c,a
        ld b,TOPY
        call invband
invbar: call win
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ld hl,-10
        add hl,de
        push hl
        dec de
        dec de
        ld a,(ix+WIN_H)
        sub STH
        ld c,a
        ld b,TOPY
        pop hl
        jp K_INVWIN

; OLDTOP was on the screen, TOP is to be: the rows that stay are moved by the chip, the others painted
scrolled:
        ld hl,(TOP)
        ld de,(OLDTOP)
        or a
        sbc hl,de
        ret z
        push af                         ; carry: the list moves down
        jr nc,.abs
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
.abs:   ld a,(FIT)
        ld e,a
        ld a,h
        or a
        jr nz,.all
        ld a,l
        cp e
        jr nc,.all                      ; none of the rows stays
        call rowtop
        sub TOPY
        ld (MOVED),a                    ; how far, units
        ld a,(FIT)
        call rowtop
        ld c,a                          ; the list's end
        pop af
        jr c,.down
        ld a,(MOVED)
        add a,TOPY
        ld b,a                          ; from there to the end, up to the top
        push bc
        ld a,TOPY
        call .copy
        pop bc
        jr c,invlist
        ld a,(MOVED)
        ld b,a
        ld a,c
        sub b
        ld b,a                          ; the last rows are new
        call invband
        jp invbar
.down:  ld a,(MOVED)
        ld b,a
        ld a,c
        sub b
        ld c,a
        ld a,b
        add a,TOPY
        ld b,TOPY
        push af
        call .copy
        pop bc                          ; B = where the moved rows begin
        jp c,invlist
        ld c,b
        ld b,TOPY                       ; the first rows are new
        call invband
        jp invbar
.all:   pop af
        jp invlist
; B to C moved to A; carry = not done
.copy:  push af
        call win
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ld hl,-10
        add hl,de
        ex de,hl
        ld hl,0
        pop af
        jp K_SCROLL

; ---- the list --------------------------------------------------------------------------------------------------------
; HL = a place: HL = its entry
entry:  add hl,hl
        ld de,ORDER
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret
; the chosen entry's name to SRC (13, zero ended): HL = the entry. Carry = no file
chosen: ld hl,(COUNT)
        ld a,h
        or l
        scf
        ret z
        ld hl,(SEL)
        call entry
        push hl
        ld de,SRC
        ld bc,12
        ldir
        xor a
        ld (de),a
        ld bc,3                         ; (HL is at the size)
        add hl,bc
        ld a,(hl)
        ld (SRCBIG),a
        pop hl
        ret
; SELNAME = the chosen one's name
keep:   ld hl,(COUNT)
        ld a,h
        or l
        ret z
        ld hl,(SEL)
        call entry
        ld de,SELNAME
        ld bc,12
        ldir
        xor a
        ld (de),a
        ret

; HL = a place wanted (signed; kept within the list): chosen, shown
select: ld de,(COUNT)
        ld a,d
        or e
        ret z
        bit 7,h
        jr z,.p
        ld hl,0
.p:     or a
        sbc hl,de
        add hl,de
        jr c,.in
        ld h,d
        ld l,e
        dec hl
.in:    ld de,(SEL)
        ld (OLDSEL),de
        ld (SEL),hl
        ld hl,(TOP)
        ld (OLDTOP),hl
        call keep
        call ensure
        call scrolled                   ; first: the chip moves only what is painted
        ld hl,(OLDSEL)
        call invrow
        ld hl,(SEL)
        jp invrow

; ---- kinds -------------------------------------------------------------------------------------------------------------
; HL = a name (12, zero filled): A = 0 program, 1 Write, 2 text, 3 picture, 4 PostScript, 5 other; C = 1 an autosave copy
kindof: ld b,12
        ld c,0
.f:     ld a,(hl)
        inc hl
        cp "."
        jr z,.ext
        or a
        jr z,.other
        djnz .f
.other: ld c,0
        ld a,5
        ret
.ext:   dec b                           ; what is left of the 12 after the dot
        ld de,EXT                   ; the ending, capitals, zero filled
        push de
        xor a
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld (de),a
        pop de
        ld a,b
        cp 4
        jr c,.n
        ld b,3
.n:     inc b
        jr .e
.c:     ld a,(hl)
        inc hl
        call upper
        ld (de),a
        inc de
.e:     djnz .c
        ld hl,kinds
.k:     ld a,(hl)
        or a
        jr z,.as
        ld de,EXT
        ld b,3
        ld c,0
.m:     ld a,(de)
        cp (hl)
        jr z,.same
        inc c
.same:  inc hl
        inc de
        djnz .m
        ld a,c
        or a
        ld a,(hl)
        inc hl
        jr nz,.k
        ld c,0
        ret
.as:    ld hl,(EXT)                 ; .ASV, .AS2 to .AS9
        ld de,"S"*256+"A"
        or a
        sbc hl,de
        jr nz,.other
        ld a,(EXT+2)
        ld c,1
        cp "V"
        ld a,2
        ret z
        ld a,(EXT+2)
        cp "2"
        jr c,.no
        cp "9"+1
        ld a,2
        ret c
.no:    ld c,0
        jr .other
kinds:  db "LGP",0, "WRI",1, "TXT",2, "PNT",3, "PS",0,4, 0
upper:  cp "a"
        ret c
        cp "z"+1
        ret nc
        sub 32
        ret

; ---- sorting -----------------------------------------------------------------------------------------------------------
; HL, DE = two entries: carry = HL's goes first
less:   ld a,(SORT)
        or a
        jr z,.name
        dec a
        jr z,.kind
        push hl                         ; by size, the largest first
        push de
        ld bc,15
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        ld b,4
.s:     ld a,(de)
        cp (hl)                         ; the other - this: carry = this is larger
        jr c,.won
        jr nz,.lost
        dec hl
        dec de
        djnz .s
        pop de
        pop hl
        jr .name
.won:   pop de
        pop hl
        scf
        ret
.lost:  pop de
        pop hl
        or a
        ret
.kind:  push hl
        push de
        call kindof
        pop hl
        push hl
        push af
        call kindof
        ld b,a
        pop af                          ; A = this one's, B = the other's
        pop de
        pop hl
        cp b
        ret nz
.name:  ld b,12
.n:     ld a,(de)
        ld c,a
        ld a,(hl)
        cp c
        ret nz                          ; carry = smaller
        inc hl
        inc de
        djnz .n
        or a
        ret

; ORDER made from the entries: each put into its place by halving
sort:   ld hl,0
        ld (SI),hl
.i:     ld hl,(SI)
        ld de,(COUNT)
        or a
        sbc hl,de
        ret nc
        ld hl,(SI)
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,ENT
        add hl,de
        ld (SE),hl
        ld hl,0
        ld (LO),hl
        ld hl,(SI)
        ld (HI),hl
.b:     ld hl,(LO)
        ld de,(HI)
        or a
        sbc hl,de
        jr nc,.put
        ld hl,(LO)
        ld de,(HI)
        add hl,de
        srl h
        rr l
        push hl                         ; the middle
        call entry
        ex de,hl
        ld hl,(SE)
        call less
        pop hl
        jr nc,.up
        ld (HI),hl
        jr .b
.up:    inc hl
        ld (LO),hl
        jr .b
.put:   ld hl,(SI)                      ; those from LO on, one up
        ld de,(LO)
        or a
        sbc hl,de
        jr z,.in
        add hl,hl
        ld b,h
        ld c,l
        ld hl,(SI)
        add hl,hl
        ld de,ORDER-1
        add hl,de
        ld d,h
        ld e,l
        inc de
        inc de
        lddr
.in:    ld hl,(LO)
        add hl,hl
        ld de,ORDER
        add hl,de
        ld de,(SE)
        ld (hl),e
        inc hl
        ld (hl),d
        ld hl,(SI)
        inc hl
        ld (SI),hl
        jp .i

; SEL from SELNAME, else kept within the list
find:   ld hl,0
.f:     ld de,(COUNT)
        or a
        sbc hl,de
        add hl,de
        jr nc,.none
        push hl
        call entry
        ld de,SELNAME
        call same12
        pop hl
        jr z,.got
        inc hl
        jr .f
.got:   ld (SEL),hl
        ret
.none:  ld hl,(SEL)
        ld de,(COUNT)
        ld a,d
        or e
        jr z,.zero
        or a
        sbc hl,de
        add hl,de
        ret c
        ld h,d
        ld l,e
        dec hl
        ld (SEL),hl
        ret
.zero:  ld hl,0
        ld (SEL),hl
        ret
; HL, DE = two names of 12: Z = the same, capitals or not
same12: ld b,12
.c:     ld a,(de)
        call upper
        ld c,a
        ld a,(hl)
        call upper
        cp c
        ret nz
        inc hl
        inc de
        djnz .c
        ret

; ---- the card ------------------------------------------------------------------------------------------------------------
ask:    ld a,2                          ; (the window is painted first)
        ld (SCAN),a
        ld a,1
        ld (BUSY),a
        ret

; the directory read, sorted, the free space; a card that cannot be read is never shown as an empty one
unscan: xor a
        ld (MORE),a
        ld (SCAN),a
        ld (FRESH),a
        ld (DRAGON),a
        ld (PRESSD),a                   ; a press held across a reread must not drag another file
        ld (LCLICK),a
        ld (LCLICK+1),a
        ld hl,0
        ld (COUNT),hl
        ld (FIRST),hl
        ret

scan:   call unscan
.page:  ld hl,(FIRST)
        ld de,DIRBUF
        call K_DIR
        jr c,.fail
        or a
        jr z,.read
        ld c,a
        ld b,a
        ld ix,DIRBUF
.e:     ld hl,(COUNT)
        ld de,NMAX
        or a
        sbc hl,de
        jr nc,.full
        ld hl,(COUNT)
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,ENT
        add hl,de
        ex de,hl
        push ix
        pop hl
        push bc
        ld bc,16
        ldir
        pop bc
        ld de,16
        add ix,de
        ld hl,(COUNT)
        inc hl
        ld (COUNT),hl
        djnz .e
        ld a,c
        cp 16
        jr c,.read
        ld hl,(FIRST)
        ld de,16
        add hl,de
        ld (FIRST),hl
        call K_BUSY                     ; (it ends: NMAX)
        jr .page
.full:  ld a,1
        ld (MORE),a
.read:  call sort
        call K_FREE
        jr c,.nofree
        ld (FREE),hl
        ld (FREE+2),de
        ld a,1
        jr .free
.nofree:xor a
.free:  ld (FREEOK),a
        ld a,1
        jr .done
.fail:  ld hl,0
        ld (COUNT),hl
        ld a,2
.done:  ld (STATE),a
        xor a
        ld (BUSY),a
        inc a
        ld (STALE),a
        call find
        call keep
        call layout
        call clamp
        call ensure
        call greys
        jp redraw

; the card looked at again without touching the list: ENT is in the directory's order, so it is compared with that. Only a
; difference reads it again (scan); the free space alone paints the status line.
check:  ld a,(STATE)
        or a
        ret z
        cp 2
        jp z,.gone
        ld hl,0
        ld (FIRST),hl
.page:  ld hl,(FIRST)
        ld de,DIRBUF
        call K_DIR
        jp c,.lost
        or a
        jr z,.end
        ld c,a
        ld hl,(FIRST)
        ld de,NMAX
        or a
        sbc hl,de
        jr c,.listed
        ld a,(MORE)                     ; past what is listed: there were more, and there are
        or a
        jp z,.changed
        jr .same
.listed:ld hl,(FIRST)
        ld b,0
        add hl,bc
        ld (LO),hl                      ; how many seen
        ex de,hl
        ld hl,(COUNT)
        or a
        sbc hl,de
        jp c,.changed
        ld a,c
        ld hl,(FIRST)
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,ENT
        add hl,de
        add a,a
        add a,a
        add a,a
        add a,a                         ; bytes, 0 = 256
        ld b,a
        ld de,DIRBUF
.c:     ld a,(de)
        cp (hl)
        jp nz,.changed
        inc de
        inc hl
        djnz .c
        ld a,c
        cp 16
        jr c,.short
        ld hl,(LO)
        ld (FIRST),hl
        call K_BUSY                     ; (it ends: NMAX)
        jr .page
.end:   ld hl,(FIRST)                   ; nothing from here on
        ld (LO),hl
.short: ld a,(MORE)
        or a
        jp nz,.changed
        ld hl,(LO)
        ld de,(COUNT)
        or a
        sbc hl,de
        jp nz,.changed
.same:  call K_FREE
        ret c
        ld a,(FREEOK)
        or a
        jr z,.free
        ld bc,(FREE)
        sbc hl,bc                       ; (carry is clear)
        add hl,bc
        jr nz,.free
        ex de,hl
        ld bc,(FREE+2)
        or a
        sbc hl,bc
        add hl,bc
        ex de,hl
        ret z
.free:  ld (FREE),hl
        ld (FREE+2),de
        ld a,1
        ld (FREEOK),a
        jp invstat
.lost:  call unscan                     ; (not through scan: a silent card would be waited for twice)
        jp scan.fail
.gone:  ld hl,0                         ; "cannot be read": as it was, unless it can be now
        ld de,DIRBUF
        call K_DIR
        ret c
; read again. The chosen file is found by its name; a view scrolled away from it stays where it was
.changed:
        call layout
        ld hl,(SEL)
        ld de,(TOP)
        push de
        or a
        sbc hl,de
        ld a,0                          ; 0 = the chosen one did not show
        jr c,.v
        ld a,h
        or a
        ld a,0
        jr nz,.v
        ld a,(FIT)
        ld e,a
        ld a,l
        cp e
        ld a,0
        jr nc,.v
        inc a
.v:     push af
        call scan
        pop af
        pop hl
        or a
        ret nz
        ld (TOP),hl
        jp clamp

; DST (12, zero filled) on the card now, asked afresh: carry = the card cannot be read; else Z = it is there
exists: ld hl,0
        ld (FIRST),hl
.page:  ld hl,(FIRST)
        ld de,DIRBUF
        call K_DIR
        ret c
        or a
        jr z,.no
        ld b,a
        push af
        ld ix,DIRBUF
.e:     push bc
        push ix
        pop hl
        ld de,DST
        call same12
        pop bc
        jr z,.yes
        ld de,16
        add ix,de
        djnz .e
        pop af
        cp 16
        jr c,.no
        ld hl,(FIRST)
        ld de,16
        add hl,de
        ld (FIRST),hl
        ld a,h
        cp 16                           ; 4,096 files at most
        jr nc,.no
        call K_BUSY
        jr .page
.yes:   pop af
        xor a
        ret
.no:    or 1                            ; NZ, no carry
        ret

; ---- opening -----------------------------------------------------------------------------------------------------------
open:   call chosen
        ret c
        ld (SE),hl
        ld hl,SRC
        call kindof
        or a
        jr z,.run
        cp 1
        ld hl,p_write
        jr z,.doc
        cp 3
        ld hl,p_paint
        jr z,.doc
        cp 2
        jr nz,.nothing
        ld a,c                          ; an autosave copy with nothing in it opens nothing
        or a
        jr z,.look
        ld hl,(SE)
        ld de,12
        add hl,de
        ld a,(hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        ld hl,s_empty
        jp z,note
.look:  ld hl,SRC                       ; what is in it: a Write file's mark, else Notepad
        call K_ROPEN
        ld hl,s_noread
        jp c,note
        ld hl,0
        ld (VAL),hl
        ld (VAL+2),hl
        ld de,VAL
        ld bc,4
        call K_READ
        ld hl,s_noread
        jp c,note
        call K_RCLOSE
        ld hl,(VAL)
        ld de,"R"*256+"W"
        or a
        sbc hl,de
        ld hl,p_note
        jr nz,.doc
        ld a,(VAL+2)
        cp "I"
        jr nz,.doc
        ld a,(VAL+3)
        cp "1"
        jr z,.wri
        cp "2"
        jr nz,.doc
.wri:   ld hl,p_write
.doc:   ld de,SRC
        jp K_RUNDOC
.run:   ld hl,SRC
        jp K_RUN
.nothing:
        ld hl,s_nothing
        jp note
p_write:db "WRITE",0
p_paint:db "PAINT",0
p_note: db "NOTEPAD",0

; HL = the status line's words
note:   ld (MSGP),hl
        jp invstat

; ---- changing the card -------------------------------------------------------------------------------------------------
del:    call chosen
        ret c
        ld a,1
        ld (OPK),a
        ld hl,s_qdel
        ld de,L1
        call ui_cat
        ld hl,SRC
        call ui_cat
        ld hl,s_q
        call ui_cat
        ld hl,s_undone
        ld (dl2),hl
        ld hl,SRC                       ; what else goes with it
        ld de,s_cfg
        call same12z
        ld hl,s_lostcfg
        jr z,.third
        ld hl,SRC
        call kindof
        or a
        ld b,2
        jr nz,.build
        ld hl,s_lostlgp
.third: ld (dl3),hl
        ld b,3
.build: ld a,b
        or 128
        ld (dn),a
        ; the block: two or three lines
        ld hl,dhead
        ld de,L3
        ld a,b
        add a,a
        add a,3                         ; width, count, the pointers
        ld c,a
        ld b,0
        ldir
        ld hl,dtail
        ld bc,dtail_-dtail
        ldir
        ld a,1
        ld hl,L3
        jp box
; HL, DE = two names, zero ended: Z = the same, capitals or not
same12z:ld a,(de)
        call upper
        ld c,a
        ld a,(hl)
        call upper
        cp c
        ret nz
        or a
        ret z
        inc hl
        inc de
        jr same12z

; A = the mode, HL = the block: asked for. Not asked (another's box is up): nothing changes
box:    push af
        call K_DIALOG
        pop bc
        ret c
        ld a,b
        ld (MODE),a
        ret

; A = 2 duplicate, 3 rename: a name is asked for
named:  ld (OPK),a
        call chosen
        ret c
        ld hl,SRC
        ld de,FIELD
        ld bc,13
        ldir
        ld a,(OPK)
        cp 2
        call z,suggest
namebox:ld a,(OPK)
        cp 2
        ld hl,s_dupas
        ld de,s_dup
        jr z,.w
        ld hl,s_renas
        ld de,s_ren
.w:     ld (nb_ok),de
        ld de,L1
        call ui_cat
        ld hl,SRC
        call ui_cat
        ld hl,s_as
        call ui_cat
        ld a,2
        ld hl,nameb
        jr box

; FIELD = SRC with a number: the first that no listed file has (NOTE.TXT: NOTE2.TXT)
suggest:ld a,2
.n:     ld (CODE),a
        ld hl,SRC                       ; the base, 6 at most (the number is two at most)
        ld de,FIELD
        ld b,6
.b:     ld a,(hl)
        or a
        jr z,.num
        cp "."
        jr z,.num
        ld (de),a
        inc hl
        inc de
        djnz .b
.num:   push hl
        ld a,(CODE)
        ld l,a
        ld h,0
        call ui_dec
        pop hl
.dot:   ld a,(hl)                       ; to the ending, and that with it
        cp "."
        jr z,.ext
        or a
        jr z,.ext
        inc hl
        jr .dot
.ext:   call ui_cat
        ld hl,FIELD                     ; zero filled, to compare
        ld b,13
.z:     ld a,(hl)
        inc hl
        dec b
        or a
        jr nz,.z
        inc b
.zz:    dec b
        jr z,.look
        ld (hl),0
        inc hl
        jr .zz
.look:  ld hl,0
.l:     ld de,(COUNT)
        or a
        sbc hl,de
        add hl,de
        ret nc                          ; free
        push hl
        call entry
        ld de,FIELD
        call same12
        pop hl
        jr z,.taken
        inc hl
        jr .l
.taken: ld a,(CODE)
        inc a
        cp 100
        jr c,.n
        ret

; the name typed: capitals, 8.3. To DST (13, zero filled). Carry = it is not a name
checkname:
        ld hl,DST
        ld de,DST+1
        ld bc,12
        ld (hl),0
        ldir
        ld hl,FIELD
        ld de,DST
        ld b,8                          ; the base: 1 to 8
        ld c,0
.c:     ld a,(hl)
        or a
        jr z,.end
        cp "."
        jr z,.dot
        call .ok
        ret c
        ld a,b
        or a
        scf
        ret z
        dec b
        ld a,(hl)
        call upper
        ld (de),a
        inc de
        inc hl
        ld c,1
        jr .c
.dot:   ld a,c
        or a
        scf
        ret z
        ld (de),a
        ld a,"."
        ld (de),a
        inc de
        inc hl
        ld b,3
        ld c,0
.x:     ld a,(hl)
        or a
        jr z,.end
        call .ok
        ret c
        ld a,b
        or a
        scf
        ret z
        dec b
        ld a,(hl)
        call upper
        ld (de),a
        inc de
        inc hl
        ld c,1
        jr .x
.end:   ld a,c                          ; something was there (nothing after a dot: no)
        or a
        scf
        ret z
        ccf
        ret
; carry = not a letter a name may have
.ok:    ld a,(hl)
        call upper
        cp "_"
        ret z
        cp "-"
        ret z
        cp "0"
        ret c
        cp "9"+1
        ccf
        ret nc
        cp "A"
        ret c
        cp "Z"+1
        ccf
        ret

; the name box has been answered with its button
given:  call checkname
        jr nc,.good
        ld a,5
        ld hl,badb
        jp box
.good:  ld hl,SRC
        ld de,DST
        call same12z
        ld hl,s_same
        jp z,note                       ; onto itself: refused
        call exists
        jr c,.nocard
        jr nz,go
        ld hl,s_qrep
        ld de,L1
        call ui_cat
        ld hl,DST
        call ui_cat
        ld hl,s_q
        call ui_cat
        ld a,3
        ld hl,repb
        jp box
.nocard:ld hl,s_nocard
        jp note
; to be done in a turn or two, the status line painted first
go:     ld a,2
        ld (OPT),a
        ld a,1
        ld (BUSY),a
        ld a,(OPK)
        dec a
        ld hl,s_deleting
        jr z,.s
        dec a
        ld hl,s_copying
        jr z,.s
        ld hl,s_renaming
.s:     jp note

answer: call K_DLGSEL
        ld b,a
        ld a,(MODE)
        ld c,a
        xor a
        ld (MODE),a
        ld a,c
        cp 5
        jp z,namebox                    ; a bad name: asked again, as typed
        ld a,c
        cp 2
        jr z,.name
        ld a,b
        or a
        ret nz                          ; Cancel
        ld a,c
        cp 1
        jr z,go
        cp 3
        jr z,go
        ret
.name:  dec b                           ; the name box is [Cancel][Duplicate or Rename]
        jp z,given
        ret

; what was asked for is done, the card read again, then whatever went wrong is said
doit:   ld hl,0
        ld (MSGP),hl
        ld a,(OPK)
        cp 1
        jr nz,.copy
        ld hl,SRC
        call K_DELETE
        jr c,.failed
        xor a                           ; (the place is kept: the next file takes it)
        ld (SELNAME),a
        jp scan
.copy:  ld hl,SRC
        ld de,DST
        call K_FCOPY
        jr c,.failed
        ld a,(OPK)
        cp 3
        jr nz,.new
        ld hl,SRC                       ; renaming: the old one goes only now
        call K_DELETE
        jr nc,.new
        ld (CODE),a
        call .select
        call scan
        ld hl,s_copied
        ld de,L1
        call ui_cat
        ld hl,DST
        call ui_cat
        call reason
        ld a,(CODE)                     ; no answer: the delete may yet happen
        cp CARD_NOANSWER
        ld hl,s_maybe
        jr z,.two
        ld hl,s_butold
        ld de,L2
        call ui_cat
        ld hl,SRC
        call ui_cat
        jr .say
.new:   call .select
        jp scan
.select:ld hl,DST
        ld de,SELNAME
        ld bc,13
        ldir
        ret
.failed:ld (CODE),a
        call scan
        ld a,(CODE)                     ; stopped by the user: no box, which the same keys would put away unread
        cp CARD_STOPPED
        ld hl,s_stopped
        jp z,note
        ld a,(OPK)
        dec a
        ld hl,s_nodel
        jr z,.what
        dec a
        ld hl,s_nocopy
        jr z,.what
        ld hl,s_noren
.what:  ld de,L1
        call ui_cat
        ld hl,SRC
        call ui_cat
        call reason
        ld hl,s_nothingdone
        ld a,(CODE)
        cp CARD_NOANSWER
        jr nz,.two
        ld hl,s_maybe
.two:   ld de,L2
        call ui_cat
.say:   ld hl,(RSN)
        ld (ml3),hl
        ld a,4
        ld hl,msgb
        jp box
; RSN = the words for CODE
reason: ld a,(CODE)
        ld hl,s_r0
        or a
        jr z,.got
        ld hl,s_r1
        cp CARD_NONE
        jr z,.got
        ld hl,s_r2
        cp CARD_NOFILE
        jr z,.got
        ld hl,s_r3
        cp CARD_BADNAME
        jr z,.got
        ld hl,s_r5
        cp CARD_READONLY
        jr z,.got
        ld hl,s_r10
        cp CARD_STATE
        jr z,.got
        ld hl,s_r129
        cp CARD_NOANSWER
        jr z,.got
        cp CARD_FULL
        ld hl,s_r6
        jr nz,.got
        ld hl,s_r4
        ld a,(OPK)
        cp 1
        jr z,.got
        ld a,(SRCBIG)                   ; a source of 16 MB or more gives "full" too
        or a
        ld hl,s_r4
        jr z,.got
        ld hl,s_big
.got:   ld (RSN),hl
        ret
RSN:    dw s_r0

; ---- keys and clicks -----------------------------------------------------------------------------------------------------
key:    ld (UI_WIN),ix
        cp KEY_DIALOG
        jp z,answer
        cp 160                          ; BREAK / Esc (still held when a copy it stopped has said so)
        ret z
        ld c,a
        ld a,(MODE)                     ; a box asked for, or something being done: nothing else counts
        ld b,a
        ld a,(OPT)
        or b
        ret nz
        ld a,c
        cp KEY_TRASH                    ; dropped on the Trash: asked as Delete is, if it is still the chosen one
        jr nz,.keys
        call chosen
        ret c
        ld hl,SRC
        ld de,DNAME
        call same12z
        ret nz
        jp del
.keys:  xor a                           ; a key before the drag starts may move the choice: no drag
        ld (PRESSD),a
        ld a,c
        cp 2
        jr nz,.new
        ld a,(STALE)                    ; the row under it may be another file by now
        or a
        ret nz
.new:   push bc
        call layout
        ld hl,(MSGP)                    ; a key or click takes the message away
        ld a,h
        or l
        jr z,.m
        ld hl,0
        ld (MSGP),hl
        call invstat
.m:     pop bc
        ld a,c
        cp 2
        jp z,click
        cp 3
        jr nz,.k
        call K_MENUSEL
        jp command
.k:     cp 13
        jp z,open
        cp 12
        jp z,del
        cp 176
        jp z,del
        cp KEY_CTRL+1
        jr c,.plain
        cp KEY_CTRL+27
        jr nc,.letter
        sub KEY_CTRL
        ld hl,ctrls
.f:     ld b,a
        ld a,(hl)
        or a
        ret z
        cp b
        inc hl
        ld a,(hl)
        inc hl
        jr z,command
        ld a,b
        jr .f
.plain: and $7F
        cp KEY_UP
        jr z,.up
        cp KEY_DOWN
        jr z,.down
        cp KEY_PGUP
        jr z,.pgup
        cp KEY_PGDN
        jr z,.pgdn
        cp KEY_HOME
        jr z,.home
        cp KEY_END
        jr z,.end
.letter:ld a,c
        and $7F
        call upper
        cp "0"
        ret c
        cp "9"+1
        jp c,jump
        cp "A"
        ret c
        cp "Z"+1
        jp c,jump
        cp "_"
        jp z,jump
        ret
.up:    ld hl,(SEL)
        dec hl
        jp select
.down:  ld hl,(SEL)
        inc hl
        jp select
.pgup:  ld hl,(SEL)
        ld a,(FIT)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        jp select
.pgdn:  ld hl,(SEL)
        ld a,(FIT)
        ld e,a
        ld d,0
        add hl,de
        jp select
.home:  ld hl,0
        jp select
.end:   ld hl,(COUNT)
        dec hl
        jp select
ctrls:  db "o"-96,1, "d"-96,2, "r"-96,3, "a"-96,5, "n"-96,10, "k"-96,11, "s"-96,12, 0

; A = a menu's code
command:cp 1
        jp z,open
        cp 2
        jp z,named
        cp 3
        jp z,named
        cp 4
        jp z,del
        cp 5
        jr z,reread
        sub 10
        cp 3
        ret nc
; A = 0 name, 1 kind, 2 size: sorted so, the chosen one staying chosen
resort: ld (SORT),a
        call greys
        call keep
        call sort
        call find
        call clamp
        call ensure
        jp redraw
reread: xor a
        ld (STATE),a
        ld hl,0
        ld (COUNT),hl
        call greys
        call ask
        jp redraw

; A = a capital or digit: the next name that begins with it, round the end
jump:   ld c,a
        ld hl,(COUNT)
        ld a,h
        or l
        ret z
        ld (LO),hl                      ; how many to look at
        ld hl,(SEL)
.l:     inc hl
        ld de,(COUNT)
        or a
        sbc hl,de
        add hl,de
        jr c,.in
        ld hl,0
.in:    push hl
        push bc
        call entry
        pop bc
        ld a,(hl)
        call upper
        cp c
        pop hl
        jp z,select
        push hl
        ld hl,(LO)
        dec hl
        ld (LO),hl
        ld a,h
        or l
        pop hl
        jr nz,.l
        ret

click:  call K_MOUSE                    ; HL = x, B = y, from the window's corner
        ld a,b
        cp 12
        ret c
        cp TOPY
        jr nc,.list
        ld de,NAMEX                     ; the column heads
        or a
        sbc hl,de
        jr nc,.notk
        ld a,1
        jp resort
.notk:  add hl,de
        call win
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        srl d
        rr e
        or a
        sbc hl,de
        ld a,0
        jp c,resort
        ld a,2
        jp resort
.list:  push hl
        call win
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ld hl,-10
        add hl,de
        ex de,hl
        pop hl
        or a
        sbc hl,de
        jr nc,.bar
        ld a,b
        sub TOPY
        ld c,0
.d:     cp ROWH
        jr c,.row
        sub ROWH
        inc c
        jr .d
.row:   ld a,(FIT)
        ld e,a
        ld a,c
        cp e
        ret nc
        ld e,c
        ld d,0
        ld hl,(TOP)
        add hl,de
        ld de,(COUNT)
        or a
        sbc hl,de
        add hl,de
        ret nc
        push hl
        call K_FRAMES
        pop de                          ; DE = the place, HL = now
        push de
        push hl
        ld bc,(SEL)                     ; a double click opens only what is still chosen (a key or a sort moves it)
        ld a,e
        cp c
        jr nz,.first
        ld a,d
        cp b
        jr nz,.first
        ld bc,(LCLICK)
        inc de
        ld a,e
        cp c
        jr nz,.first
        ld a,d
        cp b
        jr nz,.first
        ld bc,(LTIME)
        or a
        sbc hl,bc
        ld a,h
        or a
        jr nz,.first
        ld a,l
        cp 30                           ; half a second
        jr nc,.first
        pop hl
        pop hl
        ld hl,0
        ld (LCLICK),hl
        jp open                         ; (chosen by the first click)
.first: push bc                         ; held and moved, this row is dragged (tick)
        call K_MOUSE
        ld (PRX),hl
        ld a,b
        ld (PRY),a
        ld a,1
        ld (PRESSD),a
        pop bc
        pop hl
        ld (LTIME),hl
        pop hl                          ; the place
        inc hl
        ld (LCLICK),hl
        dec hl
        jp select
.bar:   ld a,b
        sub TOPY
        ld c,a                          ; C = how far down the track
        call maxtop
        ld a,h
        or l
        ret z
        call track
        ld e,a
        ld a,c
        cp e
        ret nc                          ; below the bar
        call thumb
        ld a,c
        ld hl,THP
        sub (hl)
        jr c,.pgup
        ld hl,THH
        cp (hl)
        jr nc,.pgdn
        ld (DRAGOF),a
        ld a,1
        ld (DRAGON),a
        ret
.pgup:  ld hl,(TOP)
        ld a,(FIT)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        jr nc,.to
        ld hl,0
        jr .to
.pgdn:  ld hl,(TOP)
        ld a,(FIT)
        ld e,a
        ld d,0
        add hl,de
; HL = a TOP wanted: the view alone moves
.to:    ld de,(TOP)
        ld (OLDTOP),de
        ld (TOP),hl
        call clamp
        jp scrolled

; A = the track's height, the list's
track:  ld a,(FIT)
        call rowtop
        sub TOPY
        ret
; THH, THP = the thumb's height and place, as K_UIBAR draws it (only when there are more files than rows)
thumb:  push bc
        call track
        ld l,a
        ld h,0
        ld a,(FIT)
        ld e,a
        ld d,0
        ld bc,(COUNT)
        call ui_muldiv
        ld a,l
        cp 4
        jr nc,.h
        ld a,4
.h:     ld (THH),a
        ld b,a
        call track
        sub b
        ld l,a
        ld h,0
        push hl
        call maxtop
        ld b,h
        ld c,l
        ld de,(TOP)
        pop hl
        call ui_muldiv
        ld a,l
        ld (THP),a
        pop bc
        ret

; ---- tick ------------------------------------------------------------------------------------------------------------------
tick:   ld (UI_WIN),ix
        xor a
        ld (STALE),a
        call K_FRONT                    ; come to the front: the card is looked at, the window painted first
        ld hl,WASFRONT
        cp (hl)
        ld (hl),a
        jr z,.sized
        or a
        jr z,.sized
        ld a,2
        ld (FRESH),a
.sized: call win
        ld a,(LASTH)                    ; the list follows the size, which the kernel does not repaint whole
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
        call clamp
        call ensure
        jp redraw
.same:  ld a,(SCAN)
        or a
        jr z,.op
        dec a
        ld (SCAN),a
        ret nz
        jp scan
.op:    ld a,(OPT)
        or a
        jr z,.drag
        dec a
        ld (OPT),a
        ret nz
        jp doit
.drag:  ld a,(DRAGON)
        or a
        jr nz,.dragon
        ld a,(PRESSD)
        or a
        jp nz,dragout
        ld a,(FRESH)                    ; never while the thumb is held or a question is up
        or a
        ret z
        dec a
        jr z,.look
        ld (FRESH),a
        ret
.look:  ld a,(MODE)
        or a
        ret nz
        ld (FRESH),a
        jp check
.dragon:call K_POINTER                  ; DE = y from the window's corner
        rra
        jr c,.held
        xor a
        ld (DRAGON),a
        ret
.held:  push de
        call layout
        call maxtop
        pop de
        ld a,h
        or l
        ret z
        push de
        call thumb
        pop de
        ld hl,-TOPY
        add hl,de
        ld a,(DRAGOF)
        ld e,a
        ld d,0
        or a
        sbc hl,de                       ; where the thumb's top is wanted
        jp m,.top
        call track
        ld e,a
        ld a,(THH)
        ld d,a
        ld a,e
        sub d
        ret z
        ld c,a                          ; its room
        ld b,0
        push hl
        or a
        sbc hl,bc
        pop hl
        jr c,.in
        ld h,b
        ld l,c
.in:    push hl
        call maxtop
        ex de,hl
        pop hl
        call ui_muldiv                  ; place x last TOP / room
        jp click.to
.top:   ld hl,0
        jp click.to

; a row is held: moved 8 pixels or 4 units, its file goes with the pointer (K_DRAG)
dragout:call K_POINTER                  ; HL = x, DE = y from the window's corner
        rra
        jr nc,.off
        push de
        ld de,(PRX)
        or a
        sbc hl,de
        ld de,7
        add hl,de
        ld de,15
        or a
        sbc hl,de
        pop de
        jr nc,.go
        ld a,(PRY)
        ld l,a
        ld h,0
        ex de,hl
        or a
        sbc hl,de
        ld de,3
        add hl,de
        ld de,7
        or a
        sbc hl,de
        ret c
.go:    xor a
        ld (PRESSD),a
        ld (LCLICK),a
        ld (LCLICK+1),a
        ld a,(MODE)
        ld b,a
        ld a,(OPT)
        or b
        ret nz
        call chosen
        ret c
        ld hl,SRC
        ld de,DNAME
        ld bc,13
        ldir
        ld hl,SRC                       ; its icon, a byte a pixel
        call kindof
        ld h,a
        ld l,0
        srl h
        rr l
        ld de,icons
        add hl,de
        ld de,DIRBUF
        ld b,128
.x:     ld a,(hl)
        rrca
        rrca
        rrca
        rrca
        and 15
        ld (de),a
        inc de
        ld a,(hl)
        and 15
        ld (de),a
        inc de
        inc hl
        djnz .x
        ld hl,DIRBUF
        jp K_DRAG
.off:   xor a
        ld (PRESSD),a
        ret

; ---- painting ----------------------------------------------------------------------------------------------------------------
draw:   ld (UI_WIN),ix
        call layout
        call K_PAINTING
        ld a,b
        ld (PB0),a
        ld a,c
        ld (PB1),a
        ld a,(STATE)
        or a
        ld de,s_reading
        jr z,.say
        cp 2
        ld de,s_nocard
        jr z,.say
        call heads
        ld hl,(COUNT)
        ld a,h
        or l
        jr nz,.list
        xor a
        call G_SETPAIR
        ld de,s_none
        ld hl,NAMEX
        ld c,TOPY
        call ui_text
        jp status
.say:   push de
        xor a
        call G_SETPAIR
        pop de
        ld hl,12
        ld c,HDY
        jp ui_text
.list:  xor a
.r:     ld (ROWN),a
        ld e,a
        ld d,0
        ld hl,(TOP)
        add hl,de
        ld de,(COUNT)
        or a
        sbc hl,de
        add hl,de
        jr nc,.bar
        ld (PLACE),hl
        call row
        ld a,(ROWN)
        inc a
        ld hl,FIT
        cp (hl)
        jr c,.r
.bar:   call maxtop
        ld a,h
        or l
        jp z,status
        ld hl,(COUNT)
        ld (UI_TOTAL),hl
        ld hl,(TOP)
        ld (UI_FIRST),hl
        ld a,(FIT)
        ld l,a
        ld h,0
        ld (UI_SHOWN),hl
        call track
        ld b,a
        call win
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-9
        add hl,de
        ld c,TOPY
        call ui_bar
        jp status

; the column heads, the sorted one marked, and a rule
heads:  ld a,(SORT)
        cp 1
        ld de,s_name
        ld a,0
        jr nz,.h
        ld de,s_kind
        ld a,2
.h:     ld b,a
        ld a,(SORT)
        or a
        jr nz,.p
        ld b,2
.p:     push de
        ld a,b
        call G_SETPAIR
        pop de
        ld hl,NAMEX
        ld c,HDY
        call ui_text
        ld a,(SORT)
        cp 2
        ld a,2
        jr z,.s
        xor a
.s:     call G_SETPAIR
        ld de,s_size
        ld c,HDY
        call right
        ld c,TOPY-1
        jp rule
; DE = words, C = y: ending 14 short of the right edge, if the window is wide enough for names beside it
right:  push bc
        push de
        call win
        ld a,(ix+WIN_W+1)
        or a
        jr nz,.wide
        ld a,(ix+WIN_W)
        cp 200
        jr nc,.wide
        pop de
        pop bc
        ret
.wide:  pop de
        push de
        ld (GA+4),de
        ld b,0
.l:     ld a,(de)
        or a
        jr z,.m
        inc de
        inc b
        jr .l
.m:     ld a,b
        ld (GA+6),a
        call G_TEXTW
        ex de,hl
        call win
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        or a
        sbc hl,de
        ld de,-14
        add hl,de
        pop de
        pop bc
        jp ui_text
; C = y: a grey line across
rule:   push bc
        ld a,7
        call G_SETCOL
        call win
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        inc hl
        inc hl
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ld bc,-4
        ex de,hl
        add hl,bc
        ld b,h
        ld c,l
        ex de,hl
        pop de
        ld a,(ix+WIN_Y)
        add a,e
        ld e,a
        ld d,0
        jp G_HLINE

; the row ROWN, showing PLACE, if what is being painted reaches it
row:    ld a,(ROWN)
        call rowtop
        ld (ROWY),a
        call win
        add a,(ix+WIN_Y)
        ld hl,PB1
        cp (hl)
        ret nc
        add a,ROWH
        dec hl
        cp (hl)
        ret c
        ret z
        ld hl,(PLACE)
        ld de,(SEL)
        or a
        sbc hl,de
        ld a,0
        jr nz,.pair
        call win
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ld hl,-12
        add hl,de
        ex de,hl
        ld hl,2
        ld a,(ROWY)
        ld c,a
        ld b,ROWH
        ld a,6                          ; the chosen one: pale blue behind
        call ui_fill
        ld a,2
.pair:  call G_SETPAIR
        ld hl,(PLACE)
        call entry
        ld (SE),hl
        ld hl,ICONX                     ; its icon
        ld a,(ROWY)
        ld c,a
        call ui_at
        ld hl,GA
        res 0,(hl)
        ld hl,16
        ld (GA+4),hl
        ld (GA+6),hl
        ld hl,(SE)
        call kindof
        ld h,a                          ; 128 bytes each
        ld l,0
        srl h
        rr l
        ld de,icons
        add hl,de
        ld a,KEYC
        call G_IMAGEK
        ld hl,(SE)                      ; its name
        ld d,h
        ld e,l
        ld b,0
.len:   ld a,(hl)
        or a
        jr z,.n
        inc hl
        inc b
        ld a,b
        cp 12
        jr c,.len
.n:     ld hl,NAMEX
        ld a,(ROWY)
        ld c,a
        call ui_textn
        ld hl,(SE)                      ; its size
        ld de,12
        add hl,de
        ld de,VAL
        ld bc,4
        ldir
        ld de,TBUF
        call amount
        ld de,TBUF
        ld a,(ROWY)
        ld c,a
        jp right

; VAL = bytes: "980 B", "12 KB", "3.2 MB" at DE; DE = its zero
amount: ld hl,(VAL+2)
        ld a,h
        or l
        jr nz,.k
        ld hl,(VAL)
        ld a,h
        cp 4
        jr nc,.k
        call ui_dec
        ld hl,s_b
        jp ui_cat
.k:     ld a,(VAL+3)
        or a
        jr nz,.mb
        ld a,(VAL+2)
        cp 16
        jr nc,.mb
        ld hl,(VAL+1)
        srl h
        rr l
        srl h
        rr l
        call ui_dec
        ld hl,s_kb
        jp ui_cat
.mb:    ld hl,(VAL+2)
        ld b,4
.s:     srl h
        rr l
        djnz .s
        call ui_dec
        ld a,"."
        ld (de),a
        inc de
        push de
        ld hl,(VAL+1)                   ; tenths: ((VAL >> 10) & 1023) x 10 / 1024
        srl h
        rr l
        srl h
        rr l
        ld a,h
        and 3
        ld h,a
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld a,h
        rrca
        rrca
        and 15
        add a,"0"
        pop de
        ld (de),a
        inc de
        ld hl,s_mb
        jp ui_cat

; the line at the bottom: what was said last, else how many files and how much room
status: call win
        ld a,(ix+WIN_H)
        cp TOPY+STH
        ret c
        sub STH
        ld c,a
        call rule
        ld de,(MSGP)
        ld a,d
        or e
        jr nz,.say
        ld hl,(COUNT)
        ld de,TBUF
        call ui_dec
        ld a,(MORE)
        or a
        ld hl,s_more
        jr nz,.tail
        ld hl,(COUNT)
        dec hl
        ld a,h
        or l
        ld hl,s_file
        jr z,.f
        ld hl,s_files
.f:     call ui_cat
        ld a,(FREEOK)
        or a
        ld hl,s_nofree
        jr z,.tail
        ld hl,s_comma
        call ui_cat
        push de
        ld hl,FREE
        ld de,VAL
        ld bc,4
        ldir
        pop de
        ld hl,(FREE+2)                  ; the board stops at $FFFFFE00
        ld a,h
        and l
        inc a
        jr nz,.n
        ld a,(FREE+1)
        cp $FE
        jr c,.n
        ld hl,s_4gb
        jr .tail
.n:     call amount
        ld hl,s_free
.tail:  call ui_cat
        ld de,TBUF
.say:   push de
        xor a
        call G_SETPAIR
        pop de
        ld h,d
        ld l,e
        ld b,0
.len:   ld a,(hl)
        or a
        jr z,.fit
        inc hl
        inc b
        jr .len
.fit:   ld a,b                          ; cut to what is left of the grow box
        or a
        ret z
        ld (GA+4),de
        ld (GA+6),a
        push de
        push bc
        call G_TEXTW
        ex de,hl
        call win
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld bc,-22
        add hl,bc
        or a
        sbc hl,de
        pop bc
        pop de
        jr nc,.put
        dec b
        jr .fit
.put:   ld a,(ix+WIN_H)
        sub STH-1
        ld c,a
        ld hl,6
        jp ui_textn

; the menu rows that need a file greyed or not, the sort ticked
greys:  ld hl,(COUNT)
        ld a,h
        or l
        ld a,0
        jr nz,.g
        inc a
.g:     ld (f_open),a
        ld (f_dup),a
        ld (f_ren),a
        ld (f_del),a
        ld a,(SORT)
        ld b,a
        ld hl,f_name
        ld c,0
.s:     ld a,c
        cp b
        ld a,0
        jr nz,.t
        ld a,2
.t:     ld (hl),a
        ld de,f_kind-f_name
        add hl,de
        inc c
        ld a,c
        cp 3
        jr c,.s
        ret

menus:  db 2
        db 4,"File"
        db 6
        db 1
f_open: db 0 : db e1-s1
s1:     db "Open   (Enter)"
e1:     db 2
f_dup:  db 0 : db e2-s2
s2:     db "Duplicate...   (Ctrl D)"
e2:     db 3
f_ren:  db 0 : db e3-s3
s3:     db "Rename...   (Ctrl R)"
e3:     db 4
f_del:  db 0 : db e4-s4
s4:     db "Delete...   (Delete)"
e4:     db 0,0,0
        db 5,0 : db e5-s5
s5:     db "Read card again   (Ctrl A)"
e5:
        db 4,"Sort"                     ; (not "View": the desktop has a menu of that name)
        db 3
        db 10
f_name: db 2 : db e6-s6
s6:     db "By name   (Ctrl N)"
e6:     db 11
f_kind: db 0 : db e7-s7
s7:     db "By kind   (Ctrl K)"
e7:     db 12
        db 0 : db e8-s8
s8:     db "By size   (Ctrl S)"
e8:
        ASSERT f_kind-f_name == (e6-s6)+3       ; the ticks are a row apart, and the labels as long
        ASSERT (e6-s6) == (e7-s7)

; ---- the boxes (docs/API11.md) ---------------------------------------------------------------------------------------------
; delete: built in L3 from dhead, as many lines as there are, and dtail
dhead:  dw 340
dn:     db 0 : dw L1
dl2:    dw 0
dl3:    dw 0
dtail:  db 2,1,1 : dw b_del, b_cancel
        db 0
        db 0
dtail_:
nameb:  dw 340
        db 1 : dw L1
        db 2,1,0 : dw b_cancel
nb_ok:  dw s_dup
        db 0
        db 12 : dw FIELD
badb:   dw 340
        db 2+128 : dw s_bad1, s_bad2
        db 1,0,0 : dw b_ok
        db 0
        db 0
repb:   dw 340
        db 2+128 : dw L1, s_lost
        db 2,1,1 : dw b_rep, b_cancel
        db 0
        db 0
msgb:   dw 420
        db 3+128 : dw L1
ml3:    dw s_r0
        dw L2
        db 1,0,0 : dw b_ok
        db 0
        db 0

s_qdel: db "Delete ",0
s_qrep: db "Replace ",0
s_q:    db "?",0
s_undone: db "This cannot be undone.",0
s_lostcfg: db "Your desktop settings are lost.",0
s_lostlgp: db "The program is lost with it.",0
s_lost: db "What is in it is lost.",0
s_cfg:  db "LEAPG.CFG",0
s_dup:  db "Duplicate",0
s_ren:  db "Rename",0
s_dupas: db "Duplicate ",0
s_renas: db "Rename ",0
s_as:   db " as:",0
s_bad1: db "Not a name the card takes.",0
s_bad2: db "8 letters, a dot, 3: A-Z 0-9 _ -",0
s_same: db "That is its name already: nothing done",0
b_del:  db "Delete",0
b_cancel: db "Cancel",0
b_rep:  db "Replace",0
b_ok:   db "OK",0
s_deleting: db "Deleting...",0
s_copying: db "Copying... (CAPS SHIFT + SPACE stops)",0
s_renaming: db "Renaming... (CAPS SHIFT + SPACE stops)",0
s_nodel: db "Could not delete ",0
s_nocopy: db "Could not duplicate ",0
s_noren: db "Could not rename ",0
s_copied: db "Copied to ",0
s_butold: db "The old file is still there: ",0
s_stopped: db "Stopped: nothing was changed.",0
s_nothingdone: db "Nothing was changed.",0
s_maybe: db "It may or may not be done: see the list.",0
s_r0:   db "The card refused: a file is in use.",0
s_r1:   db "There is no card.",0
s_r2:   db "The file is no longer there.",0
s_r3:   db "The card does not take that name.",0
s_r4:   db "The card is full.",0
s_big:  db "Full, or the file is over 16 MB.",0
s_r5:   db "The card is write protected.",0
s_r6:   db "Reading or writing the card failed.",0
s_r10:  db "The file is in use.",0
s_r129: db "The card did not answer.",0
s_name: db "Name",0
s_kind: db "Kind",0
s_size: db "Size",0
s_reading: db "Reading the card...",0
s_nocard: db "The card cannot be read  (Ctrl A: again)",0
s_none: db "No files on the card",0
s_empty: db "That copy is empty: nothing to open",0
s_noread: db "That file cannot be read",0
s_nothing: db "Nothing here opens that kind of file",0
s_file: db " file",0
s_files: db " files",0
s_more: db " files listed: the card has more",0
s_comma: db ", ",0
s_free: db " free",0
s_nofree: db " (free space unknown)",0
s_4gb:  db "4 GB or more free",0
s_b:    db " B",0
s_kb:   db " KB",0
s_mb:   db " MB",0

; 16 x 16, by kind: a program, Write, text, a picture, PostScript, other
icons:  INCBIN "build/icons/generic-16.bin"
        INCBIN "build/icons/docs-16.bin"
        ASSERT $ <= ENT
        ds $C000-$,0
        SAVEBIN OUT,$8000,$4000
