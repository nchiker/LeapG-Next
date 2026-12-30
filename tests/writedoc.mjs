// What tests share about Write's document: reading it out of its pages (programs/write/doc.asm) and its files
// (docs/API7.md). Attributes are given as "legacy" bytes: the font (size, bold, underline, italic), and on a return and
// at the end also the alignment in bits 5-6, which is what WRI1 kept.
import { PROGS, BANK } from './harness.mjs';

const PAGES = 0x7E00;
export function docReaders(d, S, win) {
  const page = (p) => d.memory.ram.subarray(d.peek(PAGES + 32 * win() + p) * BANK, (d.peek(PAGES + 32 * win() + p) + 1) * BANK);
  const data = (a, n) => { const at = d.peek(PROGS + 16 * win() + 2) * BANK + a - 0xC000; return d.memory.ram.subarray(at, at + n); };
  const len = () => { const x = data(S.LEN, 2); return x[0] | (x[1] << 8); };
  const pair = (i) => { const p = page(S.DOCP + (i >> 12)), o = (i & 4095) * 2; return [p[o], p[o + 1]]; };
  const legacy = (i, n, tabs) => { const [c, a] = pair(i); return c === 13 || i === n ? tabs.sty[tabs.mark[a]] | (tabs.al[a] << 5) : tabs.sty[a]; };
  const tabs = () => ({ sty: data(S.STYF, 256).slice(), mark: data(S.RMARK, 256).slice(), al: data(S.RALN, 256).slice() });
  d.text = () => { const n = len(); let s = ''; for (let i = 0; i < n; i++) s += String.fromCharCode(pair(i)[0]); return s; };
  d.attrs = () => { const n = len(), t = tabs(); return Array.from({ length: n + 1 }, (_, i) => legacy(i, n, t)); };
  d.pairAt = pair;
  d.lines = () => {
    const x = data(S.NL, 2), n = x[0] | (x[1] << 8);
    return Array.from({ length: n }, (_, i) => { const p = page(S.LINEP + (i >> 11)), o = (i & 2047) * 4, f = p[o + 2] & 0x3F; const sp = page(S.TABP)[S.TABRUL + 32 * p[o + 3] + 2];
      return { s: p[o] | (p[o + 1] << 8), size: [6, 8, 12, 16].indexOf(f * 2 / (2 + sp)), al: data(S.RALN + p[o + 3], 1)[0] }; });
  };
}

// an old file
export const wri = (s, a, page = 0) => new Uint8Array([...Buffer.from('WRI1'), page, 0, s.length & 255, s.length >> 8, ...Buffer.from(s, 'latin1'), ...a]);

// a WRI1 file's attributes as they are in memory: only a return and the end keep an alignment
export const plain = (s, a) => a.map((v, i) => (s[i] === '\r' || i === s.length ? v : v & 0x1F));

// a WRI2 file read back: {s, a: legacy bytes, page}; throws if it is not one
export function unwri(b) {
  if (!b || String.fromCharCode(...b.slice(0, 4)) !== 'WRI2') return null;
  const n = b[6] | (b[7] << 8), nsty = b[8], nrul = b[9];
  const sty = 12, rul = sty + 4 * nsty, text = rul + 32 * nrul, att = text + n;
  const hf = b[5] === 2 ? 104 : 0;              // a header and a footer at the end (length, 50 letters, a spare)
  if (b.length !== att + n + 1 + hf) return { bad: `length ${b.length}, expected ${att + n + 1 + hf}` };
  const s = Buffer.from(b.slice(text, att)).toString('latin1');
  const a = Array.from({ length: n + 1 }, (_, i) => {
    const v = b[att + i];
    if (i < n && b[text + i] !== 13) return v < nsty ? b[sty + 4 * v] : NaN;
    if (v >= nrul) return NaN;
    return b[sty + 4 * b[rul + 32 * v]] | (b[rul + 32 * v + 1] << 5);
  });
  if (!hf) return { s, a, page: b[4] };
  const str = (at) => Buffer.from(b.slice(at + 1, at + 1 + b[at])).toString('latin1');
  const breaks = [];
  for (let i = 0; i < n; i++) if (b[text + i] === 13 && b[rul + 32 * b[att + i] + 10] & 1) breaks.push(i);
  return { s, a, page: b[4], header: str(att + n + 1), footer: str(att + n + 53), breaks };
}
