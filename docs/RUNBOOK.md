# Runbook: Write towards MacWrite 1.0, then Files (from 2026-12-29)

Commands, keys and traps are in `HANDOFF.md`.

## Rules (owner)
Orchestrate: Sonnet builds; **Opus reviews all code**; a problem not solved after two attempts goes to Opus, then Fable.
Add clear improvements, not a bare port. Test in the lab; commit and push when a stage passes tests and review. Board
tests are the owner's, collected here.

Owner, 2026-12-29: no go-ahead is needed between stages. Run them in order (stage 6 may run beside 2-5).

## Stages
| # | Stage | State |
|---|---|---|
| 1 | Windows to the bottom line, zoom box, dialog boxes (`docs/API11.md`) | built, lab only; Opus reviewed, fixes in |
| 2 | Write: a draggable ruler (margins, first-line indent, tabs), justified text, line spacing 1, 1 1/2, 2. Also Revert to Saved, autosave copy, show paragraph marks and tabs, triple click for a paragraph, drag selected text, shortcuts in menus, About box, a sample document on the card. First: the chip audit (below) | built, lab only; Opus reviewed, fixes in |
| 3 | Long documents, pages and page breaks, headers, footers, page numbers, page view that matches the print (`API7.md`, "Pages"; API 15) | built, lab only; Opus reviewed, fixes in |
| 4 | Find and Change (Write; Find in Notepad) | built, lab only; Opus reviewed, fixes in |
| 5 | Font menu: serif, sans, typewriter; outline and shadow (`API16.md`) | built, lab only; Opus reviewed, fixes in |
| 6 | Paint, its own program, along the lines of MacPaint, in 16 colours: tools, patterns, FatBits, bucket, lines, rectangles, circles, Undo (a second picture copy), mirror drawing, palette editing, its own picture file, copy to the clipboard, print. Its contract first. Built beside stages 2-5, after stage 1 | built (`docs/PAINT.md`), lab only; Opus reviewed, fixes in |
| 7 | Pictures from Paint in Write documents (`API7.md`, "Pictures"; API 17) | built, lab only; Opus reviewed, fixes in |
| 8 | Files: every file on the card in a window; open by kind, duplicate, rename, delete, free space (`FILES.md`; API 18) | built, lab only; Opus reviewed, fixes in (two small launcher points since fixed: Opus reviewed, lab only; on the card, not yet reported on) |

## Before stage 2: room
`MEMORY_PLAN.md` (Opus): kernel overlays, bigger programs, Write restructured. In that order, each reviewed.

## Chip audit (owner: use the chip's features, do not redo them)
Done 2026-12-29: `CHIP_AUDIT.md`. In stage 2, in this order: editors scroll by chip copy; DMA for text moves and
`G_IMAGE`; menu close restores by copy; Write typing copies the line's tail. The font drawing has no chip command that
replaces it: measure before changing. Paint builds on the chip's line, box, circle, fill and copy.

Seen on the board (owner, 2026-12-29, the Paint probe): all five tests passed, `FILL` in mode 5 and DMA video to video among
them. Times on the board: 96K DMA copy 14.7 ms; restore of 448 x 288 a line at a go 23.5 ms (target 30); `FILL` blank view
69.9 ms, snake maze 235.5 ms (the lab showed 43 ms for the maze). Chip version 3, timer ok. So Paint may copy Undo when a
stroke starts.

## Send a build to the card (owner)
    cd ~/Projects/LeapG-Next && node tools/build-desk.mjs
    cd ~/Projects/2068-Hardware-IDE
    node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/card/ROMS/LEAPG/* --to ROMS/LEAPG
    node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/lgp/*.LGP        # to FILES, the c: drive

`COUNTER.LGP`, `COUNTER2.LGP` and `PROBE12.LGP` are no longer shipped. A card that has them keeps them (`fpga-send`
cannot delete): delete them in Files, or in a PC.

## Menus, clean-up and Return to desktop (2026-12-31; send the set and every `.LGP` together)
| # | Do | Good if |
|---|---|---|
| 1 | Start with no `LEAPG.CFG`, and with the old one | no built-in window; with none open the bar is `Leap  View`; nothing hangs |
| 2 | Open a window with no menus (Calculator); open the menus | `Leap  File  View`, no Edit |
| 3 | Leap menu | only "Programs..." and "Return to board menu" |
| 4 | Programs > Harbour | the picture and bouncing balls |
| 5 | Harbour: File > Return to desktop; wait; View > Harbour | no ball left while hidden; it comes back moving |
| 6 | Type in Notepad, Return to desktop, open NOTEPAD from Programs | the same text is there |
| 7 | With it hidden, Leap > Return to board menu | the box names it; Cancel |
| 8 | Restart with a program hidden | it is hidden; View brings it |

## Paint probe (board, before Paint is built)
    cd ~/Projects/LeapG-Next && node tools/probe-paint.mjs
    cd ~/Projects/2068-Hardware-IDE
    node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/card/ROMS/PROBE/* --to ROMS/PROBE

Start "Paint probe" from the board's menu; press a key when test 4 asks. Report the whole final screen. If there is no
report after about 2 minutes, note the border colour (blue 1, red 2, magenta 3, green 4, cyan 5) and reset.
If tests 3 and 4 both fail, trust test 3. "0 cells done" in test 4 is normal.

## Bigger programs check (API 12: `PROBE12.LGP`)
    cd ~/Projects/LeapG-Next && node tools/build-desk.mjs && node tools/probe12.mjs
    cd ~/Projects/2068-Hardware-IDE
    node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/card/ROMS/LEAPG/* --to ROMS/LEAPG
    node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/probe12/PROBE12.LGP

Open `PROBE12` (CAPS SHIFT + O). Wait a few seconds for the window. Close it and open it again (this checks that used
pages come back zeroed). Report the whole window. Good: `ALL PASS`. Lab times in ms, lines 1-7: 29, 117, 3.3, 3.3, 0.7,
220, 5.0 (a time over 4 s wraps). If no window appears after 30 s, hold CAPS SHIFT + SPACE and say so.

Report both windows (first and second opening). Line 6, reading from the card, takes about 2 s on the board (220 ms in the
lab), and the window takes about as long to appear: that is not a fault.

## Chip speed-ups check (API 13; send the set and every `.LGP` together)
1. Open Harbour: its picture is complete, no torn or shifted lines, also after dragging a window across it (the
   first use on the board of DMA from added memory to video).
2. Open, switch and close menus over text in Write: nothing is left behind.
3. Hold the down and up arrows through a long text in Notepad and Write; add and delete lines in the middle.

## Board results
Owner, 2026-12-29: the build with Notepad and Write "looks good"; a window could not be made to reach the bottom of the
screen (stage 1). The tests below were not reported one by one.

## All 1,792K check (lab only so far)
Send the set and every `.LGP`. There is only ever one Paint and one Write, so open them all to get past 512K: Calculator,
Puzzle, Notepad, Harbour, Write, Paint. In Paint draw, Edit > Select all, then Copy. In Write
use File > Paste picture, then save, add a second picture, save, type a letter and File > Revert to Saved.
Good: every program opens, both pictures are whole, Revert works.

## Board tests still to report (send the set and the `.LGP` files first, section 1: all of them changed)
| # | Do | Good if |
|---|---|---|
| 1 | CAPS SHIFT + C, or View > Desk colour | the border changes with the desk |
| 2 | Look at the bottom of the screen | desk to the last line, no white bar |
| 3 | Open NOTEPAD; type quickly | typing keeps up; no crash over a few minutes of use |
| 4 | Drag to select; right Ctrl + C, V, Z | copies, pastes, undoes |
| 5 | Ctrl + A, letting go of Ctrl before A | the text stays selected, no "a" typed |
| 6 | Save, New, Open | the list shows your file; it opens |
| 7 | Save As over an existing file | asks "Replace?" |
| 8 | Change the text, click the close box | asks first |
| 9 | Open WRITE; type a paragraph | typing keeps up |
| 10 | Each size, bold, italic, underline, centre and right | looks right and readable |
| 11 | Scroll a long document; Page Up and Down | speed is acceptable |
| 12 | Save as `.WRI`, close, open | sizes and styles come back |
| 13 | Ctrl + P, then print the `.PS` file from a computer | the page looks like the document |
| 14 | Menus of both programs; Leap and View while one is in front | all open and work |
| 15 | Restart | the windows come back |
| 16 | Save over an existing file in NOTEPAD and in WRITE, then open both again | the new text is there |
| 17 | Open a `.TXT` in WRITE | it opens and reads right |

### Stage 1 (dialog boxes, zoom, full height; send the set and the `.LGP` files again)
| # | Do | Good if |
|---|---|---|
| 18 | Drag a window down and right; size it by its corner | it reaches the last line and the right edge |
| 19 | Click the box at the right of the title bar, twice; then double click the title, twice | fills the screen under the menu bar, then goes back |
| 20 | In NOTEPAD type, click the close box; try each button, and a fast double click on the close box | a centred box; no answer from the double click |
| 21 | Ctrl + O and Save As | a centred file box; list, scroll bar, names, "Replace?" |
| 22 | In WRITE, Ctrl + P | the box with two round buttons; the circles look round on the monitor |
| 23 | Long documents (send the set and the `.LGP` files again): in WRITE open a long `.TXT` (20-30K), type at the start, middle and end, Save As `.WRI`, open it again, print | typing keeps up; the text is all there |

### Write long documents and Paint (API 14; send the set and every `.LGP` together)
| # | Do | Good if |
|---|---|---|
| 24 | In WRITE, type and delete near the start of a 20-30K text; scroll to the end and back | typing keeps up; scrolling speed is acceptable |
| 25 | Select all of a long text, make it bold, then Undo | it finishes; nothing lost, the program is not stopped |
| 26 | Print a long `.WRI`; hold CAPS SHIFT + SPACE during a second print | all pages are in the `.PS`; the second print cancels and the old file stays |
| 27 | Open PAINT; try each tool, patterns, colours, FatBits | drawing keeps up with the pointer; nothing outside the canvas |
| 28 | Bucket a large open area, then one with many small shapes | fills only inside; the time is acceptable |
| 29 | Select, drag, CAPS SHIFT + drag, Copy, Paste, Undo | the picture is as expected, no torn lines |
| 30 | Edit a colour, then switch to another window and back | the colour comes and goes with Paint in front |
| 31 | Save as `.PNT`, close, open; then Print and open the `.PS` on a computer | the same picture and colours; the time to save is acceptable |

### Stage 2 (Write; send the set, the `.LGP` files and `build/lgp/WELCOME.WRI`)
| # | Do | Good if |
|---|---|---|
| 32 | Open `WELCOME.WRI` in WRITE | ruler, justified paragraph and tab columns show; no leftovers on the screen |
| 33 | Drag each ruler triangle; click the ruler for a tab, drag it, pull it off | the text follows when the button is let go |
| 34 | Ctrl+Y, then q a o p t, Delete, Enter | the same by keys |
| 35 | Ctrl+J, Style > Double space, Ctrl+M | justified; spaced; marks show |
| 36 | Triple click a paragraph, drag it elsewhere, Ctrl+Z | it moves and comes back |
| 37 | Type in a long document, then leave it 20 s; note how long the card is busy | "Autosaved copy (.ASV)". What is typed while the card writes follows afterwards: say how long it is busy |
| 38 | Change, then File > Revert to Saved | the saved text is back |

### Stage 3 (pages, API 15; send the set and every `.LGP` together)
| # | Do | Good if |
|---|---|---|
| 39 | Open `WELCOME.WRI`; Edit > Header..., type, Enter; Edit > Page numbers; Ctrl+F | header above, number below; the window is full width |
| 40 | Ctrl+D in the middle of the text; Delete twice | two pages with the paper's edge between; then one |
| 41 | Open a long text; page view; hold the arrows and Page Down | scrolling and typing speed are acceptable; nothing left behind |
| 42 | Ctrl+P; open the `.PS` on a computer beside a photo of the screen | same line breaks, page breaks, header, numbers, tabs, justified lines |
| 43 | Print a long `.WRI`: time it; hold CAPS SHIFT + SPACE during a second print | the time; the second cancels and the old file stays |
| 44 | Autosave, then Save; look at the card's list | the `.ASV` is there, empty, and the next copy uses its name |

### Stage 4 (Find and Change; send the set and every `.LGP` together)
| # | Do | Good if |
|---|---|---|
| 45 | In WRITE: Ctrl+W, a word, Enter; Ctrl+Q several times; Edit > Find previous; try "Match case" and "Whole word" | the word is selected and in view; round the ends it says so |
| 46 | Ctrl+H, a new word, Enter, again Ctrl+H and Enter; Ctrl+Z | one is changed and the next selected; Undo puts the last back |
| 47 | In a long text (about 20K), Ctrl+H > Change All on a common word, then Ctrl+Z; note both times | all changed, all back; the times |
| 48 | Ctrl+D, page view, make the window as low as it goes and type | the typing line is above the status line (not in the very lowest windows) |
| 49 | In NOTEPAD: Ctrl+W, Ctrl+Q | finds and goes round |

### Stage 5 (faces, API 16; send the set, which is now 27 banks, and every `.LGP` together)
| # | Do | Good if |
|---|---|---|
| 50 | In WRITE, type a line in each Font and each size | the letters look as in the lab and are readable on the monitor (say which size is hard to read) |
| 51 | Style > Outline, then Shadow, at Large and Huge; select it | clean edges, no leftovers; white edges on the blue |
| 52 | Type quickly in Shadow, Huge; scroll a long serif text | typing keeps up; note the speed (lab: up to 0.2 s for a full line) |
| 53 | Save, open again; Print and open the `.PS` on a computer | faces come back; Times, Courier, outline and shadow on the page |
| 54 | Start any other program and Notepad | text and menus as before |

### Stage 7 (pictures in Write, API 17; send the set and every `.LGP` together)
| # | Do | Good if |
|---|---|---|
| 55 | In PAINT draw, select all (Ctrl A), copy (Ctrl C), close Paint; open WRITE, File > Paste picture | the picture, half size, clean; note how long it takes |
| 56 | File > Insert picture..., a saved `.PNT` | the same; note the time |
| 57 | Type above and below; arrows and Page Up / Down past it; drag the window; make it narrow and low | it scrolls cleanly, no stray rows; a narrow window shows a box |
| 58 | Double click it, Ctrl X, move, Ctrl V, Ctrl Z; save, New, open; then Print and open the `.PS` on a computer | moved, undone, back after opening; the picture in colour on the page |

Also untried: unplugging the mouse; a Pi 400. The monitor looked stretched: set it to 4:3.

**Known, small (Opus review, lab):** In Write, a mouse button held while Ctrl+S is pressed can leave a selection after the
list (Undo restores what a letter then replaces).

### The card takes its time (send the set and every `.LGP` together; lab only)
| # | Do | Good if |
|---|---|---|
| W1 | In WRITE type, pause 15 s and go on typing steadily through the "Autosaved copy" | nothing typed is missing (note anything that is) |
| W2 | The same with capitals, Enter, Backspace, punctuation | the same |
| W3 | Type in WRITE, at once click NOTEPAD and type in it for 30 s | one short pause; the typing is all there; WRITE's `.ASV` is on the card |
| W4 | The same with Return to desktop instead of NOTEPAD | the `.ASV` is there |
| W5 | In PAINT select something, press the PC's Delete key | it is cleared |
| W6 | Key Caps: hold a letter, then Shift + a digit, then left Ctrl + a digit | the digit and the right modifier light |
| W7 | In WRITE, Ctrl+A, type on, and at the "Autosaved copy" press Ctrl+C letting Ctrl go first | the text is not replaced by a "c" |
| W8 | Change WRITE, click NOTEPAD, drag a window for 30 s, let go | the drag never stops dead; the copy is made after |

A save is now waited for 60 s before "Not saved" (reading, and saving the desktop's settings: 13 s). A card that stops
answering in a save holds the machine that long. CAPS SHIFT + SPACE held a second stops the front program (it is closed,
its unsaved work lost); in a program behind (Write's copy) it gives up the card call instead and the program stays, unless
held 4 s. It does nothing while the settings are saved.

### Files and Programs look at the card again (API 20; send the set and every `.LGP` together)
1. Open Files and Notepad. In Notepad save a new file; click Files: it is listed, the chosen file as before.
2. Bring Files to the front with nothing saved: note any flash, and how long it is busy.
3. Open and close a menu in Files: the card is not read.

### The icon launcher (API 19; send the set and every `.LGP` together: all the files changed)
1. CAPS SHIFT + `O`: a window "Programs" with icons and names (Calculator, Files, Harbour, Key Caps, Notepad,
   Paint, Puzzle, Write). Note how long until the window shows, and how long until the last icon is in.
2. Close and open it again: the icons are there at once. `R`: plain icons, then the real ones come back.
3. Click an icon (highlight), double click opens. `J` `K`, ENTER. With no mouse the arrows move the pointer.
4. Open Paint and Write: the bottom line says "Opening Paint..." until it is in; note the time, and that the line goes.
5. Make the window narrow and low: a scroll bar; click below and above its thumb.
6. Restart with programs open: "Opening ..." for each, then the desktop as it was.
7. The icons' see-through parts: nothing black or blue around any icon, also the chosen one.
   (New on the chip's side: a DMA from added memory to picture 1, then a see-through copy from it. Lab only so far.)

### Stage 8 (Files; send the set and every `.LGP` together)
**Erase, info (free space) and two open handles have not been tried on the board. Use a spare card first, or copies of
files you do not mind losing.** Open `FILES` from "Programs" (CAPS SHIFT + `O`).

| # | Do | Good if |
|---|---|---|
| F1 | Open Files; compare with the card in a PC | every file, right sizes; the free space is about right (on FAT16 it may read low at first); note the time to open |
| F2 | Duplicate a small text (Ctrl D, Enter) | the copy is there and opens; the original too |
| F3 | Delete the copy (Delete key); first press Enter at the question, then delete | Enter cancels; then it goes, and stays gone after "Read card again" |
| F4 | Rename a copy; rename it onto another copy (Replace) | only the new name is left, with the right contents |
| F5 | Duplicate a large file (100K or more); note the time. Again, and hold CAPS SHIFT + SPACE | the copy is whole; the second says "Stopped" and leaves no new file |
| F6 | Open a `.WRI`, a `.TXT`, a `.PNT`, a `.LGP` by double click | each opens in its program |
| F7 | Arrows, Page Up / Down, the scroll bar (drag it), Ctrl N, K, S | rows move cleanly, nothing left behind |
| F8 | Take the card out; Ctrl A. Put it back; Ctrl A | "The card cannot be read", not an empty list; then the list |

Note: the 13 s limit on waiting for the card (60 s for a file being written) is per command. A nearly full card of 32 GB or more (free space), or erasing
a file of about 1 GB, might exceed it, and is then reported as "The card did not answer". Not measured.

### Desktop icons and the Trash (API 21; send the set and every `.LGP` together)
`docs/DESKTOP.md`. Lab only. Delete has not been tried on the board: use a spare card or copies.

| # | Do | Good if |
|---|---|---|
| D1 | Start | three icons down the right, no black or blue fringes around them |
| D2 | Drag windows over them and away | they come back whole, no tearing worth noting |
| D3 | Click each; click the desk; double click Card, Programs, Trash | highlight; Files, "Programs", the Trash's line |
| D4 | With Files where it opens, hold a copy of a file and move it onto the Trash | its small icon follows the pointer closely; the Trash lights |
| D5 | Let go elsewhere; then on the Trash, press Enter; then again and press Delete | nothing; Cancel; the file is gone |
| D6 | Take the card out, close Files, double click Card | the line says Files cannot be opened |

### Return to board menu (register `$0A`; send the set and every `.LGP` together)
**Needs Hardware-IDE `c947660` or later in the board.** The Hardware-IDE session reported on 2026-12-31 that this build is
written to the board's flash and verified; the owner's check of the register itself worked (reported
by that session); LeapG's row has not been tried. It is not in the public download.
On a board without it the row is absent.
1. With the old bitstream: open the Leap menu. It has no "Return to board menu".
2. With the new one: the row is there. Choose it, press Enter: the box goes, nothing else happens. Again, press Esc.
3. In Notepad type a letter, then choose the row: the box says unsaved changes will be lost and names Notepad. Cancel.
4. Change the desk colour, then at once choose the row and click Return: the board's menu appears. Start the desktop
   again: the colour is the new one.

### Pictures with their own colours in Write (send the set and every `.LGP` together; lab only)
| # | Do | Good if |
|---|---|---|
| C1 | In Paint change some colours (not only the standard ones), draw with them in wide areas, save the `.PNT`; in Write insert it | colours close to Paint's, the mixed ones an even fine pattern, no flicker or coloured fringes; note how long the insert takes |
| C2 | Arrows and Page Up / Down past it, drag the window, open a menu over it | the pattern stays even, no seams or stray rows; scrolling does not drag |
| C3 | Save, New, open; then copy a Paint selection with standard colours and paste it | the same as before; the standard one is exactly as in Paint |

## Decisions waiting for the owner
None. Decided 2026-12-31: Write does not recolour the desktop for a picture; it draws it in the closest desktop colours,
mixing two where needed (built; checks C1-C3).

Decided by the owner, 2026-12-31: the arrow keys move the text cursor in Notepad and Write when a mouse is there (as
built); Files reads the card again when it comes to the front (built); desktop icons are Card, Programs and Trash (built).
