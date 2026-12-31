// API 7 (docs/API7.md, docs/PROGRAMS.md): program menus, titles, the clipboard, G_FTEXT against a model.
//   node tools/build-desk.mjs && node tests/api7.mjs
// Environment: ONLY=bar,rows,choose,live,off,title,clip,ftext,window,interrupt,limits; SEED; OPS (ftext calls, default 700);
// PLANT=1: a fault is put into what each section looks at; every section must fail.
import { readFileSync } from 'node:fs';
import { gunzipSync } from 'node:zlib';
import { boot, diskOf, assemble, read, ok, eq, sections, runSections, rng, sym, Stop, PLANT, PICTURE, MENU, MSEL, MN, MX0, MW, PROGS, BANK } from './harness.mjs';

const SEVEN = assemble('API7', 'tests/fixtures/api7.asm');
const OTHER = assemble('API7B', 'tests/fixtures/api7.asm', ['-DSECOND']);
const STATIC = assemble('STATIC', 'tests/fixtures/static.asm');
const UI = read('build/font.bin');                                  // the bar's and menus' face: 96 advances first
const uiw = (s) => [...s].reduce((a, c) => a + UI[c.charCodeAt(0) - 32], 0);
const IDLE = sym.get('IDLE'), NTITLE = 0x6D01, BARX = 0x6D03, CLIPLEN = 0x6D22, CURCOL = 0xE05E;
const bank = (d) => d.m.added.commands.read(0x32);                  // the command bank over slot 1, $FF = none
const CX = 0xE010, GA = 0xE000, TEXT = 0x6900;                 // free kernel RAM, between the printing buffer and the menus' labels
const barX = (titles) => { const out = []; let x = 16; for (const t of titles) { out.push(x); x += uiw(t) + 20; } out.push(x + 4); return out; };
const DEFAULT = ['Leap', 'File', 'View'], NONE = ['Leap', 'View'], SEVENBAR = ['Leap', 'File', 'Edit', 'Style', 'View'], OTHERBAR = ['Leap', 'Toys', 'View'];
const ITEMS = [
  [['New', 1, 0], ['Open...', 2, 0], ['', 0, 0], ['Save', 3, 1], ['Save As...', 4, 0], ['', 0, 0], ['Close window', 'close', 0], ['Return to desktop', 'hide', 0]],
  [['Cut', 10, 0], ['Paste', 11, 1], ['Wrap', 12, 2]],
  [['Bold', 20, 2], ['Both ways', 21, 3], ['Italic', 255, 0]],
];

function machine() {
  const d = boot(diskOf({ A: SEVEN, B: OTHER, C: STATIC }));
  d.press(['x']); d.press(['x']);
  const at = d.load(['C', 'B', 'A']);                               // A in front
  const prog = (w) => (off) => {                                    // a program's $8000-$DFFF
    const bank = d.peek(PROGS + 16 * w + (off < 0xC000 ? (off - 0x8000) >> 13 : 2));
    return bank * BANK + (off & 0x1FFF);
  };
  const get = (w, off, n = 1) => Array.from(d.memory.ram.slice(prog(w)(off), prog(w)(off) + n));
  const put = (w, off, bytes) => { bytes.forEach((b, i) => { d.memory.ram[prog(w)(off + i)] = b; }); };
  const word = (v) => [v & 255, v >> 8];
  const menu = () => d.peek(MENU) - 1;
  const box = () => ({ x: d.peek16(MX0), w: d.peek16(MW), n: d.peek(MN) });
  const labels = () => Array.from({ length: d.peek(MN) }, (_, r) => { const a = 0xF080 + 4 * r; return String.fromCharCode(...d.bytes(d.peek16(a), d.peek(a + 2))); });
  const bar = () => { const n = d.peek(NTITLE); return Array.from({ length: n + 1 }, (_, i) => d.peek16(BARX + 2 * i)); };
  const tx = (i) => d.peek16(BARX + 2 * i);
  const openClick = (i) => { d.warp(tx(i) + 6, 7); d.buttonDown(); d.buttonUp(); };
  const rowAt = (r, x = 20, line = 7) => [box().x + x, 2 * (10 + 8 * r) + line];
  const hover = (p) => { d.warp(...p); d.turn(); d.turn(); };
  const pick = (i, r, way) => {
    if (way === 'drag') { d.warp(tx(i) + 6, 7); d.buttonDown(); hover(rowAt(r)); d.buttonUp(); } else { openClick(i); hover(rowAt(r)); d.buttonDown(); d.buttonUp(); }
  };
  const away = () => { if (menu() >= 0) { d.warp(2, 366); d.buttonDown(); d.buttonUp(); } };
  const front = () => d.order()[0];
  const raise = (w) => { while (front() !== w) { const n = d.peek(NTITLE); openClick(n - 1); hover(rowAt(1 + d.order().indexOf(w))); d.buttonDown(); d.buttonUp(); } };
  const row = (r, x0 = 16, x1 = null) => {                          // the colours of the pixels of a menu row, right of the tick
    const { x, w } = box(), out = [];
    for (let l = 2 * (10 + 8 * r); l < 2 * (18 + 8 * r); l++) for (let i = x0; i < (x1 ?? w - 4); i++) out.push(d.pixel(x + i, l));
    return out;
  };
  return Object.assign(d, { at, get, put, word, menu, box, labels, bar, tx, openClick, rowAt, hover, pick, away, front, raise, row, prog });
}

// ---- the bar ------------------------------------------------------------------------------------------------------
sections.bar = () => {
  const d = machine(), { at } = d;
  const strip = () => d.picture().slice(0, 15 * 256).join();
  d.settle();
  eq(d.bar(), barX(PLANT ? DEFAULT : SEVENBAR), 'the bar of the first program');
  d.paintOk('its bar');
  const seven = strip();
  d.raise(at.C); eq(d.bar(), barX(DEFAULT), 'a window without menus: the usual bar'); d.paintOk('the usual bar');
  const usual = strip();
  ok(usual !== seven, 'and it looks different');
  d.raise(at.B); eq(d.bar(), barX(OTHERBAR), 'another program, its own'); d.paintOk('the other bar');
  d.raise(at.A); eq(strip(), seven, 'back again'); d.paintOk('back');
  // by pressing on a window, by the keyboard, and by closing: the bar follows at once
  d.raise(at.C); d.press(['x']); eq(d.bar(), barX(SEVENBAR), 'closing the front one: the next one\'s bar'); d.paintOk('after x');
  d.press(['x']); eq(d.bar(), barX(OTHERBAR), 'and the next'); d.paintOk('after x, x');
  d.press(['x']); eq(d.bar(), barX(NONE), 'no window: no File'); d.paintOk('no window');
  ok(strip() !== usual, 'and it looks different');
  d.press(['1']); eq(d.bar(), barX(DEFAULT), 'a window again: the usual bar'); d.paintOk('a window again');
  eq(strip(), usual, 'as it was');
};

// ---- the rows -----------------------------------------------------------------------------------------------------
sections.rows = () => {
  const d = machine();
  for (let m = 0; m < 3; m++) {
    d.openClick(1 + m);
    eq(d.menu(), 1 + m, SEVENBAR[1 + m] + ' opens');
    eq(d.labels(), ITEMS[m].map((i) => i[0]), SEVENBAR[1 + m] + ': its rows');
    const { x, w, n } = d.box();
    eq([n, x], [ITEMS[m].length, d.tx(1 + m) - 8], 'its box');
    ok(w >= Math.max(...ITEMS[m].map((i) => uiw(i[0]))) + 32, 'wide enough');
    ITEMS[m].forEach(([label, code, flags], r) => {
      const what = `${SEVENBAR[1 + m]} row ${r} (${label || 'divider'})`;
      const ink = d.row(r), tick = d.row(r, 2, 15);
      eq(tick.includes(flags & 1 ? 14 : 0), PLANT ? !(flags & 2) : !!(flags & 2), what + ': ticked or not');
      if (!label) { eq([...new Set(ink)].sort(), [14, 15], what + ': a grey line on white'); eq(ink.filter((c) => c === 14).length, w - 24, what + ': its length'); }
      else if (flags & 1) { ok(ink.includes(14) && !ink.includes(0), what + ': grey letters'); }
      else ok(ink.includes(0) && !ink.includes(14), what + ': black letters');
      d.hover(d.rowAt(r, w - 12));
      const chosen = label && !(flags & 1);
      eq(d.peek(MSEL), chosen ? r : 255, what + ': can it be chosen');
      eq(d.pixel(x + w - 8, 2 * (10 + 8 * r) + 1), chosen ? 6 : 15, what + ': highlight');
      d.hover(d.rowAt(r, w + 30));
    });
    d.away(); d.paintOk(SEVENBAR[1 + m] + ' closed');
  }
  d.openClick(4); eq(d.labels()[0], 'Desk colour', 'View is still the kernel\'s'); d.away();
  d.openClick(0); eq(d.labels()[0], 'Programs...', 'and Leap'); d.away();
  d.paintOk('after all');
};

// ---- choosing -----------------------------------------------------------------------------------------------------
sections.choose = () => {
  const d = machine(), a = d.at.A;
  eq(d.get(a, 0xC002)[0], Number(readFileSync(new URL('../src/api.inc', import.meta.url), 'utf8').match(/^API_VER\s+equ\s+(\d+)/m)[1]), 'K_VERSION');
  let count = 0, last = 0;
  for (const way of ['drag', 'click']) for (let m = 0; m < 3; m++) for (let r = 0; r < ITEMS[m].length; r++) {
    const [label, code, flags] = ITEMS[m][r];
    if (code === 'close' || code === 'hide') continue;
    d.pick(1 + m, r, way);
    if (label && !(flags & 1)) { count++; last = code; }
    const what = `${way} ${SEVENBAR[1 + m]} > ${label || 'divider'}`;
    eq(d.get(a, 0xC000, 2), [PLANT && count === 3 ? 0 : last, count], what);
    d.away(); eq(d.menu(), -1, what + ': closed'); d.paintOk(what);
  }
  for (const way of ['drag', 'click']) {
    d.raise(a);
    d.pick(1, 6, way);
    ok(!d.order().includes(a), way + ': File > Close window, added by the kernel');
    d.paintOk(way + ': closed');
    if (way === 'drag') { d.at.A = d.load(['A']).A; }
  }
  eq(d.bar(), barX(OTHERBAR), 'the bar is the next window\'s');
  d.pick(1, 0, 'click');
  eq(d.get(d.at.B, 0xC000, 2), [77, 1], 'the other program\'s item, its own code');
  d.away(); d.paintOk('the other\'s');
};

// ---- the block is read each time ----------------------------------------------------------------------------------
sections.live = () => {
  const d = machine(), a = d.at.A;
  const block = d.get(a, 0xC100, 120);
  const find = (s) => { const at = block.findIndex((_, i) => String.fromCharCode(...block.slice(i, i + s.length)) === s); if (at < 0) throw new Stop(s); return at; };
  const paste = find('Paste');
  d.openClick(2); d.hover(d.rowAt(1)); eq(d.peek(MSEL), 255, 'Paste greyed'); d.away();
  d.put(a, 0xC100 + paste - 2, [PLANT ? 1 : 0]);
  d.openClick(2); d.hover(d.rowAt(1)); eq(d.peek(MSEL), 1, 'Paste no longer greyed');
  d.buttonDown(); d.buttonUp(); eq(d.get(a, 0xC000, 2), [11, 1], 'and can be chosen');
  d.put(a, 0xC100 + paste, [...'PASTE'].map((c) => c.charCodeAt(0)));
  d.openClick(2); eq(d.labels(), ['Cut', 'PASTE', 'Wrap'], 'its new label'); d.away();
  d.paintOk('after');
};

// ---- K_MENU(0) and again -------------------------------------------------------------------------------------------
sections.off = () => {
  const d = machine(), a = d.at.A;
  d.press(['m']); eq(d.bar(), barX(PLANT ? SEVENBAR : DEFAULT), 'menus taken away: the usual bar'); d.paintOk('taken away');
  d.openClick(1); eq(d.labels(), ['Close window', 'Return to desktop'], 'the usual File'); d.away();
  d.openClick(2); eq(d.labels()[0], 'Desk colour', 'View follows File: no Edit'); d.away();
  d.press(['n']); eq(d.bar(), barX(SEVENBAR), 'given again'); d.paintOk('again');
  d.openClick(1); eq(d.labels()[0], 'New', 'its File'); d.away();
};

// ---- titles --------------------------------------------------------------------------------------------------------
sections.title = () => {
  const d = machine(), a = d.at.A;
  for (const [key, want] of [['t', 'Changed *'], ['u', 'A title far too long to be kept'], ['t', 'Changed *']]) {
    d.press([key]);
    eq(d.title(a), PLANT ? 'Seven' : want, 'title after ' + key);
    d.paintOk('title ' + want);
    d.openClick(d.peek(NTITLE) - 1); ok(d.labels().includes(want), 'View lists ' + want); d.away();
  }
  d.raise(d.at.C); d.paintOk('behind, with its new title');
};

// ---- the clipboard -------------------------------------------------------------------------------------------------
sections.clip = () => {
  const d = machine(), { A: a, B: b } = d.at, { rnd } = rng(5);
  const data = Array.from({ length: 5200 }, () => rnd(0, 255));
  const SRC = 0x9000, SRC2 = 0xC200, DST = 0xA800;
  d.put(a, SRC, data);
  for (const [len, size, src] of [[0, 100, SRC], [1, 100, SRC], [100, 100, SRC], [100, 10, SRC], [100, 0, SRC], [4096, 4096, SRC], [5000, 5000, SRC], [4097, 4096, SRC], [300, 4000, SRC2], [0, 0, SRC]]) {
    d.put(a, SRC2, data.slice(1000, 1400));
    d.raise(a);
    d.put(a, 0xC004, [...d.word(src), ...d.word(len)]); d.press(['b']);
    const kept = Math.min(len, 4096), from = src === SRC ? data : data.slice(1000, 1400);
    eq(d.peek16(CLIPLEN), kept, `put ${len}: kept`);
    // got by another program
    d.raise(b);
    d.put(b, DST, Array(5300).fill(0xEE));
    d.put(b, 0xC008, [...d.word(DST), ...d.word(size)]); d.put(b, 0xC00C, [9, 9]); d.press(['g']);
    const n = Math.min(kept, size), got = d.get(b, 0xC00C, 2);
    eq(got[0] | (got[1] << 8), PLANT && len === 100 && size === 10 ? 11 : n, `put ${len}, get into ${size}: BC`);
    eq(d.get(b, DST, n + 20), [...from.slice(0, n), ...Array(20).fill(0xEE)], `put ${len}, get into ${size}: the bytes, and no more`);
  }
  d.paintOk('after the clipboard');
};

// ---- G_FTEXT -------------------------------------------------------------------------------------------------------
// the model: the faces from the console fonts and the rules of docs/PROGRAMS.md, not from tools/ffonts.mjs
function psf(name) {
  const p = gunzipSync(readFileSync('/usr/share/consolefonts/' + name + '.psf.gz')), map = new Map();
  let count, size, head, H, W;
  if (p[0] === 0x36) { count = p[2] & 1 ? 512 : 256; size = p[3]; head = 4; H = size; W = 8; let at = head + count * size; for (let g = 0; g < count; g++) for (let u; (u = p.readUInt16LE(at), at += 2, u !== 0xFFFF);) if (!map.has(u)) map.set(u, g); }
  else { head = p.readUInt32LE(8); count = p.readUInt32LE(16); size = p.readUInt32LE(20); H = p.readUInt32LE(24); W = p.readUInt32LE(28); let at = head + count * size; for (let g = 0; g < count; g++, at++) { const s = at; while (p[at] !== 0xFF) at++; for (const c of p.subarray(s, at).toString('utf8')) if (!map.has(c.codePointAt(0))) map.set(c.codePointAt(0), g); } }
  const rb = Math.ceil(W / 8);
  return (code) => { const g = map.get(code); return Array.from({ length: H }, (_, r) => Array.from({ length: W }, (_, i) => (p[head + g * size + r * rb + (i >> 3)] >> (7 - (i & 7))) & 1)); };
}
const SIZE = [{ H: 12, names: ['Lat15-Terminus12x6'], gap: 1, space: 4, u: [11, 1] }, { H: 16, names: ['Lat15-Terminus16', 'Lat15-TerminusBold16'], gap: 1, space: 5, u: [13, 1] },
  { H: 24, names: ['Lat15-Terminus24x12', 'Lat15-TerminusBold24x12'], gap: 2, space: 7, u: [20, 2] }, { H: 32, names: ['Lat15-Terminus32x16', 'Lat15-TerminusBold32x16'], gap: 2, space: 9, u: [28, 2] }];
const faces = new Map();
function letter(style, code) {
  const size = SIZE[style & 3], bold = style & 4 ? 1 : 0, key = (style & 7) + ':' + code;
  if (faces.has(key)) return faces.get(key);
  if (code < 32 || code >= 127) code = 32;
  let out;
  if (code === 32) out = { adv: size.space, px: [] };
  else {
    let rows = psf(size.names[bold] ?? size.names[0])(code);
    const cols = rows[0].map((_, i) => rows.some((r) => r[i]));
    const l = cols.indexOf(true), r = cols.lastIndexOf(true), smear = bold && !size.names[1] ? 1 : 0;
    const px = [];
    rows.forEach((row, y) => { for (let x = 0; x <= r - l + smear; x++) if (row[l + x] || (smear && x > 0 && row[l + x - 1])) px.push([x, y]); });
    out = { adv: r - l + 1 + size.gap + smear, px };
  }
  faces.set(key, out);
  return out;
}
const width = (style, s) => [...s].reduce((a, c) => a + letter(style, c.charCodeAt(0)).adv, 0);
// the picture (bytes, two pixels) after G_FTEXT, from the one before
function model(pic, style, s, x, y, clip) {
  const size = SIZE[style & 3], H = size.H, top = 2 * y, [cx0, cy0, cx1, cy1] = clip;
  const set = (px, line, c) => {
    if (px < cx0 || px >= cx1 || line < cy0 || line >= cy1 || px < 0 || px > 511) return;
    const i = line * 256 + (px >> 1);
    pic[i] = px & 1 ? (pic[i] & 0xF0) | c : (pic[i] & 0x0F) | (c << 4);
  };
  const inv = style & 32, paper = inv ? 8 : 15, ink = inv ? 15 : 0, w = width(style, s);
  if (!(style & 64)) for (let l = 0; l < H; l++) for (let i = 0; i < w; i++) set(x + i, top + l, paper);
  let pen = x;
  for (const ch of s) {
    const g = letter(style, ch.charCodeAt(0));
    for (const [gx, gy] of g.px) set(pen + gx + (style & 16 ? ((H - 1 - gy) >> 2) - (H >> 4) : 0), top + gy, ink);
    if (style & 8) for (let t = 0; t < size.u[1]; t++) for (let i = 0; i < g.adv; i++) set(pen + i, top + size.u[0] + t, ink);
    pen += g.adv;
  }
  return pen;
}

// call a kernel routine from the idle loop, with A
function call(d, at, a) {
  const s = d.state, idle = s.sp, sp = (idle - 2) & 0xFFFF;
  d.poke(sp, IDLE & 255); d.poke(sp + 1, IDLE >> 8);
  s.sp = sp; s.pc = at; s.a = a; s.halted = 0; s.prefix = 0;
  for (let n = 0; !(s.pc === IDLE && s.sp === idle); n++) { if (n > 3e6) throw new Stop('the call did not return'); d.m.stepInstruction(); }
  return s.h * 256 + s.l;
}
const FTEXT = 0x0154, FTEXTW = 0x0157, SETCOL = 0x0100, FILL = 0x0103;
function ftextCase(d, style, s, x, y, clip, what) {
  [...s].forEach((c, i) => d.poke(TEXT + i, c.charCodeAt(0)));
  d.poke16(GA, x & 0xFFFF); d.poke16(GA + 2, y); d.poke16(GA + 4, TEXT); d.poke(GA + 6, s.length);
  [clip[0], clip[1], clip[2], clip[3]].forEach((v, i) => d.poke16(CX + 2 * i, v));
  const w = call(d, FTEXTW, style);
  if (!eq(w, width(style, s), what + ': width')) return false;
  const before = d.picture(), want = before.slice();
  const end = model(want, style, s, x, y, clip);
  const colour = d.peek(CURCOL);
  const got = call(d, FTEXT, style);
  eq(got, end & 0xFFFF, what + ': HL');
  d.turn();                                                         // the chip done
  const after = d.picture();
  if (PLANT) want[(2 * y + 3) * 256 + 40] ^= 0x50;
  let bad = 0, first = null;
  for (let i = 0; i < PICTURE; i++) if (after[i] !== want[i]) { bad++; first ??= [2 * (i & 255), i >> 8, after[i], want[i]]; }
  eq([d.peek(CURCOL), bank(d)], [colour, 0xFF], what + ': colour kept, bank away');
  return ok(!bad, `${what}: ${bad} bytes wrong, first at x,line,got,want ${JSON.stringify(first)}`);
}
function screenNoise(d, rnd) { for (let i = 0; i < PICTURE; i++) d.video.ram[i] = rnd(0, 255); }
const CHARS = Array.from({ length: 95 }, (_, i) => String.fromCharCode(32 + i)).join('');

sections.ftext = () => {
  const d = machine(), { rnd, pick } = rng(Number(process.env.SEED ?? 1));
  const full = [0, 0, 512, 384];
  screenNoise(d, rnd);
  // every letter in every size and weight; every style flag together with every other
  for (let f = 0; f < 8; f++) {
    for (let i = 0; i < CHARS.length; i += 24) ftextCase(d, f, CHARS.slice(i, i + 24), 3, 10 + i, full, `face ${f} letters from ${i}`);
    screenNoise(d, rnd);
  }
  for (let st = 0; st < 128; st++) ftextCase(d, st, 'gj_Wy 1|A.', 20 + (st & 1), 30 + (st % 5), full, 'style ' + st);
  // random places, strings and clips
  for (let i = 0; i < Number(process.env.OPS ?? 700); i++) {
    const style = rnd(0, 127), s = Array.from({ length: rnd(0, 12) }, () => (rnd(0, 20) ? CHARS[rnd(0, 94)] : String.fromCharCode(pick([1, 10, 127, 200])))).join('');
    const x = rnd(0, 3) ? rnd(0, 480) : pick([0, 1, 2, 505, 511, -1, -9, -30]), y = rnd(0, 175);
    let clip = full;
    if (rnd(0, 2)) {
      const x0 = rnd(Math.min(500, Math.max(0, x - 4)), Math.min(500, Math.max(0, x) + 40)), y0 = rnd(Math.max(0, 2 * y - 4), 2 * y + 20);
      clip = [x0, Math.min(y0, 383), Math.min(512, x0 + rnd(0, 120)), Math.min(384, y0 + rnd(0, 40))];
    }
    if (i % 100 === 99) screenNoise(d, rnd);
    if (!ftextCase(d, style, s, x, y, clip, `case ${i} (style ${style}, ${JSON.stringify(s)} at ${x},${y} clip ${clip})`)) break;
  }
  // a long line, 255 letters
  ftextCase(d, 3, CHARS.repeat(3).slice(0, 255), 0, 0, full, 'a line of 255');
  // and the caller's colour is still the one that fills
  call(d, SETCOL, 9);
  call(d, FTEXT, 1);
  d.poke16(GA, 300); d.poke16(GA + 2, 100); d.poke16(GA + 4, 10); d.poke16(GA + 6, 4);
  [0, 0, 512, 384].forEach((v, i) => d.poke16(CX + 2 * i, v));
  call(d, FILL, 0); d.turn();
  eq(d.pixel(304, 201), 9, 'the fill after it uses the colour set before');
};

// ---- the program's own string and picture ----------------------------------------------------------------------------
sections.window = () => {
  const d = machine(), a = d.at.A, g = d.geom(a);
  d.settle();
  const s = 'Quick fox, Big dog: AaGg 0189 _|';
  const want = d.picture(), clip = [g.x + 2, 2 * (g.y + 12), g.x + g.w - 2, 2 * (g.y + g.h - 1)];
  let y = g.y + 14;
  for (const [style, h] of [[0, 6], [17, 8], [14, 12], [35, 16]]) { model(want, style, s, g.x + 8, y, clip); y += h; }
  // the grow box is painted over the contents
  for (let l = 2 * (g.y + g.h - 6); l < 2 * (g.y + g.h); l++) for (let x = g.x + g.w - 12; x < g.x + g.w; x++) { const i = l * 256 + (x >> 1); want[i] = d.picture()[i]; }
  if (PLANT) want[clip[1] * 256 + 256 * 10 + (g.x >> 1) + 8] ^= 0x11;
  const got = d.picture();
  let bad = 0;
  for (let l = clip[1]; l < clip[3]; l++) for (let i = clip[0] >> 1; i < clip[2] >> 1; i++) if (got[l * 256 + i] !== want[l * 256 + i]) bad++;
  eq(bad, 0, 'the four lines drawn by the program, from its own memory');
  d.paintOk('the window');
  d.press(['r']); d.paintOk('painted again');
  // behind other windows and moved partly over one
  d.raise(d.at.C); d.paintOk('behind'); d.raise(a); d.paintOk('in front again');
  d.press(['^', '8'], 12); d.press(['^', '6'], 12); d.paintOk('moved');
};

// ---- an interrupt while a command bank is over slot 1 ---------------------------------------------------------------
sections.interrupt = () => {
  const d = machine(), { rnd } = rng(3);
  screenNoise(d, rnd);
  const s = 'Interrupted, and unharmed.';
  [...s].forEach((c, i) => d.poke(TEXT + i, c.charCodeAt(0)));
  d.poke16(GA, 10); d.poke16(GA + 2, 40); d.poke16(GA + 4, TEXT); d.poke(GA + 6, s.length);
  [0, 0, 512, 384].forEach((v, i) => d.poke16(CX + 2 * i, v));
  const st = d.state, from = sym.get('fload'), to = sym.get('faces');
  const enter = (style) => {
    const idle = st.sp, sp = idle - 2;
    d.poke(sp, IDLE & 255); d.poke(sp + 1, IDLE >> 8);
    st.sp = sp; st.pc = FTEXT; st.a = style; st.halted = 0; st.prefix = 0;
    return () => st.pc === IDLE && st.sp === idle;
  };
  // one interrupt after every instruction of fload (the first time each is passed; LDIR after its first byte)
  for (let style = 0; style < 8; style++) {
    const want = d.picture(); model(want, style, s, 10, 40, [0, 0, 512, 384]);
    const done = enter(style), seen = new Set();
    let shown = 0, frames = d.peek16(0xE044);
    for (let n = 0; !done(); n++) {
      if (n > 3e6) throw new Stop(`style ${style}: the call did not return`);
      const was = st.pc;
      d.m.stepInstruction();
      if (was >= from && was < to && !seen.has(was)) {
        const under = bank(d) !== 0xFF;
        if (d.m.cpu.irq()) { seen.add(was); if (under) shown++; }
      }
    }
    d.turn();
    ok(seen.size >= 9 && shown >= 4, `style ${style}: interrupted after ${seen.size} instructions, ${shown} with a bank shown`);
    ok(((d.peek16(0xE044) - frames) & 0xFFFF) >= seen.size, `style ${style}: the handler ran`);
    if (PLANT) want[81 * 256 + 8] ^= 0x10;
    eq(d.picture().reduce((n, v, i) => n + (v !== want[i]), 0), 0, `style ${style}: the text is whole`);
    eq(bank(d), 0xFF, `style ${style}: no bank left shown`);
  }
  d.run(100); d.settle(); ok(true, 'the desk goes on');
  // BREAK's way out, taken by an interrupt that finds a bank shown
  enter(7);
  for (let n = 0; !(st.pc >= from && st.pc < to && bank(d) !== 0xFF); n++) { if (n > 3e6) throw new Stop('no bank shown'); d.m.stepInstruction(); }
  d.poke(sym.get('INPROG'), 1); d.poke(sym.get('BRKN'), 59); d.down(['^', ' ']);
  ok(d.m.cpu.irq(), 'the interrupt is taken');
  for (let n = 0; st.pc !== IDLE; n++) { if (n > 3e6) throw new Stop('BREAK did not come back'); d.m.stepInstruction(); }
  d.up(['^', ' ']);
  eq([bank(d), d.peek(sym.get('INPROG'))], [0xFF, 0], 'stopped by BREAK: no bank shown');
};

// ---- more than a menu block may hold ---------------------------------------------------------------------------------
sections.limits = () => {
  const d = machine(), a = d.at.A;
  const str = (s) => [s.length, ...Buffer.from(s)];
  const block = [6];
  for (let m = 0; m < 6; m++) {
    block.push(...str(m === 0 ? 'A very long menu title indeed' : 'Menu' + m), m === 2 ? 0 : 20);
    if (m !== 2) for (let i = 0; i < 20; i++) block.push(i + 1, 0, ...str(i === 17 && m === 0 ? 'x'.repeat(50) : `Item ${m}.${i}`));
  }
  d.put(a, 0xC800, block);
  d.put(a, 0xC100, [...block]);                                     // (the program's block is at $C100)
  d.press(['n']);
  const titles = ['Leap', 'A very long men', 'Menu1', 'Menu2', 'Menu3', 'Menu4', 'View'];
  eq(d.bar(), barX(PLANT ? DEFAULT : titles), 'five menus, titles cut to 15'); d.paintOk('five menus');
  d.openClick(1); eq(d.box().n, 21, '18 items, a line, Close window and Return to desktop');
  eq(d.labels()[17], 'x'.repeat(31), 'a label cut to 31'); eq(d.labels().slice(19), ['Close window', 'Return to desktop'], 'last');
  d.hover(d.rowAt(20)); eq(d.peek(MSEL), 20, 'can be reached'); d.away(); d.paintOk('tall menu closed');
  d.openClick(3); eq(d.labels(), ['Nothing yet'], 'a menu with no items'); d.away();
  d.openClick(4); eq(d.labels()[0], 'Item 3.0', 'the fourth'); const { x, w } = d.box(); ok(x + w + 8 <= 512, `kept on the screen: ${x}+${w}`);
  d.hover(d.rowAt(2)); d.buttonDown(); d.buttonUp(); eq(d.get(a, 0xC000, 2), [3, 1], 'its third item'); d.paintOk('after');
  // titles too wide for the bar: left out from the first that would push View off the screen
  const wide = 'W'.repeat(15);
  d.put(a, 0xC100, [4, ...[0, 1, 2, 3].flatMap(() => [...str(wide), 1, 9, 0, ...str('One')])]);
  d.press(['n']);
  const fit = ['Leap'];
  while (fit.length < 5 && barX([...fit, wide, 'View']).at(-2) + uiw('View') + 12 <= 512) fit.push(wide);
  fit.push('View');
  ok(fit.length < 6 && fit.length > 2, 'the case leaves some out: ' + fit.length);
  eq(d.bar(), barX(fit), 'as many as fit, then View'); d.paintOk('wide titles');
  d.openClick(fit.length - 1); eq(d.labels()[0], 'Desk colour', 'View is there and opens'); d.away();
  d.openClick(fit.length - 2); eq(d.labels()[0], 'One', 'the last that fits opens'); d.away(); d.paintOk('closed');
};

runSections();
