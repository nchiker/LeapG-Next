; The kernel's calls, at fixed addresses: all a program needs to build (with no kernel source). Entries are only ever
; added at the end, so a program built today keeps working when the kernel changes. API_VER rises when entries are added.
;
; A call may change every register, IX and IY included, and the alternate AF. Drawing is clipped to what the kernel set.
; Coordinates: x 0-511, y 0-191 (a y unit is two screen lines).
;
; A PROGRAM runs at $8000-$BFFF (16K of its own) with $C000-$DFFF (8K of its own data, zero at start). It begins:
;       org $8000
;       jp init         ; once                          IX = its window record
;       jp draw         ; paint its window's contents   IX = its window record
;       jp key          ; A = a key, window in front    IX = its window record
;       jp tick         ; A = seconds since last call (often 0)         IX = its window record
;       db "LG", API_VER
;       dw x : db y, h : dw w                           ; its window at first
;       db length, "Title"                              ; up to 31 characters
API_VER equ 21

; a program may also be a file NAME.LGP on the card: the image as at $8000 (docs/LOADING.md). It may carry the icon and
; name "Programs" shows, in a block the loader leaves out (docs/LAUNCHER.md)

; the window record (read only)
WIN_X   equ 0                   ; word
WIN_Y   equ 2
WIN_H   equ 3
WIN_W   equ 4                   ; word

; parameters of the drawing calls: words
GA      equ $E000               ; +0 x, +2 y, +4 w, +6 h, +8 to x, +10 to y; text: +0 x, +2 y, +4 string, +6 count (byte)

G_SETCOL  equ $0100             ; A = colour 0-15 for the fills and lines
G_FILL    equ $0103             ; GA x, y, w, h
G_FILLN   equ $0106             ; the same, h in screen lines
G_FRAME   equ $0109             ; GA x, y, w, h: an outline
G_HLINE   equ $010C             ; HL = x, DE = y, BC = w
G_SETPAIR equ $010F             ; A = text colours: 0 black on white, 1 white on grey, 2 blue on pale blue, 3 black on cream
G_TEXT    equ $0112             ; GA x, y, string, count. HL = x after the last letter
G_TEXTC   equ $0115             ; as G_TEXT, faster, over an area just filled with the pair's paper
G_TEXTW   equ $0118             ; GA string, count. HL = width
G_ICON    equ $011B             ; A = icon 0-4, GA x, y
G_COPY    equ $011E             ; GA x, y, w, h, to x, to y
K_INVWIN  equ $0121             ; IX = window record; HL = x0, DE = x1, B = y0, C = y1 inside the window: paint it again
K_NUM     equ $0124             ; HL = a number: its five digits to DE
K_VERSION equ $0127             ; A = the kernel's API_VER
; version 2: whole files on the card. Names are 8.3, capitals, ended by a zero. These wait for the card.
K_LOAD    equ $012A             ; HL = name, DE = buffer, BC = its size. BC = bytes read; carry = absent, too big, no card
K_SAVE    equ $012D             ; HL = name, DE = buffer, BC = length. Carry = failed (an old file stays as it was)
; version 3: pictures and sprites. Colours are the desktop's 16 (2 and 3, the desk's, change with its colour).
G_IMAGE   equ $0130             ; GA x (even), y, w pixels (even), h SCREEN LINES; HL = pixels, two a byte, left high
G_SHAPE   equ $0133             ; A = shape 0-31, HL = 256 bytes: 16 x 16, a byte a pixel, colour 1 see-through
K_SPRITE  equ $0136             ; IX = window record, A = sprite 0-15, HL = x, B = y inside the window, C = shape,
                                ; D = 1 show, 0 hide. Shown only while the window is in front and the sprite is wholly
                                ; inside it; the kernel hides all when windows change, so place them every tick.
; version 4: the card's files, and opening programs from them
K_DIR     equ $0139             ; HL = first entry, DE = a 256-byte buffer: up to 16 entries of 16 bytes (12 name, zero
                                ; filled, 4 size). A = how many (under 16 = the end), carry = no card. Waits for the card.
K_RUN     equ $013C             ; HL = a name, to its dot or zero: NAME.LGP is opened when your routine has returned
; version 5: the pointer. A program whose header says 5 or more gets key 2 for a click inside its window.
K_MOUSE   equ $013F             ; HL = x, B = y (units) of that click, from the window's corner
; version 6: the keyboard. Keys arrive as characters (+128 with CAPS SHIFT), SYMBOL SHIFT gives the key's sign, Delete is 12.
K_GRAB    equ $0142             ; A = 1: every plain key comes to me while I am in front (o p q a x 1 2 3 included)
; version 7 (docs/API7.md, docs/PROGRAMS.md): the program's menus, its title, the clipboard, text in sizes and styles.
K_MENU    equ $0145             ; IX = window record, HL = menu block (0 = none), kept in the program's memory
K_MENUSEL equ $0148             ; A = the code of the item chosen: ask when key gives 3
K_TITLE   equ $014B             ; IX = window record, HL = zero-ended title, up to 31 characters
K_CLIPPUT equ $014E             ; HL = bytes, BC = length (over 4096 is cut)
K_CLIPGET equ $0151             ; HL = buffer, BC = its size. BC = bytes copied, 0 = empty
G_FTEXT   equ $0154             ; GA x, y, string, count; A = font. HL = x after the last letter
G_FTEXTW  equ $0157             ; GA string, count; A = font. HL = width
; the font byte: size 0-3 (12, 16, 24, 32 screen lines), plus:
F_BOLD    equ 4
F_ULINE   equ 8
F_ITALIC  equ 16
F_INVERSE equ 32                ; white on the selection blue
F_BARE    equ 64                ; the ink only, no paper
; version 8: dragging, and keys for editors.
K_POINTER equ $015A             ; HL = x, DE = y (units; both signed) of the pointer from the window's corner; A bit 0 = the
                                ; button is still held since it went down inside my window, bit 1 = CAPS SHIFT is held
; K_GRAB with A = 2: as 1, and the keys of an editor, each +128 with CAPS SHIFT; held, they and Delete repeat. The arrows
; only when a mouse is there (they then stop moving the pointer while my window is in front); without one they move it.
KEY_LEFT  equ 16
KEY_RIGHT equ 17
KEY_UP    equ 18
KEY_DOWN  equ 19
KEY_PGUP  equ 20
KEY_PGDN  equ 21
KEY_HOME  equ 22                ; right Ctrl + left
KEY_END   equ 23                ; right Ctrl + right
KEY_CTRL  equ $C0               ; right Ctrl + a letter: KEY_CTRL + 1 (a) to KEY_CTRL + 26 (z)
; version 9: asking before a window closes, and a file written in pieces.
K_ASKCLOSE equ $015D            ; A = 1: don't close my window (close box, Close window): give key 4 instead; 0: just close
K_CLOSE    equ $0160            ; close my window once my routine has returned (it does not ask)
K_WOPEN    equ $0163            ; HL = name: open it for writing. Carry = could not
K_WRITE    equ $0166            ; DE = bytes, BC = how many: added. Carry = failed, and the file is given up
K_WCLOSE   equ $0169            ; the new file takes the old one's place. Carry = failed. Open and close in one routine;
                                ; no other card call between them. A file left open when it returns is given up.
K_PRINT    equ $016C            ; gone since API 15 (K_PRSTART and on): carry, nothing is written
K_PAINTING equ $016F            ; from draw: B = the first y unit of the SCREEN being painted, C = the one after the
                                ; last. What lies outside need not be drawn (it would be clipped).
KEY_CLOSE  equ 4                ; the key K_ASKCLOSE gives
; version 10: the editors' shared code (programs/filedlg.inc names the first fourteen; its data: src/fdvars.inc).
K_UIAT    equ $0172
K_UIFILL  equ $0175
K_UIFRAME equ $0178
K_UITEXT  equ $017B
K_UITEXTN equ $017E
K_UIBAND  equ $0181
K_UIMULDIV equ $0184
K_UIBAR   equ $0187
K_UIDEC   equ $018A
K_UICAT   equ $018D
K_FDOPEN  equ $0190
K_FDDRAW  equ $0193
K_FDKEY   equ $0196
K_FDFIND  equ $0199
K_ENDINGS equ $019C             ; HL = text, BC = length: CR LF and LF to CR in place. BC = the new length, A = the
                                ; commonest kind (0 LF, 1 CR, 2 CR LF)
K_ROOM    equ $019F             ; HL = width, C = height: my window at least this size, moved in if need be
; version 11 (docs/API11.md, docs/PROGRAMS.md): dialog boxes. A call only asks: the box opens when your routine has
; returned, and your key routine gets KEY_DIALOG when it has been answered. Nothing of yours runs while it is up.
K_DIALOG   equ $01A2            ; HL = the block, kept in your memory while the box is up. Carry = one is up already
K_FILEBOX  equ $01A5            ; A = 0 Open, 1 Save As; HL = extension ("TXT",0); DE = the name offered; BC = the file's
                                ; own name, which Save writes over without asking (0 = none). Uses FD_RAM. Carry as above.
                                ; The answer: 1 a name was chosen (FD_NAME), 2 cancelled
K_DLGSEL   equ $01A8            ; A = the answer: the button (0 = the first), or the file box's 1 or 2
KEY_DIALOG equ 5
; version 12 (docs/LOADING.md, docs/PROGRAMS.md): a file read in pieces, and programs bigger than 24K.
K_ROPEN    equ $01AB            ; HL = name: open it for reading. Carry = could not (or a file is open). As K_WOPEN: read
K_READ     equ $01AE            ; and close within one call, no other card call between. DE = buffer, BC = how many: BC =
K_RCLOSE   equ $01B1            ; those read, fewer only at the end. Carry = failed, and the file is given up. K_RCLOSE:
                                ; carry = failed
K_BANK     equ $01B4            ; A = my page 0.. : shown at $A000-$BFFF until my routine returns; 255 = my own code there
                                ; again. Call it from code below $A000. Carry = no such page
K_MOVE     equ $01B7            ; HL = db from page : dw from : db to page : dw to : dw length. A page and an offset (0-8191;
                                ; the length may run on into the next pages), or PG_MINE and an address $8000-$DFFF of my own
                                ; banks. Overlaps are right. By DMA. Carry = refused (not mine: nothing moved) or failed
PG_MINE    equ 255
NPAGE_MAX  equ 32               ; pages a program may ask for, code and data together
; The header of a program with pages has "LX" for "LG" and, after the title's 31 bytes:
;       org $8035 : db code pages, data pages : dw bytes of the base image (57-16384)
; The file is the base image and then each code page whole (8192 bytes each). Pages are numbered code first, from 0.
; version 13 (docs/PROGRAMS.md): what is on the screen already, moved by the chip instead of painted again.
K_SCROLL   equ $01BA            ; IX = my window; HL = x0, DE = x1, B = y0, C = y1 inside it (as K_INVWIN), A = the y that
                                ; y0 goes to. Carry = not done, paint it as usual (not in front, a menu or box up, outside
                                ; the window, or something there not yet painted). From key or tick, never draw.
; version 14 (docs/PROGRAMS.md, docs/PAINT.md): pictures. Screen coordinates here are pixels and screen lines.
K_POINTERL equ $01BD            ; A = 0 the pointer now, 1 the last press: HL = x, DE = line, from my window's corner; A
                                ; bit 0 = the button held since it went down inside me, bit 1 = CAPS SHIFT
K_BLIT     equ $01C0            ; HL = a block: db source, target (0 my memory, 1 video memory; target 2 = the screen,
                                ; source 2 / 3 = the picture clipboard / the float) : db source 3 bytes : dw its stride :
                                ; db target 3 bytes (screen: dw x, dw line, then no third byte) : dw its stride : dw width
                                ; in bytes, dw lines. To the screen: x even, clipped to the view and to what is painted.
                                ; Carry = refused or failed
BL_MINE   equ 0
BL_VIDEO  equ 1
BL_SCREEN equ 2
BL_CLIP   equ 2
BL_FLOAT  equ 3
K_VIEW     equ $01C3            ; GA x, y, w, h: screen pixels, screen lines, on 8 x 8 cells: where my picture is seen.
                                ; Carry (outside draw) = may not draw now (not in front, menu or box up, damage waiting)
K_VDRAW    equ $01C6            ; A = 4 box (x, y, w, h), 7 line (x, y; to x, y; first dot left out), 8 point, 14 circle
                                ; (x, y centre, w radius), 5 box from the pattern strip; E = colour; GA from the view's
                                ; corner, lines. Clipped to the view. Not from draw (except 5; from draw, 5 is clipped to
                                ; the view only, not to what is being painted or the windows above)
K_VFLOOD   equ $01C9            ; A = colour, HL = x, DE = y (view): fill the seed's colour, within the view. Carry = stopped
K_PATTERN  equ $01CC            ; HL = 8 bytes (a row each), D = ink, E = paper: the pattern K_VDRAW 5 uses
K_PALETTE  equ $01CF            ; IX = my window, HL = 48 bytes (RGB of 16 entries, 4-14 used), 0 none: my palette while
                                ; I am in front
K_PICPUT   equ $01D2            ; HL = db slot (0 clipboard, 1 float), source (0 mine, 1 video, 2 the clipboard) : db
                                ; source 3 bytes : dw stride : dw width (even), dw lines (0 = empty the slot), dw palette
                                ; (0 = the desk's). Carry = not enough memory
K_PICINFO  equ $01D5            ; A = slot, BC = 48 bytes for its palette (0 = none): HL = width, DE = lines; carry = empty
K_BUSY     equ $01D8            ; (API 14) "still working": the BREAK hold counts from here again. Only at the end of a
                                ; piece of a loop that is certain to end.
; version 15 (docs/PROGRAMS.md): printing a line at a time, and data pages taken and given back while running.
K_PRSTART  equ $01DB            ; HL = name, A = 0 Letter, 1 A4: the PostScript file begun. Carry = could not. One call of
                                ; your routine holds all four (the file is as K_WOPEN's). One screen pixel = one point.
K_PRLINE   equ $01DE            ; HL = dw baseline y (points from the paper's top) : db runs : each dw x (from the margin,
                                ; 72), dw width, db G_FTEXT's font, db count, the characters. Carry: A = 1 cancelled
                                ; (K_PRLINE, K_PRPAGE, K_PREND with nothing begun: carry, A = 0)
K_PRPAGE   equ $01E1            ; the page is done. Carry as K_PRLINE
K_PREND    equ $01E4            ; the last page and the file finished. Carry = failed (A = 1 cancelled)
K_PGTAKE   equ $01E7            ; A = how many data pages more (zeros): A = the first one's number; carry = refused
                                ; (NPAGE_MAX in all, or not enough memory), nothing taken
K_PGGIVE   equ $01EA            ; A = how many of the last data pages back (only ones taken by K_PGTAKE); carry = refused.
                                ; Call both from below $A000. K_PGGIVE shows your own code in slot 5 again (as K_BANK
                                ; 255); K_PGTAKE leaves slot 5 as it was.

; ---- faces (API 16, docs/API16.md). G_FTEXT's font byte and a face byte in E:
G_XTEXT    equ $01ED            ; GA x, y, string, count; A = font, E = face. HL = x after the last letter
G_XTEXTW   equ $01F0            ; GA string, count; A = font, E = face. HL = width
K_WIDTHS   equ $01F3            ; HL = 96 bytes, A = font, E = face: the advances of codes 32-127 there
FACE_SERIF   equ 1              ; 0 = the system's face
FACE_SANS    equ 2
FACE_TYPE    equ 3
FACE_OUTLINE equ 4
FACE_SHADOW  equ 8
; version 17: what the printing has so far is written to the file, so that a program may add PostScript of its own with
; K_WRITE (a picture). Carry as K_PRLINE.
K_PRFLUSH  equ $01F6
; version 18 (docs/PROGRAMS.md, "Files and documents"): erase, free space, copy; opening a program with a document.
; The card calls give carry = failed, and then A = why: CARD_* (the storage part's own code), CARD_REFUSED (a file of
; yours is open, the same name twice, no storage, or the file came short or long), CARD_NOANSWER or CARD_STOPPED.
; All three wait for the card. Names as for K_LOAD.
K_DELETE   equ $01F9            ; HL = name: erased
K_FREE     equ $01FC            ; DE:HL = bytes free (DE the high word). On FAT16 it may answer low while still counting;
                                ; the board stops at $FFFFFE00 (that or more is free)
K_FCOPY    equ $01FF            ; HL = from, DE = to: copied; an existing "to" is replaced without asking. BREAK/Esc held
                                ; stops it. Whatever happens "to" is whole: the old file or the new one (or, with no old
                                ; one, the new one or none). From = to (in any case): refused
CARD_REFUSED  equ 0
CARD_NONE     equ 1             ; no card
CARD_NOFILE   equ 2
CARD_BADNAME  equ 3             ; not 8.3: A-Z 0-9 _ -
CARD_FULL     equ 4             ; also what the board gives for a file over 16 MB (K_FCOPY's source)
CARD_READONLY equ 5
CARD_FAILED   equ 6             ; reading or writing failed
CARD_STATE    equ 10            ; not allowed now (the part's "wrong state": the file is open)
CARD_STOPPED  equ 128           ; BREAK/Esc (K_FCOPY)
CARD_NOANSWER equ 129           ; the card did not answer for 13 s (a file being written: 60): the outcome is NOT known (it may still be done);
                                ; look with K_DIR
K_RUNDOC   equ $0202            ; HL = program (as K_RUN), DE = document (a name of up to 12 letters): the program is
                                ; opened, or raised, when your routine has returned (and no dialog is asked for), and is
                                ; told the document. The last of K_RUN / K_RUNDOC wins. Refused like K_RUN: a line says
                                ; why and the document is forgotten. A program whose header says under 18 is only opened.
K_DOCGET   equ $0205            ; HL = a 13-byte buffer: the document I was opened with, zero ended, once. Carry = none.
                                ; A program just loaded calls it in init; one already open gets KEY_DOC and calls it then.
                                ; Take it at once (before any K_RUNDOC of your own) and keep your copy.
KEY_DOC    equ 6                ; key: a document is waiting (K_DOCGET)
; version 19 (docs/LAUNCHER.md): a picture with a see-through colour, and the time.
G_IMAGEK   equ $0208            ; as G_IMAGE (GA x, y, w even, h SCREEN LINES up to 64; HL = pixels, two a byte, in
                                ; $8000-$DFFF) but pixels of colour A are left as they are. Carry = not drawn (a bad size). If
                                ; the DMA cannot take them (elsewhere) they are drawn as G_IMAGE does, colour A too
K_FRAMES   equ $020B            ; HL = the frame counter (60 a second), for timing a double click
; K_GRAB with A = 3 (API 19): the arrows (with a mouse) and Page Up / Down are mine; the plain keys stay the desktop's.
; version 20 (docs/PROGRAMS.md): is my window the front one
K_FRONT    equ $020E            ; A = 1 (and NZ): my window is in front; 0 (Z): it is not. A menu or a box does not change
                                ; it. To notice coming to the front, keep the last answer and compare it in tick.
; version 21 (docs/DESKTOP.md): a file dragged to the desktop's Trash.
K_DRAG     equ $0211            ; HL = 256 bytes, 16 x 16, a byte a pixel, colour 1 see-through: it follows the pointer while
                                ; the button that went down inside my front window stays held. Carry = refused (not so, or
                                ; a menu or box up). Let go on the Trash (not under a window) I get KEY_TRASH, to ask and
                                ; delete; anywhere else, nothing. Any new key gives the drag up.
KEY_TRASH  equ 7
; A byte of the kernel's a program may read: not 0 while the pointer's button is down, wherever the pointer is.
V_BUTTON  equ $E735
