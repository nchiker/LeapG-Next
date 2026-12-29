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
The border follows the desk colour (CAPS SHIFT + C, View > Desk colour). Send the build (section 1) to see it.

## 4. Open
- **White bar** (lines 368-383): a plain strip kept because sprites, so the pointer, could not be shown there. That
  reason is gone (`$64` bit 3). Proposed: the desk runs to the bottom.
- **Notepad Open "Failed":** expected if no file of that name was saved. To check: does Save say "Saved" first?

## 5. Next work
1. Proposed, owner's yes needed: menus for programs in the top bar, a title a program can set, a shared Open / Save As
   list of the card's files. Then Notepad on them: file name in the title, File and Edit menus, no buttons or name box.
2. A write application (owner, 2026-12-29), on the same parts: scope to be agreed.
3. Key Caps, Paint, Files (list, copy, delete).
4. Release and guide (`PLAN.md` phase 7).
