// Key Caps (programs/keycaps.asm): the PC keyboard. Keys are pressed as the board presses them from a USB keyboard's
// report (the FPGA's key table with the desktop's $24 = 1), so what each cap says is checked against what arrives.
//   node tools/build-desk.mjs && node tests/keycaps.mjs
// Environment: ONLY=legends,held,shifted,letterheld,typed,planes,window  PLANT=1: every section must fail.  SHOT=1: build/keycaps.png
import { writeFileSync } from 'node:fs';
import { BLOCK } from '../tools/lgp.mjs';
import { deflateSync, crc32 } from 'node:zlib';
import { boot, diskOf, read, root, ok, eq, sections, runSections, PLANT, PROGS, BANK } from './harness.mjs';

const LGP = read('build/lgp/KEYCAPS.LGP');
const PLANE = 0x20, SEL = 0x21, CAPTAB = 0x38, TLEN = 0x24, TYPED = 0x40, STAT = 0x80, CAPLEN = 14;

// ---- the PC keyboard. A key: [the cap's first label, usage or modifier, which of the two of that name]
// Stock keys per usage, plain and with Shift (fpga/PICO_BRIDGE.md; 'char' = a held Shift adds no CAPS SHIFT), and the
// new-keys numbers (ts_hidkeys.v): with $24 = 1 a key that has one presses no stock key.
const STOCK = {};
[...'abcdefghijklmnopqrstuvwxyz'].forEach((c, i) => { STOCK[4 + i] = [[c], ['^', c], true]; });
const SHIFTED = [['$', '1'], ['$', '2'], ['$', '3'], ['$', '4'], ['$', '5'], ['$', 'h'], ['$', '6'], ['$', 'b'], ['$', '8'], ['$', '9']];
[...'1234567890'].forEach((c, i) => { STOCK[0x1E + i] = [[c], SHIFTED[i], true]; });
Object.assign(STOCK, { 0x28: [['\n'], ['\n'], false], 0x29: [['^', ' '], ['^', ' '], true], 0x2C: [[' '], [' '], false], 0x4C: [['^', '0'], ['^', '0'], true] });
const NEWKEY = { 0x50: 0, 0x4F: 1, 0x52: 2, 0x51: 3, 0x3A: 4, 0x3B: 5, 0x3C: 6, 0x3D: 7, 0x3E: 8, 0x2B: 9, 0x2A: 10, 0x39: 11, 0x4B: 12, 0x4E: 13,
  0x2D: 18, 0x2E: 19, 0x2F: 20, 0x30: 21, 0x31: 22, 0x33: 23, 0x34: 24, 0x36: 25, 0x37: 26, 0x38: 27 };
const MODS = { lctrl: 1, lshift: 2, lalt: 4, lwin: 8, rctrl: 16, rshift: 32, ralt: 64, rwin: 128 };
function report(names) {
  let mods = 0; const usages = [];
  for (const n of names) if (n in MODS) mods |= MODS[n]; else usages.push(USAGE[n]);
  const keys = new Set(), nk = [0, 0, 0, 0], add = (n) => { nk[n >> 3] |= 1 << (n & 7); };
  const shift = mods & 0x22; let ch = false;
  for (const u of usages) {
    if (u in NEWKEY) add(NEWKEY[u]);
    // either Ctrl picks the table's Ctrl columns: a letter or digit is then its key alone, and no character
    else if (mods & 0x11 && u >= 4 && u <= 0x27) keys.add(STOCK[u][0][0]);
    else if (STOCK[u]) { STOCK[u][shift ? 1 : 0].forEach((k) => keys.add(k)); ch ||= STOCK[u][2]; }
  }
  if (mods & 1) keys.add('$');
  if (shift && !ch) keys.add('^');
  if (mods & 0x88) add(14);
  if (mods & 4) add(15);
  if (mods & 64) add(16);
  if (mods & 16) add(17);
  return { keys: [...keys], nk };
}
// name -> usage
const USAGE = {};
[...'abcdefghijklmnopqrstuvwxyz'].forEach((c, i) => { USAGE[c] = 4 + i; });
[...'1234567890'].forEach((c, i) => { USAGE[c] = 0x1E + i; });
Object.assign(USAGE, { Enter: 0x28, Esc: 0x29, Bksp: 0x2A, Tab: 0x2B, Space: 0x2C, '-': 0x2D, '=': 0x2E, '[': 0x2F, ']': 0x30, '\\': 0x31, ';': 0x33, "'": 0x34,
  '`': 0x35, ',': 0x36, '.': 0x37, '/': 0x38, 'Caps Lk': 0x39, Ins: 0x49, Home: 0x4A, PgUp: 0x4B, Del: 0x4C, End: 0x4D, PgDn: 0x4E, Right: 0x4F,
  Left: 0x50, Down: 0x51, Up: 0x52, Menu: 0x65 });
for (let i = 1; i <= 12; i++) USAGE['F' + i] = 0x39 + i;

function open({ mouse = true } = {}) {
  const d = boot(diskOf({ KEYCAPS: LGP }));
  if (mouse) { d.m.added.mouse.plug(); d.run(3); d.settle(); }
  const w = d.load(['KEYCAPS'], { keepList: true }).KEYCAPS;
  d.w = w;
  const at = () => d.peek(PROGS + 16 * w + 2) * BANK;
  d.b = (a) => d.memory.ram[at() + a];
  d.text = (a, n) => String.fromCharCode(...d.memory.ram.slice(at() + a, at() + a + n));
  d.typed = () => d.text(TYPED + 7, d.b(TLEN));
  d.status = () => d.text(STAT + 1, d.b(STAT));
  // the caps as the program has them
  const prog = (a) => (a < 0x8039 ? LGP[a - 0x8000] : LGP[a - 0x8000 + BLOCK]) ?? 0, word = (a) => prog(a) | (prog(a + 1) << 8);
  const str = (a) => { let t = ''; while (prog(a)) t += String.fromCharCode(prog(a++)); return t; };
  d.caps = [];
  for (let a = d.b(CAPTAB) | (d.b(CAPTAB + 1) << 8); prog(a + 1) !== 0xFF && d.caps.length < 200; a += CAPLEN)
    d.caps.push({ x: word(a), y: prog(a + 2), w: prog(a + 3), h: prog(a + 4), flags: prog(a + 7), labels: [8, 10, 12].map((o) => str(word(a + o))) });
  d.fill = (c) => { const g = d.geom(w); return d.pixel(g.x + c.x + 2, 2 * (g.y + c.y) + 3); };
  d.litNames = () => d.caps.filter((c) => d.fill(c) === 6).map((c) => c.labels[0]);
  const set = (names) => {
    const r = report(names);
    d.m.keyboard.matrix.fill(0x1F); d.down(r.keys); r.nk.forEach((v, i) => { d.nk[i] = v; });
    d.turn(); d.turn(); d.turn(); d.settle();
  };
  // held in the order given, as fingers go down; let go all at once
  d.hold = (...names) => names.forEach((_, i) => set(names.slice(0, i + 1)));
  d.drop = () => set([]);
  d.tap = (...names) => { d.hold(...names); d.drop(); };
  d.clickIn = (x, y) => { const g = d.geom(w); d.click(g.x + x, 2 * (g.y + y)); d.turn(); d.settle(); };
  return d;
}

// every cap: in the window, apart from the others, by at least 2 pixels or screen lines, and its labels fit
sections.legends = () => {
  const d = open(), g = d.geom(d.w), widths = read('build/fwidth.bin');
  eq(d.caps.length, 84, 'caps');
  const names = d.caps.map((c) => c.labels[0]);
  eq(Object.keys(USAGE).filter((n) => !names.includes(n)), [], 'every key of the table has a cap');
  for (const c of d.caps) {
    ok(c.x >= 8 && c.x + c.w <= g.w - 8 && c.y + c.h <= g.h - 4, `${c.labels[0]} inside the window`);
    for (const l of c.labels) {
      const size = l.length === 1 ? 1 : 0, wide = [...l].reduce((a, ch) => a + widths[size * 2 * 96 + ch.charCodeAt(0) - 32], 0) - 1;
      ok(l.length > 0 && wide <= c.w - (PLANT ? 40 : 2), `"${l}" (${wide}) fits its cap of ${c.w}`);
    }
    for (const o of d.caps) if (o !== c) ok(c.x + c.w + 2 <= o.x || o.x + o.w + 2 <= c.x || c.y + c.h + 1 <= o.y || o.y + o.h + 1 <= c.y, `${c.labels[0]} and ${o.labels[0]} apart`);
  }
  // greyed exactly the keys that send the machine nothing
  const nothing = Object.keys(USAGE).filter((n) => { const r = report([n]); return !r.keys.length && r.nk.every((v) => !v); });
  eq(d.caps.filter((c) => c.flags === 7).map((c) => c.labels[0]).sort(), nothing.sort(), 'the grey caps');
  eq(d.caps.filter((c) => d.fill(c) === 14).length, nothing.length, 'and painted grey');
  d.paintOk('opened');
};

// each key alone: its cap lights, and only its (the two Shifts and the two Win keys cannot be told apart)
sections.held = () => {
  const d = open();
  eq(d.litNames(), [], 'nothing held, nothing lit');
  for (const n of Object.keys(USAGE)) {
    const c = d.caps.find((c) => c.labels[0] === n);
    d.hold(n);
    eq(d.litNames(), c.flags === 7 ? [] : [PLANT ? '?' : n], `${n} held`);
    d.drop();
  }
  for (const [mod, lit] of [['lshift', ['Shift', 'Shift']], ['rshift', ['Shift', 'Shift']], ['lctrl', ['Ctrl']], ['rctrl', ['Ctrl']], ['lalt', ['Alt']], ['ralt', ['Alt']], ['lwin', ['Win', 'Win']], ['rwin', ['Win', 'Win']]]) {
    d.hold(mod);
    eq(d.litNames(), lit, mod);
    const xs = d.caps.filter((c) => d.fill(c) === 6).map((c) => c.x);
    if (mod === 'lctrl' || mod === 'lalt') ok(xs[0] < 120, mod + ' is the left one');
    if (mod === 'rctrl' || mod === 'ralt') ok(xs[0] > 250, mod + ' is the right one');
    d.drop();
  }
  d.hold('a', 'q', 'F1');
  eq(d.litNames(), ['F1', 'q', 'a'], 'three held');
  d.paintOk('three held');
  d.drop();
  eq(d.litNames(), [], 'let go');
};

// Shift and left Ctrl with each key: the plane, what is lit, and what the cap says against what is typed
sections.shifted = () => {
  const d = open();
  const singles = Object.keys(USAGE).filter((n) => n.length === 1 && n !== '`');
  for (const [mod, plane, modLit] of [['lshift', 1, ['Shift', 'Shift']], ['lctrl', 2, ['Ctrl']]]) {
    for (const n of singles) {
      const c = d.caps.find((c) => c.labels[0] === n), label = c.labels[plane], dim = (c.flags >> plane) & 1;
      d.tap('Enter');
      d.hold(mod, n);
      eq(d.b(PLANE), PLANT ? 0 : plane, `${mod} ${n}: the plane`);
      eq(d.litNames().sort(), [...modLit, n].sort(), `${mod} ${n}: lit`);
      eq(d.typed(), dim ? '' : label, `${mod} ${n}: typed, the cap says "${label}"`);
      d.drop();
    }
  }
  // without Shift, too
  for (const n of singles) {
    d.tap('Enter'); d.tap(n);
    eq(d.typed(), n, `${n} typed`);
  }
  // Esc and Delete press CAPS SHIFT, but no Shift is held
  for (const [n, want] of [['Esc', ['Esc']], ['Del', ['Del']]]) {
    d.hold(n);
    eq([d.b(PLANE), d.litNames()], [0, want], n);
    d.drop();
    d.hold('lctrl', n);
    eq([d.b(PLANE), d.litNames().sort()], [2, ['Ctrl', n].sort()], 'Ctrl ' + n);
    d.drop();
  }
  d.hold('lshift', 'Space');
  eq([d.b(PLANE), d.litNames()], [1, ['Shift', 'Shift', 'Space']], 'Shift + Space');
  d.paintOk('Shift + Space');
  d.drop();
  d.hold('lshift', '2');
  d.paintOk('Shift + 2');
  d.drop();
  d.hold('lctrl', 'lshift', '6');
  eq([d.b(PLANE), d.litNames().sort()], [1, ['6', 'Ctrl', 'Shift', 'Shift']], 'Ctrl + Shift + 6');
  d.drop();
  d.hold('lshift', 'lctrl');
  eq([d.b(PLANE), d.litNames()], [1, ['Shift', 'Shift', 'Ctrl']], 'Shift and Ctrl');
  d.drop();
};

// with a letter already held, the digit is still Shift's or Ctrl's as pressed
sections.letterheld = () => {
  const d = open();
  for (const letter of ['a', 'q']) for (const [mod, plane, lit] of [['lshift', 1, ['Shift', 'Shift']], ['lctrl', 2, ['Ctrl']]]) for (const n of '1234567890') {
    d.hold(letter, mod, n);
    eq([d.b(PLANE), d.litNames().sort()], [PLANT ? 0 : plane, [...lit, n, letter].sort()], `${letter} held, then ${mod} ${n}`);
    d.drop();
  }
  // a Ctrl let go while the letter stays is not remembered
  d.hold('a', 'lctrl');
  eq(d.litNames().sort(), ['Ctrl', 'a'], 'a, Ctrl');
  d.drop();
  d.hold('a'); d.hold('a', 'lshift', '2');
  eq([d.b(PLANE), d.litNames().sort()], [1, ['2', 'Shift', 'Shift', 'a']], 'then Shift + 2');
  d.drop();
};

sections.typed = () => {
  const d = open();
  ok(d.status().startsWith('Press a key'), 'the hint');
  for (const k of 'hello') d.tap(k);
  d.tap('Space'); d.tap('lshift', 'w'); d.tap('lshift', "'"); d.tap('o'); d.tap('x'); d.tap('1');
  eq(d.typed(), PLANT ? 'hello' : 'hello W"ox1', 'the characters, the desktop\'s keys among them');
  eq(d.status(), 'Last key: 1  (code 49)', 'the last key');
  d.tap('Bksp');
  eq([d.typed(), d.status()], ['hello W"ox', 'Last key: Backspace  (code 12)'], 'Backspace');
  d.tap('Del');
  eq([d.typed(), d.status()], ['hello W"o', 'Last key: Delete  (code 176)'], 'Delete');
  d.tap('Esc');
  eq(d.status(), 'Last key: Esc (or Shift + Space)  (code 160)', 'Esc');
  d.tap('lshift', 'q');
  eq(d.status(), 'Last key: Shift + q  (code 241)', 'a capital, named');
  d.tap('rctrl', 's');
  eq(d.status(), 'Last key: right Ctrl + s  (code 211)', 'right Ctrl');
  const p = d.ptr();
  d.tap('Left');
  eq([d.ptr(), d.status()], [p, 'Last key: Left  (code 16)'], 'an arrow does not move the pointer, and is named');
  d.tap('rctrl', 'Right');
  eq(d.status(), 'Last key: End (right Ctrl + Right)  (code 23)', 'End');
  d.paintOk('the longest names');
  d.tap('Enter');
  eq([d.typed(), d.status()], ['', 'Last key: Enter  (code 13)'], 'Enter clears');
  const line = Array.from({ length: 45 }, (_, i) => 'abcdefghi'[i % 9]).join('');
  for (const k of line) d.tap(k);
  eq(d.typed(), line.slice(-40), 'the oldest go');
  d.paintOk('a full line');
};

sections.planes = () => {
  const d = open();
  const q = d.caps.find((c) => c.labels[0] === 'q');
  const cap = () => { const g = d.geom(d.w); let s = ''; for (let l = 2 * (g.y + q.y + 1); l < 2 * (g.y + q.y + q.h - 1); l++) for (let x = g.x + q.x + 2; x < g.x + q.x + q.w - 2; x++) s += d.pixel(x, l) === 0 ? '#' : '.'; return s; };
  const plain = cap();
  d.hold('lshift');
  eq(d.b(PLANE), PLANT ? 0 : 1, 'Shift held');
  ok(cap() !== plain, 'the capital shows');
  d.paintOk('shift plane');
  d.drop();
  eq([d.b(PLANE), cap()], [0, plain], 'back');
  d.hold('lctrl');
  eq([d.b(PLANE), d.fill(q)], [2, 14], 'Ctrl held: q types nothing, grey');
  d.paintOk('ctrl plane');
  d.drop();
  d.clickIn(90, 18);
  eq([d.b(SEL), d.b(PLANE)], [1, 1], 'Shift clicked');
  d.paintOk('clicked shift');
  d.clickIn(170, 18);
  eq(d.b(PLANE), 2, 'Left Ctrl clicked');
  d.clickIn(30, 18);
  eq([d.b(PLANE), cap()], [0, plain], 'Plain clicked');
};

sections.window = () => {
  const d = open({ mouse: false });
  d.press(['^', '5']); d.press(['^', '7']);
  const a = d.caps.find((c) => c.labels[0] === 'a');
  d.hold('a');
  eq(d.fill(a), PLANT ? 15 : 6, 'moved: A lit where it now is');
  d.paintOk('moved');
  d.drop();
  if (process.env.SHOT) {
    d.press(['^', '8']); d.press(['^', '6']);
    for (const k of 'key caps') d.tap(k === ' ' ? 'Space' : k);
    d.tap('lshift', 'o');
    d.nk[0] = 8; d.run(90); d.nk[0] = 0; d.settle();          // the pointer out of the way (the Down arrow)
    d.hold('d');
    shot(d, 'build/keycaps.png');
    d.drop();
    d.hold('lshift', '2');
    shot(d, 'build/keycaps-shift.png');
    d.drop();
    d.hold('lctrl');
    shot(d, 'build/keycaps-ctrl.png');
    d.drop();
  }
};

function shot(d, name) {
  d.run(2);
  const f = d.video.frame?.() ?? d.m.video.frame(), px = new Uint8Array(f.rgba.buffer, f.rgba.byteOffset, f.width * f.height * 4);
  const n = f.height === 240 ? 2 : 1, w = f.width, h = f.height * n;
  const raw = Buffer.alloc(h * (w * 3 + 1));
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) raw.set(px.subarray(((y / n | 0) * w + x) * 4, ((y / n | 0) * w + x) * 4 + 3), y * (w * 3 + 1) + 1 + x * 3);
  const chunk = (type, data) => { const body = Buffer.concat([Buffer.from(type), data]), head = Buffer.alloc(4), sum = Buffer.alloc(4); head.writeUInt32BE(data.length); sum.writeUInt32BE(crc32(body)); return Buffer.concat([head, body, sum]); };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr.set([8, 2, 0, 0, 0], 8);
  writeFileSync(root + name, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}

runSections();
