// The desktop card set (phase 2a): the loader, the kernel and "Programs" -> build/card/ROMS/LEAPG.
import { execFileSync } from 'node:child_process';
import { mkdirSync, rmSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { writeIcons, icon } from './icons.mjs';
import { withIcon } from './lgp.mjs';
const FBANK0 = 14;               // as in tools/ffonts.mjs
const root = fileURLToPath(new URL('..', import.meta.url));
const at = (p) => root + p;
const run = (cmd, args) => execFileSync(cmd, args, { cwd: root, stdio: 'inherit' });
rmSync(at('build/desk'), { recursive: true, force: true });
mkdirSync(at('build/desk'), { recursive: true });
run('node', ['tools/assets.mjs']);
run('node', ['tools/ffonts.mjs']);
writeIcons();
const asm = (args) => {
  try { execFileSync('sjasmplus', ['--nologo', '--msg=war', ...args], { cwd: root, stdio: 'inherit' }); } catch { process.exit(1); }
};
asm(['--sym=build/desk/desk.sym', 'src/desk.asm']);
// programs see api.inc only
// PROG=file.asm puts another program in the first window (tools/run-program.mjs)
const first = process.env.PROG || 'programs/counter.asm';
asm(['-Isrc', '-DOUT="build/desk/prog0.bin"', first]);
asm(['-Isrc', '-DSECOND', '-DOUT="build/desk/prog1.bin"', 'programs/counter.asm']);
// the loader saves to build/HOME.ROM, which the drawing tests own: keep theirs
let other = null;
try { other = readFileSync(at('build/HOME.ROM')); } catch {}
asm(['-DNBANKS=14', 'src/loader.asm']);
const home = readFileSync(at('build/HOME.ROM'));
run('node', ['tools/gen-showpiece.mjs']);
if (other) writeFileSync(at('build/HOME.ROM'), other);
writeFileSync(at('build/desk/HOME.ROM'), home);
asm(['-Isrc', '-DOUT="build/desk/files.bin"', 'programs/files.asm']);
// programs for the card's c: (docs/LOADING.md): build/lgp/*.LGP, cut after their last byte used
mkdirSync(at('build/lgp'), { recursive: true });
// each with the name and icon "Programs" shows (tools/icons.mjs)
// Counter and Counter 2 are the tests' own (build/testlgp): not for the card. Names an older build left are removed.
mkdirSync(at('build/testlgp'), { recursive: true });
for (const n of ['COUNTER', 'COUNTER2', 'PROBE12']) rmSync(at(`build/lgp/${n}.LGP`), { force: true });
for (const [name, file, flags, shown, art, dir = 'build/lgp'] of [['COUNTER', 'counter', [], 'Counter', 'counter', 'build/testlgp'], ['COUNTER2', 'counter', ['-DSECOND'], 'Counter 2', 'counter2', 'build/testlgp'],
  ['HARBOUR', 'showpiece', [], 'Harbour', 'harbour'], ['CALC', 'calc', [], 'Calculator', 'calc'], ['PUZZLE', 'puzzle', [], 'Puzzle', 'puzzle'], ['NOTEPAD', 'notepad', [], 'Notepad', 'notepad'], ['WRITE', 'write', [], 'Write', 'write'],
  ['PAINT', 'paint', [], 'Paint', 'paint'], ['FILES', 'files-mgr', [], 'Files', 'files'],
  ['KEYCAPS', 'keycaps', [], 'Key Caps', 'keycaps']]) {
  // a program with pages ("LX", docs/LOADING.md) saves its base image and each code page apart: here put together
  const pages = [1, 2, 3, 4].map((n) => `${dir}/${name}.p${n}`);
  asm(['-Isrc', '-Iprograms', ...flags, `-DOUT="${dir}/${name}.LGP"`, ...pages.map((p, i) => `-DOUT${i + 1}="${p}"`), `programs/${file}.asm`]);
  const image = readFileSync(at(`${dir}/${name}.LGP`));
  let out;
  if (String.fromCharCode(image[12], image[13]) === 'LX') {
    const code = image[53], base = image[55] | (image[56] << 8);
    if (image.length !== base) throw new Error(`${name}: base image ${image.length}, header says ${base}`);
    out = Buffer.concat([image, ...pages.slice(0, code).map((p) => readFileSync(at(p)))]);
    if (out.length !== base + code * 8192) throw new Error(`${name}: ${out.length} bytes`);
  } else {
    let end = image.length;
    while (end > 22 && !image[end - 1]) end--;
    out = image.subarray(0, end);
  }
  for (const p of pages) rmSync(at(p), { force: true });
  writeFileSync(at(`${dir}/${name}.LGP`), withIcon(out, shown, icon(art)));
}
// after them, from command bank 14 (tools/ffonts.mjs, FBANK0), the fonts of G_FTEXT: the loader does not copy those
const fonts = Buffer.concat([readFileSync(at('build/ffont.bin')), readFileSync(at('build/xfont.bin'))]);
const banks = Buffer.concat([...['kernel', 'prog0', 'prog1', 'files'].map((n) => readFileSync(at('build/desk/' + n + '.bin'))), fonts]);
if (banks.length !== FBANK0 * 8192 + fonts.length) throw new Error('banks: ' + banks.length);
writeFileSync(at('build/desk/BANKS.BIN'), banks);
const card = at('build/card/ROMS/LEAPG/');
mkdirSync(card, { recursive: true });
writeFileSync(card + 'HOME.ROM', home);
// the card set has no built-in windows but "Programs" (PROG= puts one in the first place); build/desk keeps two counters,
// which the window tests compare
const none = Buffer.alloc(16384);
const set = Buffer.concat([readFileSync(at('build/desk/kernel.bin')), process.env.PROG ? readFileSync(at('build/desk/prog0.bin')) : none, none,
  readFileSync(at('build/desk/files.bin')), fonts]);
writeFileSync(at('build/desk/CARD.BIN'), set);
writeFileSync(card + 'BANKS.BIN', set);
writeFileSync(card + 'NAME.TXT', 'LeapG desktop\n');
writeFileSync(card + 'NEEDS.TXT', '512K SCLD2 DMA SPEED STORAGE\n');
writeFileSync(card + 'SPEED.TXT', '8\n');
// the licences of the fonts built into the set (the glyphs in BANKS.BIN), word for word
writeFileSync(card + 'FONTLIC.TXT', [['Terminus Font (the system face)', 'fonts/terminus/OFL.TXT'], ['Adobe Times, Helvetica and Courier bitmaps (the serif, sans and typewriter faces)', 'fonts/adobe/COPYING']]
  .map(([what, file]) => `==== ${what}\n\n${readFileSync(at(file), 'utf8').trimEnd()}\n`).join('\n'));
run('node', ['tools/sample-doc.mjs']);
console.log('built', card);
