# Writing a program for the desktop

`src/api.inc` is the whole interface; `programs/counter.asm` is a complete program. Needs `sjasmplus` and `node`.
A `.LGP` file may carry its icon and name for the "Programs" window: `docs/LAUNCHER.md` (`tools/lgp.mjs`).

    node tools/run-program.mjs programs/counter.asm        # build, boot in the lab, build/program.png
    node tools/run-program.mjs mine.asm bbb                # the same, typing bbb into it

- The kernel calls your four routines and you return quickly; nothing else runs until you do. A long job is done in
  pieces, one piece each `tick`.
- `draw` paints your window's contents from the record in IX. It may be called for any part, at any time, and for part of
  the window only (drawing is clipped): paint the same picture every time and change nothing.
- To show a change, call `K_INVWIN` with the part that changed; `draw` follows.
- Keys arrive only while your window is in front.
- CAPS SHIFT + SPACE held for a second stops a program that does not return (it starts afresh).
- `K_LOAD` and `K_SAVE` read and write whole files on the card (8.3 names). They wait for the card, so keep files small.
- `G_IMAGE` puts pixels from your memory in your window (call it from `draw`); `G_SHAPE` and `K_SPRITE` give you hardware
  sprites. The kernel shows them only while your window is in front and only inside it: place them every `tick`.
  `programs/showpiece.asm` uses all three.
- The lab is not the board. Loading a program from the SD card is not built yet: for now a program is built into the set.

## Later calls (API 4-6; `src/api.inc` has the registers)
- **A program on the card:** `NAME.LGP` is the image as at `$8000` (`docs/LOADING.md`). `K_DIR` lists the card's files, `K_RUN`
  opens a program once your routine has returned.
- **Clicks** (header says API 5 or more): key code 2 arrives for a click inside your front window; `K_MOUSE` gives where.
- **Keyboard** (API 6): characters arrive (+128 with CAPS SHIFT), SYMBOL SHIFT gives the key's sign, Delete is 12.
  `K_GRAB` with A=1 sends you every plain key while you are in front.
- Draw from your window's record, not at fixed screen places: windows move.

## Menus, title, clipboard, fonts (API 7; say `db "LG", API_VER` in the header)
`tests/fixtures/api7.asm` uses every call. Addresses and registers: `src/api.inc`.

**Menus.** Give the block in `init`, IX being your window record; it must stay in your memory (`$8000-$DFFF`):

        ld hl,menus : call K_MENU              ; HL = 0 takes them away
    menus:  db 2                               ; 1-5 menus (4 before API 16)
            db 4,"File" : db 3                 ; title (up to 15 letters), how many items (1-18)
            db 1,0,3,"New"                     ; code 1-255, flags (1 greyed, 2 ticked), length (up to 31), label
            db 0,0,0                           ; a dividing line
            db 2,1,4,"Save"                    ; greyed
            db 4,"Edit" : db 1
            db 3,0,3,"Cut"
    key:    cp 3                               ; an item was chosen
            jr nz,.not
            call K_MENUSEL                     ; A = its code

"Close window" and "Return to desktop" are added to the first menu by the kernel. Return to desktop hides your window and
you are not told: your `tick` goes on, `K_INVWIN` does nothing and `K_FRONT` says no, as for a covered window
(`docs/MENUS.md`). Draw nothing but through `draw`, or when `K_FRONT` says yes. To grey or tick, change the block: it is read each time a menu
opens. If you change a menu's title, call `K_MENU` again. Shortcuts are yours (`K_GRAB`; CAPS SHIFT letters come as +128).

**Title.** `K_TITLE` with IX = your record and HL = a zero-ended string (31 characters are kept).

**Clipboard.** `K_CLIPPUT` (HL, BC) replaces it; 4096 bytes are kept. `K_CLIPGET` (HL = buffer, BC = its size) gives BC =
bytes copied, 0 = empty. One clipboard, shared by all programs, lost at a restart. Plain bytes: what they mean is yours.

**Text in sizes and styles.** As `G_TEXT`: `GA` x, y, string, count, then `ld a,font : call G_FTEXT` (HL = x after the last
letter). `G_FTEXTW` with the same A and `GA` string and count gives the width. Font = size 0-3 + `F_BOLD`, `F_ULINE`,
`F_ITALIC`, `F_INVERSE`, `F_BARE`. `G_SETPAIR` does not apply; your `G_SETCOL` colour is kept. 255 letters a call at most.

| Size | Lines (`GA y` units) | Space | Gap after a letter | Underline: rows | Italic: left of the pen at the foot, right at the top |
|---|---|---|---|---|---|
| 0 | 12 (6) | 4 | 1 | 11 | 0, 2 |
| 1 | 16 (8) | 5 | 1 | 13 | 1, 2 |
| 2 | 24 (12) | 7 | 2 | 20-21 | 1, 4 |
| 3 | 32 (16) | 9 | 2 | 28-29 | 2, 5 |

- Faces: Terminus 12x6, 16, 24x12, 32x16 (OFL). A letter's advance is its ink's width plus the gap. Size 0 has no bold
  face: it is the regular one doubled one pixel to the right (1 wider). Codes outside 32-126 draw as a space.
- Italic: row r (from 0) of a letter H lines high is moved ((H-1-r) / 4) - (H / 16) pixels right, whole numbers. It does
  not change the width, so a letter's tip can hang over its neighbour; paper painted later cuts it.
- Without `F_BARE` the paper (white, or blue when inverse) is filled over exactly the width; then the ink. For a line of
  mixed styles: fill the line yourself (`G_FILL` white, and blue behind a selection), then draw every run with `F_BARE`
  (add `F_INVERSE` for white ink), left to right. Widths add up: width("ab") = width("a") + width("b") in one style.
- Speed (lab, 8x): about 25-30 ms for a full line at sizes 0-2. Repaint only the lines that changed (`K_INVWIN`): a
  line wholly outside what is being painted costs almost nothing. Not yet measured on the board.
- The glyphs are in command banks 14-17 of the set (`tools/ffonts.mjs`), so the set is needed whole.

**Faces (API 16).** `ld e,face : ld a,font : call G_XTEXT` draws in serif, sans or typewriter letters, outlined or
shadowed (`FACE_*`); `G_XTEXTW` and `K_WIDTHS` measure them: `API16.md`.

## Dragging, editor keys (API 8)
**Dragging.** A click still arrives as key 2. From `tick`, `K_POINTER` gives HL = x, DE = y (units, signed) from your
window's corner, A bit 0 = the button is still held since it went down inside your window, bit 1 = CAPS SHIFT.

**Editor keys.** `K_GRAB` with A = 2 is A = 1 plus: Page Up / Down (`KEY_PGUP`, `KEY_PGDN`), right Ctrl + a letter
(`KEY_CTRL` + 1 to 26), and, **only when a mouse is there**, the arrows (`KEY_LEFT`.. `KEY_DOWN`; with right Ctrl left and
right are `KEY_HOME`, `KEY_END`). Each is +128 with CAPS SHIFT; the arrows, pages and Delete repeat when held. While your
window is in front and no menu is open the arrows then do not move the pointer. Without a mouse they move it as always.

## Closing, streaming files, printing (API 9)
**Ask before closing.** `K_ASKCLOSE` with IX = your record and A = 1: the close box and "Close window" then do not close
the window but give `key` A = 4 (`KEY_CLOSE`). Ask what you like, then `K_CLOSE` (IX = your record) closes it. Call
`K_ASKCLOSE` with A = 0 when there is nothing to lose. `programs/notepad.asm` is the example.

**A file written in pieces.** `K_WOPEN` (HL = name), `K_WRITE` (HL, BC; as often as you like), `K_WCLOSE`; carry = failed.
One at a time, all within one call of your program: a file left open is dropped.

**Printing (API 15).** A program lays out its own lines and hands them over; the kernel writes PostScript. All in one call of
your routine (the file is as `K_WOPEN`'s). `K_PRSTART` (HL = name, A = 0 Letter, 1 A4); then for each line `K_PRLINE` with
HL = `dw baseline : db runs`, each run `dw x, dw width : db font, count : characters`; `K_PRPAGE` between pages; `K_PREND`.
Lengths are points: x from the left margin (72), the baseline from the top of the paper. The font is `G_FTEXT`'s byte (12,
16, 24, 32 point Helvetica; bold, italic, underline). Each run is stretched or squeezed to its width, so what you measured
with your screen's letters is where it prints. BREAK/Esc held: the call gives carry with A = 1, the new file is dropped and
an older one stays; stop there. With nothing begun (no
`K_PRSTART`, or its file gone), `K_PRLINE`, `K_PRPAGE` and `K_PREND` give carry with A = 0. `K_PRINT` (API 9-14) is gone:
it gives carry.

**PostScript of your own (API 17).** `K_PRFLUSH` (`$01F6`) writes to the file what the printing has buffered so far;
then `K_WRITE` adds your own PostScript (Write does this for pictures), and `K_PRLINE` goes on after it. Carry as
`K_PRLINE`. The page's prolog defines `PH` (the paper's height) and `M` (the left margin).

**Long work (API 14).** A routine that runs for a second while BREAK/Esc is held is taken to be stuck. `K_BUSY` says it is
not: call it only at the end of a piece (256 characters, 128 lines) of a loop that is certain to end, never inside
`K_MOVE`. For a file read or written in pieces, call it after each piece in your own loop.

**Painting less.** In `draw`, `K_PAINTING` gives B = the first `GA y` unit of the screen being painted, C = the one after
the last: skip what lies outside (your window's y is `IX+WIN_Y`).

## Reading a file in pieces, and bigger programs (API 12)
`K_ROPEN` (HL = name), `K_READ` (DE = buffer, BC = how many; BC = bytes read, fewer only at the end; carry = failed),
`K_RCLOSE`. As with writing: one file at a time, all within one call of your program, no other card call between
(while a file is open `K_ROPEN`, `K_WOPEN`, `K_LOAD`, `K_SAVE`, `K_DIR`, `K_DELETE`, `K_FREE` and `K_FCOPY` give carry).

**Taking pages while running (API 15).** `K_PGTAKE` (A = how many) adds data pages, zeros, after those you have: A = the
first one's number; carry = more than 32 pages in all or not enough memory, and nothing is taken. `K_PGGIVE` (A = how
many) gives back the last ones, down to those you were loaded with, and shows your own code at `$A000` again (`K_PGTAKE`
leaves slot 5 as it was). Call both from below `$A000`. Closing frees all.

**Pages** (`docs/LOADING.md`: the `LX` header and file). `K_BANK` with A = a page shows it at `$A000-$BFFF` until your
routine returns; A = 255 shows your own code there again. Call it from code below `$A000`. Every call of your routines
starts with your own code there, so what the kernel reads later (menu blocks, dialog blocks and their strings) must not
be in a page: keep it below `$A000`, in your data, or in your base code.

`K_MOVE` with HL = `db from page : dw from : db to page : dw to : dw length` copies by DMA. Each end is a page and an
offset in it (0-8191), the length running on into the following pages, or `PG_MINE` and an address `$8000-$DFFF` (your
own code and data, whatever `$A000` shows). Overlapping copies are right. Carry = refused, nothing moved.

## Files and documents (API 18; `src/api.inc`; tested by `tests/filecalls.mjs`, `tests/fixtures/doc.asm`)
| Call | In | Out |
|---|---|---|
| `K_DELETE` `$01F9` | HL = name | carry = failed |
| `K_FREE` `$01FC` | | DE:HL = bytes free (DE the high word); carry = failed |
| `K_FCOPY` `$01FF` | HL = from, DE = to | carry = failed |
| `K_RUNDOC` `$0202` | HL = program, DE = document | |
| `K_DOCGET` `$0205` | HL = 13-byte buffer | the name, zero ended; carry = none waiting |

**The card calls.** After carry, A says why: `CARD_REFUSED` 0 (the kernel said no: a file of yours is open, from = to, no
storage, or the file came short or long), `CARD_NONE` 1, `CARD_NOFILE` 2, `CARD_BADNAME` 3, `CARD_FULL` 4 (also the
board's answer for a source over 16 MB), `CARD_READONLY` 5, `CARD_FAILED` 6, `CARD_STATE` 10 (the part's "wrong state"),
`CARD_STOPPED` 128, `CARD_NOANSWER` 129. 129 means the card did not answer for 13 s (60 s while a file is being written) and **the outcome is not known**: the
command may still be done. Say so, and look with `K_DIR` before saying more. They wait for the card and change every
register.

- `K_FCOPY` copies through two handles, 256 bytes at a time, and **replaces an existing "to" without asking**: look with
  `K_DIR` and ask first. **"to" is always whole**: the old file or the new one (with no old one, the new one or none);
  "from" is never written. Names are
  compared without regard to case. It calls `K_BUSY` itself, so a long file is not taken for a stuck program; BREAK/Esc
  held stops the copy (`CARD_STOPPED`), and you carry on.
- **Rename** is `K_FCOPY`, then `K_DELETE` of the old name only if the copy gave no carry.
- `K_FREE` may answer low on FAT16 while the card is still being counted, and stops at `$FFFFFE00` on the board.

**Opening with a document.** `K_RUNDOC` is `K_RUN` plus a name (up to 12 letters; an empty one makes it `K_RUN`). Both
names are copied at once. It is done when your routine has returned, and not while a box is asked for or up (so you may
`K_CLOSE` yourself with it). The last of `K_RUN` / `K_RUNDOC` wins. Refused (no file, no memory, no window): the line at
the bottom says why, and the document is forgotten.

**Taking one.** A program that takes documents (header API 18 or more; others are only opened or raised) does two things:

        ; in init: started with a document?
                ld hl,docname           ; 13 bytes
                call K_DOCGET           ; carry = no: start as usual
        ; in key:
                cp KEY_DOC              ; a document for me, already open and now in front
                jr z,newdoc             ; call K_DOCGET first, at once, and keep the name; then ask about unsaved changes
                                        ; as your Open does, and load

`K_DOCGET` gives it once. There is one buffer for all programs: take it before doing anything else, and never call
`K_RUNDOC` first. `KEY_DOC` does not come while a box of yours (your "save?" question, a file box) is up: the kernel
holds `K_RUNDOC` until the box is gone. It can come again before you have acted on the last one: keep the newer name.
Do your loading through the code your Open uses (in `init` the window is not yet on the screen: a box you ask for there
opens once it is).

**Notepad, Write and Paint take documents** (`tests/docopen.mjs`): the name is put in capitals; it is loaded at the
program's next idle turn (after any box of its own; Write first ends a header or footer being typed), with the same
question about changes and the same messages as Open. A failed load leaves the old text and its name (Paint: a file cut
short leaves an unnamed picture, as its Open does). Given as a document only, a Write file or a `.PNT` is refused by
Notepad ("Not a text file") and a `.PNT` by Write ("Not a Write file"): saved as text it would be spoilt.

An empty autosave copy (`.ASV`, `.AS2`-`.AS9`) is not loaded by Write, as a document or by Open: it says "That copy is
empty: text kept". This is what Save leaves of the copy when that copy was the document waiting.

## Coming to the front (API 20)
`K_FRONT` gives A = 1 while your window is the front one, 0 (Z) while it is not; a menu or a box does not change it. To
notice coming to the front, call it every `tick` and compare with the last answer. Files and "Programs" look at the card
again then (`programs/files-mgr.asm`, `check`: the list is painted only if something differs).

## Dragging to the Trash (API 21; `docs/DESKTOP.md`)
`K_DRAG` while the button that went down inside your front window is still held: HL = a 16 x 16 picture, a byte a pixel.
If it is let go on the desktop's Trash your `key` gets `KEY_TRASH`: ask, then delete.

## The file list (`programs/filedlg.inc`)
Open / Save As inside your window, for any editor: `fd_open`, `fd_draw`, `fd_key`, `fd_find`; the head of the file says how.
Since **API 10** the code is in the kernel (`src/filedlg.asm`), so it costs your program no room. It uses the 2K of your
data at `$D800-$DFFF` (`FD_RAM`). `programs/notepad.asm` is the example.

**Also API 10:** `K_ENDINGS` (HL = text, BC = length: CR LF and LF to CR, in place; BC = new length, A = the commonest kind)
and `K_ROOM` (HL = width, C = height: your window at least that size, so a question in it can be seen).

## Dialog boxes (API 11; `tests/fixtures/dialog.asm` uses all of it)
`K_DIALOG` (HL = block) and `K_FILEBOX` only **ask**: the box opens when your routine has returned and the screen is
painted. Then `key` gets `KEY_DIALOG` (5) and `K_DLGSEL` gives the answer. While the box is up nothing of yours runs and
nothing under it is painted. Carry = a box is already asked for or up. Keep the block and its strings in your memory, and
ignore other keys until the answer is in (a click can still arrive before the box opens).

        dw 320                            ; width, 160-496 pixels
        db 2+128 : dw line1, line2        ; 0-4 lines of text; +128 the warning mark
        db 3, 2, 1 : dw dont, cancel, save ; 1-3 buttons left to right, the default (Enter), Cancel (Esc; 255 none)
        db 2                              ; 0-4 items
        db 1, 1 : dw letter               ;   group (0 a check box, else radio buttons of one group), value 0 or 1
        db 1, 0 : dw a4
        db 12 : dw buffer                 ; a text field of up to 12 letters (buffer 13 bytes, zero ended); db 0 = none

**Where the buttons go.** The box lays them out from the right in the order given, so give the action button last,
Cancel just before it, and any third ("Don't save") first: of three, the first stands alone at the left. A question
whose safe answer is Cancel, as before a delete, is given `action, Cancel` with Cancel the default. The answer is the
button's place in your list.

Items and the field are changed in your memory. Without a field, a letter presses the button, or marks the item, whose
label starts with it. A button acts when the pointer is let go on it. A click counts only after the button has been up
for half a second since the box appeared, so a double click never answers; a button's first letter waits the same
way. BREAK held for 3 s while boxes are up closes the program that asked (a hold that has already stopped a program
does not: let go first).

**The file box.** `K_FILEBOX` with A = 0 Open / 1 Save As, HL = extension, DE = the name offered, BC = the file's own
name (Save writes over that one without asking; 0 = none). It uses `FD_RAM` of your data while it is up. The answer is 1
(the name is at `FD_NAME`) or 2 (cancelled). `programs/notepad.asm` is the example. The older `fd_` calls still draw the
list inside your window.

**Windows (API 11).** A window may reach the last screen line and the right edge. The front window has a zoom box at the
right of its title bar; it, or a double click on the title, fills the area below the menu bar, and again puts it back.
Your program sees a change of size.


## Moving what is on the screen (API 13)
`K_SCROLL` (IX = your record; HL = x0, DE = x1, B = y0, C = y1 inside the window, as `K_INVWIN`; A = the y that y0 goes
to) moves that band with the chip's copy. Overlaps are right. x1 may be your width (the frame's columns are the same in
every row, so a band from 0 copies whole bytes; keep x0 and x1 even). Call it from `key` or `tick`, never `draw`.
Carry = not done, nothing moved: your window is not in front, a menu or box is up, the band is not inside the window, the
kernel's line lies over it, or something there still waits to be painted. Then paint it as usual.

What the chip moved is yours to account for: your idea of what each row shows must move with it, and what the move left
behind stays on the screen until you paint it. `programs/notepad.asm` (`shift`, rows of one height) and
`programs/write.asm` (`shift`, rows of different heights) are the examples.

`K_PAINTING` also gives HL to DE, the screen's x being painted. The editors use it to leave their rows alone when only
the scroll bar is painted.

## Pictures, a view for the chip, the pointer in lines (API 14; `programs/paint.asm` uses all of it)
The overlay is `src/pic.asm` (bank 6). **y here is in screen lines** (0-383), not units of two. Registers are in the
source above each call.

| Call | Does |
|---|---|
| `K_POINTERL` | A = 0 the pointer now, 1 where the last press was: HL = x, DE = line, from the window's corner. A bit 0 = button still held, bit 1 = CAPS SHIFT |
| `K_VIEW` | GA = x, y, w, h (whole 8x8 cells): the place `K_VDRAW` draws in. Outside `draw`, carry = may not draw now (not in front, menu or box up, kernel line, repaint waiting) |
| `K_VDRAW` | A = chip command (4 box, 5 pattern box, 7 line, 8 point, 14 circle), E = colour, GA from the view's corner. Clipped by chip window 2, which the kernel shuts when your call returns. From `draw` only 5 may be used, and it is clipped to the view only (not to what is being painted or windows above) |
| `K_PATTERN` | HL = 8 bytes, D = ink, E = paper: the pattern `K_VDRAW` 5 fills with |
| `K_VFLOOD` | A = colour, HL = x, DE = y in the view: the chip's `FILL` of the area of the seed's colour, inside the view. BREAK stops it (carry) |
| `K_BLIT` | a rectangle by DMA between your memory (`BL_MINE`), a video address (`BL_VIDEO`), the screen (`BL_SCREEN`, clipped to the view) and the clipboard or float (`BL_CLIP`, `BL_FLOAT`, source only) |
| `K_PALETTE` | HL = 48 bytes (RGB of entries 0-15) or 0, IX = your record: entries 4-14 are yours while your window is in front |
| `K_PICPUT`, `K_PICINFO` | store a picture as clipboard (slot 0) or float (slot 1); ask its size and palette |

Video memory that is yours to use: banks 12-23 and 36-47 are **Paint's alone**. Banks 48-49 are sprite shapes, 50-61
the menu's save area (and `FILL`'s maps).
