; Write: the ruler (in code page 0): its picture, the pointer on it, and its keys. Markers: 1 the first line's indent,
; 2 the left margin, 3 the right margin, 4 and on the tabs. What is on show while it is being moved is in RED, a copy
; of the paragraph's ruler; letting go (or a key) gives the change to the paragraph, or every paragraph of the selection.
RED:    ds 32
RSEL_:  db 0                    ; the marker being dragged, its place when taken, whether it moved, whether pulled off
ROLD:   dw 0
RMOVED: db 0
RGONE:  db 0
RNEW:   db 0                    ; a tab made by this press
TABBUF: ds 21
RSTEP:  dw 0

; the ruler on show: the one being changed, or the caret's paragraph's
rload:  ld a,(DRAGON)
        cp 3
        ret z
        ld a,(RKEY)
        or a
        ret nz
rtake:  call curpara            ; A = its ruler
        ld (RSHOWN),a
        call currul
        ld hl,CRB
        ld de,RED
        ld bc,32
        ldir
        ret

; drawn by chrome: the ticks, the markers
ruler:  ld ix,(WINP)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld hl,1
        ld c,RULY
        ld b,TY-1-RULY
        ld a,15
        call ui_fill
        ld ix,(WINP)
        ld e,(ix+WIN_W)
        ld d,(ix+WIN_W+1)
        dec de
        dec de
        ld hl,1
        ld c,TY-1
        ld b,1
        ld a,5
        call ui_fill
        call rload
        ld a,5
        call G_SETCOL
        ld hl,0                 ; ticks every 8, long ones every 40
        ld a,0
.t:     push hl
        push af
        ld de,1
        or a
        ld bc,$020F             ; 2 lines high from line 15
        jr nz,.short
        ld bc,$050C
.short: call rfill
        pop af
        inc a
        cp 5
        jr c,.n
        xor a
.n:     pop hl
        ld de,8
        add hl,de
        ex de,hl
        ld hl,(MAXW)
        or a
        sbc hl,de
        ex de,hl
        jr nc,.t
        ; the right margin
        ld c,3
        call mcol
        call mpos
        call upmark
        ld c,2
        call mcol
        call mpos
        call upmark
        ld c,1
        call mcol
        call mpos
        call dnmark
        ld a,(RED+3)
        or a
        ret z
        ld b,a
        ld c,4
.tab:   push bc
        ld a,(RGONE)
        or a
        jr z,.d
        ld a,(RSEL_)
        cp c
        jr z,.skip
.d:     call mcol
        call mpos
        push hl                 ; a T
        ld bc,$0209
        push hl
        ld de,-3
        add hl,de
        ld de,7
        call rfill
        pop hl
        ld bc,$070B
        ld de,2
        call rfill
        pop hl
.skip:  pop bc
        inc c
        djnz .tab
        ret
; C = a marker: its colour (the chosen one blue). Keeps BC.
mcol:   ld a,(RKEY)
        ld b,a
        ld a,(DRAGON)
        cp 3
        jr nz,.k
        ld a,(RSEL_)
        ld b,a
.k:     ld a,b
        cp c
        ld a,0
        jr nz,.s
        ld a,8
.s:     push bc
        call G_SETCOL
        pop bc
        ret
; C = a marker: HL = its place, from the text's left. Keeps BC.
mpos:   ld a,c
        cp 4
        jr nc,.tab
        cp 2
        jr z,.left
        jr nc,.right
        ld hl,(RED+4)
        ld de,(RED+8)
        add hl,de
        ret
.left:  ld hl,(RED+4)
        ret
.right: ld hl,(MAXW)
        ld de,(RED+6)
        or a
        sbc hl,de
        ret nc
        ld hl,0
        ret
.tab:   sub 4
        add a,a
        ld e,a
        ld d,0
        ld hl,RED+12
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ret
; HL = a place: a triangle pointing up (its tip at line 9) / down (from line 1)
upmark: ld bc,$0209
        ld de,1
        call rfill
        ld bc,$020B
        dec hl
        dec hl
        ld de,5
        call rfill
        ld bc,$030D
        dec hl
        dec hl
        ld de,9
        jp rfill
dnmark: ld bc,$0301
        push hl
        ld de,-4
        add hl,de
        ld de,9
        call rfill
        ld bc,$0204
        inc hl
        inc hl
        ld de,5
        call rfill
        ld bc,$0206
        inc hl
        inc hl
        ld de,1
        call rfill
        pop hl
        ret
; HL = a place from the text's left, C = the screen line in the ruler, B = how many, DE = how wide: filled. Keeps HL.
rfill:  push hl
        push de
        ld (GA+4),de
        ld a,b
        ld (GA+6),a
        xor a
        ld (GA+7),a
        ld ix,(WINP)
        ld de,TX
        add hl,de
        ld e,(ix+WIN_X)
        ld d,(ix+WIN_X+1)
        add hl,de
        ld (GA),hl
        ld a,(ix+WIN_Y)
        add a,RULY
        ld l,a
        ld h,0
        add hl,hl
        ld e,c
        ld d,0
        add hl,de
        ld (GA+2),hl
        call G_FILLN
        pop de
        pop hl
        ret

; ---- changing it -----------------------------------------------------------------------------------------------------
; C = a marker, HL = where it is wanted (from the text's left, signed): RED changed. C = the marker (a tab moves).
rset:   ld a,c
        cp 4
        jp nc,tabmove
        cp 2
        jr z,.left
        jr nc,.right
        ld de,(MAXW)            ; the indent: the first line starts between the text's left and near its right
        push hl
        ld hl,-16
        add hl,de
        ex de,hl
        pop hl
        call clamp
        ld de,(RED+4)
        or a
        sbc hl,de
        ld (RED+8),hl
        ret
.left:  push hl
        ld hl,(MAXW)
        ld de,(RED+6)
        or a
        sbc hl,de
        ld de,-16
        add hl,de
        ex de,hl
        pop hl
        call clamp
        ld de,(RED+8)           ; the indent may not take the first line off the left
        ld a,d
        rla
        jr nc,.ok
        push hl
        add hl,de
        bit 7,h
        pop hl
        jr z,.ok
        ld hl,0
        or a
        sbc hl,de
.ok:    ld (RED+4),hl
        ret
.right: ex de,hl                ; DE = the place: the margin is what lies beyond it
        ld hl,(MAXW)
        or a
        sbc hl,de
        push hl
        ld hl,(MAXW)
        ld de,(RED+4)
        or a
        sbc hl,de
        ld de,-16
        add hl,de
        ex de,hl
        pop hl
        call clamp
        ld (RED+6),hl
        ret
; HL (signed) held to 0 .. DE (0 if DE is below it)
clamp:  bit 7,d
        jr z,.d
        ld de,0
.d:     bit 7,h
        jr z,.p
        ld hl,0
.p:     jp umin
; C = a tab's marker, HL = the new place: taken out and put back in its order. C = its marker now.
tabmove:ld de,(MAXW)
        push hl
        ld hl,-4
        add hl,de
        ex de,hl
        pop hl
        call clamp
        ld a,h
        or a
        jr nz,.ok
        ld a,l
        cp 4
        jr nc,.ok
        ld l,4
.ok:    push hl
        ld a,c
        call tabdel
        pop hl
        xor a                   ; (moved onto another: both stay until the button is let go)
        jr tabput
; HL = a place: a tab there, in order (one there already: that one). C = its marker; carry = no room
tabins: ld a,1
tabput: ld (TMERGE),a
        ld (RNV),hl
        ld a,(RED+3)
        ld b,a
        ld c,4
        ld hl,RED+12
        or a
        jr z,.put
.f:     ld e,(hl)
        inc hl
        ld d,(hl)
        dec hl                  ; DE = the tab here
        push hl
        ld hl,(RNV)
        or a
        sbc hl,de
        pop hl
        jr z,.eq
        jr c,.put               ; before this one
        inc hl
        inc hl
        inc c
        djnz .f
        jr .put
.eq:    ld a,(TMERGE)
        or a
        jr z,.put
        or a
        ret
.put:   ld a,(RED+3)            ; HL = its slot, B = the tabs from there on
        cp 10
        ccf
        ret c
        push hl
        push bc
        ld a,b
        or a
        jr z,.nm
        add a,a
        ld c,a
        ld b,0
        add hl,bc
        dec hl                  ; the last byte of them
        ld d,h
        ld e,l
        inc de
        inc de
        lddr
.nm:    pop bc
        pop hl
        ld de,(RNV)
        ld (hl),e
        inc hl
        ld (hl),d
        ld hl,RED+3
        inc (hl)
        or a
        ret
RNV:    dw 0
; HL = a place: Z = a tab is there. Keeps HL, DE.
istab:  push de
        ld a,(RED+3)
        ld b,a
        ld c,4
        or a
        jr z,.no
.l:     push hl
        push bc
        call mpos
        pop bc
        pop de
        push de
        or a
        sbc hl,de
        pop hl
        jr z,.yes
        inc c
        djnz .l
.no:    or 1
.yes:   pop de
        ret
TMERGE: db 0
; two tabs in one place become one
tabmerge:
        ld c,5                  ; C = the marker compared with the one before
.l:     ld a,(RED+3)
        add a,4
        ld b,a
        ld a,c
        cp b
        ret nc
        call mpos
        push hl
        dec c
        call mpos
        inc c
        pop de
        or a
        sbc hl,de
        jr nz,.n
        ld a,c
        push bc
        call tabdel
        pop bc
        jr .l
.n:     inc c
        jr .l
; A = a tab's marker: taken out
tabdel: sub 4
        ld c,a
        ld a,(RED+3)
        dec a
        sub c                   ; how many after it
        ld b,a
        ld a,c
        add a,a
        ld e,a
        ld d,0
        ld hl,RED+12
        add hl,de
        ld a,b
        or a
        jr z,.last
        add a,a
        ld c,a
        ld b,0
        ld d,h
        ld e,l
        inc hl
        inc hl
        ldir
.last:  ld hl,RED+3
        dec (hl)
        ret

; C = the marker changed: RED's values to the paragraphs
rapply: ld a,c
        cp 4
        jr nc,.tabs
        dec a
        ld hl,RED+8
        ld b,8
        jr z,.w
        dec a
        ld hl,RED+4
        ld b,4
        jr z,.w
        ld hl,RED+6
        ld b,6
.w:     ld c,2
        jr .go
.tabs:  ld hl,TABBUF
        ld a,(RED+3)
        ld (hl),a
        ld hl,RED+12
        ld de,TABBUF+1
        ld bc,20
        ldir
        ld hl,TABBUF
        ld bc,$0095             ; (PFLEN bit 7: the count and the tabs, 21 bytes)
.go:    call pfset
        jp setpara

; ---- the pointer -----------------------------------------------------------------------------------------------------
; HL = x, B = y of a press on the ruler
rulclick:
        ld de,-TX
        add hl,de               ; HL = the place
        ld a,b
        cp RULY+4
        ld a,0
        rla                     ; A = 1: the upper half
        ld (.top),a
        push hl
        xor a
        ld (RGONE),a
        ld (RMOVED),a
        ld (RNEW),a
        ld (RKEY),a
        call rtake
        pop hl
        ld a,(.top)
        or a
        jr nz,.upper
        ld a,(RED+3)            ; below: a tab, the left margin, the right
        or a
        jr z,.margins
        ld b,a
        ld c,4
.t:     call near
        jp c,.got
        inc c
        djnz .t
.margins:
        ld c,2
        call near
        jr c,.got
        ld c,3
        call near
        jr c,.got
        bit 7,h                 ; an empty place: a new tab
        ret nz
        ld de,(MAXW)
        or a
        sbc hl,de
        add hl,de
        ret nc
        call snap
        call tabins
        ret c
        ld a,1
        ld (RNEW),a
        ld (RMOVED),a
        jr .got
.upper: ld c,1
        call near
        jr c,.got
        ld c,3
        call near
        ret nc
.got:   ld a,c
        ld (RSEL_),a
        call mpos
        ld (ROLD),hl
        ld a,3
        ld (DRAGON),a
        jp rband
.top:   db 0
; C = a marker, HL = a place: carry = it is within 5 of it. Keeps BC, HL.
near:   push hl
        push bc
        call mpos
        pop bc
        pop de
        push de
        or a
        sbc hl,de
        ld de,5
        add hl,de
        ld a,h
        or a
        ld a,l
        pop hl
        ret nz                  ; (no carry)
        cp 11
        ret
; HL = a place: to the nearest 4
snap:   inc hl
        inc hl
        ld a,l
        and $FC
        ld l,a
        ret
rband:  ld b,RULY
        ld c,TY
        jp ui_band

; the button held on a marker, or let go
rdrag:  call K_POINTER          ; HL = x, DE = y
        rra
        jr nc,.up
        ld a,d
        or a
        jp m,.off
        ld a,e
        cp RULY-6
        jr c,.off
        cp TY+7
        jr nc,.off
        xor a
        jr .o
.off:   ld a,1
.o:     ld b,a                  ; B = pulled off (only a tab can be)
        ld a,(RSEL_)
        cp 4
        jr nc,.istab
        ld b,0
.istab: ld de,-TX
        add hl,de
        call snap
        ex de,hl                ; DE = the place
        ld a,(RGONE)
        cp b
        jr nz,.change
        ld a,(RSEL_)
        ld c,a
        push de
        call mpos
        pop de
        or a
        sbc hl,de
        ret z
        ld a,(RMOVED)           ; (a small shake of a press does not move it)
        or a
        jr nz,.change
        ld hl,(ROLD)
        or a
        sbc hl,de
        ld a,h
        inc a
        cp 2
        jr nc,.change
        ld a,l
        add a,3
        cp 7
        ret c
.change:ld a,b
        ld (RGONE),a
        ld a,1
        ld (RMOVED),a
        ld a,(RSEL_)
        ld c,a
        ex de,hl
        call rset
        ld a,c
        ld (RSEL_),a
        jp rband
.up:    xor a
        ld (DRAGON),a
        ld a,(RMOVED)
        or a
        jr z,.same
        ld a,(RGONE)
        or a
        jr z,.keep
        ld a,(RSEL_)
        call tabdel
        ld a,(RNEW)             ; made and pulled off again: nothing
        or a
        jr nz,.same
.keep:  call tabmerge
        ld a,(RSEL_)
        ld c,a
        xor a
        ld (RGONE),a
        ld (RCOAL),a
        call rapply
.same:  xor a
        ld (RGONE),a
        call rband
        jp update

; a marker that the ruler no longer has: the left margin's
fit:    ld a,(RKEY)
        cp 4
        ret c
        sub 4
        ld hl,RED+3
        cp (hl)
        ret c
        ld a,2
        ld (RKEY),a
        ret
; ---- the keys --------------------------------------------------------------------------------------------------------
; the menu's Ruler keys
c_rkeys:ld a,(RKEY)
        or a
        jr nz,rend
        call rtake
        ld a,2
        ld (RKEY),a
        xor a
        ld (RCOAL),a
        ld hl,m_rkeys
        ld (MSG),hl
        call rband
        jp update
rend:   xor a
        ld (RKEY),a
        ld (RCOAL),a
        ld hl,0
        ld (MSG),hl
        call rband
        jp update
; C = a key while the ruler has them. Carry = taken
rkey:   ld a,c
        cp 3
        jr z,.pass
        cp KEY_CTRL+25          ; Ctrl+Y again, Enter, Esc: done
        jr z,.done
        cp CR
        jr z,.done
        cp 160
        jr z,.done
        cp KEY_UP
        jp z,.prev
        cp "q"
        jp z,.prev
        cp KEY_DOWN
        jp z,.next
        cp "a"
        jp z,.next
        ld hl,-8
        cp KEY_LEFT
        jr z,.move
        cp "o"
        jr z,.move
        ld hl,8
        cp KEY_RIGHT
        jr z,.move
        cp "p"
        jr z,.move
        ld hl,-2                ; with CAPS SHIFT: 2 at a time
        cp KEY_LEFT+128
        jr z,.move
        cp "o"+128
        jr z,.move
        ld hl,2
        cp KEY_RIGHT+128
        jr z,.move
        cp "p"+128
        jr z,.move
        cp "t"
        jp z,.tab
        cp 12
        jp z,.del
        cp 176
        jp z,.del
        push bc
        call rend
        pop bc
.pass:  or a
        ret
.done:  call rend
        scf
        ret
.move:  ld (RSTEP),hl
        ld a,(RKEY)
        ld c,a
        call mpos
        ld de,(RSTEP)
        add hl,de
        ld a,(RKEY)
        cp 4
        jr c,.set1
.over:  call istab              ; a tab is stepped over, never landed on
        jr nz,.clear
        add hl,de
        jr .over
.clear: push hl                 ; (nor where the ruler's end would put it on one)
        ex de,hl
        ld hl,(MAXW)
        ld bc,-4
        add hl,bc
        ex de,hl
        call clamp
        ld bc,4
        ld a,h
        or a
        jr nz,.c4
        ld a,l
        cp 4
        jr nc,.c4
        ld h,b
        ld l,c
.c4:    pop de
        push hl
        or a
        sbc hl,de
        pop hl
        jr z,.set1              ; not clamped
        call istab
        jp z,.full
.set1:  ld a,(RKEY)
        ld c,a
        call rset
        ld a,c
        ld (RKEY),a
.apply: ld a,(RKEY)
        ld c,a
        call rapply
        ld a,1
        ld (RCOAL),a
        ld a,(RKEY)             ; (the marker chosen stays while the paragraph's ruler is read again)
        push af
        call rtake
        pop af
        ld (RKEY),a
        ld c,a
        call fit
        ld hl,m_rkeys
        ld (MSG),hl
        call rband
        call update
        scf
        ret
.prev:  ld b,-1
        jr .step
.next:  ld b,1
; in the order 1 2, the tabs, 3
.step:  ld a,(RED+3)
        add a,3
        ld e,a                  ; E = how many places
        ld a,(RKEY)             ; to its place in that order: 1, 2, the tabs at 3.., the right margin last
        cp 3
        jr c,.p
        jr z,.pr
        dec a
        jr .p
.pr:    ld a,e
.p:     add a,b
        jr nz,.nz
        ld a,e
.nz:    cp e
        jr c,.back
        jr z,.right
        ld a,1
.back:  cp 3
        jr c,.set
        inc a
        jr .set
.right: ld a,3
.set:   ld (RKEY),a
        call rband
        scf
        ret
.tab:   ld a,(RKEY)             ; a new tab 40 past the marker chosen
        ld c,a
        call mpos
        ld de,40
        add hl,de
        call snap
        ld de,(MAXW)
        or a
        sbc hl,de
        add hl,de
        jr nc,.full
        call tabins
        jr c,.full
        ld a,c
        ld (RKEY),a
        jp .apply
.full:  scf
        ret
.del:   ld a,(RKEY)
        cp 4
        jr c,.full
        call tabdel
        ld a,4
        ld (RKEY),a
        call .apply2
        scf
        ret
.apply2:call rapply.tabs
        ld a,1
        ld (RCOAL),a
        call rtake
        call fit
        ld hl,m_rkeys
        ld (MSG),hl
        call rband
        jp update
