; "Leap > Return to board menu" (docs/MENUS.md): register $0A of $27/$2F (Hardware-IDE c947660). Resident (slot 3): the
; menu keeps a pointer to its label and the dialog to its block, and the box is drawn with the BOX overlay in slot 2.
; The box is the dialog's (src/dialog.asm), marked in KBOX as the kernel's own: no program gets its answer.
REG_MENU  equ $0A
MENU_KEY1 equ $42
MENU_KEY2 equ $BD
A_BOARD   equ 5                 ; the menu row's code

i_board:db 20,"Return to board menu"
KBOX:   db 0                    ; 1 = the box asked for or up is this one

; Z = the machine can go back to its menu ($0A reads a version: 0, as an older one reads, and $FF are none)
hasboard:
        di                      ; (the interrupt puts $27 back, but nothing is to come between)
        ld a,REG_MENU
        out (SELECT),a
        in a,(DATA)
        ei
        inc a                   ; $FF -> 0, 0 -> 1
        cp 2
        jr c,.none
        xor a
        ret
.none:  or 1
        ret

; the row was chosen: ask, Cancel being the default. An open window that asked to be asked before closing
; (K_ASKCLOSE) has changes not saved: the box says so and names the first.
boardask:
        ld a,(DLG)              ; a program's box is waiting: it goes first
        or a
        ret nz
        ld c,a                  ; C = how many have changes
        ld a,(ZCNT)
        or a
        jr z,.hidden
        ld b,a
        ld hl,ZLIST
.w:     ld a,(hl)
        inc hl
        call winrec
        call .one
        djnz .w
.hidden:ld b,0                  ; the hidden windows' programs have their work too
.h:     ld a,b
        call winrec
        ld a,(ix+WIN_OPEN)
        cp 2
        call z,.one
        inc b
        ld a,b
        cp NWIN
        jr c,.h
        ld a,c
        or a
        ld hl,bm_plain
        jr z,.ask
        push bc
        push de
        pop ix
        ld l,(ix+WIN_TTL)
        ld h,(ix+WIN_TTL+1)
        ld de,bm_name
        ld a,(ix+WIN_LEN)
        or a
        jr z,.named
        ld c,a
        ld b,0
        ldir
.named: pop bc
        dec c
        ld hl,bm_end
        jr z,.tail
        ld hl,bm_others
.tail:  ld a,(hl)               ; " and others", or only the end
        ld (de),a
        inc hl
        inc de
        or a
        jr nz,.tail
        ld hl,bm_unsaved
.ask:   ld (DBLK),hl
        xor a
        ld (DWHO),a             ; (any program's banks will do: the block is resident)
        inc a
        ld (KBOX),a
        ld (DLG),a
        ret
; IX = a window: counted in C if it has changes; DE = the first such window's record
.one:   ld a,(ix+WIN_ASK)
        or a
        ret z
        ld a,c
        inc c
        or a
        ret nz
        push ix
        pop de
        ret

; the box was answered (src/boxui.asm): button 0 goes, Cancel (1) does not
boardanswer:
        xor a
        ld (KBOX),a
        ld a,(DANS)
        or a
        ret nz

; no file left open for writing, the settings saved if something changed (as autosave: a file that could not be read, or
; names a program that is missing, is not written over), then the two values. The program in memory is lost.
boardgo:
        ld a,(FOPEN)
        or a
        call nz,fdrop           ; (an unfinished file leaves the old one as it was)
        ld a,(DIRTY)
        or a
        call nz,x_savecfg
        di                      ; the interrupt writes $27 and $2F, which would cancel
        ld a,REG_MENU
        out (SELECT),a
        ld a,MENU_KEY1
        out (DATA),a
        ld a,MENU_KEY2
        out (DATA),a
        ei
        ret

; the boxes (docs/PROGRAMS.md): a caution mark; Cancel rightmost, the default and Esc's
bm_plain:
        dw 448
        db 2+128
        dw bm_l1, bm_l2
        db 2,1,1
        dw bm_return, bm_cancel
        db 0,0
bm_unsaved:
        dw 448
        db 4+128
        dw bm_l1, bm_l2, bm_l3, bm_name
        db 2,1,1
        dw bm_return, bm_cancel
        db 0,0
bm_l1:    db "Return to the board's menu?",0
bm_l2:    db "The desktop stops, and memory is lost.",0
bm_l3:    db "Unsaved changes will be lost in:",0
bm_return:db "Return",0
bm_cancel:db "Cancel",0
bm_others:db " and others"
bm_end:   db 0
bm_name:  ds 31+11+1
