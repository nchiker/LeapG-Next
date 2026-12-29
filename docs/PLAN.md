# LeapG for the FPGA machine: project plan (draft, 2026-12-28)

Owner (2026-12-28): new repo; FPGA machine only; a showcase. Look approved on the board (mode 5, 512x384); border colour and mouse open. Based on a read of Hardware-IDE (docs/DEVELOPER_GUIDE.md, SCLD2.md, SCLD2_REGISTERS.md, STATUS.md,
fpga/CARTRIDGES.md) and LeapNext (STATUS.md, PLAN.md, FPGA_STORAGE_ANSWERS.md). Nothing was built or run.

## Goal
The Leap desktop on the Tang Nano 20K machine, using SCLD 2, added memory, c: storage and higher CPU speeds.

## Findings that shape the plan
- A cartridge runs only under Classic, where no added hardware answers. LeapG must be its own ROM set
  (ROMS/<name>: HOME.ROM, command banks, NEEDS.TXT, SPEED.TXT), as LeapNext is. No Hardware-IDE change is needed for that.
- The board has no mouse and no joystick (USB keyboard through a Pico only).
- SCLD 2 modes: 3/4 = 512x192 (16/256 colours), 5/6 = 512x384 (16/256). The chip draws letters, boxes, lines, copies,
  fills, circles and sprites. No line interrupt. Command 13 (string) is refused on the board.
- The browser lab's core runs in Node, so headless tests carry over (as LeapNext vendors it). ZEsarUX and Fuse do not
  have this hardware and drop out; the board is the only second check.

## Proposed design
- New repo (working name LeapG-Next), code copied with PROVENANCE entries. LeapG stays as the stock-TS2068 version.
- Mode 6: 512x384, 256 colours (proposed; the first draft wrongly offered a choice between resolution and colour).
- Pointer: a hardware sprite (replaces the software pointer ISR). Arrow keys until a mouse exists.
- Graphics: keep the G_ call names; reimplement them as chip commands. The mode 6 drawing code (src/gfx6) is retired.
- Banking: slots and registers $10-$19 replace the DOCK K/A/R mappings.
- Files: a c: driver behind LeapG's existing open/read/write/close interface; no browser bridge.
- Carried over: window, menu, event and toolkit logic; app logic. Paint's drawing core is rewritten.

## Phases (my active working hours; estimates, not measured)
| # | Work | Done when | Hours |
|---|---|---|---|
| 0 | Contract, mock-ups, spikes: boot as a ROM set, mode 5, sprite pointer, command timing | owner approves mock-ups; spike runs in the lab and on the board | 4-6 |
| 1 | Boot, memory map, build, card packaging, headless harness | test ROM passes headless and boots on the board | 6-9 |
| 2 | Graphics layer on the SCLD 2 | every G_ call matches a reference model | 6-9 |
| 3 | Kernel and toolkit at 512x384 in colour | windows, menus, dialogs pass | 8-12 |
| 4 | Shell, Calculator, Key Caps, Puzzle, Notepad | ported suites pass | 8-12 |
| 5 | Paint in 16 colours | tools pass; owner tries it | 6-10 |
| 6 | c: storage, file dialog, file manager | save, load, list, delete on the board | 6-9 |
| 7 | Board checks, release, guide | owner's typed test passes | 3-6 |
| | Total | | 47-73 |

A first usable desktop (phases 0-3 and the shell) is about 25-35 hours.

For scale: LeapG's history is about 43 active hours over five main days (estimated from commit timestamps).
Calendar: about 2-3 weeks, set mostly by owner reviews and board sessions.

## Separate, in Hardware-IDE (not counted)
A mouse: Pico firmware, an FPGA receiver and a register or Kempston ports. A USB hub or combined receiver may be needed.
It belongs to a Hardware-IDE session; rough guess 6-10 hours, unchecked.

## Risks
- The board differs from the lab (fill times longer, command 13 missing); measure on the board in phase 0.
- Every board check needs the owner at the board, or a debug build read from the stock screen.
- LeapG's clipping may not map onto the chip's windows; phase 0 spike.
- 8x8 text at 512x384 may look small; mock-ups decide between 8x8 and 8x16.

## Open
1. Screen mode 6 (see the spike's screenshot).
2. Mouse: ask the Hardware-IDE session for one (recommended), or keys only.

## Phase 0 so far (2026-12-28)
- First spike (mode 6, colour): ran on the board once BANKS.BIN was added; the owner rejected the look.
- Second spike (lab only so far): LeapG's shell screen pixel for pixel in mode 3, with its arrow as a sprite. A picture, not a
  working desktop. Screenshot: `docs/spike.png`.
- Proposed: mode 3 for the desktop. It has LeapG's geometry, so layouts and bitmaps carry over unchanged.
- Third spike (lab only): the same screen drawn natively at 512x384 (mode 5) in the fuller colouring, which the owner
  asked for. Screenshot: `docs/hires.png`.
- Found: in modes 5 and 6 sprites are not shown in the last 16 lines, so a sprite pointer cannot go there. The design must
  keep that strip empty or draw the pointer another way.
