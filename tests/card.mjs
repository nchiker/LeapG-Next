// The card: LEAPG.CFG kept and read back, K_LOAD / K_SAVE whole files, and the desktop without a card.
import { readFileSync } from 'node:fs';
const { machineFor } = await import('../vendor/hw-core/core/config.js');
const { createMemoryDisk, createSlowDisk } = await import('../vendor/hw-core/core/storage-part.js');
const at = (p) => new URL('../' + p, import.meta.url);
const read = (p) => new Uint8Array(readFileSync(at(p)));
const sym = new Map(readFileSync(at('build/desk/desk.sym'), 'utf8').split('\n').map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((s) => [s[1], parseInt(s[2], 16) & 0xFFFF]));
let checks = 0, failed = 0;
const ok = (c, what) => { checks++; if (!c) { failed++; console.log('FAIL ' + what); } };
const ROWS = ['^zxcv', 'asdfg', 'qwert', '12345', '09876', 'poiuy', '\nlkjh', ' $mnb'];

function boot(host) {
  const m = machineFor({ rom: 'stock-commands', speed: 8, contention: 'measured', memory: 'plus-512k', video: 'scld2', sound: 'ay-8912', extras: 'none' },
    { home: read('build/desk/HOME.ROM'), ex: read('vendor/hw-core/roms/ts2068-1.rom'), commands: read('build/desk/BANKS.BIN') }, { storageHost: host });
  for (const ram of [m.added.memory.ram, m.added.video.ram]) for (let i = 0, s = 1; i < ram.length; i++) ram[i] = (s = (s * 75 + 74) % 65537) & 255;
  const R = m.memory.ram;
  R[0xE046] = 0;
  const run = (n) => { for (let i = 0; i < n; i++) m.runFrame(); };
  for (let i = 0; i < 900 && R[0xE046] !== 0xA5; i++) m.runFrame();
  ok(R[0xE046] === 0xA5, 'boot');
  const key = (ch, down) => { const r = ROWS.findIndex((s) => s.includes(ch)), b = ROWS[r].indexOf(ch); if (down) m.keyboard.matrix[r] &= ~(1 << b) & 0xFF; else m.keyboard.matrix[r] |= 1 << b; };
  const press = (keys, n = 6) => { for (const k of keys) key(k, true); run(n); for (const k of keys) key(k, false); run(20); };
  const layout = () => JSON.stringify([R[0xF000], [...R.slice(0xE1E0, 0xE1E0 + R[0xF000])], [0, 1].map((w) => [...R.slice(0xE100 + 16 * w, 0xE106 + 16 * w)]), R[0xF077]]);
  // call a kernel routine from the idle loop: registers in, run until it returns
  const call = (name, regs) => {
    const s = m.cpu.state, IDLE = sym.get('IDLE');
    for (let i = 0; i < 2e6 && !(s.halted || s.pc === IDLE); i++) m.stepInstruction();
    const sp = (s.sp - 2) & 0xFFFF;
    R[sp] = IDLE & 255; R[sp + 1] = IDLE >> 8;
    Object.assign(s, regs, { sp, pc: sym.get(name), halted: 0, prefix: 0 });
    let n = 0;
    for (; !(s.pc === IDLE && s.sp === ((sp + 2) & 0xFFFF)); n++) { if (n > 3e7) { ok(false, name + ' did not return'); break; } m.stepInstruction(); }
    return s;
  };
  return { m, R, run, press, layout, call };
}

const disk = createMemoryDisk();
let d = boot(disk);
const first = d.layout();
ok(!disk.get('LEAPG.CFG'), 'a file was written at start');
d.press(['2']); d.press(['^', '8'], 30); d.press(['p'], 12); d.press(['a'], 8); d.press(['^', 'c']);
ok(d.R[0xF077] === 1, 'colour did not change');
d.run(30);
ok(!disk.get('LEAPG.CFG'), 'saved at once, not after a pause');
d.run(300);
const cfg = disk.get('LEAPG.CFG');
ok(cfg && cfg.length === 48 && String.fromCharCode(cfg[0], cfg[1]) === 'LG', 'LEAPG.CFG after the changes: ' + cfg);
const left = d.layout();
ok(left !== first, 'nothing changed');
let e = boot(disk);
ok(e.layout() === left, 'not as it was left: ' + e.layout() + ' / ' + left);

// one window closed is remembered; both closed too
e.press(['x']); e.run(300);
let f = boot(disk);
ok(f.layout() === e.layout() && f.R[0xF000] === 1, 'closed window not remembered');
const shut = f.R[0xE1E0] === 0 ? '2' : '1';                  // the one that is closed
const g1 = boot(createMemoryDisk({ 'LEAPG.CFG': Uint8Array.from(disk.get('LEAPG.CFG')) }));
g1.press([shut]);
ok(g1.R[0xF000] === 2 && g1.R[0xE1E0] === +shut - 1, 'a window closed before the restart does not come back');
f.press(['x']); f.run(300);
ok(boot(disk).R[0xF000] === 0, 'both closed not remembered');

// anything wrong: the whole file is ignored
const good = Uint8Array.from(cfg);
for (const [at_, v, what] of [[0, 0, 'magic'], [2, 1, 'version'], [3, 4, 'colour'], [4, 4, 'open count'], [5, 15, 'entry count'], [6, 7, 'built-in number'], [6, good[20], 'window twice'], [7, 65, 'byte after a built-in number'], [14, 1, 'odd x'], [16, 4, 'y'], [17, 200, 'height'], [19, 2, 'too wide'], [19, 0, 'too narrow']]) {
  const bad = Uint8Array.from(good); bad[at_] = v;
  const h = boot(createMemoryDisk({ 'LEAPG.CFG': bad }));
  ok(h.layout() === first, 'a file with a bad ' + what + ' was used: ' + h.layout());
}
ok(boot(createMemoryDisk({ 'LEAPG.CFG': good.slice(0, 10) })).layout() === first, 'a short file was used');
ok(boot(createMemoryDisk({ 'LEAPG.CFG': new Uint8Array(400) })).layout() === first, 'a long file was used');

// no card: the desktop works as before
const none = createMemoryDisk(); none.setMedia(false);
const n = boot(none);
ok(n.layout() === first, 'no card: not the usual start');
n.press(['2']); n.run(400); n.press(['1']);
ok(n.R[0xE1E0] === 0 && n.R[0xF076] === 0, 'no card: the desktop stopped answering');

// whole files of many pieces, on a slow card too
for (const [name, host] of [['quick', createMemoryDisk()], ['slow', createSlowDisk(createMemoryDisk(), 3)]]) {
  const g = boot(host);
  const base = 0x2000;                                       // slot 6, the data bank mapped at idle
  const bank = () => g.m.memory;
  const poke = (a, v) => { g.m.bus.map.write[a >>> 13][a & 0x1FFF] = v; }, peek = (a) => g.m.bus.peek(a);
  for (const len of [0, 1, 255, 256, 257, 1000, 3000]) {
    for (let i = 0; i < len; i++) poke(0xC000 + i, (i * 7 + len) & 255);
    poke(0xF200, 84); poke(0xF201, 0);                       // the name "T"
    let s = g.call('K_SAVE', { h: 0xF2, l: 0, d: 0xC0, e: 0, b: len >> 8, c: len & 255 });
    ok(!(s.f & 1), name + ' save ' + len + ' failed');
    for (let i = 0; i < len + 4; i++) poke(0xD000 + i, 0xEE);
    s = g.call('K_LOAD', { h: 0xF2, l: 0, d: 0xD0, e: 0, b: len >> 8, c: len & 255 });
    const got = (s.b << 8) | s.c;
    let same = got === len;
    for (let i = 0; i < len && same; i++) same = peek(0xD000 + i) === ((i * 7 + len) & 255);
    ok(!(s.f & 1) && same && peek(0xD000 + len) === 0xEE, name + ' load ' + len + ': got ' + got);
    if (len > 1) {
      s = g.call('K_LOAD', { h: 0xF2, l: 0, d: 0xD0, e: 0, b: (len - 1) >> 8, c: (len - 1) & 255 });
      ok((s.f & 1) && g.R[0xF076] === 0, name + ' load ' + len + ' into too small a buffer was not refused');
    }
  }
  poke(0xF200, 90);
  ok(g.call('K_LOAD', { h: 0xF2, l: 0, d: 0xD0, e: 0, b: 1, c: 0 }).f & 1, name + ': an absent file loaded');
}

// K_PRLINE, K_PRPAGE, K_PREND with no K_PRSTART, or after another file was opened: carry, nothing written
{
  const host = createMemoryDisk(), g = boot(host);
  const poke = (a, v) => { g.m.bus.map.write[a >>> 13][a & 0x1FFF] = v; };
  for (let i = 0; i < 4; i++) poke(0xC000 + i, 0);
  for (const name of ['x_prline', 'x_prpage', 'x_prend']) {
    const r = g.call(name, { h: 0xC0, l: 0, a: 7 });
    ok((r.f & 1) && r.a === 0, name + ' with nothing begun did not fail');
  }
  ok(g.R[0xF076] === 0, 'a file was left open');
}

// a program's own file
const pd = createMemoryDisk();
let p = boot(pd);
p.press(['b']); p.press(['b']); p.press(['b']); p.press(['^', 's'], 6);
ok(pd.get('COUNT1.DAT')?.[0] === 3, 'the program did not save its count: ' + pd.get('COUNT1.DAT'));
p = boot(pd);
p.press(['^', 'l']); p.press(['b']); p.press(['^', 's']);
ok(pd.get('COUNT1.DAT')?.[0] === 4, 'the program did not load its count: ' + pd.get('COUNT1.DAT'));

console.log((failed ? 'FAILED ' : 'PASSED ') + (checks - failed) + '/' + checks);
process.exit(failed ? 1 : 0);