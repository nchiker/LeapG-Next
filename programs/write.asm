; Write, a program for the desktop (docs/API7.md, "Write"): a word processor. api.inc only; API 9.
; - Four sizes, bold, italic, underline by character; left, centred, right by paragraph. Words wrap at the window's width.
; - Menus File, Edit, Style, Size, ticks showing where the caret (or the selection) stands; a toolbar with the same.
; - With right Ctrl: N new, O open, S save, P print, Z undo, X cut, C copy, V paste, A select all, B bold, I italic,
;   U underline, L left, E centred, R right, G bigger, K smaller. Selecting, arrows and pages as in Notepad.
; - Any byte of a .TXT is kept; what is no character shows as a space.
; - A character is a byte of TEXT and a byte of ATTR: the font byte of G_FTEXT (size 0-3, F_BOLD, F_ULINE, F_ITALIC),
;   and, on a return (and the end's place, ATTR+LEN), the paragraph's alignment in bits 5-6.
; - Files NAME.WRI: "WRI1", page (0 Letter, 1 A4), 0, dw length, the text (returns 13), its length + 1 attributes.
;   A file that begins "WRI1" opens as one, whatever its name; any other opens as plain text. Only NAME.WRI is saved
;   in Write's form; any other name is saved as text (with styles, Save offers NAME.WRI).
; - Print writes NAME.PS: PostScript in Helvetica that lays the paragraphs out itself on Letter or A4.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"

MAX     equ 4000                ; characters
ROOM    equ 4096                ; a .TXT with its line ends
HDR     equ $AFF8               ; where a .WRI is read: its 8 bytes, then the text at TEXT
TEXT    equ $B000
ATTR    equ $C000               ; = TEXT + $1000: an attribute's high byte is the text's + 16
TX      equ 12                  ; the text's left, in the window
TY      equ 25                  ; and top
TBY     equ 12                  ; the toolbar's top
STH     equ 11                  ; the status line's height at the bottom
MAXL    equ 512                 ; lines
MAXR    equ 24                  ; rows on the screen
SIGLEN  equ 14
DEFATT  equ 1                   ; size 1, nothing else
STYMASK equ $1F
ALMASK  equ $60
CR      equ 13
LF      equ 10
NCMD    equ 24

LINES   equ FD_RAM              ; MAXL words over the file list's entries (laid out again when the list has gone)
        ; a line: bits 0-11 where it starts, 12-13 its size, 14-15 its alignment
V       equ $D000
LEN     equ V+0
CUR     equ V+2
ANCH    equ V+4
SELON   equ V+6
TOP     equ V+8
NL      equ V+10
CL      equ V+12
WINP    equ V+14
MAXW    equ V+16
AREAH   equ V+18                ; units of the text's room
DIRTY   equ V+19
MODE    equ V+20                ; 0 editing, 1 the file box, 2 asking about changes, 3 "Replace?", 4 Print, 5 a failure
PEND    equ V+21                ; after that: 1 New, 2 Open, 3 close
EOL     equ V+22                ; a .TXT's line ends: 0 LF, 1 CR, 2 CR LF
MSG     equ V+23                ; word
UKIND   equ V+25                ; 0 nothing, 1 typing, 2 deleting, 3 other, 4 attributes alone
UPOS    equ V+26
UINS    equ V+28
UDEL    equ V+30
GOALX   equ V+32
GOALON  equ V+34
DRAGON  equ V+35
CLICKT  equ V+36
CLICKP  equ V+37
WORDS   equ V+39
WDIRTY  equ V+41
LASTW   equ V+42
LASTH   equ V+44
CURSTY  equ V+45                ; the style the next character typed gets
PAGE    equ V+46                ; 0 Letter, 1 A4
EFF     equ V+47                ; the style shown: the caret's, or the selection's; bits 5-6 the paragraph's alignment
EFFMIX  equ V+48                ; 1 = the selection has sizes mixed
SELA    equ V+50
SELB    equ V+52
E_POS   equ V+54
E_DEL   equ V+56
E_INS   equ V+58
E_SRC   equ V+60
E_SRCA  equ V+62
E_KIND  equ V+64
E_FROM  equ V+66                ; the line to lay out again from
NR      equ V+68                ; rows on the screen
RI      equ V+69
RLINE   equ V+70
RST     equ V+72
RLN     equ V+74                ; its characters (no return)
RAA     equ V+76                ; the selection within it
RBB     equ V+78
RY      equ V+80                ; its top, units in the window
RH      equ V+81
RX      equ V+82                ; word: x from the text's left
RK      equ V+84                ; how far the runs are drawn
RN      equ V+86
RF      equ V+87
RSEL    equ V+88
CNT     equ V+90
H1      equ V+92
H2      equ V+94
NEW     equ V+96                ; 14: a row's signature
ONE     equ V+110               ; 2: a character and its attribute
PALIGN  equ V+112
LSTART  equ V+114
LSIZE   equ V+116
SPACEP  equ V+117
SPSIZE  equ V+119
TBSIG   equ V+120               ; 2
STSIG   equ V+122               ; 8
SBSIG   equ V+130               ; 6
FIRSTY  equ V+136
LASTY   equ V+137
OPTR    equ V+138               ; word: bytes waiting in PSB
OERR    equ V+140
CSIGN   equ V+141               ; the clipboard as Write put it: its length and hash, and the styles that go with it
CSIGH   equ V+143               ; 4
CSTY    equ V+147               ; 1 = CRLE has them
BLINE   equ V+148
NAME    equ V+150               ; 13
TITLE   equ V+164               ; 32
PSNAME  equ V+196               ; 13
PSCOL   equ V+210
HEAD    equ V+212               ; 8
SIZEB   equ V+220               ; word: the size of a file
TMP     equ V+222
PY0     equ V+250               ; the window's units being painted
PY1     equ V+251
WWAIT   equ V+252               ; turns until the words are counted
LOSTU   equ V+254               ; an Undo had to be given up: say so
SEOL    equ V+255               ; the line ends of the file being written
STMSG   equ V+226               ; 30
PBLOCK  equ $D250               ; K_PRINT's: name, text, attributes, length, paper
        ASSERT STMSG+24 <= $D100
SIGS    equ $D100               ; MAXR x SIGLEN
STBUF   equ $D260               ; 96
CRLE    equ $D2C0               ; CRMAX x (count, attribute)
CRMAX   equ 96
PSB     equ $D380               ; 128
PSBN    equ 128
QBUF    equ LINES+1024          ; 64: a box's line (the file box, which lists over it, is never up with another)
FONTW   equ $D400               ; 4 x 256: by size, a letter's advance at c (bold at c + 128)
        ASSERT SIGS+MAXR*SIGLEN <= PBLOCK && PBLOCK+9 <= STBUF && CRLE+CRMAX*2 <= PSB && PSB+PSBN <= FONTW

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LG", API_VER
        dw 32 : db 10, 170 : dw 448
        db title_-title
title:  db "Untitled"
title_:

        INCLUDE "filedlg.inc"

init:   ld (WINP),ix
        ld (UI_WIN),ix
        ld a,2
        call K_GRAB
        call widthsinit
        ld a,DEFATT
        ld (ATTR),a
        ld (CURSTY),a
        ld a,255
        ld (CLICKT),a
        call measure
        call layout0
        call effect
        call allsigs
        call flags
        ld ix,(WINP)
        ld hl,menus
        jp K_MENU

; FONTW: every face's advances, asked of the kernel
widthsinit:
        ld a,0                  ; A = face: size*2 + bold
.f:     ld (TMP),a
        ld c," "
.c:     ld a,c
        ld (ONE),a
        push bc
        ld hl,ONE
        ld (GA+4),hl
        ld a,1
        ld (GA+6),a
        ld a,(TMP)
        ld b,a                  ; the font byte: size | bold
        rra
        and 3
        bit 0,b
        jr z,.r
        or F_BOLD
.r:     call G_FTEXTW
        pop bc
        ld a,(TMP)
        ld b,a
        rra
        and 3
        add a,FONTW/256
        ld d,a
        ld a,c
        bit 0,b
        jr z,.e
        or $80
.e:     ld e,a
        ld a,l
        ld (de),a
        inc c
        ld a,c
        cp 127
        jr c,.c
        ld a,(TMP)
        inc a
        cp 8
        jr c,.f
        ret

; DE = a place in TEXT: A = its advance. Keeps BC, DE, HL.
charw:  push hl
        push bc
        ld a,d
        add a,16
        ld h,a
        ld l,e
        ld c,(hl)
        ld a,c
        and 3
        add a,FONTW/256
        ld h,a
        ld a,(de)               ; what is no character is as wide as a space
        cp 127
        jr nc,.sp
        cp 32
        jr nc,.ch
.sp:    ld a," "
.ch:    bit 2,c
        jr z,.r
        or $80
.r:     ld l,a
        ld a,(hl)
        pop bc
        pop hl
        ret

; DE = the first position, BC = how many: HL = their width
widths: ld hl,0
        ld a,b
        or c
        ret z
        push de
        push bc
        ld a,d
        add a,TEXT/256
        ld d,a
.l:     ld a,(de)
        cp CR
        jr z,.n
        call charw
        add a,l
        ld l,a
        jr nc,.n
        inc h
.n:     inc de
        dec bc
        ld a,b
        or c
        jr nz,.l
        pop bc
        pop de
        ret

; A = size: A = its height in units
unitsof:push hl
        push bc
        and 3
        ld l,a
        ld h,0
        ld bc,t_units
        add hl,bc
        ld a,(hl)
        pop bc
        pop hl
        ret
t_units: db 6,8,12,16
t_asc:   db 10,12,19,26          ; lines above the letters' foot, with it

; what fits in the window
measure:ld ix,(WINP)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld (LASTW),hl
        ld de,-(TX+18)
        add hl,de
        bit 7,h
        jr nz,.min
        ld de,32
        or a
        sbc hl,de
        add hl,de
        jr nc,.w
.min:   ld hl,32
.w:     ld (MAXW),hl
        ld a,(ix+WIN_H)
        ld (LASTH),a
        sub TY+STH
        jr c,.h0
        cp 6
        jr nc,.h
.h0:    ld a,6
.h:     ld (AREAH),a
        ret

; ---- the lines ------------------------------------------------------------------------------------------------------
; HL = a position: DE = the next return from it, or LEN
paraend:ld de,TEXT
        add hl,de
        ex de,hl                ; DE = the place
        ld hl,(LEN)
        ld bc,TEXT
        add hl,bc               ; HL = the end
.l:     or a
        sbc hl,de
        add hl,de
        jr z,.got
        ld a,(de)
        cp CR
        jr z,.got
        inc de
        jr .l
.got:   ld hl,-TEXT
        add hl,de
        ex de,hl
        ret
; HL = a position: HL = where its paragraph starts
parastart:
.l:     ld a,h
        or l
        ret z
        dec hl
        push hl
        ld de,TEXT
        add hl,de
        ld a,(hl)
        pop hl
        cp CR
        jr nz,.l
        inc hl
        ret
; HL = a position: A = the alignment bits of its paragraph
alignat:call paraend
        ld hl,ATTR
        add hl,de
        ld a,(hl)
        and ALMASK
        ret

; HL = a line: HL = its entry in LINES
entry:  add hl,hl
        ld de,LINES
        add hl,de
        ret
; HL = a line: DE = where it starts
start:  call entry
        ld e,(hl)
        inc hl
        ld a,(hl)
        and $0F
        ld d,a
        ret
; HL = a line: A = its size (0-3)
linesize:
        call entry
        inc hl
        ld a,(hl)
        rrca
        rrca
        rrca
        rrca
        and 3
        ret
; HL = a line: A = its alignment (0 left, 1 centred, 2 right)
linealign:
        call entry
        inc hl
        ld a,(hl)
        rlca
        rlca
        and 3
        cp 3
        ret c
        xor a
        ret
; HL = a line: A = its height in units
lineh:  call linesize
        jp unitsof
; HL = a line: DE = where it starts, BC = its characters (not its return)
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
        ex de,hl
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
        ld hl,TEXT-1
        add hl,de
        add hl,bc
        ld a,(hl)
        cp CR
        ret nz
        dec bc
        ret
; HL = a position: HL = its line
lineof: ex de,hl                ; DE = the position
        ld hl,(NL)
        dec hl
.l:     push hl
        push de
        call start
        ex de,hl                ; HL = the line's start
        pop de
        or a
        sbc hl,de               ; start - position
        pop hl
        ret c
        ret z
        dec hl
        jr .l

layout0:ld hl,0
; HL = a line whose start is still right: the lines from there on, again
layout: ld (BLINE),hl
        ld a,h
        or l
        jr nz,.from
        ld (LINES),hl
.from:  ld hl,(BLINE)
        call start              ; DE = where it starts
        push de
        ex de,hl
        call alignat
        ld (PALIGN),a
        pop de
        ld hl,(BLINE)
        ld (NL),hl
        ld hl,TEXT
        add hl,de
        ex de,hl                ; DE = the place
.line:  ld (LSTART),de
        ld hl,(LEN)
        ld bc,TEXT
        add hl,bc
        ld (TMP),hl             ; the end
        xor a
        ld (LSIZE),a
        ld (SPSIZE),a
        ld hl,0
        ld (SPACEP),hl
        ld bc,(MAXW)            ; BC = the room left
.c:     ld hl,(TMP)
        or a
        sbc hl,de
        jp z,.atend
        ld a,(de)
        cp CR
        jp z,.ret
        call charw
        ld l,a                  ; L = its advance
        ld a,(de)
        cp " "
        jr z,.sp
        ld a,c                  ; does it fit?
        sub l
        ld c,a
        jr nc,.fit
        ld a,b
        or a
        jr z,.over
        dec b
.fit:   call .size
        inc de
        jr .c
.sp:    ld a,c                  ; a space may hang past the edge
        sub l
        ld c,a
        jr nc,.sp2
        ld a,b
        or a
        jr z,.hang
        dec b
        jr .sp2
.hang:  ld c,0
.sp2:   call .size
        inc de
        ld (SPACEP),de
        ld a,(LSIZE)
        ld (SPSIZE),a
        jr .c
; the line's size grows to the letter at DE
.size:  ld a,d
        add a,16
        ld h,a
        ld l,e
        ld a,(hl)
        and 3
        ld hl,LSIZE
        cp (hl)
        ret c
        ld (hl),a
        ret
.over:  ld hl,(SPACEP)          ; after the last space
        ld a,h
        or l
        jr z,.hard
        ex de,hl
        ld a,(SPSIZE)
        ld (LSIZE),a
        jr .emit
.hard:  ld hl,(LSTART)          ; a word wider than the line: broken here
        or a
        sbc hl,de
        jr c,.emit
        ld bc,0                 ; not even one fits: it stays
        call .size
        inc de
        jr .c
.ret:   ld hl,(LSTART)          ; an empty line is as high as its return
        or a
        sbc hl,de
        jr nz,.r1
        call .size
.r1:    inc de
        call .store
        ret c
        push de                 ; the next paragraph's alignment
        ld hl,-TEXT
        add hl,de
        call alignat
        ld (PALIGN),a
        pop de
        jp .line                ; (a return at the end: one more, empty line)
.atend: ld hl,(LSTART)
        or a
        sbc hl,de
        jr nz,.last
        call .size              ; (the end's own attribute)
.last:  jp .store
.emit:  call .store
        ret c
        jp .line
; the line LSTART.. of size LSIZE is written; carry = no more room. Keeps DE.
.store: ld hl,(NL)
        ld a,h
        cp MAXL/256
        jr c,.s1
        ld hl,m_lines
        ld (MSG),hl
        scf
        ret
.s1:    push de
        call entry
        ld de,(LSTART)
        ld a,e
        ld (hl),a
        inc hl
        ld a,d
        sub TEXT/256
        and $0F
        ld e,a
        ld a,(LSIZE)
        add a,a
        add a,a
        add a,a
        add a,a
        or e
        ld e,a
        ld a,(PALIGN)           ; bits 5-6 to 6-7
        add a,a
        or e
        ld (hl),a
        pop de
        ld hl,(NL)
        inc hl
        ld (NL),hl
        or a
        ret

; HL = a line: BC = the x where its text starts (from the text's left)
xstart: push hl
        call linealign
        pop hl
        ld bc,0
        or a
        ret z
        push af
        call extent             ; DE = start, BC = characters
.trim:  ld a,b
        or c
        jr z,.w
        ld hl,TEXT-1
        add hl,de
        add hl,bc
        ld a,(hl)
        cp " "
        jr nz,.w
        dec bc
        jr .trim
.w:     call widths
        ex de,hl
        ld hl,(MAXW)
        or a
        sbc hl,de
        jr nc,.pos
        ld hl,0
.pos:   pop af
        dec a
        jr nz,.r
        srl h
        rr l
.r:     ld b,h
        ld c,l
        ret

; HL = a position on line CL: HL = its x from the text's left
xof:    push hl
        ld hl,(CL)
        call xstart
        ld hl,(CL)
        push bc
        call start              ; DE = the line's start
        pop bc
        pop hl
        push bc
        or a
        sbc hl,de
        ld b,h
        ld c,l
        call widths
        pop bc
        add hl,bc
        ret

; HL = a line, BC = x from the text's left: DE = the position there (the nearest; on the line)
posat:  push bc
        push hl
        call xstart             ; BC = its left
        pop hl
        ex (sp),hl              ; HL = x, (sp) = line
        or a
        sbc hl,bc
        jr nc,.x
        ld hl,0
.x:     ex (sp),hl              ; HL = line, (sp) = x
        push hl
        call extent             ; DE = start, BC = characters
        pop hl
        inc hl                  ; a wrapped line ends before the next one's first
        push de
        ld de,(NL)
        or a
        sbc hl,de
        pop de
        jr nc,.last
        add hl,de               ; (HL was line+1-NL)
        ld hl,TEXT
        add hl,de
        add hl,bc
        ld a,(hl)               ; the one after the line's characters
        cp CR
        jr z,.last
        ld a,b
        or c
        jr z,.last
        dec bc
.last:  pop hl                  ; x
.w:     ld a,b
        or c
        ret z
        push de
        ld a,d
        add a,TEXT/256
        ld d,a
        call charw
        pop de
        push af
        srl a
        ld (TMP),a
        ld a,h
        or a
        jr nz,.on
        ld a,(TMP)
        cp l
        jr c,.on
        jr z,.on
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

; ---- the selection and the style shown ------------------------------------------------------------------------------
; SELA, SELB = it, sorted; Z = there is none
range:  ld hl,(ANCH)            ; the caret and the other end are kept inside the text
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

; EFF, EFFMIX: the style the menus and the toolbar show
effect: xor a
        ld (EFFMIX),a
        call range
        jr nz,.sel
        ld hl,(CUR)
        call alignat
        ld hl,CURSTY
        or (hl)
        ld (EFF),a
        ret
.sel:   ld hl,(SELA)
        ld de,ATTR
        add hl,de
        ex de,hl                ; DE = its first attribute
        ld hl,(SELB)
        ld bc,(SELA)
        or a
        sbc hl,bc
        ld b,h
        ld c,l
        ld a,(de)
        and 3
        ld h,a                  ; H = the size
        ld l,$1C                ; L = what all have
.l:     ld a,(de)
        and l
        ld l,a
        ld a,(de)
        and 3
        cp h
        jr z,.s
        ld a,1
        ld (EFFMIX),a
.s:     inc de
        dec bc
        ld a,b
        or c
        jr nz,.l
        push hl
        ld hl,(SELA)
        call alignat
        pop hl
        or h
        or l
        ld (EFF),a
        ret

; CURSTY from the letter before the caret, or, first in its paragraph, the one after
cursty: ld hl,(CUR)
        ld a,h
        or l
        jr z,.at
        dec hl
        ld de,TEXT
        add hl,de
        ld a,(hl)
        cp CR
        jr z,.fwd
        ld de,$1000
        add hl,de
        jr .got
.fwd:   ld hl,(CUR)
.at:    ld de,ATTR
        add hl,de
.got:   ld a,(hl)
        and STYMASK
        ld (CURSTY),a
        ret

; ---- the rows and what must be painted again ------------------------------------------------------------------------
findcl: ld hl,(CUR)
        call lineof
        ld (CL),hl
        ret

; NEW = what row RI shows: line RLINE at RY; or, past the last row, nothing
rowsig: ld hl,NEW
        ld de,NEW+1
        ld bc,SIGLEN-1
        ld (hl),0
        ldir
        ld a,(RI)
        ld hl,NR
        cp (hl)
        ret nc
        call rowinfo
        ld a,(RY)
        ld (NEW),a
        ld a,(RH)
        ld (NEW+1),a
        ld hl,(RAA)
        ld (NEW+2),hl
        ld hl,(RBB)
        ld (NEW+4),hl
        ld hl,$FFFF             ; the caret, from the line's first
        ld de,(RLINE)
        push hl
        ld hl,(CL)
        or a
        sbc hl,de
        pop hl
        jr nz,.c
        ld hl,(CUR)
        ld de,(RST)
        or a
        sbc hl,de
.c:     ld (NEW+6),hl
        ld hl,(RLINE)
        call xstart
        ld (NEW+8),bc
        ; a hash of the text and the attributes, the return with them
        ld hl,(RLINE)
        inc hl
        ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        ld de,(LEN)
        jr nc,.e
        call start
.e:     ex de,hl                ; HL = the line's end
        ld de,(RST)
        or a
        sbc hl,de
        ld b,h
        ld c,l                  ; BC = its length
        ld (NEW+10),bc
        call hashtext           ; HL, IY
        ld (NEW+12),hl
        push de                 ; and the attributes, on into the same
        ld a,d
        add a,16
        ld d,a
        ld bc,(NEW+10)
        ld hl,(NEW+12)
        call hashon
        pop de
        ld (NEW+12),hl
        push iy                 ; (folded into the selection's high byte and the length's)
        pop de
        ld a,(NEW+11)
        xor d
        ld (NEW+11),a
        ld a,(NEW+3)
        xor e
        ld (NEW+3),a
        ret
; DE = bytes (from TEXT's start if D is small), BC = how many: HL = hash, IY = a second one. Keeps DE.
hashtext:
        ld a,d
        add a,TEXT/256
        ld d,a
        ld hl,0
        ld iy,0
; the same, carrying on from HL and IY. DE = the bytes themselves.
hashon: ld a,b
        or c
        ret z
        push de
.h:     add hl,hl               ; turned left
        jr nc,.n
        inc l
.n:     ld a,(de)
        add a,l
        ld l,a
        jr nc,.m
        inc h
.m:     ex de,hl
        add iy,de               ; the sum of the sums
        ex de,hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,.h
        pop de
        ret

; RI's row: RLINE, RY, RH, RST, RLN and the selection in it (RAA, RBB, from RST)
rowinfo:ld a,(RI)
        ld l,a
        ld h,0
        ld de,(TOP)
        add hl,de
        ld (RLINE),hl
        ld a,TY
        ld (RY),a
        ld a,(RI)
        or a
        jr z,.h
        ld b,a
        ld hl,(TOP)
.y:     push bc
        push hl
        call lineh
        ld hl,RY
        add a,(hl)
        ld (hl),a
        pop hl
        pop bc
        inc hl
        djnz .y
.h:     ld hl,(RLINE)
        call lineh
        ld (RH),a
        ld hl,(RLINE)
        call extent
        ld (RST),de
        ld (RLN),bc
        call range
        ld hl,(SELA)
        call .clip
        ld (RAA),hl
        ld hl,(SELB)
        call .clip
        ld (RBB),hl
        ld de,(RAA)
        or a
        sbc hl,de
        ret nz
        ld (RAA),hl
        ld (RBB),hl
        ret
; HL = a position: HL = it from the line's first, 0 to its length and one (the return)
.clip:  ld de,(RST)
        or a
        sbc hl,de
        jr nc,.lo
        ld hl,0
.lo:    ld de,(RLN)
        inc de
        jp umin
umin:   or a                    ; HL = min(HL, DE)
        sbc hl,de
        add hl,de
        ret c
        ex de,hl
        ret

; NR: how many lines from TOP fit (the first always)
rows:   ld hl,(TOP)
        ld bc,0                 ; B = rows, C = units used
.l:     ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        jr nc,.done
        push hl
        push bc
        call lineh
        pop bc
        pop hl
        add a,c
        jr c,.done
        ld c,a
        ld a,b
        or a
        jr z,.take
        ld a,(AREAH)
        cp c
        jr c,.done
.take:  inc b
        inc hl
        ld a,b
        cp MAXR
        jr c,.l
.done:  ld a,b
        ld (NR),a
        ret

; HL = a line: HL = the first line that can be at the top with it still shown
fittop: ld a,(AREAH)
        ld c,a                  ; C = units left
        push hl
        call lineh
        ld b,a
        ld a,c
        sub b
        pop hl
        ret c
        ld c,a
.l:     ld a,h
        or l
        ret z
        dec hl
        push hl
        push bc
        call lineh
        pop bc
        pop hl
        ld b,a
        ld a,c
        sub b
        jr c,.back
        ld c,a
        jr .l
.back:  inc hl
        ret
; HL = the last TOP worth having
lasttop:ld hl,(NL)
        dec hl
        jp fittop

; A = row: IX = its kept signature
sigat:  ld l,a
        ld h,0
        add hl,hl
        ld d,h
        ld e,l                  ; x2
        add hl,hl
        add hl,hl
        add hl,hl               ; x16
        or a
        sbc hl,de               ; x14
        ld de,SIGS
        add hl,de
        push hl
        pop ix
        ret

; every row as it is now (no painting asked)
allsigs:call findcl
        call rows
        xor a
.r:     ld (RI),a
        call rowsig
        ld a,(RI)
        call sigat
        push ix
        pop de
        ld hl,NEW
        ld bc,SIGLEN
        ldir
        ld a,(RI)
        inc a
        cp MAXR
        jr c,.r
        ret

; after anything: the rows that changed, the toolbar, the scroll bar, the status line
update: ld a,(MODE)
        or a
        ret nz
        call findcl
        call rows
        call effect
        call shift              ; rows that only moved: by the chip
        ld a,255
        ld (FIRSTY),a
        xor a
        ld (LASTY),a
.r:     ld (RI),a
        call rowsig
        ld a,(RI)
        call sigat
        push ix
        pop hl
        ld de,NEW
        ld b,SIGLEN
.cmp:   ld a,(de)
        cp (hl)
        jr nz,.diff
        inc hl
        inc de
        djnz .cmp
        jr .next
.diff:  ld a,(RI)
        call sigat
        ld a,(COPIED)           ; (after a copy an old place is under a new row, or below them all)
        or a
        ld c,(ix+0)             ; where it was
        ld b,(ix+1)
        call z,.band
        ld a,(NEW)
        ld c,a
        ld a,(NEW+1)
        ld b,a
        call .band
        push ix
        pop de
        ld hl,NEW
        ld bc,SIGLEN
        ldir
.next:  ld a,(RI)
        inc a
        cp MAXR
        jr c,.r
        ld a,(COPIED)
        or a
        jr z,.one
        call newend             ; A = the foot of the last row now
        ld c,a
        ld a,(OLDEND)
        sub c
        jr c,.one
        ld b,a
        call .band
.one:   ld a,(LASTY)
        ld c,a
        ld a,(FIRSTY)
        ld b,a
        cp c
        call c,ui_band
        ; the toolbar
        ld hl,(EFF)             ; EFF, EFFMIX
        ld a,(PAGE)
        add a,a
        or h
        ld h,a
        ld de,(TBSIG)
        or a
        sbc hl,de
        jr z,.sb
        add hl,de
        ld (TBSIG),hl
        ld b,TBY
        ld c,TY-1
        call ui_band
        call flags
.sb:    call lasttop            ; (line heights move the thumb too)
        ld (TMP),hl
        ld de,(SBSIG+4)
        or a
        sbc hl,de
        jp nz,.bar
        ld hl,(TOP)
        ld de,(SBSIG)
        or a
        sbc hl,de
        jp nz,.bar
        ld hl,(NL)
        ld de,(SBSIG+2)
        or a
        sbc hl,de
        jp z,.st
.bar:   ld hl,(TOP)
        ld (SBSIG),hl
        ld hl,(NL)
        ld (SBSIG+2),hl
        ld hl,(TMP)
        ld (SBSIG+4),hl
        ld ix,(WINP)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-10               ; the bar's own columns: draw then leaves the rows alone
        add hl,de
        push hl
        ld de,6
        add hl,de
        ex de,hl
        ld a,(AREAH)
        add a,TY
        ld c,a
        ld b,TY
        pop hl
        call K_INVWIN
.st:    jp status
; C = a top, B = a height: into FIRSTY..LASTY
.band:  ld a,b
        or a
        ret z
        ld a,(FIRSTY)
        cp c
        jr c,.b1
        ld a,c
        ld (FIRSTY),a
.b1:    ld a,c
        add a,b
        ld hl,LASTY
        cp (hl)
        ret c
        ld (hl),a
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
        ld de,(MSG)
        call .w
        ret z
.new:   ld hl,(CL)
        ld (STSIG),hl
        ld hl,(CUR)
        ld (STSIG+2),hl
        ld hl,(WORDS)
        ld (STSIG+4),hl
        ld hl,(MSG)
        ld (STSIG+6),hl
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

; Rows that are on the screen already, at another height (the text scrolled, or a line came or went), are moved by the
; chip (K_SCROLL) and their signatures written for the new places. A block of rows that stand one under another, old and
; new alike but for the height, moved whole. COPIED = 1 if it was: update then knows the old places are covered.
shift:  xor a
        ld (COPIED),a
        ld hl,(TOP)             ; only where the lines on show can have moved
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
        ld hl,NR
        cp (hl)
        ret nc
        call newsig
        ld a,(SHA)
        call sigat
        ld a,(NEW)
        cp (ix+0)
        jr nz,.a
        call alike
        jr nz,.a
        ld a,(SHA)
        inc a
        jr .f
.a:                             ; that row or one after it: an old row elsewhere that shows the same
.anchor:ld a,(SHA)
        call newsig
        ld hl,(NEW+10)          ; (empty lines are all alike: they say nothing about where a block went)
        ld de,2
        or a
        sbc hl,de
        jr c,.nexta
        xor a
.k:     ld (SHK),a
        call sigat
        ld a,(NEW)
        cp (ix+0)
        jr z,.nextk             ; (where it is: nothing to move)
        call alike
        jr z,.got
.nextk: ld a,(SHK)
        inc a
        cp MAXR
        jr c,.k
.nexta: ld hl,SHA
        inc (hl)
        ld a,(hl)
        ld hl,NR
        cp (hl)
        jr c,.anchor
        ret
.got:   ld a,(ix+0)
        ld (SHY0),a             ; from
        ld c,a
        ld a,(NEW)
        ld (SHY1),a             ; to
        sub c
        ld (SHDY),a
        ld a,(NEW+1)
        ld (SHH),a
        ld a,1                  ; how far the two go on alike
        ld (SHN),a
.more:  ld a,(SHN)
        ld hl,SHK
        add a,(hl)
        cp MAXR
        jr nc,.go
        ld a,(SHN)
        ld hl,SHA
        add a,(hl)
        ld hl,NR
        cp (hl)
        jr nc,.go
        call newsig
        ld a,(SHN)
        ld hl,SHK
        add a,(hl)
        call sigat
        call alike
        jr nz,.go
        ld a,(NEW)
        sub (ix+0)
        ld hl,SHDY
        cp (hl)
        jr nz,.go
        ld a,(NEW+1)
        ld hl,SHH
        add a,(hl)
        ld (hl),a
        ld hl,SHN
        inc (hl)
        jr .more
.go:    ld a,(AREAH)            ; both inside the text's room
        add a,TY
        ld c,a
        ld a,(SHY0)
        ld hl,SHH
        add a,(hl)
        ret c
        ld b,a
        ld a,c
        cp b
        ret c
        ld a,(SHY1)
        add a,(hl)
        ret c
        ld b,a
        ld a,c
        cp b
        ret c
        ld c,TY                 ; the foot of the rows on the screen now
        xor a
.old:   push af
        call sigat
        ld a,(ix+1)
        or a
        jr z,.o
        add a,(ix+0)
        cp c
        jr c,.o
        ld c,a
.o:     pop af
        inc a
        cp MAXR
        jr c,.old
        ld a,c
        ld (OLDEND),a
        ld ix,(WINP)            ; left of the scroll bar, then the strip right of it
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
        ld a,(SHY1)
        ld b,a
        ld a,(SHH)
        add a,b
        ld c,a
        ld ix,(WINP)
        call K_INVWIN
.sigs:  ld a,1
        ld (COPIED),a
.s:     ld hl,SHN               ; the rows moved: as they are now
        dec (hl)
        ld a,(hl)
        ld hl,SHA
        add a,(hl)
        push af
        call newsig
        pop af
        call sigat
        push ix
        pop de
        ld hl,NEW
        ld bc,SIGLEN
        ldir
        ld a,(SHN)
        or a
        jr nz,.s
        ret
; HL = x0, DE = x1: the block from SHY0 to SHY1. Carry = not done.
.copy:  ld a,(SHY0)
        ld b,a
        ld a,(SHH)
        add a,b
        ld c,a
        ld a,(SHY1)
        ld ix,(WINP)
        jp K_SCROLL
; A = a row: NEW = what it shows now
newsig: ld (RI),a
        jp rowsig
; IX = a kept row: Z = it shows what NEW shows, wherever it stands
alike:  push ix
        pop hl
        inc hl
        ld a,(hl)               ; (no row: its height 0)
        or a
        jr z,.no
        ld de,NEW+1
        ld b,SIGLEN-1
.c:     ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz .c
        ret
.no:    or 1
        ret
; A = the foot of the last row as it is now
newend: ld a,(NR)
        or a
        ld a,TY
        ret z
        ld a,(NR)
        dec a
        call newsig
        ld a,(NEW)
        ld hl,NEW+1
        add a,(hl)
        ret
SHA:    db 0                    ; the row it goes to
SHK:    db 0                    ; the row it was
SHN:    db 0                    ; how many
SHY0:   db 0                    ; from, to, down by
SHY1:   db 0
SHDY:   db 0
SHH:    db 0
OLDEND: db 0
COPIED: db 0

; TOP moved so that the caret's line shows
visible:call findcl
        ld hl,(CL)
        ld de,(TOP)
        or a
        sbc hl,de
        jr c,.up
        ld hl,(CL)
        call fittop             ; the least TOP that shows it
        ex de,hl
        ld hl,(TOP)
        or a
        sbc hl,de
        ret nc
        ld (TOP),de
        ret
.up:    ld hl,(CL)
        ld (TOP),hl
        ret

; ---- editing --------------------------------------------------------------------------------------------------------
; HL = from, DE = to, BC = how many: copied, whichever way they overlap
move_:  ld a,b
        or c
        ret z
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

; A = a character: is it in the B... (E_DEL from E_POS): carry = a return among the BC at HL
hascr:  ld a,b
        or c
        ret z
.l:     ld a,(hl)
        cp CR
        scf
        ret z
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,.l
        ret                     ; (carry clear)

; E_POS, E_DEL, E_SRC, E_SRCA, E_INS, E_KIND: the edit, with everything that follows. Carry = no room.
edit:   ld hl,(E_POS)
        ld de,(E_DEL)
        add hl,de
        ex de,hl
        ld hl,(LEN)
        or a
        sbc hl,de
        ret c                   ; (more than there is)
        ld hl,(LEN)
        ld de,(E_DEL)
        or a
        sbc hl,de
        ld de,(E_INS)
        add hl,de
        ld de,MAX+1
        or a
        sbc hl,de
        jr c,.room
        ld hl,m_full
        ld (MSG),hl
        scf
        ret
.room:  xor a
        ld (LOSTU),a
        call record
        call relfrom
        call replace
        call relay
        ld a,(LOSTU)
        or a
        ret z
        ld hl,m_noundo
        ld (MSG),hl
        or a
        ret

; E_FROM: the line to lay out again from: the one before the change's, or the paragraph's first if a return is involved
relfrom:ld hl,(E_POS)
        ld de,TEXT
        add hl,de
        ld bc,(E_DEL)
        call hascr
        jr c,.cr
        ld hl,(E_SRC)
        ld bc,(E_INS)
        call hascr
        jr c,.cr
        ld hl,(E_POS)
        call lineof
        ld a,h
        or l
        jr z,.set
        dec hl
        jr .set
.cr:    ld hl,(E_POS)
        call parastart
        call lineof
.set:   ld (E_FROM),hl
        ret

; the text and the attributes moved; the new ones put in
replace:ld hl,(E_POS)
        ld de,(E_DEL)
        add hl,de               ; the tail's start
        ex de,hl
        ld hl,(LEN)
        or a
        sbc hl,de
        ld (CNT),hl             ; its length
        ld hl,(E_POS)
        ld bc,(E_INS)
        add hl,bc               ; HL = its new start, DE = its old
        ld (TMP),hl
        ld (TMP+2),de
        ld bc,TEXT
        add hl,bc
        ex de,hl
        add hl,bc
        ld bc,(CNT)
        call move_
        ld hl,(TMP+2)
        ld bc,ATTR
        add hl,bc
        push hl
        ld hl,(TMP)
        add hl,bc
        ex de,hl
        pop hl
        ld bc,(CNT)
        inc bc                  ; (the end's own)
        call move_
        ld bc,(E_INS)
        ld a,b
        or c
        jr z,.len
        ld hl,(E_POS)
        ld de,TEXT
        add hl,de
        ex de,hl
        ld hl,(E_SRC)
        ldir
        ld hl,(E_POS)
        ld de,ATTR
        add hl,de
        ex de,hl
        ld hl,(E_SRCA)
        ld bc,(E_INS)
        ldir
.len:   ld hl,(LEN)
        ld de,(E_DEL)
        or a
        sbc hl,de
        ld de,(E_INS)
        add hl,de
        ld (LEN),hl
        ret

relay:  ld hl,(E_FROM)
        call layout
        ld hl,(E_POS)
        ld de,(E_INS)
        add hl,de
        ld (CUR),hl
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
        ld hl,UNDOT             ; one up, and the new one first
        ld de,UNDOT+1
        ld bc,(UDEL)
        call move_
        ld hl,UNDOA
        ld de,UNDOA+1
        ld bc,(UDEL)
        call move_
        ld hl,(E_POS)
        ld (UPOS),hl
        ld de,TEXT
        add hl,de
        ld a,(hl)
        ld (UNDOT),a
        ld de,$1000
        add hl,de
        ld a,(hl)
        ld (UNDOA),a
        ld hl,(UDEL)
        inc hl
        ld (UDEL),hl
        ret
.fresh: ld hl,(E_DEL)
        ld de,UMAX+1
        or a
        sbc hl,de
        jr c,.fits
        xor a                   ; too much to keep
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
        ld de,TEXT
        add hl,de
        ld de,UNDOT
        ldir
        ld hl,(E_POS)
        ld de,ATTR
        add hl,de
        ld de,UNDOA
        ld bc,(E_DEL)
        ldir
        ret

undo:   ld a,(UKIND)
        or a
        ret z
        cp 4
        jr z,.attr
        ld hl,(UPOS)
        ld (E_POS),hl
        ld hl,(UINS)
        ld (E_DEL),hl
        ld hl,(UDEL)
        ld (E_INS),hl
        ld hl,UNDOT
        ld (E_SRC),hl
        ld hl,UNDOA
        ld (E_SRCA),hl
        call relfrom
        call replace
        xor a
        ld (UKIND),a
        call relay
        jp cursty
.attr:  ld hl,(UPOS)
        ld de,ATTR
        add hl,de
        ex de,hl
        ld hl,UNDOA
        ld bc,(UDEL)
        ldir
        xor a
        ld (UKIND),a
        ld hl,(UPOS)
        call restyle
        jp cursty

; the styles from position HL on have changed
restyle:call parastart
        call lineof
        call layout
        xor a
        ld (GOALON),a
        ld hl,0
        ld (MSG),hl
        call setdirty
        jp visible

; HL = the first attribute's position, BC = how many (at least 1): kept for Undo.
keepattr:
        push hl
        push bc
        ld hl,UMAX
        or a
        sbc hl,bc
        pop bc
        pop hl
        jr c,.big
        ld (UPOS),hl
        ld (UDEL),bc
        ld a,4
        ld (UKIND),a
        ld de,ATTR
        add hl,de
        ld de,UNDOA
        ldir
        ret
.big:   xor a
        ld (UKIND),a
        ret

; C = the bits kept, B = the bits put in: over the selection, or to what comes next
setsty: push bc
        call range
        pop bc
        jr nz,.sel
        ld a,(CURSTY)
        and c
        or b
        ld (CURSTY),a
        ld hl,(CUR)             ; on an empty paragraph the line takes it at once
        call parastart
        ld de,(CUR)
        or a
        sbc hl,de
        ret nz
        ld hl,(CUR)
        push bc
        call paraend
        pop bc
        ld hl,(CUR)
        or a
        sbc hl,de
        ret nz
        ld hl,(CUR)
        ld de,ATTR
        add hl,de
        ld a,(hl)
        ld d,a
        and ALMASK
        ld e,a
        ld a,(CURSTY)
        or e
        cp d
        ret z
        ld (hl),a
        ld hl,(CUR)
        jp restyle
.sel:   push bc
        ld hl,(SELB)
        ld de,(SELA)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        push bc
        ld hl,(SELA)
        call keepattr
        pop de                  ; DE = how many
        pop bc                  ; B, C = the change
        ld hl,(SELA)
        push de
        ld de,ATTR
        add hl,de
        pop de
.l:     ld a,(hl)
        and c
        or b
        ld (hl),a
        inc hl
        dec de
        ld a,d
        or e
        jr nz,.l
        ld hl,(SELA)
        call restyle
        ld a,(UKIND)
        or a
        ret nz
        ld hl,m_noundo
        ld (MSG),hl
        ret

; A = an alignment (bits 5-6): the paragraphs of the selection, or the caret's
setalign:
        push af
        call range
        jr nz,.sel
        ld hl,(CUR)
        ld (SELA),hl
        ld (SELB),hl
.sel:   ld hl,(SELA)
        call parastart
        ld (SELA),hl
        ld hl,(SELB)
        call paraend
        ld hl,(SELA)
        ex de,hl                ; HL = the last terminator, DE = the first paragraph's start
        or a
        sbc hl,de
        inc hl
        ld b,h
        ld c,l                  ; BC = attributes from there to it
        push bc
        ld hl,(SELA)
        call keepattr
        pop bc
        pop af
        ld (ONE),a
        ld hl,(SELA)
.l:     push bc
        push hl
        call paraend            ; DE = this paragraph's terminator
        ld hl,ATTR
        add hl,de
        ld a,(hl)
        and $FF-ALMASK
        ld c,a
        ld a,(ONE)
        or c
        ld (hl),a
        pop hl
        pop bc
.n:     ld a,b                  ; on past it
        or c
        jr z,.done
        push hl
        or a
        sbc hl,de
        pop hl
        jr z,.last
        inc hl
        dec bc
        jr .n
.last:  inc hl
        dec bc
        ld a,b
        or c
        jr nz,.l
.done:  ld hl,(SELA)
        call restyle
        ld a,(UKIND)
        or a
        ret nz
        ld hl,m_noundo
        ld (MSG),hl
        ret

; A = a character, over the selection if there is one, in CURSTY
insert: ld (ONE),a
        call range
        jr z,.plain
        call selected
        ld hl,(SELA)            ; over a selection: in its first letter's style
        ld de,ATTR
        add hl,de
        ld a,(hl)
        and STYMASK
        ld (CURSTY),a
        jr .set
.plain: ld hl,(CUR)
        ld (E_POS),hl
        ld hl,0
        ld (E_DEL),hl
.set:   ld a,(CURSTY)
        ld (ONE+1),a
        ld a,(ONE)
        cp CR
        jr nz,.n
        ld hl,(E_POS)           ; a new return belongs to the paragraph it splits
        call alignat
        ld hl,ONE+1
        or (hl)
        ld (hl),a
.n:     ld hl,ONE
        ld (E_SRC),hl
        inc hl
        ld (E_SRCA),hl
        ld hl,1
        ld (E_INS),hl
        ld a,1
        ld (E_KIND),a
        jp edit
; E_POS, E_DEL = the selection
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
        jr nz,.sel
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
.sel:   call cutout
        ret
; the selection taken out
cutout: call selected
        ld a,3
remove: ld (E_KIND),a
        ld hl,0
        ld (E_INS),hl
        call edit
        jp cursty

; ---- the clipboard --------------------------------------------------------------------------------------------------
; DE = the text, BC = length: H1, H2 = its hash
hashof: ld hl,0
        ld iy,0
        call hashon
        ld (H1),hl
        ld (H2),iy
        ret

copy:   call range
        ret z
        ld hl,(SELB)
        ld de,(SELA)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld (CSIGN),bc
        ld hl,TEXT
        add hl,de
        push hl
        push bc
        call K_CLIPPUT
        pop bc
        pop de
        call hashof
        ld hl,H1
        ld de,CSIGH
        ld bc,4
        ldir                    ; (H1, H2 lie together)
        ; the styles as runs
        ld hl,(SELA)
        ld de,ATTR
        add hl,de
        ld ix,CRLE
        ld bc,(CSIGN)
        ld e,CRMAX
.run:   ld a,(hl)
        ld (ix+1),a
        ld d,0
.same:  inc d
        inc hl
        dec bc
        ld a,b
        or c
        jr z,.end
        ld a,d
        cp 255
        jr z,.next
        ld a,(hl)
        cp (ix+1)
        jr z,.same
.next:  ld (ix+0),d
        inc ix
        inc ix
        dec e
        jr nz,.run
        xor a                   ; too many to keep: a paste takes the style at the caret
        jr .kept
.end:   ld (ix+0),d
        ld a,1
.kept:  ld (CSTY),a
        ld hl,m_copied
        ld (MSG),hl
        ret
cut:    call range
        ret z
        call copy
        jp cutout

paste:  ld hl,ONE               ; anything there?
        ld bc,1
        call K_CLIPGET
        ld a,b
        or c
        ret z
        ld hl,0
        ld (UDEL),hl
        ld a,3
        ld (PSCOL),a            ; what Undo will be: the paste, and what it took the place of
        call range
        jr z,.at
        call cutout             ; (recorded)
        ld a,(UKIND)
        or a
        jr nz,.rec
        ld (PSCOL),a            ; too much to keep: no Undo of this
        jr .rec
.at:    ld hl,(CUR)
        ld (UPOS),hl
.rec:   ld hl,(CUR)
        ld (E_POS),hl
        call alignat            ; (while the text is whole: the paragraph's)
        ld (PALIGN),a
        ld hl,(LEN)             ; the tail to the buffers' ends, the clipboard into the gap
        ld de,(CUR)
        or a
        sbc hl,de
        ld (CNT),hl
        ld hl,TEXT+MAX
        ld de,(CNT)
        or a
        sbc hl,de
        ex de,hl                ; DE = where the tail goes
        ld hl,(CUR)
        ld bc,TEXT
        add hl,bc
        ld bc,(CNT)
        call move_
        ld hl,ATTR+MAX
        ld de,(CNT)
        or a
        sbc hl,de
        ex de,hl
        ld hl,(CUR)
        ld bc,ATTR
        add hl,bc
        ld bc,(CNT)
        inc bc
        call move_
        ld hl,MAX
        ld de,(LEN)
        or a
        sbc hl,de
        ld (TMP+2),hl           ; the room
        ld b,h
        ld c,l
        ld a,b
        or c
        ld bc,0
        jr z,.none
        ld bc,(TMP+2)
        ld hl,(CUR)
        ld de,TEXT
        add hl,de
        push hl
        call K_CLIPGET          ; BC = bytes
        pop hl
        ld (TMP),bc
        ld d,h
        ld e,l
        push hl
        push bc
        call hashof             ; (before anything is changed)
        pop bc
        pop hl
        call K_ENDINGS            ; BC = its length with CR only
.none:  ld (E_INS),bc
        ld hl,(TMP+2)
        or a
        sbc hl,bc
        ld hl,0
        jr nz,.msg
        ld hl,m_full
.msg:   ld (MSG),hl
        push hl
        call pstyles
        ld hl,(CUR)             ; the tail back
        ld de,(E_INS)
        add hl,de
        ld de,TEXT
        add hl,de
        ex de,hl
        ld hl,TEXT+MAX
        ld bc,(CNT)
        or a
        sbc hl,bc
        call move_
        ld hl,(CUR)
        ld de,(E_INS)
        add hl,de
        ld de,ATTR
        add hl,de
        ex de,hl
        ld hl,ATTR+MAX
        ld bc,(CNT)
        or a
        sbc hl,bc
        inc bc
        call move_
        ld hl,(LEN)
        ld de,(E_INS)
        add hl,de
        ld (LEN),hl
        ld (UINS),de
        ld a,(PSCOL)
        ld (UKIND),a
        ld hl,0
        ld (E_DEL),hl
        ld hl,(E_POS)
        call parastart
        call lineof
        ld (E_FROM),hl
        call relay
        call cursty
        pop hl
        ld (MSG),hl
        ld a,(UKIND)
        or a
        ret nz
        ld a,h
        or l
        ret nz
        ld hl,m_noundo
        ld (MSG),hl
        ret

; the styles of the E_INS characters pasted at CUR: Write's own if the clipboard is still what it put there, else the
; style at the caret (returns with the paragraph's alignment)
pstyles:ld a,(CSTY)
        or a
        jr z,.plain
        ld hl,(TMP)             ; the clipboard's length, and nothing taken out of it
        ld bc,(CSIGN)
        or a
        sbc hl,bc
        jr nz,.plain
        ld hl,(E_INS)
        or a
        sbc hl,bc
        jr nz,.plain
        ld hl,H1
        ld de,CSIGH
        ld b,4
.h:     ld a,(de)
        cp (hl)
        jr nz,.plain
        inc de
        inc hl
        djnz .h
        ld hl,(CUR)
        ld de,ATTR
        add hl,de
        ex de,hl
        ld bc,(E_INS)
        ld hl,CRLE
        ld ixl,0                ; IXL = left of a run, IXH = its attribute
.rl:    ld a,b
        or c
        ret z
        ld a,ixl
        or a
        jr nz,.w
        ld a,(hl)
        ld ixl,a
        inc hl
        ld a,(hl)
        ld ixh,a
        inc hl
.w:     ld a,ixh
        ld (de),a
        inc de
        dec ixl
        dec bc
        jr .rl
.plain: ld a,(CURSTY)
        ld b,a
        ld a,(PALIGN)
        or b
        ld c,a                  ; C = a return's, B = a letter's
        ld hl,(CUR)
        ld de,TEXT
        add hl,de
        ld de,(E_INS)
.p:     ld a,d
        or e
        ret z
        ld a,(hl)
        cp CR
        ld a,b
        jr nz,.q
        ld a,c
.q:     push hl
        push af
        ld a,h
        add a,16
        ld h,a
        pop af
        ld (hl),a
        pop hl
        inc hl
        dec de
        jr .p

; ---- words ----------------------------------------------------------------------------------------------------------
count:  ld hl,TEXT
        ld bc,(LEN)
        ld de,0
.out:   ld a,b
        or c
        jr z,.done
        ld a,(hl)
        inc hl
        dec bc
        cp 33
        jr c,.out
        inc de
.in:    ld a,b
        or c
        jr z,.done
        ld a,(hl)
        inc hl
        dec bc
        cp 33
        jr nc,.in
        jr .out
.done:  ld (WORDS),de
        ret

; ---- the file -------------------------------------------------------------------------------------------------------
setdirty:
        ld a,(DIRTY)
        or a
        ret nz
        inc a
        ld (DIRTY),a
; the title from the name and whether it is changed; ask before closing when it is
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
.t:     ld a,(DIRTY)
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
        ld a,DEFATT
        ld (ATTR),a
fresh:  ld hl,0
        ld (CUR),hl
        ld (TOP),hl
        ld (MSG),hl
        ld (WORDS),hl
        xor a
        ld (SELON),a
        ld (DRAGON),a
        ld (DIRTY),a
        ld (UKIND),a
        ld (GOALON),a
        inc a
        ld (WDIRTY),a
        call cursty
        call layout0
        call retitle
        jp repaint

setname:ld de,NAME
        ld bc,13
        ldir
        ret

; HL = a name: Z = it ends in the three letters at DE
isext:  ld a,(hl)
        or a
        jr z,.no
        inc hl
        cp "."
        jr nz,isext
        ld b,3
.c:     ld a,(de)
        cp (hl)
        ret nz
        inc de
        inc hl
        djnz .c
        ld a,(hl)
        or a
        ret
.no:    or 1
        ret

; FD_NAME read; a failure says why and leaves the text, but for a card that stops while a Write file is being read.
; What the file is, its first bytes say: "WRI1", whatever its name.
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
        ld hl,(FD_SIZE)
        ld (SIZEB),hl
        ld hl,FD_NAME           ; the name, put by: the text is stashed over the list's
        ld de,PSNAME
        ld bc,13
        ldir
        ld hl,HEAD
        ld de,HEAD+1
        ld bc,7
        ld (hl),0
        ldir
        ld hl,PSNAME
        ld de,HEAD
        ld bc,8
        call K_LOAD             ; (a longer file gives its first 8 bytes and fails)
        sbc a,a
        ld (TMP),a
        ld hl,HEAD
        ld de,s_magic
        ld b,4
.m:     ld a,(de)
        cp (hl)
        jr nz,.plain
        inc hl
        inc de
        djnz .m
        ld bc,(HEAD+6)
        ld hl,MAX
        or a
        sbc hl,bc
        ld hl,m_notwri
        jp c,.no
        ld h,b
        ld l,c
        add hl,hl
        ld de,9
        add hl,de
        ld de,(SIZEB)
        or a
        sbc hl,de
        ld hl,m_notwri
        jp nz,.no
        ld hl,PSNAME
        ld de,HDR
        ld bc,(SIZEB)
        call K_LOAD             ; over the text and the attributes: no room to keep them
        jp c,.lost
        ld bc,(HDR+6)
        ld (LEN),bc
        ld a,(HDR+4)
        and 1
        ld (PAGE),a
        ld hl,TEXT              ; the attributes to their place
        add hl,bc
        ld de,ATTR
        inc bc
        call move_
        ld bc,(LEN)
        inc bc
        ld hl,ATTR
.a:     ld a,(hl)
        and $7F
        ld d,a
        and ALMASK
        cp ALMASK
        ld a,d
        jr nz,.an
        and $FF-ALMASK
.an:    ld (hl),a
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,.a
        xor a
        ld (EOL),a
        jr .ok
.plain: ld hl,PSNAME
        ld de,s_wri
        call isext
        jr nz,.txt
        ld a,(HEAD)             ; a .WRI that is not one, or could not be read at all
        or a
        jr nz,.nw
        ld a,(TMP)
        or a
        ld hl,m_read
        jp nz,.no
.nw:    ld hl,m_notwri
        jp .no
.txt:   ld hl,ROOM
        ld de,(SIZEB)
        or a
        sbc hl,de
        ld hl,m_big
        jp c,.no
        call stash
        ld hl,PSNAME
        ld de,TEXT
        ld bc,ROOM
        call K_LOAD
        ld hl,m_read
        jr c,.back
        ld hl,TEXT
        call K_ENDINGS
        ld e,a
        ld hl,MAX
        or a
        sbc hl,bc
        ld hl,m_big
        jr c,.back
        ld a,e
        ld (EOL),a
        ld (LEN),bc
        ld hl,ATTR              ; all in the usual style
        ld de,ATTR+1
        ld (hl),DEFATT
        ld bc,MAX
        ldir
.ok:    ld ix,(WINP)
        ld (UI_WIN),ix
        xor a
        ld (FD_ON),a
        ld hl,PSNAME
        call setname
        call fresh
        ld hl,m_opened
        jr .no
.back:  push hl                 ; the text as it was
        call unstash
        ld ix,(WINP)
        ld (UI_WIN),ix
        xor a
        ld (FD_ON),a
        pop hl
        jr .no
.lost:  call newdoc
        ld hl,m_lost_read
.no:    ld (MSG),hl
        ret

; While a text file is read over TEXT, the old text waits in the list's 2K and in Undo's room (its Undo goes).
stash:  xor a
        ld (UKIND),a
        call stashed            ; BC = the first part, DE = the rest
        push de
        ld hl,TEXT
        ld de,FD_RAM
        call move_
        pop bc
        ld hl,TEXT+2048
        ld de,UNDOT
        jp move_
unstash:call stashed
        push de
        ld hl,FD_RAM
        ld de,TEXT
        call move_
        pop bc
        ld hl,UNDOT
        ld de,TEXT+2048
        jp move_
stashed:ld hl,(LEN)
        ld de,2048
        or a
        sbc hl,de
        jr c,.one
        ex de,hl                ; DE = the rest
        ld bc,2048
        ret
.one:   ld bc,(LEN)
        ld de,0
        ret

; Z = no character has anything but the usual style
plaindoc:
        ld hl,ATTR
        ld bc,(LEN)
        inc bc
.l:     ld a,(hl)
        cp DEFATT
        ret nz
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,.l
        ret

; ---- writing in pieces ----------------------------------------------------------------------------------------------
; HL = name: opened. Carry = could not
oopen:  push hl
        ld hl,0
        ld (OPTR),hl
        xor a
        ld (OERR),a
        ld (PSCOL),a
        pop hl
        jp K_WOPEN
; A = a byte. Keeps BC, DE, HL.
oput:   push hl
        push de
        push bc
        ld hl,(OPTR)
        ld de,PSB
        add hl,de
        ld (hl),a
        ld hl,(OPTR)
        inc hl
        ld (OPTR),hl
        ld a,l
        cp PSBN
        call z,oflush
        pop bc
        pop de
        pop hl
        ret
oflush: ld bc,(OPTR)
        ld hl,0
        ld (OPTR),hl
        ld a,b
        or c
        ret z
        ld a,(OERR)
        or a
        ret nz
        ld de,PSB
        call K_WRITE
        ret nc
        ld a,1
        ld (OERR),a
        ret
; carry = something failed
oclose: call oflush
        call K_WCLOSE
        ret c
        ld a,(OERR)
        or a
        ret z
        scf
        ret
; HL = a zero-ended string: written
ostr:   ld a,(hl)
        or a
        ret z
        call oput
        inc hl
        jr ostr

; the document to NAME. Z = saved, with everything in it
save:   ld hl,NAME
        call fd_find
        cp 1
        ld hl,m_nocard
        jp z,.say
        ld a,(EOL)
        ld (SEOL),a
        ld hl,NAME
        ld de,s_wri
        call isext
        jp nz,.txt
        ld hl,s_magic
        ld de,HEAD
        ld bc,4
        ldir
        ld a,(PAGE)
        ld (HEAD+4),a
        xor a
        ld (HEAD+5),a
        ld hl,(LEN)
        ld (HEAD+6),hl
        ld hl,NAME
        call K_WOPEN
        jp c,.fail
        ld de,HEAD
        ld bc,8
        call K_WRITE
        jp c,.fail
        ld de,TEXT
        ld bc,(LEN)
        call K_WRITE
        jp c,.fail
        ld de,ATTR
        ld bc,(LEN)
        inc bc
        call K_WRITE
        jp c,.fail
        call K_WCLOSE
        jp c,.fail
        jr .saved
.txt:   ld a,(EOL)              ; CR LF that would not open again: LF
        cp 2
        jr nz,.open
        ld hl,TEXT
        ld bc,(LEN)
        ld de,(LEN)
.n:     ld a,b
        or c
        jr z,.counted
        ld a,(hl)
        cp CR
        jr nz,.n1
        inc de
.n1:    inc hl
        dec bc
        jr .n
.counted:
        ld hl,ROOM
        or a
        sbc hl,de
        jr nc,.open
        xor a
        ld (SEOL),a
.open:  ld hl,NAME
        call oopen
        jr c,.fail
        ld hl,TEXT
        ld bc,(LEN)
.c:     ld a,b
        or c
        jr z,.end
        ld a,(hl)
        cp CR
        jr nz,.put
        ld a,(SEOL)
        cp 1
        ld a,CR
        jr z,.put
        ld a,(SEOL)
        cp 2
        ld a,LF
        jr nz,.put
        ld a,CR
        call oput
        ld a,LF
.put:   call oput
        inc hl
        dec bc
        jr .c
.end:   call oclose
        jr c,.fail
        call plaindoc
        jr z,.saved
        call setdirty           ; written, but the styles are only here: still changed
        ld hl,m_lost
        jr .say
.saved: xor a
        ld (DIRTY),a
        call retitle
        ld hl,EOL
        ld a,(SEOL)
        cp (hl)
        ld hl,m_saved
        jr z,.said
        ld hl,m_lfsave
.said:  ld (MSG),hl
        xor a
        ret
.fail:  ld hl,m_nosave
.say:   ld (MSG),hl
        or 1
        ret

; ---- printing -----------------------------------------------------------------------------------------------------
; NAME.PS from NAME; the kernel writes the PostScript (K_PRINT)
psname: ld hl,NAME
        ld a,(hl)
        or a
        jr nz,.n
        ld hl,s_untitled8
.n:     ld de,PSNAME
        ld b,8
.c:     ld a,(hl)
        or a
        jr z,.e
        cp "."
        jr z,.e
        ld (de),a
        inc hl
        inc de
        djnz .c
.e:     ld hl,s_ps
        jp ui_cat

print:  call psname
        ld hl,PSNAME            ; never over the text's own file
        ld de,NAME
.same:  ld a,(de)
        cp (hl)
        jr nz,.other
        inc hl
        inc de
        or a
        jr nz,.same
        ld hl,m_psself
        ld (MSG),hl
        jp alert
.other: ld a,(PAGE)             ; the paper: a radio button each
        ld (pb_a4),a
        xor 1
        ld (pb_letter),a
        ld hl,s_printto
        ld de,QBUF
        call ui_cat
        ld hl,PSNAME
        call ui_cat
        ld a,4
        ld hl,printbox
        jp box
; Print was chosen in that box
.chosen:ld a,(pb_a4)
        call c_page
        ld hl,PSNAME
        call fd_find
        or a
        jr nz,.go
        ld hl,s_replace         ; there already: ask
        call qline
        ld a,3
        ld hl,repbox
        jp box
.go:    ld hl,(LEN)
        ld (PBLOCK+6),hl
        ld a,(PAGE)
        ld (PBLOCK+8),a
        ld hl,PSNAME
        ld (PBLOCK),hl
        ld hl,TEXT
        ld (PBLOCK+2),hl
        ld hl,ATTR
        ld (PBLOCK+4),hl
        ld hl,PBLOCK
        call K_PRINT
        jp c,.fail
        ld hl,s_printed
        ld de,STMSG
        call ui_cat
        ld hl,PSNAME
        call ui_cat
        ld hl,STMSG
        ld (MSG),hl
        ld hl,$FFFF
        ld (STSIG+6),hl
        ret
.fail:  ld hl,m_noprint
        ld (MSG),hl
        call update
        jp alert
; "HL NAME.PS?" for the box
qline:  ld de,QBUF
        call ui_cat
        ld hl,PSNAME
        call ui_cat
        ld hl,s_q
        jp ui_cat

; ---- what the menus, the toolbar and the keys ask for ---------------------------------------------------------------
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
        ld a,2
        ld hl,askbox
; a dialog: A = the MODE that waits for its answer, HL = its block
box:    ld (MODE),a
        xor a
        ld (DRAGON),a
        call K_DIALOG
        ret nc
; a box could not be had (another is up): nothing is asked, nothing done
refused:xor a
        ld (MODE),a
        ld (PEND),a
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
        ld a,5
        ld hl,alertbox
        jr box
openlist:
        ld a,1
        ld (MODE),a
        xor a
        ld (DRAGON),a
        ld (PEND),a
        ld (UKIND),a
        ld hl,s_wri
        ld de,NAME
        ld bc,0                 ; (A = 0: Open)
        call K_FILEBOX
        jr c,refused
        ret
do_save:ld a,(NAME)
        or a
        jr z,do_saveas
        ld hl,NAME              ; styles in a file that is not .WRI would be lost: ask for a name
        ld de,s_wri
        call isext
        jr z,.go
        call plaindoc
        jr nz,do_saveas
.go:    call save
        call update
        jp alert
do_saveas:
        xor a                   ; (the list takes Undo's room)
        ld (UKIND),a
        inc a
        ld (MODE),a
        ld hl,NAME              ; the name offered
        ld a,(hl)
        or a
        ld de,s_newname
        jr z,.open
        ld de,PSNAME
        ld bc,13
        ldir
        call plaindoc
        jr z,.asis
        ld hl,PSNAME
        ld de,s_wri
        call isext
        jr z,.asis
        ld hl,PSNAME             ; styled: NAME.WRI
.dot:   ld a,(hl)
        or a
        jr z,.add
        inc hl
        cp "."
        jr nz,.dot
        jr .ext
.add:   ld (hl),"."
        inc hl
.ext:   ex de,hl
        ld hl,s_wri
        ld bc,4
        ldir
.asis:  ld de,PSNAME
.open:  ld a,1
        ld hl,s_wri
        ld bc,NAME              ; only the file that was opened is "the same file": a suggested name asks before replacing
        call K_FILEBOX
        jp c,refused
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
        ld hl,NAME
        ld de,s_wri
        call isext
        jr z,.sv
        call plaindoc
        jr nz,.as
.sv:    call save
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
        jp shut
.as:    ld a,(PEND)             ; Save As first, then on
        push af
        call do_saveas
        pop af
        ld (PEND),a
        ret
.fail:  call .cancel
        jp alert
.cancel:xor a
        ld (PEND),a
        ld (MODE),a
        jp repaint

shut:   xor a
        ld (MODE),a
        call K_ASKCLOSE
        jp K_CLOSE
closing:ld a,(DIRTY)
        or a
        jr z,shut
        ld a,3
        jp ask

; all of the window again, and what it shows remembered
repaint:ld hl,$FFFF
        ld (STSIG+6),hl
        ld (SBSIG),hl
        ld (TBSIG),hl
        ld a,(MODE)
        or a
        jr nz,.all
        call keeptop
        call effect
        ld hl,(EFF)
        ld a,(PAGE)
        add a,a
        or h
        ld h,a
        ld (TBSIG),hl
        call allsigs
.all:   ld ix,(WINP)
        ld c,(ix+WIN_H)
        dec c
        ld b,12
        jp ui_band
keeptop:ld hl,(NL)              ; TOP inside the text
        dec hl
        ld de,(TOP)
        or a
        sbc hl,de
        ret nc
        ld hl,0
        ld (TOP),hl
        jp visible

; A = a command (a menu's code)
do_cmd: ld e,a
        ld a,(MODE)
        or a
        ret nz
        ld a,e
        dec a
        cp NCMD
        ret nc
        add a,a
        ld l,a
        ld h,0
        ld de,cmds
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        jp (hl)
cmds:   dw do_new, do_open, do_save, do_saveas, c_print, c_letter, c_a4, c_undo, c_cut, c_copy, c_paste, c_all
        dw c_bold, c_ital, c_uline, c_left, c_centre, c_right, c_s0, c_s1, c_s2, c_s3, c_bigger, c_smaller
c_print:call print
        jp update
c_letter:
        xor a
        jr c_page
c_a4:   ld a,1
c_page: ld hl,PAGE
        cp (hl)
        ret z
        ld (hl),a
        call setdirty
        call repaint
        jp update
c_undo: call undo
        jp update
c_cut:  call cut
        jp update
c_copy: call copy
        jp update
c_paste:call paste
        jp update
c_all:  ld hl,0
        ld (ANCH),hl
        ld hl,(LEN)
        ld (CUR),hl
        ld a,1
        ld (SELON),a
        call visible
        jp update
c_bold: ld c,F_BOLD
        jr toggle
c_ital: ld c,F_ITALIC
        jr toggle
c_uline:ld c,F_ULINE
toggle: push bc
        call effect
        pop bc
        ld a,(EFF)
        and c
        ld b,0
        jr nz,.off
        ld b,c
.off:   ld a,c
        cpl
        ld c,a
        call setsty
        jp update
c_left: xor a
        jr c_align
c_centre:
        ld a,$20
        jr c_align
c_right:ld a,$40
c_align:call setalign
        jp update
c_s0:   ld b,0
        jr c_size
c_s1:   ld b,1
        jr c_size
c_s2:   ld b,2
        jr c_size
c_s3:   ld b,3
c_size: ld c,$FC
        call setsty
        jp update
c_bigger:
        call effect
        ld a,(EFF)
        and 3
        cp 3
        ret z
        inc a
        ld b,a
        jr c_size
c_smaller:
        call effect
        ld a,(EFF)
        and 3
        ret z
        dec a
        ld b,a
        jr c_size

; ---- the menus ------------------------------------------------------------------------------------------------------
; greyed where there is nothing to do, ticked where the caret or the selection stands
flags:  ld a,(MODE)
        or a
        jr z,.edit
        ld hl,t_all
        ld b,NCMD-2
.g:     ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,1
        ld (de),a
        djnz .g
        ret
.edit:  ld hl,t_all
        ld b,NCMD-2
.z:     ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        xor a
        ld (de),a
        djnz .z
        ld a,(UKIND)
        or a
        ld a,1
        jr z,.u
        xor a
.u:     ld (f_undo),a
        call range
        ld a,1
        jr z,.s
        xor a
.s:     ld (f_cut),a
        ld (f_copy),a
        ld hl,ONE
        ld bc,1
        call K_CLIPGET
        ld a,b
        or c
        jr nz,.p
        inc a
        ld (f_paste),a
.p:     ld a,(PAGE)
        or a
        ld a,2
        jr z,.pl
        ld (f_a4),a
        jr .st
.pl:    ld (f_letter),a
.st:    ld a,(EFF)
        ld c,a
        ld a,2
        bit 2,c
        jr z,.nb
        ld (f_bold),a
.nb:    bit 4,c
        jr z,.ni
        ld (f_ital),a
.ni:    bit 3,c
        jr z,.nu
        ld (f_uline),a
.nu:    ld a,c
        and ALMASK
        ld hl,f_left
        jr z,.al
        cp $20
        ld hl,f_centre
        jr z,.al
        ld hl,f_right
.al:    ld (hl),2
        ld a,(EFFMIX)
        or a
        ret nz
        ld a,c
        and 3
        ld hl,f_s0
        or a
        jr z,.sz
        ld hl,f_s1
        dec a
        jr z,.sz
        ld hl,f_s2
        dec a
        jr z,.sz
        ld hl,f_s3
.sz:    ld (hl),2
        ret
t_all:  dw f_new, f_open, f_save, f_as, f_print, f_letter, f_a4, f_undo, f_cut, f_copy, f_paste, f_all
        dw f_bold, f_ital, f_uline, f_left, f_centre, f_right, f_s0, f_s1, f_s2, f_s3

        MACRO MI code, flag, text
        db code
flag:   db 0, .e-.s
.s:     db text
.e:
        ENDM
        MACRO MD
        db 0,0,0
        ENDM

menus:  db 4
        db 4,"File" : db 8
        MI 1, f_new, "New   (Ctrl N)"
        MI 2, f_open, "Open...   (Ctrl O)"
        MI 3, f_save, "Save   (Ctrl S)"
        MI 4, f_as, "Save As..."
        MI 5, f_print, "Print to .PS   (Ctrl P)"
        MD
        MI 6, f_letter, "Letter paper"
        MI 7, f_a4, "A4 paper"
        db 4,"Edit" : db 6
        MI 8, f_undo, "Undo   (Ctrl Z)"
        MD
        MI 9, f_cut, "Cut   (Ctrl X)"
        MI 10, f_copy, "Copy   (Ctrl C)"
        MI 11, f_paste, "Paste   (Ctrl V)"
        MI 12, f_all, "Select All   (Ctrl A)"
        db 5,"Style" : db 7
        MI 13, f_bold, "Bold   (Ctrl B)"
        MI 14, f_ital, "Italic   (Ctrl I)"
        MI 15, f_uline, "Underline   (Ctrl U)"
        MD
        MI 16, f_left, "Left   (Ctrl L)"
        MI 17, f_centre, "Centred   (Ctrl E)"
        MI 18, f_right, "Right   (Ctrl R)"
        db 4,"Size" : db 4
        MI 19, f_s0, "Small  12   (Ctrl K smaller)"
        MI 20, f_s1, "Medium  16"
        MI 21, f_s2, "Large  24"
        MI 22, f_s3, "Huge  32   (Ctrl G bigger)"

; ---- keys -----------------------------------------------------------------------------------------------------------
key:    ld (WINP),ix
        ld (UI_WIN),ix
        ld c,a
        cp KEY_DIALOG
        jp z,dialog
        ld a,(MODE)             ; a box asked for: its answer is all that counts
        or a
        ret nz
        ld a,c
        cp KEY_CLOSE
        jr nz,.open
        call closing
        jp flags
.open:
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
        jr nc,.nm
        call move
        jp done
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
        jr done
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
done:   call update
        jp flags
key.cmd:call do_cmd
        jp flags
; right Ctrl + letter: the menu's code
ctrls:  db "n"-96,1, "o"-96,2, "s"-96,3, "p"-96,5, "z"-96,8, "x"-96,9, "c"-96,10, "v"-96,11, "a"-96,12
        db "b"-96,13, "i"-96,14, "u"-96,15, "l"-96,16, "e"-96,17, "r"-96,18, "g"-96,23, "k"-96,24, 0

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
        jp .set
.n3:    cp KEY_END
        jr nz,.updown
        ld hl,(CL)
        ld bc,32000
        call posat
        ex de,hl
        jp .set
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
        push bc
        call rows
        pop bc
        ld a,(NR)
        dec a
        jr nz,.pg
        inc a
.pg:    ld e,a
        ld d,0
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
        call endrun
        call cursty
        jp visible
; a move ends a run of typing
endrun: ld a,(UKIND)
        or a
        ret z
        cp 4
        ret z
        ld a,3
        ld (UKIND),a
        ret

; ---- the pointer ----------------------------------------------------------------------------------------------------
click:  call K_MOUSE            ; HL = x, B = y in the window
        ld a,b
        cp TBY
        ret c
        cp TY-1
        jp c,toolclick
        cp TY
        ret c
        ld c,a
        ld a,(AREAH)
        add a,TY
        cp c
        ret c
        ret z
        ld ix,(WINP)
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
.text:  push hl
        push bc
        call rows
        pop bc
        pop hl
        call .pos               ; DE = the position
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
        call endrun
        bit 1,c                 ; with CAPS SHIFT: the selection to here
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
.end:   call cursty
        jp done
; HL = x, C = y in the window (in the text's room): DE = the position
.pos:   ld de,-TX
        add hl,de
        bit 7,h
        jr z,.x
        ld hl,0
.x:     push hl
        ld a,c                  ; the row at C: the last that starts above it
        ld (TMP),a
        ld a,TY
        ld (TMP+1),a
        ld hl,(TOP)
        ld a,(NR)
        ld b,a
.row:   push bc
        push hl
        call lineh
        ld hl,TMP+1
        add a,(hl)
        ld (hl),a
        ld c,a
        pop hl
        ld a,(TMP)
        cp c
        pop bc
        jr c,.l
        inc hl
        djnz .row
        dec hl                  ; under the last: the last
.l:     pop bc
        ld de,(NL)
        or a
        sbc hl,de
        add hl,de
        jr c,.in
        ld hl,(NL)
        dec hl
.in:    jp posat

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
        ld bc,TEXT
        add hl,bc
        ld a,(hl)
        pop hl
        cp 33
        ret

; A = units down the scroll bar: that part of the text
scrollto:
        ld l,a
        ld h,0
        ld a,(AREAH)
        ld c,a
        ld b,0
        ld de,(NL)
        call ui_muldiv          ; the line there
        push hl
        call rows
        pop hl
        ld a,(NR)
        srl a
        ld e,a
        ld d,0
        or a
        sbc hl,de               ; in the middle
        jr nc,.lo
        ld hl,0
.lo:    push hl
        call lasttop
        pop de
        call umin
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
        ld a,(AREAH)
        add a,TY
        cp c
        jr c,.below
        jr z,.below
        jr .here
.below: push hl                 ; below the text: on by a line
        call lasttop
        ex de,hl
        ld hl,(TOP)
        or a
        sbc hl,de
        jr nc,.b1
        ld hl,(TOP)
        inc hl
        ld (TOP),hl
.b1:    ld a,(AREAH)
        add a,TY-1
        ld c,a
        pop hl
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
.here:  push hl
        push bc
        call rows
        pop bc
        pop hl
        call click.pos
        ld hl,(CUR)
        or a
        sbc hl,de
        jr z,.same
        ld (CUR),de
        ld a,1
        ld (SELON),a
        ld a,255
        ld (CLICKT),a
        call cursty
.same:  jp update

; ---- the toolbar ----------------------------------------------------------------------------------------------------
; the buttons: x, width, command, kind (0 size, 1 bold/italic/underline, 2 alignment), its value
NTOOL   equ 10
tools_: db 6,22,19,0,0,  29,22,20,0,1,  52,22,21,0,2,  75,22,22,0,3
        db 105,18,13,1,F_BOLD,  124,18,14,1,F_ITALIC,  143,18,15,1,F_ULINE
        db 169,24,16,2,0,  194,24,17,2,$20,  219,24,18,2,$40
toolclick:
        ld a,h
        or a
        ret nz
        ld ix,tools_
        ld b,NTOOL
.l:     ld a,l
        sub (ix+0)
        jr c,.n
        cp (ix+1)
        jr c,.hit
.n:     ld de,5
        add ix,de
        djnz .l
        ret
.hit:   ld a,(ix+2)
        call do_cmd
        jp flags

toolbar:ld ix,(WINP)            ; its ground
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld hl,1
        ld c,TBY
        ld b,TY-TBY-1
        ld a,14
        call ui_fill
        ld ix,(WINP)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld hl,1
        ld c,TY-1
        ld b,1
        ld a,5
        call ui_fill
        xor a
        ld (RI),a
.b:     ld a,(RI)
        call toolone
        ld hl,RI
        inc (hl)
        ld a,(hl)
        cp NTOOL
        jr c,.b
        ld ix,(WINP)            ; the paper's name at the right, where there is room
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,300
        or a
        sbc hl,de
        ret c
        ld de,300-48
        add hl,de
        ld a,(PAGE)
        or a
        ld de,s_letter
        jr z,.pg
        ld de,s_a4
.pg:    ld c,TBY+3
        ld a,F_BARE
        jp tooltext
; DE = a zero-ended string, HL = x, C = y in the window, A = font: drawn
tooltext:
        ld (TMP),a
        push de
        call ui_at
        pop de
        ld (GA+4),de
        ld b,0
.n:     ld a,(de)
        or a
        jr z,.got
        inc de
        inc b
        jr .n
.got:   ld a,b
        ld (GA+6),a
        ld a,(TMP)
        jp G_FTEXT

; A = a button
toolone:ld l,a
        add a,a
        add a,a
        add a,l
        ld l,a
        ld h,0
        ld de,tools_
        add hl,de
        ld a,(hl)               ; x
        ld (RN),a
        inc hl
        ld a,(hl)
        ld (RF),a               ; width
        inc hl
        inc hl
        ld c,(hl)               ; kind
        inc hl
        ld b,(hl)               ; value
        xor a
        ld (RSEL),a
        ld a,c
        or a
        jr nz,.k1
        ld a,(EFFMIX)
        or a
        jr nz,.draw
        ld a,(EFF)
        and 3
        cp b
        jr nz,.draw
        jr .on
.k1:    dec a
        jr nz,.k2
        ld a,(EFF)
        and b
        jr z,.draw
        jr .on
.k2:    ld a,(EFF)
        and ALMASK
        cp b
        jr nz,.draw
.on:    ld a,F_INVERSE
        ld (RSEL),a
.draw:  push bc
        ld a,(RSEL)
        or a
        ld a,15
        jr z,.bg
        ld a,8
.bg:    ld (RH),a
        ld a,(RN)
        ld l,a
        ld h,0
        ld a,(RF)
        ld e,a
        ld d,0
        ld c,TBY+1
        ld b,9
        ld a,(RH)
        call ui_fill
        ld a,(RN)
        ld l,a
        ld h,0
        ld a,(RF)
        ld e,a
        ld d,0
        ld c,TBY+1
        ld b,9
        ld a,5
        call ui_frame
        pop bc
        ld a,c
        cp 2
        jr z,.lines
        or a
        jr nz,.letter
        ld a,b                  ; a size: its points
        add a,a
        add a,b                 ; x3
        ld l,a
        ld h,0
        ld de,s_sizes
        add hl,de
        ex de,hl
        ld a,(RN)
        add a,5
        ld l,a
        ld h,0
        ld c,TBY+3
        ld a,(RSEL)
        or F_BARE
        jp tooltext
.letter:ld a,b                  ; B, I, U in their own styles
        ld de,s_b
        cp F_BOLD
        jr z,.lt
        ld de,s_i
        cp F_ITALIC
        jr z,.lt
        ld de,s_u
.lt:    ld c,a
        ld a,(RN)
        add a,6
        ld l,a
        ld h,0
        ld a,(RSEL)
        or F_BARE
        or c
        ld c,TBY+3
        jp tooltext
.lines: ld a,b                  ; four little lines, placed as the alignment places them
        ld (RK),a
        ld a,(RSEL)
        or a
        ld a,0
        jr z,.col
        ld a,15
.col:   call G_SETCOL
        ld b,0
.ln:    push bc
        ld a,b
        and 1
        ld c,14
        jr z,.wd
        ld c,8
.wd:    ld a,(RK)
        or a
        ld e,5                  ; left
        jr z,.x
        cp $20
        jr z,.mid
        ld a,19
        sub c
        ld e,a
        jr .x
.mid:   ld a,24
        sub c
        rrca
        and 127
        ld e,a
.x:     ld a,(RN)
        add a,e
        ld l,a
        ld h,0
        ld a,c
        ld (GA+4),a
        xor a
        ld (GA+5),a
        ld ix,(WINP)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,TBY+3
        ld l,a
        ld h,0
        add hl,hl
        ld a,b
        add a,a
        add a,b                 ; 3 lines apart
        ld e,a
        ld d,0
        add hl,de
        ld (GA+2),hl
        ld hl,2
        ld (GA+6),hl
        call G_FILLN
        pop bc
        inc b
        ld a,b
        cp 4
        jr c,.ln
        ret

; ---- the other two states -------------------------------------------------------------------------------------------
; the boxes' answers
dialog: call K_DLGSEL
        ld c,a
        ld a,(MODE)
        cp 1
        jr z,fbdone
        cp 2
        jr nz,.n2
        ld a,c
        call askdone
        jp flags
.n2:    ld b,a
        xor a
        ld (MODE),a
        push bc
        call repaint
        pop bc
        ld a,c
        dec a                   ; the second button: Replace, Print
        jr nz,.done
        ld a,b
        cp 3
        jr z,.rep
        cp 4
        jr nz,.done
        call print.chosen
        jr .done
.rep:   call print.go
.done:  jp flags

; C = the file box's: 1 a name, 2 cancelled
fbdone: xor a
        ld (MODE),a
        push bc
        call layout0            ; the list was over the lines
        pop bc
        ld a,c
        dec a
        jr nz,.cancel
        ld a,(FD_MODE)
        or a
        jr nz,.save
        call load
        call layout0            ; (fd_find wrote over its own part)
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
        jr z,.new
        dec a
        jr z,.open
        call shut
        jp flags
.new:   call newdoc
        jr .back
.open:  call openlist
        jp flags

.failed:ld hl,(MSG)             ; (saved as text, styles lost: the file is there, the name stays)
        ld de,m_lost
        or a
        sbc hl,de
        jr z,.keep
        ld hl,STBUF
        call setname
.keep:  call retitle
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
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,(LASTW)
        or a
        sbc hl,de
        jr nz,.size
        ld a,(LASTH)
        cp (ix+WIN_H)
        jr z,.same
.size:  call measure
        ld a,(MODE)
        cp 1
        jr z,.r                 ; (the list is over the lines: laid out when it goes)
        call layout0
        ld a,(MODE)
        or a
        call z,visible
.r:     call repaint
.same:  ld a,(CLICKT)
        inc a
        jr z,.ct
        ld (CLICKT),a
.ct:
        ld a,(MODE)
        or a
        jp nz,flags
        ld a,(DRAGON)
        or a
        call nz,drag
        ld a,(WDIRTY)           ; the words are counted when typing pauses (not at every letter)
        or a
        jr z,.nw
        xor a
        ld (WDIRTY),a
        ld a,12
        ld (WWAIT),a
        jp flags
.nw:    ld hl,WWAIT
        ld a,(hl)
        or a
        jr z,.f
        dec (hl)
        jr nz,.f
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
        ld a,(AREAH)
        add a,TY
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
        ld a,(MODE)             ; the file box lists over the lines: nothing to paint from while it is up (nothing is
        cp 1                    ; painted then, but for the tests' K_PAINTALL)
        jr nz,.d
        ld a,(FD_ON)
        or a
        ret nz
.d:     call findcl
        call rows
        call K_PAINTING         ; B to C of the screen: from the window's top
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
        ld a,TY                 ; A = the row's top
        ld (RY),a
        xor a
        ld (RI),a
.r:     ld a,(RI)
        ld hl,NR
        cp (hl)
        jr nc,.bar
        ld l,a
        ld h,0
        ld de,(TOP)
        add hl,de
        call lineh
        ld c,a
        ld a,(RY)
        ld b,a                  ; B = its top, C = its height
        add a,c
        ld (RY),a
        ld hl,PY0
        cp (hl)
        jr c,.skip              ; wholly above what is painted
        jr z,.skip
        ld a,(PY1)
        cp b
        jr c,.bar               ; and below it: so are the rest
        jr z,.bar
        ld a,(RY)
        push af
        call drawrow
        pop af
        ld (RY),a
.skip:  ld hl,RI
        inc (hl)
        jr .r
.bar:   ld hl,(NL)
        ld (UI_TOTAL),hl
        ld hl,(TOP)
        ld (UI_FIRST),hl
        call lasttop
        ex de,hl
        ld hl,(NL)
        or a
        sbc hl,de
        ld (UI_SHOWN),hl
        ld ix,(WINP)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld de,-10
        add hl,de
        ld a,(AREAH)
        ld b,a
        ld c,TY
        call ui_bar
        call toolbar
        ; the status line
        ld ix,(WINP)
        ld a,(ix+WIN_H)
        sub STH
        ld c,a
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld hl,1
        ld b,STH-1
        ld a,15
        call ui_fill
        ld ix,(WINP)
        ld a,(ix+WIN_H)
        sub STH
        ld c,a
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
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
        ld hl,8
        ld de,STBUF
        call ui_text
        ld (CNT),hl
        ld hl,(MSG)
        ld a,h
        or l
        ret z
        ld (GA+4),hl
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
        ex de,hl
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

; STBUF = "Ln 1, Col 1    0 words"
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
        jp ui_cat

; row RI
drawrow:call rowinfo
        ld hl,(RLINE)
        call xstart
        ld (RX),bc
        ; the selection's ground
        ld hl,(RBB)
        ld de,(RAA)
        or a
        sbc hl,de
        jr z,.text
        ld de,(RST)
        ld bc,(RAA)
        ld a,b                  ; (a return counts no width)
        or c
        ld hl,0
        jr z,.a
        call widths
.a:     ld bc,(RX)
        add hl,bc
        push hl                 ; its left
        ld de,(RST)
        ld bc,(RBB)
        ld hl,(RLN)             ; to the text's end at most
        or a
        sbc hl,bc
        jr nc,.in
        ld bc,(RLN)
.in:    call widths
        ld bc,(RX)
        add hl,bc
        ld de,(RBB)             ; the return chosen too: a small box for it
        push hl
        ld hl,(RLN)
        or a
        sbc hl,de
        pop hl
        jr nc,.w
        ld de,6
        add hl,de
.w:     pop de                  ; DE = left, HL = right
        or a
        sbc hl,de
        jr z,.text
        push hl                 ; width
        ld hl,TX
        add hl,de
        pop de
        ld a,(RY)
        ld c,a
        ld a,(RH)
        ld b,a
        ld a,8
        call ui_fill
.text:  ld hl,0
        ld (RK),hl
        ; runs of one style, in or out of the selection
.run:   ld hl,(RK)
        ld de,(RLN)
        or a
        sbc hl,de
        jp nc,.caret
        ld hl,(RK)
        call .style             ; A = style and F_INVERSE
        ld (RF),a
        ld a,1
        ld (RN),a
.more:  ld hl,(RK)
        ld a,(RN)
        ld e,a
        ld d,0
        add hl,de
        ld de,(RLN)
        or a
        sbc hl,de
        add hl,de
        jr nc,.go
        call .style
        ld hl,RF
        cp (hl)
        jr nz,.go
        ld hl,RN
        inc (hl)
        ld a,(hl)
        cp 250
        jr c,.more
.go:    ld hl,(RST)
        ld de,(RK)
        add hl,de
        ld de,TEXT
        add hl,de
        ld (GA+4),hl
        ld a,(RN)
        ld (GA+6),a
        ld ix,(WINP)
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld de,TX
        add hl,de
        ld de,(RX)
        add hl,de
        ld (GA),hl
        ; the letters' foot on the line's: down by (line's ascent - theirs + 1) / 2 units
        ld a,(RH)               ; (units to size: 6 8 12 16)
        cp 8
        ld c,0
        jr c,.s0
        inc c
        cp 12
        jr c,.s0
        inc c
        cp 16
        jr c,.s0
        inc c
.s0:    ld b,0
        ld hl,t_asc
        add hl,bc
        ld a,(RF)
        and 3
        ld c,a
        ld a,(hl)
        ld hl,t_asc
        add hl,bc
        sub (hl)
        inc a
        srl a
        ld hl,RY
        add a,(hl)
        add a,(ix+WIN_Y)
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld a,(RF)
        or F_BARE
        call G_FTEXT            ; HL = the x after
        ld ix,(WINP)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        or a
        sbc hl,de
        ld de,-TX
        add hl,de
        ld (RX),hl
        ld hl,(RK)
        ld a,(RN)
        ld e,a
        ld d,0
        add hl,de
        ld (RK),hl
        jp .run
.caret: ld hl,(RLINE)
        ld de,(CL)
        or a
        sbc hl,de
        ret nz
        ld hl,(CUR)
        call xof
        ld de,TX-1
        add hl,de
        ld a,(RY)
        ld c,a
        ld a,(RH)
        ld b,a
        ld de,2
        ld a,0
        jp ui_fill
; HL = a character of the row: A = its style, with F_INVERSE if it is chosen
.style: push hl
        ld de,(RST)
        add hl,de
        ld de,ATTR
        add hl,de
        ld a,(hl)
        and STYMASK
        ld c,a
        pop hl
        ld de,(RAA)
        or a
        sbc hl,de
        add hl,de
        jr c,.no
        ld de,(RBB)
        or a
        sbc hl,de
        jr nc,.no
        ld a,c
        or F_INVERSE
        ret
.no:    ld a,c
        ret

s_untitled: db "Untitled",0
s_untitled8:db "UNTITLED",0
s_star:     db " *",0
s_wri:      db "WRI",0
s_ps:       db ".PS",0
s_magic:    db "WRI1",0
s_newname:  db "DOC.WRI",0
s_replace:  db "Replace ",0
s_breplace: db "Replace",0
s_ln:       db "Ln ",0
s_col:      db ", Col ",0
s_gap:      db "    ",0
s_words:    db " words",0
s_letter:   db "Letter",0
s_a4:       db "A4",0
s_sizes:    db "12",0, "16",0, "24",0, "32",0
s_b:        db "B",0
s_i:        db "I",0
s_u:        db "U",0
s_ask:      db "Save the changes to ",0
s_q:        db "?",0
s_bsave:    db "Save",0
s_bdont:    db "Don't save",0
s_bcancel:  db "Cancel",0
s_bok:      db "OK",0
s_lost:     db "Changes not saved are lost.",0
s_printto:  db "Print to ",0
s_bprint:   db "Print",0
s_pletter:  db "Letter paper",0
s_pa4:      db "A4 paper",0
; the boxes (docs/PROGRAMS.md)
askbox:     dw 360
            db 2+128 : dw QBUF, s_lost
            db 3,2,1 : dw s_bdont, s_bcancel, s_bsave
            db 0, 0
repbox:     dw 300
            db 1+128 : dw QBUF
            db 2,1,0 : dw s_bcancel, s_breplace
            db 0, 0
printbox:   dw 300
            db 1 : dw QBUF
            db 2,1,0 : dw s_bcancel, s_bprint
            db 2
            db 1
pb_letter:  db 1 : dw s_pletter
            db 1
pb_a4:      db 0 : dw s_pa4
            db 0
alertbox:   dw 340
            db 1+128
al_line:    dw 0
            db 1,0,0 : dw s_bok
            db 0, 0
s_printed:  db "Printed to ",0
m_saved:    db "Saved",0
m_opened:   db "Opened",0
m_copied:   db "Copied",0
m_full:     db "The text is full (4000)",0
m_lines:    db "Too many lines",0
m_noundo:   db "Too long to Undo",0
m_lfsave:   db "Saved with LF: CR LF too big",0
m_fail:                             ; (these are also said in a box)
m_nocard:   db "No card",0
m_lost_read:db "Read failed: text lost",0
m_notfound: db "Not found",0
m_big:      db "Too big to open",0
m_notwri:   db "Not a Write file",0
m_read:     db "Cannot read the card",0
m_nosave:   db "Not saved: card full or locked",0
m_psself:   db "Not printed: this file is the .PS",0
m_noprint:  db "Not printed: card full or locked",0
m_lost:     db "Saved as text: styles not kept",0
m_fail_end:

codeend:
UMAX    equ 1024                ; the most an Undo can put back (characters, or styles)
UNDOT   equ codeend             ; their text, after the code
UNDOA   equ UNDOT+UMAX          ; and styles
        ASSERT UNDOA+UMAX <= HDR
        ASSERT 2048+2*UMAX >= MAX       ; (stash)
        DISPLAY "write: code to ",/H,codeend

        ds $C000-$,0
        SAVEBIN OUT,$8000,$4000
