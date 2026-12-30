# SCLD 2 chip audit for LeapG-Next (2026-12-29)

Read-only: nothing in either repo was edited or built. All speed gains below are estimates, not measurements.
"RTL" = in Hardware-IDE `fpga/rtl`; "board" = a board check is written down in Hardware-IDE `docs/`; "seen in LeapG" = the owner has seen LeapG-Next using it.
Caution: the headers of `SCLD2_REGISTERS.md` and `DMA.md` are out of date ("not yet on the board"); `FPGA_PROGRESS.md` and `OWNER_CHECK.md` are newer.

## 1. What the chip has

The command set in the FPGA is `VALID = 32'h00075DFE` (`scld2_conn.v:8`, decode at `scld2_front.v:120-126`): 1-8, 10, 11, 12, 14 and the questions $80-$82, plus $83/$84 in the sprite unit. **9, 13, 15 have no program.**

| Capability | FPGA | Board | Notes |
|---|---|---|---|
| Modes 1-6, pictures | RTL | yes (mode 5 seen in LeapG) | modes 3-6 monitor check of the release build not recorded |
| 1 clear window, 2 scroll window up | RTL | not recorded for mode 5 | 2 is whole cells (8 lines) and up only |
| 3 window-cursor letter | RTL | via LeapNext scrolling windows | 8x8 |
| 4 box (set; OVER, FLIP, outline by parameter 15) | RTL | plain box yes; OVER/FLIP/outline bench only | OVER/FLIP depend on cell records |
| 5 copy, overlap safe, from either picture | RTL | yes (LeapG desk, window move) | odd edges a pixel at a time; source/dest of different x parity is per pixel; **no scaling, no mirroring** |
| 6 see-through copy | RTL | yes (LeapG icons) | about 2.5x slower than 5 on the board (97 vs 38 ms for a text page, DRAWING.md) |
| 7 line, 8 point | RTL | yes (check 13, modes 3-6, debug build) | 1 dot thick |
| 9 redraw stock view | **no** | - | irrelevant here |
| 10 complete letter (8x8 pattern, cell position) | RTL | yes (LeapNext text) | only 8x8, only on cells |
| 11 sprite shape from picture | RTL | not recorded | |
| 12 FILL (rule A or B) | RTL | yes in modes 1-4 (FPGA_PROGRESS); **mode 5 not recorded** | writes video banks 56-61; slower than lab |
| 13 string, $5E, chip fonts | **no** | - | do not design on it |
| 14 CIRCLE (outline, circle only) | RTL | yes, including mode 5 (owner, 2026-12-26) | |
| $80 point, $81 cell, $82 screen | RTL | not recorded | $80 gives the colour number |
| Colour rule (parameter 15 bit 1) | RTL | bench only | |
| Cell records $5B/$5C, FLASH | RTL | FLASH yes (modes 1/2) | direct video writes and DMA do not update records |
| Windows 2-7, covered cells | RTL | yes (LeapNext, 4x) | covered cells are not drawn and are walls to FILL |
| Palette $42/$43, border = entry 0-7 | RTL | yes | 16 entries shared by the whole screen |
| Two pictures $46/$47, flip pending | RTL | yes | LeapG keeps its atlas in picture 1 |
| View offset $68-$6B | RTL | yes (camera, 12-22) | moves the whole picture, menus included |
| Sprites $60-$64, 16x16, 16 a line, $64 bit 3 | RTL | yes, modes 5/6; bit 3 on 12-29 | LeapG: 2 pointer + 16 program |
| $83 touches, $84 overlap | RTL | yes | |
| Video window $E0/$48 | RTL | yes | CPU reads unbuffered, so slower |
| $65 frame counter, $66/$67 line | RTL | not recorded | |
| DMA $F0-$FF (copy/fill between own RAM, added memory, video) | RTL | **yes, video DMA included** (OWNER_CHECK program 1, 2026-12-27) | linear only (no stride), 4,096 bytes a go, processor waits; part of the `*` command hardware |
| Stock screen watch $45 | RTL | modes 1-2 release, 3-6 debug | not used by LeapG |
| Mouse ports, border | RTL | yes (12-29) | used |

## 2. Where the processor does what the chip could (by value)

### A. Editor scrolling: use command 5. Highest value
- `programs/write.asm` (`update` about l.1093, `rowsig` diff, `drawrow` l.4200, `G_FTEXT` l.4333) and `programs/notepad.asm` (`update` l.570, `scrollto` l.2146). Neither calls `G_COPY`. When TOP changes, every row signature differs and every visible row is drawn again.
- Replace with: `G_COPY` of the surviving band, shift the signatures, paint only the exposed row(s). Covers line scroll, wheel/bar drag by a few lines, Return and line delete in mid-text (rows below move).
- Gain: Write is largest. `PROGRAMS.md` gives 25-30 ms per full `G_FTEXT` line (lab, 8x), so a 15-row repaint is of the order of 400 ms against a copy of some ms plus one row: about 10x. Notepad (atlas text, window in about 25 ms on the board): perhaps 2-3x.
- Obstacles: the source must be on screen (front window only; clear the kernel message line first, as `k_move` does; not with a menu or dialog up). Pointer and program sprites are not part of the picture, so no problem. Write rows have varying heights: compare by pixel top. Scroll bar, ruler and status are outside the band. Same x for source and target, so byte alignment costs only the odd edges. Cell records are only carried for whole cells; LeapG's opaque drawing does not use them. Probably wants one kernel call (flush, clip, copy, invalidate the strip).
- Command 2 is not suitable: 8-line cells, up only.
- Effort: medium (1 kernel call plus both editors).

### B. Typing within a line: copy the tail
- Write redraws the whole changed row through `G_FTEXT`. Instead copy the tail right or left by the letter's advance (command 5, overlap safe) and draw only the new letter.
- Obstacles: advance parity (a move by an odd number of pixels is a pixel-at-a-time copy), italic overhang, centred/right/justified lines (still redraw), wrap. A cheaper first step is to redraw from the changed character only (not a chip matter).
- Gain up to the row's length (5-20 ms a key). Effort medium.

### C. DMA for bulk byte moves
- Editors' insert/delete moves: the `ldir`/`lddr` in `write.asm` (about l.1284-1292, text and attributes) and `notepad.asm` (l.816, 980, 1161). DMA place 1 (program memory is added memory; place 0 is the 2068's own RAM, not what is paged over it), loop on MORE, overlap handled. About 4 ticks a byte against 21+ T for LDIR: about 5x on a large tail. Effort small-medium (a kernel call that turns a program address into place/bank address). Not from interrupt code.
- `G_IMAGE` (`src/sprites.asm`): today LDIR to VBUF then LDIR to video, per line. One go per line straight from program memory to video (place 2): perhaps 5x for a 192x96 picture. No stride, so set addresses each line. Effort small-medium.
- `G_SHAPE`: same, one go; gain negligible (256 bytes, at start only). Command 11 needs the shape already in the picture, so it does not help.
- Not worth it: `fload` and the string copy in `ftext.asm` (command banks are not a DMA place; tiny), settings, calculator copies.

### D. Close a menu by copying back what was under it
- `src/menu.asm:493 menuclose` calls `damage`, so covered windows repaint (Write rows through `G_FTEXT`). Before opening, copy the menu rectangle to free video memory (command 5 with `$47`=1), copy back on close.
- Room: picture 1 lines 304-383 (512x80) are the only command-addressable free area; a tall menu can be saved in columns (a 160x170 menu in three 80-line pieces). A 360-wide dialog or the 440-wide file box does **not** fit unless the atlas is reorganised; banks 12-23 (free in mode 5, 96K) are reachable only by DMA/CPU, line by line, which would work too (video-to-video DMA).
- Obstacle: a program that changed its window while the menu was up (must fall back to damage). Effort small-medium.

### E. `src/ftext.asm` `G_FTEXT` (the biggest CPU drawing loop, but no direct command)
- Paper is already a box. Ink is written pixel pair by pixel pair through `$E0` (`.row`/`.px`).
- Command 10 cannot replace it: fixed 8x8, cell positions; faces are 6x12 to 16x32, proportional. Command 13 is not in the FPGA. DMA cannot expand bits.
- Only chip route: a glyph cache in free picture memory, then command 5 (opaque, plain sizes) or 6 (italic, bare). Obstacles: only 80 free lines of picture 1 (20K at 4bpp; all faces and styles are over 100K), two x shifts per glyph, keyed copy is slow on the board, a command per letter still. **Measure before building.** Effort large, gain uncertain.
- Small piece: draw the underline as one box per run instead of per-row masks (small gain, small effort).

### F. Smaller
- File box list scroll (`src/filedlg.asm` `fd_scroll`): copy rows, draw one. Small gain, small effort.
- Selection highlight: FLIP (box operation 2) would invert without redraw, but it works from cell records, which `G_FTEXT`'s direct writes and plain boxes do not maintain. Do not use without a test that proves records are right.
- `draw.asm` `render`/`atlas`/`mkicons`/`mkdesk` (boot only, bit expansion): leave.

### Already right
`G_FILL`/`G_FILLN`/`G_HLINE`/clear (box), `G_FRAME` (four boxes on purpose: the chip's outline draws cell by cell in RTL), `G_COPY`, `G_DESK`, `G_ICON` (keyed copy), `G_TEXT`/`G_TEXTC` (atlas copy), window move, pointer and program sprites, dialogs and `desk.asm` chrome (all via these).

## 3. Paint: what to build on

| Feature | Use | Limit |
|---|---|---|
| Pencil, line | 7 (8 for a dot) | 1 dot thick; thick brush = stamp boxes or copies along the path |
| Brush shapes, spray | box, or command 6 stamp from picture 1 | 6 is slower than 5 |
| Rectangle | four boxes (or 4 for filled) | |
| Circle | 14 | outline only, circles only. No ellipse. Filled = 14 then FILL, or boxes per line |
| Bucket | 12 with **rule B** (parameter 15 bit 5), colour rule off | fills the whole picture: keep it in the canvas by opening windows 2-7 over the menu, tools and borders (cell aligned, so put the canvas on 8-pixel edges). Solid ink only. While running touch only `$52`; Esc writes 0. Kills banks 56-61 (free now). Test in mode 5 on the board first |
| Patterns | pattern-filled rectangle: command 10 per cell (two colours) or tiled command 5 | no patterned FILL. Possible but costly: fill with a reserved marker colour, then command 6 in 80-line strips through picture 1's spare lines |
| Eyedropper | $80 (or read `$E0`) | |
| Selection, move, copy, stamp | 5, 6 | no scale, rotate or flip |
| Undo, rubber band | **DMA video-to-video** canvas to banks 12-23, restore only the preview's lines | one go per line (no stride); about 10-15 ms for a whole canvas by estimate. Picture 1 has no room for a canvas copy |
| Rubber-band preview | draw with 7/4, restore from the undo copy; or sprites for handles | **no XOR:** OVER/FLIP are cell-record based and damage multicolour pictures |
| FatBits | box per enlarged pixel, redraw changed ones only; read through `$E0` | no scaled copy in the chip |
| Mirror drawing | send each point/line twice with mirrored coordinates | chip mirrors sprites only |
| Palette editing | `$42`/`$43` | changes the whole desktop and the border; save and restore on focus change |
| Text tool | the atlas copies or `G_FTEXT` | command 10 is cells only |
| Save, load, print, clipboard | DMA between video and memory, else `$E0` | |

Also: keep the colour rule off everywhere in Paint, and do not rely on cell records after direct writes.

## Built (2026-12-29, lab only, not on the board)
A, D and `G_IMAGE` of C. D keeps the menu's rectangle in video banks 50-61 by DMA, not in picture 1. The editors' text
moves (C) wait for Write's restructure; `K_MOVE` can already do them. B and E are not built.

## Suggested order
1. A (scroll by copy). 2. Board test of FILL and video-to-video DMA in mode 5 before Paint's contract. 3. C (DMA editor moves, G_IMAGE). 4. D (menu save-under). 5. B. 6. E only after a measurement.
