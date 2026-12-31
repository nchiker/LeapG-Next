// Shared by tests/pointer.mjs and tests/menus.mjs: a machine, its keys and pointer, K_PAINTALL comparison, checks.
// Build first: node tools/build-desk.mjs
import { readFileSync, mkdirSync, renameSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
const { machineFor } = await import('../vendor/hw-core/core/config.js');
const { createMemoryDisk } = await import('../vendor/hw-core/core/storage-part.js');
export { createMemoryDisk };

export const root = fileURLToPath(new URL('..', import.meta.url));
export const read = (p) => new Uint8Array(readFileSync(root + p));
export const sym = new Map(readFileSync(root + 'build/desk/desk.sym', 'utf8').split('\n')
  .map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((s) => [s[1], parseInt(s[2], 16) & 0xFFFF]));
const IDLE = sym.get('IDLE'), PAINTALL = sym.get('K_PAINTALL');
const ROM = { home: read('build/desk/HOME.ROM'), ex: read('vendor/hw-core/roms/ts2068-1.rom'), commands: read('build/desk/BANKS.BIN') };
const SLOTS = { rom: 'stock-commands', speed: 8, contention: 'measured', memory: 'plus-1792k', video: 'scld2', sound: 'ay-8912', extras: 'none' };
export const PLANT = process.env.PLANT === '1';
// the dialog (src/dialog.asm): its state, box, buttons; ZOOMT the zoomed windows' old places
export const DLG = 0xE520, DWHO = 0xE521, DANS = 0xE524, DARMED = 0xE525, DBX = 0xE52A, DBY = 0xE52C, DBH = 0xE52D, DBW = 0xE52E;
export const DBTY = 0xE532, DIY = 0xE531, DFY = 0xE530, DTX = 0xE533, DXS = 0xE541, DWS = 0xE547, DREC = 0xE560, ZOOMT = 0xE580;

export const DONE = 0xE046, ZCNT = 0xF000, DCNT = 0xF009, TSEEN = 0xF062, THEME = 0xF077, ZLIST = 0xE1E0, WINS = 0xE100;
export const PROGS = 0xE200, BMAP = sym.get('BMAP'), PEND = 0xE700, PX = 0xE730, PY = 0xE732, DRAG = 0xE73D, MENU = 0xE7E0, MSEL = 0xE7E1, MN = 0xE7E4, MX0 = 0xE7E6, MW = 0xE7E8;
export const NPROG = 3, NWIN = 14, POOL = 18, NBANK = 224, BANK = 8192, PICTURE = 512 * 384 / 2, STACK_LO = 0xF100;

mkdirSync(root + 'build/fixtures', { recursive: true });
export function assemble(name, src, flags = []) {
  const out = `build/fixtures/${name}.LGP`;
  execFileSync('sjasmplus', ['--nologo', '--msg=war', '-Isrc', ...flags, `-DOUT="${out}.${process.pid}"`, src], { cwd: root, stdio: 'inherit' });
  renameSync(root + `${out}.${process.pid}`, root + out);         // whole at once: suites run side by side
  return read(out);
}
export const diskOf = (files) => createMemoryDisk(Object.fromEntries(Object.entries(files).map(([n, b]) => [n + '.LGP', b])));
export function mulberry(seed) {
  let s = seed >>> 0;
  return () => { s = (s + 0x6D2B79F5) >>> 0; let t = s; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return (t ^ (t >>> 14)) >>> 0; };
}
export function rng(seed) {
  const r = mulberry(seed);
  const rnd = (a, b) => a + (r() % (b - a + 1));
  return { rnd, pick: (a) => a[r() % a.length] };
}

// ---- checks, in sections; with PLANT=1 every section must fail
let section = null, checks = 0, failed = 0, printed = 0, plantPaint = false;
const results = new Map();
export const sections = {};
export class Stop extends Error {}
export const ok = (c, what, { quietly = false } = {}) => {
  const s = results.get(section);
  checks++; s.checks++;
  if (!c) { failed++; s.failed++; if (process.env.ALL || (!quietly && s.failed <= 6 && printed++ < 60)) console.log(`FAIL [${section}] ${what}`); }
  return !!c;
};
export const current = () => section;
export const eq = (got, want, what) => ok(JSON.stringify(got) === JSON.stringify(want), `${what}: got ${JSON.stringify(got)}, expected ${JSON.stringify(want)}`);
export const deepest = { stack: 0 };
export function runSections() {
  const only = process.env.ONLY ? process.env.ONLY.split(',') : Object.keys(sections);
  const start = Date.now();
  for (const name of only) {
    section = name; results.set(name, { checks: 0, failed: 0 }); plantPaint = PLANT;
    const t = Date.now();
    try { sections[name](); } catch (e) { if (!(e instanceof Stop)) throw e; ok(false, 'stopped: ' + e.message); }
    const r = results.get(name);
    console.log(`${r.failed ? 'FAIL' : 'ok  '} ${name}: ${r.checks - r.failed}/${r.checks} checks, ${((Date.now() - t) / 1000).toFixed(0)} s`);
  }
  console.log(`deepest stack seen: ${deepest.stack} bytes of ${0xFF00 - STACK_LO}`);
  if (PLANT) {
    const missed = [...results].filter(([, r]) => !r.failed).map(([s]) => s);
    console.log(missed.length ? 'PLANT=1: NOT CAUGHT in ' + missed.join(', ') : 'PLANT=1: every section failed, as expected');
  }
  console.log(`${failed ? 'FAILED' : 'PASSED'} ${checks - failed}/${checks}, ${((Date.now() - start) / 1000).toFixed(0)} s${PLANT ? ' (PLANT=1: a failure is expected)' : ''}`);
  process.exit(failed ? 1 : 0);
}

// ---- a machine
const ROWS = ['^zxcv', 'asdfg', 'qwert', '12345', '09876', 'poiuy', '\nlkjh', ' $mnb'];
export const ARROW = { left: 1, right: 2, up: 4, down: 8 };
export function boot(disk = createMemoryDisk(), { seed = 1, memory: fitted = SLOTS.memory, card = false } = {}) {
  // card: the set as the card gets it (no built-in windows but "Programs"), in place of the tests' own with two counters
  const m = machineFor({ ...SLOTS, memory: fitted }, card ? { ...ROM, commands: read('build/desk/CARD.BIN') } : ROM, { storageHost: disk });
  const video = m.added.video, memory = m.added.memory, state = m.cpu.state, R = m.memory.ram, nk = m.keyboard.newKeys;
  const noise = mulberry(seed ^ 0x5EED);
  for (const [ram, from] of [[memory.ram, 0], [video.ram, 0], [R, 0x4000]]) for (let i = from; i < ram.length; i++) ram[i] = noise() >>> 11;
  R[DONE] = 0;
  for (let a = STACK_LO; a < 0xFF00; a++) R[a] = 0xA7 ^ (a & 255);
  const peek = (a) => m.bus.peek(a & 0xFFFF), peek16 = (a) => peek(a) | (peek(a + 1) << 8);
  const poke = (a, v) => { m.bus.map.write[(a & 0xFFFF) >>> 13][a & 0x1FFF] = v; };
  const poke16 = (a, v) => { poke(a, v & 255); poke(a + 1, v >> 8); };
  const atIdle = () => (state.pc === IDLE && !state.halted) || (state.halted && ((state.pc - 1) & 0xFFFF) >= IDLE && ((state.pc - 1) & 0xFFFF) < IDLE + 4);
  const busy = () => (video.read(0x52, m.bus.ticks) & 0x80) !== 0;
  const where = () => 'pc=$' + state.pc.toString(16);
  const runToIdle = () => { for (let n = 0; !atIdle(); n++) { if (n > 2e7) throw new Stop('the loop never came back, ' + where()); m.stepInstruction(); } };
  const run = (n) => { for (let i = 0; i < n; i++) m.runFrame(); };
  // one turn of the main loop. With a menu open the loop does not look at the frame count: a frame is a turn.
  const turn = () => {
    const was = peek(TSEEN);
    if (peek(MENU) || peek(DLG) >= 3) { m.runFrame(); runToIdle(); return; }
    for (let n = 0; peek(TSEEN) === was && !peek(MENU) && peek(DLG) < 3; n++) { if (n > 300) throw new Stop('the loop does not turn, ' + where()); m.runFrame(); }
    runToIdle();
  };
  const settle = () => {
    turn(); turn();
    for (let n = 0; peek(PEND) || (peek(DCNT) && !peek(MENU)) || peek(DLG) === 1 || peek(DLG) === 2; n++) { if (n > 80) throw new Stop('never settles'); turn(); }
    // "Programs" reads the card a file a turn: wait for it (while its window is open)
    for (let n = 0; reading(); n++) { if (n > 300) throw new Stop('the card is never read through'); turn(); }
    for (let n = 0; busy(); n++) { if (n > 4e6) throw new Stop('chip stays busy'); m.stepInstruction(); }
    runToIdle();
  };
  const reading = () => !peek(MENU) && peek(DLG) < 3 && Array.from({ length: peek(ZCNT) }, (_, i) => peek(ZLIST + i)).includes(2) && memory.ram[peek(PROGS + 34) * BANK + 3] === 1;
  const key = (ch, down) => { const r = ROWS.findIndex((s) => s.includes(ch)), b = ROWS[r].indexOf(ch); if (down) m.keyboard.matrix[r] &= ~(1 << b) & 0xFF; else m.keyboard.matrix[r] |= 1 << b; };
  const down = (keys) => keys.forEach((k) => key(k, true)), up = (keys) => keys.forEach((k) => key(k, false));
  const press = (keys, n = 2) => { down(keys); for (let i = 0; i < (peek(DLG) >= 3 ? Math.max(n, 2) : n); i++) turn(); up(keys); settle(); };   // a dialog's turn is one frame

  // the pointer: put where wanted (the arrows themselves are tested on their own), and its button
  const ptr = () => [peek16(PX), peek16(PY)];
  const warp = (x, line) => { poke16(PX, Math.max(0, Math.min(511, x))); poke16(PY, Math.max(0, Math.min(383, line))); };
  const buttonDown = (which = 'alt') => { if (which === 'alt') nk[1] |= 0x80; else if (which === 'ralt') nk[2] |= 1; else nk[0] |= 0x10; turn(); turn(); };
  const buttonUp = () => { nk[1] = 0; nk[2] = 0; nk[0] &= ~0x10; turn(); settle(); };
  const click = (x, line, which) => { warp(x, line); buttonDown(which); buttonUp(); };
  const drag = (x0, y0, x1, y1) => { warp(x0, y0); buttonDown(); warp(x1, y1); turn(); buttonUp(); };

  const geom = (w) => { const a = WINS + 16 * w; return { x: peek16(a), y: peek(a + 2), h: peek(a + 3), w: peek16(a + 4) }; };
  const order = () => Array.from({ length: peek(ZCNT) }, (_, i) => peek(ZLIST + i));
  const wins = () => order().map((w) => ({ n: w, ...geom(w) }));
  const hidden = () => Array.from({ length: NWIN }, (_, w) => w).filter((w) => peek(WINS + 16 * w + 9) === 2);   // "Return to desktop"
  const bytes = (a, n) => Array.from({ length: n }, (_, i) => peek(a + i));
  const data = (w, n = 8) => { const at = peek(PROGS + 16 * w + 2) * BANK; return memory.ram.slice(at, at + n); };
  const word = (w, at) => { const d = data(w, at + 2); return d[at] | (d[at + 1] << 8); };
  const title = (w) => { const a = WINS + 16 * w, p = peek16(a + 6); return String.fromCharCode(...bytes(p, peek(a + 8))); };

  const fillStack = () => { for (let a = STACK_LO; a < state.sp; a++) poke(a, 0xA7 ^ (a & 255)); };
  const depth = () => { for (let a = STACK_LO; a < 0xFF00; a++) if (peek(a) !== (0xA7 ^ (a & 255))) { deepest.stack = Math.max(deepest.stack, 0xFF00 - a); return; } };
  const picture = () => video.ram.slice(0, PICTURE);
  const pixel = (x, line) => { const b = video.ram[line * 256 + (x >> 1)]; return x & 1 ? b & 15 : b >> 4; };
  // the kernel's picture against K_PAINTALL over noise, from the same state; null if the same
  const paintDiff = () => {
    for (let n = 0; busy(); n++) { if (n > 4e6) throw new Stop('chip stays busy'); m.stepInstruction(); }
    runToIdle();
    depth();
    const got = picture(), shown = got.slice();
    if (plantPaint) { shown[100 * 256 + 37] ^= 0x10; plantPaint = false; }
    for (let i = 0; i < PICTURE; i++) video.ram[i] = noise() >>> 11;
    fillStack();
    const idleSP = state.sp, sp = (idleSP - 2) & 0xFFFF;
    poke(sp, IDLE & 255); poke(sp + 1, IDLE >> 8);
    state.sp = sp; state.pc = PAINTALL; state.halted = 0; state.prefix = 0;
    for (let n = 0; !(state.pc === IDLE && state.sp === idleSP); n++) { if (n > 3e7) throw new Stop('K_PAINTALL did not return, ' + where()); m.stepInstruction(); }
    depth();
    for (let n = 0; busy(); n++) { if (n > 4e6) throw new Stop('chip stays busy'); m.stepInstruction(); }
    runToIdle();
    let count = 0, x0 = 512, x1 = 0, l0 = 384, l1 = 0;
    // with a dialog up nothing under it is painted again: only the box is compared
    const up = peek(DLG) >= 3, bx = peek16(DBX), bw = peek16(DBW), bl = 2 * peek(DBY), bh = 2 * peek(DBH);
    const outside = (i) => up && (2 * (i % 256) < bx || 2 * (i % 256) >= bx + bw || (i >> 8) < bl || (i >> 8) >= bl + bh);
    for (let i = 0; i < PICTURE; i++) if (shown[i] !== video.ram[i] && !outside(i)) { count++; x0 = Math.min(x0, 2 * (i % 256)); x1 = Math.max(x1, 2 * (i % 256) + 1); l0 = Math.min(l0, i >> 8); l1 = Math.max(l1, i >> 8); }
    video.ram.set(got, 0);
    fillStack();
    return count ? `${count} bytes differ in x=${x0}-${x1}, screen lines ${l0}-${l1} (y=${l0 >> 1}-${l1 >> 1})` : null;
  };
  const paintOk = (what) => { const d = paintDiff(); return ok(!d, `${what}: picture differs from K_PAINTALL: ${d}; windows ${JSON.stringify(wins())}`); };

  // the main loop kept busy while fn runs (frames only: d.run): interrupts go on, nothing is looked at until it ends
  const whileBusy = (fn) => {
    runToIdle();
    const STUB = 0xE7F0, FLAG = STUB + 10;                          // ei; wait: ld a,(FLAG); or a; jr nz,wait; ret
    [0xFB, 0x3A, FLAG & 255, FLAG >> 8, 0xB7, 0x20, 0xFA, 0xC9].forEach((v, i) => poke(STUB + i, v));
    poke(FLAG, 1);
    state.sp = (state.sp - 2) & 0xFFFF; poke(state.sp, IDLE & 255); poke(state.sp + 1, IDLE >> 8);
    state.pc = STUB; state.halted = 0; state.prefix = 0;
    fn();
    poke(FLAG, 0);
    for (let n = 0; !atIdle(); n++) { if (n > 2e6) throw new Stop('the busy loop did not end, ' + where()); m.stepInstruction(); }
    settle();
  };

  for (let i = 0; i < 1500 && R[DONE] !== 0xA5; i++) m.runFrame();
  if (R[DONE] !== 0xA5) throw new Stop('boot: DONE not set, ' + where());
  settle(); settle();
  depth(); fillStack();

  // load programs from the card by keyboard, in the order given; then close the card's list again
  const load = (names, { keepList = false } = {}) => {
    const sorted = disk.names().filter((n) => n.endsWith('.LGP')).map((n) => n.slice(0, -4)).sort();
    let sel = 0;
    const out = {};
    for (const name of names) {
      press(['3']);
      const i = sorted.indexOf(name);
      while (sel !== i) { press([sel < i ? 'j' : 'k'], 1); sel += sel < i ? 1 : -1; }
      press(['\n']);
      out[name] = order()[0];
    }
    if (!keepList) { press(['3']); press(['x']); }
    return out;
  };

  // a dialog up: its box; a click on button i; a click at (x, y) of the file box's contents. The button first stays up long
  // enough for the box to take clicks
  const dlg = () => ({ state: peek(DLG), x: peek16(DBX), y: peek(DBY), w: peek16(DBW), h: peek(DBH) });
  const arm = () => { run(40); runToIdle(); };
  const dlgClick = (i) => { arm(); click(peek16(DBX) + peek16(DXS + 2 * i) + (peek16(DWS + 2 * i) >> 1), 2 * (peek(DBY) + peek(DBTY) + 5)); };
  const boxClick = (x, y) => { arm(); click(peek16(DREC) + x, 2 * (peek(DREC + 2) + y) + 1); };
  const boxH = () => peek(DREC + 3), boxW = () => peek16(DREC + 4);

  return { dlg, arm, dlgClick, boxClick, boxH, boxW, m, R, video, memory, state, nk, disk, peek, peek16, poke, poke16, run, turn, settle, down, up, press, ptr, warp, buttonDown, buttonUp, click, drag, whileBusy,
    geom, order, hidden, wins, bytes, data, word, title, picture, pixel, paintDiff, paintOk, load };
}
