# Request to Hardware-IDE: a mouse and a border colour

From LeapG-Next (the desktop for the FPGA machine). The owner asked for this request on 2026-12-28. Nothing in
Hardware-IDE has been changed from here. Read at Hardware-IDE `a467b55`. Register numbers and frame formats below are
proposals for your session to decide.

## 1. A mouse (wanted most)
The desktop is a pointer interface. The board has a USB keyboard through the Pico and no mouse or joystick.

**Asked for: a Kempston mouse, with the counting done in the Pico** (owner: the FPGA is low on space).

**What the program reads** (LeapG's existing driver, so it carries over almost unchanged)
| Port | Value |
|---|---|
| `$FBDF` | x counter, 8 bits, wraps |
| `$FFDF` | y counter, 8 bits, grows as the mouse moves up |
| `$FADF` | buttons now, active low: bit 1 left, bit 0 right. Unused bits 1 |

With no mouse all three read `$FF`.

**Split of the work**
| Where | Does |
|---|---|
| Pico firmware (`fpga/pico/pico_bridge`) | reads the USB mouse, **keeps the x and y counters** (any scaling or acceleration too) and sends the three finished bytes on the same wire when they change |
| FPGA | only what must be there: take one new frame type, hold the three bytes, answer the three port reads. No adders, no counters |
| Lab (`core/`) | a Kempston mouse on the same ports, fed by the PC's mouse. **We need this:** our tests run on the lab's core |

The Pico cannot answer the Z80's port reads itself over one wire, so the FPGA part cannot be nothing. Its size has not
been designed or measured; `docs/STATUS.md` gave the release build as 93% of slices full (2026-12-28).

**Frame** (our own, for you to settle): for example `57 AB 02 buttons x y`. Because it carries totals and not movements,
a lost frame is put right by the next one. Never `57 AB 8x`. A CH9350 module (the no-flash keyboard alternative) would
not give this frame.

**To check:** that the `$xxDF` ports clash with nothing on this machine, and whether they should answer only when a
mouse has reported or also need a `NEEDS.TXT` word.

**USB:** a keyboard and a mouse at once need a hub, or one wireless receiver that serves both. Either way the firmware
must handle two HID interfaces. Please say which the owner should buy. Whether TinyUSB on the Pico copes with the
owner's hardware is unknown until tried.

## 2. The border drawn through the picture's palette
The desktop runs in mode 5 with its own palette. The border goes through the doubler's fixed table of stock colours
(`ts_doubler.v`: stock pixels read `pal[rq[3:0]]`), so it cannot show a palette colour.

**Wanted:** while the SCLD 2 mode is not 0, send border pixels as palette indexes 0-7 (the value written to the border
port). No new register: programs set the colour with `$43` as now. At reset entries 0-7 are the stock colours, so nothing
changes for software that leaves them. Software that does change them would see its border follow; if that matters, put it
behind a control bit. The same in the lab (`core/scld.js`). **Size and timing not looked at.**

The review of our design read `ts_doubler.v:33` and guesses that tagging the border pixel there as a palette index is
enough (inferred, not tried).

This also costs FPGA space: if only one of the two fits, take the mouse.

## 3. A question that goes with the mouse (not asked for by the owner)
In modes 5 and 6 sprites are not shown in the last 16 lines (BASIC's lower screen), so a sprite pointer vanishes there.
Could a control bit let sprites show over the whole picture? If not, we keep that strip free.

## When it is done
Please record it in `docs/LEAPNEXT_CHANGES.md` or tell us: the registers, the lab commit to pin, the bitstream, and any
new Pico file.

## 4. Leaving a ROM for the board's menu from software (asked by the owner, 2026-12-31)
The owner asked whether LeapG can go back to the board's menu without the button being pressed. Today it cannot (read at
Hardware-IDE `0144eb0`, not tried): `menu_ev` in `ts_romctl.v` comes only from S1 held 2 s (`ts_board_rst.v`) or developer
frame `8B`, which the release build does not have (`ts_keys.v`, `RELEASE`). The `$C1-$CF` ports answer only in boot mode.

**Wanted:** a port a running program can write that raises the same event as S1 held. Proposal, for your session to
decide: an `OUT` of two different values in a row to one otherwise unused port, so that a stray write cannot drop the
machine into the menu; a bit in the fitted-parts register (`$04` or similar) so a program knows the port is there; the
same in the lab's core. We would then add "Leap > Return to board menu", asking about unsaved work first.
Size and timing not looked at.

### Answer (Hardware-IDE session, 2026-12-31): being built, not yet delivered
Register `$0A` on `$27`/`$2F`, not a new port. With interrupts off: select `$0A`, write `$42` then `$BD` to `$2F`, with no
other write to `$27` or `$2F` between. Reading `$0A` gives `$01` where the feature is, `0` where it is not (no fitted
bit). It does what S1 held does: the RAM program is lost, so ask about unsaved work first. In the lab it resets the
machine. The lab commit and bitstream are to follow.

**Delivered (Hardware-IDE `c947660`, 2026-12-31):** lab core and FPGA source. Reported written to the board's flash and verified (2026-12-31); the register passed the owner's board
check (reported by the Hardware-IDE session); not in the public download.

**Done here (2026-12-31, lab only):** "Leap > Return to board menu", shown only where `$0A` reads `$01` (`docs/MENUS.md`);
the lab core is pinned to `c947660`. Waiting: the board check of our menu row (`docs/RUNBOOK.md`).

Items 1-3 are reported built (`docs/LEAPNEXT_CHANGES.md` rows 49-51): mouse y never reads `$FF`, at most 99 counts a
frame; the border uses palette entries 0-7 in modes 1-6; `$64` bit 3 puts sprites over all lines and a mode write
clears it.
