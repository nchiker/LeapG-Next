// Boots the set with build/lgp on a card in memory, opens "Open a program", loads two and saves build/load-*.png.
import { readFileSync, writeFileSync, readdirSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';
const { machineFor } = await import('../vendor/hw-core/core/config.js');
const { createMemoryDisk } = await import('../vendor/hw-core/core/storage-part.js');
const at = (p) => new URL('../' + p, import.meta.url);
const read = (p) => new Uint8Array(readFileSync(at(p)));
const disk = createMemoryDisk(Object.fromEntries(readdirSync(at('build/lgp')).map((n) => [n, read('build/lgp/' + n)])));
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
press(['^', 'o']); console.log(state()); shot('load-1');
const P = m.added.memory.ram, B = 16 * 8192;       // the third built-in's data bank
console.log('count', P[B], Buffer.from(P.slice(B + 0x100, B + 0x120)).toString('latin1').replace(/\0/g, '.'), '|', Buffer.from(P.slice(B + 0x800, B + 0x830)).toString('latin1').replace(/[\0-\x1f]/g, '.'));
press(['\n']); console.log(state()); press(['b']); shot('load-2');
press(['3']); press(['j']); press(['\n']); console.log(state()); press(['^', '6'], 40); press(['^','5'],40); shot('load-3');
press(['x']); console.log(state()); shot('load-4');
