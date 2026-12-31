# Programs loaded from the card (contract, 2026-12-28; DESIGN 7a)

Written and built overnight while the owner was away; the choices marked (default) are easy to change.

## What the owner sees
- **CAPS SHIFT + O** (or `3`, or Leap > Programs...) opens **Programs**: the card's `*.LGP` files as icons (API 19:
  `docs/LAUNCHER.md`, which also has the icon block a file may carry).
- A loaded program gets its own window and runs beside the others. `X` closes it and gives its memory back.
- Opening a program that is already open brings its window to the front.
- A refusal (no file, not a program, no memory, too many windows) shows one line at the bottom of the screen until a key.
- After a restart the loaded programs that were open come back, in their places. A closed one forgets its place (default).
- CAPS SHIFT + SPACE on a stuck loaded program closes it (a built-in one still starts afresh).

## The file
`NAME.LGP`: the image as at `$8000`, 22 to 16,384 bytes, with the header of `src/api.inc` and an API version no newer
than the kernel's (a bigger program: "Programs with pages" below). On the board `c:` files are sent with `node tools/fpga-send.mjs NAME.LGP`.

## Kernel
- 14 windows. Window n is program n. 0-2 are built in: on the card only 2 ("Programs"); 0 and 1 are empty there (no "LG"
  header: the window's height stays 0 and nothing opens it). The tests' own set has two counters in them. An older
  `LEAPG.CFG` that names an empty one is read, and that entry passed over.
- Added banks: 0-7 kernel (with its overlays), 8-13 built-in code, 14-16 their data, 17 the clipboard, **18-223 the pool** (3 banks
  a loaded program and its pages; the window table allows 11 programs). The bank map (`BMAP`, resident, a byte each of
  224) holds 0 (free), `$FF` (the kernel's, or not fitted: the start reads register `$18`, so a 512K machine has 18-63)
  or the owning window + 1; a program's page banks are at `$7E00`, 32 a window.
- Count first, then take: a refusal changes nothing.
- Slot 7: window records `$E100`, front order `$E1E0`, program table `$E200`, titles `$E320-$E4DF`,
  settings buffer `$EE00`.
- API 4 adds `K_DIR` (16 directory entries a call) and `K_RUN` (open a program; done after the caller returns).
- `LEAPG.CFG` version 2: `"LG", 2, colour, open, entries`, then 14 bytes an entry (8 bytes of name, or 1-3 for a built-in;
  x, y, h, w), the open ones first, front first. A version 1 file is ignored (the desktop starts as new, once).

## Tests (`tests/load.mjs`)
Listing and sorting; open, raise, close; banks returned (open and close many times); every refusal leaves windows, banks and
picture as they were; restart brings programs back; a missing file at restart is skipped; BREAK in a loaded program's
`init`, `key` and `draw`; random operations with several loaded windows against `K_PAINTALL`; deepest stack.

## Board check (owner)
Send the set and `COUNTER.LGP`; CAPS SHIFT + O; ENTER; type into it; `X`; open again; restart the machine.

## Programs with pages (format 2, API 12)
A program may ask for up to 32 more 8K banks (16 before API 15), its **pages**: code pages, loaded from its file, then data pages, zero at
start. They are numbered code first, from 0. The header says `"LX"` for `"LG"` and, after 31 bytes kept for the title:

    ds $8035-$,0
    db CODE_PAGES, DATA_PAGES           ; $8035, $8036: 32 together at most
    dw BASE_END-$8000                   ; $8037: the base image's length, 57 to 16,384

The file is the base image (exactly that long) and then each code page whole, 8,192 bytes each, assembled for `$A000`
(`tests/fixtures/multi.asm` shows how, with `DISP`). A file of any other length is refused: cut and overlong files are
found. An older kernel says it is not a program for this desktop.

**Order:** the header is read (`K_ROPEN`, `K_READ`), checked, and 3 + code + data free banks counted; only then are any
taken. Too few: "Not enough memory", nothing changed. A file that fails or has the wrong length later gives every bank
back. Closing the window or BREAK gives them back too.

**Calls** (`src/api.inc`): `K_BANK` shows one page at `$A000`; `K_MOVE` copies between the program's own memory and pages
by DMA; both refuse what is not the program's. (The machine does not protect banks: a program that writes the slot
registers itself can reach anything.) `K_ROPEN`, `K_READ`, `K_RCLOSE` read a file in pieces.

**While running** (API 15): `K_PGTAKE` adds data pages (zeros), `K_PGGIVE` gives back the last of those taken.

**Tests** (`tests/banks.mjs`): banks and page table after loading; refusal by count; cut, overlong and bad files and a
card that fails part way; banks back on close and BREAK (also in `init` with a page shown); `K_MOVE` edges and random
against a model, no other bank changed; two programs; the stream read; the clipboard; a restart.

**Board check (owner):** nothing of this has been on the board. It uses the DMA from added memory to added memory, which
the Paint probe did not try (it tried video memory). `PROBE12.LGP` checks it (`docs/RUNBOOK.md`; `tools/probe12.mjs`,
tested by `tests/probe12.mjs`).
