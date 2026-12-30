// The chip audit's kernel calls (docs/CHIP_AUDIT.md): K_SCROLL (API 13) and the editors that use it, G_IMAGE by DMA, a
// menu closed by copying back what it covered. Pictures against K_PAINTALL, pixels against memory.
//   node tools/build-desk.mjs && node tests/chip.mjs        ONLY=section,...   PLANT=1: every section must fail
import { boot, diskOf, read, ok, eq, sections, runSections, PLANT, current, sym, ZLIST, MENU } from './harness.mjs';

const LGP = Object.fromEntries(['NOTEPAD', 'WRITE'].map((n) => [n, read(`build/lgp/${n}.LGP`)]));
const NK = { up: 2, down: 3, del: 10, pgup: 12, pgdn: 13, ctrl: 17 };
const PWHO = 0xF074, DCNT = 0xF009, DLIST = 0xF010, MSG = 0xE716, IDLE = sym.get('IDLE');
const planted = new Set();
const plant = () => PLANT && !planted.has(current()) && !!planted.add(current());

const words = 'alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu'.split(' ');
const mixed = (() => { let s = 7; const r = (n) => { s = (s * 75 + 74) % 65537; return s % n; };
  return Array.from({ length: 60 }, (_, i) => (i % 9 === 4 ? '' : i + ' ' + Array.from({ length: r(14) }, () => words[r(12)]).join(' '))).join('\n'); })();
// rows that are alike at other places: a block moved wrongly shows
const alike = Array.from({ length: 70 }, (_, i) => ['', 'same line', '', '', 'other', 'same line', ''][i % 7]).join('\n');

function editor(prog, text) {
  const disk = diskOf({ [prog]: LGP[prog] });
  disk.put('T.TXT', Buffer.from(text));
  const d = boot(disk, { seed: 3 });
  d.press(['x']); d.press(['x']);
  d.m.added.mouse.plug(); d.run(3); d.settle();
  d.load([prog], { keepList: true });
  const nk = d.m.keyboard.newKeys;
  d.nkp = (name, caps) => { const n = NK[name]; if (caps) d.down(['^']); nk[n >> 3] |= 1 << (n & 7); d.turn(); d.turn(); nk[n >> 3] &= ~(1 << (n & 7)); if (caps) d.up(['^']); d.settle(); };
  d.ctl = (c) => { nk[2] |= 2; d.press([c]); nk[2] &= ~2; d.settle(); };
  d.ctl('o'); d.arm(); d.press(['t']);
  if (prog === 'WRITE') for (const k of [['$', 'm'], ['t'], ['x'], ['t']]) d.press(k);
  d.press(['\n']); d.settle();
  ok(d.word(d.order()[0], prog === 'WRITE' ? 0x1000 : 0) > 100, `${prog}: the text is loaded`);
  // a routine of the kernel called from rest
  d.call = (name, regs = {}) => {
    const st = d.state, sp0 = st.sp;
    st.sp = (sp0 - 2) & 0xFFFF; d.poke16(st.sp, IDLE);
    Object.assign(st, regs); st.pc = sym.get(name); st.halted = 0;
    for (let n = 0; !(st.pc === IDLE && st.sp === sp0); n++) { if (n > 2e6) throw new Error(name + ' did not return'); d.m.stepInstruction(); }
    return st.f & 1;
  };
  return d;
}
// how often the kernel's K_SCROLL did its work while fn ran
function scrolls(d, fn) {
  const at = sym.get('K_SCROLL'), step = d.m.stepInstruction.bind(d.m), frame = d.m.runFrame.bind(d.m);
  let calls = 0;
  d.m.stepInstruction = () => { if (d.state.pc === at) calls++; return step(); };
  d.m.runFrame = () => { const end = d.m.bus.ticks + 470400; while (d.m.bus.ticks < end) d.m.stepInstruction(); };
  fn();
  d.m.stepInstruction = step; d.m.runFrame = frame;
  return calls;
}

function scrolling(prog, text) {
  const d = editor(prog, text);
  const rep = (n, f) => { for (let i = 0; i < n; i++) { f(); if (!d.paintOk(`${prog} step ${i}`)) return false; } return true; };
  const moved = scrolls(d, () => {
    rep(26, () => d.nkp('down'));
    rep(26, () => d.nkp('up'));
    rep(3, () => d.nkp('pgdn'));
    rep(6, () => d.nkp('up'));
    rep(3, () => d.press(['\n']));
    rep(3, () => d.nkp('del'));
    rep(14, () => d.nkp('down'));
    rep(2, () => d.press(['\n']));
    rep(4, () => d.nkp('del'));
    rep(22, () => d.nkp('down', true));
    rep(1, () => d.press(['z']));
    rep(1, () => d.ctl('z'));
    if (prog === 'WRITE') { rep(1, () => { d.nkp('down', true); d.nkp('down', true); d.ctl('g'); d.ctl('g'); }); rep(20, () => d.nkp('down')); rep(20, () => d.nkp('up')); }
  });
  ok(moved > (plant() ? 1e9 : 20), `${prog}: the chip moved rows ${moved} times`);
}
sections.notepad = () => scrolling('NOTEPAD', mixed);
sections.notepad_alike = () => scrolling('NOTEPAD', alike);
sections.write = () => scrolling('WRITE', mixed);
sections.write_alike = () => scrolling('WRITE', alike);

sections.refuse = () => {
  const d = editor('NOTEPAD', mixed), w = d.order()[0], g = d.geom(w);
  const args = (x0, x1, y0, y1, to) => ({ h: x0 >> 8, l: x0 & 255, d: x1 >> 8, e: x1 & 255, b: y0, c: y1, a: to });
  const good = args(2, g.w - 10, 30, 62, 46);
  const tryIt = (what, regs, set = () => {}, undo = () => {}) => {
    d.poke(PWHO, w); set();
    const before = d.picture(), carry = d.call('K_SCROLL', regs); undo();
    const same = before.every((v, i) => v === d.picture()[i]);
    ok(carry === (plant() ? 0 : 1) && same, `${what}: refused and nothing moved (carry ${carry}, same ${same})`);
  };
  tryIt('x1 past the window', args(2, g.w + 1, 30, 62, 46));
  tryIt('nothing wide', args(20, 20, 30, 62, 46));
  tryIt('in the title', args(2, 100, 8, 40, 46));
  tryIt('to the title', args(2, 100, 30, 62, 4));
  tryIt('past the foot', args(2, 100, 30, 62, g.h - 20));
  tryIt('not in front', good, () => d.poke(PWHO, w + 1), () => d.poke(PWHO, w));
  tryIt('a menu open', good, () => d.poke(MENU, 1), () => d.poke(MENU, 0));
  tryIt('a box up', good, () => d.poke(0xE520, 3), () => d.poke(0xE520, 0));
  tryIt('painting waits there', good, () => { d.poke(DCNT, 1); [g.x + 20, g.x + 40].forEach((v, i) => d.poke16(DLIST + 2 * i, v)); d.poke(DLIST + 4, g.y + 40); d.poke(DLIST + 5, g.y + 34); }, () => d.poke(DCNT, 0));
  tryIt('the line at the bottom', args(2, 100, 184 - g.y - 20, 184 - g.y, 184 - g.y - 8), () => d.poke16(MSG, 0x6000), () => d.poke16(MSG, 0));
  // and one it takes: the rows really moved
  d.poke(PWHO, w);
  const row = (y) => { let s = ''; for (let l = 2 * (g.y + y); l < 2 * (g.y + y + 8); l++) s += d.video.ram.slice(l * 256 + ((g.x + 2) >> 1), l * 256 + ((g.x + g.w - 10) >> 1)).join(); return s; };
  const src = [30, 38, 46, 54].map(row);
  eq(d.call('K_SCROLL', good), 0, 'taken');
  d.run(3);
  eq([46, 54, 62, 70].map(row), src, 'the four rows, 16 units down, over one another');
};

sections.menu = () => {
  const d = editor('WRITE', mixed);
  for (let i = 0; i < 200; i++) d.turn();             // the words are counted a while after opening
  d.settle();
  const drawsAt = () => { let n = 0; const step = d.m.stepInstruction.bind(d.m); d.m.stepInstruction = () => { if (d.state.pc === 0x8003) n++; return step(); }; return { end: () => { d.m.stepInstruction = step; return n; } }; };
  for (const x of [20, 70, 120, 170, 220, 270, 320]) {
    const before = d.picture();
    d.click(x, 6);
    if (!d.peek(MENU)) continue;
    eq(d.peek(sym.get('sys.MSAVED')), 1, `menu at ${x}: kept`);
    const watch = drawsAt();
    d.press(['^', ' ']);
    d.settle();
    const n = watch.end();
    const after = d.picture();
    if (plant()) after[100 * 256 + 20] ^= 1;
    let diff = 0; for (let i = 16 * 256; i < before.length; i++) diff += before[i] !== after[i];
    eq(d.peek(MENU), 0, `menu at ${x}: closed`);
    eq(diff, 0, `menu at ${x}: the picture below the bar as before`);
    eq(n, 0, `menu at ${x}: the program not asked to paint`);
    d.paintOk(`menu at ${x}`);
  }
  // one menu after another, then an item that changes the window
  d.click(70, 6); d.click(120, 6); d.click(170, 6); d.click(500, 300);
  d.paintOk('after three menus');
};

sections.image = () => {
  const d = editor('NOTEPAD', mixed), peek = d.peek;
  d.call('G_NOCLIP');
  const draw = (what, src, x, y, w, h) => {
    [x, y, w, h].forEach((v, i) => d.poke16(0xE000 + 2 * i, v));
    d.call('G_IMAGE', { h: src >> 8, l: src & 255 });
    let wrong = 0;
    for (let j = 0; j < h; j++) for (let i = 0; i < w / 2; i++) { const line = 2 * y + j; if (line < 384 && x / 2 + i < 256) wrong += d.video.ram[line * 256 + x / 2 + i] !== peek(src + j * (w / 2) + i); }
    ok(wrong === (plant() ? -1 : 0), `${what}: ${wrong} bytes wrong`);
  };
  draw('in one bank', 0x8100, 40, 30, 96, 20);
  draw('a line over the banks of slots 4 and 5', 0x9FE7, 40, 60, 96, 20);
  draw('over slots 5 and 6', 0xBFC1, 100, 90, 120, 12);
  draw('to the end of slot 6', 0xE000 - 40 * 10, 100, 110, 80, 10);
  draw('below the programs, by the processor', 0x1000, 100, 130, 80, 10);
  draw('at the screen\'s edges', 0x8200, 496, 186, 32, 12);
};

runSections();
