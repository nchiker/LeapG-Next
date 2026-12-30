; Board probe for Paint (docs/PAINT.md section 8): does FILL work in mode 5, and DMA from video to video?  HOME.ROM of a
; set of its own (ROMS/PROBE), built by tools/probe-paint.mjs, tested by tests/probe.mjs.  Every check reads video memory
; back with the processor (through $E0), so the chip and the DMA do not mark their own work.  Results are printed on the
; stock screen (mode 0), which needs nothing that is under test.  Every wait has a limit.
        DEVICE NOSLOT64K
SELECT  equ $27
DATA    equ $2F
SLOT5   equ $15
MODE    equ $41
WBASE   equ $48
CMD     equ $52
WSEL    equ $53
DMAST   equ $F1
DMAIX   equ $F2
DMAD    equ $F3

WIN     equ $A000               ; the video bank shown in slot 5
VY      equ 48                  ; the view: 448 x 288 at 32, 48 (bytes 16-239 of a line)
VH      equ 288
VX      equ 16
VW      equ 224
SEEDA   equ 11
SEEDB   equ 101
SEEDC   equ 53
SEEDG   equ 197
LIMITH  equ 3                   ; a wait gives up after 3 x 65536 lines (about 12 s)
PASS    equ 1
FAIL    equ 2
SLOW    equ 3
        IFNDEF LABSUM
LABSUM  equ $94AF               ; test 5: the sum of the view after drawing, as the lab draws it (tests/probe.mjs)
        ENDIF

; variables, HOME RAM
STAGE   equ $C000               ; for the lab test: test * 16 + step, set before each check; $FF at the end
RES     equ $C001               ; 6 bytes, by test 1-5
WHY     equ $C008               ; 6 words: the reason's text
BADS    equ $C014               ; 6 words: wrong bytes
TIMES   equ $C020               ; 4 bytes each: lines. 0 one copy, 1 restore, 2 blank fill, 3 snake fill
SUM     equ $C030
T4HOW   equ $C032               ; 1 a key, 2 the timer
CELLS   equ $C034               ; cells the stopped fill had painted
TIMEROK equ $C036
TLINES  equ $C037               ; word: lines in 8 frames
LN      equ $C040               ; 3 bytes: the lines timed
LASTL   equ $C044
LASTF   equ $C046
LOOPS   equ $C048               ; 3 bytes: the backstop if the timer does not move
BK      equ $C050
NB      equ $C051
YY      equ $C052               ; word
GEN     equ $C054               ; word
BAD     equ $C056               ; word
BADAT   equ $C058               ; bank, offset (word)
SEED    equ $C05B
SEEDO   equ $C05C
MAZEF   equ $C05D
SKIPV   equ $C05E
FLAGS   equ $C05F
TEST    equ $C060
ITER    equ $C061
TOTAL   equ $C062               ; 3 bytes
GOES    equ $C065               ; word
NUM     equ $C068               ; 4 bytes
ROW     equ $C06C
COL     equ $C06D
ATTR    equ $C06E
CPTR    equ $C070               ; word
PB      equ $C080               ; 16 command parameters
DD      equ $C090               ; 12 DMA bytes
DIGITS  equ $C0A0
CFLAG   equ $C0C0               ; 64: a cell's mismatches
LINEBUF equ $C100               ; 256, on a page
LINE2   equ $C200

        MACRO REG r, v
        ld bc,r*256+v
        call setreg
        ENDM
        MACRO AT row, col, attr, str
        call print
        db row, col, attr, str, 0
        ENDM

; ---- start. Everything up to "shadow" runs from the ROM, below the hooks at $0D31.
        org $0000
        di
        ld sp,$FF00
        jp start
        ds $38-$,0
        ei
        reti

start:  ld a,7
        out ($FE),a
        xor a
        ld (STAGE),a
        call cls
        call present
        jp nz,absent
        call shadow
        jp main

present:xor a
        out (SELECT),a
        in a,(DATA)
        cp $4C
        ret nz
        ld a,4
        out (SELECT),a
        in a,(DATA)
        and 3                   ; added memory, new video
        cp 3
        ret nz
        ld a,$35                ; command banks in the set
        out (SELECT),a
        in a,(DATA)
        or a
        jr z,.none
        xor a
        ret
.none:  or 1
        ret

; run from a RAM copy of this ROM in slot 0 (as src/spike.asm)
shadow: REG SLOT5,0
        ld hl,$0000
        ld de,WIN
        ld bc,$2000
        ldir
        REG SLOT5,$FF
        REG $10,0
        REG $19,1
        ret

absent: AT 2,0,$38,"PAINT PROBE"
        AT 6,0,$57,"HARDWARE NOT FOUND."
        AT 9,0,$38,"It needs the video chip, the"
        AT 10,0,$38,"added memory, and BANKS.BIN in"
        AT 11,0,$38,"the set (ROMS/PROBE)."
        ld a,2
        out ($FE),a
        ld a,$FF
        ld (STAGE),a
        di
        halt

; ---- the stock screen
cls:    ld hl,$4000
        ld de,$4001
        ld bc,$17FF
        ld (hl),0
        ldir
        inc hl
        inc de
        ld bc,$02FF
        ld (hl),$38
        ldir
        ret

; inline: row, column, attribute, text, 0
print:  pop hl
        ld a,(hl)
        ld (ROW),a
        inc hl
        ld a,(hl)
        ld (COL),a
        inc hl
        ld a,(hl)
        ld (ATTR),a
        inc hl
        call puts
        jp (hl)

; HL = text, at ROW, COL; returns HL after the 0
puts:   ld a,(hl)
        inc hl
        or a
        ret z
        call putc
        jr puts

; A = a character
putc:   push hl
        push de
        push bc
        call glyph              ; DE = its 8 bytes
        ld a,(ROW)
        ld c,a
        and $18
        or $40
        ld h,a
        ld a,c
        and 7
        rrca
        rrca
        rrca
        ld l,a
        ld a,(COL)
        or l
        ld l,a
        ld b,8
.g:     ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz .g
        ld a,(ROW)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(COL)
        ld e,a
        ld d,$58
        add hl,de
        ld a,(ATTR)
        ld (hl),a
        ld hl,COL
        inc (hl)
        pop bc
        pop de
        pop hl
        ret

glyph:  sub 32
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,FONT_GLYPHS
        add hl,de
        ex de,hl
        ret

        INCLUDE "font.inc"
        ASSERT $ < $0D00

; ---- double size text: HL = text, at ROW, COL (character cells), attribute ATTR
bigs:   ld a,(hl)
        inc hl
        or a
        ret z
        push hl
        call glyph
        ld a,(ROW)
        add a,a
        add a,a
        add a,a
        ld c,a                  ; the pixel line
        ld b,8
.r:     push bc
        ld a,(de)
        inc de
        push de
        ld b,8                  ; double each bit into HL
.b:     rlca
        push af
        adc hl,hl
        pop af
        adc hl,hl
        djnz .b
        ex de,hl                ; D left, E right
        ld a,c
        call bigline
        inc c
        ld a,c
        call bigline
        pop de
        pop bc
        inc c
        inc c
        djnz .r
        ld a,(ROW)
        call .attr
        ld a,(ROW)
        inc a
        call .attr
        ld hl,COL
        inc (hl)
        inc (hl)
        pop hl
        jr bigs
.attr:  ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(COL)
        ld e,a
        ld d,$58
        add hl,de
        ld a,(ATTR)
        ld (hl),a
        inc hl
        ld (hl),a
        ret
; A = pixel line, DE = the two bytes
bigline:push bc
        ld c,a
        and $C0
        rrca
        rrca
        rrca
        ld b,a
        ld a,c
        and 7
        or b
        or $40
        ld h,a
        ld a,c
        and $38
        add a,a
        add a,a
        ld l,a
        ld a,(COL)
        or l
        ld l,a
        ld (hl),d
        inc l
        ld (hl),e
        pop bc
        ret

; HL = a number, printed with at least B digits
pnum16: ld (NUM),hl
        ld hl,0
        ld (NUM+2),hl
; NUM = 32 bits
pnum:   ld ix,DIGITS
        ld c,0                  ; digits made
.d:     call div10
        add a,'0'
        ld (ix+0),a
        inc ix
        inc c
        ld a,c
        cp b
        jr c,.d
        ld hl,(NUM)
        ld de,(NUM+2)
        ld a,h
        or l
        or d
        or e
        jr nz,.d
.p:     dec ix
        ld a,(ix+0)
        call putc
        dec c
        jr nz,.p
        ret
; NUM = NUM / 10, A = the rest
div10:  push bc
        ld b,32
        xor a
.l:     ld hl,NUM
        sla (hl)
        inc hl
        rl (hl)
        inc hl
        rl (hl)
        inc hl
        rl (hl)
        rla
        cp 10
        jr c,.n
        sub 10
        ld hl,NUM
        inc (hl)
.n:     djnz .l
        pop bc
        ret

; HL -> 4 bytes of lines; prints milliseconds with one decimal. A line is 63.5 us: tenths = lines * 163 / 256.
pms:    ld a,(TIMEROK)
        or a
        jr nz,.ok
        ld a,'?'
        call putc
        jr .ms
.ok:    ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)               ; DEBC = lines
        ld hl,0
        ld (NUM),hl
        ld (NUM+2),hl
        ld a,163
.mul:   srl a
        jr nc,.skip
        push af
        ld hl,(NUM)
        add hl,bc
        ld (NUM),hl
        ld hl,(NUM+2)
        adc hl,de
        ld (NUM+2),hl
        pop af
.skip:  sla c
        rl b
        rl e
        rl d
        or a
        jr nz,.mul
        ld hl,(NUM+1)           ; / 256
        ld (NUM),hl
        ld a,(NUM+3)
        ld (NUM+2),a
        xor a
        ld (NUM+3),a
        call div10
        push af
        ld b,1
        call pnum
        ld a,'.'
        call putc
        pop af
        add a,'0'
        call putc
.ms:    ld a,'m'
        call putc
        ld a,'s'
        jp putc

; ---- registers and time
setreg: ld a,b
        out (SELECT),a
        ld a,c
        out (DATA),a
        ret
getreg: out (SELECT),a
        in a,(DATA)
        ret

; HL = the line now (0-261), A = the frame
now:    ld a,$66
        call getreg
        ld l,a
        ld a,$67
        call getreg
        and 1
        ld h,a
        ld a,$65
        jp getreg

tstart: call now
        ld (LASTL),hl
        ld (LASTF),a
        ld hl,0
        ld (LN),hl
        xor a
        ld (LN+2),a
        ld hl,0
        ld (LOOPS),hl
        ld a,16                 ; with a dead timer: 16 x 65536 turns
        ld (LOOPS+2),a
        ret

; adds the lines since the last call (call at least once a frame). Carry: the limit has passed.
tstep:  push bc
        push de
        push hl
        call now
        ld c,a                  ; frame
        ld de,(LASTL)
        ld (LASTL),hl
        or a
        sbc hl,de
        jr nc,.pos
        ld de,262
        add hl,de
.pos:   ld a,(LASTF)
        ld b,a
        ld a,c
        ld (LASTF),a
        sub b
        cp 2
        jr c,.add
        dec a                   ; whole frames gone by between two looks
        ld b,a
        ld de,262
.fr:    add hl,de
        djnz .fr
.add:   ld de,(LN)
        add hl,de
        ld (LN),hl
        jr nc,.nc
        ld hl,LN+2
        inc (hl)
.nc:    ld a,(LN+2)
        cp LIMITH
        ccf
        jr c,.out
        ld hl,LOOPS
        ld a,(hl)
        sub 1
        ld (hl),a
        inc hl
        ld a,(hl)
        sbc a,0
        ld (hl),a
        inc hl
        ld a,(hl)
        sbc a,0
        ld (hl),a               ; carry: the backstop has run out
.out:   pop hl
        pop de
        pop bc
        ret

; waits for the chip, adding the time. Carry: it stayed busy.
waitmore:
        ld a,CMD
        call getreg
        and $80
        ret z
        call tstep
        jr nc,waitmore
        ret
waitidle:
        call tstart
        jr waitmore

; B = frames to wait (with a backstop)
pause:  ld a,$65
        call getreg
        ld c,a
.new:   ld hl,0
        ld e,4
.w:     ld a,$65
        call getreg
        cp c
        jr nz,.tick
        dec hl
        ld a,h
        or l
        jr nz,.w
        dec e
        jr nz,.w
        ret
.tick:  ld c,a
        djnz .new
        ret

; Z: no key is down
anykey: xor a
        in a,($FE)
        and $1F
        cp $1F
        ret

timercheck:
        xor a
        ld (TIMEROK),a
        ld b,1
        call pause
        call tstart
        ld c,8                  ; eight frames
        ld a,(LASTF)
        ld b,a
.w:     call tstep
        ret c
        ld a,(LASTF)
        cp b
        jr z,.w
        ld b,a
        dec c
        jr nz,.w
        ld hl,(LN)
        ld (TLINES),hl
        ld de,1800              ; 2096 expected
        or a
        sbc hl,de
        ret c
        ld de,700
        sbc hl,de
        ret nc
        ld a,1
        ld (TIMEROK),a
        ret

; ---- the chip
; A = command, parameters in PB. Carry: the chip stayed busy (before it).
command:push af
        call waitidle
        jr c,.stuck
        call send
        pop af
        push af
        ld c,a
        ld b,CMD
        call setreg
        pop af
        or a
        ret
.stuck: pop af
        scf
        ret
send:   REG $50,0
        ld a,$51
        out (SELECT),a
        ld hl,PB
        ld bc,16*256+DATA
        otir
        ret
clearpb:ld hl,PB
        ld de,PB+1
        ld bc,15
        ld (hl),0
        ldir
        ret

; IX -> column, row, width, height, ink; A = window
setwin: push af
        ld c,a
        ld b,WSEL
        call setreg
        REG $54,0
        ld a,$55
        out (SELECT),a
        ld a,(ix+0)
        out (DATA),a
        ld a,(ix+1)
        out (DATA),a
        ld a,(ix+2)
        out (DATA),a
        ld a,(ix+3)
        out (DATA),a
        xor a
        out (DATA),a
        out (DATA),a
        ld a,(ix+4)
        out (DATA),a
        ld a,7
        out (DATA),a
        xor a
        out (DATA),a
        pop af
        ret

walls:  ld ix,wins
        ld a,2
.w:     call setwin
        ld de,5
        add ix,de
        inc a
        cp 6
        jr c,.w
        ld ix,win0
        xor a
        jp setwin               ; window 0 stays selected: it gives the fill's ink
wins:   db 0,0,64,6,0           ; above, below, left, right of the view
        db 0,42,64,6,0
        db 0,6,4,36,0
        db 60,6,4,36,0
win0:   db 0,0,64,48,4
win0b:  db 0,0,64,48,2
win2:   db 4,6,56,36,2

; ---- video memory by the processor
; A = video bank, shown at WIN
bank:   ld c,a
        ld b,WBASE
        call setreg
        REG SLOT5,$E0
        ret
unbank: REG SLOT5,$FF
        REG WBASE,0
        ret

; HL = generator, B = first bank, C = banks. Line n of the run is made by the generator with YY = n.
setrun: ld (GEN),hl
        ld a,b
        ld (BK),a
        ld a,c
        ld (NB),a
        ld hl,0
        ld (YY),hl
        ret
callgen:ld hl,(GEN)
        jp (hl)
; DE = this line's place in the window, the bank mapped
lineat: ld a,(YY)
        and 31
        jr nz,.in
        ld a,(BK)
        call bank
        ld hl,BK
        inc (hl)
.in:    ld a,(YY)
        and 31
        or WIN/256
        ld d,a
        ld e,0
        ret
; Z: that was the last line
nextline:
        ld hl,(YY)
        inc hl
        ld (YY),hl
        ld a,l
        and 31
        ret nz
        ld hl,NB
        dec (hl)
        ret

vwrite: call setrun
.l:     call callgen
        call lineat
        ld hl,LINEBUF
        ld bc,256
        ldir
        call nextline
        jr nz,.l
        jp unbank

; adds to BAD the bytes that differ; SKIPV = 1 leaves the view out
vcheck: call setrun
.l:     call callgen
        call lineat
        ld hl,LINEBUF
        ld b,0
.c:     ld a,(de)
        cp (hl)
        call nz,differ
        inc e
        inc l
        djnz .c
        call nextline
        jr nz,.l
        jp unbank
differ: ld a,(SKIPV)
        or a
        jr z,.count
        ld a,e
        cp VX
        jr c,.count
        cp VX+VW
        jr nc,.count
        push hl
        push bc
        push de
        call inview
        pop de
        pop bc
        pop hl
        ret c
.count: push hl
        ld hl,(BAD)
        ld a,h
        or l
        jr nz,.later
        ld a,(BK)
        dec a
        ld (BADAT),a
        ld a,e
        ld (BADAT+1),a
        ld a,d
        sub WIN/256
        ld (BADAT+2),a
.later: inc hl
        ld a,h
        or l
        jr z,.full
        ld (BAD),hl
.full:  pop hl
        ret

; carry: line YY is in the view; then HL = its line in the view
inview: ld hl,(YY)
        ld de,VY
        or a
        sbc hl,de
        jr c,.no
        push hl
        ld de,VH
        or a
        sbc hl,de
        pop hl
        ret
.no:    or a
        ret

; ---- generators: LINEBUF for line YY
; A = seed: A = the line's first byte
base:   ld c,a
        ld a,(YY)
        ld b,a
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a
        sub b                   ; x 31
        add a,c
        ld c,a
        ld a,(YY+1)
        or a
        ld a,c
        ret z
        add a,59
        ret
genpat: ld a,(SEED)
        call base
        ld hl,LINEBUF
        ld b,0
.l:     ld (hl),a
        add a,3
        inc l
        djnz .l
        ret
; outside the view SEED's pattern, inside SEEDO's
genrest:call genpat
        call inview
        ret nc
        ld a,(SEEDO)
        call base
        add a,VX*3
        ld hl,LINEBUF+VX
        ld b,VW
.l:     ld (hl),a
        add a,3
        inc l
        djnz .l
        ret
; the view blank: white, or (MAZEF = 1) filled green
genblank:
        ld a,SEEDB
        ld (SEED),a
        call genpat
        call inview
        ret nc
        call fillbyte
        ld hl,LINEBUF+VX
        ld b,VW
.l:     ld (hl),a
        inc l
        djnz .l
        ret
fillbyte:
        ld a,(MAZEF)
        or a
        ld a,$FF
        ret z
        ld a,$44
        ret
; the snake: walls 2 dots wide every 16, open at the bottom and top in turn; a bar shuts off the top of the last lane
genmaze:ld a,SEEDB
        ld (SEED),a
        call genpat
        call inview
        ret nc
        ld e,0                  ; flags: 1 bottom gap, 2 top gap, 4 the bar, 8 above the bar
        push hl
        ld bc,272
        or a
        sbc hl,bc
        pop hl
        jr c,.a
        set 0,e
.a:     ld a,h
        or a
        jr nz,.d
        ld a,l
        cp 16
        jr nc,.b
        set 1,e
.b:     cp 100
        jr nc,.c
        set 3,e
.c:     cp 100
        jr z,.bar
        cp 101
        jr nz,.d
.bar:   set 2,e
.d:     call fillbyte
        ld d,a
        ld hl,LINEBUF+VX
        ld b,0                  ; byte of the view
.l:     ld a,b
        cp 216
        jr c,.lanes
        bit 2,e
        jr nz,.wall
        bit 3,e
        jr z,.open
        ld a,$FF                ; shut off: never filled
        jr .put
.lanes: and 7
        cp 7
        jr nz,.open
        ld a,b
        and 8
        jr nz,.odd
        bit 0,e
        jr nz,.open
        jr .wall
.odd:   bit 1,e
        jr nz,.open
.wall:  xor a
        jr .put
.open:  ld a,d
.put:   ld (hl),a
        inc l
        inc b
        ld a,b
        cp VW
        jr c,.l
        ret

; ---- results
; A = test. BAD and HL = the reason make a FAIL, if not already failed.
setbad: ld a,(TEST)
        ld e,a
        ld d,0
        push hl
        ld hl,RES
        add hl,de
        ld a,(hl)
        cp FAIL
        jr z,.no
        ld (hl),FAIL
        ld hl,WHY
        add hl,de
        add hl,de
        pop bc
        ld (hl),c
        inc hl
        ld (hl),b
        ld hl,BADS
        add hl,de
        add hl,de
        ld bc,(BAD)
        ld (hl),c
        inc hl
        ld (hl),b
        ret
.no:    pop hl
        ret
; a check has been made: HL = the reason if bytes differ
judge:  ld de,(BAD)
        ld a,d
        or e
        ret z
        call setbad
        ld hl,0
        ld (BAD),hl
        ret
passif: ld a,(TEST)             ; nothing failed it: A = PASS or SLOW
        ld e,a
        ld d,0
        ld hl,RES
        add hl,de
        ld a,(hl)
        or a
        ret nz
        ld (hl),b
        ret
; A = the step, told to the lab test
stage:  ld b,a
        ld a,(TEST)
        add a,a
        add a,a
        add a,a
        add a,a
        or b
        ld (STAGE),a
        ret
savetime:                       ; DE = where in TIMES
        ld hl,LN
        ld bc,3
        ldir
        xor a
        ld (de),a
        ret

; ---- the DMA
; descriptor in DD. Carry: refused or never done (HL = why). The time is added to LN.
dmago:  REG DMAIX,0
        ld a,DMAD
        out (SELECT),a
        ld hl,DD
        ld bc,12*256+DATA
        otir
        ld hl,2000              ; goes
        ld (GOES),hl
.go:    REG DMAST,1
        in a,(DATA)             ; the status: $F1 is still selected
        bit 1,a
        jr nz,.err
        rra
        jr nc,.done
        call tstep
        jr c,.late
        ld hl,(GOES)
        dec hl
        ld (GOES),hl
        ld a,h
        or l
        jr nz,.go
.late:  REG DMAST,0
        ld hl,why_dmat
        scf
        ret
.done:  call tstep
        or a
        ret
.err:   ld hl,why_dmae
        scf
        ret

; A = source bank, B = target bank: 96K video to video
dma96:  ld h,0
        ld l,a
        call bankaddr
        ld (DD+1),hl
        ld (DD+3),a
        ld l,b
        ld h,0
        call bankaddr
        ld (DD+5),hl
        ld (DD+7),a
        ld a,2                  ; video
        ld (DD),a
        ld (DD+4),a
        ld hl,$8000             ; 98304
        ld (DD+8),hl
        ld a,1
        ld (DD+10),a
        xor a
        ld (DD+11),a
        jp dmago
; L = bank: AHL = its address
bankaddr:
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; bank x 32 = address / 256
        ld a,h
        ld h,l
        ld l,0
        ret

; ---- the tests
announce:                       ; A = test
        ld (TEST),a
        REG MODE,0
        call cls
        ld a,(TEST)
        out ($FE),a             ; the border says which test, if it stops here
        AT 2,0,$38,"PAINT PROBE"
        AT 4,0,$38,"Running test "
        ld a,(TEST)
        add a,'0'
        call putc
        ld hl,of5
        call puts
        AT 8,0,$38,"If it freezes, say the border:"
        AT 10,2,$38,"blue 1  red 2  magenta 3"
        AT 11,2,$38,"green 4  cyan 5"
        ret
of5:    db " of 5",0
; mode 5, windows as new. Carry (and FAIL) if the chip is stuck.
mode5:  REG MODE,5
        REG $46,0
        REG $47,0
        REG $45,0
        REG WSEL,0
        ld hl,0
        ld (BAD),hl
        xor a
        ld (SKIPV),a
        call waitidle
        ret nc
        ld hl,why_busy
        call setbad
        scf
        ret

test1:  ld a,1
        call announce
        ld b,70
        call pause
        ld a,$F0
        call getreg
        cp 1
        jr z,.fit
        ld hl,why_nodma
        jp setbad
.fit:   call mode5
        ret c
        ld a,SEEDA
        ld (SEED),a
        ld hl,genpat
        ld bc,0*256+12
        call vwrite
        ld a,SEEDB
        ld (SEED),a
        ld hl,genpat
        ld bc,24*256+12
        call vwrite
        call tstart
        ld a,0
        ld b,12
        call dma96
        jp c,setbad
        ld de,TIMES
        call savetime
        call tstart
        ld a,12
        ld b,36
        call dma96
        jp c,setbad
        ld a,SEEDC              ; clear the screen, by the processor
        ld (SEED),a
        ld hl,genpat
        ld bc,0*256+12
        call vwrite
        call tstart
        ld a,36
        ld b,0
        call dma96
        jp c,setbad
        ld a,1
        call stage
        ld a,SEEDA
        ld (SEED),a
        ld hl,genpat
        ld bc,12*256+12
        call vcheck
        ld hl,why_copy1
        call judge
        ld hl,genpat
        ld bc,36*256+12
        call vcheck
        ld hl,why_copy2
        call judge
        ld hl,genpat
        ld bc,0*256+12
        call vcheck
        ld hl,why_back
        call judge
        ld a,SEEDB
        ld (SEED),a
        ld hl,genpat
        ld bc,24*256+12
        call vcheck
        ld hl,why_pic1
        call judge
        ld b,PASS
        jp passif

test2:  ld a,2
        call announce
        ld b,70
        call pause
        ld a,$F0
        call getreg
        cp 1
        jr z,.fit
        ld hl,why_nodma
        jp setbad
.fit:   call mode5
        ret c
        ld a,SEEDA
        ld (SEED),a
        ld hl,genpat
        ld bc,12*256+12
        call vwrite
        ld a,SEEDB
        ld (SEED),a
        ld hl,genpat
        ld bc,0*256+12
        call vwrite
        call tstart
        ld a,20
        ld (ITER),a
.again: ld a,2
        ld (DD),a
        ld (DD+4),a
        ld hl,$B000+VX          ; from bank 12, line VY: $01B010
        ld (DD+1),hl
        ld a,1
        ld (DD+3),a
        ld hl,VY*256+VX         ; to the screen, line VY: $003010
        ld (DD+5),hl
        xor a
        ld (DD+7),a
        ld (DD+10),a
        ld (DD+11),a
        ld hl,VW                ; 224 bytes
        ld (DD+8),hl
        ld hl,VH
.line:  push hl
        call dmago
        jr c,.bad
        ld hl,(DD+2)            ; next line: address + 256
        inc hl
        ld (DD+2),hl
        ld hl,(DD+6)
        inc hl
        ld (DD+6),hl
        pop hl
        dec hl
        ld a,h
        or l
        jr nz,.line
        ld a,(ITER)
        dec a
        ld (ITER),a
        jr nz,.again
        call by20
        ld a,1
        call stage
        ld a,SEEDB
        ld (SEED),a
        ld a,SEEDA
        ld (SEEDO),a
        ld hl,genrest
        ld bc,0*256+12
        call vcheck
        ld hl,why_area
        call judge
        ld a,SEEDA
        ld (SEED),a
        ld hl,genpat
        ld bc,12*256+12
        call vcheck
        ld hl,why_src
        call judge
        ld hl,(TIMES+4)         ; over 30 ms (472 lines): slow
        ld de,473
        or a
        sbc hl,de
        ld b,PASS
        jr c,.p
        ld a,(TIMEROK)
        or a
        jr z,.p
        ld b,SLOW
.p:     jp passif
.bad:   pop de
        jp setbad
by20:   ld hl,(LN)              ; TIMES+4 = LN / 20
        ld (NUM),hl
        ld a,(LN+2)
        ld l,a
        ld h,0
        ld (NUM+2),hl
        call div10
        ld hl,NUM+3             ; then / 2
        srl (hl)
        dec hl
        rr (hl)
        dec hl
        rr (hl)
        dec hl
        rr (hl)
        ld hl,(NUM)
        ld (TIMES+4),hl
        ld hl,(NUM+2)
        ld (TIMES+6),hl
        ret

; starts the fill from the view's top left. Carry: chip stuck.
startfill:
        call clearpb
        ld a,34
        ld (PB),a
        ld a,50
        ld (PB+2),a
        ld a,32                 ; rule B, no colour rule, ink
        ld (PB+15),a
        ld a,12
        call command
        ret
; a whole fill, timed. Carry (FAIL set): refused, stuck, or not "finished".
fill:   call startfill
        jr c,.stuck
        call tstart
        ld a,CMD
        call getreg
        bit 0,a
        jr nz,.ref
        call waitmore
        jr c,.late
        call answer
        cp 1
        ret z
        ld hl,why_answer
        jr .f
.ref:   ld hl,why_ref
        jr .f
.stuck: ld hl,why_busy
        jr .f
.late:  REG CMD,0
        ld hl,why_late
.f:     call setbad
        scf
        ret
answer: REG $56,0
        ld a,$57
        jp getreg

test3:  ld a,3
        call announce
        ld b,70
        call pause
        call mode5
        ret c
        ld a,SEEDG
        ld (SEED),a
        ld hl,genpat
        ld bc,12*256+36
        call vwrite
        xor a
        ld (MAZEF),a
        ld hl,genblank
        ld bc,0*256+12
        call vwrite
        call walls
        call fill
        jr c,.maze
        ld de,TIMES+8
        call savetime
        ld a,1
        call stage
        ld a,1
        ld (MAZEF),a
        ld hl,genblank
        ld bc,0*256+12
        call vcheck
        ld hl,why_blank
        call judge
        call guard
.maze:  call mode5
        ret c
        call walls
        xor a
        ld (MAZEF),a
        ld hl,genmaze
        ld bc,0*256+12
        call vwrite
        call fill
        ret c
        ld de,TIMES+12
        call savetime
        ld a,2
        call stage
        ld a,1
        ld (MAZEF),a
        ld hl,genmaze
        ld bc,0*256+12
        call vcheck
        ld hl,why_maze
        call judge
        call guard
        ld b,PASS
        jp passif
guard:  ld a,SEEDG
        ld (SEED),a
        ld hl,genpat
        ld bc,12*256+36
        call vcheck
        ld hl,why_banks
        jp judge

test4:  ld a,4
        call announce
        AT 14,0,$70," PRESS ANY KEY when you see the "
        AT 15,0,$70," stripes being filled.          "
        AT 17,0,$38,"No key: it goes on by itself."
        ld b,200
        call pause
        call mode5
        ret c
        ld a,SEEDG
        ld (SEED),a
        ld hl,genpat
        ld bc,12*256+36
        call vwrite
        call walls
        xor a
        ld (ITER),a
        ld hl,0
        ld (TOTAL),hl
        ld (TOTAL+2),a
.run:   xor a
        ld (MAZEF),a
        ld hl,genmaze
        ld bc,0*256+12
        call vwrite
        call startfill
        jp c,.stuck
        call tstart
.poll:  ld a,CMD
        call getreg
        bit 7,a
        jr z,.ended
        call anykey
        jr nz,.key
        call tstep
        jp c,.late
        ld a,(T4HOW)
        cp 2
        jr nz,.poll
        ld hl,(TIMES+12)        ; the timer: a quarter of the snake's time
        ld a,(TIMES+14)
        srl a
        rr h
        rr l
        srl a
        rr h
        rr l
        ld e,a
        ld a,(LN+2)
        cp e
        jr c,.poll
        jr nz,.stop
        ld de,(LN)
        or a
        sbc hl,de
        jr nc,.poll
        jr .stop
.key:   ld a,1
        ld (T4HOW),a
.stop:  REG CMD,0
        call tstart
        call waitmore
        jp c,.late
        call answer
        cp 2
        jr z,.stopped
        ld a,(T4HOW)            ; it ended before the stop
        cp 2
        jr z,.first
        xor a
        ld (T4HOW),a
        jr .more
.ended: ld a,(T4HOW)
        cp 2
        jr z,.first
.more:  ld hl,(TOTAL)           ; keep going for about 10 s of filling, at most 30 fills
        ld de,(LN)
        add hl,de
        ld (TOTAL),hl
        ld a,(LN+2)
        ld e,a
        ld a,(TOTAL+2)
        adc a,e
        ld (TOTAL+2),a
        cp 2
        jr nc,.timer
        ld hl,ITER
        inc (hl)
        ld a,(hl)
        cp 30
        jp c,.run
.timer: ld a,2
        ld (T4HOW),a
        jp .run
.stuck: ld hl,why_busy
        jp setbad
.late:  REG CMD,0
        ld hl,why_late
        jp setbad
.first: ld hl,why_first
        jp setbad
.stopped:
        ld a,1
        call stage
        call cellcheck
        ld hl,why_cells
        call judge
        call guard
        ld ix,win0b             ; the machine goes on: a box in another colour, then read it
        xor a
        call setwin
        call clearpb
        ld a,96
        ld (PB),a
        ld a,200
        ld (PB+2),a
        ld a,8
        ld (PB+4),a
        ld (PB+6),a
        ld a,4
        call command
        jr c,.stuck
        call waitidle
        jr c,.stuck
        ld a,6                  ; line 200 is in bank 6, line 8 of it
        call bank
        ld a,(WIN+8*256+48)
        push af
        call unbank
        pop af
        cp $22
        jr z,.p
        ld hl,why_after
        call setbad
.p:     ld b,PASS
        jp passif

; every cell of the screen wholly as before the fill, or wholly as after it
cellcheck:
        ld hl,0
        ld (CELLS),hl
        ld hl,genmaze
        ld bc,0*256+12
        call setrun
.row:   ld hl,CFLAG
        ld de,CFLAG+1
        ld bc,63
        ld (hl),0
        ldir
        ld a,8
        ld (FLAGS),a
.l:     xor a
        ld (MAZEF),a
        call genmaze
        ld hl,LINEBUF
        ld de,LINE2
        ld bc,256
        ldir
        ld a,1
        ld (MAZEF),a
        call genmaze
        call lineat             ; DE = the screen's line
        ld ix,CFLAG
        ld b,64
.cell:  ld c,4
.byte:  ld h,LINE2/256
        ld l,e
        ld a,(de)
        cp (hl)
        jr z,.old
        set 0,(ix+0)
.old:   ld h,LINEBUF/256
        cp (hl)
        jr z,.new
        set 1,(ix+0)
.new:   inc e
        dec c
        jr nz,.byte
        inc ix
        djnz .cell
        call nextline
        ld hl,FLAGS
        dec (hl)
        jr nz,.l
        ld hl,CFLAG
        ld b,64
.f:     ld a,(hl)
        inc hl
        cp 3
        jr nz,.ok
        push hl
        ld hl,(BAD)
        inc hl
        ld (BAD),hl
        pop hl
.ok:    cp 1                    ; not as before, but as after: painted
        jr nz,.n
        push hl
        ld hl,(CELLS)
        inc hl
        ld (CELLS),hl
        pop hl
.n:     djnz .f
        ld a,(NB)
        or a
        jp nz,.row
        jp unbank

test5:  ld a,5
        call announce
        ld b,70
        call pause
        call mode5
        ret c
        ld a,SEEDG
        ld (SEED),a
        ld hl,genpat
        ld bc,12*256+36
        call vwrite
        xor a
        ld (MAZEF),a
        ld hl,genblank
        ld bc,0*256+12
        call vwrite
        ld ix,win2
        ld a,2
        call setwin             ; window 2 stays selected
        ld hl,draws
.next:  ld a,(hl)
        inc hl
        or a
        jr z,.drawn
        push af
        push hl
        call clearpb
        pop hl
        ld de,PB
        ld bc,12
        ldir
        pop af
        push hl
        call command
        jr c,.stuck
        ld a,CMD
        call getreg
        bit 0,a
        jr nz,.ref
        pop hl
        jr .next
.ref:   pop hl
        ld hl,why_ref
        call setbad
        jr .drawn
.stuck: pop hl
        ld hl,why_busy
        jp setbad
.drawn: call waitidle
        ld hl,why_busy
        jp c,setbad
        REG WSEL,0
        ld a,1
        call stage
        ld a,1
        ld (SKIPV),a
        ld a,SEEDB
        ld (SEED),a
        ld hl,genpat
        ld bc,0*256+12
        call vcheck
        ld hl,why_out
        call judge
        xor a
        ld (SKIPV),a
        call guard
        ld a,1                  ; the line 100,10 to 200,10: screen line 58, bank 1 line 26
        call bank
        ld a,(WIN+26*256+66)    ; dots 132 (the first: left out) and 133
        cp $F2
        jr nz,.dot
        ld a,(WIN+26*256+116)   ; dots 232 (the last: drawn) and 233
        cp $2F
        jr z,.dots
.dot:   ld hl,why_dot
        call setbad
.dots:  call unbank
        call viewsum
        ld (SUM),hl
        ld de,LABSUM
        or a
        sbc hl,de
        ld b,PASS
        jr z,.p
        ld b,SLOW
.p:     jp passif
; command, then parameters 0-11: x, y, width (radius), height, to-x, to-y
        MACRO DRAW c, x, y, w, h, tx, ty
        db c
        dw x, y, w, h, tx, ty
        ENDM
draws:  DRAW 7, -50,-20, 0,0, 500,300
        DRAW 7, 500,-20, 0,0, -50,300
        DRAW 7, 224,-90, 0,0, 224,400
        DRAW 7, -100,200, 0,0, 600,200
        DRAW 7, 100,10, 0,0, 200,10
        DRAW 7, -200,-5, 0,0, 700,-5
        DRAW 8, -1,-1, 0,0, 0,0
        DRAW 8, 448,0, 0,0, 0,0
        DRAW 8, 0,288, 0,0, 0,0
        DRAW 8, 0,0, 0,0, 0,0
        DRAW 8, 447,287, 0,0, 0,0
        DRAW 14, 0,0, 40,0, 0,0
        DRAW 14, 447,0, 40,0, 0,0
        DRAW 14, 0,287, 40,0, 0,0
        DRAW 14, 447,287, 40,0, 0,0
        DRAW 14, 224,144, 200,0, 0,0
        DRAW 14, 500,144, 80,0, 0,0
        DRAW 4, -10,-10, 30,30, 0,0
        DRAW 4, 430,270, 40,40, 0,0
        DRAW 4, -20,130, 26,20, 0,0
        DRAW 4, 200,280, 30,30, 0,0
        DRAW 4, 460,20, 20,20, 0,0
        db 0

; HL = the view's bytes, rotated and added
viewsum:ld hl,0
        ld (SUM),hl
        ld (YY),hl
.l:     call inview
        jr nc,.skip
        ld a,(YY)
        and 31
        or WIN/256
        ld d,a
        ld a,(YY)
        and 31
        jr z,.map
        ld a,(YY)
        cp VY
        jr nz,.go
        ld a,(YY+1)
        or a
        jr nz,.go
.map:   push de
        ld hl,(YY)
        add hl,hl
        add hl,hl
        add hl,hl               ; H = line / 32
        ld a,h
        call bank
        pop de
.go:    ld e,VX
        ld hl,(SUM)
        ld b,VW
.b:     add hl,hl
        ld a,l
        adc a,0
        ld l,a
        ld a,(de)
        add a,l
        ld l,a
        jr nc,.nc
        inc h
.nc:    inc e
        djnz .b
        ld (SUM),hl
.skip:  ld hl,(YY)
        inc hl
        ld (YY),hl
        ld de,VY+VH
        or a
        sbc hl,de
        jr c,.l
        call unbank
        ld hl,(SUM)
        ret

; ---- the run and the report
main:   xor a
        ld (STAGE),a
        ld (T4HOW),a
        ld hl,RES
        ld de,RES+1
        ld bc,TIMEROK-RES-1
        ld (hl),0
        ldir
        call timercheck
        call test1
        call test2
        call test3
        call test4
        call test5
        REG MODE,0
        call report
        ld a,$FF
        ld (STAGE),a
.r:     ld a,$FB                ; R: again
        in a,($FE)
        bit 3,a
        jr nz,.r
        jp main

; A = test: its title and verdict on row ROW
verdict:ld e,a
        ld d,0
        ld a,24
        ld (COL),a
        ld hl,RES
        add hl,de
        ld a,(hl)
        ld hl,v_pass
        ld c,$60                ; black on bright green
        cp PASS
        jr z,.go
        ld hl,v_slow
        ld c,$70                ; black on bright yellow
        cp SLOW
        jr z,.go
        ld hl,v_fail
        ld c,$57                ; white on bright red
.go:    ld a,c
        ld (ATTR),a
        call puts
        ld a,$38
        ld (ATTR),a
        ret
v_pass: db "  PASS  ",0
v_slow: db "  LOOK  ",0
v_fail: db "  FAIL  ",0

; A = test: if it failed, its reason on row ROW+1... returns NZ if it did
reason: ld e,a
        ld d,0
        ld hl,RES
        add hl,de
        ld a,(hl)
        cp FAIL
        jr nz,.no
        push de
        ld hl,WHY
        add hl,de
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,2
        ld (COL),a
        call puts
        pop de
        ld hl,BADS
        add hl,de
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        or h
        jr z,.done
        push hl
        ld a,' '
        call putc
        pop hl
        ld b,1
        call pnum16
.done:  or 1
        ret
.no:    xor a
        ret

nextrow:ld hl,ROW
        inc (hl)
        ld a,2
        ld (COL),a
        ret

report: call cls
        AT 0,0,$47," PAINT PROBE   report all of it "
        AT 2,0,$38,"1 DMA 96K COPY"
        ld a,1
        call verdict
        call nextrow
        ld a,1
        call reason
        jr nz,.t2
        AT 3,2,$38,"one copy "
        ld hl,TIMES
        call pms
.t2:    AT 5,0,$38,"2 RESTORE BY LINES"
        ld a,2
        call verdict
        call nextrow
        ld a,2
        call reason
        jr nz,.t3
        AT 6,2,$38,"448x288 once "
        ld hl,TIMES+4
        call pms
        AT 7,2,$38,"target under 30ms"
.t3:    AT 9,0,$38,"3 FILL IN MODE 5"
        ld a,3
        call verdict
        call nextrow
        ld a,3
        call reason
        jr nz,.t4
        AT 10,2,$38,"blank "
        ld hl,TIMES+8
        call pms
        AT 11,2,$38,"snake "
        ld hl,TIMES+12
        call pms
.t4:    AT 13,0,$38,"4 STOPPING A FILL"
        ld a,4
        call verdict
        call nextrow
        ld a,4
        call reason
        jr nz,.t5
        ld a,(T4HOW)
        dec a
        jr nz,.timer
        AT 14,2,$38,"by a key: "
        jr .cells
.timer: AT 14,2,$38,"by timer: "
.cells: ld hl,(CELLS)
        ld b,1
        call pnum16
        ld hl,t_cells
        call puts
.t5:    AT 16,0,$38,"5 CLIPPED DRAWING"
        ld a,5
        call verdict
        call nextrow
        ld a,5
        call reason
        jr nz,.foot
        ld a,(RES+5)
        cp SLOW
        jr z,.diff
        AT 17,2,$38,"dots as the lab draws them"
        jr .foot
.diff:  AT 17,2,$38,"inside differs from lab "
        ld hl,(SUM)
        ld b,1
        call pnum16
.foot:  AT 19,0,$38,"chip "
        ld a,$40
        call getreg
        ld l,a
        ld h,0
        ld b,1
        call pnum16
        ld hl,t_timer
        call puts
        ld a,(TIMEROK)
        or a
        ld hl,t_ok
        jr nz,.tm
        ld hl,t_bad
.tm:    call puts
        ld hl,(TLINES)
        ld b,1
        call pnum16
        ; the verdict, large
        ld hl,RES+1
        ld bc,5*256+0           ; C: failures
        ld e,0                  ; to look at
.n:     ld a,(hl)
        inc hl
        cp PASS
        jr z,.k
        cp SLOW
        jr nz,.f
        inc e
        jr .k
.f:     inc c
.k:     djnz .n
        ld a,20
        ld (ROW),a
        ld a,2
        ld (COL),a
        ld a,c
        or a
        jr z,.nofail
        ld a,$57
        ld (ATTR),a
        ld a,2
        out ($FE),a
        ld a,c
        add a,'0'
        ld (DIGITS),a
        xor a
        ld (DIGITS+1),a
        push bc
        ld hl,DIGITS
        call bigs
        ld hl,b_failed
        call bigs
        pop bc
        jr .end
.nofail:ld a,e
        or a
        ld hl,b_all
        ld a,$60
        ld d,4
        jr z,.big
        ld hl,b_look
        ld a,$70
        ld d,6
.big:   ld (ATTR),a
        ld a,d
        out ($FE),a
        call bigs
.end:   AT 23,0,$38,"R = run again"
        ret
b_all:  db "  ALL PASS  ",0
b_look: db "PASS, BUT LOOK",0
b_failed:db " FAILED",0
t_cells:db " cells done",0
t_timer:db "  timer ",0
t_ok:   db "ok ",0
t_bad:  db "BAD ",0

; reasons: up to 24 characters, so that a count fits after them
why_nodma:  db "no DMA fitted",0
why_busy:   db "TIMEOUT: chip busy",0
why_dmat:   db "TIMEOUT: DMA not done",0
why_dmae:   db "DMA refused the copy",0
why_copy1:  db "wrong in banks 12-23",0
why_copy2:  db "wrong in banks 36-47",0
why_back:   db "wrong on screen",0
why_pic1:   db "picture 1 changed",0
why_area:   db "screen wrong",0
why_src:    db "source changed",0
why_late:   db "TIMEOUT: fill runs on",0
why_ref:    db "command refused",0
why_answer: db "fill: not 'finished'",0
why_blank:  db "blank fill wrong",0
why_maze:   db "snake fill wrong",0
why_banks:  db "banks 12-47 changed",0
why_first:  db "fill ended before stop",0
why_cells:  db "cells half painted",0
why_after:  db "no drawing after stop",0
why_out:    db "drew outside window",0
why_dot:    db "line's end dots wrong",0

        ASSERT $ <= $2000
        ds $4000-$,0
        SAVEBIN "build/probe/HOME.ROM",0,$4000
