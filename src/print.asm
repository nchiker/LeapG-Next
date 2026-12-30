; Printing (API 15, docs/API7.md, docs/PROGRAMS.md): a program lays its lines out itself and hands them over one at a
; time; the kernel writes them as PostScript to a file on the card. K_PRSTART, K_PRLINE ..., K_PRPAGE between pages, K_PREND.
; All within one call of the program (the file is as K_WOPEN's: left open when the routine returns, it is dropped).
; Lengths are points; a program counts a screen pixel and a screen line as one point. x is from the left margin (72), y
; the baseline from the top of the paper.
;   K_PRSTART  HL = name, A = paper (0 Letter, 1 A4). Carry = could not.
;   K_PRLINE   HL = dw baseline y : db runs : each run dw x, dw width, db font (G_FTEXT's: size 0-3 = 12, 16, 24, 32
;              points; bold, underline, italic), db count, count characters. The text is stretched or squeezed to the width.
;              With bit 7 of the font (API 16) a face byte follows it (G_XTEXT's: typeface, outline, shadow).
;   K_PRPAGE   the page is done: the next lines go on a new one.
;   K_PREND    the last page, and the file takes the old one's place.
; Carry from the last three = failed, A = 1: cancelled (BREAK/Esc held); the new file is dropped, an older one stays.
PRBUF   equ $6800               ; 128 bytes, below the menus' labels
PRV     equ $6880
PSRC    equ PRV+0               ; word: where the block is read
PRUNS   equ PRV+2               ; byte: runs left
PSTY    equ PRV+3               ; the run's font
PCOL    equ PRV+4
PCNT    equ PRV+5
PPAPER  equ PRV+6
POPTR   equ PRV+7               ; word: bytes waiting in PRBUF
PERR    equ PRV+9
PSP_    equ PRV+10              ; word: the stack, for a cancel
PON     equ PRV+12              ; a printing is begun (src/card.asm clears it when any file is opened)
PFACE   equ PRV+13              ; the run's face (API 16)
PEXT    equ PRV+14              ; the file has the other faces' part of the prolog
        ASSERT PEXT+1 <= MBUF

        MODULE prt
K_PRSTART:
        and 1
        ld (PPAPER),a
        push hl
        ld hl,0
        ld (POPTR),hl
        xor a
        ld (PERR),a
        ld (PEXT),a
        pop hl
        ld (PSP_),sp
        call K_WOPEN
        jr nc,.open
        xor a
        scf
        ret
.open:  ld hl,ps_1
        call ostr
        ld a,(PPAPER)
        or a
        ld hl,ps_letter
        jr z,.p
        ld hl,ps_a4
.p:     call ostr
        ld a,1
        ld (PON),a
        ld hl,ps_2
        call ostr
        jp status

K_PRLINE:
        call begun
        ld (PSP_),sp
        call pesc
        ld e,(hl)               ; DE = the baseline
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld (PRUNS),a
        ld (PSRC),hl
.run:   ld a,(PRUNS)
        or a
        jp z,status
        dec a
        ld (PRUNS),a
        ld hl,(PSRC)
        ld c,(hl)               ; x
        inc hl
        ld b,(hl)
        inc hl
        push bc
        ld c,(hl)               ; width
        inc hl
        ld b,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld (PSTY),a
        rlca                    ; bit 7: a face byte
        ld a,0
        jr nc,.nf
        ld a,(hl)
        inc hl
        and 15
.nf:    ld (PFACE),a
        ld a,(hl)
        inc hl
        ld (PCNT),a
        ld (PSRC),hl
        ld a,(PFACE)
        or a
        jr z,.px
        ld a,(PEXT)
        or a
        jr nz,.px
        ld a,1
        ld (PEXT),a
        push bc
        push de
        ld hl,ps_faces
        call ostr
        pop de
        pop bc
        ld hl,(PSRC)
.px:
        ex (sp),hl              ; HL = x, (sp) = where the block is
        call onum               ; x
        ld h,d
        ld l,e
        call onum               ; y
        ld h,b
        ld l,c
        call onum               ; width
        ld a,(PSTY)             ; face: bold 1, italic 2
        ld b,0
        bit 2,a
        jr z,.i
        inc b
.i:     bit 4,a
        jr z,.f
        set 1,b
.f:     ld a,(PFACE)            ; the fonts: 0-3 Helvetica (the system face and sans), 4-7 Times, 8-11 Courier
        and 3
        cp 1
        jr nz,.nt
        set 2,b
.nt:    cp 3
        jr nz,.nc3
        set 3,b
.nc3:   ld l,b
        ld h,0
        call onum
        ld a,(PSTY)
        and 3
        add a,a
        ld c,a
        ld b,0
        ld hl,ps_sizes
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call onum
        ld a,(PSTY)
        rrca
        rrca
        rrca
        and 1
        ld l,a
        ld h,0
        call onum
        ld a,(PFACE)            ; outline 1, shadow 2
        and 12
        jr z,.ne
        rrca
        rrca
        ld l,a
        ld h,0
        call onum
.ne:    ld a,"("
        call oput
        xor a
        ld (PCOL),a
        pop hl
.ch:    ld a,(PCNT)
        or a
        jr z,.close
        dec a
        ld (PCNT),a
        ld a,(hl)
        inc hl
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
        push hl
        ld hl,PCOL              ; long strings are broken: a backslash and a new line are nothing in one
        inc (hl)
        ld a,(hl)
        cp 80
        jr c,.n
        ld (hl),0
        ld a,92
        call oput
        ld a,10
        call oput
.n:     pop hl
        jr .ch
.close: ld (PSRC),hl
        ld a,(PFACE)
        and 12
        ld hl,ps_t
        jr z,.tt
        ld hl,ps_u
.tt:    call ostr
        jp .run

K_PRPAGE:
        call begun
        ld (PSP_),sp
        call pesc
        ld hl,ps_page
        call ostr
        jp status

K_PRFLUSH:
        call begun
        ld (PSP_),sp
        call oflush
        jp status

K_PREND:call begun
        ld (PSP_),sp
        ld hl,ps_end
        call ostr
        call oflush
        call K_WCLOSE
        jr c,bad
status: ld a,(PERR)
        or a
        ret z                   ; (carry clear)
bad:    xor a
        scf
        ret

; without K_PRSTART, or with its file gone: the call fails at once (A = 0, carry). Keeps HL.
begun:  ld a,(PON)
        or a
        jr z,.no
        ld a,(FOPEN)
        or a
        ret nz
.no:    pop af                  ; (the caller's own return)
        xor a
        scf
        ret

; HL = a number: in decimal, and a space. Keeps BC, DE.
onum:   push bc
        push de
        ld c,0                  ; C = a digit has been put
        ld de,10000
        call .d
        ld de,1000
        call .d
        ld de,100
        call .d
        ld de,10
        call .d
        ld a,l
        add a,"0"
        call oput
        ld a," "
        call oput
        pop de
        pop bc
        ret
.d:     ld a,"0"-1
.s:     inc a
        or a
        sbc hl,de
        jr nc,.s
        add hl,de
        cp "0"
        jr nz,.put
        inc c
        dec c
        ret z
.put:   ld c,1
        jp oput

; BREAK/Esc held: the file is dropped and the call fails with A = 1. Else: still working. Keeps BC, DE, HL.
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
ps_sizes: dw 12, 16, 24, 32
ps_t:     db ") T",10,0
ps_u:     db ") U",10,0
; added when a run asks for a face: Times (FN 4-7), Courier (8-11), and U, T with the effect before the text (1 outline,
; 2 shadow, 3 both): the letters black edged and white within, the shadow a black copy down and right
ps_faces: db "/F4/Times-Roman RE /F5/Times-Bold RE /F6/Times-Italic RE /F7/Times-BoldItalic RE",10
          db "/F8/Courier RE /F9/Courier-Bold RE /F10/Courier-Oblique RE /F11/Courier-BoldOblique RE",10
          db "/FN[/F0/F1/F2/F3/F4/F5/F6/F7/F8/F9/F10/F11]def",10
          db "/U{/t exch def /e exch def /u exch def /s exch def FN exch get findfont s scalefont setfont",10
          db "/w exch def /y exch def /x exch def gsave x M add PH y sub translate",10
          db "t stringwidth pop /n exch def",10
          db "n 0 gt{gsave w n div 1 scale",10
          db "e 1 gt{gsave s .07 mul s -.07 mul translate 0 0 moveto t show grestore}if",10
          db "0 0 moveto t false charpath gsave s .07 mul setlinewidth 1 setlinejoin stroke grestore 1 setgray fill",10
          db "grestore}if",10
          db "u 1 eq{0 s .12 mul neg moveto w 0 rlineto s .06 mul setlinewidth stroke}if",10
          db "grestore}def",10,0
ps_page:  db "showpage",10,0
ps_end:   db "showpage",10,"%%EOF",10,0
ps_1:     db "%!PS-Adobe-3.0",10,"%%Creator: LeapG Write",10,0
ps_letter:db "%%DocumentMedia: Letter 612 792 0 () ()",10,"%%EndComments",10,"/PW 612 def /PH 792 def",10,0
ps_a4:    db "%%DocumentMedia: A4 595 842 0 () ()",10,"%%EndComments",10,"/PW 595 def /PH 842 def",10,0
; The prolog. x y width face size underline (text) T: the text with its baseline at y from the top, stretched or squeezed
; to the width; underlined over all of it.
ps_2:
        db "/setpagedevice where{pop<</PageSize[PW PH]>>setpagedevice}if",10
        db "/M 72 def",10
        db "/RE{findfont dup length dict begin{1 index/FID ne{def}{pop pop}ifelse}forall",10
        db "/Encoding Encoding 256 array copy dup 39/quotesingle put dup 96/grave put def",10
        db "currentdict end definefont pop}def",10
        db "/F0/Helvetica RE /F1/Helvetica-Bold RE",10
        db "/F2/Helvetica-Oblique RE /F3/Helvetica-BoldOblique RE",10
        db "/FN[/F0/F1/F2/F3]def",10
        db "/T{/t exch def /u exch def /s exch def FN exch get findfont s scalefont setfont",10
        db "/w exch def /y exch def /x exch def gsave x M add PH y sub translate",10
        db "t stringwidth pop /n exch def",10
        db "n 0 gt{gsave w n div 1 scale 0 0 moveto t show grestore}if",10
        db "u 1 eq{0 s .12 mul neg moveto w 0 rlineto s .06 mul setlinewidth stroke}if",10
        db "grestore}def",10,0
        ENDMODULE
