// Draws the desktop natively at 512 x 384 (one bit a pixel, 1 = ink): build/screen.rle (count, byte pairs) and
// build/arrow.bin (two 16 x 16 sprite shapes: 0 black, 15 white, 1 see-through).  The layout is LeapG's, its lines doubled.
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

const W = 512, H = 384, px = new Uint8Array(W * H);
const set = (x, y, v = 1) => { if (x >= 0 && y >= 0 && x < W && y < H) px[y * W + x] = v; };
const fill = (x, y, w, h, v = 1) => { for (let j = y; j < y + h; j++) for (let i = x; i < x + w; i++) set(i, j, v); };
const frame = (x, y, w, h) => { fill(x, y, w, 1); fill(x, y + h - 1, w, 1); fill(x, y, 1, h); fill(x + w - 1, y, 1, h); };
const glyph = (ch) => {
  const rows = glyphs.get(ch.codePointAt(0));
  if (ch === ' ') return { rows, left: 0, w: 4 };
  let all = 0; for (const r of rows) all |= r;
  const left = Math.clz32(all) - 24; let right = 7; while (!(all & (0x80 >> right))) right--;
  return { rows, left, w: right - left + 1 };
};
const width = (s) => [...s].reduce((n, c) => n + glyph(c).w + 1, -1);
function text(x, y, s, v = 1) {
  for (const c of s) {
    const g = glyph(c);
    g.rows.forEach((bits, j) => { for (let i = 0; i < g.w; i++) if (bits & (0x80 >> (g.left + i))) set(x + i, y + j, v); });
    x += g.w + 1;
  }
}

// ---- desk (25% grey, square pixels), menu bar
for (let y = 16; y < H; y++) for (let x = 0; x < W; x++) if ((x & 3) === (y & 1) * 2) set(x, y);
fill(0, 0, W, 16, 0); fill(0, 15, W, 1);
text(24, 0, 'Leap');
// ---- the window: shadow, frame, striped title, close box
const X = 32, Y = 48, WW = 384, HH = 160;
fill(X + 2, Y + 2, WW, HH); fill(X, Y, WW, HH, 0); frame(X, Y, WW, HH);
fill(X, Y + 18, WW, 1);
for (let y = Y + 4; y <= Y + 14; y += 2) fill(X + 3, y, WW - 6, 1);
fill(X + 9, Y + 3, 15, 13, 0); frame(X + 11, Y + 4, 11, 11);
const title = 'Leap Desktop', tw = width(title), tx = X + ((WW - tw) >> 1);
fill(tx - 8, Y + 2, tw + 16, 15, 0); text(tx, Y + 2, title);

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
Object.entries(icon).forEach(([name, draw], k) => {
  const x = 64 + 72 * k, y = 80, w = width(name), lx = x + 16 - (w >> 1);
  draw(x, y);
  if (k === 0) { fill(40, 114, 80, 17); text(lx, 115, name, 0); } else text(lx, 115, name);
});

// ---- write
const bytes = new Uint8Array(W / 8 * H);
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (px[y * W + x]) bytes[y * 64 + (x >> 3)] |= 0x80 >> (x & 7);
const rle = [];
for (let i = 0; i < bytes.length;) { let n = 1; while (n < 255 && i + n < bytes.length && bytes[i + n] === bytes[i]) n++; rle.push(n, bytes[i]); i += n; }
// the arrow: a polygon, black with a white edge to the right and below; 16 x 32 in two shapes
const poly = [[0, 0], [0, 21], [5, 17], [8, 25], [12, 23.5], [9, 16], [15, 16]];
const inside = (x, y) => { let c = false; for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) { const [a, b] = poly[i], [d, e] = poly[j]; if ((b > y) !== (e > y) && x < (d - a) * (y - b) / (e - b) + a) c = !c; } return c; };
const arrow = new Uint8Array(16 * 32).fill(1);
const ink = (x, y) => x >= 0 && y >= 0 && (inside(x + 0.5, y + 0.5) || (x === 0 && y < 21));
for (let y = 0; y < 32; y++) for (let x = 0; x < 16; x++) {
  if (ink(x, y)) arrow[y * 16 + x] = 0;
  else if (ink(x - 1, y) || ink(x, y - 1) || ink(x - 1, y - 1)) arrow[y * 16 + x] = 15;
}
mkdirSync(new URL('../build', import.meta.url), { recursive: true });
writeFileSync(new URL('../build/screen.rle', import.meta.url), Uint8Array.from(rle));
writeFileSync(new URL('../build/arrow.bin', import.meta.url), arrow);
console.log('font', file, 'picture', rle.length, 'bytes packed; widest label', Math.max(...Object.keys(icon).map(width)));
