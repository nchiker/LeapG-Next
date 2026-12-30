# API 11: full-height windows, zoom box, dialog boxes (contract, 2026-12-29)

Toward MacWrite 1.0 (`RUNBOOK.md`). Owner's words: "we need dialog boxes", "I couldn't get an app to expand to the bottom
of the screen - should we have some version of maximize".

## Windows
- A window may use everything below the menu bar, to the last screen line (y to 192 units). Today it stops at 184, left
  over from the white bar. Moving, resizing, saved settings, programs' layouts and sprites follow. A window's shadow is
  clipped at the screen's edge. The kernel's message line shows over the bottom lines while there is one, windows or not,
  and goes away cleanly.
- **Zoom box** at the right of the front window's title bar (the close box's partner): first click, the window fills the
  area below the menu bar; next click, its old place and size. Double click on the title bar does the same. A window that
  is moved or resized after zooming forgets the old place. Programs see an ordinary size change. A full window with no
  old place (sized so by hand, or saved so) goes to its program's own place and size; if that is full too, to a
  448 x 144 window.

## Dialog boxes
One kind, drawn by the kernel, modal (like a menu: nothing else runs or repaints under it), centred, double frame, buttons
with a default (Enter; drawn with a heavy border) and Cancel (Esc). Contents: text lines, up to 3 buttons, optionally one
text field (caret, DELETE), optionally a list (scroll bar, click, arrows, double click), optionally check boxes and radio
buttons. A program calls it with a block in its own memory and gets the answer later as a key event (as menus do, `key`
with A = a new code), so no call blocks. Clicks do nothing until the button has been up since the box appeared (a double
click must never answer a question); letter keys wait the same way (Enter and Esc do not). BREAK held for 3 s while
boxes are up closes the program that asked (one that asks again on every answer would lock the desktop). Only time with
a box asked for or up counts, and for boxes a hold that has stopped one program closes no other until BREAK is let go
(this does not cover programs stuck in their own routines: one long hold can stop two of them in turn). It does not
depend on the window's size.

Use it for: the question before closing unsaved work, "Replace?", failures (not saved, not found, too big, no card),
Open and Save As (a centred file box, replacing the list drawn inside the window), and in Write: Print (paper size) and
page setup later. Notepad, Write and the kernel's "Open a program" all use the shared one.

## As built (2026-12-29, lab only)
- Entries: `K_DIALOG` $01A2, `K_FILEBOX` $01A5, `K_DLGSEL` $01A8; `KEY_DIALOG` = 5. Block: `PROGRAMS.md`.
- Up to 4 lines, 3 buttons, 4 items, one field; a warning mark. A list is in the file box only (no general list yet).
- The file box is 440 pixels wide with the list, its scroll bar now clickable (page up / down). "Replace?" stays inside it.
- Radio buttons are the chip's `CIRCLE` (command 14); the rest is its box fill and letters. No processor drawing.
- Buttons light while held and act when let go; the file box's own buttons act when let go on the one pressed (no light).
- **Not done: the kernel's "Open a program"** is still its window (`programs/files.asm`), not a box.
- The kernel's line at the bottom is drawn over windows and goes at the next key or click, as before.

