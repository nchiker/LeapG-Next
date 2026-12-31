# Using the LeapG desktop

A short guide to the desktop on the FPGA machine (Tang Nano 20K).

**It is largely untested on the board.** Most of what follows was built and tested in the lab (the simulator) or read from
the code. On the board the desktop has been seen to start and the owner has used it with a mouse; most programs and most
of this page have not been checked there one by one (`docs/RUNBOOK.md`).

## Starting it
1. The card needs the set in `ROMS/LEAPG`, the programs (`*.LGP`) in `FILES` (the machine's `c:` drive), and
   `ROMS/STORAGE.BIN`. Sending them: `docs/RUNBOOK.md`, "Send a build to the card".
2. In the board's menu, press the number of **LeapG desktop**.

The desktop comes back as you left it: desk colour, window places, and the programs that were open. It saves this to
`LEAPG.CFG` on the card a few seconds after a change. A program you close forgets its place.

## Returning to the board's menu
**Leap > Return to board menu** asks first, with Cancel as the default, and says when a window has changes not saved (save
them first: it does not ask for each program). It saves any change to the desktop not yet saved and leaves (a change
whose earlier save failed, with the card out say, is not tried again). The row shows only on a board whose
FPGA build has this feature (Hardware-IDE `c947660` or later; **tried in the lab only**, and the lab just resets).

Holding the board's button **S1 for 2 seconds** also leaves, on any build. (A short press resets the machine.) The button asks
nothing: **save your work before you do this**. Either way, anything not saved to the card is lost.

## Pointer and keys
- **Mouse:** move and click with the left button. The right button does nothing.
- **Without a mouse:** the arrow keys move the pointer; **Alt** or **F1** is the button.
- A PC keyboard's **Shift** is the 2068's CAPS SHIFT, the **left Ctrl** is SYMBOL SHIFT, **Esc** is BREAK.
- Shortcuts that a menu shows as "Ctrl N" and so on use the **right Ctrl** key.

| Keys | Does |
|---|---|
| Shift + O, or `3` | open "Programs" |
| `x` | close the front window |
| `o` / `p` | narrower / wider |
| `q` / `a` | shorter / taller |
| Shift + C | next desk colour (the border follows) |
| Esc (or Shift + Space), held about a second | stop a program that has stopped responding: its unsaved work is lost |

If the card stops answering while a program behind is saving on its own (Write's autosave copy), the same keys give up
that save and keep the program; let go once the machine responds (held 4 s, the program is closed).

A program that takes every key for itself (Calculator, Notepad, Write, Paint, Files, Key Caps) receives `1 2 3 x o p q a` while
it is in front: use the pointer then. It also receives Shift with a letter, so with Files, Notepad or Write in front Shift + O
and Shift + C do not work: use the Leap menu to open "Programs" and the View menu for the desk colour.

The code also moves the front window with CAPS SHIFT + `5 6 7 8`. A USB keyboard appears unable to type those (Shift with
a digit sends the PC sign, such as `%`), so **move windows with the pointer**.

## Windows
- Click a window to bring it to the front.
- Drag the title bar to move it; drag the bottom right corner to size it.
- The box at the left of the title bar closes it. The box at the right, or a double click on the title, fills the screen
  under the menu bar; the same again puts it back.
- Dialog boxes: Enter presses the default button (heavy border), Esc cancels. A click counts only once the box has been up
  for half a second.

## Desktop icons
Down the right side: **Card**, **Programs**, **Trash**. Click to choose, double click to open. Card opens Files; Programs
opens "Programs". Windows may cover them; move the window to reach them. They have no keys of their own (Shift + O opens
"Programs").

**Deleting by dragging:** in Files, hold the button on a file and move it onto the Trash; let go when the Trash lights up.
It asks first. **There is no Trash to take files back from: deleting cannot be undone.** Let go anywhere else and nothing
happens.

## Menus
Press on a title in the bar, then release on a row (or release on the bar and click a row). A press elsewhere, or any key,
puts the menu away. Programs pause while a menu is open.

- **Leap:** Programs..., Return to board menu (see above).
- **View:** desk colour, and the windows (choose one to bring it to the front). Hidden ones are listed under a line.
- **File:** Close window, Return to desktop. It is there only while a window is shown. A program with menus of its own shows them between
  Leap and View in place of this one, and "Close window" and "Return to desktop" go at the end of its first one.

**Return to desktop** hides the window and leaves the program running with its work. Bring it back from View, or open it
again (Programs, a desktop icon, its document). After a restart a hidden program is still hidden, but starts afresh.

## Programs
"Programs" shows the card's programs as icons. Click one to choose it; double click or Enter opens it. `J` and `K` choose
the next and previous; with a mouse the arrows move about the grid. `R` reads the card again. If they do not all fit,
make the window bigger or use its scroll bar. A message at the bottom of the screen says why if a program cannot open.

| Program | |
|---|---|
| **Calculator** | Click its buttons, or type digits, `+ - * /`, `=` or Enter; `c` clear, `e` clear entry, `n` change sign; Delete. 8 digits. |
| **Puzzle** | The 15 puzzle. Click a tile in line with the gap; or `I J K L`. `N` deals again. |
| **Notepad** | A plain text editor, up to 7,600 characters. File: New, Open, Save, Save As. Edit: Undo, Cut, Copy, Paste, Select All, Find. |
| **Write** | A word processor: four sizes, several faces, bold, italic, underline, rulers, pages, Find and Change, pictures from Paint (a picture with changed colours is shown in the closest desktop colours, some mixed dot by dot; the file and the print keep its own). Files `NAME.WRI`; Print writes a `.PS` file. |
| **Paint** | 16 colours: tools, patterns, FatBits, fill, selection, mirror drawing. Files `NAME.PNT`; Print writes a `.PS` file. Undo is one step. |
| **Files** | Every file on the card: open, duplicate, rename, delete, sort, free space. |
| **Key Caps** | Your PC keyboard (US layout): what each key gives here. See below. |
| **Harbour** | A picture with bouncing balls. |

**Key Caps.** Keys you hold light up, a line shows what you type and another names the last key. Hold Shift or the left
Ctrl (or click Plain, Shift or Left Ctrl) to see what the keys give then. Close it with the pointer.

- Grey keys give nothing: `` ` ``, F6-F12, Insert, Home, End, Menu; with left Ctrl also Esc, Enter, Space and some
  letters. Home and End are right Ctrl with Left and Right. The number pad and the keys above the navigation block are
  not drawn: they send nothing.
- Tab, Caps Lock, Win and F2-F5 light, but nothing on this desktop uses them. F1 and Alt are the pointer button, so they
  click where the pointer is.
- What cannot be told apart: the two Shifts (both light), the two Win keys (both light). Esc is the same as Shift + Space,
  and Delete as Shift + Delete. Shift + a digit reaches the machine as left Ctrl with a key: Key Caps goes by which of
  the two you pressed first, so pressed at the very same moment they may be taken for each other (read as Shift). With
  `H` or `B` already held, Shift + another digit also lights 6 or 7 in its place.
- Without a mouse the arrows move the pointer (and still light).

The desktop starts with no window open.

In Notepad and Write, when a mouse is there the arrow keys move the text cursor instead of the pointer. Shift with a move
selects.

## Files and the card
- Names are 8.3: up to eight letters, digits, `_` or `-`, a dot, up to three more. There are no folders.
- Notepad, Write and Paint ask before unsaved changes are lost by New, Open or closing. The menu's "Return to board menu"
  warns of them; the button S1, a reset and power off do not.
- Write keeps a spare copy of a changed text as `NAME.ASV` when you pause (File > Autosave copy), also while its window
  is behind another or hidden by Return to desktop.
- In **Files**, double click or Enter opens: `.LGP` runs; `.WRI` in Write; `.TXT` in Notepad (or Write, if it is a Write
  document inside); `.PNT` in Paint. `.PS` files are for printing from a computer: copy them off the card.
- **Delete cannot be undone.** Deleting, renaming and copying have not been tried on the board: use a spare card, or
  copies, first.
- While the card is being read or written the machine is busy. What you type then in an editor appears afterwards (up to
  12 keys); arrows, Ctrl shortcuts and clicks made then may be lost.
- Do not take the card out or leave the desktop while something is being saved.

## Printing
There is no printer connection. "Print" writes a PostScript file (`.PS`) to the card; print it from a computer.

## Fonts
The licences of the built-in fonts come with the set, in `ROMS/LEAPG/FONTLIC.TXT`.
