// Copies the lab's core and stock ROMs from Hardware-IDE at a fixed commit (git archive: read-only there).
import { execFileSync } from 'node:child_process';
import { rmSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
const HW = '/home/charlie.day/Projects/2068-Hardware-IDE', COMMIT = 'c947660';
const out = fileURLToPath(new URL('../vendor/hw-core', import.meta.url));
rmSync(out, { recursive: true, force: true }); mkdirSync(out, { recursive: true });
const tar = execFileSync('git', ['--no-optional-locks', '-C', HW, 'archive', COMMIT, 'core', 'roms'], { maxBuffer: 1 << 28 });
execFileSync('tar', ['-x', '-C', out], { input: tar });
console.log('pinned ' + COMMIT);
