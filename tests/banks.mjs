// Bigger programs (docs/LOADING.md, "LX"): pages, K_BANK, K_MOVE, the streamed read, the clipboard's bank.
//   node tools/build-desk.mjs && node tests/banks.mjs
import { read, boot, assemble, createMemoryDisk, ok, eq, sections, runSections, rng, PROGS, BMAP, POOL, NBANK, BANK, PLANT, current, sym, Stop } from './harness.mjs';

const { machineFor } = await import('../vendor/hw-core/core/config.js');
const { createSlowDisk } = await import('../vendor/hw-core/core/storage-part.js');
const API = 'tests/fixtures/multi.asm';
const PAGES = 0x7E00, FOPEN = 0xF076, CLIPBANK = POOL - 1;
const NC = 2, ND = 3, NP = NC + ND;
const MULTI = assemble('MULTI', API);
const OTHER = assemble('OTHER', API, ['-DFILL=100', '-DSMALL']);
const HANGIP = assemble('HANGIP', API, ['-DHANGI']);
const planted = new Set();
const must = (got, want, what) => eq(got, PLANT && !planted.has(current()) && planted.add(current()) ? [want, 'planted'] : want, what);
const same = (a, b) => a.length === b.length && a.every((v, i) => v === b[i]);

function machine(files = { MULTI }, seed = 1, memory) {
  const disk = createMemoryDisk(Object.fromEntries(Object.entries(files).map(([n, b]) => [n.includes('.') ? n : n + '.LGP', b])));
  const d = boot(disk, { seed, memory });
  d.press(['x']); d.press(['x']);
  d.ram = d.memory.ram;
  d.bmap = () => d.bytes(BMAP, NBANK);
  d.pages = (w) => d.bytes(PAGES + 32 * w, 32);
  d.base = (w) => d.bytes(PROGS + 16 * w, 3);
  d.bank = (b) => d.ram.slice(b * BANK, (b + 1) * BANK);
  d.find = (name) => d.order().find((w) => String.fromCharCode(...d.bytes(PROGS + 16 * w + 3, 8).filter(Boolean)) === name);
  // its data bank, at its own addresses
  d.get = (w, a, n = 1) => d.ram.slice(d.base(w)[2] * BANK + a - 0xC000, d.base(w)[2] * BANK + a - 0xC000 + n);
  d.put = (w, a, v) => d.ram.set(v, d.base(w)[2] * BANK + a - 0xC000);
  d.put16 = (w, a, v) => d.put(w, a, [v & 255, v >> 8]);
  d.word = (w, a) => { const b = d.get(w, a, 2); return b[0] | (b[1] << 8); };
  // by the list, which remembers its row: to the top first
  d.open = (name) => {
    const names = disk.names().filter((n) => n.endsWith('.LGP')).map((n) => n.slice(0, -4)).sort();
    d.press(['3']);
    for (let i = 0; i < names.length; i++) d.press(['k'], 1);
    for (let i = 0; i < names.indexOf(name); i++) d.press(['j'], 1);
    d.press(['\n']);
    const w = d.order()[0];
    d.press(['3']); d.press(['x']);
    return w;
  };
  d.fileNotOpen = (what) => must(d.peek(FOPEN), 0, what + ': no file left open');
  return d;
}
const owned = (d, w) => d.bmap().map((v, i) => (v === w + 1 ? i : -1)).filter((i) => i >= 0);
const sorted = (a) => [...a].sort((x, y) => x - y);
// the program loaded: every bank what its file says
function loaded(d, w, file, fill, what) {
  const pages = d.pages(w).slice(0, NP), banks = [...d.base(w), ...pages];
  must(sorted(banks), owned(d, w), what + ': the bank map gives it exactly its banks');
  ok(banks.every((b) => b >= POOL && b < NBANK) && new Set(banks).size === 3 + NP, what + ': banks ' + banks);
  must(d.pages(w).slice(NP), Array(32 - NP).fill(0), what + ': the rest of its page entry');
  const baselen = file[55] | (file[56] << 8);
  for (let i = 0; i < 2; i++) {
    const want = new Uint8Array(BANK); want.set(file.slice(i * BANK, Math.min(baselen, (i + 1) * BANK)));
    must(same(d.bank(banks[i]), want), true, `${what}: base code bank ${i}`);
  }
  for (let i = 0; i < NC; i++) must(same(d.bank(pages[i]), file.slice(baselen + i * BANK, baselen + (i + 1) * BANK)), true, `${what}: code page ${i}`);
  must([...d.get(w, 0xC000, 1), ...d.get(w, 0xC010, ND)], [0x5A, 0, 0, 0], what + ': init ran, the data pages started as zeros');
  must([...d.get(w, 0xC030, NC)], [7 + fill, 0x17 + fill], what + ': each code page ran from slot 5');
  must([...d.get(w, 0xC060, 3)], [255, 255, 0], what + ': K_BANK refuses pages it has not, takes 255');
}

// all 224 banks of the board in the pool, and only those fitted on a smaller machine (register $18)
sections.pool = () => {
  const d = machine();
  const clean = d.bmap();
  must([NBANK, clean.filter((v) => !v).length], [224, 224 - POOL], 'all the board\'s banks are in the pool');
  for (let b = POOL; b < 200; b++) d.poke(BMAP + b, 255);
  const held = d.bmap();
  for (let b = 200; b < NBANK; b++) d.ram.fill(0xA5, b * BANK, (b + 1) * BANK);
  const w = d.open('MULTI');
  loaded(d, w, MULTI, 0, 'high banks');
  ok([...d.base(w), ...d.pages(w).filter(Boolean)].every((b) => b >= 200), 'from 200 up');
  d.put(w, 0xC100, [224 - 200 - 3 - NP]); d.press(['t']);
  must([d.get(w, 0xC001)[0], owned(d, w).length, owned(d, w).at(-1)], [0, 24, 223], 'data pages up to the last bank');
  ok(d.pages(w).slice(NP).filter(Boolean).every((b) => !d.bank(b).some(Boolean)), 'all zeros');
  d.paintOk('running from high banks');
  d.press(['x']);
  must(d.bmap(), held, 'closed: all back');
};

sections.pool512 = () => {
  const d = machine({ MULTI }, 1, 'plus-512k');
  must(d.bmap().slice(64), Array(NBANK - 64).fill(255), 'banks not fitted are never given out');
  must(d.bmap().filter((v) => !v).length, 64 - POOL, 'the rest are free');
  const w = d.open('MULTI');
  loaded(d, w, MULTI, 0, 'on 512K');
  ok([...d.base(w), ...d.pages(w).filter(Boolean)].every((b) => b < 64), 'banks that are there');
};

sections.load = () => {
  const d = machine();
  const clean = d.bmap();
  eq(clean.slice(0, POOL), Array(POOL).fill(255), 'the kernel\'s banks');
  const w = d.open('MULTI');
  loaded(d, w, MULTI, 0, 'MULTI');
  must(String.fromCharCode(...d.get(w, 0xC050, 5)), 'BASE5', 'slot 5 is its own code again after 255');
  d.paintOk('drawn from a page');
  for (const [p, want] of [[0, 0x3E], [NC, 0], [1, 0x3E]]) {
    d.put(w, 0xC100, [p]); d.press(['b']);
    must([d.get(w, 0xC001)[0], d.get(w, 0xC110)[0]], [0, want], 'K_BANK ' + p);
  }
  d.put(w, 0xC100, [NP]); d.press(['b']);
  must([d.get(w, 0xC001)[0], String.fromCharCode(...d.get(w, 0xC110, 5))], [1, 'BASE5'], 'no such page: each call starts with the base slot 5');
  d.press(['^', '8']); d.paintOk('moved: drawn again from the page');
  d.press(['x']);
  must([d.bmap(), d.pages(w), d.base(w)], [clean, Array(32).fill(0), [0, 0, 0]], 'closed: all banks back');
  for (let i = 0; i < 12; i++) { const v = d.open('MULTI'); loaded(d, v, MULTI, 0, 'again ' + i); d.press(['x']); if (!eq(d.bmap(), clean, 'banks back ' + i)) break; }
};

// data pages taken and given back while running (API 15)
sections.take = () => {
  const d = machine({ MULTI, OTHER });
  const o = d.open('OTHER'), w = d.open('MULTI');
  const clean = d.bmap(), before = d.pages(w);
  const ask = (k, n) => { d.put(w, 0xC100, [n]); d.put(w, 0xC001, [9]); d.press([k]); return d.get(w, 0xC001)[0]; };
  const count = () => d.pages(w).filter(Boolean).length;
  must([ask('g', 1), count(), d.bmap()], [1, NP, clean], 'a page it was loaded with is not given back');
  // banks handed out again must come back as zeros
  for (let b = 0; b < NBANK; b++) if (!clean[b]) d.ram.fill(0xA5, b * BANK, (b + 1) * BANK);
  must([ask('t', 4), d.get(w, 0xC110)[0], count()], [0, NP, NP + 4], 'four more: the first is the next number');
  const got = d.pages(w).slice(NP, NP + 4);
  ok(got.every((b) => b >= POOL && !d.ram.slice(b * BANK, (b + 1) * BANK).some(Boolean)), 'all zeros');
  must(sorted([...d.base(w), ...d.pages(w).filter(Boolean)]), owned(d, w), 'the bank map says they are its own');
  must(d.pages(w).slice(0, NP), before.slice(0, NP), 'the others stay');
  d.put(w, 0xC100, [NP + 3]); d.press(['b']); must(d.get(w, 0xC001)[0], 0, 'K_BANK reaches the last');
  must([ask('t', 32 - NP - 4 + 1), count()], [1, NP + 4], 'more than 32 in all: refused');
  must([ask('t', 32 - NP - 4), count(), d.get(w, 0xC110)[0]], [0, 32, NP + 4], 'to 32');
  must(sorted([...d.base(w), ...d.pages(w)]), owned(d, w), '35 banks its own');
  must([ask('t', 0), count()], [0, 32], 'none more');
  d.put(w, 0xC100, [31]); d.press(['b']); must(d.get(w, 0xC001)[0], 0, 'page 31');
  must([ask('g', 32 - NP + 1), count()], [1, 32], 'more than were taken: refused');
  must([ask('g', 2), count()], [0, 30], 'two back');
  must(sorted([...d.base(w), ...d.pages(w).filter(Boolean)]), owned(d, w), 'the map follows');
  d.put(w, 0xC100, [30]); d.press(['b']); must(d.get(w, 0xC001)[0], 1, 'given back: no such page');
  must([ask('g', 30 - NP), d.bmap(), d.pages(w)], [0, clean, before], 'all of them: as it was loaded');
  // no memory: nothing taken
  const free = d.bmap().map((v, b) => (v ? -1 : b)).filter((b) => b >= 0), keep = free.slice(0, 2);
  for (const b of free) if (!keep.includes(b)) d.poke(BMAP + b, 255);
  const full = d.bmap();
  must([ask('t', 3), d.bmap(), count()], [1, full, NP], 'two banks free, three asked: refused, none taken');
  must([ask('t', 2), count()], [0, NP + 2], 'two will do');
  for (const b of free) if (!keep.includes(b)) d.poke(BMAP + b, 0);
  d.press(['x']);
  must([d.pages(w), owned(d, w)], [Array(32).fill(0), []], 'closed: all back');
  ok(o !== w, 'two windows');
};

sections.refuse = () => {
  // a free bank short of what it needs: refused by count, nothing taken or written
  const d = machine({ MULTI });
  d.press(['3']);
  const real = d.bmap(), free = real.map((v, b) => (v ? -1 : b)).filter((b) => b >= 0);
  const snap = () => [d.order(), d.bmap(), d.bytes(PROGS, 224), d.bytes(PAGES, 448), d.bytes(0xE100, 224)];
  for (const n of [0, 2, 3, NP + 2]) {
    const keep = free.slice(-n || free.length);
    for (const b of free) if (n === 0 || !keep.includes(b)) d.poke(BMAP + b, 255);
    const s0 = snap(), r0 = d.ram.slice(POOL * BANK), p0 = d.picture();
    d.press(['\n']);
    must(snap(), s0, n + ' banks free: nothing changes');
    ok(same(d.ram.slice(POOL * BANK), r0), n + ' banks free: no bank written');
    ok(!same(d.picture(), p0), n + ' banks free: a line says so');
    d.fileNotOpen(n + ' banks free');
    d.press(['z']); ok(same(d.picture(), p0), n + ': the line goes');
    for (const b of free) d.poke(BMAP + b, 0);
  }
  const keep = free.filter((_, i) => i % 3 === 1).slice(0, NP + 3);
  for (const b of free) if (!keep.includes(b)) d.poke(BMAP + b, 255);
  d.press(['\n']);
  const w = d.find('MULTI');
  if (!ok(w !== undefined, 'just enough banks: loaded')) return;
  loaded(d, w, MULTI, 0, 'just enough');
  must(owned(d, w), keep, 'the free ones are the ones taken');
};

sections.badfiles = () => {
  const patch = (at, ...v) => { const b = Uint8Array.from(MULTI); b.set(v, at); return b; };
  const len = MULTI.length, baselen = MULTI[55] | (MULTI[56] << 8);
  const grow = new Uint8Array(len + 1); grow.set(MULTI);
  const bad = {
    CUT1: MULTI.slice(0, len - 1), CUTPAGE: MULTI.slice(0, len - BANK), CUTBASE: MULTI.slice(0, baselen - 1), CUTMID: MULTI.slice(0, baselen + 100),
    CUT57: MULTI.slice(0, 57), CUT56: MULTI.slice(0, 56), CUT22: MULTI.slice(0, 22), LONG: grow,
    NC33: patch(53, 33, 0), ND33: patch(53, 0, 33), SUM33: patch(53, 17, 16), NC255: patch(53, 255, 2),
    SHORTB: patch(55, 56, 0), LONGB: patch(55, 1, 0x40), MARKY: patch(13, 89), NEW: patch(14, 200),
    NCMORE: patch(53, 3), NCLESS: patch(53, 1),
  };
  const d = machine({ MULTI, ...bad });
  const clean = d.bmap(), names = Object.keys(bad);
  const order = d.disk.names().map((n) => n.slice(0, -4)).sort();
  d.press(['3']);
  let sel = 0;
  const select = (name) => { const i = order.indexOf(name); while (sel !== i) { d.press([sel < i ? 'j' : 'k'], 1); sel += sel < i ? 1 : -1; } };
  for (const name of names) {
    select(name);
    const p0 = d.picture(), z = d.order();
    d.press(['\n']);
    must([d.order(), d.bmap(), d.bytes(PAGES, 448).some(Boolean)], [z, clean, false], name + ': refused, no bank kept');
    ok(!same(d.picture(), p0), name + ': a line says so');
    d.fileNotOpen(name);
    d.paintOk(name);
    d.press(['z']);
  }
  // the card failing part way, after the banks are taken
  const read = d.disk.read.bind(d.disk);
  for (const after of [1, 8, 40, 70]) {
    let n = 0;
    d.disk.read = (...a) => (++n > after ? { error: 6 } : read(...a));
    select('MULTI'); d.press(['\n']);
    d.disk.read = read;
    ok(n > after, after + ': the fault was reached');
    must([d.find('MULTI'), d.bmap(), d.bytes(PAGES, 448).some(Boolean)], [undefined, clean, false], `read ${after} fails: all given back`);
    d.fileNotOpen('failed read');
    d.paintOk('after a failed read'); d.press(['z']);
  }
  select('MULTI'); d.press(['\n']);
  const w = d.find('MULTI');
  if (ok(w !== undefined, 'the good one still loads')) loaded(d, w, MULTI, 0, 'after the bad ones');
};

// the program's memory as K_MOVE sees it
function model(d, w) {
  const mine = Buffer.concat(d.base(w).map((b) => d.bank(b)));
  const pages = Buffer.concat(d.pages(w).slice(0, NP).map((b) => d.bank(b)));
  return { mine, pages };
}
function apply(m, sp, so, dp, dof, len) {
  const end = (p, o) => {
    if (p === 255) return o >= 0x8000 && o + len <= 0xE000 ? [m.mine, o - 0x8000] : null;
    return p < NP && o < BANK && p * BANK + o + len <= NP * BANK ? [m.pages, p * BANK + o] : null;
  };
  const from = end(sp, so), to = end(dp, dof);
  if (!from || !to) return false;
  Buffer.from(from[0].subarray(from[1], from[1] + len)).copy(to[0], to[1]);
  return true;
}
const block = (sp, so, dp, dof, len) => [sp, so & 255, so >> 8, dp, dof & 255, dof >> 8, len & 255, len >> 8];

sections.move = () => {
  const d = machine({ MULTI, OTHER });
  const o = d.open('OTHER'), w = d.open('MULTI');
  const R = rng(Number(process.env.SEED ?? 1));
  const offset = () => R.pick([0, 1, R.rnd(0, 8191), 8191, 4095, 4096]);
  const length = () => R.pick([0, 1, 2, R.rnd(1, 300), R.rnd(1, 9000), R.rnd(1, 40000), 4096, 4097, 8192, 8193]);
  for (let b = 0; b < NP; b++) { const bank = d.pages(w)[b] * BANK; for (let i = 0; i < BANK; i += 1) d.ram[bank + i] = R.rnd(0, 255); }
  // (banks 0-7 hold the kernel's own variables, 14-16 the built-ins', which count seconds)
  const foreign = () => Array.from({ length: NBANK }, (_, b) => b).filter((b) => !owned(d, w).includes(b) && (b >= POOL || (b >= 8 && b < 14))).map((b) => d.bank(b));
  const theirs = foreign(), map = d.bmap();
  let done = 0, refused = 0;
  const one = (sp, so, dp, dof, len, what) => {
    d.put(w, 0xC120, block(sp, so, dp, dof, len)); d.put(w, 0xC001, [9]);
    const m = model(d, w), good = apply(m, sp, so, dp, dof, len);
    d.press(['m']);
    good ? done++ : refused++;
    const carry = d.get(w, 0xC001)[0];
    m.mine[0x4001] = carry;                    // (the program notes it)
    const got = model(d, w);
    return must([carry, same(got.mine, m.mine), same(got.pages, m.pages)], [good ? 0 : 1, true, true], `${what}: K_MOVE ${sp}:${so} to ${dp}:${dof} length ${len}`);
  };
  // the edges
  const E = NP * BANK;
  for (const c of [
    [0, 0, 1, 0, 8192], [NC, 100, NC, 101, 20000], [NC, 101, NC, 100, 20000], [0, 0, 0, 0, E], [0, 0, 0, 1, E - 1], [0, 1, 0, 0, E - 1], [0, 0, 0, 0, 1],
    [NP - 1, 8191, 0, 0, 1], [NP - 1, 8191, 0, 0, 2], [NP, 0, 0, 0, 1], [0, 0, NP, 0, 1], [0, 8192, 1, 0, 1], [254, 0, 0, 0, 1], [NP, 0, 0, 0, 0],
    [255, 0x8000, 2, 0, 0x6000], [255, 0x7FFF, 2, 0, 1], [255, 0xDFFF, 2, 0, 1], [255, 0xDFFF, 2, 0, 2], [255, 0xE000, 2, 0, 1], [255, 0xC400, 255, 0xFFFF, 1], [2, 0, 255, 0xE000, 1], [2, 0, 255, 0xC400, 0x1C00], [2, 0, 255, 0xC400, 0x1C01],
    [2, 0, 255, 0xFFFE, 4], [2, 0, 255, 0x0000, 4], [0, 0, 3, 0, 65535], [255, 0x9000, 1, 7000, 9000],
    [255, 0xC400, 255, 0xC401, 7000], [255, 0xC401, 255, 0xC400, 7000], [1, 5, 255, 0xC800, 100],
  ]) if (!one(...c, 'edge')) return;
  // random
  for (let n = 0; n < Number(process.env.OPS ?? 160); n++) {
    const len = length();
    const src = R.rnd(0, 3) ? [R.rnd(0, NP - 1), offset()] : [255, R.rnd(0x8000, 0xDFFF)];
    // into its own memory only above the variables: the code and what the test reads stay
    const toMine = !R.rnd(0, 3);
    let dst = toMine ? [255, R.rnd(0xC400, 0xDFFF)] : [R.rnd(0, NP - 1), offset()];
    if (!toMine && src[0] !== 255 && !R.rnd(0, 2)) dst = [src[0], Math.max(0, Math.min(8191, src[1] + R.rnd(-300, 300)))];   // overlaps
    if (!one(...src, ...dst, len, 'random ' + n)) return;
  }
  console.log(`     ${done} moves made, ${refused} refused`);
  const after = foreign();
  must([after.every((b, i) => same(b, theirs[i])), d.bmap()], [true, map], 'no other bank changed');
  // the other program cannot reach these, nor these it: each page number means its own
  d.open('OTHER');
  const mineBefore = model(d, w);
  d.put(o, 0xC120, block(255, 0xC400, 0, 0, 100)); d.put(o, 0xC400, Array(100).fill(0xEE)); d.press(['m']);
  must([d.get(o, 0xC001)[0], d.bank(d.pages(o)[0])[0], same(model(d, w).pages, mineBefore.pages)], [0, 0xEE, true], 'the other writes its own page 0');
  d.press(['x']);
  must([owned(d, o), same(model(d, w).pages, mineBefore.pages), owned(d, w).length], [[], true, 3 + NP], 'closing one leaves the other');
};

sections.stream = () => {
  const R = rng(5);
  const bytes = (n) => Uint8Array.from({ length: n }, () => R.rnd(0, 255));
  const d = machine();
  const w = d.open('MULTI');
  const cases = [[0, 100], [1, 1], [255, 256], [256, 256], [257, 256], [700, 1], [4000, 100], [4096, 2048], [8192, 257], [12345, 2048], [20000, 2047], [24576, 1999]];
  cases.forEach(([n, chunk], i) => {
    const file = bytes(n), name = `D${i}.BIN`;
    d.disk.put(name, file);
    d.put(w, 0xC140, Buffer.from(name + '\0'));
    d.put16(w, 0xC130, chunk); d.put(w, 0xC132, [NC]); d.put(w, 0xC001, [9]); d.put16(w, 0xC134, 9999); d.put(w, 0xC138, [0]);
    d.down(['r']); d.turn(); d.turn(); d.up(['r']); d.run(200); d.settle();
    const got = Buffer.concat(d.pages(w).slice(NC, NP).map((b) => d.bank(b))).subarray(0, n);
    must([d.get(w, 0xC001)[0], d.word(w, 0xC134), same(got, file)], [0, n, true], `${n} bytes in pieces of ${chunk}`);
    must(d.get(w, 0xC138)[0], 0b111111, `${n}: a second open, writing, K_DIR while open, and reading after the close are refused`);
    d.fileNotOpen('after ' + n);
  });
  d.put(w, 0xC140, Buffer.from('NOFILE.BIN\0')); d.press(['r']);
  must([d.get(w, 0xC001)[0]], [1], 'an absent file'); d.fileNotOpen('absent');
  d.disk.put('L.BIN', bytes(3000));
  d.put(w, 0xC140, Buffer.from('L.BIN\0')); d.press(['l']);
  must(d.get(w, 0xC001)[0], 0, 'left open'); d.fileNotOpen('left open');
  d.press(['l']); must(d.get(w, 0xC001)[0], 0, 'and can be opened again');
  // the card fails in the middle
  const read = d.disk.read.bind(d.disk);
  let n = 0; d.disk.read = (...a) => (++n > 3 ? { error: 6 } : read(...a));
  d.put16(w, 0xC130, 100); d.press(['r'], 20); d.disk.read = read;
  must(d.get(w, 0xC001)[0], 1, 'a failed read gives carry'); d.fileNotOpen('failed');
  d.press(['r'], 20); must([d.get(w, 0xC001)[0], d.word(w, 0xC134)], [0, 3000], 'and the next one works');
  d.paintOk('after the reads');
};

sections.clip = () => {
  const d = machine();
  const w = d.open('MULTI');
  const clip = () => d.bank(CLIPBANK);
  const run = (key, addr, len, page) => { d.put16(w, 0xC150, addr); d.put16(w, 0xC152, len); d.put(w, 0xC154, [page]); d.press([key]); must([d.memory.read(0x12), d.peek(sym.get('OVBANK'))], [2, 2], 'slot 2 is SYS again'); };
  run('c', 0xA100, 6, 0);                        // from a page
  must(String.fromCharCode(...clip().subarray(0, 6)), 'Page! ', 'put from a page, into the clipboard\'s bank');
  run('v', 0xC800, 100, 255);
  must([String.fromCharCode(...d.get(w, 0xC800, 6)), d.word(w, 0xC156)], ['Page! ', 6], 'got into data');
  run('v', 0xA200, 4, NC);                       // into a page
  must([String.fromCharCode(...d.bank(d.pages(w)[NC]).subarray(0x200, 0x205)), d.word(w, 0xC156)], ['Page\0', 4], 'got into a page, cut');
  run('c', 0x8000, 9000, 255);
  must(same(clip().subarray(0, 4096), d.bank(d.base(w)[0]).subarray(0, 4096)), true, 'over 4096 is cut');
  run('v', 0xC400, 0x1C00, 255);
  must(d.word(w, 0xC156), 4096, 'all 4096');
  run('c', 0x8000, 0, 255); run('v', 0xC400, 10, 255);
  must(d.word(w, 0xC156), 0, 'emptied');
};

sections.break = () => {
  const d = machine({ MULTI, HANGIP });
  const clean = d.bmap();
  const held = () => { d.down(['^', ' ']); d.run(110); d.up(['^', ' ']); d.run(20); d.settle(); };
  let w = d.open('MULTI');
  d.disk.put('H.BIN', new Uint8Array(100));
  d.put(w, 0xC140, Buffer.from('H.BIN\0'));
  d.down(['h']); d.run(8); d.up(['h']); d.run(60);
  held();
  must([d.find('MULTI'), d.bmap(), d.bytes(PAGES, 448).some(Boolean)], [undefined, clean, false], 'BREAK with a page shown: closed, banks back');
  d.fileNotOpen('after BREAK'); d.paintOk('after BREAK');
  // init that never returns, a page shown (HANGIP is the first on the list)
  d.press(['3']); d.press(['k'], 1); d.press(['k'], 1);
  d.down(['\n']); d.run(8); d.up(['\n']); d.run(80);
  must(d.bmap().filter((v) => v).length, POOL + 3 + NP, 'hung with its banks taken');
  held();
  must([d.order().length, d.bmap(), d.bytes(PAGES, 448).some(Boolean)], [1, clean, false], 'BREAK in init: nothing kept (the list is left)');
  d.paintOk('after BREAK in init');
  d.press(['x']);
  w = d.open('MULTI');
  loaded(d, w, MULTI, 0, 'loaded again');
};

sections.restart = () => {
  const d = machine({ MULTI, OTHER });
  d.open('OTHER'); d.open('MULTI');
  d.press(['^', '8']); d.run(330); d.settle();
  const left = d.wins();
  const e = boot(d.disk, { seed: 4 });
  must(e.wins(), left, 'back after a restart, in their places');
  e.ram = e.memory.ram;
  for (const [name, file, fill] of [['MULTI', MULTI, 0], ['OTHER', OTHER, 100]]) {
    const at = e.order().find((w) => String.fromCharCode(...e.bytes(PROGS + 16 * w + 3, 8).filter(Boolean)) === name);
    if (!ok(at !== undefined, name + ' is there')) continue;
    const x = { ...d, ram: e.memory.ram, bmap: () => e.bytes(BMAP, NBANK), pages: (w) => e.bytes(PAGES + 32 * w, 32), base: (w) => e.bytes(PROGS + 16 * w, 3),
      bank: (b) => e.memory.ram.slice(b * BANK, (b + 1) * BANK), get: (w, a, n) => e.memory.ram.slice(e.peek(PROGS + 16 * w + 2) * BANK + a - 0xC000, e.peek(PROGS + 16 * w + 2) * BANK + a - 0xC000 + n) };
    loaded(x, at, file, fill, name + ' after the restart');
  }
  e.paintOk('after the restart');
};

// BREAK while the card is still on an OPEN or a CLOSE: handle 0 must not be left open (the card would be blocked)
sections.breakopen = () => {
  const L = assemble('LOOPO', 'tests/fixtures/openloop.asm');
  for (let t = 0; t < 8; t++) {
    const inner = createMemoryDisk({ 'LOOPO.LGP': L, 'H.BIN': new Uint8Array(100) });
    const slow = createSlowDisk(inner, 28224000 * 0.02);           // 20 ms a host call
    let useSlow = false;
    const disk = new Proxy(inner, { get: (o, k) => { const s = useSlow ? slow : o; const v = s[k] ?? o[k]; return typeof v === 'function' ? v.bind(s) : v; } });
    const d = boot(disk, { seed: 1 + t });
    d.press(['x']); d.press(['x']);
    d.press(['3']); d.press(['\n']);
    const n = d.order().length;
    useSlow = true;
    d.down(['h']); d.run(8 + t); d.up(['h']); d.run(30);
    d.down(['^', ' ']); d.run(110); d.up(['^', ' ']); d.run(20); useSlow = false; d.settle();
    must([d.order().length, d.peek(FOPEN)], [n - 1, 0], `stopped at ${t}: closed, no file left open`);
    d.press(['3']); d.press(['\n']);
    must(d.order().length, n, `stopped at ${t}: the card still opens programs`);
  }
};

// without the DMA (part bit 4 of register $04) the loader says so and stops
sections.nodma = () => {
  const rom = { home: read('build/desk/HOME.ROM'), ex: read('vendor/hw-core/roms/ts2068-1.rom'), commands: read('build/desk/BANKS.BIN') };
  const slots = { rom: 'stock-commands', speed: 8, contention: 'measured', memory: 'plus-512k', video: 'scld2', sound: 'ay-8912', extras: 'none' };
  for (const dma of [true, false]) {
    const m = machineFor(slots, rom, { storageHost: createMemoryDisk() });
    const ports = m.bus.devices.find((x) => x.name === 'hardware registers'), rd = ports.portRead.bind(ports);
    if (!dma) ports.portRead = (port, t) => rd(port, t) & ((port & 0xFF) === 0x2F && rd(0x27, t) === 4 ? ~16 : 0xFF);
    m.memory.ram.fill(0, 0x4000, 0x5800);
    for (let i = 0; i < 60; i++) m.runFrame();
    const stopped = m.cpu.state.halted && m.cpu.state.pc < 0x2000, shown = m.memory.ram.slice(0x4000, 0x5800).some(Boolean);
    must(shown, !dma, dma ? 'with the DMA: no message' : 'without the DMA: a message');
    if (!dma) must(stopped, true, 'and it stops there');
  }
};

runSections();
