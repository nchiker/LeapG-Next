// "Return to desktop" (docs/MENUS.md): the window hidden, its program kept.   node tools/build-desk.mjs && node tests/hide.mjs
// Environment: ONLY=kernel,quiet,asks,again,restart,full; PLANT=1: every section must fail.
import { boot, createMemoryDisk, diskOf, assemble, read, ok, eq, sections, runSections, sym, Stop, PLANT, current, MENU, MN, MX0, DLG, PEND, PROGS, WINS, NWIN } from './harness.mjs';

const HIDE = assemble('HIDE', 'tests/fixtures/hide.asm'), STATIC = assemble('STATIC', 'tests/fixtures/static.asm');
const SEVEN = assemble('API7', 'tests/fixtures/api7.asm');
const COUNTER = read('build/testlgp/COUNTER.LGP'), NOTEPAD = read('build/lgp/NOTEPAD.LGP'), FILES = read('build/lgp/FILES.LGP');
const NTITLE = 0x6D01, BARX = 0x6D03, IDLE = sym.get('IDLE'), RUNDOC = 0x202, NAMES = 0x6C40;
const planted = new Set();
const must = (got, want, what) => eq(got, PLANT && !planted.has(current()) && planted.add(current()) ? [want, 'planted'] : want, what);

function machine(disk = createMemoryDisk(), opts) {
  const d = boot(disk, opts);
  const state = (w) => d.peek(WINS + 16 * w + 9);                    // 0 closed, 1 shown, 2 hidden
  const title = (i) => d.peek16(BARX + 2 * i) + 6;
  const open = (i) => { d.warp(title(i), 7); d.buttonDown(); d.buttonUp(); };
  const rowAt = (r) => [d.peek16(MX0) + 20, 2 * (10 + 8 * r) + 7];
  const choose = (r) => { d.warp(...rowAt(r)); d.turn(); d.buttonDown(); d.buttonUp(); };
  const labels = () => Array.from({ length: d.peek(MN) }, (_, r) => { const a = 0xF080 + 4 * r; return String.fromCharCode(...d.bytes(d.peek16(a), d.peek(a + 2))); });
  const away = () => { if (d.peek(MENU)) { d.warp(2, 366); d.buttonDown(); d.buttonUp(); } };
  const view = () => { open(d.peek(NTITLE) - 1); const l = labels(); away(); return l; };
  const show = (name) => { open(d.peek(NTITLE) - 1); const r = labels().indexOf(name); if (r < 0) throw new Stop('View has no ' + name); choose(r); };
  // the first menu's last row, the kernel's File or a program's own
  const hide = () => { open(1); const n = d.peek(MN); if (labels()[n - 1] !== 'Return to desktop') throw new Stop('no row: ' + labels()); choose(n - 1); };
  const idle = (n = 130) => { d.run(n); d.settle(); };
  return Object.assign(d, { state, open, rowAt, choose, labels, away, view, show, hide, idle });
}
const same = (a, b) => a.length === b.length && a.every((v, i) => v === b[i]);
const sprites = (d) => Array.from({ length: 62 }, (_, i) => i + 2).filter((n) => d.video.sprite(n, true)[5] & 1);

// the kernel's File menu, over the two counters of the tests' own set
sections.kernel = () => {
  const d = machine();
  d.open(1); must(d.labels(), ['Close window', 'Return to desktop'], 'File'); d.away();
  d.press(['z']);
  const keys = d.word(0, 0);
  d.hide();
  must([d.order(), d.state(0)], [[1], 2], 'the front window hidden');
  d.paintOk('after hiding');
  const secs = d.word(0, 2);
  d.idle(200);
  ok(d.word(0, 2) > secs, 'it still gets its seconds');
  d.press(['z']); must([d.word(0, 0), d.word(1, 0)], [keys, 1], 'keys go to the window in front');
  d.paintOk('a hidden window draws nothing');
  must(d.view(), ['Desk colour', 'Second Counter', '', 'Counter'], 'View: the hidden one under a line');
  d.open(2); d.choose(2); d.away(); must(d.order(), [1], 'the line does nothing');
  d.show('Counter');
  must([d.order(), d.state(0), d.word(0, 0)], [[0, 1], 1, keys], 'brought back with its count');
  d.paintOk('back');
  d.hide(); d.hide();
  must([d.order(), d.peek(NTITLE)], [[], 2], 'all hidden: Leap View');
  d.paintOk('the empty desk');
  must(d.view(), ['Desk colour', 'Counter', 'Second Counter'], 'View lists them, no line');
  d.press(['x']); must([d.state(0), d.state(1)], [2, 2], 'x closes nothing hidden');
  d.press(['2']); must([d.order(), d.state(1)], [[1], 1], 'the key 2 brings its window back'); d.paintOk('by the key');
  d.show('Counter'); must(d.order(), [0, 1], 'and View the other');
};

// a hidden program draws nothing and shows no sprite, and goes on being run
sections.quiet = () => {
  const d = machine(diskOf({ HIDE }));
  d.press(['x']); d.press(['x']);
  const { HIDE: w } = d.load(['HIDE']);
  d.idle();
  must(sprites(d), [2], 'in front: its sprite');
  d.hide(); d.idle(10);
  must([d.state(w), sprites(d)], [2, []], 'hidden: no sprite');
  const before = d.picture(), ticks = d.word(w, 0), draws = d.word(w, 4);
  d.idle(200);
  ok(d.word(w, 0) > ticks, 'its tick goes on');
  must([d.word(w, 4), same(d.picture(), before), sprites(d)], [draws, true, []], 'nothing drawn, nothing changed');
  d.paintOk('hidden');
  d.show('Hider'); d.idle();
  must([d.order(), sprites(d)], [[w], [2]], 'back, with its sprite');
  d.paintOk('back');
  // a program with menus of its own: the row is the last of its first menu
  const e = machine(diskOf({ A: SEVEN }));
  e.press(['x']); e.press(['x']);
  const { A } = e.load(['A']);
  e.open(1); must(e.labels().slice(-3), ['', 'Close window', 'Return to desktop'], 'its first menu ends so'); e.away();
  e.hide();
  must([e.order(), e.state(A), e.peek(NTITLE)], [[], 2, 2], 'hidden: the bar is the kernel\'s');
  e.paintOk('API 7 hidden');
  e.show(e.title(A));
  must([e.order(), e.peek(NTITLE)], [[A], 5], 'back, with its menus');
  e.paintOk('API 7 back');
};

// a box it asks for, and K_CLOSE, from behind the desk
sections.asks = () => {
  for (const alone of [false, true]) {
    const d = machine(diskOf({ HIDE, A: STATIC }));
    d.press(['x']); d.press(['x']);
    const at = d.load(['A', 'HIDE']), w = at.HIDE;
    const ask = (v) => { d.memory.ram[d.peek(PROGS + 16 * w + 2) * 8192 + 2] = v; d.idle(); };
    d.hide();
    if (alone) { d.hide(); must(d.order(), [], 'nothing shown'); }
    d.memory.ram[d.peek(PROGS + 16 * w + 2) * 8192 + 2] = 1;
    d.run(130);
    must([d.peek(DLG), d.order()[0], d.state(w)], [3, w, 1], 'a box: the window comes back with it');
    d.arm(); d.press(['\n']); d.settle();
    d.paintOk('answered');
    d.hide(); ask(2);
    must([d.order().includes(w), d.state(w), d.peek(PROGS + 16 * w + 3)], [false, 0, 0], 'K_CLOSE while hidden closes it');
    d.paintOk('closed');
  }
};

// asked for again, it is shown, not loaded again
sections.again = () => {
  const disk = diskOf({ COUNTER, FILES, NOTEPAD });
  disk.put('A.TXT', Buffer.from('alpha'));
  const d = machine(disk);
  d.press(['x']); d.press(['x']);
  const { COUNTER: c } = d.load(['COUNTER']);
  d.press(['z']); d.press(['z']);
  d.hide();
  d.load(['COUNTER']);
  must([d.order(), d.word(c, 0), d.title(c)], [[c], 2, 'Counter'], 'from Programs: the same one, its count kept');
  d.paintOk('from Programs');
  // "Programs" itself, by CAPS SHIFT + O and by the key 3
  d.press(['x']); d.press(['3']); d.hide(); must(d.state(2), 2, '"Programs" hidden');
  d.press(['^', 'o']); must([d.order(), d.state(2)], [[2], 1], 'CAPS SHIFT + O');
  d.hide(); d.press(['3']); must(d.order(), [2], 'the key 3');
  d.press(['x']);
  // Files by the Card icon
  const card = () => { for (let i = 0; i < 2; i++) d.click(464, 62); for (let i = 0; i < 40; i++) d.turn(); d.settle(); };
  card(); const f = d.order()[0];
  d.hide(); card();
  must([d.order(), d.state(f)], [[f], 1], 'the Card icon');
  d.paintOk('Files back');
  d.press(['x']);
  // a document for a hidden Notepad
  const { NOTEPAD: n } = d.load(['NOTEPAD']);
  d.hide(); must(d.state(n), 2, 'Notepad hidden');
  const s = d.state_ ?? d.m.cpu.state;
  [['NOTEPAD', NAMES], ['A.TXT', NAMES + 16]].forEach(([t, at]) => [...t, '\0'].forEach((ch, i) => d.poke(at + i, ch.charCodeAt(0))));
  const idleSP = s.sp, sp = (idleSP - 2) & 0xFFFF;
  d.poke(sp, IDLE & 255); d.poke(sp + 1, IDLE >> 8);
  Object.assign(s, { h: NAMES >> 8, l: NAMES & 255, d: NAMES >> 8, e: (NAMES + 16) & 255, sp, pc: RUNDOC, halted: 0, prefix: 0 });
  for (let i = 0; !(s.pc === IDLE && s.sp === idleSP); i++) { if (i > 1e7) throw new Stop('K_RUNDOC did not return'); d.m.stepInstruction(); }
  d.idle(250);
  must([d.order()[0], d.state(n), d.peek(PEND)], [n, 1, 0], 'a document: shown');
  d.paintOk('with its document');
};

// after a start: a hidden loaded program is loaded and hidden; a hidden built-in is just closed
sections.restart = () => {
  const disk = diskOf({ COUNTER, A: STATIC });
  const d = machine(disk);
  const at = d.load(['A', 'COUNTER']);
  d.hide();                                                          // Counter (the card's)
  d.press(['1']); d.hide();                                          // and the built-in one
  const c = at.COUNTER, shown = d.order(), geom = d.geom(c);
  must([d.state(c), d.state(0)], [2, 2], 'a loaded one and a built-in hidden');
  d.idle(400);
  const cfg = disk.get('LEAPG.CFG');
  const e = machine(createMemoryDisk({ 'COUNTER.LGP': COUNTER, 'A.LGP': STATIC, 'LEAPG.CFG': cfg }));
  const c2 = Array.from({ length: NWIN }, (_, w) => w).filter((w) => e.state(w) === 2);
  must(c2.map((w) => e.title(w)), ['Counter'], 'hidden after the start');
  must([e.order().map((w) => e.title(w)), e.state(0), e.geom(c2[0])], [shown.map((w) => d.title(w)), 0, geom], 'the rest as it was');
  e.paintOk('after the start');
  e.show('Counter'); e.paintOk('and shown');
  must(e.order()[0], c2[0], 'View brings it back');
};

// every window hidden, and most of them
sections.full = () => {
  const files = {};
  for (let i = 0; i < 11; i++) files['W' + String(i).padStart(2, '0')] = STATIC;
  const d = machine(diskOf(files));
  d.load(Object.keys(files), { keepList: true });
  d.press(['3']);                                                    // (already in front)
  eq(d.order().length, NWIN, 'fourteen windows');
  for (let i = 0; i < NWIN - 1; i++) d.hide();
  d.open(2); must([d.peek(MN), d.labels()[2]], [NWIN + 2, ''], 'one shown: the rest under a line');
  d.choose(NWIN + 1); must(d.order().length, 2, 'the last row'); d.paintOk('the last row');
  d.hide(); d.hide();
  d.open(1); must(d.peek(MN), NWIN + 1, 'all hidden'); d.away();
  d.paintOk('all hidden');
};

runSections();
