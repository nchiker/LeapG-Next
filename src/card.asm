; Whole files on the card, through the storage part (Hardware-IDE docs/STORAGE.md), handle 0 (K_FCOPY: and 1, FOPEN2). Interrupts stay on: the
; interrupt never touches the part or the register selector. A wait gives up after 768 frames (13 s) and sets DEAD: what
; is then given up is not waited for again (fdrop). A part that runs a command ignores another, so a DISCARD that could not
; be given stays owed (OWED, a bit a handle) and is given before the next use of the card (fpay).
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
        ld a,1
        ld (DEAD),a
        pop hl
        pop de
        scf
        ret
.done:  ld h,a
        xor a
        ld (DEAD),a
        ld a,h
        pop hl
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
        ld (DEAD),a
        ld (PON),a              ; (a printing begun earlier went with its file)
        call fpay
        ret c
        REG $C4,0
        call cwait
        call fsend
        ret nc
        ld a,(DEAD)             ; no answer: the open may still happen, so it is given up
        or a
        scf
        ret z
        call fdrop
        scf
        ret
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

; give up an open file: a written one is left as it was before. Also K_FCOPY's second one. Handle 0 is left chosen.
fdrop:  ld a,(FOPEN2)
        add a,a                 ; 2 = handle 1's
        or 1
        ld b,a
        ld a,(OWED)
        or b
        ld (OWED),a
        xor a
        ld (FOPEN),a
        ld (FOPEN2),a
; give the DISCARDs owed, handle 1's first. Carry = the part runs a command (they stay owed). Handle 0 is left chosen.
; (BREAK may have cut in on a command still running: it would ignore DISCARD)
fpay:   ld a,(OWED)
        or a
        ret z                   ; (carry clear)
        call cidle
        jr c,.out
        ld a,(OWED)
        and 2
        jr z,.zero
        REG $C4,1
        call .drop
        ld a,(OWED)
        and 1
        ld (OWED),a
        jr fpay
.zero:  REG $C4,0
        call .drop
        xor a
        ld (OWED),a
        ret
.out:   REG $C4,0               ; (the flags stay)
        ret
.drop:  REG $C2,11              ; taken: nothing was running
        ld a,(DEAD)
        or a
        ret nz
        jp cwait

; carry = a command is still running (waited for, unless a wait has already given up). Handle 4, which is none, is left
; chosen, so that BUSY says nothing of a handle's data or room.
cidle:  REG $C4,4
        ld a,(DEAD)
        or a
        call z,cwait            ; (its carry may be an old command's error)
        ld a,$C1
        call creg
        rrca                    ; BUSY
        ret

; the desktop's loop, while DISCARDs are owed: give them as soon as the card answers, without ever waiting for it. (The
; board's storage program moves a command on only while somebody looks.)
owes:   ld a,(OWED)
        or a
        ret z
        ld a,1
        ld (DEAD),a
        jp fpay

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
