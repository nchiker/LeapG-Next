// The programs loaded from the card: Calculator, Puzzle, Notepad, each against a model written from its contract or its
// header comment (LeapG docs/CALCULATOR.md 5-6, docs/PUZZLE.md; the comments at the head of programs/*.asm).
//   node tools/build-desk.mjs && node tests/programs.mjs
// Environment: ONLY=section,...  SEED (default 1)  ALL=1 prints every failure.  PLANT=1: a fault is put into the model (and
// into the picture) of every section; every section must fail.
// Sections that check a rule the programs do not keep fail on purpose: see the faults in the report.
// Program memory is read from the program's data bank ($C000...), the places in programs/*.asm.
import { boot, diskOf, read, ok, eq, sections, runSections, rng, PLANT, PROGS, BANK, createMemoryDisk, current, Stop , DREC } from './harness.mjs';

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
// Notepad (the head of programs/notepad.asm, programs/filedlg.inc): a model of its text, caret, selection and Undo.
const N = { LEN: 0xC000, CUR: 0xC002, ANCH: 0xC004, SELON: 0xC006, TOP: 0xC008, NL: 0xC00A, DIRTY: 0xC013, MODE: 0xC014, EOL: 0xC016,
  MSG: 0xC018, UKIND: 0xC01A, CLICKT: 0xC026, WORDS: 0xC029, WIDTH: 0xC100, LINES: 0xC200 };
const F = { ON: 0xDF00, MODE: 0xDF01, COUNT: 0xDF02, SEL: 0xDF03, TOP: 0xDF04, ALL: 0xDF05, LEN: 0xDF07, NAME: 0xDF08, MSG: 0xDF26, COLS: 0xDF2E, ROWS: 0xDF2F, COLW: 0xDF30, LIST: 0xD800 };
const BUF = 0xA200, MAX = 7600, ROOM = 7680, MAXL = 1024, TX = 8, TY = 14, UMAX = 3072;
const SIGNS = { '!': '1', '@': '2', '#': '3', '$': '4', '%': '5', '&': '6', "'": '7', '(': '8', ')': '9', '_': '0', '<': 'r', '>': 't', ';': 'o', '"': 'p', '^': 'h', '-': 'j', '+': 'k', '=': 'l', ':': 'z', '?': 'c', '/': 'v', '*': 'b', ',': 'n', '.': 'm' };
const typed = (ch) => (ch === '\r' ? ['\n'] : ch === 'del' ? ['^', '0'] : SIGNS[ch] ? ['$', SIGNS[ch]] : ch >= 'A' && ch <= 'Z' ? ['^', ch.toLowerCase()] : [ch]);
// new keys (registers $20-$23)
const NK = { left: 0, right: 1, up: 2, down: 3, del: 10, pgup: 12, pgdn: 13, ctrl: 17 };

// lines: greedy, broken after the last space that fits, or inside a word longer than a line; spaces may hang past the edge;
// a return ends a line; at most 1024 lines are kept
function wrap(s, maxw, width) {
  const starts = [0];
  let ls = 0, full = false;
  const push = (p) => { if (starts.length < MAXL) { starts.push(p); ls = p; } else full = true; };
  for (let i = 0, x = 0, sp = -1; i < s.length && !full; i++) {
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

function notepad({ mouse = true, ...opts } = {}) {
  const d = open('NOTEPAD', opts);
  const nk = d.m.keyboard.newKeys;
  if (mouse) { d.m.added.mouse.plug(); d.run(3); }
  const bank = (slot) => d.peek(PROGS + 16 * d.w + slot) * BANK;
  const at = (a) => d.memory.ram[a >= 0xC000 ? bank(2) + a - 0xC000 : a >= 0xA000 ? bank(1) + a - 0xA000 : bank(0) + a - 0x8000];
  const zstr = (a) => { let r = ''; const c = (b) => (b < 0x8000 ? d.peek(b) : at(b)); for (let i = 0; i < 60 && c(a + i); i++) r += String.fromCharCode(c(a + i)); return r; };     // (the list's messages are the kernel's)
  const msg = () => (d.wd(N.MSG) ? zstr(d.wd(N.MSG)) : '');
  const fmsg = () => (d.wd(F.MSG) ? zstr(d.wd(F.MSG)) : '');
  const bytes = (a, n) => Array.from({ length: n }, (_, i) => at(a + i));
  const text = () => Buffer.from(bytes(BUF, d.wd(N.LEN))).toString('latin1');
  const width = bytes(N.WIDTH, 256);
  const m = { s: '', cur: 0, anch: 0, selon: 0, top: 0, name: '', dirty: 0, ukind: 0, upos: 0, uins: 0, gone: '', goal: null };
  const maxw = () => d.g().w - (TX + 16), rows = () => Math.max(1, Math.floor(Math.max(0, d.g().h - (TY + 11)) / 8));
  const lines = () => wrap(m.s, maxw(), width);
  const lineOf = (st, p) => { let l = st.length - 1; while (l && st[l] > p) l--; return l; };
  const extent = (st, l) => { let e = l + 1 < st.length ? st[l + 1] : m.s.length; if (e > st[l] && m.s[e - 1] === '\r') e--; return [st[l], e]; };
  const visible = () => { const cl = lineOf(lines(), m.cur), r = rows(); if (cl < m.top) m.top = cl; else if (cl - m.top > r - 1) m.top = cl - (r - 1); };
  const wsum = (a, b) => { let x = 0; for (let i = a; i < b; i++) x += width[m.s.charCodeAt(i)]; return x; };
  const posAt = (st, l, x) => {
    let [a, b] = extent(st, l);
    if (l + 1 < st.length && m.s[st[l + 1] - 1] !== '\r' && b > a) b--;
    let rest = Math.max(0, x), p = a;
    while (p < b && rest > width[m.s.charCodeAt(p)] >> 1) { rest = Math.max(0, rest - width[m.s.charCodeAt(p)]); p++; }
    return p;
  };
  const range = () => (m.selon && m.anch !== m.cur ? [Math.min(m.anch, m.cur), Math.max(m.anch, m.cur)] : null);
  const words = () => (m.s.match(/[^\x00- ]+/g) || []).length;
  const title = () => (m.name || 'Untitled') + (m.dirty ? ' *' : '');
  const moved = () => { if (m.ukind) m.ukind = 3; };

  const same = (what) => {
    const st = lines(), r = range();
    const got = { text: text(), cur: d.wd(N.CUR), sel: d.b(N.SELON) && d.wd(N.ANCH) !== d.wd(N.CUR) ? [d.wd(N.ANCH), d.wd(N.CUR)].sort((a, b) => a - b) : null,
      top: d.wd(N.TOP), lines: Array.from({ length: d.wd(N.NL) }, (_, i) => d.wd(N.LINES + 2 * i)).join(), title: d.title(d.w), dirty: d.b(N.DIRTY), words: d.wd(N.WORDS), undo: d.b(N.UKIND) };
    const want = { text: m.s, cur: m.cur, sel: r, top: m.top, lines: st.join(), title: title(), dirty: m.dirty, words: words(), undo: m.ukind };
    if (plant()) want.cur++;
    const short = (v) => (typeof v === 'string' && v.length > 120 ? v.slice(0, 60) + '...' + v.slice(-60) : v);
    const bad = Object.keys(want).filter((k) => JSON.stringify(got[k]) !== JSON.stringify(want[k]));
    return ok(!bad.length, `${what}: ${bad.map((k) => `${k} is ${JSON.stringify(short(got[k]))}, expected ${JSON.stringify(short(want[k]))}`).join('; ')}`);
  };
  const check = (what, { paint = true } = {}) => { const a = same(what); const b = !paint || d.paintOk(what); return a && b; };

  // ---- what is done to both
  const edit = (pos, del, ins, kind) => {
    if (m.s.length - del + ins.length > MAX) return false;
    if (kind === 1 && m.ukind === 1 && !del && m.upos + m.uins === pos) m.uins++;
    else if (kind === 2 && m.ukind === 2 && pos + 1 === m.upos && m.gone.length < UMAX) { m.upos = pos; m.gone = m.s[pos] + m.gone; }
    else if (del > UMAX) m.ukind = 0;
    else { m.ukind = kind; m.upos = pos; m.uins = ins.length; m.gone = m.s.slice(pos, pos + del); }
    m.s = m.s.slice(0, pos) + ins + m.s.slice(pos + del); m.cur = pos + ins.length; m.selon = 0; m.goal = null; m.dirty = 1; visible();
    return true;
  };
  const insert = (ch) => { const r = range(); edit(r ? r[0] : m.cur, r ? r[1] - r[0] : 0, ch, 1); };
  const back = () => { const r = range(); if (r) edit(r[0], r[1] - r[0], '', 3); else if (m.cur) edit(m.cur - 1, 1, '', 2); };
  const nkPress = (n, { caps = false, ctrl = false } = {}) => {
    if (caps) d.down(['^']);
    if (ctrl) nk[NK.ctrl >> 3] |= 1 << (NK.ctrl & 7);
    nk[n >> 3] |= 1 << (n & 7); d.turn(); d.turn(); nk[n >> 3] &= ~(1 << (n & 7));
    if (ctrl) nk[NK.ctrl >> 3] &= ~(1 << (NK.ctrl & 7));
    if (caps) d.up(['^']);
    d.settle();
  };
  const ctrlKey = (c) => { nk[NK.ctrl >> 3] |= 1 << (NK.ctrl & 7); d.press([c]); nk[NK.ctrl >> 3] &= ~(1 << (NK.ctrl & 7)); d.settle(); };
  const key = (ch) => { if (ch === 'del') back(); else insert(ch); d.press(typed(ch)); };
  const type = (s) => { for (const c of s) key(c); };
  const move = (k, { caps = false, ctrl = false } = {}) => {
    const r = range();
    if (caps) { if (!m.selon) { m.anch = m.cur; m.selon = 1; } } else m.selon = 0;
    const st = lines(), cl = lineOf(st, m.cur);
    let to = null;
    if (!caps && r && !ctrl && (k === 'left' || k === 'right')) to = k === 'left' ? r[0] : r[1];
    else if (ctrl && k === 'left') to = st[cl];
    else if (ctrl && k === 'right') to = posAt(st, cl, 100000);
    else if (k === 'left') to = Math.max(0, m.cur - 1);
    else if (k === 'right') to = Math.min(m.s.length, m.cur + 1);
    else {
      const by = k.startsWith('pg') ? Math.max(1, rows() - 1) : 1, down = k === 'down' || k === 'pgdn';
      if (m.goal === null) m.goal = wsum(st[cl], m.cur);
      let l = down ? cl + by : cl - by;
      if (down && l >= st.length) { l = st.length - 1; if (l === cl) l = null; }
      if (!down && l < 0) l = cl ? 0 : null;
      if (l === null) to = down ? m.s.length : 0;
      else m.cur = posAt(st, l, m.goal);
    }
    if (to !== null) { m.cur = to; m.goal = null; }
    moved(); visible();
    nkPress(NK[k], { caps, ctrl });
  };
  const posClick = (x, y) => { const st = lines(); return posAt(st, Math.min(st.length - 1, m.top + ((y - TY) >> 3)), Math.max(0, x - TX)); };
  const wordAt = (p) => { let a = p, b = p; while (a && m.s.charCodeAt(a - 1) > 32) a--; while (b < m.s.length && m.s.charCodeAt(b) > 32) b++; m.anch = a; m.cur = b; m.selon = 1; };
  // a click at x, unit y in the text; again = soon after one in the same place
  const click = (x, y, { caps = false, again = false } = {}) => {
    const p = posClick(x, y);
    if (!again) d.setb(N.CLICKT, 200);
    moved(); m.goal = null;
    if (caps) { if (!m.selon) m.anch = m.cur; m.cur = p; m.selon = 1; d.down(['^']); d.clickIn(x, y); d.up(['^']); d.settle(); return; }
    if (again) wordAt(p); else { m.cur = m.anch = p; m.selon = 1; }
    d.clickIn(x, y);
  };
  const drag = (x0, y0, x1, y1) => {
    d.setb(N.CLICKT, 200);
    m.cur = m.anch = posClick(x0, y0); m.selon = 1; moved(); m.goal = null;
    m.cur = posClick(x1, y1);
    const g = d.g();
    d.drag(g.x + x0, 2 * (g.y + y0), g.x + x1, 2 * (g.y + y1));
  };
  const selectAll = () => { m.anch = 0; m.cur = m.s.length; m.selon = 1; visible(); ctrlKey('a'); };
  let clip = '';
  const copy = () => { const r = range(); if (r) clip = m.s.slice(r[0], r[1]).slice(0, 4096); ctrlKey('c'); };
  const cut = () => { const r = range(); if (r && r[1] - r[0] <= 4096) { clip = m.s.slice(r[0], r[1]); edit(r[0], r[1] - r[0], '', 3); } ctrlKey('x'); };
  const paste = () => {
    if (clip) {
      const r = range();
      let can = true;
      if (r) { can = edit(r[0], r[1] - r[0], '', 3) && r[1] - r[0] <= UMAX; }
      const add = clip.slice(0, MAX - m.s.length), gone = r && can ? m.gone : '', pos = m.cur;
      m.s = m.s.slice(0, pos) + add + m.s.slice(pos); m.cur = pos + add.length; m.selon = 0; m.goal = null; m.dirty = 1;
      m.upos = pos; m.uins = add.length; m.gone = gone; m.ukind = can ? 3 : 0;
      visible();
    }
    ctrlKey('v');
  };
  const undo = () => {
    if (m.ukind) { m.s = m.s.slice(0, m.upos) + m.gone + m.s.slice(m.upos + m.uins); m.cur = m.upos + m.gone.length; m.ukind = 0; m.selon = 0; m.goal = null; m.dirty = 1; visible(); }
    ctrlKey('z');
  };
  // ---- files
  const loaded = (name, s) => Object.assign(m, { s, cur: 0, top: 0, selon: 0, name, dirty: 0, ukind: 0, goal: null });
  const openDialog = () => { ctrlKey('o'); };
  // through the list: the name typed, then ENTER
  const typeName = (n) => { for (const c of n.toLowerCase()) d.press(typed(c)); };
  const openFile = (name, raw) => {
    if (raw !== undefined) d.disk.put(name, Buffer.from(raw, 'latin1'));
    openDialog(); if (m.dirty) { d.arm(); d.press(['d']); } typeName(name); d.press(['\n']);
    loaded(name, Buffer.from(d.disk.get(name)).toString('latin1').replace(/\r\n|\n/g, '\r'));
  };
  const file = (n) => (d.disk.names().includes(n) ? Buffer.from(d.disk.get(n)).toString('latin1') : null);
  const resize = (dw, dh) => {
    const g = d.g(), x = g.x + g.w - 4, line = 2 * (g.y + g.h) - 6;
    const w = Math.max(96, Math.min(512 - g.x, g.w + dw)) & ~1, h = Math.max(24, Math.min(192 - g.y, g.h + dh));
    d.drag(x, line, x + dw, line + 2 * dh);
    for (let i = 0; i < 4; i++) d.turn();
    d.settle();
    must([d.g().w, d.g().h], [w, h], 'the window after its corner was dragged');
    visible();
  };
  // a choice from the program's menus: 0 File, 1 Edit, and the row
  const menu = (which, row) => {
    const bx = d.peek16(0x6D03 + 2 + 2 * which);
    d.warp(bx + 6, 7); d.buttonDown(); d.buttonUp();
    d.warp(d.peek16(0xE7E6) + 20, 2 * (10 + 8 * row) + 7); d.turn(); d.turn(); d.buttonDown(); d.buttonUp();
  };
  const away = () => { d.warp(2, 366); d.buttonDown(); d.buttonUp(); };
  return { d, m, width, lines, lineOf, extent, rows, maxw, range, same, check, key, type, insert, back, move, nkPress, ctrlKey, click, drag, selectAll, copy, cut, paste, undo,
    loaded, openDialog, typeName, openFile, file, resize, visible, menu, away, msg, fmsg, text, at, bytes, zstr, edit, get clip() { return clip; }, set clip(v) { clip = v; } };
}

// the colour of the paper just left of the text's top left letter cell, and inside it
const PALE = 6, WHITE = 15;
const paperAt = (n, x, y) => { const g = n.d.g(); return n.d.pixel(g.x + x, 2 * (g.y + y)); };
const LONG = 'Hello, world. This line is long enough that it has to wrap at a word before the edge of the window, I hope; then more.';

sections.note_typing = () => {
  const n = notepad();
  ok(n.width.slice(32, 127).every((w) => w >= 1 && w <= 9), 'the widths of the letters');
  n.check('at start');
  n.type(LONG); n.check('a long line');
  n.key('\r'); n.key('\r'); n.type('ABC xyz 0123456789'); n.type(Object.keys(SIGNS).join(''));
  n.check('signs and capitals');
  for (const k of [['^', '1'], ['^', '9'], ['^', '2'], ['$', 'a'], ['$', 'q']]) n.d.press(k);
  n.check('keys that type nothing');
  for (let i = 0; i < 25; i++) { n.key('del'); n.check('delete ' + i, { paint: i % 6 === 0 }); }
  for (let y = TY; y < TY + 32; y += 8) for (const x of [0, 8, 57, 200, 385]) { n.click(x, y); n.check(`click ${x},${y}`, { paint: false }); n.key('q'); n.check(`typed at ${x},${y}`); n.key('del'); n.check(`deleted at ${x},${y}`); }
  n.click(8, TY); n.key('del'); n.check('delete at the very start');
  n.click(8, TY + 100); n.check('a click far below the text');
  // Delete on a PC keyboard is a key of its own
  n.click(60, TY); n.back(); n.nkPress(NK.del); n.check('the Delete key');
};

sections.note_words = () => {
  const n = notepad(), W = (c) => n.width[c.charCodeAt(0)];
  const fit = Math.floor(n.maxw() / W('m'));
  n.type('m'.repeat(fit)); n.check('a line just full');
  n.key('m'); n.check('one more than fits'); n.key('del'); n.check('and deleted');
  n.key(' '); n.check('a space hanging past the edge'); n.key(' '); n.type('ab'); n.check('a word after it');
  n.type('w'.repeat(2 * fit)); n.check('a word longer than a line');
  for (const [x, y] of [[8, TY + 8], [200, TY], [8, TY + 16]]) { n.click(x, y); for (let i = 0; i < 3; i++) { n.key(' '); n.check('a space into the word'); n.key('del'); n.check('out again'); n.key('del'); n.check('one more out'); } }
};

// a change in one line moves a word to or from the line above
sections.note_reflow = () => {
  const n = notepad(), r = rng(SEED + 30);
  n.openFile('FLOW.TXT', Array.from({ length: 90 }, () => 'abcdefghijklmnop'.slice(0, r.rnd(1, 9))).join(' '));
  n.check('opened');
  for (let round = 0; round < 40; round++) {
    const st = n.lines(), l = r.rnd(1, Math.min(st.length - 1, n.rows() - 1));
    n.click(8 + r.rnd(0, 30), TY + 8 * (l - n.m.top)); n.check(`round ${round}: click on row ${l}`, { paint: false });
    n.key(r.pick([' ', 'del', 'del', 'i', 'm'])); n.check(`round ${round}: edit near the start of a line`);
  }
};

sections.note_select = () => {
  const n = notepad();
  n.type(LONG + '\rsecond paragraph here');
  n.drag(30, TY, 200, TY + 8); n.check('dragged over two rows'); ok(!!n.range(), 'something is selected');
  must(paperAt(n, TX + 100, TY), PALE, 'the selection is pale blue'); must(paperAt(n, TX + 2, TY), WHITE, 'and not before it');
  n.drag(200, TY + 8, 30, TY); n.check('dragged backwards');
  n.click(100, TY); n.check('a click clears it');
  n.click(150, TY + 16, { caps: true }); n.check('CAPS SHIFT + click');
  n.click(40, TY, { caps: true }); n.check('and again, the other way');
  n.click(60, TY); n.check('cleared', { paint: false }); n.click(60, TY, { again: true }); n.check('a second click takes the word');
  n.key('Z'); n.check('typed over the word');
  for (let i = 0; i < 6; i++) { n.move('right', { caps: true }); n.check('CAPS SHIFT + right', { paint: i === 5 }); }
  n.move('down', { caps: true }); n.check('CAPS SHIFT + down');
  n.move('left'); n.check('left goes to the selection\'s start');
  n.move('right', { caps: true }); n.move('right', { caps: true }); n.move('right'); n.check('right to its end');
  n.move('down', { caps: true }); n.back(); n.d.press(typed('del')); n.check('Delete takes the selection');
  n.selectAll(); n.check('Select All');
  n.key('q'); n.check('typed over all');
  // dragged below and above the text: it scrolls
  n.openFile('S.TXT', Array.from({ length: 80 }, (_, i) => 'row ' + i).join('\n'));
  const g = n.d.g();
  n.d.warp(g.x + 8, 2 * (g.y + TY)); n.d.buttonDown(); n.d.warp(g.x + 8, 2 * (g.y + g.h - 3)); for (let i = 0; i < 25; i++) n.d.turn();
  n.d.buttonUp();
  ok(n.d.wd(N.TOP) > 10 && n.d.wd(N.CUR) > 100, `held below the text: scrolled (top ${n.d.wd(N.TOP)}, caret ${n.d.wd(N.CUR)})`);
  must(n.d.wd(N.ANCH), 0, 'the selection starts where the button went down');
  n.d.paintOk('after dragging below');
  const top = n.d.wd(N.TOP);
  n.d.warp(g.x + 60, 2 * (g.y + TY + 40)); n.d.buttonDown(); n.d.warp(g.x + 60, 2 * (g.y + 3)); for (let i = 0; i < 10; i++) n.d.turn(); n.d.buttonUp();
  ok(n.d.wd(N.TOP) < top, 'held above: scrolled back');
  n.d.paintOk('after dragging above');
};

sections.note_caret = () => {
  const n = notepad();
  n.type(LONG + '\r\rshort\r' + LONG);
  for (const k of ['up', 'up', 'up', 'up', 'up', 'down', 'down', 'down', 'down', 'down', 'down', 'left', 'left', 'right', 'up']) { n.move(k); n.check('arrow ' + k, { paint: false }); }
  n.d.paintOk('after the arrows');
  for (const k of ['left', 'right']) { n.move(k, { ctrl: true }); n.check('Ctrl + ' + k + ': the line\'s end'); }
  n.move('up'); n.move('up'); n.move('right', { ctrl: true }); n.check('the end of a wrapped line');
  n.openFile('P.TXT', Array.from({ length: 100 }, (_, i) => 'line number ' + i).join('\n'));
  for (const k of ['pgdn', 'pgdn', 'pgdn', 'down', 'pgup', 'pgup', 'pgup', 'pgup', 'up', 'left']) { n.move(k); n.check('page ' + k); }
  for (let i = 0; i < 8; i++) n.move('pgdn');
  n.move('down'); n.check('past the last line: the very end');
  // held: it goes again
  for (let i = 0; i < 9; i++) n.move('pgup');
  const nk = n.d.m.keyboard.newKeys;
  nk[0] |= 1 << NK.right; for (let i = 0; i < 80; i++) n.d.turn(); nk[0] = 0; n.d.settle();
  ok(n.d.wd(N.CUR) >= 5, 'an arrow held down repeats: caret ' + n.d.wd(N.CUR));
  const c = n.d.wd(N.CUR);
  nk[0] |= 1 << NK.right; n.d.turn(); n.d.turn(); nk[0] = 0; n.d.settle();
  must(n.d.wd(N.CUR), c + 1, 'and a tap is one step');
};

// with no mouse the arrows are the pointer's, as everywhere
sections.note_nomouse = () => {
  const n = notepad({ mouse: false });
  n.type('abc def');
  const p = n.d.ptr();
  n.nkPress(NK.left); n.check('left arrow with no mouse: the caret stays');
  ok(n.d.ptr()[0] < p[0], 'and the pointer moved');
};

sections.note_clip = () => {
  const n = notepad();
  n.type('one two three\rfour');
  n.click(8, TY); n.move('right', { caps: true }); n.move('right', { caps: true }); n.move('right', { caps: true }); n.move('right', { caps: true });
  n.copy(); n.check('copy'); must(n.msg(), 'Copied', 'and says so');
  n.move('down'); n.paste(); n.check('paste'); n.paste(); n.check('paste again');
  n.undo(); n.check('undo the last paste');
  n.selectAll(); n.copy(); n.move('right'); n.paste(); n.check('the whole text pasted');
  n.drag(10, TY, 80, TY); n.cut(); n.check('cut'); n.paste(); n.check('and back');
  n.drag(10, TY, 80, TY); n.paste(); n.check('paste over a selection'); n.undo(); n.check('undone: the selection is back');
  // more than the clipboard holds
  n.openFile('BIG.TXT', 'abcdefg\n'.repeat(700)); n.selectAll(); n.copy(); must(n.msg(), 'Copied the first 4096', 'a long copy');
  n.cut(); n.check('a long cut is refused'); must(n.msg(), 'Cut takes 4096 at most', 'and says so');
  n.move('right'); n.paste(); n.check('pasting when nearly full'); must(n.msg(), 'The text is full', 'full');
  must(n.m.s.length, MAX, 'filled to the limit');
  n.key('q'); n.check('a letter more does nothing'); must(n.msg(), 'The text is full', 'and says why');
};

sections.note_undo = () => {
  const n = notepad();
  n.type('hello world'); n.undo(); n.check('a run of typing is one Undo'); n.undo(); n.check('once only');
  n.type('abcdefgh'); n.key('del'); n.key('del'); n.key('del'); n.undo(); n.check('a run of Delete'); 
  n.type('xy'); n.move('left'); n.type('123'); n.undo(); n.check('a move ends the run');
  n.selectAll(); n.key('n'); n.type('ew'); n.undo(); n.check('typing over a selection');
  n.openFile('U.TXT', 'z'.repeat(3073)); n.selectAll(); n.key('a'); n.check('too much to keep'); must(n.msg(), 'Too long to Undo', 'and says so'); n.undo(); n.check('so no Undo');
  n.openFile('V.TXT', 'z'.repeat(3072)); n.selectAll(); n.key('a'); n.undo(); n.check('3072 can be put back');
};

// a failure's box: up, painted right, and ENTER puts it away
const alertBox = (n, what) => { const { d } = n; d.settle(); must([d.b(N.MODE), d.dlg().state], [3, 3], what + ': said in a box'); d.paintOk(what + ': the box'); d.press(['\n']); d.settle(); must(d.b(N.MODE), 0, what + ': OK'); };

sections.note_files = () => {
  const n = notepad(), d = n.d;
  n.type('The first file.\rSecond line.');
  n.ctrlKey('s'); must(d.b(N.MODE), 1, 'Save with no name asks for one'); d.paintOk('the Save As list');
  d.press(['\n']); n.m.name = 'NOTE.TXT'; n.m.dirty = 0; n.check('saved under the name offered'); must(n.file('NOTE.TXT'), 'The first file.\nSecond line.', 'NOTE.TXT'); must(n.msg(), 'Saved', 'says so');
  n.key('!'); n.check('changed: a star'); n.ctrlKey('s'); n.m.dirty = 0; n.check('saved again'); must(n.file('NOTE.TXT'), 'The first file.\nSecond line.!', 'the new text');
  // Save As: typed name, the extension added
  n.menu(0, 3); must(d.b(N.MODE), 1, 'Save As from the menu'); n.typeName('two'); d.press(['\n']); n.m.name = 'TWO.TXT'; n.check('saved as TWO'); must(n.file('TWO.TXT'), n.file('NOTE.TXT'), 'the same text');
  // over a file: asked first
  n.key('2'); n.menu(0, 3); n.typeName('note.txt'); d.press(['\n']); must(n.fmsg(), 'That file is there. Replace it?', 'asked'); d.paintOk('the question');
  d.press([' ', '^']); must(d.b(F.ON), 1, 'Esc goes back'); must(n.file('NOTE.TXT'), 'The first file.\nSecond line.!', 'untouched');
  d.press(['\n']); d.press(['\n']); n.m.name = 'NOTE.TXT'; n.m.dirty = 0; n.check('replaced'); must(n.file('NOTE.TXT'), 'The first file.\nSecond line.!2', 'NOTE.TXT now');
  // names that are none
  n.menu(0, 3); n.typeName('a.b.c'); d.press(['\n']); must(n.fmsg(), 'Not a name: 8 letters, dot, 3', 'two dots'); d.paintOk('the refusal');
  d.press([' ', '^']); must(d.b(N.MODE), 0, 'Cancel'); n.check('nothing changed'); ok(!d.disk.names().includes('A.B.C'), 'no such file');
  // open: only what is there
  n.openDialog(); must(d.b(F.COUNT), 2, 'the .TXT files only'); d.press(['z']); d.press(['\n']); must(n.fmsg(), 'Not found', 'a name that matches nothing'); must(d.b(N.MODE), 1, 'still there');
  d.press(['0', '^']); d.press(['t']); d.press(['\n']); n.loaded('TWO.TXT', 'The first file.\rSecond line.!'); n.check('the first letter is enough');
  // by the pointer: click a name, click it again
  n.openDialog(); const colw = () => d.wd(F.COLW); d.boxClick(8 + 20, 39); must(Buffer.from(n.bytes(F.NAME, d.b(F.LEN))).toString(), 'NOTE.TXT', 'a click puts the name in the box'); d.paintOk('chosen');
  d.boxClick(8 + 20, 39); n.loaded('NOTE.TXT', 'The first file.\rSecond line.!2'); n.check('the second click opens');
  n.openDialog(); d.boxClick(8 + colw() + 20, 39); d.dlgClick(2); n.loaded('TWO.TXT', 'The first file.\rSecond line.!'); n.check('the Open button');
  n.openDialog(); d.dlgClick(1); must(d.b(N.MODE), 0, 'the Cancel button'); n.check('cancelled');
  // all files
  d.disk.put('OTHER.MD', Buffer.from('# md\r\nx\r\n')); n.openDialog(); must(d.b(F.COUNT), 2, 'kind'); d.dlgClick(0); ok(d.b(F.COUNT) >= 4, 'All files shows more: ' + d.b(F.COUNT)); d.paintOk('all files');
  n.typeName('other'); d.press(['\n']); n.loaded('OTHER.MD', '# md\rx\r'); n.check('opened from all files');
  // arrows in the list
  for (let i = 0; i < 40; i++) d.disk.put('F' + String(i).padStart(2, '0') + '.TXT', Buffer.from('file ' + i));
  n.openDialog(); n.nkPress(NK.down); n.nkPress(NK.down); n.nkPress(NK.right); d.paintOk('arrows'); must(d.b(F.SEL), 3, 'down from none takes the first, then down a row, then right');
  n.nkPress(NK.pgdn); n.nkPress(NK.pgdn); d.paintOk('paged'); ok(d.b(F.TOP) > 0, 'the list scrolled');
  const sel = d.b(F.SEL), name = n.zstr(F.LIST + 16 * sel); d.press(['\n']); n.loaded(name, n.file(name).replace(/\n/g, '\r')); n.check('ENTER opens the chosen ' + name);
};

sections.note_lineends = () => {
  const n = notepad();
  for (const [name, eol] of [['LF.TXT', '\n'], ['CRLF.TXT', '\r\n'], ['CR.TXT', '\r']]) {
    const raw = ['alpha', '', 'beta\tgamma', 'end', ''].join(eol);
    n.d.disk.put(name, Buffer.from(raw, 'latin1'));
    n.openDialog(); n.typeName(name); n.d.press(['\n']);
    n.loaded(name, raw.split(eol).join('\r')); n.check(name + ' opened');
    n.ctrlKey('s'); must(n.file(name), raw, name + ' saved as it was'); n.check(name + ' after Save');
    n.type('x'); n.ctrlKey('s'); n.m.dirty = 0; must(n.file(name), 'x' + raw, name + ' saved after a change'); n.check('and in memory');
  }
};

sections.note_failures = () => {
  const n = notepad(), d = n.d;
  const alert = (what) => alertBox(n, what);
  d.disk.put('HUGE.TXT', Buffer.alloc(ROOM + 1, 'y')); d.disk.put('OVER.TXT', Buffer.alloc(MAX + 1, 'y')); d.disk.put('FULL.TXT', Buffer.alloc(MAX, 'y'));
  n.type('keep me');
  n.ctrlKey('s'); d.press(['\n']); n.m.name = 'NOTE.TXT'; n.m.dirty = 0;
  n.openDialog(); n.typeName('huge'); d.press(['\n']); alert('too big'); n.check('a file too big for the buffer: the text is kept'); must(n.msg(), 'Too big to open (7600)', 'why');
  n.openDialog(); n.typeName('full'); d.press(['\n']); n.loaded('FULL.TXT', 'y'.repeat(MAX)); n.check('7600 characters open');
  n.openDialog(); n.typeName('over'); d.press(['\n']); alert('one over'); n.check('one more does not: the text is kept'); must(n.msg(), 'Too big to open (7600)', 'why');
  n.ctrlKey('n'); n.loaded('', ''); n.check('new');
  // the card gone
  n.type('abc'); d.disk.setMedia(false);
  n.openDialog(); must(d.b(N.MODE), 2, 'changed: asked first'); d.arm(); d.press(['d']); must(n.fmsg(), 'No card in the machine', 'the list says why'); d.paintOk('no card');
  d.press([' ', '^']); n.check('cancelled');
  n.ctrlKey('s'); must(d.b(N.MODE), 1, 'Save As with no card'); d.press(['\n']); must(n.fmsg(), 'No card in the machine', 'says so'); d.press([' ', '^']); n.check('text kept');
  d.disk.setMedia(true); n.ctrlKey('s'); d.press(['\n']); must(n.fmsg(), 'That file is there. Replace it?', 'the name offered is another file: asked');
  must(n.file('NOTE.TXT'), 'keep me', 'and not yet written'); d.press(['y']); n.m.name = 'NOTE.TXT'; n.m.dirty = 0; n.check('with the card back it saves'); must(n.file('NOTE.TXT'), 'abc', 'replaced');
  n.key('y'); n.check('changed again');
  d.disk.setMedia(false); n.ctrlKey('s'); alert('no card'); n.check('Save with no card'); must(n.msg(), 'No card', 'why');
  d.disk.setMedia(true); d.disk.setReadOnly(true); n.ctrlKey('s'); alert('locked'); n.check('Save to a locked card'); must(n.msg(), 'Not saved: card full or locked', 'why');
};

sections.note_confirm = () => {
  const n = notepad(), d = n.d;
  n.ctrlKey('n'); must(d.b(N.MODE), 0, 'New with nothing changed: at once');
  n.type('abc'); n.ctrlKey('n'); must(d.b(N.MODE), 2, 'asked'); d.paintOk('the question');
  d.press([' ', '^']); n.check('Esc keeps the text');
  n.ctrlKey('n'); d.dlgClick(1); n.check('the Cancel button');
  n.ctrlKey('n'); d.dlgClick(0); n.loaded('', ''); n.check('Don\'t save');
  n.type('one'); n.ctrlKey('n'); d.press(['\n']); must(d.b(N.MODE), 1, 'Save of an unnamed text: Save As'); d.press(['\n']); n.loaded('', ''); n.check('saved, then new'); must(n.file('NOTE.TXT'), 'one', 'what was saved');
  n.type('two'); n.menu(0, 0); d.press(['\n']); d.press([' ', '^']); n.check('Save As cancelled: nothing thrown away');
  n.menu(0, 1); d.arm(); d.press(['s']); n.typeName('b'); d.press(['\n']); must(d.b(N.MODE), 1, 'saved, then the Open list'); must(n.file('B.TXT'), 'two', 'B.TXT'); n.typeName('note'); d.press(['\n']); n.loaded('NOTE.TXT', 'one'); n.check('opened');
  n.type('1'); n.openDialog(); d.dlgClick(2); n.typeName('b'); d.press(['\n']); n.loaded('B.TXT', 'two'); n.check('Save button, then open'); must(n.file('NOTE.TXT'), '1one', 'saved on the way');
};

sections.note_menus = () => {
  const n = notepad(), d = n.d;
  const labels = () => Array.from({ length: d.peek(0xE7E4) }, (_, r) => { const a = 0xF080 + 4 * r; return String.fromCharCode(...d.bytes(d.peek16(a), d.peek(a + 2))); });
  const greyed = () => Array.from({ length: d.peek(0xE7E4) }, (_, r) => d.bytes(0xF083 + 4 * r, 1)[0] === 0);
  const openMenu = (i) => { d.warp(d.peek16(0x6D03 + 2 + 2 * i) + 6, 7); d.buttonDown(); d.buttonUp(); };
  openMenu(0); eq(labels().map((l) => l.replace(/ +\(.*/, '')), ['New', 'Open...', 'Save', 'Save As...', '', 'Close window', 'Return to desktop'], 'the File menu'); n.away();
  openMenu(1); eq(labels().map((l) => l.replace(/ +\(.*/, '')), ['Undo', '', 'Cut', 'Copy', 'Paste', '', 'Select All', '', 'Find...', 'Find next'], 'the Edit menu');
  must(greyed(), [true, true, true, true, true, true, false, true, false, false], 'nothing to undo, cut, copy or paste'); n.away();
  n.type('words here'); n.selectAll(); openMenu(1); must(greyed(), [false, true, false, false, true, true, false, true, false, false], 'with a selection'); n.away();
  n.copy(); openMenu(1); must(greyed()[4], false, 'and a clipboard'); n.away();
  n.menu(1, 2); n.edit(0, 10, '', 3); n.clip = 'words here'; n.check('Cut from the menu');
  n.menu(1, 4); n.m.s = 'words here'; n.m.cur = 10; n.m.ukind = 3; n.m.upos = 0; n.m.uins = 10; n.m.gone = ''; n.check('Paste');
  n.menu(1, 0); n.m.s = ''; n.m.cur = 0; n.m.ukind = 0; n.check('Undo');
  n.menu(1, 6); n.m.anch = 0; n.m.cur = 0; n.m.selon = 1; n.check('Select All of nothing');
  n.menu(0, 0); must(d.b(N.MODE), 2, 'New from the menu asks'); openMenu(0); must(d.peek(0xE7E0), 0, 'no menu opens over the question'); d.press([' ', '^']); d.settle(); n.check('Esc: as it was');
};

sections.note_scroll = () => {
  const n = notepad(), d = n.d;
  n.openFile('S.TXT', Array.from({ length: 200 }, (_, i) => 'line ' + i).join('\n'));
  n.check('opened');
  const g = d.g(), bar = g.x + g.w - 7, unit = (y) => 2 * (g.y + y);
  d.click(bar, unit(TY + 8 * n.rows() - 1)); eq(d.wd(N.TOP), 200 - n.rows(), 'a click at the bar\'s foot: the end'); d.paintOk('foot');
  d.click(bar, unit(TY)); eq(d.wd(N.TOP), 0, 'at its top: the start'); d.paintOk('top');
  d.drag(bar, unit(TY), bar, unit(TY + 4 * n.rows())); const mid = d.wd(N.TOP); ok(mid > 70 && mid < 130, 'dragged to the middle: ' + mid); d.paintOk('middle');
  d.drag(bar, unit(TY + 4 * n.rows()), bar, unit(2)); eq(d.wd(N.TOP), 0, 'dragged past the top');
  d.drag(bar, unit(TY + 4), bar, 383); eq(d.wd(N.TOP), 200 - n.rows(), 'and past the foot'); d.paintOk('past the foot');
  n.m.top = d.wd(N.TOP);
  n.key('z'); n.check('typing brings the caret back into view');
};

sections.note_limit = () => {
  const n = notepad(), r = rng(SEED + 40);
  const words = (len) => { let s = ''; while (s.length < len) s += 'abcdefghijklmnopqrst'.slice(0, r.rnd(1, 11)) + (r.rnd(0, 14) ? ' ' : '\n'); return s.slice(0, len); };
  n.openFile('L.TXT', words(MAX - 3)); n.check('7597 characters');
  n.type('12345'); n.check('typed past the limit'); must(n.d.wd(N.LEN), MAX, 'and no more');
  n.ctrlKey('s'); n.m.dirty = 0; n.check('saved'); must(n.file('L.TXT'), n.m.s.replace(/\r/g, '\n'), 'L.TXT');
  for (let i = 0; i < 8; i++) n.move('pgdn'); n.check('paged down');
  n.openFile('R.TXT', 'a\n'.repeat(1015)); n.check('1016 lines');
  for (let i = 0; i < 12; i++) n.move('pgdn'); n.type('b\rc\r'); n.check('near 1024 lines');
  for (let i = 0; i < 8; i++) n.key('\r'); n.check('past 1024 lines');
  // spaces hang past the edge: more than one call can draw
  n.openFile('SP.TXT', 'hi' + ' '.repeat(300) + 'next'); n.check('300 spaces');
};

sections.note_resize = () => {
  const n = notepad(), r = rng(SEED + 50);
  n.type('Resize me: the words of this text must wrap again when the window is made narrower or wider, and the caret must stay in view.');
  for (const [dw, dh] of [[-120, 0], [-100, -40], [0, -60], [200, 0], [0, 80], [-300, 0], [300, -90], [0, -100], [0, 40], [-200, 60]]) {
    n.resize(dw, dh);
    n.check(`after sizing by ${dw},${dh} to ${n.d.g().w} x ${n.d.g().h}`);
    n.key('z'); n.key('del'); n.check('and after an edit');
  }
  // the file list in a small window
  n.ctrlKey('s'); n.d.paintOk('the list in a small window'); n.d.press([' ', '^']); n.check('and out of it');
};

sections.note_random = () => {
  const n = notepad(), r = rng(SEED + 60);
  let ops = 0, fails = 0;
  const WORDS = ['a', 'of', 'the', 'quick', 'brown', 'Window', 'MMMM', 'iii', 'x1', 'wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww'];
  const done = (what) => { ops++; const fine = n.check(`random ${ops} ${what}`, { paint: ops % 3 === 0 }); if (!fine) fails++; return fine; };
  while (ops < 450 && fails < 3) {
    const k = r.rnd(0, 99), rowY = () => TY + r.rnd(0, n.rows() - 1) * 8 + r.rnd(0, 7), rowX = () => r.rnd(0, n.d.g().w - 24);
    if (k < 28) { n.type(r.pick(WORDS).slice(0, r.rnd(1, 40))); n.key(' '); done('typed'); }
    else if (k < 34) { n.key('\r'); done('return'); }
    else if (k < 46) { for (let i = r.rnd(1, 6); i; i--) n.key('del'); done('delete'); }
    else if (k < 60) { const a = r.pick(['left', 'right', 'up', 'down', 'pgup', 'pgdn']), o = { caps: r.rnd(0, 2) === 0 }; n.move(a, o); done('move ' + a); }
    else if (k < 68) { n.click(rowX(), rowY()); done('click'); }
    else if (k < 74) { n.drag(rowX(), rowY(), rowX(), rowY()); done('drag'); }
    else if (k < 78) { n.click(rowX(), rowY(), { caps: true }); done('caps click'); }
    else if (k < 82) { n.copy(); done('copy'); }
    else if (k < 85) { n.cut(); done('cut'); }
    else if (k < 90) { n.paste(); done('paste'); }
    else if (k < 94) { n.undo(); done('undo'); }
    else if (k < 96) { n.d.press(['^', r.pick([...'5678'])]); done('window moved'); }
    else if (k < 98) { n.ctrlKey('s'); if (n.d.b(N.MODE)) { n.d.press(['\n']); n.m.name = 'NOTE.TXT'; } n.m.dirty = 0; done('save'); }
    else { n.resize(r.rnd(-150, 150) & ~1, r.rnd(-60, 60)); done('resize'); }
  }
  console.log(`     notepad: ${ops} checked operations, ${n.m.s.length} bytes, ${n.lines().length} lines`);
};

// CAPS SHIFT or right Ctrl let go before the letter is no second press
sections.note_modifiers = () => {
  const n = notepad(), d = n.d, nk = d.m.keyboard.newKeys;
  const ctrl = (on) => { if (on) nk[NK.ctrl >> 3] |= 1 << (NK.ctrl & 7); else nk[NK.ctrl >> 3] &= ~(1 << (NK.ctrl & 7)); };
  const turns = (k = 3) => { for (let i = 0; i < k; i++) d.turn(); };
  // Ctrl first, then the letter; Ctrl let go first
  const early = (c) => { ctrl(true); turns(); d.down([c]); turns(); ctrl(false); turns(60); d.up([c]); d.settle(); };
  n.type('some words here');
  early('a'); n.m.anch = 0; n.m.cur = n.m.s.length; n.m.selon = 1; n.check('Ctrl + A, Ctrl let go first: all still there');
  early('c'); n.clip = n.m.s; n.check('Ctrl + C');
  n.move('right'); early('v'); n.m.s += n.clip; n.m.cur = n.m.s.length; n.m.ukind = 3; n.m.upos = n.m.s.length - n.clip.length; n.m.uins = n.clip.length; n.m.gone = ''; n.check('Ctrl + V: once');
  // CAPS SHIFT + a letter, CAPS SHIFT let go first
  d.down(['^', 'h']); turns(); d.up(['^']); turns(); d.up(['h']); d.settle(); n.insert('H'); n.check('one capital');
  // the letter first, then a modifier pressed
  d.down(['j']); turns(); d.down(['^']); turns(); ctrl(true); turns(); d.up(['^']); ctrl(false); turns(); d.up(['j']); d.settle(); n.insert('j'); n.check('one j');
  // SYMBOL SHIFT let go first
  d.down(['$', 'k']); turns(); d.up(['$']); turns(); d.up(['k']); d.settle(); n.insert('+'); n.check('one plus');
  // CAPS SHIFT + 0 is Delete: letting go of CAPS SHIFT types no 0
  d.down(['^', '0']); turns(); d.up(['^']); turns(); d.up(['0']); d.settle(); n.back(); n.check('one Delete');
  // and a held Delete still repeats
  const len = d.wd(N.LEN); d.down(['^', '0']); turns(80); d.up(['^', '0']); d.settle(); ok(d.wd(N.LEN) < len - 4, `Delete held repeats: ${len} -> ${d.wd(N.LEN)}`);
};

// an edit while the pointer's button is held
sections.note_held = () => {
  const n = notepad(), d = n.d, nk = d.m.keyboard.newKeys;
  const del = () => { nk[NK.del >> 3] |= 1 << (NK.del & 7); d.turn(); d.turn(); nk[NK.del >> 3] &= ~(1 << (NK.del & 7)); d.turn(); };
  const s = 'abcdefghijklmnopqrst';
  n.type(s);
  const g = d.g(), y = 2 * (g.y + TY), x = (p) => g.x + TX + [...s.slice(0, p)].reduce((a, c) => a + n.width[c.charCodeAt(0)], 0);
  d.warp(g.x + 300, y); d.buttonDown(); d.warp(x(17), y); d.turn(); d.turn();
  del(); d.warp(x(10), y); d.turn(); d.turn();
  ok(d.wd(N.ANCH) <= d.wd(N.LEN) && d.wd(N.CUR) <= d.wd(N.LEN), `inside the text: anchor ${d.wd(N.ANCH)}, caret ${d.wd(N.CUR)}, length ${d.wd(N.LEN)}`);
  del(); d.buttonUp();
  n.m.s = s.slice(0, 16); n.m.cur = 16; n.m.anch = 16; n.m.ukind = 3; n.m.upos = 17; n.m.uins = 0; n.m.gone = s.slice(17);
  must(n.text(), s.slice(0, 16), 'both Deletes, and no more'); d.paintOk('after');
  d.warp(x(0), y); d.buttonDown(); for (const c of 'xy') { d.down([c]); d.turn(); d.turn(); d.up([c]); d.turn(); d.warp(x(9), y); d.turn(); } d.buttonUp();
  must(n.text(), 'xy' + s.slice(0, 16), 'typed with the button held: nothing selected over'); d.paintOk('typed');
};

// the name offered to an unnamed text is not its file; the Replace question under a double click
sections.note_overwrite = () => {
  const n = notepad(), d = n.d;
  d.disk.put('NOTE.TXT', Buffer.from('PRECIOUS')); d.disk.put('KEEP.TXT', Buffer.from('KEEP ME'));
  n.type('new'); n.ctrlKey('s'); d.press(['\n']); must(n.fmsg(), 'That file is there. Replace it?', 'asked'); must(n.file('NOTE.TXT'), 'PRECIOUS', 'untouched');
  d.press([' ', '^']); d.press([' ', '^']);
  n.menu(0, 3); n.typeName('keep');
  const y = d.boxH() - 7, save = d.boxW() - 30;           // Save is at the right, and Replace comes up where it was
  d.boxClick(save, y); must(d.b(F.ON), 2, 'a click on Save asks'); d.paintOk('asking');
  d.click(d.peek16(DREC) + save, 2 * (d.peek(DREC + 2) + y) + 1); must(d.b(F.ON), 2, 'a second click at once does not replace'); must(n.file('KEEP.TXT'), 'KEEP ME', 'untouched');
  d.dlgClick(0); must(d.b(F.ON), 1, 'Cancel');
  d.dlgClick(2); d.dlgClick(1); must(n.file('KEEP.TXT'), 'new', 'the Replace button'); must(d.b(N.MODE), 0, 'and the list is gone');
};

// a CR LF file grown past what CR LF can be saved as
sections.note_crlf = () => {
  const n = notepad(), d = n.d;
  n.openFile('BIG.TXT', ('x'.repeat(28) + '\r\n').repeat(250));
  for (let i = 0; i < 95; i++) n.key('\r');
  n.ctrlKey('s'); must(n.msg(), 'Saved with LF: CR LF too big', 'says so'); n.m.dirty = 0; n.check('saved'); must(n.file('BIG.TXT'), n.m.s.replace(/\r/g, '\n'), 'as LF');
  for (let i = 0; i < 20; i++) n.key('del');
  n.ctrlKey('s'); n.m.dirty = 0; must(n.msg(), 'Saved', 'fits again'); must(n.file('BIG.TXT'), n.m.s.replace(/\r/g, '\r\n'), 'CR LF again');
};

// a failed open, mixed line ends, more lines than are laid out, a long paste
sections.note_open = () => {
  const n = notepad(), d = n.d;
  d.disk.put('OVER.TXT', Buffer.alloc(7650, 'y')); n.type('unsaved work');
  n.openDialog(); d.arm(); d.press(['d']); n.typeName('over'); d.press(['\n']); alertBox(n, 'too big'); n.m.ukind = 0; n.check('too big after Don\'t save: kept'); must(n.msg(), 'Too big to open (7600)', 'why');
  for (const [name, raw, out] of [['A.TXT', 'a\nb\rc\nd\n', 'a\nb\nc\nd\n'], ['B.TXT', 'a\nb\r\nc\r\nd\r\n', 'a\r\nb\r\nc\r\nd\r\n'], ['C.TXT', 'a\rb\rc\nd', 'a\rb\rc\rd']]) {
    n.openFile(name, raw); n.ctrlKey('s'); must(n.file(name), out, name + ': the commonest line end');
  }
  d.disk.put('LINES.TXT', Buffer.from('a\n'.repeat(1400))); n.openDialog(); n.typeName('lines'); d.press(['\n']); must(n.msg(), 'Only 1024 lines shown', 'says so'); must(d.wd(N.LEN), 2800, 'all of it is there');
  n.ctrlKey('a'); n.ctrlKey('c'); d.press(['z']); must(n.msg(), '', 'a short deletion: nothing to say'); 
  d.disk.put('P.TXT', Buffer.from('q'.repeat(3100))); n.openDialog(); d.arm(); d.press(['d']); n.typeName('p'); d.press(['\n']); n.ctrlKey('a'); n.ctrlKey('v'); must(n.msg(), 'Too long to Undo', 'a paste over a long selection');
};

// more files than the list; a name that is the start of another; "ABC."
sections.note_names = () => {
  const n = notepad(), d = n.d;
  for (let i = 0; i < 120; i++) d.disk.put('F' + String(i).padStart(3, '0') + '.TXT', Buffer.from('file ' + i));
  n.openDialog(); must(d.b(F.COUNT), 96, 'the list'); must(n.fmsg(), 'List cut at 96: type a name', 'says so'); d.paintOk('cut');
  n.typeName('zz'); d.press(['\n']); must(n.fmsg(), 'Not found', 'no such file'); must(d.b(F.LEN), 2, 'the box as typed');
  d.press(['0', '^']); d.press(['0', '^']); n.typeName('f110'); d.press(['\n']); n.loaded('F110.TXT', 'file 110'); n.check('a file past the list');
  const m = notepad(), e = m.d;
  e.disk.put('NOTE.TXT', Buffer.from('note')); e.disk.put('NOTE-1.TXT', Buffer.from('one'));
  m.openDialog(); m.typeName('note'); e.press(['\n']); m.loaded('NOTE.TXT', 'note'); m.check('NOTE is NOTE.TXT, not NOTE-1.TXT');
  m.menu(0, 3); m.typeName('abc.'); e.press(['\n']); m.m.name = 'ABC.TXT'; m.check('"ABC." is ABC'); must(m.file('ABC.TXT'), 'note', 'saved');
};

runSections();
