# Paint (contract, 2026-12-29; stage 6 of `RUNBOOK.md`)

**Built 2026-12-29, lab only, not yet seen on the board** (`programs/paint.asm`, `src/pic.asm`, `tests/paint.mjs`). Where
it differs from the text below, which is kept as written:
- The kernel calls are **API 14** (12 and 13 were taken), named `K_VIEW`, `K_VDRAW`, `K_VFLOOD`, `K_PATTERN` for the
  `G_` names; `docs/PROGRAMS.md` lists them.
- No `K_PICGET` (`K_BLIT` reads the clipboard) and no `K_PRINTPIC` (Paint writes its own PostScript).
- FatBits has no 1:1 inset. Its bucket shows the place 1:1 for the moment of the fill, so it uses the chip too.
- A colour is edited as six hex digits (RRGGBB), not +/- rows.
- The bucket is not mirrored.
- It takes a document from another program (API 18, `docs/PROGRAMS.md`), as its Open does.

A program along the lines of MacPaint, in 16 colours: `programs/paint.asm`, `PAINT.LGP`. It uses the chip wherever the
chip can do the job (`CLAUDE.md`). Chip facts: Hardware-IDE `docs/SCLD2_REGISTERS.md`, `docs/DMA.md`, `CHIP_AUDIT.md`.
Speeds below are estimates unless marked. **Section 8 (board probe) comes before any Paint code.**

In this file x is in pixels (0-511) and y in **screen lines** (0-383), not the kernel's 2-line units.

## 1. Window
One window, opened zoomed (all of the area under the menu bar). One Paint at a time (opening it again raises it).

| Part | Where | Holds |
|---|---|---|
| Tools | left, 2 columns of 24x24 | the tools; below them line width 1, 2, 4, 8 and ink / paper |
| Canvas view | the rest, up to 448 x 288 | the picture, at 1:1 or FatBits |
| Bar | bottom, 2 rows of 16 lines | 16 colours; 16 patterns. Click = ink, CAPS SHIFT + click = paper |

- **The view is the largest rectangle on whole 8x8 cells inside its place;** the margin is grey. The chip's windows (used to
  clip and to wall in a fill) lie only on cells, and windows move in 2-pixel steps. When the Paint window moves, `tick`
  sees it and repaints the whole window.
- **Scrolling:** the canvas is 512 x 384. Scroll with the hand tool, or the arrows (mouse fitted), in steps of 8. So canvas
  cells are always screen cells, and patterns never shift. No scroll bars (as MacPaint).
- Minimum size: tools, bar and a 160 x 128 view.
- Menus: File (New, Open, Save, Save As, Print), Edit (Undo, Cut, Copy, Paste, Clear, Select All, Invert), Options
  (FatBits, Mirror left-right, Mirror top-bottom, Filled shapes, Edit colour..., Edit pattern..., Standard colours).

## 2. Where the canvas lives
The **master** is the committed picture, off screen in video memory. **The screen shows master plus any preview.**

| Video banks | Address | Holds |
|---|---|---|
| 0-11 | 0 | the screen (picture 0) |
| 12-23 | 98,304 | canvas buffer A: 512 x 384, 256 bytes a line, 96K |
| 24-35 | 196,608 | picture 1: the kernel's letters and icons; Paint takes lines 304-311 for its pattern strip |
| 36-47 | 294,912 | canvas buffer B |
| 50-61 | 409,600 | an open menu keeps what it covers here (`src/menu.asm`); no program runs meanwhile |
| 56-61 | | FILL's work maps (overwritten by every fill) |

- A and B are master and Undo. **Before each change:** copy master to Undo (one linear DMA, 24 goes). **Undo swaps the two
  bank numbers** and repaints, so Undo twice is redo. One level, as MacPaint.
- The kernel reserves banks 12-23 and 36-47 for Paint. Nothing else may use them (no menu save-under there).
- **Limits:** one canvas, 512 x 384 (MacPaint's 576 x 720 page would be 207K a copy). Video memory is not cleared at
  power-on, so Paint clears both buffers in `init`.
- **Covered, moved, zoomed, menu or dialog up:** the master is untouched. `draw` copies the needed part of the master to
  the screen, clipped by the kernel. Paint draws outside `draw` only while it is the front window, which is always
  wholly on screen. Chip windows are closed again before any call returns.
- **Committing:** after a stroke, copy its bounding box (widened to whole bytes) from screen to master by DMA. Only valid
  if the screen there is clean: the kernel delivers clicks only after its damage is painted and its message line is
  gone. This must be tested.
- The picture is lost when Paint closes or the machine restarts. Closing, New and Open ask if there are changes.

## 3. Tools
All drawing is on screen through chip window 2 set to the view (the chip clips), then committed. **Mirror** repeats every
point, stamp or shape with mirrored canvas coordinates (2 or 4 times).

| Tool | Done by | Software part, and why |
|---|---|---|
| Pencil (1 dot) | 8 for the first dot, 7 to each new pointer place | command 7 leaves out its first dot. As MacPaint: starting on the ink colour draws paper |
| Brush (8 shapes) | a stamp of box spans (4) along the path | the path's points: the chip has no thick line. Patterned: spans copied (5) from the pattern strip |
| Spray | command 8, about 24 dots a tick | random places |
| Eraser | box (4) in paper along the path; double click its icon clears the view | path as the brush |
| Line | width n = n command 7 lines, offset on the minor axis | CAPS SHIFT holds 0, 45, 90 degrees |
| Rectangle | four boxes; filled: one box, or the pattern strip copied 8 lines a command | strip is built by the processor when the pattern changes |
| Circle | 14 (outline; width n = n radii, check for holes) | filled: one box a line, spans worked out in software. No ovals (the chip has none) |
| Bucket, solid | **12 FILL, rule B, colour rule off**, chip windows 2-5 walling everything but the view | |
| Bucket, pattern | the same in a colour unlike the seed's; then, where screen differs from master, write the pattern's colour | the chip has no patterned fill. About 64K compared, estimate 0.2 s |
| Selection | rectangle; drag inside moves it, CAPS SHIFT + drag copies it; corners stay even in x | float kept off screen (below), moved by DMA; opaque |
| Hand | copy (5) on screen, then DMA the bare strip from the master | |
| Eyedropper | question `$80` | |
| FatBits (8 x 8) | a box (4) for each canvas dot, changed ones only; a 1:1 inset copied from the master | pencil, eraser, bucket only; writes go to the master. The chip cannot scale |

- **Bucket limits:** it fills only the visible part of the canvas (the chip fills the screen's picture). While it runs
  nothing else may be sent to the chip: the call waits, polling `$52`, and Esc stops it. The pointer still moves. FatBits
  has no screen copy to fill, so it needs a software fill of the master (row spans).
- **Previews** (line, shapes, marquee): draw on screen; to move, copy the master back over the old preview, line by line
  (only the spans it touched), then draw again. **No XOR:** the chip's OVER and FLIP use cell records and would damage a
  multicolour picture.
- **The float** (selection being moved, pasted) is held in added memory, in banks taken from the kernel's pool for as
  long as it floats; a click outside drops it into the picture. No banks: "Not enough memory".
- **Invert** is software (no chip command): colour n becomes 15-n, row by row through a buffer.
- Keys: right Ctrl + N O S P Z X C V A as elsewhere; F FatBits; CAPS SHIFT + click = paper colour or constrain.
- **Palette editing:** a dialog with three +/- rows (red, green, blue) for one entry, registers `$42`/`$43`. Entries 0, 15
  (black, white) and 1-3 (desk, border) are fixed; 4-14 may change. **The palette is the whole screen's,** so menus and
  other windows change with it while Paint is in front; the kernel puts the standard one back when it is not. The
  picture's palette is saved in its file. Undo does not undo colours.
- **Pattern editing:** an 8 x 8 grid of boxes; patterns are two colours (the current ink and paper). Saved in the file.

## 4. The file, `NAME.PNT`
    "PNT1", width (word, 512), height (word, 384), flags (0), palette (48 bytes), patterns (16 x 8), then every row
    row: db type : 0 packed, then PackBits of 256 bytes (n 0-127: n+1 bytes follow; 129-255: next byte 257-n times)
                  1 same as the row above        2 same as 8 rows above (patterns)
- Size: blank 0.6K; ordinary drawings 3-30K (guess); worst 99K.
- At the card's 8 KB/s: under 4 s for ordinary ones, **about 12 s worst**, with the machine busy. Written in 4K pieces
  (`K_WOPEN`/`K_WRITE`), so no single wait nears the card code's limit (60 s for a file being written) (to be tested). "Saving..." is drawn first.
- Loading needs reading in pieces, which the kernel lacks. A file of the wrong magic or size is refused before the
  canvas is touched; a read that fails part way says so, and Undo gives the old picture back. After a load that worked
  there is nothing to Undo (the old picture would come back under the new file's name, and Save would write it there).

## 5. The picture clipboard (Write reads it in stage 7)
Separate from the text clipboard (4K, unchanged). Held by the kernel in added memory: banks taken from the pool on Copy,
the old ones given back; not enough banks = "Too big to copy", the old clipboard kept.

    "LPIC", db 1 (version), db 0, width (word, even, 2-512), height (word, 1-384), palette (48 bytes),
    then height rows of width/2 bytes, two dots a byte, left dot high, not packed (at most 96K + 58)

Lines are screen lines, dots square on a 4:3 monitor. Write needs only: ask the size (`K_PICINFO`) and draw part of it at
a place, clipped (`K_BLIT` from the clipboard). How `.WRI` stores a picture is stage 7's contract.

## 6. Printing
No printer port: File > Print writes `NAME.PS`, as Write does, on Letter or A4. Level 2 PostScript: an `/Indexed
/DeviceRGB` colour space with the picture's 16 colours, a 4-bit image, data through `/ASCII85Decode` and
`/RunLengthDecode` (the file's PackBits rows, without row types 1 and 2). An existing `NAME.PS` is replaced only after asking.
Scaled to the page width inside 72 point margins
(512 dots = 468 points on Letter). Typical 5-40K, worst 125K (about 16 s).

## 7. Kernel additions (API 13; added at the end of the table)
| Call | Does |
|---|---|
| `K_POINTERL` | `K_POINTER` with y in screen lines. Without it only every other line can be drawn |
| `K_BLIT` | copy a rectangle between surfaces (screen, video address, added memory, program memory; each with a stride) by DMA, a go a line, looping on MORE; clipped when the target is the screen. It does the screen repaint, commit, Undo copy, float, FatBits reads and row buffers |
| `G_VIEW` | open / close chip window 2 on a cell rectangle; selects window 0 again on close |
| `G_POINT`, `G_LINE`, `G_CIRCLE`, `G_BOX` | commands 8, 7, 14, 4 in the view, line resolution, all 16 parameter bytes sent |
| `G_FLOOD` | walls (windows 2-5), command 12, poll, Esc; closes them |
| `G_PATTERN`, `G_PATBOX` | build the strip in picture 1; fill a box from it (command 5 from picture 1) |
| `K_PALETTE` | a window's own palette, applied while it is in front |
| `K_ROPEN`, `K_READ`, `K_RCLOSE` | a file read in pieces |
| `K_PICPUT`, `K_PICINFO`, `K_PICGET` | the picture clipboard |
| `K_PRINTPIC` | section 6 |

This is the first use of the DMA in LeapG-Next (`NEEDS.TXT` already asks for it): never use it from the interrupt, and put register
`$27`'s selection back. `K_BLIT` is also what `CHIP_AUDIT.md` C (`G_IMAGE`, editor moves) wants.

(`K_ROPEN`, `K_READ`, `K_RCLOSE` are built, API 12, with bigger programs: the other calls here will be API 13.)

## 8. Board probe, first (owner)
Not yet seen on the board: `FILL` in mode 5, and DMA from video to video. A small set of its own, `tools/probe-paint.mjs`
(card folder `ROMS/PROBE`, with a command bank so the hardware is switched on). It shows PASS or FAIL and a time for each,
and checks itself by reading video memory back.

| # | Does | Good if |
|---|---|---|
| 1 | draw a picture; DMA 96K to bank 12, on to bank 36; clear; DMA back | bytes equal; time of one 96K copy |
| 2 | restore a 448 x 288 area a line a go, 20 times | bytes equal outside and in; time (target: under 30 ms once) |
| 3 | walls in windows 2-5, `FILL` rule B of a blank view, then of a maze | filled inside only; screen outside, picture 1 and banks 12-47 unchanged; times |
| 4 | the same fill, stopped by a key | stops; the machine goes on |
| 5 | lines, points, circles and boxes through window 2 across its edges | nothing outside; the first dot of a line as the lab |

If 1 or 2 fail or are slow: canvas copies go by the processor through `$E0` (about 5 times slower, estimate). If 3 fails:
the bucket is a software fill.

**Result (board, 2026-12-29): all passed.** DMA copy 96K 14.7 ms: the Undo copy at the start of a stroke stays. Restore
23.5 ms. `FILL` 69.9 ms blank, 235.5 ms worst maze: the bucket uses `FILL`; speed claims for it use these, not the lab's.

## 9. Tests (lab, `tests/paint.mjs`; random bytes in memory first; a planted fault for each group)
- Each tool, plain, mirrored, patterned and clipped at each view edge, against a JavaScript model of the canvas.
- Screen equals master (in the view) after every operation; after cover, move, zoom, scroll, menu, dialog, and another
  program's drawing. Undo twice. Nothing outside the view or in other banks changes. Chip windows left closed.
- `.PNT` round trip (blank, noise = worst case, patterns), bad and cut files, card gone. Clipboard block against its
  format; no banks leaked. `.PS` rendered by Ghostscript and compared with the canvas.
- The lab's `FILL` and DMA times are not the board's: speed claims come only from the board.

**Build order:** probe; `K_BLIT`, window, pencil, eraser, Undo, save and open; shapes, brush, spray, bucket, patterns;
selection, clipboard, FatBits; colours, print.

## 10. Open risks
1. DMA video to video on the board: untested, and its movers are byte-serial, so it may be slower than the model
   (guess: 30 ms for the Undo copy, which is felt at the start of every stroke; if so, copy after the stroke ends).
2. `FILL` in mode 5 on the board: unrecorded. The worst shapes took 1.5 s on the bench in mode 6.
3. Previews may flicker: restore and redraw are not timed to the beam.
4. Committing from the screen: anything left over the view (kernel line, a late repaint) would enter the picture.
5. Room: the new calls must fit the kernel's slots, and Paint its 16K code and 8K data. Neither is measured.
6. The shared palette makes colour editing change the desktop's look; the owner may prefer to leave it out.
7. Speed of following the pointer with mirror, wide brushes and patterns: one tick a frame; fast strokes become straight
   segments.

Not in this version: text in the picture, lasso, ovals, rotate and flip, a larger canvas. Text is the first to add.
