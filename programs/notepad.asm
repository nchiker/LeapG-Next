; Notepad, a program for the desktop (docs/API7.md): a text editor. api.inc only; API 8.
; - The title is the file's name ("Untitled" at first), " *" when changed. New and Open ask before changes are lost.
; - Menus File and Edit; with right Ctrl: N new, O open, S save, Z undo, X cut, C copy, V paste, A select all,
;   W find (in either case, unless "Match case" is marked), Q find next.
; - Select by dragging, CAPS SHIFT + click, a second click (the word), or CAPS SHIFT + an arrow. Arrows (with a mouse),
;   Page Up / Down, right Ctrl + left / right (the line's ends). Delete and these repeat.
; - Scroll bar: click or drag. A status line: line, column, words, characters, and what happened last.
; - Takes a document from another program (API 18), as Open does.
; - Open / Save As: the kernel's file box (API 11). The questions and failures are dialog boxes. 7,600 characters, wrapped at words. Lines end LF, CR or CR LF, kept as found
;   (a new file: LF; a mixed one: the commonest). A CR LF text that has grown too big for that is saved as LF, and
;   says so. A file that cannot be opened leaves the text (its Undo goes).
        DEVICE NOSLOT64K
        INCLUDE "api.inc"

MAX     equ 7600                ; characters
ROOM    equ 7680                ; the buffer: a file is read and written with its line ends
BUF     equ $A200               ; in the program's own space
TX      equ 8                   ; the text's left, in the window
TY      equ 14                  ; and top
STH     equ 11                  ; the status line's height at the bottom
MAXL    equ 1024
UMAX    equ 3072                ; the most an Undo can put back
CLIPMAX equ 4096
CR      equ 13
LF      equ 10

        STRUCT ROW              ; what a row shows, to know when to paint it again
s       word                    ; its first character, $FFFF no line
e       word                    ; the next line's
a       word                    ; the selection in it, from s
b       word
c       word                    ; the caret, from s; $FFFF not here
        ENDS

LEN     equ $C000
CUR     equ $C002               ; the caret
ANCH    equ $C004               ; the selection's other end
SELON   equ $C006
TOP     equ $C008               ; the first line shown
NL      equ $C00A               ; lines
CL      equ $C00C               ; the caret's line
WINP    equ $C00E
MAXW    equ $C010               ; the widest a line may be
ROWS    equ $C012               ; rows that fit
DIRTY   equ $C013               ; changed since saved
MODE    equ $C014               ; 0 editing, 1 the file box is up, 2 asking about changes, 3 saying what failed
PEND    equ $C015               ; after that: 1 New, 2 Open
EOL     equ $C016               ; the file's line ends: 0 LF, 1 CR, 2 CR LF
MSG     equ $C018               ; word: what happened, 0 nothing
UKIND   equ $C01A               ; what Undo would put back: 0 nothing, 1 typing, 2 deleting, 3 other
UPOS    equ $C01C
UINS    equ $C01E               ; characters that came in there
UDEL    equ $C020               ; characters that went, kept in UNDO
GOALX   equ $C022               ; up and down keep to this x
GOALON  equ $C024
DRAGON  equ $C025               ; 1 selecting by dragging, 2 holding the scroll bar
CLICKT  equ $C026               ; turns since the last click
CLICKP  equ $C027               ; where it was
WORDS   equ $C029
WDIRTY  equ $C02B
LASTW   equ $C02C
LASTH   equ $C02E
NAME    equ $C030               ; 13: zero ended, empty = untitled
TITLE   equ $C040               ; 32
E_POS   equ $C060               ; an edit: where, how many go, from where and how many come
E_DEL   equ $C062
E_SRC   equ $C064
E_INS   equ $C066
E_KIND  equ $C068
R_POS   equ $C06A               ; for the rows: where the text changed ($FFFF not), how many went, the change in length
R_DEL   equ $C06C
R_DELTA equ $C06E
NEW     equ $C070               ; a ROW
RNUM    equ $C07A
FIRSTD  equ $C07B               ; rows to paint: the first and the last
LASTD   equ $C07C
STSIG   equ $C07E               ; 10: what the status line shows
SBSIG   equ $C088               ; 6: what the scroll bar shows
SELA    equ $C08E               ; the selection, sorted
SELB    equ $C090
RX      equ $C092               ; drawing a row: x, y
RY      equ $C094
RST     equ $C096               ; its first character, its length, the selection in it
RLN     equ $C098
RA      equ $C09A
RB      equ $C09C
RLINE   equ $C09E
RI      equ $C0A0
SPACE_  equ $C0A2               ; layout: after the last space, the line's start
LSTART  equ $C0A4
CNT     equ $C0A6
ONE     equ $C0A8
CANU    equ $C0B0
LOSTU   equ $C0B9               ; an Undo had to be given up: say so
LCUT    equ $C0BA               ; the text has more lines than are laid out
LNAME   equ $C0C0               ; 13: the name being read
CLIPT   equ $C0E0               ; one byte of the clipboard
BLINE   equ $C0E2
PY0     equ $C0E4               ; the window's units being painted
PY1     equ $C0E5
DOCN    equ $C0E6               ; 13: a document to open (K_DOCGET)
DOCW    equ $C0F3               ; 1 = it waits until the program is idle (tick)
DOCL    equ $C0F4               ; 1 = it is being loaded
WIDTH   equ $C100               ; by character: its advance (a page)
LINES   equ $C200               ; MAXL words: where each line starts
STASH   equ LINES               ; while a file is read, the text it may replace: over LINES to STBUF, all made again
UNDO    equ $CA00               ; UMAX
SIGS    equ $D600               ; 24 ROWs
STBUF   equ $D700               ; 96
QBUF    equ $D760               ; 64: the question
        ASSERT UNDO+UMAX <= SIGS && SIGS+24*ROW <= STBUF && STBUF+96 <= QBUF && QBUF+64 <= FD_RAM
        ASSERT STASH+MAX <= $E000

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 40 : db 14, 164 : dw 432
        db title_-title
title:  db "Untitled"
title_:

        INCLUDE "filedlg.inc"

; (WINP): what fits in the window
measure:ld ix,(WINP)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld (LASTW),hl
        ld de,-(TX+16)
        add hl,de
        ld (MAXW),hl
        ld a,(ix+WIN_H)
        ld (LASTH),a
        sub TY+STH
        jr nc,.r
        xor a
.r:     rrca
        rrca
        rrca
        and 31
        jr nz,.s
        inc a
.s:     ld (ROWS),a
        ret

; ---- the lines ------------------------------------------------------------------------------------------------------
layout0:ld hl,0
; HL = a line whose start is still right: the lines from there on, again
layout: ld a,h
        or l
        jr nz,.from
        ld (LINES),hl
.from:  ld d,h
        ld e,l
        inc de
        ld (NL),de
        xor a
        ld (LCUT),a
        call start              ; DE = where it starts
        ld hl,BUF
        add hl,de
        ex de,hl
        ld hl,(LEN)
        ld bc,BUF
        add hl,bc
        ld (hl),0               ; the end's mark
.line:  ld (LSTART),de
        ld hl,0
        ld (SPACE_),hl
        ld bc,(MAXW)            ; BC = the room left
.c:     ld a,(de)
        inc de
        cp 33
        jr c,.spec
.char:  ld l,a
        ld h,WIDTH/256
        ld a,c
        sub (hl)
        ld c,a
        jr nc,.c
        ld a,b
        or a
        jr z,.over
        dec b
        jr .c
.spec:  cp " "
        jr z,.sp
        cp CR
        jr z,.new
        or a
        jr nz,.char
        ld hl,(LEN)             ; the end's mark, or a byte 0 in a file
        ld a,l
        add a,BUF&255
        ld l,a
        ld a,h
        adc a,BUF/256
        ld h,a
        inc hl
        sbc hl,de
        ret z
        xor a
        jr .char
.sp:    ld (SPACE_),de          ; (a space may hang past the edge)
        ld hl,WIDTH+32
        ld a,c
        sub (hl)
        ld c,a
        jr nc,.c
        ld a,b
        or a
        jr z,.hang
        dec b
        jr .c
.hang:  ld c,0
        jr .c
.over:  ld hl,(SPACE_)          ; too wide: after the last space, or here
        ld a,h
        or l
        jr z,.hard
        ex de,hl
        jr .new
.hard:  dec de
        ld hl,(LSTART)
        or a
        sbc hl,de
        jr c,.new
        inc de                  ; not even one fits
        ld bc,0
        jr .c
.new:   ld hl,(NL)              ; a line starts at DE
        ld a,h
        cp MAXL/256
        jr c,.room
        ld a,1
        ld (LCUT),a
        ret
.room:
        add hl,hl
        ld bc,LINES
        add hl,bc
        push de
        ex de,hl
        ld bc,-BUF
        add hl,bc
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        pop de
        ld hl,(NL)
        inc hl
        ld (NL),hl
        jp .line

; HL = a line: DE = where it starts
start:  add hl,hl
        ld de,LINES
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ret
; HL = a line: DE = where it starts, BC = its characters (no return)
extent: push hl
        inc hl
        ld bc,(NL)
        or a
        sbc hl,bc
        add hl,bc
        jr c,.mid
        pop hl
        call start
        ld hl,(LEN)
        jr .len
.mid:   call start
        ex de,hl                ; HL = the next start
        ex (sp),hl
        call start
        pop hl
.len:   or a
        sbc hl,de
        ld b,h
        ld c,l
        ld a,b
        or c
        ret z
        ld hl,BUF-1
        add hl,de
        add hl,bc
        ld a,(hl)
        cp CR
        ret nz
        dec bc
        ret
; HL = a position: HL = its line
lineof: ex de,hl
        ld hl,(NL)
        dec hl
        ld b,h
        ld c,l
        add hl,hl
        push de
        ld de,LINES+1
        add hl,de
        pop de
.l:     ld a,d
        cp (hl)
        jr c,.next
        jr nz,.got
        dec hl
        ld a,e
        cp (hl)
        inc hl
        jr nc,.got
.next:  dec hl
        dec hl
        dec bc
        jr .l
.got:   ld h,b
        ld l,c
        ret

; DE = from, BC = how many: HL = their width
widths: ld hl,0
        ld a,b
        or c
        ret z
        push hl
        ld hl,BUF
        add hl,de
        ex de,hl
        pop hl
.l:     ld a,(de)
        inc de
        push de
        ld e,a
        ld d,WIDTH/256
        ld a,(de)
        ld e,a
        ld d,0
        add hl,de
        pop de
        dec bc
        ld a,b
        or c
        jr nz,.l
        ret
; HL = a position, on line CL: HL = its x from the text's left
xof:    push hl
        ld hl,(CL)
        call start
        pop hl
        or a
        sbc hl,de
        ld b,h
        ld c,l
        jr widths
; HL = a line, BC = x from the text's left: DE = the position there (nearest; on the line)
posat:  push bc
        push hl
        call extent
        pop hl
        push de
        push bc
        inc hl                  ; a wrapped line ends before the next one's first
        ld de,(NL)
        or a
        sbc hl,de
        jr nc,.last
        add hl,de
        call start
        ld hl,BUF-1
        add hl,de
        ld a,(hl)
        cp CR
        jr z,.last
        pop bc
        ld a,b
        or c
        jr z,.pushed
        dec bc
.pushed:push bc
.last:  pop bc
        pop de
        pop hl                  ; x
.w:     ld a,b
        or c
        ret z
        push hl
        ld hl,BUF
        add hl,de
        ld a,(hl)
        ld l,a
        ld h,WIDTH/256
        ld a,(hl)
        pop hl
        push af
        srl a
        ld (ONE),a
        ld a,h
        or a
        jr nz,.on
        ld a,(ONE)
        cp l
        jr c,.on
        pop af
        ret                     ; left of its middle
.on:    pop af
        push bc
        ld c,a
        ld b,0
        or a
        sbc hl,bc
        jr nc,.p
        ld hl,0
.p:     pop bc
        inc de
        dec bc
        jr .w

; ---- the selection --------------------------------------------------------------------------------------------------
; SELA, SELB = it, sorted; Z = there is none. The caret and the other end are kept inside the text.
range:  ld hl,(ANCH)
        ld de,(LEN)
        call umin
        ld (ANCH),hl
        ld hl,(CUR)
        ld de,(LEN)
        call umin
        ld (CUR),hl
        ld a,(SELON)
        or a
        jr z,.none
        ld hl,(ANCH)
        ld de,(CUR)
        or a
        sbc hl,de
        add hl,de
        jr z,.none
        jr c,.ok
        ex de,hl
.ok:    ld (SELA),hl
        ld (SELB),de
        or 1
        ret
.none:  ld hl,0
        ld (SELA),hl
        ld (SELB),hl
        xor a
        ret

; ---- what must be painted again --------------------------------------------------------------------------------------
; A = a row: NEW = what it shows now
rowsig: ld l,a
        ld h,0
        ld de,(TOP)
        add hl,de
        ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        jr c,.line
        ld hl,$FFFF
        ld (NEW+ROW.s),hl
        ld (NEW+ROW.c),hl
        ld hl,0
        ld (NEW+ROW.e),hl
        ld (NEW+ROW.a),hl
        ld (NEW+ROW.b),hl
        ret
.line:  ld (RLINE),hl
        call start
        ld (NEW+ROW.s),de
        ld hl,(RLINE)
        inc hl
        ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        ld de,(LEN)
        jr nc,.e
        call start
.e:     ld (NEW+ROW.e),de
        ld hl,$FFFF
        ld de,(RLINE)
        push hl
        ld hl,(CL)
        or a
        sbc hl,de
        pop hl
        jr nz,.c
        ld hl,(CUR)
        ld de,(NEW+ROW.s)
        or a
        sbc hl,de
.c:     ld (NEW+ROW.c),hl
        ld hl,(SELA)            ; a, b = the selection within s to e
        call .clip
        ld (NEW+ROW.a),hl
        ld hl,(SELB)
        call .clip
        ld (NEW+ROW.b),hl
        ld de,(NEW+ROW.a)
        or a
        sbc hl,de
        ret nz
        ld (NEW+ROW.a),hl
        ld (NEW+ROW.b),hl
        ret
.clip:  ld de,(NEW+ROW.s)
        or a
        sbc hl,de
        jr nc,.lo
        ld hl,0
.lo:    ex de,hl                ; DE = from s
        push de
        ld hl,(NEW+ROW.e)
        ld de,(NEW+ROW.s)
        or a
        sbc hl,de
        pop de
        jp umin
umin:   or a                    ; HL = min(HL, DE)
        sbc hl,de
        add hl,de
        ret c
        ex de,hl
        ret

; A = a row: IX = its kept ROW
sigat:  ld l,a
        ld h,0
        add hl,hl               ; x 10
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld de,SIGS
        add hl,de
        push hl
        pop ix
        ret

; every row as it is now (no painting asked)
allsigs:call findcl
        call range
        ld a,0
.r:     ld (RNUM),a
        call rowsig
        ld a,(RNUM)
        call sigat
        push ix
        pop de
        ld hl,NEW
        ld bc,ROW
        ldir
        ld a,(RNUM)
        inc a
        cp 24
        jr c,.r
        ret
findcl: ld hl,(CUR)
        call lineof
        ld (CL),hl
        ret

; after anything: the rows that changed, the scroll bar, the status line
update: ld a,(MODE)
        or a
        ret nz
        call findcl
        call range
        call shift              ; rows that only moved: by the chip
        ld a,255
        ld (FIRSTD),a
        xor a
.r:     ld (RNUM),a
        call rowsig
        ld a,(RNUM)
        call sigat
        call changed
        jr z,.same
        ld a,(RNUM)
        ld (LASTD),a
        ld hl,FIRSTD
        cp (hl)
        jr nc,.same
        ld (hl),a
.same:  ld a,(RNUM)
        call sigat
        push ix
        pop de
        ld hl,NEW
        ld bc,ROW
        ldir
        ld a,(RNUM)
        inc a
        ld hl,ROWS
        cp (hl)
        jr c,.r
        ld hl,$FFFF
        ld (R_POS),hl
        ld a,(FIRSTD)
        cp 255
        jr z,.sb
        call rowtop
        ld b,a
        ld a,(LASTD)
        inc a
        call rowtop
        ld c,a
        call ui_band
.sb:    ld hl,(TOP)
        ld de,(SBSIG)
        or a
        sbc hl,de
        jr nz,.bar
        ld hl,(NL)
        ld de,(SBSIG+2)
        or a
        sbc hl,de
        jr z,.st
.bar:   ld hl,(TOP)
        ld (SBSIG),hl
        ld hl,(NL)
        ld (SBSIG+2),hl
        ld ix,(WINP)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-10               ; the bar's own columns: draw then leaves the rows alone
        add hl,de
        push hl
        ld de,6
        add hl,de
        ex de,hl
        ld a,(ROWS)
        call rowtop
        ld c,a
        ld b,TY
        pop hl
        call K_INVWIN
.st:    jp status
; Rows that are on the screen already, at another height (the text scrolled, or a line came or went), are moved by the
; chip (K_SCROLL) and their signatures with them: the look at every row that follows paints only what still differs. A
; block of old rows moved whole, so every signature still says what its row of the screen shows.
shift:  ld hl,(TOP)             ; only where the lines on show can have moved
        ld de,(SBSIG)
        or a
        sbc hl,de
        jr nz,.may
        ld hl,(NL)
        ld de,(SBSIG+2)
        or a
        sbc hl,de
        ret z
.may:   ld ix,(WINP)            ; and the window is as it was painted
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,(LASTW)
        or a
        sbc hl,de
        ret nz
        ld a,(LASTH)
        cp (ix+WIN_H)
        ret nz
        xor a                   ; the first row that differs
.f:     ld (SHA),a
        call rowsig
        ld a,(SHA)
        call sigat
        call changed
        jr nz,.a
        ld a,(SHA)
        inc a
        ld hl,ROWS
        cp (hl)
        jr c,.f
        ret
.a:                             ; that row or one after it: an old row elsewhere that shows the same
.anchor:ld a,(SHA)
        call rowsig
        ld hl,(NEW+ROW.s)
        ld a,h
        and l
        inc a
        jr z,.nexta             ; (empty rows are all alike)
        xor a
.k:     ld (SHK),a
        ld hl,SHA
        cp (hl)
        jr z,.nextk
        call sigat
        call changed
        jr z,.got
.nextk: ld a,(SHK)
        inc a
        ld hl,ROWS
        cp (hl)
        jr c,.k
.nexta: ld hl,SHA
        inc (hl)
        ld a,(hl)
        ld hl,ROWS
        cp (hl)
        jr c,.anchor
        ret
.got:   ld a,1                  ; how far the two go on alike
        ld (SHN),a
.more:  ld a,(SHN)
        ld hl,SHK
        add a,(hl)
        ld hl,ROWS
        cp (hl)
        jr nc,.go
        ld a,(SHN)
        ld hl,SHA
        add a,(hl)
        ld hl,ROWS
        cp (hl)
        jr nc,.go
        call rowsig
        ld a,(SHN)
        ld hl,SHK
        add a,(hl)
        call sigat
        call changed
        jr nz,.go
        ld hl,SHN
        inc (hl)
        jr .more
.go:    ld ix,(WINP)            ; left of the scroll bar, then the strip right of it
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-10
        add hl,de
        ex de,hl
        ld hl,0                 ; (the frame's columns are the same in every row: whole bytes)
        call .copy
        ret c
        ld ix,(WINP)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ld hl,-4
        add hl,de
        push hl
        push de
        call .copy
        pop de
        pop hl
        jr nc,.sigs
        ld a,(SHA)
        call rowtop
        ld b,a
        ld a,(SHN)
        add a,a
        add a,a
        add a,a
        add a,b
        ld c,a
        ld ix,(WINP)
        call K_INVWIN
.sigs:  ld a,(SHN)              ; the signatures go with their rows
        ld l,a
        ld h,0
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de               ; x 10 (ROW)
        ld b,h
        ld c,l
        ld a,(SHK)
        call sigat
        push ix
        ld a,(SHA)
        call sigat              ; (sigat uses HL and DE)
        pop hl
        push ix
        pop de
        jp move_sig
; HL = x0, DE = x1: the block moved from row SHK to row SHA. Carry = not done.
.copy:  push hl
        push de
        ld a,(SHK)
        call rowtop
        ld b,a
        ld a,(SHN)
        add a,a
        add a,a
        add a,a
        add a,b
        ld c,a
        ld a,(SHA)
        call rowtop
        pop de
        pop hl
        ld ix,(WINP)
        jp K_SCROLL
; HL = from, DE = to, BC = how many: overlaps are right
move_sig:
        or a
        sbc hl,de
        add hl,de
        jr c,.back
        ldir
        ret
.back:  add hl,bc
        dec hl
        ex de,hl
        add hl,bc
        dec hl
        ex de,hl
        lddr
        ret
SHA:    db 0                    ; the row it goes to
SHK:    db 0                    ; the row it was
SHN:    db 0                    ; how many
; A = a row: A = its top in the window
rowtop: add a,a
        add a,a
        add a,a
        add a,TY
        ret

; IX = a kept ROW: Z = NEW shows the same
changed:ld l,(ix+ROW.s)
        ld h,(ix+ROW.s+1)
        ld e,(ix+ROW.e)
        ld d,(ix+ROW.e+1)
        ld a,h
        and l
        inc a
        jr z,.cmp               ; there was no line
        ld bc,(R_POS)
        ld a,b
        and c
        inc a
        jr z,.cmp               ; the text is as it was
        push hl
        ld h,d
        ld l,e
        or a
        sbc hl,bc
        pop hl
        jr c,.cmp               ; wholly before the change
        push hl                 ; wholly after what went?
        ld hl,(R_DEL)
        add hl,bc
        ld b,h
        ld c,l
        pop hl
        push hl
        or a
        sbc hl,bc
        pop hl
        jr c,.diff
        jr z,.diff
        ld bc,(R_DELTA)
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
.cmp:   ld bc,(NEW+ROW.s)
        or a
        sbc hl,bc
        jr nz,.diff
        ex de,hl
        ld bc,(NEW+ROW.e)
        sbc hl,bc
        jr nz,.diff
        push ix
        pop hl
        ld de,ROW.a
        add hl,de
        ld de,NEW+ROW.a
        ld b,6
.t:     ld a,(de)
        cp (hl)
        jr nz,.diff
        inc de
        inc hl
        djnz .t
        xor a
        ret
.diff:  or 1
        ret

; the status line, if what it says has changed
status: ld hl,STSIG
        ld de,(CL)
        call .w
        jr nz,.new
        ld de,(CUR)
        call .w
        jr nz,.new
        ld de,(WORDS)
        call .w
        jr nz,.new
        ld de,(LEN)
        call .w
        jr nz,.new
        ld de,(MSG)
        call .w
        ret z
.new:   ld hl,(CL)
        ld (STSIG),hl
        ld hl,(CUR)
        ld (STSIG+2),hl
        ld hl,(WORDS)
        ld (STSIG+4),hl
        ld hl,(LEN)
        ld (STSIG+6),hl
        ld hl,(MSG)
        ld (STSIG+8),hl
        ld ix,(WINP)
        ld a,(ix+WIN_H)
        dec a
        ld c,a
        sub STH-1
        ld b,a
        jp ui_band
.w:     ld a,(hl)
        inc hl
        cp e
        jr nz,.no
        ld a,(hl)
        inc hl
        cp d
        ret
.no:    inc hl
        ret

; TOP moved so that the caret's line shows
visible:call findcl
        ld hl,(CL)
        ld de,(TOP)
        or a
        sbc hl,de
        jr c,.up
        ld a,h
        or a
        jr nz,.down
        ld a,(ROWS)
        dec a
        cp l
        jr c,.down
        ret
.up:    ld hl,(CL)
        jr .set
.down:  ld a,(ROWS)
        dec a
        ld e,a
        ld d,0
        ld hl,(CL)
        or a
        sbc hl,de
.set:   ld (TOP),hl
        ret

; ---- editing --------------------------------------------------------------------------------------------------------
; HL = the position, DE = characters that go, BC = that come
replace:ld (E_POS),hl
        ld (E_DEL),de
        ld (E_INS),bc
        add hl,de               ; the tail's start
        ex de,hl
        ld hl,(LEN)
        or a
        sbc hl,de
        push hl                 ; its length
        ld hl,(E_INS)
        ld de,(E_DEL)
        or a
        sbc hl,de
        jr z,.copy
        jr c,.shrink
        ld hl,(LEN)             ; it moves up: from the end
        ld de,BUF-1
        add hl,de
        ld d,h
        ld e,l
        push hl
        ld hl,(E_INS)
        ld bc,(E_DEL)
        or a
        sbc hl,bc
        add hl,de
        ex de,hl
        pop hl
        pop bc
        ld a,b
        or c
        jr z,.len
        lddr
        jr .len
.shrink:ld hl,(E_POS)
        ld de,BUF
        add hl,de
        ld d,h
        ld e,l
        ld bc,(E_DEL)
        add hl,bc
        push hl
        ld hl,(E_INS)
        add hl,de
        ex de,hl
        pop hl
        pop bc
        ld a,b
        or c
        jr z,.len
        ldir
.len:   push bc
.copy:  pop bc
        ld hl,(LEN)
        ld de,(E_DEL)
        or a
        sbc hl,de
        ld de,(E_INS)
        add hl,de
        ld (LEN),hl
        ld bc,(E_INS)
        ld a,b
        or c
        ret z
        ld hl,(E_POS)
        ld de,BUF
        add hl,de
        ex de,hl
        ld hl,(E_SRC)
        ldir
        ret

; E_POS, E_DEL, E_SRC, E_INS, E_KIND: the edit, with everything that follows from it. Carry = no room, or what
; goes is not all in the text.
edit:   ld hl,(E_POS)
        ld de,(E_DEL)
        add hl,de
        ex de,hl
        ld hl,(LEN)
        or a
        sbc hl,de
        ret c
        ld hl,(LEN)
        ld de,(E_DEL)
        or a
        sbc hl,de
        ld de,(E_INS)
        add hl,de
        ld de,MAX+1
        or a
        sbc hl,de
        ccf
        jr nc,.room
        ld hl,m_full
        ld (MSG),hl
        scf
        ret
.room:  xor a
        ld (LOSTU),a
        call record
        call relfrom
        ld hl,(E_POS)
        ld de,(E_DEL)
        ld bc,(E_INS)
        call replace
        call relay
        ld a,(LOSTU)
        or a
        ret z
        ld hl,m_noundo
        ld (MSG),hl
        or a
        ret
; the line to lay out again from: the one before the change's
relfrom:ld hl,(E_POS)
        call lineof
        ld a,h
        or l
        jr z,.z
        dec hl
.z:     ld (BLINE),hl
        ret
; after the text changed at E_POS (E_DEL gone, E_INS come)
relay:  ld hl,(BLINE)
        call layout
        ld hl,(E_POS)
        ld (R_POS),hl
        ld de,(E_INS)
        add hl,de
        ld (CUR),hl
        ld hl,(E_DEL)
        ld (R_DEL),hl
        ld hl,(E_INS)
        ld de,(E_DEL)
        or a
        sbc hl,de
        ld (R_DELTA),hl
        xor a
        ld (SELON),a
        ld (GOALON),a
        ld hl,0
        ld (MSG),hl
        inc a
        ld (WDIRTY),a
        xor a
        ld (DRAGON),a           ; the positions a drag held are no longer the text's
        call setdirty
        jp visible

; what Undo needs, kept before the edit. Typing on, or deleting on, is one.
record: ld a,(E_KIND)
        dec a
        jr nz,.nt
        ld a,(UKIND)
        dec a
        jr nz,.fresh
        ld de,(E_DEL)
        ld a,d
        or e
        jr nz,.fresh
        ld hl,(UPOS)
        ld de,(UINS)
        add hl,de
        ld de,(E_POS)
        or a
        sbc hl,de
        jr nz,.fresh
        ld hl,(UINS)
        inc hl
        ld (UINS),hl
        ret
.nt:    dec a
        jr nz,.fresh
        ld a,(UKIND)            ; deleting on, backwards
        cp 2
        jr nz,.fresh
        ld hl,(E_POS)
        inc hl
        ld de,(UPOS)
        or a
        sbc hl,de
        jr nz,.fresh
        ld hl,(UDEL)
        ld de,UMAX
        or a
        sbc hl,de
        jr nc,.fresh
        ld bc,(UDEL)
        ld a,b
        or c
        jr z,.first
        ld hl,UNDO-1
        add hl,bc
        ld d,h
        ld e,l
        inc de
        lddr
.first: ld hl,(E_POS)
        ld (UPOS),hl
        ld de,BUF
        add hl,de
        ld a,(hl)
        ld (UNDO),a
        ld hl,(UDEL)
        inc hl
        ld (UDEL),hl
        ret
.fresh: ld hl,(E_DEL)
        ld de,UMAX+1
        or a
        sbc hl,de
        jr c,.fits
        xor a                   ; too much to keep: say so
        ld (UKIND),a
        inc a
        ld (LOSTU),a
        ret
.fits:  ld a,(E_KIND)
        ld (UKIND),a
        ld hl,(E_POS)
        ld (UPOS),hl
        ld hl,(E_INS)
        ld (UINS),hl
        ld bc,(E_DEL)
        ld (UDEL),bc
        ld a,b
        or c
        ret z
        ld hl,(E_POS)
        ld de,BUF
        add hl,de
        ld de,UNDO
        ldir
        ret

undo:   ld a,(UKIND)
        or a
        ret z
        ld hl,(UPOS)
        ld (E_POS),hl
        ld hl,(UINS)
        ld (E_DEL),hl
        ld hl,(UDEL)
        ld (E_INS),hl
        ld hl,UNDO
        ld (E_SRC),hl
        call relfrom
        ld hl,(E_POS)
        ld de,(E_DEL)
        ld bc,(E_INS)
        call replace
        xor a
        ld (UKIND),a
        jp relay

; A = a character, over the selection if there is one
insert: ld (ONE),a
        call range
        jr z,.plain
        call selected
        jr .set
.plain: ld hl,(CUR)
        ld (E_POS),hl
        ld hl,0
        ld (E_DEL),hl
.set:   ld hl,ONE
        ld (E_SRC),hl
        ld hl,1
        ld (E_INS),hl
        ld a,1
        ld (E_KIND),a
        jp edit
; E_POS, E_DEL = the selection (SELA, SELB set)
selected:
        ld hl,(SELA)
        ld (E_POS),hl
        ex de,hl
        ld hl,(SELB)
        or a
        sbc hl,de
        ld (E_DEL),hl
        ret
delete: call range
        jr nz,cutout
        ld hl,(CUR)
        ld a,h
        or l
        ret z
        dec hl
        ld (E_POS),hl
        ld hl,1
        ld (E_DEL),hl
        ld a,2
        jr remove
; the selection taken out
cutout: call selected
        ld a,3
remove: ld (E_KIND),a
        ld hl,0
        ld (E_INS),hl
        jp edit

; ---- the clipboard --------------------------------------------------------------------------------------------------
copy:   call range
        ret z
        ld hl,(SELB)
        ld de,(SELA)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        push bc
        ld hl,BUF
        add hl,de
        call K_CLIPPUT
        pop bc
        ld hl,CLIPMAX
        or a
        sbc hl,bc
        ld hl,m_copied
        jr nc,.s
        ld hl,m_part
.s:     ld (MSG),hl
        ret
cut:    call range
        ret z
        ld hl,(SELB)
        ld de,(SELA)
        or a
        sbc hl,de
        ld de,CLIPMAX+1
        or a
        sbc hl,de
        ld hl,m_nocut
        jr nc,.no
        call copy
        jp cutout
.no:    ld (MSG),hl
        ret

paste:  ld hl,CLIPT             ; anything there?
        ld bc,1
        call K_CLIPGET
        ld a,b
        or c
        ret z
        ld a,3                  ; what Undo keeps: the paste, and what it took the place of
        ld (CANU),a
        call range
        jr z,.at
        call cutout             ; (recorded: what was selected)
        ld a,(UKIND)
        or a
        jr nz,.rec
        ld (CANU),a             ; too much to keep: no Undo of this
        jr .rec
.at:    ld hl,0
        ld (UDEL),hl
        ld hl,(CUR)
        ld (UPOS),hl
.rec:   ld hl,(CUR)
        ld (E_POS),hl
        call relfrom
        ld hl,(LEN)             ; the tail to the buffer's end, the clipboard into the gap
        ld de,(CUR)
        or a
        sbc hl,de
        ld (CNT),hl
        ld b,h
        ld c,l
        ld a,b
        or c
        jr z,.gap
        ld hl,(LEN)
        ld de,BUF-1
        add hl,de
        ld de,BUF+MAX-1
        lddr
.gap:   ld hl,MAX
        ld de,(LEN)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld a,b
        or c
        jr z,.full
        push bc
        ld hl,(CUR)
        ld de,BUF
        add hl,de
        push hl
        call K_CLIPGET
        pop hl
        call K_ENDINGS            ; BC = its length with CR only
        ld (E_INS),bc
        pop hl                  ; the gap
        or a
        sbc hl,bc
        jr nz,.close
        ld hl,m_full
        jr .back
.full:  ld hl,0
        ld (E_INS),hl
        ld hl,m_full
        jr .back
.close: ld hl,0
.back:  push hl                 ; the message
        ld bc,(CNT)
        ld a,b
        or c
        jr z,.done
        ld hl,(CUR)
        ld de,(E_INS)
        add hl,de
        ld de,BUF
        add hl,de
        ex de,hl
        ld hl,BUF+MAX
        or a
        sbc hl,bc
        ldir
.done:  ld hl,(LEN)
        ld de,(E_INS)
        add hl,de
        ld (LEN),hl
        ld (UINS),de
        ld a,(CANU)
        ld (UKIND),a
        ld hl,0
        ld (E_DEL),hl
        call relay
        pop hl
        ld a,(CANU)
        or a
        jr nz,.msg
        ld a,h
        or l
        jr nz,.msg
        ld hl,m_noundo
.msg:   ld (MSG),hl
        ret

; ---- find -----------------------------------------------------------------------------------------------------------
findbox_:
        ld a,4
        ld (MODE),a
        xor a
        ld (DRAGON),a
        ld hl,FPAT              ; the box edits these in place: Cancel puts them back
        ld de,KEPT
        ld bc,32
        ldir
        ld a,(FCASE)
        ld (de),a
        ld hl,findbox
        call K_DIALOG
        ret nc
        jp refused
; the box's answer: C = the button
found_: xor a
        ld (MODE),a
        push bc
        call repaint
        pop bc
        ld a,c
        or a
        jr nz,.go
        ld hl,KEPT              ; Cancel
        ld de,FPAT
        ld bc,32
        ldir
        ld a,(hl)
        ld (FCASE),a
        jp flags
.go:    call findnext
        call update
        jp flags
; the next FPAT from the caret (from the second letter of a selection), round to the top; said if it is not there
findnext:
        ld a,(FPAT)
        or a
        jp z,findbox_
        ld hl,FPAT
        ld b,0
.n:     inc hl
        inc b
        ld a,(hl)
        or a
        jr nz,.n
        ld a,b
        ld (FLEN),a
        call range
        ld hl,(SELA)
        inc hl
        jr nz,.f
        ld hl,(CUR)
.f:     ld (FFROM),hl
        ld hl,(LEN)             ; the places a match can start: 0 to LEN - FLEN
        ld e,b
        ld d,0
        or a
        sbc hl,de
        jr c,.none
        inc hl
        ld b,h
        ld c,l                  ; BC = how many of them there are, all looked at once
        ld de,(FFROM)
.l:     call K_BUSY             ; (a long look, not a stuck program)
        ld hl,(LEN)
        ld a,(FLEN)
        push bc
        ld c,a
        ld b,0
        or a
        sbc hl,bc
        pop bc
        or a
        sbc hl,de               ; past the last: from the top
        jr nc,.in
        ld de,0
.in:    call matchat
        jr z,.got
        inc de
        dec bc
        ld a,b
        or c
        jr nz,.l
.none:  ld hl,m_notfound
        ld (MSG),hl
        ret
.got:   ld (ANCH),de
        ld hl,(FLEN)
        ld h,0
        add hl,de
        ld (CUR),hl
        ld a,1
        ld (SELON),a
        xor a
        ld (GOALON),a
        ld l,a
        ld h,a
        ld (MSG),hl
        jp visible
; DE = a place: Z = FPAT is there. Keeps BC, DE.
matchat:push bc
        push de
        ld hl,BUF
        add hl,de
        ex de,hl
        ld hl,FPAT
        ld a,(FLEN)
        ld b,a
.m:     ld a,(de)
        call fold
        ld c,a
        ld a,(hl)
        call fold
        cp c
        jr nz,.x
        inc de
        inc hl
        djnz .m
.x:     pop de
        pop bc
        ret
; A = a character: its capital, unless case is to be matched
fold:   cp "a"
        ret c
        cp "z"+1
        ret nc
        push hl
        ld hl,FCASE
        bit 0,(hl)
        pop hl
        ret nz
        sub 32
        ret
findbox:    dw 320
            db 1 : dw s_findw
            db 2,1,0 : dw s_bcancel, s_bfind
            db 1
            db 0
FCASE:      db 0 : dw s_mcase
            db 31 : dw FPAT
FPAT:       ds 32
FLEN:       db 0
FFROM:      dw 0
KEPT:       ds 33
s_findw:    db "Find:",0
s_bfind:    db "Find next",0
s_mcase:    db "Match case",0

; ---- words ----------------------------------------------------------------------------------------------------------
count:  ld hl,BUF
        ld bc,(LEN)
        ld de,0                 ; DE = words
        ld a,b
        or c
        jr z,.done
.out:   ld a,(hl)               ; between words
        inc hl
        dec bc
        cp 33
        jr c,.o2
        inc de
        jr .in2
.o2:    ld a,b
        or c
        jr nz,.out
        jr .done
.in:    ld a,(hl)
        inc hl
        dec bc
        cp 33
        jr c,.o2
.in2:   ld a,b
        or c
        jr nz,.in
.done:  ld (WORDS),de
        ret

; ---- the file -------------------------------------------------------------------------------------------------------
setdirty:
        ld a,(DIRTY)
        or a
        ret nz
        inc a
        ld (DIRTY),a
; the title from the name and whether it is changed
retitle:ld hl,NAME
        ld a,(hl)
        or a
        jr nz,.n
        ld hl,s_untitled
.n:     ld de,TITLE
        call ui_cat
        ld a,(DIRTY)
        or a
        jr z,.t
        ld hl,s_star
        call ui_cat
.t:     ld a,(DIRTY)            ; changed: ask before the window closes
        call K_ASKCLOSE
        ld ix,(WINP)
        ld hl,TITLE
        jp K_TITLE

; an empty, unnamed text
newdoc: ld hl,0
        ld (LEN),hl
        xor a
        ld (NAME),a
        ld (EOL),a
fresh:  ld hl,0
        ld (CUR),hl
        ld (TOP),hl
        ld (MSG),hl
        ld (WORDS),hl
        xor a
        ld (SELON),a
        ld (DIRTY),a
        ld (UKIND),a
        ld (GOALON),a
        ld (DRAGON),a
        inc a
        ld (WDIRTY),a
        call layout0
        call retitle
        jp repaint

; ---- a document from another program (docs/PROGRAMS.md, "Files and documents") ----------------------------------------
; Taken at once, its name in capitals as the file box gives them. A newer one replaces one still waiting for the idle
; turn. None arrives while a box is up (the kernel holds K_RUNDOC): the test of PEND 4 is only a safeguard.
takedoc:ld hl,DOCN
        call K_DOCGET
        ret c
        ld hl,DOCN
.u:     ld a,(hl)
        or a
        jr z,.got
        cp "a"
        jr c,.n
        cp "z"+1
        jr nc,.n
        sub 32
        ld (hl),a
.n:     inc hl
        jr .u
.got:   ld a,(MODE)
        or a
        jr z,.wait
        ld a,(PEND)
        cp 4
        ret z
.wait:  ld a,1
        ld (DOCW),a
        ret
; idle, and a document waits: as Open
godoc:  xor a
        ld (DOCW),a
        ld (DRAGON),a
        ld a,(DIRTY)
        or a
        jr z,loaddoc
        ld a,4
        call ask
        ld a,(MODE)
        or a
        jp nz,flags
        inc a                   ; no box could be had: again next turn
        ld (DOCW),a
        jp flags
; DOCN loaded, as a name chosen in the file box
loaddoc:ld hl,DOCN
        ld de,FD_NAME
        ld bc,13
        ldir
        ld a,1
        ld (DOCL),a
        call load
        xor a
        ld (DOCL),a
        jp fbdone.said
; BUF holds BC bytes of a document: Z = it is a Write file or a picture, which a Save here would spoil
foreign:ld a,(DOCL)
        dec a
        ret nz
        ld a,b
        or a
        jr nz,.long
        ld a,c
        cp 4
        jr c,.no
.long:  ld hl,(BUF)
        ld de,"W"+256*"R"
        sbc hl,de               ; (carry clear: cp)
        jr z,.wri
        ld hl,(BUF)
        ld de,"P"+256*"N"
        or a
        sbc hl,de
        ret nz
        ld a,(BUF+2)
        cp "T"
        ret nz
        ld a,(BUF+3)
        cp "1"
        ret
.wri:   ld a,(BUF+2)
        cp "I"
        ret nz
        ld a,(BUF+3)
        cp "1"
        ret z
        cp "2"
        ret
.no:    or 1
        ret

; NAME = HL
setname:ld de,NAME
        ld bc,13
        ldir
        ret

; FD_NAME read; a failure says why and leaves the text
load:   ld hl,FD_NAME
        call fd_find
        dec a
        ld hl,m_nocard
        jp z,.no
        dec a
        ld hl,m_notfound
        jp z,.no
        ld a,(FD_SIZE+2)
        ld hl,FD_SIZE+3
        or (hl)
        ld hl,m_big
        jp nz,.no
        ld hl,ROOM
        ld de,(FD_SIZE)
        or a
        sbc hl,de
        ld hl,m_big
        jp c,.no
        ld hl,FD_NAME           ; reading uses BUF: the text is put by first, over FD_RAM too
        ld de,LNAME
        ld bc,13
        ldir
        ld hl,BUF
        ld de,STASH
        call movetext
        xor a
        ld (UKIND),a            ; (UNDO is under it)
        ld hl,LNAME
        ld de,BUF
        ld bc,ROOM
        call K_LOAD
        jr c,.bad
        call foreign
        ld hl,m_nottext
        jr z,.back
        ld hl,BUF
        call K_ENDINGS
        ld d,a
        ld hl,MAX
        or a
        sbc hl,bc
        jr c,.toobig
        ld a,d
        ld (EOL),a
        ld (LEN),bc
        ld ix,(WINP)
        ld (UI_WIN),ix
        ld hl,LNAME
        call setname
        call fresh
        ld a,(LCUT)
        or a
        ld hl,m_opened
        jp z,.no
        ld hl,m_lines
        jp .no
.toobig:ld hl,m_big
        jr .back
.bad:   ld hl,m_read
.back:  push hl                 ; the text as it was
        ld hl,STASH
        ld de,BUF
        call movetext
        ld ix,(WINP)
        ld (UI_WIN),ix
        call layout0
        pop hl
.no:    ld (MSG),hl
        ret
; LEN characters from HL to DE
movetext:
        ld bc,(LEN)
        ld a,b
        or c
        ret z
        ldir
        ret

; the text to NAME. Z = saved
save:   ld hl,NAME
        call fd_find
        cp 1
        ld hl,m_nocard
        jr z,.say
        ld bc,(LEN)
        ld a,(EOL)
        cp 1
        jr z,.write
        or a
        jr nz,.crlf
.aslf:  ld d,CR                 ; LF: in place, and back after
        ld e,LF
        call swap
        ld bc,(LEN)
        call .write
        push af
        ld d,LF
        ld e,CR
        call swap
        pop af
        ret
.crlf:  call crs                ; DE = the returns: room for as many LF?
        ld hl,(LEN)
        add hl,de
        ld (CNT),hl
        ld bc,ROOM+1
        or a
        sbc hl,bc
        jr c,.fits
        call .aslf              ; CR LF does not fit: LF, and say so
        ret nz
        ld hl,m_lfsave
        ld (MSG),hl
        xor a
        ret
.fits:  call spread
        ld bc,(CNT)
        call .write
        push af
        ld hl,BUF
        ld bc,(CNT)
        call K_ENDINGS
        pop af
        ret
.write: ld hl,NAME
        ld de,BUF
        call K_SAVE
        ld hl,m_nosave
        jr c,.say
        xor a
        ld (DIRTY),a
        call retitle
        ld hl,m_saved
        ld (MSG),hl
        xor a
        ret
.say:   ld (MSG),hl
        or 1
        ret
; every D becomes E
swap:   ld hl,BUF
        ld bc,(LEN)
.l:     ld a,b
        or c
        ret z
        ld a,(hl)
        cp d
        jr nz,.n
        ld (hl),e
.n:     inc hl
        dec bc
        jr .l
; DE = how many returns
crs:    ld hl,BUF
        ld bc,(LEN)
        ld de,0
.l:     ld a,b
        or c
        ret z
        ld a,(hl)
        cp CR
        jr nz,.n
        inc de
.n:     inc hl
        dec bc
        jr .l
; an LF after every return, from the end back (CNT = the new length)
spread: ld hl,(CNT)
        ld de,BUF-1
        add hl,de
        ex de,hl                ; DE = the last place to fill
        ld hl,(LEN)
        ld bc,BUF-1
        add hl,bc
        ld bc,(LEN)
.l:     ld a,b
        or c
        ret z
        ld a,(hl)
        cp CR
        jr nz,.p
        ld a,LF
        ld (de),a
        dec de
        ld a,CR
.p:     ld (de),a
        dec de
        dec hl
        dec bc
        jr .l

; ---- what the menus and keys ask for --------------------------------------------------------------------------------
do_new: ld a,(DIRTY)
        or a
        jp z,newdoc
        ld a,1
        jr ask
do_open:ld a,(DIRTY)
        or a
        jr z,openlist
        ld a,2
ask:    ld (PEND),a
        ld a,2
        ld (MODE),a
        xor a
        ld (DRAGON),a
        ld de,QBUF              ; "Save the changes to NAME?"
        ld hl,s_ask
        call ui_cat
        ld hl,NAME
        ld a,(hl)
        or a
        jr nz,.n
        ld hl,s_untitled
.n:     call ui_cat
        ld hl,s_q
        call ui_cat
        ld hl,askbox
        call K_DIALOG
        ret nc
; a box could not be had (another is up): nothing is asked, nothing done
refused:xor a
        ld (MODE),a
        ld (PEND),a
        ret
openlist:
        ld a,1
        ld (MODE),a
        xor a
        ld (PEND),a
        ld (DRAGON),a
        ld hl,s_ext
        ld de,NAME
        ld bc,0
        call K_FILEBOX
        jr c,refused
        ret
do_save:ld a,(NAME)
        or a
        jr z,do_saveas
        call save
        call update
        jp alert
do_saveas:
        ld a,1
        ld (MODE),a
        dec a
        ld (DRAGON),a
        ld de,NAME
        ld a,(de)
        or a
        jr nz,.n
        ld de,s_newname         ; only a suggestion: a file of that name is asked about
.n:     ld a,1
        ld hl,s_ext
        ld bc,NAME
        call K_FILEBOX
        jr c,refused
        ret

; what failed is also said in a box: MSG, if it is one of the failures
alert:  ld a,(MODE)
        or a
        ret nz
        ld hl,(MSG)
        ld de,m_fail
        or a
        sbc hl,de
        ret c
        add hl,de
        ld de,m_fail_end
        or a
        sbc hl,de
        ret nc
        add hl,de
        ld (al_line),hl
        ld a,3
        ld (MODE),a
        ld hl,alertbox
        call K_DIALOG
        jr c,refused
        ret

; the question's buttons: 0 Don't save, 1 Cancel, 2 Save
askdone:inc a
        cp 3
        jr c,answer
        xor a
; A = the answer: 0 Save, 1 Don't, 2 Cancel
answer: cp 1
        jr z,.go
        jr nc,.cancel
        xor a
        ld (MODE),a
        ld a,(NAME)
        or a
        jr z,.as
        call save
        jr nz,.fail
.go:    xor a
        ld (MODE),a
        ld a,(PEND)
        ld b,a
        xor a
        ld (PEND),a
        ld a,b
        dec a
        jp z,newdoc
        dec a
        jp z,openlist
        dec a
        jp nz,loaddoc           ; 4: the document
        jp shut
.as:    ld a,(PEND)             ; no name yet: Save As first, then on
        push af
        call do_saveas
        pop bc
        ld a,(MODE)             ; no file box was to be had: nothing is to follow
        or a
        ret z
        ld a,b
        ld (PEND),a
        ret
.fail:  call .cancel
        jp alert
.cancel:xor a
        ld (PEND),a
        ld (MODE),a
        jp repaint

; the window closed, whatever is in it
shut:   xor a
        ld (MODE),a
        call K_ASKCLOSE
        jp K_CLOSE
; the close box or Close window, with changes: ask
closing:ld a,(DIRTY)
        or a
        jr z,shut
        ld a,3
        jp ask

; all of the window again, and what it shows remembered
repaint:ld hl,$FFFF             ; the next look paints the status line and the bar again, whatever they were
        ld (STSIG+8),hl
        ld (SBSIG),hl
        ld a,(MODE)
        or a
        jr nz,.all
        call visible_keep
        call allsigs
.all:   ld ix,(WINP)
        ld c,(ix+WIN_H)
        dec c
        ld b,12
        jp ui_band
visible_keep:                   ; TOP inside the text
        ld hl,(NL)
        dec hl
        ld de,(TOP)
        or a
        sbc hl,de
        ret nc
        ld hl,0
        ld (TOP),hl
        jp visible

; ---- the menus ------------------------------------------------------------------------------------------------------
; greyed where there is nothing to do
flags:  ld a,(MODE)
        or a
        jr z,.edit
        ld a,1
        ld (f_new),a
        ld (f_open),a
        ld (f_save),a
        ld (f_as),a
        ld (f_undo),a
        ld (f_cut),a
        ld (f_copy),a
        ld (f_paste),a
        ld (f_all),a
        ld (f_find),a
        ld (f_next),a
        ret
.edit:  ld (f_new),a
        ld (f_open),a
        ld (f_save),a
        ld (f_as),a
        ld (f_all),a
        ld (f_find),a
        ld (f_next),a
        ld a,(UKIND)
        or a
        ld a,0
        jr nz,.u
        inc a
.u:     ld (f_undo),a
        call range
        ld a,0
        jr nz,.s
        inc a
.s:     ld (f_cut),a
        ld (f_copy),a
        ld hl,CLIPT
        ld bc,1
        call K_CLIPGET
        ld a,b
        or c
        ld a,0
        jr nz,.p
        inc a
.p:     ld (f_paste),a
        ret

menus:  db 2
        db 4,"File"
        db 4
        db 1,0 : db e1-s1
s1:     db "New   (Ctrl N)"
e1:
f_new   equ s1-2
        db 2,0 : db e2-s2
s2:     db "Open...   (Ctrl O)"
e2:
f_open  equ s2-2
        db 3,0 : db e3-s3
s3:     db "Save   (Ctrl S)"
e3:
f_save  equ s3-2
        db 4,0 : db e4-s4
s4:     db "Save As..."
e4:
f_as    equ s4-2
        db 4,"Edit"
        db 10
        db 5,0 : db e5-s5
s5:     db "Undo   (Ctrl Z)"
e5:
f_undo  equ s5-2
        db 0,0,0
        db 6,0 : db e6-s6
s6:     db "Cut   (Ctrl X)"
e6:
f_cut   equ s6-2
        db 7,0 : db e7-s7
s7:     db "Copy   (Ctrl C)"
e7:
f_copy  equ s7-2
        db 8,0 : db e8-s8
s8:     db "Paste   (Ctrl V)"
e8:
f_paste equ s8-2
        db 0,0,0
        db 9,0 : db e9-s9
s9:     db "Select All   (Ctrl A)"
e9:
f_all   equ s9-2
        db 0,0,0
        db 10,0 : db e10-s10
s10:    db "Find...   (Ctrl W)"
e10:
f_find  equ s10-2
        db 11,0 : db e11-s11
s11:    db "Find next   (Ctrl Q)"
e11:
f_next  equ s11-2

; ---- keys -----------------------------------------------------------------------------------------------------------
key:    ld (WINP),ix
        ld (UI_WIN),ix
        ld c,a
        cp KEY_DIALOG
        jp z,dialog
        cp KEY_DOC
        jp z,takedoc
        ld a,(MODE)             ; a box asked for: its answer is all that counts
        or a
        ret nz
        ld a,c
        cp KEY_CLOSE
        jr nz,.open_
        call closing
        jp flags
.open_:
        cp 2
        jp z,click
        ld b,a
        and $7F
        cp 16
        jr c,.nm
        cp 24
        jr nc,.nm
        ld c,a
        ld a,b
        cp 160
        jr nc,.nm2
        call move
        jp done
.nm2:   ld c,b
.nm:    ld a,b
        cp 3
        jr nz,.k
        call K_MENUSEL
        jr .cmd
.k:     cp KEY_CTRL
        jr c,.plain
        cp KEY_CTRL+27
        jr nc,.plain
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
        jr z,.cmd
        ld a,b
        jr .f
.plain: cp 160                  ; Esc: nothing selected
        jr nz,.p1
        xor a
        ld (SELON),a
        jp done
.p1:    cp 176
        jr z,.del
        cp 12
        jr z,.del
        cp "a"+128              ; CAPS SHIFT and a letter: the capital
        jr c,.p2
        cp "z"+129
        ret nc
        sub 128+32
.p2:    cp CR
        jr z,.ins
        cp 32
        ret c
        cp 127
        ret nc
.ins:   call insert
        jr done
.del:   call delete
        jr done
.cmd:   cp 1                    ; a menu's code
        jp z,.new
        cp 2
        jp z,.open
        cp 3
        jp z,.save
        cp 4
        jp z,.as
        cp 5
        jr nz,.c6
        call undo
        jr done
.c6:    cp 6
        jr nz,.c7
        call cut
        jr done
.c7:    cp 7
        jr nz,.c8
        call copy
        jr done
.c8:    cp 8
        jr nz,.c9
        call paste
        jr done
.c9:    cp 10
        jr nz,.c10
        call findbox_
        jp flags
.c10:   cp 11
        jr nz,.c11
        call findnext
        jr done
.c11:   cp 9
        ret nz
        ld hl,0
        ld (ANCH),hl
        ld hl,(LEN)
        ld (CUR),hl
        ld a,1
        ld (SELON),a
        call visible
done:   call update
        jp flags
key.new:call do_new
        jp flags
key.open:
        call do_open
        jp flags
key.save:
        call do_save
        jp flags
key.as: call do_saveas
        jp flags
; right Ctrl + letter: the menu's code
ctrls:  db "n"-96,1, "o"-96,2, "s"-96,3, "z"-96,5, "x"-96,6, "c"-96,7, "v"-96,8, "a"-96,9, "w"-96,10, "q"-96,11, 0

; C = an arrow or a page key, B = it as it came
move:   ld a,b
        cp 128
        jr c,.plain
        ld a,(SELON)
        or a
        jr nz,.go
        ld hl,(CUR)
        ld (ANCH),hl
        inc a
        ld (SELON),a
        jr .go
.plain: push bc
        call range
        pop bc
        ld a,0
        ld (SELON),a
        jr z,.go
        ld a,c                  ; with a selection, left and right go to its ends
        cp KEY_LEFT
        ld hl,(SELA)
        jp z,.set
        cp KEY_RIGHT
        ld hl,(SELB)
        jp z,.set
.go:    push bc
        call findcl
        pop bc
        ld a,c
        cp KEY_LEFT
        jr nz,.n1
        ld hl,(CUR)
        ld a,h
        or l
        jp z,.set
        dec hl
        jp .set
.n1:    cp KEY_RIGHT
        jr nz,.n2
        ld hl,(CUR)
        ld de,(LEN)
        or a
        sbc hl,de
        add hl,de
        jp nc,.set
        inc hl
        jp .set
.n2:    cp KEY_HOME
        jr nz,.n3
        ld hl,(CL)
        call start
        ex de,hl
        jr .set
.n3:    cp KEY_END
        jr nz,.updown
        ld hl,(CL)
        ld bc,32000
        call posat
        ex de,hl
        jr .set
.updown:ld a,(GOALON)
        or a
        jr nz,.g
        push bc
        ld hl,(CUR)
        call xof
        ld (GOALX),hl
        pop bc
.g:     ld de,1
        ld a,c
        cp KEY_PGUP
        jr c,.d
        ld a,(ROWS)
        dec a
        jr nz,.pg
        inc a
.pg:    ld e,a
.d:     ld hl,(CL)
        ld a,c
        cp KEY_UP
        jr z,.up
        cp KEY_PGUP
        jr z,.up
        add hl,de               ; down
        ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        jr c,.to
        ex de,hl
        dec hl
        ld de,(CL)
        or a
        sbc hl,de
        add hl,de
        jr nz,.to
        ld hl,(LEN)             ; on the last line already: its end
        jr .set
.up:    or a
        sbc hl,de
        jr nc,.to
        ld hl,(CL)
        ld a,h
        or l
        jr z,.set0
        ld hl,0
.to:    ld bc,(GOALX)
        call posat
        ld (CUR),de
        ld a,1
        ld (GOALON),a
        jr .moved
.set0:  ld hl,0
.set:   ld (CUR),hl
        xor a
        ld (GOALON),a
.moved: ld hl,0
        ld (MSG),hl
        ld a,(UKIND)            ; a move ends a run of typing
        or a
        jr z,.v
        ld a,3
        ld (UKIND),a
.v:     jp visible

; ---- the pointer ----------------------------------------------------------------------------------------------------
click:  call K_MOUSE            ; HL = x, B = y in the window
        ld a,b
        cp TY
        ret c
        ld c,a
        ld a,(ROWS)
        call rowtop
        cp c
        jr z,.below
        jr nc,.in
.below: ret
.in:    ld ix,(WINP)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        push hl
        ld hl,-13
        add hl,de
        ex de,hl
        pop hl
        or a
        sbc hl,de
        add hl,de
        jr c,.text
        ld a,2                  ; the scroll bar
        ld (DRAGON),a
        ld a,c
        sub TY
        call scrollto
        jp update
.text:  call .pos               ; DE = the position
        push de
        call K_POINTER
        ld c,a
        pop de
        ld a,1
        ld (DRAGON),a
        xor a
        ld (GOALON),a
        ld hl,0
        ld (MSG),hl
        ld a,(UKIND)
        or a
        jr z,.u
        ld a,3
        ld (UKIND),a
.u:     bit 1,c                 ; with CAPS SHIFT: the selection to here
        jr z,.plain
        ld a,(SELON)
        or a
        jr nz,.ext
        ld hl,(CUR)
        ld (ANCH),hl
.ext:   ld (CUR),de
        ld a,1
        ld (SELON),a
        jr .end
.plain: ld a,(CLICKT)           ; a second click in the same place: the word
        cp 40
        jr nc,.one
        ld hl,(CLICKP)
        or a
        sbc hl,de
        jr nz,.one
        call word
        xor a
        ld (DRAGON),a
        ld a,255
        ld (CLICKT),a
        jr .end
.one:   ld (CUR),de
        ld (ANCH),de
        ld (CLICKP),de
        xor a
        ld (CLICKT),a
        inc a
        ld (SELON),a            ; (empty until the pointer moves)
.end:   jp done
; HL = x, C = y in the window (on a row): DE = the position
.pos:   ld de,-TX
        add hl,de
        bit 7,h
        jr z,.x
        ld hl,0
.x:     push hl
        ld a,c
        sub TY
        rrca
        rrca
        rrca
        and 31
        ld e,a
        ld d,0
        ld hl,(TOP)
        add hl,de
        ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        jr c,.l
        ld hl,(NL)
        dec hl
.l:     pop bc
        jp posat
; DE = a position: its word chosen
word:   ld h,d
        ld l,e
.b:     ld a,h
        or l
        jr z,.f
        dec hl
        call letter
        jr nc,.b
        inc hl
.f:     ld (ANCH),hl
.e:     ld hl,(LEN)
        or a
        sbc hl,de
        jr z,.set
        ld h,d
        ld l,e
        call letter
        jr c,.set
        inc de
        jr .e
.set:   ld (CUR),de
        ld a,1
        ld (SELON),a
        ret
; HL = a position: carry = a space or a return
letter: push hl
        ld bc,BUF
        add hl,bc
        ld a,(hl)
        pop hl
        cp 33
        ret

; A = units down the scroll bar: that part of the text
scrollto:
        ld l,a
        ld h,0
        ld a,(ROWS)
        add a,a
        add a,a
        add a,a
        ld c,a
        ld b,0
        ld de,(NL)
        call ui_muldiv          ; the line there
        ld a,(ROWS)
        srl a
        ld e,a
        ld d,0
        or a
        sbc hl,de               ; in the middle of the window
        jr nc,.lo
        ld hl,0
.lo:    ex de,hl
        ld hl,(NL)
        ld a,(ROWS)
        ld c,a
        ld b,0
        or a
        sbc hl,bc               ; the last TOP
        jr nc,.m
        ld hl,0
.m:     call umin
        ld (TOP),hl
        ret

; the button held: the selection, or the bar, follows the pointer
drag:   call K_POINTER          ; HL = x, DE = y
        rra
        jr c,.held
        xor a
        ld (DRAGON),a
        jp flags
.held:  ld a,(DRAGON)
        dec a
        jr z,.text
        ld a,d                  ; the bar
        or a
        ld a,0
        jp m,.sc
        ld a,e
        sub TY
        jr nc,.sc
        xor a
.sc:    call scrollto
        jp update
.text:  bit 7,h
        jr z,.x
        ld hl,0
.x:     ld a,d
        or a
        jp m,.above
        ld a,e
        cp TY
        jr c,.above
        ld c,a
        ld a,(ROWS)
        call rowtop
        cp c
        jr z,.beyond
        jr nc,.here
.beyond:push hl                 ; below the text: on by a line
        ld hl,(TOP)
        ld a,(ROWS)
        ld e,a
        ld d,0
        add hl,de
        ld de,(NL)
        or a
        sbc hl,de
        jr nc,.b1
        ld hl,(TOP)
        inc hl
        ld (TOP),hl
.b1:    pop hl
        ld a,(ROWS)
        dec a
        call rowtop
        ld c,a
        jr .here
.above: push hl
        ld hl,(TOP)
        ld a,h
        or l
        jr z,.a1
        dec hl
        ld (TOP),hl
.a1:    pop hl
        ld c,TY
.here:  call click.pos
        ld hl,(CUR)
        or a
        sbc hl,de
        jr z,.same
        ld (CUR),de
        ld a,1
        ld (SELON),a
        ld a,255
        ld (CLICKT),a
.same:  jp update

; ---- the boxes' answers --------------------------------------------------------------------------------------------
dialog: call K_DLGSEL
        ld c,a
        ld a,(MODE)
        cp 1
        jr z,fbdone
        cp 4
        jp z,found_
        cp 2
        ld a,c
        jr nz,.said
        call askdone
        jp flags
.said:  xor a                   ; a failure's OK
        ld (MODE),a
        call repaint
        jp flags

; C = the file box's: 1 a name, 2 cancelled
fbdone: xor a
        ld (MODE),a
        ld a,c
        dec a
        jr nz,.cancel
        ld a,(FD_MODE)
        or a
        jr nz,.save
        call load
        jr .said
.save:  ld hl,NAME              ; keep the old name if it does not work
        ld de,STBUF
        ld bc,13
        ldir
        ld hl,FD_NAME
        call setname
        call save
        jr nz,.failed
        ld a,(PEND)
        ld b,a
        xor a
        ld (PEND),a
        ld a,b
        or a
        jr z,.back
        dec a
        jr z,.new_
        dec a
        jr z,.open
        dec a
        jp nz,loaddoc
        call shut
        jp flags
.new_:  call newdoc
        jr .back
.open:  call openlist
        jp flags
.failed:ld hl,STBUF
        call setname
        call retitle
        xor a
        ld (PEND),a
.said:  call repaint
        call alert
        jp flags
.cancel:xor a
        ld (PEND),a
.back:  call repaint
        jp flags

; ---- every turn -----------------------------------------------------------------------------------------------------
tick:   ld (WINP),ix
        ld (UI_WIN),ix
        ld l,(ix+WIN_W)         ; a change of size: wrap again
        ld h,(ix+WIN_W+1)
        ld de,(LASTW)
        or a
        sbc hl,de
        jr nz,.size
        ld a,(LASTH)
        cp (ix+WIN_H)
        jr z,.same
.size:  call measure
        call layout0
        ld a,(MODE)
        or a
        call z,visible
        call repaint
.same:  ld a,(CLICKT)
        inc a
        jr z,.ct
        ld (CLICKT),a
.ct:
        ld a,(MODE)
        or a
        jp nz,flags
        ld a,(DOCW)
        or a
        jp nz,godoc
        ld a,(DRAGON)
        or a
        call nz,drag
        ld a,(WDIRTY)
        or a
        jr z,.f
        xor a
        ld (WDIRTY),a
        call count
        call status
.f:     jp flags

; Carry = only the scroll bar's own columns are being painted, within its height: no row need be drawn (the bar lies over
; whatever a row would put there)
baronly:ld ix,(WINP)
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        add hl,de
        ld de,-10
        add hl,de
        ex de,hl                ; DE = the bar's left
        ld hl,(PCL)
        or a
        sbc hl,de
        jr c,.no
        ld hl,6
        add hl,de
        ld de,(PCR)
        or a
        sbc hl,de
        jr c,.no
        ld a,(PY0)
        cp TY
        jr c,.no
        ld a,(ROWS)
        call rowtop
        ld hl,PY1
        cp (hl)
        jr c,.no
        scf
        ret
.no:    or a
        ret
PCL:    dw 0                    ; the screen's x being painted
PCR:    dw 0

; ---- drawing --------------------------------------------------------------------------------------------------------
draw:   ld (WINP),ix
        ld (UI_WIN),ix
        call K_PAINTING         ; B to C of the screen: rows wholly outside are not looked at
        ld (PCL),hl
        ld (PCR),de
        ld ix,(WINP)
        ld a,b
        sub (ix+WIN_Y)
        jr nc,.p0
        xor a
.p0:    ld (PY0),a
        ld a,c
        sub (ix+WIN_Y)
        jr nc,.p1
        xor a
.p1:    ld (PY1),a
        call baronly
        jp c,.bar
        xor a
        ld (RI),a
.r:     ld a,(RI)
        ld l,a
        ld h,0
        ld de,(TOP)
        add hl,de
        ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        jr nc,.bar
        ld (RLINE),hl
        ld a,(RI)
        call rowtop
        ld b,a
        ld a,(PY1)
        cp b
        jr c,.bar               ; below what is painted: so are the rest
        jr z,.bar
        ld a,b
        add a,8
        ld hl,PY0
        cp (hl)
        jr c,.skip
        jr z,.skip
        call drawrow
.skip:  ld a,(RI)
        inc a
        ld (RI),a
        ld hl,ROWS
        cp (hl)
        jr c,.r
.bar:   ld hl,(NL)
        ld (UI_TOTAL),hl
        ld hl,(TOP)
        ld (UI_FIRST),hl
        ld a,(ROWS)
        ld l,a
        ld h,0
        ld (UI_SHOWN),hl
        ld ix,(WINP)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-10
        add hl,de
        ld a,(ROWS)
        add a,a
        add a,a
        add a,a
        ld b,a
        ld c,TY
        call ui_bar
        ; the status line
        ld ix,(WINP)
        ld a,(ix+WIN_H)
        sub STH
        ld c,a
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        dec hl
        dec hl
        ex de,hl
        ld hl,1
        ld b,1
        ld a,14
        call ui_fill
        xor a
        call G_SETPAIR
        call words_line
        ld ix,(WINP)
        ld a,(ix+WIN_H)
        sub STH-2
        ld c,a
        ld hl,TX
        ld de,STBUF
        call ui_text
        ld (CNT),hl             ; where the counts end
        ld hl,(MSG)
        ld a,h
        or l
        ret z
        ld (GA+4),hl            ; at the right, short of the grow box
        ld b,0
.ml:    ld a,(hl)
        or a
        jr z,.mw
        inc hl
        inc b
        jr .ml
.mw:    ld a,b
        ld (GA+6),a
        call G_TEXTW
        ex de,hl
        ld ix,(WINP)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld bc,-18
        add hl,bc
        or a
        sbc hl,de
        ret c
        push hl                 ; a narrow window: the message goes over the counts
        ld de,(CNT)
        or a
        sbc hl,de
        pop hl
        jr nc,.say
        push hl
        ld de,-6
        add hl,de
        push hl
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-13
        add hl,de
        pop de
        or a
        sbc hl,de
        ex de,hl                ; HL = from, DE = the width
        ld a,(ix+WIN_H)
        sub STH-2
        ld c,a
        ld b,8
        ld a,15
        call ui_fill
        xor a
        call G_SETPAIR
        pop hl
.say:   ld ix,(WINP)
        ld a,(ix+WIN_H)
        sub STH-2
        ld c,a
        ld de,(MSG)
        jp ui_text

; STBUF = "Ln 1, Col 1    0 words, 0 characters"
words_line:
        ld de,STBUF
        ld hl,s_ln
        call ui_cat
        ld hl,(CL)
        inc hl
        call ui_dec
        ld hl,s_col
        call ui_cat
        push de
        ld hl,(CL)
        call start
        pop bc
        ld hl,(CUR)
        or a
        sbc hl,de
        inc hl
        ld d,b
        ld e,c
        call ui_dec
        ld hl,s_gap
        call ui_cat
        ld hl,(WORDS)
        call ui_dec
        ld hl,s_words
        call ui_cat
        ld hl,(LEN)
        call ui_dec
        ld hl,s_chars
        jp ui_cat

; row RI, line RLINE
drawrow:ld hl,(RLINE)
        call extent
        ld (RST),de
        ld a,b                  ; (spaces hang: a line can be longer than a call can draw)
        or a
        jr z,.short
        ld bc,255
.short: ld (RLN),bc
        ld ix,(WINP)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        ld hl,TX
        add hl,de
        ld (RX),hl
        ld a,(RI)
        call rowtop
        add a,(ix+WIN_Y)
        ld l,a
        ld h,0
        ld (RY),hl
        call range
        ld hl,(SELA)
        call .clip
        ld (RA),hl
        ld hl,(SELB)
        call .clip
        ld (RB),hl
        ld de,0                 ; before the selection
        ld hl,(RA)
        xor a
        call .run
        ld de,(RA)
        ld hl,(RB)
        ld a,2
        call .run
        ld de,(RB)
        ld hl,(RLN)
        xor a
        call .run
        ld hl,(RST)             ; a return inside the selection shows
        ld de,(RLN)
        add hl,de               ; HL = the line's last place
        ld de,(SELA)
        or a
        sbc hl,de
        add hl,de
        jr c,.caret
        ld de,(SELB)
        or a
        sbc hl,de
        jr nc,.caret
        add hl,de
        ld de,BUF
        add hl,de
        ld a,(hl)
        cp CR
        jr nz,.caret
        ld a,6
        call G_SETCOL
        ld hl,(RX)
        ld (GA),hl
        ld hl,(RY)
        ld (GA+2),hl
        ld hl,6
        ld (GA+4),hl
        ld hl,8
        ld (GA+6),hl
        call G_FILL
.caret: ld hl,(RLINE)
        ld de,(CL)
        or a
        sbc hl,de
        ret nz
        xor a
        call G_SETCOL
        ld hl,(CUR)
        call xof
        ld de,TX
        add hl,de
        ld ix,(WINP)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ld (GA),hl
        ld hl,(RY)
        ld (GA+2),hl
        ld hl,1
        ld (GA+4),hl
        ld hl,8
        ld (GA+6),hl
        jp G_FILL
; HL = a position: HL = it from the line's first, 0 to its length
.clip:  ld de,(RST)
        or a
        sbc hl,de
        jr nc,.lo
        ld hl,0
.lo:    ld de,(RLN)
        jp umin
; the characters DE to HL of the line, in pair A
.run:   or a
        sbc hl,de
        ret z
        ret c
        ld h,a                  ; (the length is in L: under 256)
        push hl
        push de
        call G_SETPAIR
        pop de
        ld hl,(RST)
        add hl,de
        ld de,BUF
        add hl,de
        ld (GA+4),hl
        pop hl
        ld a,l
        ld (GA+6),a
        ld hl,(RX)
        ld (GA),hl
        ld hl,(RY)
        ld (GA+2),hl
        call G_TEXT
        ld (RX),hl
        ret

s_untitled: db "Untitled",0
s_star:     db " *",0
s_ext:      db "TXT",0
s_newname:  db "NOTE.TXT",0
s_ln:       db "Ln ",0
s_col:      db ", Col ",0
s_gap:      db "    ",0
s_words:    db " words  ",0
s_chars:    db " chars",0
s_ask:      db "Save the changes to ",0
s_q:        db "?",0
s_bsave:    db "Save",0
s_bdont:    db "Don't save",0
s_bcancel:  db "Cancel",0
s_bok:      db "OK",0
s_lost:     db "Changes not saved are lost.",0
; the boxes (docs/PROGRAMS.md)
askbox:     dw 360
            db 2+128 : dw QBUF, s_lost
            db 3,2,1 : dw s_bdont, s_bcancel, s_bsave
            db 0, 0
alertbox:   dw 320
            db 1+128
al_line:    dw 0
            db 1,0,0 : dw s_bok
            db 0, 0
m_saved:    db "Saved",0
m_opened:   db "Opened",0
m_copied:   db "Copied",0
m_part:     db "Copied the first 4096",0
m_nocut:    db "Cut takes 4096 at most",0
m_full:     db "The text is full",0
m_fail:                             ; (these are also said in a box)
m_nocard:   db "No card",0
m_notfound: db "Not found",0
m_big:      db "Too big to open (7600)",0
m_nottext:  db "Not a text file",0
m_read:     db "Cannot read the card",0
m_nosave:   db "Not saved: card full or locked",0
m_fail_end:
m_lfsave:   db "Saved with LF: CR LF too big",0
m_noundo:   db "Too long to Undo",0
m_lines:    db "Only 1024 lines shown",0

        ASSERT $ <= BUF
; What runs once lies where the text will be. (Not at BUF itself: the first layout writes the end's mark there.)
        ds BUF+1-$,0
init:   ld (WINP),ix
        ld (UI_WIN),ix
        call takedoc            ; opened with a document: loaded at the first tick (this code lies in BUF)
        ld a,2
        call K_GRAB
        ld a," "                ; the widths, once
.w:     ld (ONE),a
        push af
        ld hl,ONE
        ld (GA+4),hl
        ld a,1
        ld (GA+6),a
        call G_TEXTW
        pop af
        push af
        ld e,a
        ld d,0
        ld a,l
        ld hl,WIDTH
        add hl,de
        ld (hl),a
        pop af
        inc a
        cp 127
        jr c,.w
        ld hl,WIDTH             ; what is no character draws as a space
        ld b,32
        ld a,(WIDTH+32)
.lo:    ld (hl),a
        inc hl
        djnz .lo
        ld hl,WIDTH+127
        ld b,129
.hi:    ld (hl),a
        inc hl
        djnz .hi
        ld hl,$FFFF
        ld (R_POS),hl
        ld a,255
        ld (CLICKT),a
        call measure
        call layout0
        call allsigs
        call flags
        ld ix,(WINP)
        ld hl,menus
        jp K_MENU
        ASSERT $ <= $C000
        ds $C000-$,0
        SAVEBIN OUT,$8000,$4000
