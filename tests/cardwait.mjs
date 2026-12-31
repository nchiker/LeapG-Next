// A card that takes its time (src/card.asm): typing while it is written, a long save, the settings tried again.
//   node tools/build-desk.mjs && node tests/cardwait.mjs
// Environment: ONLY=typed,capitals,chords,long,dead,settings,released,spent,behind,silent,refused,again,held  PLANT=1: every section must fail.
import { createMemoryDisk } from '../vendor/hw-core/core/storage-part.js';
import { boot, read, ok, eq, sections, runSections, PLANT, sym } from './harness.mjs';
import { unwri } from './writedoc.mjs';

const { PENDING } = await import('../vendor/hw-core/core/storage-part.js');
const KQN = 0xF0F0, DIRTY = 0xF075, THEME = 0xF077, MSG = 0xE716;
const LGP = { 'WRITE.LGP': read('build/lgp/WRITE.LGP'), 'NOTEPAD.LGP': read('build/lgp/NOTEPAD.LGP') };
const KREJ = 0xE727, CWLIM = 0xF0F3, RNAME = 0xE5F5, PEND = 0xE700, TSEEN = 0xF062;

// Write open, on a disk whose writing can be made to say nothing
function writer(extra = {}) {
  const disk = createMemoryDisk({ ...LGP, ...extra });
  const put = disk.write.bind(disk);
  disk.hang = false; disk.waiting = false;
  disk.write = (...a) => { if (disk.hang) { disk.waiting = true; return PENDING; } return put(...a); };
  const d = boot(disk);
  d.load(['WRITE'], { keepList: true });
  d.run(600); d.settle();                                   // the settings are saved: the next write held is Write's
  d.disk = disk;
  d.tap = (keys) => { d.down(keys); d.run(8); d.up(keys); d.run(8); };
  d.type = (s) => { for (const c of s) d.press([c]); };
  d.text = (name = 'UNTITLED.ASV') => unwri(d.disk.get(name))?.s;
  // type, then let the autosave start on a silent card
  d.stuck = (s) => {
    d.type(s); d.settle(); disk.hang = true;
    for (let n = 0; !disk.waiting; n++) { if (n > 60) throw new Error('no autosave'); d.run(60); }
  };
  d.ctrl = (on) => { if (on) d.nk[2] |= 2; else d.nk[2] &= ~2; };       // right Ctrl
  // two keys, the modifier first down and first up
  d.roll = (mod, k) => {
    if (mod === 'ctrl') d.ctrl(true); else d.down([mod]);
    d.run(4); d.down([k]); d.run(8);
    if (mod === 'ctrl') d.ctrl(false); else d.up([mod]);
    d.run(6); d.up([k]); d.run(8);
  };
  // Notepad over Write (as K_RUN asks for it)
  d.notepad = () => {
    [...'NOTEPAD\0'].forEach((c, i) => d.poke(RNAME + i, c.charCodeAt(0))); d.poke(PEND, 1); d.settle(); d.settle();
  };
  d.go = () => { disk.hang = false; d.run(240); d.settle(); d.run(120); d.settle(); };
  d.copy = () => { d.run(1300); d.settle(); return d.text(); };
  return d;
}

sections.typed = () => {
  const d = writer();
  d.stuck('abc');
  for (const k of 'hello') d.tap([k]);
  d.tap([' ']); d.tap(['l']); d.tap(['l']);
  d.go();
  eq(d.copy(), PLANT ? 'abc' : 'abchello ll', 'what was typed while the card was written');
};

sections.capitals = () => {
  const d = writer();
  d.stuck('abc');
  d.tap(['^', 'q']); d.tap(['\n']); d.tap(['x']); d.tap(['y']);
  d.nk[1] |= 4; d.run(8); d.nk[1] &= ~4; d.run(8);          // Backspace
  d.down(['^', '0']); d.run(8); d.up(['^', '0']); d.run(8);  // Delete (a backspace too in Write)
  d.go();
  eq(d.copy(), PLANT ? 'abc' : 'abcQ\r', 'a capital, Enter, Backspace, Delete');
};

// shortcuts and BREAK are not typing
sections.chords = () => {
  const d = writer();
  d.stuck('abc');
  d.nk[2] |= 2; d.tap(['a']); d.nk[2] &= ~2;                // right Ctrl + A
  d.tap(['^', ' ']); d.tap(['^', '5']);
  eq(d.peek(KQN), PLANT ? 1 : 0, 'nothing put by');
  d.go();
  eq(d.copy(), 'abc', 'the text as it was');
};

// a save that takes 20 s is waited for
sections.long = () => {
  const d = writer();
  d.type('abc'); d.settle();
  d.disk.hang = true;
  d.nk[2] |= 2; d.down(['s']); d.run(8); d.up(['s']); d.nk[2] &= ~2; d.run(30); d.settle();
  for (const c of 'long') d.press([c]);
  d.down(['\n']); d.run(8); d.up(['\n']);
  d.run(1200);
  eq(d.disk.waiting, true, 'it was writing');
  d.go();
  eq(d.text('LONG.WRI'), PLANT ? undefined : 'abc', 'saved after 20 s');
};

// for ever is still given up
sections.dead = () => {
  const d = writer();
  d.stuck('abc');
  const t0 = d.peek16(0xE044);
  d.run(3400); d.settle();
  eq(d.peek16(MSG) !== 0 || d.text() !== undefined, false, 'still waiting after 57 s');
  d.run(400); d.settle();
  eq(d.text() ?? '', PLANT ? 'abc' : '', 'then given up');
  ok(t0 !== d.peek16(0xE044), 'and the machine goes on');
  d.go();
  eq(d.copy(), 'abc', 'the next copy is made');
};

// the settings: not saved (no card), so tried again in a minute, not every few seconds
sections.settings = () => {
  const disk = createMemoryDisk();
  let opens = 0;
  const open = disk.open.bind(disk);
  disk.open = (name, mode, now) => { if (name === 'LEAPG.CFG' && mode !== 'read') opens++; return open(name, mode, now); };
  disk.setReadOnly(true);
  const d = boot(disk);
  d.press(['^', 'c']);
  const theme = d.peek(THEME);
  d.run(600); d.settle();
  eq(disk.names(), [], 'not saved');
  ok(d.peek(DIRTY) > 30, `still to be saved, later (${d.peek(DIRTY)} s)`);
  disk.setReadOnly(false);
  d.run(60 * 62); d.settle();
  eq(disk.get('LEAPG.CFG')?.[3], PLANT ? 99 : theme, 'saved when the card can');
  eq(d.peek(DIRTY), 0, 'and no more');
};

// a chord given up in a wait, its modifier let go first: the key left down is not typing
sections.released = () => {
  for (const [mod, k, what] of [['ctrl', 's', 'right Ctrl+S'], ['$', 's', 'SYMBOL SHIFT + s'], ['$', 'a', 'SYMBOL SHIFT + a key with no sign'],
    ['^', '5', 'CAPS SHIFT + 5'], ['^', ' ', 'BREAK']]) {
    const d = writer();
    d.stuck('abc');
    d.roll(mod, k);
    d.go();
    eq(d.copy(), PLANT ? 'abcx' : 'abc', what);
  }
  const d = writer();                                       // all selected, Ctrl+C: the c must not replace the text
  d.type('abc'); d.settle();
  d.ctrl(true); d.down(['a']); d.run(8); d.up(['a']); d.ctrl(false); d.run(8); d.settle();
  d.disk.hang = true; for (let n = 0; !d.disk.waiting && n < 60; n++) d.run(60);
  d.roll('ctrl', 'c');
  d.go();
  eq(d.copy(), PLANT ? 'c' : 'abc', 'Ctrl+C over a selection');
};

// the key of a chord given up is typing again once all has been up, in a wait or after it
sections.spent = () => {
  const d = writer();
  d.stuck('abc');
  d.ctrl(true); d.run(4); d.down(['s']); d.run(8);
  d.disk.hang = false; d.run(240); d.settle();              // still held when the wait ends: it acts
  eq(d.peek(0xE520) >= 3, !PLANT, 'the chord held over the wait\'s end opens Save As');
  d.ctrl(false); d.up(['s']); d.run(8); d.down(['^', ' ']); d.run(8); d.up(['^', ' ']); d.run(30); d.settle();
  eq(d.copy(), 'abc', 'nothing typed');
  d.disk.waiting = false; d.disk.hang = false;
  d.press(['s']);
  eq(d.copy(), PLANT ? 'abc' : 'abcs', 's typed afterwards');
  d.poke(KREJ, 'q'.charCodeAt(0)); d.run(8); d.down(['q']); d.run(8); d.up(['q']); d.run(8); d.settle();
  eq(d.peek(KREJ), 0, 'cleared by the loop when all is up');
  // the loop's own side: a chord's key still marked when the modifier has gone types nothing
  d.down(['^']); d.run(8); d.poke(KREJ, 'w'.charCodeAt(0)); d.up(['^']); d.down(['w']); d.run(8); d.up(['w']); d.run(8); d.settle();
  eq(d.copy(), PLANT ? 'abcsqw' : 'abcsq', 'a spent key');
};

// BREAK held while a program behind is at the card: its call fails, it is not unloaded
sections.behind = () => {
  const d = writer();
  d.type('abc'); d.settle();
  d.notepad();
  d.run(300); d.settle();                                   // the settings first
  const w = d.order()[1];
  d.disk.hang = true;
  for (let n = 0; !d.disk.waiting; n++) { if (n > 60) throw new Error('no autosave'); d.run(60); }
  d.down(['^', ' ']); d.run(90); d.up(['^', ' ']); d.run(30);
  eq(d.peek(0xF072), 0, 'its call came back, the card still silent');
  d.go();
  eq(d.order().includes(w), !PLANT, 'Write is still open');
  if (!d.order().includes(w)) return;
  d.warp(d.geom(w).x + 60, 2 * d.geom(w).y + 6); d.buttonDown(); d.buttonUp();
  eq(d.order()[0], w, 'raised');
  eq(d.copy(), 'abc', 'and has its text');
};

// ...and a long hold closes nothing else: not the program in front, which is called in the same turn
sections.behindheld = () => {
  const d = writer({ 'PAINT.LGP': read('build/lgp/PAINT.LGP') });
  d.type('abc'); d.settle();
  const write = d.order()[0];
  [...'PAINT\0'].forEach((c, i) => d.poke(RNAME + i, c.charCodeAt(0))); d.poke(PEND, 1); d.settle(); d.settle();
  const paint = d.order()[0];
  eq([paint !== write, d.order().includes(write)], [true, true], 'Paint is in front, Write behind');
  d.run(300); d.settle();
  const open = d.order().slice().sort();
  d.disk.hang = true;
  for (let n = 0; !d.disk.waiting; n++) { if (n > 60) throw new Error('no autosave'); d.run(60); }
  d.down(['^', ' ']); d.run(200); d.up(['^', ' ']); d.run(30);
  d.go();
  eq(d.order().slice().sort(), PLANT ? [] : open, 'every window is still open');
};

// the settings on a silent card: 13 s, not a minute
sections.silent = () => {
  const disk = createMemoryDisk();
  const d = boot(disk);
  d.run(300); d.settle();
  disk.write = () => PENDING;
  d.down(['^', 'c']); d.run(4); d.up(['^', 'c']);
  let max = 0;
  for (let k = 0; k < 600 && max < 900; k++) {
    const t = d.peek(TSEEN); let n = 0;
    while (d.peek(TSEEN) === t && n < 6000) { d.run(1); n++; }
    max = Math.max(max, n);
  }
  ok(max > 600 && max < (PLANT ? 600 : 900), `the loop stood still ${max} frames`);
};

// an open for writing refused at once: the limit is the reading one again
sections.refused = () => {
  const d = writer();
  d.type('abc'); d.settle();
  d.disk.setReadOnly(true);
  d.run(1300); d.settle();
  eq(d.peek(CWLIM), PLANT ? 14 : 3, 'CWLIM');
};

// a failed copy, then a good Save (and New): copies are made from behind again
sections.again = () => {
  for (const what of ['save', 'new']) {
    const d = writer();
    d.type('abc'); d.settle();
    d.disk.setReadOnly(true); d.run(1300); d.settle();
    d.disk.setReadOnly(false);
    d.ctrl(true); d.press(['s']); d.ctrl(false); d.settle();
    d.type('doc'); d.press(['\n']); d.settle();
    ok(d.disk.names().includes('DOC.WRI'), 'saved');
    if (what === 'new') { d.ctrl(true); d.press(['n']); d.ctrl(false); d.settle(); }
    d.type('z'); d.settle();
    d.notepad();
    d.run(1500); d.settle(); d.run(120); d.settle();
    const name = what === 'new' ? 'UNTITLED.ASV' : 'DOC.ASV';
    eq(d.text(name), PLANT ? undefined : what === 'new' ? 'z' : 'abcz', `${what}: copied from behind`);
  }
};

// no copy while the pointer's button is down
sections.held = () => {
  const d = writer();
  d.type('abc'); d.settle();
  d.notepad();
  d.warp(20, 360); d.buttonDown();
  d.run(2400);
  eq(d.disk.names().includes('UNTITLED.ASV'), !!PLANT, 'not while held');
  d.buttonUp(); d.run(300); d.settle();
  eq(d.text(), 'abc', 'once let go');
};

runSections();
