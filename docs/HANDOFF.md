# Hand-off and runbook (night of 2026-12-28)

Read this, then `CLAUDE.md`, then `docs/DESIGN.md`. `docs/CONTEXTS.md` is the window kernel's contract.

## Where it stands
Branch `main`, pushed to `origin` (`nchiker/LeapG-Next`, private). Push only when the owner asks. Last code commit `ad6eaa6`.

Built: the drawing layer (phase 1); the window kernel with two resident programs, move, resize (2a); the call table and
program header (API 3); BREAK escape; whole-file load and save; saved settings; pictures and sprites; the "Harbour"
showpiece; `tools/run-program.mjs`.

**Seen on the board (owner):** phase 1 timings (text 31 / 25 / 10 ms at 8x). Phase 2a: "everything feels good", the one
complaint (text flashing on resize) fixed after. After the four additions: "all looks good", settings are still there after a
restart, and the balls run smoothly. The BREAK escape works (Counter hung with CAPS SHIFT + H closes and Harbour comes to the
front). **Not mentioned:** CAPS SHIFT + S / L in Counter. (After a restart only Harbour showed: a closed window is remembered; `1` reopens Counter. With no menus yet there
is nothing on screen to show that it can.)

## Runbook
| Do | Command (in the repo root) |
|---|---|
| Build the desktop set | `node tools/build-desk.mjs` -> `build/card/ROMS/LEAPG` |
| Window tests (random, against a full repaint) | `node tests/desk.mjs` (`SEED=1,2,3,4,7`; `PLANT=1` must fail) |
| Escape, card, showpiece | `node tests/escape.mjs`, `node tests/card.mjs`, `node tests/showpiece.mjs` |
| Drawing tests (own build) | `node tools/build-desktop.mjs && node tests/draw.mjs` |
| Screens | `node tools/shot-desk.mjs`; a program: `node tools/run-program.mjs programs/x.asm [keys]` |
| Send to the board (owner runs it; board on its menu, hold S1 2 s) | `cd ~/Projects/2068-Hardware-IDE && node tools/fpga-send.mjs ~/Projects/LeapG-Next/build/card/ROMS/LEAPG/* --to ROMS/LEAPG` |

- Run `build-desk.mjs` before its tests and last before sending. `build-desktop.mjs` also writes `build/HOME.ROM` (its card
  folder is `LEAPGT`).
- `build/desk/BANKS.BIN` has two counters (the window tests); `CARD.BIN` and the card folder have Counter and Harbour.

## Keys (until menus and the mouse)
`1` / `2` raise or reopen a window; `X` close; CAPS SHIFT + `5 6 7 8` move; `O` / `P` width; `Q` / `A` height; CAPS SHIFT + `C`
desk colour; CAPS SHIFT + SPACE held 1 s stops a stuck program. In Counter: CAPS SHIFT + `S` / `L` save or load the count;
`H` / `J` hang on purpose.

## Traps (each cost time)
- Drawing calls change IX and IY. Keep the window record's address in memory.
- Slot 4 is both program code and the window onto video memory: copy through `VBUF` (`$E600`).
- `tests/desk.mjs` fills `$F100`-stack with a pattern to measure depth: no variables there.
- `bit` leaves carry as it was. The card wait once returned a stale carry and left files open.
- A passing name in a directory is not a saved file: `tests/card.mjs` checks contents.
- sjasmplus does not substitute a macro argument inside a dotted name (`api.name`).
- The board is 60.11 Hz.

## Limits as built
- Exactly two programs and windows (`ASSERT NWIN <= 2`): records, titles and the settings buffer are packed into
  `$F080-$F0FF`.
- Settings are by window number, not by program name.
- `G_IMAGE` needs an even x. Sprites only for the front window, only wholly inside it.
- BREAK escape cannot catch a loop with interrupts off or a program that has damaged memory.

## Next
1. **Load programs from the card** (`DESIGN.md` 7a; suggested to the owner, not yet confirmed): bank pool, the window table
   to 14 with records and titles moved, `NAME.LGP`, settings keyed by name, and a small file picker (the full Files program
   is later).
2. **Phase 2b:** menus, events, toolkit, pointer, live dragging.
3. Phases 3-6 as in `DESIGN.md` section 11.

Open with the owner: the border colour; `docs/HARDWARE_REQUEST.md` (mouse, border) for a Hardware-IDE session.
