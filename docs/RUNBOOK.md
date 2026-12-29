# Runbook: outstanding items (2026-12-29)

Commands, keys and traps are in `HANDOFF.md`. This lists what is open, in order.

## 1. Send the new build to the card (owner)
    cd ~/Projects/LeapG-Next && node tools/build-desk.mjs
    cd ~/Projects/2068-Hardware-IDE
    node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/card/ROMS/LEAPG/* --to ROMS/LEAPG
    node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/lgp/*.LGP        # to FILES, the c: drive

## 2. Board checks (owner)
Seen on the board so far: the trial screen, and that the mouse works in LeapG-Next (before the changes of section 3).

| # | Do | Good if |
|---|---|---|
| 1 | Look at the border | desk blue |
| 2 | Move the pointer to the bottom strip | still visible down to the last line |
| 3 | Look at the arrow | size is right |
| 4 | Front window's close box | no white patch round it |
| 5 | Calculator | `=` is clear of the grow box; `=` clicks |
| 6 | Resize with the 12 x 12 grow box | easy enough to hit |
| 7 | Mouse: speed, click, drag, resize, close | comfortable, no tearing |
| 8 | Arrow keys, Alt, F1 | move and click as before |
| 9 | Each menu; open CALC, PUZZLE, NOTEPAD | open and work |
| 10 | Notepad: type, Delete, Save, close, open, Open | text comes back |
| 11 | Restart | the windows come back |
| 12 | CAPS SHIFT + `H` in Counter, then hold CAPS SHIFT + SPACE | the stuck program is stopped |

Also untried: unplugging the mouse; a Pi 400.

## 3. Changed on 2026-12-29, lab only
Desk blue border; pointer over all 384 lines; smaller arrow; close box margin in the title's colour; 12 x 12 grow box.

## 4. Open question: "slightly stretched"
The board sends 640 x 480 (4:3). Check the monitor's aspect setting: filling a widescreen makes everything a third wider.
If it is already 4:3, the Calculator's keys (44 x 24 pixels) are what looks wide: redraw them squarer.

## 5. Next work (after the checks)
1. Fix what the checks find. Visual fixes go in the shared drawing code, so every window gets them.
2. Key Caps.
3. Paint, 16 colours: its contract and file format first.
4. Files: list, copy, delete.
5. Toolkit and program menus (Notepad: File menu, selection, clipboard, Find).
6. Release and guide (`PLAN.md` phase 7).
