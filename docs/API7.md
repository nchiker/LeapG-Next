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
    db nmenus                        ; 1-5 (4 before API 16)
    ; then for each menu:
    db len, "File"                   ; its title
    db nitems                        ; 1-18
    ; then for each item:
    db code, flags, len, "Save"      ; code 1-255; flags bit 0 greyed, bit 1 ticked
An item with `len` 0 is a dividing line (code 0).

Choosing an item calls the program's `key` with A = 3; `K_MENUSEL` (A = the code) gives which. Menus stay modal as today.
`Leap` and `View` stay the kernel's; `File > Close window` is the kernel's: a program with menus gets "Close window" added
as the last item of its first menu (under a dividing line, added when built). Since 2026-12-31 "Return to desktop" follows
it (`docs/MENUS.md`).
Limits: a title is cut to 15 letters, a label to 31; more than 5 menus or 18 items are left out. So are a title and all
after it when `View` would no longer fit on the screen after it (four wide 15-letter titles do not fit).

## Keys
A program with `K_GRAB` gets CAPS SHIFT letters as +128 (as today). Shortcuts are the program's own affair.

## Notepad (rebuilt on this; built 2026-12-29, lab only)
No buttons or name box. Title: the file name ("Untitled" at first), ` *` after it when changed.
File: New, Open..., Save, Save As... Edit: Undo, Cut, Copy, Paste, Select All, Find..., Find next. Right Ctrl + N O S Z
X C V A W Q. Find (Ctrl W; Ctrl Q again) searches on from the caret and round to the top, in either case unless
"Match case" is marked.
Selection by dragging, CAPS SHIFT + click, a second click (the word), or CAPS SHIFT + an arrow. Arrows (when a mouse is
there), Page Up / Down, right Ctrl + left / right (the line's ends); they and Delete repeat when held. Scroll bar (click or
drag). Status line: line, column, words, characters, and what happened last.
Open and Save As are the kernel's file box (API 11, `PROGRAMS.md`): the card's files sorted, by kind or all, a name field,
"Replace it?" before writing over another file; only a file that is there can be opened. The unsaved-changes question and
failures (too big, not found, no card, not saved) are dialog boxes; the status line says them too.
Asks before New or Open throws away changes. 7,600 characters; lines end LF, CR or CR LF, kept as found (a new file: LF).
The close box and "Close window" ask too when there are changes (**API 9**, `K_ASKCLOSE`).
It needed two additions (**API 8**, `PROGRAMS.md`): `K_POINTER` and `K_GRAB` 2.

## Write (`programs/write.asm`, `programs/write/`, `WRITE.LGP`; built 2026-12-29, lab only; API 14)
Word wrap; per character: four sizes, bold, italic, underline; per paragraph: left, centred, right, justified, line
spacing 1, 1 1/2 or 2, margins, first-line indent and up to 10 tabs. Menus File (New, Open..., Save, Save As..., Print,
Letter, A4, Revert to Saved, Autosave copy, About Write), Edit (Undo, Cut, Copy, Paste, Select All, Insert tab, Ruler
keys, Find, Find next, Find previous, Change), Style (with Show marks), Size (with Bigger and
Smaller), ticked to match the caret or selection. A toolbar with the same. Status line: line, column, words, messages.
Right Ctrl + N O S P Z X C V A B I U L E R J G K M T Y D F W Q H, shown in the menus. Selection, arrows, pages and scroll bar as
in Notepad; a third click takes the paragraph; a selection dragged with the button held moves where it is dropped (one
Undo; a press on it without moving is a click).

**Ruler:** above the text, for the caret's paragraph (Return carries it on). Drag the two left triangles (the upper is the
first line's indent, the lower the left margin) or the right one; places go by 8 pixels. Click the ruler for a new tab,
drag a tab to move it, pull it off the ruler to remove it. By keys (Ctrl+Y): `q`/`a` or up/down pick, `o`/`p` or
left/right move 8 pixels (with CAPS 2), `t` new tab, Delete removes it, Enter, Esc or Ctrl+Y done. A change to the ruler
applies to the selected paragraphs; one Undo takes back a whole visit by keys. A tab goes to the paragraph's next tab,
past the last to the next multiple of 40 pixels. Justified lines are widened at their blanks, after the last tab only;
a paragraph's last line is not.

**Find and Change** (Edit menu). **Find...** (Ctrl W): a box with the word (31 letters), "Match case" and "Whole word"
(both off at first; a word ends at anything that is not a letter or a digit), and Change... (at the left), Cancel, Find next. It
searches on from the caret and goes round to the top ("Found, from the top"). **Find next** (Ctrl Q), **Find previous**
(menu only). **Change...** (Ctrl H): a box "Change "word" to:" with Change All (at the left), Cancel, Change. Change replaces the
selected match and selects the next (with no match selected it only finds one); Change All does the whole text,
whatever is selected, without overlapping matches. What is put in takes the style of the first letter it replaces; it
may be empty. Headers and footers are not searched.
One Undo takes back a Change or a Change All exactly. Undo keeps each match and its place in the room the text leaves
free: (matches) x (word's length + 1) characters must fit in 32,767 less the longer of the old and new text. If not, or
if the text would pass 32,000, nothing is changed and a box says so. (At 30,000 characters that is about 2,700: some 270
matches of a 9-letter word, or 900 of a 2-letter one.)

**Revert to Saved** asks, then reads the file again. **Autosave copy** (ticked at the start, not remembered; after a good Save the copy this document wrote is made empty, and an empty copy counts as none): after about
15 seconds without a key, with no menu or box up (Write in front, behind or hidden), a changed text is written beside the file as
`NAME.ASV` (`UNTITLED.ASV` with no name). A copy that is there already is never written over unless this document wrote
it itself, since it was opened or named: otherwise the next free of `NAME.AS2` to `.AS9` is taken. Opening a file with a
copy that is not empty beside it says so ("Opened. Copy kept: NAME.ASV", the last of them). No copy is removed (an empty one stays on the card): after nine full ones it says
"Autosave off: delete old .AS copies". A failed copy says "Autosave failed" and is tried again (only while Write is in front). Typing keys pressed while the
card is writing are kept and follow (`card.asm`, `kpoll`: 12 at most, not arrows or Ctrl shortcuts). A copy opens like any document; Save then asks for a `.WRI` name.

**Sample:** `build/lgp/WELCOME.WRI` (`tools/sample-doc.mjs`, built with the desktop); send it to the card with the rest. Title: the file
name, ` *` when changed; New, Open and closing ask. The clipboard gets plain text; styles are kept within one Write.
**Faces (API 16):** Font menu and Outline, Shadow: `API16.md`, which also says what a file with them holds.
**Files:** `NAME.WRI` is `WRI2`: `WRI2`, paper (0 Letter, 1 A4), 0, length (word), number of styles (byte), number of
rulers (byte), 0 (word) (header byte 5 is 1 when a paragraph is justified or has spacing, margins, an indent or tabs,
and 2 when there is a header, a footer or a page break, so that an older Write refuses the file); the styles, 4 bytes each (font byte: the `G_FTEXT` font, size, bold, underline, italic; typeface 0;
flags 0; 0); the rulers, 32 bytes each (return mark style, alignment (0 left, 1 centre, 2 right, 3 justified), line spacing (0 single, 1 one and a half, 2 double), number of tabs, left, right,
first-line indent (words), flags (byte: bit 0 = a page break after the paragraph), 0, 10 tab words); the text (returns are 13); length + 1 attribute bytes; then, only when header byte 5 is 2, the header and the footer, 52 bytes each (length, up to 50
characters, spare; `#` stands for the page number). A character's
attribute is a style's number; a return's (and the last byte's) is a ruler's number. Out of range values are held
to what there is. A file with header byte 5 above 3 (2 before API 16) is refused, and so is the word at 10 set, except for pictures (below). Styles are
brought to their font bytes as a file is read. A new ruler in a full table (192) takes the place of one nothing uses; if
there is none the paragraph keeps its own and Write says "Too many paragraph styles". `WRI1` (paper, 0, length, text, length + 1 font bytes with alignment in bits 5-6) still opens; it is
saved as `WRI2`.
A file that begins `WRI1` or `WRI2` opens as one whatever its name; any other opens as text, every byte kept (what is no character
shows as a space), lines ending as the commonest kind. Only `NAME.WRI` is written in Write's form: any other name is saved
as text, and with styles Save offers `NAME.WRI`.
A failed Open leaves the text, unless the card stops while a Write file is being read ("Read failed: text lost").
**Pictures** (stage 7, API 17; lab only). File > Insert picture... (a Paint `.PNT` file) or Paste picture (Paint's picture
clipboard; greyed when there is none) puts a picture at the caret. It is one character in the text on a line of its own:
selected (a double click takes it alone), deleted, cut, copied, pasted, undone and aligned like any other. It is made
smaller once, as it comes in, by the least whole number that fits 448 x 240 (Paint's whole canvas becomes 256 x 192);
the file and the print hold that smaller picture. Its dots are kept in pages taken with `K_PGTAKE` (at most 16, 128K:
two of the largest, four halved canvases) and given back when nothing uses it (text, Undo, clipboard); 12 pictures at
most. Short of pages or banks: "Not enough memory for the picture", and nothing changes. A window too narrow shows a box
saying `Picture`.
**On the screen** (lab only) Write does not recolour the desktop: each of the picture's colours is drawn in the closest
desktop colours. As the picture arrives (paste, `.PNT`, `.WRI`) a map of 16 bytes is made, at offset 48 of its first page
(after the palette; not in the file): for each colour two desktop colours, high and low nibble. A colour equal to the
desktop's standard colour of the same number stays that number. Any other takes the pair a, b from colours 0 and 4-15
(never 1-3, which follow the desk colour; a = b allowed) with the least distance(colour, mean of a and b) +
distance(a, b) / 16, squares of components / 4. The two are mixed as a checkerboard: on even lines of the picture the left
dot of a byte is a and the right b, on odd lines the other way. A picture whose map is all n, n is drawn straight from its
page; another goes two lines at a time through two tables into a buffer, only the lines being painted. The file and the
print keep the picture's own 16.
**In the file:** header byte 5 is 3 and the word at 10 is the number of different pictures (an older Write refuses both).
In the text a picture is the character `$80 + n` with attribute `$FF`, n from 0 in order of first appearance; after all
else, for each: width (word, even, 2-448), height (word, 1-240), palette (48 bytes), then height rows of width/2 bytes.
The autosave copy holds them too. Saved as text they are left out ("Saved as text: pictures not kept") and the document
stays changed. Opening reads to the end of the file and takes the memory before the old text goes; if there is room only with the old
text's pictures gone (the clipboard's are kept), they are given up once the file has passed its checks and been reopened.
**Limits:** a picture copied in Write pastes as a picture only in the same Write window (elsewhere it is a stray
character). A card that fails while a picture's dots are being read leaves "Read failed: text lost", as for any Write file.

**Pages** (API 15): the paper's text area is 468 x 648 points (Letter) or 451 x 698 (A4), and **one screen pixel is one
point** (so Small, Medium, Large and Huge print as 12, 16, 24 and 32 point). Lines wrap at the paper's width, so the window
is 512 wide at first; a narrower window wraps to itself and the status line says `(narrow)`. Pages break by height, and where
asked: **Edit > Page break** (Ctrl D) puts the break after the paragraph before the caret, adding a return if the caret is
inside a paragraph; Delete just after it takes the break, then the return. **Header...** and **Footer...** are typed in the
status line (Enter keeps, Esc gives up; `#` = the page number); **Page numbers** is a footer of `#` alone. The status line
says `Page n of m`. A plain (draft) view shows a break as a rule, dashed where the page was full, solid where asked. **Page
view** (Ctrl F, not remembered) shows the header, footer and the paper's edge between pages, and widens the window to the
paper.
**Print:** the machine has no printer port. Print writes `NAME.PS` to the card: PostScript in Helvetica on Letter or A4,
72 point margins, the header's baseline 48 points from the top and the footer's 36 from the foot. It is the window's own
lines, run by run (a word at a time, but underlined runs whole), each at its place and stretched or squeezed to the width
it has on the screen: margins, indent, tabs, spacing, justification, line and page breaks are as shown, also when printed
from a narrow window (it is laid out at the paper's width for the printing). Print opens a box first: the file it will
write, Letter or A4 (kept in the document), Cancel and Print. Print never writes over the text's own file, and asks before
replacing a `.PS`.

**Limits:** 32,000 characters. 6,144 lines are laid out, shown and printed; a text with more says "Too many lines", and all of it
is kept and saved. BREAK/Esc held does not stop a long operation; during printing it cancels ("Not printed"). One level of Undo, for any deletion or paste however large. Undo of a change of style or alignment
holds 2,048 runs; a bigger change is made and says "Too long to Undo". Undo is lost when the Open / Save As list is opened.
The clipboard holds 4,096 characters: a bigger copy or cut says "Too big to copy (4096)" and does nothing. A paste that
does not fit goes in as far as there is room and says "The text is full (32000)"; over a large selection in a nearly full
text it may say "Paste: delete the selection first". A paste keeps styles for up to 96 changes of style, and each paragraph's ruler with it (up to 32 different ones), into another document too. With no mouse
there are no arrow keys (as in Notepad).

**A window too low for a page view line with its gaps** leaves the gaps out of the top row.

**Memory:** `LX`, 16 pages (3 of code: commands; layout and view; pages and printing; 8 of text as character and attribute pairs, 3 of line table, 1 of styles and rulers,
1 of scratch), 19 banks in all. Too few free: "Not enough memory", nothing taken.