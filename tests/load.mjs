// Programs loaded from the card: the 'Tests' of docs/LOADING.md, written from the contract.
//   node tools/build-desk.mjs && node tests/load.mjs
// The fixtures in tests/fixtures are assembled here (sjasmplus) into build/fixtures.
// Environment: ONLY=listing,openclose,banks,refusals,restart,break,random (default all); SEED (one seed of the random
// part; default 1-3); OPS (random operations a seed, default 150); SHRINK=0 (no shortening of the first failing run);
// TRACE=1.
// PLANT=1: a fault is put into what each section looks at; every section must fail.
import { readFileSync, mkdirSync, renameSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
const { machineFor } = await import('../vendor/hw-core/core/config.js');
const { createMemoryDisk } = await import('../vendor/hw-core/core/storage-part.js');

const root = fileURLToPath(new URL('..', import.meta.url));
const read = (p) => new Uint8Array(readFileSync(root + p));
const sym = new Map(readFileSync(root + 'build/desk/desk.sym', 'utf8').split('\n')
  .map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((s) => [s[1], parseInt(s[2], 16) & 0xFFFF]));
const IDLE = sym.get('IDLE'), PAINTALL = sym.get('K_PAINTALL');
const ROM = { home: read('build/desk/HOME.ROM'), ex: read('vendor/hw-core/roms/ts2068-1.rom'), commands: read('build/desk/BANKS.BIN') };
const SLOTS = { rom: 'stock-commands', speed: 8, contention: 'measured', memory: 'plus-1792k', video: 'scld2', sound: 'ay-8912', extras: 'none' };
const PLANT = process.env.PLANT === '1';

// ---- memory facts
const DONE = 0xE046, FRAMES = 0xE044, ZCNT = 0xF000, DCNT = 0xF009, TICKS = 0xF061, TSEEN = 0xF062, ZLIST = 0xE1E0;
const WINS = 0xE100, PROGS = 0xE200, BMAP = sym.get('BMAP'), PEND = 0xE700;
const NPROG = 3, NWIN = 14, POOL = 18, NBANK = 224, BANK = 8192;
const PICTURE = 512 * 384 / 2, STRIP = 368 * 256, STACK_LO = 0xF100;

// ---- programs
mkdirSync(root + 'build/fixtures', { recursive: true });
function assemble(name, src, flags = []) {
  const out = `build/fixtures/${name}.LGP`;
  execFileSync('sjasmplus', ['--nologo', '--msg=war', '-Isrc', ...flags, `-DOUT="${out}.${process.pid}"`, src], { cwd: root, stdio: 'inherit' });
  renameSync(root + `${out}.${process.pid}`, root + out);         // whole at once: suites run side by side
  return read(out);
}
const COUNTER = read('build/testlgp/COUNTER.LGP'), COUNTER2 = read('build/testlgp/COUNTER2.LGP');
const STATIC = assemble('STATIC', 'tests/fixtures/static.asm');
const HANGI = assemble('HANGI', 'tests/fixtures/hanginit.asm');
const HANGK = assemble('HANGK', 'tests/fixtures/hangkey.asm');
const HANGD = assemble('HANGD', 'tests/fixtures/hangdraw.asm');
const HANGDO = assemble('HANGDO', 'tests/fixtures/hangdraw.asm', ['-DATOPEN']);
const API_VER = Number(readFileSync(root + 'src/api.inc', 'utf8').match(/^API_VER\s+equ\s+(\d+)/m)[1]);
const patched = (base, at, v) => { const b = Uint8Array.from(base); b[at] = v; return b; };
const padded = (base, n) => { const b = new Uint8Array(n); b.set(base.subarray(0, n)); return b; };
// the smallest program the contract allows: 22 bytes, no title; its four entries jump to a RET kept in the x field
const MIN22 = Uint8Array.from([0xC3, 0x0F, 0x80, 0xC3, 0x0F, 0x80, 0xC3, 0x0F, 0x80, 0xC3, 0x0F, 0x80, 76, 71, API_VER, 0xC9, 0x00, 40, 60, 200, 0, 0]);
// where a program's header puts its window
const headerGeom = (b) => ({ x: (b[15] | (b[16] << 8)) & ~1, y: b[17], h: b[18], w: b[19] | (b[20] << 8) });

// ---- the card
const diskOf = (files) => createMemoryDisk(Object.fromEntries(Object.entries(files).map(([n, b]) => [n.includes('.') || n.startsWith('=') ? n.replace('=', '') : n + '.LGP', b])));
// a card whose directory is in no particular order, as a real one is
function unsorted(disk, seed = 7) {
  const rnd = mulberry(seed);
  const order = [];
  return { ...disk, dir(from, n) {
    const all = disk.names().filter((x) => /^[A-Z0-9_-]{1,8}(\.[A-Z0-9_-]{1,3})?$/.test(x));
    for (const x of all) if (!order.includes(x)) order.splice(rnd() % (order.length + 1), 0, x);
    const now = order.filter((x) => all.includes(x));
    return { entries: now.slice(from, from + n).map((name) => ({ name, size: disk.get(name).length })), more: from + n < now.length };
  } };
}
// the names the list must show, in order
const listed = (disk) => disk.names().filter((n) => /^[A-Z0-9_-]{1,8}\.LGP$/.test(n)).map((n) => n.slice(0, -4)).sort();

function mulberry(seed) {
  let s = seed >>> 0;
  return () => { s = (s + 0x6D2B79F5) >>> 0; let t = s; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return (t ^ (t >>> 14)) >>> 0; };
}

// ---- checks
let checks = 0, failed = 0, printed = 0, section = '', quiet = false, quietFails = 0, lastQuiet = '';
const perSection = new Map();
const ok = (c, what) => {
  if (quiet) { if (!c) { quietFails++; if (!/gets no seconds/.test(what)) lastQuiet = what; } return !!c; }
  checks++; const s = perSection.get(section); s.checks++;
  if (!c) { failed++; s.failed++; if (s.failed <= 8 && printed++ < 60) console.log(`FAIL [${section}] ${what}`); }
  return !!c;
};
const same = (a, b) => a.length === b.length && a.every((v, i) => v === b[i]);
const eq = (got, want, what) => ok(JSON.stringify(got) === JSON.stringify(want), `${what}: got ${JSON.stringify(got)}, expected ${JSON.stringify(want)}`);
class Stop extends Error {}
let deepest = { ops: 0, paint: 0, windows: 0 };

// ---- a machine
const ROWS = ['^zxcv', 'asdfg', 'qwert', '12345', '09876', 'poiuy', '\nlkjh', ' $mnb'];
function boot(disk, { wait = true, seed = 1 } = {}) {
  const m = machineFor(SLOTS, ROM, { storageHost: disk });
  const video = m.added.video, memory = m.added.memory, state = m.cpu.state, R = m.memory.ram;
  const rnd = mulberry(seed ^ 0x5EED);
  for (const [ram, from] of [[memory.ram, 0], [video.ram, 0], [R, 0x4000]]) for (let i = from; i < ram.length; i++) ram[i] = rnd() >>> 11;
  R[DONE] = 0;
  for (let a = STACK_LO; a < 0xFF00; a++) R[a] = 0xA7 ^ (a & 255);     // so that the start (and a restore) is measured too
  const peek = (a) => m.bus.peek(a & 0xFFFF), peek16 = (a) => peek(a) | (peek(a + 1) << 8);
  const poke = (a, v) => { m.bus.map.write[(a & 0xFFFF) >>> 13][a & 0x1FFF] = v; };
  const atIdle = () => (state.pc === IDLE && !state.halted) || (state.halted && ((state.pc - 1) & 0xFFFF) >= IDLE && ((state.pc - 1) & 0xFFFF) < IDLE + 4);
  const busy = () => (video.read(0x52, m.bus.ticks) & 0x80) !== 0;
  const where = () => 'pc=$' + state.pc.toString(16);
  const runToIdle = (why) => { for (let n = 0; !atIdle(); n++) { if (n > 2e7) throw new Stop(why + ': the loop never came back, ' + where()); m.stepInstruction(); } };
  const run = (n) => { for (let i = 0; i < n; i++) m.runFrame(); };
  let filled = true;
  // one turn of the main loop
  const turn = () => {
    const was = peek(TSEEN);
    for (let n = 0; peek(TSEEN) === was; n++) { if (n > 300) throw new Stop('the loop does not turn, ' + where()); m.runFrame(); }
    runToIdle('turn');
  };
  // "Programs" reads the card a file a turn: waited for while its window is open
  const reading = () => Array.from({ length: peek(ZCNT) }, (_, i) => peek(ZLIST + i)).includes(2) && memory.ram[peek(PROGS + 34) * BANK + 3] === 1;
  const settle = () => { turn(); turn(); for (let n = 0; peek(PEND) || peek(DCNT); n++) { if (n > 50) throw new Stop('never settles'); turn(); } for (let n = 0; reading(); n++) { if (n > 300) throw new Stop('the card is never read through'); turn(); } for (let n = 0; busy(); n++) { if (n > 4e6) throw new Stop('chip stays busy'); m.stepInstruction(); } runToIdle('settle'); };
  const key = (ch, down) => { const r = ROWS.findIndex((s) => s.includes(ch)), b = ROWS[r].indexOf(ch); if (down) m.keyboard.matrix[r] &= ~(1 << b) & 0xFF; else m.keyboard.matrix[r] |= 1 << b; };
  const down = (keys) => keys.forEach((k) => key(k, true)), up = (keys) => keys.forEach((k) => key(k, false));
  const fillStack = () => { filled = true; for (let a = STACK_LO; a < 0xFF00; a++) if (a < state.sp) poke(a, 0xA7 ^ (a & 255)); };
  const depth = () => { if (!filled) return 0; for (let a = STACK_LO; a < 0xFF00; a++) if (peek(a) !== (0xA7 ^ (a & 255))) return 0xFF00 - a; return 0; };
  const press = (keys, n = 2) => { down(keys); for (let i = 0; i < n; i++) turn(); up(keys); settle(); };
  // keys that make a program hang: no turn of the loop to wait for
  const pressHang = (keys) => { down(keys); run(8); up(keys); run(40); };
  const inIdle = () => { let n = 0; for (let i = 0; i < 20; i++) { m.runFrame(); if (atIdle() || (state.pc >= IDLE && state.pc <= IDLE + 16)) n++; } return n > 10; };
  const breakOut = (frames = 110) => { down(['^', ' ']); run(frames); up(['^', ' ']); run(20); };

  if (wait) {
    for (let i = 0; i < 1500 && R[DONE] !== 0xA5; i++) m.runFrame();
    if (R[DONE] !== 0xA5) throw new Stop('boot: DONE not set, ' + where());
    settle(); settle();
  }

  const name = (w) => w < NPROG ? '#' + (w + 1) : String.fromCharCode(...Array.from({ length: 8 }, (_, i) => peek(PROGS + 16 * w + 3 + i)).filter(Boolean));
  const geom = (w) => { const a = WINS + 16 * w; return { x: peek16(a), y: peek(a + 2), h: peek(a + 3), w: peek16(a + 4) }; };
  const order = () => Array.from({ length: peek(ZCNT) }, (_, i) => peek(ZLIST + i));
  const names = () => order().map(name);
  const wins = () => order().map((w) => ({ id: name(w), ...geom(w) }));
  const front = () => (peek(ZCNT) ? name(peek(ZLIST)) : null);
  const slotOf = (id) => order().find((w) => name(w) === id);
  const bytes = (a, n) => Array.from({ length: n }, (_, i) => peek(a + i));
  const bmap = () => bytes(BMAP, NBANK);
  const banksOf = (w) => bytes(PROGS + 16 * w, 3);
  const data = (w) => { const at = peek(PROGS + 16 * w + 2) * BANK, r = memory.ram; return { keys: r[at] | (r[at + 1] << 8), secs: r[at + 2] | (r[at + 3] << 8) }; };
  // the bank map must say exactly: 0-16 taken, and three banks for each loaded window, and nothing else
  const banksRight = (what) => {
    const want = Array.from({ length: NBANK }, (_, i) => (i < POOL ? 1 : 0)), used = new Set();
    for (let w = 0; w < NWIN; w++) {
      const open = order().includes(w);
      if (w >= NPROG && !open) ok(bytes(PROGS + 16 * w, 16).every((v) => !v), `${what}: program entry ${w} of no window is not empty`);
      if (w >= NPROG && open) for (const b of banksOf(w)) { ok(b >= POOL && b < NBANK && !used.has(b), `${what}: window ${w} has bank ${b}`); used.add(b); want[b] = 1; }
    }
    // "Programs" (window 2) keeps the icons in pages of its own, taken as needed and never given back while it runs
    const got = bmap().map((v, i) => (v && !(v === 3 && i >= POOL) ? 1 : 0));
    ok(same(got, want), `${what}: bank map: banks ${got.map((v, i) => (v !== want[i] ? i + (v ? ' taken' : ' free') : '')).filter(Boolean).join(', ')} wrongly`);
  };
  const picture = () => video.ram.slice(0, PICTURE);
  // the kernel's picture against K_PAINTALL over noise, from the same state; null if the same
  const paintDiff = (spoil = false, adopt = () => false) => {
    for (let n = 0; busy(); n++) { if (n > 4e6) throw new Stop('chip stays busy'); m.stepInstruction(); }
    runToIdle('before snapshot');
    deepest.ops = Math.max(deepest.ops, depth());
    const got = picture();
    if (spoil) got[100 * 256 + 37] ^= 0x10;
    for (let i = 0; i < PICTURE; i++) video.ram[i] = rnd() >>> 11;
    fillStack();
    const idleSP = state.sp, sp = (idleSP - 2) & 0xFFFF;
    poke(sp, IDLE & 255); poke(sp + 1, IDLE >> 8);
    state.sp = sp; state.pc = PAINTALL; state.halted = 0; state.prefix = 0;
    for (let n = 0; !(state.pc === IDLE && state.sp === idleSP); n++) { if (n > 3e7) throw new Stop('K_PAINTALL did not return, ' + where()); m.stepInstruction(); }
    const d = depth();
    if (d > deepest.paint) { deepest.paint = d; deepest.windows = peek(ZCNT); }
    for (let n = 0; busy(); n++) { if (n > 4e6) throw new Stop('chip stays busy'); m.stepInstruction(); }
    runToIdle('after K_PAINTALL');
    let first = -1, count = 0, x0 = 512, x1 = 0, l0 = 384, l1 = 0, a, b;
    for (let i = 0; i < PICTURE; i++) if (got[i] !== video.ram[i]) {
      if (first < 0) { first = i; a = got[i]; b = video.ram[i]; }
      count++; x0 = Math.min(x0, 2 * (i % 256)); x1 = Math.max(x1, 2 * (i % 256) + 1); l0 = Math.min(l0, i >> 8); l1 = Math.max(l1, i >> 8);
    }
    if (spoil) got[100 * 256 + 37] ^= 0x10;
    if (first < 0 || !adopt()) video.ram.set(got, 0);
    fillStack();
    return first < 0 ? null : `${count} bytes differ in x=${x0}-${x1}, screen lines ${l0}-${l1} (y=${l0 >> 1}-${l1 >> 1}); first: kernel $${a.toString(16)}, K_PAINTALL $${b.toString(16)}`;
  };
  const paintOk = (what) => { const d = paintDiff(); return ok(!d, `${what}: picture differs from K_PAINTALL: ${d}`); };

  // ---- the "Programs" window, driven as its user does
  if (wait) { deepest.ops = Math.max(deepest.ops, depth()); fillStack(); }
  const list = { sel: 0, count: 0 };
  const openFiles = (keys = ['3']) => { press(keys); list.count = listed(disk).length; list.sel = Math.max(0, Math.min(list.sel, list.count - 1)); };
  const select = (i) => { while (list.sel < i) { press(['j'], 1); list.sel++; } while (list.sel > i) { press(['k'], 1); list.sel--; } };
  const enter = () => press(['\n']);
  const open = (id) => { openFiles(); const i = listed(disk).indexOf(id); if (i < 0) throw new Stop(id + ' is not on the card'); select(i); enter(); };
  const waitSave = () => { run(330); settle(); };

  return { m, R, video, memory, state, peek, peek16, poke, run, turn, settle, down, up, press, pressHang, inIdle, breakOut, name, geom, order, names, wins, front, slotOf,
    bytes, bmap, banksOf, data, banksRight, picture, paintDiff, paintOk, list, openFiles, select, enter, open, waitSave, fillStack, depth, disk };
}

// ==================================================================================================================
const sections = {};

sections.listing = () => {
  const lgp = ['ALPHA', 'BETA', 'ZULU', 'A', 'A-1', 'M_1', 'X-9', 'ABCDEFGH', 'ABCDEFGI', 'ABCDEFG', 'HIJKLMNO', '12345678', 'K1', 'K10', 'K2', 'Q', 'DELTA', 'ECHO', 'FOX', 'GOLF', 'HOTEL'];
  const other = ['README.TXT', 'COUNT1.DAT', 'ALPHA.LG', 'BETA.LGQ', 'ZZZ', 'LGP', 'NOTES.BAS', 'ABCDEFGH.TXT', 'C.GP', 'ABCDEFGH.LGX', 'D.LPG'];
  const files = {};
  for (const n of lgp) files[n] = STATIC;
  for (const n of other) files['=' + n] = STATIC;
  const disk = unsorted(diskOf(files));
  const d = boot(disk);
  d.press(['x']); d.press(['x']);
  const want = listed(disk);
  eq(want.length, lgp.length, 'the test card');
  d.openFiles(['^', 'o']);
  eq(d.front(), '#3', 'CAPS SHIFT + O opens "Programs"');
  d.paintOk('the list');
  const got = [];
  for (let i = 0; i < want.length; i++) {
    d.openFiles(); d.select(i); d.paintOk('the list, row ' + i); d.enter();
    got.push(d.front());
    d.press(['x']);
  }
  if (PLANT) got[3] = 'PLANT';
  eq(got, want, 'the files listed, in order');
  // the ends: K at the top and J past the bottom stay there
  d.openFiles(); d.select(0); d.press(['k'], 1); d.press(['k'], 1); d.enter(); eq(d.front(), want[0], 'K at the top of the list'); d.press(['x']);
  d.openFiles(); d.select(want.length - 1); d.press(['j'], 1); d.press(['j'], 1); d.enter(); eq(d.front(), want.at(-1), 'J past the end of the list'); d.press(['x']);
  // R reads the card again
  d.openFiles(); d.select(0);
  disk.put('0NEW.LGP', STATIC);
  d.press(['r']); d.press(['k'], 1); d.enter();                 // (the chosen one stays chosen: the new one is before it)
  eq(d.front(), '0NEW', 'R reads the card again'); d.press(['x']);
  d.banksRight('after the listing');
  // page boundaries of the directory: every entry count round 16 and 32
  for (const n of [1, 15, 16, 17, 31, 32, 33]) {
    const f = {};
    for (let i = 0; i < n; i++) f['P' + String(i).padStart(2, '0')] = STATIC;
    const cd = unsorted(diskOf(f), n), c = boot(cd);
    c.press(['x']); c.press(['x']);
    c.openFiles();
    for (let i = 0; i < n + 2; i++) c.press(['j'], 1);
    c.enter();
    eq(c.front(), 'P' + String(n - 1).padStart(2, '0'), `${n} entries: the last one`);
  }
  // nothing to list, and no card: ENTER does nothing
  for (const [what, cd] of [['empty card', diskOf({})], ['no card', diskOf({ A: STATIC })]]) {
    if (what === 'no card') cd.setMedia(false);
    const c = boot(cd);
    c.press(['3']); c.press(['j']); c.press(['\n']); c.press(['r']); c.press(['\n']);
    eq(c.names(), ['#3', '#1', '#2'], what + ': ENTER on an empty list');
    c.paintOk(what);
  }
};

sections.openclose = () => {
  const disk = diskOf({ COUNTER, COUNTER2 });
  const d = boot(disk);
  d.openFiles(['^', 'o']); d.enter();
  eq(d.names(), ['COUNTER', '#3', '#1', '#2'], 'ENTER opens the first file in front');
  const w = d.slotOf('COUNTER');
  ok(w >= NPROG && w < NWIN, 'a loaded window number: ' + w);
  eq(d.geom(w), headerGeom(COUNTER), 'its place is its header\'s');
  d.banksRight('one loaded'); d.paintOk('one loaded');
  d.press(['b']); d.press(['b']);
  eq(d.data(w).keys, 2, 'keys reach the loaded program');
  // it runs beside the others: seconds go to it too
  const s0 = d.data(w).secs, b0 = d.data(0).secs;
  d.run(600); d.settle();
  const got = d.data(w).secs - s0, beside = d.data(0).secs - b0;
  ok(beside >= 9, 'built-in seconds in 10 s: ' + beside);
  ok(got === beside, `a loaded program gets the seconds its window is open: it got ${got} while the built-in got ${beside}`);
  d.paintOk('after ten seconds');
  d.open('COUNTER2');
  eq(d.names().slice(0, 3), ['COUNTER2', '#3', 'COUNTER'], 'a second one');
  d.banksRight('two loaded');
  // open one that is open: raised, not loaded again
  const map = d.bmap(), banks = d.banksOf(w), keys = d.data(w).keys;
  d.open('COUNTER');
  eq(d.names(), ['COUNTER', '#3', 'COUNTER2', '#1', '#2'], 'opening an open program raises it');
  eq([d.bmap(), d.banksOf(w), d.data(w).keys], [map, banks, keys], 'raising loads nothing again');
  d.paintOk('raised');
  d.press(['x']);
  if (PLANT) d.poke(BMAP + 63, 1);
  eq(d.names(), ['#3', 'COUNTER2', '#1', '#2'], 'X closes the loaded window');
  d.banksRight('after X'); d.paintOk('after X');
  d.open('COUNTER');
  eq([d.front(), d.data(d.slotOf('COUNTER')).keys], ['COUNTER', 0], 'opened again, it starts afresh');
  eq(d.geom(d.slotOf('COUNTER')), headerGeom(COUNTER), 'and at its header\'s place');
};

sections.banks = () => {
  const files = {};
  for (let i = 1; i <= 11; i++) files['S' + String(i).padStart(2, '0')] = i & 1 ? STATIC : COUNTER;
  const disk = diskOf(files), d = boot(disk);
  d.press(['x']); d.press(['x']);
  // (without the launcher's own pages of icons: banksRight)
  const freed = () => d.bmap().map((v, i) => (v === 3 && i >= POOL ? 0 : v));
  const clean = freed(), rnd = mulberry(99);
  for (let i = 0; i < 40; i++) {
    d.open('S' + String(1 + (rnd() % 11)).padStart(2, '0'));
    if (!ok(d.names().length === 2, `cycle ${i}: not opened: ${d.names()}`)) break;
    d.press(['x']);
    if (PLANT && i === 5) d.poke(BMAP + 40, 1);
    if (!ok(same(freed(), clean), `cycle ${i}: banks not returned`)) break;
  }
  d.banksRight('after the cycles');
  // fill the window table, then close in another order
  const all = Object.keys(files);
  for (const id of all) d.open(id);
  eq(d.names().length, 12, '11 loaded windows and "Programs"');
  d.banksRight('11 loaded'); d.paintOk('11 loaded');
  for (let i = 0; i < 8; i++) {
    const id = all[rnd() % all.length];
    d.open(id); d.press(['x']); d.banksRight('close ' + id);
    d.open(id); d.banksRight('reopen ' + id);
  }
  d.paintOk('after closing and reopening');
  for (let i = 0; i < 20 && d.names().length; i++) d.press(['x']);
  eq([d.names(), freed()], [[], clean], 'all closed, all banks back');
  d.paintOk('all closed');
};

sections.refusals = () => {
  const bad = {
    GONE: STATIC, BIG: padded(STATIC, 16385), HUGE: padded(STATIC, 40000), BADL: patched(STATIC, 12, 88), BADG: patched(STATIC, 13, 88),
    NEWAPI: patched(STATIC, 14, API_VER + 1), NEWAPI2: patched(STATIC, 14, 255), EMPTY: new Uint8Array(0), ONE: STATIC.slice(0, 1), SHORT21: MIN22.slice(0, 21),
  };
  const goodOnes = { MIN22, MAX: padded(STATIC, 16384), OLDAPI: patched(STATIC, 14, 1) };
  const disk = diskOf({ G1: STATIC, G2: STATIC, EXTRA: STATIC, ...bad, ...goodOnes });
  const d = boot(disk);
  d.press(['x']); d.press(['x']);
  d.open('G1'); d.open('G2');
  const snap = () => ({
    z: d.order(), records: d.bytes(WINS, 16 * NWIN), progs: d.bytes(PROGS, 16 * NWIN), bmap: d.bmap(), titles: d.bytes(0xE320, 32 * NWIN),
    banks: d.order().filter((w) => w >= NPROG).map((w) => d.banksOf(w).map((b) => d.memory.ram.slice(b * BANK, (b + 1) * BANK).reduce((h, v) => (Math.imul(h, 31) + v) | 0, 0))),
  });
  // with the list open on the file, ENTER; nothing but the line at the bottom may change, and it goes on the next key
  const refuse = (what, id, { before = () => {}, after = () => {} } = {}) => {
    d.openFiles(); d.select(listed(disk).indexOf(id));
    before();
    const s0 = snap(), p0 = d.picture();
    d.enter();
    after();
    if (PLANT) { d.poke(BMAP + 62, d.peek(BMAP + 62) ^ 1); }
    const s1 = snap(), p1 = d.picture();
    for (const k of Object.keys(s0)) ok(JSON.stringify(s1[k]) === JSON.stringify(s0[k]), `${what}: ${k} changed`);
    if (PLANT) d.poke(BMAP + 62, d.peek(BMAP + 62) ^ 1);
    ok(same(p1.subarray(0, STRIP), p0.subarray(0, STRIP)), `${what}: the picture above the message line changed`);
    ok(!same(p1.subarray(STRIP), p0.subarray(STRIP)), `${what}: no line at the bottom`);
    d.run(400); d.settle();
    ok(same(d.picture(), p1), `${what}: the line did not stay until a key`);
    d.paintOk(what + ', with its line');
    d.press(['z']);
    ok(same(d.picture(), p0), `${what}: the picture is not as before after the next key`);
  };
  d.openFiles();                                   // the list is read while GONE is there
  refuse('absent file', 'GONE', { before: () => d.disk.erase('GONE.LGP') });
  disk.put('GONE.LGP', STATIC);
  for (const [what, id] of [['16,385 bytes', 'BIG'], ['40,000 bytes', 'HUGE'], ['bad mark, first letter', 'BADL'], ['bad mark, second letter', 'BADG'], ['newer API', 'NEWAPI'],
    ['API 255', 'NEWAPI2'], ['empty file', 'EMPTY'], ['1-byte file', 'ONE'], ['21-byte file', 'SHORT21']]) refuse(what, id);
  refuse('card taken out', 'EXTRA', { before: () => disk.setMedia(false) });
  disk.setMedia(true);
  // no banks: the pool can't be used up with 11 windows, so the bank map is filled by hand, leaving 0 or 2 free
  const real = d.bmap();
  for (const free of [0, 2]) {
    let left = free;
    for (let b = NBANK - 1; b >= POOL; b--) if (!real[b]) { if (left > 0) left--; else d.poke(BMAP + b, 1); }
    refuse(`${free} banks free`, 'EXTRA');
    real.forEach((v, b) => d.poke(BMAP + b, v));
  }
  // exactly three free, and not side by side, are enough
  const free = real.map((v, b) => (v || b < POOL ? -1 : b)).filter((b) => b >= 0);
  const keep = [free[1], free[Math.floor(free.length / 2)], free.at(-1)];
  for (let b = POOL; b < NBANK; b++) if (!real[b] && !keep.includes(b)) d.poke(BMAP + b, 1);
  d.open('EXTRA');
  eq(d.front(), 'EXTRA', 'three banks free are enough');
  if (d.front() === 'EXTRA') { eq(d.banksOf(d.slotOf('EXTRA')).sort((a, b) => a - b), keep, 'the three free banks are the ones taken'); d.press(['x']); }
  for (let b = 0; b < NBANK; b++) d.poke(BMAP + b, real[b]);
  d.banksRight('after the refusals for memory');
  // the limits that are allowed
  for (const id of Object.keys(goodOnes)) {
    d.open(id);
    eq(d.front(), id, id + ' is accepted');
    d.banksRight(id); d.paintOk(id);
    if (d.front() === id) d.press(['x']);
  }
  // no free window
  const more = {};
  for (let i = 1; i <= 10; i++) { const id = 'W' + String(i).padStart(2, '0'); disk.put(id + '.LGP', STATIC); more[id] = 1; }
  for (const id of Object.keys(more).slice(0, 9)) d.open(id);
  eq(d.names().length, 12, '11 loaded windows and the list');
  refuse('no free window (12th program)', 'W10');
  refuse('no free window, and an absent file', 'GONE', { before: () => disk.erase('GONE.LGP') });
  // an open one is still raised when there is no room for another
  d.open('G1'); eq(d.front(), 'G1', 'raise with every window taken'); d.banksRight('raise when full');
  d.press(['x']); d.open('W10'); eq(d.front(), 'W10', 'a window closed makes room'); d.banksRight('room again'); d.paintOk('room again');
};

sections.restart = () => {
  const files = { COUNTER, COUNTER2, S1: STATIC, S2: STATIC };
  const disk = diskOf(files), d = boot(disk);
  d.press(['x']);                                          // one built-in closed
  for (const id of ['COUNTER', 'S1', 'COUNTER2', 'S2']) d.open(id);
  d.press(['^', '5'], 9); d.press(['^', '6'], 7); d.press(['p'], 4);                    // S2
  d.open('S1'); d.press(['^', '8'], 11); d.press(['q'], 3); d.press(['o'], 2);
  d.open('COUNTER'); d.press(['^', '7'], 5); d.press(['a'], 6); d.press(['^', '5'], 3);
  d.press(['b']);
  d.waitSave();
  const left = d.wins();
  ok(left.length === 6, 'before the restart: ' + d.names());
  if (PLANT) { const c = Uint8Array.from(disk.get('LEAPG.CFG')); c[14] ^= 2; disk.put('LEAPG.CFG', c); }
  const e = boot(disk, { seed: 2 });
  eq(e.wins(), left, 'open programs back in their places and order');
  e.banksRight('restart'); e.paintOk('restart');
  if (e.slotOf('COUNTER') !== undefined) {
    eq(e.data(e.slotOf('COUNTER')).keys, 0, 'a restarted program starts afresh');
    e.press(['b']); eq(e.data(e.slotOf('COUNTER')).keys, 1, 'keys reach the restored front program');
  }
  e.waitSave();
  eq(boot(disk, { seed: 3 }).wins(), left, 'and after a second restart');
  // a closed one forgets its place
  e.press(['x']); e.waitSave();
  const f = boot(disk, { seed: 4 });
  eq(f.wins(), left.slice(1), 'a closed program stays closed');
  f.open('COUNTER');
  eq(f.geom(f.slotOf('COUNTER')), headerGeom(COUNTER), 'a closed program forgets its place');
  f.press(['x']); f.waitSave();
  // a missing file is skipped: at the front, in the middle, at the back; and one that has turned bad
  const cfg = Uint8Array.from(disk.get('LEAPG.CFG'));
  const base = boot(disk, { seed: 5 }).wins(), ids = base.map((w) => w.id).filter((id) => id[0] !== '#');
  ok(ids.length === 3, 'three loaded open: ' + ids);
  for (const [what, gone, put] of [...ids.map((id) => ['missing ' + id, [id]]), ['all three missing', ids], ['a file now newer than the kernel', [ids[1]], patched(STATIC, 14, API_VER + 1)],
    ['a file now too big', [ids[0]], padded(STATIC, 16385)]]) {
    const cd = diskOf({ ...files, '=LEAPG.CFG': cfg });
    for (const id of gone) if (put) cd.put(id + '.LGP', put); else cd.erase(id + '.LGP');
    const g = boot(cd, { seed: 6 });
    eq(g.wins(), base.filter((w) => !gone.includes(w.id)), what + ' at restart is skipped');
    g.banksRight(what); g.paintOk(what);
    g.press(['b']);
    const next = Object.keys(files).find((id) => !gone.includes(id) && !g.names().includes(id));
    g.open(next);
    eq(g.front(), next, what + ': programs can still be opened');
  }
  // every window there is
  const many = {};
  for (let i = 1; i <= 11; i++) many['M' + String(i).padStart(2, '0')] = i & 1 ? STATIC : COUNTER2;
  const md = diskOf(many), h = boot(md);
  Object.keys(many).forEach((id, i) => { h.open(id); h.press(['^', i & 1 ? '5' : '8'], 1 + i); h.press(['^', i % 3 ? '6' : '7'], 1 + (i % 5)); });
  h.press(['1']);
  h.waitSave();
  const full = h.wins();
  eq(full.length, 14, 'fourteen windows');
  const k = boot(md, { seed: 8 });
  eq(k.wins(), full, 'fourteen windows back after a restart');
  k.banksRight('fourteen after restart'); k.paintOk('fourteen after restart');
};

sections.break = () => {
  const disk = diskOf({ COUNTER, S1: STATIC, HANGI, HANGK, HANGD, HANGDO });
  const d = boot(disk);
  d.open('S1'); d.open('COUNTER');
  // BREAK with nothing stuck does nothing
  const calm = d.wins();
  d.breakOut(); d.settle();
  eq(d.wins(), calm, 'BREAK with nothing stuck');
  for (const [what, id, trigger] of [['init', 'HANGI', null], ['init, again', 'HANGI', null], ['key', 'HANGK', ['^', 'h']], ['draw', 'HANGD', ['d']], ['first draw', 'HANGDO', null], ['key, again', 'HANGK', ['^', 'h']]]) {
    d.openFiles(); d.select(listed(disk).indexOf(id));
    const before = { z: d.names(), map: d.bmap() };
    if (trigger) { d.enter(); ok(d.front() === id, what + ': the program opens'); d.pressHang(trigger); }
    else { d.down(['\n']); d.run(8); d.up(['\n']); d.run(40); }
    d.run(60);
    ok(!d.inIdle(), what + ': the program did not hang (the test is not testing)');
    d.breakOut(30);
    ok(!d.inIdle(), what + ': escaped after half a second');
    d.breakOut();
    if (!ok(d.inIdle(), what + ': still stuck after BREAK')) throw new Stop(what + ': stuck for good');
    d.settle();
    if (PLANT) d.poke(BMAP + 61, 1);
    eq(d.names(), before.z, what + ': the stuck window is closed');
    eq(d.bmap(), before.map, what + ': its banks are free');
    d.banksRight(what); d.paintOk(what + ', after BREAK');
    ok(d.state.sp > 0xFEE0, what + ': the stack was not reset');
    d.open('COUNTER');
    const w = d.slotOf('COUNTER'), k = d.data(w).keys;
    d.press(['b']); eq(d.data(w).keys, (k + 1) & 0xFFFF, what + ': the desktop goes on working');
  }
  d.open('HANGD');
  eq(d.front(), 'HANGD', 'a program stopped by BREAK can be opened again');
  d.pressHang(['d']); d.run(60); d.breakOut(); d.settle();
  d.waitSave();
  const left = d.wins(), e = boot(disk, { seed: 2 });
  eq(e.wins(), left, 'a program stopped by BREAK does not come back at a restart');
  // init hangs when the program comes back at a restart: BREAK closes it, and the others are still brought back
  const cd = diskOf({ S1: STATIC, MID: STATIC, S2: STATIC }), f = boot(cd);
  f.open('S1'); f.open('MID'); f.open('S2'); f.waitSave();
  const want = f.wins().filter((w) => w.id !== 'MID');
  cd.put('MID.LGP', HANGI);
  const g = boot(cd, { wait: false });
  g.run(700);
  g.breakOut(); g.run(60);
  ok(g.inIdle(), 'init hangs at restart: still stuck after BREAK');
  g.settle();
  eq(g.wins(), want, 'init hangs at restart: the other programs and windows come back');
  g.banksRight('init hang at restart'); g.paintOk('init hang at restart');
};

// ---- random operations with several loaded windows, against a model and K_PAINTALL --------------------------------
const MOVES = { left: { keys: ['^', '5'], dx: -4 }, right: { keys: ['^', '8'], dx: 4 }, down: { keys: ['^', '6'], dy: 2 }, up: { keys: ['^', '7'], dy: -2 } };
const SIZES = { narrower: { keys: ['o'], dw: -8 }, wider: { keys: ['p'], dw: 8 }, shorter: { keys: ['q'], dh: -4 }, taller: { keys: ['a'], dh: 4 } };
const LETTERS = 'bdefghilmnstuvwyz';
const RANDOM_FILES = {};
for (let i = 1; i <= 11; i++) RANDOM_FILES['L' + String(i).padStart(2, '0')] = i & 1 ? COUNTER : COUNTER2;
// the operations of one seed: independent of the machine, so that a failing run can be replayed and cut down
function sequence(seed, count) {
  const rnd32 = mulberry(seed), rnd = (a, b) => a + (rnd32() % (b - a + 1)), pick = (a) => a[rnd32() % a.length];
  const names = Object.keys(RANDOM_FILES);
  // every window taken at first (seed 1, 4 ...) or some
  const ops = (seed % 3 === 1 ? names : names.filter(() => rnd(0, 1))).map((id) => ({ type: 'open', id }));
  for (let n = 0; n < count; n++) {
    const k = rnd(0, 99);
    ops.push(k < 28 ? { type: 'move', name: pick(Object.keys(MOVES)), n: rnd(0, 4) ? rnd(1, 8) : rnd(9, 60) }
      : k < 44 ? { type: 'size', name: pick(Object.keys(SIZES)), n: rnd(0, 4) ? rnd(1, 6) : rnd(7, 30) }
      : k < 60 ? { type: 'open', id: pick(names) }
      : k < 72 ? { type: 'key', key: 'x' } : k < 77 ? { type: 'key', key: pick(['1', '2']) }
      : k < 92 ? { type: 'key', key: pick([...LETTERS]) } : { type: 'wait', n: rnd(30, 130) });
  }
  return ops;
}
// the first operation after which something is wrong, on a fresh machine
function replay(seed, ops) {
  const files = RANDOM_FILES;
  const disk = diskOf(files), d = boot(disk, { seed });
  const model = { z: ['#1', '#2'], win: {}, data: {} };
  const builtin = {};
  for (const w of [0, 1]) { builtin['#' + (w + 1)] = d.geom(w); model.data['#' + (w + 1)] = { keys: d.data(w).keys, secs: d.data(w).secs }; }
  builtin['#3'] = d.geom(2);
  Object.assign(model.win, structuredClone(builtin));
  const clock = () => { const f = d.peek16(FRAMES); return { f: (f - ((f - d.peek(TSEEN)) & 255)) & 0xFFFF, t: d.peek(TICKS) }; };
  let time = clock(), seconds = 0, maxWindows = 0, noTicks = false;
  const raise = (id) => { model.z = [id, ...model.z.filter((v) => v !== id)]; };
  const openModel = (id) => {
    if (!model.z.includes(id) && id[0] !== '#') { model.win[id] = headerGeom(files[id]); model.data[id] = { keys: 0, secs: 0 }; }
    raise(id);
  };
  // seconds: every window open when they are handed out gets them
  const account = () => {
    const now = clock(), passed = (now.f - time.f) & 0xFFFF, total = time.t + passed - now.t, s = total / 60;
    ok(total % 60 === 0, 'seconds bookkeeping');
    time = now; seconds += s;
    for (const id of model.z) if (id !== '#3' && !(noTicks && id[0] !== '#')) model.data[id].secs = (model.data[id].secs + s) & 0xFFFF;
  };
  const hold = (keys, n) => { d.down(keys); for (let i = 0; i < n; i++) { d.turn(); account(); } d.up(keys); for (let i = 0; i < 2; i++) { d.turn(); account(); } d.settle(); account(); };
  const openOp = (id) => {
    hold(['3'], 1); openModel('#3');
    d.list.count = 11; 
    const i = Number(id.slice(1)) - 1;
    while (d.list.sel !== i) { hold([d.list.sel < i ? 'j' : 'k'], 1); d.list.sel += d.list.sel < i ? 1 : -1; }
    d.down(['\n']); d.turn(); d.up(['\n']); openModel(id); account();
    for (let k = 0; k < 2; k++) { d.turn(); account(); } d.settle(); account();
  };
  const apply = (op) => {
    const front = model.z[0], f = front === undefined ? null : model.win[front];
    if (op.type === 'move' || op.type === 'size') {
      const o = (op.type === 'move' ? MOVES : SIZES)[op.name];
      hold(o.keys, op.n);
      if (f) for (let i = 0; i < op.n; i++) {
        if (op.type === 'move') { f.x = Math.min(Math.max(0, f.x + (o.dx ?? 0)), 512 - f.w); f.y = Math.min(Math.max(8, f.y + (o.dy ?? 0)), 192 - f.h); }
        else { f.w = Math.min(Math.max(96, f.w + (o.dw ?? 0)), 512 - f.x); f.h = Math.min(Math.max(24, f.h + (o.dh ?? 0)), 192 - f.y); }
      }
    } else if (op.type === 'key') {
      // the model changes first: a window raised or closed gets or misses the seconds of this very turn
      if (op.key === '1' || op.key === '2') { d.down([op.key]); d.turn(); d.up([op.key]); raise('#' + op.key); account(); hold([], 0); }
      else if (op.key === 'x') { d.down(['x']); d.turn(); d.up(['x']); if (front !== undefined) { model.z.shift(); if (front[0] !== '#') delete model.data[front]; } account(); hold([], 0); }
      else { hold([op.key], 1); if (front !== undefined && front !== '#3') model.data[front].keys++; }
    } else if (op.type === 'open') openOp(op.id);
    else for (let i = 0; i < op.n; i++) { d.turn(); account(); }
  };
  let saidResize = false, last = null;
  const verify = (label) => {
    if (!eq(d.names(), model.z, label + ': windows, front first')) return false;
    let fine = true;
    for (const id of model.z) {
      const w = id[0] === '#' ? Number(id[1]) - 1 : d.slotOf(id);
      fine = eq(d.geom(w), model.win[id], `${label}: place of ${id}`) && fine;
      if (id === '#3') continue;
      // if loaded windows get no seconds at all, that is said once and the run goes on looking for other faults
      const got = d.data(w);
      if (id[0] !== '#' && got.secs === 0 && model.data[id].secs && got.keys === model.data[id].keys) {
        if (!noTicks) ok(false, `${label}: loaded window ${id} gets no seconds (said once; expected none from here on)`);
        noTicks = true; model.data[id].secs = 0;
      }
      fine = eq(got, model.data[id], `${label}: keys and seconds of ${id}`) && fine;
    }
    const n = failed + quietFails;
    d.banksRight(label);
    ok(d.state.sp === 0xFF00 || d.state.sp === 0xFEFE, label + ': stack pointer at idle $' + d.state.sp.toString(16));
    // a change of height of "Programs" (it draws from its bottom edge): said once, K_PAINTALL's picture taken over
    // and the run goes on looking for other faults
    const resized = last?.type === 'size' && /shorter|taller/.test(last.name) && model.z[0] === '#3';
    const diff = d.paintDiff(PLANT && label.endsWith('operation 3'), () => resized);
    if (diff && resized && saidResize) return fine && failed + quietFails === n;
    ok(!diff, `${label}: picture differs from K_PAINTALL: ${diff}; windows ${JSON.stringify(d.wins())}`);
    if (diff && resized) { saidResize = true; return fine; }
    return fine && failed + quietFails === n;
  };
  d.fillStack();
  let at = -1;
  for (let n = 0; n < ops.length; n++) {
    if (process.env.TRACE) console.log(n, JSON.stringify(ops[n]));
    d.fillStack();
    last = ops[n];
    apply(ops[n]);
    maxWindows = Math.max(maxWindows, model.z.length);
    if (!verify(`seed ${seed}, operation ${n}`)) { at = n; break; }
  }
  return { at, seconds, maxWindows };
}
const show = (o) => (o.type === 'open' ? 'open ' + o.id : o.type === 'key' ? 'key ' + o.key : o.type === 'wait' ? 'wait ' + o.n : `${o.name} ${o.n}`);
function shrink(seed, ops) {
  let best = ops, why = '', tries = 0;
  const t = Date.now();
  quiet = true;
  const attempt = (c) => {
    tries++; quietFails = 0; lastQuiet = '';
    let r;
    try { r = replay(seed, c); } catch (e) { if (!(e instanceof Stop)) throw e; return false; }
    if (r.at < 0 || !/picture differs/.test(lastQuiet)) return false;
    best = c.slice(0, r.at + 1); why = lastQuiet; return true;
  };
  const more = () => tries < 200 && Date.now() - t < 40000;
  for (let chunk = Math.ceil(best.length / 2); chunk >= 1 && more(); chunk >>= 1) for (let i = 0; i < best.length && more();) if (!attempt([...best.slice(0, i), ...best.slice(i + chunk)])) i += chunk;
  for (let i = 0; i < best.length && more(); i++) for (let n = 1; n < best[i]?.n && more(); n *= 2) if (attempt(best.map((o, j) => (j === i ? { ...o, n } : o)))) break;
  quiet = false;
  return { ops: best, why };
}
let shrunk = false;
sections.random = () => {
  // the shortest form of what the random runs find in "Programs", as a check of its own
  const c = boot(diskOf(RANDOM_FILES));                             // eleven files: the list fills the window
  c.press(['3']); c.press(['q'], 1);
  c.paintOk('"Programs" made one step shorter (3, then Q)');
  for (const seed of process.env.SEED ? [Number(process.env.SEED)] : [1, 2, 3]) {
    const ops = sequence(seed, Number(process.env.OPS ?? 150)), r = replay(seed, ops);
    console.log(`     random seed ${seed}: ${r.at < 0 ? ops.length + ' operations, all right' : 'stopped at operation ' + r.at + ' of ' + ops.length}, ${r.seconds} seconds ticked, up to ${r.maxWindows} windows`);
    if (r.at >= 0 && !PLANT && !shrunk && process.env.SHRINK !== '0') {
      shrunk = true;
      const s = shrink(seed, ops.slice(0, r.at + 1));
      console.log(`     shortest found (${s.ops.length}): ${s.ops.map(show).join('; ')}`);
      console.log('     ' + s.why);
    }
  }
};

// ==================================================================================================================
const only = process.env.ONLY ? process.env.ONLY.split(',') : Object.keys(sections);
const start = Date.now();
for (const s of only) {
  section = s; perSection.set(s, { checks: 0, failed: 0 });
  const t = Date.now();
  try { sections[s](); } catch (e) { if (!(e instanceof Stop)) throw e; ok(false, 'stopped: ' + e.message); }
  const r = perSection.get(s);
  console.log(`${r.failed ? 'FAIL' : 'ok  '} ${s}: ${r.checks - r.failed}/${r.checks} checks, ${((Date.now() - t) / 1000).toFixed(0)} s`);
}
console.log(`deepest stack: ${deepest.ops} bytes in use, ${deepest.paint} in K_PAINTALL (${deepest.windows} windows); room ${0xFF00 - STACK_LO}`);
if (PLANT) {
  const missed = [...perSection].filter(([, r]) => !r.failed).map(([s]) => s);
  console.log(missed.length ? 'PLANT=1: NOT CAUGHT in ' + missed.join(', ') : 'PLANT=1: every section failed, as expected');
}
console.log(`${failed ? 'FAILED' : 'PASSED'} ${checks - failed}/${checks}, ${((Date.now() - start) / 1000).toFixed(0)} s${PLANT ? ' (PLANT=1: a failure is expected)' : ''}`);
process.exit(failed ? 1 : 0);
