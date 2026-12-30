# API 7: program menus, titles, clipboard, fonts (contract, 2026-12-29)

For Notepad and Write. Owner: the desktop shows off the machine; where something can clearly be better than LeapG, make it so.
`src/api.inc` gets `API_VER` 7 and these entries, added at the end of the table. Programs that do not use them are unchanged.
Built 2026-12-29 (kernel part; lab only). Addresses: `K_MENU` $0145, `K_MENUSEL` $0148, `K_TITLE` $014B, `K_CLIPPUT` $014E,
`K_CLIPGET` $0151, `G_FTEXT` $0154, `G_FTEXTW` $0157. How to use them: `docs/PROGRAMS.md`.

## Calls
| Call | In | Does |
|---|---|---|
| `K_MENU` | IX = window record, HL = menu block (0 = none) | the program's menus. While its window is in front the bar reads `Leap`, its titles, `View`. The block stays in the program's memory (`$8000-$DFFF`) and is read each time a menu is drawn |
| `K_MENUSEL` | | A = the code of the item chosen last: ask when `key` is given 3 |
| `K_TITLE` | IX = window record, HL = zero-ended string | the window's title, up to 31 characters; repaints the title bar |
| `K_CLIPPUT` | HL = bytes, BC = length | the clipboard (kernel memory, 4096 bytes, shared by all programs); longer is cut |
| `K_CLIPGET` | HL = buffer, BC = its size | BC = bytes copied, 0 = empty |
| `G_FTEXT` | GA x, y, string, count; A = font | text in a larger or smaller font, black on white, clipped. HL = x after the last letter |
| `G_FTEXTW` | GA string, count; A = font | HL = width |

**Font byte:** bits 0-1 size (0 = 12 px high, 1 = 16, 2 = 24, 3 = 32), bit 2 bold, bit 3 underline, bit 4 italic, bit 5
inverse (white on the selection blue, for a selection), bit 6 no paper (the ink only: added when built, so that a line
of mixed styles can be filled once and italic tips are not cut by the next run). Proportional. `GA y` is in units (2 lines), as everywhere; a letter
is 6, 8, 12 or 16 units high. Terminus console fonts (OFL) from `/usr/share/consolefonts`, made proportional as
`tools/assets.mjs` does. Bold and italic may be made from the regular shapes (OR with a one-pixel shift; a row shift).
The processor may write these letters into video memory: the chip has no command that can (CLAUDE.md, "Drawing").

## Menu block
    db nmenus                        ; 1-4
    ; then for each menu:
    db len, "File"                   ; its title
    db nitems                        ; 1-18
    ; then for each item:
    db code, flags, len, "Save"      ; code 1-255; flags bit 0 greyed, bit 1 ticked
An item with `len` 0 is a dividing line (code 0).

Choosing an item calls the program's `key` with A = 3; `K_MENUSEL` (A = the code) gives which. Menus stay modal as today.
`Leap` and `View` stay the kernel's; `File > Close window` is the kernel's: a program with menus gets "Close window" added
as the last item of its first menu (under a dividing line, added when built).
Limits: a title is cut to 15 letters, a label to 31; more than 4 menus or 18 items are left out. So are a title and all
after it when `View` would no longer fit on the screen after it (four wide 15-letter titles do not fit).

## Keys
A program with `K_GRAB` gets CAPS SHIFT letters as +128 (as today). Shortcuts are the program's own affair.

## Notepad (rebuilt on this; built 2026-12-29, lab only)
No buttons or name box. Title: the file name ("Untitled" at first), ` *` after it when changed.
File: New, Open..., Save, Save As... Edit: Undo, Cut, Copy, Paste, Select All. Right Ctrl + N O S Z X C V A.
Selection by dragging, CAPS SHIFT + click, a second click (the word), or CAPS SHIFT + an arrow. Arrows (when a mouse is
there), Page Up / Down, right Ctrl + left / right (the line's ends); they and Delete repeat when held. Scroll bar (click or
drag). Status line: line, column, words, characters, and what happened last.
Open and Save As show the card's files in the window (`programs/filedlg.inc`, shared): sorted, by kind or all, a name box,
"Replace it?" before writing over another file; only a file that is there can be opened. A failure says why.
Asks before New or Open throws away changes. 7,600 characters; lines end LF, CR or CR LF, kept as found (a new file: LF).
**Not covered:** the window's close box and "Close window" are the kernel's and do not ask.
It needed two additions (**API 8**, `PROGRAMS.md`): `K_POINTER` and `K_GRAB` 2.

## Write (new program, `programs/write.asm`)
Word wrap; per character: size (four), bold, italic, underline; per paragraph: left, centred, right. Selection, cut, copy,
paste (plain text to the clipboard; styles kept within Write). Menus File (New, Open..., Save, Save As..., Print), Edit,
Style, Size. Title: the file name. Its own file type `.WRI`. A page is as wide as the window allows.
**Print:** the machine has no printer port. Print writes `NAME.PS`, PostScript, to the card: the page laid out on A4 or
Letter (Letter by default) with Helvetica in the chosen sizes and styles; a computer prints it directly.
