# Runbook: outstanding items (2026-12-29)

Commands, keys and traps are in `HANDOFF.md`. This lists what is open, in order.

## 1. Send the new build to the card (owner)
    cd ~/Projects/LeapG-Next && node tools/build-desk.mjs
    cd ~/Projects/2068-Hardware-IDE
    node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/card/ROMS/LEAPG/* --to ROMS/LEAPG
    node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/lgp/*.LGP        # to FILES, the c: drive

## 2. Board results (owner, 2026-12-29)
All resolved except: the border (blue, but did not follow the desk colour), the white bar at the bottom, Notepad's Open
("Failed"), and Notepad's design. Also untried: unplugging the mouse; a Pi 400.

## 3. Since then, lab only
The border follows the desk colour (CAPS SHIFT + C, View > Desk colour). Notepad was rebuilt on menus and a file list.
Write is new, and closing a window with unsaved text now asks. Send the build (section 1: the set and the `.LGP` files,
both changed) to see it.

**Write on the board:** open `WRITE`; type a paragraph (does typing keep up?); Ctrl+G, Ctrl+B, Ctrl+E on a title; drag
over words and press Ctrl+I; Save, close, open again; change something and click the close box (it asks); Ctrl+P, then
print `UNTITLED.PS` (or the name's `.PS`) from a computer.

## 4. Open
- **Notepad Open "Failed":** expected if no file of that name was saved. To check: does Save say "Saved" first?

## 5. Next work
1. Find in Notepad and Write.
2. Key Caps, Paint, Files (list, copy, delete).
3. Release and guide (`PLAN.md` phase 7).
