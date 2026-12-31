// The Files program (FILES.LGP, programs/files-mgr.asm; docs/FILES.md). Build first: node tools/build-desk.mjs
//   node tests/files.mjs        ONLY=list,sort,keys,mouse,open,unsaved,delete,duplicate,rename,names,failures,break,front   PLANT=1
import { execFileSync } from 'node:child_process';
import { readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { boot, createMemoryDisk, read, ok, eq, sections, runSections, root, sym, Stop, PLANT, current, PROGS, BANK, DLG, PEND, WINS, ARROW, MENU } from './harness.mjs';
import { smallIcon } from '../tools/icons.mjs';
const { createFailingDisk, createSlowDisk, PENDING } = await import('../vendor/hw-core/core/storage-part.js');

const out = `${tmpdir()}/files-${process.pid}.sym`;
execFileSync('sjasmplus', ['--nologo', '--msg=none', '-Isrc', `-DOUT="${out}.bin"`, `--sym=${out}`, 'programs/files-mgr.asm'], { cwd: root });
const S = Object.fromEntries(readFileSync(out, 'utf8').split('\n').map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((m) => [m[1], parseInt(m[2], 16) & 0xFFFF]));
rmSync(out); rmSync(out + '.bin', { force: true });

const planted = new Set();
const plant = () => PLANT && !planted.has(current()) && !!planted.add(current());
const must = (got, want, what) => eq(got, plant() ? [want, 'planted'] : want, what);

const LGP = Object.fromEntries(['FILES', 'NOTEPAD', 'WRITE', 'PAINT'].map((n) => [n, read(`build/lgp/${n}.LGP`)]));
const pattern = (n, seed = 1) => Uint8Array.from({ length: n }, (_, i) => (i * 7 + (i >> 8) * 13 + seed) & 255);
const text = (s) => new Uint8Array(Buffer.from(s));
const same = (a, b) => !!a && !!b && a.length === b.length && a.every((v, i) => v === b[i]);
const RUNDOC = 0x202, IDLE = sym.get('IDLE'), NAME1 = 0x6C80, NAME2 = 0x6CC0;

// a machine with Files open in front, and on the card what is given (plus the programs asked for)
function machine(files = {}, { progs = ['FILES'], capacity, wrap, mouse = false } = {}) {
  const inner = createMemoryDisk({}, capacity ? { capacity } : {});
  for (const n of progs) inner.put(n + '.LGP', LGP[n]);
  for (const [n, b] of Object.entries(files)) inner.put(n, b);
  const disk = wrap ? wrap(inner) : inner;
  const d = boot(disk);
  d.inner = inner;
  const s = d.state;
  d.press(['x']); d.press(['x']);
  if (mouse) { d.m.added.mouse.plug(); d.run(3); d.settle(); }
  d.call = (name, doc) => {
    [[NAME1, name], [NAME2, doc]].forEach(([at, t]) => [...t, '\0'].forEach((c, i) => d.poke(at + i, c.charCodeAt(0))));
    const idle = s.sp, sp = (idle - 2) & 0xFFFF;
    d.poke(sp, IDLE & 255); d.poke(sp + 1, IDLE >> 8);
    Object.assign(s, { h: NAME1 >> 8, l: NAME1 & 255, d: NAME2 >> 8, e: NAME2 & 255, sp, pc: RUNDOC, halted: 0, prefix: 0 });
    for (let n = 0; !(s.pc === IDLE && s.sp === idle); n++) { if (n > 1e7) throw new Stop('K_RUNDOC did not return'); d.m.stepInstruction(); }
    d.settle();
  };
  d.front = () => d.order()[0];
  d.call('FILES', '');
  d.w = d.front();
  const at = (a) => d.peek(PROGS + 16 * d.w + ((a >> 13) - 4)) * BANK + (a & 0x1FFF);
  d.b = (a) => d.memory.ram[at(a)];
  d.wd = (a) => d.b(a) | (d.b(a + 1) << 8);
  d.str_ = (a, max = 80) => { let t = ''; for (let i = 0; i < max && d.b(a + i); i++) t += String.fromCharCode(d.b(a + i)); return t; };
  d.asked = () => d.peek(DLG) >= 3;
  // until the card has been read, and what was asked has been done
  d.wait = () => {
    for (let n = 0; (d.b(S.BUSY) || d.b(S.SCAN) || d.b(S.OPT)) && !d.asked(); n++) { if (n > 3000) throw new Stop('Files stays busy'); d.turn(); }
    d.settle();
  };
  d.wait();
  d.count = () => d.wd(S.COUNT);
  d.sel = () => d.wd(S.SEL);
  d.top = () => d.wd(S.TOP);
  d.name = (i) => d.str_(d.wd(S.ORDER + 2 * i), 12);
  d.names = () => Array.from({ length: d.count() }, (_, i) => d.name(i));
  d.chosen = () => d.name(d.sel());
  d.msg = () => (d.wd(S.MSGP) ? d.str_(d.wd(S.MSGP)) : '');
  d.status = () => d.str_(S.TBUF);
  d.go = (name) => {
    d.ctl('a'); d.wait();                             // (a fresh list, so that no message or place is left over)
    const i = d.names().indexOf(name);
    if (i < 0) throw new Stop(name + ' is not listed: ' + d.names());
    const g = d.geom(d.w), fit = d.b(S.FIT);
    d.key('home');
    while (d.sel() < i) { if (i - d.sel() >= fit) d.key('pgdn'); else d.key('down'); }
    eq(d.chosen(), name, 'chosen');
    return g;
  };
  d.ctl = (c) => { d.nk[2] |= 2; d.press([c]); d.nk[2] &= ~2; d.settle(); };
  const KEYS = { pgup: [1, 16], pgdn: [1, 32], del: [1, 4] };
  d.key = (k) => {
    if (k === 'home' || k === 'end') { d.nk[2] |= 2; d.nk[0] = k === 'home' ? ARROW.left : ARROW.right; }
    else if (k in KEYS) d.nk[KEYS[k][0]] |= KEYS[k][1];
    else d.nk[0] = ARROW[k];
    d.turn(); d.turn(); d.nk[0] = 0; d.nk[1] = 0; d.nk[2] = 0; d.settle();
  };
  // (arrows move the list only with a mouse)
  if (!mouse) { d.m.added.mouse.plug(); d.run(3); d.settle(); }
  d.enter = () => { d.arm(); d.press(['\n']); d.wait(); };
  d.esc = () => { d.arm(); d.press(['^', ' ']); d.wait(); };
  d.button = (i) => { d.arm(); d.dlgClick(i); d.wait(); };
  d.type = (t) => { for (const c of t) d.press(c === '.' ? ['$', 'm'] : c === '-' ? ['$', 'j'] : c === '_' ? ['$', '0'] : c === ' ' ? [' '] : [c], 1); };
  d.wipe = () => { for (let i = 0; i < 12; i++) d.press(['^', '0'], 1); };
  d.field = () => d.str_(S.FIELD);
  // the line of the box that is up: line i
  d.line = (i) => { const b = d.wd(S.L1 + 0); return d.str_([S.L1, S.L2, S.L3][i]); };
  d.card = () => Object.fromEntries(d.inner.names().filter((n) => n !== 'LEAPG.CFG').map((n) => [n, d.inner.get(n).length]));
  d.shut = (what) => eq(d.inner.openFiles, 0, what + ': no file left open');
  return d;
}

// ---- the list ----------------------------------------------------------------------------------------------------------
sections.list = () => {
  let d = machine({ 'B.TXT': pattern(1500), 'A.PNT': pattern(10), 'BIG.PS': pattern(2500000), 'C.WRI': pattern(980), 'NOTE.ASV': text('') });
  d.wait();
  must(d.names(), d.inner.names(), 'every file, by name');
  must(d.status(), `${d.inner.names().length} files, 61.6 MB free`, 'the status line');
  d.paintOk('a short list');
  // each row's icon on the screen
  const g = d.geom(d.w);
  d.names().forEach((n, i) => {
    const e = n.split('.')[1], art = { LGP: 'generic', WRI: 'doc-wri', TXT: 'doc-txt', ASV: 'doc-txt', PNT: 'doc-pnt', PS: 'doc-ps' }[e] ?? 'doc-unknown';
    const pix = smallIcon(art), behind = i === d.sel() ? 6 : 15, x0 = g.x + 4, y0 = 2 * (g.y + 22 + 9 * i);
    let wrong = 0;
    for (let y = 0; y < 16; y++) for (let x = 0; x < 16; x++) {
      let want = (pix[y * 8 + (x >> 1)] >> (x & 1 ? 0 : 4)) & 15;
      if (want === 1) want = behind;
      if (d.pixel(x0 + x, y0 + y) !== want) wrong++;
    }
    must(wrong, 0, `${n}: its icon`);
  });
  // one file (itself), none, 17 and 300
  d = machine();
  must([d.names().filter((n) => n !== 'LEAPG.CFG'), d.b(S.STATE)], [['FILES.LGP'], 1], 'one file');
  d.paintOk('one');
  for (const n of d.inner.names()) d.inner.erase(n);
  d.ctl('a'); d.wait();
  must([d.count(), d.b(S.STATE), d.status()], [0, 1, '0 files, 64.0 MB free'], 'an empty card');
  d.paintOk('none');
  d.press(['\n']); d.key('del'); d.ctl('d'); d.ctl('r'); d.key('down'); d.press(['q'], 1);
  must([d.asked(), d.count()], [false, 0], 'nothing to open or delete');
  for (const n of [17, 300]) {
    const files = {};
    for (let i = 0; i < n - 1; i++) files['F' + String((i * 37) % (n - 1)).padStart(3, '0') + (i % 3 ? '.TXT' : '.DAT')] = pattern(i);
    d = machine(files);
    d.wait();
    must(d.names().filter((x) => x !== 'LEAPG.CFG'), d.inner.names().filter((x) => x !== 'LEAPG.CFG'), n + ' files');
    d.paintOk(n + ' files');
    d.key('end');
    must([d.sel(), d.top()], [d.count() - 1, d.count() - d.b(S.FIT)], n + ': the end');
    d.paintOk(n + ' at the end');
  }
  // more than are listed
  const many = {};
  for (let i = 0; i < 400; i++) many['M' + String(i).padStart(3, '0') + '.TXT'] = pattern(1);
  d = machine(many);
  d.wait();
  must([d.count(), d.b(S.MORE), d.status()], [384, 1, '384 files listed: the card has more'], '401 files');
  // a card that cannot be read is not an empty one
  d = machine({ 'A.TXT': pattern(1) });
  d.inner.setMedia(false); d.ctl('a'); d.wait();
  must([d.b(S.STATE), d.count()], [2, 0], 'no card');
  d.paintOk('no card');
  d.inner.setMedia(true); d.ctl('a'); d.wait();
  must([d.b(S.STATE), d.names().includes('A.TXT')], [1, true], 'and back');
  // a directory that fails after its first 16 entries
  let fail = false;
  const files = {};
  for (let i = 0; i < 40; i++) files['G' + String(i).padStart(2, '0') + '.TXT'] = pattern(1);
  d = machine(files, { wrap: (x) => ({ ...x, status: () => x.status(), dir: (from, n) => (fail && from >= 16 ? { error: 6 } : x.dir(from, n)) }) });
  fail = true; d.ctl('a'); d.wait();
  must([d.b(S.STATE), d.count()], [2, 0], 'half a directory is no list');
};

sections.sort = () => {
  const files = { 'B.TXT': pattern(300), 'A.ZZZ': pattern(5), 'C.WRI': pattern(70000), 'D.PNT': pattern(70001), 'E.PS': pattern(9), 'AA.ASV': pattern(9) };
  const d = machine(files);
  d.wait();
  const kind = (n) => ['LGP', 'WRI', ['TXT', 'ASV'], 'PNT', 'PS'].findIndex((k) => [k].flat().includes(n.split('.')[1]));
  const k = (n) => (kind(n) < 0 ? 5 : kind(n));
  const all = d.inner.names(), len = (n) => d.inner.get(n).length;
  d.go('C.WRI');
  d.ctl('k');
  must(d.names(), [...all].sort((a, b) => k(a) - k(b) || (a < b ? -1 : 1)), 'by kind');
  must(d.chosen(), 'C.WRI', 'the chosen one stays chosen');
  d.paintOk('by kind');
  d.ctl('s');
  must(d.names(), [...all].sort((a, b) => len(b) - len(a) || (a < b ? -1 : 1)), 'by size, the largest first');
  must(d.chosen(), 'C.WRI', 'still');
  d.paintOk('by size');
  d.ctl('n'); must(d.names(), all, 'by name');
  // the heads
  const g = d.geom(d.w);
  d.click(g.x + g.w - 30, 2 * (g.y + 16)); must(d.b(S.SORT), 2, 'the Size head');
  d.click(g.x + 10, 2 * (g.y + 16)); must(d.b(S.SORT), 1, 'the icons\' head');
  d.click(g.x + 60, 2 * (g.y + 16)); must(d.b(S.SORT), 0, 'the Name head');
  d.paintOk('after the heads');
};

sections.keys = () => {
  const files = {};
  for (let i = 0; i < 40; i++) files[String.fromCharCode(65 + (i % 10)) + String(i).padStart(2, '0') + '.TXT'] = pattern(i);
  const d = machine(files);
  d.wait();
  const fit = d.b(S.FIT), n = d.count();
  for (let i = 0; i < fit + 3; i++) { d.key('down'); if (i === fit - 1 || i === fit + 2) d.paintOk('down ' + i); }
  must([d.sel(), d.top()], [fit + 3, 4], 'down past the foot scrolls');
  for (let i = 0; i < fit + 1; i++) d.key('up');
  must([d.sel(), d.top()], [2, 2], 'up past the head');
  d.paintOk('scrolled up');
  d.key('pgdn'); must(d.sel(), 2 + fit, 'page down'); d.paintOk('page down');
  d.key('pgup'); d.key('pgup'); must([d.sel(), d.top()], [0, 0], 'page up, stopped at the first');
  d.key('up'); must(d.sel(), 0, 'no further');
  d.key('end'); must(d.sel(), n - 1, 'End'); d.paintOk('end');
  d.key('down'); must(d.sel(), n - 1, 'no further');
  d.key('home'); must([d.sel(), d.top()], [0, 0], 'Home'); d.paintOk('home');
  // a letter: the next name that begins with it, round
  const names = d.names();
  d.press(['c'], 1); d.settle(); must(d.sel(), names.findIndex((x) => x[0] === 'C'), 'c');
  d.press(['c'], 1); d.settle(); must(d.chosen(), 'C12.TXT', 'c again');
  d.press(['^', 'b'], 1); d.settle(); must(d.chosen(), 'B01.TXT', 'B goes round');
  d.press(['z'], 1); d.settle(); must(d.chosen(), 'B01.TXT', 'none: stays');
  d.press(['l'], 1); d.settle(); must(d.chosen(), 'LEAPG.CFG' === names.find((x) => x[0] === 'L') ? 'LEAPG.CFG' : d.chosen(), 'l');
  d.paintOk('after letters');
  // the window made smaller and larger: the chosen one still shows
  d.key('end');
  const g = d.geom(d.w);
  d.drag(g.x + g.w - 4, 2 * (g.y + g.h) - 4, g.x + 260, 2 * (g.y + 80));
  d.wait();
  ok(d.sel() >= d.top() && d.sel() < d.top() + d.b(S.FIT), 'smaller: in view');
  d.paintOk('smaller');
  d.drag(g.x + 256, 2 * (g.y + 80) - 4, g.x + g.w + 40, 2 * 186);
  d.wait();
  d.paintOk('larger');
};

sections.mouse = () => {
  const files = {};
  for (let i = 0; i < 60; i++) files['H' + String(i).padStart(2, '0') + '.PS'] = pattern(i);
  const d = machine(files, { mouse: true });
  d.wait();
  const g = d.geom(d.w), fit = d.b(S.FIT), row = (r) => 2 * (g.y + 22 + 9 * r + 4);
  d.click(g.x + 60, row(3));
  must([d.sel(), d.msg()], [3, ''], 'a click chooses');
  d.paintOk('chosen');
  d.run(60); d.settle(); d.click(g.x + 60, row(3));
  must(d.msg(), '', 'a second click long after opens nothing');
  d.click(g.x + 60, row(3));
  must(d.msg(), 'Nothing here opens that kind of file', 'a double click opens');
  d.paintOk('the message');
  d.click(g.x + 60, row(1));
  must([d.msg(), d.sel()], ['', 1], 'the next click takes the message away');
  d.paintOk('message gone');
  // two clicks with the choice moved between them are no double click: they choose again
  d.run(60); d.settle();
  d.click(g.x + 60, row(3)); d.nk[0] = ARROW.down; d.turn(); d.nk[0] = 0; d.turn();
  must(d.sel(), 4, 'the arrow moved the choice');
  d.click(g.x + 60, row(3));
  must([d.msg(), d.sel()], ['', 3], 'a click after a key opens nothing');
  d.run(60); d.settle(); d.click(g.x + 60, row(1));
  // the scroll bar: a page each way, and the thumb dragged
  const bar = g.x + g.w - 6, foot = 2 * (g.y + g.h - 13), head = 2 * (g.y + 23);
  d.click(bar, foot); must([d.top(), d.sel()], [fit, 1], 'below the thumb: a page, the choice stays');
  d.paintOk('paged down');
  d.click(bar, head); must(d.top(), 0, 'above it: back');
  d.paintOk('paged up');
  d.warp(bar, head); d.buttonDown(); d.warp(bar, 383); d.turn(); d.turn();
  must(d.top(), d.count() - fit, 'the thumb dragged to the end');
  d.warp(bar, 0); d.turn(); d.turn(); must(d.top(), 0, 'and to the start');
  d.warp(bar, head + 100); d.turn(); d.turn(); d.buttonUp();
  ok(d.top() > 0 && d.top() < d.count() - fit, 'and half way: ' + d.top());
  d.paintOk('dragged');
  d.click(g.x + 60, 2 * (g.y + g.h - 5));
  must(d.sel(), 1, 'the status line is no row');
};

// ---- opening -------------------------------------------------------------------------------------------------------------
const DOCS = { 'N.TXT': text('hello\n'), 'N.ASV': text('saved by itself'), 'E.ASV': text(''), 'E.AS2': text(''), 'X.PS': text('%!'), 'X.BIN': pattern(5),
  'W.WRI': read('build/lgp/WELCOME.WRI'), 'WT.TXT': read('build/lgp/WELCOME.WRI'), 'P.PNT': text('PNT1') };
sections.open = () => {
  const d = machine(DOCS, { progs: ['FILES', 'NOTEPAD', 'WRITE', 'PAINT'] });
  d.wait();
  const titleOf = (w) => d.title(w).replace(/ \*$/, '');
  const opens = (name, how, want) => {
    d.call('FILES', ''); d.wait();
    d.go(name);
    if (how === 'menu') { d.ctl('o'); } else d.press(['\n']);
    d.run(150); d.settle(); d.settle();
    const w = d.front();
    must([w !== d.w, titleOf(w)], [true, want], name + ' opens');
    return w;
  };
  const note = opens('N.TXT', 'enter', 'N.TXT');
  must(opens('N.ASV', 'menu', 'N.ASV'), note, 'an .ASV of plain text: Notepad, already open');
  const wri = opens('W.WRI', 'enter', 'W.WRI');
  ok(wri !== note, 'Write');
  d.press(['^', ' ']);
  must(opens('WT.TXT', 'enter', 'WT.TXT'), wri, 'a .TXT with a Write header: Write');
  d.call('FILES', ''); d.wait();
  const n = d.order().length;
  for (const [name, want] of [['E.ASV', 'That copy is empty: nothing to open'], ['E.AS2', 'That copy is empty: nothing to open'],
    ['X.PS', 'Nothing here opens that kind of file'], ['X.BIN', 'Nothing here opens that kind of file']]) {
    d.go(name); d.press(['\n']);
    must([d.msg(), d.order().length, d.front()], [want, n, d.w], name);
  }
  d.paintOk('the message');
  // a program: it runs
  d.go('PAINT.LGP'); d.press(['\n']); d.run(200); d.settle(); d.settle();
  ok(d.front() !== d.w && d.order().length === n + 1, 'a .LGP runs');
  // a picture, to Paint already open
  const paint = d.front();
  d.call('FILES', ''); d.wait();
  d.go('P.PNT'); d.press(['\n']); d.run(150); d.settle(); d.settle();
  must(d.front(), paint, 'a .PNT: Paint is raised');
  // (the file is no picture: Paint says so)
  if (d.asked()) { d.arm(); d.press(['\n']); d.settle(); }
  d.shut('open');
  // gone since the list was read
  d.call('FILES', ''); d.wait();
  d.go('N.TXT'); d.inner.erase('N.TXT'); d.press(['\n']);
  must(d.msg(), 'That file cannot be read', 'a file that has gone');
};

sections.unsaved = () => {
  const d = machine(DOCS, { progs: ['FILES', 'NOTEPAD'] });
  d.wait();
  d.go('N.TXT'); d.press(['\n']); d.run(150); d.settle(); d.settle();
  const note = d.front();
  d.press(['z'], 1); d.settle();
  d.call('FILES', ''); d.wait();
  d.go('N.ASV'); d.press(['\n']); d.run(150); d.settle();
  must([d.front(), d.asked()], [note, true], 'changes: Notepad asks');
  d.arm(); d.press(['^', ' ']); d.run(100); d.settle();
  must(d.title(note), 'N.TXT *', 'Cancel keeps them');
  d.paintOk('kept');
};

// ---- coming to the front: the card looked at again --------------------------------------------------------------------
sections.front = () => {
  let dirs = 0;
  let silent = false;
  const wrap = (x) => ({ ...x, status: () => x.status(), dir: (...a) => { dirs++; return silent ? PENDING : x.dir(...a); } });
  const files = {};
  for (let i = 0; i < 40; i++) files['F' + String(i).padStart(2, '0') + '.TXT'] = pattern(i + 1);
  const d = machine(files, { progs: ['FILES', 'NOTEPAD'], wrap, mouse: true });
  const turns = () => { for (let i = 0; i < 6; i++) d.turn(); d.wait(); };
  const behind = () => { d.call('NOTEPAD', ''); turns(); must(d.front() !== d.w, true, 'Files is behind'); };
  const raise = () => { dirs = 0; d.call('FILES', ''); turns(); };
  // a dot painted over the list and one over the status line: they stay while nothing there is painted again
  const marks = () => { const g = d.geom(d.w); return [(2 * (g.y + 26)) * 256 + ((g.x + 180) >> 1), (2 * (g.y + g.h - 6)) * 256 + ((g.x + 250) >> 1)]; };
  const mark = () => marks().forEach((a) => { d.video.ram[a] = 0x11; });
  const marked = () => marks().map((a) => d.video.ram[a] === 0x11);
  const poke = (a, v) => { d.memory.ram[d.peek(PROGS + 16 * d.w + 2) * BANK + a - 0xC000] = v; };
  // the same look as on coming to the front, with no window painted by the raising
  const look = () => { dirs = 0; mark(); poke(S.WASFRONT, 0); turns(); };
  d.run(900); behind(); d.run(900); raise();            // (LEAPG.CFG is on the card by now)
  must(dirs > 0, true, 'raised: the directory is looked at');
  for (let i = 0; i < 20; i++) d.key('down');
  d.key('down'); d.key('up'); d.key('up'); const chosen = d.chosen(), top = d.top(), sel = d.sel();
  look();
  must([dirs > 0, marked(), d.sel(), d.top()], [true, [true, true], sel, top], 'nothing changed: nothing painted');
  // a menu, and Files' own question: not looked at
  dirs = 0; d.press(['^', 'e'], 1); d.settle();
  d.key('del'); must(d.asked(), true, 'asked'); d.esc(); turns();
  must(dirs, 0, 'a box of its own reads nothing');
  const g = d.geom(d.w);
  d.click(30, 6); must(d.peek(MENU) > 0, true, 'a menu is open'); d.press(['^', ' ']); turns();
  must(dirs, 0, 'nor does a menu');
  // a file saved by another program
  behind(); d.inner.put('AAA.TXT', pattern(3)); raise();
  must([d.names().includes('AAA.TXT'), d.chosen(), d.top()], [true, chosen, top], 'it is listed; the chosen one and the place are kept');
  d.paintOk('one more');
  // a size alone, and the free space
  behind(); d.inner.put(chosen, pattern(999)); raise();
  must([d.wd(d.wd(S.ORDER + 2 * d.sel()) + 12), d.chosen()], [999, chosen], 'a new size');
  d.paintOk('new size');
  // the view moved away from the chosen one with the bar stays there
  d.click(g.x + g.w - 6, 2 * (g.y + g.h - 13)); d.click(g.x + g.w - 6, 2 * (g.y + g.h - 13));
  const away = d.top(); ok(d.sel() < away, 'scrolled away: ' + away);
  behind(); d.inner.put('ZZZ.TXT', pattern(3)); raise();
  must([d.top(), d.chosen()], [away, chosen], 'the view stays');
  d.paintOk('view kept');
  // the chosen one gone
  behind(); d.inner.erase(chosen); raise();
  must([d.names().includes(chosen), d.count() > 0 && d.sel() < d.count()], [false, true], 'gone: another is chosen');
  d.paintOk('gone');
  // no card, as Ctrl A; still none: nothing painted; back
  behind(); d.inner.setMedia(false); raise();
  must([d.b(S.STATE), d.count()], [2, 0], 'no card');
  d.paintOk('no card');
  look();
  must(marked()[0], true, 'still none: not painted again');
  d.inner.setMedia(true); behind(); raise();
  must([d.b(S.STATE), d.count() > 0], [1, true], 'the card is back');
  d.paintOk('back');
  // a card that does not answer: waited for once, then "cannot be read"
  silent = true; poke(S.WASFRONT, 0); d.run(1100);       // (one wait is about 13 s, two are over 1500 frames)
  must([d.b(S.STATE), d.count()], [2, 0], 'a silent card');
  silent = false; d.run(900); d.wait(); behind(); raise();
  must(d.b(S.STATE), 1, 'it answers again');
  d.paintOk('it answers again');
  d.shut('front');
  // the directory in pieces: none, 16, 17 and more than are listed, unchanged and changed at the end
  for (const n of [0, 16, 17, 400]) {
    const many = {};
    for (let i = 0; i < n; i++) many['M' + String(i).padStart(3, '0') + '.TXT'] = pattern(1);
    const e = machine(many, { wrap, progs: ['FILES'] });
    if (!n) { for (const x of e.inner.names()) e.inner.erase(x); e.ctl('a'); e.wait(); }
    else if (n < 100) { e.inner.erase('FILES.LGP'); e.ctl('a'); e.wait(); }
    const again = () => { dirs = 0; e.memory.ram[e.peek(PROGS + 16 * e.w + 2) * BANK + S.WASFRONT - 0xC000] = 0; for (let i = 0; i < 6; i++) e.turn(); e.wait(); };
    const g2 = e.geom(e.w), at = (2 * (g2.y + g2.h - 6)) * 256 + ((g2.x + 250) >> 1);
    e.video.ram[at] = 0x11;
    again();
    must([dirs > 0, e.video.ram[at], e.count()], [true, 0x11, Math.min(n, 384)], n + ' files, unchanged');
    if (n === 16) { e.inner.put('ZZ.TXT', pattern(1)); again(); must(e.count(), 17, '16 to 17'); }
    if (n === 17) { e.inner.erase('M016.TXT'); again(); must(e.count(), 16, '17 to 16'); }
    if (n === 0) { e.inner.put('A.TXT', pattern(1)); again(); must(e.count(), 1, '0 to 1'); }
  }
};

// ---- changing the card -----------------------------------------------------------------------------------------------------
sections.delete = () => {
  const d = machine({ 'A.TXT': pattern(10), 'B.TXT': pattern(20), 'C.TXT': pattern(30), 'LEAPG.CFG': pattern(3) });
  d.wait();
  d.go('B.TXT'); d.key('del');
  must([d.asked(), d.line(0)], [true, 'Delete B.TXT?'], 'asked, naming it');
  d.paintOk('the question');
  d.enter(); must([d.asked(), 'B.TXT' in d.card()], [false, true], 'Enter is Cancel');
  d.key('del'); d.esc(); must('B.TXT' in d.card(), true, 'Esc');
  d.ctl('a'); d.wait();
  d.key('del'); d.button(1); must('B.TXT' in d.card(), true, 'the Cancel button');
  d.key('del'); d.button(0);
  must(['B.TXT' in d.card(), d.chosen(), d.names().includes('B.TXT'), d.msg()], [false, 'C.TXT', false, ''], 'deleted: the next one is chosen');
  d.paintOk('deleted');
  d.press(['^', '0']); d.settle(); must(d.line(0), 'Delete C.TXT?', 'CAPS SHIFT + 0 deletes too');
  d.arm(); d.press(['d'], 2); d.wait(); must('C.TXT' in d.card(), false, 'and D presses Delete');
  // what else goes is said
  d.go('FILES.LGP'); d.key('del'); d.settle();
  must(d.str_(S.s_lostlgp), 'The program is lost with it.', 'a program');
  d.paintOk('a program'); d.esc();
  d.go('LEAPG.CFG'); d.key('del'); d.settle(); d.paintOk('the settings'); d.esc();
  // no card, read only, taken out while asked
  d.go('A.TXT');
  d.inner.setReadOnly(true); d.key('del'); d.button(0);
  must([d.asked(), d.line(0), d.line(1), 'A.TXT' in d.card()], [true, 'Could not delete A.TXT', 'Nothing was changed.', true], 'write protected');
  d.paintOk('the failure'); d.enter(); must(d.asked(), false, 'OK');
  d.inner.setReadOnly(false);
  d.key('del'); d.arm(); d.inner.setMedia(false); d.button(0);
  must([d.asked(), d.b(S.STATE)], [true, 2], 'no card: said, and the list is not shown as empty');
  d.enter(); d.inner.setMedia(true); d.ctl('a'); d.wait();
  must('A.TXT' in d.card(), true, 'still there');
  d.go('A.TXT'); d.inner.erase('A.TXT'); d.key('del'); d.button(0);
  must([d.asked(), d.names().includes('A.TXT')], [true, false], 'gone already');
  d.enter(); d.shut('delete');
};

sections.duplicate = () => {
  const d = machine({ 'NOTE.TXT': pattern(3000), 'NOTE2.TXT': pattern(5), 'LONGNAME.BIN': pattern(9), 'NOEND': pattern(2) });
  d.wait();
  d.go('NOTE.TXT'); d.ctl('d');
  must([d.asked(), d.line(0), d.field()], [true, 'Duplicate NOTE.TXT as:', 'NOTE3.TXT'], 'the first free name is offered');
  d.paintOk('the name box');
  d.enter();
  must([same(d.inner.get('NOTE3.TXT'), pattern(3000)), d.chosen(), d.msg()], [true, 'NOTE3.TXT', ''], 'copied and chosen');
  d.paintOk('duplicated');
  d.go('LONGNAME.BIN'); d.ctl('d'); must(d.field(), 'LONGNA2.BIN', '8 letters: cut for the number'); d.esc();
  d.go('NOEND'); d.ctl('d'); must(d.field(), 'NOEND2', 'no ending'); d.enter(); must(d.card().NOEND2, 2, 'copied');
  // onto a name that is there
  d.go('NOTE.TXT'); d.ctl('d'); d.wipe(); d.type('note2.txt'); d.enter();
  must([d.asked(), d.line(0)], [true, 'Replace NOTE2.TXT?'], 'asks before writing over');
  d.paintOk('replace?');
  d.enter(); must(d.card()['NOTE2.TXT'], 5, 'Enter is Cancel');
  d.ctl('d'); d.wipe(); d.type('note2.txt'); d.enter(); d.button(0);
  must([same(d.inner.get('NOTE2.TXT'), pattern(3000)), d.chosen()], [true, 'NOTE2.TXT'], 'Replace');
  // onto itself, in small letters
  d.go('NOTE.TXT'); const before = d.card();
  d.ctl('d'); d.wipe(); d.type('note.txt'); d.enter();
  must([d.asked(), d.msg(), d.card()], [false, 'That is its name already: nothing done', before], 'onto itself');
  d.shut('duplicate');
};

sections.rename = () => {
  const d = machine({ 'OLD.TXT': pattern(2000, 3), 'THERE.TXT': pattern(7) });
  d.wait();
  d.go('OLD.TXT'); d.ctl('r');
  must([d.line(0), d.field()], ['Rename OLD.TXT as:', 'OLD.TXT'], 'the old name is offered');
  d.enter(); must([d.asked(), 'OLD.TXT' in d.card()], [false, true], 'left as it is: nothing done');
  d.ctl('r'); d.wipe(); d.type('new.txt'); d.enter();
  must([same(d.inner.get('NEW.TXT'), pattern(2000, 3)), 'OLD.TXT' in d.card(), d.chosen()], [true, false, 'NEW.TXT'], 'renamed');
  d.paintOk('renamed');
  d.ctl('r'); d.wipe(); d.type('there.txt'); d.enter(); d.button(1);
  must([d.card()['THERE.TXT'], 'NEW.TXT' in d.card()], [7, true], 'Replace? cancelled');
  d.ctl('r'); d.wipe(); d.type('there.txt'); d.enter(); d.button(0);
  must([same(d.inner.get('THERE.TXT'), pattern(2000, 3)), 'NEW.TXT' in d.card()], [true, false], 'replaced');
  d.shut('rename');
};

sections.names = () => {
  const d = machine({ 'A.TXT': pattern(1) });
  d.wait();
  d.go('A.TXT');
  const before = d.card();
  for (const bad of ['', '.txt', 'a b', 'ninechars', 'a.', 'a.text', 'a.b.c', 'a..b']) {
    d.ctl('r'); d.wipe(); d.type(bad); d.enter();
    must([d.asked(), d.str_(S.s_bad1), d.card()], [true, 'Not a name the card takes.', before], `"${bad}" is refused`);
    d.enter();
    must([d.asked(), d.field()], [true, bad.slice(0, 12)], 'and asked again');
    d.esc();
  }
  d.ctl('r'); d.wipe(); d.type('a_-9.x_'); d.enter();
  must(Object.keys(d.card()).includes('A_-9.X_'), true, 'the other signs are fine');
};

sections.failures = () => {
  const big = pattern(5000, 5), old = pattern(900, 3);
  const base = LGP.FILES.length;
  // a full card, and a write or a read that fails part way: the old file unharmed, nothing partial
  for (const [what, opts, line] of [
    ['a full card', { capacity: base + 5000 + 900 + 1500 }, 'The card is full.'],
    ['a write fails', { wrap: (x) => createFailingDisk(x, { method: 'write', after: 5 }) }, 'Reading or writing the card failed.'],
    ['a read fails', { wrap: (x) => createFailingDisk(x, { method: 'read', after: 5 }) }, 'Reading or writing the card failed.'],
  ]) {
    for (const [verb, ctl, head] of [['duplicate', 'd', 'Could not duplicate A.BIN'], ['rename', 'r', 'Could not rename A.BIN']]) {
      for (const to of ['NEW.BIN', 'OLD.BIN']) {
        // (the program itself must load before the card starts failing)
        let arm = false;
        const o = opts.wrap ? { wrap: (x) => { const bad = opts.wrap(x); return { ...x, status: () => x.status(), open: (...a) => x.open(...a), read: (...a) => (arm ? bad.read(...a) : x.read(...a)), write: (...a) => (arm ? bad.write(...a) : x.write(...a)) }; } } : opts;
        const d = machine({ 'A.BIN': big, 'OLD.BIN': old }, o);
        d.wait();
        d.go('A.BIN'); d.ctl(ctl); d.wipe(); d.type(to.toLowerCase());
        if (to === 'NEW.BIN') arm = true;
        d.enter();
        arm = true;
        if (to === 'OLD.BIN') d.button(0);
        const w = `${what}, ${verb} to ${to}`;
        must([d.asked(), d.line(0), d.line(1)], [true, head, 'Nothing was changed.'], w);
        must(d.str_(d.wd(S.ml3)), line, w + ': why');
        ok(same(d.inner.get('A.BIN'), big), w + ': the source is unharmed');
        ok(same(d.inner.get('OLD.BIN'), old), w + ': the old file is unharmed');
        ok(!d.inner.get('NEW.BIN'), w + ': nothing partial');
        d.shut(w);
      }
    }
  }
  // renamed, but the old one would not go: both are there, and it says so
  let d = machine({ 'A.BIN': big }, { wrap: (x) => createFailingDisk(x, { method: 'erase' }) });
  d.wait();
  d.go('A.BIN'); d.ctl('r'); d.wipe(); d.type('b.bin'); d.enter();
  must([d.line(0), d.line(1)], ['Copied to B.BIN', 'The old file is still there: A.BIN'], 'the old one stays');
  ok(same(d.inner.get('A.BIN'), big) && same(d.inner.get('B.BIN'), big), 'both whole');
  d.paintOk('said'); d.enter();
  // the old one's delete gets no answer: whether it is still there is not known
  let mute = false;
  d = machine({ 'A.BIN': big }, { wrap: (x) => ({ ...x, status: () => x.status(), erase: (...a) => (mute ? PENDING : x.erase(...a)) }) });
  d.wait();
  d.go('A.BIN'); d.ctl('r'); d.wipe(); d.type('b.bin'); mute = true;
  d.arm(); d.down(['\n']); d.run(8); d.up(['\n']); d.run(900); mute = false; d.run(60); d.wait();
  must([d.line(0), d.line(1), d.str_(d.wd(S.ml3))], ['Copied to B.BIN', 'It may or may not be done: see the list.', 'The card did not answer.'], 'no answer to the delete');
  ok(same(d.inner.get('B.BIN'), big), 'the new one is whole');
  // a card that stops answering in the copy (a minute's wait): the outcome is not known, the source is not deleted
  let hang = false;
  d = machine({ 'A.BIN': big }, { wrap: (x) => ({ ...x, status: () => x.status(), write: (...a) => (hang ? PENDING : x.write(...a)) }) });
  d.wait();
  d.go('A.BIN'); d.ctl('r'); d.wipe(); d.type('b.bin'); hang = true;
  d.arm(); d.down(['\n']); d.run(8); d.up(['\n']); d.run(3900); hang = false; d.run(60); d.wait();
  must([d.asked(), d.line(1), d.str_(d.wd(S.ml3))], [true, 'It may or may not be done: see the list.', 'The card did not answer.'], 'no answer');
  ok(same(d.inner.get('A.BIN'), big), 'the source was not deleted');
};

sections.break = () => {
  const src = pattern(200000, 2);
  let held = false, writes = 0, d;
  d = machine({ 'BIG.BIN': src }, { wrap: (x) => ({ ...x, status: () => x.status(), write: (...a) => { if (held && ++writes === 40) d.down(['^', ' ']); return x.write(...a); } }) });
  d.wait();
  d.go('BIG.BIN'); d.ctl('r'); d.wipe(); d.type('two.bin'); held = true;
  d.arm(); d.press(['\n']);
  for (let i = 0; i < 100 && !d.asked(); i++) d.turn();
  d.up(['^', ' ']); d.run(30); d.settle();
  must([d.asked(), d.msg()], [false, 'Stopped: nothing was changed.'], 'BREAK during a long copy: said on the status line');
  ok(writes < 80, 'stopped soon: ' + writes);
  ok(same(d.inner.get('BIG.BIN'), src) && !d.inner.get('TWO.BIN'), 'the source stands, nothing partial');
  must(d.order().includes(d.w), true, 'Files was not stopped');
  d.shut('BREAK');
  d.paintOk('after it');
};

runSections();
