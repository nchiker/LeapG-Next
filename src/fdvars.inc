; Where the Open / Save As list (src/filedlg.asm, in the kernel) keeps what it knows: 2K at a fixed place in the data of
; the program that calls it. The kernel and programs/filedlg.inc both include this.
FD_RAM   equ $D800
FD_MAX   equ 96                 ; files listed
FD_LIST  equ FD_RAM             ; FD_MAX x 16: 12 of name (zero filled), 4 of size
FD_DIR   equ FD_RAM+1536        ; 256: one call's entries
FD_V     equ FD_RAM+1792
FD_ON    equ FD_V               ; 0 not up, 1 up, 2 asking "Replace?"
FD_MODE  equ FD_V+1             ; 0 open, 1 save
FD_COUNT equ FD_V+2
FD_SEL   equ FD_V+3             ; the chosen entry, 255 none
FD_TOP   equ FD_V+4             ; the first row shown
FD_ALL   equ FD_V+5             ; 1 = every file
FD_FRESH equ FD_V+6             ; the next letter starts the name again
FD_LEN   equ FD_V+7             ; the name box
FD_NAME  equ FD_V+8             ; 13
FD_EXT   equ FD_V+21            ; 4
FD_OLD   equ FD_V+25            ; 13: the name it was opened with
FD_MSG   equ FD_V+38            ; word: a zero-ended line, 0 none
FD_SIZE  equ FD_V+40            ; 4
FD_WIN   equ FD_V+44            ; word
FD_COLS  equ FD_V+46
FD_ROWS  equ FD_V+47
FD_COLW  equ FD_V+48            ; word
FD_FROM  equ FD_V+50            ; word: the directory entry to read next
FD_NUM   equ FD_V+52            ; 8
FD_WANT  equ FD_V+60            ; word: the name fd_find looks for
FD_CUT   equ FD_V+91            ; 1: more files than the list holds
FD_ALT   equ FD_V+92            ; fd_match: the entry that is the name with the extension
FD_KEEP  equ FD_V+93            ; the box's length before a look on the card
LISTY    equ 35                 ; the first row of the list, units
UI_WIN   equ FD_V+64            ; word
UI_W     equ FD_V+66            ; word: scratch
UI_TOTAL equ FD_V+68
UI_FIRST equ FD_V+70
UI_SHOWN equ FD_V+72
UI_X     equ FD_V+74
UI_Y     equ FD_V+76
UI_H     equ FD_V+77
UI_TH    equ FD_V+78
UI_NUMS  equ FD_V+80            ; 6
FD_X     equ FD_V+88            ; word
FD_Y     equ FD_V+90
FD_SAVE  equ FD_V+96            ; 23: the dialog box's state while the list's buttons borrow it (src/boxui.asm)
