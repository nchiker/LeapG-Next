// "Programs" and the .LGP icon block (docs/LAUNCHER.md).
//   node tools/build-desk.mjs && node tests/launcher.mjs
// Environment: ONLY=format,loads,refusals,grid,clicks,keys,reads,line,silent,late,again,chosen,cardout,entered,edges,leak,front (default all); PLANT=1: every section must fail.
import { readFileSync } from 'node:fs';
import { boot, sections, runSections, createMemoryDisk, assemble, read, sym, ok, eq, PLANT, PROGS, ZLIST, BANK, ARROW } from './harness.mjs';
import { withIcon, HEAD, BLOCK, ICON_BYTES } from '../tools/lgp.mjs';
import { icon } from '../tools/icons.mjs';

const BUILT = { COUNTER: ['Counter', 'counter'], COUNTER2: ['Counter 2', 'counter2'], CALC: ['Calculator', 'calc'], PUZZLE: ['Puzzle', 'puzzle'],
  NOTEPAD: ['Notepad', 'notepad'], WRITE: ['Write', 'write'], PAINT: ['Paint', 'paint'], KEYCAPS: ['Key Caps', 'keycaps'], HARBOUR: ['Harbour', 'harbour'] };
// (the counters are the tests' own, not the card's)
const lgp = (n) => read(`build/${n.startsWith('COUNTER') ? 'testlgp' : 'lgp'}/${n}.LGP`);
const STATIC = assemble('STATIC', 'tests/fixtures/static.asm');
const MULTI = assemble('MULTI', 'tests/fixtures/multi.asm');
const EDGE = assemble('EDGE', 'tests/fixtures/imagek.asm'), EDGEIN = assemble('EDGEIN', 'tests/fixtures/imagek.asm', ['-DINSIDE']);
const EDGEOUT = assemble('EDGEOUT', 'tests/fixtures/imagek.asm', ['-DOUTSIDE']);
const { PENDING } = await import('../vendor/hw-core/core/storage-part.js');
const BUSY = 3, LIST = 0x100;
const lslot = (d, i) => { const base = d.peek(PROGS + 16 * L + 2) * BANK, s = d.memory.ram[base + 0xD00 + i], at = base + LIST + 32 * s;
  return { state: d.memory.ram[at + 10], name: String.fromCharCode(...d.memory.ram.subarray(at + 16, at + 32)).replace(/\0.*/, '') }; };
const bmapOf = (d, v) => d.bytes(sym.get('BMAP'), 224).filter((x) => x === v).length;
const tap = (d, k, frames) => { d.down([k]); d.run(6); d.up([k]); d.run(frames); };
const stripped = (b) => { const len = b[HEAD + 2] | (b[HEAD + 3] << 8), s = Uint8Array.from([...b.subarray(0, HEAD), ...b.subarray(HEAD + len)]); s[14] &= 0x7F; return s; };
const disk = (files) => createMemoryDisk(Object.fromEntries(Object.entries(files).map(([n, b]) => [n + '.LGP', b])));
// every file the machine opens to read is noted
const watched = (d) => { const open = d.open.bind(d); d.reads = []; d.open = (name, mode, now) => { if (mode === 'read' && name.endsWith('.LGP')) d.reads.push(name.slice(0, -4)); return open(name, mode, now); }; return d; };

// the launcher's variables, in its data bank
const COUNT = 0, SEL = 1, STATE = 2, TOP = 6, NPAGES = 11, COLS = 15, CELLW = 16, FIT = 17, TOTAL = 18;
const L = 2;                    // its window
const lv = (d, at) => d.memory.ram[d.peek(PROGS + 16 * L + 2) * BANK + at];
const ofFront = (d) => { const w = d.order()[0]; return w === L ? 'PROGRAMS' : String.fromCharCode(...d.bytes(PROGS + 16 * w + 3, 8).filter(Boolean)); };
// only the launcher open
const only = (d) => { d.press(['x']); d.press(['x']); d.press(['3']); return d; };
// where the cell of list place i is: x, and y in units, from the window's corner of the screen
const cellOf = (d, i) => {
  const g = d.geom(L), cols = lv(d, COLS), cellw = lv(d, CELLW), row = Math.floor(i / cols) - lv(d, TOP);
  return { x: g.x + 2 + (i % cols) * cellw, y: g.y + 14 + 42 * row, w: cellw };
};
const clickCell = (d, i) => { const c = cellOf(d, i); d.click(c.x + (c.w >> 1), 2 * (c.y + 14)); };
// the icon on the screen against its pixels: see-through ones show what is behind (white, or pale blue if chosen)
function iconShows(d, i, pixels, chosen, what) {
  const c = cellOf(d, i), x0 = c.x + ((c.w - 48) >> 1), y0 = 2 * (c.y + 2), behind = chosen ? 6 : 15;
  let wrong = 0, first = '';
  for (let y = 0; y < 48; y++) for (let x = 0; x < 48; x++) {
    let want = (pixels[y * 24 + (x >> 1)] >> (x & 1 ? 0 : 4)) & 15;
    if (want === 1) want = behind;
    const got = d.pixel(x0 + x, y0 + y);
    if (got !== want && !wrong++) first = `at ${x},${y}: ${got} for ${want}`;
  }
  ok(!wrong, `${what}: ${wrong} pixels of the icon wrong, first ${first}`);
}

sections.format = () => {
  for (const [n, [shown, art]] of Object.entries(BUILT)) {
    const b = lgp(n), pix = icon(art);
    ok(b[14] & 0x80, n + ': the version byte says there is a block');
    eq(String.fromCharCode(...b.subarray(HEAD, HEAD + 2)), 'IC', n + ': the mark');
    eq(b[HEAD + 2] | (b[HEAD + 3] << 8), BLOCK, n + ': its length');
    eq(Buffer.from(b.subarray(HEAD + 4, HEAD + 20)).toString('latin1').replace(/\0+$/, ''), PLANT ? 'x' : shown, n + ': its name');
    ok(Buffer.from(b.subarray(HEAD + 20, HEAD + 20 + ICON_BYTES)).equals(Buffer.from(pix)), n + ': its icon');
    ok(stripped(b)[12] === 76, n + ': the header is where it was');
  }
  const again = withIcon(STATIC, 'Still', icon('generic'));
  eq([...stripped(again).subarray(0, STATIC.length)], [...STATIC], 'taking the block out gives the image back');
};

// what is in memory is the file without its block, byte for byte
sections.loads = () => {
  const art = icon('generic');
  for (const [name, plain] of [['STILL', STATIC], ['MULTI', MULTI]]) {
    const d = boot(disk({ [name]: withIcon(plain, 'A still one', art) }));
    only(d);
    d.press(['\n']);
    eq(ofFront(d), name, name + ' opens');
    const w = d.order()[0], banks = d.bytes(PROGS + 16 * w, 2);
    const base = String.fromCharCode(plain[12], plain[13]) === 'LX' ? plain[55] | (plain[56] << 8) : plain.length;
    const mem = [...d.memory.ram.subarray(banks[0] * BANK, banks[0] * BANK + Math.min(base, BANK))];
    const want = [...plain.subarray(0, Math.min(base, BANK))];
    if (PLANT) want[57] ^= 1;
    const i = mem.findIndex((v, k) => v !== want[k] && k < 0x1000);   // (a fixture may keep variables further up)
    ok(i < 0, `${name}: memory differs from the image at ${i}`);
    d.paintOk(name);
    d.banksRight;
  }
  // a file from before (no block) still opens
  const d = boot(disk({ OLD: STATIC }));
  only(d);
  d.press(['\n']);
  eq(ofFront(d), PLANT ? 'NEW' : 'OLD', 'a file without a block opens');
};

sections.refusals = () => {
  const good = withIcon(STATIC, 'Still', icon('generic'));
  const patched = (at, ...v) => { const b = Uint8Array.from(good); b.set(v, at); return b; };
  const bad = { MARK: patched(HEAD, 88), SHORTBLK: patched(HEAD + 2, 10, 0), LONGBLK: patched(HEAD + 2, 1, 0x21), CUTHEAD: good.slice(0, HEAD + 8),
    CUTICON: good.slice(0, HEAD + 600), TINY: good.slice(0, 40), NOBLOCK: (() => { const b = Uint8Array.from(STATIC); b[14] |= 0x80; return b; })(),
    NEWAPI: (() => { const b = Uint8Array.from(good); b[14] = 0x80 | 100; return b; })() };
  const d = boot(disk(bad));
  only(d);
  eq(lv(d, COUNT), Object.keys(bad).length, 'all listed');
  const names = Object.keys(bad).sort();
  for (let i = 0; i < names.length; i++) {
    const map = d.bytes(sym.get('BMAP'), 224), order = d.order();
    while (lv(d, SEL) < i) d.press(['j'], 1);
    d.press(['\n']);
    ok(d.peek16(0xE716) !== (PLANT && i === 0 ? d.peek16(0xE716) : 0), names[i] + ': a line says why');
    eq(d.order(), order, names[i] + ': no window');
    eq(d.bytes(sym.get('BMAP'), 224), map, names[i] + ': no bank taken');
    d.press(['k'], 1); d.press(['j'], 1);
  }
};

sections.grid = () => {
  // (not Key Caps: with it there would be a third row, and these are checked all on show)
  const files = Object.fromEntries(Object.keys(BUILT).filter((n) => n !== 'KEYCAPS' && n !== 'HARBOUR').map((n) => [n, lgp(n)]));
  files.PLAIN = STATIC;
  const d = boot(disk(files));
  only(d);
  const list = Object.keys(files).sort();
  eq([lv(d, COUNT), lv(d, COLS), lv(d, STATE)], [8, 4, 1], 'eight, in four columns');
  for (let i = 0; i < list.length; i++) iconShows(d, i, list[i] === 'PLAIN' ? icon('generic') : icon(PLANT && i === 3 ? 'calc' : BUILT[list[i]][1]), i === 0, list[i]);
  eq(lv(d, NPAGES), 1, 'seven icons in one page (the one without takes none)');
  d.paintOk('the grid');
  // wider and narrower: the columns follow
  for (let i = 0; i < 20; i++) d.press(['^', '5'], 1);
  for (let i = 0; i < 24; i++) d.press(['p'], 1);
  eq([lv(d, COLS), d.geom(L).w], [5, 512], 'as wide as the screen: five columns');
  d.paintOk('wide');
  for (let i = 0; i < 60; i++) d.press(['o'], 1);
  eq(lv(d, COLS), 1, 'as narrow as a window gets: one column');
  d.paintOk('narrow');
  for (let i = 0; i < 40; i++) d.press(['q'], 1);
  eq(lv(d, FIT), 1, 'as low as a window gets: one row');
  d.paintOk('low');
  // 96 programs, with and without icons; the last one is reached, shown and opened
  const many = {};
  for (let i = 0; i < 96; i++) many['P' + String(i).padStart(2, '0')] = i % 8 === 7 ? STATIC : lgp('COUNTER');
  const c = boot(disk(many));
  only(c);
  eq([lv(c, COUNT), lv(c, TOTAL), lv(c, NPAGES)], [96, 24, 12], '96 programs, 84 with icons: 24 rows, 12 pages');
  c.paintOk('96');
  for (let i = 0; i < 100; i++) c.press(['j'], 1);
  eq([lv(c, SEL), lv(c, TOP)], [95, 24 - lv(c, FIT)], 'J to the end, and past it');
  iconShows(c, 94, icon('counter'), false, 'a late page');
  iconShows(c, 95, icon('generic'), true, 'the last has none');
  c.paintOk('scrolled to the end');
  c.press(['\n']);
  eq(ofFront(c), 'P95', 'the last one opens');
};

sections.clicks = () => {
  const files = {};
  for (let i = 0; i < 14; i++) files['P' + String(i).padStart(2, '0')] = STATIC;
  const d = boot(disk(files));
  only(d);
  clickCell(d, 5);
  eq([ofFront(d), lv(d, SEL)], ['PROGRAMS', 5], 'a click chooses');
  d.paintOk('chosen');
  d.run(60); d.settle();
  clickCell(d, 5);
  eq(ofFront(d), 'PROGRAMS', 'a second click long after does not open');
  clickCell(d, 5);
  eq(ofFront(d), PLANT ? 'P09' : 'P05', 'two quick clicks open');
  d.press(['3']);
  clickCell(d, 1); clickCell(d, 2);
  eq([ofFront(d), lv(d, SEL)], ['PROGRAMS', 2], 'quick clicks on two cells open nothing');
  // empty places: under the rows, and the gap between rows
  const g = d.geom(L);
  d.click(g.x + 40, 2 * (g.y + g.h - 6)); d.click(g.x + 40, 2 * (g.y + g.h - 6));
  d.click(g.x + 40, 2 * (g.y + 14 + 40)); d.click(g.x + 40, 2 * (g.y + 14 + 40));
  eq([ofFront(d), lv(d, SEL)], ['PROGRAMS', 2], 'clicks on nothing do nothing');
  // the scroll bar pages
  const bar = (y) => d.click(g.x + g.w - 7, 2 * y);
  bar(g.y + g.h - 16);
  eq(lv(d, TOP), lv(d, FIT), 'below the thumb: a page down');
  d.paintOk('paged');
  bar(g.y + 16);
  eq(lv(d, TOP), 0, 'above it: back');
  bar(g.y + g.h - 16);
  clickCell(d, lv(d, TOP) * lv(d, COLS) + 1);
  clickCell(d, lv(d, TOP) * lv(d, COLS) + 1);
  eq(ofFront(d), 'P09', 'scrolled: the cell that shows is the one clicked');
};

sections.keys = () => {
  const files = {};
  for (let i = 0; i < 11; i++) files['P' + String(i).padStart(2, '0')] = STATIC;
  const d = boot(disk(files));
  only(d);
  const at = () => lv(d, SEL);
  d.press(['j'], 1); d.press(['j'], 1); eq(at(), 2, 'J');
  d.press(['k'], 1); eq(at(), 1, 'K');
  // without a mouse the arrows move the pointer, as everywhere
  const p = d.ptr();
  d.nk[0] = ARROW.down; d.run(6); d.nk[0] = 0; d.settle();
  ok(d.ptr()[1] > p[1] && at() === 1, 'no mouse: the arrows are the pointer\'s');
  d.m.added.mouse.plug(); d.run(3); d.settle();
  const arrow = (a) => { d.nk[0] = a; d.turn(); d.turn(); d.nk[0] = 0; d.settle(); };
  const q = d.ptr();
  arrow(ARROW.right); eq(at(), 2, 'right');
  arrow(ARROW.down); eq(at(), 6, 'down a row');
  arrow(ARROW.down); eq(at(), PLANT ? 9 : 10, 'down into the short last row');
  arrow(ARROW.down); eq(at(), 10, 'no further');
  arrow(ARROW.up); eq(at(), 6, 'up');
  arrow(ARROW.left); eq(at(), 5, 'left');
  eq(d.ptr(), q, 'the pointer stayed');
  d.paintOk('after the arrows');
  // the desktop's keys are still the desktop's
  d.press(['o'], 1); eq(d.geom(L).w, 352, 'O still makes the window narrower');
  d.press(['x']);
  eq(d.order().includes(L), false, 'X still closes it');
};

// what is read is kept: each file once, again only on R or when its size changes
sections.reads = () => {
  const c = watched(disk({ A: lgp('COUNTER'), B: lgp('PUZZLE'), C: STATIC }));
  const d = boot(c);
  only(d);
  eq(c.reads.slice().sort(), ['A', 'B', 'C'], 'each read once');
  c.reads.length = 0;
  d.press(['x']); d.press(['3']);
  eq(c.reads, PLANT ? ['A'] : [], 'asked for again: nothing read again');
  c.put('B.LGP', lgp('CALC'));
  c.put('0NEW.LGP', lgp('NOTEPAD'));
  d.press(['x']); d.press(['3']);
  eq(c.reads.slice().sort(), ['0NEW', 'B'], 'only the new file and the changed one');
  iconShows(d, 2, icon('calc'), false, 'B changed');
  iconShows(d, 0, icon('notepad'), false, 'the new one');
  iconShows(d, 1, icon('counter'), true, 'A kept, and still the chosen one');
  c.reads.length = 0;
  d.press(['r']);
  eq(c.reads.slice().sort(), ['0NEW', 'A', 'B', 'C'], 'R reads them all again');
  eq(lv(d, NPAGES), 1, 'no more pages for it');
  d.paintOk('after R');
  // a program's own window and init keep working while the card is read behind them
};

// "Opening <name>..." while a program loads, gone when it is in
sections.line = () => {
  const d = boot(disk({ AOLD: STATIC, CALC: lgp('CALC') }));
  only(d);
  const line = () => String.fromCharCode(...d.bytes(d.peek16(0xE716), d.peek(0xE718)));
  for (const [j, want] of [[0, 'Opening AOLD...'], [1, 'Opening Calculator...']]) {
    if (j) { d.press(['3']); d.press(['j'], 1); }
    d.down(['\n']);
    let n = 0;
    while (d.m.cpu.state.pc !== sym.get('take') && n++ < 4e6) d.m.stepInstruction();
    ok(n < 4e6, 'the loader takes its banks');
    eq(d.peek16(0xE716) ? line() : '', PLANT ? '' : want, 'the line while loading');
    ok(d.pixel(300, 370) === 4 && d.video.ram.slice(370 * 256, 370 * 256 + 100).some((v) => (v & 15) === 0), 'and it is painted');
    d.up(['\n']); d.settle();
    eq(d.peek16(0xE716), 0, 'gone when the program is in');
    d.paintOk('loaded ' + want);
  }
};

// a card that does not answer: one wait, not one a program, and the next asking tries again
sections.silent = () => {
  const c = disk({ A: lgp('COUNTER'), B: lgp('PUZZLE'), C: lgp('CALC') });
  let hang = true;
  const tried = new Set();          // (a host that says PENDING is asked again and again: the files, not the calls)
  const open = c.open.bind(c);
  c.open = (name, mode, now) => { if (mode === 'read' && name.endsWith('.LGP')) { tried.add(name); if (hang) return PENDING; } return open(name, mode, now); };
  const d = boot(c);
  d.press(['x']); d.press(['x']);
  tap(d, '3', 2600);
  eq([tried.size, lv(d, BUSY), lv(d, COUNT)], [PLANT ? 3 : 1, 0, 3], 'one program tried, then it stops');
  eq([0, 1, 2].map((i) => lslot(d, i).state), [0, 0, 0], 'none is marked as without an icon');
  hang = false;
  d.run(120); d.settle();
  d.press(['x']); d.press(['3']);
  eq([0, 1, 2].map((i) => lslot(d, i).state), [1, 1, 1], 'asked for again: all read');
  d.paintOk('after a silent card');
};

// a file answered late (6 s) with an error is that file's fault, not a silent card: those after it are still read
sections.late = () => {
  const c = disk({ A: lgp('COUNTER'), B: lgp('PUZZLE'), C: lgp('CALC') });
  const FRAMES = 0xE044, open = c.open.bind(c);
  let d, t0 = null;
  c.open = (name, mode, now) => {
    if (mode !== 'read' || name !== 'A.LGP') return open(name, mode, now);
    t0 ??= d.peek16(FRAMES);
    if (((d.peek16(FRAMES) - t0) & 0xFFFF) < 360) return PENDING;
    t0 = null;
    return { error: 6 };
  };
  d = boot(c);
  d.press(['x']); d.press(['x']);
  for (const [k, what] of [['3', 'asked for'], ['r', 'R']]) {
    tap(d, k, 1200); d.settle();
    eq([lv(d, BUSY), ...[0, 1, 2].map((i) => lslot(d, i).state)], [0, 3, PLANT ? 0 : 1, 1], what + ': the two after it have icons');
  }
};

// an icon that failed to load is read again at the next asking, not only at R
sections.again = () => {
  const c = disk({ A: lgp('COUNTER'), B: lgp('PUZZLE') });
  let fail = true;
  const open = c.open.bind(c);
  c.open = (name, mode, now) => (mode === 'read' && name === 'A.LGP' && fail ? { error: 6 } : open(name, mode, now));
  const d = boot(c);
  only(d);
  eq([0, 1].map((i) => lslot(d, i).state), [3, 1], 'A failed');
  fail = false;
  d.press(['x']); d.press(['3']);
  eq([0, 1].map((i) => lslot(d, i).state), [PLANT ? 3 : 1, 1], 'asked for again: read');
  d.paintOk('with its icon');
};

// the chosen program stays chosen when the list changes; R forgets a name that has gone
sections.chosen = () => {
  const c = disk({ A: lgp('COUNTER'), B: lgp('PUZZLE'), C: STATIC });
  const d = boot(c);
  only(d);
  d.press(['j'], 1);
  c.put('0NEW.LGP', STATIC);
  d.press(['r']);
  eq(lv(d, SEL), PLANT ? 1 : 2, 'R: B is still the chosen one');
  c.put('1NEW.LGP', STATIC);
  d.press(['x']); d.press(['3']);
  eq(lv(d, SEL), 3, 'asked for again: still B');
  eq(lslot(d, 3).name, 'Puzzle', 'its name');
  c.put('B.LGP', Uint8Array.from([...STATIC, ...new Uint8Array(lgp('PUZZLE').length - STATIC.length)]));    // same size
  d.press(['r']);
  eq([lslot(d, 3).name, lslot(d, 3).state], ['B', 2], 'R: the name gone with the block');
  c.put('A.LGP', (() => { const b = Uint8Array.from(lgp('COUNTER')); b[HEAD + 2] = 1; b[HEAD + 3] = 0x20; return b; })());
  d.press(['r']);
  eq(lslot(d, 2).state, 2, 'a block longer than 8K: no icon, as the loader refuses it');
};

// the card taken out and put back: the chosen program is not lost, however many readings fail in between
sections.cardout = () => {
  const c = disk({ A: lgp('COUNTER'), B: lgp('PUZZLE'), C: lgp('CALC') });
  const d = boot(c);
  only(d);
  d.press(['j'], 1); d.press(['j'], 1);
  for (const fails of [1, 2]) {
    c.setMedia(false);
    for (let i = 0; i < fails; i++) d.press(['r']);
    eq([lv(d, STATE), lv(d, COUNT)], [2, 0], 'no card');
    c.setMedia(true);
    d.press(['r']);
    eq([lv(d, STATE), lv(d, COUNT), lv(d, SEL)], [1, 3, PLANT ? 0 : 2], `after ${fails} failed readings C is still the chosen one`);
  }
};

sections.entered = () => {
  const files = {};
  for (let i = 0; i < 14; i++) files['P' + String(i).padStart(2, '0')] = STATIC;
  const d = boot(disk(files));
  only(d);
  const g = d.geom(L);
  d.click(g.x + g.w - 7, 2 * (g.y + g.h - 16));
  ok(lv(d, TOP) > 0, 'paged by the bar');
  d.press(['\n']);
  eq([ofFront(d), lv(d, TOP)], ['P00', PLANT ? 2 : 0], 'ENTER shows the chosen one, then opens it');
};

sections.edges = () => {
  const d = boot(disk({ EDGE, EDGEIN, EDGEOUT }));
  only(d);
  const scratch = () => d.video.ram.slice(1088 * 256, 1136 * 256);
  const openIt = (name) => { d.press(['3']); while (lv(d, SEL)) d.press(['k'], 1); for (let i = 0; i < ['EDGE', 'EDGEIN', 'EDGEOUT'].indexOf(name); i++) d.press(['j'], 1); d.press(['\n']); eq(ofFront(d), name, name); return d.order()[0]; };
  let w = openIt('EDGE'), g = d.geom(w);
  const want = d.bytes(0x7000, 256).flatMap((b) => [b >> 4, b & 15]);
  const got = [];
  for (let y = 0; y < 16; y++) for (let x = 0; x < 32; x++) got.push(d.pixel(g.x + 12 + x, 2 * (g.y + 14) + y));
  if (PLANT) want[0] ^= 1;
  eq(got.findIndex((v, i) => v !== want[i]), -1, 'where the DMA cannot go, drawn all the same');
  d.paintOk('drawn without the DMA');
  d.press(['x']); d.press(['3']); d.press(['x']);
  for (const [name, touched] of [['EDGEOUT', false], ['EDGEIN', true]]) {
    openIt(name);
    d.press(['3']); d.press(['x']);             // the launcher shut: it uses the same lines
    d.video.ram.fill(0x5A, 1088 * 256, 1136 * 256);
    d.paintOk(name);
    eq(scratch().some((v) => v !== 0x5A), touched, name + (touched ? ': uploaded' : ': outside the clip nothing is uploaded'));
    d.press(['x']);
  }
};

// BREAK between a bank's being marked and its being listed (the launcher inside K_PGTAKE): none is lost
sections.leak = () => {
  const d = boot(disk({ A: lgp('COUNTER') }));
  d.press(['x']); d.press(['x']);
  const at = sym.get('unload') - 1;             // take's RET
  const was = [d.peek(at), d.peek(at + 1)];
  eq(was[0], 0xC9, 'take ends there');
  d.poke(at, 0x18); d.poke(at + 1, 0xFE);
  tap(d, '3', 30);
  eq(bmapOf(d, L + 1), 1, 'stuck with a bank marked');
  d.down(['^', ' ']); d.run(110); d.up(['^', ' ']); d.run(20);
  d.poke(at, was[0]); d.poke(at + 1, was[1]);
  d.settle();
  eq([d.order().includes(L), bmapOf(d, L + 1)], [false, PLANT ? 1 : 0], 'closed, and the bank is free');
  d.press(['3']);
  eq([bmapOf(d, L + 1), lv(d, NPAGES), lslot(d, 0).state], [1, 1, 1], 'opened again: one bank, and the icon');
};

// coming to the front without being asked for (the window above closed): the directory read again, painted only if it changed
sections.front = () => {
  const c = disk({ A: lgp('COUNTER'), B: lgp('PUZZLE') });
  let dirs = 0;
  const dir = c.dir.bind(c); c.dir = (...a) => { dirs++; return dir(...a); };
  const d = boot(c);
  only(d);
  d.press(['j'], 1);
  const behind = () => { d.press(['1']); d.run(10); ok(d.order()[0] !== L, 'behind'); dirs = 0; };
  const front = () => { d.press(['x']); d.run(30); d.settle(); eq(d.order()[0], L, 'in front'); };
  behind(); c.put('0NEW.LGP', STATIC); front();
  eq([dirs > 0, lv(d, COUNT), lv(d, SEL)], [true, 3, PLANT ? 1 : 2], 'the new one is there, B still chosen');
  d.paintOk('raised');
  // unchanged: looked at, nothing painted
  const g = d.geom(L), at = (2 * (g.y + 50)) * 256 + ((g.x + 340) >> 1);
  d.video.ram[at] = 0x11; dirs = 0;
  d.memory.ram[d.peek(PROGS + 16 * L + 2) * BANK + 0x4D] = 0;       // (WASFRONT: as if it had been behind)
  for (let i = 0; i < 8; i++) d.turn();
  d.settle();
  eq([dirs > 0, d.video.ram[at]], [true, 0x11], 'the same list: nothing painted');
};

runSections();
