# Fonts of the serif, sans and typewriter faces (tools/ffonts.mjs)

Adobe Times, Helvetica and Courier screen bitmaps, from the X.Org project's official releases
(https://www.x.org/releases/individual/font/): `font-adobe-75dpi-1.0.4` and `font-adobe-100dpi-1.0.4`, cut to the characters
32-126 (the header and its notices kept) and renamed. Licence: `COPYING` (Adobe Systems and Digital Equipment
Corporation: use, copy, modify, distribute and
sell without fee, the notices kept). Both archives carry the same text. "Times" and "Helvetica" are trademarks; the licence
allows their use with these images only.

| File here | From | Pixel size |
|---|---|---|
| `*11px.bdf` | 100dpi `*08.bdf` | 11 |
| `*14px.bdf` | 75dpi `*14.bdf` | 14 |
| `*24px.bdf` | 75dpi `*24.bdf` | 24 |
| `*34px.bdf` | 100dpi `*24.bdf` | 34 |

sha256 of the archives: 100dpi `b67aff445e056328d53f9732d39884f55dd8d303fc25af3dbba33a8ba35a9ccf`, 75dpi
`1281a62dbeded169e495cae1a5b487e1f336f2b4d971d92911c59c103999b911`.

The system face is Terminus (SIL Open Font License), read from the build computer's `/usr/share/consolefonts`;
its licence is in `../terminus/OFL.TXT` (its name is reserved: the menu calls the face "Plain").
