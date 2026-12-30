; Write, a program for the desktop (docs/API7.md, "Write"): a word processor. api.inc only; API 14.
; - Four sizes, bold, italic, underline by character; left, centred, right by paragraph. Words wrap at the window's width.
; - Menus File, Edit, Style, Size, ticks showing where the caret (or the selection) stands; a toolbar with the same.
; - With right Ctrl: N new, O open, S save, P print, Z undo, X cut, C copy, V paste, A select all, B bold, I italic,
;   U underline, L left, E centred, R right, G bigger, K smaller. Selecting, arrows and pages as in Notepad.
; - Any byte of a .TXT is kept; what is no character shows as a space.
; - A text of up to 32,000 characters. A character is a byte and a style (an index: font, size, bold, underline,
;   italic); a return's byte is an index of a ruler (its mark's style, alignment; later margins, tabs, spacing).
; - Files NAME.WRI: "WRI2" (docs/API7.md), or an older "WRI1", read but no longer written. A file that begins with either
;   opens as one, whatever its name; any other opens as plain text. Only NAME.WRI is saved in Write's form; any other
;   name is saved as text (with styles, Save offers NAME.WRI).
; - Print writes NAME.PS: PostScript in Helvetica that lays the paragraphs out itself on Letter or A4.
;
; Memory (docs/LOADING.md, "LX"): this resident core is in slot 4 ($8000-$9FFF). Slot 5 shows the base image's other
; half (files, boxes, printing) or a code page (the commands, clipboard, pointer and the window's chrome); calls
; between go by FAR. The text, the line table, the style tables and Undo are in data pages (write/doc.asm), moved by
; DMA; none is ever shown, but the scratch page for the clipboard.
        DEVICE NOSLOT64K
        INCLUDE "api.inc"
        INCLUDE "write/equ.inc"
        IFNDEF OUT1
        DEFINE OUT1 "/dev/null"
        ENDIF

        MACRO FARC page, target
        call far
        db page : dw target
        ENDM

        org $8000
        jp init
        jp draw
        jp key
        jp tick
        db "LX", API_VER
        dw 32 : db 10, 170 : dw 448
        db title_-title
title:  db "Untitled"
title_:
        ds $8035-$,0
        db NCODE, NDATA
        dw BASE_END-$8000

        INCLUDE "filedlg.inc"

; ---- calls between slot 5's code -------------------------------------------------------------------------------------
; FARC page, target: target called with its page shown (255 = the base image's half); what was shown comes back.
; Every register and flag passes both ways.
far:    ex (sp),hl              ; HL = the page and target after the call
        push de
        push af
        ld a,(hl)
        ld (FPG),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (FTGT),de
        pop af
        pop de
        ex (sp),hl              ; HL as it was, the return address on the stack
        push af
        ld a,(FSP)              ; (deeper than the stack holds cannot be: then nothing is called)
        cp (FSTK+8)&255
        jr nz,.room
        pop af
        ret
.room:  ld a,(OVL)
        call fpush
        ld a,(FPG)
        call ovset
        pop af
        call .go
        push af
        call fpop
        call ovset
        pop af
        ret
.go:    push hl
        ld hl,(FTGT)
        ex (sp),hl
        ret
FPG:    db 0
FTGT:   dw 0
FSP:    dw FSTK
FSTK:   ds 8
fpush:  push hl
        ld hl,(FSP)
        ld (hl),a
        inc hl
        ld (FSP),hl
        pop hl
        ret
fpop:   push hl
        ld hl,(FSP)
        dec hl
        ld a,(hl)
        ld (FSP),hl
        pop hl
        ret
ovset:  push hl
        ld hl,OVL
        cp (hl)
        jr z,.x
        ld (hl),a
        push bc
        push de
        push ix
        push iy
        call K_BANK
        pop iy
        pop ix
        pop de
        pop bc
.x:     pop hl
        ret
; every call of the program starts with the base image's half shown
enter:  ld a,255
        ld (OVL),a
        ld hl,FSTK
        ld (FSP),hl
        ret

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

        INCLUDE "write/doc.asm"
        INCLUDE "write/layout.asm"
        INCLUDE "write/view.asm"
        INCLUDE "write/edit.asm"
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
.d:     call enter
        call findcl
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
        FARC 0, chrome
        ret

; ---- keys -----------------------------------------------------------------------------------------------------------
key:    ld (WINP),ix
        ld (UI_WIN),ix
        push af
        call enter
        pop af
        ld c,a
        cp KEY_DIALOG
        jp z,.dialog
        ld a,(MODE)             ; a box asked for: its answer is all that counts
        or a
        ret nz
        ld a,c
        cp KEY_CLOSE
        jr nz,.open
        FARC 255, closing
        jp .flags
.open:
        cp 2
        jp nz,.nc
        FARC 0, click
        ret
.dialog:FARC 255, dialog
        ret
.flags: FARC 0, flags
        ret
.nc:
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
        FARC 0, move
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
        jr key.flags
key.cmd:call do_cmd
        jr key.flags
; right Ctrl + letter: the menu's code
ctrls:  db "n"-96,1, "o"-96,2, "s"-96,3, "p"-96,5, "z"-96,8, "x"-96,9, "c"-96,10, "v"-96,11, "a"-96,12
        db "b"-96,13, "i"-96,14, "u"-96,15, "l"-96,16, "e"-96,17, "r"-96,18, "g"-96,23, "k"-96,24, 0


; A = a command (a menu's code)
do_cmd: ld e,a
        ld a,(MODE)
        or a
        ret nz
        ld a,e
        dec a
        cp NCMD
        ret nc
        ld l,a
        ld h,0
        ld e,l
        ld d,h
        add hl,hl
        add hl,de
        ld de,cmds
        add hl,de
        ld a,(hl)
        ld (FPG),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (FTGT),de
        ld a,(OVL)
        call fpush
        ld a,(FPG)
        call ovset
        call far.go
        call fpop
        jp ovset
        MACRO CM page, target
        db page : dw target
        ENDM
cmds:   CM 255,do_new : CM 255,do_open : CM 255,do_save : CM 255,do_saveas : CM 255,c_print : CM 255,c_letter
        CM 255,c_a4 : CM 0,c_undo : CM 0,c_cut : CM 0,c_copy : CM 0,c_paste : CM 0,c_all
        CM 0,c_bold : CM 0,c_ital : CM 0,c_uline : CM 0,c_left : CM 0,c_centre : CM 0,c_right
        CM 0,c_s0 : CM 0,c_s1 : CM 0,c_s2 : CM 0,c_s3 : CM 0,c_bigger : CM 0,c_smaller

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

; ---- every turn -----------------------------------------------------------------------------------------------------
tick:   ld (WINP),ix
        ld (UI_WIN),ix
        call enter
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
        jr z,.r                 ; (the list is up: laid out when it goes, if the width changed)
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
        jr nz,.f
        ld a,(DRAGON)
        or a
        jr z,.nd
        FARC 0, drag
.nd:    ld a,(WDIRTY)           ; the words are counted when typing pauses (not at every letter)
        or a
        jr z,.nw
        xor a
        ld (WDIRTY),a
        ld a,12
        ld (WWAIT),a
        ld hl,$FFFF
        ld (WPOS),hl
        jr .f
.nw:    ld hl,WWAIT
        ld a,(hl)
        or a
        jr z,.cnt
        dec (hl)
        jr nz,.f
        ld hl,0
        ld (WPOS),hl
        ld (WCNT),hl
        xor a
        ld (WIN_),a
.cnt:   ld hl,(WPOS)            ; counting: a piece each turn
        ld a,h
        and l
        inc a
        call nz,count
.f:     FARC 0, flags
        ret

; up to 4000 characters more, from WPOS
count:  ld de,(WPOS)
        ld hl,(LEN)
        or a
        sbc hl,de
        ld bc,4000
        sbc hl,bc
        jr nc,.n
        add hl,bc
        ld b,h
        ld c,l
.n:     ld a,b
        or c
        jr z,.end
        push bc
        call getc
        pop bc
        cp 33
        jr c,.sp
        ld a,(WIN_)
        or a
        jr nz,.on
        inc a
        ld (WIN_),a
        ld hl,(WCNT)
        inc hl
        ld (WCNT),hl
        jr .on
.sp:    xor a
        ld (WIN_),a
.on:    inc de
        dec bc
        jr .n
.end:   ld (WPOS),de
        ld hl,(LEN)
        or a
        sbc hl,de
        ret nz
        ld hl,(WCNT)
        ld (WORDS),hl
        ld hl,$FFFF
        ld (WPOS),hl
        jp status

; ---- the clipboard by way of the scratch page: shown in slot 5 from here, resident -----------------------------------
; BC = how many bytes of the scratch page's start
clip_put:
        push bc
        call scrshow
        pop bc
        ld hl,$A000
        call K_CLIPPUT
        jp scrhide
; BC = at most: BC = bytes the clipboard put there
clip_get:
        push bc
        call scrshow
        pop bc
        ld hl,$A000
        call K_CLIPGET
        push bc
        call scrhide
        pop bc
        ret
clip_endings:                   ; BC = length: CR LF and LF to CR; BC = the new length
        push bc
        call scrshow
        pop bc
        ld hl,$A000
        call K_ENDINGS
        push bc
        call scrhide
        pop bc
        ret
clip_hash:                      ; H1, H2 = the hash of the first BC
        push bc
        call scrshow
        pop bc
        ld de,$A000
        ld hl,0
        ld iy,0
        call hashon
        ld (H1),hl
        ld (H2),iy
        jp scrhide

; ---- the menus ------------------------------------------------------------------------------------------------------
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
m_full:     db "The text is full (32000)",0
m_lines:    db "Too many lines",0
m_rulers:   db "Too many paragraph styles",0
m_move:     db "Memory error: save as a new file",0
m_cancel:   db "Not printed",0
m_noundo:   db "Too long to Undo",0
m_clipbig:  db "Too big to copy (4096)",0
m_bigpaste: db "Paste: delete the selection first",0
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


        ASSERT $ <= $A000
        DISPLAY "write: resident ", /D, $A000-$, " bytes free"
        ds $A000-$,0
        INCLUDE "write/files.asm"
BASE_END:
        ASSERT BASE_END <= $C000
        DISPLAY "write: base half ", /D, $C000-BASE_END, " bytes free"
        SAVEBIN OUT,$8000,BASE_END-$8000
        org $C000
        DISP $A000
        INCLUDE "write/cmds.asm"
ov1end:
        ASSERT ov1end <= $C000
        DISPLAY "write: code page 1 ", /D, $C000-ov1end, " bytes free"
        ds $C000-$,0
        ENT
        SAVEBIN OUT1,$C000,$2000
