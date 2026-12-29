// Boots build/HOME.ROM on the lab's full machine, reports the drawing time and writes PNG screenshots.
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';
const { machineFor } = await import('../vendor/hw-core/core/config.js');
const at = (p) => new URL('../' + p, import.meta.url);
const read = (p) => new Uint8Array(readFileSync(at(p)));
const speed = Number(process.argv[2] ?? 8);
// Only what is sent to the card. As on the board (gw_on), a set without BANKS.BIN gets no new hardware.
const SET = 'build/card/ROMS/LEAPG/', banks = existsSync(at(SET + 'BANKS.BIN')) && !process.env.NOBANKS;
const slots = { rom: banks ? 'stock-commands' : 'stock', speed, contention: 'measured', memory: banks ? 'plus-512k' : 'stock-48k', video: banks ? 'scld2' : 'scld', sound: 'ay-8912', extras: 'none' };
const m = machineFor(slots, { home: read(SET + 'HOME.ROM'), ex: read('vendor/hw-core/roms/ts2068-1.rom'), ...(banks ? { commands: read(SET + 'BANKS.BIN') } : {}) });
if (!banks) {
  for (let i = 0; i < 30; i++) m.runFrame();
  shot('nohardware');
  console.log('no banks: wrote build/nohardware.png');
  process.exit(0);
}
let frames = 0;
while (m.memory.ram[0xC000] !== 0xA5) { m.runFrame(); if (++frames > 600) throw new Error('scene not finished, pc=' + m.cpu.state.pc.toString(16)); }
console.log(`drawn in ${frames} frames at ${speed}x`);
for (let i = 0; i < 5; i++) m.runFrame();
function shot(name) {
  const f = m.video.frame(), px = new Uint8Array(f.rgba.buffer, f.rgba.byteOffset, f.width * f.height * 4);
  const n = f.height === 240 ? 2 : 1, tall = new Uint8Array(px.length * n), row = f.width * 4;   // square-ish, as on a monitor
  for (let y = 0; y < f.height * n; y++) tall.set(px.subarray((y / n | 0) * row, ((y / n | 0) + 1) * row), y * row);
  writeFileSync(at(`build/${name}.png`), png(f.width, f.height * n, tall));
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
shot('desktop');
// hold right and down (CAPS SHIFT + 8, + 6): the pointer must move
const x0 = m.memory.ram[0xC002] | (m.memory.ram[0xC003] << 8);
for (const [r, b] of [[0, 0], [4, 2], [4, 4]]) m.keyboard.matrix[r] &= ~(1 << b) & 0xFF;
for (let i = 0; i < 12; i++) m.runFrame();
const x1 = m.memory.ram[0xC002] | (m.memory.ram[0xC003] << 8);
console.log(`pointer x ${x0} -> ${x1}`);
shot('moved');
// the three colour levels, by the keys 1-3
for (const [r, b] of [[0, 0], [4, 2], [4, 4]]) m.keyboard.matrix[r] |= 1 << b;
for (let k = 0; k < 3; k++) {
  m.keyboard.matrix[3] &= ~(1 << k) & 0xFF;
  for (let i = 0; i < 4; i++) m.runFrame();
  m.keyboard.matrix[3] |= 1 << k;
  m.runFrame();
  shot('level' + (k + 1));
}
// key B steps the border: 7 (white) -> 0 (black) -> 1 (blue)
for (const name of ['border-black', 'border-blue']) {
  m.keyboard.matrix[7] &= ~16 & 0xFF; for (let i = 0; i < 3; i++) m.runFrame();
  m.keyboard.matrix[7] |= 16; for (let i = 0; i < 3; i++) m.runFrame();
  shot(name);
}
