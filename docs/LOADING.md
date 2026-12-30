# Programs loaded from the card (contract, 2026-12-28; DESIGN 7a)

Written and built overnight while the owner was away; the choices marked (default) are easy to change.

## What the owner sees
- **CAPS SHIFT + O** (or `3`) opens **Open a program**: the card's `*.LGP` files, sorted. `J` / `K` move, ENTER opens,
  `R` reads the card again (default).
- A loaded program gets its own window and runs beside the others. `X` closes it and gives its memory back.
- Opening a program that is already open brings its window to the front.
- A refusal (no file, not a program, no memory, too many windows) shows one line at the bottom of the screen until a key.
- After a restart the loaded programs that were open come back, in their places. A closed one forgets its place (default).
- CAPS SHIFT + SPACE on a stuck loaded program closes it (a built-in one still starts afresh).

## The file
`NAME.LGP`: the image as at `$8000`, 22 to 16,384 bytes, with the header of `src/api.inc` and an API version no newer
than the kernel's. On the board `c:` files are sent with `node tools/fpga-send.mjs NAME.LGP`.

## Kernel
- 14 windows. Window n is program n. 0-2 are built in (Counter, the showpiece or a second Counter, Open a program).
- Added banks: 0-7 kernel (with its overlays), 8-13 built-in code, 14-16 their data, **17-63 the pool** (3 banks a loaded program: 15 would fit,
  the window table allows 11).
- Count first, then take: a refusal changes nothing.
- Slot 7: window records `$E100`, front order `$E1E0`, program table `$E200`, bank map `$E2E0`, titles `$E320-$E4DF`,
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
