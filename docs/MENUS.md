# Menus (contract and as built, 2026-12-28; phase 2b, second part)

- **Leap:** Programs...; Counter; Harbour (the built-ins: raise or reopen); under a line, Return to board menu (below). **File:** Close window. **View:** Desk colour;
  the open windows, front first (raise).
- The kernel's own bar (the front window gave no menus) reads `Leap  File  View`; with no window open, `Leap  View` (there
  is no File, and View moves into its place). The kernel has no Edit menu (2026-12-31).
- A press on a title opens its menu. Let go over a row to choose it, or let go on the bar and click a row later. Moving to
  another title with the button down changes menus. A press elsewhere, or any key, puts it away.
- A menu is modal: programs do not run and nothing is repainted while it is open. (The showpiece's balls stop.)

## Return to board menu (2026-12-31; `src/boardmenu.asm`; `tests/boardmenu.mjs`)
- The line and the row are there only where register `$0A` of `$27`/`$2F` reads a version
  number, not 0 or `$FF` (Hardware-IDE `c947660` reads `$01`), read each time the menu opens. An older machine reads 0 and the menu is as before.
- Choosing it asks, in the dialog's box: [Return] [Cancel], Cancel the default and Esc's. If an open window has asked to be
  asked before closing (`K_ASKCLOSE`), the box adds that unsaved changes will be lost, names the first such window, and says
  "and others" for more. The programs are not asked their own save questions: cancel and save first.
- "Return": a file left open is given up, `LEAPG.CFG` is saved if the desktop changed since
  the last save (so a file that could not be read, or names a missing program, is not written over), then with interrupts off `$0A` gets `$42`, `$BD`. It does
  what holding S1 does: what is in memory is lost. The lab has no menu and resets the machine.
- A program's box that is waiting to open goes first (choosing the row then does nothing).

## To test (`tests/menus.mjs`)
Every row of every menu by both ways of choosing; highlight; dismissal; the picture after closing equals `K_PAINTALL`, with
windows under the menu; no program runs while open; widest View menu (13 windows).

## A program's menus (API 7; `docs/PROGRAMS.md`; `tests/api7.mjs`)
- While a window whose program gave menus is in front, the bar reads `Leap`, its titles (up to 4), `View`. `File` of the
  kernel is not there. The bar follows the front window at once.
- `File > Close window` moves into the program's first menu: its last row, under a line.
- A row can be greyed (grey letters, cannot be chosen) or ticked (a tick left of the label). An empty label is a line.
- A menu near the right edge is moved left to stay on the screen.
- Choosing calls the program's `key` with A = 3; `K_MENUSEL` gives the item's code. Menus stay modal.
- The kernel copies what it draws (the titles when it paints the bar, the items when a menu opens) from the program's
  memory, with its banks mapped, and puts back what was mapped.
