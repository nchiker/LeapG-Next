// The showpiece's picture (192 x 96, 16 colours, our own scene) and four ball shapes -> build/desk/.
import { writeFileSync, mkdirSync } from 'node:fs';
const W = 192, H = 96, at = (p) => new URL('../build/desk/' + p, import.meta.url);
mkdirSync(at(''), { recursive: true });
const BLACK = 0, CREAM = 4, NAVY = 5, BLUE = 8, RED = 9, GREEN = 10, PURPLE = 11, ORANGE = 12, YELLOW = 13, SLATE = 7, GREY = 14, WHITE = 15;
const bayer = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]];
const px = Array.from({ length: H }, () => new Uint8Array(W));
const ramp = (stops, t, x, y) => {                                 // dithered between neighbouring colours
  const p = Math.max(0, Math.min(0.999, t)) * (stops.length - 1), i = p | 0;
  return (p - i) * 16 > bayer[y & 3][x & 3] ? stops[i + 1] : stops[i];
};
const horizon = 62, sun = { x: 122, y: 54, r: 17 };
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
  let c;
  if (y < horizon) {
    c = ramp([NAVY, PURPLE, RED, ORANGE, YELLOW], y / horizon, x, y);
    const d = Math.hypot(x - sun.x, y - sun.y);
    if (d < sun.r) c = ramp([WHITE, YELLOW], (y - (sun.y - sun.r)) / (2 * sun.r), x, y);
    if (y < 22 && (x * 37 + y * 91) % 211 === 0) c = WHITE;        // early stars
    const far = 50 + 7 * Math.sin(x / 17) + 4 * Math.sin(x / 7 + 1);
    const near = 57 + 6 * Math.sin(x / 23 + 2) + 3 * Math.sin(x / 9);
    if (y > far && (x < 100 || x > 146)) c = PURPLE;
    if (y > near && (x < 82 || x > 164)) c = SLATE;
  } else {
    c = ramp([ORANGE, RED, PURPLE, NAVY, NAVY], (y - horizon) / (H - horizon), x, y);
    const spread = sun.r - (y - horizon) / 4 + 3 * Math.sin(y * 1.7);
    if (Math.abs(x - sun.x) < spread && (y & 2) === 0) c = y < 76 ? YELLOW : ORANGE;
    if ((y * 13 + x) % 47 < 5 && y % 5 === 0) c = BLUE;
  }
  px[y][x] = c;
}
const box = (x0, y0, w, h, c) => { for (let y = y0; y < y0 + h; y++) for (let x = x0; x < x0 + w; x++) if (x >= 0 && x < W && y >= 0 && y < H) px[y][x] = c; };
for (let x = 0; x < 62; x++) { const top = 66 + (x * x) / 260 + 2 * Math.sin(x / 5); for (let y = top | 0; y < H; y++) px[y][x] = (x + y) % 7 === 0 ? BLACK : GREEN; }
for (let y = 28; y < 68; y++) { const half = 4 + (y - 28) / 13 | 0; box(24 - half, y, 2 * half + 1, 1, ((y - 28) / 8 | 0) % 2 ? RED : CREAM); }
box(19, 22, 11, 6, BLACK); box(21, 23, 7, 4, YELLOW); box(20, 20, 9, 2, RED); box(23, 17, 3, 3, RED);
for (let i = 0; i < 40; i++) box(31 + i, 24 - (i >> 3), 1, 1 + (i >> 4), i % 3 ? CREAM : YELLOW);   // the beam
box(146, 74, 22, 4, BLACK); box(149, 78, 16, 1, BLACK); box(156, 56, 1, 18, BLACK);                // a boat
for (let i = 0; i < 15; i++) box(157, 58 + i, i * 2 / 3 | 0, 1, WHITE);
for (let i = 0; i < 11; i++) box(156 - (i / 2 | 0), 62 + i, i / 2 | 0, 1, GREY);
const pic = Buffer.alloc(W / 2 * H);
for (let y = 0; y < H; y++) for (let x = 0; x < W; x += 2) pic[y * W / 2 + x / 2] = px[y][x] * 16 + px[y][x + 1];
writeFileSync(at('picture.bin'), pic);
const shapes = Buffer.alloc(4 * 256, 1);
[[RED, ORANGE], [BLUE, 6], [GREEN, YELLOW], [PURPLE, GREY]].forEach(([body, lit], n) => {
  for (let y = 0; y < 16; y++) for (let x = 0; x < 16; x++) {
    const d = Math.hypot(x - 7.5, y - 7.5), h = Math.hypot(x - 5, y - 5);
    if (d < 7.8) shapes[n * 256 + y * 16 + x] = d > 6.6 ? BLACK : h < 1.6 ? WHITE : h < 4 ? lit : body;
  }
});
writeFileSync(at('balls.bin'), shapes);
