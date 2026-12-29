// Writes build/font.bin and build/icons.bin (docs/DRAWING.md, "Files").
// font.bin: 96 advances (codes 32-127), then 96 x 16 rows (bit 7 left, ink left-aligned).
// icons.bin: Calculator, Key Caps, Notepad, Paint, Puzzle; 32 rows x 4 bytes each, bit 7 left, 1 = ink.
// Font and icons are those of the approved trial screen (tools/gen-screen.mjs).
import { readFileSync, writeFileSync, mkdirSync, readdirSync } from 'node:fs';
import { gunzipSync } from 'node:zlib';

// ---- the font: Terminus 8x16 (console font, OFL), made proportional
const DIR = '/usr/share/consolefonts/', names = readdirSync(DIR);
const file = ['Lat15-TerminusBold16', 'Uni2-TerminusBold16', 'Lat15-Terminus16', 'Uni2-Terminus16', 'Lat2-Terminus16', 'CyrAsia-Terminus16'].map((n) => n + '.psf.gz').find((n) => names.includes(n));
const psf = gunzipSync(readFileSync(DIR + file)), glyphs = new Map();
if (psf[0] === 0x36 && psf[1] === 0x04) {
  const count = psf[2] & 1 ? 512 : 256, size = psf[3];
  let at = 4 + count * size;
  for (let g = 0; g < count; g++) for (let u; (u = psf.readUInt16LE(at), at += 2, u !== 0xFFFF);) if (!glyphs.has(u)) glyphs.set(u, psf.subarray(4 + g * size, 4 + (g + 1) * size));
} else {
  const head = psf.readUInt32LE(8), count = psf.readUInt32LE(16), size = psf.readUInt32LE(20);
  let at = head + count * size;
  for (let g = 0; g < count; g++, at++) { const start = at; while (psf[at] !== 0xFF) at++; for (const ch of psf.subarray(start, at).toString('utf8')) if (!glyphs.has(ch.codePointAt(0))) glyphs.set(ch.codePointAt(0), psf.subarray(head + g * size, head + (g + 1) * size)); }
}


const advances = new Uint8Array(96), rows = new Uint8Array(96 * 16);
for (let code = 32; code < 128; code++) {
  const n = code - 32;
  if (code === 32 || code === 127) { advances[n] = 5; continue; }          // blank, as the space of the trial screen
  const g = glyphs.get(code);
  if (!g) throw new Error('no glyph for code ' + code);
  let all = 0; for (const r of g) all |= r;
  if (!all) throw new Error('blank glyph for code ' + code);
  const left = Math.clz32(all) - 24;
  let right = 7; while (!(all & (0x80 >> right))) right--;
  advances[n] = right - left + 2;
  // row 0 stays blank (G_TEXTC starts at row 1): the few glyphs that reach it (the backtick) move down one row
  const down = g[0] ? 1 : 0;
  if (down && g[15]) throw new Error('glyph fills rows 0 and 15: code ' + code);
  for (let j = 0; j < 16 - down; j++) rows[n * 16 + j + down] = (g[j] << left) & 0xFF;
}

// ---- icons: drawn on a scratch picture, then cut out
const W = 32, H = 32;
let px;
const set = (x, y, v = 1) => { if (x >= 0 && y >= 0 && x < W && y < H) px[y * W + x] = v; };
const fill = (x, y, w, h, v = 1) => { for (let j = y; j < y + h; j++) for (let i = x; i < x + w; i++) set(i, j, v); };
const frame = (x, y, w, h) => { fill(x, y, w, 1); fill(x, y + h - 1, w, 1); fill(x, y, 1, h); fill(x + w - 1, y, 1, h); };
// ---- icons, 32 x 32, natively
const line = (x0, y0, x1, y1, t = 1) => { const n = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0), 1); for (let k = 0; k <= n; k++) fill(Math.round(x0 + (x1 - x0) * k / n), Math.round(y0 + (y1 - y0) * k / n), t, t); };
const disc = (cx, cy, rx, ry, v = 1) => { for (let j = -ry; j <= ry; j++) for (let i = -rx; i <= rx; i++) if ((i * i) / (rx * rx + rx) + (j * j) / (ry * ry + ry) <= 1) set(cx + i, cy + j, v); };
const box = (x, y, w, h) => { frame(x, y, w, h); frame(x + 1, y + 1, w - 2, h - 2); };
const icon = {
  Calculator(x, y) { box(x + 4, y, 24, 32); frame(x + 8, y + 4, 16, 7); fill(x + 17, y + 6, 5, 3);
    for (let r = 0; r < 4; r++) for (let c = 0; c < 4; c++) fill(x + 8 + c * 4, y + 14 + r * 4, 3, 3); },
  'Key Caps'(x, y) { box(x, y + 6, 32, 21);
    for (let r = 0; r < 3; r++) for (let c = 0; c < (r === 1 ? 6 : 7); c++) frame(x + 3 + c * 4 + (r === 1 ? 2 : 0), y + 9 + r * 4, 3, 3);
    fill(x + 8, y + 22, 16, 2); },
  Notepad(x, y) { fill(x + 5, y, 16, 2); fill(x + 5, y, 2, 32); fill(x + 5, y + 30, 22, 2); fill(x + 25, y + 7, 2, 25);
    line(x + 19, y, x + 25, y + 6, 2); fill(x + 19, y, 1, 8); fill(x + 19, y + 7, 8, 1);
    [5, 9, 13, 17, 21, 25].forEach((r, k) => fill(x + 9, y + r, [8, 14, 11, 14, 13, 8][k], 2)); },
  Paint(x, y) { disc(x + 14, y + 19, 14, 12); disc(x + 14, y + 19, 12, 10, 0);
    for (const [a, b] of [[8, 15], [15, 13], [7, 23], [14, 26]]) disc(x + a, y + b, 2, 2);
    disc(x + 22, y + 24, 3, 3); fill(x + 17, y + 12, 12, 8, 0); line(x + 29, y + 1, x + 19, y + 17, 3); disc(x + 18, y + 20, 2, 3); },
  Puzzle(x, y) { box(x + 1, y + 1, 30, 30);
    for (let i = 1; i < 4; i++) { fill(x + 1 + i * 7, y + 1, 1, 30); fill(x + 1, y + 1 + i * 7, 30, 1); }
    for (let r = 0; r < 4; r++) for (let c = 0; c < 4; c++) if (r !== 3 || c !== 3) fill(x + 4 + c * 7, y + 4 + r * 7, 2, 3); },
};

const icons = new Uint8Array(5 * 32 * 4);
['Calculator', 'Key Caps', 'Notepad', 'Paint', 'Puzzle'].forEach((name, k) => {
  px = new Uint8Array(W * H);
  icon[name](0, 0);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (px[y * W + x]) icons[k * 128 + y * 4 + (x >> 3)] |= 0x80 >> (x & 7);
});

// the pointer (as tools/gen-screen.mjs): black with a white edge, 16 x 32 as two sprite shapes; colour 1 is see-through
const poly = [[0, 0], [0, 15], [3.5, 12], [6, 17.5], [8.5, 16.5], [6, 11], [11, 11]];
const inside = (x, y) => { let c = false; for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) { const [a, b] = poly[i], [d, e] = poly[j]; if ((b > y) !== (e > y) && x < (d - a) * (y - b) / (e - b) + a) c = !c; } return c; };
const arrow = new Uint8Array(16 * 32).fill(1);
const ink = (x, y) => x >= 0 && y >= 0 && (inside(x + 0.5, y + 0.5) || (x === 0 && y < 15));
for (let y = 0; y < 32; y++) for (let x = 0; x < 16; x++) {
  if (ink(x, y)) arrow[y * 16 + x] = 0;
  else if (ink(x - 1, y) || ink(x, y - 1) || ink(x - 1, y - 1)) arrow[y * 16 + x] = 15;
}

mkdirSync(new URL('../build', import.meta.url), { recursive: true });
writeFileSync(new URL('../build/pointer.bin', import.meta.url), arrow);
writeFileSync(new URL('../build/font.bin', import.meta.url), Uint8Array.from([...advances, ...rows]));
writeFileSync(new URL('../build/icons.bin', import.meta.url), icons);
console.log('font', file, 'widest advance', Math.max(...advances), 'icons', icons.length, 'bytes');
