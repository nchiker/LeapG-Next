; API 7 (docs/API7.md): the program's menus in the bar, its title, the clipboard. And where G_FTEXT's variables are.
; Slot 3, above the kernel's code: MBUF the labels of the menu that is open, KV variables (zero at start). The clipboard
; has a bank of its own (src/banks.asm); $7000 up is resident code.
MBUF    equ $6A00               ; NITEMS x 32: a length and up to 31 letters
KV      equ $6D00               ; 512 bytes
CLIPMAX equ 4096
NPMENU  equ 5                   ; a program's menus (4 before API 16)
NITEMS  equ 18                  ; items in one
TMAX    equ 15                  ; letters of a menu's title

; the menus' (src/menu.asm)
MENU    equ $E7E0               ; 0 none, else 1-4
MSEL    equ $E7E1               ; the row under the pointer, 255 none
MFIRST  equ $E7E2               ; the button that opened it is still its first
MHELD   equ $E7E3               ; the button as last seen
MN      equ $E7E4               ; rows
SWALLOW equ $E7EA               ; the key that put a menu away is still down
MX0     equ $E7E6               ; word
MW      equ $E7E8               ; word
MITEMS  equ $F080               ; NROWS x 4: the label's address, its length, what it does
NROWS   equ 22
        ASSERT MITEMS+NROWS*4 <= $F0E0 && 1+NWIN <= NROWS
A_PROG  equ 4                   ; a program's item: its code is in RCODE
A_OPEN  equ 1
A_CLOSE equ 2
A_THEME equ 3
A_HIDE  equ 6                   ; "Return to desktop"
A_WIN   equ $10                 ; + window: raise or open it

NTITLE  equ KV+1                ; titles in the bar
BARPROG equ KV+2                ; 1 = they are a program's
BARX    equ KV+3                ; 8 words: where each starts, and the end of the last
BARS    equ KV+256              ; 7 words: each a length and letters
BARID   equ KV+29               ; the bar as painted: window + 1, the block
BARNEW  equ KV+32               ; the front program has given menus: paint the bar again
MENUSEL equ KV+33
CLIPLEN equ KV+34               ; word
RFLAG   equ KV+36               ; NROWS: bit 0 greyed, 1 ticked, 2 a dividing line
RCODE   equ KV+60               ; NROWS: a program's item codes
TBUF    equ KV+272              ; NPMENU x (TMAX + 1): the program's titles
OLDWHO  equ KV+140
FSTYLE  equ KV+144
FCNT    equ KV+145
FWID    equ KV+146
FPEN    equ KV+148
FEND    equ KV+150
FTOP    equ KV+152
FR0     equ KV+154
FR1     equ KV+155
FRN     equ KV+156
FWTAB   equ KV+158
FACE    equ KV+160              ; a record of faces (build/ffont.inc):
FH      equ FACE
FROWB   equ FACE+1
FSMEAR  equ FACE+2
FBANK   equ FACE+3
FADDR   equ FACE+4
FSTR    equ FACE+6
FUROW   equ FACE+7
FUTH    equ FACE+8
FK      equ FACE+9
FADV    equ KV+170
FG      equ KV+171
FODD    equ KV+172
FBX     equ KV+173
FM      equ KV+175              ; 3
FCLIP   equ KV+178              ; 3
FUL     equ KV+181              ; 3
FROW    equ KV+184
FVB     equ KV+185
FINK    equ KV+186
FHOOK   equ KV+187              ; word: what draws a letter (ftext.asm, txt.asm)
FSTRD   equ KV+352              ; word: from a row of a letter to the next
FPEN0   equ KV+189              ; word: the pen before the letter
GBUF    equ KV+192              ; 64: a glyph's rows
        ASSERT RCODE+NROWS <= OLDWHO && RFLAG+NROWS <= RCODE && GBUF+64 <= BARS && BARS+2*(NPMENU+2) <= TBUF && TBUF+NPMENU*(TMAX+1) <= KV+512
        ASSERT MBUF+NITEMS*32 <= KV && KV+512 <= $7000
        ASSERT NITEMS+3 <= NROWS         ; a line, Close window, Return to desktop

; ---- the calls ----
; IX = window record, HL = the menu block, 0 = none
K_MENU: ld (ix+WIN_MENU),l
        ld (ix+WIN_MENU+1),h
        ld a,1
        ld (BARNEW),a
        ret

K_MENUSEL:
        ld a,(MENUSEL)
        ret

; IX = window record, HL = its title, ended by a zero
K_TITLE:
        ld e,(ix+WIN_TTL)
        ld d,(ix+WIN_TTL+1)
        ld b,0
.c:     ld a,(hl)
        or a
        jr z,.end
        ld (de),a
        inc hl
        inc de
        inc b
        ld a,b
        cp 31
        jr c,.c
.end:   ld (ix+WIN_LEN),b
        ld a,(ix+WIN_OPEN)
        dec a                   ; closed, or hidden
        ret nz
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        add hl,de
        ex de,hl
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld b,(ix+WIN_Y)
        ld a,b
        add a,12
        ld c,a
        jp damage

; ---- the bar ----
; the words of the bar and the menus: resident, as pointers to them are kept (BARS, MITEMS)
t_leap: db 4,"Leap"
t_file: db 4,"File"
t_view: db 4,"View"
i_open: db 11,"Programs..."
i_close:db 12,"Close window"
i_hide: db 17,"Return to desktop"
i_none: db 11,"Nothing yet"
i_theme:db 11,"Desk colour"

i_blank:db 0

; HL = the front window's menu block, A = the window; carry = it has none. Keeps IX.
frontmenu:
        ld a,(ZCNT)
        or a
        scf
        ret z
        push ix
        ld a,(ZLIST)
        call winrec
        ld l,(ix+WIN_MENU)
        ld h,(ix+WIN_MENU+1)
        pop ix
        ld a,h
        or l
        scf
        ret z
        ld a,(ZLIST)
        or a
        ret

; before anything is painted: has the bar changed?
barcheck:
        call frontmenu
        jr nc,.has
        ld a,(ZCNT)             ; the kernel's own bar: B = 0, HL = 1 with a window open (it has File), else 0
        or a
        ld hl,0
        jr z,.nw
        inc l
.nw:    xor a
        jr .cmp
.has:   inc a
.cmp:   ld b,a
        ld a,(BARNEW)
        or a
        jr nz,.new
        ld a,(BARID)
        cp b
        jr nz,.new
        ld de,(BARID+1)
        or a
        sbc hl,de
        add hl,de
        ret z
.new:   ld a,b
        ld (BARID),a
        ld (BARID+1),hl
        xor a
        ld (BARNEW),a
        ld l,a
        ld h,a
        ld de,512
        ld bc,8
        jp damage

; the front window's program into slots 4-6, to be undone by barback
barmap: ld b,a
        ld a,(PWHO)
        ld (OLDWHO),a
        ld a,b
        jp mapprog
barback:ld a,(OLDWHO)
        jp mapprog

; NTITLE, BARS, BARX and BARPROG, from the front window. Keeps IX, IY.
barbuild:
        push ix
        call frontmenu
        jr c,.std
        push hl
        call barmap
        pop hl
        ld a,(hl)               ; how many menus
        inc hl
        or a
        jr z,.none
        cp NPMENU+1
        jr c,.n
        ld a,NPMENU
.n:     ld b,a
        add a,2
        ld (NTITLE),a
        ld a,1
        ld (BARPROG),a
        ld ix,BARS
        ld de,t_leap
        call .put
        ld de,TBUF
.m:     push bc
        push de
        call .put
        ld a,(hl)
        inc hl
        ld c,a                  ; the title's letters
        cp TMAX+1
        jr c,.l
        ld a,TMAX
.l:     ld (de),a
        inc de
        ld b,a
        or a
        jr z,.cut
.ch:    ld a,(hl)
        ld (de),a
        inc hl
        inc de
        djnz .ch
.cut:   ld a,c                  ; the letters left out
        cp TMAX+1
        jr c,.items
        sub TMAX
        ld e,a
        ld d,0
        add hl,de
.items: call skipitems
        pop de
        ld a,e
        add a,TMAX+1
        ld e,a
        pop bc
        djnz .m
        ld de,t_view
        call .put
        call barback
        jr .x
.none:  call barback
.std:   ld ix,BARS              ; the kernel's own: Leap, File with a window open, View
        ld de,t_leap
        call .put
        ld a,(ZCNT)
        or a
        ld a,2
        jr z,.nofile
        ld de,t_file
        call .put
        ld a,3
.nofile:ld de,t_view
        call .put
        ld (NTITLE),a
        xor a
        ld (BARPROG),a
; where each title goes: of a program's, as many as leave View on the screen (its space ends 12 after its letters)
.x:     ld de,t_view
        call .width
        ld de,512-12
        ex de,hl
        or a
        sbc hl,de               ; HL = the last x View may start at
        push hl
        ld de,(BARS)
        call .width
        ld de,16+20
        add hl,de               ; HL = the first program title's x
        ld c,1                  ; C = its place
.fit:   ld a,(NTITLE)
        dec a
        cp c
        jr z,.fitted
        push hl
        ld a,c
        add a,a
        ld e,a
        ld d,0
        ld hl,BARS
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        push bc
        call .width
        pop bc
        ld de,20
        add hl,de
        pop de
        add hl,de               ; HL = where View would start after it
        pop de
        push de
        ex de,hl
        or a
        sbc hl,de
        ex de,hl
        jr c,.over
        inc c
        jr .fit
.over:  ld a,c                  ; View takes its place
        inc a
        ld (NTITLE),a
        ld a,c
        add a,a
        ld e,a
        ld d,0
        ld hl,BARS
        add hl,de
        ld de,t_view
        ld (hl),e
        inc hl
        ld (hl),d
.fitted:pop hl
        ld hl,16                ; each title 20 after the one before ends
        ld ix,BARX
        ld a,(NTITLE)
        ld b,a
        ld de,BARS
.w:     ld (ix+0),l
        ld (ix+1),h
        inc ix
        inc ix
        push bc
        push hl
        ld a,(de)
        ld l,a
        inc de
        ld a,(de)
        ld h,a
        inc de
        push de
        ld a,(hl)
        ld (GA+6),a
        inc hl
        ld (GA+4),hl
        call G_TEXTW
        ld bc,20
        add hl,bc
        pop de
        pop bc
        add hl,bc
        pop bc
        djnz .w
        ld bc,4
        add hl,bc
        ld (ix+0),l
        ld (ix+1),h
        pop ix
        ret
; DE = a title (length, letters): HL = its width
.width: ld a,(de)
        ld (GA+6),a
        inc de
        ld (GA+4),de
        jp G_TEXTW
.put:   ld (ix+0),e             ; a title's address into BARS
        ld (ix+1),d
        inc ix
        inc ix
        ret

; HL at a menu's item count: HL past its items
skipitems:
        ld a,(hl)
        inc hl
        or a
        ret z
        ld b,a
.i:     inc hl                  ; code, flags
        inc hl
        ld e,(hl)
        ld d,0
        inc hl
        add hl,de
        djnz .i
        ret

; A = which of the front program's menus: its rows, the labels copied to MBUF
progrows:
        ld c,a
        push bc
        call frontmenu
        pop bc
        ret c
        push hl
        push bc
        call barmap
        pop bc
        pop hl
        inc hl                  ; the count of menus
        ld a,c
        push af
        or a
        jr z,.found
.skip:  ld e,(hl)
        ld d,0
        inc hl
        add hl,de
        push bc
        call skipitems
        pop bc
        dec c
        jr nz,.skip
.found: ld e,(hl)
        ld d,0
        inc hl
        add hl,de
        ld a,(hl)
        inc hl
        or a
        jr z,.done
        cp NITEMS+1
        jr c,.n
        ld a,NITEMS
.n:     ld b,a
        ld de,MBUF
.item:  push bc
        push de
        ld a,(MN)
        ld c,a
        ld b,0
        ld ix,RCODE
        add ix,bc
        ld a,(hl)
        ld (ix+0),a             ; its code
        inc hl
        ld a,(hl)
        inc hl
        and 3
        ld ix,RFLAG
        add ix,bc
        ld c,A_PROG
        bit 0,a
        jr z,.on
        ld c,0                  ; greyed: nothing to choose
.on:    ld b,a                  ; B = the flags
        ld a,(hl)               ; its letters
        inc hl
        or a
        jr nz,.label
        ld b,4                  ; none: a dividing line
        ld c,0
.label: ld (ix+0),b
        push af                 ; the whole length
        cp 32
        jr c,.cl
        ld a,31
.cl:    ld (de),a
        inc de
        or a
        jr z,.copied
        ld b,a
.ch:    ld a,(hl)
        ld (de),a
        inc hl
        inc de
        djnz .ch
.copied:pop af
        cp 32
        jr c,.whole
        sub 31
        ld e,a
        ld d,0
        add hl,de
.whole: pop de
        push de
        push hl
        ex de,hl
        call x_item               ; HL = the label, C = what it does
        pop hl
        pop de
        ex de,hl
        ld bc,32
        add hl,bc
        ex de,hl
        pop bc
        djnz .item
.done:  call barback
        pop af
        or a
        jr nz,.any              ; the first menu: Close window and Return to desktop, under a line
        ld a,(MN)
        or a
        jr z,.close
        ld e,a
        ld d,0
        ld hl,RFLAG
        add hl,de
        ld (hl),4
        ld hl,i_blank
        ld c,0
        call x_item
.close: ld hl,i_close
        ld c,A_CLOSE
        call x_item
        ld hl,i_hide
        ld c,A_HIDE
        jp x_item
.any:   ld a,(MN)
        or a
        ret nz
        ld hl,i_none
        ld c,0
        jp x_item

; a program's item has been chosen (row MSEL): its key, with A = 3
progpick:
        ld a,(MSEL)
        ld e,a
        ld d,0
        ld hl,RCODE
        add hl,de
        ld a,(hl)
        ld (MENUSEL),a
        ld c,3
        jp tokey

; ---- K_GRAB 3 (API 19): the arrows and pages only ------------------------------------------------------------------
; A = WIN_GRAB: Z = the plain keys are not the program's
plaingrab:
        cp 3
        jr z,.no
        or a
        ret
.no:    xor a
        ret
; for edmode: the front window's WIN_GRAB, 3 counting as 2 (the arrows are its)
grabbed2:
        ld a,(ZCNT)
        or a
        ret z
        ld a,(ZLIST)
        call winrec
        ld a,(ix+WIN_GRAB)
        cp 3
        ret nz
        dec a
        ret

; A = a built-in being started afresh: every bank marked as its window's is freed (its own code and data are the
; kernel's, marked $FF, so only what it took while running: pages, a float picture), and its page list emptied
builtfree:
        push af
        ld c,a
        inc c
        call x_floatoff         ; while BMAP still says whose (keeps C)
        ld hl,BMAP+POOL
        ld b,NBANK-POOL
.f:     ld a,(hl)
        cp c
        jr nz,.n
        ld (hl),0
.n:     inc hl
        djnz .f
        pop af
        call pagerec
        ld b,NPAGE
.z:     ld (hl),0
        inc hl
        djnz .z
        ret
