// Boots the set with build/lgp and some documents on a card in memory and saves build/files-*.png.
import { readFileSync, writeFileSync, readdirSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';
const { machineFor } = await import('../vendor/hw-core/core/config.js');
const { createMemoryDisk } = await import('../vendor/hw-core/core/storage-part.js');
const at = (p) => new URL('../' + p, import.meta.url);
const read = (p) => new Uint8Array(readFileSync(at(p)));
const files = Object.fromEntries(readdirSync(at('build/lgp')).filter((n) => n.endsWith('.LGP')).map((n) => [n, read('build/lgp/' + n)]));
const text = (s) => new Uint8Array(Buffer.from(s));
const docs = { 'WELCOME.WRI': files['WELCOME.WRI'] ?? read('build/lgp/WELCOME.WRI'), 'LETTER.TXT': text('x'.repeat(1830)), 'NOTE.TXT': text('hello'), 'NOTE.ASV': text(''),
  'BOAT.PNT': new Uint8Array(48213), 'REPORT.PS': new Uint8Array(1500000), 'TUNE.BIN': new Uint8Array(16384), 'PHOTOS.PNT': new Uint8Array(90000), 'A_LIST.TXT': text('a'.repeat(12000)) };
for (const [n, b] of Object.entries(docs)) files[n] = b;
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
press(['x']); press(['x']);
press(['3']); for (let i = 0; i < 40; i++) run(10);
shot('files-launcher');
const lgps = Object.keys(files).filter((n) => n.endsWith('.LGP')).sort();
for (let i = 0; i < lgps.indexOf('FILES.LGP'); i++) press(['j'], 3);
press(['\n'], 3); run(200);
press(['^', 'x']); 
shot('files-list');
const ctl = (c) => { m.keyboard.newKeys[2] |= 2; press([c]); m.keyboard.newKeys[2] &= ~2; run(60); };
ctl('s'); shot('files-by-size');
ctl('k'); shot('files-by-kind');
ctl('n'); press(['n'], 3); ctl('d'); run(60); shot('files-duplicate');
press(['\n'], 3); run(60); press(['\n'], 3); run(120);
m.keyboard.newKeys[1] |= 4; run(4); m.keyboard.newKeys[1] &= ~4; run(120); shot('files-delete');
press(['^', ' '], 3); run(60);
const poke = (a, v) => { m.bus.map.write[a >>> 13][a & 0x1FFF] = v; };
const click = (x, line) => { poke(0xE730, x & 255); poke(0xE731, x >> 8); poke(0xE732, line & 255); poke(0xE733, line >> 8); run(4); m.keyboard.newKeys[1] |= 0x80; run(8); };
click(70, 8); run(30); shot('files-menu');
console.log('done');
