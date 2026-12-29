# LeapG-Next: design of the working desktop

Draft for the owner's approval, 2026-12-28. Nothing here is built except the trial screens (`src/spike.asm`). Facts about
the machine are from Hardware-IDE `a467b55` (documents and source). **Lab** = seen only on the simulator. **Board** = seen on
the owner's board. Sizes and speeds not marked are intentions, not measurements.

## 1. What it is
The LeapG desktop as its own ROM set on the FPGA machine: 512x384, the approved look, programs that stay in memory, files
on the SD card. It keeps LeapG's window, menu, event and toolkit model, and replaces everything that touches the screen,
memory paging and storage.

**Done means:** from power-up the owner picks LeapG, opens each program from the desktop, moves and closes windows, saves a
file, finds it in Files and opens it again.

**Not in this version:** network, LeapNext BASIC inside the desktop, resizable windows, printing, a clock (no real-time
clock is known on the machine).

## 2. Screen
- SCLD 2 mode 5: 512x384, 16 colours, two pixels a byte. Seen on the board (the trial screen).
- Layout: menu bar lines 0-15; desktop 16-367; lines 368-383 a plain strip (sprites are not shown there, so the pointer
  stops at 367).
- LeapG's coordinates carry over with **x unchanged and y doubled**. Windows snap to 16x16 (LeapG's 16x8).
- **Palette,** fixed for the whole desktop, so Paint and the chrome share it:

| Entry | Use | Entry | Use |
|---|---|---|---|
| 0 | black | 8 | selection blue |
| 1 | desk blue, for the border (section 9) | 9 | red |
| 2 | desk dark | 10 | green |
| 3 | desk light | 11 | purple |
| 4 | menu cream | 12 | orange |
| 5 | title navy | 13 | yellow |
| 6 | title light | 14 | grey |
| 7 | dark grey | 15 | white |

## 3. Boot and memory
- The set: `HOME.ROM` (loader), `BANKS.BIN` (everything else), `NAME.TXT`, `NEEDS.TXT` (`512K SCLD2 DMA SPEED STORAGE`),
  `SPEED.TXT` 8.
- The loader checks the parts (message if missing), shows each command bank in slot 1 (register `$32`), copies it to an
  added RAM bank, and then **runs only from added RAM** through slot registers `$10-$17`. That also disarms the ROM hooks
  that command banks switch on.
- At least 512K of added memory.

| Slot | Address | Holds |
|---|---|---|
| 0 | `$0000` | kernel: interrupt, far call, events, bank switching (write protected) |
| 1 | `$2000` | kernel: windows and menus |
| 2-3 | `$4000` | toolkit and drawing layer |
| 4-5 | `$8000` | the current program's code (changes on a switch) |
| 6 | `$C000` | the current program's data |
| 7 | `$E000` | kernel data and stack |

- Each program has its own banks, so it **stays loaded** when another comes forward (LeapG runs one at a time). Windows of
  two programs can be on screen; only the front one runs.
- Video memory is reached through a slot only by the drawing layer, which puts the slot back.

## 4. Drawing layer
One set of calls, as LeapG's `G_` calls, so programs and toolkit do not know the hardware. All clipping is done in software
before a command is sent.

| Need | How |
|---|---|
| Fills, frames, stripes, shadows | box command 4 |
| Text (proportional, 16 lines) | the chip's letters are 8x8 cells, so glyphs are kept in the second picture and placed with the keyed copy, command 6 |
| Icons | the same, from the second picture |
| Desk pattern | a tile kept in the second picture, copied over the damaged part |
| Scrolling, moving a window | copy, command 5 |
| Under a menu | saved to the second picture and copied back |
| Lines, circles, fill | commands 7, 14, 12 |
| Pointer | hardware sprites (two, for the tall arrow) |

- The second picture is never shown; it is the store for glyphs, icons, tiles and save-under.
- The palette set and the atlas of black and white glyphs are loaded at start.
- **To prove first (phase 1):** the keyed copy from the other picture on the board, and the time to redraw a full window of
  text. If copies are too slow or differ, glyphs are written to video memory by the CPU instead.
- Window dragging: the whole window moves with the pointer (copy, then repaint what it uncovered). If that is not smooth on
  the board, an outline instead.

## 5. Kernel
- Kept from LeapG: objects and messages, window list and owner grid, damage and repaint, menus, the event queue, focus,
  toolkit controls, dialogs, the double-click rule.
- Changed: every pixel coordinate and drawing call; banking (`KFAR` becomes a slot switch); the program launcher (a table of
  resident programs); the pointer interrupt (it only writes sprite records, no drawing).
- **Interrupt rule:** the handler sends no drawing commands. It reads register `$27`'s selection and writes it back.

## 6. Input
- Keyboard: as today (the stock key ports; the Pico feeds them).
- Pointer: arrow keys. A Kempston mouse when Hardware-IDE adds one (`HARDWARE_REQUEST.md`): LeapG's driver reads it
  unchanged, with the limits raised to 511 and 367.

## 7. Files
- The machine's storage registers (`$C0-$CC`), driven by our own small driver (LeapNext's is the reference, MIT, copied
  with a provenance entry) behind LeapG's open / read / write / close calls.
- A shared Open / Save dialog that lists the card's files. 8.3 names. The registers have no rename.
- **Files** program: list, open by type, copy, delete.

## 8. Programs
| Program | From LeapG |
|---|---|
| Desktop (shell) | ported; icons redrawn at 32x32 |
| Calculator, Key Caps, Puzzle | ported |
| Notepad | ported; larger documents |
| Paint | toolbox and tools ported; the drawing core is new (16 colours, chip commands, undo in a bank). Its file format gets its own short contract |
| Files | new |

## 9. Border
The board draws the border from a fixed table of the stock colours (`ts_doubler.v`), not from the picture's palette. So our
colours exist but the border cannot use them without a small FPGA change: send border pixels through the palette
(`HARDWARE_REQUEST.md` 2). No new register or desktop code is needed: the desktop already loads entry 1 with the desk blue
and writes 1 to the border port. Until then the border is black.

## 10. Testing
- Headless on the pinned lab core, fitted from the card folder as the board does (`tools/shot.mjs` already does this).
- Each drawing call against a reference model; each kernel part by driving keys and comparing screens.
- The lab is not the board: **every phase ends with something the owner tries on the board.**
- Haiku runs the suites; Sonnet writes models and tests; the main session writes the Z80 and judges results. No agent above
  Sonnet without the owner's yes.

## 11. Order of work (my active hours; estimates)
| Phase | Work | On the board at the end | Hours |
|---|---|---|---|
| 1 | Loader, memory map, test harness, drawing layer | a screen drawn by the real calls, with timings | 9-13 |
| 2 | Windows, menus, events, toolkit | windows you can open, drag and close | 10-14 |
| 3 | Desktop, Calculator, Key Caps, Puzzle, Notepad | the programs, running | 8-12 |
| 4 | Storage, file dialog, Files | save and open | 6-9 |
| 5 | Paint | colour drawing | 6-10 |
| 6 | Speed, polish, guide, release card | the release | 3-6 |
| | Total | | 42-64 |

The mouse can arrive at any point and is not in these hours.

## 12. Risks
- Chip behaviour or speed on the board differs from the lab (phase 1 measures the calls we rely on).
- The kernel must fit slots 0-1 (16K); LeapG's was built across different mappings, so its size here is unknown until phase 2.
- Every board check needs the owner.

## 13. For the owner
1. Approve the design, or say what to change.
2. Programs staying loaded (section 3): wanted? (Recommended: yes; it shows off the memory.)
3. Live window dragging (section 4): wanted? (Recommended: yes, if the board keeps up.)
