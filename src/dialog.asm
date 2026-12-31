; Dialog boxes (API 11, docs/API11.md): one modal box drawn by the kernel, centred, double framed. Two kinds: a box made
; from a block in the program's memory (text, up to 3 buttons, check boxes and radio buttons, a text field), and the file
; box (Open / Save As: src/filedlg.asm in a box of its own). A call only asks: the box opens when the program has returned
; and its windows are painted. While it is up no program runs and nothing under it is repainted. The answer is key 5,
; then K_DLGSEL. The block (docs/PROGRAMS.md):
;       dw width                            ; 160-496 pixels
;       db lines (0-4; +128 a caution mark) : dw line, ...
;       db buttons (1-3), default, cancel (255 none) : dw label, ...          ; left to right
;       db items (0-4) : (db group, value : dw label), ...    ; group 0 a check box, else radio buttons of that group
;       db fmax (0 none, else the field's most letters) [: dw buffer]         ; buffer: fmax + 1 bytes, zero ended
; Values and the buffer are changed in place. All strings end with a zero.

DLG     equ $E520               ; 0 none; asked for: 1 a box, 2 a file box; up: 3 a box, 4 a file box
DWHO    equ $E521               ; the program's window
DBLK    equ $E522               ; word
DANS    equ $E524
DARMED  equ $E525               ; the button has been up long enough: clicks count
DARMAT  equ $E526               ; word: the frame it will have been
DHOT    equ $E528               ; 0 none, else the button held + 1; 255 the file box's bottom line
DHOTIN  equ $E529               ; the pointer is still on it
DBX     equ $E52A               ; word: the box
DBY     equ $E52C
DBH     equ $E52D
DBW     equ $E52E               ; word
DFY     equ $E530               ; the field's, the items' and the buttons' tops, in the box
DIY     equ $E531
DBTY    equ $E532
DTX     equ $E533               ; the text's left, in the box
DI_     equ $E534               ; a counter
ORGX    equ $E536               ; word: what the drawing below is measured from
ORGY    equ $E538
BX      equ $E539               ; word: the button being drawn, and its width
BW      equ $E53B               ; word
BY      equ $E53D
BFL     equ $E53E               ; bit 0 default, bit 1 pressed
BLAB    equ $E53F               ; word
RX0     equ $E570               ; a rounded box being drawn, in pixels and screen lines (words)
RY0     equ $E572
RW0     equ $E574
RH0     equ $E576
RTAB    equ $E578               ; word: its corner
RIN     equ $E57A
RI      equ $E57B
DXS     equ $E541               ; 3 words: the buttons' left
DWS     equ $E547               ; 3 words: and widths
FBMODE  equ $E54D               ; the file box asked for: mode, extension, name, the text's own name
FBEXT   equ $E54E               ; word
FBNAME  equ $E550               ; word
FBOWN   equ $E552               ; word
DBRK    equ $E554               ; word: FRAMES when BREAK was first seen held, 0 not held
FBIN    equ $E557               ; not 0: the list's buttons are being drawn or hit (with or without a box up)
DBWAIT  equ $E556               ; not 0: this hold of BREAK has stopped a program; nothing more until it is let go
DREC    equ $E560               ; the file box's window record (16)
        ASSERT LUT+4 <= DLG && FBOWN+2 <= DBRK && DBRK+2 <= DBWAIT && DBWAIT+1 <= FBIN && FBIN+1 <= DREC && DREC+16 <= RX0 && RI+1 <= ZOOMT

DARM    equ 30                  ; frames the button must be up before the box takes a click
KEY_DLG equ api.KEY_DIALOG
FBOXW     equ 440                 ; the file box
FBOXH     equ 147
FBOXY     equ 8+(184-FBOXH)/2
FBOXX     equ (512-FBOXW)/2

; ---- the calls ------------------------------------------------------------------------------------------------------
; HL = the block. Carry = one is already asked for or up.
K_DIALOG:
        ld a,(DLG)
        or a
        scf
        ret nz
        ld (DBLK),hl
        inc a
.set:   ld (DLG),a
        push hl
        ld hl,KBOX              ; a program's box, not the kernel's (a stale mark would answer for the owner)
        ld (hl),0
        pop hl
        ld a,(PWHO)
        ld (DWHO),a
        or a
        ret
; A = 0 Open, 1 Save As; HL = the extension; DE = the name offered; BC = the text's own name, which Save writes over
; without asking (0 = none)
K_FILEBOX:
        push af                 ; a refused call changes nothing of the box asked for, and DLG is not written to find out
        ld a,(DLG)              ; (BREAK's interrupt may come at any point)
        or a
        jr z,.free
        pop af
        scf
        ret
.free:  pop af
        ld (FBMODE),a
        ld (FBEXT),hl
        ld (FBNAME),de
        ld (FBOWN),bc
        ld a,2
        jr K_DIALOG.set
K_DLGSEL:
        ld a,(DANS)
        ret

; BREAK held for 3 s with a box asked for or up, however often it is asked again: its program is stuck (the interrupt's
; way out does not see it: nothing of the program's is running). A hold that has already stopped a program is spent, and
; time with no box does not count: it would close a program that has done nothing.
dbreak: ld a,$FE
        in a,($FE)
        rra
        jr c,.up
        ld a,$7F
        in a,($FE)
        rra
        jr c,.up
        ld a,(DBWAIT)
        or a
        jr nz,.no
        ld a,(KBOX)             ; the kernel's own box has no program to stop
        or a
        jr nz,.no
        ld a,(DLG)
        or a
        jr z,.no
        ld hl,(FRAMES)
        ld de,(DBRK)
        ld a,d
        or e
        jr nz,.held
        ld (DBRK),hl
        ret
.held:  sbc hl,de               ; (carry is clear)
        ld de,180
        sbc hl,de
        ret c
        ld a,(DWHO)
        ld (PWHO),a
        jp recover
.up:    xor a
        ld (DBWAIT),a
.no:    ld hl,0
        ld (DBRK),hl
        ret
