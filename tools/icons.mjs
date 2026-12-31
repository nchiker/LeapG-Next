// The icons, one source for every program that shows them (the launcher; Files, later). docs/LAUNCHER.md, "Icons".
// Colours are the desktop's 16; CLEAR (1) is see-through (G_IMAGEK). Two pixels a byte, the left one high.
//   node tools/icons.mjs      writes build/icons/*.bin
import { writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

export const CLEAR = 1;
let W = 48, px;
const set = (x, y, c) => { x |= 0; y |= 0; if (x >= 0 && y >= 0 && x < W && y < W) px[y * W + x] = c; };
const fill = (x, y, w, h, c) => { for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) set(x + i, y + j, c); };
const box = (x, y, w, h, c, edge = 0) => { fill(x, y, w, h, edge); fill(x + 2, y + 2, w - 4, h - 4, c); };
const disc = (cx, cy, r, c) => { for (let j = -r; j <= r; j++) for (let i = -r; i <= r; i++) if (i * i + j * j <= r * r + r) set(cx + i, cy + j, c); };
const line = (x0, y0, x1, y1, c, t) => { const n = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0), 1); for (let k = 0; k <= n; k++) fill(Math.round(x0 + (x1 - x0) * k / n), Math.round(y0 + (y1 - y0) * k / n), t, t, c); };
const draw = (size, f) => { W = size; px = new Uint8Array(size * size).fill(CLEAR); f(); return px; };

// ---- 48 x 48
const sheet = () => { box(8, 2, 32, 44, 15); fill(32, 2, 8, 8, CLEAR); line(30, 2, 39, 11, 0, 2); fill(30, 2, 2, 11, 0); fill(30, 11, 10, 2, 0); };
const lines = (y, widths, c) => widths.forEach((w, k) => fill(13, y + k * 5, w, 2, c));
const pencil = (dx, dy, body) => { line(20 + dx, 30 + dy, 38 + dx, 8 + dy, 0, 8); line(22 + dx, 29 + dy, 39 + dx, 9 + dy, body, 4); line(18 + dx, 37 + dy, 21 + dx, 33 + dy, 0, 3); };
const counter = (a, b) => { box(3, 10, 42, 28, a); box(8, 16, 32, 16, 15); [12, 22, 32].forEach((x, i) => { fill(x, 20, 5, 8, 0); fill(x + 2, 22, 1, 4, 15); if (i === 2) fill(x, 20, 5, 8, b); }); };
// letters 5 x 7, at twice the size
const GLYPH = { W: ['10001', '10001', '10001', '10101', '10101', '11011', '10001'], P: ['11110', '10001', '10001', '11110', '10000', '10000', '10000'],
  S: ['01111', '10000', '10000', '01110', '00001', '00001', '11110'], '?': ['01110', '10001', '00001', '00010', '00100', '00000', '00100'] };
const word = (text, x, y, c) => [...text].forEach((ch, n) => GLYPH[ch].forEach((row, j) => [...row].forEach((bit, i) => { if (bit === '1') fill(x + n * 12 + i * 2, y + j * 2, 2, 2, c); })));

const BIG = {
  calc: () => { box(8, 2, 32, 44, 14); box(12, 6, 24, 11, 6); fill(26, 10, 7, 4, 0); for (let r = 0; r < 4; r++) for (let c = 0; c < 4; c++) box(12 + c * 6, 21 + r * 6, 6, 5, c === 3 ? 12 : (r === 0 ? 9 : 15)); },
  counter: () => counter(5, 9),
  counter2: () => counter(10, 12),
  notepad: () => { sheet(); fill(10, 4, 19, 8, 13); lines(16, [18, 22, 15, 22, 20, 12], 5); },
  paint: () => { disc(22, 28, 19, 0); disc(22, 28, 17, 4); [[13, 21, 9], [25, 18, 12], [11, 33, 8], [21, 40, 10], [33, 36, 11]].forEach(([x, y, c]) => { disc(x, y, 4, 0); disc(x, y, 3, c); }); disc(31, 28, 4, 0); disc(31, 28, 2, 15); line(46, 3, 32, 21, 0, 5); line(45, 4, 34, 18, 12, 2); disc(31, 23, 3, 9); },
  puzzle: () => { box(3, 3, 42, 42, 7); [9, 12, 13, 10, 5, 11, 9, 12, 13, 10, 5, 11, 9, 12, 13].forEach((col, i) => box(6 + (i % 4) * 9, 6 + (i / 4 | 0) * 9, 9, 9, col)); },
  write: () => { sheet(); lines(17, [20, 22, 18, 22, 10], 7); pencil(2, 6, 13); },
  // Harbour: the showpiece's scene, a sunset over water with a lighthouse
  harbour: () => { box(2, 6, 44, 36, 8); fill(4, 8, 40, 7, 5); fill(4, 15, 40, 5, 11); fill(4, 20, 40, 5, 9); fill(4, 25, 40, 4, 12); disc(30, 25, 6, 13); fill(4, 29, 40, 11, 5); [31, 34, 37].forEach((y, k) => fill(24 + k * 2, y, 13 - k * 4, 1, 13)); fill(4, 30, 14, 10, 10); [0, 1, 2, 3].forEach((k) => fill(9, 17 + k * 4, 5, 4, k % 2 ? 4 : 9)); fill(9, 13, 5, 4, 13); fill(8, 11, 7, 2, 0); },
  // Files: a folder with a sheet standing in it
  files: () => { box(4, 8, 20, 10, 12); box(4, 13, 40, 31, 12); box(10, 4, 28, 30, 15); lines(10, [18, 22, 14, 20], 7); box(3, 22, 42, 23, 13); fill(8, 27, 16, 6, 0); fill(9, 28, 14, 4, 15); },
  // Key Caps: a keyboard, one key lit
  keycaps: () => { box(1, 10, 46, 30, 14); for (let r = 0; r < 3; r++) for (let c = 0; c < 6 - (r === 2); c++) box(4 + c * 7 + r * 2, 13 + r * 7, 6, 6, r === 1 && c === 2 ? 13 : 15); box(12, 33, 24, 5, 15); },
  // the desktop's three (src/deskicon.asm)
  card: () => { box(9, 2, 31, 44, 14); fill(9, 2, 9, 9, CLEAR); line(17, 2, 9, 10, 0, 2); [21, 27, 33].forEach((x) => { fill(x, 5, 4, 9, 0); fill(x + 1, 6, 2, 7, 13); }); box(14, 20, 21, 17, 15); fill(17, 24, 15, 3, 5); fill(17, 30, 11, 2, 7); },
  programs: () => { box(3, 4, 42, 40, 15); fill(5, 6, 38, 7, 5); [[8, 16, 9], [27, 16, 10], [8, 30, 12], [27, 30, 11]].forEach(([x, y, c]) => box(x, y, 13, 11, c)); },
  trash: () => { box(18, 2, 12, 7, 14); box(7, 7, 34, 7, 14); box(10, 13, 28, 33, 14); [16, 23, 30].forEach((x) => { fill(x, 18, 3, 23, 0); fill(x + 1, 19, 1, 21, 15); }); },
  // a program without one of its own
  generic: () => { box(5, 8, 38, 32, 15); fill(7, 10, 34, 7, 5); fill(9, 12, 3, 3, 15); fill(10, 23, 22, 2, 7); fill(10, 28, 26, 2, 7); fill(10, 33, 16, 2, 7); },
  // documents, by the file's ending: for Files
  'doc-wri': () => { sheet(); fill(10, 4, 19, 8, 5); word('W', 19, 16, 5); lines(33, [20, 22, 14], 7); },
  'doc-txt': () => { sheet(); lines(14, [15, 22, 19, 22, 12, 21], 7); },
  'doc-pnt': () => { sheet(); box(11, 15, 26, 24, 6, 7); disc(30, 22, 3, 13); for (let k = 0; k < 11; k++) fill(13 + 9 - k, 26 + k, 2 * k + 1, 1, 10); for (let k = 0; k < 7; k++) fill(29 - k, 30 + k, 2 * k + 1 > 12 ? 12 : 2 * k + 1, 1, 10); },
  'doc-ps': () => { sheet(); fill(10, 4, 19, 8, 9); word('PS', 13, 18, 9); lines(36, [20, 16], 7); },
  'doc-unknown': () => { sheet(); word('?', 19, 17, 7); },
};
// ---- 16 x 16, for rows of a list
const page = () => { fill(2, 0, 12, 16, 0); fill(3, 1, 10, 14, 15); fill(10, 0, 4, 4, CLEAR); line(10, 0, 13, 3, 0, 1); fill(10, 0, 1, 4, 0); fill(10, 3, 4, 1, 0); };
const tiny = (rows, c, x, y) => rows.forEach((r, j) => [...r].forEach((b, i) => { if (b === '1') set(x + i, y + j, c); }));
const SMALL = {
  generic: () => { fill(1, 2, 14, 12, 0); fill(2, 3, 12, 10, 15); fill(2, 3, 12, 3, 5); fill(4, 8, 7, 1, 7); fill(4, 10, 9, 1, 7); },
  'doc-wri': () => { page(); fill(3, 1, 7, 3, 5); tiny(['10001', '10001', '10101', '10101', '01010'], 5, 5, 6); fill(4, 12, 8, 1, 7); },
  'doc-txt': () => { page(); [[5, 5], [7, 8], [9, 7], [11, 8], [13, 5]].forEach(([y, w]) => fill(4, y, w, 1, 7)); },
  'doc-pnt': () => { page(); fill(4, 5, 8, 8, 6); fill(9, 6, 2, 2, 13); for (let k = 0; k < 4; k++) fill(7 - k, 9 + k, 2 * k + 1, 1, 10); },
  'doc-ps': () => { page(); fill(3, 1, 7, 3, 9); tiny(['1100110', '1010100', '1100010', '1000001', '1000110'], 9, 5, 7); },
  'doc-unknown': () => { page(); tiny(['01110', '10001', '00010', '00100', '00000', '00100'], 7, 5, 6); },
};

const pack = (p) => Uint8Array.from({ length: p.length / 2 }, (_, i) => (p[2 * i] << 4) | p[2 * i + 1]);
export const icon = (name) => pack(draw(48, BIG[name] ?? BIG.generic));
export const smallIcon = (name) => pack(draw(16, SMALL[name] ?? SMALL.generic));
export const DOCS = ['doc-wri', 'doc-txt', 'doc-pnt', 'doc-ps', 'doc-unknown'];

export function writeIcons() {
  const dir = new URL('../build/icons/', import.meta.url);
  mkdirSync(dir, { recursive: true });
  for (const n of Object.keys(BIG)) writeFileSync(new URL(n + '.bin', dir), icon(n));
  for (const n of Object.keys(SMALL)) writeFileSync(new URL(n + '-16.bin', dir), smallIcon(n));
  // Files' tables: the five document icons in DOCS' order
  writeFileSync(new URL('desk.bin', dir), Buffer.concat(['card', 'programs', 'trash'].map((n) => icon(n))));
  writeFileSync(new URL('docs.bin', dir), Buffer.concat(DOCS.map((n) => icon(n))));
  writeFileSync(new URL('docs-16.bin', dir), Buffer.concat(DOCS.map((n) => smallIcon(n))));
}
if (process.argv[1] === fileURLToPath(import.meta.url)) writeIcons();
