// The programs loaded from the card: Calculator, Puzzle, Notepad, each against a model written from its contract or its
// header comment (LeapG docs/CALCULATOR.md 5-6, docs/PUZZLE.md; the comments at the head of programs/*.asm).
//   node tools/build-desk.mjs && node tests/programs.mjs
// Environment: ONLY=section,...  SEED (default 1)  ALL=1 prints every failure.  PLANT=1: a fault is put into the model (and
// into the picture) of every section; every section must fail.
// Sections that check a rule the programs do not keep fail on purpose: see the faults in the report.
// Program memory is read from the program's data bank ($C000...), the places in programs/*.asm.
import { boot, diskOf, read, ok, eq, sections, runSections, rng, PLANT, PROGS, BANK, createMemoryDisk, current, Stop } from './harness.mjs';

const SEED = Number(process.env.SEED ?? 1);
const LGP = Object.fromEntries(['CALC', 'PUZZLE', 'NOTEPAD'].map((n) => [n, read(`build/lgp/${n}.LGP`)]));

// PLANT: true once in each section, for the model's own comparisons
const plantedIn = new Set();
const plant = () => PLANT && !plantedIn.has(current()) && !!plantedIn.add(current());
const must = (got, want, what) => eq(got, plant() ? [want, 'planted'] : want, what);

function open(name, { seed = SEED, files = {} } = {}) {
  const disk = diskOf({ [name]: LGP[name] });
  for (const [n, b] of Object.entries(files)) disk.put(n, b);
  const d = boot(disk, { seed });
  // keepList: the harness would otherwise type "3", "x" into a program that takes every key
  const w = d.load([name], { keepList: true })[name];
  const at = () => d.peek(PROGS + 16 * w + 2) * BANK;
  d.w = w;
  d.disk = disk;
  d.mem = (a, n) => d.memory.ram.slice(at() + a - 0xC000, at() + a - 0xC000 + n);
  d.b = (a) => d.memory.ram[at() + a - 0xC000];
  d.wd = (a) => d.b(a) | (d.b(a + 1) << 8);
  d.setb = (a, v) => { d.memory.ram[at() + a - 0xC000] = v; };
  d.g = () => d.geom(w);
  // a click at x, unit y inside the window
  d.clickIn = (x, y, odd = 0) => { const g = d.g(); d.click(g.x + x, 2 * (g.y + y) + odd); };
  // a rectangle of the window's picture (x, w in pixels, y, h in units), as a string
  d.rect = (x, y, wd, h) => { const g = d.g(); let s = ''; for (let l = 2 * (g.y + y); l < 2 * (g.y + y + h); l++) s += Buffer.from(d.video.ram.subarray(l * 256 + ((g.x + x) >> 1), l * 256 + ((g.x + x + wd) >> 1))).toString('latin1'); return s; };
  return d;
}

// same key -> same picture, different keys -> different pictures (no model of the font is needed)
function pictureBook(what) {
  const byKey = new Map(), byPicture = new Map();
  return (key, pic) => {
    if (byKey.has(key)) return ok(byKey.get(key) === pic, `${what} "${key}": not the same picture as before`);
    const other = byPicture.get(pic);
    byKey.set(key, pic); byPicture.set(pic, key);
    return ok(other === undefined, `${what} "${key}" looks exactly like "${other}"`);
  };
}

// =================================================================================================================
// Calculator
const C_DSTR = 0xC000 + 27;                        // length, then the characters
const LIMIT = 100000000n;
const abs = (v) => (v < 0n ? -v : v);
const norm = (m, d) => { while (d > 0 && m % 10n === 0n) { m /= 10n; d--; } return { m, d }; };    // m signed
// the exact rational n / den, rounded as section 6 says; null = error
function round(n, den) {
  if (den === 0n) return null;
  const neg = (n < 0n) !== (den < 0n), a = abs(n), b = abs(den);
  for (let d = 7; d >= 0; d--) {
    const r = (2n * a * 10n ** BigInt(d) + b) / (2n * b);
    if (r < LIMIT) return norm(neg ? -r : r, d);
  }
  return null;
}
const fmt = ({ m, d }) => { const s = String(abs(m)).padStart(d + 1, '0'); return (m < 0n ? '-' : '') + (d ? s.slice(0, -d) + '.' + s.slice(-d) : s); };
const valueOf = (e) => { const [i, f = ''] = e.replace('-', '').split('.'); const m = BigInt(i + f || '0'); return norm(e[0] === '-' ? -m : m, f.length); };
function calcModel() {
  let X, op, E, ent, err;
  const clear = () => { X = { m: 0n, d: 0 }; op = null; ent = false; err = false; E = ''; };
  clear();
  const apply = (y) => {
    const a = X.m * 10n ** BigInt(y.d), b = y.m * 10n ** BigInt(X.d), den = 10n ** BigInt(X.d + y.d);
    const v = op === '+' ? round(a + b, den) : op === '-' ? round(a - b, den) : op === '*' ? round(X.m * y.m, den) : round(a, b);
    if (v) X = v; else err = true;
  };
  return {
    state: () => ({ err, ent, op }),
    show: () => (err ? 'Error' : ent ? E : fmt(X)),
    key(k) {
      const c = k === '\x03' || k === '\x1b' ? 'c' : k;
      if (err) { if (c === 'c' || c === 'e') clear(); return; }
      if (/^[0-9]$/.test(c)) {
        if (!ent) { E = ''; ent = true; }
        if (E === '0' || E === '-0') E = E.slice(0, -1) + c;
        else if (E.replace(/[^0-9]/g, '').length < 8) E += c;
      } else if (c === '.') {
        if (!ent) { E = '0.'; ent = true; } else if (!E.includes('.')) E += '.';
      } else if (c === 'del') {
        if (ent) { E = E.slice(0, -1); if (E === '' || E === '-') E = '0'; }
      } else if (c === 'n') {
        if (ent) E = E[0] === '-' ? E.slice(1) : '-' + E; else X = { m: -X.m, d: X.d };
      } else if ('+-*/'.includes(c) && c.length === 1) {
        if (ent) { const y = valueOf(E); if (op) apply(y); else X = y; ent = false; }
        op = c;
      } else if (c === '=' || c === '\r') {
        if (op) { const y = ent ? valueOf(E) : X; apply(y); op = null; ent = false; } else if (ent) { X = valueOf(E); ent = false; }
      } else if (c === 'c') clear();
      else if (c === 'e') { E = '0'; ent = true; }
    },
  };
}
// how each calculator key is typed
const CKEYS = { '.': ['$', 'm'], '+': ['$', 'k'], '-': ['$', 'j'], '*': ['$', 'b'], '/': ['$', 'v'], '=': ['$', 'l'], '\r': ['\n'], del: ['^', '0'], '\x1b': ['^', ' '] };
const keysFor = (k) => CKEYS[k] ?? [k];
// the buttons, in reading order: what each does
const BUTTONS = ['c', 'e', 'n', '/', '7', '8', '9', '*', '4', '5', '6', '-', '1', '2', '3', '+', '0', '.', 'del', '='];
const bx = (i) => 8 + 50 * (i % 4), by = (i) => 30 + 14 * (i >> 2);

function calc(opts) {
  const d = open('CALC', opts), model = calcModel(), book = pictureBook('the display');
  const shown = () => Buffer.from(d.mem(C_DSTR + 1, Math.min(10, d.b(C_DSTR)))).toString();
  let log = [], broken = 0, since = 0;
  const check = (what, { paint = false } = {}) => {
    if (broken > 3) return false;
    if (!must(shown(), model.show(), `${what}: display after ${log.slice(-14).join(' ')}`)) { broken++; return false; }
    book(model.show(), d.rect(8, 15, 194, 12));
    if (paint || ++since >= 12) { since = 0; d.paintOk(`${what}: after ${log.slice(-8).join(' ')}`); }
    return true;
  };
  const key = (k, opts) => { model.key(k); log.push(JSON.stringify(k).slice(1, -1)); d.press(keysFor(k)); return check('key', opts); };
  const button = (i, opts) => { model.key(BUTTONS[i]); log.push('[' + BUTTONS[i] + ']'); d.clickIn(bx(i) + 22, by(i) + 6); return check('button ' + BUTTONS[i], opts); };
  const run = (s) => { for (const c of s) key(c === 'D' ? 'del' : c); };
  const say = (want, what) => must(shown(), want, what);
  return { d, model, key, button, run, say, check, shown };
}

sections.calc_cases = () => {
  const c = calc();
  c.check('at start', { paint: true });
  const CASES = [
    ['c12.5*3=', '37.5'], ['c1/3=', '0.3333333'], ['c2/3=', '0.6666667'], ['c2/3=*3=', '2.0000001'],
    ['c99999999+1=', 'Error'], ['c99999999*99999999=', 'Error'], ['c5/0=', 'Error'], ['c0/0=', 'Error'], ['c99999999n-1=', 'Error'],
    ['c1/99999999=', '0'], ['c.0000001/2=', '0.0000001'], ['c1n/.0000001=', '-10000000'], ['c.0000001n+0=', '-0.0000001'],
    ['c99999999/1=', '99999999'], ['c9999999.9+.09=', '10000000'], ['c99999999+.4=', '99999999'], ['c99999999+.5=', 'Error'],
    ['c123456789', '12345678'], ['c1.2.3', '1.23'], ['c000', '0'], ['c0n5', '-5'], ['c7DDDD', '0'], ['c5nDD', '0'],
    ['c6+*-/3=', '2'], ['c3*=', '9'], ['c5=', '5'], ['c=', '0'], ['c4+5==', '9'], ['c8ne', '0'], ['c3+en=', '3'],
  ];
  for (const [keys, want] of CASES) {
    c.run(keys);
    ok(c.model.show() === want, `the model itself, ${keys}: ${c.model.show()}, the case says ${want}`);
    c.say(want, keys);
  }
  // in error only C and CE act
  c.run('c1/0=');
  for (const k of ['1', '.', '+', '-', '*', '/', '=', '\r', 'del', 'n', 'a', 'o', 'x', '2']) { c.key(k); c.say('Error', 'Error stays through ' + JSON.stringify(k)); }
  c.key('e'); c.say('0', 'CE leaves Error');
  c.run('1/0='); c.key('\x1b'); c.say('0', 'BREAK leaves Error');
  c.run('1/0+'); c.say('Error', 'an operator can set Error'); c.key('c'); c.say('0', 'C leaves Error');
  c.d.paintOk('after the error cases');
};

sections.calc_buttons = () => {
  const c = calc();
  for (let i = 0; i < 20; i++) c.button(i, { paint: true });
  for (let i = 0; i < 20; i++) { c.button(4); c.button(i); }
  // the corners of every button work, the gaps between and around them do nothing
  c.button(0);
  for (let i = 0; i < 20; i++) for (const [x, y] of [[bx(i), by(i)], [bx(i) + 43, by(i) + 11]]) { c.model.key(BUTTONS[i]); c.d.clickIn(x, y, 1); c.check(`corner ${x},${y} of ${BUTTONS[i]}`); }
  for (const x of [2, 7, 52, 57, 102, 152, 202, 206]) for (const y of [31, 45, 87]) { c.d.clickIn(x, y); c.check(`a click beside the buttons at ${x},${y}`); }
  for (const x of [20, 70, 170]) for (const y of [13, 29, 42, 43, 56, 98, 100]) { c.d.clickIn(x, y); c.check(`a click between the rows at ${x},${y}`); }
  c.d.paintOk('after the clicks');
  // the window moved: the buttons move with it
  for (const k of [['^', '5'], ['^', '5'], ['^', '6'], ['^', '7'], ['^', '5'], ['^', '8']]) c.d.press(k);
  c.d.paintOk('moved');
  for (let i = 0; i < 20; i++) c.button(i);
  c.d.paintOk('buttons after the move');
};

sections.calc_random = () => {
  const c = calc(), r = rng(SEED);
  const digits = () => { const n = r.pick([1, 1, 2, 3, 4, 7, 8, 9]); let s = ''; for (let i = 0; i < n; i++) s += r.pick([...'0123456789', '9', '9', '0']); if (r.rnd(0, 2) === 0) { const p = r.rnd(0, s.length); s = s.slice(0, p) + '.' + s.slice(p); } return [...s]; };
  let keys = 0, errors = 0;
  const one = (k) => { keys++; if (r.rnd(0, 3) === 0 && BUTTONS.includes(k)) c.button(BUTTONS.indexOf(k)); else c.key(k); };
  while (keys < 1400) {
    const roll = r.rnd(0, 99);
    if (roll < 40) for (const k of digits()) one(k);
    else if (roll < 68) one(r.pick([...'+-*/']));
    else if (roll < 78) one(r.pick(['=', '\r']));
    else if (roll < 84) one('n');
    else if (roll < 89) one('del');
    else if (roll < 92) one('e');
    else if (roll < 94) one(r.pick(['c', '\x1b']));
    else if (roll < 97) one(r.pick(['a', 'x', 'o', 'p', 'q', 'z']));
    else for (let i = r.rnd(1, 4); i; i--) one('=');
    if (c.model.state().err) { errors++; if (r.rnd(0, 1)) one(r.pick(['c', 'e'])); }
  }
  c.d.paintOk('at the end');
  console.log(`     calculator: ${keys} random keys and buttons, ${errors} steps in Error`);
};

// =================================================================================================================
// Puzzle
const BOARD = 0xC000, GAP = 0xC010, MOVES = 0xC012, PTEXT = 0xC020;
const SOLVED = Array.from({ length: 16 }, (_, i) => (i + 1) % 16);
const cellX = (c) => 12 + 56 * (c % 4), cellY = (c) => 17 + 18 * (c >> 2);
const solvable = (b) => {            // parity of the permutation (the gap as 16) = parity of the gap's distance from its home
  const p = b.map((v) => v || 16);
  let inv = 0;
  for (let i = 0; i < 16; i++) for (let j = i + 1; j < 16; j++) if (p[i] > p[j]) inv++;
  const g = b.indexOf(0);
  return (inv & 1) === ((3 - (g >> 2) + 3 - (g % 4)) & 1);
};
// the cell pressed: the cells between it and the gap move one toward the gap; the number of tiles moved
function slide(b, c) {
  const g = b.indexOf(0);
  if (c === g) return 0;
  const step = c >> 2 === g >> 2 ? Math.sign(c - g) : c % 4 === g % 4 ? 4 * Math.sign(c - g) : 0;
  if (!step) return 0;
  let n = 0;
  for (let i = g; i !== c; i += step, n++) b[i] = b[i + step];
  b[c] = 0;
  return n;
}
// I J K L: the tile below, right of, above, left of the gap slides
const besideGap = (b, k) => { const g = b.indexOf(0), r = g >> 2, c = g % 4; return k === 'i' ? (r < 3 ? g + 4 : -1) : k === 'j' ? (c < 3 ? g + 1 : -1) : k === 'k' ? (r > 0 ? g - 4 : -1) : c > 0 ? g - 1 : -1; };

function puzzle(opts) {
  const d = open('PUZZLE', opts), book = pictureBook('the tile');
  const board = () => [...d.mem(BOARD, 16)];
  let model = board(), moves = 0;
  const isSolved = () => model.join() === SOLVED.join();
  const text = () => {
    // the line as the program last built it
    const n = String(moves).length, at = isSolved() ? PTEXT : PTEXT + 8, len = (isSolved() ? 15 : 7) + n;
    return Buffer.from(d.mem(at, len)).toString('latin1');
  };
  const wantText = () => (isSolved() ? 'Solved! Moves: ' : 'Moves: ') + moves;
  const check = (what, { paint = false } = {}) => {
    let fine = must(board(), model, what + ': the board');
    fine = must(d.b(GAP), model.indexOf(0), what + ': the gap') && fine;
    fine = must(d.wd(MOVES), moves, what + ': the moves') && fine;
    fine = must(text(), wantText(), what + ': the line') && fine;
    for (let c = 0; c < 16; c++) book(model[c] ? String(model[c]) : 'gap', d.rect(cellX(c), cellY(c), 54, 17));
    if (paint) d.paintOk(what);
    // go on from what the program did, so that one fault is not counted again and again
    if (!fine) { model = board(); moves = d.wd(MOVES); }
    return fine;
  };
  // LeapG's rules: once solved only N does anything; a press that slides any number of tiles is one move
  const act = (c) => { if (!isSolved() && c >= 0 && slide(model, c)) moves++; };
  const key = (k, what, opts) => { act(besideGap(model, k)); d.press([k]); return check(what ?? `key ${k}`, opts); };
  const click = (c, what, opts, dx = 27, dy = 8) => { act(c); d.clickIn(cellX(c) + dx, cellY(c) + dy); return check(what ?? `click on cell ${c}`, opts); };
  const deal = (what, opts) => {
    d.press(['n']);
    model = board(); moves = 0;
    must(model.slice().sort((a, b) => a - b), Array.from({ length: 16 }, (_, i) => i), what + ': a tile of each number');
    ok(solvable(model), what + ': the deal cannot be solved: ' + model);
    ok(model.join() !== SOLVED.join(), what + ': dealt already solved');
    check(what, opts);
    return model.join();
  };
  // a board put into the program's memory; the next move paints it all
  const put = (b) => { model = b.slice(); b.forEach((v, i) => d.setb(BOARD + i, v)); d.setb(GAP, b.indexOf(0)); d.setb(MOVES, 0); d.setb(MOVES + 1, 0); moves = 0; };
  const gapTo = (g) => {
    const col = (i) => i % 4, row = (i) => i >> 2;
    if (isSolved()) deal('dealt again, the walk had solved it');
    let n = 0;
    const step = (k) => { if (!key(k) || ++n > 8) throw new Stop(`the gap cannot be walked to ${g} with I J K L`); };
    while (col(model.indexOf(0)) !== col(g)) step(col(model.indexOf(0)) < col(g) ? 'j' : 'l');
    while (row(model.indexOf(0)) !== row(g)) step(row(model.indexOf(0)) < row(g) ? 'i' : 'k');
  };
  return { d, board, check, key, click, deal, put, gapTo, model: () => model, moves: () => moves, setMoves: (n) => { moves = n; d.setb(MOVES, n & 255); d.setb(MOVES + 1, n >> 8); } };
}

sections.puzzle_deals = () => {
  const p = puzzle();
  ok(solvable(p.model()) && p.model().join() !== SOLVED.join(), 'the first deal: ' + p.model());
  p.check('at start', { paint: true });
  const seen = new Set();
  for (let i = 0; i < 120; i++) seen.add(p.deal('deal ' + i, { paint: i % 15 === 0 }));
  ok(seen.size > 110, `120 deals, only ${seen.size} different`);
  p.d.paintOk('after the deals');
};

sections.puzzle_clicks = () => {
  const p = puzzle(), r = rng(SEED + 10);
  p.d.paintOk('at start');
  let n = 0;
  for (let g = 0; g < 16; g++) {
    p.gapTo(g);
    for (let c = 0; c < 16; c++) {
      const before = p.model().join();
      p.click(c, `gap at ${g}, click on ${c}`, { paint: ++n % 13 === 0 }, r.pick([0, 27, 53]), r.pick([0, 8, 16]));
      if (p.model().join() !== before) p.click(g, `gap at ${g}, ${c} back`);
    }
  }
  // beside the cells: nothing
  p.gapTo(5);
  const nothing = (x, y) => { p.d.clickIn(x, y); p.check(`a click at ${x},${y}, on no tile`); };
  for (const x of [2, 11, 66, 67, 122, 234, 235, 244]) for (const y of [20, 40, 75]) nothing(x, y);
  for (const x of [30, 90, 200]) for (const y of [13, 16, 34, 52, 70, 88, 90, 95]) nothing(x, y);
  p.d.paintOk('after the clicks');
};

sections.puzzle_keys = () => {
  const p = puzzle(), r = rng(SEED + 20);
  p.d.paintOk('at start');
  for (let g = 0; g < 16; g++) { p.gapTo(g); for (const k of 'ijkl') { const c = besideGap(p.model(), k); p.key(k, `gap at ${g}, ${k}`); if (c >= 0) p.key({ i: 'k', k: 'i', j: 'l', l: 'j' }[k]); } }
  p.d.paintOk('each key at each place');
  for (let i = 0; i < 300; i++) p.key(r.pick([...'ijkl']), 'random key ' + i, { paint: i % 20 === 0 });
  // (the puzzle does not take every key: x closes it, 1-3 raise windows; o p q a size it)
  for (const k of ['m', 'b', 'u', '\n', ' ']) { p.d.press([k]); p.check('the key ' + JSON.stringify(k) + ' does nothing', { paint: true }); }
  for (const k of [...'oooooooooooooooqqqqqqqqqqpppppaaaaapppppppppppppaaaaaaaa']) p.d.press([k]);
  p.check('sized by keys and back', { paint: true });
  // the window moved
  for (let i = 0; i < 3; i++) { p.d.press(['^', '8']); p.d.press(['^', '6']); }
  p.d.paintOk('moved');
  for (let i = 0; i < 40; i++) p.click(r.rnd(0, 15), 'click after the move ' + i, { paint: i % 8 === 0 });
  p.deal('a deal after the move', { paint: true });
};

sections.puzzle_solved = () => {
  const p = puzzle();
  const oneOff = (b, c) => { const a = b.slice(); slide(a, c); return a; };
  for (const [how, from, move] of [['key l', 14, () => p.key('j', 'solving by a key', { paint: true })], ['click', 14, () => p.click(15, 'solving by a click', { paint: true })], ['run of three', 12, () => p.click(15, 'solving by a run', { paint: true })], ['column', 3, () => p.click(15, 'solving by a column', { paint: true })]]) {
    p.put(oneOff(SOLVED, from));
    move();
    ok(p.model().join() === SOLVED.join(), how + ': the test itself: not solved ' + p.model());
    p.d.paintOk(how + ': solved');
    p.deal(how + ': N after solved', { paint: true });
  }
  // counts of one, two ... five digits
  for (const n of [8, 9, 99, 999, 9999, 65000]) { p.put(oneOff(SOLVED, 14)); p.setMoves(n); p.click(15, 'solved with ' + (n + 1) + ' moves', { paint: true }); }
};

// What the line under the board shows on the screen (the sections above compare the text the program built, not its drawing)
sections.puzzle_line = () => {
  const p = puzzle(), book = pictureBook('the line under the board');
  const oneOff = SOLVED.slice(); slide(oneOff, 14);
  // the rightmost pixel of the line that differs from the paper
  const right = () => { const g = p.d.g(), paper = p.d.pixel(g.x + 3, 2 * (g.y + 93)); for (let x = g.x + 220; x > g.x + 8; x--) for (let l = 2 * (g.y + 92); l < 2 * (g.y + 100); l++) if (p.d.pixel(x, l) !== paper) return x - g.x; return 0; };
  for (const b of [[2, 1, ...SOLVED.slice(2)], [1, 2, 3, 5, 4, ...SOLVED.slice(5)]]) {
    const ends = [];
    for (const n of [0, 1, 9, 10, 11, 99, 100, 12345]) {
      // (the move that paints the line adds one)
      p.put(b); p.setMoves(n);
      p.click(b.indexOf(0) - 1, `count ${n + 1}, tiles ${b.slice(0, 5)}`, { paint: true });
      book(`${p.moves()} moves`, p.d.rect(12, 92, 200, 8));
      ends.push([p.moves(), right()]);
    }
    const at = (n) => ends.find(([v]) => v === n)[1];
    ok(at(1) < at(10) && at(10) < at(100) && at(100) < at(12346), 'more digits reach further right: [moves, right edge] ' + JSON.stringify(ends));
  }
  p.put(oneOff); p.key('j', 'solved');
  p.d.paintOk('solved');
  book('Solved! Moves: 1', p.d.rect(12, 92, 200, 8));
  const e1 = right();
  p.put(oneOff); p.setMoves(12344); p.key('j', 'solved');
  book('Solved! Moves: 12345', p.d.rect(12, 92, 200, 8));
  ok(right() > e1, `Solved! Moves: 12345 reaches no further (${right()}) than Solved! Moves: 1 (${e1})`);
};

// The LeapG rules the port says it keeps (docs/PUZZLE.md; LeapG src/apps/puzzle.asm)
sections.puzzle_rule_locked = () => {
  const p = puzzle();
  const a = SOLVED.slice(); slide(a, 14); p.put(a); p.key('j', 'the last move');
  p.d.paintOk('solved');
  ok(p.model().join() === SOLVED.join() && p.moves() === 1, 'the test itself: solved in one move');
  for (let c = 0; c < 16; c++) p.click(c, `once solved, a click on cell ${c} does nothing`);
  for (const k of 'ijkl') p.key(k, `once solved, ${k} does nothing`);
  p.d.paintOk('after all that');
  p.deal('N still deals', { paint: true });
  p.key(p.model().indexOf(0) % 4 < 3 ? 'j' : 'l', 'and the keys work again', { paint: true });
};
sections.puzzle_rule_count = () => {
  const p = puzzle();
  for (const [from, to] of [[15, 12], [15, 3], [0, 3], [5, 13], [13, 5], [10, 8]]) {
    const board = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 15, 14, 0];       // (not solvable: never solved on the way)
    const g = board.indexOf(0); [board[g], board[from]] = [board[from], board[g]];
    p.put(board);
    p.click(to, `a run from ${from} to ${to} is one move`, { paint: true });
    must(p.d.wd(MOVES), 1, `LeapG counts the run from ${from} to ${to} as one move`);
  }
};

// =================================================================================================================
// Notepad
const N = { LEN: 0xC000, CUR: 0xC002, TOP: 0xC004, NL: 0xC006, FIELD: 0xC00C, NAMEN: 0xC00D, NAME: 0xC00E, STATE: 0xC01C, WIDTH: 0xC100, LINES: 0xC200, BUF: 0xC600 };
const MAX = 4096, MAXL = 512, TX = 8, TY = 27;
const SIGNS = { '!': '1', '@': '2', '#': '3', '$': '4', '%': '5', '&': '6', "'": '7', '(': '8', ')': '9', '_': '0', '<': 'r', '>': 't', ';': 'o', '"': 'p', '^': 'h', '-': 'j', '+': 'k', '=': 'l', ':': 'z', '?': 'c', '/': 'v', '*': 'b', ',': 'n', '.': 'm' };
const typed = (ch) => (ch === '\r' ? ['\n'] : ch === 'del' ? ['^', '0'] : SIGNS[ch] ? ['$', SIGNS[ch]] : ch >= 'A' && ch <= 'Z' ? ['^', ch.toLowerCase()] : [ch]);

// lines: greedy, broken after the last space that fits, or inside a word longer than a line; spaces may hang past the edge;
// a return ends a line; at most 512 lines are kept
function wrap(s, maxw, width) {
  const starts = [0];
  let ls = 0;
  const push = (p) => { if (starts.length < MAXL) starts.push(p); ls = p; };
  for (let i = 0, x = 0, sp = -1; i < s.length; i++) {
    const c = s[i];
    if (c === '\r') { push(i + 1); x = 0; sp = -1; continue; }
    x += width[c.charCodeAt(0)];
    if (c === ' ') sp = i;
    else if (x > maxw) {
      if (sp >= 0) { push(sp + 1); i = sp; x = 0; sp = -1; }
      else if (i > ls) { push(i); i--; x = 0; }
    }
  }
  return starts;
}

function notepad(opts) {
  const d = open('NOTEPAD', opts);
  const width = [...d.mem(N.WIDTH, 128)];
  const m = { s: '', cur: 0, top: 0, field: 0, name: 'NOTE.TXT', state: 0 };
  const maxw = () => d.g().w - 20, rows = () => Math.max(1, Math.floor(Math.max(0, d.g().h - 29) / 8));
  const lines = () => wrap(m.s, maxw(), width);
  const lineOf = (st, p) => { let l = st.length - 1; while (l && st[l] > p) l--; return l; };
  const extent = (st, l) => { let e = l + 1 < st.length ? st[l + 1] : m.s.length; if (e > st[l] && m.s[e - 1] === '\r') e--; return [st[l], e]; };
  const visible = () => { const cl = lineOf(lines(), m.cur), r = rows(); if (cl < m.top) m.top = cl; else if (cl - m.top > r - 1) m.top = cl - (r - 1); };
  const wsum = (a, b) => { let x = 0; for (let i = a; i < b; i++) x += width[m.s.charCodeAt(i)] ?? 0; return x; };
  const got = () => {
    const len = d.wd(N.LEN), nl = d.wd(N.NL);
    return {
      text: Buffer.from(d.mem(N.BUF, Math.min(len, MAX))).toString('latin1'), len, cur: d.wd(N.CUR), top: d.wd(N.TOP),
      lines: Array.from({ length: Math.min(nl, MAXL) }, (_, i) => d.wd(N.LINES + 2 * i)).join(), nl,
      field: d.b(N.FIELD), name: Buffer.from(d.mem(N.NAME, Math.min(12, d.b(N.NAMEN)))).toString('latin1'), state: d.b(N.STATE),
    };
  };
  const want = () => { const st = lines(); return { text: m.s, len: m.s.length, cur: m.cur, top: m.top, lines: st.join(), nl: st.length, field: m.field, name: m.name, state: m.state }; };
  const short = (v) => (typeof v === 'string' && v.length > 120 ? v.slice(0, 60) + '...' + v.slice(-60) : v);
  const same = (what) => {
    const g = got(), w = want();
    if (plant()) w.cur++;
    const bad = Object.keys(w).filter((k) => g[k] !== w[k]);
    return ok(!bad.length, `${what}: ${bad.map((k) => `${k} is ${JSON.stringify(short(g[k]))}, expected ${JSON.stringify(short(w[k]))}`).join('; ')}`);
  };
  const check = (what, { paint = true } = {}) => { const a = same(what); const b = !paint || d.paintOk(what); return a && b; };
  // the picture against the model: the rows that hold ink, and the caret
  const picture = (what) => {
    const st = lines(), r = rows(), g = d.g();
    if (g.h < 37) return;
    const paper = d.pixel(g.x + 3, 2 * (g.y + TY) + 1);
    const cl = lineOf(st, m.cur), cx = TX + wsum(st[cl], m.cur);
    for (let i = 0; i < r; i++) {
      const l = m.top + i;
      let ink = false;
      for (let line = 2 * (g.y + TY + 8 * i); line < 2 * (g.y + TY + 8 * i + 8) && !ink; line++) for (let x = g.x + 4; x < g.x + g.w - 20; x++) if (!(l === cl && x === g.x + cx) && d.pixel(x, line) !== paper) { ink = true; break; }
      const [a, b] = l < st.length ? extent(st, l) : [0, 0];
      ok(ink === /[^ \r]/.test(m.s.slice(a, b)), `${what}: row ${i} ${ink ? 'has ink' : 'is blank'}, the model's line is ${JSON.stringify(m.s.slice(a, b).slice(0, 80))}`);
    }
    if (cl >= m.top && cl < m.top + r && cx < g.w - 4) {
      let whole = true;
      for (let line = 2 * (g.y + TY + 8 * (cl - m.top)); line < 2 * (g.y + TY + 8 * (cl - m.top) + 8); line++) if (d.pixel(g.x + cx, line) === paper) whole = false;
      ok(whole, `${what}: no caret at x=${cx}, row ${cl - m.top}`);
    }
  };

  // one key: the model, then the machine
  const key = (ch) => {
    const del = ch === 'del';
    if (m.field) {
      if (ch === '\r') m.field = 0;
      else if (del) m.name = m.name.slice(0, -1);
      else { const u = ch.toUpperCase(); if (/^[A-Z0-9._-]$/.test(u) && m.name.length < 12) m.name += u; }
    } else if (del) {
      if (m.cur) { m.s = m.s.slice(0, m.cur - 1) + m.s.slice(m.cur); m.cur--; m.state = 0; visible(); }
    } else if (m.s.length < MAX) { m.s = m.s.slice(0, m.cur) + ch + m.s.slice(m.cur); m.cur++; m.state = 0; visible(); }
    d.press(typed(ch));
  };
  // a click at x, unit y in the window
  const click = (x, y) => {
    if (y < TY - 1) {
      if (x < 140) m.field = 1;
      else if (x >= 200 && x < 248) { m.field = 0; if (m.name) m.state = save(); }
      else if (x >= 260 && x < 308) { m.field = 0; if (m.name) load(); }
    } else {
      m.field = 0;
      const st = lines(), l = Math.min(st.length - 1, m.top + Math.floor(Math.max(0, y - TY) / 8)), [a, b] = extent(st, l);
      let rest = Math.max(0, x - TX), p = a;
      while (p < b && rest > width[m.s.charCodeAt(p)] >> 1) { rest = Math.max(0, rest - width[m.s.charCodeAt(p)]); p++; }
      m.cur = p; visible();
    }
    d.clickIn(x, y);
  };
  const fileOk = (n) => /^[A-Z0-9_-]{1,8}(\.[A-Z0-9_-]{1,3})?$/.test(n);
  const save = () => (fileOk(m.name) ? 1 : 3);
  const load = () => {
    const f = fileOk(m.name) && d.disk.names().includes(m.name) ? d.disk.get(m.name) : null;
    m.cur = 0; m.top = 0;
    if (f && f.length <= MAX) { m.s = Buffer.from(f).toString('latin1'); m.state = 2; } else { m.s = ''; m.state = 3; }
  };
  const toolbar = (which) => click({ name: 70, save: 224, open: 284 }[which], 19);
  const file = (n) => (d.disk.names().includes(n) ? Buffer.from(d.disk.get(n)).toString('latin1') : null);
  // a new name typed into the box
  const rename = (n) => { toolbar('name'); while (m.name.length) key('del'); for (const c of n) key(c.toLowerCase()); key('\r'); };
  const openFile = (n, text) => { d.disk.put(n, Buffer.from(text, 'latin1')); rename(n); toolbar('open'); };
  // the caret and the first line, put there directly (only an edit or a click can move them otherwise)
  const jump = (cur) => { m.cur = cur; d.setb(N.CUR, cur & 255); d.setb(N.CUR + 1, cur >> 8); };
  const type = (s) => { for (const c of s) key(c); };
  // all painted again after Open
  const unsay = () => { click(TX + 1, TY); };
  const move = (k) => d.press(['^', k]);
  // the corner dragged by dw, dh
  const resize = (dw, dh) => {
    const g = d.g(), x = g.x + g.w - 4, line = 2 * (g.y + g.h) - 6;
    const w = Math.max(96, Math.min(504 - g.x, g.w + dw)) & ~1, h = Math.max(24, Math.min(180 - g.y, g.h + dh));
    d.drag(x, line, x + dw, line + 2 * dh);
    for (let i = 0; i < 4; i++) d.turn();
    d.settle();
    must([d.g().w, d.g().h], [w, h], 'the window after its corner was dragged');
  };
  // after a change of size: the model's view follows as the header says (wrap again, the caret shown)
  const resized = () => visible();
  // an edit and its undoing: makes the program wrap again (used to go on past a fault in resizing)
  const rewrap = () => { key('z'); key('del'); click(TX + 1, TY); };
  return { d, m, width, lines, lineOf, extent, rows, maxw, same, check, picture, key, type, click, toolbar, rename, openFile, file, jump, move, resize, resized, rewrap, got, unsay };
}

sections.note_typing = () => {
  const n = notepad();
  ok(n.width.slice(32, 127).every((w) => w >= 1 && w <= 9), 'the widths of the letters: ' + n.width.slice(32, 127));
  n.check('at start');
  n.type('Hello, world. This line is long enough that it has to wrap at a word before the edge of the window, I hope; then more.');
  n.check('a long line'); n.picture('a long line');
  n.key('\r'); n.check('a return'); n.key('\r'); n.type('ABC xyz 0123456789');
  n.type(Object.keys(SIGNS).join(''));
  n.check('signs and capitals'); n.picture('signs and capitals');
  // keys that are no characters
  for (const k of [['^', '1'], ['^', '9'], ['^', '2'], ['$', 'a'], ['$', 'q'], ['^', ' ']]) n.d.press(k);
  n.check('keys that type nothing');
  for (let i = 0; i < 25; i++) { n.key('del'); n.check('delete ' + i); }
  // in the middle: every row clicked, typed into, deleted from
  for (let y = TY; y < TY + 40; y += 8) for (const x of [0, 8, 57, 200, 385]) { n.click(x, y); n.check(`click ${x},${y}`); n.key('q'); n.check(`typed at ${x},${y}`); n.picture('typed'); n.key('del'); n.check(`deleted at ${x},${y}`); }
  n.click(8, TY); n.key('del'); n.check('delete at the very start');
  n.click(8, TY + 100); n.check('a click far below the text');
};

// a word longer than a line, words that just fit, returns at the edge
sections.note_words = () => {
  const n = notepad(), W = (c) => n.width[c.charCodeAt(0)];
  const fit = Math.floor(n.maxw() / W('m'));
  for (let i = 0; i < fit; i++) n.key('m');
  n.check('a line just full');
  n.key('m'); n.check('one more than fits'); n.picture('one more');
  n.key('del'); n.check('and deleted');
  n.key(' '); n.check('a space hanging past the edge'); n.key(' '); n.type('ab'); n.check('a word after it'); n.picture('after');
  for (let i = 0; i < 2 * fit; i++) { n.key('w'); if (i % 9 === 0) n.check('a long word ' + i); }
  n.check('a word longer than a line'); n.picture('long word');
  // delete and type inside it and around the breaks
  for (const [x, y] of [[8, TY + 8], [200, TY], [8, TY + 16]]) { n.click(x, y); n.check('click'); for (let i = 0; i < 4; i++) { n.key(' '); n.check('a space into the word'); n.picture('space'); n.key('del'); n.check('out again'); n.key('del'); n.check('one more out'); n.picture('out'); } }
};

// a change in one line moves a word to or from the line above
sections.note_reflow = () => {
  const n = notepad(), r = rng(SEED + 30);
  n.openFile('FLOW.TXT', Array.from({ length: 90 }, () => 'abcdefghijklmnop'.slice(0, r.rnd(1, 9))).join(' '));
  n.check('opened', {});
  n.jump(1); n.type(' '); n.click(8, TY);
  for (let round = 0; round < 45; round++) {
    const st = n.lines(), l = r.rnd(1, Math.min(st.length - 1, n.rows() - 1)), at = st[l] + r.rnd(0, 3);
    n.jump(Math.min(at, n.m.s.length));
    // the caret is moved by hand: an x typed and deleted puts it in the program's own variables too
    n.click(8 + r.rnd(0, 30), TY + 8 * (l - n.m.top));
    n.check(`round ${round}: click on row ${l}`);
    n.key(r.pick([' ', 'del', 'del', 'i', 'm']));
    n.check(`round ${round}: edit near the start of a line`);
  }
};

// the smallest case of it: a space typed into the first word of line 2 sends its first half up to line 1
sections.note_reflow_min = () => {
  const n = notepad(), W = (c) => n.width[c.charCodeAt(0)];
  // line 1: "m"s up to where "ab " still fits, so that "abcdefgh" does not
  let head = '';
  while ((head.length + 4) * W('m') <= n.maxw()) head += 'm';
  head += ' ';
  n.openFile('MIN.TXT', head + 'abcdefgh'); n.unsay(); n.check('opened');
  must(n.lines().length, 2, 'the test: two lines');
  n.jump(head.length + 2);
  n.key(' ');
  must(n.lines()[1], head.length + 3, 'the test: "ab " went up');
  n.check('"ab" moved up to line 1: line 1 must be painted again');
  console.log(`     reflow case: ${head.length - 1} "m"s, a space, "abcdefgh"; caret after "ab"; SPACE`);
};

sections.note_name = () => {
  const n = notepad();
  n.type('text');
  n.toolbar('name'); n.check('the name box');
  for (let i = 0; i < 9; i++) { n.key('del'); n.check('delete in the name ' + i); }
  for (const c of ['m', 'y', 'F', 'i', 'l', 'e', '_', '-', '.', 't', 'x', 't', 'z', 'z']) { n.key(c); n.check('the name, ' + c); }
  for (const c of [' ', '!', ':', ',', '/', '*', '=']) { n.key(c); n.check('not for a name: ' + c); }
  n.key('\r'); n.check('the name ended'); n.key('z'); n.check('typing goes to the text again'); n.picture('after name');
  n.toolbar('name'); n.click(60, TY + 8); n.check('a click in the text leaves the name'); n.key('k'); n.check('k in the text');
  for (const [x, y] of [[4, 14], [139, 25], [1, 12], [139, 13]]) { n.click(x, y); n.check(`the name box at ${x},${y}`); n.key('\r'); }
  for (const [x, y] of [[141, 19], [199, 19], [248, 19], [259, 19], [309, 19], [384, 19], [340, 25]]) { n.click(x, y); n.check(`beside the buttons at ${x}`); }
};

sections.note_files = () => {
  const n = notepad();
  n.type('The first file, saved.\rSecond line.');
  n.toolbar('save'); n.check('Save');
  must(n.file('NOTE.TXT'), n.m.s, 'NOTE.TXT on the card');
  n.type('!'); n.same('typed after Save'); n.d.setb(N.STATE, 0); n.click(20, TY);
  const first = n.file('NOTE.TXT');
  n.rename('two.txt'); n.check('renamed');
  n.toolbar('save'); n.check('Save as TWO.TXT');
  must(n.file('TWO.TXT'), n.m.s, 'TWO.TXT on the card'); must(n.file('NOTE.TXT'), first, 'NOTE.TXT untouched');
  n.rename('note.txt'); n.toolbar('open'); n.check('Open NOTE.TXT'); n.picture('opened');
  n.rename('two.txt'); n.toolbar('open'); n.check('Open TWO.TXT');
  n.rename('none.txt'); n.toolbar('open'); n.check('Open a file that is not there');
  n.d.setb(N.STATE, 0); n.m.state = 0; n.click(20, TY); n.check('after the failure');
  n.type('kept'); n.rename('a.b.c'); n.toolbar('save'); n.check('Save with a name that is none'); must(n.file('A.B.C'), null, 'nothing on the card');
  n.rename('abcdefghijkl'); n.toolbar('save'); n.check('Save with twelve letters');
  // an empty file
  n.openFile('EMPTY.TXT', ''); n.check('an empty file');
  n.toolbar('save'); n.check('saved empty'); must(n.file('EMPTY.TXT'), '', 'still empty');
  // a file over the limit
  n.openFile('BIG.TXT', 'y'.repeat(MAX + 1)); n.check('a file of 4097 bytes'); must(n.file('BIG.TXT').length, MAX + 1, 'left as it was');
  // the size saved is the length, after deletes
  n.d.setb(N.STATE, 0); n.m.state = 0; n.rename('s.txt'); n.type('abcdef'); n.key('del'); n.key('del'); n.toolbar('save'); n.check('saved after deletes'); must(n.file('S.TXT'), 'abcd', 'S.TXT');
};

// after Save or Open the word at the right of the toolbar goes with the next edit
sections.note_status = () => {
  const n = notepad();
  n.type('abc');
  n.toolbar('save'); n.check('Save');
  n.key('d'); n.check('a letter typed after Save ("Saved" must be gone, as K_PAINTALL paints it)');
  n.toolbar('open'); n.check('Open');
  n.key('e'); n.check('a letter typed after Open');
  n.toolbar('save'); n.key('del'); n.check('DELETE after Save');
};

sections.note_emptyname = () => {
  const n = notepad();
  n.toolbar('name'); for (let i = 0; i < 8; i++) n.key('del');
  n.check('an empty name');
  n.toolbar('save'); n.check('Save with an empty name');
  n.toolbar('name'); n.toolbar('open'); n.check('Open with an empty name');
};

sections.note_limit = () => {
  const n = notepad(), r = rng(SEED + 40);
  const words = (len) => { let s = ''; while (s.length < len) s += 'abcdefghijklmnopqrst'.slice(0, r.rnd(1, 11)) + (r.rnd(0, 14) ? ' ' : '\r'); return s.slice(0, len); };
  n.openFile('L.TXT', words(MAX - 3)); n.unsay(); n.check('4093 bytes'); n.picture('4093');
  n.type('12345'); n.check('typed past 4096'); must(n.d.wd(N.LEN), MAX, '4096 bytes and no more'); n.picture('full');
  n.key('del'); n.check('delete when full'); n.key('\r'); n.check('return into the last place'); n.key('\r'); n.check('return when full');
  n.toolbar('save'); n.check('Save 4096 bytes'); must(n.file('L.TXT'), n.m.s, 'L.TXT'); n.toolbar('open'); n.check('and open it'); 
  n.unsay();
  // the end of the text: the caret put there, shown by the next edit
  n.jump(MAX - 1); n.key('del'); n.check('near the end'); n.picture('end');
  for (let i = 0; i < 6; i++) { n.key('del'); n.check('delete at the end ' + i); }
  for (let y = TY; y < TY + 8 * n.rows(); y += 16) { n.click(120, y); n.check('click near the end ' + y); n.key('k'); n.check('typed near the end'); n.picture('k'); }
  for (let y = TY; y < TY + 100; y += 8) { n.click(8, TY); n.check('the top row clicked: ' + y); }
  // the far end back to the start
  n.key('del'); n.check('room for one');   // (the text is full: a key would do nothing and the moved caret not show)
  n.jump(0); n.key('a'); n.check('typed at the start again'); n.picture('start');
};

// more than 512 lines
sections.note_lines = () => {
  const n = notepad();
  n.openFile('R.TXT', 'a\r'.repeat(505)); n.unsay(); n.check('505 lines');
  n.jump(1010); n.type('b\rc\r'); n.check('near 512'); n.picture('near 512');
  for (let i = 0; i < 12; i++) { n.key('\r'); n.check(`return ${i}: ${n.m.s.length} bytes`); }
  n.type('past the last line'); n.check('typed beyond line 512'); 
  n.key('del'); n.check('delete beyond'); 
  n.click(8, TY); n.check('click at the top row'); n.click(100, TY + 8 * (n.rows() - 1)); n.check('click at the bottom row'); n.type('xy'); n.check('typed');
  n.jump(0); n.type('z'); n.check('back at the start'); n.picture('start');
  n.openFile('N.TXT', '\r'.repeat(MAX)); n.unsay(); n.check('4096 returns'); n.click(8, TY + 16); n.check('a click in them'); n.key('del'); n.check('one return deleted'); n.key('q'); n.check('a letter among them');
  n.openFile('O.TXT', 'o'.repeat(MAX)); n.unsay(); n.check('one word of 4096'); n.picture('one word'); n.click(100, TY + 40); n.check('click in it'); n.key('del'); n.check('delete in it'); n.key(' '); n.check('a space in it'); n.picture('space');
};

// a line of more than 255 characters (spaces may hang past the edge)
sections.note_spaces = () => {
  const n = notepad();
  const row = () => n.d.rect(4, TY, 40, 8);
  n.openFile('A.TXT', 'hi' + ' '.repeat(3)); n.check('hi'); const want = row();
  for (const k of [200, 253, 254, 300]) {
    n.d.setb(N.STATE, 0); n.openFile('S.TXT', 'hi' + ' '.repeat(k) + 'next'); n.same(`hi and ${k} spaces`);
    ok(row() === want, `"hi" followed by ${k} spaces: the first row no longer shows "hi"`);
  }
  n.d.paintOk('after the spaces');
};

sections.note_resize = () => {
  const n = notepad(), r = rng(SEED + 50);
  n.type('Resize me: the words of this text must wrap again when the window is made narrower or wider, and the caret must stay in view.');
  n.check('typed');
  for (const [dw, dh] of [[-120, 0], [-100, -40], [0, -60], [200, 0], [0, 80], [-300, 0], [300, -90], [0, -100], [0, 40], [-200, 60]]) {
    n.resize(dw, dh); n.resized();
    n.check(`after sizing by ${dw},${dh} to ${n.d.g().w} x ${n.d.g().h}`);
    // go on even if the wrap was stale: an edit wraps again
    n.rewrap();
    n.check('and after an edit');
  }
};
// the same with no edit in between: what is on the screen after the sizing
sections.note_resize_repaint = () => {
  const n = notepad();
  n.openFile('W.TXT', 'one two three four five six seven eight nine ten '.repeat(8)); n.check('opened');
  n.resize(-200, 0); n.resized();
  n.check('narrower'); n.picture('narrower');
  n.click(100, TY + 8); n.check('a click after sizing'); n.picture('click after sizing');
  n.key('x'); n.check('typing after sizing'); n.picture('typing after sizing');
};

sections.note_random = () => {
  const n = notepad(), r = rng(SEED + 60);
  let ops = 0;
  const WORDS = ['a', 'of', 'the', 'quick', 'brown', 'Window', 'MMMM', 'iii', 'x1', 'wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww'];
  const done = () => { ops++; return n.check(`random ${ops}`); };
  let fails = 0;
  while (ops < 700 && fails < 4) {
    const k = r.rnd(0, 99);
    let fine = true;
    if (k < 36) { for (const c of r.pick(WORDS).slice(0, r.rnd(1, 60))) { n.key(c); fine = done() && fine; if (!fine) break; } n.key(' '); }
    else if (k < 44) n.key('\r');
    else if (k < 60) { for (let i = r.rnd(1, 8); i && fine; i--) { n.key('del'); fine = done(); } }
    else if (k < 82) { n.click(r.rnd(0, Math.min(370, n.d.g().w - 18)), r.rnd(TY - 1, TY + 8 * n.rows() - 1)); }   // inside the window, off its grow box
    else if (k < 86) n.key(r.pick([...'.,;:!?-()']));
    else if (k < 90) n.move(r.pick([...'5678']));
    else if (k < 95) { n.toolbar(r.pick(['save', 'save', 'open'])); fine = done() && fine; n.click(r.rnd(0, Math.min(300, n.d.g().w - 18)), TY); }
    else if (k < 98) { n.toolbar('name'); n.key(r.pick(['del', 'a', '1'])); fine = done() && fine; n.key(r.pick(['del', 't'])); fine = done() && fine; n.key('\r'); }
    else { n.resize(r.rnd(-150, 150) & ~1, r.rnd(-60, 60)); n.resized(); n.rewrap(); }
    fine = done() && fine;
    if (k % 7 === 0) n.picture(`random ${ops}`);
    if (!fine) { fails++; n.rewrap(); }
  }
  n.picture('at the end');
  console.log(`     notepad: ${ops} checked operations, ${n.m.s.length} bytes, ${n.lines().length} lines`);
};

runSections();
