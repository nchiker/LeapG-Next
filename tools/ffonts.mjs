// The fonts of G_FTEXT (docs/PROGRAMS.md): Terminus console fonts (OFL), made proportional as tools/assets.mjs does.
// build/ffont.bin: 4 command banks of 8K, a face wholly inside one. build/fwidth.bin: 8 x 96 advances (codes 32-127),
// by face = size * 2 + bold. build/ffont.inc: the face table of src/ftext.asm.
// The first command bank they take is FBANK0 (tools/build-desk.mjs appends them after the programs').
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { gunzipSync } from 'node:zlib';

export const FBANK0 = 14;
const DIR = '/usr/share/consolefonts/', BANK = 8192;

function psf(name) {
  const p = gunzipSync(readFileSync(DIR + name + '.psf.gz')), map = new Map();
  let count, size, head, H, W;
  if (p[0] === 0x36 && p[1] === 0x04) {
    count = p[2] & 1 ? 512 : 256; size = p[3]; head = 4; H = size; W = 8;
    let at = head + count * size;
    for (let g = 0; g < count; g++) for (let u; (u = p.readUInt16LE(at), at += 2, u !== 0xFFFF);) if (!map.has(u)) map.set(u, g);
  } else {
    head = p.readUInt32LE(8); count = p.readUInt32LE(16); size = p.readUInt32LE(20); H = p.readUInt32LE(24); W = p.readUInt32LE(28);
    let at = head + count * size;
    for (let g = 0; g < count; g++, at++) { const s = at; while (p[at] !== 0xFF) at++; for (const c of p.subarray(s, at).toString('utf8')) if (!map.has(c.codePointAt(0))) map.set(c.codePointAt(0), g); }
  }
  const rb = Math.ceil(W / 8);
  return { H, rb, rows(code) { const g = map.get(code); if (g === undefined) throw new Error(name + ': no glyph ' + code); return Array.from({ length: H }, (_, r) => { let v = 0; for (let i = 0; i < rb; i++) v |= p[head + g * size + r * rb + i] << (8 - 8 * i); return v & 0xFFFF; }); } };
}

// size: the face files, the gap after a letter's ink, a space's advance, the underline's row and thickness, the italic's lean
const SIZES = [
  { H: 12, reg: 'Lat15-Terminus12x6', bold: null, gap: 1, space: 4, urow: 11, uth: 1 },
  { H: 16, reg: 'Lat15-Terminus16', bold: 'Lat15-TerminusBold16', gap: 1, space: 5, urow: 13, uth: 1 },
  { H: 24, reg: 'Lat15-Terminus24x12', bold: 'Lat15-TerminusBold24x12', gap: 2, space: 7, urow: 20, uth: 2 },
  { H: 32, reg: 'Lat15-Terminus32x16', bold: 'Lat15-TerminusBold32x16', gap: 2, space: 9, urow: 28, uth: 2 },
];

const faces = [], widths = [];
for (const s of SIZES) for (let bold = 0; bold < 2; bold++) {
  const smear = bold && !s.bold ? 1 : 0, font = psf(bold && s.bold ? s.bold : s.reg);
  if (font.H !== s.H) throw new Error('height ' + font.H);
  const adv = new Uint8Array(96), data = new Uint8Array(96 * s.H * font.rb);
  for (let code = 32; code < 128; code++) {
    const n = code - 32;
    if (code === 32 || code === 127) { adv[n] = s.space; continue; }
    const rows = font.rows(code);
    let all = 0; for (const r of rows) all |= r;
    if (!all) throw new Error('blank glyph ' + code);
    const left = Math.clz32(all) - 16;
    let right = 15; while (!(all & (0x8000 >> right))) right--;
    adv[n] = right - left + 1 + s.gap + smear;
    rows.forEach((r, j) => { const v = (r << left) & 0xFFFF; data[(n * s.H + j) * font.rb] = v >> 8; if (font.rb === 2) data[(n * s.H + j) * 2 + 1] = v & 255; });
  }
  widths.push(adv);
  faces.push({ s, smear, rb: font.rb, data: smear ? null : data });
}
// place them: the big ones first, each in the first bank with room
const banks = [];
for (const f of [...faces].filter((f) => f.data).sort((a, b) => b.data.length - a.data.length)) {
  let b = banks.find((b) => b.used + f.data.length <= BANK);
  if (!b) { b = { used: 0, bytes: new Uint8Array(BANK) }; banks.push(b); }
  f.bank = banks.indexOf(b); f.at = b.used; b.bytes.set(f.data, b.used); b.used += f.data.length;
}
faces.forEach((f, i) => { if (f.smear) { f.bank = faces[i - 1].bank; f.at = faces[i - 1].at; } });

mkdirSync(new URL('../build', import.meta.url), { recursive: true });
writeFileSync(new URL('../build/ffont.bin', import.meta.url), Buffer.concat(banks.map((b) => b.bytes)));
writeFileSync(new URL('../build/fwidth.bin', import.meta.url), Buffer.concat(widths));
writeFileSync(new URL('../build/ffont.inc', import.meta.url), '; made by tools/ffonts.mjs. A face: height, bytes a row, smeared, command bank, address as slot 1 shows it, bytes a letter,\n; underline row, its thickness, the italic lean left of the pen\n' +
  faces.map((f) => `        db ${f.s.H}, ${f.rb}, ${f.smear}, ${FBANK0 + f.bank}\n        dw $${(0x2000 + f.at).toString(16)}\n        db ${f.s.H * f.rb}, ${f.s.urow}, ${f.s.uth}, ${f.s.H >> 4}`).join('\n') + '\n');
console.log('fonts', banks.length, 'banks,', banks.map((b) => b.used).join(' + '), 'bytes');

// ---- the serif, sans and typewriter faces (fonts/adobe, docs/API16.md): X11 BDF bitmaps, a face over as many banks as
// it takes. Each face: a head (96 advances, then 95 records of 8 bytes: the rows' command bank, address as slot 1 shows
// it (word), the ink's left from the pen (signed), its first row, how many rows, bytes a row, the ink's width), and the
// rows of its letters. build/xfont.bin: the banks, after ffont.bin's. build/xfont.inc: the table of src/txt.asm, by
// ((typeface - 1) * 4 + size) * 2 + bold. build/xwidth.bin: 24 x 96 advances, for the tests.
const BASE = [9, 12, 19, 25];           // lines above the letters' foot, as near Terminus's as the faces allow
const PX = [11, 14, 24, 34];
function bdf(name) {
  const out = new Map();
  let code = null, dw = 0, box = null, rows = null;
  for (const l of readFileSync(new URL(`../fonts/adobe/${name}.bdf`, import.meta.url), 'latin1').split('\n')) {
    const w = l.trim().split(' ');
    if (w[0] === 'ENCODING') code = Number(w[1]);
    else if (w[0] === 'DWIDTH') dw = Number(w[1]);
    else if (w[0] === 'BBX') box = w.slice(1).map(Number);
    else if (w[0] === 'BITMAP') rows = [];
    else if (w[0] === 'ENDCHAR') { out.set(code, { dw, box, rows }); rows = null; }
    else if (rows) rows.push(w[0]);
  }
  return out;
}
const xbanks = [];
const put = (bytes) => {                // wholly inside one bank: the first with room
  let i = xbanks.findIndex((b) => b.used + bytes.length <= BANK);
  if (i < 0) { i = xbanks.length; xbanks.push({ used: 0, bytes: new Uint8Array(BANK) }); }
  const at = xbanks[i].used;
  xbanks[i].bytes.set(bytes, at); xbanks[i].used += bytes.length;
  return { bank: FBANK0 + banks.length + i, addr: 0x2000 + at, i, at };
};
const xfaces = [], xwidths = [];
for (const fam of ['tim', 'helv', 'cour']) for (let size = 0; size < 4; size++) for (let bold = 0; bold < 2; bold++) {
  const font = bdf(fam + (bold ? 'B' : 'R') + PX[size] + 'px'), H = SIZES[size].H;
  const head = new Uint8Array(96 + 95 * 8), at = put(head);
  for (let code = 32; code < 127; code++) {
    const g = font.get(code);
    if (!g) throw new Error(fam + ': no glyph ' + code);
    const [w, h, x, y] = g.box, n = code - 32, rb = Math.max(1, Math.ceil(w / 8));
    const top = BASE[size] - (y + h);
    let got = g.rows.slice(Math.max(0, -top), Math.max(0, H - top));
    let row0 = Math.max(0, top);
    const blank = (s) => /^0*$/.test(s);
    while (got.length && blank(got[0])) { got = got.slice(1); row0++; }
    while (got.length && blank(got[got.length - 1])) got = got.slice(0, -1);
    const data = new Uint8Array(got.length * rb);
    got.forEach((s, r) => { for (let i = 0; i < rb; i++) data[r * rb + i] = parseInt(s.substr(2 * i, 2) || '0', 16); });
    const d = data.length ? put(data) : { bank: FBANK0, addr: 0x2000 };
    const lsb = Math.max(-2, x);
    // src/txt.asm has 6 bytes a row
    if (lsb + w > 38 || g.dw < 1 || g.dw > 40) throw new Error('glyph too wide ' + fam + code);
    head[n] = g.dw;
    head.set([d.bank, d.addr & 255, d.addr >> 8, lsb & 255, row0, got.length, rb, w], 96 + 8 * n);
  }
  head[95] = head[0];
  xbanks[at.i].bytes.set(head, at.at);
  xwidths.push(head.slice(0, 96));
  xfaces.push(`        db ${at.bank}\n        dw $${at.addr.toString(16)}\n        db ${H}, ${SIZES[size].urow}, ${SIZES[size].uth}, ${H >> 4}`);
}
writeFileSync(new URL('../build/xfont.bin', import.meta.url), Buffer.concat(xbanks.map((b) => b.bytes)));
writeFileSync(new URL('../build/xwidth.bin', import.meta.url), Buffer.concat(xwidths));
writeFileSync(new URL('../build/xfont.inc', import.meta.url), '; made by tools/ffonts.mjs. A face: its head\'s command bank and address as slot 1 shows it, height, underline row,\n; thickness, the italic lean left of the pen\n' + xfaces.join('\n') + '\n');
console.log('faces', xbanks.length, 'banks,', xbanks.reduce((a, b) => a + b.used, 0), 'bytes');
