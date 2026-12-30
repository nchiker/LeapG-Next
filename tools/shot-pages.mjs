// Write's page view in the lab: boots the set, opens WELCOME.WRI with a header and page numbers, saves build/pages-*.png.
//   node tools/build-desk.mjs && node tools/shot-pages.mjs
import { writeFileSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';
import { boot, diskOf, read, MX0 } from '../tests/harness.mjs';
const disk = diskOf({ WRITE: read('build/lgp/WRITE.LGP') });
disk.put('WELCOME.WRI', read('build/lgp/WELCOME.WRI'));
const d = boot(disk, { seed: 1 });
d.load(['WRITE'], { keepList: true });
d.m.added.mouse.plug(); d.run(3); d.settle();
d.pick = (title, row) => {
  d.warp(d.peek16(0x6D03 + 2 * title) + 6, 7); d.buttonDown(); d.buttonUp();
  d.warp(d.peek16(MX0) + 20, 2 * (10 + 8 * row) + 7); d.turn(); d.buttonDown(); d.buttonUp();
};
function shot(name) {
  d.run(2);
  const f = d.m.video.frame(), px = new Uint8Array(f.rgba.buffer, f.rgba.byteOffset, f.width * f.height * 4), n = f.height === 240 ? 2 : 1, row = f.width * 4, h = f.height * n;
  const raw = Buffer.alloc(h * (f.width * 3 + 1));
  for (let y = 0; y < h; y++) for (let x = 0; x < f.width; x++) raw.set(px.subarray((y / n | 0) * row + x * 4, (y / n | 0) * row + x * 4 + 3), y * (f.width * 3 + 1) + 1 + x * 3);
  const chunk = (t, b) => { const body = Buffer.concat([Buffer.from(t), b]), a = Buffer.alloc(4), s = Buffer.alloc(4); a.writeUInt32BE(b.length); s.writeUInt32BE(crc32(body)); return Buffer.concat([a, body, s]); };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(f.width, 0); ihdr.writeUInt32BE(h, 4); ihdr.set([8, 2, 0, 0, 0], 8);
  writeFileSync(new URL(`../build/${name}.png`, import.meta.url), Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}
const ctrl = (c) => { d.nk[2] |= 2; d.press([c]); d.nk[2] &= ~2; d.settle(); };
const chr = (c) => { if (c === '#') d.press(['$', '3'], 1); else d.press([c], 1); };
ctrl('o'); for (const c of 'welcome.wri') { if (c === '.') d.press(['$', 'm'], 1); else chr(c); } d.press(['\n']); d.settle(); d.settle();
d.pick(2, 11); d.settle(); for (const c of 'leapnext write') chr(c); d.press(['\n']); d.settle();
d.pick(2, 13); d.settle();
ctrl('f'); shot('pages-view');
// two pages: a break after the fourth paragraph, scrolled so that both show
const down = () => { d.nk[0] |= 1 << 3; d.turn(); d.nk[0] &= ~(1 << 3); d.settle(); };
for (let i = 0; i < 4; i++) down();
ctrl('d'); shot('pages-break');
