// Paint (programs/paint.asm, docs/PAINT.md) through the lab: the canvas in video memory, the screen against it, files.
//   node tools/build-desk.mjs && node tests/paint.mjs        ONLY=section,...   PLANT=1: every section must fail
import { readFileSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { deflateSync, crc32 } from 'node:zlib';
import { boot, diskOf, read, ok, eq, sections, runSections, assemble, sym as ksym, PLANT, current, root, MENU, DLG, BMAP, PROGS, POOL, NBANK } from './harness.mjs';

const LGP = read('build/lgp/PAINT.LGP');
execFileSync('sjasmplus', ['--nologo', '--msg=war', '-Isrc', '-Iprograms', '--sym=build/fixtures/paint.sym', `-DOUT="build/fixtures/paint.LGP"`, 'programs/paint.asm'], { cwd: root });
const sym = new Map(readFileSync(root + 'build/fixtures/paint.sym', 'utf8').split('\n')
  .map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((s) => [s[1], parseInt(s[2], 16)]));
const planted = new Set();
const plant = () => PLANT && !planted.has(current()) && !!planted.add(current());
const must = (got, want, what) => eq(got, plant() ? [want, 'planted'] : want, what);

const W = 512, H = 384, VX = 56, VY = 40, VW = 448, VH = 288;
const A = 12 * 8192, B = 36 * 8192, ROWB = 256;
const T = { pencil: 0, brush: 1, spray: 2, eraser: 3, line: 4, rect: 5, circle: 6, bucket: 7, select: 8, hand: 9, pick: 10, fat: 11 };

export function shot(m, path) {
  const f = m.video.frame(), px = new Uint8Array(f.rgba.buffer, f.rgba.byteOffset, f.width * f.height * 4), n = f.height === 240 ? 2 : 1, row = f.width * 4, h = f.height * n;
  const raw = Buffer.alloc(h * (f.width * 3 + 1));
  for (let y = 0; y < h; y++) for (let x = 0; x < f.width; x++) raw.set(px.subarray((y / n | 0) * row + x * 4, (y / n | 0) * row + x * 4 + 3), y * (f.width * 3 + 1) + 1 + x * 3);
  const chunk = (t, d) => { const body = Buffer.concat([Buffer.from(t), d]), a = Buffer.alloc(4), s = Buffer.alloc(4); a.writeUInt32BE(d.length); s.writeUInt32BE(crc32(body)); return Buffer.concat([a, body, s]); };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(f.width, 0); ihdr.writeUInt32BE(h, 4); ihdr.set([8, 2, 0, 0, 0], 8);
  writeFileSync(path, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}

export function machine(seed = 1, files = {}, first = []) {
  const disk = diskOf({ PAINT: LGP });
  for (const [n, b] of Object.entries(files)) disk.put(n, b);
  const d = boot(disk, { seed });
  d.press(['x']); d.press(['x']);
  d.disk = disk;
  d.strays = d.video.ram.slice(48 * 8192);              // sprite shapes and the rest, before Paint
  if (!first.length) d.w = d.load(['PAINT']).PAINT;
  else {
    // programs that take the '3' key: the card's list is kept open and clicked for Paint
    d.before = d.load(first, { keepList: true });
    const list = d.wins().find((w) => !Object.values(d.before).includes(w.n));
    d.click(list.x + 100, 2 * list.y + 8); d.settle();
    d.press(["j"], 1); d.press(["\n"]); d.settle();
    d.w = d.order()[0];
  }
  d.settle();
  const nk = d.nk;
  d.ctl = (c) => { nk[2] |= 2; d.press([c]); nk[2] &= ~2; d.settle(); };
  d.v = (name) => { const a = sym.get(name), data = d.data(d.w, (a & 0x1FFF) + 2); return data[a & 0x1FFF] | (data[(a & 0x1FFF) + 1] << 8); };
  d.b8 = (name) => d.v(name) & 255;
  d.base = () => (d.b8('CURB') ? B : A);
  d.other = () => (d.b8('CURB') ? A : B);
  d.canvas = (base = d.base()) => d.video.ram.slice(base, base + 96 * 1024);
  d.dot = (x, y, base = d.base()) => { const b = d.video.ram[base + y * ROWB + (x >> 1)]; return x & 1 ? b & 15 : b >> 4; };
  d.scroll = () => [d.v('SCX'), d.v('SCY')];
  // the canvas point's place on the screen
  d.at = (x, y) => [d.v('VX') + x - d.v('SCX'), d.v('VY') + y - d.v('SCY')];
  d.pick = (i) => d.click(4 + (i & 1) * 24 + 12, 44 + (i >> 1) * 24 + 12);
  d.width = (k) => d.pick(12 + k);
  d.ink = (i) => d.click(VX + 28 * i + 14, 358);
  d.paper = (i) => { d.down(['^']); d.click(VX + 28 * i + 14, 358); d.up(['^']); d.settle(); };
  d.pat = (i) => d.click(VX + 28 * i + 14, 374);
  d.drawn = () => { d.settle(); d.turn(); d.settle(); };
  d.path = (pts) => { d.warp(...pts[0]); d.buttonDown(); for (const p of pts.slice(1)) { d.warp(...p); d.turn(); } d.buttonUp(); d.drawn(); };
  // screen against master, the whole view
  d.same = (what) => {
    d.drawn();
    const [sx, sy] = d.scroll(), base = d.base(), v = d.video.ram, VX = d.v('VX'), VY = d.v('VY'), VW = d.v('VW'), VH = d.v('VH'); let n = 0, first = null;
    for (let y = 0; y < VH; y++) for (let x = 0; x < VW; x++) {
      const s = v[(VY + y) * ROWB + ((VX + x) >> 1)], m = v[base + (sy + y) * ROWB + ((sx + x) >> 1)];
      const a = x & 1 ? s & 15 : s >> 4, b = x & 1 ? m & 15 : m >> 4;
      if (a !== b) { n++; first ??= [x, y, a, b]; }
    }
    return ok(n === 0, `${what}: screen and master differ in ${n} dots, first ${first}`);
  };
  // video memory that is not Paint's: banks 48 up (sprites, the menu's save, FILL's maps), picture 1 but its strip
  d.p1 = d.video.ram.slice(24 * 8192, 36 * 8192);
  d.kept = (what) => {
    const now = d.video.ram.slice(24 * 8192, 36 * 8192); let n = 0;
    for (let i = 0; i < now.length; i++) if (now[i] !== d.p1[i] && !((i >> 8) >= 304 && (i >> 8) < 312)) n++;
    ok(n === 0, `${what}: picture 1 changed in ${n} bytes`);
    let m = 0; for (let i = 62 * 8192; i < 64 * 8192; i++) if (d.video.ram[i] !== d.strays[i - 48 * 8192]) m++;
    ok(m === 0, `${what}: banks 62-63 changed`);
  };
  d.count = (colour, base = d.base()) => { let n = 0; for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (d.dot(x, y, base) === colour) n++; return n; };
  return d;
}

sections.start = () => {
  const d = machine();
  must(d.order()[0], d.w, 'Paint in front');
  eq(d.count(15, A), W * H, 'buffer A white');
  eq(d.count(15, B), W * H, 'buffer B white');
  d.same('at the start'); d.paintOk('the window'); d.kept('at the start');
  d.settle(); d.paintOk('again');
};

sections.pencil = () => {
  const d = machine(2);
  d.path([d.at(100, 60), d.at(180, 100), d.at(181, 101)]);
  must(d.dot(100, 60), 0, 'the first dot'); eq([d.dot(180, 100), d.dot(181, 101)], [0, 0], 'the ends');
  d.same('a stroke'); d.paintOk('a stroke');
  const n = d.count(0);
  ok(n >= 80 && n <= 90, 'a thin line: ' + n + ' dots');
  d.path([d.at(100, 60), d.at(120, 60)]);
  eq(d.dot(110, 60), 15, 'starting on the ink draws paper');
  d.same('paper pencil');
  // a click: one dot; the undo copy is the picture before
  const before = d.canvas();
  d.click(...d.at(300, 200)); d.drawn();
  eq(d.dot(300, 200), 0, 'a click draws a dot');
  eq([...d.canvas(d.other())].join(), [...before].join(), 'Undo keeps the picture before');
  d.ctl('z'); eq([...d.canvas()].join(), [...before].join(), 'Undo'); d.same('after Undo');
  d.ctl('z'); eq(d.dot(300, 200), 0, 'Undo twice is redo'); d.same('after redo');
  // out of the view: clipped
  d.path([d.at(10, 10), [20, 20]]);
  d.same('a stroke out of the view');
  d.path([d.at(400, 250), [510, 383]]); d.same('past the right and bottom');
  eq([d.dot(460, 100), d.dot(100, 300)], [15, 15], 'nothing outside the view changed');
  d.kept('after pencil'); d.paintOk('after all');
};

sections.eraser_brush = () => {
  const d = machine(3);
  d.ink(9);
  d.pick(T.brush);
  d.path([d.at(50, 50), d.at(90, 50)]);
  must(d.dot(70, 50), 9, 'the brush draws ink'); d.same('brush'); d.paintOk('brush');
  for (let k = 1; k < 8; k++) { d.pick(T.brush); d.path([d.at(50, 70 + 20 * k), d.at(90, 80 + 20 * k)]); d.same('brush shape ' + k); }
  ok(d.count(9) > 400, 'all shapes drew');
  d.pick(T.eraser);
  d.path([d.at(40, 50), d.at(100, 50)]);
  eq([d.dot(70, 50), d.dot(70, 56), d.dot(70, 43)], [15, 15, 15], 'erased'); d.same('eraser');
  d.pick(T.spray);
  d.warp(...d.at(250, 150)); d.buttonDown(); for (let i = 0; i < 6; i++) d.turn(); d.buttonUp(); d.drawn();
  let inside = 0, outside = 0;
  for (let y = 0; y < 300; y++) for (let x = 150; x < 350; x++) if (d.dot(x, y) === 9) { if (Math.hypot(x - 250, y - 150) <= 22) inside++; else outside++; }
  ok(inside > 40, 'the spray scatters dots: ' + inside); eq(outside, 0, 'all near the pointer'); d.same('spray');
  d.kept('brushes'); d.paintOk('brushes');
};

sections.shapes = () => {
  const d = machine(4);
  d.pick(T.line); d.path([d.at(10, 10), d.at(30, 50), d.at(110, 40)]);
  must([d.dot(10, 10), d.dot(110, 40)], [0, 0], 'a line from press to release');
  eq([d.dot(30, 50)], [15], 'the preview is gone'); d.same('line');
  d.width(2); d.path([d.at(10, 100), d.at(100, 100)]);
  eq([...Array(8).keys()].filter((k) => d.dot(50, 96 + k) === 0).length, 4, 'a line 4 wide'); d.width(0);
  d.down(['^']); d.path([d.at(200, 20), d.at(260, 24)]); d.up(['^']); d.settle();
  eq([d.dot(260, 20), d.dot(260, 24)], [0, 15], 'CAPS SHIFT holds it flat');
  d.pick(T.rect); d.path([d.at(150, 60), d.at(230, 120), d.at(200, 100)]);
  eq([d.dot(150, 60), d.dot(200, 100), d.dot(175, 60), d.dot(150, 80), d.dot(175, 80), d.dot(230, 120)], [0, 0, 0, 0, 15, 15], 'an outline, preview gone');
  d.same('rectangle');
  d.press(['\x00'].slice(1));
  d.pick(T.circle); d.path([d.at(320, 90), d.at(360, 90)]);
  eq([d.dot(360, 90), d.dot(280, 90), d.dot(320, 50), d.dot(320, 90)], [0, 0, 0, 15], 'a circle'); d.same('circle');
  d.kept('shapes'); d.paintOk('shapes');
};

export async function menu(d, name, row) {
  const x = { Leap: 24, File: 74, Edit: 120, Options: 184, View: 248 }[name];
  d.click(x, 7); d.settle();
  const mx = d.peek16(0xE7E6);
  d.click(mx + 30, 28 + 16 * row); d.drawn();
}

sections.filled_mirror = () => {
  const d = machine(5);
  menu(d, 'Options', 3);                      // Filled shapes
  must(d.b8('FILLED'), 1, 'Filled shapes chosen');
  d.pick(T.rect); d.ink(10); d.path([d.at(20, 20), d.at(60, 50)]);
  eq([d.dot(20, 20), d.dot(40, 35), d.dot(60, 50), d.dot(61, 50)], [10, 10, 10, 15], 'a filled box');
  d.pat(1); d.path([d.at(80, 20), d.at(120, 50)]);
  eq([d.dot(80, 20), d.dot(81, 20), d.dot(80, 21), d.dot(81, 21)], [10, 15, 15, 10], 'a patterned box');
  d.same('patterned box');
  d.pat(0); d.pick(T.circle); d.path([d.at(200, 60), d.at(230, 60)]);
  eq([d.dot(200, 60), d.dot(230, 60), d.dot(170, 60), d.dot(200, 30), d.dot(231, 60)], [10, 10, 10, 10, 15], 'a filled circle'); d.same('disc');
  menu(d, 'Options', 1); menu(d, 'Options', 2);   // both mirrors
  eq([d.b8('MIRX'), d.b8('MIRY')], [1, 1], 'mirrors on');
  d.pick(T.pencil); d.path([d.at(100, 100), d.at(130, 130)]);
  eq([d.dot(100, 100), d.dot(411, 100), d.dot(100, 283), d.dot(411, 283), d.dot(130, 130), d.dot(381, 253)], [10, 10, 10, 10, 10, 10], 'four of each');
  d.same('mirrored pencil');
  d.pick(T.rect); d.path([d.at(80, 120), d.at(89, 129)]);
  eq([d.dot(80, 120), d.dot(431, 120), d.dot(422, 129), d.dot(80, 263), d.dot(431, 254)], [10, 10, 10, 10, 10], 'mirrored boxes'); d.same('mirrored box');
  d.kept('mirrors'); d.paintOk('mirrors');
};

sections.bucket = () => {
  const d = machine(6);
  d.pick(T.rect); d.path([d.at(50, 50), d.at(150, 150)]);
  d.ink(11); d.pick(T.bucket); d.click(...d.at(100, 100)); d.drawn();
  must([d.dot(100, 100), d.dot(51, 51), d.dot(149, 149)], [11, 11, 11], 'filled inside');
  eq([d.dot(50, 50), d.dot(40, 40), d.dot(160, 100)], [0, 15, 15], 'the outline and outside are kept');
  d.same('fill'); d.paintOk('fill'); d.kept('fill');
  d.ink(9); d.pat(1); d.click(...d.at(100, 100)); d.drawn();
  eq([d.dot(100, 100), d.dot(101, 100), d.dot(100, 101), d.dot(101, 101)], [9, 15, 15, 9], 'a patterned fill');
  eq([d.dot(50, 50), d.dot(160, 100), d.dot(150, 100)], [0, 15, 0], 'walls kept'); d.same('patterned fill');
  d.pat(0); d.ink(12); d.click(...d.at(300, 200)); d.drawn();
  eq([d.dot(0, 0), d.dot(447, 287), d.dot(460, 10), d.dot(10, 300)], [12, 12, 15, 15], 'the fill stays in the view');
  d.same('fill of the outside'); d.paintOk('fill outside'); d.kept('fill outside');
};

sections.hand_move = () => {
  const d = machine(7);
  d.pick(T.line); d.path([d.at(100, 100), d.at(200, 140)]);
  d.pick(T.hand); d.path([[200, 200], [160, 152]]);
  must(d.scroll(), [40, 48], 'the hand scrolls'); d.same('scrolled'); d.paintOk('scrolled');
  eq(d.dot(100, 100), 0, 'the canvas is where it was');
  d.pick(T.pencil); d.click(...d.at(480, 330)); d.drawn(); eq(d.dot(480, 330), 0, 'drawn at the scrolled place'); d.same('after scroll');
  // the window moved by hand: the view follows on cells
  d.drag(300, 28, 310, 34); d.drawn();
  d.paintOk('window moved');
};

sections.colour = () => {
  const d = machine(8);
  d.ink(7); d.pick(T.pick); d.click(...d.at(5, 5)); d.drawn();
  must(d.b8('INK'), 15, 'the eyedropper takes the dot\'s colour');
  d.paper(3); eq(d.b8('PAPER'), 3, 'CAPS SHIFT picks the paper');
  const was = [...d.video.colour(4)];
  d.ink(4); menu(d, 'Options', 4);
  must(d.peek(DLG) >= 3, true, 'the colour box is up');
  d.arm(); for (let i = 0; i < 6; i++) d.press(['^', '0']); for (const c of '00ff00') d.press([c]); d.press(['\n']); d.drawn();
  const [r, g, bl] = d.video.colour(4);
  ok(g > 240 && r < 16 && bl < 16, 'colour 4 is green: ' + [r, g, bl]);
  d.same('after the colour box'); d.paintOk('a new colour'); d.settle();
  eq([...d.video.colour(4)].join(), [r, g, bl].join(), 'kept after a repaint');
  menu(d, 'Options', 6); eq([...d.video.colour(4)].join(), was.join(), 'Standard colours'); d.kept('colour');
  // the pattern editor
  d.pat(3); menu(d, 'Options', 5); d.drawn(); eq(d.b8('PEDIT'), 1, 'the editor'); d.paintOk('the editor');
  const row0 = () => { const a = sym.get('PATS') & 0x1FFF; return d.data(d.w, a + 32)[a + 24]; };
  const before = row0(); d.click(VX + 16 + 8, VY + 16 + 8); d.drawn();
  eq(row0(), before ^ 0x80, 'a dot of the pattern turned'); d.paintOk('after the dot');
  d.click(VX + 40, VY + 16 + 148); d.drawn(); eq(d.b8('PEDIT'), 0, 'Done'); d.same('canvas back'); d.paintOk('closed');
};

// other windows, the menu, zoom, close: the view, the colours and the banks
sections.windows = () => {
  const d = machine(20, { 'CALC.LGP': read('build/lgp/CALC.LGP') }, ['CALC']);
  const poolFree = () => { let n = 0; for (let b = POOL; b < NBANK; b++) if (d.peek(BMAP + b) === 0) n++; return n; };
  d.ink(9); d.path([d.at(100, 100), d.at(300, 200)]);
  const picture = d.canvas();
  d.click(74, 7); d.settle(); eq(d.peek(MENU) > 0, true, 'a menu over the canvas'); d.click(2, 366); d.drawn(); d.same('menu closed'); d.paintOk('menu');
  const was = [...d.video.colour(4)].join();
  d.ink(4); menu(d, 'Options', 4); d.arm(); for (let i = 0; i < 6; i++) d.press(['^', '0']); for (const c of 'ff0000') d.press([c]); d.press(['\n']); d.drawn();
  const red = [...d.video.colour(4)].join(); ok(red !== was, 'own palette');
  // Paint made smaller (the zoom box) and moved left, then a click on what shows of the calculator: it comes to the front
  let z = d.geom(d.w); d.click(z.x + z.w - 14, 2 * z.y + 8); d.drawn(); d.paintOk('smaller'); d.same('smaller');
  z = d.geom(d.w); d.drag(z.x + 100, 2 * z.y + 8, z.x + 68, 2 * z.y + 8); d.drawn(); d.paintOk('moved left'); d.same('moved left');
  const c = d.geom(d.before.CALC); d.click(c.x + c.w - 16, 2 * c.y + 8); d.drawn();
  must(d.order()[0], d.before.CALC, 'the calculator in front');
  eq([...d.video.colour(4)].join(), was, 'another window in front: the desktop\'s colours');
  d.paintOk('covered');
  d.click(100, 2 * d.geom(d.w).y + 8); d.drawn(); must(d.order()[0], d.w, 'Paint in front again'); eq([...d.video.colour(4)].join(), red, 'its colours again');
  d.paintOk('front again'); d.same('front again');
  z = d.geom(d.w); d.click(z.x + z.w - 14, 2 * z.y + 8); d.drawn(); d.paintOk('zoomed');
  d.same('zoomed'); eq(Buffer.from(d.canvas()).equals(Buffer.from(picture)), true, 'zoom leaves the picture');
  // copy, then close: the float's and clipboard's banks
  d.pick(T.select); d.path([d.at(90, 90), d.at(200, 160)]); d.ctl('c'); d.ctl('v'); d.drawn();
  const held = poolFree();
  const g = d.geom(d.w); d.click(g.x + 20, 2 * g.y + 8); d.drawn(); d.arm(); d.press(['d']); d.drawn();
  eq(d.order().includes(d.w), false, 'closed'); ok(poolFree() > held, 'banks given back: ' + held + ' -> ' + poolFree());
  eq([...d.video.colour(4)].join(), was, 'the desktop\'s colours after closing'); d.paintOk('closed');
};

sections.break_fill = () => {
  const d = machine(21);
  d.pick(T.bucket); d.ink(9); d.warp(...d.at(200, 100));
  d.down(['^', ' ']); d.buttonDown(); d.up(['^', ' ']); d.buttonUp(); d.drawn();
  must(d.count(9) < 448 * 288, true, 'BREAK stops the fill');
  d.pick(T.pencil); d.click(...d.at(400, 250)); d.drawn(); eq(d.dot(400, 250), 9, 'still alive'); d.same('after BREAK'); d.paintOk('after BREAK');
};

sections.select = () => {
  const d = machine(9);
  d.ink(9); menu(d, 'Options', 3); d.pick(T.rect); d.path([d.at(20, 20), d.at(50, 50)]);
  d.pick(T.select); d.path([d.at(20, 20), d.at(52, 52)]);
  must([d.v('SELX'), d.v('SELY'), d.v('SELW'), d.v('SELH')], [20, 20, 34, 33], 'the marquee');
  d.drawn();
  d.path([d.at(30, 30), d.at(130, 90)]);
  eq([d.v('SELX'), d.v('SELY'), d.b8('FLOAT')], [120, 80, 1], 'moved as a float');
  eq([d.dot(30, 30), d.dot(125, 85)], [15, 15], 'lifted: the old place is paper, the new not yet written');
  d.click(...d.at(300, 250)); d.drawn();
  eq([d.b8('FLOAT'), d.dot(30, 30), d.dot(125, 85), d.dot(150, 110), d.dot(151, 111)], [0, 15, 9, 9, 15], 'dropped');
  d.same('dropped'); d.paintOk('dropped');
  // copy and paste
  d.pick(T.select); d.path([d.at(120, 80), d.at(152, 112)]); d.ctl('c');
  d.ctl('v'); eq([d.b8('FLOAT'), d.v('SELW'), d.v('SELH')], [1, 34, 33], 'pasted as a float');
  d.click(...d.at(400, 250)); d.drawn();
  eq([d.dot(17, 17), d.dot(46, 46), d.dot(51, 51)], [9, 9, 15], 'pasted at the view\'s corner'); d.same('pasted');
  // cut, clear, select all, invert
  d.pick(T.select); d.path([d.at(16, 16), d.at(60, 60)]); d.ctl('x');
  eq(d.dot(30, 30), 15, 'cut'); d.pick(T.pencil); d.same('cut');
  d.ctl('v'); d.press(['\f'.length ? '' : ''].filter(Boolean), 1); d.click(...d.at(400, 250)); d.drawn();
  d.ctl('a'); must(d.v('SELW'), 512, 'select all');
  menu(d, 'Edit', 6); d.pick(T.pencil); eq([d.dot(17, 17), d.dot(300, 300), d.dot(511, 383)], [6, 0, 0], 'invert: 15 - n');
  d.same('inverted'); d.paintOk('inverted'); d.kept('select');
};

sections.clear_keys = () => {                      // Clear: Backspace, and the PC's Delete key (CAPS SHIFT + 0, code 176)
  const d = machine(2);
  for (const [keys, what] of [[null, 'Backspace'], [['^', '0'], 'Delete']]) {
    d.ink(9); d.pick(T.pencil); d.path([d.at(100, 60), d.at(120, 60)]);
    d.ctl('a');
    if (keys) d.press(keys); else { d.nk[1] |= 4; d.turn(); d.turn(); d.nk[1] = 0; }
    d.drawn();
    must(d.dot(110, 60), 15, what + ' clears the selection');
    d.pick(T.pencil); d.drawn();
  }
  d.same('cleared');
};

sections.copy_drag = () => {
  const d = machine(9);
  d.ink(9); menu(d, 'Options', 3); d.pick(T.rect); d.path([d.at(20, 20), d.at(50, 50)]);
  saveAs(d); must(d.b8('DIRTY'), 0, 'saved');
  d.pick(T.select); d.path([d.at(20, 20), d.at(52, 52)]);
  d.down(['^']); d.path([d.at(30, 30), d.at(130, 90)]); d.up(['^']); d.settle();
  eq([d.b8('FLOAT'), d.b8('DIRTY')], [1, 1], 'a CAPS SHIFT drag copy is a change');
  d.click(...d.at(300, 250)); d.drawn();
  eq([d.dot(25, 25), d.dot(125, 85)], [9, 9], 'copied: the old place kept, the new one drawn');
  d.same('copied'); d.paintOk('copied');
};

sections.fatbits = () => {
  const d = machine(10);
  d.ink(9); d.pick(T.line); d.path([d.at(200, 140), d.at(260, 140)]);
  d.pick(T.fat); d.drawn();
  must(d.b8('FAT'), 1, 'FatBits on');
  const fx = d.v('FX0'), fy = d.v('FY0');
  const fat = (x, y) => [VX + (x - fx) * 8 + 4, VY + (y - fy) * 8 + 4];
  const screen = (x, y) => d.pixel(VX + (x - fx) * 8 + 2, VY + (y - fy) * 8 + 2);
  eq([screen(224, 140), screen(224, 141)], [9, 15], 'the dots are shown enlarged'); d.paintOk('fat view');
  d.pick(T.pencil); d.click(...fat(fx + 3, fy + 3)); d.drawn();
  eq([d.dot(fx + 3, fy + 3), screen(fx + 3, fy + 3), d.dot(fx + 4, fy + 3)], [9, 9, 15], 'one dot drawn');
  d.path([fat(fx + 5, fy + 5), fat(fx + 12, fy + 5)]);
  eq([fx + 5, fx + 8, fx + 12].map((x) => d.dot(x, fy + 5)), [9, 9, 9], 'a drag draws');
  d.pick(T.eraser); d.click(...fat(fx + 5, fy + 5)); d.drawn(); eq(d.dot(fx + 6, fy + 6), 15, 'eraser 4 x 4');
  d.paintOk('fat edits');
  d.ink(10); d.pick(T.bucket); d.click(...fat(fx + 30, fy + 20)); d.drawn();
  eq([d.dot(fx + 30, fy + 20), d.dot(fx + 3, fy + 3)], [10, 9], 'the bucket fills'); d.paintOk('fat fill');
  d.pick(T.fat); d.drawn(); eq(d.b8('FAT'), 0, 'off'); d.same('back to 1:1'); d.paintOk('1:1'); d.kept('fat');
};

// ---- files
export function unpack(file) {
  const dec = new TextDecoder();
  if (dec.decode(file.slice(0, 4)) !== 'PNT1') throw new Error('magic');
  const out = { w: file[4] | (file[5] << 8), h: file[6] | (file[7] << 8), pal: [...file.slice(9, 57)], pats: [...file.slice(57, 185)], rows: [] };
  let i = 185;
  for (let y = 0; y < out.h; y++) {
    const t = file[i++];
    if (t === 1) out.rows.push(out.rows[y - 1].slice());
    else if (t === 2) out.rows.push(out.rows[y - 8].slice());
    else {
      const r = [];
      while (r.length < 256) { const n = file[i++]; if (n === 128) throw new Error('128'); if (n < 128) { for (let k = 0; k <= n; k++) r.push(file[i++]); } else { const b = file[i++]; for (let k = 0; k < 257 - n; k++) r.push(b); } }
      if (r.length !== 256) throw new Error('row');
      out.rows.push(r);
    }
  }
  if (i !== file.length) throw new Error('length ' + i + ' of ' + file.length);
  return out;
}
const rows = (d) => d.canvas();
const flat = (u) => Uint8Array.from(u.rows.flat());
function picture(d) {
  d.pick(T.line); d.path([d.at(3, 3), d.at(400, 200)]); d.ink(9); d.pat(2); menu(d, 'Options', 3); d.pick(T.rect); d.path([d.at(40, 100), d.at(200, 250)]); d.ink(12); d.pat(0); d.pick(T.circle); d.path([d.at(300, 90), d.at(350, 90)]);
}
function noise(d, seed) {
  let s = seed; const base = d.base();
  for (let i = 0; i < 96 * 1024; i++) { s = (s * 1103515245 + 12345) >>> 0; d.video.ram[base + i] = s >>> 24; }
  d.poke; 
}
const openFile = (d, letter, frames) => { d.ctl('o'); d.arm(); d.press([letter]); d.press(['\n']); d.settle(); d.run(frames); d.settle(); d.drawn(); };
const saveAs = (d) => { d.ctl('s'); d.arm(); d.press(['\n']); d.settle(); d.run(200); d.settle(); d.drawn(); };
sections.files = () => {
  const d = machine(11);
  picture(d);
  const before = rows(d);
  const t = d.m.bus.ticks;
  saveAs(d);
  const f = d.disk.get('PICTURE.PNT');
  ok(!!f, 'saved');
  if (!f) return;
  const u = unpack(f);
  must([u.w, u.h], [512, 384], 'the header');
  eq(Buffer.from(flat(u)).equals(Buffer.from(before)), true, 'the file holds the picture');
  console.log('  drawing file ' + f.length + ' bytes');
  eq(d.b8('DIRTY'), 0, 'clean after saving');
  d.ctl('n'); d.drawn(); eq(d.count(15), W * H, 'New: white');
  openFile(d, 'p', 100);
  eq(Buffer.from(rows(d)).equals(Buffer.from(before)), true, 'loaded as saved'); d.same('loaded');
  d.ctl('z'); eq(Buffer.from(rows(d)).equals(Buffer.from(before)), true, 'no Undo after Open: the file stays on the screen');
  d.paintOk('after files'); d.kept('files');
};
sections.files_noise = () => {
  const d = machine(12);
  noise(d, 99); const before = rows(d);
  d.pick(T.hand); d.pick(T.pencil);
  d.ctl('s'); d.arm(); d.press(['\n']); d.settle(); d.run(600); d.settle();
  const f = d.disk.get('PICTURE.PNT');
  ok(f && f.length > 90000, 'noise is the worst case: ' + f?.length);
  if (!f) return;
  must(Buffer.from(flat(unpack(f))).equals(Buffer.from(before)), true, 'noise round trip in the file');
  d.press(['\f'.length ? '' : ''].filter(Boolean), 1);
  openFile(d, 'p', 600);
  eq(Buffer.from(rows(d)).equals(Buffer.from(before)), true, 'noise loaded as saved'); d.same('noise');
};
sections.files_bad = () => {
  const good = (() => { const d = machine(13); saveAs(d); return Buffer.from(d.disk.get('PICTURE.PNT')); })();
  const cut = good.subarray(0, good.length - 40), magic = Buffer.from(good); magic[0] = 65;
  for (const [name, bytes, keeps] of [['CUT', cut, false], ['BADM', magic, true]]) {
    const d = machine(14, { [name + '.PNT']: bytes });
    d.pick(T.pencil); d.click(...d.at(5, 5)); d.drawn();
    const before = rows(d);
    d.ctl('o'); d.arm(); d.press(['d']); d.settle();     // unsaved changes are asked about: Don't save
    d.drawn(); d.arm(); d.press([name[0].toLowerCase()]); d.press(['\n']); d.run(100); d.settle(); d.drawn();
    must(d.peek(DLG) >= 3, true, name + ': an alert');
    d.arm(); d.press(['\n']); d.drawn();
    if (keeps) eq(Buffer.from(rows(d)).equals(Buffer.from(before)), true, 'a wrong file leaves the picture');
    else { d.ctl('z'); eq(Buffer.from(rows(d)).equals(Buffer.from(before)), true, 'a cut file: Undo gives the old picture back'); }
    d.same(name); d.paintOk(name);
  }
};
sections.ask_close = () => {
  const d = machine(15);
  d.click(...d.at(5, 5)); d.drawn(); d.press(['x']); d.drawn();   // ('x' is a key: Paint takes every plain key)
  d.ctl('n'); d.drawn(); must(d.peek(DLG) >= 3, true, 'New with changes asks');
  d.arm(); d.press(['c']); d.drawn(); eq(d.dot(5, 5), 0, 'Cancel keeps it');
  d.click(20, 28); d.drawn();                    // the close box
  eq(d.peek(DLG) >= 3, true, 'closing asks'); d.arm(); d.press(['d']); d.drawn();
  eq(d.order().includes(d.w), false, 'Don\'t save closes it');
};
sections.print = () => {
  const d = machine(16);
  picture(d);
  const want = rows(d);
  d.ctl('p'); d.arm(); d.press(['\n']); d.settle(); d.run(600); d.settle();
  const f = d.disk.get('PICTURE.PS');
  ok(!!f, 'printed'); if (!f) return;
  const path = root + 'build/fixtures/paint.ps';
  writeFileSync(path, f);
  const pal = unpackPal(d);
  execFileSync('gs', ['-q', '-dBATCH', '-dNOPAUSE', '-dSAFER', '-sDEVICE=ppmraw', '-r72', '-g612x792', '-o', path + '.ppm', path]);
  const ppm = readFileSync(path + '.ppm'), data = ppm.subarray(ppm.length - 612 * 792 * 3);
  let bad = 0;
  // the page: 72,72 from the top, 468 x 351: a dot's centre
  for (let y = 2; y < H; y += 7) for (let x = 2; x < W; x += 5) {
    const px = Math.floor(72 + (x + 0.5) * 468 / W), py = Math.floor(72 + (y + 0.5) * 351 / H);
    const b = want[y * 256 + (x >> 1)], c = x & 1 ? b & 15 : b >> 4;
    const near = (i) => Math.abs(data[(py * 612 + px) * 3 + i] - pal[c * 3 + i]) < 8;
    // a thin line can fall between page pixels: compare only where the neighbours agree
    const solid = [-1, 1].every((k) => { const q = want[y * 256 + ((x + k) >> 1)], r = want[(y + k) * 256 + (x >> 1)]; return ((x + k) & 1 ? q & 15 : q >> 4) === c && (x & 1 ? r & 15 : r >> 4) === c; });
    if (solid && !(near(0) && near(1) && near(2))) bad++;
  }
  must(bad, 0, 'Ghostscript draws the picture');
  console.log('  PostScript ' + f.length + ' bytes');
};
function unpackPal(d) { const a = sym.get('PAL'), data = d.data(d.w, (a & 0x1FFF) + 48); return data.slice(a & 0x1FFF, (a & 0x1FFF) + 48); }

// ---- review fixes
const s16 = (v) => (v << 16) >> 16;
// picture 1 (but Paint's pattern strip) and the sprite shapes, as before Paint drew
const outside = (d, what) => { d.kept(what); const now = d.video.ram.slice(48 * 8192, 50 * 8192); let n = 0; for (let i = 0; i < now.length; i++) if (now[i] !== d.strays[i]) n++; eq(n, 0, what + ': sprite bank bytes changed'); };
sections.float_clip = () => {
  // a float hanging over the right and bottom, dropped by Cut: what is selected afterwards is on the canvas
  const d = machine(41);
  d.path([d.at(10, 10), d.at(100, 100)]);
  d.ctl('a'); d.ctl('c'); d.ctl('v'); d.ctl('x'); d.drawn();
  must([s16(d.v('SELX')), s16(d.v('SELY')), d.v('SELW'), d.v('SELH')], [16, 16, 496, 368], 'the selection is clipped');
  outside(d, 'cut of a float past the edge');
  d.pick(T.pencil); d.same('cut'); d.paintOk('cut');
  // Invert of one dragged past the bottom
  const e = machine(42);
  e.pick(T.hand); e.path([[200, 300], [200, 100]]);
  e.pick(T.select); e.path([e.at(100, 300), e.at(200, 370)]); e.path([e.at(150, 330), e.at(150, 370)]);
  menu(e, 'Edit', 6); e.drawn();
  ok(s16(e.v('SELY')) + e.v('SELH') <= H, 'invert: the selection is on the canvas');
  outside(e, 'invert of a float past the bottom');
  // wholly off the canvas: nothing left selected, and Invert does not take everything instead
  const g = machine(43);
  g.pick(T.select); g.path([g.at(100, 10), g.at(140, 30)]); g.path([g.at(120, 20), [120, 0]]);
  eq([g.b8('FLOAT'), s16(g.v('SELY')) + g.v('SELH') <= 0], [1, true], 'the float is off the canvas');
  g.paintOk('the marquee of a float above the view stays in the view');
  menu(g, 'Edit', 6); g.drawn();
  eq([g.b8('SEL'), g.count(15)], [0, W * H], 'gone, nothing inverted');
  g.pick(T.pencil); g.same('after it');
  outside(g, 'a float above the canvas dropped');
};
const asks = (d, what) => {
  eq(d.b8('DIRTY'), 1, what + ': marked');
  ok(d.title(d.w).endsWith(' *'), what + ': the title says so, ' + d.title(d.w));
  d.click(20, 28); d.drawn();
  ok(d.peek(DLG) >= 3, what + ': closing asks'); ok(d.order().includes(d.w), what + ': still open');
};
sections.marks = () => {
  const d = machine(44); d.pick(T.fat); d.drawn(); d.click(300, 200); d.drawn();
  must(d.b8('DIRTY'), 1, 'FatBits'); asks(d, 'a FatBits dot');
  const e = machine(45); e.path([e.at(10, 10), e.at(100, 100)]); e.ctl('a'); e.ctl('c'); saveAs(e);
  eq(e.b8('DIRTY'), 0, 'saved'); e.ctl('v'); e.drawn(); asks(e, 'a paste');
  const g = machine(46); g.pat(3); menu(g, 'Options', 5); g.drawn(); g.click(VX + 24, VY + 24); g.drawn(); asks(g, 'a pattern dot');
};
sections.reclick = () => {
  const d = machine(47);
  d.pick(T.rect); d.warp(...d.at(50, 50)); d.buttonDown(); d.warp(...d.at(90, 90)); d.turn();
  d.whileBusy(() => { d.nk[1] = 0; d.run(3); d.warp(...d.at(200, 200)); d.nk[1] |= 0x80; d.run(3); });
  d.warp(...d.at(240, 240)); d.turn(); d.buttonUp(); d.drawn();
  must(d.dot(50, 50), 0, 'the first rectangle is in the picture'); eq(d.dot(240, 240), 0, 'the second too'); d.same('reclick');
};
sections.print_replace = () => {
  const d = machine(48, { 'PICTURE.PS': Buffer.from('a letter from Write') });
  const head = () => Buffer.from(d.disk.get('PICTURE.PS')).toString('latin1').slice(0, 8);
  const print = () => { d.ctl('p'); d.arm(); d.press(['\n']); d.drawn(); d.run(100); d.settle(); };
  print();
  must(d.peek(DLG) >= 3, true, 'asked'); eq(head(), 'a letter', 'not yet replaced');
  d.arm(); d.dlgClick(0); d.drawn(); d.run(300); d.settle();
  eq([head(), d.peek(DLG) >= 3], ['a letter', false], 'Cancel keeps the file');
  print(); d.dlgClick(1); d.drawn(); d.run(600); d.settle();
  eq(head(), '%!PS-Ado', 'Replace writes it');
};
sections.fat_odd = () => {
  const d = machine(31); d.path([d.at(10, 10), d.at(400, 250)]);
  const g = d.geom(d.w); d.drag(g.x + g.w - 6, 2 * (g.y + g.h) - 6, g.x + 300, 2 * g.y + 300); d.drawn();
  d.press(['f']); d.drawn();
  const n = d.v('VW') >> 3, fx = d.v('FX0'), fy = d.v('FY0');
  must(n & 1, 1, 'an odd number of columns: ' + n);
  // noise in the canvas, painted again: every column must show it
  const base = d.base(); for (let i = 0; i < 96 * 1024; i++) d.video.ram[base + i] = (i * 7 + (i >> 8) * 13) & 255;
  d.press(['f']); d.press(['f']); d.drawn();
  let bad = 0;
  for (let y = 0; y < d.v('VH') >> 3; y++) for (let x = 0; x < n; x++) if (d.pixel(d.v('VX') + x * 8 + 3, d.v('VY') + y * 8 + 3) !== d.dot(d.v('FX0') + x, d.v('FY0') + y)) bad++;
  eq(bad, 0, 'the FatBits view shows the canvas, the last column too');
};
sections.bad_file_colours = () => {
  const good = (() => { const d = machine(13); saveAs(d); return Buffer.from(d.disk.get('PICTURE.PNT')); })();
  const cut = Buffer.from(good.subarray(0, good.length - 40)); cut.set([1, 2, 3], 9 + 12); cut[57] ^= 0xFF;
  const d = machine(14, { 'CUT.PNT': cut });
  const kept = () => { const a = sym.get('PATS') & 0x1FFF; return [[...unpackPal(d)].join(), [...d.data(d.w, a + 128).slice(a, a + 128)].join()]; };
  const before = kept();
  openFile(d, 'c', 100); d.arm(); d.press(['\n']); d.drawn(); d.ctl('z');
  must(kept(), before, 'the colours and patterns after a cut file');
};
sections.fill_own = () => {
  for (const fat of [false, true]) {
    const d = machine(49 + fat); d.pick(T.line); d.path([d.at(200, 140), d.at(260, 140)]);
    if (fat) { d.pick(T.fat); d.drawn(); }
    d.ink(15); d.pick(T.bucket); d.click(300, 250); d.drawn(); d.ctl('z');
    if (fat) eq(d.dot(230, 140), 15, 'FatBits: Undo still takes back the line');
    else must(d.dot(230, 140), 15, 'Undo still takes back the line');
  }
};
sections.marquee_gone = () => {
  // a selection in the corner, clear of the boxes: Save to the name it has (no box at all), and Print
  for (const [what, go] of [['save', (d) => { d.ctl('s'); d.run(200); d.settle(); d.drawn(); }], ['print', (d) => { d.ctl('p'); d.arm(); d.press(['\n']); d.settle(); d.run(600); d.settle(); d.drawn(); }]]) {
    const d = machine(51); saveAs(d); d.pick(T.select); d.path([d.at(0, 0), d.at(30, 20)]);
    if (what === 'save') must(d.b8('SEL'), 1, 'a selection');
    go(d); eq(d.b8('SEL'), 0, what + ': no selection'); d.same(what + ': the marquee is gone');
  }
};
// kernel: a closed program's float is forgotten
sections.float_unload = () => {
  const d = machine(52);
  d.path([d.at(10, 10), d.at(100, 100)]);
  const progs = () => d.bytes(PROGS, BMAP - PROGS).join();
  const was = progs();
  d.ctl('a'); d.ctl('c'); d.ctl('v'); d.drawn();
  const owned = (who) => d.bytes(BMAP + POOL, NBANK - POOL).filter((b) => b === who).length;
  eq([owned(255), owned(d.w + 1) >= 13 + 3], [13, true], 'the clipboard\'s and the float\'s banks are marked in the bank map');
  eq(progs(), was, 'and nothing else: the program records are as they were');
  const held = () => d.memory.ram[6 * 8192 + (ksym.get('pict.PICN') & 0x1FFF) + 1];
  ok(held() > 0, 'a float is held');
  d.click(20, 28); d.drawn(); d.arm(); d.press(['d']); d.drawn();
  eq(d.order().includes(d.w), false, 'closed');
  must(held(), 0, 'its slot is emptied');
};
// kernel: BREAK on another program leaves Paint its colours
sections.break_palette = () => {
  const d = machine(53, { 'HANGK.LGP': assemble('HANGK', 'tests/fixtures/hangkey.asm') }, ['HANGK']);
  d.ink(4); menu(d, 'Options', 4); d.arm(); for (let i = 0; i < 6; i++) d.press(['^', '0']); for (const c of 'ff0000') d.press([c]); d.press(['\n']); d.drawn();
  const red = [...d.video.colour(4)].join();
  let z = d.geom(d.w); d.click(z.x + z.w - 14, 2 * z.y + 8); d.drawn();
  z = d.geom(d.w); d.drag(z.x + z.w - 6, 2 * (z.y + z.h) - 6, z.x + 200, 2 * z.y + 260); d.drawn();
  const list = d.wins().find((w) => w.n !== d.w && w.n !== d.before.HANGK);
  if (list) { d.click(list.x + list.w - 30, 2 * list.y + 8); d.drawn(); d.click(list.x + 20, 2 * list.y + 8); d.drawn(); }
  const h = d.geom(d.before.HANGK); d.click(h.x + h.w - 16, 2 * h.y + 8); d.drawn();
  eq(d.order()[0], d.before.HANGK, 'the other program in front');
  d.down(['^', 'h']); d.run(8); d.up(['^', 'h']); d.run(60);
  d.down(['^', ' ']); d.run(110); d.up(['^', ' ']); d.run(20); d.settle(); d.drawn();
  eq(d.order(), [d.w], 'the stuck one is gone');
  must([...d.video.colour(4)].join(), red, 'Paint keeps its colours');
};

const sel = (d) => [s16(d.v('SELX')), s16(d.v('SELY')), d.v('SELW'), d.v('SELH')];
const selected = () => { const d = machine(61); d.pick(T.select); d.path([d.at(100, 100), d.at(140, 140)]); return d; };
sections.above_new = () => {
  const d = selected(); d.path([d.at(120, 50), d.at(160, 70)]);
  must([...sel(d), d.b8('FLOAT')], [120, 50, 42, 21, 0], 'a drag from above a selection starts a new one');
  const e = selected(); e.click(...e.at(120, 50)); e.drawn();
  eq([e.b8('FLOAT'), e.b8('SEL')], [0, 0], 'one click above it does not lift it');
};
sections.float_left = () => {
  const d = selected(); d.path([d.at(120, 120), d.at(0, 120)]);
  const [x, y] = sel(d); ok(x < 0 && d.b8('FLOAT') === 1, 'a float off the left: ' + x);
  d.path([d.at(5, y + 10), d.at(65, y + 10)]);
  must([...sel(d).slice(0, 2), d.b8('FLOAT')], [x + 60, y, 1], 'a press on it grabs it');
};
sections.float_above = () => {
  const d = selected(); d.path([d.at(120, 120), d.at(120, 0)]);
  ok(sel(d)[1] < 0 && d.b8('FLOAT') === 1, 'a float off the top: ' + sel(d));
  d.click(...d.at(120, 200)); d.drawn();
  must([d.b8('FLOAT'), d.b8('SEL')], [0, 0], 'a press far below it does not grab it');
};
sections.not_a_picture = () => {
  const good = (() => { const d = machine(13); saveAs(d); return Buffer.from(d.disk.get('PICTURE.PNT')); })();
  const magic = Buffer.from(good); magic[0] = 65;
  const d = machine(62, { 'BADM.PNT': magic });
  saveAs(d);
  const title = d.title(d.w);
  ok(title.includes('PICTURE'), 'named: ' + title); eq(d.b8('DIRTY'), 0, 'clean');
  openFile(d, 'b', 100); ok(d.peek(DLG) >= 3, 'an alert'); d.arm(); d.press(['\n']); d.drawn();
  must([d.title(d.w), d.b8('DIRTY')], [title, 0], 'the old name, and not marked changed');
  d.path([d.at(10, 10), d.at(40, 40)]); d.ctl('s'); d.run(200); d.settle(); d.drawn();
  eq([d.peek(DLG) >= 3, d.b8('DIRTY')], [false, 0], 'Save writes under that name without asking');
  eq(Buffer.from(flat(unpack(d.disk.get('PICTURE.PNT')))).equals(Buffer.from(rows(d))), true, 'the file has the new line');
};
// kernel: K_BLIT wholly clipped away is no failure; K_PALETTE 0 from another program leaves the owner's
sections.blit_clipped = () => {
  const d = machine(63, { 'BLITK.LGP': assemble('BLITK', 'tests/fixtures/blitclip.asm') }, ['BLITK']);
  d.ink(4); menu(d, 'Options', 4); d.arm(); for (let i = 0; i < 6; i++) d.press(['^', '0']); for (const c of 'ff0000') d.press([c]); d.press(['\n']); d.drawn();
  const red = [...d.video.colour(4)].join();
  let z = d.geom(d.w); d.click(z.x + z.w - 14, 2 * z.y + 8); d.drawn();
  z = d.geom(d.w); d.drag(z.x + z.w - 6, 2 * (z.y + z.h) - 6, z.x + 200, 2 * z.y + 260); d.drawn();
  const list = d.wins().find((w) => w.n !== d.w && w.n !== d.before.BLITK);
  if (list) { d.click(list.x + list.w - 30, 2 * list.y + 8); d.drawn(); d.click(list.x + 20, 2 * list.y + 8); d.drawn(); }
  const h = d.geom(d.before.BLITK); d.click(h.x + h.w - 16, 2 * h.y + 8); d.drawn();
  eq(d.order()[0], d.before.BLITK, 'the other program in front');
  d.press(['b']); d.settle();
  must([...d.data(d.before.BLITK, 6)], [0, 0, 0, 0, 0, 0], 'view, inside, right, below, left, above: no carry');
  d.press(['n']); d.drawn();
  d.click(100, 2 * d.geom(d.w).y + 8); d.drawn(); eq(d.order()[0], d.w, 'Paint in front');
  eq([...d.video.colour(4)].join(), red, 'Paint keeps its colours');
};

runSections();
