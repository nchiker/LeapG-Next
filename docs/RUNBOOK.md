# Runbook: outstanding items (2026-12-29)

Commands, keys and traps are in `HANDOFF.md`. This lists what is open, in order.

## 1. Send the new build to the card (owner)
    cd ~/Projects/LeapG-Next && node tools/build-desk.mjs
    cd ~/Projects/2068-Hardware-IDE
    node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/card/ROMS/LEAPG/* --to ROMS/LEAPG
    node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/lgp/*.LGP        # to FILES, the c: drive

## 2. Seen on the board (owner, 2026-12-29)
The mouse in the desktop, and the fixes to the arrow, close box, grow box and Calculator. The border was blue but did not
follow the desk colour; Notepad's Open said "Failed". Everything in section 3 is newer: **lab only**.

## 3. Your board tests (send the set and the `.LGP` files first, section 1: all of them changed)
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

Also untried: unplugging the mouse; a Pi 400. The monitor looked stretched: set it to 4:3.

**Known, small (Opus review, lab):** if the card takes more than about 13 s over a save, it says "Not saved" and the next
card action says "No card" once. In Write, a mouse button held while Ctrl+S is pressed can leave a selection after the
list (Undo restores what a letter then replaces).

## 4. Decisions waiting for you
- In Notepad and Write the arrow keys move the text cursor, not the pointer, when a mouse is there. Keep?
- Print makes a PostScript file on the card (the machine has no printer port).

## 5. Next work
1. Find in Notepad and Write.
2. Key Caps, Paint, Files (list, copy, delete).
3. Release and guide (`PLAN.md` phase 7).
