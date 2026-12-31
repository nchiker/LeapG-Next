; Kernel overlays (docs/MEMORY_PLAN.md): 8K pieces of the kernel shown in slot 2 ($4000-$5FFF) when called. Resident:
; slots 0-1 and $6000-$67FF. Each overlay is a module (sys, box, prt), so a name in one cannot be used from outside it by
; accident. Resident code and other overlays call into an overlay only by the x_ entries below; an overlay calls resident
; code directly. The interrupt never runs or reads slot 2.
OVB_SYS equ 2                   ; command and added bank. Mapped by the loader, and at rest: start, settings, menus
OVB_BOX equ 4                   ; dialogs, the file list
OVB_PRT equ 5                   ; printing
OVB_PIC equ 6                   ; pictures: API 14 (src/pic.asm)
OVB_TXT equ 7                   ; the other faces: API 16 (src/txt.asm)
OVBANKS equ 4                   ; banks 4-7

OVBANK: db OVB_SYS              ; what slot 2 shows (the slot registers are not read)
OVHL:   dw 0                    ; scratch of ovgo: the caller's HL, the inline word
OVPTR:  dw 0

; call ov_xxx : dw target. Every register and the flags pass into the target and out of it; the bank slot 2 showed before is
; shown again after, so calls nest. The interrupt uses none of this; recover, which drops the stack, shows SYS again.
ov_sys: ld (OVHL),hl
        ld h,OVB_SYS
        jr ovgo
ov_box: ld (OVHL),hl
        ld h,OVB_BOX
        jr ovgo
ov_prt: ld (OVHL),hl
        ld h,OVB_PRT
        jr ovgo
ov_pic: ld (OVHL),hl
        ld h,OVB_PIC
        jr ovgo
ov_txt: ld (OVHL),hl
        ld h,OVB_TXT
ovgo:   ex (sp),hl              ; HL = where the target's address is; the stack: the bank wanted (high), the caller
        ld (OVPTR),hl
        pop hl
        push af
        ld a,(OVBANK)
        ld l,a                  ; L = the bank before
        ld a,h
        call ovmap
        pop af
        push hl
        ld hl,ovret
        push hl
        push af
        ld hl,(OVPTR)
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        pop af
        push hl
        ld hl,(OVHL)
        ret                     ; into the target
ovret:  ex (sp),hl              ; L = the bank before; the stack: the target's HL
        push af
        ld a,l
        call ovmap
        pop af
        pop hl
        ret
; A = a bank: shown in slot 2. Keeps every register and the flags but A.
ovmap:  ld (OVBANK),a
        push af
        ld a,$12
        out (SELECT),a
        pop af
        out (DATA),a
        ret

        MACRO OVER bank, target
        call bank
        dw target
        ENDM
        ASSERT recover < $4000 && ptrisr < $4000       ; the interrupt's code is resident
x_savecfg:      OVER ov_sys, sys.savecfg
x_menuopen:     OVER ov_sys, sys.menuopen
x_menuclose:    OVER ov_sys, sys.menuclose
x_menustep:     OVER ov_sys, sys.menustep
x_drawtitle:    OVER ov_sys, sys.drawtitle
x_titleat:      OVER ov_sys, sys.titleat
x_item:         OVER ov_sys, sys.item
x_dlgopen:      OVER ov_box, box.dlgopen
x_dlgflush:     OVER ov_box, box.dlgflush
x_dlgredraw:    OVER ov_box, box.dlgredraw
x_dlgkeys:      OVER ov_box, box.dlgkeys
x_dlgstep:      OVER ov_box, box.dlgstep
x_fd_open:      OVER ov_box, box.fd_open
x_fd_draw:      OVER ov_box, box.fd_draw
x_fd_key:       OVER ov_box, box.fd_key
x_fd_find:      OVER ov_box, box.fd_find
x_prstart:      OVER ov_prt, prt.K_PRSTART
x_prline:       OVER ov_prt, prt.K_PRLINE
x_prpage:       OVER ov_prt, prt.K_PRPAGE
x_prend:        OVER ov_prt, prt.K_PREND
x_prflush:      OVER ov_prt, prt.K_PRFLUSH
x_delete:       OVER ov_sys, sys.K_DELETE
x_free:         OVER ov_sys, sys.K_FREE
x_fcopy:        OVER ov_sys, sys.K_FCOPY
x_rundoc:       OVER ov_sys, sys.K_RUNDOC
x_docget:       OVER ov_sys, sys.K_DOCGET
x_deskicons:    OVER ov_sys, sys.deskicons
x_deskpress:    OVER ov_sys, sys.deskpress
x_deskoff:      OVER ov_sys, sys.deskoff
x_drag:         OVER ov_sys, sys.K_DRAG
x_dragfile:     OVER ov_sys, sys.dragfile
x_dragkey:      OVER ov_sys, sys.dragkey
x_dragend:      OVER ov_sys, sys.dragend
x_noprint:      xor a                   ; K_PRINT (API 9-14) is gone: it fails
        scf
        ret
x_pointerl:     OVER ov_pic, pict.K_POINTERL
x_blit:         OVER ov_pic, pict.K_BLIT
x_view:         OVER ov_pic, pict.K_VIEW
x_vdraw:        OVER ov_pic, pict.K_VDRAW
x_vflood:       OVER ov_pic, pict.K_VFLOOD
x_pattern:      OVER ov_pic, pict.K_PATTERN
x_picput:       OVER ov_pic, pict.K_PICPUT
x_picinfo:      OVER ov_pic, pict.K_PICINFO
x_floatoff:     OVER ov_pic, pict.floatoff
x_xtext:        OVER ov_txt, txt.G_XTEXT
x_xtextw:       OVER ov_txt, txt.G_XTEXTW
x_widths:       OVER ov_txt, txt.K_WIDTHS
