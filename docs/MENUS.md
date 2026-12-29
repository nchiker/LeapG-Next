# Menus (contract and as built, 2026-12-28; phase 2b, second part)

- **Leap:** Open a program.; Counter; Harbour (the built-ins: raise or reopen). **File:** Close window. **Edit:** nothing
  yet. **View:** Desk colour; the open windows, front first (raise).
- A press on a title opens its menu. Let go over a row to choose it, or let go on the bar and click a row later. Moving to
  another title with the button down changes menus. A press elsewhere, or any key, puts it away.
- A menu is modal: programs do not run and nothing is repainted while it is open. (The showpiece's balls stop.)

## To test (`tests/menus.mjs`)
Every row of every menu by both ways of choosing; highlight; dismissal; the picture after closing equals `K_PAINTALL`, with
windows under the menu; no program runs while open; widest View menu (13 windows).

## A program's menus (API 7; `docs/PROGRAMS.md`; `tests/api7.mjs`)
- While a window whose program gave menus is in front, the bar reads `Leap`, its titles (up to 4), `View`. `File` and
  `Edit` of the kernel are not there. The bar follows the front window at once.
- `File > Close window` moves into the program's first menu: its last row, under a line.
- A row can be greyed (grey letters, cannot be chosen) or ticked (a tick left of the label). An empty label is a line.
- A menu near the right edge is moved left to stay on the screen.
- Choosing calls the program's `key` with A = 3; `K_MENUSEL` gives the item's code. Menus stay modal.
- The kernel copies what it draws (the titles when it paints the bar, the items when a menu opens) from the program's
  memory, with its banks mapped, and puts back what was mapped.
