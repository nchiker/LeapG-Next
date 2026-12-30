# API 16: faces (serif, sans, typewriter), outline and shadow (stage 5; lab only, nothing on the board)

`API_VER` 16. `G_FTEXT`, `G_FTEXTW` and `K_PRLINE` work as before for programs that use them as before.

## Calls
| Call | Address | In | Does |
|---|---|---|---|
| `G_XTEXT` | `$01ED` | `GA` x, y, string, count; A = font, E = face | `G_FTEXT` in a face. HL = x after the last letter |
| `G_XTEXTW` | `$01F0` | `GA` string, count; A = font, E = face | HL = width |
| `K_WIDTHS` | `$01F3` | HL = 96 bytes; A = font, E = face | the advances of codes 32-127 there (outline and shadow counted) |

**Font byte:** `G_FTEXT`'s. **Face byte:** bits 0-1 typeface (0 the system face, 1 serif, 2 sans, 3 typewriter), bit 2
outline, bit 3 shadow; `FACE_*` in `src/api.inc`. A face byte of 0 is `G_FTEXT` itself. Outline adds 2 pixels to each
letter's advance, shadow (with or without outline) 3. Outline is the dots next to a letter's dots, left white inside
(blue inside on a selection); shadow is that again one right and one down. Italic is the upright letter slanted, as
`G_FTEXT`'s. A letter may overhang its advance by a pixel or two; the paper is filled over the string's width only.

**Menus:** a program may now have 5 (was 4). `View` is still left last, and titles that would push it off are left out.

**Printing:** in `K_PRLINE`'s run, a font byte with bit 7 set is followed by a face byte, before the count.

## The faces
| Typeface | Screen (size 0, 1, 2, 3) | Print |
|---|---|---|
| system ("Plain") | Terminus (as before) | Helvetica (as before) |
| serif | Adobe Times bitmaps, 11, 14, 24, 34 px | Times-Roman, -Bold, -Italic, -BoldItalic |
| sans | Adobe Helvetica bitmaps, the same sizes | Helvetica |
| typewriter | Adobe Courier bitmaps, the same sizes | Courier |

Each has a true bold; heights are the four of `G_FTEXT` (12, 16, 24, 32), with the letters' foot 9, 12, 19 and 25 lines
down (Terminus: 10, 12, 19, 26). At 34 px Helvetica's tallest signs and some descenders lose a line at the cell's edge,
and outline can lose its own line at the very top or foot of a cell. Print stretches or squeezes each run to its width on
the screen, so line and page breaks match; outline is a black edge with white inside, shadow a black copy down and right.

**Sources and licences:** `fonts/adobe/README.md`, `fonts/adobe/COPYING` (X.Org `font-adobe-75dpi` and `-100dpi` 1.0.4),
`fonts/terminus/OFL.TXT`.

**In the set:** `tools/ffonts.mjs` puts the faces in 9 command banks after Terminus's 4 (`BANKS.BIN` 27 banks in all).
Per letter: bank, address, left bearing, first row, rows, bytes a row, width; a face may span banks. The drawing is
`src/txt.asm` (overlay bank 7), which hands the rows to `src/ftext.asm`'s loop in strips of 16 pixels.

## Lab speed (8x; 61 letters, one line; `tests/fonts.mjs`, `speed`)
| Size | plain (`G_FTEXT`) | serif | typewriter | outline | shadow |
|---|---|---|---|---|---|
| 12 | 24 ms | 34 | 35 | 79 | 83 |
| 16 | 29 | 43 | 43 | 99 | 102 |
| 24 | 39 | 69 | 62 | 150 | 155 |
| 32 | 42 | 76 | 70 | 183 | 201 |

The chip has no command that draws these letters, so the processor writes them, as before; the chip fills the paper. The
chip's own string command (13) is not in the board and its fonts are 2K of 8 x 8 cells.

## Write
**Font** menu: Plain, Serif, Sans, Typewriter. **Style** menu, at the end: Outline, Shadow (ticked when all of the
selection has it; choosing gives it to all, or takes it off all). All apply to the selection or to what is typed next,
and Undo takes them back. No shortcuts and no toolbar buttons.

A style is a font byte and a face byte. Styles 0-31 are the system face, numbered by their font byte; others are numbered
from 32 as they are first used and keep the number while Write is open, so a paste into another document keeps them. Up
to 223 combinations ("Too many letter styles" after that; 32 x 15 exist).

**Files:** a text with no letter or paragraph mark in another face is written exactly as before (32 styles, header byte 5
0, 1 or 2). Otherwise header byte 5 is **3**, every style is in the table (byte 1 typeface; byte 2: 1 outline, 2 shadow),
and the header and footer are always at the end. An older Write refuses such a file ("Not a Write file"). The typeface
bytes of a file whose byte 5 is below 3 are not looked at. The word at byte 10 is still 0, and stage 7 (pictures) is not
taken up by this: it can use it, or a higher byte 5.
