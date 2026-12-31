# Hand-off (2026-12-31): desktop icons, Key Caps, board menu and dialog work are pushed and on the board's card

Read this, then `CLAUDE.md`, then `docs/RUNBOOK.md`. Design: `docs/DESIGN.md`. Contracts: `docs/CONTEXTS.md` (window
kernel), `LOADING.md`, `POINTER.md`, `MENUS.md`, `PROGRAMS_DESKTOP.md`, `FILES.md`; for program writers `PROGRAMS.md` and
`src/api.inc` (API 21; Notepad and Write: `API7.md`; Paint: `PAINT.md`; dialogs: `API11.md`; icons: `LAUNCHER.md`).

## Start here
**2026-12-31, later: seven small faults fixed; Write draws a picture's own colours as the closest desktop colours (Opus's
decision); `LICENSE` added (MIT). Opus reviewed, findings fixed, all suites passing, lab only. Pushed and sent to the
card with this build; board checks W1-W8 and C1-C3 in `RUNBOOK.md`. Send the set and every `.LGP` together.**

Owner, 2026-12-31, after trying the last build sent to the card: "everything seems to work". Which checks of `RUNBOOK.md` were done was not said, so none is marked passed.

**After that build, pushed and sent to the card on 2026-12-31, lab only so far, Opus reviewed (nothing blocking):** the kernel's Edit menu is gone; the card set has no
built-in windows but "Programs" (Harbour is `HARBOUR.LGP`; Counter, Counter 2 and Probe12 are no longer shipped); every
program's menus have "Return to desktop" (`docs/MENUS.md`; checks in `docs/RUNBOOK.md`).

**Small faults fixed after that (lab only, not yet reviewed, not sent to the card):** Write copies while behind or hidden;
typing during a card write is kept (`kpoll`, `src/card.asm`); a save is waited for 60 s; Paint's Clear answers Delete; a
failed icon is read again at the next asking; failed settings are tried again after 60 s; Key Caps with a letter held.
Checks W1-W6 in `RUNBOOK.md`.

**Then, from the Opus review of those (lab only, not yet reviewed, not sent):** a chord given up in a card wait leaves
nothing typed (`src/held.asm`); BREAK in a program behind fails its card call instead of unloading it (4 s still
unloads); the settings are waited for 13 s; a refused write puts the limit back; Write tries its copy again after a good
Save, New or Open, and not while the button is down (`V_BUTTON`, `api.inc`: send the set and every `.LGP` together).
Checks W7-W8. Resident part 1 has about 100 bytes free, part 2 about 300.

**New on 2026-12-31, all lab only, Opus reviewed, `tools/test-all.mjs` passing; pushed and sent to the card on 2026-12-31, not yet reported on:**
dialog buttons (one order, rounded corners, dark when held); Files and "Programs" read the card again when they come to
the front; Key Caps (`KEYCAPS.LGP`); `docs/GUIDE.md`; desktop icons Card, Programs, Trash with drag to Trash
(`docs/DESKTOP.md`); "Leap > Return to board menu" (`docs/MENUS.md`). API 21: send the set and every `.LGP` together.
Register `$0A` (Hardware-IDE `c947660`) is in the board's flash, and the Hardware-IDE session reports that the owner's
check of it worked (2026-12-31). **LeapG's own menu row has not been tried on the board.**
Left, low, from review: a Files delete or a save that timed out may still be running when the machine goes to the menu.

Key Caps was then redesigned as the PC keyboard (owner's choice; on the card, lab only so far, Opus reviewed): see
`docs/GUIDE.md`; `tests/keycaps.mjs` presses keys as the FPGA's key table does.

Stage 8 is built, lab only: the kernel's calls (API 18), the editors taking documents, and the program
(`programs/files-mgr.asm` to `FILES.LGP`, `tests/files.mjs`; `programs/files.asm` is the other thing, the built-in
"Programs"). Opus reviewed the
kernel calls, editors, launcher and Files, and the findings are fixed. Opus also
reviewed the last two fix commits (`a8c0b07`, `ee5381e`): nothing blocks a push. Two small faults it
left in "Programs" (a late error from one program file stopped the icons of those after it; a failed card read could lose
the chosen program) are **fixed, Opus reviewed, lab only**; sent to the board's card on 2026-12-30, not yet reported on. Stage 8 and these fixes are pushed. Left, low, from that
review: slow waits that add to 768 frames within one program still look like a silent card; `tests/launcher.mjs` `late` would also pass with a
512-frame limit.
Sent to the
board's card on 2026-12-30; the owner looked and said "everything looks good". Which checks of `RUNBOOK.md` (launcher,
F1-F8) were done was not said, so none is marked passed.

**Next board check (owner, not yet done):** open Programs (CAPS SHIFT + `O`), choose an icon other than the first, take
the card out, press `R`, put it back, press `R`: the same program should still be chosen. (The other launcher fix, a
program file that fails slowly, cannot easily be caused on the board: lab only.)

## Rules for this work (owner)
- Orchestrate with subagents: Haiku runs tests, Sonnet builds, **Opus reviews all code**. A problem not solved after two
  attempts goes to Opus, then Fable. Name the model on every call. The owner has agreed to Opus and Fable for this project.
- Add clear improvements, not a bare port. Use the chip's own commands for drawing.
- Commit as the work goes; commit and push once a stage passes tests and review (`nchiker/LeapG-Next`, public since 2026-12-31).
- Board tests are the owner's; collect them in `RUNBOOK.md`. The lab is not the board.
- Never edit `~/Projects/2068-Hardware-IDE`, `~/Projects/LeapNext` or `~/Projects/LeapG`.

## Where it stands
Stages 1-7 are built, Opus reviewed, fixed, pushed (8: see above): windows and dialogs, Write (ruler, pages, Find and Change, faces,
pictures), Paint, API 17, all 1,792K. All suites passed on the last code. **From these stages the board has run only the
Paint probe** (all passed); the owner's board tests in `RUNBOOK.md` are still to report. A fault found there comes before
new work, above all anything in saving to the card.

`docs/GUIDE.md` is the short user guide. Waiting for the owner: the decisions at the end of `RUNBOOK.md`. The card may still hold the probe's set (`ROMS/PROBE`);
the owner removes it in a PC (`fpga-send` cannot delete). The PC IDE is a study only (`APP_IDE_STUDY.md`). `LICENSE` is MIT (owner, 2026-12-31); the fonts keep their own (`fonts/`, `FONTLIC.TXT` in the set).

## Commands
| Do | Command (in the repo root) |
|---|---|
| Everything: builds and every suite (long: run it in the background) | `node tools/test-all.mjs` |
| Build the desktop set and `build/lgp` | `node tools/build-desk.mjs` |
| Screens | `node tools/shot-pointer.mjs`, `shot-menu`, `shot-calc`, `shot-puzzle`, `shot-note` |
| One program of your own | `node tools/run-program.mjs programs/x.asm [keys]` |

Sending to the card: `RUNBOOK.md`, "Send a build to the card". The card needs `ROMS/STORAGE.BIN` (for `c:`). Send the set
and every `.LGP` together.

## Keys
With the pointer: Alt / F1 clicks. CAPS SHIFT + `O` or `3` opens "Programs" (icons; `docs/LAUNCHER.md`); `1` `2` raise the tests' two counters (nothing on the card); `x` close; CAPS SHIFT +
`5 6 7 8` move; `o p q a` size; CAPS SHIFT + `C` desk colour; CAPS SHIFT + SPACE held stops a stuck program. A program that
takes every key (Calculator, Notepad) gets `1 2 3 x o p q a` itself while in front: use the pointer for those jobs. It also
gets CAPS SHIFT + letters (`src/desk.asm` `keys`), so with Files, Notepad or Write in front CAPS SHIFT + `O` and `C` do not
work: use the Leap and View menus.

## Choices made while the owner was away (change any)
- A closed loaded program forgets its place. Loaded ones that were open come back after a restart.
- Arrow keys no longer move windows by themselves (CAPS SHIFT + 5-8 still do).
- Menus are modal: programs pause while one is open.
- Notepad and Write: with a mouse the arrows move the text cursor, not the pointer. Closing with changes asks.
- The border takes the desk's colour.

## Traps
- SYS overlay room is short since the desktop icons' art (about 1,000 bytes free). Resident part 3: about 100.
- Video memory: picture 1 lines 272-303 hold `G_ICON`'s icons (x 0-159) and the desktop's (x 160-447).
- Drawing calls change IX and IY. Slot 4 is both program code and the window onto video memory.
- `G_FTEXT` shows a command bank over slot 1 while it copies a glyph: that code is below `$2000`, and the interrupt puts the
  bank away while it runs (it saves and restores register `$32`). Never call into slot 1 while a bank is shown.
- Slots 0 and 1 are write protected: a variable of code there is lost without a sound. Put it in `$7000` or slot 7.
- Slot 2 is a kernel overlay (`src/overlay.asm`): resident code reaches it only through the `x_` entries, and no pointer
  into it is kept. A test that pokes strings or scratch must not use kernel code addresses ($6C40-$6CFF is free; $6900-$69FF is
  `K_FCOPY`'s buffer, fine only in a test that makes no copy).
- Only the interrupt writes the sprite registers; everything else writes the shadow at `$E750`.
- Slot 7 variables are spread: `$E000-$E0FF` drawing, `$E100-$E4FF` windows and programs, `$E700` loading, `$E730` pointer,
  `$E7E0` menus, `$F000` kernel. A word variable once overlapped its neighbour (`MW`): check both bytes.
- `I` is a register: not a label.
- A directory name of 12 characters has no zero after it.

## Later, not asked for yet
`DESIGN.md`'s phase 6.
