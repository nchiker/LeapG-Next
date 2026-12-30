// Builds the board probe for Paint (docs/PAINT.md section 8) as a ROM set of its own, build/card/ROMS/PROBE.
import { execFileSync } from 'node:child_process';
import { mkdirSync, copyFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
const root = fileURLToPath(new URL('..', import.meta.url));
mkdirSync(root + 'build/probe', { recursive: true });
execFileSync('sjasmplus', ['--nologo', '--msg=war', '--inc=src', '--sym=build/probe/probe.sym', 'src/probe-paint.asm'], { cwd: root, stdio: 'inherit' });
const set = root + 'build/card/ROMS/PROBE/';
mkdirSync(set, { recursive: true });
copyFileSync(root + 'build/probe/HOME.ROM', set + 'HOME.ROM');
writeFileSync(set + 'NAME.TXT', 'Paint probe\n');
writeFileSync(set + 'NEEDS.TXT', '512K SCLD2 DMA SPEED\n');
writeFileSync(set + 'SPEED.TXT', '8\n');
// Without at least one command bank the board does not switch the new hardware on (fpga/rtl/board/ts_romctl.v, gw_on).
writeFileSync(set + 'BANKS.BIN', new Uint8Array(8192).fill(0xFF));
console.log('built build/card/ROMS/PROBE');
