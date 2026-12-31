// The set as the card gets it (docs/MENUS.md): no built-in windows but "Programs"; a settings file written by a set that
// had Counter and Harbour built in still loads.   node tools/build-desk.mjs && node tests/cardset.mjs
// Environment: ONLY=fresh,older,harbour; PLANT=1: every section must fail.
import { boot, sections, runSections, createMemoryDisk, read, eq, PLANT, MN, WINS, NWIN } from './harness.mjs';

const COUNTER = read('build/testlgp/COUNTER.LGP'), HARBOUR = read('build/lgp/HARBOUR.LGP');
const NTITLE = 0x6D01;
const labels = (d) => Array.from({ length: d.peek(MN) }, (_, r) => { const a = 0xF080 + 4 * r; return String.fromCharCode(...d.bytes(d.peek16(a), d.peek(a + 2))); });
const height = (d, w) => d.peek(WINS + 16 * w + 3);
const open = (d, x) => { d.warp(x, 7); d.buttonDown(); d.buttonUp(); };
const away = (d) => { d.warp(2, 366); d.buttonDown(); d.buttonUp(); };
const saved = (d) => { d.run(400); d.settle(); return d.disk.get('LEAPG.CFG'); };
const card = (files) => boot(createMemoryDisk(files), { card: true });

sections.fresh = () => {
  const d = card({});
  eq([d.order(), d.peek(NTITLE)], [PLANT ? [0] : [], 2], 'nothing open: Leap View');
  eq([height(d, 0), height(d, 1)], [0, 0], 'the two places are empty');
  for (const k of ['1', '2', 'x']) { d.press([k]); eq(d.order(), [], 'the key ' + k + ' opens nothing'); }
  d.paintOk('the empty desk');
  open(d, 22); eq(labels(d), ['Programs...', '', 'Return to board menu'], 'the Leap menu'); away(d);
  d.press(['3']); eq(d.order(), [2], '"Programs" opens'); d.paintOk('Programs');
  for (let w = 3; w < NWIN; w++) if (height(d, w)) eq(w, -1, 'no other window');
};

// a file as a set with the two built in wrote it: here by the tests' own set, which still has two counters there
sections.older = () => {
  for (const [what, shut] of [['the built-ins open', []], ['the built-ins closed', ['x', 'x']]]) {
    const t = boot(createMemoryDisk({ 'COUNTER.LGP': COUNTER }));
    t.load(['COUNTER']);
    if (shut.length) { t.press(['3']); t.press(['x']); t.press(['x']); t.press(['x']); t.press(['3']); t.load(['COUNTER']); }
    const cfg = saved(t);
    eq(!!cfg, true, what + ': the old file');
    const d = card({ 'COUNTER.LGP': COUNTER, 'LEAPG.CFG': cfg });
    eq([d.order()[0], d.order().includes(0), d.order().includes(1)], [PLANT ? 0 : 3, false, false], what + ': the card\'s counter back, no built-in');
    eq([height(d, 0), height(d, 1), d.peek16(0xE716)], [0, 0, 0], what + ': places empty, nothing said');
    d.paintOk(what);
    d.press(['^', '8'], 6);                                         // a change: the file is written again
    const next = saved(d);
    const e = card({ 'COUNTER.LGP': COUNTER, 'LEAPG.CFG': next });
    eq([e.order(), e.geom(3)], [d.order(), d.geom(3)], what + ': written again, it loads');
  }
};

sections.harbour = () => {
  const d = card({ 'HARBOUR.LGP': HARBOUR });
  d.load(['HARBOUR']);
  eq(d.title(3), PLANT ? 'Counter' : 'Harbour', 'opened from Programs');
  d.paintOk('Harbour');
  const e = card({ 'HARBOUR.LGP': HARBOUR, 'LEAPG.CFG': saved(d) });
  eq([e.order(), e.title(3)], [[3], 'Harbour'], 'and back after a start');
  e.paintOk('back');
};

runSections();
