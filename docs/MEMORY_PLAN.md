# Making room for stages 2-7 (Opus advice on 8937b21, 2026-12-29; sizes are estimates until built)

Kernel about 909 bytes free below `$6800`, Write about 623. Added memory is plentiful; only addresses are short.

## Order
1. Stage 1 review fixes, push.
2. **Kernel overlays in slot 2** (`$4000-$5FFF`), no change in behaviour. Resident: slots 0-1 and `$6000-$67FF`.
   Overlays of 8K: BOOT (= bank 2, already mapped by the loader), BOX (dialogs, file list), PRINT, one spare. The
   interrupt never runs from slot 2. One resident `ovcall` saves, maps, calls, restores. Overlays call resident code
   directly and each other only through `ovcall`; pointers kept after a call must be to resident text; `G_TEXT`'s 96
   advances stay resident. Built with `DISP $4000` in one assembly. Banks: kernel 0-3, overlays 4-7, built-in code 8-13,
   data 14-16, `POOL`=17, loader `NBANKS`=14 and `FBANK0`=14; change build-desk, ffonts, start and test constants together.
3. **Bigger programs:** clipboard into a kernel bank; streamed card read (`K_ROPEN`, `K_READ`, `K_RCLOSE`); LGP format 2
   (`LX`: extra code and data banks, checked before any is taken); `BMAP` records the owning window; per-program page
   table at `$6F00`; `K_BANK` (show my page in slot 5) and `K_MOVE` (DMA between my pages). Base slot 5 is mapped at each
   call; menu and dialog blocks live where they stay mapped.
4. Chip audit's kernel calls (scroll by copy, DMA in `G_IMAGE`, menu restore).
5. **Write restructured, no new features** except a longer document and `WRI2`: resident core in slot 4; slot 5 a command
   overlay or a page of text; 32K characters and 32K attributes; own banks for the line table and Undo. The attribute byte
   becomes an index into a style table and a return's byte an index into a ruler table, so the format changes once.
6. Stages 2, 3, 4, 5.

Paint waits for step 3. Board measurement wanted: the time of a 32K DMA move within added memory.

## Contracts that change later
- **Printing (stage 3):** replace `K_PRINT` (it wraps by itself, so pages cannot match the screen) with calls taking one
  laid-out line at a time.
- **Fonts (stage 5):** offset and width per letter, a face may span banks, widths stay with the face; typeface, outline
  and shadow need a new call (the font byte has one spare bit).
