// The dialog boxes and the file box (API 11, docs/API11.md), through tests/fixtures/dialog.asm.
//   node tools/build-desk.mjs && node tests/dialog.mjs
import { writeFileSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';
import { boot, diskOf, assemble, ok, eq, sections, runSections, PLANT, PROGS, BANK, DLG, DBX, DBY, DBTY, DIY, DTX, DXS, DWS, DFY, PICTURE, current, read, DREC, sym, Stop } from './harness.mjs';

const ASK = assemble('ASK', 'tests/fixtures/dialog.asm');
const LATE = assemble('LATE', 'tests/fixtures/late.asm', ['-DTK=300']);
const HANG = assemble('HANGT', 'tests/fixtures/hangtick.asm'), NAG = assemble('NAG', 'tests/fixtures/tickdlg.asm');
const planted = new Set();
const plant = () => PLANT && !planted.has(current()) && !!planted.add(current());
const must = (got, want, what) => eq(got, plant() ? [want, 'planted'] : want, what);

function machine({ files = {} } = {}) {
  const disk = diskOf({ ASK });
  for (const [n, b] of Object.entries(files)) disk.put(n, b);
  const d = boot(disk);
  d.press(['x']); d.press(['x']);
  const w = d.load(['ASK']).ASK;
  d.m.added.mouse.plug(); d.run(3); d.settle();
  const at = (a) => d.peek(PROGS + 16 * w + 2) * BANK + (a & 0x1FFF);
  d.b = (a) => d.memory.ram[at(a)];
  d.str = (a) => { let s = ''; for (let i = 0; d.b(a + i); i++) s += String.fromCharCode(d.b(a + i)); return s; };
  d.ans = () => [d.b(0xC000), d.b(0xC001)];
  d.state_ = () => d.peek(DLG);
  d.w = w;
  return d;
}
// the picture as a PNG, to look at
function shot(d, name) {
  const dir = process.env.SHOTS;
  if (!dir) return;
  const f = d.m.video.frame(), px = new Uint8Array(f.rgba.buffer, f.rgba.byteOffset, f.width * f.height * 4), n = f.height === 240 ? 2 : 1, h = f.height * n;
  const raw = Buffer.alloc(h * (f.width * 3 + 1));
  for (let y = 0; y < h; y++) for (let x = 0; x < f.width; x++) raw.set(px.subarray(((y / n | 0) * f.width + x) * 4, ((y / n | 0) * f.width + x) * 4 + 3), y * (f.width * 3 + 1) + 1 + x * 3);
  const chunk = (t, b) => { const body = Buffer.concat([Buffer.from(t), b]), a = Buffer.alloc(4), s = Buffer.alloc(4); a.writeUInt32BE(b.length); s.writeUInt32BE(crc32(body)); return Buffer.concat([a, body, s]); };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(f.width, 0); ihdr.writeUInt32BE(h, 4); ihdr.set([8, 2, 0, 0, 0], 8);
  writeFileSync(`${dir}/${name}.png`, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}

sections.question = () => {
  const d = machine();
  const before = d.picture();
  d.press(['a']); must(d.state_(), 3, 'up'); d.run(3); shot(d, 'question'); d.paintOk('the question');
  const g = d.dlg();
  eq([g.x, g.w], [96, 320], 'centred, as wide as asked'); eq(g.y, 8 + ((184 - g.h) >> 1), 'centred downwards');
  // nothing under or outside changes but the box and its shadow
  const now = d.picture(); let stray = 0;
  for (let i = 0; i < PICTURE; i++) { const x = 2 * (i % 256), l = i >> 8; if (now[i] !== before[i] && !(x >= g.x && x < g.x + g.w + 8 && l >= 2 * g.y && l < 2 * (g.y + g.h + 4))) stray++; }
  eq(stray, 0, 'nothing outside the box changed');
  d.press(['\n']); must(d.ans(), [2, 1], 'Enter: the default'); must(d.state_(), 0, 'gone');
  ok(d.picture().every((v, i) => v === before[i]), 'the picture is as before'); d.paintOk('after');
  d.press(['a']); d.press(['^', ' ']); must(d.ans(), [1, 2], 'Esc: Cancel');
  d.press(['a']); d.press(['d']); must([d.state_(), d.ans()[1]], [3, 2], 'a letter typed as the box appears answers nothing');
  d.arm(); d.press(['d']); must(d.ans(), [0, 3], 'a first letter');
  d.press(['a']); d.arm(); d.press(['z']); d.press(['x']); d.press(['3']); must([d.state_(), d.ans()[1]], [3, 3], 'other keys do nothing: modal');
  d.press(['^', 'o']); must(d.state_(), 3, 'no list opens under it'); d.paintOk('still only the box');
  d.press(['c']); must(d.ans(), [1, 4], 'c: Cancel');
};

sections.clicks = () => {
  const d = machine();
  const at = (i) => { const g = d.dlg(); return [g.x + d.peek16(DXS + 2 * i) + (d.peek16(DWS + 2 * i) >> 1), 2 * (g.y + d.peek(DBTY) + 5)]; };
  d.press(['a']);
  const [x, y] = at(2);
  d.click(x, y); must([d.state_(), d.ans()[1]], [3, 0], 'a click at once: the second of a double click does not answer');
  d.run(20); d.click(x, y); must([d.state_(), d.ans()[1]], [3, 0], 'and the wait starts again');
  d.run(40); d.settle();
  d.warp(x, y); d.buttonDown(); d.run(3); shot(d, 'pressed'); must(d.ans()[1], 0, 'nothing until let go'); d.paintOk('held: lit');
  d.warp(x, y - 80); d.turn(); d.turn(); d.paintOk('held, off it: not lit'); d.buttonUp(); must([d.state_(), d.ans()[1]], [3, 0], 'let go elsewhere: nothing');
  d.warp(x, y); d.buttonDown(); d.buttonUp(); must(d.ans(), [2, 1], 'let go on it'); must(d.state_(), 0, 'gone'); d.paintOk('after');
  for (const i of [0, 1]) { d.press(['a']); d.dlgClick(i); must(d.ans(), [i, 2 + i], 'button ' + i); }
  // a button held while the box opens never counts
  d.press(['a']); d.warp(...at(2)); d.buttonDown(); d.run(60); d.settle(); d.buttonUp(); must([d.state_(), d.ans()[1]], [3, 3], 'held from the start');
  d.dlgClick(2); must(d.ans(), [2, 4], 'then it does');
  // the menu bar is dead under a box, and so is the window
  d.press(['a']); d.arm(); d.click(20, 7); must([d.state_(), d.peek(0xE7E0)], [3, 0], 'no menu');
  d.press(['^', ' ']);
};

sections.items = () => {
  const d = machine();
  const values = () => { const base = 0xC100, out = []; let a = base; /* the paper block */ a += 2 + 1 + 4 + 3 + 6 + 1 + 1; a += 2 + 1 + 2 + 3 + 4 + 1; for (let i = 0; i < 4; i++) out.push(d.b(a + 4 * i + 1)); return out; };
  d.press(['b']); must(d.state_(), 3, 'up'); d.run(3); shot(d, 'paper'); d.paintOk('the paper box');
  must(values(), [1, 0, 0, 1], 'as given');
  const row = (i) => { const g = d.dlg(); d.arm(); d.click(g.x + d.peek(DTX) + 30, 2 * (g.y + d.peek(DIY) + 10 * i + 4)); };
  row(1); must(values(), [0, 1, 0, 1], 'a radio button takes the mark'); d.paintOk('A4');
  row(1); must(values(), [0, 1, 0, 1], 'clicked again: the same');
  row(2); row(3); must(values(), [0, 1, 1, 0], 'check boxes turn over'); d.paintOk('boxes');
  row(2); must(values(), [0, 1, 0, 0], 'and back');
  d.arm(); d.press(['l']); must(values(), [1, 0, 0, 0], 'a first letter marks'); d.press(['f']); must(values(), [1, 0, 1, 0], 'and turns over'); d.paintOk('by keys');
  d.press(['\n']); must(d.ans(), [1, 1], 'Print is the default');
  must(values(), [1, 0, 1, 0], 'the values stay in the block');
};

sections.field = () => {
  const d = machine();
  d.press(['c']); must(d.state_(), 3, 'up'); d.paintOk('empty field');
  for (const k of [['^', 'a'], ['b'], ['$', 'm'], ['c'], [' '], ['1']]) d.press(k);
  must(d.str(0xC300), 'Ab.c 1', 'typed'); d.run(3); shot(d, 'field'); d.paintOk('typed');
  d.press(['^', '0']); must(d.str(0xC300), 'Ab.c ', 'deleted'); d.paintOk('deleted');
  for (let i = 0; i < 12; i++) d.press(['q']);
  must(d.str(0xC300), 'Ab.c qqqqqqq', 'no more than 12'); d.paintOk('full');
  for (let i = 0; i < 14; i++) d.press(['^', '0']);
  must(d.str(0xC300), '', 'emptied');
  d.press(['x']); d.press(['c']); must(d.str(0xC300), 'xc', 'letters go to the field, not the buttons');
  d.press(['\n']); must(d.ans(), [1, 1], 'Enter');
};

sections.twice = () => {
  const d = machine();
  d.press(['d']); must([d.state_(), d.b(0xC002)], [3, 255], 'the second call is refused'); d.paintOk('the first one');
  d.press(['^', ' ']); must(d.ans(), [1, 1], 'one answer'); must(d.state_(), 0, 'and no second box');
};

sections.slide = () => {
  const d = machine({ files: { 'NOTE.TXT': Buffer.from('x') } });
  const on = () => d.b(0xDF00);
  const x = (i) => d.dlg().x + d.peek16(DXS + 2 * i) + (d.peek16(DWS + 2 * i) >> 1), y = () => 2 * (d.peek(DBY) + d.peek(DBTY) + 5);   // 0 Cancel, 1 Replace
  d.press(['s']); d.press(['\n']); must([d.state_(), on()], [4, 2], 'asked'); d.arm();
  const count = d.ans()[1];
  d.warp(x(1), y()); d.buttonDown(); d.warp(x(1), 383); d.turn(); d.turn(); d.buttonUp();
  must([d.state_(), on(), d.ans()[1]], [4, 2, count], 'pressed Replace, let go below the box');
  d.warp(x(0), y()); d.buttonDown(); d.warp(x(1), y()); d.turn(); d.buttonUp();
  must([d.state_(), on(), d.ans()[1]], [4, 2, count], 'pressed Cancel, let go on Replace');
  d.warp(x(1), y()); d.buttonDown(); d.warp(x(1), 40); d.turn(); d.buttonUp();
  must([d.state_(), on(), d.ans()[1]], [4, 2, count], 'pressed Replace, let go on the list');
  d.press(['^', ' ']); d.arm();                                     // back to the list: Cancel held as the question comes
  d.warp(x(1), y()); d.buttonDown(); d.press(['\n']); d.buttonUp();
  must([d.state_(), on(), d.ans()[1]], [4, 2, count], 'held from before the question: nothing');
};

sections.refused = () => {
  const d = machine({ files: { 'NOTE.TXT': Buffer.from('x') } });
  d.press(['e']); must(d.state_(), 4, 'up');
  d.press(['\n']); must([d.state_(), d.b(0xDF00)], [4, 2], 'still Save As: the refused Open changed nothing');
};

sections.stuck = () => {
  const d = boot(diskOf({ NOTEPAD: read('build/lgp/NOTEPAD.LGP'), HT: HANG }));
  d.press(['x']); d.press(['x']);
  const o = d.load(['HT', 'NOTEPAD'], { keepList: true }), w = o.NOTEPAD;
  for (const c of 'abc') d.press([c]);
  const g = d.geom(w);
  d.warp(g.x + 20, 2 * (g.y + 5)); d.nk[1] |= 0x80; d.run(3); d.nk[1] = 0; d.run(4);    // its close box: it asks, HT hangs
  must(d.peek(DLG), 1, 'asked, not yet up');
  d.down(['^', ' ']); d.run(90); d.up(['^', ' ']); d.run(5); d.settle();
  must([d.order().includes(o.HT), d.order().includes(w), d.peek(DLG)], [false, true, 3], "BREAK on the other's tick: the box asked for still comes");
};

// a long hold that stopped a stuck program does not go on to stop the next one, whose box then comes up
sections.spent = () => {
  const d = boot(diskOf({ NOTEPAD: read('build/lgp/NOTEPAD.LGP'), HT: HANG }));
  d.press(['x']); d.press(['x']);
  const o = d.load(['HT', 'NOTEPAD'], { keepList: true }), w = o.NOTEPAD;
  for (const c of 'abc') d.press([c]);
  const g = d.geom(w);
  d.warp(g.x + 20, 2 * (g.y + 5)); d.nk[1] |= 0x80; d.run(3); d.nk[1] = 0; d.run(4);
  d.down(['^', ' ']); d.run(420);
  must([d.order().includes(o.HT), d.order().includes(w)], [false, true], 'held 7 s: only the stuck one is stopped');
  d.up(['^', ' ']); d.run(5); d.settle();
  must([d.order().includes(w), d.peek(DLG)], [true, 3], 'and its box is up');
  d.down(['^', ' ']); d.run(240); d.up(['^', ' ']); d.run(10); d.settle();
  must(d.order().includes(w), true, 'a new hold answers the box (Esc) and stops nothing: it was not asked again');
};

// time held with no box does not count
sections.late = () => {
  const d = boot(diskOf({ LT: LATE }));
  d.press(['x']); d.press(['x']);
  const w = d.load(['LT'], { keepList: true }).LT;
  d.down(['^', ' ']);
  for (let n = 0; n < 900 && !d.peek(DLG); n++) d.run(1);
  must(!!d.peek(DLG), true, 'asked');
  d.run(120);
  must(d.order().includes(w), true, 'two seconds after the box: still there');
  d.run(120);
  must(d.order().includes(w), false, 'three seconds with the box: stopped');
  d.up(['^', ' ']); d.run(10); d.settle();
};

// K_FILEBOX finds out whether it may without writing DLG: BREAK's interrupt can come between any two instructions
sections.filebox_dlg = () => {
  const d = machine();
  const call = (dlg) => {
    const s = d.state, idle = sym.get('IDLE'), idleSP = s.sp, seen = new Set();
    d.poke(DLG, dlg);
    const sp = (idleSP - 2) & 0xFFFF;
    d.poke(sp, idle & 255); d.poke(sp + 1, idle >> 8);
    Object.assign(s, { sp, pc: sym.get('K_FILEBOX'), a: 1, halted: 0, prefix: 0 });
    for (let n = 0; !(s.pc === idle && s.sp === idleSP); n++) { if (n > 200) throw new Stop('no return'); d.m.stepInstruction(); seen.add(d.peek(DLG)); }
    d.poke(DLG, 0);
    return { seen: [...seen], carry: s.f & 1 };
  };
  d.run(2); d.settle();
  for (const up of [1, 2, 3, 4]) must(call(up), { seen: [up], carry: 1 }, 'refused: DLG ' + up + ' never written');
  must(call(0), { seen: [0, 2], carry: 0 }, 'taken');
  must(d.peek(0xE54D), 1, 'the mode was kept');
};

sections.nag = () => {
  const d = boot(diskOf({ TD: NAG }));
  d.press(['x']); d.press(['x']);
  const w = d.load(['TD'], { keepList: true }).TD;
  const hold = (n) => { d.down(['^', ' ']); d.run(n); d.up(['^', ' ']); d.run(10); };
  hold(120); hold(120); must(d.order().includes(w), true, 'two short holds: still there');
  hold(240); d.settle();
  must([d.order().includes(w), d.peek(DLG)], [false, 0], 'BREAK held 3 s: the program that keeps asking is stopped');
};

sections.filebox = () => {
  const files = { 'NOTE.TXT': Buffer.from('x'), 'ABC.TXT': Buffer.from('y') };
  for (let i = 0; i < 40; i++) files['F' + String(i).padStart(2, '0') + '.TXT'] = Buffer.from('z');
  const d = machine({ files });
  const chosen = () => d.str(0xDF08), sel = () => d.b(0xDF03), on = () => d.b(0xDF00);
  const before = d.picture();
  d.press(['o']); must(d.state_(), 4, 'the file box is up'); d.run(3); shot(d, 'open'); d.paintOk('Open');
  d.press(['^', ' ']); must(d.ans(), [2, 1], 'Esc: cancelled'); ok(d.picture().every((v, i) => v === before[i]), 'gone'); d.paintOk('after');
  d.press(['o']); for (const c of 'abc') d.press([c]); d.press(['\n']); must([d.ans(), chosen()], [[1, 2], 'ABC.TXT'], 'typed and opened');
  // the buttons act where let go; the list scrolls by its bar and the arrows
  d.press(['o']); d.dlgClick(1); must(d.ans(), [2, 3], 'the Cancel button');
  // where the buttons are: from the right, the action last, of three the first at the left; only they take a click
  d.press(['o']); d.arm();
  const bx = (i) => d.peek16(DXS + 2 * i), bw = (i) => d.peek16(DWS + 2 * i), bw0 = d.dlg().w;
  must([bx(0), bx(2) + bw(2), bx(1) + bw(1) + 16], [16, bw0 - 16, bx(2)], 'the places'); ok([0, 1, 2].every((i) => bw(i) >= 64), 'the least width');
  d.click(d.dlg().x + bx(1) - 8, 2 * (d.peek(DBY) + d.peek(DBTY) + 5)); d.arm(); d.click(d.dlg().x + bx(2) + 4, 2 * (d.peek(DBY) + d.peek(DBTY) + 12));
  must(d.state_(), 4, 'between and below them: nothing'); d.press(['^', ' ']);
  const top = () => d.b(0xDF04), rows = () => d.b(0xDF2F);
  d.press(['o']); d.boxClick(d.boxW() - 10, d.boxH() - 30); must(top(), Math.min(rows(), Math.ceil(42 / d.b(0xDF2E)) - rows()), 'a click low on the bar pages down'); d.paintOk('paged');
  d.boxClick(d.boxW() - 10, 40); must(top(), 0, 'and high up: back'); d.paintOk('paged back');
  d.press(['^', ' ']);
  // Save As: the offered name asks; the file's own does not
  d.press(['s']); d.run(3); shot(d, 'saveas'); d.press(['\n']); must([d.state_(), on()], [4, 2], 'a name offered that is there: asked'); d.run(3); shot(d, 'replace'); d.paintOk('Replace?');
  d.settle(); d.warp(d.dlg().x + d.peek16(DXS + 2) + 30, 2 * (d.peek(DBY) + d.peek(DBTY) + 5)); d.buttonDown(); d.buttonUp(); must([d.state_(), on()], [4, 2], 'a click at once does not replace');
  d.dlgClick(1); must([d.state_(), d.ans()[0], chosen()], [0, 1, 'NOTE.TXT'], 'Replace');
  d.press(['u']); d.press(['\n']); must([d.state_(), d.ans()[0]], [0, 1], "the file's own name: no question");
  // a double click on a file in Save As asks, and does not answer
  d.press(['s']); d.arm(); d.boxClick(40, 39); d.boxClick(40, 39); must([d.state_(), on()], [4, 2], 'double click: asked'); d.press(['^', ' ']); must(on(), 1, 'back to the list'); d.press(['^', ' ']);
};

runSections();
