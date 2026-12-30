# Phase 1: loader and drawing layer (contract)

## Files
- `src/loader.asm` -> `build/HOME.ROM` (16K). Checks the parts, copies command banks 0-3 (register `$32`) into added RAM banks
  0-3, maps them in slots 0-3 (`$10-$13`), write-protects slots 0-1, jumps to `$0040`.
- `src/main.asm` (includes `src/draw.asm`) -> `build/BANKS.BIN` (32K: addresses `$0000-$7FFF`), symbols `build/main.sym`.
- `tools/assets.mjs` -> `build/font.bin`, `build/icons.bin`.
  - `font.bin`: 96 advances (bytes, codes 32-127, ink width + 1 blank column, 2..9), then 96 x 16 rows of 8 bits (bit 7 left,
    ink left-aligned). Code 127 is blank.
  - `icons.bin`: 5 icons (Calculator, Key Caps, Notepad, Paint, Puzzle), 32 rows x 4 bytes each, bit 7 left, 1 = ink.

- `tools/ffonts.mjs` -> `build/ffont.bin` (the glyphs of `G_FTEXT`, command banks 14-17 of the desktop set, read at run time
  through register `$32`; the loader does not copy them), `build/fwidth.bin`, `build/ffont.inc` (`src/ftext.asm`).

## Screen
SCLD 2 mode 5: 512 x 384, 4 bits a pixel, left pixel in the high half, 256 bytes a line, picture 0 = video banks 0-11,
picture 1 = video banks 24-35. **Logical coordinates:** x 0-511, y 0-191; a logical y unit is two lines.

## Picture 1 (never shown)
| Lines | Holds |
|---|---|
| `p*64 .. p*64+63`, p = 0..3 | glyphs in colour pair p. Slot n = glyph*2+shift (glyph = code-32): x = (n mod 51)*10, y = p*64 + (n div 51)*16, 10 x 16 pixels, paper everywhere except the glyph's ink, drawn from pixel `shift` (0 or 1) |
| 256-271 | desk pattern, 512 wide: desk dark where `(x and 3) == (y and 1)*2`, else desk light |
| 272-303 | icon k at x = k*32, 32 x 32: ink in the icon's colour, elsewhere the key colour 1 |

Pairs (ink on paper): 0 = 0 on 15; 1 = 15 on 8; 2 = 5 on 6; 3 = 0 on 4. Desk dark = 2, light = 3. Icon colours: 9, 10, 10, 11, 9.

## Palette (r,g,b)
0 (0,0,0) 1 (80,124,178) 2 (34,72,130) 3 (104,150,200) 4 (248,244,230) 5 (30,72,160) 6 (220,232,255) 7 (80,80,90)
8 (30,80,190) 9 (170,48,32) 10 (20,115,70) 11 (125,45,155) 12 (235,130,30) 13 (245,205,50) 14 (170,170,180) 15 (255,255,255)

## Calls
Parameter block `GA` (RAM, symbol `GA`): words x, y, w, h, tx, ty at +0, +2, +4, +6, +8, +10. For text: x, y, then the string
address at +4 and the count (a byte) at +6. Every drawing call is clipped to the clip rectangle and leaves `GA` unchanged.
Registers may be clobbered. Slots are as on entry after every call.

| Symbol | Does |
|---|---|
| `G_INIT` | mode 5, palette, clip = whole screen, colour 0, pair 0, picture 1 built (atlas, desk, icons), screen filled with colour 15 |
| `G_SETCLIP` | clip = GA x,y,w,h (logical) intersected with the screen |
| `G_NOCLIP` | clip = the whole screen |
| `G_SETCOL` | A = colour 0-15 for the four calls below |
| `G_FILL` | logical rectangle GA x,y,w,h: lines 2y .. 2(y+h)-1 |
| `G_FILLN` | the same with y and h in lines |
| `G_FRAME` | outline of the logical rectangle, one pixel and one line thick: top line 2y, bottom line 2(y+h)-1 |
| `G_HLINE` | HL = x, DE = logical y, BC = w: the single line 2y |
| `G_DESK` | logical rectangle GA filled with the desk pattern, aligned to the screen |
| `G_SETPAIR` | A = pair 0-3 for text |
| `G_TEXT` | GA x, y, string, count: glyphs opaque in the pair, 16 lines from 2y, x advancing; HL = x after the last. Codes outside 32-126 draw as space. A glyph at odd x may also paint the pixel to its left, and any glyph one pixel to its right, in the pair's paper |
| `G_TEXTC` | as `G_TEXT`, for a line the caller has just filled with the pair's paper: the picture ends the same, but a space copies nothing and each glyph only its rows 1 to its last inked one (font row 0 is always blank) |
| `G_TEXTW` | GA string (+4), count (+6): HL = the sum of the advances |
| `G_ICON` | A = icon 0-4 at GA x, y (logical): the ink pixels only |
| `G_COPY` | screen to screen: GA x,y,w,h to tx,ty (logical), correct when they overlap; clipped at the destination; the source must be on the screen |
| `G_SYNC` | returns when the chip is idle |

## Bounds (on the board; the lab's times are not evidence)
A full window of text, 18 lines of 60 characters, in 50 ms or less.

## On the board (owner, 2026-12-28, at 8x; first text page, one window of text)
The page showed 46, 116 and 352 ms. **It read 20% high:** it assumed 50 frames a second, and the machine runs 60.11. True
figures: plain copy **38 ms** (bound 50: met), keyed copy **97 ms**, processor writes 293 ms. Lab: 25, 32, 283. **The lab
hides the keyed copy's cost,** so long text never uses it; another colour pair goes into the atlas.

After the speed-ups (lab, not yet on the board): painted 20 ms, on cleared paper with the clear 21 ms, a 16-pixel strip of
the window 11 ms (43 ms before its hidden letters got a loop of their own). The review measured a similar loop on the FPGA
source in simulation at 21-24 ms.

**On the board (owner, 2026-12-28, 8x, after the speed-ups):** painted **31 ms** (was 38), on cleared paper with the clear
**25 ms**, the strip **10 ms**. Redraw windows the cleared way (`G_TEXTC`): it is the faster one on the board.

## As built (2026-12-28, lab)
- `tests/draw.mjs`: 9,186 checks pass (seeds 1 and 7). A planted fault in `G_FRAME` was caught.
- Text page at 8x in the lab: plain copy 30 ms, keyed copy 38 ms, processor writes 340 ms. The first text loop took 74 ms: the
  processor, not the chip, was the limit, so a string wholly inside the clip now sends only source, width, x and the command for
  each letter.
- Window outlines are four plain boxes: the chip's outline option draws cell by cell in the FPGA source.
