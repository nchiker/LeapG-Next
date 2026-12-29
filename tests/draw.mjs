// Headless tests of the drawing calls (docs/DRAWING.md) on the lab core in vendor/hw-core, against draw-model.mjs.
//   node tools/build-desktop.mjs && node tests/draw.mjs
// Environment: SEED (default 1), ONLY=text,copy (groups), FUZZ (random calls, default 400), BUILD (folder with
// HOME.ROM, BANKS.BIN, main.sym; default build/), STRBUF (RAM for test strings; default symbol STRBUF, else $C000).
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createModel, W, H, PALETTE, PAIRS, NONE } from './draw-model.mjs';
const { machineFor } = await import('../vendor/hw-core/core/config.js');

const root = fileURLToPath(new URL('..', import.meta.url));
const BUILD = resolve(root, process.env.BUILD ?? 'build');
const read = (p) => new Uint8Array(readFileSync(resolve(root, p)));
const SEED = Number(process.env.SEED ?? 1) >>> 0;
let seed = SEED;
const rnd32 = () => { seed = (seed + 0x6D2B79F5) >>> 0; let t = seed; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return (t ^ (t >>> 14)) >>> 0; };
const rnd = (a, b) => a + (rnd32() % (b - a + 1));                       // inclusive
const randomize = (bytes, from = 0, to = bytes.length) => { for (let i = from; i < to; i++) bytes[i] = rnd32() >>> 11; };
const hex = (v) => '$' + v.toString(16).toUpperCase().padStart(4, '0');

const symbols = new Map();
for (const line of readFileSync(resolve(BUILD, 'main.sym'), 'utf8').split('\n')) {
  const s = line.match(/^\s*([^\s:]+):?\s+EQU\s+0x([0-9A-F]+)/i);
  if (s) symbols.set(s[1], parseInt(s[2], 16) & 0xFFFF);
}
const sym = (name) => { if (!symbols.has(name)) throw new Error('main.sym has no symbol ' + name); return symbols.get(name); };
const NAMES = ['G_INIT', 'G_SETCLIP', 'G_NOCLIP', 'G_SETCOL', 'G_FILL', 'G_FILLN', 'G_FRAME', 'G_HLINE', 'G_DESK', 'G_SETPAIR', 'G_TEXT', 'G_TEXTC', 'G_TEXTW', 'G_ICON', 'G_COPY', 'G_SYNC'];
const G = Object.fromEntries(NAMES.map((n) => [n, sym(n)]));
const GA = sym('GA'), DONE = sym('DONE'), IDLE = sym('IDLE');
const STRBUF = process.env.STRBUF ? Number(process.env.STRBUF.replace('$', '0x')) : symbols.get('STRBUF') ?? 0xC000;

const failures = [];
let checks = 0, calls = 0;
function check(ok, what) { checks++; if (!ok) failures.push(what); return ok; }
function fatal(why) { console.log('FATAL: ' + why + ' (SEED=' + SEED + ')'); process.exit(1); }

// ---- the machine, booted as the board boots a card folder (tools/shot.mjs)
const slots = { rom: 'stock-commands', speed: 8, contention: 'measured', memory: 'plus-512k', video: 'scld2', sound: 'ay-8912', extras: 'none' };
const m = machineFor(slots, { home: read(resolve(BUILD, 'HOME.ROM')), ex: read('vendor/hw-core/roms/ts2068-1.rom'), commands: read(resolve(BUILD, 'BANKS.BIN')) });
const video = m.added.video, memory = m.added.memory, state = m.cpu.state;
m.video.videoOn = false;                                                 // the frame is not looked at: only video memory is
randomize(memory.ram); randomize(video.ram); randomize(m.memory.ram, 0x4000);
m.memory.ram[DONE] = 0;                                                  // not $A5 by chance
const peek = (a) => m.bus.peek(a & 0xFFFF);
const poke = (a, v) => { m.bus.map.write[(a & 0xFFFF) >>> 13][a & 0x1FFF] = v; };
const poke16 = (a, v) => { poke(a, v & 255); poke(a + 1, (v >> 8) & 255); };

let frames = 0;
while (peek(DONE) !== 0xA5) { m.runFrame(); if (++frames > 600) fatal('DONE not set after 600 frames, pc=' + hex(state.pc)); }
const atIdle = () => (state.pc === IDLE && !state.halted) || (state.halted && ((state.pc - 1) & 0xFFFF) >= IDLE && ((state.pc - 1) & 0xFFFF) < IDLE + 4);
function runToIdle(limit, why) {
  for (let n = 0; !atIdle(); n++) { if (n > limit) fatal(why + ': no return, pc=' + hex(state.pc)); m.stepInstruction(); }
}
runToIdle(2e6, 'after DONE, waiting for IDLE');
for (let i = 0; i < 3; i++) m.runFrame();
runToIdle(2e6, 'idle loop');
const idleSP = state.sp;
const busy = () => (video.read(0x52, m.bus.ticks) & 0x80) !== 0;

// ---- screens
const unpack = (picture) => {
  const at = picture * 24 * 8192, px = new Uint8Array(W * H);
  for (let i = 0; i < W * H / 2; i++) { const b = video.ram[at + i]; px[2 * i] = b >> 4; px[2 * i + 1] = b & 15; }
  return px;
};
function firstDiff(got, want, may, known) {
  let first = null, count = 0;
  for (let i = 0; i < W * H; i++) {
    if (got[i] === want[i] || (may && may[i] !== NONE && got[i] === may[i]) || (known && !known[i])) continue;
    count++;
    first ??= { x: i % W, line: Math.floor(i / W), want: want[i], got: got[i] };
  }
  return first ? `${count} pixels differ; first at x=${first.x} line=${first.line}: expected ${first.want}, got ${first.got}` : null;
}
const font = read('build/font.bin'), icons = read('build/icons.bin');
const model = createModel(font, icons);
const pic1 = model.picture1();

// ---- one call: registers and GA set, PC at the routine, IDLE as the return address
function call(name, regs = {}) {
  calls++;
  runToIdle(2e6, 'before ' + name);
  const slotsBefore = Array.from(memory.slots);
  let sp = idleSP;
  sp = (sp - 2) & 0xFFFF; poke16(sp, IDLE);
  state.sp = sp; state.pc = G[name]; state.halted = 0; state.prefix = 0;
  state.a = regs.a ?? rnd(0, 255); state.f = rnd(0, 255);
  for (const [pair, h, l] of [['hl', 'h', 'l'], ['de', 'd', 'e'], ['bc', 'b', 'c']]) { const v = (regs[pair] ?? rnd(0, 0xFFFF)) & 0xFFFF; state[h] = v >> 8; state[l] = v & 255; }
  state.ix = rnd(0, 0xFFFF); state.iy = rnd(0, 0xFFFF);
  for (let n = 0; ; n++) {
    m.stepInstruction();
    if (state.pc === IDLE && state.sp === idleSP) break;
    if (n > 4e6) fatal(name + ': did not return, pc=' + hex(state.pc));
  }
  const out = { hl: (state.h << 8) | state.l, slots: Array.from(memory.slots), slotsBefore, busy: busy() };
  for (let n = 0; busy(); n++) { if (n > 4e6) fatal(name + ': chip still busy'); m.stepInstruction(); }
  runToIdle(2e6, 'after ' + name);
  return out;
}

// GA: six words. Words the call does not use are random, so that "unchanged" means something.
function setGA(words) {
  const ga = [];
  for (let i = 0; i < 6; i++) { const v = words[i] ?? rnd(0, 0xFFFF); ga.push(v & 255, (v >> 8) & 255); }
  ga.forEach((v, i) => poke(GA + i, v));
  return ga;
}

function invariants(label, out, ga) {
  if (ga) { const now = ga.map((_, i) => peek(GA + i)); check(now.every((v, i) => v === ga[i]), `${label}: GA changed from [${ga}] to [${now}]`); }
  check(out.slots.join() === out.slotsBefore.join(), `${label}: slot registers were [${out.slotsBefore}], are [${out.slots}]`);
  const bad = PALETTE.findIndex((c, n) => video.colour(n).join() !== c.join());
  check(bad < 0, `${label}: palette entry ${bad} is ${bad < 0 ? '' : video.colour(bad)}`);
  check(video.mode === 5, `${label}: mode is ${video.mode}`);
  check(video.shown === 0 && video.drawn === 0, `${label}: shown picture ${video.shown}, drawn picture ${video.drawn}`);
  const p1 = firstDiff(unpack(1), pic1.pixels, null, pic1.known);
  check(!p1, `${label}: picture 1: ${p1}`);
}

// A drawing call: the screen is filled with noise (or kept), the model starts from it, both draw, they are compared.
function draw(label, name, words, regs, apply, { noise = true, expectHL, prep } = {}) {
  if (noise) randomize(video.ram, 0, W * H / 2);
  prep?.();                                                               // part of the starting picture, for machine and model
  model.screen.set(unpack(0));
  model.begin();
  const ga = setGA(words);
  const out = call(name, regs);
  const hl = apply();
  const diff = firstDiff(unpack(0), model.screen, model.may);
  check(!diff, `${label}: ${diff}`);
  if (expectHL || hl !== undefined) check(out.hl === (hl & 0xFFFF), `${label}: HL=${out.hl}, expected ${hl & 0xFFFF}`);
  invariants(label, out, ga);
  return out;
}
// State calls: nothing on the screen may change.
function setState(name, words, regs, apply) {
  draw(`${name} ${words.join(',')} ${regs.a ?? ''}`, name, words, regs, apply, { noise: false });
}
const setcol = (a) => setState('G_SETCOL', [], { a }, () => model.setcol(a));
const setpair = (a) => setState('G_SETPAIR', [], { a }, () => model.setpair(a));
const setclip = (x, y, w, h) => setState('G_SETCLIP', [x, y, w, h], {}, () => model.setclip(x, y, w, h));
const noclip = () => setState('G_NOCLIP', [], {}, () => model.noclip());
const clipName = () => `clip x${model.clip.x0}..${model.clip.x1} lines ${model.clip.y0}..${model.clip.y1}`;

const RECT = { G_FILL: 'fill', G_FILLN: 'filln', G_FRAME: 'frame', G_DESK: 'desk' };
const rectCall = (name, x, y, w, h) => draw(`${name} x=${x} y=${y} w=${w} h=${h} colour=${model.colour} ${clipName()}`, name, [x, y, w, h], {}, () => model[RECT[name]](x, y, w, h));
const hline = (x, y, w) => draw(`G_HLINE HL=${x} DE=${y} BC=${w} colour=${model.colour} ${clipName()}`, 'G_HLINE', [], { hl: x, de: y, bc: w }, () => model.hline(x, y, w));
function putString(codes) {
  codes.forEach((c, i) => poke(STRBUF + i, c));
  if (codes.some((c, i) => peek(STRBUF + i) !== c)) fatal('STRBUF ' + hex(STRBUF) + ' is not RAM');
}
const show = (codes) => JSON.stringify(String.fromCharCode(...codes));
function text(x, y, s) {
  const codes = typeof s === 'string' ? [...s].map((c) => c.charCodeAt(0)) : s;
  putString(codes);
  const label = `G_TEXT x=${x} y=${y} count=${codes.length} ${show(codes)} pair=${model.pair} ${clipName()}`;
  draw(label, 'G_TEXT', [x, y, STRBUF, (rnd(0, 255) << 8) | codes.length], {}, () => model.text(x, y, codes));
}
// Picture 0, straight into video memory: the clipped part of pixels x0..x1-1, lines y0..y1-1.
function paint(x0, x1, y0, y1, c) {
  const k = model.clip;
  for (let y = Math.max(y0, k.y0); y < Math.min(y1, k.y1); y++) for (let x = Math.max(x0, k.x0); x < Math.min(x1, k.x1); x++) {
    const i = y * (W / 2) + (x >> 1);
    video.ram[i] = x & 1 ? (video.ram[i] & 0xF0) | c : (video.ram[i] & 0x0F) | (c << 4);
  }
}
// G_TEXTC: the line is filled with the pair's paper (exactly the text's width, or `wide`: the whole screen's width), within
// the clip; then it must leave what G_TEXT would.
function textc(x, y, s, { wide = false } = {}) {
  const codes = typeof s === 'string' ? [...s].map((c) => c.charCodeAt(0)) : s;
  putString(codes);
  const end = x + model.textw(codes);
  const label = `G_TEXTC x=${x} y=${y} count=${codes.length} ${show(codes)} pair=${model.pair} ${clipName()} filled=${wide ? 'whole width' : `x${x}..${end}`}`;
  draw(label, 'G_TEXTC', [x, y, STRBUF, (rnd(0, 255) << 8) | codes.length], {}, () => model.text(x, y, codes),
    { prep: () => paint(wide ? 0 : x, wide ? W : end, 2 * y, 2 * y + 16, PAIRS[model.pair].paper) });
}
function textw(s) {
  const codes = typeof s === 'string' ? [...s].map((c) => c.charCodeAt(0)) : s;
  putString(codes);
  draw(`G_TEXTW ${show(codes)}`, 'G_TEXTW', [undefined, undefined, STRBUF, (rnd(0, 255) << 8) | codes.length], {}, () => model.textw(codes), { noise: false });
}
const icon = (k, x, y) => draw(`G_ICON A=${k} x=${x} y=${y} ${clipName()}`, 'G_ICON', [x, y], { a: k }, () => model.icon(k, x, y));
const copy = (x, y, w, h, tx, ty) => draw(`G_COPY x=${x} y=${y} w=${w} h=${h} tx=${tx} ty=${ty} ${clipName()}`, 'G_COPY', [x, y, w, h, tx, ty], {}, () => model.copy(x, y, w, h, tx, ty));

// Rectangles that cross each edge and corner, miss the screen, are thin, odd and even. ymax: 192 logical or 384 lines.
const rects = (ymax) => [[10, 10, 20, 8], [11, 11, 21, 9], [0, 0, 1, 1], [1, 0, 1, 1], [3, 5, 2, 3], [4, 7, 3, 1], [511, ymax - 1, 1, 1],
  [0, 0, 512, ymax], [-7, 20, 30, 10], [-8, 20, 9, 10], [500, 20, 40, 10], [511, 20, 2, 10], [20, -5, 30, 12], [20, ymax - 4, 31, 20],
  [-20, -20, 600, ymax + 40], [-1, -1, 3, 3], [-30, 10, 20, 10], [520, 10, 20, 10], [10, -30, 20, 10], [10, ymax + 3, 20, 10],
  [50, 50, 0, 10], [50, 50, 10, 0], [-300, 60, 301, 2], [255, 40, 257, 3]];

const groups = {
  boot() {
    check(Array.from(memory.slots.slice(0, 4)).join() === '0,1,2,3', 'boot: slots 0-3 show ' + Array.from(memory.slots.slice(0, 4)));
    check(memory.read(0x19) === 3, 'boot: write protect register is ' + memory.read(0x19) + ', expected slots 0-1');
    check(state.iff1 === 1, 'boot: interrupts are off in the idle loop');
    invariants('boot', { slots: Array.from(memory.slots), slotsBefore: Array.from(memory.slots) });
  },
  init() {
    // G_INIT again, over noise in both pictures, after clip, colour and pair were changed.
    setclip(100, 50, 10, 10); setcol(9); setpair(2);
    randomize(video.ram);
    const out = call('G_INIT');
    model.reset();
    const diff = firstDiff(unpack(0), model.screen);
    check(!diff, 'G_INIT: screen: ' + diff);
    invariants('G_INIT', out);
    rectCall('G_FILL', -5, -5, 530, 100);                                 // clip = whole screen, colour 0
    text(3, 100, 'pair zero after G_INIT');
  },
  fill() {
    for (const [name, ymax] of [['G_FILL', 192], ['G_FILLN', 384], ['G_FRAME', 192], ['G_DESK', 192]]) {
      rects(ymax).forEach((r, i) => { setcol(i & 15); rectCall(name, ...r); });
    }
    setcol(5);
    for (const [x, y, w, h] of [[20, 20, 1, 9], [21, 20, 9, 1], [-3, 30, 4, 4], [-4, 30, 4, 4], [30, -3, 8, 4], [508, 188, 8, 8]]) rectCall('G_FRAME', x, y, w, h);
    for (const y of [1, 3, 17, 383, -1]) rectCall('G_FILLN', 7, y, 13, 3);
  },
  colour() { for (let c = 0; c < 16; c++) { setcol(c); rectCall('G_FILL', 3 + c, c, 9, 2); hline(1, c + 40, 7); } },
  hline() {
    setcol(9);
    for (const a of [[0, 0, 512], [1, 1, 1], [3, 2, 2], [-5, 3, 20], [500, 4, 40], [-10, 191, 600], [10, -1, 20], [10, 192, 20], [600, 5, 3], [-40, 5, 20], [7, 7, 0]]) hline(...a);
  },
  clip() {
    const clips = [[0, 0, 512, 192], [33, 21, 101, 37], [34, 22, 100, 36], [-20, -10, 60, 40], [480, 170, 100, 100], [1, 1, 1, 1], [600, 10, 5, 5], [50, 50, 0, 5]];
    for (const c of clips) {
      setclip(...c); setcol(12); setpair(1);
      const [cx, cy, cw, ch] = c;
      for (const name of ['G_FILL', 'G_FRAME', 'G_DESK']) { rectCall(name, cx - 3, cy - 2, cw + 7, ch + 5); rectCall(name, cx + 1, cy + 1, 15, 4); rectCall(name, 0, 0, 512, 192); }
      rectCall('G_FILLN', cx - 1, 2 * cy - 1, cw + 2, 2 * ch + 2);
      hline(0, cy, 512); hline(0, cy - 1, 512); hline(0, cy + ch, 512);
      text(cx - 3, cy - 3, 'Clipped text, left and top edge 0123456789');
      text(cx + cw - 14, cy + ch - 3, 'WWWW');
      icon(3, cx - 9, cy - 5); icon(4, cx + cw - 15, cy + ch - 7);
      copy(8, 8, Math.min(cw + 8, 200), Math.min(ch + 6, 60), cx - 4, cy - 3);
    }
    noclip(); rectCall('G_FILL', 0, 0, 512, 192);
  },
  text() {
    const all = Array.from({ length: 95 }, (_, i) => 32 + i);
    for (let p = 0; p < 4; p++) {
      setpair(p);
      for (const x of [2, 3]) {
        for (let i = 0; i < 95; i += 32) text(x, 10 + i / 4, all.slice(i, i + 32));
        for (const c of 'il.!W@m|') { text(x + 40, 50, c); text(x + 41, 70, c + c + c); }
      }
    }
    setpair(0);
    text(10, 10, [0, 31, 127, 128, 200, 255, 65]); text(11, 20, []); text(12, 30, ' '); text(13, 40, '      x      ');
    for (const x of [-1, -2, -3, -8, -9, -100, -101]) text(x, 30, 'Left edge Wm');
    for (const x of [500, 501, 505, 508, 511, 512, 513, 700]) text(x, 40, 'Right edge Wm');
    for (const y of [-1, -4, -7, -8, -20, 184, 185, 188, 191, 192]) text(101, y, 'Top and bottom');
    text(0, 0, 'Corner'); text(1, 184, 'Corner');
    for (let y = 0; y < 180; y += 45) text(rnd(0, 3), y, 'The quick brown fox jumps over the lazy dog. THE FIVE BOXING WIZARDS JUMP');
    text(0, 90, Array.from({ length: 255 }, (_, i) => 32 + (i % 95)));
  },
  textc() {
    const all = Array.from({ length: 95 }, (_, i) => 32 + i);                // includes the backtick, 96
    const mixed = [65, 0, 31, 96, 127, 128, 200, 255, 32, 96, 96, 103, 0, 0, 106];
    for (let p = 0; p < 4; p++) {
      setpair(p);
      for (const x of [2, 3]) {
        for (let i = 0; i < 95; i += 32) textc(x, 10 + i / 4, all.slice(i, i + 32));
        textc(x, 50, 'gjpqy,;_ Qj| gypsy jog'); textc(x, 60, '`'); textc(x, 61, 'a`b `` `');
        textc(x, 70, ''); textc(x, 71, ' '); textc(x, 72, '        '); textc(x, 73, 'a      b   c'); textc(x, 74, '   lead and trail   ');
        textc(x, 80, mixed); textc(x, 90, 'i l . ! | 1 W m @', { wide: true });
      }
      // every edge of a clip, for both parities of the text and the clip
      for (const [cx, cy, cw, ch] of [[40, 40, 100, 30], [41, 41, 99, 29]]) {
        setclip(cx, cy, cw, ch);
        const s = 'gjy  Wm` {|} quip,  _Ag';
        for (const x of [cx - 13, cx - 4, cx - 1, cx, cx + 1]) textc(x, cy + 5, s);        // left
        for (const x of [cx + cw - 40, cx + cw - 9, cx + cw - 8, cx + cw - 2, cx + cw - 1, cx + cw]) textc(x, cy + 5, s);  // right
        for (const y of [cy - 8, cy - 7, cy - 4, cy - 1, cy, cy + 1]) { textc(cx + 3, y, s); textc(cx - 6, y, s, { wide: true }); }        // top
        for (const y of [cy + ch - 9, cy + ch - 8, cy + ch - 7, cy + ch - 4, cy + ch - 1, cy + ch]) { textc(cx + 2, y, s); textc(cx + cw - 30, y, s, { wide: true }); }  // bottom
      }
      for (const ch of [1, 2, 3, 5, 7]) { setclip(0, 100, 512, ch); for (const y of [93, 96, 98, 100]) textc(7, y, 'Thin gjpqy clip'); }
      noclip();
    }
    setpair(0);
    for (const x of [-1, -2, -3, -8, -9, -100, -101]) textc(x, 30, 'Left edge Wm gy');
    for (const x of [500, 501, 505, 508, 511, 512, 513, 700]) textc(x, 40, 'Right edge Wm gy');
    for (const y of [-1, -4, -7, -8, -20, 184, 185, 188, 191, 192]) textc(101, y, 'Top and bottom gy');
    for (let y = 0; y < 180; y += 45) textc(rnd(0, 3), y, 'The quick brown fox jumps over the lazy dog. THE FIVE BOXING WIZARDS JUMP');
    textc(0, 90, Array.from({ length: 255 }, (_, i) => 32 + (i % 95)));
    for (let i = 0; i < 150; i++) {
      setpair(rnd(0, 3));
      if (rnd(0, 2)) setclip(rnd(-20, 500), rnd(-10, 180), rnd(1, 300), rnd(1, 60)); else noclip();
      const s = Array.from({ length: rnd(0, 30) }, () => (rnd(0, 3) ? (rnd(0, 9) ? rnd(33, 126) : rnd(0, 255)) : 32));
      textc(model.clip.x0 + rnd(-60, 60), (model.clip.y0 >> 1) + rnd(-10, 10), s, { wide: !rnd(0, 3) });
    }
    noclip();
  },
  strip() {
    const s = 'Wim jogs: 42 gypsy `quips`, l.i!  |  MW@ {_} dog; Ay';   // <= 60 characters
    const codes = [...s].map((c) => c.charCodeAt(0));
    if (codes.length > 60) fatal('strip: string too long');
    const total = model.textw(codes);
    // one clip strip, both calls
    const strip = (x, y, cx, cw, cy = 0, ch = 192) => {
      setclip(cx, cy, cw, ch);
      text(x, y, codes); textc(x, y, codes, { wide: !rnd(0, 3) });
    };
    let p = 0;
    for (const x of [20, 21]) {
      // narrow clips at many offsets along the string, from wholly left of it to wholly right
      for (let off = -45; off <= total + 12; off += rnd(5, 13)) { setpair(p++ & 3); strip(x, 50, Math.max(0, x + off), rnd(1, 40)); }
      for (const cw of [1, 2, 3, 8, 9, 10, 40]) { setpair(p++ & 3); strip(x, 50, x + rnd(0, total - 1), cw); }
      // wholly left and wholly right, to the pixel
      for (const cx of [x - 3, x - 2, x - 1]) strip(x + 30, 50, cx, 30);
      for (const d of [-2, -1, 0, 1, 2]) strip(x, 50, x + total + d, 20);
      for (const d of [-2, -1, 0, 1, 2]) strip(x + 30, 50, x + 30 + d - 10, 10);
    }
    // negative x: the clip lies along the part that reaches the screen
    for (const x of [-1, -2, -9, -10, -57, -200, -201, -(total - 25), -(total - 1), -total, -(total + 1), -(total + 40)]) {
      for (const cx of [0, 1, rnd(2, 30), rnd(31, 200)]) { setpair(p++ & 3); strip(x, 50, cx, rnd(1, 40)); }
    }
    // the right edge at every value across three letter widths (WWW, and at the start, middle and end of the string)
    const three = 3 * model.advance(87);
    for (const x of [100, 101]) for (const at of [0, model.textw(codes.slice(0, 27)), total - three]) {
      for (let d = 0; d <= three; d++) { setpair(p++ & 3); const x1 = x + at + d; strip(x, 50, Math.max(0, x1 - 24), Math.min(x1, 24)); }
    }
    // and with the clip's left edge far to the left, so that the run before the edge is long
    for (const x of [8, 9]) for (let d = 0; d <= three; d++) strip(x, 50, 0, x + 150 + d);
    // strips that also cut the line at the top or bottom
    for (let i = 0; i < 80; i++) { setpair(rnd(0, 3)); const x = rnd(-100, 100); strip(x, 50, Math.max(0, x + rnd(-10, total)), rnd(1, 40), rnd(43, 56), rnd(1, 12)); }
    noclip();
  },
  textw() {
    textw(''); textw(' '); textw('Calculator'); textw([0, 31, 127, 255, 65, 66]);
    textw(Array.from({ length: 95 }, (_, i) => 32 + i)); textw(Array.from({ length: 255 }, () => 87));
    for (let c = 32; c < 127; c += 7) textw([c]);
  },
  icon() {
    for (let k = 0; k < 5; k++) {
      icon(k, 64 + 72 * k, 40); icon(k, 65 + 40 * k, 100);
      for (const [x, y] of [[-7, 20], [-31, 20], [-32, 20], [497, 30], [511, 30], [512, 30], [101, -5], [101, -16], [101, 180], [101, 191], [-9, -9], [503, 181]]) icon(k, x, y);
    }
  },
  copy() {
    // Overlapping in every direction, by odd and even distances.
    for (const dx of [-17, -16, -2, -1, 0, 1, 2, 16, 17]) for (const dy of [-9, -1, 0, 1, 9]) {
      copy(100, 60, 60 + (dx & 1), 20, 100 + dx, 60 + dy);
      copy(101, 60, 57, 20, 101 + dx, 60 + dy);
    }
    for (const a of [[0, 0, 512, 192, 0, 0], [0, 0, 512, 191, 0, 1], [0, 1, 512, 191, 0, 0], [0, 0, 511, 192, 1, 0], [1, 0, 511, 192, 0, 0],
      [10, 10, 1, 1, 200, 100], [11, 10, 1, 5, 200, 100], [10, 10, 2, 2, 201, 101], [3, 3, 33, 17, 300, 90], [4, 3, 32, 17, 301, 90],
      [10, 10, 40, 20, -13, 50], [10, 10, 40, 20, 490, 50], [10, 10, 40, 20, 50, -7], [10, 10, 40, 20, 50, 180], [10, 10, 40, 20, -41, 50],
      [10, 10, 40, 20, 600, 50], [472, 172, 40, 20, 0, 0], [0, 0, 40, 20, 472, 172], [5, 5, 0, 10, 50, 50], [5, 5, 10, 0, 50, 50]]) copy(...a);
  },
  sync() {
    for (let i = 0; i < 3; i++) {
      setcol(i); rectCall('G_FILL', 0, 0, 512, 192);
      setGA([]);
      const out = call('G_SYNC');
      check(!out.busy, 'G_SYNC: the chip was still busy on return');
      invariants('G_SYNC', out);
    }
  },
  fuzz() {
    const str = () => Array.from({ length: rnd(0, 30) }, () => (rnd(0, 15) ? rnd(32, 126) : rnd(0, 255)));
    const x = () => rnd(-60, 540), y = () => rnd(-20, 200);
    for (let i = Number(process.env.FUZZ ?? 400); i > 0; i--) {
      const k = rnd(0, 11);
      if (k === 0) setcol(rnd(0, 15));
      else if (k === 1) setpair(rnd(0, 3));
      else if (k === 2) { if (rnd(0, 2)) setclip(x(), y(), rnd(0, 400), rnd(0, 150)); else noclip(); }
      else if (k === 3) rectCall('G_FILL', x(), y(), rnd(0, 200), rnd(0, 80));
      else if (k === 4) rectCall('G_FILLN', x(), rnd(-40, 400), rnd(0, 200), rnd(0, 160));
      else if (k === 5) rectCall('G_FRAME', x(), y(), rnd(0, 200), rnd(0, 80));
      else if (k === 6) hline(x(), y(), rnd(0, 500));
      else if (k === 7) rectCall('G_DESK', x(), y(), rnd(0, 200), rnd(0, 80));
      else if (k === 8) text(x(), y(), str());
      else if (k === 9) icon(rnd(0, 4), x(), y());
      else { const w = rnd(1, 300), h = rnd(1, 100), sx = rnd(0, 512 - w), sy = rnd(0, 192 - h), near = rnd(0, 1); copy(sx, sy, w, h, near ? sx + rnd(-20, 20) : x(), near ? sy + rnd(-10, 10) : y()); }
    }
    noclip();
  },
};

const only = process.env.ONLY?.split(',');
for (const [name, run] of Object.entries(groups)) {
  if (only && !only.includes(name)) continue;
  // Each group starts from the same state.
  if (name !== 'boot') { noclip(); setcol(0); setpair(0); }
  const before = failures.length, at = calls;
  run();
  const found = failures.slice(before);
  console.log(`${found.length ? 'FAIL' : 'ok  '} ${name} (${calls - at} calls${found.length ? ', ' + found.length + ' failed checks' : ''})`);
  for (const f of found.slice(0, Number(process.env.SHOW ?? 5))) console.log('     ' + f);
}
console.log(`${failures.length ? 'FAILED' : 'PASSED'}: ${checks - failures.length}/${checks} checks, ${calls} calls, SEED=${SEED}`);
process.exit(failures.length ? 1 : 0);
