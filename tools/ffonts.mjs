// The fonts of G_FTEXT (docs/PROGRAMS.md): Terminus console fonts (OFL), made proportional as tools/assets.mjs does.
// build/ffont.bin: 4 command banks of 8K, a face wholly inside one. build/fwidth.bin: 8 x 96 advances (codes 32-127),
// by face = size * 2 + bold. build/ffont.inc: the face table of src/ftext.asm.
// The first command bank they take is FBANK0 (tools/build-desk.mjs appends them after the programs').
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { gunzipSync } from 'node:zlib';

export const FBANK0 = 10;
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
