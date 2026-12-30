// API 16 (docs/API16.md): G_XTEXT, G_XTEXTW and K_WIDTHS against a model made from the font files (fonts/adobe, the
// console fonts) and the rules, not from tools/ffonts.mjs; and Write's Font menu, styles, files and printing.
//   node tools/build-desk.mjs && node tests/fonts.mjs
// Environment: ONLY=section,...  SEED  OPS  ALL=1  PLANT=1.
import { readFileSync, rmSync, writeFileSync } from 'node:fs';
import { gunzipSync } from 'node:zlib';
import { execFileSync, spawnSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { boot, diskOf, read, ok, eq, sections, runSections, rng, root, sym, PLANT, PROGS, BANK, MX0, PICTURE, Stop } from './harness.mjs';
import { docReaders } from './writedoc.mjs';

const H = [12, 16, 24, 32], BASE = [9, 12, 19, 25], PX = [11, 14, 24, 34], U = [[11, 1], [13, 1], [20, 2], [28, 2]];
const GAP = [1, 1, 2, 2], SPACE = [4, 5, 7, 9];
const TERM = [['Lat15-Terminus12x6'], ['Lat15-Terminus16', 'Lat15-TerminusBold16'], ['Lat15-Terminus24x12', 'Lat15-TerminusBold24x12'], ['Lat15-Terminus32x16', 'Lat15-TerminusBold32x16']];

// ---- the model ----------------------------------------------------------------------------------------------------
function psf(name) {
  const p = gunzipSync(readFileSync('/usr/share/consolefonts/' + name + '.psf.gz')), map = new Map();
  let count, size, head, h, W;
  if (p[0] === 0x36) { count = p[2] & 1 ? 512 : 256; size = p[3]; head = 4; h = size; W = 8; let at = head + count * size; for (let g = 0; g < count; g++) for (let u; (u = p.readUInt16LE(at), at += 2, u !== 0xFFFF);) if (!map.has(u)) map.set(u, g); }
  else { head = p.readUInt32LE(8); count = p.readUInt32LE(16); size = p.readUInt32LE(20); h = p.readUInt32LE(24); W = p.readUInt32LE(28); let at = head + count * size; for (let g = 0; g < count; g++, at++) { const s = at; while (p[at] !== 0xFF) at++; for (const c of p.subarray(s, at).toString('utf8')) if (!map.has(c.codePointAt(0))) map.set(c.codePointAt(0), g); } }
  const rb = Math.ceil(W / 8);
  return (code) => { const g = map.get(code); return Array.from({ length: h }, (_, r) => Array.from({ length: W }, (_, i) => (p[head + g * size + r * rb + (i >> 3)] >> (7 - (i & 7))) & 1)); };
}
const bdfs = new Map();
function bdf(name) {
  if (bdfs.has(name)) return bdfs.get(name);
  const out = new Map();
  for (const c of readFileSync(root + 'fonts/adobe/' + name + '.bdf', 'latin1').split('STARTCHAR').slice(1)) {
    const num = (k) => c.match(new RegExp('^' + k + ' (.*)$', 'm'))[1].trim().split(' ').map(Number);
    const rows = c.split('BITMAP\n')[1].split('ENDCHAR')[0].trim().split('\n').filter(Boolean);
    const [w, h, x, y] = num('BBX');
    const px = [];
    rows.forEach((s, r) => { for (let i = 0; i < w; i++) if ((parseInt(s[i >> 2], 16) >> (3 - (i & 3))) & 1) px.push([x + i, r, y, h]); });
    out.set(num('ENCODING')[0], { adv: num('DWIDTH')[0], px: px.map(([gx, r]) => [gx, r, y, h]) });
  }
  bdfs.set(name, out);
  return out;
}
const letters = new Map();
// a letter as it is before italic and underline: {adv, px: [x from the pen, row in the cell]}
export function letter(font, face, code) {
  if (code < 32 || code >= 127) code = 32;
  const key = `${font & 7}:${face}:${code}`;
  if (letters.has(key)) return letters.get(key);
  const size = font & 3, bold = font & 4 ? 1 : 0, tf = face & 3, extra = face & 8 ? 3 : face & 4 ? 2 : 0;
  let adv, px = [];
  if (!tf) {
    if (code === 32) adv = SPACE[size];
    else {
      const rows = psf(TERM[size][bold] ?? TERM[size][0])(code);
      const cols = rows[0].map((_, i) => rows.some((r) => r[i]));
      const l = cols.indexOf(true), r = cols.lastIndexOf(true), smear = bold && !TERM[size][1] ? 1 : 0;
      rows.forEach((row, y) => { for (let x = 0; x <= r - l + smear; x++) if (row[l + x] || (smear && x > 0 && row[l + x - 1])) px.push([x, y]); });
      adv = r - l + 1 + GAP[size] + smear;
    }
  } else {
    const g = bdf(['tim', 'helv', 'cour'][tf - 1] + (bold ? 'B' : 'R') + PX[size] + 'px').get(code);
    adv = g.adv;
    for (const [gx, r, y, h] of g.px) { const row = BASE[size] - (y + h) + r; if (row >= 0 && row < H[size]) px.push([gx, row]); }
  }
  if (face & 12) {
    const P = new Set(px.map(([x, y]) => `${x},${y}`)), D = new Set();
    for (const [x, y] of px) for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) if (y + dy >= 0 && y + dy < H[size]) D.add(`${x + dx},${y + dy}`);
    const all = new Set(D);
    if (face & 8) for (const k of D) { const [x, y] = k.split(',').map(Number); if (y + 1 < H[size]) all.add(`${x + 1},${y + 1}`); }
    px = [...all].filter((k) => !P.has(k)).map((k) => k.split(',').map(Number)).map(([x, y]) => [x + 1, y]);
  }
  const out = { adv: adv + extra, px };
  letters.set(key, out);
  return out;
}
export const width = (font, face, s) => [...s].reduce((a, c) => a + letter(font, face, c.charCodeAt(0)).adv, 0);
function model(pic, font, face, s, x, y, clip) {
  const size = font & 3, h = H[size], top = 2 * y, [cx0, cy0, cx1, cy1] = clip;
  const set = (px, line, c) => {
    if (px < cx0 || px >= cx1 || line < cy0 || line >= cy1 || px < 0 || px > 511) return;
    const i = line * 256 + (px >> 1);
    pic[i] = px & 1 ? (pic[i] & 0xF0) | c : (pic[i] & 0x0F) | (c << 4);
  };
  const inv = font & 32, paper = inv ? 8 : 15, ink = inv ? 15 : 0;
  if (!(font & 64)) { const w = width(font, face, s); for (let l = 0; l < h; l++) for (let i = 0; i < w; i++) set(x + i, top + l, paper); }
  let pen = x;
  for (const ch of s) {
    const g = letter(font, face, ch.charCodeAt(0));
    for (const [gx, gy] of g.px) set(pen + gx + (font & 16 ? ((h - 1 - gy) >> 2) - (h >> 4) : 0), top + gy, ink);
    if (font & 8) for (let t = 0; t < U[size][1]; t++) for (let i = 0; i < g.adv; i++) set(pen + i, top + U[size][0] + t, ink);
    pen += g.adv;
  }
  return pen;
}

// ---- kernel calls from the idle loop ------------------------------------------------------------------------------
const IDLE = sym.get('IDLE');
const XTEXT = 0x01ED, XTEXTW = 0x01F0, WIDTHS = 0x01F3, FTEXT = 0x0154, CX = 0xE010, GA = 0xE000, TEXT = 0x6900, CURCOL = 0xE05E;
function call(d, at, a, e = 0, hl = 0) {
  const s = d.state, idle = s.sp, sp = (idle - 2) & 0xFFFF;
  d.poke(sp, IDLE & 255); d.poke(sp + 1, IDLE >> 8);
  s.sp = sp; s.pc = at; s.a = a; s.e = e; s.h = hl >> 8; s.l = hl & 255; s.halted = 0; s.prefix = 0;
  const t = d.m.bus.ticks;
  for (let n = 0; !(s.pc === IDLE && s.sp === idle); n++) { if (n > 6e6) throw new Stop('the call did not return'); d.m.stepInstruction(); }
  d.ticks = d.m.bus.ticks - t;
  return s.h * 256 + s.l;
}
function xcase(d, font, face, s, x, y, clip, what, at = XTEXT) {
  [...s].forEach((c, i) => d.poke(TEXT + i, c.charCodeAt(0)));
  const set = () => { d.poke16(GA, x & 0xFFFF); d.poke16(GA + 2, y); d.poke16(GA + 4, TEXT); d.poke(GA + 6, s.length); clip.forEach((v, i) => d.poke16(CX + 2 * i, v)); };
  set();
  const w = call(d, XTEXTW, font, face);
  if (!eq(w, width(font, face, s), what + ': width')) return false;
  const want = d.picture().slice();
  const end = model(want, font, face, s, x, y, clip);
  set();
  const colour = d.peek(CURCOL);
  const got = call(d, at, font, face);
  eq(got, end & 0xFFFF, what + ': HL');
  wait(d);                                          // the chip done (no turn of the loop: the desk's windows would paint)
  const after = d.picture();
  if (PLANT) want[(2 * y + 3) * 256 + 40] ^= 0x50;
  let bad = 0, first = null;
  for (let i = 0; i < PICTURE; i++) if (after[i] !== want[i]) { bad++; first ??= [2 * (i & 255), i >> 8, after[i], want[i]]; }
  eq([d.peek(CURCOL), d.m.added.commands.read(0x32)], [colour, 0xFF], what + ': colour kept, bank away');
  return ok(!bad, `${what}: ${bad} bytes wrong, first at x,line,got,want ${JSON.stringify(first)}`);
}
const wait = (d) => { for (let n = 0; d.video.read(0x52, d.m.bus.ticks) & 0x80; n++) { if (n > 4e6) throw new Stop('chip stays busy'); d.m.stepInstruction(); } };
const noise = (d, rnd) => { for (let i = 0; i < PICTURE; i++) d.video.ram[i] = rnd(0, 255); };
const CHARS = Array.from({ length: 95 }, (_, i) => String.fromCharCode(32 + i)).join('');
const FULL = [0, 0, 512, 384];

sections.letters = () => {                        // every letter of every face, size and weight
  const d = boot(diskOf({})), { rnd } = rng(1);
  for (let tf = 1; tf < 4; tf++) for (let f = 0; f < 8; f++) {
    noise(d, rnd);
    for (let i = 0; i < CHARS.length; i += 12) if (!xcase(d, f, tf, CHARS.slice(i, i + 12), 3, 10 + i / 12 * 16, FULL, `typeface ${tf} font ${f} letters from ${i}`)) return;
  }
};
sections.effects = () => {                        // outline and shadow in every typeface, size and weight
  const d = boot(diskOf({})), { rnd } = rng(2);
  for (let face = 4; face < 16; face++) for (let f = 0; f < 8; f++) {
    noise(d, rnd);
    if (!xcase(d, f, face, 'Ag(j_|@WM', 5, 20, FULL, `face ${face} font ${f}`)) return;
    if (!xcase(d, f | 24, face, 'fjy{ Q.', 7, 60, FULL, `face ${face} font ${f} italic underlined`)) return;
  }
  for (let face of [4, 9, 14, 8]) for (let f = 0; f < 4; f++) for (let i = 0; i < CHARS.length; i += 12) if (!xcase(d, f, face, CHARS.slice(i, i + 12), 3, 10 + i / 12 * 16, FULL, `face ${face} font ${f} from ${i}`)) return;
};
sections.random = () => {
  const d = boot(diskOf({})), { rnd, pick } = rng(Number(process.env.SEED ?? 1));
  noise(d, rnd);
  for (let i = 0; i < Number(process.env.OPS ?? 700); i++) {
    const font = rnd(0, 127), face = rnd(0, 15);
    const s = Array.from({ length: rnd(0, 9) }, () => (rnd(0, 20) ? CHARS[rnd(0, 94)] : String.fromCharCode(pick([1, 10, 127, 200])))).join('');
    const x = rnd(0, 3) ? rnd(0, 470) : pick([0, 1, 2, 505, 511, -1, -9, -30]), y = rnd(0, 175);
    let clip = FULL;
    if (rnd(0, 2)) {
      const x0 = rnd(Math.min(500, Math.max(0, x - 4)), Math.min(500, Math.max(0, x) + 40)), y0 = rnd(Math.max(0, 2 * y - 4), 2 * y + 20);
      clip = [x0, Math.min(y0, 383), Math.min(512, x0 + rnd(0, 120)), Math.min(384, y0 + rnd(0, 40))];
    }
    if (i % 100 === 99) noise(d, rnd);
    if (!xcase(d, font, face, s, x, y, clip, `case ${i} (font ${font} face ${face}, ${JSON.stringify(s)} at ${x},${y} clip ${clip})`)) return;
  }
  xcase(d, 3, 13, CHARS.repeat(3).slice(0, 255), 0, 0, FULL, 'a line of 255');
  // face 0 with nothing is G_FTEXT itself
  xcase(d, 9, 0, 'plain as before', 30, 40, FULL, 'face 0');
};
sections.widths = () => {
  const d = boot(diskOf({}));
  for (let face = 0; face < 16; face++) for (let f = 0; f < 8; f++) {
    call(d, WIDTHS, f, face, TEXT);
    const got = Array.from({ length: 95 }, (_, i) => d.peek(TEXT + i)), want = Array.from({ length: 95 }, (_, i) => letter(f, face, 32 + i).adv);
    if (PLANT) want[3]++;
    if (!eq(got, want, `widths face ${face} font ${f}`)) return;
  }
};
// lab times, 8x: not the board
sections.speed = () => {
  const d = boot(diskOf({})), s = 'The quick brown fox jumps over the lazy dog, then 0123456789.';
  [...s].forEach((c, i) => d.poke(TEXT + i, c.charCodeAt(0)));
  const ms = (at, font, face) => { d.poke16(GA, 0); d.poke16(GA + 2, 40); d.poke16(GA + 4, TEXT); d.poke(GA + 6, s.length); FULL.forEach((v, i) => d.poke16(CX + 2 * i, v)); call(d, at, font, face); wait(d); return d.ticks; };
  const perMs = 3528000 * 8 / 1000;
  for (let size = 0; size < 4; size++) console.log(`     size ${size}: ${s.length} letters, ms (lab) plain ${(ms(FTEXT, size, 0) / perMs).toFixed(1)}, serif ${(ms(XTEXT, size, 1) / perMs).toFixed(1)}, typewriter ${(ms(XTEXT, size, 3) / perMs).toFixed(1)}, outline ${(ms(XTEXT, size, 5) / perMs).toFixed(1)}, shadow ${(ms(XTEXT, size, 9) / perMs).toFixed(1)}`);
  ok(PLANT ? false : true, 'timed');
};

// ---- Write --------------------------------------------------------------------------------------------------------
const LGP = read('build/lgp/WRITE.LGP');
const SYM = `${tmpdir()}/fonts-test-${process.pid}.sym`;
execFileSync('sjasmplus', ['--nologo', '--msg=none', '-Isrc', '-Iprograms', `-DOUT="${SYM}.bin"`, `--sym=${SYM}`, 'programs/write.asm'], { cwd: root });
const S = Object.fromEntries(readFileSync(SYM, 'utf8').split('\n').map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((m) => [m[1], parseInt(m[2], 16) & 0xFFFF]));
rmSync(SYM); rmSync(SYM + '.bin', { force: true });

const STYLE = 3, FONT = 5, OUT = 15, SHA = 16;   // the bar's titles, and Style's rows (dividing lines counted)
function writer(files = {}) {
  const disk = diskOf({ WRITE: LGP });
  for (const [n, b] of Object.entries(files)) disk.put(n, b);
  const d = boot(disk);
  d.w = d.load(['WRITE'], { keepList: true }).WRITE; d.disk = disk;
  d.m.added.mouse.plug(); d.run(3); d.settle();
  const at = (a) => d.peek(PROGS + 16 * d.w + (a < 0xC000 ? (a - 0x8000) >> 13 : 2)) * BANK + (a & 0x1FFF);
  d.b = (a) => d.memory.ram[at(a)];
  d.wd = (a) => d.b(a) | (d.b(a + 1) << 8);
  d.mem = (a, n) => Array.from(d.memory.ram.slice(at(a), at(a) + n));
  docReaders(d, S, () => d.w);
  const SIGNS = { '.': 'm', ',': 'n', '!': '1', '(': '8', ')': '9', '-': 'j' };
  d.str = (s) => {
    for (const c of s) {
      if (c === '\r') d.press(['\n'], 1); else if (SIGNS[c]) d.press(['$', SIGNS[c]], 1);
      else if (c >= 'A' && c <= 'Z') d.press(['^', c.toLowerCase()], 1); else d.press([c], 1);
    }
    d.settle();
  };
  d.ctrl = (c) => { d.nk[2] |= 2; d.press([c]); d.nk[2] &= ~2; d.settle(); };
  d.pick = (title, row) => {
    d.warp(d.peek16(0x6D03 + 2 * title) + 6, 7); d.buttonDown(); d.buttonUp();
    d.warp(d.peek16(MX0) + 20, 2 * (10 + 8 * row) + 7); d.turn(); d.buttonDown(); d.buttonUp();
    d.settle();
  };
  // each letter's [font byte, face byte]
  d.styles = () => d.text().split('').map((c, i) => { const a = d.pairAt(i)[1]; const k = c === '\r' ? d.b(S.RMARK + a) : a; return [d.b(S.STYF + k), d.b(S.STYX + k)]; });
  d.faces = () => d.styles().map((x) => x[1]);
  // the line starts, by a wrap of its own with the model's widths
  d.wrapOk = (what) => {
    const s = d.text(), st = d.styles(), maxw = d.wd(S.MAXW), starts = [];
    let at = 0;
    while (at <= s.length) {
      starts.push(at);
      let room = maxw, i = at, space = 0;
      for (;;) {
        if (i === s.length) { i = -1; break; }
        if (s[i] === '\r') { i++; break; }
        const w = letter(st[i][0], st[i][1], s.charCodeAt(i)).adv;
        if (s[i] === ' ') { room = Math.max(0, room - w); i++; space = i; continue; }
        if (w <= room) { room -= w; i++; continue; }
        if (space) i = space; else if (i === at) i++;
        break;
      }
      if (i < 0) break;
      at = i;
    }
    eq(d.lines().map((l) => l.s), starts, what + ': the lines');
  };
  return d;
}
const openFile = (d, name) => { d.ctrl('o'); d.str(name); d.press(['\n']); d.settle(); d.settle(); };
const chars = (b) => Buffer.from(b ?? []).toString('latin1');

sections.menu = () => {
  const d = writer();
  d.str('abc ');
  d.pick(FONT, 1); d.str('def '); eq(d.faces().slice(4), [1, 1, 1, 1], 'Serif from the menu');
  d.pick(FONT, 2); d.str('g'); d.pick(FONT, 3); d.str('h'); d.pick(FONT, 0); d.str('i ');
  d.pick(STYLE, OUT); d.str('o'); d.pick(STYLE, SHA); d.str('p'); d.pick(STYLE, OUT); d.str('q'); d.pick(STYLE, SHA); d.str('r');
  eq(d.faces().slice(8), [2, 3, 0, 0, 4, 12, 8, 0], 'Sans, Typewriter, Plain; Outline and Shadow toggle');
  eq(d.b(S.NSTY) > 32, true, 'styles of their own');
  d.paintOk('mixed faces'); d.wrapOk('mixed faces');
  // over a selection: the face is kept when bold, size and italic change, and Undo takes a face back
  d.ctrl('a'); d.pick(FONT, 1); eq(new Set(d.faces().map((f) => f & 3)).size, 1, 'all serif'); eq(d.b(S.f_serif) & 2, 2, 'ticked');
  d.ctrl('b'); d.ctrl('g'); eq([...new Set(d.faces().map((f) => f & 3))], [1], 'still serif');
  eq([...new Set(d.styles().map((s) => s[0]))], [6], 'bold, large');
  d.paintOk('all serif large'); d.wrapOk('all serif large');
  d.ctrl('z'); eq([...new Set(d.styles().map((s) => s[0]))], [5], 'Undo of the size');
  d.pick(FONT, 2); d.ctrl('z'); eq([...new Set(d.faces().map((f) => f & 3))], [1], 'Undo of the face'); d.paintOk('after Undo');
  // Outline over a selection where only some have it: all get it; again takes it off all
  d.pick(STYLE, OUT); eq([...new Set(d.faces().map((f) => f & 4))], [4], 'all outlined'); eq(d.b(S.f_outline) & 2, 2, 'ticked');
  d.pick(STYLE, OUT); eq([...new Set(d.faces().map((f) => f & 4))], [0], 'none');
};

sections.lines = () => {                          // long mixed text: wraps and paints, with more faces and sizes than the pages hold
  const d = writer();
  for (let i = 0; i < 6; i++) { d.pick(FONT, i % 4); if (i % 3 === 1) d.ctrl('g'); if (i % 3 === 2) d.ctrl('k'); if (i === 4) d.pick(STYLE, SHA); d.str('some words to wrap here and there '); }
  d.wrapOk('six faces'); d.paintOk('six faces');
  d.ctrl('a'); d.pick(FONT, 3); d.wrapOk('all typewriter'); d.paintOk('all typewriter');
};

sections.files = () => {
  const d = writer();
  d.str('plain only'); d.ctrl('s'); d.press(['\n']); d.settle();
  let f = d.disk.get('DOC.WRI');
  eq([chars(f.slice(0, 4)), f[5], f[8]], ['WRI2', 0, 32], 'no face: the header and the 32 styles as before');
  eq(Array.from({ length: 32 }, (_, i) => Array.from(f.slice(12 + 4 * i, 16 + 4 * i))), Array.from({ length: 32 }, (_, i) => [i, 0, 0, 0]), 'the style table as before');
  d.str(' '); d.pick(FONT, 1); d.str('serif'); d.pick(STYLE, SHA); d.str(' shaded'); d.pick(STYLE, SHA); d.pick(FONT, 3); d.str(' typed');
  d.ctrl('s'); d.settle();
  f = d.disk.get('DOC.WRI');
  const n = f[6] | (f[7] << 8), nsty = f[8], nrul = f[9];
  eq([f[5], nsty > 32, f.length], [3, true, 12 + 4 * nsty + 32 * nrul + 2 * n + 1 + 104], 'faces: header 3, header and footer at the end');
  const table = Array.from({ length: nsty - 32 }, (_, i) => Array.from(f.slice(140 + 4 * i, 144 + 4 * i)));
  eq(table, [[1, 1, 0, 0], [1, 1, 2, 0], [1, 3, 0, 0]], 'the styles of their own: typeface, then 1 outline 2 shadow');
  const text = d.text(), styles = JSON.stringify(d.styles()), pic = d.picture();
  d.ctrl('n'); d.settle(); eq(d.text(), '', 'New');
  openFile(d, 'doc.wri');
  eq([d.text(), JSON.stringify(d.styles())], [text, styles], 'opened again'); d.paintOk('opened');
  // the faces of a file whose header does not say so are not looked at
  const g = Uint8Array.from(f); g[5] = 2; d.disk.put('OLD.WRI', g);
  // copy and paste into another document keeps the faces
  d.ctrl('a'); d.ctrl('c'); d.ctrl('n'); d.settle(); d.ctrl('v'); d.settle();
  eq([d.text(), JSON.stringify(d.styles())], [text, styles], 'pasted into a new one');
  const d2 = writer({ 'A.WRI': g });
  openFile(d2, 'a.wri');
  eq([d2.text(), [...new Set(d2.faces())]], [text, [0]], 'header 2: no faces');
  // styles are numbered afresh in another Write: by font and face, not by the file's numbers
  const d3 = writer({ 'A.WRI': f });
  d3.pick(FONT, 2); d3.str('x'); d3.ctrl('n'); d3.arm(); d3.press(['d']); d3.settle();
  openFile(d3, 'a.wri');
  eq([d3.text(), JSON.stringify(d3.styles())], [text, styles], 'with another style already numbered');
  d3.paintOk('renumbered');
};

sections.print = () => {
  const d = writer();
  d.str('plain'); d.ctrl('p'); d.press(['\n']); d.settle();
  let ps = chars(d.disk.get('UNTITLED.PS'));
  eq([ps.includes('Times'), ps.includes('/U{'), ps.includes('(plain) T')], [false, false, true], 'no face: the file as before');
  d.str(' '); d.pick(FONT, 1); d.str('serif'); d.pick(FONT, 2); d.str(' sans'); d.pick(FONT, 3); d.str(' typed'); d.pick(STYLE, OUT); d.str(' edged'); d.pick(STYLE, SHA); d.str(' both'); d.pick(STYLE, OUT); d.str(' cast');
  d.ctrl('p'); d.press(['\n']); d.settle(); if (d.b(S.MODE) === 3) { d.press(['\n']); d.settle(); }
  ps = chars(d.disk.get('UNTITLED.PS'));
  eq([ps.match(/\/U\{/g)?.length, ps.includes('/Times-Roman'), ps.includes('/Courier')], [1, true, true], 'the faces, once');
  const runs = ps.split('\n').filter((l) => /\) [TU]$/.test(l)).map((l) => l.match(/^\d+ \d+ (\d+) (\d+) (\d+) (\d+)( \d)? \((.*)\) ([TU])$/)).map((m) => [Number(m[2]), m[5]?.trim() ?? '', m[6].trim(), m[7], Number(m[1])]);
  // face 0 and sans print as Helvetica (FN 0), serif FN 4, typewriter FN 8
  eq(runs.map((r) => r.slice(0, 4)), [[0, '', 'plain', 'T'], [4, '', 'serif', 'T'], [0, '', 'sans', 'T'], [8, '', 'typed', 'T'], [8, '1', 'edged', 'U'], [8, '3', 'both', 'U'], [8, '2', 'cast', 'U']], 'each run its font and effect');
  eq(runs.map((r) => r[4]), [['plain', 0], ['serif', 1], ['sans', 2], ['typed', 3], ['edged', 7], ['both', 15], ['cast', 11]].map(([s, face]) => width(1, face, s)), 'the widths of the screen');
  const gs = spawnSync('gs', ['-q', '-dNOPAUSE', '-dBATCH', '-dSAFER', '-sDEVICE=png16m', '-r96', `-sOutputFile=${root}build/fonts-print.png`, '-'], { input: ps });
  if (gs.error) console.log('     (no ghostscript: the page not checked)'); else eq([gs.status, String(gs.stderr)], [0, ''], 'ghostscript: no errors');
};

runSections();
