// Builds the board check of bigger programs, build/probe12/PROBE12.LGP (src/probe12.asm; docs/RUNBOOK.md).
import { execFileSync } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
const root = fileURLToPath(new URL('..', import.meta.url));
mkdirSync(root + 'build/probe12', { recursive: true });
execFileSync('sjasmplus', ['--nologo', '--msg=war', '-Isrc', '-DOUT="build/probe12/PROBE12.LGP"', 'src/probe12.asm'], { cwd: root, stdio: 'inherit' });
console.log('built build/probe12/PROBE12.LGP');
