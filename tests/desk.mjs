// Phase 2a, the desktop (docs/CONTEXTS.md): after every operation the kernel's incremental picture must equal what
// K_PAINTALL (everything whole, back to front) paints over noise from the same state.
//   node tools/build-desk.mjs && node tests/desk.mjs
// Environment: SEED (one seed; default seeds 1-4), OPS (random operations a seed, default 300), PLANT=1 (spoil one
// pixel of one snapshot: the run must fail), SHRINK=0 (no shortening of a failing sequence), TRACE=1.
// KNOWN=title (off by default, not a pass): sets aside differences in the part of a title that overflows a window
// narrower than it, outside that window only, and counts them, so that other faults can be looked for behind it.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
const { machineFor } = await import('../vendor/hw-core/core/config.js');

const root = fileURLToPath(new URL('..', import.meta.url));
const read = (p) => new Uint8Array(readFileSync(resolve(root, p)));
const symbols = new Map();
for (const line of readFileSync(resolve(root, 'build/desk/desk.sym'), 'utf8').split('\n')) {
  const s = line.match(/^\s*([^\s:]+):?\s+EQU:?\s+0x([0-9A-F]+)/i);
  if (s) symbols.set(s[1], parseInt(s[2], 16) & 0xFFFF);
}
const sym = (n) => { if (!symbols.has(n)) throw new Error('desk.sym has no symbol ' + n); return symbols.get(n); };
const IDLE = sym('IDLE'), DONE = sym('DONE'), PAINTALL = sym('K_PAINTALL');
const FRAMES = 0xE044, ZCNT = 0xF000, ZLIST = 0xE1E0, TICKS = 0xF061, TSEEN = 0xF062, WINS = 0xE100;
const PICTURE = 512 * 384 / 2, BANK = 8192, DATA0 = 10;                   // added RAM banks 10, 11: the programs' data
const STACK_LO = 0xF100;                                                 // nothing but the stack from here to $FF00
const ROM = { home: read('build/desk/HOME.ROM'), ex: read('vendor/hw-core/roms/ts2068-1.rom'), commands: read('build/desk/BANKS.BIN') };
const SLOTS = { rom: 'stock-commands', speed: 8, contention: 'measured', memory: 'plus-512k', video: 'scld2', sound: 'ay-8912', extras: 'none' };
const hex = (v) => '$' + v.toString(16).toUpperCase().padStart(4, '0');

const ADVANCE = read('build/font.bin');
const TITLEW = ['Counter', 'Second Counter'].map((t) => [...t].reduce((n, c) => n + ADVANCE[c.charCodeAt(0) - 32], 0));
const KNOWN = process.env.KNOWN === 'title';
// is this differing pixel part of a title overflowing its window?
function overflow(wins, x, line) {
  return wins.some((r, w) => {
    const tw = TITLEW[w], x0 = r.x + Math.floor((r.w - tw) / 2) - 8;
    return r.open && tw + 16 > r.w && line >= 2 * r.y + 2 && line < 2 * r.y + 22 && x >= x0 && x < x0 + tw + 16 && (x < r.x || x >= r.x + r.w);
  });
}

class Failure extends Error {}
const fail = (why) => { throw new Failure(why); };

function mulberry(seed) {
  let s = seed >>> 0;
  return () => { s = (s + 0x6D2B79F5) >>> 0; let t = s; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return (t ^ (t >>> 14)) >>> 0; };
}

// ---- the keys, by the kernel's row order
const ROWS = ['^zxcv', 'asdfg', 'qwert', '12345', '09876', 'poiuy', '\nlkjh', ' $mnb'];
const KEY = {};
ROWS.forEach((r, row) => [...r].forEach((c, bit) => { KEY[c] = [row, bit]; }));
const MOVES = { left: { keys: '^5', dx: -4 }, right: { keys: '^8', dx: 4 }, down: { keys: '^6', dy: 2 }, up: { keys: '^7', dy: -2 } };
const SIZES = { narrower: { keys: 'o', dw: -8 }, wider: { keys: 'p', dw: 8 }, shorter: { keys: 'q', dh: -4 }, taller: { keys: 'a', dh: 4 } };
const LETTERS = 'bcdefghijklmnrstuvwyz';

// ---- one machine
function boot(seed) {
  const rnd32 = mulberry(seed ^ 0x5EED);
  const m = machineFor(SLOTS, ROM);
  const video = m.added.video, memory = m.added.memory, state = m.cpu.state;
  m.video.videoOn = false;
  const noise = (bytes, from = 0, to = bytes.length) => { for (let i = from; i < to; i++) bytes[i] = rnd32() >>> 11; };
  noise(memory.ram); noise(video.ram); noise(m.memory.ram, 0x4000);
  m.memory.ram[DONE] = 0;
  const peek = (a) => m.bus.peek(a & 0xFFFF);
  const peek16 = (a) => peek(a) | (peek(a + 1) << 8);
  const poke = (a, v) => { m.bus.map.write[(a & 0xFFFF) >>> 13][a & 0x1FFF] = v; };
  const atIdle = () => (state.pc === IDLE && !state.halted) || (state.halted && ((state.pc - 1) & 0xFFFF) >= IDLE && ((state.pc - 1) & 0xFFFF) < IDLE + 4);
  const runToIdle = (why) => { for (let n = 0; !atIdle(); n++) { if (n > 2e7) fail(why + ': the loop never came back, pc=' + hex(state.pc)); m.stepInstruction(); } };
  const busy = () => (video.read(0x52, m.bus.ticks) & 0x80) !== 0;
  let frames = 0;
  while (peek(DONE) !== 0xA5) { m.runFrame(); if (++frames > 600) fail('DONE not set after 600 frames, pc=' + hex(state.pc)); }
  runToIdle('boot');
  // one turn of the main loop: it has run when ticks has looked at FRAMES again
  const turn = () => {
    const was = peek(TSEEN);
    for (let n = 0; peek(TSEEN) === was; n++) { if (n > 4) fail('the loop does not turn, pc=' + hex(state.pc)); m.runFrame(); runToIdle('turn'); }
  };
  for (let i = 0; i < 3; i++) turn();
  const idleSP = state.sp;
  const down = (k) => { const [r, b] = KEY[k]; m.keyboard.matrix[r] &= ~(1 << b) & 0x1F; };
  const up = (k) => { const [r, b] = KEY[k]; m.keyboard.matrix[r] |= 1 << b; };
  return { m, video, memory, state, noise, peek, peek16, poke, runToIdle, busy, turn, down, up, idleSP };
}

const record = (mc, w) => { const a = WINS + 16 * w; return { x: mc.peek16(a), y: mc.peek(a + 2), h: mc.peek(a + 3), w: mc.peek16(a + 4), open: mc.peek(a + 9) }; };
const data = (mc, w) => { const at = (DATA0 + w) * BANK, r = mc.memory.ram; return { keys: r[at] | (r[at + 1] << 8), secs: r[at + 2] | (r[at + 3] << 8) }; };
// frames the kernel has taken into account, and the part of a second left over
const clock = (mc) => { const f = mc.peek16(FRAMES); return { f: (f - ((f - mc.peek(TSEEN)) & 255)) & 0xFFFF, t: mc.peek(TICKS) }; };

const stats = () => ({ ops: 0, covered: 0, partlyHiddenSeconds: 0, seconds: 0, bothClosed: 0, edges: new Set(), limits: new Set(), stackOps: 0, stackPaint: 0, known: 0 });

function makeRunner(seed, st, plantAt) {
  const mc = boot(seed);
  const slots0 = Array.from(mc.memory.slots);
  if (slots0.slice(0, 4).join() !== '0,1,2,3') fail('boot: slots 0-3 show ' + slots0.slice(0, 4));
  const picture1 = mc.video.ram.slice(24 * BANK, 24 * BANK + PICTURE);
  const model = { z: [0, 1], win: [record(mc, 0), record(mc, 1)], data: [data(mc, 0), data(mc, 1)] };
  let time = clock(mc), index = 0;
  const fillStack = () => { for (let a = STACK_LO; a < mc.idleSP; a++) mc.poke(a, 0xA7 ^ (a & 255)); };
  const depth = () => { for (let a = STACK_LO; a < mc.idleSP; a++) if (mc.peek(a) !== (0xA7 ^ (a & 255))) return mc.idleSP - a; return 0; };

  // hold keys for exactly n turns of the loop, release them, let it settle
  const hold = (keys, n) => {
    for (const k of keys) mc.down(k);
    for (let i = 0; i < n; i++) mc.turn();
    for (const k of keys) mc.up(k);
    mc.turn(); mc.turn();
  };

  function apply(op) {
    const front = model.z[0], f = front === undefined ? null : model.win[front];
    if (op.type === 'move' || op.type === 'size') {
      const d = (op.type === 'move' ? MOVES : SIZES)[op.name];
      hold(d.keys, op.n);
      if (f) for (let i = 0; i < op.n; i++) {
        if (op.type === 'move') {
          f.x = Math.min(Math.max(0, f.x + (d.dx ?? 0)), 504 - f.w);
          f.y = Math.min(Math.max(8, f.y + (d.dy ?? 0)), 180 - f.h);
        } else {
          f.w = Math.min(Math.max(96, f.w + (d.dw ?? 0)), 504 - f.x);
          f.h = Math.min(Math.max(24, f.h + (d.dh ?? 0)), 180 - f.y);
        }
      }
    } else if (op.type === 'key') {
      hold(op.key, op.n);
      if (op.key === '1' || op.key === '2') {
        const w = op.key === '1' ? 0 : 1;
        model.z = [w, ...model.z.filter((v) => v !== w)]; model.win[w].open = 1;
      } else if (op.key === 'x') { if (f) { f.open = 0; model.z.shift(); } }
      else if (f) model.data[front].keys = (model.data[front].keys + 1) & 0xFFFF;
    } else for (let i = 0; i < op.n; i++) mc.turn();                       // wait
  }

  function verify() {
    const { peek, state, video, memory } = mc;
    // the window list and records
    const z = Array.from({ length: peek(ZCNT) }, (_, i) => peek(ZLIST + i));
    if (z.join() !== model.z.join()) fail(`window list is [${z}], expected [${model.z}]`);
    for (let w = 0; w < 2; w++) {
      const r = record(mc, w), e = model.win[w];
      if ((r.x & 1) || r.x + r.w + 8 > 512 || r.y < 8 || r.y + r.h + 4 > 184 || r.w < 96 || r.h < 24) fail(`window ${w + 1} is outside the limits: ${JSON.stringify(r)}`);
      if (JSON.stringify(r) !== JSON.stringify(e)) fail(`window ${w + 1} record ${JSON.stringify(r)}, expected ${JSON.stringify(e)}`);
    }
    // programs' data: keys exactly; seconds: every open window gets every second handed out, a closed one none
    const now = clock(mc), passed = (now.f - time.f) & 0xFFFF, total = time.t + passed - now.t;
    if (total % 60) fail(`seconds bookkeeping: ${time.t} + ${passed} frames leaves ${now.t}`);
    const s = total / 60;
    time = now;
    for (let w = 0; w < 2; w++) {
      const d = data(mc, w), e = model.data[w];
      e.secs = (e.secs + (model.win[w].open ? s : 0)) & 0xFFFF;
      if (d.keys !== e.keys) fail(`program ${w + 1} KEYS = ${d.keys}, expected ${e.keys}`);
      if (d.secs !== e.secs) fail(`program ${w + 1} SECONDS = ${d.secs}, expected ${e.secs} (${s} s passed, window ${model.win[w].open ? 'open' : 'closed'})`);
    }
    // machine state
    if (state.sp !== mc.idleSP) fail(`stack pointer at idle ${hex(state.sp)}, was ${hex(mc.idleSP)}`);
    if (Array.from(memory.slots.slice(0, 4)).join() !== '0,1,2,3' || memory.slots[7] !== slots0[7]) fail('slots are ' + Array.from(memory.slots));
    st.stackOps = Math.max(st.stackOps, depth());
    // the picture against the painter's way, over noise so that anything it leaves unpainted shows
    for (let n = 0; mc.busy(); n++) { if (n > 4e6) fail('chip still busy'); mc.m.stepInstruction(); }
    mc.runToIdle('before snapshot');
    const got = video.ram.slice(0, PICTURE);
    if (index === plantAt) got[100 * 256 + 37] ^= 0x10;
    mc.noise(video.ram, 0, PICTURE);
    fillStack();
    const sp = (mc.idleSP - 2) & 0xFFFF;
    mc.poke(sp, IDLE & 255); mc.poke(sp + 1, IDLE >> 8);
    state.sp = sp; state.pc = PAINTALL; state.halted = 0; state.prefix = 0;
    for (let n = 0; !(state.pc === IDLE && state.sp === mc.idleSP); n++) { if (n > 2e7) fail('K_PAINTALL did not return, pc=' + hex(state.pc)); mc.m.stepInstruction(); }
    st.stackPaint = Math.max(st.stackPaint, depth());
    for (let n = 0; mc.busy(); n++) { if (n > 4e6) fail('K_PAINTALL: chip still busy'); mc.m.stepInstruction(); }
    mc.runToIdle('after K_PAINTALL');
    let first = -1, count = 0;
    for (let i = 0; i < PICTURE; i++) for (const sh of [4, 0]) if (((got[i] >> sh) & 15) !== ((video.ram[i] >> sh) & 15)) {
      const at = 2 * i + (sh ? 0 : 1);
      if (KNOWN && overflow(model.win, at % 512, Math.floor(at / 512))) { st.known++; continue; }
      if (first < 0) first = at;
      count++;
    }
    if (first >= 0) {
      const x = first % 512, line = Math.floor(first / 512), i = first >> 1, sh = x & 1 ? 0 : 4;
      fail(`picture: ${count} pixels differ; first at x=${x} line=${line} (y=${line >> 1}): kernel left ${(got[i] >> sh) & 15}, K_PAINTALL paints ${(video.ram[i] >> sh) & 15}; front=${model.z[0]}, windows ${JSON.stringify(model.win)}`);
    }
    if (index === plantAt) got[100 * 256 + 37] ^= 0x10;
    video.ram.set(got, 0);                                                  // the kernel goes on from its own picture
    for (let i = 0; i < PICTURE; i++) if (video.ram[24 * BANK + i] !== picture1[i]) fail('picture 1 changed at byte ' + i);
    fillStack();
    return s;
  }

  fillStack();
  verify();                                                               // the first screen
  return (op) => {
    index++;
    fillStack();
    apply(op);
    const s = verify();
    // what the run has covered
    st.ops++; st.seconds += s;
    const [a, b] = model.z.map((w) => model.win[w]);
    if (!a) st.bothClosed++;
    if (b) {
      const inside = b.x >= a.x && b.x + b.w + 8 <= a.x + a.w && b.y >= a.y && b.y + b.h + 4 <= a.y + a.h;
      const overlap = b.x < a.x + a.w && a.x < b.x + b.w && b.y < a.y + a.h && a.y < b.y + b.h;
      if (inside) st.covered++;
      if (overlap && !inside) st.partlyHiddenSeconds += s;
    }
    if (a) {
      if (a.x === 0) st.edges.add('left'); if (a.x + a.w === 504) st.edges.add('right');
      if (a.y === 8) st.edges.add('top'); if (a.y + a.h === 180) st.edges.add('bottom');
      if (a.w === 96) st.limits.add('min w'); if (a.h === 24) st.limits.add('min h');
      if (a.w === 504) st.limits.add('max w'); if (a.h === 172) st.limits.add('max h');
    }
  };
}

// ---- sequences: independent of the machine, so that a failing one can be replayed and cut down
const move = (name, n) => ({ type: 'move', name, n }), size = (name, n) => ({ type: 'size', name, n });
const key = (k, n = 1) => ({ type: 'key', key: k, n }), wait = (n) => ({ type: 'wait', n });

function sequence(seed, count) {
  const rnd32 = mulberry(seed), rnd = (a, b) => a + (rnd32() % (b - a + 1)), pick = (a) => a[rnd32() % a.length];
  const dirs = Object.keys(MOVES), sizes = Object.keys(SIZES);
  const corner = () => [move(pick(['left', 'right']), 130), move(pick(['up', 'down']), 90)];
  const scripts = [
    corner,
    () => [move('left', 130), move('up', 90), move('right', 130), move('down', 90)],
    () => [size(pick(['narrower', 'wider']), 55), size(pick(['shorter', 'taller']), 45), ...corner()],
    // one window over all of the other: the back one small, the front one as large as it goes
    () => [key('1'), size('narrower', 55), size('shorter', 45), key('2'), move('left', 130), move('up', 90), size('wider', 55), size('taller', 45),
      wait(rnd(70, 130)), key(pick([...LETTERS])), move('right', 3), size('narrower', rnd(1, 30)), size('shorter', rnd(1, 30)), key('1'), key('2')],
    () => [key('x'), key('x'), wait(rnd(65, 140)), key(pick([...LETTERS])), key('x'), move('left', 2), size('wider', 2), key(pick(['1', '2'])), wait(rnd(1, 70)), key(pick(['1', '2']))],
    () => [key(pick(['1', '2'])), wait(rnd(60, 190))],
  ];
  const ops = [];
  let s = 0;
  while (ops.length < count) {
    if (rnd(0, 11) === 0) { ops.push(...scripts[s++ % scripts.length]()); continue; }
    const k = rnd(0, 99);
    if (k < 34) ops.push(move(pick(dirs), rnd(0, 4) ? rnd(1, 8) : rnd(9, 50)));
    else if (k < 58) ops.push(size(pick(sizes), rnd(0, 4) ? rnd(1, 6) : rnd(7, 30)));
    else if (k < 70) ops.push(key(pick(['1', '2']), rnd(0, 5) ? 1 : rnd(2, 6)));
    else if (k < 76) ops.push(key('x', rnd(0, 5) ? 1 : rnd(2, 6)));
    else if (k < 92) ops.push(key(pick([...LETTERS]), rnd(0, 5) ? 1 : rnd(2, 6)));
    else ops.push(wait(rnd(1, 90)));
  }
  return ops;
}

const show = (op) => (op.type === 'wait' ? `wait ${op.n}` : op.type === 'key' ? `key ${op.key}${op.n > 1 ? ' held ' + op.n : ''}` : `${op.name} ${op.n}`);

// the first failing operation of a sequence on a fresh machine, or null
function replay(seed, ops, st, plantAt = -1) {
  let done = -1;
  try {
    const step = makeRunner(seed, st, plantAt);
    for (let i = 0; i < ops.length; i++) {
      done = i;
      if (process.env.TRACE) console.log(i, show(ops[i]));
      step(ops[i]);
    }
  } catch (e) {
    if (!(e instanceof Failure)) throw e;
    return { at: done, why: e.message };
  }
  return null;
}

function shrink(seed, ops) {
  let best = ops, tries = 0;
  const attempt = (c) => { tries++; const r = replay(seed, c, stats()); if (r) { best = c.slice(0, r.at + 1); return r; } return null; };
  for (let chunk = Math.ceil(best.length / 2); chunk >= 1 && tries < 250; chunk >>= 1) {
    for (let i = 0; i < best.length && tries < 250;) if (!attempt([...best.slice(0, i), ...best.slice(i + chunk)])) i += chunk;
  }
  for (let i = 0; i < best.length && tries < 320; i++) {                    // then shorter holds
    for (let n = 1; n < best[i]?.n && tries < 320; n *= 2) if (attempt(best.map((o, j) => (j === i ? { ...o, n } : o)))) break;
  }
  return { ops: best, why: replay(seed, best, stats())?.why };
}

const plant = process.env.PLANT === '1';
const seeds = process.env.SEED ? [Number(process.env.SEED)] : [1, 2, 3, 4];
const count = Number(process.env.OPS ?? 300);
let bad = 0;
for (const seed of seeds) {
  const ops = sequence(seed, count), st = stats(), t0 = Date.now();
  const r = replay(seed, ops, st, plant ? 5 : -1);
  console.log(`${r ? 'FAIL' : 'ok  '} seed ${seed}: ${st.ops} operations, ${st.seconds} seconds ticked (${st.partlyHiddenSeconds} with a window partly hidden), ` +
    `one window wholly under the other after ${st.covered}, both closed after ${st.bothClosed}, edges ${[...st.edges]}, sizes ${[...st.limits]}, ` +
    `deepest stack ${st.stackOps} bytes (K_PAINTALL ${st.stackPaint}), ${((Date.now() - t0) / 1000).toFixed(0)} s` + (KNOWN ? `, ${st.known} title-overflow pixels set aside` : ''));
  if (!r) continue;
  bad++;
  console.log(`     operation ${r.at} (${r.at < 0 ? 'boot' : show(ops[r.at])}): ${r.why}`);
  if (!plant && process.env.SHRINK !== '0' && r.at >= 0) {
    const s = shrink(seed, ops.slice(0, r.at + 1));
    console.log(`     shortest found (${s.ops.length}): ${s.ops.map(show).join('; ')}`);
    console.log('     ' + s.why);
  }
  break;
}
console.log(`${bad ? 'FAILED' : 'PASSED'}${plant ? ' (PLANT=1: a failure is expected)' : ''}`);
process.exit(bad ? 1 : 0);
