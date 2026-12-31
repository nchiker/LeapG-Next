; Write, a program for the desktop (docs/API7.md, "Write"): a word processor. api.inc only; API 15.
; - Four sizes, bold, italic, underline by character; left, centred, right by paragraph. Words wrap at the window's width.
; - Menus File, Edit, Style, Size, ticks showing where the caret (or the selection) stands; a toolbar with the same.
; - With right Ctrl: N new, O open, S save, P print, Z undo, X cut, C copy, V paste, A select all, B bold, I italic,
;   U underline, L left, E centred, R right, G bigger, K smaller, W find, Q find next, H change. Selecting, arrows and
;   pages as in Notepad. Find and Change: write/find.asm.
; - Any byte of a .TXT is kept; what is no character shows as a space.
; - Takes a document from another program (API 18), as Open does (write/files.asm, takedoc).
; - A text of up to 32,000 characters. A character is a byte and a style (an index: font, size, bold, underline,
;   italic); a return's byte is an index of a ruler (its mark's style, alignment; later margins, tabs, spacing).
; - Files NAME.WRI: "WRI2" (docs/API7.md), or an older "WRI1", read but no longer written. A file that begins with either
;   opens as one, whatever its name; any other opens as plain text. Only NAME.WRI is saved in Write's form; any other
;   name is saved as text (with styles, Save offers NAME.WRI).
; - Print writes NAME.PS: PostScript in Helvetica, the window's lines and pages on Letter or A4 (one pixel is one point;
;   each word at its place, stretched or squeezed to the screen's width). Lines wrap at the paper's width, or at the
;   window's if that is narrower (the status line says "(narrow)").
; - Pages break by themselves or where asked; a header and a footer (# = the page number); page view shows them.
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
        IFNDEF OUT2
        DEFINE OUT2 "/dev/null"
        ENDIF
        IFNDEF OUT3
        DEFINE OUT3 "/dev/null"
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
        dw 0 : db 10, 170 : dw 512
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
        cp (FSTK+10)&255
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
FSTK:   ds 10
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
        call pagew              ; never wider than the paper
        ld de,(MAXW)
        call umin
        ld (MAXW),hl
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
        INCLUDE "write/geom.asm"
        INCLUDE "write/edit.asm"
        INCLUDE "write/picres.asm"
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
        FARC 1, _drawbody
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
        cp KEY_DOC
        jp z,.doc
        ld a,(MODE)             ; a box asked for: its answer is all that counts
        cp 8
        jr c,.nhf
        cp 10
        jr nc,.nhf
        ld a,c                  ; a header or footer being typed
        cp KEY_CLOSE
        jr z,.hfclose
        FARC 2, hfkey
        ret
.hfclose:
        FARC 2, hfdone
        ld a,KEY_CLOSE
        ld c,a
        jr .idle
.nhf:   or a
        ret nz
.idle:  ld a,c
        cp KEY_CLOSE
        jr nz,.open
        FARC 255, closing
        jp .flags
.open:
        ld b,a                  ; (idle again)
        xor a
        ld (IDLE),a
        ld a,(RKEY)             ; the ruler has the keys
        or a
        ld a,b
        jr z,.nr
        cp 2
        jr z,.nr
        FARC 0, rkey
        ret c
        ld a,c
.nr:    cp 2
        jp nz,.nc
        FARC 0, click
        ret
.dialog:FARC 255, dialog
        ret
.doc:   FARC 255, takedoc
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
        db "b"-96,13, "i"-96,14, "u"-96,15, "l"-96,16, "e"-96,17, "r"-96,18, "g"-96,23, "k"-96,24
        db "j"-96,25, "m"-96,29, "t"-96,30, "y"-96,31, "d"-96,35, "f"-96,39
        db "w"-96,40, "q"-96,41, "h"-96,43, 0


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
        CM 0,c_just : CM 0,c_single : CM 0,c_half : CM 0,c_double : CM 0,c_marks : CM 0,c_tabkey : CM 0,c_rkeys
        CM 255,c_revert : CM 255,c_auto : CM 255,c_about
        CM 2,c_break : CM 2,c_header : CM 2,c_footer : CM 2,c_pnum : CM 2,c_pview
        CM 2,c_find : CM 2,c_next : CM 2,c_prev : CM 2,c_chg
        CM 0,c_plain : CM 0,c_serif : CM 0,c_sans : CM 0,c_type : CM 0,c_outline : CM 0,c_shadow
        CM 2,c_ipic : CM 2,c_ppic

; all of the window again, and what it shows remembered
repaint:ld hl,$FFFF
        ld (STSIG+6),hl
        ld (SBSIG),hl
        ld (TBSIG),hl
        ld a,(MODE)
        or a
        jr nz,.all
        ld a,$FF
        ld (RSHOWN),a
        call keeptop
        call effect
        call tbsig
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
        ld hl,IDLE              ; A = seconds since the last
        add a,(hl)
        jr nc,.i
        ld a,255
.i:     ld (hl),a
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
        jr nz,.r
        call keeptop            ; (a top past the new end goes to the start, before the caret is looked for)
        call visible
.r:     call repaint
.same:  ld a,(CLICKT)
        inc a
        jr z,.ct
        ld (CLICKT),a
.ct:
        ld a,(MODE)
        or a
        jr nz,.f
        ld a,(DOCW)             ; a document waits for this: idle
        or a
        jr z,.nw0
        FARC 255, godoc
        ret
.nw0:   ld a,(DRAGON)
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
        ld a,(IDLE)             ; (behind or hidden too; no tick runs while a menu or a box is up)
        or a
        ret z
        ld ix,(WINP)
        ld a,(AFAIL)            ; a copy that failed is tried again only in front: not freezing another program for it
        or a
        jr z,.try
        call K_FRONT
        ret z
.try:   ld a,(IDLE)             ; idle, changed since it was last kept: a copy to the card
        cp ASECS
        ret c
        ld a,(CHANGED)
        or a
        ret z
        ld a,(AUTO)
        or a
        ret z
        ld a,(DIRTY)
        or a
        ret z
        ld a,(V_BUTTON)         ; not while the pointer holds something: it would stop dead
        or a
        ret nz
        ld hl,MODE
        ld a,(DRAGON)
        or (hl)
        ld hl,RKEY
        or (hl)
        ret nz
        FARC 255, autosave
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
        inc c
        jr nz,.ch
        xor a                   ; (a picture is no word)
.ch:    pop bc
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

menus:  db 5
        db 4,"File" : db 15
        MI 1, f_new, "New   (Ctrl N)"
        MI 2, f_open, "Open...   (Ctrl O)"
        MI 3, f_save, "Save   (Ctrl S)"
        MI 4, f_as, "Save As..."
        MI 5, f_print, "Print to .PS   (Ctrl P)"
        MD
        MI 50, f_ipic, "Insert picture..."
        MI 51, f_ppic, "Paste picture"
        MD
        MI 6, f_letter, "Letter paper"
        MI 7, f_a4, "A4 paper"
        MD
        MI 32, f_revert, "Revert to Saved"
        MI 33, f_auto, "Autosave copy"
        MI 34, f_about, "About Write..."
        db 4,"Edit" : db 18
        MI 8, f_undo, "Undo   (Ctrl Z)"
        MI 9, f_cut, "Cut   (Ctrl X)"
        MI 10, f_copy, "Copy   (Ctrl C)"
        MI 11, f_paste, "Paste   (Ctrl V)"
        MI 12, f_all, "Select All   (Ctrl A)"
        MI 30, f_tab, "Insert tab   (Ctrl T)"
        MI 31, f_rkeys, "Ruler keys   (Ctrl Y)"
        MD
        MI 40, f_find, "Find...   (Ctrl W)"
        MI 41, f_next, "Find next   (Ctrl Q)"
        MI 42, f_prev, "Find previous"
        MI 43, f_chg, "Change...   (Ctrl H)"
        MD
        MI 35, f_break, "Page break   (Ctrl D)"
        MI 36, f_header, "Header..."
        MI 37, f_footer, "Footer..."
        MI 38, f_pnum, "Page numbers"
        MI 39, f_pview, "Page view   (Ctrl F)"
        db 5,"Style" : db 17
        MI 13, f_bold, "Bold   (Ctrl B)"
        MI 14, f_ital, "Italic   (Ctrl I)"
        MI 15, f_uline, "Underline   (Ctrl U)"
        MD
        MI 16, f_left, "Left   (Ctrl L)"
        MI 17, f_centre, "Centred   (Ctrl E)"
        MI 18, f_right, "Right   (Ctrl R)"
        MI 25, f_just, "Justified   (Ctrl J)"
        MD
        MI 26, f_single, "Single space"
        MI 27, f_half, "One and a half"
        MI 28, f_double, "Double space"
        MD
        MI 29, f_marks, "Show marks   (Ctrl M)"
        MD
        MI 48, f_outline, "Outline"
        MI 49, f_shadow, "Shadow"
        db 4,"Size" : db 4
        MI 19, f_s0, "Small  12   (Ctrl K smaller)"
        MI 20, f_s1, "Medium  16"
        MI 21, f_s2, "Large  24"
        MI 22, f_s3, "Huge  32   (Ctrl G bigger)"
        db 4,"Font" : db 4
        MI 44, f_plain, "Plain"
        MI 45, f_serif, "Serif"
        MI 46, f_sans, "Sans"
        MI 47, f_type, "Typewriter"

s_untitled: db "Untitled",0
s_untitled8:db "UNTITLED",0
s_star:     db " *",0
s_wri:      db "WRI",0
s_pnt:      db "PNT",0
s_nil:      db 0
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
s_asv:      db "ASV",0
s_brevert:  db "Revert",0
s_revert:   db "Revert to the saved ",0
s_a1:       db "Write",0
s_a2:       db "A word processor for LeapNext",0
s_a3:       db "4 sizes, rulers, tabs, justified text",0
s_a4about:  db "Up to 32,000 characters",0
aboutbox:   dw 340
            db 4 : dw s_a1,s_a2,s_a3,s_a4about
            db 1,0,0 : dw s_bok
            db 0, 0
revbox:     dw 340
            db 2+128 : dw QBUF, s_lost
            db 2,1,1 : dw s_brevert, s_bcancel     ; (the safe one rightmost and the default, as Files' Delete)
            db 0, 0
; Find and Change (write/find.asm): the boxes, what they hold, and what Undo of a change needs
findbox:    dw 360
            db 1 : dw s_findw
            db 3,2,1 : dw s_bchg_, s_bcancel, s_bfind
            db 2
            db 0
FCASE:      db 0 : dw s_mcase
            db 0
FWORD:      db 0 : dw s_wword
            db 31 : dw FPAT
chgbox:     dw 360
            db 1 : dw QBUF
            db 3,2,1 : dw s_ball, s_bcancel, s_bchange
            db 0
            db 31 : dw FRPL
FPAT:       ds 32
FRPL:       ds 32
UFIRST:     dw 0
UNN:        dw 0                    ; how many were changed
URSZ:       dw 0                    ; pairs of records at the far end of the document's pages
UDLT:       dw 0                    ; what the text grew by
UOSP:       dw 0                    ; from the first change to the last one's end, as it was
UM:         db 0                    ; a match's length, and what replaced it
URL:        db 0
s_findw:    db "Find:",0
s_bchg_:    db "Change...",0
s_bfind:    db "Find next",0
s_ball:     db "Change All",0
s_bchange:  db "Change",0
s_mcase:    db "Match case",0
s_wword:    db "Whole word",0
m_changed:  db "Changed",0
m_fromtop:  db "Found, from the top",0
m_fromend:  db "Found, from the end",0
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
m_autosaved:db "Autosaved copy (.ASV)",0
m_asvfail:  db "Autosave failed",0
m_asvfull:  db "Autosave off: delete old .AS copies",0
s_opencopy: db "Opened. Copy kept: ",0
m_rkeys:    db "Ruler: q a pick, o p move, t tab, Del, Enter",0
m_opened:   db "Opened",0
m_copied:   db "Copied",0
m_full:     db "The text is full (32000)",0
m_lines:    db "Too many lines",0
m_rulers:   db "Too many paragraph styles",0
m_styles:   db "Too many letter styles",0
m_move:     db "Memory error: save as a new file",0
m_cancel:   db "Not printed",0
m_noundo:   db "Too long to Undo",0
m_clipbig:  db "Too big to copy (4096)",0
m_bigpaste: db "Paste: delete the selection first",0
m_fail:                             ; (these are also said in a box)
m_nopicc:   db "No picture: Copy one in Paint first",0
m_picmem:   db "Not enough memory for the picture",0
m_notpnt:   db "Not a picture file",0
m_picread:  db "Cannot read the picture",0
m_nocard:   db "No card",0
m_lost_read:db "Read failed: text lost",0
m_notfound: db "Not found",0
m_emptycopy:db "That copy is empty: text kept",0
m_big:      db "Too big to open",0
m_notwri:   db "Not a Write file",0
m_read:     db "Cannot read the card",0
m_nosave:   db "Not saved: card full or locked",0
m_psself:   db "Not printed: this file is the .PS",0
m_noprint:  db "Not printed: card full or locked",0
m_lost:     db "Saved as text: styles not kept",0
m_lostp:    db "Saved as text: pictures not kept",0
m_chgfull:  db "Not changed: over 32000 characters",0
m_chgmany:  db "Not changed: too many to Undo",0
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
        INCLUDE "write/ruler.asm"
ov1end:
        ASSERT ov1end <= $C000
        DISPLAY "write: code page 1 ", /D, $C000-ov1end, " bytes free"
        ds $C000-$,0
        ENT
        SAVEBIN OUT1,$C000,$2000
        org $C000
        DISP $A000
        INCLUDE "write/layview.asm"
ov2end:
        ASSERT ov2end <= $C000
        DISPLAY "write: code page 2 ", /D, $C000-ov2end, " bytes free"
        ds $C000-$,0
        ENT
        SAVEBIN OUT2,$C000,$2000
        org $C000
        DISP $A000
        INCLUDE "write/pages.asm"
        INCLUDE "write/find.asm"
        INCLUDE "write/pict.asm"
ov3end:
        ASSERT ov3end <= $C000
        DISPLAY "write: code page 3 ", /D, $C000-ov3end, " bytes free"
        ds $C000-$,0
        ENT
        SAVEBIN OUT3,$C000,$2000
