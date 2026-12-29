// Saves LeapG's shell screen (512x192, one bit a pixel, 1 = ink) as build/shell.bin, from its prebuilt desk5 cartridge.
// Reads ~/Projects/LeapG only.  The pointer is moved to the bottom right corner first; the Mac arrow is a sprite here.
import { writeFileSync, mkdirSync } from 'node:fs';
const L = '/home/charlie.day/Projects/LeapG/tests/';
const { bootShell, readDisp } = await import(L + 'shell-lib.mjs');
const env = bootShell({ video: true });
const { m, S } = env;
env.frames_(10);
for (let i = 0; i < 12; i++) { m.mouse.x = (m.mouse.x + 50) & 255; m.mouse.y = (m.mouse.y - 25) & 255; env.frames_(2); }   // pointer out of the way
const disp = readDisp(m);
mkdirSync(new URL('../build', import.meta.url), { recursive: true });
writeFileSync(new URL('../build/shell.bin', import.meta.url), disp);
console.log('bytes', disp.length, 'pointer', m.ram[S.K_PX] | (m.ram[S.K_PX + 1] << 8), m.ram[S.K_PY]);
