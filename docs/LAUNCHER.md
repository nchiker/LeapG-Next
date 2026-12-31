# "Programs" and the icons in `.LGP` files (API 19; approved by the owner from a mock-up, 2026-12-30)

Built-in window 2 (`programs/files.asm`, `api.inc` only). CAPS SHIFT + `O`, `3`, or Leap > Programs...

## What the owner sees
- A grid of the card's `*.LGP` files, sorted by file name: a 48x48 icon and the program's name; the chosen one on pale
  blue. A program with no icon of its own gets a plain one and its file name.
- A click chooses, a double click (half a second) or ENTER opens. `J` / `K` next and previous; with a mouse the arrows
  move about the grid (without one they move the pointer, as everywhere); Page Up / Down; `R` reads the card again.
- The window may be any size: the columns follow the width; rows that do not fit are reached by the keys or the scroll
  bar (a click above or below the thumb pages). Up to 96 programs.
- While a program loads, "Opening <name>..." is on the bottom line (also at a restart and for `K_RUNDOC`).

## Reading the card
The window is painted first. Then the directory is read, and then one file a turn: 57 + 20 + 1,152 bytes of each, the
ones on show first. What has been read is kept by name and size, so asking for the window again reads only new or
changed files; `R` reads all again. When the window comes to the front (`K_FRONT`, API 20) the directory is read again
too, and nothing is painted if the names and sizes are the same. A file changed without a change of size needs `R`. The chosen program stays chosen when
the list changes. A card that does not answer costs one wait (13 s), not one a program; the next asking tries again, also for a file that
failed to load (its plain icon is not kept).

Icons are kept in pages of the launcher's own (`K_PGTAKE`), 7 to 8K, only as many as have been read: 1 page for up to 7
programs with icons, 14 for 96. They are not given back while the desktop runs. If there is no memory for one, that
program shows the plain icon.

## The file (`tools/lgp.mjs`)
Bit 7 of the version byte (header byte 14) says that an **icon block** follows the file's first 57 bytes. The rest of the
file (the image from byte 57, then an `LX` program's code pages) comes after the block. The loader leaves the block out,
and clears the bit: the program's memory is exactly what it was.

| Offset in the block | Bytes | |
|---|---|---|
| 0 | 2 | `"IC"` |
| 2 | 2 | the block's whole length, 1,172 to 8,192 (more than 1,172 is skipped: room for later) |
| 4 | 16 | the name shown, zero filled, up to 15 characters (32-126); empty: the file's name |
| 20 | 1,152 | the icon, 48 x 48, two pixels a byte, left high; colour 1 is see-through |

- A file with a block is at least 57 bytes of image (pad a shorter one).
- Files without a block work as before. **A kernel before API 19 refuses a file with a block** ("not a program"): its
  version byte reads as too new. This costs nothing: a program built against a newer `api.inc` says a newer version and
  is refused there anyway.
- `tools/build-desk.mjs` puts the blocks on the shipped programs. `tools/run-program.mjs` builds a program into the set,
  not a file. For a file of your own: `withIcon(image, name, pixels)`.

## Icons (`tools/icons.mjs`)
One source for all programs, written to `build/icons/*.bin` by the desktop build. 48x48: the eight programs, `generic`,
and, not used yet (Files uses the 16x16 ones), `doc-wri`, `doc-txt`, `doc-pnt`, `doc-ps`, `doc-unknown` (also together, in that order,
as `docs.bin`). 16x16 for rows of a list: `generic-16`, `doc-*-16` and `docs-16.bin`.

## Kernel (API 19)
- `G_IMAGEK` (A = see-through colour): the pixels go by DMA to picture 1's spare lines 320-383 and the chip's see-through
  copy puts them on the screen.
- `K_FRAMES`: the frame counter, for the double click.
- `K_GRAB` with A = 3: the arrows and pages are the program's, the plain keys stay the desktop's.

## Tests
`tests/launcher.mjs`: the block in every shipped file; memory after loading equals the image; bad blocks refused with
nothing taken; icons on the screen pixel for pixel; columns, scrolling and 96 programs; clicks, double clicks and keys;
what is read again and what is not; the loading line.
