# Writing a program for the desktop

`src/api.inc` is the whole interface; `programs/counter.asm` is a complete program. Needs `sjasmplus` and `node`.

    node tools/run-program.mjs programs/counter.asm        # build, boot in the lab, build/program.png
    node tools/run-program.mjs mine.asm bbb                # the same, typing bbb into it

- The kernel calls your four routines and you return quickly; nothing else runs until you do. A long job is done in
  pieces, one piece each `tick`.
- `draw` paints your window's contents from the record in IX. It may be called for any part, at any time, and for part of
  the window only (drawing is clipped): paint the same picture every time and change nothing.
- To show a change, call `K_INVWIN` with the part that changed; `draw` follows.
- Keys arrive only while your window is in front.
- CAPS SHIFT + SPACE held for a second stops a program that does not return (it starts afresh).
- `K_LOAD` and `K_SAVE` read and write whole files on the card (8.3 names). They wait for the card, so keep files small.
- `G_IMAGE` puts pixels from your memory in your window (call it from `draw`); `G_SHAPE` and `K_SPRITE` give you hardware
  sprites. The kernel shows them only while your window is in front and only inside it: place them every `tick`.
  `programs/showpiece.asm` uses all three.
- The lab is not the board. Loading a program from the SD card is not built yet: for now a program is built into the set.

## Later calls (API 4-6; `src/api.inc` has the registers)
- **A program on the card:** `NAME.LGP` is the image as at `$8000` (`docs/LOADING.md`). `K_DIR` lists the card's files, `K_RUN`
  opens a program once your routine has returned.
- **Clicks** (header says API 5 or more): key code 2 arrives for a click inside your front window; `K_MOUSE` gives where.
- **Keyboard** (API 6): characters arrive (+128 with CAPS SHIFT), SYMBOL SHIFT gives the key's sign, Delete is 12.
  `K_GRAB` with A=1 sends you every plain key while you are in front.
- Draw from your window's record, not at fixed screen places: windows move.
