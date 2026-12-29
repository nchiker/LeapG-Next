// Builds the desktop: assets, loader (build/HOME.ROM), banks (build/BANKS.BIN, build/main.sym) and the card folder.
// Note: build/HOME.ROM and build/card/ROMS/LEAPG/ are the ones tools/build.mjs (trial screen) writes too.
import { execFileSync } from 'node:child_process';
import { mkdirSync, copyFileSync, writeFileSync, rmSync, statSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
const root = fileURLToPath(new URL('..', import.meta.url));
const run = (cmd, args) => execFileSync(cmd, args, { cwd: root, stdio: 'inherit' });
mkdirSync(root + 'build', { recursive: true });
// Remove old outputs, so that a source that saves nothing cannot pass with a stale file.
for (const f of ['HOME.ROM', 'BANKS.BIN', 'main.sym']) rmSync(root + 'build/' + f, { force: true });
run('node', ['tools/assets.mjs']);
const asm = ['--nologo', '--msg=war', '--inc=src', '--inc=.'];
run('sjasmplus', [...asm, 'src/loader.asm']);
run('sjasmplus', [...asm, '--sym=build/main.sym', 'src/main.asm']);
for (const [f, size] of [['HOME.ROM', 16384], ['BANKS.BIN', 32768]]) {
  const got = statSync(root + 'build/' + f).size;
  if (got !== size) throw new Error(`build/${f} is ${got} bytes, expected ${size}`);
}
// The board's card folder. NEEDS.TXT is what makes the menu fit the added parts.
const card = root + 'build/card/ROMS/LEAPGT/';
mkdirSync(card, { recursive: true });
copyFileSync(root + 'build/HOME.ROM', card + 'HOME.ROM');
copyFileSync(root + 'build/BANKS.BIN', card + 'BANKS.BIN');
writeFileSync(card + 'NAME.TXT', 'Leap drawing test\n');
writeFileSync(card + 'NEEDS.TXT', '512K SCLD2 DMA SPEED\n');
writeFileSync(card + 'SPEED.TXT', '8\n');
console.log('built ' + card);
