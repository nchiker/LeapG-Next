; Write: the code page (slot 5): the toolbar and status line, the menus' ticks, the style commands, the clipboard,
; the arrow keys and the pointer.

; the toolbar and the status line, from draw
chrome: call toolbar
        call ruler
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
        ld a,(MODE)
        cp 8
        jr c,.counts
        cp 10
        jr nc,.counts
        FARC 2, hfline          ; a header or footer being typed
        ret
.counts:call words_line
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
        call ui_cat
        ld hl,s_page
        call ui_cat
        push de
        ld hl,(CL)
        call pageof
        ld h,d
        ld l,e
        pop de
        call ui_dec
        ld hl,s_of
        call ui_cat
        ld hl,(NPG)
        call ui_dec
        push de
        call pagew
        ld de,(MAXW)
        or a
        sbc hl,de
        pop de
        ret z
        ld hl,s_narrow          ; the lines are wrapped to the window: not as printed
        jp ui_cat
s_page: db "    Page ",0
s_of:   db " of ",0
s_narrow: db " (narrow)",0

; greyed where there is nothing to do, ticked where the caret or the selection stands
flags:  ld a,(MODE)
        or a
        jr z,.edit
        ld hl,t_all
        ld b,NFLAG
.g:     ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,1
        ld (de),a
        djnz .g
        ret
.edit:  ld hl,t_all
        ld b,NFLAG
.z:     ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        xor a
        ld (de),a
        djnz .z
        xor a
        ld bc,0
        call K_PICINFO          ; "Paste picture": greyed with nothing copied in Paint
        ld a,1
        jr c,.np
        xor a
.np:    ld (f_ppic),a
        ld a,(UKIND)
        or a
        ld a,1
        jr z,.u
        xor a
.u:     ld (f_undo),a
        ld a,(NAME)             ; Revert: only with a file, and changed
        or a
        jr z,.nr
        ld a,(DIRTY)
        or a
        jr nz,.rv
.nr:    ld a,1
        ld (f_revert),a
.rv:    ld a,(AUTO)
        add a,a
        ld (f_auto),a
        ld a,(MARKS)
        add a,a
        ld (f_marks),a
        ld a,(RKEY)
        or a
        jr z,.nk
        ld a,2
        ld (f_rkeys),a
.nk:    ld hl,f_single
        ld a,(ESPC)
        or a
        jr z,.es
        ld hl,f_half
        dec a
        jr z,.es
        ld hl,f_double
.es:    ld (hl),2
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
.p:     ld a,(PVIEW)
        add a,a
        ld (f_pview),a
        ld a,(FTR)              ; "Page numbers": a footer of "#" alone; greyed when the footer says something else
        or a
        jr z,.pn
        dec a
        jr nz,.pg_
        ld a,(FTR+1)
        cp "#"
        ld a,2
        jr z,.pnset
.pg_:   ld a,1
.pnset: ld (f_pnum),a
.pn:    ld a,(PAGE)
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
.nu:    ld a,(EFFF)
        bit 2,a
        jr z,.nout
        ld a,2
        ld (f_outline),a
.nout:  ld a,(EFFF)
        bit 3,a
        jr z,.nsh
        ld a,2
        ld (f_shadow),a
.nsh:   ld a,(EFFFM)
        or a
        jr nz,.ntf
        ld a,(EFFF)
        and 3
        ld hl,f_plain
        jr z,.tf
        ld hl,f_serif
        dec a
        jr z,.tf
        ld hl,f_sans
        dec a
        jr z,.tf
        ld hl,f_type
.tf:    ld (hl),2
.ntf:   ld a,c
        and ALMASK
        ld hl,f_left
        jr z,.al
        cp $20
        ld hl,f_centre
        jr z,.al
        cp $40
        ld hl,f_right
        jr z,.al
        ld hl,f_just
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
t_all:  dw f_ipic, f_ppic, f_new, f_open, f_save, f_as, f_print, f_letter, f_a4, f_undo, f_cut, f_copy, f_paste, f_all
        dw f_bold, f_ital, f_uline, f_left, f_centre, f_right, f_s0, f_s1, f_s2, f_s3
        dw f_just, f_single, f_half, f_double, f_marks, f_tab, f_rkeys, f_revert, f_auto, f_about
        dw f_break, f_header, f_footer, f_pnum, f_pview
        dw f_find, f_next, f_prev, f_chg, f_plain, f_serif, f_sans, f_type, f_outline, f_shadow
NFLAG   equ ($-t_all)/2

; ---- the toolbar ----------------------------------------------------------------------------------------------------
; the buttons: x, width, command, kind (0 size, 1 bold/italic/underline, 2 alignment), its value
NTOOL   equ 14
tools_: dw 6 : db 22,19,0,0
        dw 29 : db 22,20,0,1
        dw 52 : db 22,21,0,2
        dw 75 : db 22,22,0,3
        dw 105 : db 18,13,1,F_BOLD
        dw 124 : db 18,14,1,F_ITALIC
        dw 143 : db 18,15,1,F_ULINE
        dw 169 : db 24,16,2,0
        dw 194 : db 24,17,2,$20
        dw 219 : db 24,18,2,$40
        dw 244 : db 24,25,2,$60
        dw 275 : db 18,26,3,0
        dw 295 : db 18,27,3,1
        dw 315 : db 18,28,3,2
toolclick:                      ; HL = x
        ld ix,tools_
        ld b,NTOOL
.l:     ld e,(ix+0)
        ld d,(ix+1)
        push hl
        or a
        sbc hl,de
        jr c,.n
        ld a,h
        or a
        jr nz,.n
        ld a,l
        cp (ix+2)
        jr nc,.n
        pop hl
        ld a,(ix+3)
        call do_cmd
        jp flags
.n:     pop hl
        ld de,6
        add ix,de
        djnz .l
        ret
TBX:    dw 0                    ; the button being drawn: its x

toolbar:ld ix,(WINP)            ; its ground
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld hl,1
        ld c,TBY
        ld b,RULY-TBY-1
        ld a,14
        call ui_fill
        ld ix,(WINP)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld hl,1
        ld c,RULY-1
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
        ld de,390
        or a
        sbc hl,de
        ret c
        ld de,390-48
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
toolone:add a,a
        ld l,a
        add a,a
        add a,l                 ; x6
        ld l,a
        ld h,0
        ld de,tools_
        add hl,de
        ld e,(hl)               ; x
        inc hl
        ld d,(hl)
        ld (TBX),de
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
.k2:    dec a
        jr nz,.k3
        ld a,(EFF)
        and ALMASK
        cp b
        jr nz,.draw
        jr .on
.k3:    ld a,(ESPC)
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
        ld hl,(TBX)
        ld a,(RF)
        ld e,a
        ld d,0
        ld c,TBY+1
        ld b,9
        ld a,(RH)
        call ui_fill
        ld hl,(TBX)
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
        cp 3
        jp z,.space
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
        ld hl,(TBX)
        inc hl
        inc hl
        inc hl
        inc hl
        inc hl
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
        ld hl,(TBX)
        inc hl
        inc hl
        inc hl
        inc hl
        inc hl
        inc hl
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
        cp $60
        ld c,14
        ld e,5
        jr z,.x
        ld a,19
        sub c
        ld e,a
        jr .x
.mid:   ld a,24
        sub c
        rrca
        and 127
        ld e,a
.x:     ld hl,(TBX)
        ld d,0
        add hl,de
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
; spacing: lines 3, 5 or 9 screen lines apart (B = 0, 1, 2)
.space: ld a,b
        ld hl,t_gap
        add a,l
        ld l,a
        jr nc,.sg
        inc h
.sg:    ld a,(hl)
        ld (RK),a               ; apart
        ld a,(RSEL)
        or a
        ld a,0
        jr z,.sc
        ld a,15
.sc:    call G_SETCOL
        ld a,3                  ; from the button's 3rd line to its 15th
.sl:    ld (RF),a
        ld ix,(WINP)
        ld hl,(TBX)
        ld de,3
        add hl,de
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,TBY+1
        ld l,a
        ld h,0
        add hl,hl
        ld a,(RF)
        ld e,a
        ld d,0
        add hl,de
        ld (GA+2),hl
        ld hl,12
        ld (GA+4),hl
        ld hl,1
        ld (GA+6),hl
        call G_FILLN
        ld a,(RF)
        ld hl,RK
        add a,(hl)
        cp 16
        jr c,.sl
        ret
t_gap:  db 3,5,9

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
c_plain:ld b,0
        jr c_face
c_serif:ld b,FACE_SERIF
        jr c_face
c_sans: ld b,FACE_SANS
        jr c_face
c_type: ld b,FACE_TYPE
c_face: ld c,FACE_OUTLINE|FACE_SHADOW
        call setface
        jp update
c_outline:
        ld c,FACE_OUTLINE
        jr c_eff
c_shadow:
        ld c,FACE_SHADOW
c_eff:  push bc
        call effect
        pop bc
        ld a,(EFFF)
        and c
        ld b,0
        jr nz,.off
        ld b,c
.off:   ld a,c
        cpl
        ld c,a
        call setface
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
c_just: ld a,$60
        jr c_align
c_single:
        xor a
        jr c_spacing
c_half: ld a,1
        jr c_spacing
c_double:
        ld a,2
c_spacing:
        ld (PFTMP),a
        ld hl,PFTMP
        ld bc,$0201
        call pfset
        xor a
        ld (RCOAL),a
        call setpara
        jp update
c_marks:ld a,(MARKS)
        xor 1
        ld (MARKS),a
        call repaint
        jp update
c_tabkey:
        ld a,9
        call insert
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

; ---- the clipboard --------------------------------------------------------------------------------------------------
; Carry = nothing was copied
copy:   call range
        scf
        ret z
        ld hl,(SELB)
        ld de,(SELA)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld hl,CLIPCAP
        or a
        sbc hl,bc
        jr nc,.fits
        ld hl,m_clipbig         ; (the clipboard would cut it: nothing is copied, and a cut does not go ahead)
        ld (MSG),hl
        scf
        ret
.fits:  ld (CSIGN),bc
        push bc
        ld de,(SELA)
        call picmask
        ld (CLIPPIC),hl
        pop bc
        ld hl,0                 ; the characters to the scratch page, 256 at a time
.g:     push hl
        ld de,(CSIGN)
        ex de,hl
        or a
        sbc hl,de               ; left
        ld a,h
        or l
        jr z,.got
        ld a,h
        or a
        ld b,h
        ld c,l
        jr z,.p
        ld bc,256
.p:     pop hl
        push hl
        push bc
        ld de,(SELA)
        add hl,de
        ex de,hl
        ld hl,IOBUF
        call dget
        pop bc
        push bc
        ld hl,IOBUF
        ld de,RUNBUF
        ld a,c
.c:     push af
        ld a,(hl)
        ld (de),a
        inc hl
        inc hl
        inc de
        pop af
        dec a
        jr nz,.c
        pop bc
        pop hl
        push hl
        push bc
        ld de,RUNBUF
        ld a,SCRP
        call topage
        pop bc
        pop hl
        add hl,bc
        jr .g
.got:   pop hl
        ld bc,(CSIGN)
        call clip_put
        ld bc,(CSIGN)
        call clip_hash
        ld hl,H1
        ld de,CSIGH
        ld bc,4
        ldir                    ; (H1, H2 lie together)
        ; the styles as runs
        xor a
        ld (CLIPN),a
        ld de,(SELA)
        ld ix,CRLE
        ld bc,(CSIGN)
        ld h,CRMAX
.run:   call .get
        ld (ix+1),a
        ld l,0
.same:  inc l
        inc de
        dec bc
        ld a,b
        or c
        jr z,.end
        ld a,l
        cp 255
        jr z,.next
        call .get
        cp (ix+1)
        jr z,.same
.next:  ld (ix+0),l
        inc ix
        inc ix
        dec h
        jr nz,.run
        xor a                   ; too many to keep: a paste takes the style at the caret
        jr .kept
.end:   ld (ix+0),l
        ld a,1
.kept:  ld (CSTY),a
        ld hl,m_copied
        ld (MSG),hl
        or a
        ret
.get:   push bc                 ; what is kept: a character's style, a return's place in the clipboard's rulers
        push hl
        call getc
        cp CR
        ld a,c
        call z,cliprul
        pop hl
        pop bc
        ret
; A = a ruler of the text: A = its number among those the clipboard keeps (their 32 bytes in the table page, so that a
; paste brings margins, tabs and spacing with it even into another document). Over CLIPR kinds: the first's. Keeps DE.
cliprul:push de
        ld c,a
        ld hl,CLIPRN
        ld a,(CLIPN)
        ld b,a
        or a
        jr z,.add
.f:     ld a,(hl)
        cp c
        jr z,.got
        inc hl
        djnz .f
        ld a,(CLIPN)
        cp CLIPR
        jr c,.add
        xor a
        pop de
        ret
.add:   ld (hl),c
        push hl
        ld a,c
        call getrul
        ld a,(CLIPN)
        call clipat
        ld de,RBUF
        ld bc,32
        ld a,TABP
        call topage
        ld hl,CLIPN
        inc (hl)
        pop hl
.got:   ld de,CLIPRN
        or a
        sbc hl,de
        ld a,l
        pop de
        ret
; A = a clipboard ruler: HL = its place in the table page. Keeps BC, DE.
clipat: ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        push de
        ld de,TABCLIP
        add hl,de
        pop de
        ret
cut:    call range
        ret z
        call copy
        ret c
        jp cutout

paste:  ld bc,CLIPCAP           ; anything there?
        call clip_get
        ld a,b
        or c
        ret z
        ld (PASTEI),bc
        ld (PCLIP),bc
        call range
        jr z,.at
        ld hl,(SELB)            ; over a selection: what it puts aside must stay clear of what comes in
        ld de,(SELA)
        or a
        sbc hl,de
        ld b,h
        ld c,l                  ; BC = going
        ld hl,MAX
        ld de,(LEN)
        or a
        sbc hl,de
        add hl,bc               ; the room then
        ld de,(PASTEI)
        or a
        sbc hl,de
        add hl,de
        jr nc,.n1
        ex de,hl                ; DE = what would go in: HL
.n1:    ld hl,(LEN)             ; (DE = the lesser)
        add hl,de
        ld de,CAP-1
        or a
        sbc hl,de
        jr c,.ok
        jr z,.ok
        ld hl,m_bigpaste
        ld (MSG),hl
        ret
.ok:    call cutout             ; (recorded)
        jr .rec
.at:    ld hl,(CUR)
        ld (UPOS),hl
        ld hl,0
        ld (UDEL),hl
.rec:   ld a,3
        ld (UKIND),a
        ld hl,MAX
        ld de,(LEN)
        or a
        sbc hl,de
        ld (TMP+2),hl           ; the room
        ld bc,CLIPCAP
        or a
        sbc hl,bc
        add hl,bc
        jr nc,.sz
        ld b,h
        ld c,l
.sz:    ld a,b
        or c
        jr z,.none
        call clip_get           ; BC = bytes
        ld (TMP),bc
        push bc
        call clip_hash          ; (before anything is changed)
        pop bc
        call clip_endings       ; BC = its length with CR only
.none:  ld (E_INS),bc
        ld (PASTEI),bc
        ld hl,(TMP+2)           ; cut short if the clipboard is longer than the room (CR LF may then not fill it)
        ld de,(PCLIP)
        or a
        sbc hl,de
        ld hl,0
        jr nc,.msg
        ld hl,m_full
.msg:   ld (PASTEM),hl
        ld hl,(CUR)             ; while the table is whole: the paragraph's ruler and first line
        call rulat
        call nobreak
        ld (PASTER),a
        ld hl,(CUR)
        call parastart
        call lineof
        ld (E_FROM),hl
        ld bc,(PASTEI)          ; the tail up
        ld a,b
        or c
        jr z,.filled
        ld de,(CUR)
        ld hl,(LEN)
        or a
        sbc hl,de
        inc hl
        push hl
        ld hl,(CUR)
        add hl,bc
        pop bc
        call docmove
        ld hl,(LEN)             ; (first: a ruler looked for in there must see the whole text)
        ld de,(PASTEI)
        add hl,de
        ld (LEN),hl
        call pstyles
.filled:ld de,(PASTEI)
        ld (UINS),de
        ld hl,0
        ld (E_DEL),hl
        ld hl,(CUR)
        ld (E_POS),hl
        ld a,1
        ld (RLSCAN),a
        call relay
        call cursty
        ld hl,(PASTEM)
        ld (MSG),hl
        ret

; the PASTEI characters in the scratch page into the gap at CUR, with Write's own styles if the clipboard is still what
; it put there, else the style at the caret (returns with the paragraph's alignment)
pstyles:xor a
        ld (CSEL),a
        ld (CMATCH),a
        ld hl,(TMP)             ; the clipboard's length, and nothing taken out of it
        ld bc,(CSIGN)
        or a
        sbc hl,bc
        jr nz,.go
        ld hl,(PASTEI)
        or a
        sbc hl,bc
        jr nz,.go
        ld hl,H1
        ld de,CSIGH
        ld b,4
.h:     ld a,(de)
        cp (hl)
        jr nz,.go
        inc de
        inc hl
        djnz .h
        ld a,1
        ld (CMATCH),a
        ld a,(CSTY)
        ld (CSEL),a
.go:    ld hl,PMAP              ; no clipboard ruler has its number here yet
        ld de,PMAP+1
        ld bc,CLIPR-1
        ld (hl),$FF
        ldir
        ld hl,CRLE
        ld (CRP),hl
        xor a
        ld (CRL),a
        ld hl,0
        ld (CRI),hl
.c:     ld hl,(PASTEI)          ; a chunk of up to 256
        ld de,(CRI)
        or a
        sbc hl,de
        ret z
        ld bc,256
        or a
        sbc hl,bc
        jr nc,.n
        add hl,bc
        ld b,h
        ld c,l
.n:     push bc
        ld hl,(CRI)
        ld de,RUNBUF
        ld a,SCRP
        call frompage
        pop bc
        push bc
        ld ix,RUNBUF
        ld iy,IOBUF
.e:     push bc
        ld a,(ix+0)
        ld (iy+0),a
        call .attr
        ld (iy+1),a
        pop bc
        inc ix
        inc iy
        inc iy
        dec bc
        ld a,b
        or c
        jr nz,.e
        ld hl,(CUR)
        ld de,(CRI)
        add hl,de
        ex de,hl
        pop bc
        push bc
        ld hl,IOBUF
        call dput
        pop bc
        ld hl,(CRI)
        add hl,bc
        ld (CRI),hl
        jr .c
; IY -> a character: A = its attribute
.attr:  ld a,(CSEL)
        or a
        jr z,.plain
        ld a,(CRL)
        or a
        jr nz,.w
        ld hl,(CRP)
        ld a,(hl)
        ld (CRL),a
        inc hl
        ld a,(hl)
        ld (CRA),a
        inc hl
        ld (CRP),hl
.w:     ld hl,CRL
        dec (hl)
        ld a,(iy+0)
        cp CR
        jr z,.ret
        ld a,(CRA)
        ret
.plain: ld a,(CMATCH)           ; pictures are still pictures when the styles could not be kept
        or a
        jr z,.p1
        ld a,(iy+0)
        sub PICCH
        cp PICN_
        jr nc,.p1
        ld hl,0
        call picbit_n
        ld de,(CLIPPIC)
        ld a,l
        and e
        jr nz,.pic
        ld a,h
        and d
        jr z,.p1
.pic:   ld a,PICATT
        ret
.p1:    ld a,(iy+0)
        cp CR
        ld a,(CURSTY)
        ret nz
        ld a,(PASTER)           ; the paragraph's ruler, marked in the typing style
        ld d,a
        ld a,(CURSTY)
        ld e,a
        jp rulmark
; a return: the clipboard's ruler CRA, found or made in this text's table
.ret:   ld a,(CRA)
        ld l,a
        ld h,0
        ld de,PMAP
        add hl,de
        ld a,(hl)
        cp $FF
        ret nz
        push hl
        push bc
        ld a,(CRA)
        call clipat
        ld de,RBUF
        ld bc,32
        ld a,TABP
        call frompage
        call findrul
        pop bc
        pop hl
        jr nc,.have
        ld a,1
        ld (RFULL),a
        ld a,(PASTER)
        ret
.have:  ld (hl),a
        ret
CSEL:   db 0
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
        ret nc
        ld a,3
        ld (UKIND),a
        ret

; ---- the pointer ----------------------------------------------------------------------------------------------------
click:  ld a,(RKEY)             ; a click ends the ruler's keys
        or a
        call nz,rend
        call K_MOUSE            ; HL = x, B = y in the window
        ld a,b
        cp TBY
        ret c
        cp RULY
        jp c,toolclick
        cp TY-1
        jp c,rulclick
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
        jp .end
.plain: ld a,(CLICKT)           ; a second click in the same place: the word; a third: the paragraph
        cp 40
        jr nc,.inside
        ld hl,(CLICKP)
        or a
        sbc hl,de
        jr nz,.inside
        ld a,(CLICKN)
        cp 2
        jr nc,.para
        call word
        ld a,2
        ld (CLICKN),a
        jr .multi
.para:  ex de,hl
        push hl
        call parastart
        ld (ANCH),hl
        pop hl
        call paraend
        ld hl,(LEN)
        ex de,hl                ; HL = the return, DE = the length
        inc hl
        call umin
        ld (CUR),hl
        ld a,1
        ld (SELON),a
        ld a,3
        ld (CLICKN),a
.multi: xor a
        ld (DRAGON),a
        ld (CLICKT),a
        jr .end
.inside:push de                 ; pressed on the selection: wait and see
        call range
        pop de
        jr z,.one
        ld hl,(SELA)
        ex de,hl
        or a
        sbc hl,de               ; HL = the press - SELA
        add hl,de
        ex de,hl
        jr c,.one
        push de
        ld hl,(SELB)
        ex de,hl
        or a
        sbc hl,de               ; press - SELB
        add hl,de
        ex de,hl
        pop de
        jr nc,.one
        ld (DPOS),de
        ld (CLICKP),de
        xor a
        ld (CLICKT),a
        ld (DMOVED),a
        inc a
        ld (CLICKN),a
        ld a,4
        ld (DRAGON),a
        call K_POINTER
        ld (DPX),hl
        ld (DPY),de
        jp flags
.one:   ld (CUR),de
        ld (ANCH),de
        ld (CLICKP),de
        xor a
        ld (CLICKT),a
        inc a
        ld (CLICKN),a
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
word:   call ispic
        jr nz,.w
        ld (ANCH),de            ; a picture is taken alone
        inc de
        jr .set
.w:     ld h,d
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
letter: push de
        ld d,h
        ld e,l
        call getc
        pop de
        inc c
        jr nz,.ch
        xor a                   ; (a picture ends a word)
.ch:    cp 33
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

; the button held: the selection, the bar, a ruler's marker or the dragged text follows the pointer
drag:   ld a,(DRAGON)
        cp 3
        jp z,rdrag
        call K_POINTER          ; HL = x, DE = y
        rra
        jr c,.held
        ld a,(DRAGON)
        cp 4
        jp z,.drop
        xor a
        ld (DRAGON),a
        jp flags
.held:  ld a,(DRAGON)
        dec a
        jr z,.text
        cp 3
        jr z,.moved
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
.moved: ld a,(DMOVED)           ; dragged text: once the pointer has gone a little way
        or a
        jr nz,.text
        push hl
        push de
        ld bc,(DPX)
        or a
        sbc hl,bc
        ld bc,4
        add hl,bc
        ld a,h
        or a
        jr nz,.far
        ld a,l
        cp 9
        jr nc,.far
        ex de,hl
        ld bc,(DPY)
        or a
        sbc hl,bc
        inc hl
        inc hl
        ld a,h
        or a
        jr nz,.far
        ld a,l
        cp 5
        jr nc,.far
        pop de
        pop hl
        ret
.far:   pop de
        pop hl
        ld a,1
        ld (DMOVED),a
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
        ld a,(DRAGON)
        cp 4
        jr z,.place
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
.place: ld (DROPP),de
        jp update
; dragged text let go: where the pointer got to, or (not moved) just a click
.drop:  xor a
        ld (DRAGON),a
        ld a,(DMOVED)
        or a
        jr nz,.put
        ld hl,(DPOS)
        ld (CUR),hl
        ld (ANCH),hl
        call cursty
        jp done
.put:   ld de,(DROPP)
        ld hl,$FFFF
        ld (DROPP),hl
        ld a,255
        ld (CLICKT),a
        ld a,d
        and e
        inc a
        jr z,.same
        call movesel
        jp done

; DE = a position: the selection moved there (not if it is inside it). By turning the stretch between them round, so
; nothing is put aside, and each return keeps its ruler.
movesel:push de
        call range              ; (uses DE)
        pop de
        ret z
        ld hl,(SELB)
        ld bc,(SELA)
        or a
        sbc hl,bc
        ld b,h
        ld c,l                  ; BC = its length
        ld hl,(SELA)
        ex de,hl
        or a
        sbc hl,de               ; to - SELA
        add hl,de
        jr c,.back              ; to < SELA
        ex de,hl                ; DE = to
        ld hl,(SELB)
        or a
        sbc hl,de
        ret nc                  ; to <= SELB
        push de                 ; after it: [SELA, to) turned left by the length
        ld hl,(SELA)
        ex de,hl
        or a
        sbc hl,de               ; HL = the stretch
        ld (UDEL),hl
        ld (UPOS),de
        ld (UINS),bc
        pop hl
        or a
        sbc hl,bc               ; to - length = where it lands
        ld (ANCH),hl
        add hl,bc
        ld (CUR),hl
        jr .turn
.back:  push hl                 ; before it: HL = to, DE = SELA
        ex de,hl
        or a
        sbc hl,de               ; SELA - to
        ld (UINS),hl            ; turned left by it
        add hl,bc
        ld (UDEL),hl            ; the stretch [to, SELB)
        pop hl
        ld (UPOS),hl
        ld (ANCH),hl
        add hl,bc
        ld (CUR),hl
.turn:  ld a,5
        ld (UKIND),a
        ld a,1
        ld (SELON),a
        ld hl,(UPOS)
        ld d,h
        ld e,l
        ld bc,(UDEL)
        add hl,bc
        ld bc,(UINS)
        call rotl
        ld hl,(UPOS)
        ld bc,(UDEL)
        call restyle
        jp cursty

; ---- Undo and styles ------------------------------------------------------------------------------------------------
undo:   ld a,(UKIND)
        or a
        ret z
        cp 4
        jp z,.attr
        cp 5
        jp z,.turned
        cp 6
        jp z,.changed
        ld hl,(UPOS)            ; what was put in goes, what was put aside comes back
        ld (E_POS),hl
        ld hl,(UINS)
        ld (E_DEL),hl
        ld hl,(UDEL)
        ld (E_INS),hl
        ld de,(UPOS)
        ld bc,(UINS)
        call hascr
        jr c,.cr
        ld hl,CAP
        ld de,(UDEL)
        or a
        sbc hl,de
        ex de,hl
        ld bc,(UDEL)
        call hascr
        jr c,.cr
        xor a
        ld (RLSCAN),a
        ld hl,(UPOS)
        call lineof
        ld a,h
        or l
        jr z,.from
        dec hl
        jr .from
.cr:    ld a,1
        ld (RLSCAN),a
        ld hl,(UPOS)
        call parastart
        call lineof
.from:  ld (E_FROM),hl
        ld hl,(UINS)
        ld a,h
        or l
        jr z,.back
        ld de,(UPOS)
        add hl,de               ; the tail's start
        ex de,hl
        ld hl,(LEN)
        or a
        sbc hl,de
        inc hl
        ld b,h
        ld c,l
        ld hl,(UPOS)
        call docmove
        ld hl,(LEN)
        ld de,(UINS)
        or a
        sbc hl,de
        ld (LEN),hl
.back:  ld bc,(UDEL)
        ld a,b
        or c
        jr z,.done
        ld hl,CAP
        ld de,(UPOS)
        call rotr
        ld hl,(LEN)
        ld de,(UDEL)
        add hl,de
        ld (LEN),hl
.done:  xor a
        ld (UKIND),a
        call relay
        jp cursty
.changed:
        FARC 2, chundo
        ret
.turned:xor a
        ld (UKIND),a
        ld (SELON),a
        ld hl,(UPOS)
        ld d,h
        ld e,l
        ld bc,(UDEL)
        add hl,bc
        ld bc,(UINS)
        call rotr
        ld hl,(UPOS)
        ld de,(UINS)
        add hl,de
        ld (CUR),hl
        ld hl,(UPOS)
        ld bc,(UDEL)
        call restyle
        jp cursty
.attr:  ld hl,0
        ld (RREAD),hl
        xor a
        ld (CRL),a
        ld hl,(UPOS)
        ld bc,(UDEL)
        ld de,unrle
        ld a,1
        call forattr
        xor a
        ld (UKIND),a
        ld hl,(UPOS)
        ld bc,(UDEL)
        call restyle
        jp cursty

; the styles of the BC characters from position HL have changed
restyle:ld (RLP),hl
        ld (RLI),bc
        ld (RLD),bc
        call parastart
        call lineof
        ld (E_FROM),hl
        ld a,1
        ld (RLSCAN),a
        call relayout
        xor a
        ld (GOALON),a
        ld hl,0
        ld (MSG),hl
        call setdirty
        jp visible

; HL = the first position, BC = how many, DE = a routine, A = 1 to write the pairs back: it is called for each with HL
; at the attribute and E = the character. It keeps HL and B.
forattr:ld (FPOS),hl
        ld (FLEFT),bc
        ld (FFN),de
        ld (FSTORE),a
.c:     ld hl,(FLEFT)
        ld a,h
        or l
        ret z
        call K_BUSY
        ld de,256
        or a
        sbc hl,de
        jr c,.part
        ld (FLEFT),hl
        ld bc,256
        jr .get
.part:  add hl,de
        ld b,h
        ld c,l
        ld hl,0
        ld (FLEFT),hl
.get:   push bc
        ld de,(FPOS)
        ld hl,IOBUF
        call dget
        pop bc
        push bc
        ld b,c                  ; (0 = 256)
        ld hl,IOBUF
.e:     ld e,(hl)
        inc hl
        push bc
        push hl
        call .call
        pop hl
        pop bc
        inc hl
        djnz .e
        pop bc
        ld a,(FSTORE)
        or a
        jr z,.next
        push bc
        ld hl,IOBUF
        ld de,(FPOS)
        call dput
        pop bc
.next:  ld hl,(FPOS)
        add hl,bc
        ld (FPOS),hl
        jr .c
.call:  push hl
        ld hl,(FFN)
        ex (sp),hl
        ret

; the runs of attributes, (count, attribute), in NEWBUF 256 at a time, then in the scratch page. URUNS = how many;
; more than RLEMAX: URUNS = $FFFF.
rlein:  ld a,(hl)
        ld d,a
        ld a,(CRL)
        or a
        jr z,.new
        cp 255
        jr z,.emit
        ld a,(CRA)
        cp d
        jr nz,.emit
        ld a,(CRL)
        inc a
        ld (CRL),a
        ret
.emit:  push de
        call emitrun
        pop de
.new:   ld a,d
        ld (CRA),a
        ld a,1
        ld (CRL),a
        ret
emitrun:push hl
        ld hl,(URUNS)
        ld a,h
        cp RLEMAX/256
        jr c,.ok
        ld hl,$FFFF
        ld (URUNS),hl
        pop hl
        ret
.ok:    ld h,0
        add hl,hl
        ld de,NEWBUF
        add hl,de
        ld a,(CRL)
        ld (hl),a
        inc hl
        ld a,(CRA)
        ld (hl),a
        ld hl,(URUNS)
        inc hl
        ld (URUNS),hl
        ld a,l
        or a
        call z,rleflush
        pop hl
        ret
; the block of runs that ends at URUNS, to the scratch page
rleflush:
        ld hl,(URUNS)
        dec hl
        ld l,0                  ; block n at n * 512
        ld a,h
        add a,a
        add a,RLEOFF/256
        ld h,a
        ld de,NEWBUF
        ld bc,512
        ld a,SCRP
        jp topage
; the next attribute of those kept, into (HL)
unrle:  ld a,(CRL)
        or a
        jr nz,.w
        push hl
        ld hl,(RREAD)
        ld a,l
        or a
        jr nz,.have
        ld a,h
        add a,a
        add a,RLEOFF/256
        ld h,a
        ld de,NEWBUF
        ld bc,512
        ld a,SCRP
        push hl
        call frompage
        pop hl
        ld hl,(RREAD)
.have:  inc hl
        ld (RREAD),hl
        dec hl
        ld h,0
        add hl,hl
        ld de,NEWBUF
        add hl,de
        ld a,(hl)
        ld (CRL),a
        inc hl
        ld a,(hl)
        ld (CRA),a
        pop hl
.w:     ld a,(CRA)
        ld (hl),a
        ld a,(CRL)
        dec a
        ld (CRL),a
        ret

; HL = the first position, BC = how many (at least 1): their attributes kept for Undo, if they can be.
keepattr:
        xor a
        ld (UKIND),a
        ld (UPOS),hl
        ld (UDEL),bc
        ld (CRL),a
        push hl
        ld hl,0
        ld (URUNS),hl
        pop hl
        ld de,rlein
        xor a
        call forattr
        ld a,(CRL)
        or a
        call nz,emitrun
        ld hl,(URUNS)
        inc hl
        ld a,h
        or l
        ret z                   ; too many: no Undo of this
        dec hl
        ld a,l
        or a
        call nz,rleflush
        ld a,4
        ld (UKIND),a
        ret

; C = the bits kept, B = the bits put in: over the selection, or to what comes next
setsty: ld hl,$00FF            ; (the face: kept)
        ld (SPFACE),hl
        jr setst
; the same for the face byte: C = the bits kept, B = the bits put in
setface:ld l,c
        ld h,b
        ld (SPFACE),hl
        ld bc,$00FF
setst:  ld (SPROF),bc
        push bc
        call range
        pop bc
        jp nz,.sel
        ld a,(CURSTY)
        call newsty
        ld (CURSTY),a
        ld de,(CUR)             ; on an empty paragraph the line takes it at once
        call getc
        cp CR
        ret nz
        push bc                 ; C = its ruler
        ld a,d
        or e
        jr z,.empty
        dec de
        call getc
        cp CR
        inc de
        jr z,.empty
        pop bc
        ret
.empty: pop bc
        ld d,c                  ; D = the ruler
        ld a,(CURSTY)
        ld e,a
        push de
        call rulmark
        pop de
        cp d
        ret z
        ld (ONE+1),a
        ld a,CR
        ld (ONE),a
        ld hl,ONE
        ld de,(CUR)
        ld bc,1
        call dput
        ld hl,(CUR)
        ld bc,1
        jp restyle
.sel:   ld hl,(SELB)
        ld de,(SELA)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        push bc
        ld hl,(SELA)
        call keepattr
        pop bc
        ld hl,(SELA)
        push bc
        ld de,stychg
        ld a,1
        call forattr
        pop bc
        ld hl,(SELA)
        call restyle
        ld a,(UKIND)
        or a
        ret nz
        ld hl,m_noundo
        ld (MSG),hl
        ret
; one attribute changed by SPROF and SPFACE (keep, put)
stychg: ld a,e
        cp CR
        ld a,(hl)
        jr z,.ret
        cp PICATT               ; a picture keeps what says it is one
        ret z
        call newsty
        ld (hl),a
        ret
.ret:   ld d,a                  ; D = the ruler
        push hl
        ld l,d
        ld h,RMARK/256
        ld a,(hl)               ; its mark's style now
        pop hl
        ld e,a
        call newsty
        cp e
        ld e,a
        ld a,d
        ret z
        call rulmark
        ld (hl),a
        ret
; A = a style: A = it with the change made. Keeps BC, DE, HL.
newsty: push hl
        push bc
        ld l,a
        ld bc,(SPROF)
        ld h,STYF/256
        ld a,(hl)
        and c
        or b
        ld b,a
        push bc
        ld bc,(SPFACE)
        ld h,STYX/256
        ld a,(hl)
        and c
        or b
        pop bc
        ld c,a
        call findsty
        pop bc
        pop hl
        ret

; A = an alignment (bits 5-6): the paragraphs of the selection, or the caret's
setalign:
        rlca
        rlca
        rlca
        and 3
        ld (PFTMP),a
        ld hl,PFTMP
        ld bc,$0101             ; (the alignment's byte)
        call pfset
        xor a
        ld (RCOAL),a
; pfset's change to the ruler of every paragraph of the selection, or the caret's
setpara:call range
        jr nz,.sel
        ld hl,(CUR)
        ld (SELA),hl
        ld (SELB),hl
.sel:   ld hl,(SELA)
        call parastart
        ld (SELA),hl            ; the first paragraph's start
        ld hl,(SELB)
        call paraend
        ld (PENDP),de           ; the last one's end
        ex de,hl
        ld de,(SELA)
        or a
        sbc hl,de
        inc hl
        ld b,h
        ld c,l                  ; BC = attributes from there to it
        push bc
        ld a,(RCOAL)            ; the ruler's keys: one Undo for all of them together
        or a
        jr z,.keep
        ld a,(UKIND)
        cp 4
        jr nz,.keep
        ld hl,(UPOS)
        ld de,(SELA)
        or a
        sbc hl,de
        jr nz,.keep
        ld hl,(UDEL)
        or a
        sbc hl,bc
        jr z,.kept
.keep:  ld hl,(SELA)
        call keepattr
.kept:  ld hl,(SELA)
.l:     call paraend            ; DE = this paragraph's terminator
        push de
        call getc               ; C = its ruler
        ld d,c
        call rulmod
        pop de
        ld (ONE+1),a
        ld a,CR
        ld (ONE),a
        ld hl,ONE
        ld bc,1
        push de
        call dput
        pop de
        call K_BUSY
        ld hl,(PENDP)
        or a
        sbc hl,de
        jr z,.done
        jr c,.done
        ld h,d
        ld l,e
        inc hl
        jr .l
.done:  pop bc
        ld hl,(SELA)
        call restyle
        ld a,(UKIND)
        or a
        ret nz
        ld hl,m_noundo
        ld (MSG),hl
        ret

rotr:   ld (ROTS),de
        ld (ROTE),hl
        ld (ROTD),bc
.l:     call chunk
        ret z
        ld hl,(ROTE)
        ld bc,(ROTK)
        or a
        sbc hl,bc
        ex de,hl
        ld hl,0
        ld bc,(ROTK)
        call toscr              ; the last k aside
        ld hl,(ROTE)
        ld de,(ROTS)
        or a
        sbc hl,de
        ld bc,(ROTK)
        or a
        sbc hl,bc
        ld b,h
        ld c,l                  ; how many stay
        ld hl,(ROTK)
        add hl,de               ; to = start + k
        call docmove
        ld de,(ROTS)
        ld hl,0
        ld bc,(ROTK)
        call fromscr
        jr .l
