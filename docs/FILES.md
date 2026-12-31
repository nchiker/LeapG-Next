# Files: the card in a window (runbook stage 8)

A contract, built (lab only: kernel, editors and the program; "As built" at the end). `DESIGN.md` section 7 asked for a Files program: list, open by type, copy, delete.

## What the owner gets (`FILES.LGP`)
- A window listing **every** file on `c:`, sorted by name: a small icon for the kind, name, size. Free space and the number
  of files in a status line. Scroll bar, zoom box, resizable.
- Click selects. Double click or Enter opens. Arrows, Page Up / Down and Home / End move; a letter jumps to the next name
  that begins with it.
- File menu: Open, Duplicate..., Rename..., Delete..., Read card again. Shortcuts shown in the menu; Delete key deletes.
- View menu: sort by name, kind or size.
- **Delete** asks first, naming the file; the safe button is the default. It cannot be undone. `LEAPG.CFG` and `.LGP` files
  get a second sentence saying what is lost (settings; the program).
- **Duplicate** and **Rename** ask for an 8.3 name (the dialog of `API11.md`; the file box if that fits better). An existing
  name is never written over without "Replace?".
- **Rename** is copy, then delete: the storage part has no rename. The old file is deleted only after the new one has
  closed without error. A full card leaves the old file as it was.

## Open by kind
| Ending | Opens in |
|---|---|
| `.LGP` | itself (run) |
| `.WRI` | Write |
| `.TXT`, `.ASV` | by what is in it: a `WRI` header to Write, else Notepad |
| `.PNT` | Paint |
| `.PS`, anything else | nothing: the status line says so |

An empty `.ASV` (autosave leaves these) opens nothing and can be deleted like any file.

## Kernel additions (API 18): **built, lab only**
The calls as settled are in `src/api.inc` and `PROGRAMS.md`, "Files and documents" (they say more than the table: codes in
A, `K_FREE` in DE:HL, `K_FCOPY` replaces without asking). The Files program is not built.

| Call | Does |
|---|---|
| `K_DELETE` | HL = name. Storage command 6 (erase). Carry = failed; refused while a file is open |
| `K_FREE` | free bytes, storage command 8 (info). Carry = no card. On FAT16 it may answer low while still counting |
| `K_FCOPY` | HL = from, DE = to: copy through two handles, in pieces, with `K_BUSY`. Carry = failed, no partial file left |
| `K_RUNDOC` | HL = program, DE = document: as `K_RUN`, and the program is told the document |
| `K_DOCGET` | HL = 13-byte buffer: the document this program was opened with, once. Carry = none |

A new key, `KEY_DOC`, tells a program that is **already open** that a document is waiting: it asks about unsaved changes
as its own Open does, then loads. Notepad, Write and Paint take `K_DOCGET` and `KEY_DOC`, through the code their Open uses.

The kernel's driver today (`src/card.asm`) uses one handle and has no erase or info. Read Hardware-IDE `docs/STORAGE.md`
before writing it. `K_FCOPY` needs a second handle open for writing while the first reads.

## Limits to design for
- `K_DIR` gives 16 entries a call, unsorted: 12 bytes of name, 4 of size. No dates and no folders: show neither.
- "Open a program" holds 96 names. Files should hold at least 256 and say when there are more.
- The kind icons and the program fit the usual 16K code and 8K data; no pages are expected.
- A file a program has in memory can be deleted under it: its next Save makes the file again. That is allowed.

## Tests (`tests/files.mjs`, in `tools/test-all.mjs`)
List matches the lab card (0, 1, 17 and 300 files); sorting; each open-by-kind, with the program closed, open and clean,
and open with changes; delete, cancel, no card, card taken out; duplicate and rename, including onto an existing name, a
full card and a write failure part way (old file unharmed, nothing partial); a bad 8.3 name; BREAK during a long copy.

## Board check (added to `RUNBOOK.md` when built)
Erase, info and two open handles have **not** been seen on the board from LeapG-Next, and Hardware-IDE's notes do not show
writing and deleting as tried there. Try them first on a spare card or on copies.

## As built (`programs/files-mgr.asm`, 2026-12-30)
- The sort menu is called **Sort** (the desktop already has a "View"). By size is largest first. The column heads sort too
  (the icons' column: by kind).
- Up to 384 files; more are counted out in the status line. The scroll bar drags; rows move by the chip (`K_SCROLL`).
- The card is read when the window opens, after every change, and on "Read card again".
- When the window comes to the front (API 20, `K_FRONT`; lab only) the directory is compared with what is listed. The
  same: nothing is painted (a changed free space paints the status line). Different: it is read again; the chosen file and
  the place in the list are kept (if the chosen one showed, it still does). Not on closing a menu or a box of its own, nor
  while something is being done. A card gone says so, as Ctrl A does; it is looked for again the next time.
- Duplicate offers the first free name (`NOTE.TXT`: `NOTE2.TXT`). A copy stopped with BREAK says so on the status line.
- `.AS2`-`.AS9` count as `.ASV`.
- Without a mouse the arrows move the pointer, as everywhere: letters and Page Up / Down still move in the list.

## Not in this stage
Icons on the desktop and a trash can (a later stage if wanted), several files selected at once, drag and drop, `m:`, folders.
