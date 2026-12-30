# Hand-off (2026-12-30): next is runbook stage 8, Files

Read this, then `CLAUDE.md`, then `docs/RUNBOOK.md` and `docs/FILES.md`. Design: `docs/DESIGN.md`. Contracts:
`docs/CONTEXTS.md` (window kernel), `LOADING.md`, `POINTER.md`, `MENUS.md`, `PROGRAMS_DESKTOP.md`; for program writers
`PROGRAMS.md` and `src/api.inc` (API 17; Notepad and Write: `API7.md`; Paint: `PAINT.md`; dialogs: `API11.md`).

## Start here
**Build stage 8, the Files program, from `docs/FILES.md`.** Its kernel calls (API 18, step 1 and `K_RUNDOC`, `K_DOCGET`,
`KEY_DOC`; `docs/PROGRAMS.md`, "Files and documents") are built, lab only. The editors' part (Notepad, Write, Paint take a document; `tests/docopen.mjs`) is built too, lab only. The Files program is not. The owner asked for it on 2026-12-30
and said to start it in a new session.

Suggested order, each built by Sonnet and reviewed by Opus:
1. Kernel: `K_DELETE`, `K_FREE`, `K_FCOPY` with their tests (the card driver, `src/card.asm`).
2. `programs/files-mgr.asm` to `FILES.LGP` (`programs/files.asm` is already the built-in "Programs", the icon launcher, `docs/LAUNCHER.md`; leave it. The document icons for Files are in `tools/icons.mjs`).
3. `K_RUNDOC`, `K_DOCGET`, `KEY_DOC`, and Notepad, Write and Paint taking them. **Done** (lab).
4. Docs (`api.inc` notes, `PROGRAMS.md`, runbook board tests), full suites, commit and push.

Check the room first: `MEMORY_PLAN.md` says where kernel code can go (slot 2 overlays).

## Rules for this work (owner)
- Orchestrate with subagents: Haiku runs tests, Sonnet builds, **Opus reviews all code**. A problem not solved after two
  attempts goes to Opus, then Fable. Name the model on every call. The owner has agreed to Opus and Fable for this project.
- Add clear improvements, not a bare port. Use the chip's own commands for drawing.
- Commit as the work goes; commit and push once a stage passes tests and review (`nchiker/LeapG-Next`, private).
- Board tests are the owner's; collect them in `RUNBOOK.md`. The lab is not the board.
- Never edit `~/Projects/2068-Hardware-IDE`, `~/Projects/LeapNext` or `~/Projects/LeapG`.

## Where it stands
Stages 1-7 are built, Opus reviewed, fixed, pushed: windows and dialogs, Write (ruler, pages, Find and Change, faces,
pictures), Paint, API 17, all 1,792K. All suites passed on the last code. **From these stages the board has run only the
Paint probe** (all passed); the owner's board tests in `RUNBOOK.md` are still to report. A fault found there comes before
new work, above all anything in saving to the card.

Waiting for the owner: the decisions at the end of `RUNBOOK.md`. The card may still hold the probe's set (`ROMS/PROBE`);
the owner removes it in a PC (`fpga-send` cannot delete). Old agent worktrees are in `.claude/worktrees/` (ask before
removing them). The PC IDE is a study only (`APP_IDE_STUDY.md`). Before the repo goes public: a `LICENSE`, and the font
licences shipped with built sets.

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
With the pointer: Alt / F1 clicks. CAPS SHIFT + `O` or `3` opens "Programs" (icons; `docs/LAUNCHER.md`); `1` `2` raise the built-ins; `x` close; CAPS SHIFT +
`5 6 7 8` move; `o p q a` size; CAPS SHIFT + `C` desk colour; CAPS SHIFT + SPACE held stops a stuck program. A program that
takes every key (Calculator, Notepad) gets `1 2 3 x o p q a` itself while in front: use the pointer for those jobs.

## Choices made while the owner was away (change any)
- A closed loaded program forgets its place. Loaded ones that were open come back after a restart.
- Arrow keys no longer move windows by themselves (CAPS SHIFT + 5-8 still do).
- Menus are modal: programs pause while one is open.
- Notepad and Write: with a mouse the arrows move the text cursor, not the pointer. Closing with changes asks.
- The border takes the desk's colour.

## Traps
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
Key Caps; desktop icons and a trash can; `DESIGN.md`'s phase 6.
