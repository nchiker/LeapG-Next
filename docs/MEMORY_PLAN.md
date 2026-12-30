# Making room for stages 2-7 (Opus advice on 8937b21, 2026-12-29; sizes are estimates until built)

Before step 2 the kernel had about 700 bytes free below `$6800`, Write about 623. Added memory is plentiful; only addresses are short.

## Order
1. Stage 1 review fixes, push.
2. **Kernel overlays in slot 2** (done; `src/overlay.asm`, `docs/CONTEXTS.md`). Free: resident 540 (below `$4000`) and
   1001 (`$6000-$67FF`), SYS 6246, BOX 3353, PRINT 5737, banks 6-7 whole. Differences from the advice:
   - SYS (bank 2) holds the start, the settings and the **menus** as well: with BOX and PRINT alone resident had less room
     than before. It is shown at rest.
   - Three `ov_` entries and a target word stand for `ovcall` with a bank number. Calls nest.
   - The editors' drawing helpers (`ui_`, `K_ENDINGS`, `K_ROOM`) stay resident (`src/ui.asm`): programs call them while
     drawing. So do the dialog calls and `dbreak`.
   - `DISP $4000` is for BOX and PRINT only; SYS is at its own address.
3. **Bigger programs** (done, lab only; `docs/LOADING.md`, `src/banks.asm`). As planned, except: resident code also has
   `$7000-$7FFF` now (the clipboard moved to added bank 17, so the pool starts at 18); an `LX` header carries the base
   image's length so that cut files are found; `K_MOVE` also reaches the program's own `$8000-$DFFF` and runs across page
   boundaries. Planned as: clipboard into a kernel bank; streamed card read (`K_ROPEN`, `K_READ`, `K_RCLOSE`); LGP format 2
   (`LX`: extra code and data banks, checked before any is taken); `BMAP` records the owning window; per-program page
   table at `$6F00`; `K_BANK` (show my page in slot 5) and `K_MOVE` (DMA between my pages). Base slot 5 is mapped at each
   call; menu and dialog blocks live where they stay mapped.
4. Chip audit's kernel calls (done, lab only; API 13): `K_SCROLL` (Notepad and Write use it), `G_IMAGE` by DMA, a menu
   closed by copying back what it covered (kept in video banks 50-61, `src/menu.asm`). Tests: `tests/chip.mjs`.
5. **Write restructured** (done, lab only; `programs/write/`, `tests/write.mjs`). As planned, except: 14 pages, not 16 (8
   text, 3 lines, 1 tables, 1 scratch, 1 code); Undo holds only what changed (deleted text moves to the far end of the text
   pages, styles as runs); `K_PRINT` learnt to read pages (API 14). The plan was: **no new features** except a longer document and `WRI2`: resident core in slot 4; slot 5 a command
   overlay or a page of text; 32K characters and 32K attributes; own banks for the line table and Undo. The attribute byte
   becomes an index into a style table and a return's byte an index into a ruler table, so the format changes once.
6. Stages 2, 3, 4, 5.

Paint waits for step 3. Board measurement wanted: the time of a 32K DMA move within added memory.

## Contracts that change later
- **Printing (stage 3):** replace `K_PRINT` (it wraps by itself, so pages cannot match the screen) with calls taking one
  laid-out line at a time.
- **Fonts (stage 5):** offset and width per letter, a face may span banks, widths stay with the face; typeface, outline
  and shadow need a new call (the font byte has one spare bit).
