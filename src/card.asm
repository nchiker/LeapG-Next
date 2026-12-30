; Whole files on the card, through the storage part (Hardware-IDE docs/STORAGE.md), handle 0 (K_FCOPY: and 1, FOPEN2). Interrupts stay on: the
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

; HL = name (zero ends it), E = command (1 read, 2 write): open it. Carry = could not, or one is open.
fopen:  ld a,(FOPEN)
        or a
        scf
        ret nz
        ld a,4
        call creg
        and $80                 ; fitted?
        scf
        ret z
        xor a
        ld (PON),a              ; (a printing begun earlier went with its file)
        REG $C4,0
        call cwait
; HL = name, E = command, for the chosen handle, which is idle: the name sent, the command given and waited for
fsend:  ld a,$C7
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

; give up an open file: a written one is left as it was before. K_FCOPY's second one first; handle 0 is left chosen
fdrop:  ld a,(FOPEN2)
        or a
        jr z,.one
        REG $C4,1
        call cwait
        REG $C2,11
        call cwait
        xor a
        ld (FOPEN2),a
.one:   REG $C4,0
        call cwait              ; (BREAK may have cut in on a command still running: it would ignore DISCARD)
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
; A file too big has given its first BC bytes when it fails (Write reads a header so).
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
        call K_WOPEN
        ret c
        call wloop
        ret c
        jr fcommit

; a file written in pieces (API 9). HL = name: opened for writing. Carry = could not.
K_WOPEN:ld de,0
        ld (GOT),de
        ld e,2
        or a
        call fopen
        ret c
        ld a,1
        ld (FOPEN),a
        ret
; DE = bytes, BC = how many: added to it. Carry = failed, and the file is given up (the old one stays).
K_WRITE:ld a,(FOPEN)
        cp 1                    ; open, and for writing
        scf
        ret nz
        ld (BUFP),de
        ld (LEFT),bc
wloop:  ld hl,(LEFT)
        ld a,h
        or l
        ret z                   ; (carry clear)
        call cwait
        jr c,.fail
        call avail              ; DE = room
        ld a,d
        or e
        jr z,wloop
        call piece
        ld a,$C7
        out (SELECT),a
        ld c,DATA
        ld hl,(BUFP)
        otir
        ld (BUFP),hl
        jr wloop
.fail:  call fdrop
        scf
        ret
; what was written takes the old file's place. Carry = failed.
K_WCLOSE:
        ld a,(FOPEN)
        cp 1
        scf
        ret nz
; The last buffer is written by FLUSH, not by CLOSE: if that fails (a full card) DISCARD still finds the old file.
fcommit:REG $C2,5
        call cwait
        jp c,wloop.fail
        jp fclose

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
