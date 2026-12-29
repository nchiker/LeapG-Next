// The desktop booted on the lab core from its card folder; PNGs after some keys.
import { readFileSync, writeFileSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';
const { machineFor } = await import('../vendor/hw-core/core/config.js');
const at = (p) => new URL('../' + p, import.meta.url);
const read = (p) => new Uint8Array(readFileSync(at(p)));
const card = 'build/card/ROMS/LEAPG/';
const m = machineFor({ rom: 'stock-commands', speed: 8, contention: 'measured', memory: 'plus-512k', video: 'scld2', sound: 'ay-8912', extras: 'none' },
  { home: read(card + 'HOME.ROM'), ex: read('vendor/hw-core/roms/ts2068-1.rom'), commands: read(card + 'BANKS.BIN') });
for (const ram of [m.added.memory.ram, m.added.video.ram]) for (let i = 0, s = 1; i < ram.length; i++) ram[i] = (s = (s * 75 + 74) % 65537) & 255;
m.memory.ram[0xE046] = 0;
const run = (n) => { for (let i = 0; i < n; i++) m.runFrame(); };
let frames = 0;
while (m.memory.ram[0xE046] !== 0xA5 && frames < 600) { m.runFrame(); frames++; }
console.log('start to screen: ' + frames + ' frames');
function shot(name) {
  const f = m.video.frame(), px = new Uint8Array(f.rgba.buffer, f.rgba.byteOffset, f.width * f.height * 4);
  const n = f.height === 240 ? 2 : 1, tall = new Uint8Array(px.length * n), row = f.width * 4;
  for (let y = 0; y < f.height * n; y++) tall.set(px.subarray((y / n | 0) * row, ((y / n | 0) + 1) * row), y * row);
  writeFileSync(at('build/' + name + '.png'), png(f.width, f.height * n, tall));
}
function png(w, h, rgba) {
  const raw = Buffer.alloc(h * (w * 3 + 1));
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) raw.set(rgba.subarray((y * w + x) * 4, (y * w + x) * 4 + 3), y * (w * 3 + 1) + 1 + x * 3);
  const chunk = (type, data) => {
    const body = Buffer.concat([Buffer.from(type), data]), head = Buffer.alloc(4), sum = Buffer.alloc(4);
    head.writeUInt32BE(data.length); sum.writeUInt32BE(crc32(body));
    return Buffer.concat([head, body, sum]);
  };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr.set([8, 2, 0, 0, 0], 8);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}

run(70); shot('desk-start');
const down = (r, b) => { m.keyboard.matrix[r] &= ~(1 << b) & 0xFF; }, up = (r, b) => { m.keyboard.matrix[r] |= 1 << b; };
const hold = (keys, n) => { for (const k of keys) down(...k); run(n); for (const k of keys) up(...k); run(4); };
hold([[0, 0], [4, 2]], 30); shot('desk-moved');          // CAPS SHIFT + 8: right
hold([[3, 1]], 3); hold([[2, 0]], 1); hold([[5, 0]], 10); run(130); shot('desk-raised');
hold([[5, 1]], 60); hold([[2, 0]], 60); shot('desk-small');
hold([[3, 0]], 3); shot('desk-small-behind');
