// A card that takes its time (src/card.asm): typing while it is written, a long save, the settings tried again.
//   node tools/build-desk.mjs && node tests/cardwait.mjs
// Environment: ONLY=typed,capitals,chords,long,dead,settings  PLANT=1: every section must fail.
import { createMemoryDisk } from '../vendor/hw-core/core/storage-part.js';
import { boot, read, ok, eq, sections, runSections, PLANT, sym } from './harness.mjs';
import { unwri } from './writedoc.mjs';

const { PENDING } = await import('../vendor/hw-core/core/storage-part.js');
const KQN = 0xF0F0, DIRTY = 0xF075, THEME = 0xF077, MSG = 0xE716;
const LGP = { 'WRITE.LGP': read('build/lgp/WRITE.LGP') };

// Write open, on a disk whose writing can be made to say nothing
function writer() {
  const disk = createMemoryDisk(LGP);
  const put = disk.write.bind(disk);
  disk.hang = false; disk.waiting = false;
  disk.write = (...a) => { if (disk.hang) { disk.waiting = true; return PENDING; } return put(...a); };
  const d = boot(disk);
  d.load(['WRITE'], { keepList: true });
  d.disk = disk;
  d.tap = (keys) => { d.down(keys); d.run(8); d.up(keys); d.run(8); };
  d.type = (s) => { for (const c of s) d.press([c]); };
  d.text = (name = 'UNTITLED.ASV') => unwri(d.disk.get(name))?.s;
  // type, then let the autosave start on a silent card
  d.stuck = (s) => {
    d.type(s); d.settle(); disk.hang = true;
    for (let n = 0; !disk.waiting; n++) { if (n > 60) throw new Error('no autosave'); d.run(60); }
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

runSections();
