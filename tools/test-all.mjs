// Builds and runs every suite; stops at nothing, and ends with the list of those that failed.
import { spawnSync } from 'node:child_process';
const run = (args) => spawnSync('node', args, { cwd: new URL('..', import.meta.url), encoding: 'utf8', maxBuffer: 1 << 26 });
const failed = [];
const suite = (name, args) => { const r = run(args), ok = r.status === 0; console.log((ok ? 'ok   ' : 'FAIL ') + name + ': ' + ((r.stdout || r.stderr).trim().split('\n').pop() ?? '')); if (!ok) failed.push(name); };
suite('build drawing test', ['tools/build-desktop.mjs']);
suite('draw', ['tests/draw.mjs']);
suite('build desktop', ['tools/build-desk.mjs']);
const { readdirSync } = await import('node:fs');
for (const f of readdirSync(new URL('../tests', import.meta.url)).filter((n) => n.endsWith('.mjs') && !['draw.mjs', 'draw-model.mjs', 'harness.mjs'].includes(n)).sort())
  suite(f.slice(0, -4), ['tests/' + f]);
console.log(failed.length ? 'FAILED: ' + failed.join(', ') : 'ALL PASSED');
process.exit(failed.length ? 1 : 0);
