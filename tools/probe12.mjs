// Builds the board check of bigger programs, build/lgp/PROBE12.LGP (src/probe12.asm; docs/RUNBOOK.md).
import { execFileSync } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
const root = fileURLToPath(new URL('..', import.meta.url));
mkdirSync(root + 'build/lgp', { recursive: true });
execFileSync('sjasmplus', ['--nologo', '--msg=war', '-Isrc', '-DOUT="build/lgp/PROBE12.LGP"', 'src/probe12.asm'], { cwd: root, stdio: 'inherit' });
console.log('built build/lgp/PROBE12.LGP');
