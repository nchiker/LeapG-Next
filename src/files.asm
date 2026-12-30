; API 18 (the SYS overlay): erase, free space and copy on the card (Hardware-IDE docs/STORAGE.md), and a program opened
; with a document. A card call that fails gives carry and A = why (api.inc, CARD_*). Every loop here ends: cwait gives
; up on a part that stays busy and answers ERROR, and one that gives no bytes, no end and no error is given up too.

; HL = name: erased
K_DELETE:
        call cready
        ret c
        ld e,6
        call fsend
        jr c,cerr
        xor a
        ret

; DE:HL = bytes free
K_FREE: call cready
        ret c
        REG $C2,8
        call cwait
        jr c,cerr
        ld a,$C8
        call creg
        ld l,a
        ld a,$C9
        call creg
        ld h,a
        ld a,$CA
        call creg
        ld e,a
        ld a,$CB
        call creg
        ld d,a
        xor a
        ret

; handle 0 chosen and the part idle, for a command of its own (a command that is running would have ours ignored, and
; seem done). Carry: A = 0 a file is open or no storage, CARD_NOANSWER it stays busy. Keeps HL, DE.
cready: ld a,(FOPEN)
        or a
        jr nz,.no
        ld a,4
        call creg
        and $80                 ; fitted?
        jr z,.no
        xor a
        ld (DEAD),a
        push hl
        push de
        call fpay
        call nc,cidle
        pop de
        pop hl
        jr c,.late
        REG $C4,0
        or a
        ret
.no:    xor a
        scf
        ret
.late:  ld a,api.CARD_NOANSWER
        scf
        ret

; after a failure: A = the part's error code, or CARD_NOANSWER when the wait gave up (the outcome is not known); carry
cerr:   ld a,(DEAD)
        or a
        ld a,api.CARD_NOANSWER
        jr nz,.c
        ld a,$C3
        call creg
.c:     scf
        ret

; HL = from, DE = to: through handle 0 (reading) and 1 (writing), a piece of up to 256 bytes at a time. What is written
; takes the old file's place only at FLUSH, after the whole has been read; anything wrong before that is DISCARDed. After
; any failure "to" is whole: the old file or the new one.
K_FCOPY:
        ld a,(FOPEN)
        or a
        jr nz,.refuse
        call samename
        jr z,.refuse
        push de
        ld e,1
        or a
        call fopen              ; the source; carry also for no storage
        pop de
        jr nc,.src
        ld a,4
        call creg
        and $80
        jr z,.refuse
        jp .fail
.refuse:xor a
        scf
        ret
.src:   ld a,2
        ld (FOPEN),a
        ld hl,CPSIZE            ; its size, before another command has a result
        ld b,$C8
.size:  ld a,b
        call creg
        ld (hl),a
        inc hl
        inc b
        ld a,b
        cp $CC
        jr c,.size
        ld a,1                  ; (set before the handle is used: BREAK may cut in anywhere)
        ld (FOPEN2),a
        push de
        REG $C4,1
        call cwait
        pop hl
        ld e,2
        call fsend
        jp c,.fail
.piece: call .stamp             ; a piece done, or the first to come
.read:  call .brk
        jp nc,.stop
        REG $C4,0
        call cwait
        jp c,.fail
        call avail              ; DE = bytes ready
        ld a,d
        or e
        jr nz,.got
        ld a,$C1
        call creg
        and ST_EOF
        jr nz,.end
        call .stalled
        jr c,.read
        jp .silent
.got:   ld a,$C7
        out (SELECT),a
        ld c,DATA
        ld b,e                  ; (0 = 256)
        ld hl,CPBUF
        inir
        ld hl,(CPSIZE)          ; counted off the size: a file that comes short or long is not committed
        or a
        sbc hl,de
        ld (CPSIZE),hl
        ld hl,(CPSIZE+2)
        ld bc,0
        sbc hl,bc
        ld (CPSIZE+2),hl
        jp c,.short
        ld (LEFT),de
        ld hl,CPBUF
        ld (BUFP),hl
        REG $C4,1
        call .stamp
.write: call cwait
        jp c,.fail
        call avail              ; DE = room
        ld a,d
        or e
        jr nz,.room
        call .stalled
        jr c,.write
        jp .silent
.room:  call piece              ; B = the lesser of it and LEFT (0 = 256)
        ld a,$C7
        out (SELECT),a
        ld c,DATA
        ld hl,(BUFP)
        otir
        ld (BUFP),hl
        ld hl,(LEFT)
        ld a,h
        or l
        jr nz,.write
        call K_BUSY             ; a piece moved: not stuck
        jp .piece
.end:   ld hl,(CPSIZE)
        ld a,h
        or l
        ld hl,(CPSIZE+2)
        or h
        or l
        jr nz,.short
        REG $C4,1
        call cwait
        jr c,.fail
        REG $C2,5               ; FLUSH: a full card fails here, and DISCARD still finds the old file
        call cwait
        jr c,.fail
; the new file is in its place now, whatever CLOSE says, so long as it answers
        REG $C2,4
        call cwait
        jr nc,.closed
        ld a,(DEAD)
        or a
        jr nz,.fail
.closed:xor a
        ld (FOPEN2),a
        REG $C4,0
        call cwait
        call fclose             ; the source: nothing of the copy hangs on it
        xor a
        ret
.short: call fdrop
        xor a
        scf
        ret
.stop:  call fdrop
        call K_BUSY             ; the hold has been answered: the program has its second to return
        ld a,api.CARD_STOPPED
        scf
        ret
.silent:ld a,api.CARD_NOANSWER  ; no bytes, no end, no error for 768 frames
        scf
        jr .give
.fail:  call cerr               ; (before DISCARD clears it)
.give:  push af
        call fdrop
        pop af
        ret
; carry clear = BREAK/Esc is held
.brk:   ld a,$FE
        in a,($FE)
        rra
        ret c
        ld a,$7F
        in a,($FE)
        rra
        ret
.stamp: ld hl,(FRAMES)
        ld (CPSTALL),hl
        ret
; carry = not yet 768 frames since .stamp
.stalled:
        ld hl,(FRAMES)
        ld de,(CPSTALL)
        or a
        sbc hl,de
        ld a,h
        cp 3
        ret

; Z = the names at HL and DE are the same file (the card folds case). Keeps HL, DE.
samename:
        push hl
        push de
.c:     ld a,(de)
        call .up
        ld b,a
        ld a,(hl)
        call .up
        cp b
        jr nz,.n
        inc hl
        inc de
        or a
        jr nz,.c
.n:     pop de
        pop hl
        ret
.up:    cp "a"
        ret c
        cp "z"+1
        ret nc
        sub 32
        ret

; HL = program, DE = document: K_RUN, and the document for it (src/load.asm, pending)
K_RUNDOC:
        push de
        call K_RUN
        pop hl
        xor a
        ld (DOCWIN),a           ; an untaken one would now read as the new name
        ld a,(RNAME)
        or a
        ret z
        ld a,(hl)
        or a
        ret z                   ; no document: K_RUN alone
        ld de,DOCBUF
        ld b,12
.c:     ld a,(hl)
        or a
        jr z,.end
        ld (de),a
        inc hl
        inc de
        djnz .c
.end:   xor a
        ld (de),a
        ld a,2
        ld (PEND),a
        ret

; HL = a 13-byte buffer: my document, once. Carry = none.
K_DOCGET:
        ld a,(PWHO)
        inc a
        ld b,a
        ld a,(DOCWIN)
        cp b
        scf
        ret nz
        ex de,hl
        ld hl,DOCBUF
        ld bc,13
        ldir
        xor a
        ld (DOCWIN),a
        ret
