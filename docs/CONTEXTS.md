# Phase 2a: resident programs and windows (contract, draft 2026-12-28)

## One change from the design, for the owner
**The kernel owns the only main loop and calls the programs.** A program is a set of routines the kernel calls; it has no
loop and no stack of its own. The design had a stack for each program, switched inside get-event. Every LeapG program's loop
is the same three lines (get an event, halt, dispatch: `src/apps/*.asm`), so turning them into a handler is easy, and it
removes stack switching altogether. Cost: a dialog that waits for an answer must hand the answer back as a later event
(matters in phase 3).

## Memory
| Slot | Address | Holds |
|---|---|---|
| 0-1 | `$0000` | kernel, resident: interrupt, loop, windows, drawing (write protected) |
| 2 | `$4000` | a kernel overlay (`src/overlay.asm`); SYS at rest |
| 3 | `$6000` | `$6000-$67FF` kernel, resident; above it the kernel's buffers |
| 4-5 | `$8000` | the program being called: code |
| 6 | `$C000` | its data |
| 7 | `$E000` | window records, damage list, drawing variables, the one stack |

- `BANKS.BIN` holds the kernel (command banks 0-3), its other overlays (4-7), two code banks for each built-in program
  (8-13), then the fonts (14 up). The loader copies 0-13 to the same added banks; added banks 14-16 are the built-ins' data.
- **Overlays** (8K, in slot 2): SYS (bank 2: start, settings, menus), BOX (4: dialogs, the file list), PRINT (5), 6-7
  spare. Each is an assembler module, so a name in one cannot be used from outside by accident. Resident code and other
  overlays call in by the `x_` entries (`ov_xxx` maps, calls, maps back; calls nest); an overlay calls resident code
  directly. A pointer kept after a call is to resident text. The interrupt never touches slot 2, and BREAK's way out,
  which drops the stack, shows SYS again.
- Resident code is also at `$7000-$7FFF` (loading, pages, the stream read; where the clipboard was). The clipboard is in
  added bank 17, shown in slot 2 while it is copied.
- A program table in slot 7: for each program its three banks. **Calling a program** = write slots 4-6, then call; they are left mapped, and every call maps its own first. The
  interrupt handler touches only slots 0 and 7 and restores register `$27`'s selection.

## A program
Its code starts with four jumps: `init` (once, at boot), `draw` (IX = window record; the clip is set; paint the window's
inside), `key` (A = code; only the front window's owner), `tick` (once a frame for **every** program with an open window,
front or not: A = whole seconds since its last call; returns at once when idle, and adds damage if what it shows changed). Rules: `draw` paints the same picture however often and in however
many pieces it is called; it changes nothing; it works whether or not the program is in front.

## Windows (records in slot 7, up to 14)
Owner, flags, x (word, even), y, w (word, even), h (in logical units, y a two-line unit), title. The kernel draws the shadow,
frame, title bar and close box; the program draws the inside. A window stays wholly on the desktop (y 8 to 183).

Windows **resize** (owner, 2026-12-28: yes): a grow box at the bottom right; at least 96 wide and 24 high. A program draws to
the size its record gives. In 2a, keys `O` / `P` change the width and `Q` / `A` the height.

Calls a program may make: open, close, raise, move, invalidate a rectangle. None repaints at once: they add damage, and the
loop repaints when the call has returned.

## Repaint: visible rectangles (in place of LeapG's owner grid)
- Damage is a list of up to 8 rectangles; more are merged into their union.
- A window covers three rectangles: its body and the two strips of its shadow.
- `paint(R, from)`: find the first window at or behind `from` that overlaps R. None: draw the desk in R. Else draw that
  window clipped to the overlap, and call `paint` for each of the up to four parts of R outside it, from the next window.
  Each pixel is painted once. Recursion at most one level a window rectangle (stack: bound to be measured).

## Moving
The window being moved is the front one, so all of it is on screen: copy its body with the chip, redraw its shadow, and add
as damage what the old place shows that the new one does not cover (up to four strips, shadow included).

## Demo and tests
Two programs, each with one window: each counts the keys it has received, which shows its data survives while the other is
in front, and the seconds it has been open, which shows both run at once. Keys (stock, until phase 2b): `1` / `2` raise (open if closed) a window, the CAPS SHIFT arrows move the front one
2 pixels or lines (held = repeating), `X` closes it.

- Model: after every operation, the kernel's picture against the same kernel painting everything whole, back to front
  (`K_PAINTALL`, the painter's way); random operations, several seeds. Also: each program's data bank is untouched by the other; slots and `$27` restored.
- Planted fault for each new test group.
- On the board: drag one window across the other. Is it smooth, and does it tear?

## Seen in zxdesk (github.com/mindbox77/zxdesk, MIT; README read 2026-12-28, not run; no code copied)
A desktop for the 48K / 128K Spectrum with the same shape: one main loop, programs as init / event / paint routines with a
tick, three loaded apps in overlapping windows, dialogs that call back instead of waiting. It is cooperative, not
preemptive. Differences: it keeps each window's picture in a buffer and copies it (we repaint; a stored bitmap stays an
option if dragging is slow), its windows resize, and it loads apps from files (ours run at a fixed address, so they would
need no relocation).

## Seen in Alto / zwin and its author's other work (Tomaž Štih; read 2026-12-28, nothing run or copied)
- **zwin** (codename ALTO): a graphical desktop on the multitasking system `yos`, for the Spectrum, the Next, CPC and others.
  No public source found; only announcements (it is given out through the author's Patreon).
- **yos** (in github.com/tstih/xyz): **preemptive**, 50 Hz round robin, threads, events, programs in banks, shared libraries.
  Its platform notes say ALTO runs on a **cooperative** form of it on Partner, CPC and Next; which it uses on the Spectrum is
  not known.
- **yx** (github.com/tstih/yx): an earlier kernel with windows. `window_invalidate` is the repaint above: paint the overlap,
  cut the rest into up to four rectangles, go on with the windows behind. An independent check of the method. It does not
  copy pixels when a window moves.
- No top-level licence was found on either repository, so no code is copied.
- **Kept cooperative.** Preemption would need a stack per program and guards around the drawing chip, whose parameters are
  one shared set. A long job (a fill, a file copy) does a slice each `tick` instead.

## Then
The card read and write (registers `$C0-$CC`) as its own short step, before 2b.
