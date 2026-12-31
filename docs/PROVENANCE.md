# Provenance

| File | From |
|---|---|
| src/font.inc | LeapG src/font.inc (the Leap V2 font, ~/2068-Leap kernel/graphics/graphics.asm), 2026-12-28 |
| the letters in the spike picture (tools/gen-screen.mjs) | Terminus Font, bold 8x16, by Dimitar Zhekov (SIL OFL 1.1), from the system console fonts, made proportional |
| programs/calc_core.inc | LeapG src/apps/calc.asm (`5803d3f`, source SHA-256 `449a11635411f03c`), the part from C_KEY to the arithmetic's end, unchanged; variables rebased to `$C000`, 2026-12-28 |
| fonts/adobe/*.bdf, fonts/adobe/COPYING | X.Org `font-adobe-75dpi-1.0.4` and `font-adobe-100dpi-1.0.4` (https://www.x.org/releases/individual/font/; Adobe and DEC licence in `COPYING`), cut to characters 32-126 and renamed; sizes and archive SHA-256 in `fonts/adobe/README.md`, 2026-12-29 |
| fonts/terminus/OFL.TXT | the licence of Terminus Font (SIL OFL 1.1). The system face is built from the build computer's `/usr/share/consolefonts`; no Terminus font file is kept here, 2026-12-29 |
| programs/keycaps.asm | LeapG src/apps/keycaps.asm and docs/KEYCAPS.md (`0795ade`, keycaps.asm SHA-256 `04dc3c765794bc54`): the design only (the 2068's rows and cap widths, the three planes, pressed caps, the last key line); the code is new, 2026-12-31; redrawn the same day as the user's PC keyboard (the key table of Hardware-IDE `fpga/PICO_BRIDGE.md` and `ts_hidkeys.v`; no code copied) |
