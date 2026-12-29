; Whole files on the card, through the storage part (Hardware-IDE docs/STORAGE.md), handle 0. Interrupts stay on: the
; interrupt never touches the part or the register selector. A wait gives up after ten seconds.
ST_BUSY equ 1
ST_ERR  equ 2
ST_EOF  equ 4

; A = register: its value
creg:   out (SELECT),a
        in a,(DATA)
        ret

; wait until not busy: A = status, carry = an error (or gave up)
cwait:  push de
        push hl
        ld de,(FRAMES)
.l:     ld a,$C1
        call creg
        bit 0,a
        jr z,.done
        ld hl,(FRAMES)
        or a
        sbc hl,de
        ld a,h
        cp 3                    ; 768 frames
        jr c,.l
        pop hl
        pop de
        scf
        ret
.done:  pop hl
        pop de
        or a                    ; carry clear (the wait's compare may have left it set)
        bit 1,a
        ret z
        scf
        ret

; HL = name (zero ends it), E = command (1 read, 2 write): open it. Carry = could not.
fopen:  ld a,4
        call creg
        and $80                 ; fitted?
        scf
        ret z
        REG $C4,0
        call cwait
        ld a,$C7
        out (SELECT),a
.n:     ld a,(hl)
        out (DATA),a
        inc hl
        or a
        jr nz,.n
        ld a,$C2
        out (SELECT),a
        ld a,e
        out (DATA),a
        call cwait
        ret

; give up an open file: a written one is left as it was before
fdrop:  REG $C4,0
        REG $C2,11
        call cwait
        xor a
        ld (FOPEN),a
        ret

fclose: REG $C2,4
        call cwait
        push af
        xor a
        ld (FOPEN),a
        pop af
        ret

; HL = name, DE = buffer, BC = its size: the whole file into it. BC = length, carry = failed (absent, or too big).
K_LOAD: ld (BUFP),de
        ld (LEFT),bc
        ld de,0
        ld (GOT),de
        ld e,1
        or a
        call fopen
        ret c
        ld a,1
        ld (FOPEN),a
.l:     call cwait
        jr c,.fail
        call avail              ; DE = bytes ready
        ld a,d
        or e
        jr nz,.some
        ld a,$C1
        call creg
        and ST_EOF
        jr z,.l
        call fclose
        ld bc,(GOT)
        ret
.some:  call piece              ; B = how many of them fit (0 = 256), carry = none
        jr c,.fail
        ld a,$C7
        out (SELECT),a
        ld c,DATA
        ld hl,(BUFP)
        inir
        ld (BUFP),hl
        jr .l
.fail:  call fdrop
        scf
        ret

; HL = name, DE = buffer, BC = length: the file made or replaced. Carry = failed (the old file stays).
K_SAVE: ld (BUFP),de
        ld (LEFT),bc
        ld de,0
        ld (GOT),de
        ld e,2
        or a
        call fopen
        ret c
        ld a,1
        ld (FOPEN),a
.l:     ld hl,(LEFT)
        ld a,h
        or l
        jp z,fclose
        call cwait
        jr c,.fail
        call avail              ; DE = room
        ld a,d
        or e
        jr z,.l
        call piece
        ld a,$C7
        out (SELECT),a
        ld c,DATA
        ld hl,(BUFP)
        otir
        ld (BUFP),hl
        jr .l
.fail:  call fdrop
        scf
        ret

avail:  ld a,$C5
        call creg
        ld e,a
        ld a,$C6
        call creg
        ld d,a
        ret

; DE = bytes (1-256): B = the lesser of it and LEFT (0 = 256), taken from LEFT and added to GOT. Carry = LEFT is 0.
piece:  ld hl,(LEFT)
        ld a,h
        or l
        scf
        ret z
        or a
        sbc hl,de
        jr nc,.all
        ld de,(LEFT)
        ld hl,0
.all:   ld (LEFT),hl
        ld hl,(GOT)
        add hl,de
        ld (GOT),hl
        ld b,e
        or a
        ret
