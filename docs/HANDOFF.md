# Hand-off and runbook (overnight, 2026-12-28)

Read this, then `CLAUDE.md`, then `docs/DESIGN.md`. Contracts: `docs/CONTEXTS.md` (window kernel), `LOADING.md`,
`POINTER.md`, `MENUS.md`, `PROGRAMS_DESKTOP.md`; for program writers `PROGRAMS.md` and `src/api.inc` (API 14; Notepad and Write: `API7.md`; Paint: `PAINT.md`).

## Where it stands
Branch `main`. Commits from this night are **not pushed** (push only when the owner asks; `nchiker/LeapG-Next`, private).

Built this night, **tested in the lab; on the board only the mouse is reported (below):**
- programs loaded from the card (14 windows), "Open a program", settings keep them (`LEAPG.CFG` version 2: the old file is
  ignored once, so the desktop starts as new);
- the pointer (arrows, Alt or F1), raise / drag / resize / close, clicks to programs;
- menus (Leap, File, Edit, View);
- `CALC.LGP`, `PUZZLE.LGP`, `NOTEPAD.LGP`; the keyboard now gives SYMBOL SHIFT signs, punctuation and Delete.

**Mouse (2026-12-29):** the desktop reads it (`docs/POINTER.md`); all suites passed in the lab, and on the board the owner can
use the mouse in LeapG-Next. Not reported one by one: the pointer's speed, drag, resize, close.

**What is still open: `docs/RUNBOOK.md`.**

**Faces (stage 5, API 16; lab only; Opus review next):** Write's Font menu (serif, sans, typewriter), Outline, Shadow
(`API16.md`, `tests/fonts.mjs`; fonts and licences in `fonts/`). Board check: `RUNBOOK.md` 50-54.

**Pictures in Write (stage 7, API 17; lab only; Opus review next):** `API7.md` "Pictures", `programs/write/pict.asm` and
`picres.asm`, `tests/write.mjs` `pic_*`. Board check: `RUNBOOK.md` 55-58.

**Bigger programs (API 12, 2026-12-29; lab only):** pages, `K_BANK`, `K_MOVE`, reading a file in pieces
(`docs/LOADING.md`, `tests/banks.mjs`).

**Chip calls (API 13, 2026-12-29; lab only):** `K_SCROLL` (Notepad and Write), `G_IMAGE` by DMA, menus closed by copy
(`tests/chip.mjs`). Board check: scroll in both editors, open and close menus over text, the showpiece's picture (the DMA
from added memory to video has not been seen on the board from this program; the Paint probe tried video to video).

**Write restructured (memory plan step 5, API 14, 2026-12-29; lab only):** 32,000 characters, `WRI2` (`API7.md`), 14 pages then (15 now).
Lab, speed 8: a keystroke takes about 3-5 frames in a short text and 3-13 at 31,000 characters; some deletes and returns
reach half a second, and far more (1.6 s) if the whole 31,000 are one paragraph. Opening 31,000 takes 1.5 s, printing
30,000 about 5 s. Board check: type in a long document, open, save, print.

**Paint (stage 6, API 14; lab only):** `PAINT.LGP` (`docs/PAINT.md`, `tests/paint.mjs`). `K_BUSY` is at `$01D8`.
Board check: `RUNBOOK.md` 27-31.

**Write stage 2 (2026-12-30; lab only; Opus reviewed, fixes in):** ruler, tabs, justified, spacing, marks, triple click,
drag of text, Revert, autosave copy, About, `WELCOME.WRI` (`API7.md`). Write is 15 pages now. Not done: printing the
ruler's margins, tabs, spacing and justifying. Board check: `RUNBOOK.md` 32-38.

## Board check (the owner)
    cd ~/Projects/LeapG-Next && node tools/build-desk.mjs
    cd ~/Projects/2068-Hardware-IDE
    node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/card/ROMS/LEAPG/* --to ROMS/LEAPG
    node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/lgp/*.LGP        # to FILES, the c: drive

The card needs `ROMS/STORAGE.BIN` (for `c:`). The set's `NEEDS.TXT` does **not** ask for `KEYS2`: a board build without the
new keys still starts, with no pointer.

1. Do the arrows move the pointer, at a comfortable speed? Do Alt and F1 click? (If there is no pointer at all, say so.)
2. Drag and resize a window: smooth, or tearing? Close with the box.
3. Each menu. CAPS SHIFT + O, open CALC, PUZZLE, NOTEPAD.
4. Calculator: type a sum, and click one. Puzzle: a few moves.
5. Notepad: capitals, punctuation, Delete; is typing fast enough, does the line flash? Drag to select; arrows, Page Up /
   Down; right Ctrl + S, C, V, Z (does the board's right Ctrl arrive?). Save, New, Open: is the file listed, does it load?
6. Restart: do the windows come back?
7. Counter: CAPS SHIFT + `H`, then hold CAPS SHIFT + SPACE (again).

## Runbook
| Do | Command (in the repo root) |
|---|---|
| Everything: builds and every suite | `node tools/test-all.mjs` |
| Build the desktop set and `build/lgp` | `node tools/build-desk.mjs` |
| Screens | `node tools/shot-pointer.mjs`, `shot-menu`, `shot-calc`, `shot-puzzle`, `shot-note` |
| One program of your own | `node tools/run-program.mjs programs/x.asm [keys]` |

## Keys
With the pointer: Alt / F1 clicks. CAPS SHIFT + `O` or `3` opens a program; `1` `2` raise the built-ins; `x` close; CAPS SHIFT +
`5 6 7 8` move; `o p q a` size; CAPS SHIFT + `C` desk colour; CAPS SHIFT + SPACE held stops a stuck program. A program that
takes every key (Calculator, Notepad) gets `1 2 3 x o p q a` itself while in front: use the pointer for those jobs.

## Choices made while the owner was away (change any)
- A closed loaded program forgets its place. Loaded ones that were open come back after a restart.
- Arrow keys no longer move windows by themselves (CAPS SHIFT + 5-8 still do).
- Menus are modal: programs pause while one is open. The Edit menu has nothing yet.
- Notepad: with a mouse the arrows move its caret, not the pointer (any other program: as before). Closing with changes asks (also Write).
- The border takes the desk's colour (2026-12-29).

## Traps
- Drawing calls change IX and IY. Slot 4 is both program code and the window onto video memory.
- `G_FTEXT` shows a command bank over slot 1 while it copies a glyph: that code is below `$2000`, and the interrupt puts the
  bank away while it runs (it saves and restores register `$32`). Never call into slot 1 while a bank is shown.
- Slots 0 and 1 are write protected: a variable of code there is lost without a sound. Put it in `$7000` or slot 7.
- Slot 2 is a kernel overlay (`src/overlay.asm`): resident code reaches it only through the `x_` entries, and no pointer
  into it is kept. A test that pokes strings or scratch must not use kernel code addresses ($6900 is free).
- Only the interrupt writes the sprite registers; everything else writes the shadow at `$E750`.
- Slot 7 variables are spread: `$E000-$E0FF` drawing, `$E100-$E4FF` windows and programs, `$E700` loading, `$E730` pointer,
  `$E7E0` menus, `$F000` kernel. A word variable once overlapped its neighbour (`MW`): check both bytes.
- `I` is a register: not a label.
- A directory name of 12 characters has no zero after it.

## Next
1. The owner's board check above.
2. Key Caps, Files (list, copy, delete), then phase 6.
3. Runbook stage 4, Find and Change in Write and Find in Notepad: built (`API7.md`, `programs/write/find.asm`; lab only):
   board check `RUNBOOK.md` 45-49. Cut: Change All is refused when Undo would not fit (about 270 matches of a 9-letter
   word at 30,000 characters).
