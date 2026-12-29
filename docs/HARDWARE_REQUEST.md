# Request to Hardware-IDE: a mouse and a border colour

From LeapG-Next (the desktop for the FPGA machine). The owner asked for this request on 2026-12-28. Nothing in
Hardware-IDE has been changed from here. Read at Hardware-IDE `a467b55`. Register numbers and frame formats below are
proposals for your session to decide.

## 1. A mouse (wanted most)
The desktop is a pointer interface. The board has a USB keyboard through the Pico and no mouse or joystick.

**What the program needs**
- Two 8-bit counters, x and y, that wrap (as a Kempston mouse), and the left button. A second button is welcome.
- Counters are enough: we read them once a frame.
- A way to tell that no mouse is there.

**A possible shape**
| Where | Change |
|---|---|
| Pico firmware (`fpga/pico/pico_bridge`) | also read a HID boot mouse and send its reports on the same wire in a new frame type. The CH9350 "state 2" mouse frame may be `57 AB 02 buttons dx dy wheel`: **from memory, check the datasheet.** Never `57 AB 8x` |
| FPGA | the frame receiver adds dx and dy to two counters and holds the buttons |
| Registers | `core/hwregs.js` already names `$E0-$EF` for "I2C, SPI, serial, mouse". For example `$E0` status (bit 0: a mouse has reported), `$E1` x, `$E2` y, `$E3` buttons |
| Lab (`core/`) | the same part fed by the PC's mouse. **We need this:** our tests run on the lab's core |
| Menu | a `NEEDS.TXT` word, or fitted whenever the other parts are |

Kempston ports instead of registers would also do, if you prefer them for other software.

**USB:** a keyboard and a mouse at once need a hub, or one wireless receiver that serves both. Either way the firmware
must handle two HID interfaces. Please say which the owner should buy. Whether TinyUSB on the Pico copes with the
owner's hardware is unknown until tried.

## 2. A border colour from the picture's palette
The desktop runs in mode 5 with its own palette. The border is the stock chip's, so it can only be one of the 8 stock
colours, none of which matches.

**Wanted:** a register that shows the border in a chosen palette entry while the SCLD 2 mode is not 0. For example, in
the free range `$70-$7F`: `$70` the entry, `$71` bit 0 on. Off at reset, at `NEW` and after a mode write, so nothing
changes for other software. In the FPGA, `scld2_disp.v` tags border pixels as stock colour; sending them as a palette
index when the bit is on looks small (**read from a comment only, not designed**).

## 3. A question that goes with the mouse (not asked for by the owner)
In modes 5 and 6 sprites are not shown in the last 16 lines (BASIC's lower screen), so a sprite pointer vanishes there.
Could a control bit let sprites show over the whole picture? If not, we keep that strip free.

## When it is done
Please record it in `docs/LEAPNEXT_CHANGES.md` or tell us: the registers, the lab commit to pin, the bitstream, and any
new Pico file.
