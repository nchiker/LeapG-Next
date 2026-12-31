# LeapG-Next (working name): the Leap desktop for the FPGA machine

**Start with `docs/HANDOFF.md`:** where it stands, the runbook, the traps and what is next.

## Decisions (owner, 2026-12-28)
- New repo. Target: **only the FPGA machine** (Hardware-IDE, Tang Nano 20K), no stock TS2068 version.
- Purpose: **to show off the FPGA machine.** The board runs at up to 8x, so spend speed on looks.
- Screen: SCLD 2 mode 5 (below). Open: a mouse (the board has none).

## The look (owner, 2026-12-28: "everything else looks good", seen on the board)
- 512x384 (SCLD 2 mode 5), LeapG's clean design drawn natively: the fuller colouring (palette level 3 in `src/spike.asm`),
  Terminus bold, 32x32 icons, fine title stripes. `tools/gen-screen.mjs` is the reference picture.
- Still to choose: the border colour. It is the stock chip's: only the 8 normal stock colours. Any other colour needs a
  Hardware-IDE change. Key B steps through them in the spike.
- Rejected: the first spike's gradient and 8x8 font.

## Rules
- **Porting (owner, 2026-12-28): if something can easily be improved while it is ported, improve it.** Say in the phase report
  what was improved. Anything that is not easy, or changes how the desktop behaves in a way the owner might not expect, is
  proposed first.
- Never edit `~/Projects/2068-Hardware-IDE`, `~/Projects/LeapNext` or `~/Projects/LeapG` from here. Copies go in
  `docs/PROVENANCE.md`.
- **Commit as the work goes** (owner, 2026-12-28). Push only when the owner asks (`origin`: `nchiker/LeapG-Next`, **public** since 2026-12-31, MIT: a push is published at once).
- `docs/HARDWARE_REQUEST.md` (mouse, border colour) is for the owner to hand to a Hardware-IDE session.
- Tests run headless on the lab's core, copied to `vendor/hw-core` by `tools/pin.mjs` at a fixed commit.
- The lab is not the board: say what has been seen on the board and what only in the lab.
- Machine facts: Hardware-IDE `docs/DEVELOPER_GUIDE.md`, `docs/SCLD2_REGISTERS.md`, `docs/LEAPNEXT_CHANGES.md`.

Design: `docs/DESIGN.md` (approved 2026-12-28, with later additions). Plan and history: `docs/PLAN.md`.

## Drawing
**Use the chip's own commands wherever possible (owner, 2026-12-28).** The processor writes video memory only where the chip has
no way (building the letter and icon store). Prefer the plain commands the FPGA runs fast over those it does cell by cell.

**Owner, 2026-12-29: use all the built-in features of the SCLD 2 chip; do not write code that redoes what the chip has**
(fill, line, circle, copy, see-through copy, letters, sprites, scrolling, palette). Check Hardware-IDE's
`SCLD2_REGISTERS.md` before writing drawing code, and that the board has the command, not only the lab.

## Build and test
`node tools/test-all.mjs` builds and runs every suite. The desktop: `node tools/build-desk.mjs` (card set in
`build/card/ROMS/LEAPG`, card programs in `build/lgp`). `tools/build.mjs` is the old trial screen and writes the same card
folder: the last build wins. **Board checks are the owner's** (`docs/HANDOFF.md`).

## Agents (owner, 2026-12-29)
- Work as an orchestrator: subagents build. Haiku runs tests; Sonnet builds and writes models, tests and surveys.
- **Opus reviews all code.**
- A problem not solved after two attempts: Opus advises. If Opus cannot resolve it: Fable.
- Name the model on every call.
- Where there is a clear opportunity to improve on LeapG or add a feature, add it; say so in the report.

## Facts that bind the code (learned on the board)
- The board switches the added hardware on only for a set with **at least one command bank** (`BANKS.BIN`; `gw_on` in
  `fpga/rtl/board/ts_romctl.v`). Without it the first spike showed a blank screen (2026-12-28). `tools/shot.mjs` applies
  the same rule.
- With banks, hooks act at fixed HOME ROM addresses (`$0D31` resets the new parts). Run from a RAM copy in slot 0
  (`shadow` in `src/spike.asm`).
- Show a message on the stock screen when hardware is missing; never stop on a blank screen.