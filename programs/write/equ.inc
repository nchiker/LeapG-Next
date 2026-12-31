; Write: sizes, memory map and variables (programs/write.asm)
MAX     equ 32000               ; characters in a text
CAP     equ 32768               ; places in the document's pages (the last MAX-CAP hold what Undo took away)
TX      equ 12                  ; the text's left, in the window
TY      equ 35                  ; and top
RULY    equ 25                  ; the ruler: from here to the line above the text
ASECS   equ 15                  ; seconds without a key before the autosave copy
TBY     equ 12                  ; the toolbar's top
STH     equ 11                  ; the status line's height at the bottom
NLMAX   equ 6144                ; lines: 3 pages of 4-byte entries
MAXR    equ 24                  ; rows on the screen
SIGLEN  equ 16
DEFATT  equ 1                   ; style 1: size 1, nothing else; ruler 0 carries the same mark
STYMASK equ $1F
ALMASK  equ $60
CR      equ 13
LF      equ 10
NCMD    equ 51
PGW_LET equ 468                 ; the text's width on paper (points = pixels): Letter and A4 less 72 point margins
PGW_A4  equ 451
PGH_LET equ 324                 ; and its height in units (648 and 698 points)
PGH_A4  equ 349
GAPTOP  equ 10                  ; page view, units: above the first line (its header), between pages (footer, rule,
GAPMID  equ 22                  ; header) and under the last line (its footer)
GAPFOOT equ 10
HFMAX   equ 50                  ; a header's or footer's letters
HFSZ    equ 52                  ; the length, the letters, one spare: as in the file
MAXSTY  equ 255
MAXRUL  equ 192
CLIPCAP equ 4096                ; the kernel's clipboard
        ASSERT MAXRUL <= 256
RLEMAX  equ 2048                ; runs of attributes Undo can keep

; ---- pages (docs/LOADING.md): code pages first, then data
NCODE   equ 3                   ; code pages for slot 5 (0 commands, 1 layout and view, 2 pages and printing), besides
                                ; the base image's half
DOCP    equ NCODE               ; 8: the text, a (character, attribute) pair each, 4096 to a page
LINEP   equ DOCP+8              ; 3: the line table
TABP    equ LINEP+3             ; 1: styles (0) and rulers ($400)
SCRP    equ TABP+1              ; 1: Undo of styles ($1000), clipboard text ($0000), rotating
NDATA   equ SCRP+1-DOCP
        ASSERT NCODE+NDATA <= 32
TABRUL  equ $400                ; rulers in the table page
TABCLIP equ TABRUL+MAXRUL*32    ; then the clipboard's rulers
CLIPR   equ 32
        ASSERT TABCLIP+CLIPR*32 <= $2000
RLEOFF  equ $1000               ; Undo's runs in the scratch page

; A line of the table: start (word), a byte of height in units (bits 0-5), bit 6 it starts a page, bit 7 a page ends
; after it (its paragraph asks); then its paragraph's ruler.
LH_UNITS equ $3F
LH_PAGE  equ $40
LH_BREAK equ $80
RULFLAG  equ 10                 ; a ruler's byte: bit 0 = a page break after the paragraph

; ---- the program's data ($C000-$D7FF; the file box's 2K at $D800 is left alone)
STYF    equ $C000               ; 256: a style's font byte (size, bold, underline, italic)
RMARK   equ $C100               ; 256: a ruler's return mark (a style)
RALN    equ $C200               ; 256: a ruler's alignment (0 left, 1 centred, 2 right, 3 later: justified)
        ASSERT RMARK == STYF+256 && RALN == STYF+512
FONTW   equ $C400               ; 4 x 256: by size, a letter's advance at c (bold at c + 128)
DCACHE  equ $C800               ; 512: 256 characters of the document
LCACHE  equ $CA00               ; 256: 64 lines of the table
IOBUF   equ $CB00               ; 512: pairs on their way
NEWBUF  equ $CD00               ; 512: new lines (128 entries), RLE runs, table entries
RUNBUF  equ $CF00               ; 256: a run of characters, a chunk of a file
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
UDEL    equ V+30                ; deleted characters wait at CAP-UDEL (kind 4: the attributes' range)
GOALX   equ V+32
GOALON  equ V+34
DRAGON  equ V+35
CLICKT  equ V+36
CLICKP  equ V+37
WORDS   equ V+39
WDIRTY  equ V+41
LASTW   equ V+42
LASTH   equ V+44
CURSTY  equ V+45                ; the style (index) the next character typed gets
PAGE    equ V+46                ; 0 Letter, 1 A4
EFF     equ V+47                ; the font shown: the caret's, or the selection's; bits 5-6 the paragraph's alignment
EFFMIX  equ V+48                ; 1 = the selection has sizes mixed
SELA    equ V+50
SELB    equ V+52
E_POS   equ V+54
E_DEL   equ V+56
E_INS   equ V+58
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
NEW     equ $D100               ; 16: a row's signature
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
HEAD    equ V+212               ; 12
SIZEB   equ V+224               ; word
TMP     equ V+226               ; 8
WWAIT   equ V+234
SEOL    equ V+235               ; the line ends of the file being written
DOCN    equ V+236               ; 13: a document to open (K_DOCGET)
DOCW    equ V+249               ; 1 = it waits until the program is idle (tick)
DOCL    equ V+252               ; 1 = it is being loaded
PY0     equ V+250               ; the window's units being painted
PY1     equ V+251
SIGS    equ $D680               ; MAXR x SIGLEN = 384, up to $D800
STBUF   equ $D260               ; 96
CRLE    equ $D2C0               ; CRMAX x (count, attribute)
CRMAX   equ 96
PSB     equ $D380               ; 128
PSBN    equ 128
RBUF    equ $D400               ; 32: a ruler entry
RBUF2   equ $D420               ; 32
QBUF    equ $D440               ; 64: a box's line
MVB     equ $D480               ; 8: a K_MOVE block
CHI     equ $D488               ; byte: the 256-character block in DCACHE ($FF = none)
LBASE   equ $D489               ; word: the first line of the block in LCACHE ($FFFF = none)
NSTY    equ $D48B               ; byte
NRUL    equ $D48C               ; byte
OVL     equ $D48D               ; what slot 5 shows: 255 the base image's half, else a code page
LTRUNC  equ $D48E               ; more lines than the table holds
NBUF    equ $D48F               ; lines waiting in NEWBUF
PRUL    equ $D490               ; the ruler of the paragraph being laid out
ONEL    equ $D491               ; the line was the last
ONER    equ $D492               ; it ended with a return
RLP     equ $D493               ; relayout: where the change is, how much came, how much went
RLI     equ $D495
RLD     equ $D497
RLSCAN  equ $D499               ; 1 = returns or rulers were involved: find the ruler afresh
KOLD    equ $D49A               ; word: the old line looked at
NNEW    equ $D49C               ; byte: new lines in NEWBUF
NKEEP   equ $D49D               ; word: F + n
URUNS   equ $D49F               ; word: runs of attributes kept
WPOS    equ $D4A1               ; word: words counted so far ($FFFF = not counting)
WCNT    equ $D4A3               ; word
WIN_    equ $D4A5               ; in a word
RC      equ $D4A6               ; 4: the last legacy ruler looked up: from ruler, mark, align, result
RCOK    equ $D4AA
FPOS    equ $D4AB               ; forattr: position
FLEFT   equ $D4AD               ; left
FFN     equ $D4AF               ; its routine
FSTORE  equ $D4B1               ; 1 = write back
TXLEN   equ $D4B2               ; a .TXT: converted length (word), CR, LF, CR LF counts (words), after a CR
TXCR    equ $D4B4
TXLF    equ $D4B6
TXCRLF  equ $D4B8
TXPREV  equ $D4BA
ISWRI   equ $D4BB               ; 1 WRI1, 2 WRI2, 0 text
TXN     equ $D4BC               ; byte: characters waiting in IOBUF
PENDP   equ $D4BD               ; word
PASTEI  equ $D4BF               ; word: how many are pasted
PASTEM  equ $D4C1               ; word: the message
PASTER  equ $D4C3               ; byte: the ruler pasted into
CRI     equ $D4C4               ; word: how far through the pasted
CRP     equ $D4C6               ; word: CRLE's place
CRL     equ $D4C8               ; byte: left of the run
CRA     equ $D4C9               ; byte: its attribute
SPROF   equ $D4CA               ; 2: forattr's B and C (keep, put)
ROTD    equ $D4CC               ; word: rotating: left to move
ROTS    equ $D4CE               ; word: its start
ROTE    equ $D4D0               ; word: its end
ROTK    equ $D4D2               ; word: this chunk
LNPOS   equ $D4D4
LNLO    equ $D4D6
LNHI    equ $D4D8
LAIDW   equ $D4DA               ; word: the width the lines were laid out for
GOT_    equ $D4DC               ; word: the header's bytes
FSTK_E  equ $D4DE
STMSG   equ $D4E0               ; 32: "Printed to NAME.PS"
RUSED   equ $D500               ; 192: the rulers in use, while a free one is looked for
RREAD   equ $D5C0               ; word: runs of attributes read back
RFULL   equ $D5C2               ; a ruler was wanted and the table is full
MFAIL   equ $D5C3               ; a K_MOVE was refused
PCLIP   equ $D5C4               ; word: the clipboard's whole length
STLINE  equ $D5C6               ; word: where the status's line starts
PFOFF   equ $D600               ; the change rulmod makes: offset ($FF none), length, bytes
PFLEN   equ $D601
PFVAL   equ $D602               ; 22
PFTMP   equ $D618               ; 2
CLIPN   equ $D61A               ; how many rulers the clipboard keeps, and which of the text's they were
CLIPRN  equ $D61B               ; CLIPR
PMAP    equ $D63B               ; CLIPR: their numbers in this text ($FF not yet)
; the faces (API 16): a style is a font byte (STYF) and a face byte (STYX); 0-31 are the font bytes in the system face
STYX    equ $C300               ; 256
GFACE   equ $D660               ; the face of the letter getl looked at last
EFFF    equ $D661               ; the face shown: the typeface, and the outline and shadow all have
EFFFM   equ $D662               ; 1 = the selection has typefaces mixed
RFACE   equ $D663               ; the run's face
FKEY    equ $D664               ; the face and size whose widths were looked up last
FPGE    equ $D665               ; and their page
FSLOTK  equ $D666               ; 4: what the pages of FONTW hold (face * 4 + size)
FNEXT   equ $D66A
SPFACE  equ $D66B               ; word: the face's bits kept, and put in (as SPROF for the font's)
FACED   equ $D66D               ; the file being written has faces
FMAP    equ $D700               ; 256, in SIGS: while a file is read, its styles' numbers here (nothing is drawn then)
ENDV    equ $D680
; pictures (write/picres.asm, pict.asm)
PICCH   equ $80                 ; a picture's character: PICCH + its slot
PICATT  equ $FF
PICN_   equ 12                  ; slots
PICHD   equ 64                  ; a first page's room before the rows (every page has it: the palette is in the first)
PICPAGE equ DOCP+NDATA          ; the first page K_PGTAKE gives
PICMAXP equ 32-PICPAGE
PICW    equ 448                 ; a picture is made no wider and no higher than this (by 1/2, 1/3 ...)
PICH_   equ 240
CLIPPIC equ $D110               ; word: the slots the clipboard's pictures are in
NEWPIC  equ $D112               ; word: slots taken and not yet in the text
PICPGS  equ $D114               ; byte: pages taken
PICOPEN equ $D115               ; byte: the file box up is for a picture
NPICF   equ $D116               ; byte: pictures in the file being written or read
SMAP    equ $D117               ; PICN_: writing: a slot's number in the file, from 1; reading: the file's k-th's slot
PLATE   equ $D126               ; byte: an Open found room for the file's pictures only with the old ones gone
CMATCH  equ $D123               ; byte: the clipboard is as Write put it
SFULL   equ $D124               ; byte: a letter style was wanted and the table is full
LSFULL  equ $D125               ; byte: SFULL as the file being opened left it
PMIX    equ $D127               ; byte: the row's picture is drawn through its colour map (picmix, layview.asm)
PIXTOP  equ $D128               ; 2 bytes: the screen's y units being painted, first and after the last
PNL     equ $D12A               ; byte: lines left of a page's piece
PUY     equ $D12B               ; byte: the screen unit of the next two lines
PICMAP  equ 48                  ; a first page's map, after the palette: for each of its colours two of the desk's
PICT    equ $D1F0               ; PICN_ x 8: first page (0 free), pages, width (word), height (word), stride, rows a page
HDR     equ $D140               ; HFSZ: the header, and after it the footer (the two go to the file together)
FTR     equ HDR+HFSZ
HFBAK   equ FTR+HFSZ            ; HFSZ: the one being typed, as it was
PVIEW   equ HFBAK+HFSZ          ; byte: 1 = page view
NPG     equ PVIEW+1             ; word: how many pages
STNPG   equ NPG+2               ; word, word: what the status line last said of the pages
STPG    equ STNPG+2
PGN     equ STPG+2              ; word: the page a header or footer is made for
RGAP    equ PGN+2               ; byte: the row's gap above, and below
RFOOT   equ RGAP+1
PRN     equ RFOOT+1             ; byte: 1 = the row is being printed, not drawn
RBASE   equ PRN+1               ; byte: the row's letters' room, in units
        ASSERT RBASE < PICT && PICT+PICN_*8 <= $D250
        ASSERT ENDV <= SIGS && SIGS+MAXR*SIGLEN <= $D800
        ASSERT CRLE+CRMAX*2 <= PSB && PSB+PSBN <= RBUF
