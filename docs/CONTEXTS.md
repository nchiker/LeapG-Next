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
| 0-1 | `$0000` | kernel: interrupt, loop, windows (write protected) |
| 2-3 | `$4000` | drawing layer, font, icons |
| 4-5 | `$8000` | the program being called: code |
| 6 | `$C000` | its data |
| 7 | `$E000` | window records, damage list, drawing variables, the one stack |

- `BANKS.BIN` holds the kernel (command banks 0-3), then two code banks for each program. The loader copies them all to added
  RAM and gives each program a zeroed data bank.
- A program table in slot 7: for each program its three banks. **Calling a program** = write slots 4-6, call, put back. The
  interrupt handler touches only slots 0 and 7 and restores register `$27`'s selection.

## A program
Its code starts with four jumps: `init` (once, at boot), `draw` (IX = window record; the clip is set; paint the window's
inside), `key` (A = code; only the front window's owner), `tick` (once a frame for **every** program with an open window,
front or not: A = whole seconds since its last call; returns at once when idle, and adds damage if what it shows changed). Rules: `draw` paints the same picture however often and in however
many pieces it is called; it changes nothing; it works whether or not the program is in front.

## Windows (records in slot 7, up to 14)
Owner, flags, x (word, even), y, w (word, even), h (in logical units, y a two-line unit), title. The kernel draws the shadow,
frame, title bar and close box; the program draws the inside. A window stays wholly on the desktop (y 8 to 183).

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

- Model: each window painted whole, back to front (the painter's way), against the kernel's picture after every operation;
  random operations, several seeds. Also: each program's data bank is untouched by the other; slots and `$27` restored.
- Planted fault for each new test group.
- On the board: drag one window across the other. Is it smooth, and does it tear?

## Seen in zxdesk (github.com/mindbox77/zxdesk, MIT; README read 2026-12-28, not run; no code copied)
A desktop for the 48K / 128K Spectrum with the same shape: one main loop, programs as init / event / paint routines with a
tick, three loaded apps in overlapping windows, dialogs that call back instead of waiting. It is cooperative, not
preemptive. Differences: it keeps each window's picture in a buffer and copies it (we repaint; a stored bitmap stays an
option if dragging is slow), its windows resize, and it loads apps from files (ours run at a fixed address, so they would
need no relocation).

## Then
The card read and write (registers `$C0-$CC`) as its own short step, before 2b.
