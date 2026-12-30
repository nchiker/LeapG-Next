# The pointer (contract and as built, 2026-12-28; phase 2b, first part)

- **Arrow keys** move it (2 screen pixels a frame, 4 after 10 frames, 8 after 24). **Alt** (either) or **F1** is the button.
  All read from the new-keys registers `$20-$23`; `$24` = 1 so that they press no stock key (CAPS SHIFT + 5 6 7 8 still move
  the front window). A board without that part has no pointer and works as before.
- While a program that asked for editor keys (`K_GRAB` 2: Notepad) is in front, no menu is open and a mouse is there, the
  arrows are the program's and leave the pointer alone (`PROGRAMS.md`).
- **Mouse** (2026-12-29): ports `$FBDF` x, `$FFDF` y (grows upwards), `$FADF` buttons (0 = held); all `$FF` = none. The
  interrupt adds the change since the last frame, two pixels or screen lines a count. The left button is the button; the
  right one does nothing. A mouse that appears does not move the pointer. Needs a bitstream and Pico firmware with the
  mouse (Hardware-IDE `e7cc8fa`); on an older one the arrows work as before. Board: the owner uses the mouse in LeapG-Next (2026-12-29);
  speed, drag, resize and close not reported one by one.
- The arrow is about 18 pixels high (two sprites). It goes over all 384 lines. The grow box is 12 x 12 pixels.
- A click on a window raises it. On the front window: the title bar drags it (live), the grow box resizes it (live), the
  close box closes it when let go inside it. A title bar or grow box of a window behind can be dragged in the same stroke.
- A click inside the front window goes to the program as key code 2, the place from `K_MOUSE` (API 5). Only to programs
  whose header says API 5 or later.
- "Programs": a click chooses, a double click opens (`docs/LAUNCHER.md`).
- A drag, the close box and a menu row act where the button was let go, even if the desktop only looks later (the
  interrupt notes the place).
- **Sprites:** the interrupt is the only writer of the sprite registers. `K_SPRITE` and the kernel write a shadow
  (`$E750`) that it sends. The pointer is sprites 0 and 1 (on top), shapes 32 and 33; a program's sprites 0-15 are 2-17.
- Not yet: menus, the toolkit.

## Board check (owner)
Do the arrows move the arrow, and at a comfortable speed? Does Alt click (or does only F1)? Drag, resize and close a
window; is dragging smooth, does it tear? Open "Harbour": balls and pointer together.

## To test (`tests/pointer.mjs`)
Speed and edges; every click target, front and behind; drag and resize to every limit, both sizes at once, against
`K_PAINTALL`; clicks delivered to the program only as stated; sprites: pointer on top, programs' shifted by two.
