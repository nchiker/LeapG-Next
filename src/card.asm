; Whole files on the card, through the storage part (Hardware-IDE docs/STORAGE.md), handle 0 (K_FCOPY: and 1, FOPEN2). Interrupts stay on: the
; interrupt never touches the part or the register selector. A wait gives up after 768 frames (13 s; a file being
; written: 3584, a minute, CWLIM) and sets DEAD: what
; is then given up is not waited for again (fdrop). A part that runs a command ignores another, and the board's storage
; program looks at the chosen handle ($C4) only when it gets to the command: so no command is given and $C4 is not changed
; before cidle says the chosen handle is not BUSY. A DISCARD that cannot be given, or has not finished, stays owed (OWED,
; a bit a handle) and is seen to before the next use of the card (fpay).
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
.l:     call kpoll
        ld a,$C1
        call creg
        bit 0,a
        jr z,.done
        ld hl,BCARD             ; BREAK held in a program behind (bghold): its card calls are given up
        ld a,(hl)
        cp 2
        jr z,.give
        ld (hl),1
        ld hl,(FRAMES)
        or a
        sbc hl,de
        ld a,h
        ld hl,CWLIM
        cp (hl)                 ; CWLIM * 256 frames
        jr c,.l
.give:  ld a,1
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
        call nc,cidle           ; a command still running (an ERASE given up, say) would have ours ignored
        ret c
        REG $C4,0
        call fsend
        ret nc
        ld a,CWCARD             ; (refused at once: the long limit does not stay)
        ld (CWLIM),a
        ld a,(DEAD)             ; no answer: the open may still happen, so it is given up
        or a
        scf
        ret z
        call fdrop
        scf
        ret
; HL = name, E = command, for the chosen handle, which is idle: the name sent, the command given and waited for
fsend:  ld a,e
        cp 2                    ; to be written: saving takes what it takes (a full card, a slow one)
        ld a,(CWW)              ; CWSAVE; the settings: CWCARD (savecfg)
        jr z,.lim
        ld a,CWCARD
.lim:   ld (CWLIM),a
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

; give up an open file: a written one is left as it was before. Also K_FCOPY's second one.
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
        ld a,CWCARD
        ld (CWLIM),a
; give the DISCARDs owed, handle 1's first; a bit is cleared once its handle is seen closed with nothing running. Carry =
; some are still owed, and $C4 is as the unfinished command needs it. (BREAK may have cut in on a command still running.)
fpay:   ld a,(OWED)
        or a
        ret z                   ; (carry clear)
        call cidle
        ret c
        ld a,(OWED)
        and 2
        rrca                    ; the handle: 1, else 0
        ld c,a
        ld b,$C4
        call setreg             ; DISCARD even if not OPEN: a name sent and never opened (BREAK) stays in the part
        REG $C2,11              ; taken: no command runs. The board may still be filling or emptying a buffer, and then
        ld a,(DEAD)             ; starts this one later, reading $C4 then
        or a
        call z,cwait
        ld a,$C1
        call creg
        rrca
        ret c                   ; unfinished
        call .open
        scf
        ret nz
.paid:  ld a,(OWED)
        bit 1,a
        jr z,.none
        and 1
        jr .set
.none:  xor a
.set:   ld (OWED),a
        jr fpay
.open:  ld a,$C1
        call creg
        and $20                 ; OPEN
        ret

; carry = the chosen handle stays BUSY (waited for, unless a wait has already given up): a command may be running, and
; nothing may be given nor another handle chosen. Keeps BC, DE, HL.
cidle:  ld a,(DEAD)
        or a
        call z,cwait            ; (its carry may be an old command's error)
        ld a,$C1
        call creg
        rrca                    ; BUSY
        ret

; a piece loop that gets no bytes, no end, no error and no BUSY (the handle is not what it was) is given up after 768
; frames. cstamp: progress. cstall: carry = not yet. Spoil HL, DE (cstamp: HL).
cstamp: ld hl,(FRAMES)
        ld (CPSTALL),hl
        ret
cstall: ld hl,(FRAMES)
        ld de,(CPSTALL)
        or a
        sbc hl,de
        ld a,h
        cp 3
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
        ld a,CWCARD
        ld (CWLIM),a
        pop af
        ret

; Typing goes on while the card is waited for (an autosave, say): the desktop's loop is not looking, so a wait looks at
; the keys once a frame, and a new press of a typing key is put by in KQ (up to KQMAX) for the loop (kqtake, desk.asm).
; Only for a front program that has the plain keys, with no menu or box; not chords (right Ctrl, CAPS SHIFT + a digit
; or SPACE: BREAK stops a copy), not arrows. Keeps BC, DE, HL, IX.
kpoll:  push hl
        ld a,(FRAMES)
        ld hl,KSEEN
        cp (hl)
        jr z,.hl
        ld (hl),a
        ld a,(BOOTING)
        or a
        jr nz,.hl
        push bc
        push de
        push ix
        call .look
        pop ix
        pop de
        pop bc
.hl:    pop hl
        ret
.look:  call scan
        ld c,a
        ld a,(RAWK)
        or a
        jr nz,.down
        ld (LASTKEY),a          ; all up: the same key again is a new press
        ld (RAWWAS),a
        ld (SWALLOW),a
        ld (KREJ),a
        ret
.down:  ld a,c                  ; (SYMBOL SHIFT and a key with no sign: 0, but not "all up")
        or a
        jr z,.rej
        ld hl,LASTKEY
        cp (hl)
        ret z
        ld a,(RAWK)             ; the same key with another code (keys): not a new press
        ld hl,RAWWAS
        cp (hl)
        jr nz,.new
        ld a,(CODEWAS)
        cp c
        ret nz
.new:   ld a,(SWALLOW)
        or a
        ret nz
        call ktype
        jr nz,.rej
        ld a,(RAWK)             ; the key of a chord let go first: spent, not typed
        ld hl,KREJ
        cp (hl)
        jp z,kspend
        jr .ours
.rej:   ld a,(RAWK)             ; a chord: not kept, but its key is remembered
        ld (KREJ),a
        ret
.ours:  ld a,(MENU)
        ld hl,DLG
        or (hl)
        ret nz
        ld a,(ZCNT)
        or a
        ret z
        ld a,(ZLIST)
        call winrec
        ld a,(ix+WIN_GRAB)
        call plaingrab
        ret z
        ld a,(ZLIST)
        ld hl,KQWIN
        cp (hl)
        jr z,.same
        ld (hl),a               ; typed to another window: forgotten
        xor a
        ld (KQN),a
.same:  ld a,(KQN)
        cp KQMAX
        ret nc
        inc a
        ld (KQN),a
        add a,KQ-1-$F000
        ld l,a
        ld h,$F0
        ld (hl),c
        jp kspend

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
        call cstamp
.l:     call cwait
        jr c,.fail
        call avail              ; DE = bytes ready
        ld a,d
        or e
        jr nz,.some
        ld a,$C1
        call creg
        and ST_EOF
        jr nz,.eof
        call cstall
        jr c,.l
        jr .fail
.eof:   call fclose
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
        call cstamp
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
wloop:  call cstamp
.l:     ld hl,(LEFT)
        ld a,h
        or l
        ret z                   ; (carry clear)
        call cwait
        jr c,.fail
        call avail              ; DE = room
        ld a,d
        or e
        jr nz,.room
        call cstall
        jr c,.l
        jr .fail
.room:  call piece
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
