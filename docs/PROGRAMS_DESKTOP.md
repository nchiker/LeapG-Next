# The desktop's programs (as built, 2026-12-28)

Card programs (`build/lgp/*.LGP`, sent to the card's `FILES` folder); each uses `src/api.inc` only.

| File | What | Keys |
|---|---|---|
| `CALC.LGP` | Calculator, 8 digits. The arithmetic is LeapG's (PROVENANCE) | digits, `+ - * /`, `=` or ENTER, DELETE, `c`, `e`, `n`, BREAK; buttons |
| `PUZZLE.LGP` | 15 tiles | click a tile in the gap's row or column; `I J K L`; `N` deals |
| `NOTEPAD.LGP` | 4K of text, wrapped at words; Save and Open a named file | type; click to place the caret; DELETE; click the name to edit it |
| `FILES.LGP` | every file on the card: kind, name, size, free space; open by kind, duplicate, rename, delete (`FILES.md`) | arrows (with a mouse), Page Up / Down, right Ctrl + left / right; a letter jumps; ENTER opens; Delete; right Ctrl + O, D, R, A, N, K, S |
| `COUNTER.LGP`, `COUNTER2.LGP` | test programs | |

Notepad has no selection, clipboard or Find yet, and Open of a missing file leaves it empty. Still to port from LeapG: Key
Caps. (Paint is its own document, `PAINT.md`.)
