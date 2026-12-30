// The way out of a stuck program (DESIGN 7b.1): boot as tests/desk.mjs does, hang a program, hold BREAK.
import { readFileSync } from 'node:fs';
const { machineFor } = await import('../vendor/hw-core/core/config.js');
const at = (p) => new URL('../' + p, import.meta.url);
const read = (p) => new Uint8Array(readFileSync(at(p)));
const sym = new Map(readFileSync(at('build/desk/desk.sym'), 'utf8').split('\n').map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((s) => [s[1], parseInt(s[2], 16) & 0xFFFF]));
const m = machineFor({ rom: 'stock-commands', speed: 8, contention: 'measured', memory: 'plus-512k', video: 'scld2', sound: 'ay-8912', extras: 'none' },
  { home: read('build/desk/HOME.ROM'), ex: read('vendor/hw-core/roms/ts2068-1.rom'), commands: read('build/desk/BANKS.BIN') });
for (const ram of [m.added.memory.ram, m.added.video.ram]) for (let i = 0, s = 1; i < ram.length; i++) ram[i] = (s = (s * 75 + 74) % 65537) & 255;
const R = m.memory.ram, ZCNT = 0xF000, ZLIST = 0xE1E0, WINS = 0xE100;
const run = (n) => { for (let i = 0; i < n; i++) m.runFrame(); };
R[0xE046] = 0;
for (let i = 0; i < 600 && R[0xE046] !== 0xA5; i++) m.runFrame();
let checks = 0, failed = 0;
const ok = (c, what) => { checks++; if (!c) { failed++; console.log('FAIL ' + what); } };
const ROWS = ['^zxcv', 'asdfg', 'qwert', '12345', '09876', 'poiuy', '\nlkjh', ' $mnb'];
const key = (ch, down) => { const r = ROWS.findIndex((s) => s.includes(ch)), b = ROWS[r].indexOf(ch); if (down) m.keyboard.matrix[r] &= ~(1 << b) & 0xFF; else m.keyboard.matrix[r] |= 1 << b; };
const press = (keys, n = 6) => { for (const k of keys) key(k, true); run(n); for (const k of keys) key(k, false); run(20); };
const open = (w) => R[WINS + 16 * w + 9];
const keysOf = (w) => { const at = (14 + w) * 8192; return m.added.memory.ram[at] | (m.added.memory.ram[at + 1] << 8); };
const state = () => m.cpu.state;
const inIdle = () => { let n = 0; for (let i = 0; i < 20; i++) { m.runFrame(); const s = state(); if (s.pc >= sym.get('IDLE') && s.pc <= sym.get('IDLE') + 16) n++; } return n > 10; };

// BREAK when nothing is stuck: nothing happens
press(['^', ' '], 120);
ok(open(0) === 1 && open(1) === 1 && R[ZCNT] === 2, 'BREAK with nothing stuck closed a window');

for (const [ch, what] of [['h', 'key'], ['j', 'draw']]) {
  press(['1']); press(['2']);                                  // both open, program 2 in front
  press(['b']); press(['b']);
  ok(keysOf(1) >= 2, what + ': keys counted before the hang');
  // a title the program has given itself (as K_TITLE does) goes back to the header's
  const rec = WINS + 16, ttl = R[rec + 6] | (R[rec + 7] << 8), name = () => String.fromCharCode(...R.subarray(ttl, ttl + R[rec + 8]));
  const title = name(), place = () => [0, 1, 2, 3, 4, 5].map((i) => R[rec + i]).join();
  R[ttl] = 63; R[rec + 8] = 1;
  const was = place();
  press(['^', ch]);
  run(120);
  ok(!inIdle(), what + ': the program did not hang (the test is not testing)');
  press(['^', ' '], 30);                                       // half a second: not enough
  ok(!inIdle() && open(1) === 1, what + ': escaped after half a second');
  press(['^', ' '], 90);
  ok(inIdle(), what + ': still stuck after BREAK');
  ok(open(1) === 0 && R[ZCNT] === 1 && R[ZLIST] === 0, what + ': the stuck window was not closed');
  ok(keysOf(1) === 0, what + ': the program was not started afresh');
  ok(title.length > 0 && name() === title, what + `: the title is ${JSON.stringify(name())}, not ${JSON.stringify(title)}`);
  ok(place() === was, what + ': the window moved or changed size');
  ok(m.added.commands.read(0x32) === 0xFF, what + ': a command bank is left over slot 1');
  const before = keysOf(0);
  press(['b']);
  ok(keysOf(0) === before + 1, what + ': the other program does not get keys');
  press(['2']); press(['b']);
  ok(open(1) === 1 && R[ZLIST] === 1 && keysOf(1) === 1, what + ': the program does not come back');
  ok(state().sp > 0xFEE0, what + ': the stack was not reset');
}
console.log((failed ? 'FAILED ' : 'PASSED ') + (checks - failed) + '/' + checks);
process.exit(failed ? 1 : 0);
