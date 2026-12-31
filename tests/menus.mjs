// Menus: the 'To test' section of docs/MENUS.md, written from the contract.
//   node tools/build-desk.mjs && node tests/menus.mjs
// Environment: ONLY=looks,titles,rows,edges,highlight,dismiss,switch,modal,widest,random; SEED (one seed; default 1-4); OPS (menu
// visits a seed, default 60); ALL=1 prints every failure. PLANT=1: a fault is put into what each section looks at; every
// section must fail.
// The pointer is put where a check wants it by writing its position (the arrows are tests/pointer.mjs's).
import { boot, diskOf, assemble, read, ok, eq, sections, runSections, rng, PLANT, ARROW, MENU, MSEL, MN, MX0, MW, THEME, BMAP, PROGS, POOL, NBANK } from './harness.mjs';

const STATIC = assemble('STATIC', 'tests/fixtures/static.asm');
const LONG = assemble('LONG', 'tests/fixtures/static.asm', ['-DLONG']);
const CLICKS = assemble('CLICKS', 'tests/fixtures/clicks.asm');
const BALLS = assemble('BALLS', 'tests/fixtures/balls.asm');
const COUNTER = read('build/lgp/COUNTER.LGP');

// ---- where things are (src/menu.asm): each title 20 after the one before ends; a box from 8 before its title; row r
// from unit 10 + 8r. With no window the bar is "Leap View": there is no File.
const UI = read('build/font.bin');                                  // the bar's face: 96 advances first
const uiw = (s) => [...s].reduce((a, c) => a + UI[c.charCodeAt(0) - 32], 0);
const LEAP = 0, FILE = 1, VIEW = 2, NAMES = ['Leap', 'File', 'View'], OPEN = [LEAP, FILE, VIEW], EMPTY = [LEAP, VIEW];
// the x of each title's letters, and the end of the last one's space
const barX = (bar) => { const out = []; let x = 16; for (const m of bar) { out.push(x); x += uiw(NAMES[m]) + 20; } out.push(x + 4); return out; };
const NTHEME = 4;

function machine(disk, opts) {
  const d = boot(disk, opts);
  const bar = () => (d.order().length ? OPEN : EMPTY);
  const tx = (m) => barX(bar())[bar().indexOf(m)];
  const menu = () => (d.peek(MENU) ? bar()[d.peek(MENU) - 1] : -1);  // which one is open; -1: none
  const box = () => ({ x: d.peek16(MX0), w: d.peek16(MW), n: d.peek(MN) });
  const rowAt = (r, x = 20, line = 7) => [box().x + x, 2 * (10 + 8 * r) + line];
  const labels = () => Array.from({ length: d.peek(MN) }, (_, r) => { const a = 0xF080 + 4 * r; return String.fromCharCode(...d.bytes(d.peek16(a), d.peek(a + 2))); });
  const openDrag = (m) => { d.warp(tx(m) + 6, 7); d.buttonDown(); };
  const openClick = (m) => { openDrag(m); d.buttonUp(); };
  const hover = (p) => { d.warp(...p); d.turn(); d.turn(); };
  // the second half of each way of choosing
  const chooseDrag = (p) => { hover(p); d.buttonUp(); };
  const chooseClick = (p) => { hover(p); d.buttonDown(); d.buttonUp(); };
  const pick = (m, row, way) => {
    if (way === 'drag') { openDrag(m); chooseDrag(rowAt(row)); } else { openClick(m); chooseClick(rowAt(row)); }
  };
  const state = () => ({ windows: d.wins(), theme: d.peek(THEME), banks: d.bytes(BMAP, NBANK) });
  const away = () => { if (menu() >= 0) { d.warp(2, 366); d.buttonDown(); d.buttonUp(); } };
  const front = () => d.order()[0];
  const raise = (n) => { if (d.order()[0] !== n) { openClick(VIEW); chooseClick(rowAt(1 + d.order().indexOf(n))); } };
  // the front window dragged by its title to x, unit y
  const moveFront = (x, y) => { const g = d.geom(front()); d.drag(g.x + 60, 2 * g.y + 4, x + 60, 2 * y + 4); };
  return Object.assign(d, { bar, tx, menu, box, rowAt, labels, openDrag, openClick, hover, chooseDrag, chooseClick, pick, state, away, front, raise, moveFront });
}
const WAYS = ['drag', 'click'];

// ---- the colours and the last lines ----------------------------------------------------------------------------------
const DESKS = [[[87, 131, 183], [34, 72, 130], [104, 150, 200]], [[93, 153, 125], [40, 100, 80], [110, 170, 140]],
  [[143, 143, 153], [90, 90, 100], [160, 160, 170]], [[143, 103, 163], [90, 50, 110], [160, 120, 180]]];   // border, pattern
sections.looks = () => {
  const d = machine();
  eq(d.video.read(0x64, d.m.bus.ticks) & 9, PLANT ? 1 : 9, 'sprites shown, on all 384 lines ($64 bits 0 and 3)');
  const palette = (t, what) => eq([1, 2, 3].map((n) => d.video.colour(n)), DESKS[t], `palette entries 1-3, ${what}`);
  eq(d.peek(THEME), 0, 'no settings file: the first colour');
  palette(0, 'at start');
  for (let i = 1; i <= NTHEME; i++) { d.pick(VIEW, 0, 'click'); palette(i % NTHEME, 'after Desk colour ' + i); }
  eq(d.peek16(0xE716), 0, 'no message');
  const seen = new Set();
  for (let line = 368; line < 384; line++) for (let x = 0; x < 512; x++) seen.add(d.pixel(x, line));
  eq([...seen].sort(), [2, 3], 'lines 368-383 are the desk and nothing else');
};

// ---- the bar ------------------------------------------------------------------------------------------------------
sections.titles = () => {
  const d = machine();
  const ink = (from) => { for (let x = from; x < 512; x++) for (let l = 0; l < 15; l++) if (d.pixel(x, l) !== d.pixel(511, l)) return x; return 'none'; };
  const check = (bar, what) => {
    d.settle(); d.paintOk(what + ': the bar');
    eq(d.bar(), bar, what + ': the titles');
    const xs = barX(bar);
    eq(ink(xs.at(-1) - 12), 'none', what + ': nothing drawn past the last title');
    for (const [k, m] of bar.entries()) for (const [x, line] of [[xs[k] - 8, 0], [xs[k + 1] - 9, 15], [xs[k] + 6, 8]]) {
      d.warp(x, line); d.buttonDown();
      eq(d.menu(), PLANT && m === FILE ? VIEW : m, `${what}: a press at ${x},${line} opens ${NAMES[m]}`);
      d.buttonUp();
      eq(d.menu(), m, `${NAMES[m]} stays open when let go on the bar`);
      d.away(); eq(d.menu(), -1, 'closed again'); d.paintOk(NAMES[m] + ' opened and closed');
    }
    const s = d.state();
    for (const [x, line] of [[0, 4], [7, 15], [xs.at(-1) - 8, 4], [300, 8], [511, 0]]) {
      d.click(x, line);
      eq(d.peek(MENU), 0, `${what}: the bar at ${x},${line} has no menu`);
    }
    eq(d.state(), s, 'and nothing else happens there');
  };
  check(OPEN, 'two windows');
  d.press(['x']); check(OPEN, 'one window');
  d.press(['x']); check(EMPTY, 'no window');
  d.press(['1']); check(OPEN, 'a window again');
};

// ---- every row of every menu, both ways of choosing --------------------------------------------------------------
sections.rows = () => {
  const disk = diskOf({ A: STATIC });
  const d = machine(disk);
  const at = d.load(['A']);
  const under = () => { for (const n of [...d.order()].reverse()) { d.raise(n); d.moveFront(4 + 30 * n, 10 + 4 * n); } };   // windows under the menus
  under();
  const check = (what) => { eq(d.menu(), -1, what + ': the menu is gone'); d.paintOk(what); };
  for (const way of WAYS) {
    // Leap
    d.openClick(LEAP); eq(d.labels(), ['Programs...', 'Counter', 'Second Counter', '', 'Return to board menu'], 'the Leap menu'); d.away();
    d.pick(LEAP, 0, way);
    eq(d.front(), 2, way + ': Leap > Programs'); check(way + ': Programs');
    for (const [row, n] of [[1, 0], [2, 1]]) {
      d.pick(LEAP, row, way); eq(d.front(), n, `${way}: Leap row ${row} raises`); check(way + ': raise ' + n);
      d.pick(LEAP, row, way); eq(d.front(), n, `${way}: Leap row ${row}, already in front`); check(way + ': in front ' + n);
      d.press(['x']); ok(!d.order().includes(n), 'closed for the next check');
      d.pick(LEAP, row, way); eq(d.front(), n, `${way}: Leap row ${row} opens it again`); check(way + ': reopen ' + n);
    }
    // View: the colour, and each window
    d.openClick(VIEW); eq(d.labels(), ['Desk colour', ...d.order().map((n) => d.title(n))], 'the View menu: front first'); d.away();
    for (let i = 0; i < NTHEME; i++) {
      const t = d.peek(THEME), o = d.order();
      d.pick(VIEW, 0, way);
      eq([d.peek(THEME), d.order()], [(t + 1) % NTHEME, o], way + ': View > Desk colour'); check(way + ': colour');
    }
    const count = d.order().length;
    for (let r = 0; r < count; r++) {
      const o = d.order();
      d.pick(VIEW, 1 + r, way);
      eq(d.order(), [o[r], ...o.filter((n) => n !== o[r])], `${way}: View window row ${r}`); check(way + ': window row ' + r);
    }
    // File: close the front window, a built-in and a loaded one, to the last
    d.openClick(FILE); eq(d.labels(), ['Close window'], 'the File menu'); d.away();
    if (!d.order().includes(at.A)) Object.assign(at, d.load(['A']));
    d.raise(at.A);
    while (d.order().length) {
      const o = d.order();
      d.pick(FILE, 0, way);
      eq(d.order(), o.slice(1), way + ': File > Close window'); check(way + ': close ' + o[0]);
      if (o[0] >= 3) eq(d.bytes(BMAP + POOL, NBANK - POOL).some(Boolean), false, way + ': a loaded window closed this way gives its banks back');
      if (o.length === d.order().length) break;
    }
    // with nothing open there is no File, and View stands in its place
    eq([d.order().length, d.bar()], [0, EMPTY], way + ': all closed');
    d.openClick(VIEW); eq([d.labels(), d.box().x], [['Desk colour'], barX(EMPTY)[1] - 8], way + ': View with no window'); d.away(); check(way + ': no window');
    for (const r of [1, 2, 0]) d.pick(LEAP, r, way);
    Object.assign(at, d.load(['A']));
    under();
  }
};

// ---- where a row begins and ends ----------------------------------------------------------------------------------
sections.edges = () => {
  const d = machine();
  for (const way of WAYS) {
    d.openClick(VIEW); const { x, w, n } = d.box(); d.away();
    eq(n, 3, 'View rows with two windows');
    const tryAt = (p) => { const t = d.peek(THEME), o = d.order(); d.openClick(VIEW); if (way === 'click') d.chooseClick(p); else { d.away(); d.openDrag(VIEW); d.chooseDrag(p); } const r = d.peek(THEME) !== t ? 0 : d.order()[0] !== o[0] ? 'window' : 'none'; d.away(); return r; };
    for (const p of [[x, 20], [x + w - 1, 35], [x, 35], [x + w - 1, 20]]) eq(tryAt(p), 0, `${way}: ${p} is in the first row`);
    for (const p of [[x - 1, 27], [x + w, 27], [x + 20, 19], [x + 20, 16], [x + 20, 2 * (10 + 8 * n)]]) eq(tryAt(p), PLANT ? 0 : 'none', `${way}: ${p} is no row`);
    eq(tryAt([x + 20, 2 * (10 + 8 * 2)]), 'window', way + ': the top line of the third row');
    eq(tryAt([x + 20, 2 * (10 + 8 * 3) - 1]), 'window', way + ': the last line of the third row');
    d.paintOk(way + ': after the edges');
  }
};

// ---- the highlight ------------------------------------------------------------------------------------------------
sections.highlight = () => {
  const d = machine();
  const barTitle = (m) => { const out = []; for (let x = d.tx(m); x < d.tx(m) + 24; x++) for (let l = 0; l < 15; l++) out.push(d.pixel(x, l)); return out.join(); };
  const paper = (n, x) => Array.from({ length: n }, (_, r) => d.pixel(x + 4, 2 * (10 + 8 * r) + 1));
  const each = () => { for (const m of d.bar()) for (const held of [true, false]) {
    const closed = d.bar().map(barTitle);
    if (held) d.openDrag(m); else d.openClick(m);
    const { x, w, n } = d.box();
    const open = d.bar().map(barTitle);
    eq(open.map((v, i) => v !== closed[i]), d.bar().map((v) => v === m), NAMES[m] + ': its title, and no other, is marked in the bar');
    eq(paper(n, x), Array(n).fill(15), NAMES[m] + ': no row marked at first');
    for (const r of [...Array(n).keys(), 0, n - 1]) {
      d.hover(d.rowAt(r, w - 12));
      const want = Array(n).fill(15);
      const dead = m === LEAP && r === 3;                           // Leap's line does nothing
      if (!dead) want[r] = 6;
      eq(paper(n, x), PLANT && m === LEAP && r === 1 ? [] : want, `${NAMES[m]} ${held ? 'held' : 'clicked'}: the pointer on row ${r}`);
      eq(d.peek(MSEL), dead ? 255 : r, NAMES[m] + ': the row chosen');
    }
    for (const p of [[x + w + 20, 27], [x + 20, 2 * (10 + 8 * n) + 1], [x + 20, 17], [400, 300]]) {
      d.hover(d.rowAt(0)); d.hover(p);
      eq(paper(n, x), Array(n).fill(15), `${NAMES[m]}: nothing marked with the pointer at ${p}`);
    }
    if (held) { d.warp(400, 300); d.buttonUp(); }
    d.away(); d.paintOk(NAMES[m] + ' closed');
  } };
  each();
  d.press(['x']); d.press(['x']);                                   // and the bar with no window
  eq(d.bar(), EMPTY, 'no window');
  each();
};

// ---- putting a menu away ------------------------------------------------------------------------------------------
function quiet(opts) {                                             // two loaded windows that never change by themselves
  const disk = diskOf({ CLICKS, A: STATIC });
  const d = machine(disk, opts);
  d.press(['x']); d.press(['x']);
  const at = d.load(['A', 'CLICKS']);
  d.raise(at.A); d.moveFront(20, 12); d.raise(at.CLICKS); d.moveFront(90, 30);   // both under the menus
  return { d, at };
}
sections.dismiss = () => {
  const { d, at } = quiet();
  const g = d.geom(at.CLICKS), a = d.geom(at.A);
  const full = () => ({ ...d.state(), told: [d.word(at.CLICKS, 0), d.word(at.CLICKS, 6)] });
  let s = full(), p = d.picture();
  const gone = (what) => {
    eq(d.menu(), -1, what + ': the menu is gone');
    eq(full(), PLANT ? {} : s, what + ': nothing else happened');
    ok(d.picture().every((v, i) => v === p[i]), what + ': the picture is as before');
    d.paintOk(what);
    s = full(); p = d.picture();                                   // one difference is not counted again at every check after it
  };
  for (const m of OPEN) {
    const elsewhere = () => [
      ['the desk', [2, 366]], ['a window', [g.x + 150, 2 * (g.y + 60)]], ['its close box', [g.x + 20, 2 * (g.y + 5)]], ['a window behind', [a.x + 2, 2 * (a.y + a.h - 3)]],
      ['beside the menu', [d.box().x + d.box().w + 2, 27]], ['under its last row', [d.box().x + 20, 2 * (10 + 8 * d.box().n) + 3]], ['the bar past the titles', [400, 7]],
    ];
    d.openClick(m); const places = elsewhere(); d.away(); gone(NAMES[m]);
    for (const [what, where] of places) {
      d.openClick(m); d.hover(where); d.buttonDown(); d.buttonUp();
      gone(`${NAMES[m]}, a press on ${what}`);
      d.openDrag(m); d.chooseDrag(where);
      if (where[1] >= 16) gone(`${NAMES[m]}, held and let go on ${what}`);
      else { eq(d.menu(), m, `${NAMES[m]}, held and let go on the bar stays`); d.away(); }
    }
    for (const keys of [['b'], ['x'], ['1'], ['3'], ['j'], ['q'], ['p'], ['a'], ['\n'], [' '], ['^', '8'], ['^', '6'], ['^', 'o'], ['^', 'c']]) {
      d.openClick(m); d.press(keys);
      gone(`${NAMES[m]}, the key ${keys.join('+')}`);
    }
    // a key held does no more either
    d.openClick(m); d.press(['^', '8'], 20); gone(NAMES[m] + ', CAPS SHIFT + 8 held');
    // the arrows are the pointer's, not keys
    d.openClick(m); d.nk[0] = ARROW.down; d.run(6); d.nk[0] = 0; d.run(2); eq(d.menu(), m, NAMES[m] + ': an arrow key leaves it open'); d.away(); gone('after the arrows');
  }
};

// ---- from one menu to another -------------------------------------------------------------------------------------
sections.switch = () => {
  const { d } = quiet();
  d.openDrag(LEAP);
  for (const m of [FILE, VIEW, FILE, LEAP, VIEW, FILE]) {
    d.hover([d.tx(m) + 6, 7]);
    eq(d.menu(), PLANT && m === VIEW ? 0 : m, 'held, moved to ' + NAMES[m]);
    d.paintDiff();
  }
  d.hover(d.rowAt(0)); eq(d.peek(MSEL), 0, 'a row of the menu moved to is marked');
  const o = d.order(); d.buttonUp(); eq(d.order(), o.slice(1), 'and can be chosen (File > Close window)'); d.paintOk('chosen after changing menus');
  // moving over another title without the button leaves the menu that is open
  d.openClick(LEAP); d.hover([d.tx(VIEW) + 6, 7]); eq(d.menu(), LEAP, 'button up: the menu does not change'); d.away();
  // "a press on a title opens its menu", with another one open too
  for (const [from, to] of [[LEAP, FILE], [VIEW, LEAP]]) {
    d.openClick(from); d.click(d.tx(to) + 6, 7);
    eq(d.menu(), to, `with ${NAMES[from]} open, a press on ${NAMES[to]} opens it`);
    d.away(); d.paintOk('closed');
  }
  // a press on the open menu's own title puts it away (or leaves it): nothing is chosen
  const s = d.state(); d.openClick(VIEW); d.click(d.tx(VIEW) + 6, 7); d.away(); eq(d.state(), s, 'its own title again');
};

// ---- nothing runs and nothing is painted while a menu is open -----------------------------------------------------
sections.modal = () => {
  const disk = diskOf({ COUNTER, BALLS });
  const d = machine(disk);
  const at = d.load(['COUNTER', 'BALLS']);
  d.raise(at.BALLS); d.moveFront(20, 14);
  const secs = () => [d.word(0, 2), d.word(1, 2), d.word(at.COUNTER, 2)];
  const sprites = () => Array.from({ length: 16 }, (_, i) => Array.from(d.video.sprite(2 + i, true)));
  for (const m of OPEN) {
    d.run(130); d.settle();
    const before = d.picture();
    d.openClick(m);
    const open = d.picture(), s = secs(), sp = sprites();
    const { x, w, n } = d.box();
    let outside = 0;
    for (let line = 0; line < 384; line++) for (let px = 0; px < 512; px++) {
      const inBox = line >= 16 && line < 2 * (8 + 8 * n + 4 + 4) && px >= x && px < x + w + 8;
      if (inBox || line < 16) continue;
      const i = line * 256 + (px >> 1), mask = px & 1 ? 15 : 240; if ((open[i] ^ before[i]) & mask) outside++;
    }
    eq(outside, 0, NAMES[m] + ': opening it changes nothing outside its box (pixels)');
    d.run(600);
    if (PLANT && m === 0) d.video.ram[200 * 256] ^= 0x11;
    eq(secs(), s, NAMES[m] + ' open for 10 s: no program ran');
    ok(d.picture().every((v, i) => v === open[i]), NAMES[m] + ' open for 10 s: nothing was painted');
    eq(sprites(), sp, NAMES[m] + ' open: the programs\' sprites do not move');
    if (PLANT && m === 0) d.video.ram[200 * 256] ^= 0x11;
    d.away(); d.run(200); d.settle();
    ok(secs().every((v, i) => v > s[i]), NAMES[m] + ' closed: programs run again ' + s + ' ' + secs());
    d.paintOk(NAMES[m] + ' after closing');
  }
};

// ---- the View menu at its widest ----------------------------------------------------------------------------------
sections.widest = () => {
  for (const [what, loaded, file] of [['13 windows', 10, STATIC], ['14 windows', 11, STATIC], ['14 windows, long titles', 11, LONG]]) {
    const files = {};
    for (let i = 0; i < loaded; i++) files['W' + String(i).padStart(2, '0')] = file;
    const d = machine(diskOf(files));
    d.load(Object.keys(files), { keepList: true });
    d.moveFront(2, 10);
    eq(d.order().length, loaded + 3, what);
    d.openClick(VIEW);
    const { x, w, n } = d.box();
    eq([n, d.labels()], [loaded + 4, ['Desk colour', ...d.order().map((v) => d.title(v))]], what + ': the rows');
    ok(x >= 0 && x + w + 8 <= 512 && 8 + 8 * n + 8 <= 184, `${what}: the box ${x}+${w}, ${n} rows, fits`);
    for (let r = 0; r < n; r++) { d.hover(d.rowAt(r, w - 10)); if (!ok(d.peek(MSEL) === r && d.pixel(x + 4, 2 * (10 + 8 * r) + 1) === 6, `${what}: row ${r} marked`)) break; }
    d.away(); d.paintOk(what + ': closed');
    for (let i = 0; i < loaded + 3; i++) {
      const o = d.order(), r = o.length - 1 - (i % 3);
      d.pick(VIEW, 1 + r, WAYS[i & 1]);
      if (!eq(d.order(), PLANT && i === 0 ? o : [o[r], ...o.filter((v) => v !== o[r])], `${what}: row ${1 + r}`)) break;
      d.paintOk(`${what}: raised from row ${1 + r}`);
    }
    d.pick(FILE, 0, 'drag'); eq(d.order().length, loaded + 2, what + ': close'); d.paintOk(what + ': closed one');
  }
};

// ---- random visits to the menus over several windows --------------------------------------------------------------
function randomRun(seed, ops) {
  const { rnd, pick } = rng(seed);
  const disk = diskOf({ A: STATIC, B: COUNTER, C: CLICKS, D: STATIC });
  const d = machine(disk, { seed });
  const names = ['A', 'B', 'C', 'D'];
  d.load(names);
  let chosen = 0, dismissed = 0;
  for (let i = 0; i < ops; i++) {
    if (d.order().length < 3) { d.press([pick(['1', '2', '3'])]); continue; }
    // put the front window somewhere, mostly under the menus
    if (!rnd(0, 2)) d.moveFront(rnd(0, 3) ? rnd(0, 200) : rnd(0, 500), rnd(0, 3) ? rnd(8, 40) : rnd(8, 170));
    const m = pick(OPEN), way = pick(WAYS), o = d.order(), t = d.peek(THEME), g = Object.fromEntries(o.map((n) => [n, d.geom(n)]));
    if (way === 'drag') d.openDrag(m); else d.openClick(m);
    if (d.menu() !== m) { ok(false, `seed ${seed}, visit ${i}: ${NAMES[m]} did not open`); break; }
    const { x, w, n } = d.box();
    for (let k = rnd(0, 3); k > 0; k--) d.hover([x + rnd(-10, w + 10), rnd(16, 2 * (12 + 8 * n))]);
    const row = rnd(-1, n - 1);
    const p = row < 0 ? [pick([2, 300, 500]), rnd(200, 366)] : d.rowAt(row, rnd(0, w - 1), rnd(0, 15));
    if (way === 'drag') d.chooseDrag(p); else d.chooseClick(p);
    let want = o, theme = t;
    if (row >= 0) {
      const front = (v) => [v, ...o.filter((q) => q !== v)];
      if (m === LEAP && row < 3) want = front([2, 0, 1][row]);      // row 3 a line, row 4 the board's box
      if (m === FILE) want = o.slice(1);
      if (m === VIEW && row === 0) theme = (t + 1) % NTHEME;
      if (m === VIEW && row > 0) want = front(o[row - 1]);
      chosen++;
    } else dismissed++;
    if (row >= 0 && m === LEAP && row === 3) d.away();   // (a click on a row that does nothing may leave it open)
    if (m === LEAP && row === 4) d.press(['\n']);                  // "Return to board menu": Cancel (tests/boardmenu.mjs)
    const what = `seed ${seed}, visit ${i} (${NAMES[m]}, row ${row}, ${way})`;
    let fine = eq(d.menu(), -1, what + ': closed');
    fine = eq([d.order(), d.peek(THEME)], [want, theme], what) && fine;
    fine = eq(d.order().map((q) => (g[q] ? d.geom(q) : 0)), d.order().map((q) => g[q] ?? 0), what + ': no window moved') && fine;
    d.settle();
    fine = d.paintOk(what) && fine;
    if (!fine) break;
  }
  return `${chosen} rows chosen, ${dismissed} dismissed`;
}
sections.random = () => {
  for (const seed of process.env.SEED ? [Number(process.env.SEED)] : [1, 2, 3, 4]) console.log(`     random seed ${seed}: ${randomRun(seed, Number(process.env.OPS ?? 60))}`);
};

runSections();
