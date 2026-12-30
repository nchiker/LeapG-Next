// The board probe for Paint (src/probe-paint.asm, docs/PAINT.md section 8) on the lab's machine: it passes on a sound
// machine, shows FAIL for each planted fault, never hangs, and says so when the hardware is missing. Builds it first.
//   node tests/probe.mjs        screenshots: build/probe/*.png
import { readFileSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { deflateSync, crc32 } from 'node:zlib';
import { fileURLToPath } from 'node:url';
const { machineFor } = await import('../vendor/hw-core/core/config.js');
const root = fileURLToPath(new URL('..', import.meta.url));
execFileSync('node', ['tools/probe-paint.mjs'], { cwd: root });
const read = (p) => new Uint8Array(readFileSync(root + p));
const SET = 'build/card/ROMS/PROBE/';
const sym = new Map(readFileSync(root + 'build/probe/probe.sym', 'utf8').split('\n')
  .map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((s) => [s[1], parseInt(s[2], 16) & 0xFFFF]));
const at = (n) => { if (!sym.has(n)) throw new Error('no symbol ' + n); return sym.get(n); };

let checks = 0, failed = 0;
const t0 = Date.now(), note = (what) => console.log(`${((Date.now() - t0) / 1000).toFixed(0)} s: ${what}`);
const ok = (c, what) => { checks++; if (!c) { failed++; console.log('FAIL ' + what); } return c; };

function boot(slotsOver = {}, { banks = true } = {}) {
  const slots = { rom: banks ? 'stock-commands' : 'stock', speed: 8, contention: 'measured', memory: 'plus-512k', video: 'scld2', sound: 'ay-8912', extras: 'none', ...slotsOver };
  const m = machineFor(slots, { home: read(SET + 'HOME.ROM'), ex: read('vendor/hw-core/roms/ts2068-1.rom'), ...(banks ? { commands: read(SET + 'BANKS.BIN') } : {}) });
  // rubbish in memory first
  let s = 12345;
  const noise = () => (s = (Math.imul(s, 1103515245) + 12345) >>> 0) >>> 24;
  for (const [ram, from] of [[m.added.memory?.ram, 0], [m.added.video?.ram, 0], [m.memory.ram, 0x4000]]) if (ram) for (let i = from; i < ram.length; i++) ram[i] = noise();
  return m;
}
const R = (m, a) => m.memory.ram[a];
const R16 = (m, a) => R(m, a) | (R(m, a + 1) << 8);
const lines = (m, i) => R16(m, at('TIMES') + 4 * i) | (R16(m, at('TIMES') + 4 * i + 2) << 16);

// Runs to the report. hooks: STAGE value -> what to do to the machine just before that check: at the check's first
// mapping of a video bank (a write of $48), so before it reads anything.
function run(m, hooks = {}, { frames = 12000, key = false, until = 6 } = {}) {
  const v = m.added.video, write = v.write.bind(v), done = new Set();
  v.write = (r, value, t) => {
    const stage = r === 0x48 ? R(m, at('STAGE')) : 0;
    if (hooks[stage] && !done.has(stage)) { done.add(stage); hooks[stage](m); }
    return write(r, value, t);
  };
  for (let n = 0; n < frames; n++) {
    m.runFrame();
    if (key && R(m, at('TEST')) === 4) m.keyboard.matrix[7] = n % 120 > 110 ? 0x1E : 0x1F;
    if (R(m, at('STAGE')) === 0xFF || (R(m, at('STAGE')) && R(m, at('TEST')) > until)) return { frames: n };
  }
  throw new Error(`no report after ${frames} frames (stage ${R(m, at('STAGE'))}, test ${R(m, at('TEST'))}, pc=$${m.cpu.state.pc.toString(16)})`);
}

const results = (m) => [1, 2, 3, 4, 5].map((t) => R(m, at('RES') + t));
const NAMES = ['', 'PASS', 'FAIL', 'LOOK'];
const verdicts = (m) => results(m).map((r) => NAMES[r]).join(' ');
const why = (m, t) => { let a = R16(m, at('WHY') + 2 * t), s = ''; for (let c; (c = m.bus.peek(a++)) && s.length < 40;) s += String.fromCharCode(c); return s; };

function shot(m, name) {
  for (let i = 0; i < 3; i++) m.runFrame();
  const f = m.video.frame(), px = new Uint8Array(f.rgba.buffer, f.rgba.byteOffset, f.width * f.height * 4);
  const n = f.height === 240 ? 2 : 1, w = f.width, h = f.height * n, raw = Buffer.alloc(h * (w * 3 + 1));
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) raw.set(px.subarray(((y / n | 0) * w + x) * 4, ((y / n | 0) * w + x) * 4 + 3), y * (w * 3 + 1) + 1 + x * 3);
  const chunk = (type, data) => {
    const body = Buffer.concat([Buffer.from(type), data]), head = Buffer.alloc(4), sum = Buffer.alloc(4);
    head.writeUInt32BE(data.length); sum.writeUInt32BE(crc32(body));
    return Buffer.concat([head, body, sum]);
  };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr.set([8, 2, 0, 0, 0], 8);
  writeFileSync(root + `build/probe/${name}.png`, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}

// ---- a sound machine, no key
{
  const m = boot();
  const { frames } = run(m);
  const sum = R16(m, at('SUM'));
  ok(verdicts(m) === 'PASS PASS PASS PASS PASS', `sound machine: ${verdicts(m)}; ${[1, 2, 3, 4, 5].map((t) => why(m, t)).join('|')}; view sum $${sum.toString(16)}`);
  ok(R(m, at('TIMEROK')) === 1, `timer: ${R16(m, at('TLINES'))} lines in 8 frames`);
  ok(R(m, at('T4HOW')) === 2, 'no key: stopped by the timer');
  ok([0, 1, 2, 3].every((i) => lines(m, i) > 0), 'every time was measured: ' + [0, 1, 2, 3].map((i) => lines(m, i)).join(' '));
  console.log(`ran ${frames} frames; lab times in lines: copy ${lines(m, 0)}, restore ${lines(m, 1)}, blank ${lines(m, 2)}, snake ${lines(m, 3)}; stopped cells ${R16(m, at('CELLS'))}`);
  shot(m, 'pass');
  // R runs it again
  m.keyboard.matrix[2] &= ~8 & 0xFF;
  for (let i = 0; i < 20; i++) m.runFrame();
  m.keyboard.matrix[2] |= 8;
  ok(R(m, at('STAGE')) !== 0xFF, 'R starts it again');
}
// ---- a key stops the fill
{
  const m = boot();
  run(m, {}, { key: true });
  ok(verdicts(m) === 'PASS PASS PASS PASS PASS' && R(m, at('T4HOW')) === 1, `a key stops the fill: ${verdicts(m)}, how ${R(m, at('T4HOW'))}, ${why(m, 4)}`);
}

// ---- planted faults: one wrong byte in video memory, just before the check reads it
const flip = (bank, offset) => (m) => { m.added.video.ram[bank * 8192 + offset] ^= 0x11; };
const planted = (name, hooks, test, reason, setup, until = test) => {
  note(name);
  const m = boot();
  setup?.(m);
  let r;
  try { r = run(m, hooks, { until }); } catch (e) { ok(false, `${name}: ${e.message}`); return; }
  const got = results(m);
  ok(got[test - 1] === 2 && why(m, test) === reason, `${name}: test ${test} is ${NAMES[got[test - 1]]} "${why(m, test)}", expected FAIL "${reason}" (all: ${verdicts(m)})`);
  return m;
};
const counted = planted('a bad byte in the first copy', { 0x11: flip(17, 999) }, 1, 'wrong in banks 12-23');
if (counted) ok(R16(counted, at('BADS') + 2) === 1, 'and it counts one byte');
planted('picture 1 touched by the copies', { 0x11: flip(30, 5) }, 1, 'picture 1 changed');
planted('a restore that spills', { 0x21: flip(1, 20 * 256 + 3) }, 2, 'screen wrong');
planted('a fill that leaks outside', { 0x31: flip(0, 100) }, 3, 'blank fill wrong');
planted('a fill that misses a dot', { 0x32: flip(6, 8 * 256 + 100) }, 3, 'snake fill wrong');
planted('a fill that writes another bank', { 0x32: flip(40, 77) }, 3, 'banks 12-47 changed');
planted('a half painted cell', { 0x41: (m) => { m.added.video.ram[(64 + 3) * 256 + 40] = 0x12; } }, 4, 'cells half painted');
planted('a line outside its window', { 0x51: flip(0, 10 * 256 + 100) }, 5, 'drew outside window');

// ---- planted hangs: the probe must give up and say so
{
  // the chip stays busy from the first fill on
  planted('a fill that never ends', {}, 3, 'TIMEOUT: fill runs on', (m) => {
    const v = m.added.video, rd = v.read.bind(v), wr = v.write.bind(v);
    let reg52 = 0, stuck = false;
    v.write = (r, value, t) => { if (r === 0x52) { if (value === 12) stuck = true; reg52 = value; } if (r === 0x41) stuck = false; return wr(r, value, t); };
    v.read = (r, t) => { const x = rd(r, t); return r === 0x52 && stuck ? x | 0x80 : x; };
  });
  const m = planted('a DMA that never ends', {}, 1, 'TIMEOUT: DMA not done', (x) => {
    const d = x.added.dma, rd = d.read.bind(d);
    d.read = (r, t) => (r === 0xF1 ? 1 : rd(r, t));
  }, 6);                                                             // to the report, for its picture
  if (m) shot(m, 'timeout');
  planted('no DMA', {}, 1, 'no DMA fitted', (x) => { const d = x.added.dma, rd = d.read.bind(d); d.read = (r, t) => (r === 0xF0 ? 0 : rd(r, t)); });
}

// ---- hardware missing: a message, not a blank screen
for (const [name, over, opts] of [['nobanks', {}, { banks: false }], ['novideo', { video: 'scld' }, {}]]) {
  const m = boot(over, opts);
  for (let i = 0; i < 40; i++) m.runFrame();
  ok(R(m, at('STAGE')) === 0xFF && m.memory.ram.slice(0x4000, 0x5800).some((b) => b), `${name}: a message is shown`);
  shot(m, name);
}

console.log(`${failed ? 'FAILED' : 'PASSED'} ${checks - failed}/${checks}`);
process.exit(failed ? 1 : 0);
