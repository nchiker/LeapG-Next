// Reference model of the drawing calls, written from docs/DRAWING.md alone.
// A picture is 512 x 384 palette indices. Logical y is two lines.
export const W = 512, H = 384;
export const PALETTE = [[0, 0, 0], [80, 124, 178], [34, 72, 130], [104, 150, 200], [248, 244, 230], [30, 72, 160], [220, 232, 255],
  [80, 80, 90], [30, 80, 190], [170, 48, 32], [20, 115, 70], [125, 45, 155], [235, 130, 30], [245, 205, 50], [170, 170, 180], [255, 255, 255]];
export const PAIRS = [{ ink: 0, paper: 15 }, { ink: 15, paper: 8 }, { ink: 5, paper: 6 }, { ink: 0, paper: 4 }];
export const DESK_DARK = 2, DESK_LIGHT = 3, ICON_COLOURS = [9, 10, 10, 11, 9], KEY = 1;
export const NONE = 255;                                   // in a "may" map: nothing else is allowed here

const desk = (x, line) => ((x & 3) === (line & 1) * 2 ? DESK_DARK : DESK_LIGHT);

// font: build/font.bin; icons: build/icons.bin
export function createModel(font, icons) {
  if (font.length !== 96 + 96 * 16) throw new Error('font.bin has ' + font.length + ' bytes');
  if (icons.length !== 5 * 128) throw new Error('icons.bin has ' + icons.length + ' bytes');
  const index = (code) => (code >= 32 && code <= 126 ? code - 32 : 0);
  const advance = (code) => font[index(code)];
  const glyphBit = (g, x, row) => x >= 0 && x < 8 && (font[96 + g * 16 + row] & (0x80 >> x)) !== 0;
  const iconBit = (k, x, row) => (icons[k * 128 + row * 4 + (x >> 3)] & (0x80 >> (x & 7))) !== 0;

  const m = {
    screen: new Uint8Array(W * H).fill(15),
    // Pixels a text call MAY have painted instead: the paper colour, else NONE. Cleared by each call.
    may: new Uint8Array(W * H).fill(NONE),
    colour: 0, pair: 0,
    clip: { x0: 0, x1: W, y0: 0, y1: H },                  // x in pixels, y in lines
    advance,
    reset() { m.colour = 0; m.pair = 0; m.noclip(); m.may.fill(NONE); m.screen.fill(15); },
  };
  const inside = (x, y) => x >= m.clip.x0 && x < m.clip.x1 && y >= m.clip.y0 && y < m.clip.y1;
  const put = (x, y, c) => { if (inside(x, y)) { m.screen[y * W + x] = c; m.may[y * W + x] = NONE; } };
  // x in pixels, line in lines; w, h <= 0 draw nothing.
  function rect(x, line, w, h, colourAt) {
    const x0 = Math.max(x, m.clip.x0), x1 = Math.min(x + w, m.clip.x1);
    const y0 = Math.max(line, m.clip.y0), y1 = Math.min(line + h, m.clip.y1);
    for (let j = y0; j < y1; j++) for (let i = x0; i < x1; i++) { m.screen[j * W + i] = colourAt(i, j); m.may[j * W + i] = NONE; }
  }
  Object.assign(m, {
    begin() { m.may.fill(NONE); },
    setclip(x, y, w, h) {
      const x0 = Math.max(x, 0), x1 = Math.min(x + w, W), y0 = Math.max(y, 0), y1 = Math.min(y + h, H / 2);
      m.clip = x1 > x0 && y1 > y0 ? { x0, x1, y0: y0 * 2, y1: y1 * 2 } : { x0: 0, x1: 0, y0: 0, y1: 0 };
    },
    noclip() { m.clip = { x0: 0, x1: W, y0: 0, y1: H }; },
    setcol(a) { m.colour = a & 15; },
    setpair(a) { m.pair = a & 3; },
    fill(x, y, w, h) { rect(x, 2 * y, w, 2 * h, () => m.colour); },
    filln(x, line, w, h) { rect(x, line, w, h, () => m.colour); },
    frame(x, y, w, h) {
      if (w <= 0 || h <= 0) return;
      const top = 2 * y, lines = 2 * h;
      rect(x, top, w, 1, () => m.colour);
      rect(x, top + lines - 1, w, 1, () => m.colour);
      rect(x, top, 1, lines, () => m.colour);
      rect(x + w - 1, top, 1, lines, () => m.colour);
    },
    hline(x, y, w) { rect(x, 2 * y, w, 1, () => m.colour); },
    desk(x, y, w, h) { rect(x, 2 * y, w, 2 * h, desk); },
    // codes: the bytes of the string. Returns x after the last glyph.
    text(x, y, codes) {
      const { ink, paper } = PAIRS[m.pair], allowed = [];
      for (const code of codes) {
        const g = index(code), a = advance(code);
        for (let row = 0; row < 16; row++) for (let i = 0; i < a; i++) put(x + i, 2 * y + row, glyphBit(g, i, row) ? ink : paper);
        for (let row = 0; row < 16; row++) {
          if (x & 1) allowed.push([x - 1, 2 * y + row]);
          allowed.push([x + a, 2 * y + row]);
        }
        x += a;
      }
      // Spill pixels no glyph of this string covers for certain.
      const covered = new Set();
      let at = x - codes.reduce((n, c) => n + advance(c), 0);
      for (const code of codes) { for (let i = 0; i < advance(code); i++) covered.add(at + i); at += advance(code); }
      for (const [px, py] of allowed) if (!covered.has(px) && inside(px, py)) m.may[py * W + px] = paper;
      return x;
    },
    textw(codes) { return codes.reduce((n, c) => n + advance(c), 0); },
    icon(k, x, y) {
      for (let row = 0; row < 32; row++) for (let i = 0; i < 32; i++) if (iconBit(k, i, row)) put(x + i, 2 * y + row, ICON_COLOURS[k]);
    },
    copy(x, y, w, h, tx, ty) {
      const before = m.screen.slice();
      rect(tx, 2 * ty, w, 2 * h, (i, j) => {
        const sx = x + (i - tx), sy = 2 * y + (j - 2 * ty);
        if (sx < 0 || sx >= W || sy < 0 || sy >= H) throw new Error('model: copy source off the screen');
        return before[sy * W + sx];
      });
    },
    // Picture 1: { pixels, known }. Only where known is 1 does the contract say what is there.
    picture1() {
      const pixels = new Uint8Array(W * H), known = new Uint8Array(W * H);
      const set = (x, y, c) => { pixels[y * W + x] = c; known[y * W + x] = 1; };
      for (let p = 0; p < 4; p++) for (let g = 0; g < 96; g++) for (let shift = 0; shift < 2; shift++) {
        const n = g * 2 + shift, left = (n % 51) * 10, top = p * 64 + Math.floor(n / 51) * 16;
        for (let row = 0; row < 16; row++) for (let i = 0; i < 10; i++) set(left + i, top + row, glyphBit(g, i - shift, row) ? PAIRS[p].ink : PAIRS[p].paper);
      }
      for (let y = 256; y < 272; y++) for (let x = 0; x < W; x++) set(x, y, desk(x, y));
      for (let k = 0; k < 5; k++) for (let row = 0; row < 32; row++) for (let i = 0; i < 32; i++) set(k * 32 + i, 272 + row, iconBit(k, i, row) ? ICON_COLOURS[k] : KEY);
      return { pixels, known };
    },
  });
  return m;
}
