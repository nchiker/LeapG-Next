// Key Caps (programs/keycaps.asm): what is down is lit, what is typed is shown, the planes, the PC keys.
//   node tools/build-desk.mjs && node tests/keycaps.mjs
// Environment: ONLY=held,typed,planes,pckeys,window  PLANT=1: every section must fail.  SHOT=1: build/keycaps.png
import { writeFileSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';
import { boot, diskOf, read, root, ok, eq, sections, runSections, PLANT, PROGS, BANK } from './harness.mjs';

const LGP = read('build/lgp/KEYCAPS.LGP');
const NOW = 0, PLANE = 0x20, SEL = 0x21, LAST = 0x23, TLEN = 0x24, TYPED = 0x40, STAT = 0x80;

function open() {
  const d = boot(diskOf({ KEYCAPS: LGP }));
  const w = d.load(['KEYCAPS'], { keepList: true }).KEYCAPS;
  d.w = w;
  const at = () => d.peek(PROGS + 16 * w + 2) * BANK;
  d.b = (a) => d.memory.ram[at() + a];
  d.text = (a, n) => String.fromCharCode(...d.memory.ram.slice(at() + a, at() + a + n));
  d.typed = () => d.text(TYPED + 7, d.b(TLEN));
  d.status = () => d.text(STAT + 1, d.b(STAT));
  // the colour inside a cap's left edge (x, y as in the program's table)
  d.lit = (x, y) => { const g = d.geom(w); return d.pixel(g.x + x + 3, 2 * (g.y + y) + 3) === 6; };
  d.hold = (keys) => { d.down(keys); d.turn(); d.turn(); d.turn(); d.settle(); };
  d.drop = (keys) => { d.up(keys); d.turn(); d.turn(); d.settle(); };
  d.clickIn = (x, y) => { const g = d.geom(w); d.click(g.x + x, 2 * (g.y + y)); d.turn(); d.settle(); };
  return d;
}
const A = [26, 72], Q = [17, 56], CAPS = [8, 88], CAPS2 = [395, 88], BRK = [357, 88], SPACE = [96, 104], ENTER = [368, 72];
const lit = (d, list) => list.map((p) => d.lit(...p));

// the opening hint ends inside the window
const hintFits = (d) => {
  const g = d.geom(d.w), bg = d.pixel(g.x + 3, 2 * (g.y + 157));
  for (let l = 2 * (g.y + 153); l < 2 * (g.y + 161); l++) for (let x = g.x + g.w - 20; x < g.x + g.w - 14; x++) if (d.pixel(x, l) !== bg) return false;
  return true;
};

sections.held = () => {
  const d = open();
  ok(hintFits(d), 'the hint fits');
  eq(lit(d, [A, Q, CAPS, BRK, SPACE, ENTER]), Array(6).fill(false), 'nothing held, nothing lit');
  d.paintOk('opened');
  d.hold(['a']);
  eq(lit(d, [A, Q]), [!PLANT, false], 'A held');
  d.paintOk('A held');
  d.hold(['q']);
  eq(lit(d, [A, Q]), [true, true], 'two held');
  d.drop(['a', 'q']);
  eq(lit(d, [A, Q]), [false, false], 'let go');
  d.hold(['\n']);
  eq(lit(d, [ENTER]), [true], 'Enter');
  d.drop(['\n']);
  d.hold(['^', ' ']);
  eq(lit(d, [CAPS, CAPS2, SPACE, BRK]), [true, true, true, true], 'Caps Shift and Space: Break too');
  d.paintOk('break');
  d.drop(['^', ' ']);
  eq(lit(d, [CAPS, SPACE, BRK]), [false, false, false], 'all out');
};

sections.typed = () => {
  const d = open();
  const tap = (keys) => { d.press(keys); d.turn(); d.settle(); };
  for (const k of 'hello') tap([k]);
  tap([' ']); tap(['^', 'w']); tap(['$', 'p']); tap(['o']); tap(['x']); tap(['1']);
  eq(d.typed(), PLANT ? 'hello' : 'hello W"ox1', 'the characters, the desktop\'s keys among them');
  eq(d.status(), 'Last key: 1  (code 49)', 'the last key');
  tap(['^', '0']);
  eq(d.typed(), 'hello W"ox', 'Caps Shift 0 takes one away');
  tap(['^', 'q']);
  eq(d.status(), 'Last key: Caps Shift + q  (code 241)', 'a capital, named');
  tap(['\n']);
  eq([d.typed(), d.status()], ['', 'Last key: Enter  (code 13)'], 'Enter clears');
  for (let i = 0; i < 45; i++) tap(['abcdefghi'[i % 9]]);
  eq(d.typed(), Array.from({ length: 45 }, (_, i) => 'abcdefghi'[i % 9]).join('').slice(-40), 'the oldest go');
  d.paintOk('a full line');
};

sections.planes = () => {
  const d = open();
  const cap = () => { const g = d.geom(d.w); let s = ''; for (let l = 2 * (g.y + 57); l < 2 * (g.y + 70); l++) for (let x = g.x + 19; x < g.x + 51; x++) s += d.pixel(x, l) === 0 || d.pixel(x, l) === 8 ? '#' : '.'; return s; };
  const plain = cap();
  d.hold(['^']);
  eq(d.b(PLANE), PLANT ? 0 : 1, 'Caps Shift held');
  ok(cap() !== plain, 'the capital shows');
  d.paintOk('caps plane');
  d.drop(['^']);
  d.clickIn(100, 19);
  // Caps Shift with 1-4 and 9 types nothing: those caps say nothing on that plane (5 says Move)
  const blank = (x) => { const g = d.geom(d.w), bg = d.pixel(g.x + x + 4, 2 * (g.y + 40) + 6); for (let l = 2 * (g.y + 43); l < 2 * (g.y + 52); l++) for (let i = x + 4; i < x + 32; i++) if (d.pixel(g.x + i, l) !== bg) return false; return true; };
  eq([8, 46, 84, 122, 312, 160].map(blank), [true, true, true, true, true, false], 'digits that type nothing');
  d.clickIn(30, 19);
  eq([d.b(PLANE), cap() === plain], [0, true], 'back');
  d.hold(['$']);
  eq(d.b(PLANE), 2, 'Symbol Shift held');
  d.drop(['$']);
  d.clickIn(100, 19);
  eq([d.b(SEL), d.b(PLANE)], [1, 1], 'Caps Shift clicked');
  d.paintOk('clicked caps');
  d.clickIn(220, 19);
  eq(d.b(PLANE), 2, 'Symbol Shift clicked');
  d.clickIn(30, 19);
  eq([d.b(PLANE), cap() === plain], [0, true], 'Plain clicked');
};

sections.pckeys = () => {
  const d = open();
  d.m.added.mouse.plug(); d.run(3); d.settle();
  const hold = (n, v) => { d.nk[n] |= v; d.turn(); d.turn(); d.turn(); d.settle(); };
  const drop = () => { d.nk.fill(0); d.turn(); d.turn(); d.settle(); };
  const p = d.ptr();
  hold(0, 1);                                   // left
  eq([d.lit(232, 135), d.lit(256, 135)], [!PLANT, false], 'the left arrow');
  eq([d.ptr(), d.status()], [p, 'Last key: Left  (code 16)'], 'it does not move the pointer, and is named');
  drop();
  eq(d.lit(232, 135), false, 'let go');
  hold(1, 4);                                   // Backspace
  eq(d.lit(322, 119), true, 'Backspace');
  drop();
  hold(2, 4);                                   // the - key
  eq(d.lit(8, 135), true, 'the - key');
  d.paintOk('- held');
  drop();
  eq(d.typed(), '-', 'and it types');
};

sections.window = () => {
  const d = open();
  d.press(['^', '5']); d.press(['^', '7']);
  d.hold(['a']);
  eq(lit(d, [A, Q]), [!PLANT, false], 'moved: A lit where it now is');
  d.paintOk('moved');
  d.drop(['a']);
  if (process.env.SHOT) {
    d.press(['^', '8']); d.press(['^', '6']);
    for (const k of 'key caps') d.press([k]);
    d.press(['^', 'o']);
    d.hold(['^', 'd']);
    shot(d, 'build/keycaps.png');
    d.drop(['^', 'd']);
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
