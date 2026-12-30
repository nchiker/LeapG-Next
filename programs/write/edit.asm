; Write: editing and Undo (resident).
; Undo holds only what changed. Deleted characters are moved (not copied) to the far end of the document's pages, where
; the text never reaches: any deletion, however large, can be taken back. Changes of style keep their old attributes as
; runs in the scratch page; only when there are more than 2048 runs is that one kind of change left without Undo.

; DE = a place, BC = how many: carry = a return among them
hascr:  ld a,b
        or c
        ret z
.l:     call busy
        push bc
        call getc
        pop bc
        cp CR
        scf
        ret z
        inc de
        dec bc
        ld a,b
        or c
        jr nz,.l
        ret                     ; (carry clear)

; E_POS, E_DEL, E_INS (0 or 1: ONE), E_KIND: the edit, with everything that follows. Carry = no room.
edit:   ld hl,(E_POS)
        ld de,(E_DEL)
        add hl,de
        ex de,hl
        ld hl,(LEN)
        or a
        sbc hl,de
        ret c                   ; (more than there is)
        ld hl,(LEN)
        ld de,(E_DEL)
        or a
        sbc hl,de
        ld de,(E_INS)
        add hl,de
        ld de,MAX+1
        or a
        sbc hl,de
        jr c,.room
        ld hl,m_full
        ld (MSG),hl
        scf
        ret
.room:  call relfrom
        call record
        ld hl,(E_INS)
        ld a,h
        or l
        jr z,.relay
        ld de,(E_POS)           ; the tail up
        ld hl,(LEN)
        or a
        sbc hl,de
        inc hl
        ld b,h
        ld c,l
        ld hl,(E_INS)
        add hl,de
        call docmove
        ld hl,ONE
        ld de,(E_POS)
        ld bc,1
        call dput
        ld hl,(LEN)
        ld de,(E_INS)
        add hl,de
        ld (LEN),hl
.relay: call relay
        or a
        ret

; E_FROM and RLSCAN: the line to lay out again from: the one before the change's, or the paragraph's first if a return
; is involved
relfrom:ld de,(E_POS)
        ld bc,(E_DEL)
        call hascr
        jr c,.cr
        ld a,(E_INS)
        or a
        jr z,.no
        ld a,(ONE)
        cp CR
        jr z,.cr
.no:    xor a
        ld (RLSCAN),a
        ld hl,(E_POS)
        call lineof
        ld a,h
        or l
        jr z,.set
        dec hl
        jr .set
.cr:    ld a,1
        ld (RLSCAN),a
        ld hl,(E_POS)
        call parastart
        call lineof
.set:   ld (E_FROM),hl
        ret

relay:  ld hl,(E_POS)
        ld (RLP),hl
        ld hl,(E_INS)
        ld (RLI),hl
        ld hl,(E_DEL)
        ld (RLD),hl
        call relayout
        ld hl,(E_POS)
        ld de,(E_INS)
        add hl,de
        ld (CUR),hl
        xor a
        ld (SELON),a
        ld (GOALON),a
        ld hl,0
        ld (MSG),hl
        inc a
        ld (WDIRTY),a
        xor a
        ld (DRAGON),a           ; the positions a drag held are no longer the text's
        call setdirty
        jp visible

; what goes is put aside before the edit. Typing on, or deleting on, is one.
record: ld a,(E_KIND)
        dec a
        jr nz,.nt
        ld a,(UKIND)
        dec a
        jp nz,.fresh
        ld de,(E_DEL)
        ld a,d
        or e
        jp nz,.fresh
        ld hl,(UPOS)
        ld de,(UINS)
        add hl,de
        ld de,(E_POS)
        or a
        sbc hl,de
        jp nz,.fresh
        ld hl,(UDEL)            ; the text must not grow into what is put aside
        ld de,(LEN)
        add hl,de
        ld de,CAP-1
        or a
        sbc hl,de
        jp nc,.fresh
        ld hl,UINS
        jp incw
.nt:    dec a
        jr nz,.fresh
        ld a,(UKIND)            ; deleting on, backwards
        cp 2
        jr nz,.fresh
        ld hl,(E_POS)
        inc hl
        ld de,(UPOS)
        or a
        sbc hl,de
        jr nz,.fresh
        ld hl,CAP               ; one more in front of those put aside
        ld de,(UDEL)
        or a
        sbc hl,de
        ld de,(E_POS)
        ld bc,1
        call rotl
        ld hl,(E_POS)
        ld (UPOS),hl
        ld hl,UDEL
        call incw
        ld hl,(LEN)
        dec hl
        ld (LEN),hl
        ret
.fresh: ld a,(E_KIND)
        ld (UKIND),a
        ld hl,(E_POS)
        ld (UPOS),hl
        ld hl,(E_INS)
        ld (UINS),hl
        ld bc,(E_DEL)
        ld (UDEL),bc
        ld a,b
        or c
        ret z
        ld hl,CAP
        ld de,(E_POS)
        call rotl
        ld hl,(LEN)
        ld de,(E_DEL)
        or a
        sbc hl,de
        ld (LEN),hl
        ret

; A = a character, over the selection if there is one, in CURSTY
insert: ld (ONE),a
        call range
        jr z,.plain
        call selected
        ld de,(SELA)            ; over a selection: in its first letter's style
        call getc
        cp CR
        ld a,c
        jr nz,.sty
        ld l,c
        ld h,RMARK/256
        ld a,(hl)
.sty:   cp PICATT
        jr nz,.st
        ld a,DEFATT
.st:    ld (CURSTY),a
        jr .set
.plain: ld hl,(CUR)
        ld (E_POS),hl
        ld hl,0
        ld (E_DEL),hl
.set:   ld a,(CURSTY)
        ld (ONE+1),a
        ld a,(ONE)
        cp CR
        jr nz,.n
        ld hl,(E_POS)           ; a new return belongs to the paragraph it splits
        call rulat
        call nobreak            ; (a page break stays with the paragraph's last return)
        ld d,a
        ld a,(CURSTY)
        ld e,a
        call rulmark
        ld (ONE+1),a
.n:     ld hl,1
        ld (E_INS),hl
        ld a,1
        ld (E_KIND),a
        jp edit
; E_POS, E_DEL = the selection
selected:
        ld hl,(SELA)
        ld (E_POS),hl
        ex de,hl
        ld hl,(SELB)
        or a
        sbc hl,de
        ld (E_DEL),hl
        ret
delete: call range
        jr nz,cutout
        ld hl,(CUR)
        ld a,h
        or l
        ret z
        dec hl
        ld (E_POS),hl
        ex de,hl
        call getc
        cp CR
        ld a,c
        jr nz,.one
        call brkof
        jr z,.one
        ld d,c                  ; just after a page break: the break goes first, the return stays
        ld e,0
        call rulbrk
        jp setret
.one:   ld hl,1
        ld (E_DEL),hl
        ld a,2
        jr remove
; A = a ruler: the return at E_POS (there is one) takes it, as one edit
setret: ld (ONE+1),a
        ld a,CR
        ld (ONE),a
        ld hl,1
        ld (E_DEL),hl
        ld (E_INS),hl
        ld a,3
        ld (E_KIND),a
        call edit
        jp cursty
; the selection taken out
cutout: call selected
        ld a,3
remove: ld (E_KIND),a
        ld hl,0
        ld (E_INS),hl
        call edit
        jp cursty

setdirty:
        ld a,1
        ld (CHANGED),a
        ld a,(DIRTY)
        or a
        ret nz
        inc a
        ld (DIRTY),a
; the title from the name and whether it is changed; ask before closing when it is
retitle:ld hl,NAME
        ld a,(hl)
        or a
        jr nz,.n
        ld hl,s_untitled
.n:     ld de,TITLE
        call ui_cat
        ld a,(DIRTY)
        or a
        jr z,.t
        ld hl,s_star
        call ui_cat
.t:     ld a,(DIRTY)
        call K_ASKCLOSE
        ld ix,(WINP)
        ld hl,TITLE
        jp K_TITLE
