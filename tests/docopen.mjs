// Notepad, Write and Paint taking a document (K_DOCGET, KEY_DOC; docs/PROGRAMS.md, "Files and documents"): closed, open
// and clean, open with changes (Save, Don't save, Cancel), bad files, and a program busy with a box of its own. The
// documents are asked for with K_RUNDOC, as tests/filecalls.mjs does. Build first: node tools/build-desk.mjs
//   node tests/docopen.mjs        ONLY=notepad,notepad_bad,write,write_copy,write_bad,paint,paint_bad,...   PLANT=1
import { execFileSync } from 'node:child_process';
import { readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { boot, createMemoryDisk, read, ok, eq, sections, runSections, root, sym, Stop, PLANT, current, PROGS, BANK, DLG, PEND } from './harness.mjs';
import { docReaders, wri, unwri } from './writedoc.mjs';

const RUNDOC = 0x202, IDLE = sym.get('IDLE'), NAME1 = 0x6C80, NAME2 = 0x6CC0;
const LGP = { NOTEPAD: read('build/lgp/NOTEPAD.LGP'), WRITE: read('build/lgp/WRITE.LGP'), PAINT: read('build/lgp/PAINT.LGP') };
const symbols = (src) => {
  const out = `${tmpdir()}/docopen-${process.pid}.sym`;
  execFileSync('sjasmplus', ['--nologo', '--msg=none', '-Isrc', '-Iprograms', `-DOUT="${out}.bin"`, `--sym=${out}`, src], { cwd: root });
  const s = Object.fromEntries(readFileSync(out, 'utf8').split('\n').map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((m) => [m[1], parseInt(m[2], 16) & 0xFFFF]));
  rmSync(out); rmSync(out + '.bin', { force: true });
  return s;
};
const W = symbols('programs/write.asm'), P = symbols('programs/paint.asm'), N = symbols('programs/notepad.asm');

const planted = new Set();
const plant = () => PLANT && !planted.has(current()) && !!planted.add(current());
const must = (got, want, what) => eq(got, plant() ? [want, 'planted'] : want, what);

// a machine with the programs and files on the card
function machine(files = {}, disk = createMemoryDisk()) {
  for (const [n, b] of Object.entries(LGP)) disk.put(n + '.LGP', b);
  for (const [n, b] of Object.entries(files)) disk.put(n, b);
  const d = boot(disk);
  const s = d.state;
  d.disk = disk;
  d.press(['x']); d.press(['x']);
  // (a document that waits for a box stays pending: nothing to settle then)
  d.later = () => { d.run(250); if (d.peek(PEND) && d.peek(DLG)) return; d.settle(); d.settle(); };
  d.rundoc = (prog, doc) => {
    [[NAME1, prog], [NAME2, doc]].forEach(([at, t]) => [...t, '\0'].forEach((c, i) => d.poke(at + i, c.charCodeAt(0))));
    const idle = s.sp, sp = (idle - 2) & 0xFFFF;
    d.poke(sp, IDLE & 255); d.poke(sp + 1, IDLE >> 8);
    Object.assign(s, { h: NAME1 >> 8, l: NAME1 & 255, d: NAME2 >> 8, e: NAME2 & 255, sp, pc: RUNDOC, halted: 0, prefix: 0 });
    for (let n = 0; !(s.pc === IDLE && s.sp === idle); n++) { if (n > 1e7) throw new Stop('K_RUNDOC did not return'); d.m.stepInstruction(); }
    d.later();
    d.w = d.order()[0];
  };
  const at = (a) => d.peek(PROGS + 16 * d.w + (a < 0xC000 ? (a - 0x8000) >> 13 : 2)) * BANK + (a & 0x1FFF);
  d.b = (a) => d.memory.ram[at(a)];
  d.wd = (a) => d.b(a) | (d.b(a + 1) << 8);
  d.str_ = (a) => { let t = ''; for (let i = 0; i < 60 && d.b(a + i); i++) t += String.fromCharCode(d.b(a + i)); return t; };
  d.pokew = (a, v) => { d.memory.ram[at(a)] = v; };
  d.poke16w = (a, v) => { d.pokew(a, v & 255); d.pokew(a + 1, v >> 8); };
  d.mem = (a, n) => Buffer.from(d.memory.ram.slice(at(a), at(a) + n));
  d.ctl = (c) => { d.nk[2] |= 2; d.press([c]); d.nk[2] &= ~2; d.settle(); };
  d.type = (t) => { for (const c of t) d.press([c], 1); };
  d.asked = () => d.peek(DLG) >= 3;
  d.button = (i) => { d.arm(); d.dlgClick(i); d.later(); };             // Don't save, Cancel, Save
  d.enter = () => { d.arm(); d.press(['\n']); d.later(); };
  d.esc = () => { d.arm(); d.press(['^', ' ']); d.later(); };
  // fn with K_FILEBOX refusing (scf; ret), as when another program's box is up
  d.noFileBox = (fn) => {
    const rom = d.m.bus.map.read[0], was = [rom[0x1A5], rom[0x1A6]];
    rom[0x1A5] = 0x37; rom[0x1A6] = 0xC9;
    fn();
    [rom[0x1A5], rom[0x1A6]] = was;
  };
  d.open = (name) => { d.load([name], { keepList: true }); d.w = d.order()[0]; d.later(); };
  return d;
}

// ---- Notepad ----------------------------------------------------------------------------------------------------------
const note = (d) => ({ text: d.mem(N.BUF, d.wd(N.LEN)).toString('latin1'), name: d.str_(N.NAME), dirty: d.b(N.DIRTY), mode: d.b(N.MODE), msg: d.wd(N.MSG) ? d.str_(d.wd(N.MSG)) : '' });
const noteIs = (d, text, name, dirty, what) => { const s = note(d); must([s.text, s.name, s.dirty, s.mode, d.asked()], [text, name, dirty, 0, false], what); };
const FILES = { 'A.TXT': Buffer.from('alpha\nsecond'), 'B.TXT': Buffer.from('bravo'), 'C.ASV': Buffer.from('copy') };
const AT = 'alpha\rsecond';

sections.notepad = () => {
  let d = machine(FILES);
  d.rundoc('NOTEPAD', 'a.txt');
  noteIs(d, AT, 'A.TXT', 0, 'closed: opened with it');
  d.rundoc('NOTEPAD', 'B.TXT');
  noteIs(d, 'bravo', 'B.TXT', 0, 'open and clean: loaded without a question');
  d.rundoc('NOTEPAD', 'C.ASV');
  noteIs(d, 'copy', 'C.ASV', 0, 'a .ASV');
  d.paintOk('after loading');
  d.rundoc('NOTEPAD', 'B.TXT'); d.type('x');
  d.rundoc('NOTEPAD', 'A.TXT');
  must([d.asked(), note(d).mode], [true, 2], 'changed: asked');
  d.paintOk('the question');
  d.button(1);
  noteIs(d, 'xbravo', 'B.TXT', 1, 'Cancel keeps it');
  d.later(); ok(!d.asked(), 'and is not asked again');
  d.rundoc('NOTEPAD', 'A.TXT'); d.esc();
  noteIs(d, 'xbravo', 'B.TXT', 1, 'Esc keeps it');
  d.rundoc('NOTEPAD', 'A.TXT'); d.button(0);
  noteIs(d, AT, 'A.TXT', 0, "Don't save: loaded");
  must(Buffer.from(d.disk.get('B.TXT')).toString(), 'bravo', 'and B is as it was');
  d.type('y'); d.rundoc('NOTEPAD', 'B.TXT'); d.button(2);
  noteIs(d, 'bravo', 'B.TXT', 0, 'Save: saved, then loaded');
  must(Buffer.from(d.disk.get('A.TXT')).toString(), 'yalpha\nsecond', 'A was saved, its line ends kept');
  // an unnamed text: Save goes through Save As
  d = machine(FILES);
  d.open('NOTEPAD'); d.type('new');
  d.rundoc('NOTEPAD', 'A.TXT'); d.button(2);
  must([note(d).mode, d.asked()], [1, true], 'unnamed: Save As');
  d.esc();
  noteIs(d, 'new', '', 1, 'Save As given up: kept');
  d.later(); ok(!d.asked(), 'and nothing more happens');
  d.rundoc('NOTEPAD', 'A.TXT'); d.button(2); d.enter();
  noteIs(d, AT, 'A.TXT', 0, 'named in Save As, then loaded');
  must(Buffer.from(d.disk.get('NOTE.TXT') ?? []).toString(), 'new', 'NOTE.TXT holds the old text');
  // Save on an unnamed text, and no file box to be had: nothing stays owed
  d = machine(FILES);
  d.open('NOTEPAD'); d.type('new');
  d.rundoc('NOTEPAD', 'A.TXT'); d.noFileBox(() => d.button(2));
  must([note(d).mode, d.b(N.PEND), d.asked()], [0, 0, false], 'refused: forgotten');
  d.ctl('s'); d.enter();
  noteIs(d, 'new', 'NOTE.TXT', 0, 'a later Save As loads nothing');
};

sections.notepad_busy = () => {
  const d = machine(FILES);
  d.rundoc('NOTEPAD', 'B.TXT');
  d.ctl('o'); d.arm(); must(note(d).mode, 1, 'its file box is up');
  d.rundoc('NOTEPAD', 'A.TXT');
  must(note(d).mode, 1, 'the document waits');
  d.esc();
  noteIs(d, AT, 'A.TXT', 0, 'the box gone: loaded');
  // while its question about changes is up, a newer document: the last one wins
  d.type('x'); d.rundoc('NOTEPAD', 'B.TXT'); must(d.asked(), true, 'asked');
  d.rundoc('NOTEPAD', 'C.ASV');
  d.button(0);
  noteIs(d, 'copy', 'C.ASV', 0, 'the newer one is what is loaded');
  // while Find is up
  d.ctl('w'); d.arm(); d.rundoc('NOTEPAD', 'A.TXT'); d.esc();
  noteIs(d, AT, 'A.TXT', 0, 'after Find');
};

sections.notepad_bad = () => {
  const d = machine({ ...FILES, 'BIG.TXT': Buffer.alloc(9000, 65), 'W.ASV': wri('hello', [1, 1, 1, 1, 1, 1]), 'P.PNT': Buffer.from('PNT1\0\x02\x80\x01\0junk') });
  d.rundoc('NOTEPAD', 'B.TXT'); d.type('x');
  for (const [doc, say] of [['NONE.TXT', 'Not found'], ['BIG.TXT', 'Too big to open (7600)'], ['W.ASV', 'Not a text file'], ['P.PNT', 'Not a text file']]) {
    const before = d.disk.get(doc) && Buffer.from(d.disk.get(doc));
    d.rundoc('NOTEPAD', doc); d.button(0);
    const s = note(d);
    must([d.asked(), s.msg, s.text, s.name, s.dirty], [true, say, 'xbravo', 'B.TXT', 1], doc + ': said, the text stays');
    d.paintOk(doc);
    d.enter(); must([d.asked(), note(d).mode], [false, 0], doc + ': OK');
    ok(!before || before.equals(Buffer.from(d.disk.get(doc))), doc + ': the file is as it was');
  }
  d.ctl('s');
  must(Buffer.from(d.disk.get('B.TXT')).toString(), 'xbravo', 'Save writes the text to its own name');
  ok(!d.disk.get('NONE.TXT'), 'and nothing else');
  d.rundoc('NOTEPAD', 'BIG.TXT'); d.enter();
  noteIs(d, 'xbravo', 'B.TXT', 0, 'clean: a bad file changes nothing');
  // closed: untitled, and Save asks for a name
  const e = machine(FILES);
  e.rundoc('NOTEPAD', 'NONE.TXT');
  must([e.asked(), note(e).name], [true, ''], 'closed, absent: said, untitled');
  e.enter(); e.type('z'); e.ctl('s');
  must(note(e).mode, 1, 'Save asks for a name');
};

// ---- Write ------------------------------------------------------------------------------------------------------------
function writer(files, disk) {
  const d = machine(files, disk);
  docReaders(d, W, () => d.w);
  d.st = () => ({ text: d.text().replace(/\r$/, ''), name: d.str_(W.NAME), dirty: d.b(W.DIRTY), mode: d.b(W.MODE), msg: d.wd(W.MSG) ? d.str_(d.wd(W.MSG)) : '' });
  d.is = (text, name, dirty, what) => { const s = d.st(); must([s.text, s.name, s.dirty, s.mode, d.asked()], [text, name, dirty, 0, false], what); };
  return d;
}
const WF = { 'A.WRI': wri('alpha', [1, 1, 1, 1, 1, 1]), 'B.TXT': Buffer.from('bravo'), 'C.ASV': wri('copy', [1, 1, 1, 1, 1]) };

sections.write = () => {
  let d = writer(WF);
  d.rundoc('WRITE', 'a.wri');
  d.is('alpha', 'A.WRI', 0, 'closed: opened with it');
  d.rundoc('WRITE', 'B.TXT');
  d.is('bravo', 'B.TXT', 0, 'open and clean: loaded');
  d.rundoc('WRITE', 'C.ASV');
  d.is('copy', 'C.ASV', 0, 'a .ASV in Write form');
  d.paintOk('after loading');
  d.rundoc('WRITE', 'B.TXT'); d.type('x');
  d.rundoc('WRITE', 'A.WRI');
  must([d.asked(), d.st().mode], [true, 2], 'changed: asked');
  d.paintOk('the question');
  d.button(1);
  d.is('xbravo', 'B.TXT', 1, 'Cancel keeps it');
  d.later(); ok(!d.asked(), 'and is not asked again');
  d.rundoc('WRITE', 'A.WRI'); d.button(0);
  d.is('alpha', 'A.WRI', 0, "Don't save: loaded");
  d.type('y'); d.rundoc('WRITE', 'B.TXT'); d.button(2);
  d.is('bravo', 'B.TXT', 0, 'Save: saved, then loaded');
  must(unwri(d.disk.get('A.WRI'))?.s, 'yalpha', 'A was saved');
  d = writer(WF);
  d.open('WRITE'); d.type('new');
  d.rundoc('WRITE', 'A.WRI'); d.button(2);
  must([d.st().mode, d.asked()], [1, true], 'unnamed: Save As');
  d.esc();
  d.is('new', '', 1, 'Save As given up: kept');
  d.later(); ok(!d.asked(), 'and nothing more happens');
  d.rundoc('WRITE', 'A.WRI'); d.button(2); d.enter();
  d.is('alpha', 'A.WRI', 0, 'named in Save As, then loaded');
  must(unwri(d.disk.get('DOC.WRI'))?.s, 'new', 'DOC.WRI holds the old text');
  d = writer(WF);
  d.open('WRITE'); d.type('new');
  d.rundoc('WRITE', 'A.WRI'); d.noFileBox(() => d.button(2));
  must([d.st().mode, d.b(W.PEND), d.asked()], [0, 0, false], 'refused: forgotten');
  d.ctl('s'); d.enter();
  d.is('new', 'DOC.WRI', 0, 'a later Save As loads nothing');
};

// Write's own autosave copy asked for while the text it copies is changed: Save empties the copy, which must not be loaded
sections.write_copy = () => {
  const d = writer(WF);
  d.rundoc('WRITE', 'A.WRI'); d.type('x');
  for (let i = 0; i < 100 && !d.disk.get('A.ASV'); i++) d.run(100);
  d.settle();
  must(unwri(d.disk.get('A.ASV'))?.s, 'xalpha', 'the autosave copy');
  d.rundoc('WRITE', 'A.ASV'); must(d.asked(), true, 'asked');
  d.button(2);
  must([d.asked(), d.st().msg, d.st().text, d.st().name, d.st().dirty], [true, 'That copy is empty: text kept', 'xalpha', 'A.WRI', 0], 'saved, the text kept and said');
  d.paintOk('the message');
  d.enter();
  d.is('xalpha', 'A.WRI', 0, 'OK');
  must(unwri(d.disk.get('A.WRI'))?.s, 'xalpha', 'A was saved');
  // a drag's place is forgotten with the drag
  d.poke16w(W.DROPP, 3); d.pokew(W.DRAGON, 4);
  d.rundoc('WRITE', 'B.TXT');
  must([d.wd(W.DROPP), d.b(W.DRAGON)], [0xFFFF, 0], 'DROPP cleared');
};

sections.write_busy = () => {
  const d = writer(WF);
  d.rundoc('WRITE', 'B.TXT');
  d.ctl('o'); d.arm(); must(d.st().mode, 1, 'its file box is up');
  d.rundoc('WRITE', 'A.WRI');
  d.esc();
  d.is('alpha', 'A.WRI', 0, 'the box gone: loaded');
  d.type('x'); d.rundoc('WRITE', 'B.TXT'); d.rundoc('WRITE', 'C.ASV'); d.button(0);
  d.is('copy', 'C.ASV', 0, 'the newer one is what is loaded');
  // a header being typed (the Edit menu's row 14 is Header...)
  const tx = d.peek16(0x6D03 + 2 * 2);
  d.warp(tx + 6, 7); d.buttonDown(); d.buttonUp();
  d.warp(d.peek16(0xE7E6) + 20, 2 * (10 + 8 * 14) + 7); d.turn(); d.buttonDown(); d.buttonUp();
  must(d.st().mode, 8, 'a header being typed');
  d.type('hi'); d.rundoc('WRITE', 'B.TXT');
  must([d.asked(), d.st().mode], [true, 2], 'the header is done with, then asked');
  d.button(1);
  must([d.st().dirty, d.st().name, d.b(W.HDR)], [1, 'C.ASV', 2], 'Cancel: the header is kept');
  d.paintOk('after it');
};

sections.write_bad = () => {
  const liar = wri('abc', [1, 1, 1, 1]); liar[6] = 9;
  const d = writer({ ...WF, 'BIG.ASV': Buffer.alloc(65536, 65), 'BAD.WRI': Buffer.from('nonsense here'), 'LIAR.WRI': liar, 'BIG.TXT': Buffer.from('q'.repeat(32050)), 'P.PNT': Buffer.from('PNT1\0\x02\x80\x01\0junk') });
  d.rundoc('WRITE', 'B.TXT'); d.type('x');
  for (const [doc, say] of [['NONE.WRI', 'Not found'], ['BAD.WRI', 'Not a Write file'], ['LIAR.WRI', 'Not a Write file'], ['BIG.TXT', 'Too big to open'], ['BIG.ASV', 'Too big to open'], ['P.PNT', 'Not a Write file']]) {
    const before = d.disk.get(doc) && Buffer.from(d.disk.get(doc));
    d.rundoc('WRITE', doc); d.button(0);
    const s = d.st();
    must([d.asked(), s.msg, s.text, s.name, s.dirty], [true, say, 'xbravo', 'B.TXT', 1], doc + ': said, the text stays');
    d.enter(); must([d.asked(), d.st().mode], [false, 0], doc + ': OK');
    ok(!before || before.equals(Buffer.from(d.disk.get(doc))), doc + ': the file is as it was');
  }
  d.ctl('s');
  must(Buffer.from(d.disk.get('B.TXT')).toString(), 'xbravo', 'Save writes the text to its own name');
  ok(!d.disk.get('NONE.WRI'), 'and nothing else');
  const e = writer(WF);
  e.rundoc('WRITE', 'NONE.WRI');
  must([e.asked(), e.st().name], [true, ''], 'closed, absent: said, untitled');
  e.enter(); e.type('z'); e.ctl('s');
  must(e.st().mode, 1, 'Save asks for a name');
};

// ---- Paint ------------------------------------------------------------------------------------------------------------
const pnt = (colour) => {
  const byte = colour * 17, pal = Array.from({ length: 48 }, (_, i) => (i < 3 ? 0 : 255));
  return Buffer.from([...Buffer.from('PNT1'), 0, 2, 128, 1, 0, ...pal, ...Array(128).fill(0xAA), 0, 129, byte, 129, byte, ...Array(383).fill(1)]);
};
const A = 12 * 8192, B = 36 * 8192;
function painter(files, disk) {
  const d = machine(files, disk);
  const dot = (x, y) => (d.video.ram[((d.b(P.CURB) & 1) ? B : A) + y * 256 + (x >> 1)] >> (x & 1 ? 0 : 4)) & 15;
  d.st = () => ({ dot: dot(200, 200), name: d.str_(P.NAME), dirty: d.b(P.DIRTY), mode: d.b(P.MODE) });
  d.is = (colour, name, dirty, what) => { const s = d.st(); must([s.dot, s.name, s.dirty, s.mode, d.asked()], [colour, name, dirty, 0, false], what); };
  d.draw = () => { d.click(d.wd(P.VX) + 5, d.wd(P.VY) + 5); d.later(); must([dot(5, 5), d.b(P.DIRTY)], [0, 1], 'drawn on'); };
  d.mark = () => dot(5, 5);
  return d;
}
const PF = { 'A.PNT': pnt(9), 'B.PNT': pnt(12) };

sections.paint = () => {
  let d = painter(PF);
  d.rundoc('PAINT', 'a.pnt');
  d.is(9, 'A.PNT', 0, 'closed: opened with it');
  d.paintOk('loaded');
  d.rundoc('PAINT', 'B.PNT');
  d.is(12, 'B.PNT', 0, 'open and clean: loaded');
  d.ctl('z');
  d.is(12, 'B.PNT', 0, 'Undo does not bring the old picture back under the new name');
  d.draw(); d.rundoc('PAINT', 'A.PNT');
  must([d.asked(), d.st().mode], [true, 3], 'changed: asked');
  d.paintOk('the question');
  d.button(1);
  d.is(12, 'B.PNT', 1, 'Cancel keeps it');
  must(d.mark(), 0, 'and the dot');
  d.later(); ok(!d.asked(), 'and is not asked again');
  d.rundoc('PAINT', 'A.PNT'); d.button(0);
  d.is(9, 'A.PNT', 0, "Don't save: loaded");
  must(d.mark(), 9, 'the dot is gone');
  d.draw(); d.rundoc('PAINT', 'B.PNT'); d.button(2);
  d.is(12, 'B.PNT', 0, 'Save: saved, then loaded');
  ok(!Buffer.from(d.disk.get('A.PNT')).equals(pnt(9)), 'A was saved');
  d = painter(PF);
  d.open('PAINT'); d.draw();
  d.rundoc('PAINT', 'A.PNT'); d.button(2);
  must([d.st().mode, d.asked()], [2, true], 'unnamed: Save As');
  d.esc();
  d.is(15, '', 1, 'Save As given up: kept');
  d.later(); ok(!d.asked(), 'and nothing more happens');
  d.rundoc('PAINT', 'A.PNT'); d.button(2); d.enter();
  d.is(9, 'A.PNT', 0, 'named in Save As, then loaded');
  ok(!!d.disk.get('PICTURE.PNT'), 'PICTURE.PNT saved');
};

sections.paint_busy = () => {
  const d = painter(PF);
  d.rundoc('PAINT', 'B.PNT');
  d.ctl('o'); d.arm(); must(d.st().mode, 1, 'its file box is up');
  d.rundoc('PAINT', 'A.PNT');
  d.esc();
  d.is(9, 'A.PNT', 0, 'the box gone: loaded');
  d.draw(); d.rundoc('PAINT', 'A.PNT'); d.rundoc('PAINT', 'B.PNT'); d.button(0);
  d.is(12, 'B.PNT', 0, 'the newer one is what is loaded');
};

sections.paint_bad = () => {
  const cut = pnt(3).subarray(0, 189);
  const d = painter({ ...PF, 'T.PNT': Buffer.from('not a picture at all'), 'CUT.PNT': cut });
  d.rundoc('PAINT', 'B.PNT'); d.draw();
  for (const doc of ['NONE.PNT', 'T.PNT']) {
    d.rundoc('PAINT', doc); d.button(0);
    const s = d.st();
    must([d.asked(), s.mode, s.dot, s.name, s.dirty, d.mark()], [true, 6, 12, 'B.PNT', 1, 0], doc + ': said, the picture stays');
    d.enter(); must(d.st().mode, 0, doc + ': OK');
  }
  d.rundoc('PAINT', 'CUT.PNT'); d.button(0);
  must([d.asked(), d.st().mode, d.st().name], [true, 6, ''], 'a cut file: said, and no name');
  d.enter(); d.ctl('s');
  must(d.st().mode, 2, 'Save asks for a name');
  d.esc();
  must(Buffer.from(d.disk.get('CUT.PNT')).equals(cut), true, 'the cut file is as it was');
  must(Buffer.from(d.disk.get('B.PNT')).equals(pnt(12)), true, 'and B');
};

runSections();
