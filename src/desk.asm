; The desktop kernel, phase 2a (docs/CONTEXTS.md): resident programs, overlapping windows repainted by visible
; rectangles. Slots 0-1 and $6000-$67FF: this and the drawing layer;
; 2: an overlay of it (src/overlay.asm). 4-5: the program being called. 6: its data. 7: records and stack.
; Coordinates are logical (x 0-511, y 0-191, a y unit two lines). Rectangles are half open: x0, x1 (words), y0, y1.
        DEVICE NOSLOT64K
SELECT  equ $27
DATA    equ $2F

NPROG   equ 3                   ; built in; window n belongs to program n, and NPROG up are loaded from the card
NWIN    equ 14
FILESW  equ 2                   ; the built-in "Programs" (programs/files.asm)
NBANK   equ 224                 ; added banks in 1,792K (the board); a machine with fewer: register $18 says, at the start
KBANKS  equ 8                   ; the kernel's: 0-3 as above (2 is the SYS overlay), 4-7 the other overlays
CLIPBNK equ KBANKS+3*NPROG      ; the clipboard's (after the built-ins': 2 of code each, then 1 of data)
POOL    equ CLIPBNK+1           ; the first that a loaded program may take
MAXD    equ 8

DONE    equ $E046
FRAMES  equ $E044
ZCNT    equ $F000               ; open windows
DCNT    equ $F009
DLIST   equ $F010               ; 8 x (x0, x1, y1, y0)
EX0     equ $F040
EX1     equ $F042
EY0     equ $F044
EY1     equ $F045
WX      equ $F046
WY      equ $F048
WH      equ $F049
WW      equ $F04A
SAVEC   equ $F04C               ; 8 bytes: a clip put by
WNUM    equ $F054
NEWX    equ $F056
NEWY    equ $F058
OLDX    equ $F05A
OLDY    equ $F05C
OLDH    equ $F05D
OLDW    equ $F05E
LASTKEY equ $F060
TICKS   equ $F061               ; frames toward the next second
TSEEN   equ $F062               ; FRAMES at the last look
SECS    equ $F063               ; seconds to hand out this time round
OX1     equ $F064               ; a move: the old box's right and bottom
OY1     equ $F066
TLEFT   equ $F06A               ; the leftmost a title's space starts
RLO     equ $F06C               ; a resize: the right edges, lesser and greater; the bottoms
RHI     equ $F06E
BLO     equ $F070
BHI     equ $F071
INPROG  equ $F072               ; a program's routine is running
BRKN    equ $F073               ; frames BREAK has been held in it
PWHO    equ $F074               ; the program mapped
DIRTY   equ $F075               ; seconds until the settings are saved, 0 = nothing to save
FOPEN   equ $F076               ; a file is open
FOPEN2  equ $F07F               ; K_FCOPY's second one (handle 1) may be
DOCWIN  equ $E5E0               ; a window + 1: DOCBUF is its document, not yet taken (K_DOCGET)
DOCREQ  equ $E5E1               ; the launch going on carries DOCBUF's document
CPSIZE  equ $E5E2               ; 4: K_FCOPY, bytes of the file still to come
CPSTALL equ $E5E6               ; word: FRAMES at its last progress
DOCBUF  equ $E5E8               ; 13: the document's name, zero ended
RNAME   equ $E5F5               ; 8: the program K_RUN asked for, zero filled
OWED    equ $E5FD               ; bit n: handle n is still to be DISCARDed (src/card.asm)
DEAD    equ $E5FE               ; not 0: the card's last wait gave up
KQN     equ $F0F0               ; keys put by while the card was waited for (kpoll, src/card.asm): how many
KSEEN   equ $F0F1               ; FRAMES' low byte at kpoll's last look
KQWIN   equ $F0F2               ; the window they were typed to
CWLIM   equ $F0F3               ; how long the card is waited for, in 256 frames: CWCARD, CWSAVE while a file is written
KQ      equ $F0F4               ; KQMAX codes, the oldest first
KQMAX   equ 12
        ASSERT KQ+KQMAX <= $F100
CWCARD  equ 3                   ; 13 s
CWSAVE  equ 14                  ; 60 s
CPBUF   equ $6900               ; 256: K_FCOPY's piece (between the printing's variables and the menus' labels)
        ASSERT PEXT+1 <= CPBUF && CPBUF+256 <= MBUF
        ASSERT DOCBUF+13 <= RNAME && RNAME+8 <= OWED && DEAD < $E600
THEME   equ $F077
BUFP    equ $F078
LEFT    equ $F07A
GOT     equ $F07C
ISRC    equ $E060               ; a picture being copied
ISTRIDE equ $E062
ILEFT   equ $E064
ICOUNT  equ $E066
ILINE   equ $E068
CUR     equ $F068               ; the record being drawn (the drawing calls use IX and IY)
WINS    equ $E100               ; NWIN x 16
ZLIST   equ $E1E0               ; the open windows' numbers, front first
PROGS   equ $E200               ; NWIN x 16: code bank, code bank, data bank, the name (8, zero filled)
NPAGE   equ 32                  ; a loaded program's extra banks ("pages"), at most
PAGES   equ $7E00               ; NWIN x NPAGE: its pages' banks, code first, then data; 0 = no more
TITLES  equ $E320               ; NWIN x 32, to $E4DF: the programs' titles
PEND    equ $E700               ; a program asked for by K_RUN
PNAME   equ $E701               ; its name, 8 bytes, zero filled
FNAME   equ $E709               ; "NAME.LGP",0
MSG     equ $E716               ; the line at the bottom: its address, 0 = none
MSGLEN  equ $E718
BOOTING equ $E71C               ; 1 while the desktop is being put back, 2 if a program was stopped in that
RIDX    equ $E71D               ; the entry of the settings being put back
RAWK    equ $E724               ; the key scan found, whatever the modifiers: 0 none
RAWWAS  equ $E725               ; RAWK and the code, as they last were
CODEWAS equ $E726
KREJ    equ $E727               ; RAWK of a chord not kept in a card wait, until all is up
BCARD   equ $E728               ; this call of a program: 1 it has waited for the card, 2 BREAK has given its waits up
CWW     equ $E729               ; how long a file being written is waited for: CWSAVE; CWCARD while the settings are
CFG     equ $EE00               ; the settings file, to $EEFF
        ASSERT (WINS&255) == 0 && NWIN*16 <= ZLIST-WINS && NWIN <= PROGS-ZLIST && NWIN*16 <= TITLES-PROGS && NWIN*32 <= $1E0
WIN_X   equ 0
WIN_Y   equ 2
WIN_H   equ 3
WIN_W   equ 4
WIN_TTL equ 6
WIN_LEN equ 8
WIN_OPEN equ 9
WIN_N   equ 10
WIN_GRAB equ 11
WIN_MENU equ 12                 ; word: the program's menu block, 0 = none
WIN_ASK equ 14                  ; not 0: the program is asked before its window closes (K_ASKCLOSE)
CLOSEME equ $F07E               ; a window + 1 that asked for itself to be closed (K_CLOSE)
ZOOMT   equ $E580               ; NWIN x 6: where a zoomed window was (x, y, h, w), w = 0 not zoomed
LTWIN   equ $E5D8               ; the last press on a title: window + 1, the frame, the place
LTAT    equ $E5D9
LTX     equ $E5DB
LTY     equ $E5DD
        ASSERT ZOOMT+NWIN*6 <= LTWIN && LTY+2 <= $E600

        MACRO REG r, v
        ld bc,r*256+v
        call setreg
        ENDM

        MACRO REG_E r                  ; register r = E
        ld a,r
        out (SELECT),a
        ld a,e
        out (DATA),a
        ENDM

        org $0000
        di
        ld sp,$FF00
        jp sys.start
        ds $38-$,0
        jp isr
        ds $40-$,0
        jp sys.start
isr:    push af
        push hl
        in a,(SELECT)           ; G_FTEXT may have a command bank over slot 1, where the kernel is needed: register $32 is
        ld h,a                  ; put by and the bank taken away while this runs
        ld a,$32
        out (SELECT),a
        in a,(DATA)
        ld l,a
        ld a,$FF
        out (DATA),a
        ld a,h
        out (SELECT),a
        push hl                 ; H = the selector, L = the bank (recover drops both, with no bank shown)
        ld hl,(FRAMES)
        inc hl
        ld (FRAMES),hl
        ; the way out of a stuck program: BREAK held for a second while one of its routines runs
        ld a,(INPROG)
        or a
        jr z,.free
        ld a,$FE
        in a,($FE)
        rra
        jr c,.free
        ld a,$7F
        in a,($FE)
        rra
        jr c,.free
        ld hl,BRKN
        inc (hl)
        ld a,(hl)
        cp 60
        call nc,bghold          ; recover: the interrupted call is dropped, stack and all
        jr .out
.free:  xor a
        ld (BRKN),a
.out:   call ptrisr
        pop hl
        ld a,$32
        out (SELECT),a
        ld a,l
        out (DATA),a
        ld a,h
        out (SELECT),a
        pop hl
        pop af
        ei
        reti

        MODULE api
        INCLUDE "api.inc"
        ENDMODULE
        MACRO ENTRY e_at, e_to
        ASSERT $ == e_at
        jp e_to
        ENDM
        ds $0100-$,0            ; the call table: see api.inc; add only at the end
        ENTRY api.G_SETCOL, G_SETCOL
        ENTRY api.G_FILL, G_FILL
        ENTRY api.G_FILLN, G_FILLN
        ENTRY api.G_FRAME, G_FRAME
        ENTRY api.G_HLINE, G_HLINE
        ENTRY api.G_SETPAIR, G_SETPAIR
        ENTRY api.G_TEXT, G_TEXT
        ENTRY api.G_TEXTC, G_TEXTC
        ENTRY api.G_TEXTW, G_TEXTW
        ENTRY api.G_ICON, G_ICON
        ENTRY api.G_COPY, G_COPY
        ENTRY api.K_INVWIN, K_INVWIN
        ENTRY api.K_NUM, K_NUM
        ENTRY api.K_VERSION, K_VERSION
        ENTRY api.K_LOAD, K_LOAD
        ENTRY api.K_SAVE, K_SAVE
        ENTRY api.G_IMAGE, G_IMAGE
        ENTRY api.G_SHAPE, G_SHAPE
        ENTRY api.K_SPRITE, K_SPRITE
        ENTRY api.K_DIR, K_DIR
        ENTRY api.K_RUN, K_RUN
        ENTRY api.K_MOUSE, K_MOUSE
        ENTRY api.K_GRAB, K_GRAB
        ENTRY api.K_MENU, K_MENU
        ENTRY api.K_MENUSEL, K_MENUSEL
        ENTRY api.K_TITLE, K_TITLE
        ENTRY api.K_CLIPPUT, K_CLIPPUT
        ENTRY api.K_CLIPGET, K_CLIPGET
        ENTRY api.G_FTEXT, G_FTEXT
        ENTRY api.G_FTEXTW, G_FTEXTW
        ENTRY api.K_POINTER, K_POINTER
        ENTRY api.K_ASKCLOSE, K_ASKCLOSE
        ENTRY api.K_CLOSE, K_CLOSE
        ENTRY api.K_WOPEN, K_WOPEN
        ENTRY api.K_WRITE, K_WRITE
        ENTRY api.K_WCLOSE, K_WCLOSE
        ENTRY api.K_PRINT, x_noprint
        ENTRY api.K_PAINTING, K_PAINTING
        ENTRY api.K_UIAT, ui_at
        ENTRY api.K_UIFILL, ui_fill
        ENTRY api.K_UIFRAME, ui_frame
        ENTRY api.K_UITEXT, ui_text
        ENTRY api.K_UITEXTN, ui_textn
        ENTRY api.K_UIBAND, ui_band
        ENTRY api.K_UIMULDIV, ui_muldiv
        ENTRY api.K_UIBAR, ui_bar
        ENTRY api.K_UIDEC, ui_dec
        ENTRY api.K_UICAT, ui_cat
        ENTRY api.K_FDOPEN, x_fd_open
        ENTRY api.K_FDDRAW, x_fd_draw
        ENTRY api.K_FDKEY, x_fd_key
        ENTRY api.K_FDFIND, x_fd_find
        ENTRY api.K_ENDINGS, K_ENDINGS
        ENTRY api.K_ROOM, K_ROOM
        ENTRY api.K_DIALOG, K_DIALOG
        ENTRY api.K_FILEBOX, K_FILEBOX
        ENTRY api.K_DLGSEL, K_DLGSEL
        ENTRY api.K_ROPEN, K_ROPEN
        ENTRY api.K_READ, K_READ
        ENTRY api.K_RCLOSE, K_RCLOSE
        ENTRY api.K_BANK, K_BANK
        ENTRY api.K_MOVE, K_MOVE
        ENTRY api.K_SCROLL, K_SCROLL
        ENTRY api.K_POINTERL, x_pointerl
        ENTRY api.K_BLIT, x_blit
        ENTRY api.K_VIEW, x_view
        ENTRY api.K_VDRAW, x_vdraw
        ENTRY api.K_VFLOOD, x_vflood
        ENTRY api.K_PATTERN, x_pattern
        ENTRY api.K_PALETTE, K_PALETTE
        ENTRY api.K_PICPUT, x_picput
        ENTRY api.K_PICINFO, x_picinfo
        ENTRY api.K_BUSY, K_BUSY
        ENTRY api.K_PRSTART, x_prstart
        ENTRY api.K_PRLINE, x_prline
        ENTRY api.K_PRPAGE, x_prpage
        ENTRY api.K_PREND, x_prend
        ENTRY api.K_PGTAKE, K_PGTAKE
        ENTRY api.K_PGGIVE, K_PGGIVE
        ENTRY api.G_XTEXT, x_xtext
        ENTRY api.G_XTEXTW, x_xtextw
        ENTRY api.K_WIDTHS, x_widths
        ENTRY api.K_PRFLUSH, x_prflush
        ENTRY api.K_DELETE, x_delete
        ENTRY api.K_FREE, x_free
        ENTRY api.K_FCOPY, x_fcopy
        ENTRY api.K_RUNDOC, x_rundoc
        ENTRY api.K_DOCGET, x_docget
        ENTRY api.G_IMAGEK, G_IMAGEK
        ENTRY api.K_FRAMES, K_FRAMES
        ENTRY api.K_FRONT, K_FRONT
        ENTRY api.K_DRAG, x_drag

K_VERSION:
        ld a,api.API_VER
        ret

        INCLUDE "ftext.asm"     ; its reader must be below $2000

IDLE:   halt
        call keys
        call pointer
        call dbreak
        call owes
        ld a,(MENU)             ; a menu is modal
        or a
        jr nz,IDLE
        ld a,(DLG)              ; and so is a dialog that is up
        cp 3
        jr c,.run
        call x_dlgflush
        jr IDLE
.run:   call closeme
        call pending
        call ticks
        call flush
        call x_dlgopen
        jr IDLE

setreg: ld a,b
        out (SELECT),a
        ld a,c
        out (DATA),a
        ret

; ---- programs ----------------------------------------------------------------------------------------------------
; A = program: its two code banks in slots 4 and 5, its data in slot 6
mapprog:ld (PWHO),a
        call progrec
        ld c,(hl)
        inc hl
        ld b,$14
        call setreg
        ld c,(hl)
        inc hl
        ld b,$15
        call setreg
        ld c,(hl)
        ld b,$16
        jp setreg
; A = program: HL = its entry in the program table
progrec:add a,a
        add a,a
        add a,a
        add a,a
        add a,PROGS&255
        ld l,a
        ld h,PROGS/256
        ret

; Every call into a program goes through here: HL = the entry; A and IX pass through
callprog:
        push af
        xor a
        ld (BCARD),a
        ld (BRKN),a             ; each call has its own second of BREAK
        inc a
        ld (INPROG),a
        pop af
        call .go
        ld a,(V2OPEN)           ; the view's window (K_VDRAW) is shut again
        or a
        call nz,v2close
        ld a,(FOPEN)            ; a file it left open (K_WOPEN) is given up
        or a
        call nz,fdrop
        xor a
        ld (INPROG),a
        ld (BCARD),a
        ret
.go:    jp (hl)

; A = program: its data cleared and its init called (at boot and after it was stopped)
startprog:
        push af
        call winrec
        ld (ix+WIN_MENU),0      ; init asks again
        ld (ix+WIN_MENU+1),0
        ld (ix+WIN_ASK),0
        pop af
        push af
        call mapprog
        ld hl,$C000
        ld de,$C001
        ld bc,$1FFF
        ld (hl),0
        ldir
        pop af
        call winrec
        ld hl,$8000
        jp callprog

; BREAK held: close the stuck program's window, start the program afresh and paint everything
recover:ld sp,$FF00
        ld a,OVB_SYS            ; an overlay call may have been dropped with the stack
        call ovmap
        xor a
        ld (INPROG),a
        ld (BRKN),a
        ld (DCNT),a
        ld (DRAG),a
        ld (CLICK),a
        ld (KQN),a
        ld a,CWCARD
        ld (CWLIM),a
        ld a,1
        ld (DBWAIT),a           ; this hold of BREAK is spent (dbreak)
        ld a,(PWHO)             ; a box it had asked for goes; another program's stays
        ld hl,DWHO
        cp (hl)
        jr nz,.theirs
        ld hl,DLG
        ld (hl),0
.theirs:call picrec
        call G_NOCLIP
        call openclr            ; "Opening ..." of a program stopped while starting
        REG $48,0               ; (a picture may have been half copied)
        call sprites_off
        ei
        call fdrop              ; always: BREAK may have cut in between an open and FOPEN's being set
        ld a,(PWHO)
        push af
        call winrec
        ld (ix+WIN_OPEN),0
        pop af
        push af
        call zremove
        ld hl,0
        ld de,512
        ld bc,192               ; y0 = 0, y1 = 192
        call damage
        pop af
        cp NPROG
        jr c,.built
        call unload             ; a loaded one is put out
        call dirty
        jr .on
.built: push af
        call builtfree          ; banks taken while running (BREAK may have cut K_PGTAKE in two)
        pop af
        push af                 ; the title its header gives (K_TITLE may have changed it), its place and size kept
        call mapprog
        pop af
        push af
        call winrec
        ld hl,($800C)
        ld bc,"G"*256+"L"
        or a
        sbc hl,bc
        call z,htitle
        pop af
        call startprog
.on:    call scan               ; the keys still held are not presses
        ld (LASTKEY),a
        ld a,(BOOTING)
        or a
        jp z,IDLE
        ld a,2                  ; stopped while starting: the rest is still to be put back
        ld (BOOTING),a
        ld hl,sys.booted
        push hl
        ld a,(RIDX)
        jp sys.loadcfg.e

; A = window: IX = its record
winrec: add a,a
        add a,a
        add a,a
        add a,a
        add a,WINS&255
        ld ixl,a
        ld ixh,WINS/256
        ret

; A = program, mapped: its window record from its header. A program without one gets no title and a small window.
header: ld c,a
        call winrec
        ld (ix+WIN_N),c
        ld l,c                  ; its title's place: TITLES + 32 * program
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,TITLES
        add hl,de
        ex de,hl
        ld (ix+WIN_LEN),0
        ld (ix+WIN_X),48
        ld (ix+WIN_X+1),0
        ld (ix+WIN_W+1),0
        ld (ix+WIN_TTL),e
        ld (ix+WIN_TTL+1),d
        ld (ix+WIN_W),96
        ld (ix+WIN_Y),8
        ld (ix+WIN_H),24
        ld a,($800C)            ; "LG", or "LX" (a loaded program with pages)
        cp "L"
        ret nz
        ld a,($800D)
        cp "G"
        jr z,.mark
        cp "X"
        ret nz
.mark:  ld hl,($800F)
        ld (ix+WIN_X),l
        ld (ix+WIN_X+1),h
        ld hl,($8011)
        ld (ix+WIN_Y),l
        ld (ix+WIN_H),h
        ld hl,($8013)
        ld (ix+WIN_W),l
        ld (ix+WIN_W+1),h
; IX = the window, the program mapped: the title its header gives
htitle: ld e,(ix+WIN_TTL)
        ld d,(ix+WIN_TTL+1)
        ld a,($8015)
        cp 32
        jr c,.len
        ld a,31
.len:   ld (ix+WIN_LEN),a
        or a
        ret z
        ld c,a
        ld b,0
        ld hl,$8016
        ldir
        ret

; ---- the list of windows ------------------------------------------------------------------------------------------
; A = window: taken out of the list, if it is in it
zremove:ld c,a
        ld a,(ZCNT)
        or a
        ret z
        ld b,a
        ld hl,ZLIST
        ld d,h
        ld e,l
        ld a,c
.s:     ld c,a
        ld a,(hl)
        inc hl
        cp c
        jr z,.drop
        ld (de),a
        inc de
        jr .n
.drop:  push hl
        ld hl,ZCNT
        dec (hl)
        pop hl
.n:     ld a,c
        djnz .s
        ret

; A = window: in front of all
zfront: push af
        call zremove
        ld hl,ZLIST+NWIN-2
        ld de,ZLIST+NWIN-1
        ld bc,NWIN-1
        lddr
        pop af
        ld (ZLIST),a
        ld hl,ZCNT
        inc (hl)
        ret

; A = window: open it (or raise it); what changes is damaged
k_open: push af
        call winrec
        ld a,(ix+WIN_H)         ; an empty built-in's place (boot.asm): no window
        or a
        jr z,.none
        pop af
        call sprites_off
        push af
        call dfronttitle        ; the window losing the front
        pop af
        push af
        call winrec
        ld (ix+WIN_OPEN),1
        pop af
        call zfront
        call dirty
        jp dwindow
.none:  pop af
        ret

; the front window is to close: a program that asked to be asked gets key 4 instead
k_close:ld a,(ZCNT)
        or a
        ret z
        ld a,(ZLIST)
        call winrec
        ld a,(ix+WIN_ASK)
        or a
        jr z,k_shut
        ld c,4
        jp tokey
k_shut: call .hide
        ret z
        cp NPROG                ; a loaded program goes with its window
        ret c
        jp unload
; the front window out of the list: A = its number; Z = there was none
.hide:  ld a,(ZCNT)
        or a
        ret z
        call sprites_off
        ld a,(ZLIST)
        push af
        call winrec
        ld (ix+WIN_OPEN),0
        call dwindow
        pop af
        push af
        call zremove
        call dirty
        call dfronttitle
        ld d,0
        inc d                   ; not Z, whatever A is
        pop af
        ret

; "Return to desktop": the front window out of the list, its program kept (WIN_OPEN = 2): it still gets its seconds, draws
; nothing and gets no keys. k_open brings it back, so does whatever opens it again.
k_hide: ld a,(ZCNT)
        or a
        ret z
        ld a,(ZLIST)
        push af
        call k_shut.hide
        pop af
        call winrec
        ld (ix+WIN_OPEN),2
        ret

; damage: what only the front window shows, its title bar and grow corner; a whole window with its shadow (IX)
dfronttitle:
        ld a,(ZCNT)
        or a
        ret z
        ld a,(ZLIST)
        call winrec
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        add hl,de
        ex de,hl
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld a,(ix+WIN_Y)
        ld b,a
        add a,12
        ld c,a
        call damage
        ld a,(ZLIST)
        call winrec
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        add hl,de
        ex de,hl                ; DE = the right edge
        ld hl,-16
        add hl,de
        ld a,(ix+WIN_Y)
        add a,(ix+WIN_H)
        ld c,a
        sub 8
        ld b,a
        jp damage
dwindow:ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        add hl,de
        ld de,8
        add hl,de
        ex de,hl
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld a,(ix+WIN_Y)
        ld b,a
        add a,(ix+WIN_H)
        add a,4
        ld c,a
        jp damage

; a program's call: damage inside its window IX: HL = dx0, DE = dx1, B = dy0, C = dy1
K_INVWIN:
        push de
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ex (sp),hl
        add hl,de
        ex de,hl
        pop hl
        ld a,(ix+WIN_Y)
        add a,b
        ld b,a
        ld a,(ix+WIN_Y)
        add a,c
        ld c,a
        ld a,(ix+WIN_OPEN)
        dec a                   ; closed, or hidden
        ret nz

; ---- damage -------------------------------------------------------------------------------------------------------
; HL = x0, DE = x1, B = y0, C = y1. A full list: joined to the first.
damage: ld a,(DCNT)
        cp MAXD
        jr nc,.join
        inc a
        ld (DCNT),a
        dec a
        call dentry
        ld (ix+0),l
        ld (ix+1),h
        ld (ix+2),e
        ld (ix+3),d
        ld (ix+4),c
        ld (ix+5),b
        ret
.join:  ld ix,DLIST
        push de
        ld e,(ix+0)
        ld d,(ix+1)
        call umin
        ld (ix+0),l
        ld (ix+1),h
        pop hl
        ld e,(ix+2)
        ld d,(ix+3)
        call umax
        ld (ix+2),l
        ld (ix+3),h
        ld a,b
        cp (ix+5)
        jr nc,.y1
        ld (ix+5),a
.y1:    ld a,c
        cp (ix+4)
        ret c
        ld (ix+4),a
        ret
dentry: push hl                 ; A = index: IX = its place
        push de
        ld e,a
        add a,a
        add a,e
        add a,a
        add a,DLIST&255
        ld ixl,a
        ld ixh,DLIST/256
        pop de
        pop hl
        ret

flush:  call barcheck           ; the bar follows the front window's menus
        call palsync            ; and the palette
        xor a
.n:     ld hl,DCNT
        cp (hl)
        jr nc,.done
        push af
        call dentry
        ld l,(ix+0)
        ld h,(ix+1)
        ld e,(ix+2)
        ld d,(ix+3)
        ld c,(ix+4)
        ld b,(ix+5)
        xor a
        call paint
        pop af
        inc a
        jr .n
.done:  xor a
        ld (DCNT),a
        ret

umin:   or a                    ; HL = min(HL, DE), unsigned
        sbc hl,de
        add hl,de
        ret c
        ex de,hl
        ret
umax:   or a
        sbc hl,de
        add hl,de
        ret nc
        ex de,hl
        ret

; ---- repaint ------------------------------------------------------------------------------------------------------
; An entry is a rectangle of a window, front first: 3 to a window (body, shadow right, shadow below).
; paint: HL = x0, DE = x1, B = y0, C = y1, A = the first entry to look at. Draws the rectangle: where the first entry
; overlaps it, that; then the rest of it, cut into up to four, from the next entry on. Each pixel once.
; The screen's edges cut what is asked (a shadow, or a window at the right or bottom edge); the kernel's line, while there
; is one, is over everything.
paint:  push af
        push hl
        ld hl,512
        call umin
        ex de,hl
        ld a,c
        cp 193
        jr c,.c1
        ld c,192
.c1:    ld hl,(MSG)
        ld a,h
        or l
        jr z,.c2
        ld a,c
        cp 185
        jr c,.c2
        pop hl
        push hl
        call msgstrip
        ld c,184
.c2:    pop hl
        pop af
        push hl
        or a
        sbc hl,de
        pop hl
        ret nc
        ld (WNUM),a
        ld a,b
        cp c
        ret nc
        push ix
        push iy
        push bc                 ; y1, y0
        push de                 ; x1
        push hl                 ; x0
        ld a,(WNUM)
        push af                 ; the entry
        ld ix,0
        add ix,sp               ; +1 entry, +2 x0, +4 x1, +6 y1, +7 y0
.next:  ld a,(ZCNT)
        ld b,a
        add a,a
        add a,b
        ld b,a
        ld a,(ix+1)
        cp b
        jr c,.look
        call rectclip
        call deskdraw
        jp .out
.look:  call entryrect          ; EX0, EX1, EY0, EY1; C = the part
        ld a,(ix+7)
        ld hl,EY0
        cp (hl)
        jr nc,.y0
        ld a,(hl)
.y0:    ld b,a                  ; B = top of the overlap
        ld a,(ix+6)
        ld hl,EY1
        cp (hl)
        jr c,.y1
        ld a,(hl)
.y1:    ld c,a                  ; C = its bottom
        ld a,b
        cp c
        jp nc,.miss
        ld l,(ix+2)
        ld h,(ix+3)
        ld de,(EX0)
        call umax
        push hl
        ld l,(ix+4)
        ld h,(ix+5)
        ld de,(EX1)
        call umin
        pop de                  ; DE = left, HL = right
        push hl
        or a
        sbc hl,de
        pop hl
        jp z,.miss
        jp c,.miss
        push bc                 ; y1, y0 of the overlap
        push hl                 ; right
        push de                 ; left
        ld iy,0
        add iy,sp               ; +0 left, +2 right, +4 y1, +5 y0
        push ix
        push iy
        ld a,(ix+1)
        call drawentry
        pop iy
        pop ix
        ld l,(ix+2)             ; above
        ld h,(ix+3)
        ld e,(ix+4)
        ld d,(ix+5)
        ld b,(ix+7)
        ld c,(iy+5)
        call .rest
        ld l,(ix+2)             ; below
        ld h,(ix+3)
        ld e,(ix+4)
        ld d,(ix+5)
        ld b,(iy+4)
        ld c,(ix+6)
        call .rest
        ld l,(ix+2)             ; left
        ld h,(ix+3)
        ld e,(iy+0)
        ld d,(iy+1)
        ld b,(iy+5)
        ld c,(iy+4)
        call .rest
        ld l,(iy+2)             ; right
        ld h,(iy+3)
        ld e,(ix+4)
        ld d,(ix+5)
        ld b,(iy+5)
        ld c,(iy+4)
        call .rest
        pop hl
        pop hl
        pop hl
        jr .out
.miss:  inc (ix+1)
        jp .next
.out:   pop af
        pop hl
        pop de
        pop bc
        pop iy
        pop ix
        ret
.rest:  ld a,(ix+1)
        inc a
        jp paint

; the frame at IX: its rectangle as the clip
rectclip:
        ld l,(ix+2)
        ld h,(ix+3)
        ld (CX0),hl
        ld l,(ix+4)
        ld h,(ix+5)
        ld (CX1),hl
        ld l,(ix+7)
        ld h,0
        add hl,hl
        ld (CY0),hl
        ld l,(ix+6)
        ld h,0
        add hl,hl
        ld (CY1),hl
        ret

; (ix+1) = the entry: its rectangle into EX0.., and C = its part
entryrect:
        ld a,(ix+1)
        ld b,-1
.d:     inc b
        sub 3
        jr nc,.d
        add a,3
        ld c,a                  ; B = place in the list, C = part
        ld e,b
        ld d,0
        ld hl,ZLIST
        add hl,de
        ld a,(hl)
        push ix
        call winrec
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        ld a,(ix+WIN_Y)
        ld b,(ix+WIN_H)
        pop ix
        ld (EX0),hl
        add hl,de
        ld (EX1),hl
        ld (EY0),a
        add a,b
        ld (EY1),a
        ld a,c
        or a
        jr z,edges
        dec a
        jr nz,.below
        ld (EX0),hl             ; right of it: x + w to x + w + 8, from y + 4
        ld de,8
        add hl,de
        ld (EX1),hl
        ld hl,EY0
        ld a,(hl)
        add a,4
        ld (hl),a
        inc hl
        ld a,(hl)
        add a,4
        ld (hl),a
        jr edges
.below: ld hl,(EX0)             ; below it: x + 8 to x + w, four units
        ld de,8
        add hl,de
        ld (EX0),hl
        ld a,(EY1)
        ld (EY0),a
        add a,4
        ld (EY1),a
; EX0.. cut to the screen
edges:  ld hl,(EX0)
        ld de,512
        call umin
        ld (EX0),hl
        ld hl,(EX1)
        ld de,512
        call umin
        ld (EX1),hl
        ld hl,EY0
        call .y
        inc hl
.y:     ld a,(hl)
        cp 193
        ret c
        ld (hl),192
        ret

; A = entry, IY = the overlap: draw that much of it
drawentry:
        push af
        ld l,(iy+0)
        ld h,(iy+1)
        ld (CX0),hl
        ld l,(iy+2)
        ld h,(iy+3)
        ld (CX1),hl
        ld l,(iy+5)
        ld h,0
        add hl,hl
        ld (CY0),hl
        ld l,(iy+4)
        ld h,0
        add hl,hl
        ld (CY1),hl
        pop af
        ld b,-1
.d:     inc b
        sub 3
        jr nc,.d
        add a,3
        or a
        ld a,b
        jr nz,shadow
        ld e,a                  ; the body of the window at place A
        ld d,0
        ld hl,ZLIST
        add hl,de
        ld c,(hl)
        jp drawwin              ; A = place, C = window
shadow: xor a                   ; black where the clip is
        call G_SETCOL
        ld hl,0
        ld (GA),hl
        ld (GA+2),hl
        ld hl,512
        ld (GA+4),hl
        ld hl,192
        ld (GA+6),hl
        jp G_FILL

        MACRO COL c
        ld a,c
        call G_SETCOL
        ENDM
; GA = (WX + dx, WY + dy, WW + dw, h)
        MACRO INWIN ax, ay, aw, ah
        ld hl,(WX)
        ld de,ax
        add hl,de
        ld (GA),hl
        ld a,(WY)
        add a,ay
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,(WW)
        ld de,aw
        add hl,de
        ld (GA+4),hl
        ld hl,ah
        ld (GA+6),hl
        ENDM

; A = place in the list (0 = front), C = window: chrome and contents, inside the clip
drawwin:ld (WNUM),a
        ld a,c
        push af
        call winrec
        ld (CUR),ix
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld (WX),hl
        ld a,(ix+WIN_Y)
        ld (WY),a
        ld a,(ix+WIN_H)
        ld (WH),a
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld (WW),hl
        COL 15
        call ga_body
        call G_FILL
        COL 0
        call ga_body
        call G_FRAME
        ld a,(WNUM)
        or a
        jp nz,.title
        COL 6                   ; the front window: stripes and a close box
        INWIN 2, 1, -4, 10
        call G_FILL
        COL 5
        ld a,(WY)
        ld l,a
        ld h,0
        add hl,hl
        ld de,6
        add hl,de
        ld b,4
.str:   push bc
        push hl
        ld (GA+2),hl
        ld hl,(WX)
        ld de,8
        add hl,de
        ld (GA),hl
        ld hl,(WW)
        ld de,-16
        add hl,de
        ld (GA+4),hl
        ld hl,1
        ld (GA+6),hl
        call G_FILLN
        pop hl
        ld de,4
        add hl,de
        pop bc
        djnz .str
        COL 6
        call ga_close
        ld hl,(GA)              ; a margin clear of the stripes, in the title's colour
        ld de,-4
        add hl,de
        ld (GA),hl
        ld hl,24
        ld (GA+4),hl
        ld hl,GA+2
        dec (hl)
        ld hl,8
        ld (GA+6),hl
        call G_FILL
        COL 15
        call ga_close
        call G_FILL
        COL 0
        call ga_close
        call G_FRAME
        COL 6                   ; the zoom box, its partner at the right, with a small box in its corner
        call ga_zoom
        ld hl,(GA)
        ld de,-4
        add hl,de
        ld (GA),hl
        ld hl,24
        ld (GA+4),hl
        ld hl,GA+2
        dec (hl)
        ld hl,8
        ld (GA+6),hl
        call G_FILL
        COL 15
        call ga_zoom
        call G_FILL
        COL 0
        call ga_zoom
        call G_FRAME
        COL 0
        call ga_zoom
        ld hl,9
        ld (GA+4),hl
        ld hl,4
        ld (GA+6),hl
        call G_FRAME
.title: ld ix,(CUR)
        ld l,(ix+WIN_TTL)
        ld h,(ix+WIN_TTL+1)
        ld (GA+4),hl
        ld a,(ix+WIN_LEN)
        ld (GA+6),a
        call G_TEXTW            ; HL = its width
        ex de,hl
        ld hl,CX0               ; the title's space: clear of the close box and the frame
        push de
        ld de,SAVEC
        ld bc,8
        ldir
        ld hl,(WX)
        ld de,4
        ld a,(WNUM)
        or a
        jr nz,.l4
        ld de,32
.l4:    add hl,de
        ld (TLEFT),hl
        ld de,(CX0)
        call umax
        ld (CX0),hl
        ld hl,(WX)
        ld de,(WW)
        add hl,de
        ld de,-4
        ld a,(WNUM)
        or a
        jr nz,.r4
        ld de,-32
.r4:    add hl,de
        ld de,(CX1)
        call umin
        ld (CX1),hl
        ld de,(CX0)
        or a
        sbc hl,de
        jr nc,.room
        ld (CX1),de             ; none of it shows
.room:  pop hl                  ; the width
        push hl
        ex de,hl
        ld hl,(WW)
        or a
        sbc hl,de
        sra h
        rr l
        ld de,(WX)
        add hl,de               ; HL = the title's x, centred
        ld de,(TLEFT)
        ex de,hl
        ld bc,8
        add hl,bc               ; the leftmost it may start
        ex de,hl
        push de
        push hl
        or a
        sbc hl,de               ; (both from the window: compare signed by the difference)
        bit 7,h
        pop hl
        pop de
        jr z,.fits
        ex de,hl
.fits:  pop de                  ; DE = its width
        push hl
        ld a,(WNUM)
        or a
        jr nz,.plain
        push de
        COL 6
        pop de
        pop hl
        push hl
        ld bc,-8
        add hl,bc
        ld (GA),hl
        ex de,hl
        ld bc,16
        add hl,bc
        ld (GA+4),hl
        ld a,(WY)
        inc a
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,10
        ld (GA+6),hl
        call G_FILL
        ld a,2
        jr .pair
.plain: xor a
.pair:  call G_SETPAIR
        pop hl
        ld (GA),hl
        ld a,(WY)
        add a,2
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld ix,(CUR)
        ld l,(ix+WIN_TTL)
        ld h,(ix+WIN_TTL+1)
        ld (GA+4),hl
        ld a,(ix+WIN_LEN)
        ld (GA+6),a
        call G_TEXT
        ld hl,SAVEC
        ld de,CX0
        ld bc,8
        ldir
        COL 0
        INWIN 0, 11, 0, 1
        ld hl,(GA+2)            ; the line under the title: one line
        add hl,hl
        ld (GA+2),hl
        call G_FILLN
        ; the contents: the program draws, clipped to the inside
        ld hl,CX0
        ld de,SAVEC
        ld bc,8
        ldir
        ld hl,(WX)
        inc hl
        inc hl
        ld de,(CX0)
        call umax
        ld (CX0),hl
        ld hl,(WX)
        ld de,(WW)
        add hl,de
        dec hl
        dec hl
        ld de,(CX1)
        call umin
        ld (CX1),hl
        ld a,(WY)
        add a,12
        ld l,a
        ld h,0
        add hl,hl
        ld de,(CY0)
        call umax
        ld (CY0),hl
        ld a,(WY)
        ld hl,WH
        add a,(hl)
        dec a
        ld l,a
        ld h,0
        add hl,hl
        ld de,(CY1)
        call umin
        ld (CY1),hl
        ld hl,(CX0)
        ld de,(CX1)
        or a
        sbc hl,de
        jr nc,.nocontent
        ld hl,(CY0)
        ld de,(CY1)
        or a
        sbc hl,de
        jr nc,.nocontent
        pop af
        push af
        call mapprog            ; (window n is program n)
        pop af
        push af
        call winrec
        ld hl,INDRAW
        ld (hl),1
        ld hl,$8003
        call callprog
        xor a
        ld (INDRAW),a
.nocontent:
        ld hl,SAVEC
        ld de,CX0
        ld bc,8
        ldir
        pop af
        call winrec             ; the grow box, over the contents
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld (WX),hl
        ld a,(ix+WIN_Y)
        ld (WY),a
        ld a,(ix+WIN_H)
        ld (WH),a
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld (WW),hl
        ld a,(WNUM)
        or a
        ret nz
        COL 15
        call ga_grow
        call G_FILL
        COL 0
        call ga_grow
        call G_FRAME
        ld bc,$0201             ; a small square, and a larger one over its corner
        ld de,$0603
        call .sq
        COL 15
        ld bc,$0402
        ld de,$0603
        call .in
        call G_FILL
        COL 0
        ld bc,$0402
        ld de,$0603
.sq:    call .in
        jp G_FRAME
; GA = the grow box's corner + (B, C), D wide, E high
.in:    push bc
        push de
        call ga_grow
        pop de
        pop bc
        ld hl,(GA)
        ld a,b
        add a,l
        ld l,a
        jr nc,.i1
        inc h
.i1:    ld (GA),hl
        ld hl,GA+2
        ld a,c
        add a,(hl)
        ld (hl),a
        ld a,d
        ld (GA+4),a
        xor a
        ld (GA+5),a
        ld a,e
        ld (GA+6),a
        ret

ga_body:ld hl,(WX)
        ld (GA),hl
        ld a,(WY)
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,(WW)
        ld (GA+4),hl
        ld a,(WH)
        ld l,a
        ld h,0
        ld (GA+6),hl
        ret
ga_close:
        ld hl,(WX)
        ld de,12
        add hl,de
        ld (GA),hl
        ld a,(WY)
        add a,3
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,16
        ld (GA+4),hl
        ld hl,6
        ld (GA+6),hl
        ret
ga_zoom:call ga_close
        ld hl,(WX)
        ld de,(WW)
        add hl,de
        ld de,-28
        add hl,de
        ld (GA),hl
        ret
ga_grow:ld hl,(WX)
        ld de,(WW)
        add hl,de
        ld de,-12
        add hl,de
        ld (GA),hl
        ld a,(WY)
        ld hl,WH
        add a,(hl)
        sub 6
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld hl,12
        ld (GA+4),hl
        ld hl,6
        ld (GA+6),hl
        ret

; the desktop where the clip is: the pattern, the menu bar, the kernel's line at the bottom when it has one
deskdraw:
        ld hl,0
        ld (GA),hl
        ld hl,8
        ld (GA+2),hl
        ld hl,512
        ld (GA+4),hl
        ld hl,184               ; to the last line
        ld (GA+6),hl
        call G_DESK
        call x_deskicons        ; under every window (src/deskicon.asm)
        ld hl,(CY0)
        ld de,16
        or a
        sbc hl,de
        ret nc
        call barbuild
        COL 4
        call .full
        ld hl,0
        ld (GA+2),hl
        ld hl,8
        ld (GA+6),hl
        call G_FILL
        ld a,3
        call G_SETPAIR
        xor a
.title: push af
        call x_drawtitle
        pop af
        inc a
        ld hl,NTITLE
        cp (hl)
        jr c,.title
        COL 0                   ; the line under the bar, after the text, which paints its whole cell
        call .full
        ld hl,15
        ld (GA+2),hl
        ld hl,1
        ld (GA+6),hl
        call G_FILLN
        ret
.full:  ld hl,0
        ld (GA),hl
        ld hl,512
        ld (GA+4),hl
        ret

; HL = x0, DE = x1, B = y0 (the strip starts at 184 at least), C = y1: the kernel's line there
msgstrip:
        push bc
        push de
        push hl
        ld (CX0),hl
        ld (CX1),de
        ld a,b
        cp 184
        jr nc,.y
        ld a,184
.y:     cp c
        jr nc,.x
        ld l,a
        ld h,0
        add hl,hl
        ld (CY0),hl
        ld l,c
        ld h,0
        add hl,hl
        ld (CY1),hl
        COL 4
        ld hl,0
        ld (GA),hl
        ld hl,184
        ld (GA+2),hl
        ld hl,512
        ld (GA+4),hl
        ld hl,8
        ld (GA+6),hl
        call G_FILL
        ld hl,16
        ld (GA),hl
        ld a,3
        call G_SETPAIR
        ld hl,(MSG)
        ld (GA+4),hl
        ld a,(MSGLEN)
        ld (GA+6),a
        call G_TEXT
.x:     pop hl
        pop de
        pop bc
        ret

; Everything, the painter's way: the desk, then each window back to front, whole. (The tests' reference.)
K_PAINTALL:
        call G_NOCLIP
        call deskdraw
        ld a,(ZCNT)
        call .w
        ld hl,(MSG)             ; the line over everything, then a dialog
        ld a,h
        or l
        jr z,.d
        ld hl,0
        ld de,512
        ld bc,184*256+192
        call msgstrip
.d:     jp x_dlgredraw
.w:     or a
        ret z
        dec a
        push af
        ld b,a                  ; place
        add a,a
        add a,b
        inc a                   ; its shadows
        ld c,2
.s:     push af
        push bc
        ld ix,SHFRAME           ; a frame holding just the entry
        ld (ix+1),a
        call entryrect
        call G_NOCLIP
        ld hl,(EX0)
        ld (CX0),hl
        ld hl,(EX1)
        ld (CX1),hl
        ld a,(EY0)
        ld l,a
        ld h,0
        add hl,hl
        ld (CY0),hl
        ld a,(EY1)
        ld l,a
        ld h,0
        add hl,hl
        ld (CY1),hl
        call shadow
        pop bc
        pop af
        inc a
        dec c
        jr nz,.s
        call G_NOCLIP
        pop af
        push af
        ld e,a
        ld d,0
        ld hl,ZLIST
        add hl,de
        ld c,(hl)
        call drawwin
        pop af
        jr .w
SHFRAME equ $F0E0

; ---- moving and resizing the front window ----------------------------------------------------------------------------
; HL = its new x, E = its new y (already inside the desktop): the chip copies it, then what it uncovered is painted
k_move: push hl
        push de
        call unzoom
        call msgclear           ; (the line must not be copied along)
        call sprites_off
        call dirty
        call flush              ; nothing stale may be copied
        pop de
        pop hl
        ld (NEWX),hl
        ld a,e
        ld (NEWY),a
        ld a,(ZLIST)
        call winrec
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld (OLDX),hl
        ld (GA),hl
        ld a,(ix+WIN_Y)
        ld (OLDY),a
        ld l,a
        ld h,0
        ld (GA+2),hl
        ld l,(ix+WIN_W)
        ld h,(ix+WIN_W+1)
        ld (OLDW),hl
        ld (GA+4),hl
        ld a,(ix+WIN_H)
        ld (OLDH),a
        ld l,a
        ld h,0
        ld (GA+6),hl
        ld hl,(NEWX)
        ld (GA+8),hl
        ld (ix+WIN_X),l
        ld (ix+WIN_X+1),h
        ld a,(NEWY)
        ld (ix+WIN_Y),a
        ld l,a
        ld h,0
        ld (GA+10),hl
        call G_NOCLIP
        call G_COPY
        ; the old place, with its shadow, less the new body: above, below, left, right
        ld hl,(OLDX)            ; old: x0 = OLDX, x1 = OLDX + OLDW + 8, y0 = OLDY, y1 = OLDY + OLDH + 4
        ld de,(OLDW)
        add hl,de
        ld de,8
        add hl,de
        ld (OX1),hl             ; old x1
        ld a,(OLDY)
        ld hl,OLDH
        add a,(hl)
        add a,4
        ld (OY1),a              ; old y1
        ld a,(NEWY)
        ld c,a                  ; above: to the new top
        ld a,(OY1)
        cp c
        jr nc,.a
        ld c,a
.a:     ld a,(OLDY)
        ld b,a
        ld hl,(OLDX)
        ld de,(OX1)
        xor a
        call paint
        ld a,(NEWY)             ; below: from the new bottom
        ld hl,OLDH
        add a,(hl)
        ld b,a
        ld a,(OLDY)
        cp b
        jr c,.b
        ld b,a
.b:     ld a,(OY1)
        ld c,a
        ld hl,(OLDX)
        ld de,(OX1)
        xor a
        call paint
        call .band              ; B, C = the old rows level with the new body
        ld hl,(NEWX)            ; left of it
        ld de,(OX1)
        call umin
        ex de,hl
        ld hl,(OLDX)
        xor a
        call paint
        call .band
        ld hl,(NEWX)            ; right of it
        ld de,(OLDW)
        add hl,de
        ld de,(OLDX)
        call umax
        ld de,(OX1)
        xor a
        call paint
        ; the shadow at the new place
        ld a,(ZLIST)
        call winrec
        jp dwindowshadow
.band:  ld a,(NEWY)
        ld b,a
        ld a,(OLDY)
        cp b
        jr c,.c
        ld b,a
.c:     ld a,(NEWY)
        ld hl,OLDH
        add a,(hl)
        ld c,a
        ld a,(OY1)
        cp c
        ret nc
        ld c,a
        ret

; IX = the front window: paint its two shadow strips
dwindowshadow:
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        add hl,de
        push hl
        ld de,8
        add hl,de
        ex de,hl
        pop hl
        ld a,(ix+WIN_Y)
        ld b,a
        add a,(ix+WIN_H)
        add a,4
        ld c,a
        xor a
        push ix
        call paint
        pop ix
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        add hl,de
        ex de,hl
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld a,(ix+WIN_Y)
        add a,(ix+WIN_H)
        ld b,a
        add a,4
        ld c,a
        xor a
        jp paint

; ---- zoom (API 11) --------------------------------------------------------------------------------------------------
; A = window: HL = its entry in ZOOMT
zoomrec:ld l,a
        add a,a
        add a,l
        add a,a
        add a,ZOOMT&255
        ld l,a
        ld h,ZOOMT/256
        ret
; the front window has been moved or resized: the old place is forgotten. Keeps IX.
unzoom: ld a,(ZLIST)
; the same for window A
unzoomw:call zoomrec
        ld de,4
        add hl,de
        ld (hl),d
        inc hl
        ld (hl),d
        ret
; the front window fills the area below the menu bar; next time, its old place and size
zoom:   ld a,(ZCNT)
        or a
        ret z
        call sprites_off
        call dirty
        ld a,(ZLIST)
        call winrec
        call dwindow            ; what it covered
        ld a,(ZLIST)
        call winrec
        ld a,(ZLIST)
        call zoomrec
        ld d,h
        ld e,l
        ld bc,4
        add hl,bc
        ld a,(hl)
        inc hl
        or (hl)
        jr nz,.back
        ld a,(ix+WIN_H)         ; full, with no old place (saved so): the program's own place and size
        cp 184
        jr nz,.keep
        ld a,(ix+WIN_W+1)
        cp 2
        jr nz,.keep
        ld a,(ZLIST)
        call mapprog
        push ix
        pop de
        ld hl,$800F             ; the header's x, y, h, w: a record's first six bytes
        ld bc,6
        ldir
        call fitwin
        ld a,(ix+WIN_H)         ; a program that asks for all of the area: the box would do nothing
        cp 184
        jr nz,.paint
        ld a,(ix+WIN_W+1)
        cp 2
        jr nz,.paint
        push ix
        pop de
        ld hl,unfull
        ld bc,6
        ldir
        jr .paint
.keep:  push ix                 ; where it is, kept; then all of the area
        pop hl
        ld bc,6
        ldir
        ld (ix+WIN_X),0
        ld (ix+WIN_X+1),0
        ld (ix+WIN_Y),8
        ld (ix+WIN_H),184
        ld (ix+WIN_W),0
        ld (ix+WIN_W+1),2
        jr .paint
.back:  ex de,hl
        push hl
        push ix
        pop de
        ld bc,6
        ldir
        pop hl
        ld de,4
        add hl,de
        ld (hl),d
        inc hl
        ld (hl),d
.paint: ld a,(ZLIST)
        call winrec
        jp dwindow

unfull: dw 32 : db 24, 144 : dw 448     ; x, y, h, w: a full window with nowhere else to go

; D = change in x (signed), E = change in y: move the front window, kept on the desktop
nudge:  ld a,(ZCNT)
        or a
        ret z
        ld a,(ZLIST)
        call winrec
        ld a,e
        rla
        sbc a,a
        ld b,a
        ld c,e                  ; BC = the change in y
        ld l,d
        ld a,d
        rla
        sbc a,a
        ld h,a
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        push hl
        ld l,(ix+WIN_Y)
        ld h,0
        add hl,bc
        ex de,hl
        pop hl
; HL = the x wanted, DE = the y (both signed): the front window goes as near as the desktop allows
moveto: ld a,(ZCNT)
        or a
        ret z
        push de
        push hl
        ld a,(ZLIST)
        call winrec
        pop hl
        bit 7,h
        jr z,.x0
        ld hl,0
.x0:    res 0,l
        push hl
        ld hl,512
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        or a
        sbc hl,de
        ex de,hl
        pop hl
        call umin
        pop de
        bit 7,d
        jr nz,.low
        ld a,d
        or a
        jr nz,.high
        ld a,e
        cp 8
        jr nc,.y0
.low:   ld a,8
        jr .y0
.high:  ld a,255
.y0:    ld e,a
        ld a,192
        sub (ix+WIN_H)
        cp e
        jr nc,.y1
        ld e,a
.y1:    ld a,(ix+WIN_X)
        cp l
        jr nz,.go
        ld a,(ix+WIN_X+1)
        cp h
        jr nz,.go
        ld a,(ix+WIN_Y)
        cp e
        ret z
.go:    jp k_move

; D = change in width, E = change in height (signed)
resize: ld a,(ZCNT)
        or a
        ret z
        ld a,(ZLIST)
        call winrec
        ld a,e
        rla
        sbc a,a
        ld b,a
        ld c,e
        ld l,d
        ld a,d
        rla
        sbc a,a
        ld h,a
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        add hl,de
        push hl
        ld l,(ix+WIN_H)
        ld h,0
        add hl,bc
        ex de,hl
        pop hl
; HL = the width wanted, DE = the height (both signed): the front window takes it as near as the desktop allows
sizeto: ld a,(ZCNT)
        or a
        ret z
        push de
        push hl
        ld a,(ZLIST)
        call winrec
        pop hl
        ld de,96
        bit 7,h
        jr z,.w0
        ld hl,96                ; (left of the window: umax is unsigned)
.w0:    call umax
        res 0,l
        push hl
        ld hl,512
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        or a
        sbc hl,de
        ex de,hl
        pop hl
        call umin
        pop de
        bit 7,d
        jr nz,.low
        ld a,d
        or a
        jr nz,.high
        ld a,e
        cp 24
        jr nc,.h0
.low:   ld a,24
        jr .h0
.high:  ld a,255
.h0:    ld e,a
        ld a,192
        sub (ix+WIN_Y)
        cp e
        jr nc,.h1
        ld e,a
.h1:    ld a,(ix+WIN_W)         ; nothing new: nothing done
        cp l
        jr nz,.new
        ld a,(ix+WIN_W+1)
        cp h
        jr nz,.new
        ld a,(ix+WIN_H)
        cp e
        ret z
.new:   push hl
        push de
        call unzoom
        pop de
        pop hl
        call sprites_off
        ld c,(ix+WIN_W)         ; the old size
        ld b,(ix+WIN_W+1)
        ld (OLDW),bc
        ld a,(ix+WIN_H)
        ld (OLDH),a
        ld (ix+WIN_W),l
        ld (ix+WIN_W+1),h
        ld (ix+WIN_H),e
        call dirty
; only what a change of size can show differently is damaged, so the contents that stay are not painted again (programs
; draw from the top left and do not reflow; one that did would need dwindow here)
        ld l,(ix+WIN_X)
        ld h,(ix+WIN_X+1)
        ld (OLDX),hl
        ld a,(ix+WIN_Y)
        ld (OLDY),a
        ld de,(OLDW)
        add hl,de               ; the old right edge
        push hl
        ld hl,(OLDX)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        add hl,de
        ex de,hl                ; DE = the new one
        pop hl
        push hl
        call umin
        ld (RLO),hl
        pop hl
        call umax
        ld (RHI),hl
        ld a,(ix+WIN_Y)
        ld hl,OLDH
        add a,(hl)
        ld b,a                  ; the old bottom
        ld a,(ix+WIN_Y)
        add a,(ix+WIN_H)        ; the new one
        cp b
        jr c,.b1
        ld c,a
        ld a,b
        ld b,c
.b1:    ld (BLO),a              ; A the lower number, B the higher
        ld a,b
        ld (BHI),a
        ld hl,(RLO)
        ld de,(RHI)
        or a
        sbc hl,de
        jr z,.tall
        ld a,(OLDH)
        cp (ix+WIN_H)
        jr z,.wide
        ld a,(OLDY)             ; both at once (the pointer can): the whole of the larger box, shadow and all
        ld b,a
        ld a,(BHI)
        add a,4
        ld c,a
        ld hl,(RHI)
        ld de,8
        add hl,de
        ex de,hl
        ld hl,(OLDX)
        jp damage
.wide:
        ; wider or narrower: the title (it is centred), and the right edge with its corner and shadow
        ld a,(OLDY)
        ld b,a
        add a,12
        ld c,a
        ld hl,(RLO)
        ld de,-16
        add hl,de
        ex de,hl
        ld hl,(OLDX)
        call damage
        ld a,(OLDY)
        ld b,a
        ld a,(BHI)
        add a,4
        ld c,a
        ld hl,(RHI)
        ld de,8
        add hl,de
        ex de,hl
        ld hl,(RLO)
        push de
        ld de,-16
        add hl,de
        pop de
        jp damage
.tall:  ld a,(BLO)              ; taller or shorter: the bottom edge with its corner and shadow
        sub 8
        ld b,a
        ld a,(BHI)
        add a,4
        ld c,a
        ld hl,(RHI)
        ld de,8
        add hl,de
        ex de,hl
        ld hl,(OLDX)
        jp damage

; carry = a key put by (kpoll) was looked after this turn. They go to the window they were typed to, while it is in front
; with no menu or box; else they are forgotten.
kqtake: ld a,(KQN)
        or a
        ret z
        call kpoll              ; (what is down now goes in behind them)
        ld a,(MENU)
        ld hl,DLG
        or (hl)
        ld hl,DRAG
        or (hl)
        jr nz,.drop
        ld a,(ZCNT)
        or a
        jr z,.drop
        ld a,(ZLIST)
        ld hl,KQWIN
        cp (hl)
        jr nz,.drop
        ld a,(KQ)
        push af
        ld hl,KQ+1
        ld de,KQ
        ld bc,KQMAX-1
        ldir
        ld hl,KQN
        dec (hl)
        call msgclear
        pop af
        ld c,a
        call tokey
        scf
        ret
.drop:  xor a
        ld (KQN),a
        ret

; ---- keys (2a: the stock ports) ----------------------------------------------------------------------------------
keys:   call edmode
        call kqtake             ; typed while the card was waited for: those first, one a turn
        ret c
        call scan               ; A = code, +128 with CAPS SHIFT, 0 = none
        call edkey
        ld c,a
        call krej
        ret z
        ld a,(RAWK)             ; the same key still down with another code: CAPS SHIFT or Ctrl was let go (or
        or a                    ; pressed). Not a new press, and nothing happens until the key is up
        jr z,.new
        ld hl,RAWWAS
        cp (hl)
        jr nz,.new
        ld a,(CODEWAS)
        cp c
        ret nz
.new:   ld a,(RAWK)
        ld (RAWWAS),a
        ld a,c
        ld (CODEWAS),a
        ld hl,LASTKEY
        ld b,(hl)
        ld (hl),a
        or a
        jr nz,.down
        ld (SWALLOW),a
        ret
.down:  ld c,a
        ld a,(SWALLOW)
        or a
        ld a,c
        ret nz
        ld c,a
        ld a,(DLG)              ; a dialog takes every new key
        cp 3
        jr c,.nodlg
        ld a,c
        cp b
        ret z
        jp x_dlgkeys
.nodlg: ld a,(DRAG)             ; a file held: a key gives the drag up
        cp 5
        jp z,x_dragkey
        ld a,c
        cp b
        call nz,msgclear
        ld c,a
        ld a,(MENU)             ; any new key puts a menu away, and does no more
        or a
        jr z,.nomenu
        ld a,c
        cp b
        ret z
        ld a,1                  ; and it does nothing more while it stays down
        ld (SWALLOW),a
        jp x_menuclose
.nomenu:ld a,c
        cp 'a'+128              ; a character or a capital, and the front program wants them all: it is the program's
        jr nc,.cap
        or a
        jp m,.ours
        jr .ask
.cap:   cp 'z'+129
        jp nc,.ours
.ask:   call grabbed
        jr z,.ours
        ld a,c
        cp b
        ret z
        jp tokey
.ours:  ld a,c
        ld de,$FC00             ; -4, 0
        cp '5'+128
        jp z,nudge
        ld de,$0400
        cp '8'+128
        jp z,nudge
        ld de,$0002
        cp '6'+128
        jp z,nudge
        ld de,$00FE
        cp '7'+128
        jp z,nudge
        ld de,$F800             ; width - 8
        cp 'o'
        jp z,resize
        ld de,$0800
        cp 'p'
        jp z,resize
        ld de,$00FC
        cp 'q'
        jp z,resize
        ld de,$0004
        cp 'a'
        jp z,resize
        cp b                    ; the rest act once a press
        ret z
        cp 'c'+128              ; CAPS SHIFT + C: the desk's next colour
        jp z,nexttheme
        cp '1'
        jr nz,.n1
        xor a
        jp k_open
.n1:    cp '2'
        jr nz,.n2
        ld a,1
        jp k_open
.n2:    cp 'x'
        jp z,k_close
        cp '3'
        jr z,openfiles
        cp 'o'+128              ; CAPS SHIFT + O: open a program
        jr z,openfiles
        ld c,a
tokey:  ld a,(ZCNT)
        or a
        ret z
        ld a,(ZLIST)
        push bc
        call mapprog
        ld a,(ZLIST)
        call winrec
        pop bc
        ld a,c
        ld hl,$8006
        jp callprog

; Z = the front window's program has not asked for every key. Keeps C.
grabbed:ld a,(ZCNT)
        or a
        ret z
        push bc
        ld a,(ZLIST)
        call winrec
        pop bc
        ld a,(ix+WIN_GRAB)
        jp plaingrab
; a program's call: A = 1, every plain key is mine while I am in front; 0 gives the shortcuts back
K_GRAB: push af
        ld a,(PWHO)
        call winrec
        pop af
        ld (ix+WIN_GRAB),a
        ret

; a program's call: A = 1, ask me (key 4) before my window closes; 0, close it without asking
K_ASKCLOSE:
        push af
        ld a,(PWHO)
        call winrec
        pop af
        ld (ix+WIN_ASK),a
        ret
; a program's call: my window is closed once my routine has returned
K_CLOSE:ld a,(PWHO)
        inc a
        ld (CLOSEME),a
        ret
closeme:ld a,(CLOSEME)
        or a
        ret z
        dec a
        ld b,a
        xor a
        ld (CLOSEME),a
        ld a,b
        push af
        call winrec
        pop bc                  ; B = the window
        ld a,(ix+WIN_OPEN)
        or a
        ret z
        dec a
        ld a,b
        jr nz,.raise            ; hidden: shown first
        ld a,(ZLIST)
        cp b
        ld a,b
        jr z,.shut
.raise: call k_open             ; (from tick while behind: forward first)
.shut:  jp k_shut

; the window "Programs", and a key that says it was asked for
openfiles:
        ld a,FILESW
        call k_open
        ld c,1
        jr tokey

; a program's call: A = 1, my window is in front; 0, it is not (Z as A)
K_FRONT:ld a,(ZCNT)
        or a
        ret z
        ld a,(ZLIST)
        ld hl,PWHO
        cp (hl)
        ld a,1
        jr z,.yes
        dec a
.yes:   or a
        ret

; A = the key held: a character, +128 with CAPS SHIFT; with SYMBOL SHIFT the sign printed on the key; the PC keys the
; 2068 does not have (punctuation, Delete = 12) from the new-keys registers. 0 = none.
scan:   ld hl,keytab
        ld d,0                  ; the key found
        ld e,0                  ; bit 7 CAPS, bit 0 SYMBOL
        ld b,$FE
.row:   ld a,b
        in a,($FE)
        ld c,5
.bit:   rra
        jr c,.up
        push af
        ld a,(hl)
        cp 1
        jr nz,.nc
        set 7,e
.nc:    cp 2
        jr nz,.ns
        set 0,e
.ns:    cp 3
        jr c,.sh                ; a shift key
        ld d,a
.sh:    pop af
.up:    inc hl
        dec c
        jr nz,.bit
        rlc b
        jr c,.row
        ld a,d
        ld (RAWK),a
        or a
        jr z,newkey
        bit 0,e
        jr z,.plain
        ld hl,symtab
.s:     ld a,(hl)
        inc hl
        or a
        ret z                   ; no sign on that key
        cp d
        ld a,(hl)
        inc hl
        ret z
        jr .s
.plain: ld a,e
        and $80
        or d
        ret
newkey: ld a,(HASKEYS)
        or a
        ret z
        ld a,$21
        call creg
        ld d,12
        and 4                   ; n 10: Delete
        jr z,.nodel
        ld a,d
        ld (RAWK),a
        ret
.nodel:
        ld hl,newtab
        ld a,$22
        call creg
        and $FC                 ; n 18-23
        ld b,8
        or a
        jr nz,.find
        ld a,$23
        call creg
        and $0F                 ; n 24-27
        ld hl,newtab+16
        ld b,4
        or a
        ret z
.find:  rra
        jr c,.got
        inc hl
        inc hl
        djnz .find
        xor a
        ret
.got:   ld a,(hl)
        ld (RAWK),a
        bit 7,e
        jr z,.u
        inc hl
.u:     ld d,(hl)
        ld a,d
        ret
keytab: db 1,"zxcv", "asdfg", "qwert", "12345", "09876", "poiuy", 13,"lkjh", " ",2,"mnb"
symtab: db "1!2@3#4$5%6&7'8(9)0_", "r<t>o;p", 34, "h^j-k+l=z:c?v/b*n,m.", 0
; by bit of $22 (from 16), then $23: each unshifted, shifted
newtab: db 0,0, 0,0, "-_", "=+", "[{", "]}", 92,"|", ";:"
        db 39,34, ",<", ".>", "/?"

; ---- the keys of an editor (K_GRAB 2) -----------------------------------------------------------------------------
; A = 2: the front window's program is an editor and no menu is open. EDARROWS: the arrows are its, not the pointer's.
edmode: call .is
        ld b,0
        cp 2
        jr nz,.set
        ld a,(MHAVE)
        or a
        jr z,.set
        inc b
.set:   ld a,b
        ld (EDARROWS),a
        ret
.is:    ld a,(MENU)
        or a
        ld a,0
        ret nz
        ld a,(HASKEYS)
        or a
        ret z
        ld a,(DLG)              ; a dialog: the arrows are its (with a mouse), as an editor's
        cp 3
        ld a,2
        ret nc
        jp grabbed2

; A = scan's code: the editor's codes put in, and LASTKEY forgotten when a held one is due again
edkey:  ld c,a
        push bc
        call edmode.is
        pop bc
        cp 2
        ld a,c
        jp nz,.none
        ld a,$22
        call creg
        and 2                   ; right Ctrl
        ld b,a
        ld a,c
        or a
        jr z,.new
        ld a,b                  ; Ctrl + a letter
        or a
        ld a,c
        jr z,.rep
        and $7F
        cp "a"
        ld a,c
        jr c,.rep
        and $7F
        cp "z"+1
        ld a,c
        jr nc,.rep
        and $7F
        sub "a"-1
        add a,$C0
        jr .rep
.new:   ld a,(EDARROWS)
        or a
        jr z,.page
        ld a,$20
        call creg
        ld c,16                 ; left, right, up, down
        rra
        jr c,.lr
        inc c
        rra
        jr c,.lr
        inc c
        rra
        jr c,.caps
        inc c
        rra
        jr c,.caps
.page:  ld a,$21
        call creg
        ld c,20
        bit 4,a
        jr nz,.caps
        inc c
        bit 5,a
        jr nz,.caps
        xor a
        jr .none
.lr:    ld a,b                  ; with Ctrl: the line's ends
        or a
        jr z,.caps
        ld a,c
        add a,6
        ld c,a
.caps:  ld a,c                  ; (the key, for RAWK: with or without Ctrl)
        cp 22
        jr c,.raw
        sub 6
.raw:   ld (RAWK),a
        ld a,$FE
        in a,($FE)
        rra
        ld a,c
        jr c,.rep
        or $80
; A = a code: if it is one that repeats and has been held, it acts again (half a second, then 15 a second)
.rep:   ld c,a
        cp 12
        jr z,.can
        cp 176
        jr z,.can
        and $7F
        cp 16
        ld a,c
        jr c,.none
        and $7F
        cp 24
        ld a,c
        jr nc,.none
.can:   ld hl,REPCODE
        cp (hl)
        jr z,.held
        ld (hl),a
        ld hl,(FRAMES)
        ld de,30
        add hl,de
        ld (REPAT),hl
        ret
.held:  ld hl,(FRAMES)
        ld de,(REPAT)
        or a
        sbc hl,de
        ret m
        ld hl,(FRAMES)
        ld de,4
        add hl,de
        ld (REPAT),hl
        ld a,c
        ld hl,LASTKEY
        ld (hl),0
        ret
.none:  ld hl,REPCODE
        ld (hl),0
        ret

; a program's call: where the pointer is from its window's corner, and what is held (api.inc)
K_POINTER:
        ld a,(PWHO)
        call winrec
        ld hl,(PY)
        srl h
        rr l
        ld e,(ix+WIN_Y)
        ld d,0
        or a
        sbc hl,de
        push hl
        ld hl,(PX)
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        or a
        sbc hl,de
        pop de
        ld c,0
        ld a,(BTN)
        or a
        jr z,.caps
        ld a,(PWHO)
        inc a
        ld b,a
        ld a,(PDRAG)
        cp b
        jr nz,.caps
        inc c
.caps:  ld a,$FE
        in a,($FE)
        rra
        ld a,c
        ret c
        or 2
        ret

; ---- the programs' turn ---------------------------------------------------------------------------------------------
ticks:  ld a,(FRAMES)
        ld hl,TSEEN
        ld b,(hl)
        ld (hl),a
        sub b
        ld hl,TICKS
        add a,(hl)
        ld c,0
.s:     cp 60
        jr c,.r
        sub 60
        inc c
        jr .s
.r:     ld (hl),a
        ld a,c
        ld (SECS),a
        call autosave
        xor a
.p:     push af
        call winrec             ; (window n is program n)
        ld a,(ix+WIN_OPEN)
        or a
        jr z,.n
        pop af
        push af
        call mapprog
        pop af
        push af
        call winrec
        ld a,(SECS)
        ld hl,$8009
        call callprog
.n:     pop af
        inc a
        cp NWIN
        jr c,.p
        ret

        INCLUDE "draw.asm"
        INCLUDE "card.asm"
        INCLUDE "settings.asm"
        INCLUDE "pointer.asm"
        INCLUDE "sprites.asm"
        INCLUDE "ui.asm"
        INCLUDE "dialog.asm"

; HL = a number: five digits at DE
K_NUM:  ld bc,-10000
        call .d
        ld bc,-1000
        call .d
        ld bc,-100
        call .d
        ld bc,-10
        call .d
        ld bc,-1
.d:     ld a,'0'-1
.l:     inc a
        add hl,bc
        jr c,.l
        sbc hl,bc
        ld (de),a
        inc de
        ret
; a program's call: it is busy, not stuck. Keeps every register.
K_FRAMES:
        ld hl,(FRAMES)
        ret
K_BUSY: push af
        xor a
        ld (BRKN),a
        pop af
        ret

; a program's call, from draw: B to C = the screen's y units being painted, HL to DE = the screen's x (API 13)
K_PAINTING:
        ld de,(CX1)
        ld hl,(CY0)
        srl h
        rr l
        ld b,l
        ld hl,(CY1)
        inc hl
        srl h
        rr l
        ld c,l
        ld hl,(CX0)
        ret
        ASSERT $ <= $4000       ; resident, part 1: slots 0 and 1. Slot 2 is the overlays' window
        DISPLAY "resident 1: ", /D, $4000-$, " bytes free"

        org $6000               ; resident, part 2: up to the printing buffer
        INCLUDE "overlay.asm"
        INCLUDE "api7.asm"
        INCLUDE "boardmenu.asm"
        INCLUDE "held.asm"
        ASSERT $ <= PRBUF
        DISPLAY "resident 2: ", /D, PRBUF-$, " bytes free"

        org $7000               ; resident, part 3: the rest of slot 3
        INCLUDE "load.asm"
        INCLUDE "banks.asm"
        INCLUDE "picres.asm"
        ASSERT $ <= PAGES
        DISPLAY "resident 3: ", /D, PAGES-$, " bytes free"
        ASSERT (PAGES&255) == 0 && PAGES+NWIN*NPAGE <= $8000

; ---- the overlays: SYS is at its own address (bank 2); the others are assembled for $4000 and laid after the kernel
        org $4000
        MODULE sys
        INCLUDE "boot.asm"
        INCLUDE "cfg.asm"
        INCLUDE "menu.asm"
        INCLUDE "files.asm"
        INCLUDE "deskicon.asm"
        ENDMODULE
        ASSERT $ <= $6000
        DISPLAY "overlay SYS: ", /D, $6000-$, " bytes free"

        org $8000
        DISP $4000
        MODULE box
        INCLUDE "filedlg.asm"
        INCLUDE "boxui.asm"
        ENDMODULE
        ASSERT $ <= $6000
        DISPLAY "overlay BOX: ", /D, $6000-$, " bytes free"
        ENT

        org $A000
        DISP $4000
        INCLUDE "print.asm"
        ASSERT $ <= $6000
        DISPLAY "overlay PRINT: ", /D, $6000-$, " bytes free"
        ENT

        org $C000
        DISP $4000
        INCLUDE "pic.asm"
        ASSERT $ <= $6000
        DISPLAY "overlay PICT: ", /D, $6000-$, " bytes free"
        ENT
        org $E000
        DISP $4000
        MODULE txt
        INCLUDE "txt.asm"
        ENDMODULE
        ASSERT $ <= $6000
        DISPLAY "overlay TXT: ", /D, $6000-$, " bytes free"
        ENT
        SAVEBIN "build/desk/kernel.bin",0,$10000        ; banks 0-7
