# LeapG-Next: design of the working desktop

Approved by the owner 2026-12-28 (programs stay loaded: yes; live window dragging: yes), then revised the same day after
an Opus review (the review changed section 3.1, the coordinates, text, the picture budget, testing and hours). Facts about
the machine are from Hardware-IDE `a467b55` (documents and source). **Lab** = seen only on the simulator. **Board** = seen on
the owner's board. Sizes and speeds not marked are intentions, not measurements.

## 1. What it is
The LeapG desktop as its own ROM set on the FPGA machine: 512x384, the approved look, programs that stay in memory, files
on the SD card. It keeps LeapG's window, menu, event and toolkit model, and replaces everything that touches the screen,
memory paging and storage.

**Done means:** from power-up the owner picks LeapG, opens each program from the desktop, moves and closes windows, saves a
file, finds it in Files and opens it again.

**Not in this version:** network, LeapNext BASIC inside the desktop, printing, a clock (no real-time
clock is known on the machine).

## 2. Screen
- SCLD 2 mode 5: 512x384, 16 colours, two pixels a byte. Seen on the board (the trial screen).
- Layout: menu bar lines 0-15; desktop 16 to the bottom (2026-12-29; the pointer goes over it,
  `$64` bit 3). Lines 368-383 show the kernel's one-line messages on a plain strip.
- **The kernel, toolkit, events and programs keep LeapG's coordinates** (x 0-511, y 0-191, one byte: a y unit is two lines).
  Only the drawing layer doubles y. It adds calls that take real lines for one-line rules, stripes and shadows. The pointer
  sprite alone moves in real lines. Windows move in steps of 2 pixels and 2 lines (x stays even: odd positions take the chip's slow path).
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
- At least 512K of added memory. The board has 1,792K (224 banks): the kernel asks register `$18` how many are fitted
  (at most 224) and marks the rest taken.
- **Loader order:** the loader stays in slot 0 while a bank is shown; write `$FF` to `$32` before using slot 1; change slot 0
  only from a stub in another slot.

| Slot | Address | Holds |
|---|---|---|
| 0 | `$0000` | kernel: interrupt, far call, events, bank switching (write protected) |
| 1 | `$2000` | kernel: windows and menus |
| 2-3 | `$4000` | toolkit and drawing layer |
| 4-5 | `$8000` | the current program's code (changes on a switch) |
| 6 | `$C000` | the current program's data |
| 7 | `$E000` | kernel data and stack |

- Measured in LeapG: kernel 6,280 bytes, menus 1,201, toolkit 1,543, text field 616. Kernel and menus fit slots 0-1. The
  shared app library and file calls (770) go in slots 2-3.
- A large document or canvas is paged: slot 6 is only 8K. Paint's canvas (about 46K) and its undo copy take several banks.
- Video memory is reached through a slot only by the drawing layer, which puts the slot back.

### 3.1 Programs that stay loaded
LeapG closes every window and empties the program's memory when another program starts. Here they stay:
- Each window record says which program **owns** it (its banks for slots 4-6). The window list is in slot 7.
- To draw, hit-test or send a message to a window, the kernel maps its owner's banks, calls, and maps back.
- The kernel owns the main loop and calls each program's routines; a program has no stack of its own (`CONTEXTS.md`; this
  replaces a stack for each program).
- A program's draw code must work while another program is in front.
- The clipboard is in kernel memory, not in a program's banks.

## 4. Drawing layer
One set of calls, as LeapG's `G_` calls, so programs and toolkit do not know the hardware. All clipping is done in software
before a command is sent.

| Need | How |
|---|---|
| Fills, frames, stripes, shadows | box command 4 |
| Text (proportional, 16 lines) | the chip's letters are 8x8 cells, so glyphs are kept in the second picture, each in its colour pair, ready shifted by 0 and 1 pixel, and placed with the plain copy, command 5, at an even x. The blank column between letters hides the overlap. Rare colour pairs use the keyed copy |
| Icons | the keyed copy, command 6, from the second picture |
| Desk pattern | a tile kept in the second picture, copied over the damaged part |
| Scrolling, moving a window | copy, command 5 |
| Under a menu | saved to the second picture and copied back |
| Lines, circles, fill | commands 7, 14, 12 |
| Pointer | hardware sprites (two, for the tall arrow) |

- The second picture is never shown; it is the store for glyphs, icons, tiles and save-under. It is 512x384 and no more:
  glyphs, about 64 lines for each colour pair (four pairs, 256 lines); icons, desk tile and save-under in the other 128. A
  menu too large to save is repainted instead.
- **Every drawing call sets parameters 12-15.** Left-over values from a keyed copy clip the next line command (seen in the
  lab: 9 dots of 195).
- **Chip windows 2-7 stay closed outside a fill.** While one is open, window 0 skips its cells both as a copy's destination
  and as its source, and the letter store's positions lie under the screen's, so letters would go missing (read in
  `core/scld2.js` `copyBox`; not run). Their scroll and clear do what the copy and box commands do.
- The chip's flood fill ignores our clip: Paint puts chip windows around the canvas as walls during a fill. The chip draws
  circles only; ovals, rounded rectangles and patterns are drawn in software.
- The palette set and the atlas of black and white glyphs are loaded at start.
- **To prove first (phase 1), on the board:** a page that times three ways of drawing a window of text (plain copy, keyed
  copy, CPU writes). The lab's times are not evidence: the review estimates the keyed copy at 60-110 ms for a full window on
  the board, against 17 ms in the lab. **Bound: a full window of text (18 lines of 60) in 50 ms or less.**
- Window dragging: the whole window moves with the pointer: the chip copies it, then the uncovered strips are repainted.
  The copy starts when the beam (register `$66`) is past the window, to avoid tearing. If it is not smooth on the board, an
  outline instead.
- The text caret is a sprite, so blinking redraws nothing.
- **DMA** carries bulk data between added memory and video memory (Paint's canvas and undo, large save-unders). It reaches
  all memory; the copy command reaches only the two pictures.

## 5. Kernel
- Kept from LeapG: objects and messages, window list, damage and repaint, menus, the event queue, focus, toolkit controls,
  dialogs, the double-click rule.
- **Replaced: LeapG's owner grid of 16x16 cells** (a limit of the stock screen) by a list of each window's visible
  rectangles. It is what lets windows move in 2-pixel steps. To be tested against a painted-cell model.
- Changed: every pixel coordinate and drawing call; banking (`KFAR` becomes a slot switch); the program launcher (a table of
  resident programs); the pointer interrupt (it only writes sprite records, no drawing).
- **Interrupt rule:** the handler sends no drawing commands, uses only slots 0, 1 and 7, is the only writer of the sprite
  registers, and puts back `$27`'s selection. No `DI` section longer than about 250 T-states (the request lasts about 9 us).

## 6. Input
- Keyboard: the stock key ports, plus the machine's new-keys registers `$20-$24` (arrows, Page Up/Down, Delete, Alt, F1-F5),
  so arrows are not CAPS SHIFT combinations. `NEEDS.TXT` then also asks for `KEYS2`.
- Pointer: arrow keys. A Kempston mouse when Hardware-IDE adds one (`HARDWARE_REQUEST.md`). The pointer's y is kept in real
  lines (two bytes, 0-383) for the sprite and halved for events.
- The pointer uses palette entries of its own colours; the see-through colour register is set at start (its reset value is
  black).

## 7. Files
- The machine's storage registers (`$C0-$CC`), driven by our own small driver (LeapNext's is the reference, MIT, copied
  with a provenance entry) behind LeapG's open / read / write / close calls.
- A shared Open / Save dialog that lists the card's files (**sorted by us:** the board lists them unsorted). 8.3 names. The
  registers have no rename. A command advances only while the program polls status; the folder changes at close.
- **Files** program: list, open by type, copy, delete.

## 7a. Programs written for it (owner, 2026-12-28)

Anyone can write a program for the desktop, in Z80, without the kernel's source. Resizable windows are in (same date).

**The call table (built).** `src/api.inc` is the whole interface: kernel entries at fixed addresses from `$0100`, the
parameter block, the window record, the memory a program gets and its header. Entries are only added at the end.
`programs/counter.asm` is built from `api.inc` alone and is the example. The header (four jumps, `LG`, API version, window
place and size, title) means the kernel knows nothing about a program before reading it. Phase 2b adds the event, menu and
toolkit calls to the end of the table.

**Loading from the card (to build, after the card read and write step).**
- One file per program, `NAME.LGP`: the program image as at `$8000`, one or two 8K banks. No relocation: every program runs
  at `$8000` in its own banks.
- The Files program opens it: the kernel takes the banks from its pool, reads the file in, clears a data bank, reads the
  header and calls `init`. A file without `LG`, or with a newer API version, is refused with a message, as is a full machine.
- **Bank pool:** one bitmap of the added banks and each window's three bank numbers. Count first, then take, so a refusal
  changes nothing; closing a loaded program gives its banks back. (The rules follow LeapNext's manager, `ln_mgr.inc`; its
  floor, handles and lifetimes are not needed here.)
- The fixed two programs and windows of 2a become a table of up to 14; the window records and titles move to make room.
- A short programmer's guide ships with it.
- **No protection:** a faulty program can write anywhere but the write-protected kernel slots, and one that loops stops the
  desktop.

## 7b. Additions (owner, 2026-12-28: all four)

1. **A way out of a stuck program.** CAPS SHIFT + SPACE (BREAK) held for a second while a program is running: the kernel
   drops the call, closes that window and starts the program afresh. Not caught: a program looping with interrupts off, or
   one that has damaged memory.
2. **Run my program:** `node tools/run-program.mjs prog.asm` builds it, boots it in the lab and saves a screenshot.
3. **A showpiece program** using what the stock machine cannot: 16-colour pictures and hardware sprites. Its own contract
   first (sprites lie over every window, so it needs rules for when its window is not in front).
4. **Saved settings** (window places and sizes, colours) in a file on the card: after the card read and write step.

Order: 1, 2, card read and write, 4, 3. **Built (lab): 1, 2, the card calls (`src/card.asm`), 4 (`src/settings.asm`; CAPS
SHIFT + C changes the desk colour; saved 3 seconds after the last change). 3 is built too: `programs/showpiece.asm`,
"Harbour", the card set's second window. Its contract: sprites only for the front window and only inside it, hidden by the
kernel on any window change.**

## 8. Programs
| Program | From LeapG |
|---|---|
| Desktop (shell) | ported; icons redrawn at 32x32 |
| Calculator, Key Caps, Puzzle | ported |
| Notepad | ported; larger documents |
| Paint | toolbox and tools ported; the drawing core is new (16 colours, chip commands, undo in a bank). Its file format gets its own short contract |
| Files | new |

## 9. Border
In mode 5 the board draws the border through the picture's palette (Hardware-IDE `45d2424`). The desktop writes **1** to
the border port. Palette entry 1 follows the desk colour (entries 1-3 change with it; the others are fixed). A bitstream
older than that shows the stock blue.

## 10. Testing
- Headless on the pinned lab core, fitted from the card folder as the board does (`tools/shot.mjs` already does this);
  storage is fitted explicitly from phase 2.
- **Every test fills added RAM and video memory with random bytes first:** the board does not clear them.
- Each drawing call against a reference model; each kernel part by driving keys and comparing screens.
- The lab is not the board, above all for speed: **every phase ends with something the owner tries on the board.**
- Haiku runs the suites; Sonnet writes models and tests; the main session writes the Z80 and judges results. No agent above
  Sonnet without the owner's yes.

## 11. Order of work (my active hours; estimates)
| Phase | Work | On the board at the end | Hours |
|---|---|---|---|
| 1 | Loader, memory map, test harness, drawing layer, text timing | a screen drawn by the real calls, with timings | 9-13 |
| 2a | Program contexts, windows, repaint across two programs, a minimal card read and write | two programs' windows on screen | 9-13 |
| 2b | Menus, events, toolkit, live dragging | windows you can open, drag and close | 7-11 |
| 3 | Desktop, Calculator, Key Caps, Puzzle, Notepad | the programs, running | 8-12 |
| 4 | Storage, file dialog, Files | save and open | 6-9 |
| 5 | Paint | colour drawing | 6-10 |
| 6 | Speed, polish, guide, release card | the release | 3-6 |
| | Total | | 48-74 |

The first estimate (42-64) left out the work for programs that stay loaded and for live dragging. The mouse can arrive at
any point and is not in these hours.

## 12. Risks
- Chip behaviour or speed on the board differs from the lab (phase 1 measures the calls we rely on), text above all.
- Programs staying loaded changes the kernel's core; it is new work, not porting.
- Every board check needs the owner.
