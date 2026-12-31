// The board check of bigger programs (src/probe12.asm): all lines PASS on a sound machine, a planted fault shows FAIL
// on its line, and it never hangs.   node tools/build-desk.mjs && node tests/probe12.mjs
import { execFileSync } from 'node:child_process';
import { read, root, boot, createMemoryDisk, eq, ok, sections, runSections, PROGS, BANK, PLANT, current } from './harness.mjs';

execFileSync('node', ['tools/probe12.mjs'], { cwd: root });
const P = read('build/probe12/PROBE12.LGP');
const planted = new Set();
const must = (got, want, what) => eq(got, PLANT && !planted.has(current()) && planted.add(current()) ? [want, 'planted'] : want, what);
const PASS = 1, FAIL = 2;

function open(fault = () => {}) {
  const disk = createMemoryDisk({ 'PROBE12.LGP': P });
  const d = boot(disk, { seed: 3 });
  d.press(['x']); d.press(['x']);
  fault(d, disk);
  d.again = () => { d.press(['3']); d.press(['\n']); const w = d.order()[0]; const at = d.peek(PROGS + 16 * w + 2) * BANK; return {
    res: Array.from(d.memory.ram.slice(at, at + 7)), times: Array.from({ length: 7 }, (_, i) => d.memory.ram[at + 8 + 2 * i] | (d.memory.ram[at + 9 + 2 * i] << 8)) }; };
  return d;
}

sections.sound = () => {
  const d = open();
  const a = d.again();
  must(a.res, Array(7).fill(PASS), 'all lines pass');
  ok(a.times.every((t) => t > 0), 'every line has a time: ' + a.times);
  console.log('     lab times, ms: ' + a.times.map((t) => (t * 0.0635).toFixed(1)).join(' '));
  d.paintOk('the window');
  d.press(['x']);
  must(d.again().res, Array(7).fill(PASS), 'opened again, after it dirtied its pages');
};

// a DMA that does not fill: the data pages are not zeroed
sections.nozero = () => {
  const d = open();
  d.again(); d.press(['x']);                       // pages now hold $A5
  const dma = d.m.added.dma, write = dma.write.bind(dma);
  let fill = false;
  const bytes = [];
  let index = 0;
  dma.write = (r, v, t) => {
    if (r === 0xF2) index = v;
    else if (r === 0xF3) { bytes[index] = v; index = (index + 1) & 15; }
    else if (r === 0xF1 && v === 1 && bytes[0] === 4) { fill = true; return undefined; }          // a fill: swallowed
    return write(r, v, t);
  };
  const got = d.again().res;
  ok(fill, "a fill was swallowed");
  must(got, [PASS, FAIL, PASS, PASS, PASS, PASS, PASS], 'only "Data pages zero" fails');
};

// a DMA that gets the last byte of each long copy wrong
sections.badmove = () => {
  const d = open();
  const dma = d.m.added.dma, write = dma.write.bind(dma), ram = d.memory.ram;
  const b = [];
  let index = 0, armed = false;
  dma.write = (r, v, t) => {
    if (r === 0xF2) index = v;
    else if (r === 0xF3) { b[index] = v; index = (index + 1) & 15; }
    const out = write(r, v, t);
    const length = b[8] | (b[9] << 8);
    if (armed && r === 0xF1 && v === 1 && !(dma.read(0xF1, t) & 1) && b[0] === 1 && length > 2000)      ram[(b[5] | (b[6] << 8) | (b[7] << 16)) + 5] ^= 1;     // once, after the last go
    return out;
  };
  armed = true;
  const r = d.again().res;
  must([r[0], r[1], r[2], r[3], r[6]], [PASS, PASS, FAIL, FAIL, FAIL], 'the long moves fail');
};

// a card that gives one wrong byte when the program reads its own file
sections.badread = () => {
  let bad = 0;
  const d = open((x, disk) => {
    const rd = disk.read.bind(disk);
    let calls = 0;
    disk.read = (...a) => {
      const out = rd(...a);
      if (++calls > bad && bad && out?.length > 40) { out[40] ^= 1; bad = 0; }
      return out;
    };
    x.calls = () => calls;
  });
  d.again(); const all = d.calls(); d.press(['x']);
  bad = d.calls() + Math.ceil(all / 2) + 1;       // past the load, inside the streamed read
  const r = d.again().res;
  must(r, [PASS, PASS, PASS, PASS, PASS, FAIL, PASS], 'only "Read in pieces" fails');
};

runSections();
