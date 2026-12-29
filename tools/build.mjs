import { execFileSync } from 'node:child_process';
import { mkdirSync, copyFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
const root = fileURLToPath(new URL('..', import.meta.url));
execFileSync('sjasmplus', ['--nologo', '--msg=war', '--inc=src', '--sym=build/spike.sym', 'src/spike.asm'], { cwd: root, stdio: 'inherit' });
// The board's card folder. NEEDS.TXT is what makes the menu fit the added parts.
const set = root + 'build/card/ROMS/LEAPG/';
mkdirSync(set, { recursive: true });
copyFileSync(root + 'build/HOME.ROM', set + 'HOME.ROM');
writeFileSync(set + 'NAME.TXT', 'LeapG desktop\n');
writeFileSync(set + 'NEEDS.TXT', '512K SCLD2 DMA SPEED\n');
writeFileSync(set + 'SPEED.TXT', '8\n');
// Without at least one command bank the board does not switch the new hardware on (fpga/rtl/board/ts_romctl.v, gw_on).
writeFileSync(set + 'BANKS.BIN', new Uint8Array(8192).fill(0xFF));
