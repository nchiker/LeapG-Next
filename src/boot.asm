; The start: the SYS overlay (src/overlay.asm), which the loader leaves mapped. It goes on in IDLE (src/desk.asm).
start:  di
        ld sp,$FF00
        im 1
        xor a
        ld (DONE),a
        inc a                   ; the border: palette entry 1, the desk blue (mode 5 draws it through the palette)
        out ($FE),a
        dec a
        ld hl,ZCNT              ; kernel variables
        ld de,ZCNT+1
        ld bc,$FF
        ld (hl),a
        ldir
        ld a,CWCARD
        ld (CWLIM),a
        xor a
        ld hl,WINS              ; and those in the other pages of slot 7
        ld de,WINS+1
        ld bc,$3FF
        ld (hl),a
        ldir
        ld hl,PEND
        ld de,PEND+1
        ld bc,$FF
        ld (hl),a
        ldir
        ld a,CWSAVE
        ld (CWW),a
        xor a
        ld hl,DLG               ; the dialog's, the zoom's
        ld de,DLG+1
        ld bc,$E600-DLG-1
        ld (hl),a
        ldir
        ld hl,KV                ; API 7's variables
        ld de,KV+1
        ld bc,512-1
        ld (hl),0
        ldir
        ld hl,PAGES             ; the programs' pages
        ld de,PAGES+1
        ld bc,NWIN*NPAGE-1
        ld (hl),0
        ldir
        ld a,$18                ; how many banks are fitted (224; 64 with 512K)
        out (SELECT),a
        in a,(DATA)
        ld c,a
        ld hl,BMAP              ; the kernel's and the built-in programs' banks are taken, and those not fitted
        ld b,0
.bm:    ld a,b
        cp POOL
        jr c,.tk
        cp c
        ld a,0
        jr c,.st
.tk:    ld a,$FF
.st:    ld (hl),a
        inc hl
        inc b
        ld a,b
        cp NBANK
        jr c,.bm
        ld ix,PROGS
        ld de,16
        ld c,KBANKS             ; code banks
        ld b,NPROG
.pt:    ld (ix+0),c
        inc c
        ld (ix+1),c
        inc c
        ld a,KBANKS+2*NPROG+NPROG
        sub b
        ld (ix+2),a
        add ix,de
        djnz .pt
        call G_INIT
        call deskinit           ; the desktop icons' art
        call settheme           ; the first colour's own blue, with or without a settings file
        REG $62,1               ; sprites' see-through colour
        call ptrinit
        call sprites_off
        xor a                   ; each program: its data bank cleared, then init
.p:     push af
        call mapprog
        pop af
        ld hl,($800C)           ; a built-in's place may be empty (the card set has only "Programs"): its record stays
        ld de,"G"*256+"L"       ; zeros, height 0, and k_open does nothing with it
        or a
        sbc hl,de
        jr nz,.empty
        push af
        call header
        pop af
        push af
        call startprog
        pop af
.empty:
        inc a
        cp NPROG
        jr c,.p
        ld a,1                  ; the built-ins there are open, the first in front
        call k_open
        xor a
        call k_open
        ei
        ld a,1
        ld (BOOTING),a
        call loadcfg            ; as it was left
booted: xor a
        ld (DCNT),a
        ld (DIRTY),a
        ld a,(BOOTING)
        cp 2
        call z,dirty            ; a program was stopped on the way: leave it out from now on
        xor a
        ld (BOOTING),a
        call K_PAINTALL
        ld a,$A5
        ld (DONE),a
        jp IDLE
