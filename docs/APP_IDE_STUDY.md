# Study: a PC IDE for making LeapG-Next apps (2026-12-29)

Study only. Nothing here is built. Owner: not needed yet; the desktop API is still a moving target; LeapG-Next will become
public once complete. **[read]** = seen in source or a project document; **[choice]** = a proposal; sizes are guesses.

## The idea, and the recommendation
Draw a window on the PC, place controls, write event code in a Leap-style structured BASIC, press Run to see it on an
emulated desktop, press Send to put `NAME.LGP` on the board's card. **[choice]** Feasible. Compile to native Z80 assembly
text, assemble with `sjasmplus`, link a small control library into each `.LGP`. Build it in JavaScript, served by a local
Node program. Do not start until the list under "Before starting" holds.

## What a program is today **[read: `src/api.inc`, `docs/PROGRAMS.md`, `docs/LOADING.md`]**
- Four routines the kernel calls (`init`, `draw`, `key`, `tick`), a header (`"LG"`, API version, window place, title).
- 16K of code at `$8000`, 8K of data at `$C000` (`$D800-$DFFF` is taken while a file box is used). File: 22 to 16,384 bytes.
- Routines return quickly; nothing else runs until they do. `draw` may be called at any time, clipped, and changes nothing.
- The kernel gives menus, dialog boxes, file box, clipboard, fonts, files, sprites, clicks, dragging.
- **It gives no buttons, text fields or lists in a window.** A program draws and handles its own, so the IDE must
  supply them as a library. Dialog boxes have buttons, check boxes, radio buttons and one field, but only modally.
- A dialog call only asks; the answer comes later as a key event.
- A call may change every register, `IX` and `IY` included.

## What can be reused
| From | Reuse | Limit |
|---|---|---|
| Leap IDE shell **[read: its `CLAUDE.md`]** | CodeMirror 6 editor, language profile shape, gutter errors, help overlay, autosave | Its emulator (TSRun + stock TS2068) and ROM-injecting run / debugger do not apply |
| Leap Arcade **[read: `src/lang/arcade/`]** | Design of parse, check, code generate, link; errors with line and column; a JS reference interpreter checked against compiled output | Code generator is tied to the Arcade runtime and cartridge; its emitter has no `IX`/`IY` |
| Arcade Studio **[read: `CREDITS.md`, `CLAUDE.md`]** | Project store, asset editor ideas | Its sprites and tiles are the stock machine's formats, not `G_SHAPE` / `G_IMAGE` |
| LeapG-Next `tools/` **[read]** | Build and cut of `.LGP` (`build-desk.mjs`), boot in the lab and screenshot (`run-program.mjs`, `shot-*.mjs`) | |
| Leap-Cartridge **[read: README]** | Nothing directly: it runs Leap V2 bytecode as a stock-machine cartridge, not inside a desktop window | |

Arcade emits machine code bytes itself (`z80-emit.js`; it can also write the text for a cross-check) **[read]**. **[choice]**
Here, emit assembly text: it includes `api.inc` directly, the user can read it, and `sjasmplus` is already needed.

## The language **[choice]**
Start from Arcade's subset, which is integer-only and has no `GOTO` **[read: `ARCADE_LANGUAGE.md`]**; look like Leap V2
**[read: `V2_LANGUAGE_REFERENCE.md`]**.
- In: assignment without `LET`, `IF/ELSE/ENDIF`, `FOR/NEXT`, `WHILE/WEND`, `SELECT`, `PROC/ENDP`, `CALL`, `DIM` (one
  dimension), `AND OR NOT MOD DIV ABS SGN RND`, 16-bit integers, fixed-length strings, `+`, `LEN STR$ VAL MID$`.
- New: strings as variables (a text field needs them; Arcade has none), controls with properties (`Total.TEXT`).
- Out at first: floats, `INPUT`, `PAUSE`, `GOTO`, anything that waits. Loops that run long must be split with a `TIMER` event.
- `POKE`/`PEEK` and an inline assembly block: allow, marked as unsafe. There is no memory protection **[read: `DESIGN.md` 7a]**.

The designer saves a form (a JSON file); code is a separate text file. Events are procedures named `Control_Event`.

    FORM Tip "Tip"  WIDTH 240 HEIGHT 80        ' written by the designer, shown here as text
      LABEL  L1     AT 12,6   "Bill (cents):"
      FIELD  Bill   AT 120,6  WIDTH 96
      BUTTON Go     AT 12,30  "Tip 15%"
      BUTTON Clear  AT 120,30 "Clear"
      LABEL  Result AT 12,56  ""

    DIM cents                                   ' the code file
    PROC Go_Click():
      cents = VAL(Bill.TEXT)
      Result.TEXT = "Tip: " + STR$(DIV(cents * 15, 100))
    ENDP
    PROC Clear_Click():
      ASK "Clear the bill?", "No", "Yes" -> Clear_Answer
    ENDP
    PROC Clear_Answer(button):
      IF button = 1 THEN
        Bill.TEXT = "" : Result.TEXT = ""
      ENDIF
    ENDP

`ASK` names its answer procedure because `K_DIALOG` cannot block. (16-bit integers overflow above $21 here: a real
version needs at least a wider multiply-divide, or 32-bit numbers. Open question 3.)

The control library (not the user's code) does: drawing in `draw` (using `K_PAINTING` to skip), hit testing from key 2 and
`K_MOUSE`, button press from `K_POINTER`, field focus and caret, Tab order, `K_INVWIN` after a property changes, menus.
First controls: label, button, field, check box, list with scroll bar. Positions in units (a `y` unit is two lines).

## Native code or a shared bytecode runtime
| | Native Z80 per program | Bytecode + shared interpreter |
|---|---|---|
| Speed | Best | Several times slower (estimate; not measured) |
| Size of user code | Larger; 16K limit | Smaller |
| Kernel change | None | A shared runtime bank and a way to call it: neither exists |
| Where the runtime lives | Linked into each `.LGP` (only what is used) | Kernel, or a copy in every program |
| Debugging | Line map from the assembler | Easier to step and inspect |

**[choice]** Native. It needs nothing from the kernel and fits the machine's purpose (showing speed). Keep the compiler's
middle form independent of Z80 so a bytecode back end stays possible. Risk: the 16K limit. `MEMORY_PLAN.md` step 3 (a
second `.LGP` format with more banks) is planned **[read]**, not built; a forms program of any size would want it.

## Keeping up with a changing kernel
**[read]** `api.inc` says entries are only added at the end, so old programs keep working; `API_VER` is 11; the kernel
refuses a `.LGP` asking for a newer version. Some behaviour depends on the header's number (clicks need 5 or more).
Register use is only in comments. `MEMORY_PLAN.md` expects `K_PRINT` and the font calls to be replaced.

**[choice]**
- One machine-readable description of the calls (name, address, registers in and out, version added, may-it-wait, allowed
  in `draw`). Either generate `api.inc` from it, or keep `api.inc` as the master and have a test fail when the two differ.
- The compiler and the control library get calls only from that description. Editor help and completion too.
- A program is stamped with the lowest version its calls need (at least 7, for menus and fonts), not the newest.
- The IDE pins a kernel build for preview and shows the version; the board's desktop may be older than the pin.
- A test compiles a set of example apps and runs them in the lab, run whenever the kernel changes.

## PC preview
**[read]** `tools/shot-program.mjs` boots the built desktop on the pinned lab core (`vendor/hw-core`, from Hardware-IDE
`e7cc8fa`, not committed here), headless, with the stock EXROM; `run-program.mjs` puts one program in the first window.
**[choice]** Preview runs the real kernel and the real `.LGP` on that core in the browser, with mouse, keys and a memory
card. No second imitation of the desktop. The form designer draws controls itself and must use the same fonts and sizes;
a "snapshot from the emulator" button settles differences. The lab is not the board: speed and flicker must be judged
on the board. A source-level debugger is a later stage.

## Sending to the card
**[read: Hardware-IDE `tools/fpga-send.mjs`, `docs/HANDOFF.md`]** `node tools/fpga-send.mjs NAME.LGP` writes to `FILES`
(the `c:` drive) over USB (default `/dev/ttyUSB1`, `--port` to change). The board stands on its menu (hold S1 for 2 s).
The card needs `ROMS/STORAGE.BIN` and the LeapG set. 8.3 names. It needs Node and `sjasmplus`.
**[choice]** The local Node server runs it and shows its messages; a Send button cannot work from a hosted web page alone
(Web Serial might; not looked into). On the board: CAPS SHIFT + O, then the program.

## Before it can be public (facts, not legal advice)
- **LeapG-Next has no LICENSE file** and the repository is private. **[read]** The owner must choose one (his other Leap
  projects, LeapG included, are MIT).
- **Hardware-IDE's LICENSE is MIT, but says it does not cover code taken or adapted from TSRun, or the ROM files.** **[read]**
  `core/tsrun/ay.js`, `tape.js`, `dock.js` are copied from TSRun; parts of `sound.js`, `tape-deck.js`, `scld.js` are adapted.
- **TSRun has no licence file.** **[read]** Hardware-IDE's `CREDITS.md` records Josef Jelínek's permission for that project
  (reported by the owner, 2026-11-28 and -30). Nothing seen covers a new public tool: ask him, or build the preview's core
  without those files (sound and tape are not needed by an app preview; the adapted screen code would need checking).
- **Stock TS2068 ROMs:** `roms/README.md` records Amstrad's 1999 permission for Sinclair/Amstrad code in emulators, with
  a required notice, and says **no written permission from a holder of rights in Timex's parts has been seen**. **[read]**
  LeapG-Next itself uses no Timex code: `HOME.ROM` is its own loader. The lab tests hand the simulator the stock EXROM
  from `vendor/` (not committed), but it is not needed: with 8K of zeros in its place the escape, desk, card and zoom
  suites passed (2026-12-29). A preview can do the same.
- The lab's `roms/` also holds Leap and LeapNext ROMs (MIT, with their notices). The IDE needs neither: do not ship them.
- **Fonts:** Terminus (SIL OFL 1.1) is built into the set, made proportional **[read]**. Ship the OFL text with it and check
  its conditions on modified versions. `src/font.inc` is Leap V2's font (MIT); `calc_core.inc` is from LeapG (MIT).
- **Other:** CodeMirror (MIT) and `sjasmplus` keep their own notices. A compiled app contains the control library, so its
  licence must let users distribute their apps freely (MIT does, with the notice; say so plainly).

## Stages (rough, lines of JS or Z80 including tests)
| | Stage | Gives | Size |
|---|---|---|---|
| 1 | Control library in assembly, one hand-written form app, tried on the board | Proof of look, speed and size | 1,500-2,500 |
| 2 | Call description and version check | One source of truth | 300-600 |
| 3 | Compiler: parse, check, assembly out, command line, lab tests | Apps from text files | 4,000-6,000 |
| 4 | IDE shell: editor, errors, Run in the emulator, Send | Usable | 2,000-3,000 |
| 5 | Form designer | The "visual" part | 2,000-3,000 |
| 6 | Source-level debugger, asset editors, menus designer, help, examples | Comfortable and public | 3,000+ |

Stage 1 is worth doing early and alone: it helps hand-written programs too, and shows whether 16K is enough.

## Before starting, the desktop should have
1. An API the owner calls stable enough, with the planned printing and font changes made (`MEMORY_PLAN.md`).
2. Bigger programs (`.LGP` format 2), or a measured answer that 16K holds a useful form app.
3. Programs from the card, dialogs and the file box passed on the board (`HANDOFF.md`: much is lab-tested only).
4. A decision on whether controls belong in the kernel (calls, one copy, every program looks alike) or in the library.
   Kernel controls would make stages 1 and 3 smaller; `MEMORY_PLAN.md` says kernel address space is short.

## Open questions for the owner
1. Who is it for: you, or newcomers? This decides how much the language hides and how much help it needs.
2. Its own repository (recommended), or a fourth profile inside Leap IDE (shares the editor, but its emulator differs)?
3. Are 16-bit integers enough, or are 32-bit, fixed-point or decimal numbers needed for everyday apps?
4. Controls in the kernel or in the library?
5. A browser page with a small local server (recommended), or a desktop application?
6. Must it work without the board (preview only) for public users?
7. Will you ask Josef Jelínek about a public tool?
