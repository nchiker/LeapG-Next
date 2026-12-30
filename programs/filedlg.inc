; The Open / Save As list, shared by the editors (Notepad, Write). The code is in the kernel (src/filedlg.asm, API 10);
; this gives it its names. api.inc only; K_GRAB 2 for the arrows.
; It takes over the window's contents while it is up: the card's files of one kind (or all), sorted, a name box, buttons,
; and the reason when something cannot be done. Only files that are there can be opened.
;
; Its data is the 2K at FD_RAM ($D800-$DFFF) of the program: keep clear of it while the list is up. The program uses
;   fd_open   IX = window, A = 0 Open / 1 Save As, HL = the extension ("TXT",0), DE = the name now (may be empty).
;             Reads the card; paints the window. In Save As a name in DE is taken to be the
;                             text's own file and is written over without a question: if it is only a suggestion,
;                             put 0 at FD_OLD after the call.
;   fd_draw   IX = window: from the program's draw, while FD_ON is not 0
;   fd_key    IX = window, A = the key (every key, clicks included). A = 0 still up; 1 a name was chosen: FD_NAME (zero
;             ended, with its extension, capitals); 2 cancelled. After 1 or 2 FD_ON is 0 and the program repaints.
;   fd_find   HL = a name (zero ended): A = 0 it is on the card, FD_SIZE = its size (4 bytes); 1 no card; 2 not found
; and, for its own drawing, ui_text, ui_fill, ui_frame, ui_bar, ui_band, ui_muldiv, ui_dec (below).

        INCLUDE "fdvars.inc"
ui_at     equ K_UIAT
ui_fill   equ K_UIFILL
ui_frame  equ K_UIFRAME
ui_text   equ K_UITEXT
ui_textn  equ K_UITEXTN
ui_band   equ K_UIBAND
ui_muldiv equ K_UIMULDIV
ui_bar    equ K_UIBAR
ui_dec    equ K_UIDEC
ui_cat    equ K_UICAT
fd_open   equ K_FDOPEN
fd_draw   equ K_FDDRAW
fd_key    equ K_FDKEY
fd_find   equ K_FDFIND
