; Paint's files: NAME.PNT saved and loaded, and NAME.PS printed (docs/PAINT.md 4 and 6). Included by paint.asm.

; A = a byte to the output buffer, written when it is nearly full. FAILED set if the card fails.
putc:   push hl
        ld hl,(OUTP)
        ld (hl),a
        inc hl
        ld (OUTP),hl
        push de
        ld de,OLIM
        or a
        sbc hl,de
        pop de
        pop hl
        ret c
flush:  push hl
        push de
        push bc
        ld hl,(OUTP)
        ld de,OBUF
        or a
        sbc hl,de
        jr z,.n
        ld b,h
        ld c,l
        ld a,(FAILED)
        or a
        jr nz,.n
        call K_WRITE
        jr nc,.n
        ld a,1
        ld (FAILED),a
.n:     ld hl,OBUF
        ld (OUTP),hl
        pop bc
        pop de
        pop hl
        ret
; HL = a zero-ended string
puts:   ld a,(hl)
        or a
        ret z
        call putc
        inc hl
        jr puts

; row (RY) of the master to HL (256 bytes)
getrow: ld (BLK+7),hl
        ld hl,(RY)
getrowy:ld b,h
        ld c,l
        ld hl,0
        call maddr
        ld (BLK+2),hl
        ld (BLK+4),a
        ld a,1
        ld (BLK),a
        xor a
        ld (BLK+1),a
        ld (BLK+9),a
        ld hl,256
        ld (BLK+5),hl
        ld (BLK+11),hl
        ld (BLK+13),hl
        ld hl,1
        ld (BLK+15),hl
        ld hl,BLK
        jp K_BLIT
; HL (256 bytes) to row (RY) of the master
putrow: push hl
        ld hl,(RY)
        ld b,h
        ld c,l
        ld hl,0
        call maddr
        ld (BLK+7),hl
        ld (BLK+9),a
        pop hl
        ld (BLK+2),hl
        xor a
        ld (BLK),a
        ld (BLK+4),a
        ld a,1
        ld (BLK+1),a
        ld hl,256
        ld (BLK+5),hl
        ld (BLK+11),hl
        ld (BLK+13),hl
        ld hl,1
        ld (BLK+15),hl
        ld hl,BLK
        jp K_BLIT
; Z = the 256 bytes at HL and DE are the same
same:   ld b,0
.c:     ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz .c
        ret

; PackBits of the 256 bytes at ROW0, each byte to (SINK)
SINK:   dw putc
sink:   ld hl,(SINK)
        jp (hl)
emitb:  push hl
        push de
        push bc
        call sink
        pop bc
        pop de
        pop hl
        ret
pack:   ld hl,ROW0
        ld bc,256               ; BC = left
.p:     ld a,b
        or c
        ret z
        call runlen             ; A = how many the same from HL (1-128)
        cp 3
        jr c,.lit
        ld e,a
        neg
        inc a                   ; 257 - n
        call emitb
        ld a,(hl)
        call emitb
        ld a,e
        call skip
        jr .p
.lit:   push hl                 ; a literal run: up to the next run of 3, 128 at most
        push bc
        ld d,0                  ; D = its length
.l:     ld a,b
        or c
        jr z,.end
        call runlen
        cp 3
        jr nc,.end
        inc d
        inc hl
        dec bc
        ld a,d
        cp 128
        jr c,.l
.end:   pop bc
        pop hl
        ld a,d
        dec a
        call emitb
.o:     ld a,(hl)
        call emitb
        inc hl
        dec bc
        dec d
        jr nz,.o
        jr .p
; HL = bytes, BC = left (over 0): A = the run length from HL, 1-128. Keeps HL, BC.
runlen: push hl
        push bc
        push de
        ld e,(hl)
        ld d,0
.r:     inc d
        dec bc
        inc hl
        ld a,b
        or c
        jr z,.x
        ld a,d
        cp 128
        jr z,.x
        ld a,(hl)
        cp e
        jr z,.r
.x:     ld a,d
        pop de
        pop bc
        pop hl
        ret
; A bytes taken from HL, BC
skip:   push de
        ld e,a
        ld d,0
        add hl,de
        ld a,c
        sub e
        ld c,a
        jr nc,.n
        dec b
.n:     pop de
        ret

; ---- save ------------------------------------------------------------------------------------------------------------
; the float dropped and no selection; its marquee repainted away
unsel:  ld a,(FLOAT)
        or a
        call nz,dropfloat
        ld a,(SEL)
        or a
        ret z
        xor a
        ld (SEL),a
        jp inval
save:   call unsel
        xor a
        ld (FAILED),a
        ld hl,NAME
        call K_WOPEN
        jp c,.fail
        ld hl,OBUF
        ld (OUTP),hl
        ld hl,putc
        ld (SINK),hl
        ld hl,s_magic
        ld b,9
.m:     ld a,(hl)
        call putc
        inc hl
        djnz .m
        ld hl,PAL
        ld b,48
.q:     ld a,(hl)
        call putc
        inc hl
        djnz .q
        ld hl,PATS
        ld b,128
.r:     ld a,(hl)
        call putc
        inc hl
        djnz .r
        ld hl,0
        ld (RY),hl
.row:   ld hl,ROW0
        call getrow
        ld hl,(RY)
        ld a,h
        or l
        jr z,.packed
        ld hl,ROW0
        ld de,ROW1
        call same
        jr nz,.n1
        ld a,1
        call putc
        jr .done
.n1:    ld hl,(RY)
        ld de,8
        or a
        sbc hl,de
        jr c,.packed
        ex de,hl
        ld hl,ROW2
        ld (BLK+7),hl
        ex de,hl
        call getrowy
        ld hl,ROW0
        ld de,ROW2
        call same
        jr nz,.packed
        ld a,2
        call putc
        jr .done
.packed:xor a
        call putc
        call pack
.done:  ld hl,ROW0
        ld de,ROW1
        ld bc,256
        ldir
        ld hl,(RY)
        inc hl
        ld (RY),hl
        ld de,384
        or a
        sbc hl,de
        jp c,.row
        call flush
        call K_WCLOSE
        jr c,.fail
        ld a,(FAILED)
        or a
        jr nz,.fail
        xor a
        ld (DIRTY),a
        jp retitle
.fail:  ld a,1
        ld (FAILED),a
        xor a
        ld (PEND),a
        ld hl,s_nowrite
        jp alert
s_magic:db "PNT1", 0,2, 128,1, 0

; ---- load ------------------------------------------------------------------------------------------------------------
; A = a byte; carry = no more, or the card failed
getb:   push hl
        push de
        push bc
        ld hl,(INPOS)
        ld de,(INLEN)
        or a
        sbc hl,de
        jr c,.has
        ld de,IBUF
        ld bc,1024
        call K_READ
        jr c,.no
        ld a,b
        or c
        jr z,.no
        ld (INLEN),bc
        ld hl,0
        ld (INPOS),hl
.has:   ld hl,(INPOS)
        ld de,IBUF
        add hl,de
        ld a,(hl)
        ld hl,(INPOS)
        inc hl
        ld (INPOS),hl
        or a
        jr .x
.no:    scf
.x:     pop bc
        pop de
        pop hl
        ret
load:   ld a,(FLOAT)
        or a
        call nz,dropfloat
        xor a
        ld (SEL),a
        ld (FAILED),a
        ld hl,0
        ld (INPOS),hl
        ld (INLEN),hl
        ld hl,FD_NAME
        call K_ROPEN
        jp c,.nofile
        ld hl,s_magic
        ld b,9
.m:     call getb
        jp c,.badm
        cp (hl)
        jp nz,.badm
        inc hl
        djnz .m
        call fdname
        call saveundo           ; from here the picture changes: Undo gives it back
        ld hl,ROW1              ; colours and patterns wait here until the rows are good
        ld b,48+128
.r:     call getb
        jp c,.bad
        ld (hl),a
        inc hl
        djnz .r
        ld hl,0
        ld (RY),hl
.row:   call getb
        jp c,.bad
        or a
        jr z,.packed
        cp 1
        jr z,.again
        cp 2
        jp nz,.bad
        ld hl,(RY)
        ld de,8
        or a
        sbc hl,de
        jp c,.bad
        ex de,hl
        ld hl,ROW0
        ld (BLK+7),hl
        ex de,hl
        call getrowy
        jr .put
.again: ld hl,(RY)
        ld a,h
        or l
        jp z,.bad
        jr .put
.packed:ld hl,ROW0
        ld de,256               ; DE = room left
.u:     ld a,d
        or e
        jr z,.put
        call getb
        jp c,.bad
        cp 128
        jp z,.bad
        jr c,.lit
        neg
        inc a                   ; 257 - n
        ld c,a
        call getb
        jp c,.bad
        ld b,a
        ld a,c
        or a
        jp z,.bad
.fill:  ld a,d
        or e
        jp z,.bad
        ld (hl),b
        inc hl
        dec de
        dec c
        jr nz,.fill
        jr .u
.lit:   inc a
        ld c,a
.ll:    ld a,d
        or e
        jp z,.bad
        call getb
        jp c,.bad
        ld (hl),a
        inc hl
        dec de
        dec c
        jr nz,.ll
        jr .u
.put:   ld hl,ROW0
        call putrow
        ld hl,(RY)
        inc hl
        ld (RY),hl
        ld de,384
        or a
        sbc hl,de
        jp c,.row
        call K_RCLOSE
        ld hl,ROW1
        ld de,PAL
        ld bc,48
        ldir
        ld de,PATS
        ld bc,128
        ldir
        call applypal
        xor a
        ld (DIRTY),a
        ld (UNDOK),a            ; Undo would bring the old picture back under the new name
        call menuflags
        ld hl,0
        ld (SCX),hl
        ld (SCY),hl
        call retitle
        jp inval
.bad:   call K_RCLOSE
        ld a,1
        ld (DIRTY),a
        call applypal
        xor a
        ld (NAME),a
        call retitle
        jr .nofile
.badm:  call K_RCLOSE           ; not a picture: nothing has changed
.nofile:ld hl,s_nofile
        jp alert

; ---- print -----------------------------------------------------------------------------------------------------------
wantprint:
        ld a,4
        ld (MODE),a
        ld hl,printbox
        call K_DIALOG
        ret nc
        xor a
        ld (MODE),a
        ret
replans:xor a                   ; "Replace NAME.PS?": Replace is button 1
        ld (MODE),a
        ld a,c
        dec a
        jp z,printgo
        ret
printans:
        xor a
        ld (MODE),a
        ld a,c
        dec a
        ret nz
        ld a,(pr_a)
        ld (PSPAPER),a
        ; the name: NAME's stem and .PS
        ld hl,NAME
        ld a,(hl)
        or a
        jr nz,.n
        ld hl,s_new
.n:     ld de,QBUF
        ld b,8
.c:     ld a,(hl)
        or a
        jr z,.e
        cp "."
        jr z,.e
        ld (de),a
        inc hl
        inc de
        djnz .c
.e:     ld hl,s_ps
        ld bc,4
        ldir
        ld hl,QBUF
        call K_FDFIND
        or a
        jr nz,printgo           ; not there (or no card: the write says so)
        ld a,7
        ld (MODE),a
        ld hl,repbox
        call K_DIALOG
        ret nc
        xor a
        ld (MODE),a
        ret
printgo:call unsel
        xor a
        ld (FAILED),a
        ld hl,QBUF
        call K_WOPEN
        jp c,save.fail
        ld hl,OBUF
        ld (OUTP),hl
        ld hl,ps_1
        call puts
        ld hl,PAL
        ld b,48
.hx:    ld a,(hl)
        inc hl
        push af
        rrca
        rrca
        rrca
        rrca
        call hexout
        pop af
        call hexout
        djnz .hx
        ld hl,ps_2
        call puts
        ld a,(PSPAPER)
        or a
        ld hl,ps_letter
        jr z,.p
        ld hl,ps_a4
.p:     call puts
        ld hl,ps_3
        call puts
        ld hl,a85byte
        ld (SINK),hl
        xor a
        ld (A85N),a
        ld (COL85),a
        ld hl,0
        ld (RY),hl
.row:   ld hl,ROW0
        call getrow
        call pack
        ld hl,(RY)
        inc hl
        ld (RY),hl
        ld de,384
        or a
        sbc hl,de
        jr c,.row
        ld a,128                ; RunLengthDecode's end
        call emitb
        call a85end
        ld hl,ps_4
        call puts
        call flush
        call K_WCLOSE
        jp c,save.fail
        ld a,(FAILED)
        or a
        jp nz,save.fail
        ret
hexout: and 15
        cp 10
        sbc a,$69
        daa
        jp putc
; A = a byte into the ASCII85 group
a85byte:ld c,a
        ld a,(A85N)
        ld e,a
        ld d,0
        ld hl,A85V
        add hl,de
        ld (hl),c
        inc a
        ld (A85N),a
        cp 4
        ret c
        xor a
        ld (A85N),a
        ld hl,(A85V)
        ld a,h
        or l
        ld hl,(A85V+2)
        or h
        or l
        jr nz,.five
        ld a,"z"
        jp a85out
.five:  call digits
        ld b,5
        ld hl,DIG
.o:     ld a,(hl)
        inc hl
        push bc
        push hl
        call a85out
        pop hl
        pop bc
        djnz .o
        ret
a85end: ld a,(A85N)
        or a
        ret z
        ld c,a                  ; C = bytes there
        ld e,a
        ld d,0
        ld hl,A85V
        add hl,de
.z:     ld (hl),0
        inc hl
        inc a
        cp 4
        jr c,.z
        push bc
        call digits
        pop bc
        inc c
        ld b,c
        ld hl,DIG
.o:     ld a,(hl)
        inc hl
        push bc
        push hl
        call a85out
        pop hl
        pop bc
        djnz .o
        ret
a85out: push af
        call putc
        ld a,(COL85)
        inc a
        cp 75
        jr c,.n
        ld a,10
        call putc
        xor a
.n:     ld (COL85),a
        pop af
        ret
DIG:    ds 5
; the four bytes at A85V (the first the highest) as five base 85 digits, characters, in DIG
digits: ld ix,DIG+4
        ld c,5
.d:     ld h,0                  ; H = the remainder
        ld de,A85V
        ld b,4
.by:    ld a,(de)
        ld l,a
        push bc
        ld b,8
.bit:   add hl,hl
        ld a,h
        cp 85
        jr c,.n
        sub 85
        ld h,a
        inc l
.n:     djnz .bit
        pop bc
        ld a,l
        ld (de),a
        inc de
        djnz .by
        ld a,h
        add a,33
        ld (ix+0),a
        dec ix
        dec c
        jr nz,.d
        ret
s_ps:   db ".PS",0
ps_1:   db "%!PS-Adobe-3.0",10,"%%BoundingBox: 0 0 612 792",10,"[/Indexed /DeviceRGB 15 <",0
ps_2:   db ">] setcolorspace",10,0
ps_letter: db "72 369 translate 468 351 scale",10,0
ps_a4:  db "72 432 translate 451 338 scale",10,0
ps_3:   db "<< /ImageType 1 /Width 512 /Height 384 /BitsPerComponent 4 /Decode [0 15]",10
        db "/ImageMatrix [512 0 0 -384 0 384] /DataSource currentfile /ASCII85Decode filter",10
        db "/RunLengthDecode filter >> image",10,0
ps_4:   db "~>",10,"showpage",10,"%%EOF",10,0
