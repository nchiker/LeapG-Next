// Run my program: node tools/run-program.mjs prog.asm [keys]
// Builds it against src/api.inc, boots the desktop in the lab with it in the front window (the counter in the other),
// types the keys, waits two seconds and saves build/program.png. It must end as programs/counter.asm does (SAVEBIN OUT).
import { execFileSync } from 'node:child_process';
import { resolve } from 'node:path';
import { existsSync, readFileSync, statSync } from 'node:fs';
const [prog, keys = ''] = process.argv.slice(2);
if (!prog || !existsSync(prog)) { console.error('usage: node tools/run-program.mjs prog.asm [keys]'); process.exit(2); }
const root = new URL('..', import.meta.url);
try { execFileSync('node', ['tools/build-desk.mjs'], { cwd: root, stdio: 'inherit', env: { ...process.env, PROG: resolve(prog) } }); }
catch { process.exit(1); }
const image = readFileSync(new URL('build/desk/prog0.bin', root));
if (image.length !== 16384) { console.error('the program image must be 16384 bytes (SAVEBIN OUT,$8000,$4000), not ' + image.length); process.exit(1); }
if (image.toString('latin1', 12, 14) !== 'LG') console.error('warning: no "LG" header at $800C (see src/api.inc): the window gets no title and the smallest size');
process.env.KEYS_TO_TYPE = keys;
await import('./shot-program.mjs');
