# Menus (contract and as built, 2026-12-28; phase 2b, second part)

- **Leap:** Open a program.; Counter; Harbour (the built-ins: raise or reopen). **File:** Close window. **Edit:** nothing
  yet. **View:** Desk colour; the open windows, front first (raise).
- A press on a title opens its menu. Let go over a row to choose it, or let go on the bar and click a row later. Moving to
  another title with the button down changes menus. A press elsewhere, or any key, puts it away.
- A menu is modal: programs do not run and nothing is repainted while it is open. (The showpiece's balls stop.)

## To test (`tests/menus.mjs`)
Every row of every menu by both ways of choosing; highlight; dismissal; the picture after closing equals `K_PAINTALL`, with
windows under the menu; no program runs while open; widest View menu (13 windows).
