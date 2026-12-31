# The desktop's icons and the Trash (API 21)

Lab only: none of this has been seen on the board. Code: `src/deskicon.asm` (the SYS overlay), `programs/files-mgr.asm`
(`dragout`, `KEY_TRASH`). Tests: `tests/desk-icons.mjs`.

## What the owner sees
- **Card**, **Programs** and **Trash** down the right side (48 x 48 icons with labels).
- They lie under every window. A window may cover them; they are painted again when it leaves.
- One click chooses (pale blue, framed). A click anywhere else, in a window too, lets go.
- A double click (half a second) opens. **Card** opens Files (`FILES.LGP`), or raises it. **Programs** opens the launcher.
- **Trash** holds nothing: deleting is at once, after the question, and cannot be undone. A double click says
  "Drag a file from Files here to delete it."
- With no card or no `FILES.LGP`, Card says "Cannot open Files: is the card in, with FILES.LGP?" (Files already open is
  only raised, and says for itself that the card cannot be read.)
- **Drag to the Trash:** in Files, hold a row and move (8 pixels, or 4 units). The file's small icon follows the pointer.
  The Trash lights while the pointer is on it and no window covers that point. Let go there: Files asks what its Delete
  asks, with the same warnings (settings, programs), Cancel the default. Let go anywhere else: nothing. Any new key gives
  the drag up.

## No keyboard route to the icons
On purpose. Each has one already: CAPS SHIFT + `O` or `3` opens Programs; Files opens from there; Files deletes with the
Delete key.

## Choices
- The column is at x 424 to 504, cells from y 14, 38 apart. A program's window may open over it. Files opens clear of it
  (x 32 to 416).
- A drag starts only from a window already in front (a first click on a window behind only raises it).
- A key pressed before the 8 pixels are moved means no drag. So does a press made while the list was being read again.
- A window with a file dragged over it covers the Trash: nothing lights, nothing is deleted.

## How
- `deskdraw` calls `deskicons` after the pattern, so every repaint of the desk (damage, `K_PAINTALL`) draws them, clipped.
- The art (`tools/icons.mjs`: `card`, `programs`, `trash`) is put in picture 1 once at the start, each icon as two parts
  (32 and 16 lines at x 160 and 304 on, lines 272-303, beside `G_ICON`'s). Drawing is the chip's fill, frame, letters and
  see-through copy.
- The dragged picture is one sprite (record 17, shape 34), under the pointer. If the windows change under a drag the
  sprites are hidden, and the drag is given up.
- **`K_DRAG`** (`api.inc`): a program hands the kernel a 16 x 16 picture while the button is held in its front window.
  Let go on the Trash gives it `KEY_TRASH`; the program asks and deletes. Files checks that the chosen file is still the
  one dragged.
