; API 14 (docs/PAINT.md, docs/PROGRAMS.md): the PICT overlay, bank 6 in slot 2. Pictures moved by DMA, a view the chip
; draws in (window 2), fill, pattern boxes, the picture clipboard and a float. Video banks: 0-11 screen, 12-23 and 36-47
; are Paint's (canvas and Undo), 24-35 picture 1 (lines 304-311: the pattern strip), 48-49 sprite shapes, 50-61 an open
; menu (56-61 also FILL's maps: no menu is open while a program runs).
        MODULE pict
STRIPY  equ 304                 ; picture 1's lines for the pattern strip
PICHDR  equ 58                  ; "LPIC", 1, 0, width, height, palette

; ---- the pointer in screen lines ------------------------------------------------------------------------------------
; A = 0 where it is now, 1 where the last press was. HL = x, DE = line, from the window's corner; A bit 0 = the button is
; still held since it went down inside my window, bit 1 = CAPS SHIFT.
K_POINTERL:
        ld c,a
        ld a,(PWHO)
        call winrec
        di
        ld hl,(PX)
        ld de,(PY)
        ld a,c
        or a
        jr z,.got
        ld hl,(CX)
        ld de,(CY)
.got:   ei
        ld c,(ix+WIN_X)
        ld b,(ix+WIN_X+1)
        or a
        sbc hl,bc
        ex de,hl
        ld c,(ix+WIN_Y)
        ld b,0
        sla c
        rl b
        or a
        sbc hl,bc
        ex de,hl
        ld c,0
        ld a,(BTN)
        or a
        jr z,.caps
        ld a,(PWHO)
        inc a
        ld b,a
        ld a,(PDRAG)
        cp b
        jr nz,.caps
        inc c
.caps:  ld a,$FE
        in a,($FE)
        rra
        ld a,c
        ret c
        or 2
        ret

; ---- the view -----------------------------------------------------------------------------------------------------
VX:     dw 0
VY:     dw 0
VW:     dw 0
VH:     dw 0
; GA x, y, w, h: screen pixels and screen lines, on whole 8 x 8 cells. Outside draw, carry = may not draw now (not in
; front, a menu or box up, outside my window, the kernel's line over it, or something there waits to be painted), and no
; view is kept. Outside draw it also opens the clip.
K_VIEW: ld hl,GA
        ld de,VX
        ld bc,8
        ldir
        ld a,(INDRAW)
        or a
        ret nz
        ld a,(MENU)
        or a
        jp nz,.no
        ld a,(DLG)
        cp 3
        jp nc,.no
        ld a,(ZCNT)
        or a
        jp z,.no
        ld a,(PWHO)
        ld hl,ZLIST
        cp (hl)
        jp nz,.no
        call winrec
        ld hl,(VW)
        ld a,h
        or l
        jp z,.no
        ld hl,(VH)
        ld a,h
        or l
        jp z,.no
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        inc hl
        inc hl
        ld de,(VX)
        ex de,hl
        call less               ; VX < wx + 2
        jp c,.no
        ld hl,(VX)
        ld de,(VW)
        add hl,de
        ld de,513
        call less
        jp nc,.no
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        add hl,de
        dec hl
        dec hl
        push hl
        ld hl,(VX)
        ld de,(VW)
        add hl,de
        ex de,hl
        pop hl
        call less               ; wx + ww - 2 < VX + VW
        jp c,.no
        ld a,(ix+WIN_Y)
        add a,12
        ld l,a
        ld h,0
        add hl,hl
        ex de,hl
        ld hl,(VY)
        call less               ; VY < the contents' top
        jp c,.no
        ld a,(ix+WIN_Y)
        add a,(ix+WIN_H)
        dec a
        ld l,a
        ld h,0
        add hl,hl
        ld de,384
        call umin
        push hl
        ld hl,(VY)
        ld de,(VH)
        add hl,de
        ex de,hl
        pop hl
        call less
        jp c,.no
        ld hl,(MSG)             ; the kernel's line, from screen line 368
        ld a,h
        or l
        jr z,.dmg
        ld hl,(VY)
        ld de,(VH)
        add hl,de
        ld de,369
        call less
        jp nc,.no
.dmg:   ld a,(DCNT)
        or a
        jr z,.ok
        ld b,a
        xor a
.d:     push af
        push bc
        call dentry             ; IX: x0, x1, y1, y0 (units)
        ld hl,(VX)
        ld e,(ix+2)
        ld d,(ix+3)
        or a
        sbc hl,de
        jr nc,.apart            ; VX >= its x1
        ld hl,(VX)
        ld de,(VW)
        add hl,de
        ld e,(ix+0)
        ld d,(ix+1)
        ex de,hl
        or a
        sbc hl,de
        jr nc,.apart            ; its x0 >= VX + VW
        ld hl,(VY)
        srl h
        rr l
        ld a,l
        cp (ix+4)
        jr nc,.apart            ; top >= its y1
        ld hl,(VY)
        ld de,(VH)
        add hl,de
        srl h
        rr l
        ld a,(ix+5)
        cp l
        jr nc,.apart            ; its y0 >= bottom
        pop bc
        pop af
        jr .no
.apart: pop bc
        pop af
        inc a
        djnz .d
.ok:    call G_NOCLIP
        or a
        ret
.no:    ld hl,0
        ld (VW),hl
        ld (VH),hl
        scf
        ret

; ---- drawing in the view with the chip's own commands, clipped by window 2 ------------------------------------------
; A = the command (4 box, 7 line, 8 point, 14 circle, 5 pattern box), E = colour; GA x, y, w, h, to x, to y from the view's
; corner: signed. A box is x, y, w, h; a line x, y to to x, to y (its first dot is left out: draw it with 8); a circle's
; centre x, y and radius w.
VCMD:   db 0
VINK:   db 0
K_VDRAW:
        ld (VCMD),a
        ld a,e
        ld (VINK),a
        ld hl,(VW)
        ld a,h
        or l
        ret z
        ld a,(VCMD)
        cp 5
        jp z,patbox
        ld a,(V2OPEN)
        or a
        jr nz,.open
        REG $53,2
        REG $54,0
        ld a,$55
        out (SELECT),a
        ld hl,(VX)
        call div8
        out (DATA),a
        ld hl,(VY)
        call div8
        out (DATA),a
        ld hl,(VW)
        call div8
        out (DATA),a
        ld hl,(VH)
        call div8
        out (DATA),a
        xor a
        out (DATA),a
        out (DATA),a
        ld a,(VINK)
        out (DATA),a
        xor a
        out (DATA),a
        out (DATA),a
        ld a,1
        ld (V2OPEN),a
        jr .send
.open:  REG $53,2
        REG $54,6
        ld a,$55
        out (SELECT),a
        ld a,(VINK)
        out (DATA),a
.send:  ld hl,GA
        ld de,PB
        ld bc,12
        ldir
        call zpb
        ld a,(VCMD)
        call send
        REG $53,0
        ret
zpb:    xor a
        ld hl,PB+12
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        ret
div8:   srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ld a,l
        ret

; a box filled from the pattern strip, by copy (5), clipped to the view here (copy from reads only inside a window)
PX0:    dw 0
PY0:    dw 0
PW:     dw 0
PH:     dw 0
patbox: call v2close
        ld hl,(GA)
        ld de,0
        call smax
        ld (PX0),hl
        ld hl,(GA)
        ld de,(GA+4)
        add hl,de
        ld de,(VW)
        call smin
        ld de,(PX0)
        call less
        ret c
        or a
        sbc hl,de
        ret z
        ld (PW),hl
        ld hl,(GA+2)
        ld de,0
        call smax
        ld (PY0),hl
        ld hl,(GA+2)
        ld de,(GA+6)
        add hl,de
        ld de,(VH)
        call smin
        ld de,(PY0)
        call less
        ret c
        or a
        sbc hl,de
        ret z
        ld (PH),hl
        ld hl,(PX0)
        ld de,(VX)
        add hl,de
        ld (PX0),hl
        ld hl,(PY0)
        ld de,(VY)
        add hl,de
        ld (PY0),hl
        REG $53,0
.p:     ld a,(PY0)
        and 7
        ld c,a
        ld a,8
        sub c
        ld l,a
        ld h,0
        ld de,(PH)
        call smin
        ld (PB+6),hl
        push hl
        ld hl,(PX0)
        ld (PB),hl
        ld (PB+8),hl
        ld a,c
        add a,STRIPY&255
        ld l,a
        ld h,STRIPY/256
        ld (PB+2),hl
        ld hl,(PW)
        ld (PB+4),hl
        ld hl,(PY0)
        ld (PB+10),hl
        ld hl,0
        ld (PB+12),hl
        ld hl,$0081             ; copy from picture 1
        ld (PB+14),hl
        ld a,5
        call send
        pop de
        ld hl,(PY0)
        add hl,de
        ld (PY0),hl
        ld hl,(PH)
        or a
        sbc hl,de
        ld (PH),hl
        ld a,h
        or l
        jr nz,.p
        ret

; HL = 8 bytes, a row each, the left dot in bit 7; D = the ink (a set bit), E = the paper: the strip in picture 1
PATB:   ds 8
PINK:   db 0
PPAP:   db 0
PROW:   db 0
K_PATTERN:
        ld a,d
        ld (PINK),a
        ld a,e
        ld (PPAP),a
        ld de,PATB
        ld bc,8
        ldir
        xor a
        ld (PROW),a
.row:   ld a,(PROW)
        ld e,a
        ld d,0
        ld hl,PATB
        add hl,de
        ld c,(hl)               ; the row's 8 dots
        ld hl,VBUF
        ld b,4
.two:   sla c
        ld a,(PPAP)
        jr nc,.a
        ld a,(PINK)
.a:     add a,a
        add a,a
        add a,a
        add a,a
        ld e,a
        sla c
        ld a,(PPAP)
        jr nc,.b
        ld a,(PINK)
.b:     or e
        ld (hl),a
        inc hl
        djnz .two
        ld hl,VBUF
        ld de,VBUF+4
        ld bc,252
        ldir
        call vopen
        REG $48,PICC+STRIPY/32
        ld a,(PROW)
        add a,(STRIPY&31)+$80
        ld d,a
        ld e,0
        ld hl,VBUF
        ld bc,256
        ldir
        call vclose
        ld a,(PROW)
        inc a
        ld (PROW),a
        cp 8
        jr c,.row
        ret

; ---- fill -----------------------------------------------------------------------------------------------------------
; A = colour, HL = x, DE = y in the view: the area of the seed's colour, up to the view's edges, is painted with A.
; Carry = stopped (BREAK) or not done. Waits for the chip; it walls the rest of the screen with windows 2-5.
FINK:   db 0
FSX:    dw 0
FSY:    dw 0
FOLD:   db 0
K_VFLOOD:
        ld (FINK),a
        ld (FSX),hl
        ld (FSY),de
        ld hl,(VW)
        ld a,h
        or l
        scf
        ret z
        ld hl,(FSX)
        ld de,(VW)
        or a
        sbc hl,de               ; unsigned: a negative seed is outside too
        ccf
        ret c
        ld hl,(FSY)
        ld de,(VH)
        or a
        sbc hl,de
        ccf
        ret c
        ld hl,(FSX)
        ld de,(VX)
        add hl,de
        ld (FSX),hl
        ld hl,(FSY)
        ld de,(VY)
        add hl,de
        ld (FSY),hl
        call v2close
        ; the walls: above, below, left, right
        ld hl,(VX)
        call div8
        ld (WC),a
        ld hl,(VY)
        call div8
        ld (WR),a
        ld hl,(VW)
        call div8
        ld (WWD),a
        ld hl,(VH)
        call div8
        ld (WHT),a
        ld a,2
        ld bc,0
        ld d,64
        ld a,(WR)
        ld e,a
        ld a,2
        call wall               ; window A at column B, row C, D x E cells
        ld a,(WR)
        ld c,a
        ld a,(WHT)
        add a,c
        ld c,a
        ld b,0
        ld d,64
        ld a,48
        sub c
        ld e,a
        ld a,3
        call wall
        ld a,(WR)
        ld c,a
        ld a,(WHT)
        ld e,a
        ld a,(WC)
        ld d,a
        ld b,0
        ld a,4
        call wall
        ld a,(WC)
        ld b,a
        ld a,(WWD)
        add a,b
        ld b,a
        ld a,64
        sub b
        ld d,a
        ld a,(WR)
        ld c,a
        ld a,(WHT)
        ld e,a
        ld a,5
        call wall
        ld a,(CURCOL)
        ld (FOLD),a
        ld a,(FINK)
        call G_SETCOL           ; selects window 0
        ld hl,PB
        ld de,PB+1
        ld bc,15
        ld (hl),0
        ldir
        ld hl,(FSX)
        ld (PB),hl
        ld hl,(FSY)
        ld (PB+2),hl
        ld a,$20                ; rule B: dots of the seed's colour
        ld (PB+15),a
        ld a,12
        call send
        ld a,$52                ; (nothing else may be sent while it runs)
        out (SELECT),a
.wait:  in a,(DATA)
        rla
        jr nc,.done
        ld a,$FE
        in a,($FE)
        rra
        jr c,.wait
        ld a,$7F
        in a,($FE)
        rra
        jr c,.wait
        xor a
        out (DATA),a            ; stop
.st:    in a,(DATA)
        rla
        jr c,.st
.done:  REG $56,0
        ld a,$57
        out (SELECT),a
        in a,(DATA)
        ld (FSX),a
        ld a,2
.off:   call winoff
        inc a
        cp 6
        jr c,.off
        ld a,(FOLD)
        call G_SETCOL
        ld a,(FSX)
        cp 1
        ret z
        scf
        ret
WC:     db 0
WR:     db 0
WWD:    db 0
WHT:    db 0
; A = window, B = column, C = row, D = width, E = height (in cells)
wall:   push bc
        ld c,a
        ld b,$53
        call setreg
        REG $54,0
        pop bc
        ld a,$55
        out (SELECT),a
        ld a,b
        out (DATA),a
        ld a,c
        out (DATA),a
        ld a,d
        out (DATA),a
        ld a,e
        out (DATA),a
        ret

; ---- pictures moved by DMA -----------------------------------------------------------------------------------------
; The core: modes 0 my memory ($8000-$DFFF), 1 video memory, 2 added memory (linear). Positions are 24-bit.
BSM:    db 0                    ; source mode, position, stride; target the same; width in bytes, lines
BSP:    ds 3
BSS:    dw 0
BDM:    db 0
BDP:    ds 3
BDS:    dw 0
BW:     dw 0
BH:     dw 0
BL:     dw 0                    ; left of this line, how much this part
BN:     dw 0
CS:     ds 3                    ; where this line is at, source and target
CD:     ds 3
LS:     ds 6
BNK:    ds 3                    ; the banks of slots 4-6

core:   ld hl,(BW)
        ld a,h
        or l
        ret z
        ld hl,(BH)
        ld a,h
        or l
        ret z
        ld a,$14
        out (SELECT),a
        in a,(DATA)
        ld (BNK),a
        ld a,$15
        out (SELECT),a
        in a,(DATA)
        ld (BNK+1),a
        ld a,$16
        out (SELECT),a
        in a,(DATA)
        ld (BNK+2),a
        call G_SYNC
        ; a block without gaps in video or added memory goes as one
        ld a,(BSM)
        or a
        jr z,.lines
        ld a,(BDM)
        or a
        jr z,.lines
        ld hl,(BW)
        ld de,(BSS)
        or a
        sbc hl,de
        jr nz,.lines
        ld hl,(BW)
        ld de,(BDS)
        or a
        sbc hl,de
        jr nz,.lines
        ld hl,0                 ; total = width x lines, in A:HL
        xor a
        ld de,(BH)
        ld bc,(BW)
.mul:   add hl,bc
        adc a,0
        dec de
        inc d
        dec d
        jr nz,.mul
        inc e
        dec e
        jr nz,.mul
        ld (DMAD+8),hl
        ld (DMAD+10),a
        ld a,(BSM)
        call place
        ld (DMAD),a
        ld hl,(BSP)
        ld (DMAD+1),hl
        ld a,(BSP+2)
        ld (DMAD+3),a
        ld a,(BDM)
        call place
        ld (DMAD+4),a
        ld hl,(BDP)
        ld (DMAD+5),hl
        ld a,(BDP+2)
        ld (DMAD+7),a
        xor a
        ld (DMAD+11),a
        jp dmarun
.lines: ld hl,(BSP)
        ld (CS),hl
        ld a,(BSP+2)
        ld (CS+2),a
        ld hl,(BDP)
        ld (CD),hl
        ld a,(BDP+2)
        ld (CD+2),a
.line:  ld hl,(BW)
        ld (BL),hl
        ld hl,CS                ; where this line starts, to go on from a stride later
        ld de,LS
        ld bc,6
        ldir
.part:  ld hl,(BL)
        ld a,(BSM)
        ld de,(CS)
        call room
        ret c
        ld a,(BDM)
        ld de,(CD)
        call room
        ret c
        ld (BN),hl
        ld (DMAD+8),hl
        ld a,(BSM)
        ld ix,CS
        call phys
        ret c
        ld (DMAD),a
        ld (DMAD+1),hl
        ld a,b
        ld (DMAD+3),a
        ld a,(BDM)
        ld ix,CD
        call phys
        ret c
        ld (DMAD+4),a
        ld (DMAD+5),hl
        ld a,b
        ld (DMAD+7),a
        xor a
        ld (DMAD+10),a
        ld (DMAD+11),a
        call dmarun
        ret c
        ld de,(BN)
        ld ix,CS
        call add24
        ld ix,CD
        call add24
        ld hl,(BL)
        or a
        sbc hl,de
        ld (BL),hl
        jr nz,.part
        ld hl,LS
        ld de,CS
        ld bc,6
        ldir
        ld de,(BSS)
        ld ix,CS
        call add24
        ld de,(BDS)
        ld ix,CD
        call add24
        ld hl,(BH)
        dec hl
        ld (BH),hl
        ld a,h
        or l
        jp nz,.line
        ret
; A = mode: A = the DMA's place
place:  dec a
        ld a,2
        ret z
        ld a,1
        ret
; HL = bytes wanted, A = a mode, DE = its position: HL cut to the end of the bank (mine only). Carry = not mine.
room:   or a
        ret nz
        ld a,d
        cp $80
        ret c
        cp $E0
        ccf
        ret c
        push hl
        ld a,d
        and $1F
        ld d,a
        ld hl,$2000
        or a
        sbc hl,de
        ex de,hl
        pop hl
        call umin
        or a
        ret
; A = mode, IX = position: A = place, B:HL = the address. Carry = not there
phys:   or a
        jr z,.mine
        push af
        ld l,(ix+0)
        ld h,(ix+1)
        ld b,(ix+2)
        pop af
        call place
        or a
        ret
.mine:  ld a,(ix+1)
        rlca
        rlca
        rlca
        and 7
        sub 4
        ld e,a
        ld d,0
        ld hl,BNK
        add hl,de
        ld a,(hl)
        cp NBANK
        ccf
        ret c
        ld c,a
        rrca
        rrca
        rrca
        ld b,a
        and $E0
        ld h,a
        ld a,(ix+1)
        and $1F
        or h
        ld h,a
        ld l,(ix+0)
        ld a,b
        and $1F
        ld b,a
        ld a,1
        or a
        ret
add24:  ld a,(ix+0)
        add a,e
        ld (ix+0),a
        ld a,(ix+1)
        adc a,d
        ld (ix+1),a
        ret nc
        inc (ix+2)
        ret

; HL = a block: db source, target : db src 3 bytes : dw src stride : dst (3 bytes, or for the screen dw x, dw line... see
; api.inc) : dw dst stride : dw width in bytes, dw lines. Carry = refused or the DMA failed.
BB:     ds 17
KX:     dw 0                    ; the screen target: x, line, after clipping; and what was cut off
KY:     dw 0
CL:     dw 0
CT:     dw 0
CR:     dw 0
CBT:    dw 0
K_BLIT: ld de,BB
        ld bc,17
        ldir
        ld a,(BB)               ; the source
        ld c,a
        ld hl,(BB+2)
        ld (BSP),hl
        ld a,(BB+4)
        ld (BSP+2),a
        ld hl,(BB+5)
        ld (BSS),hl
        ld a,c
        cp 2
        jr c,.sm
        sub 2                   ; 2, 3: from the clipboard or the float, after its header
        call picbase            ; DE:A...
        ret c
        ld de,(BSP)
        ld ix,BSP
        ld (ix+0),l
        ld (ix+1),h
        ld (ix+2),a
        call add24
        ld a,(BB+4)
        add a,(ix+2)
        ld (ix+2),a
        ld c,2
.sm:    ld a,c
        ld (BSM),a
        ld hl,(BB+13)
        ld (BW),hl
        ld hl,(BB+15)
        ld (BH),hl
        ld a,(BB+1)
        cp 2
        jp z,.screen
        ld (BDM),a
        ld hl,(BB+7)
        ld (BDP),hl
        ld a,(BB+9)
        ld (BDP+2),a
        ld hl,(BB+11)
        ld (BDS),hl
        jp core
        ; to the screen, at x (even) BB+7, line BB+9, clipped to the view and the clip
.screen:ld hl,(VW)
        ld a,h
        or l
        ret z
        ld hl,(VX)              ; left = max(VX, CX0 up to even), right = min(VX+VW, CX1 down to even)
        ld de,(CX0)
        inc de
        res 0,e
        call umax
        ld (CL),hl
        ld hl,(VX)
        ld de,(VW)
        add hl,de
        ld de,(CX1)
        call umin
        res 0,l
        ld (CR),hl
        ld hl,(VY)
        ld de,(CY0)
        call umax
        ld (CT),hl
        ld hl,(VY)
        ld de,(VH)
        add hl,de
        ld de,(CY1)
        call umin
        ld (CBT),hl
        ld hl,(BB+7)
        ld de,(CL)
        call smax
        ld (KX),hl
        ld hl,(BB+7)
        ld de,(BW)
        add hl,de
        add hl,de
        ld de,(CR)
        call smin
        ld de,(KX)
        call less
        jp c,.gone
        or a
        sbc hl,de
        ret z
        srl h
        rr l
        ld (BW),hl
        ld hl,(BB+9)
        ld de,(CT)
        call smax
        ld (KY),hl
        ld hl,(BB+9)
        ld de,(BH)
        add hl,de
        ld de,(CBT)
        call smin
        ld de,(KY)
        call less
        jp c,.gone
        or a
        sbc hl,de
        ret z
        ld (BH),hl
        ; the source moves on by what was cut: left / 2 bytes, and a stride a line cut off the top
        ld hl,(KX)
        ld de,(BB+7)
        or a
        sbc hl,de
        srl h
        rr l
        ex de,hl
        ld ix,BSP
        call add24
        ld hl,(KY)
        ld de,(BB+9)
        or a
        sbc hl,de
        ld b,h
        ld c,l
.skip:  ld a,b
        or c
        jr z,.sk
        ld de,(BSS)
        ld ix,BSP
        call add24
        dec bc
        jr .skip
.sk:    ld hl,(KY)              ; the address: line * 256 + x / 2
        ld de,(KX)
        srl d
        rr e
        ld a,l
        ld (BDP+1),a
        ld a,h
        ld (BDP+2),a
        ld a,e
        ld (BDP),a
        ld a,1
        ld (BDM),a
        ld hl,256
        ld (BDS),hl
        jp core
.gone:  or a                    ; wholly clipped away: nothing to do, and no failure
        ret

; ---- the picture clipboard (slot 0) and the float (slot 1), in banks of added memory, one run of them --------------
PICB:   db 0,0                  ; first bank, how many (0 = none), width, height
PICN:   db 0,0
PICWW:  dw 0,0
PICHH:  dw 0,0
; C = a window + 1 being unloaded: the float (slot 1) forgotten if it is that window's. Keeps BC.
floatoff:
        ld a,(PICN+1)
        or a
        ret z
        ld a,(PICB+1)
        ld e,a
        ld d,0
        ld hl,BMAP
        add hl,de
        ld a,(hl)
        cp c
        ret nz
        xor a
        ld (PICN+1),a
        ret
; A = slot: B = the owner its banks carry, E = the slot, carry if it holds nothing
slot:   ld e,a
        ld d,0
        ld hl,PICN
        add hl,de
        ld a,(hl)
        or a
        scf
        ret z
        ld hl,PICB
        add hl,de
        ld c,(hl)
        ld b,$FF
        ld a,e
        or a
        jr z,.ow
        ld a,(PWHO)
        inc a
        ld b,a
.ow:    ld a,c
        call bmapat
        ld a,(hl)
        cp b
        scf
        ret nz
        or a
        ret
; A = slot: A:HL = where its pixels start (added memory), carry = none
picbase:call slot
        ret c
        ld a,c
        rrca
        rrca
        rrca
        ld b,a
        and $E0
        ld h,a
        ld l,PICHDR
        ld a,b
        and $1F
        or a
        ret

; A = slot, BC = 48 bytes for its palette (0 = not wanted): HL = width in pixels, DE = lines. Carry = none
K_PICINFO:
        push bc
        ld (.s),a
        call slot
        pop bc
        ret c
        ld a,b
        or c
        jr z,.sizes
        push bc
        ld a,(.s)
        call picbase
        ld de,10-PICHDR
        add hl,de               ; the palette is 10 into the header
        ld (BSP),hl
        ld (BSP+2),a
        ld a,2
        ld (BSM),a
        xor a
        ld (BDM),a
        pop hl
        ld (BDP),hl
        ld (BDP+2),a
        ld hl,48
        ld (BW),hl
        ld (BSS),hl
        ld (BDS),hl
        ld hl,1
        ld (BH),hl
        call core
        ret c
.sizes: ld a,(.s)
        add a,a
        ld e,a
        ld d,0
        ld hl,PICHH
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        push hl
        ld hl,PICWW
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        pop de
        or a
        ret
.s:     db 0

; HL = a block: db slot, source mode (0 mine, 1 video, 2 the clipboard) : db src 3 bytes : dw stride : dw width (even),
; dw lines, dw palette (48 bytes of mine, 0 = the desk's). Lines 0 = the slot emptied. Carry = not enough memory (the old
; contents stay) or refused.
PB_:    ds 13
NB:     db 0
NEWB:   db 0
OWNER:  db 0
K_PICPUT:
        ld de,PB_
        ld bc,13
        ldir
        ld hl,(PB_+9)
        ld a,h
        or l
        jp z,picfree
        ld hl,(PB_+7)           ; 58 + width/2 * lines, as A:HL
        srl h
        rr l
        ld b,h
        ld c,l
        ld de,(PB_+9)
        ld hl,PICHDR
        ld a,0
.mul:   add hl,bc
        adc a,0
        dec de
        inc d
        dec d
        jr nz,.mul
        inc e
        dec e
        jr nz,.mul
        ld de,8191
        add hl,de
        adc a,0
        ; banks = A:HL / 8192
        ld e,h
        srl a
        rr e
        srl a
        rr e
        srl a
        rr e
        srl a
        rr e
        srl a
        rr e
        ld a,e
        ld (NB),a
        ; a run of free banks of the pool
        ld b,POOL
        ld c,0                  ; C = how long the run is, B = the bank
.find:  ld a,b
        cp NBANK
        scf
        ret z
        call bmapat
        ld a,(hl)
        or a
        jr z,.free
        ld c,0
        jr .next
.free:  inc c
        ld a,(NB)
        cp c
        jr z,.found
.next:  inc b
        jr .find
.found: ld a,b
        sub c
        inc a
        ld (NEWB),a
        ; the owner: the kernel's for the clipboard, my window for the float
        ld a,(PB_)
        or a
        ld a,$FF
        jr z,.o
        ld a,(PWHO)
        inc a
.o:     ld (OWNER),a
        ; the header, in PRBUF (bank 3 of added memory: phys = its address)
        ld hl,lpic
        ld de,PRBUF
        ld bc,6
        ldir
        ld hl,PB_+7
        ld bc,4
        ldir
        ld hl,(PB_+11)
        ld a,h
        or l
        jr nz,.pal
        ld hl,palette
.pal:   ld bc,48
        ldir
        ld a,2
        ld (BSM),a
        ld (BDM),a
        ld hl,PRBUF
        ld (BSP),hl
        xor a
        ld (BSP+2),a
        ld a,(NEWB)
        call bankpos
        ld (BDP),hl
        ld (BDP+2),a
        ld hl,PICHDR
        ld (BW),hl
        ld (BSS),hl
        ld (BDS),hl
        ld hl,1
        ld (BH),hl
        call core
        ret c
        ; the rows
        ld a,(PB_+1)
        cp 2
        jr nz,.direct
        xor a                   ; from the clipboard: its pixels
        call picbase
        ret c
        ld ix,BSP
        ld (ix+0),l
        ld (ix+1),h
        ld (ix+2),a
        ld de,(PB_+2)
        call add24
        ld a,(PB_+4)
        add a,(ix+2)
        ld (ix+2),a
        ld a,2
        jr .sm
.direct:ld hl,(PB_+2)
        ld (BSP),hl
        ld a,(PB_+4)
        ld (BSP+2),a
        ld a,(PB_+1)
.sm:    ld (BSM),a
        ld hl,(PB_+5)
        ld (BSS),hl
        ld a,(NEWB)
        call bankpos
        ld de,PICHDR
        add hl,de               ; (within the bank)
        ld (BDP),hl
        ld (BDP+2),a
        ld a,2
        ld (BDM),a
        ld hl,(PB_+7)
        srl h
        rr l
        ld (BW),hl
        ld (BDS),hl
        ld hl,(PB_+9)
        ld (BH),hl
        call core
        ret c
        ; the old contents go, the new are recorded
        call picfree
        ld a,(NEWB)
        call bmapat
        ld a,(NB)
        ld b,a
        ld a,(OWNER)
.mark:  ld (hl),a
        inc hl
        djnz .mark
        ld a,(PB_)
        ld e,a
        ld d,0
        ld hl,PICB
        add hl,de
        ld a,(NEWB)
        ld (hl),a
        ld hl,PICN
        add hl,de
        ld a,(NB)
        ld (hl),a
        ld a,(PB_)
        add a,a
        ld e,a
        ld hl,PICWW
        add hl,de
        ld a,(PB_+7)
        ld (hl),a
        inc hl
        ld a,(PB_+8)
        ld (hl),a
        ld hl,PICHH
        add hl,de
        ld a,(PB_+9)
        ld (hl),a
        inc hl
        ld a,(PB_+10)
        ld (hl),a
        or a
        ret
lpic:   db "LPIC",1,0
; A = bank: A:HL = its start in added memory
bankpos:ld c,a
        rrca
        rrca
        rrca
        ld b,a
        and $E0
        ld h,a
        ld l,0
        ld a,b
        and $1F
        ret
; A = a bank: HL = its byte in BMAP, which crosses a page (bank 32 up). Keeps BC, DE.
bmapat: add a,BMAP&255
        ld l,a
        adc a,BMAP/256
        sub l
        ld h,a
        ret
; the slot PB_+0 emptied
picfree:ld a,(PB_)
        call slot
        jr c,.clear
        ld a,c
        call bmapat
        ld a,(PB_)
        ld e,a
        ld d,0
        push hl
        ld hl,PICN
        add hl,de
        ld b,(hl)
        pop hl
.f:     ld (hl),0
        inc hl
        djnz .f
.clear: ld a,(PB_)
        ld e,a
        ld d,0
        ld hl,PICN
        add hl,de
        ld (hl),0
        or a
        ret
        ENDMODULE
