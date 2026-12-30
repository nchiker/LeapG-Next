; K_PRINT (API 9, docs/API7.md): a text with a style byte to each character, written as PostScript to a file on the card.
; HL = a block in the program's memory: dw name, text, styles (0 = all plain), length; db paper (0 Letter, 1 A4). Carry =
; failed (A = 1: cancelled, by BREAK/Esc held; no file is written). A style byte is G_FTEXT's font (size 0-3 = 9, 12, 18, 24 points; bold, underline, italic); on a return, and at
; styles+length, bits 5-6 are the paragraph's alignment (0 left, $20 centred, $40 right). Returns are 13.
; API 14: paper bit 7 = the text is in the program's pages (K_BANK), a (character, attribute) pair each, 4096 to a page,
; from page "text" on; "styles" = 768 bytes of its memory: a font byte for each style index, then for each ruler index
; its return's style and its alignment (0-2). A return (and the end) has a ruler index, other characters a style index.
; Slot 5 shows the program's own code when this returns (so call it from there or from below $A000).
; The printer
; lays the paragraphs out itself (Helvetica's own widths): words wrap, a word wider than the page is broken, pages turn.
PRBUF   equ $6800               ; 128 bytes, below the menus' labels
PRV     equ $6880
PTEXT   equ PRV+0               ; word
PATTR   equ PRV+2
PLEN    equ PRV+4
PPAPER  equ PRV+6
PNAMEP  equ PRV+7               ; word
PPOS    equ PRV+9               ; word: how far
PEND_   equ PRV+11              ; word: this paragraph's terminator
POPTR   equ PRV+13              ; word: bytes waiting in PRBUF
PERR    equ PRV+15
PSTY    equ PRV+16              ; the run's style
PCOL    equ PRV+17
PPAGED  equ PRV+18
PSP_    equ PRV+19              ; word: the stack, for a cancel
        ASSERT PSP_+2 <= MBUF

        MODULE prt
K_PRINT:ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (PNAMEP),de
        ld de,PTEXT
        ld bc,7
        ldir
        ld a,(PPAPER)
        ld c,a
        and $80
        ld (PPAGED),a
        ld a,c
        and 1
        ld (PPAPER),a
        ld hl,0
        ld (POPTR),hl
        xor a
        ld (PERR),a
        ld hl,(PNAMEP)
        call K_WOPEN
        jr nc,.open
        xor a
        scf
        ret
.open:  call .body
        push af                 ; paged: slot 5 back to the program's own code
        ld a,(PPAGED)
        or a
        ld a,255
        call nz,K_BANK
        pop af
        ret
.body:  ld (PSP_),sp
        ld hl,ps_1
        call ostr
        ld a,(PPAPER)
        or a
        ld hl,ps_letter
        jr z,.p
        ld hl,ps_a4
.p:     call ostr
        ld hl,ps_2
        call ostr
        ld hl,0
.para:  ld (PPOS),hl            ; a paragraph from here
        call pterm
        ld (PEND_),hl
        call pattr_
        and $60
        rlca
        rlca
        rlca                    ; 0, 1, 2 (3 as left)
        cp 3
        jr c,.al
        xor a
.al:    add a,"0"
        call oput
        ld hl,ps_b
        call ostr
        ld hl,(PPOS)
        ld de,(PEND_)
        or a
        sbc hl,de
        jr nz,.runs
        ex de,hl                ; an empty one: its return's size
        ld hl,(PEND_)
        call pattr_
        ld (PSTY),a
        ld a,"("
        call oput
        call pstail
        jp .endp
.runs:  ld hl,(PPOS)
        call pattr_
        and $1F
        ld (PSTY),a
        ld a,"("
        call oput
        xor a
        ld (PCOL),a
.ch:    ld hl,(PPOS)
        ld de,(PEND_)
        or a
        sbc hl,de
        jr nc,.close
        ld hl,(PPOS)
        call pattr_
        and $1F
        ld hl,PSTY
        cp (hl)
        jr nz,.close
        ld hl,(PPOS)
        call pchar
        cp 32
        jr c,.sp
        cp 127
        jr c,.ok
.sp:    ld a," "
.ok:    cp "("
        jr z,.esc
        cp ")"
        jr z,.esc
        cp 92
        jr nz,.plain
.esc:   push af
        ld a,92
        call oput
        pop af
.plain: call oput
        ld hl,(PPOS)
        inc hl
        ld (PPOS),hl
        ld hl,PCOL              ; long strings are broken: a backslash and a new line are nothing in one
        inc (hl)
        ld a,(hl)
        cp 80
        jr c,.ch
        ld (hl),0
        ld a,92
        call oput
        ld a,10
        call oput
        jr .ch
.close: call pstail
        ld hl,(PPOS)
        ld de,(PEND_)
        or a
        sbc hl,de
        jp c,.runs
.endp:  ld hl,ps_e
        call ostr
        ld hl,(PEND_)
        ld de,(PLEN)
        or a
        sbc hl,de
        jr nc,.done
        ld hl,(PEND_)
        inc hl
        jp .para
.done:  ld hl,ps_end
        call ostr
        call oflush
        call K_WCLOSE
        jr c,.bad
        ld a,(PERR)
        or a
        ret z
.bad:   xor a
        scf
        ret

; BREAK/Esc held: the file is dropped and K_PRINT fails with A = 1. Else: still working. Keeps BC, DE, HL.
pesc:   ld a,$FE
        in a,($FE)
        rra
        jr c,.on
        ld a,$7F
        in a,($FE)
        rra
        jr c,.on
        ld sp,(PSP_)
        call fdrop
        ld a,1
        scf
        ret
.on:    jp K_BUSY

; HL = a position: HL = the next return from it, or the length
pterm:  ld de,(PLEN)
.l:     or a
        sbc hl,de
        add hl,de
        ret z
        ld a,l
        or a
        call z,pesc
        call pchar
        cp 13
        ret z
        inc hl
        jr .l
; HL = a position: A = its style (without styles: 12 points). Keeps DE.
pattr_: ld a,(PPAGED)
        or a
        jr nz,.paged
        push de
        ld de,(PATTR)
        ld a,d
        or e
        ld a,1
        jr z,.x
        add hl,de
        ld a,(hl)
.x:     pop de
        ret
.paged: push hl
        push de
        push bc
        ld de,(PLEN)
        or a
        sbc hl,de
        add hl,de
        push af                 ; Z = the end
        call ppair              ; A = character, C = its attribute
        ld b,a
        pop af
        ld a,b
        jr z,.ret
        cp 13
        jr z,.ret
        ld b,0
        ld hl,(PATTR)
        add hl,bc
        ld a,(hl)
        jr .px
.ret:   ld b,0
        ld hl,(PATTR)
        inc h
        inc h                   ; alignment
        add hl,bc
        ld a,(hl)
        rrca
        rrca
        rrca
        and $60
        ld e,a
        dec h                   ; the mark's style
        ld c,(hl)
        ld hl,(PATTR)
        add hl,bc
        ld a,(hl)
        or e
.px:    pop bc
        pop de
        pop hl
        ret
; HL = a position: A = its character. Keeps BC, DE, HL.
pchar:  ld a,(PPAGED)
        or a
        jr nz,.paged
        push hl
        push bc
        ld bc,(PTEXT)
        add hl,bc
        ld a,(hl)
        pop bc
        pop hl
        ret
.paged: push bc
        push de
        push hl
        call ppair
        pop hl
        pop de
        pop bc
        ret
; HL = a position, paged: A = its character, C = its attribute. Clobbers B, DE, HL.
ppair:  push hl
        ld a,h
        rrca
        rrca
        rrca
        rrca
        and $0F
        ld hl,PTEXT
        add a,(hl)
        call K_BANK             ; (kernel registers are clobbered)
        pop hl
        ld a,h
        and $0F
        ld h,a
        add hl,hl
        ld de,$A000
        add hl,de
        ld a,(hl)
        inc hl
        ld c,(hl)
        ret

; A = a byte. Keeps BC, DE, HL.
oput:   push hl
        push de
        push bc
        ld hl,(POPTR)
        ld de,PRBUF
        add hl,de
        ld (hl),a
        ld hl,(POPTR)
        inc hl
        ld (POPTR),hl
        ld a,l
        cp 128
        call z,oflush
        pop bc
        pop de
        pop hl
        ret
oflush: call pesc
        ld bc,(POPTR)
        ld hl,0
        ld (POPTR),hl
        ld a,b
        or c
        ret z
        ld a,(PERR)
        or a
        ret nz
        ld de,PRBUF
        call K_WRITE
        ret nc
        ld a,1
        ld (PERR),a
        ret
ostr:   ld a,(hl)
        or a
        ret z
        call oput
        inc hl
        jr ostr
; the end of a run of style PSTY: ") f size underline R"
pstail: ld a,")"
        call oput
        ld a," "
        call oput
        ld a,(PSTY)
        ld b,0
        bit 2,a                 ; bold 1, italic 2
        jr z,.i
        inc b
.i:     bit 4,a
        jr z,.f
        set 1,b
.f:     ld a,b
        add a,"0"
        call oput
        ld a," "
        call oput
        ld a,(PSTY)
        and 3
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,ps_sizes
        add hl,de
        call ostr
        ld a,(PSTY)
        and 8
        ld hl,ps_false
        jr z,.u
        ld hl,ps_true
.u:     jp ostr

ps_sizes: db " 9",0,0, "12",0,0, "18",0,0, "24",0,0
ps_true:  db " true R",10,0
ps_false: db " false R",10,0
ps_b:     db " B",10,0
ps_e:     db "E",10,0
ps_end:   db "showpage",10,"%%EOF",10,0
ps_1:     db "%!PS-Adobe-3.0",10,"%%Creator: LeapG Write",10,0
ps_letter:db "%%DocumentMedia: Letter 612 792 0 () ()",10,"%%EndComments",10,"/PW 612 def /PH 792 def",10,0
ps_a4:    db "%%DocumentMedia: A4 595 842 0 () ()",10,"%%EndComments",10,"/PW 595 def /PH 842 def",10,0
; The prolog. a B starts a paragraph (0 left, 1 centred, 2 right); (text) face size underline R adds a run; E ends it.
; The printer measures Helvetica itself, wraps at spaces (a word wider than the page is broken) and turns the pages.
ps_2:
        db "/setpagedevice where{pop<</PageSize[PW PH]>>setpagedevice}if",10
        db "/M 72 def /TW PW M 2 mul sub def /Y PH M sub def /L 5000 array def",10
        db "/RE{findfont dup length dict begin{1 index/FID ne{def}{pop pop}ifelse}forall",10
        db "/Encoding Encoding 256 array copy dup 39/quotesingle put dup 96/grave put def",10
        db "currentdict end definefont pop}def",10
        db "/F0/Helvetica RE /F1/Helvetica-Bold RE",10
        db "/F2/Helvetica-Oblique RE /F3/Helvetica-BoldOblique RE",10
        db "/FN[/F0/F1/F2/F3]def",10
        db "/B{/AL exch def /N 0 def /WD 0 def /SP -1 def}def",10
        db "/Add{/c exch def CF findfont CS scalefont setfont /w c stringwidth pop def",10
        db "L N[c CF CS CU w]put /N N 1 add def /WD WD w add def",10
        db "c( )eq{/SP N 1 sub def}{WD TW gt N 1 gt and{Break}if}ifelse}def",10
        db "/Emit{/k exch def /mx 0 def",10
        db "0 1 k 1 sub{L exch get 2 get dup mx gt{/mx exch def}{pop}ifelse}for",10
        db "Down /e k def",10
        db "{e 0 eq{exit}if L e 1 sub get 0 get( )ne{exit}if /e e 1 sub def}loop",10
        db "/lw 0 def 0 1 e 1 sub{L exch get 4 get lw add /lw exch def}for",10
        db "/x M TW lw sub AL mul 2 div add def",10
        db "0 1 k 1 sub{L exch get aload pop /w exch def /u exch def /s exch def",10
        db "/f exch def /c exch def f findfont s scalefont setfont",10
        db "x Y mx .25 mul add moveto c show",10
        db "u{x Y mx .25 mul add s .12 mul sub moveto w 0 rlineto",10
        db "s .06 mul setlinewidth stroke}if /x x w add def}for}def",10
        db "/Down{/lh mx 1.2 mul def Y lh sub M lt{showpage /Y PH M sub def}if",10
        db "/Y Y lh sub def}def",10
        db "/Break{/k SP 0 ge{SP 1 add}{N 1 sub}ifelse def k Emit",10
        db "/k k def 0 1 N k sub 1 sub{/i exch def L i L i k add get put}for",10
        db "/N N k sub def /WD 0 def /SP -1 def",10
        db "0 1 N 1 sub{/i exch def /WD WD L i get 4 get add def}for",10
        db "WD TW gt N 1 gt and{Break}if}def",10
        db "/R{/CU exch def /CS exch def FN exch get /CF exch def /str exch def",10
        db "0 1 str length 1 sub{str exch 1 getinterval Add}for}def",10
        db "/E{N 0 eq{/mx CS def Down}{N Emit}ifelse}def",10,0
        ENDMODULE
