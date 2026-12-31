// Harbour (programs/showpiece.asm), a card program, on the card set: the picture drawn and clipped, sprites only when its window is in front and inside it.
import { readFileSync, writeFileSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';
const { machineFor } = await import('../vendor/hw-core/core/config.js');
const { createMemoryDisk } = await import('../vendor/hw-core/core/storage-part.js');
const at = (p) => new URL('../' + p, import.meta.url);
const read = (p) => new Uint8Array(readFileSync(at(p)));
const m = machineFor({ rom: 'stock-commands', speed: 8, contention: 'measured', memory: 'plus-512k', video: 'scld2', sound: 'ay-8912', extras: 'none' },
  { home: read('build/desk/HOME.ROM'), ex: read('vendor/hw-core/roms/ts2068-1.rom'), commands: read('build/desk/CARD.BIN') },
  { storageHost: createMemoryDisk({ 'HARBOUR.LGP': read('build/lgp/HARBOUR.LGP') }) });
for (const ram of [m.added.memory.ram, m.added.video.ram]) for (let i = 0, s = 1; i < ram.length; i++) ram[i] = (s = (s * 75 + 74) % 65537) & 255;
const R = m.memory.ram, V = m.added.video.ram, pic = read('build/desk/picture.bin'), balls = read('build/desk/balls.bin');
const run = (n) => { for (let i = 0; i < n; i++) m.runFrame(); };
R[0xE046] = 0;
for (let i = 0; i < 900 && R[0xE046] !== 0xA5; i++) m.runFrame();
let checks = 0, failed = 0;
const ok = (c, what) => { checks++; if (!c) { failed++; console.log('FAIL ' + what); } };
const ROWS = ['^zxcv', 'asdfg', 'qwert', '12345', '09876', 'poiuy', '\nlkjh', ' $mnb'];
const key = (ch, down) => { const r = ROWS.findIndex((s) => s.includes(ch)), b = ROWS[r].indexOf(ch); if (down) m.keyboard.matrix[r] &= ~(1 << b) & 0xFF; else m.keyboard.matrix[r] |= 1 << b; };
const press = (keys, n = 6) => { for (const k of keys) key(k, true); run(n); for (const k of keys) key(k, false); run(20); };
const win = () => { const a = 0xE130; return { x: R[a] | R[a + 1] << 8, y: R[a + 2], h: R[a + 3], w: R[a + 4] | R[a + 5] << 8 }; }; // window 3: the first loaded
const pixel = (x, line) => { const b = V[line * 256 + (x >> 1)]; return x & 1 ? b & 15 : b >> 4; };
// the picture as far as it shows: inside the contents, and not under the grow box
const wrong = () => { const w = win(); let n = 0, seen = 0; for (let j = 0; j < 96; j++) for (let i = 0; i < 192; i++) {
  const x = w.x + 8 + i, line = (w.y + 15) * 2 + j;
  if (x >= w.x + w.w - 2 || line >= (w.y + w.h - 1) * 2) continue;
  if (x >= w.x + w.w - 16 && line >= (w.y + w.h - 8) * 2) continue;
  seen++; if (pixel(x, line) !== (i & 1 ? pic[j * 96 + (i >> 1)] & 15 : pic[j * 96 + (i >> 1)] >> 4)) n++; } return [n, seen]; };
const sprites = () => { m.added.video.scld2; const out = []; for (let n = 0; n < 16; n++) { const s = m.added.video.sprite ? m.added.video.sprite(n) : null; if (s) out.push(s); } return out; };
function shot(name) {
  const f = m.video.frame(), px = new Uint8Array(f.rgba.buffer, f.rgba.byteOffset, f.width * f.height * 4), n = f.height === 240 ? 2 : 1, row = f.width * 4, h = f.height * n;
  const raw = Buffer.alloc(h * (f.width * 3 + 1));
  for (let y = 0; y < h; y++) for (let x = 0; x < f.width; x++) raw.set(px.subarray((y / n | 0) * row + x * 4, (y / n | 0) * row + x * 4 + 3), y * (f.width * 3 + 1) + 1 + x * 3);
  const chunk = (t, d) => { const body = Buffer.concat([Buffer.from(t), d]), a = Buffer.alloc(4), s = Buffer.alloc(4); a.writeUInt32BE(d.length); s.writeUInt32BE(crc32(body)); return Buffer.concat([a, body, s]); };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(f.width, 0); ihdr.writeUInt32BE(h, 4); ihdr.set([8, 2, 0, 0, 0], 8);
  writeFileSync(at('build/' + name + '.png'), Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}
press(['3']); run(120); press(['\n']); run(400);          // "Programs", and Harbour from it
let same = true; for (let i = 0; i < 1024; i++) same &&= V[48 * 8192 + i] === balls[i];
ok(same, 'the sprite shapes are not in video memory');
run(60);
let [n, seen] = wrong(); ok(n === 0 && seen > 15000, 'picture: ' + n + ' of ' + seen + ' pixels wrong');
shot('show-front');
const live = () => Buffer.from(m.video.frame().rgba.buffer).toString('base64');
const first = live(); run(7); ok(live() !== first, 'front: nothing moves');
press(['^', '5'], 20); press(['q'], 14); press(['o'], 6); run(60);
[n, seen] = wrong(); ok(n === 0 && seen > 5000, 'after move and resize: ' + n + ' of ' + seen + ' pixels wrong');
shot('show-small');
press(['3']); run(90);
const b = live(); run(7); const c = live();
ok(b.length === c.length && b === c, 'behind another window: something still moves');
shot('show-behind');
press(['x']); run(60); const d = live(); run(7); ok(live() !== d, 'front again: nothing moves');
press(['x']); run(30); const e = live(); run(7); ok(live() === e, 'closed: sprites left on the screen');
console.log((failed ? 'FAILED ' : 'PASSED ') + (checks - failed) + '/' + checks);
process.exit(failed ? 1 : 0);
