// Boots the set with build/lgp on a card in memory and saves build/launcher-*.png: the grid, a program chosen, "Opening",
// a big window, and many programs (with and without an icon) scrolled.
import { readFileSync, writeFileSync, readdirSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';
const { machineFor } = await import('../vendor/hw-core/core/config.js');
const { createMemoryDisk } = await import('../vendor/hw-core/core/storage-part.js');
const at = (p) => new URL('../' + p, import.meta.url);
const read = (p) => new Uint8Array(readFileSync(at(p)));
const files = Object.fromEntries(readdirSync(at('build/lgp')).filter((n) => n.endsWith('.LGP')).map((n) => [n, read('build/lgp/' + n)]));
const MANY = process.env.MANY === '1';
if (MANY) {
  const bare = (b) => { const at57 = 57, len = b[59] | (b[60] << 8); const out = Uint8Array.from([...b.subarray(0, at57), ...b.subarray(at57 + len)]); out[14] &= 0x7F; return out; };
  for (let i = 0; i < 30; i++) files['X' + String(i).padStart(2, '0') + '.LGP'] = i % 3 ? files['COUNTER.LGP'] : bare(files['COUNTER.LGP']);
}
const disk = createMemoryDisk(files);
const m = machineFor({ rom: 'stock-commands', speed: 8, contention: 'measured', memory: 'plus-512k', video: 'scld2', sound: 'ay-8912', extras: 'none' },
  { home: read('build/desk/HOME.ROM'), ex: read('vendor/hw-core/roms/ts2068-1.rom'), commands: read('build/desk/CARD.BIN') }, { storageHost: disk });
const R = m.memory.ram;
R[0xE046] = 0;
const run = (n) => { for (let i = 0; i < n; i++) m.runFrame(); };
for (let i = 0; i < 900 && R[0xE046] !== 0xA5; i++) m.runFrame();
const ROWS = ['^zxcv', 'asdfg', 'qwert', '12345', '09876', 'poiuy', '\nlkjh', ' $mnb'];
const key = (ch, down) => { const r = ROWS.findIndex((s) => s.includes(ch)), b = ROWS[r].indexOf(ch); if (down) m.keyboard.matrix[r] &= ~(1 << b) & 0xFF; else m.keyboard.matrix[r] |= 1 << b; };
const press = (keys, n = 6) => { for (const k of keys) key(k, true); run(n); for (const k of keys) key(k, false); run(40); };
function shot(name) {
  const f = m.video.frame(), px = new Uint8Array(f.rgba.buffer, f.rgba.byteOffset, f.width * f.height * 4), n = f.height === 240 ? 2 : 1, row = f.width * 4, h = f.height * n;
  const raw = Buffer.alloc(h * (f.width * 3 + 1));
  for (let y = 0; y < h; y++) for (let x = 0; x < f.width; x++) raw.set(px.subarray((y / n | 0) * row + x * 4, (y / n | 0) * row + x * 4 + 3), y * (f.width * 3 + 1) + 1 + x * 3);
  const chunk = (t, d) => { const body = Buffer.concat([Buffer.from(t), d]), a = Buffer.alloc(4), s = Buffer.alloc(4); a.writeUInt32BE(d.length); s.writeUInt32BE(crc32(body)); return Buffer.concat([a, body, s]); };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(f.width, 0); ihdr.writeUInt32BE(h, 4); ihdr.set([8, 2, 0, 0, 0], 8);
  writeFileSync(at('build/' + name + '.png'), Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}
const state = () => 'open ' + [...R.slice(0xE1E0, 0xE1E0 + R[0xF000])] + ' pc=' + m.cpu.state.pc.toString(16);
press(['x']); press(['x']);
press(['^', 'o'], 2);
shot('launcher-first');          // the window before the card has been read through
run(120);
if (!MANY) {
  shot('launcher-grid');
  press(['j'], 3); press(['j'], 3); press(['j'], 3); run(60); shot('launcher-chosen');
  // the lab's card answers at once: stop on the way into the loader's taking of banks, where the line is up
  const sym = new Map(readFileSync(at('build/desk/desk.sym'), 'utf8').split('\n').map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((s) => [s[1], parseInt(s[2], 16) & 0xFFFF]));
  key('\n', true);
  for (let i = 0; i < 3e6 && m.cpu.state.pc !== sym.get('take'); i++) m.stepInstruction();
  // the CPU parked on a jump to itself while the picture is made, then sent back
  const s = m.cpu.state, pc = s.pc;
  m.bus.map.write[7][0x07F0] = 0x18; m.bus.map.write[7][0x07F1] = 0xFE;
  s.pc = 0xE7F0; run(2); shot('launcher-opening'); s.pc = pc;
  key('\n', false); run(120); shot('launcher-opened');
  press(['3']); for (let i = 0; i < 12; i++) press(['p'], 2); for (let i = 0; i < 20; i++) press(['a'], 2); run(120); shot('launcher-big');
  for (let i = 0; i < 40; i++) press(['o'], 2); for (let i = 0; i < 40; i++) press(['q'], 2); run(120); shot('launcher-small');
} else {
  for (let i = 0; i < 24; i++) press(['j'], 6);
  run(400); shot('launcher-many');
}
console.log('done');
