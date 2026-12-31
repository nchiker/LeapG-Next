// Write (programs/write.asm, docs/API7.md) against a model written from its header comment, and asking before a window
// closes (Write and Notepad). The model has its own layout, from build/fwidth.bin (the advances of G_FTEXT).
//   node tools/build-desk.mjs && node tests/write.mjs
// Environment: ONLY=section,...  SEED (default 1)  OPS (random operations, default 450)  ALL=1  PLANT=1.
import { execFileSync, spawnSync } from 'node:child_process';
import { readFileSync, writeFileSync, mkdirSync, rmSync, readdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { createMemoryDisk } from '../vendor/hw-core/core/storage-part.js';
import { boot, diskOf, read, ok, eq, sections, runSections, rng, root, PLANT, PROGS, BANK, MENU, MN, MX0, current, DBX, DBY, DBTY, DTX, DIY, DXS, BMAP, NBANK, POOL, sym } from './harness.mjs';
import { docReaders, wri, unwri, plain } from './writedoc.mjs';

const SEED = Number(process.env.SEED ?? 1);
const LGP = { WRITE: read('build/lgp/WRITE.LGP'), NOTEPAD: read('build/lgp/NOTEPAD.LGP'), PAINT: read('build/lgp/PAINT.LGP') };
const WIDTHS = read('build/fwidth.bin');
const SYM = `${tmpdir()}/write-test-${process.pid}.sym`;
execFileSync('sjasmplus', ['--nologo', '--msg=none', '-Isrc', '-Iprograms', `-DOUT="${SYM}.bin"`, `--sym=${SYM}`, 'programs/write.asm'], { cwd: root });
const S = Object.fromEntries(readFileSync(SYM, 'utf8').split('\n').map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((m) => [m[1], parseInt(m[2], 16) & 0xFFFF]));
rmSync(SYM); rmSync(SYM + '.bin', { force: true });

const planted = new Set();
const plant = () => PLANT && !planted.has(current()) && !!planted.add(current());
const must = (got, want, what) => eq(got, plant() ? [want, 'planted'] : want, what);

const TX = 12, TY = 35, UNITS = [6, 8, 12, 16], MAX = 32000, B = 4, U = 8, I = 16;
const adv = (c, a) => { const n = c.charCodeAt(0); return c === '\r' ? 0 : WIDTHS[((a & 3) * 2 + ((a >> 2) & 1)) * 96 + (n >= 32 && n < 127 ? n - 32 : 0)]; };

// ---- the model ----------------------------------------------------------------------------------------------------
// s: the text (returns \r); a: an attribute for every character and one for the end
class Model {
  constructor() { this.reset(); this.page = 0; this.clip = ''; this.clipStyles = null; }
  reset() { this.s = ''; this.a = [1]; this.cur = 0; this.anch = 0; this.selon = false; this.sty = 1; this.top = 0; this.undo = null; this.dirty = false; this.goal = null; }
  set(text, attrs) { this.reset(); this.s = text; this.a = attrs ?? Array(text.length + 1).fill(1); this.setCursty(); }
  range() { return this.selon && this.anch !== this.cur ? [Math.min(this.anch, this.cur), Math.max(this.anch, this.cur)] : null; }
  term(p) { const i = this.s.indexOf('\r', p); return i < 0 ? this.s.length : i; }
  pstart(p) { return p ? this.s.lastIndexOf('\r', p - 1) + 1 : 0; }
  alignAt(p) { const v = this.a[this.term(p)] & 0x60; return v; }
  setCursty() { const p = this.cur; this.sty = this.a[p && this.s[p - 1] !== '\r' ? p - 1 : p] & 0x1F; }
  lines(maxw) {
    const { s, a } = this, out = [];
    let at = 0;
    for (;;) {
      let room = maxw, i = at, size = 0, space = 0, spaceSize = 0, end = null;
      const grow = (j) => { size = Math.max(size, a[j] & 3); };
      for (;;) {
        if (i === s.length) { if (i === at) grow(i); end = i; break; }
        const c = s[i];
        if (c === '\r') { if (i === at) grow(i); end = i + 1; break; }
        const w = adv(c, a[i]);
        if (c === ' ') { room = Math.max(0, room - w); grow(i); i++; space = i; spaceSize = size; continue; }
        if (w <= room) { room -= w; grow(i); i++; continue; }
        if (space) { end = space; size = spaceSize; break; }
        if (i > at) { end = i; break; }
        room = 0; grow(i); i++;
      }
      out.push({ s: at, size, al: (this.alignAt(at) >> 5) });
      if (end === s.length && s[end - 1] !== '\r') break;
      if (end === s.length && at === end) break;
      at = end;
    }
    return out;
  }
}

// ---- the machine with Write in it ---------------------------------------------------------------------------------
const SIGNS = { '.': 'm', ',': 'n', '!': '1', "'": '7', '?': 'c', ':': 'z', ';': 'o', '(': '8', ')': '9', '-': 'j', '+': 'k', '=': 'l', '@': '2', '#': '3', '"': 'p', '/': 'v', '*': 'b' };
const NK = { left: 0, right: 1, up: 2, down: 3, del: 10, pgup: 12, pgdn: 13, ctrl: 17, bslash: 22 };

const OPT = {};                                   // a test's own disk
function open({ files = {}, programs = ['WRITE'], seed = SEED } = {}) {
  const disk = OPT.disk ?? diskOf(Object.fromEntries(programs.map((n) => [n, LGP[n]])));
  for (const [n, b] of Object.entries(files)) disk.put(n, b);
  const d = boot(disk, { seed });
  const w = d.load(programs, { keepList: true });
  d.w = w[programs.at(-1)]; d.ws = w; d.disk = disk;
  d.m.added.mouse.plug(); d.run(3); d.settle();
  const at = (a, n = d.w) => d.peek(PROGS + 16 * n + (a < 0xC000 ? (a - 0x8000) >> 13 : 2)) * BANK + (a & 0x1FFF);
  d.mem = (a, n = 1) => Array.from(d.memory.ram.slice(at(a), at(a) + n));
  d.b = (a) => d.memory.ram[at(a)];
  d.wd = (a) => d.b(a) | (d.b(a + 1) << 8);
  d.g = () => d.geom(d.w);
  docReaders(d, S, () => d.w);
  d.clickIn = (x, y) => { const g = d.g(); d.click(g.x + x, 2 * (g.y + y) + 1); };
  const nk = d.nk;
  d.nkPress = (n, { caps = false, ctrl = false } = {}) => {
    if (caps) d.down(['^']);
    if (ctrl) nk[NK.ctrl >> 3] |= 1 << (NK.ctrl & 7);
    nk[n >> 3] |= 1 << (n & 7); d.turn(); nk[n >> 3] &= ~(1 << (n & 7));
    if (ctrl) nk[NK.ctrl >> 3] &= ~(1 << (NK.ctrl & 7));
    if (caps) d.up(['^']);
    d.settle();
  };
  d.ctrl = (c) => { nk[2] |= 2; d.press([c]); nk[2] &= ~2; d.settle(); };
  d.chr = (c) => {
    if (c === '\r') d.press(['\n'], 1);
    else if (c === '\\') d.nkPress(NK.bslash);
    else if (SIGNS[c]) d.press(['$', SIGNS[c]], 1);
    else if (c >= 'A' && c <= 'Z') d.press(['^', c.toLowerCase()], 1);
    else d.press([c], 1);
  };
  d.str = (s) => { for (const c of s) d.chr(c); };
  d.esc = () => d.press(['^', ' ']);
  d.menu = () => d.peek(MENU) - 1;
  d.pick = (title, row) => {                       // title: 0 Leap, 1 File ...
    const tx = d.peek16(0x6D03 + 2 * title);
    d.warp(tx + 6, 7); d.buttonDown(); d.buttonUp();
    d.warp(d.peek16(MX0) + 20, 2 * (10 + 8 * row) + 7); d.turn(); d.buttonDown(); d.buttonUp();
  };
  d.closeBox = (n = d.w) => { const g = d.geom(n); d.click(g.x + 20, 2 * (g.y + 6)); };
  d.isOpen = (n = d.w) => d.order().includes(n);
  return d;
}

// a Write with its model
function writer(opts = {}) {
  const d = open(opts), m = new Model();
  const maxw = () => Math.max(32, Math.min(d.g().w - 30, d.b(S.PAGE) ? 451 : 468));
  const area = () => Math.max(6, d.g().h - 46);
  const lines = () => m.lines(maxw());
  const lineOf = (ls, p) => { let l = ls.length - 1; while (ls[l].s > p) l--; return l; };
  const count = (ls, l) => { const e = l + 1 < ls.length ? ls[l + 1].s : m.s.length; return e - ls[l].s - (m.s[e - 1] === '\r' && e > ls[l].s ? 1 : 0); };
  const width = (a, b) => { let w = 0; for (let i = a; i < b; i++) w += adv(m.s[i], m.a[i]); return w; };
  const x0 = (ls, l) => {
    if (!ls[l].al) return 0;
    let n = count(ls, l);
    while (n && m.s[ls[l].s + n - 1] === ' ') n--;
    const free = Math.max(0, maxw() - width(ls[l].s, ls[l].s + n));
    return ls[l].al === 1 ? free >> 1 : free;
  };
  const xOf = (ls, l, p) => x0(ls, l) + width(ls[l].s, p);
  const posAt = (ls, l, x) => {
    x = Math.max(0, x - x0(ls, l));
    let n = count(ls, l);
    if (l + 1 < ls.length && m.s[ls[l].s + n] !== '\r' && n) n--;
    let p = ls[l].s;
    for (; n; n--, p++) { const w = adv(m.s[p], m.a[p]); if (x < w >> 1) break; x = Math.max(0, x - w); }
    return p;
  };
  const fit = (ls, l) => { let sum = UNITS[ls[l].size]; while (l && sum + UNITS[ls[l - 1].size] <= area()) sum += UNITS[ls[--l].size]; return l; };
  const rowsFrom = (ls, top) => { let y = 0, n = 0; for (let l = top; l < ls.length; l++, n++) { y += UNITS[ls[l].size]; if (n && y > area()) break; } return n; };
  const visible = () => { const ls = lines(), cl = lineOf(ls, m.cur); if (cl < m.top) m.top = cl; else m.top = Math.max(m.top, fit(ls, cl)); };
  const clampTop = () => { const ls = lines(); if (m.top > ls.length - 1) { m.top = 0; visible(); } };

  // ---- edits
  // Undo keeps what went (text and styles) and how much came: taking it back is that edit reversed
  const edit = (pos, del, str, attrs, kind) => {
    if (m.s.length - del + str.length > MAX) return false;
    const u = m.undo;
    if (kind === 1 && u && u.kind === 1 && !del && u.pos + u.ins === pos) u.ins++;
    else if (kind === 2 && u && u.kind === 2 && pos + 1 === u.pos) { u.pos = pos; u.text = m.s[pos] + u.text; u.attrs.unshift(m.a[pos]); }
    else m.undo = { kind, pos, ins: str.length, text: m.s.slice(pos, pos + del), attrs: m.a.slice(pos, pos + del) };
    m.s = m.s.slice(0, pos) + str + m.s.slice(pos + del);
    m.a.splice(pos, del, ...attrs);
    m.cur = pos + str.length; m.selon = false; m.goal = null; m.dirty = true;
    visible();
    return true;
  };
  const type = (c) => {
    const r = m.range();
    if (r) m.sty = m.a[r[0]] & 0x1F;
    const [pos, del] = r ? [r[0], r[1] - r[0]] : [m.cur, 0];
    edit(pos, del, c, [c === '\r' ? m.sty | m.alignAt(pos) : m.sty], 1);
    d.chr(c);
  };
  const str = (s) => { for (const c of s) type(c); };
  const back = () => {
    const r = m.range();
    if (r) { edit(r[0], r[1] - r[0], '', [], 3); m.setCursty(); } else if (m.cur) { edit(m.cur - 1, 1, '', [], 2); m.setCursty(); }
    d.nkPress(NK.del);
  };
  const endrun = () => { if (m.undo && m.undo.kind !== 4) m.undo.kind = 3; };
  const move = (k, { caps = false, ctrl = false } = {}) => {
    const ls = lines(), cl = lineOf(ls, m.cur), r = m.range();
    let to = null, goal = false;
    if (caps) { if (!m.selon) { m.anch = m.cur; m.selon = true; } } else m.selon = false;
    if (!caps && r && !ctrl && (k === 'left' || k === 'right')) to = k === 'left' ? r[0] : r[1];
    else if (ctrl && k === 'left') to = ls[cl].s;
    else if (ctrl && k === 'right') to = posAt(ls, cl, 32000);
    else if (k === 'left') to = Math.max(0, m.cur - 1);
    else if (k === 'right') to = Math.min(m.s.length, m.cur + 1);
    else {
      goal = true;
      if (m.goal === null) m.goal = xOf(ls, cl, m.cur);
      const by = k.startsWith('pg') ? Math.max(1, rowsFrom(ls, m.top) - 1) : 1, up = k === 'up' || k === 'pgup';
      let l = up ? cl - by : cl + by;
      if (!up && l >= ls.length) { if (cl === ls.length - 1) { to = m.s.length; goal = false; } else l = ls.length - 1; }
      if (up && l < 0) { if (!cl) { to = 0; goal = false; } else l = 0; }
      if (to === null) to = posAt(ls, l, m.goal);
    }
    m.cur = to;
    if (!goal) m.goal = null;
    endrun(); m.setCursty(); visible();
    d.nkPress(NK[k], { caps, ctrl });
  };
  const moveTo = (p, caps = false) => {             // by the arrows, from the start
    while (m.cur > p) move('left', { caps });
    while (m.cur < p) move('right', { caps });
  };
  const select = (a, b) => { d.esc(); m.selon = false; moveTo(a); moveTo(b, true); };
  const escape = () => { m.selon = false; d.esc(); };
  const all = () => { m.anch = 0; m.cur = m.s.length; m.selon = true; visible(); d.ctrl('a'); };
  const effective = () => {
    const r = m.range();
    if (!r) return { sty: m.sty | m.alignAt(m.cur), mixed: false };
    const part = m.a.slice(r[0], r[1]), bits = part.reduce((x, y) => x & y, 0x1C);
    return { sty: (part[0] & 3) | bits | m.alignAt(r[0]), mixed: part.some((x) => (x & 3) !== (part[0] & 3)) };
  };
  const attrUndo = (pos, n) => { m.undo = { kind: 4, pos, attrs: m.a.slice(pos, pos + n) }; };
  const setStyle = (keep, put) => {
    const r = m.range();
    if (r) {
      attrUndo(r[0], r[1] - r[0]);
      for (let i = r[0]; i < r[1]; i++) m.a[i] = (m.a[i] & keep) | put;
      m.goal = null; m.dirty = true; visible();
    } else {
      m.sty = (m.sty & keep) | put;
      if (m.pstart(m.cur) === m.cur && m.term(m.cur) === m.cur) {
        const v = m.sty | (m.a[m.cur] & 0x60);
        if (v !== m.a[m.cur]) { m.a[m.cur] = v; m.goal = null; m.dirty = true; visible(); }
      }
    }
  };
  const toggle = (bit) => setStyle(0xFF & ~bit, effective().sty & bit ? 0 : bit);
  const bold = () => { toggle(B); d.ctrl('b'); };
  const italic = () => { toggle(I); d.ctrl('i'); };
  const underline = () => { toggle(U); d.ctrl('u'); };
  const sizeKey = (by) => { const now = effective().sty & 3, to = now + by; if (to >= 0 && to <= 3) setStyle(0xFC, to); d.ctrl(by > 0 ? 'g' : 'k'); };
  const align = (v) => {
    const r = m.range() ?? [m.cur, m.cur];
    const first = m.pstart(r[0]), last = m.term(r[1]);
    attrUndo(first, last - first + 1);
    for (let p = first; ; p = m.term(p) + 1) { const t = m.term(p); m.a[t] = (m.a[t] & 0x9F) | v; if (t >= last) break; }
    m.goal = null; m.dirty = true; visible();
    d.ctrl(v === 0 ? 'l' : v === 0x20 ? 'e' : 'r');
  };
  const copy = () => {
    const r = m.range();
    if (r) { m.clip = m.s.slice(...r); m.clipStyles = m.a.slice(...r); }
    d.ctrl('c');
  };
  const cut = () => {
    const r = m.range();
    if (r) { m.clip = m.s.slice(...r); m.clipStyles = m.a.slice(...r); edit(r[0], r[1] - r[0], '', [], 3); m.setCursty(); }
    d.ctrl('x');
  };
  const paste = () => {
    if (m.clip) {
      const r = m.range();
      const [pos, del] = r ? [r[0], r[1] - r[0]] : [m.cur, 0];
      const gone = { text: m.s.slice(pos, pos + del), attrs: m.a.slice(pos, pos + del) };
      if (r) { m.s = m.s.slice(0, pos) + m.s.slice(pos + del); m.a.splice(pos, del); m.selon = false; m.cur = pos; visible(); m.setCursty(); }
      const text = m.clip.slice(0, MAX - m.s.length), cr = m.sty | m.alignAt(pos);
      const attrs = m.clipStyles && text === m.clip ? m.clipStyles : [...text].map((c) => (c === '\r' ? cr : m.sty));
      m.s = m.s.slice(0, pos) + text + m.s.slice(pos);
      m.a.splice(pos, 0, ...attrs);
      m.undo = { kind: 3, pos, ins: text.length, ...gone };
      m.cur = pos + text.length; m.selon = false; m.goal = null; m.dirty = true;
      m.setCursty(); visible();
    }
    d.ctrl('v');
  };
  const undo = () => {
    const u = m.undo;
    if (u) {
      if (u.kind === 4) m.a.splice(u.pos, u.attrs.length, ...u.attrs);
      else { m.s = m.s.slice(0, u.pos) + u.text + m.s.slice(u.pos + u.ins); m.a.splice(u.pos, u.ins, ...u.attrs); m.cur = u.pos + u.text.length; m.selon = false; }
      m.undo = null; m.dirty = true; m.goal = null;
      visible(); m.setCursty();
    }
    d.ctrl('z');
  };
  // ---- the pointer: a click on row r (from the top) at x in the text
  const rowY = (ls, r) => { let y = TY; for (let l = m.top; l < m.top + r; l++) y += UNITS[ls[l].size]; return y; };
  let lastClick = -1;
  const click = (r, x, { caps = false } = {}) => {
    const ls = lines(), l = Math.min(m.top + r, ls.length - 1), p = posAt(ls, l, x), y = rowY(ls, r) + 2;
    endrun(); m.goal = null;
    if (caps) { if (!m.selon) m.anch = m.cur; m.cur = p; m.selon = true; lastClick = -1; }
    else { m.cur = p; m.anch = p; m.selon = true; lastClick = p; }
    m.setCursty();
    if (caps) d.down(['^']);
    d.run(50); d.settle();                            // not a second click
    d.clickIn(TX + x, y);
    if (caps) d.up(['^']);
    d.settle();
  };

  // ---- checks
  const LINES = () => d.lines();
  const flagOf = (name) => d.b(S[name]);
  let n = 0;
  const counted = () => { for (let i = 0; i < 100 && (d.b(S.WDIRTY) || d.b(S.WWAIT) || d.wd(S.WPOS) !== 0xFFFF); i++) d.turn(); d.settle(); };
  const check = (what, { paint = true } = {}) => {
    const len = d.wd(S.LEN);
    counted();                                        // the words are counted when typing pauses
    let fine = must(d.text(), m.s, `${what}: the text`);
    fine = must(d.attrs(), m.a, `${what}: the styles`) && fine;

    fine = must(d.wd(S.WORDS), m.s.split(/[\x00-\x20]+/).filter(Boolean).length, `${what}: the words`) && fine;
    fine = must(d.wd(S.CUR), m.cur, `${what}: the caret`) && fine;
    fine = must(!!d.b(S.DIRTY), m.dirty, `${what}: changed or not`) && fine;
    const r = m.range(), mr = d.b(S.SELON) && d.wd(S.ANCH) !== d.wd(S.CUR) ? [Math.min(d.wd(S.ANCH), d.wd(S.CUR)), Math.max(d.wd(S.ANCH), d.wd(S.CUR))] : null;
    fine = must(mr, r, `${what}: the selection`) && fine;
    const ls = lines();
    fine = must(LINES(), ls, `${what}: the lines`) && fine;
    fine = must(d.wd(S.TOP), m.top, `${what}: the first line shown`) && fine;
    if (!d.b(S.MODE)) {
      const e = effective();
      const ticks = { f_bold: !!(e.sty & B), f_ital: !!(e.sty & I), f_uline: !!(e.sty & U), f_left: !(e.sty & 0x60), f_centre: (e.sty & 0x60) === 0x20, f_right: (e.sty & 0x60) === 0x40,
        f_s0: !e.mixed && !(e.sty & 3), f_s1: !e.mixed && (e.sty & 3) === 1, f_s2: !e.mixed && (e.sty & 3) === 2, f_s3: !e.mixed && (e.sty & 3) === 3 };
      fine = must(Object.keys(ticks).filter((k) => flagOf(k) & 2), Object.keys(ticks).filter((k) => ticks[k]), `${what}: ticks in the menus`) && fine;
    }
    if (fine && paint) d.paintOk(`${what}: after "${m.s.slice(Math.max(0, m.cur - 30), m.cur).replace(/\r/g, '|')}"`);
    n++;
    return fine;
  };
  return { d, m, lines, lineOf, count, width, x0, xOf, posAt, rowsFrom, maxw, area, visible, clampTop, type, str, back, move, moveTo, select, escape, all, bold, italic, underline, sizeKey, align, copy, cut, paste, undo, click, check, effective, endrun };
}

// ---- sections -----------------------------------------------------------------------------------------------------
sections.typing = () => {
  const w = writer();
  w.check('empty');
  must(w.d.title(w.d.w), 'Untitled', 'the title');
  w.type('H'); w.check('a letter');
  must(w.d.title(w.d.w), 'Untitled *', 'changed');
  w.str('ello, World! (1-2) "q" \\ a@b'); w.check('signs');
  w.str('\rThe quick brown fox jumps over the lazy dog and keeps on running until the line wraps, twice over, as it should. '); w.check('wrapped');
  ok(w.lines().length >= 3, 'it did wrap');
  w.str('supercalifragilisticexpialidocioussupercalifragilisticexpialidocioussupercalifragilisticexpialidocious'); w.check('a word wider than the line');
  for (let i = 0; i < 30; i++) { w.back(); if (i % 10 === 9) w.check('deleting'); }
  w.str('\r\r'); w.check('empty lines');
  w.back(); w.back(); w.back(); w.check('deleted back over them');
};

sections.styles = () => {
  const w = writer(), { d } = w;
  w.sizeKey(1); w.sizeKey(1); w.bold(); w.align(0x20); w.str('Title\r'); w.check('huge, bold, centred');
  w.bold(); w.sizeKey(-1); w.italic(); w.str('under it\r'); w.check('large italic');
  w.italic(); w.sizeKey(-1); w.align(0); w.str('plain ');
  w.bold(); w.str('bold '); w.bold(); w.underline(); w.str('under '); w.underline(); w.sizeKey(-1); w.str('small '); w.sizeKey(1); w.sizeKey(1); w.str('LARGE '); w.sizeKey(-1);
  w.str('and the rest of a paragraph that wraps onto more than one line of the window'); w.check('mixed');
  w.str('\r'); w.align(0x40); w.str('to the right'); w.check('right');
  d.esc();
  w.select(6, 14); w.check('selected');
  w.bold(); w.check('bold over a selection'); w.bold(); w.check('and off');
  w.italic(); w.underline(); w.check('two more'); w.undo(); w.check('undo of the underline');
  w.sizeKey(1); w.check('bigger'); w.sizeKey(1); w.sizeKey(1); w.sizeKey(1); w.check('as big as it gets');
  w.undo(); w.check('undo');
  w.select(2, 30); w.align(0x40); w.check('two paragraphs to the right'); w.align(0x20); w.check('centred'); w.undo(); w.check('undo alignment');
  w.all(); w.check('all'); w.sizeKey(-1); w.check('all smaller');
  // over a selection, typing takes its first letter's style
  w.select(0, 3); w.type('X'); w.check('typed over');
  // a size on an empty line makes it that high at once
  w.escape(); while (w.m.cur < w.m.s.length) w.move('down');
  w.move('right', { ctrl: true }); w.str('\r'); w.sizeKey(1); w.check('an empty line made bigger'); w.sizeKey(1); w.check('and again');
  // the menus and the toolbar do the same as the keys
  d.pick(3, 0); w.m.sty ^= B; { const v = w.m.sty | (w.m.a[w.m.cur] & 0x60); w.m.a[w.m.cur] = v; } w.check('Style > Bold');
  d.clickIn(150, 17); w.m.sty ^= U; w.m.a[w.m.cur] = w.m.sty | (w.m.a[w.m.cur] & 0x60); w.check('the U button');
  d.clickIn(60, 17); w.m.sty = (w.m.sty & 0xFC) | 2; w.m.a[w.m.cur] = w.m.sty | (w.m.a[w.m.cur] & 0x60); w.check('the 24 button');
  d.clickIn(200, 17); w.m.undo = { kind: 4, pos: w.m.cur, attrs: [w.m.a[w.m.cur]] }; w.m.a[w.m.cur] = (w.m.a[w.m.cur] & 0x9F) | 0x20; w.visible(); w.check('the centre button');
};

sections.random = () => {
  const w = writer(), { d, m } = w, r = rng(SEED);
  const words = ['a', 'to', 'the', 'Leap', 'write', 'window', 'processor', 'MMMMMM', 'il', 'x', 'extraordinarily'];
  const OPS = Number(process.env.OPS ?? 450);
  let fails = 0;
  const done = (what, i) => { if (fails < 3 && !w.check(`op ${i} ${what}`, { paint: i % 3 === 0 })) fails++; };
  for (let i = 0; i < OPS && fails < 3; i++) {
    const k = r.rnd(0, 99);
    if (k < 28) { const s = r.pick(words) + r.pick([' ', ' ', '. ', ', ', '']); w.str(s.slice(0, r.rnd(1, s.length))); done('typed', i); }
    else if (k < 33) { w.type('\r'); done('return', i); }
    else if (k < 40) { for (let j = r.rnd(1, 5); j; j--) w.back(); done('delete', i); }
    else if (k < 52) { const key = r.pick(['left', 'right', 'up', 'down', 'up', 'down', 'pgup', 'pgdn']); const caps = r.rnd(0, 2) === 0; const ctrl = (key === 'left' || key === 'right') && r.rnd(0, 3) === 0; for (let j = r.rnd(1, 3); j; j--) w.move(key, { caps, ctrl }); done(`${caps ? 'caps ' : ''}${ctrl ? 'ctrl ' : ''}${key}`, i); }
    else if (k < 62) { const rows = w.rowsFrom(w.lines(), m.top); w.click(r.rnd(0, rows - 1), r.rnd(0, w.maxw() - 1), { caps: r.rnd(0, 3) === 0 }); done('click', i); }
    else if (k < 68) { r.pick([w.bold, w.italic, w.underline])(); done('style', i); }
    else if (k < 73) { w.sizeKey(r.pick([1, -1])); done('size', i); }
    else if (k < 77) { w.align(r.pick([0, 0x20, 0x40])); done('align', i); }
    else if (k < 81) { w.copy(); done('copy', i); }
    else if (k < 84) { w.cut(); done('cut', i); }
    else if (k < 90) { if (m.s.length + m.clip.length < 1500) { w.paste(); done('paste', i); } }
    else if (k < 96) { w.undo(); done('undo', i); }
    else if (k < 97) { w.all(); done('all', i); }
    else if (k < 98) { w.escape(); done('escape', i); }
    else if (m.s.length > 900) { w.all(); w.back(); done('emptied', i); }
  }
  w.check('at the end');
  console.log(`     write: ${m.s.length} characters and ${w.lines().length} lines at the end`);
};

const textOf = (n) => Array.from({ length: n }, (_, i) => (i % 61 === 60 ? '\r' : i % 7 === 6 ? ' ' : 'abcdefghij'[i % 10])).join('');
const load = (w, name) => {                        // Open, the name typed; a .TXT is under "All files"
  w.d.ctrl('o');
  if (!name.endsWith('.wri')) w.d.dlgClick(0);                  // (All files)
  for (const c of name.toLowerCase()) w.d.chr(c);
  w.d.press(['\n']); w.d.settle(); w.d.settle();
};
// what failed is said in a box too: it is up, painted right, and Enter puts it away
const alert = (w, what) => { const { d } = w; d.settle(); must([d.b(S.MODE), d.dlg().state], [5, 3], what + ': said in a box'); d.paintOk(what + ': the box'); d.press(['\n']); d.settle(); must(d.b(S.MODE), 0, what + ': OK'); };
const msg = (d) => { const a = d.wd(S.MSG); if (!a) return ''; let s = ''; for (let i = 0; i < 60; i++) { const c = d.b(a + i); if (!c) break; s += String.fromCharCode(c); } return s; };

sections.scroll = () => {
  const s = textOf(1500), attrs = Array.from({ length: s.length + 1 }, (_, i) => [1, 1, 1, 0, 2, 1, 3, 1][Math.floor(i / 61) % 8] | (Math.floor(i / 61) % 5 === 2 ? 0x20 : 0));
  const w = writer({ files: { 'LONG.WRI': wri(s, attrs) } }), { d, m } = w;
  load(w, 'long.wri');
  m.set(s, plain(s, attrs));
  w.check('a long document opened');
  must(d.title(d.w), 'LONG.WRI', 'the title');
  for (let i = 0; i < 6; i++) { w.move('pgdn'); w.check('page down'); }
  for (let i = 0; i < 3; i++) { w.move('pgup'); w.check('page up'); }
  for (let i = 0; i < 14; i++) w.move('down');
  w.check('down past the foot');
  // the scroll bar
  const g = d.g(), bar = (u) => d.clickIn(g.w - 8, u), ls = w.lines();
  const lasttop = () => { let l = ls.length - 1, sum = UNITS[ls[l].size]; while (l && sum + UNITS[ls[l - 1].size] <= w.area()) sum += UNITS[ls[--l].size]; return l; };
  bar(TY + 1); m.top = 0; w.check('the top of the bar');
  bar(TY + w.area() - 1); m.top = lasttop(); w.check('the foot of the bar');
  bar(TY + (w.area() >> 1)); const half = m.top = d.wd(S.TOP); ok(half > 0 && half < lasttop(), 'the middle of the bar'); w.check('the middle');
  // dragging a selection below the text scrolls on
  m.top = 0; bar(TY + 1); w.check('top again');
  w.click(1, 30);
  const from = m.cur, gg = d.g();
  d.run(50); d.settle();
  d.warp(gg.x + TX + 30, 2 * (gg.y + TY + 10)); d.buttonDown(); d.warp(gg.x + TX + 80, 2 * (gg.y + gg.h - 4));
  for (let i = 0; i < 12; i++) d.turn();
  d.buttonUp();
  ok(d.wd(S.TOP) > 5 && d.wd(S.CUR) > from && d.b(S.SELON) === 1, `dragged down: top ${d.wd(S.TOP)}, caret ${d.wd(S.CUR)}`);
  d.paintOk('after the drag');
  // the window made narrower and shorter: wrapped and painted again
  d.pick(0, 0); d.esc();
  d.press(['x']);                                   // (Write takes every key: x is a letter)
  m.anch = d.wd(S.ANCH); m.cur = d.wd(S.CUR);
};

sections.resize = () => {
  const w = writer(), { d, m } = w;
  w.str('A paragraph that is long enough to need wrapping again when the window changes its size, and then some more of it.\r');
  w.align(0x20); w.str('centred, this one, and also long enough that a narrow window breaks it in two or three places');
  w.check('before');
  const grip = () => { const g = d.g(); return [g.x + g.w - 5, 2 * (g.y + g.h) - 4]; };
  for (const [dx, dy] of [[-200, -100], [-100, 0], [150, 60], [200, 40]]) {
    const [x, y] = grip();
    d.drag(x, y, x + dx, y + dy); d.settle();
    w.clampTop(); w.visible(); w.check(`sized ${d.g().w} x ${d.g().h}`);
  }
  ok(d.g().w > 300, 'the window is wide again');
  w.str(' and still typing'); w.check('typing after');
};

sections.files = () => {
  const w = writer({ files: { 'NOTE.TXT': Buffer.from('one two\r\nthree\r\n\tfour'), 'BAD.WRI': Buffer.from('nonsense in here'), 'BIG.TXT': Buffer.from(textOf(32100)), 'FULL.TXT': Buffer.from(textOf(32000)), 'LINES.TXT': Buffer.from('x\n'.repeat(7000)) } });
  const { d, m } = w, disk = d.disk;
  w.sizeKey(1); w.str('Head\r'); w.sizeKey(-1); w.italic(); w.str('body text'); w.italic(); w.align(0x40);
  d.ctrl('s'); must(d.b(S.MODE), 1, 'Save with no name asks'); d.paintOk('the Save As list');
  d.press(['\n']); m.dirty = false; m.undo = null;
  w.check('saved'); must(d.title(d.w), 'DOC.WRI', 'the title after saving'); must(msg(d), 'Saved', 'said');
  must(unwri(disk.get('DOC.WRI')), { s: m.s, a: m.a, page: 0 }, 'DOC.WRI (WRI2)');
  d.ctrl('n'); m.reset(); w.check('New');
  // the name offered to a new text is not its own: an existing DOC.WRI is asked about
  d.chr('q'); d.ctrl('s'); d.press(['\n']); d.settle(); must(d.b(S.MODE), 1, 'still asking');
  must(unwri(disk.get('DOC.WRI')).s.slice(0, 4), 'Head', 'DOC.WRI untouched');
  d.esc(); d.esc(); d.settle(); d.ctrl('n'); d.arm(); d.press(['d']); d.settle(); m.reset(); w.check('New again');
  load(w, 'doc.wri'); m.set('Head\rbody text', [2, 2, 2, 2, 2, ...Array(9).fill(1 | I)].map((v, i) => (i === 14 ? v | 0x40 : v)));
  m.a = unwri(disk.get('DOC.WRI')).a; m.setCursty(); w.check('opened again');
  // a .TXT: plain, its line ends kept
  load(w, 'note.txt'); m.set('one two\rthree\r\tfour'); w.check('a text file');
  w.str('Z'); d.ctrl('s'); m.dirty = false; m.undo.kind = m.undo.kind; w.check('saved as text');
  must(String.fromCharCode(...disk.get('NOTE.TXT')), 'Zone two\r\nthree\r\n\tfour', 'NOTE.TXT, CR LF and the tab kept');
  // styled now: Save offers NAME.WRI
  w.all(); w.bold(); d.ctrl('s'); must(d.b(S.MODE), 1, 'a styled .TXT asks for a name');
  must(String.fromCharCode(...d.mem(S.FD_NAME, 8)), 'NOTE.WRI', 'the name offered');
  d.press(['\n']); m.dirty = false; m.undo = null; w.check('saved as Write');
  must(unwri(disk.get('NOTE.WRI')), { s: m.s, a: m.a, page: 0 }, 'NOTE.WRI');
  // typed .TXT for a styled text: written, and it says the styles are not there
  d.ctrl('s'); w.check('Save again', { paint: false });
  d.pick(1, 3); must(d.b(S.MODE), 1, 'Save As'); for (const c of 'p.txt') d.chr(c); d.press(['\n']); d.settle();
  must(msg(d), 'Saved as text: styles not kept', 'said'); alert(w, 'styles not kept'); m.undo = null; m.dirty = true;
  w.check('still changed'); must(String.fromCharCode(...disk.get('P.TXT')), m.s.replace(/\r/g, '\r\n'), 'P.TXT');
  d.ctrl('n'); must(d.b(S.MODE), 2, 'asked before New'); d.arm(); d.press(['d']); d.settle(); m.reset(); w.check('not saved, new');
  load(w, 'bad.wri'); must(msg(d), 'Not a Write file', 'a bad file'); alert(w, 'a bad file');
  load(w, 'big.txt'); must(msg(d), 'Too big to open', 'a big one'); alert(w, 'a big one');
  load(w, 'full.txt'); m.set(textOf(32000)); w.check('32000 characters open', { paint: false }); d.paintOk('a full document');
  d.chr('y'); w.check('full: a letter is refused', { paint: false }); must(msg(d), 'The text is full (32000)', 'said');
  d.ctrl('a'); d.ctrl('c'); must(msg(d), 'Too big to copy (4096)', 'more than the clipboard holds'); d.press(['^', ' ']); d.ctrl('v'); must(d.wd(S.LEN), 32000, 'a paste into a full text adds nothing'); d.paintOk('after it');
  d.ctrl('a'); d.ctrl('b'); must([msg(d), d.attrs().slice(0, -1).findIndex((v) => !(v & B))], ['', -1], 'bold over everything'); d.paintOk('all bold'); d.ctrl('z'); must(d.attrs().findIndex((v) => v !== 1), -1, 'and undone');
  d.ctrl('n'); d.arm(); d.press(['d']); d.settle(); m.reset();
  load(w, 'lines.txt'); must(d.wd(S.NL), 6144, 'more lines than it holds'); d.paintOk('the first of them');
  d.ctrl('n'); m.reset(); w.check('New after that');
  // no card, a locked card
  w.str('k'); disk.setMedia(false); d.ctrl('s'); must(d.b(S.MODE), 1, 'Save As with no card'); d.press(['\n']); must(d.b(S.MODE), 1, 'the list stays, saying why'); d.paintOk('no card'); d.esc(); d.settle();
  disk.setMedia(true); disk.setReadOnly(true); d.ctrl('s'); d.press(['\n']); d.settle(); d.dlgClick(1); d.settle(); must(msg(d), 'Not saved: card full or locked', 'locked'); alert(w, 'locked'); d.ctrl('p'); d.press(['\n']); d.settle(); must(msg(d), 'Not printed: card full or locked', 'print, locked'); alert(w, 'print, locked'); d.paintOk('after the failures');
  disk.setReadOnly(false); d.ctrl('s'); d.press(['\n']); d.settle(); d.dlgClick(1); d.settle(); must(unwri(disk.get('DOC.WRI')).s.slice(0, 1), 'k', 'and then it saves');
};

// the PostScript read back: its pages, each a list of runs where they stand (points; x from the margin, y from the top)
export function parsePs(text) {
  if (!text.startsWith('%!PS') || !text.endsWith('%%EOF\n')) return null;
  const body = text.slice(text.indexOf('grestore}def\n') + 13, -'%%EOF\n'.length).replace(/\\\n/g, '');
  const out = [];
  let page = [];
  for (const line of body.split('\n')) {
    let x;
    if ((x = line.match(/^(\d+) (\d+) (\d+) ([0-3]) (\d+) ([01]) \((.*)\) T$/))) page.push({ x: +x[1], y: +x[2], w: +x[3], f: +x[4], size: +x[5], u: +x[6], text: x[7].replace(/\\([()\\])/g, '$1') });
    else if (line === 'showpage') { out.push(page); page = []; }
    else if (line) return null;
  }
  return out;
}
// what the model's lines print as, on paper with `pw` points of text across and `ph` units down (left, centred, right)
const ASC = [10, 12, 19, 26], PAPER = [{ w: 468, h: 324, ph: 792 }, { w: 451, h: 349, ph: 842 }];
function modelPages(w, paper, { header = '', footer = '', brk = new Set() } = {}) {
  const { m } = w, ls = w.lines(), P = PAPER[paper], out = [];
  let page = [], acc = 0, no = 1;
  const hf = (t, y) => {
    let text = t.replace(/#/g, String(no));
    if (!text) return;
    const wide = [...text].reduce((n, c) => n + adv(c, 1), 0), x = Math.max(0, (P.w - wide) >> 1);
    text = text.replace(/ +$/, '');
    if (text) page.push({ x, y, w: [...text].reduce((n, c) => n + adv(c, 1), 0), f: 0, size: 16, u: 0, text });
  };
  hf(header, 48);
  ls.forEach((line, l) => {
    const n = w.count(ls, l), h = UNITS[line.size];
    if (l && (acc + h > P.h || brk.has(l))) { hf(footer, P.ph - 36); out.push(page); page = []; no++; acc = 0; hf(header, 48); }
    for (let i = line.s; i < line.s + n;) {
      let j = i + 1;
      while (j < line.s + n && (m.a[j] & 0x1F) === (m.a[i] & 0x1F) && !(m.s[j - 1] === ' ' && !(m.a[i] & U))) j++;
      const a = m.a[i];
      let text = m.s.slice(i, j);
      if (!(a & U)) text = text.replace(/ +$/, '');
      if (text) page.push({ x: w.xOf(ls, l, i), y: 72 + 2 * acc + ASC[line.size], w: [...text].reduce((k, c) => k + adv(c, a), 0), f: (a & B ? 1 : 0) + (a & I ? 2 : 0), size: [12, 16, 24, 32][a & 3], u: a & U ? 1 : 0, text });
      i = j;
    }
    acc += h;
  });
  hf(footer, P.ph - 36);
  out.push(page);
  return out;
}
// the first difference, said shortly
function samePages(ps, want, what) {
  const got = parsePs(ps);
  if (!ok(!!got, what + ': PostScript that reads back')) return;
  must(got.length, want.length, what + ': pages');
  for (let i = 0; i < want.length; i++) {
    const at = want[i].findIndex((r, j) => JSON.stringify(r) !== JSON.stringify(got[i]?.[j]));
    if (!eq([got[i]?.length, got[i]?.[at]], [want[i].length, want[i][at]], `${what}: page ${i + 1}, run ${at}`)) return;
  }
}
function pages(ps) {
  const dir = `${tmpdir()}/write-gs-${process.pid}`;
  mkdirSync(dir, { recursive: true });
  writeFileSync(dir + '/in.ps', ps);
  const r = spawnSync('gs', ['-q', '-dNOPAUSE', '-dBATCH', '-dSAFER', '-sDEVICE=pnggray', '-r20', `-sOutputFile=${dir}/p%d.png`, dir + '/in.ps'], { encoding: 'utf8' });
  if (r.error) return null;
  const n = readdirSync(dir).filter((f) => f.endsWith('.png')).length;
  rmSync(dir, { recursive: true });
  return { status: r.status, out: (r.stdout + r.stderr).trim(), n };
}

sections.print = () => {
  const long = Array.from({ length: 40 }, (_, i) => `Line ${i + 1} with (brackets) and a \\ in it, long enough to say something.`).join('\r') + '\r\r' + 'W'.repeat(120) + ' end';
  const attrs = Array.from({ length: long.length + 1 }, (_, i) => [1, 2, 1 | B, 1 | I, 1 | U, 0, 3, 1 | B | I | U][Math.floor(i / 97) % 8] | (Math.floor(i / 700) % 3 === 1 ? 0x20 : Math.floor(i / 700) % 3 === 2 ? 0x40 : 0));
  const w = writer({ files: { 'LONG.WRI': wri(long, attrs, 1) } }), { d, m } = w;
  w.str('A (short) one \\ with ()\r\r'); w.align(0x40); w.bold(); w.str('end'); w.bold();
  d.ctrl('p'); must(d.b(S.MODE), 4, 'Print asks'); d.paintOk('the Print box'); d.press(['\n']); d.settle();
  let ps = Buffer.from(d.disk.get('UNTITLED.PS') ?? []).toString('latin1');
  must(msg(d), 'Printed to UNTITLED.PS', 'said');
  samePages(ps, modelPages(w, 0), 'the lines in the file');
  ok(ps.startsWith('%!PS') && ps.includes('/PW 612 def') && ps.endsWith('%%EOF\n'), 'a PostScript file for Letter');
  ok(ps.split('\n').every((l) => l.length < 256), 'no line over 255');
  let g = pages(ps);
  if (g) { must([g.status, g.out, g.n], [0, '', 1], 'ghostscript: one page, no errors'); } else console.log('     (no ghostscript: pages not checked)');
  w.check('printing changes nothing');
  d.ctrl('n'); d.arm(); d.press(['d']); d.settle(); m.reset();
  load(w, 'long.wri'); m.set(long, plain(long, attrs));
  d.ctrl('p'); d.press(['\n']); d.settle(); d.settle();
  ps = Buffer.from(d.disk.get('LONG.PS') ?? []).toString('latin1');
  samePages(ps, modelPages(w, 1), 'the long one');
  ok(ps.includes('/PW 595 def /PH 842 def'), 'on A4, as the file says');
  g = pages(ps);
  if (g) { must([g.status, g.out], [0, ''], 'ghostscript: no errors'); ok(g.n >= 2, `several pages (${g.n})`); }
  w.check('after it');
  // the paper from the menu
  d.pick(1, 9); w.m.dirty = true; must(d.b(S.PAGE), 0, 'Letter chosen'); must(d.b(S.f_letter) & 2, 2, 'ticked'); w.check('Letter');
  // the paper chosen in the Print box: the second radio button
  d.ctrl('p'); d.arm(); d.click(d.peek(DBX) + d.peek(DBX + 1) * 256 + d.peek(DTX) + 6, 2 * (d.peek(DBY) + d.peek(DIY) + 14)); d.paintOk('A4 marked'); d.press(['\n']); d.settle();
  must([d.b(S.PAGE), d.b(S.DIRTY)], [1, 1], 'A4 chosen in the box: the text is changed');
  must(d.b(S.MODE), 3, 'its .PS is there: asked before replacing');
  d.press(['\n']); d.settle();
  ok(Buffer.from(d.disk.get('LONG.PS')).toString('latin1').includes('/PW 595 def'), 'and printed on it');
  d.ctrl('p'); d.arm(); d.press(['c']); d.settle(); must([d.b(S.MODE), d.b(S.PAGE)], [0, 1], 'Cancel');
};

sections.close = () => {
  const w = writer(), { d, m } = w;
  d.closeBox(); ok(!d.isOpen(), 'unchanged: the close box closes at once');
  d.load(['WRITE'], { keepList: true }); d.settle(); m.reset();
  w.str('unsaved');
  d.closeBox(); ok(d.isOpen(), 'changed: it stays'); must(d.b(S.MODE), 2, 'and asks'); d.paintOk('the question');
  d.press([' ', '^']); d.settle(); ok(d.isOpen() && !d.b(S.MODE), 'Esc: still there'); w.check('text kept');
  d.pick(1, 16); ok(d.isOpen(), 'File > Close window asks too'); must(d.b(S.MODE), 2, 'asking');
  d.dlgClick(1); ok(d.isOpen() && !d.b(S.MODE), 'Cancel'); w.check('still there');
  d.closeBox(); d.press(['\n']); must(d.b(S.MODE), 1, 'Save of an unnamed text: Save As'); d.paintOk('the list');
  d.esc(); d.settle(); ok(d.isOpen() && !d.b(S.MODE), 'cancelled: the window stays'); w.check('kept', { paint: false });
  d.closeBox(); d.press(['\n']); d.press(['\n']); d.settle(); ok(!d.isOpen(), 'saved, then closed');
  must(unwri(d.disk.get('DOC.WRI')), { s: m.s, a: m.a, page: 0 }, 'what was saved');
  d.load(['WRITE'], { keepList: true }); d.settle(); m.reset();
  w.str('gone'); d.closeBox(); d.arm(); d.press(['d']); d.settle(); ok(!d.isOpen(), "Don't save: closed"); d.paintOk('after it');
  // with the file list up
  d.load(['WRITE'], { keepList: true }); d.settle(); m.reset();
  d.ctrl('o'); d.closeBox(); d.settle(); ok(d.isOpen() && d.b(S.MODE) === 1, 'the file box up: nothing else takes a click');
  d.press([' ', '^']); d.settle(); d.closeBox(); d.settle(); ok(!d.isOpen(), 'and after it, nothing to lose: closed');
  d.load(['WRITE'], { keepList: true }); d.settle(); m.reset();
  w.str('ab'); d.ctrl('o'); d.arm(); d.press(['d']); d.settle(); d.press([' ', '^']); d.settle(); d.closeBox(); d.settle(); must(d.b(S.MODE), 2, 'Open given up, still changed: asked'); d.paintOk('asked');
  d.press([' ', '^']); d.settle(); m.undo = null; w.check('kept');
};

sections.close_notepad = () => {
  const d = open({ programs: ['NOTEPAD'] }), MODE = 0xC014;
  d.closeBox(); ok(!d.isOpen(), 'unchanged: closes at once');
  d.load(['NOTEPAD'], { keepList: true }); d.settle();
  d.str('note'); d.closeBox(); ok(d.isOpen(), 'changed: it stays'); must(d.b(MODE), 2, 'and asks'); d.paintOk('the question');
  d.esc(); d.settle(); must(d.b(MODE), 0, 'Esc'); ok(d.isOpen(), 'still there');
  d.pick(1, 5); must(d.b(MODE), 2, 'Close window asks'); d.arm(); d.press(['d']); d.settle(); ok(!d.isOpen(), "Don't save: closed");
  d.load(['NOTEPAD'], { keepList: true }); d.settle();
  d.str('kept'); d.closeBox(); d.press(['\n']); must(d.b(MODE), 1, 'Save As'); d.press(['\n']); d.settle(); ok(!d.isOpen(), 'saved, then closed');
  must(String.fromCharCode(...(d.disk.get('NOTE.TXT') ?? [])), 'kept', 'NOTE.TXT'); d.paintOk('after');
  // saved text closes at once
  d.load(['NOTEPAD'], { keepList: true }); d.settle();
  d.str('a'); d.ctrl('s'); d.press(['\n']); d.settle(); d.dlgClick(1); d.settle(); d.closeBox(); ok(!d.isOpen(), 'saved: closes at once');
};

// ---- faults found in review: each fails without its fix ------------------------------------------------------------
const chars = (a) => Buffer.from(a ?? []).toString('latin1');
const textNow = (d) => d.text();

sections.fix_drag = () => {                        // editing with the button held
  const w = writer(), { d } = w;
  d.str('hello world'); d.settle();
  const g = d.g(), at = (x) => d.warp(g.x + TX + x, 2 * (g.y + TY + 3));
  at(150); d.buttonDown(); d.turn(); d.turn();
  for (let i = 0; i < 4; i++) d.nkPress(NK.del);
  at(20); d.turn(); d.turn();
  must([d.wd(S.LEN), d.wd(S.CUR), d.b(S.SELON)], [7, 7, 0], 'the held pointer lets go of the old places');
  d.buttonUp(); d.turn();
  d.nkPress(NK.del); d.chr('a'); d.settle();
  must(textNow(d), 'hello a', 'and it still edits'); d.paintOk('after the held drag');
  // New with the button held
  d.ctrl('s'); d.press(['\n']); d.settle();
  at(150); d.buttonDown(); d.turn(); d.turn();
  d.ctrl('n'); d.str('abc'); at(1); d.turn(); d.turn(); d.buttonUp(); d.turn();
  must([d.wd(S.LEN), d.wd(S.CUR), d.b(S.SELON)], [3, 3, 0], 'a drag does not reach into a new text');
};

sections.fix_md = () => {                          // only NAME.WRI is written as Write's own
  const md = '# Title\nsome notes\n';
  const w = writer({ files: { 'README.MD': Buffer.from(md), 'X.DOC': wri('hi there', Array(9).fill(1)) } }), { d } = w;
  load(w, 'readme.md'); d.chr('z'); d.ctrl('s'); d.settle();
  must(chars(d.disk.get('README.MD')), 'z' + md, 'a .MD stays text');
  d.ctrl('a'); d.ctrl('b'); d.ctrl('s'); d.settle();
  must(d.b(S.MODE), 1, 'styled: a name is asked');
  must(String.fromCharCode(...d.mem(S.FD_NAME, 10)), 'README.WRI', 'NAME.WRI offered');
  d.press(['\n']); d.settle();
  must(chars(d.disk.get('README.WRI')).slice(0, 4), 'WRI2', 'written'); must(chars(d.disk.get('README.MD')), 'z' + md, 'the .MD untouched');
  load(w, 'x.doc'); must([textNow(d), msg(d)], ['hi there', 'Opened'], 'WRI1 known by its content');
};

const fullDisk = (program, name, old) => {
  const disk = createMemoryDisk({ [program + '.LGP']: LGP[program], [name]: old }, { capacity: LGP[program].length + old.length + 5 });
  OPT.disk = disk;
  const d = open({ programs: [program] });
  OPT.disk = null;
  return d;
};
sections.fix_commit = () => {                      // a full card at the last buffer leaves the old file
  const old = wri('old text', Array(9).fill(1));
  let d = fullDisk('WRITE', 'O.WRI', old);
  load({ d }, 'o.wri'); d.str('new new '); d.ctrl('s'); d.settle(); d.settle();
  must(msg(d), 'Not saved: card full or locked', 'said');
  must(Array.from(d.disk.get('O.WRI') ?? []), Array.from(old), 'O.WRI as it was (K_WCLOSE)');
  must(!!d.b(S.DIRTY), true, 'still changed');
  d = fullDisk('NOTEPAD', 'O.TXT', Buffer.from('old text'));
  d.ctrl('o'); for (const c of 'o.txt') d.chr(c); d.press(['\n']); d.settle(); d.settle();
  d.str('new new '); d.ctrl('s'); d.settle(); d.settle();
  must(chars(d.disk.get('O.TXT')), 'old text', 'O.TXT as it was (K_SAVE)');
};

sections.fix_double = () => {                      // the second of a double click does not answer the question
  for (const program of ['WRITE', 'NOTEPAD']) {
    const d = open({ programs: [program] });
    d.str('precious'); d.closeBox();
    const dont = () => d.click(d.peek16(DBX) + d.peek16(DXS) + 30, 2 * (d.peek(DBY) + d.peek(DBTY) + 5));
    d.settle();
    dont(); d.turn(); dont(); d.run(10); dont();
    ok(d.isOpen(), `${program}: clicked at once: still asking`);
    d.run(40); d.settle();
    if (d.isOpen()) { dont(); d.settle(); }
    ok(!d.isOpen(), `${program}: a moment later: Don't save`);
  }
};

sections.fix_bytes = () => {                       // a .TXT keeps its bytes; the commonest line end
  const src = 'a\tb caf\xc3\xa9 \xa35 \x01\x7f\nnext\nmore\r\nlast';
  const w = writer({ files: { 'T.TXT': Buffer.from(src, 'latin1') } }), { d, m } = w;
  load(w, 't.txt'); m.set(src.replace(/\r\n|\n/g, '\r'));
  w.check('bytes that are no characters, drawn as spaces');
  w.type('z'); d.ctrl('s'); d.settle();
  must(chars(d.disk.get('T.TXT')), 'z' + src.replace('\r\n', '\n'), 'T.TXT byte for byte, LF the commonest');
};

sections.fix_print = () => {                       // printing never replaces unasked, never the text itself
  const w = writer({ files: { 'DOC.PS': Buffer.from('mine') } }), { d } = w;
  d.str('my letter'); d.ctrl('s'); for (const c of 'my.ps') d.chr(c); d.press(['\n']); d.settle();
  d.ctrl('p'); d.settle();
  must([msg(d), chars(d.disk.get('MY.PS'))], ['Not printed: this file is the .PS', 'my letter'], 'MY.PS is the text');
  d.press(['\n']); d.settle();
  d.ctrl('n'); d.str('other'); d.ctrl('s'); d.press(['\n']); d.settle();
  const print = () => { d.ctrl('p'); d.press(['\n']); d.settle(); };
  print(); must([d.b(S.MODE), chars(d.disk.get('DOC.PS'))], [3, 'mine'], 'asked first'); d.paintOk('the question');
  d.esc(); d.settle(); must([d.b(S.MODE), chars(d.disk.get('DOC.PS'))], [0, 'mine'], 'Esc: kept');
  print(); d.dlgClick(0); d.settle(); must([d.b(S.MODE), chars(d.disk.get('DOC.PS'))], [0, 'mine'], 'Cancel: kept');
  print(); d.dlgClick(1); d.settle(); must(chars(d.disk.get('DOC.PS')).slice(0, 4), '%!PS', 'Replace');
  print(); d.press(['\n']); d.settle(); must([d.b(S.MODE), msg(d)], [0, 'Printed to DOC.PS'], 'Enter replaces');
};

sections.fix_crlf = () => {                        // a CR LF text keeps its line ends however it grows (no size on the card to outgrow)
  const src = 'abcdefghijklmnopqr\r\n'.repeat(200).slice(0, 4000);
  const w = writer({ files: { 'C.TXT': Buffer.from(src) } }), { d } = w;
  load(w, 'c.txt'); const len = d.wd(S.LEN);
  for (let i = 0; i < 120; i++) d.chr('z');
  d.ctrl('s'); d.settle(); d.settle();
  must(msg(d), 'Saved', 'said');
  must(d.disk.get('C.TXT').length, len + 120 + 200, 'CR LF');
  d.ctrl('n'); load(w, 'c.txt'); must([msg(d), d.wd(S.LEN)], ['Opened', len + 120], 'and it opens again');
};

sections.fix_open = () => {                        // a failed Open leaves the text
  const s = textOf(3000), attrs = Array.from({ length: 3001 }, (_, i) => (i % 97 < 40 ? 1 | B : 1));
  const liar = wri('abc', [1, 1, 1, 1]); liar[6] = 9;
  const w = writer({ files: { 'L.WRI': wri(s, attrs), 'BAD.WRI': Buffer.from('nonsense here'), 'LIAR.WRI': liar, 'BIG.TXT': Buffer.from('q'.repeat(32050)), 'HUGE.TXT': Buffer.from('q'.repeat(70000)), 'S.TXT': Buffer.from('short') } }), { d, m } = w;
  load(w, 'l.wri'); m.set(s, plain(s, attrs));
  for (const [name, said] of [['bad.wri', 'Not a Write file'], ['liar.wri', 'Not a Write file'], ['big.txt', 'Too big to open'], ['huge.txt', 'Too big to open']]) {
    load(w, name); m.undo = null; must(msg(d), said, name); alert(w, name); w.check(`${name}: the text stays`);
  }
  const read = d.disk.read;
  d.disk.read = () => ({ error: 6 });
  load(w, 's.txt'); must(msg(d), 'Cannot read the card', 'a card that stops'); alert(w, 'a card that stops'); w.check('the text stays then too');
  d.disk.read = read;
  load(w, 's.txt'); must(textNow(d), 'short', 'and then it opens');
};

sections.fix_small = () => {                       // the question in the smallest window
  for (const program of ['WRITE', 'NOTEPAD']) {
    const d = open({ programs: [program] });
    d.str('precious');
    let g = d.g(); d.drag(g.x + g.w - 5, 2 * (g.y + g.h) - 4, 40, 40); d.settle();
    g = d.g();
    d.closeBox(); d.settle();
    eq(d.g(), g, `${program}: the window stays as it is`); ok(d.dlg().w >= 264 && d.dlg().state === 3, `${program}: a box of its own size`);
    d.paintOk(`${program}: asked`);
    d.dlgClick(1); d.settle(); ok(d.isOpen(), `${program}: Cancel is there to click`);
    d.closeBox(); d.settle(); d.dlgClick(0); d.settle(); ok(!d.isOpen(), `${program}: and Don't save`);
  }
};

sections.fix_undo = () => {                        // however much went, it comes back
  const w = writer({ files: { 'S.TXT': Buffer.from(textOf(1500)), 'M.TXT': Buffer.from(textOf(1000)) } }), { d } = w;
  load(w, 'm.txt'); d.ctrl('a'); d.chr('x'); d.ctrl('z'); d.settle();
  must(textNow(d), textOf(1000), '1000 characters come back');
  const fresh = () => { d.ctrl('n'); d.arm(); d.press(['d']); d.settle(); load(w, 's.txt'); };
  const back = (what) => { d.settle(); must(msg(d), '', what); d.ctrl('z'); d.settle(); must(textNow(d), textOf(1500), what + ': undone'); };
  fresh(); d.ctrl('a'); d.chr('x'); back('typed over');
  fresh(); d.ctrl('a'); d.nkPress(NK.del); back('deleted');
  fresh(); d.ctrl('a'); d.ctrl('c'); d.ctrl('v'); back('pasted over');
};

// ---- long documents (the pages: 4096 characters a text page, 2048 lines a page of the table) ------------------------
const PAGES = 0x7E00;
// the caret or a selection put where wanted without pressing the arrows thousands of times: the last step is a real key
function placer(w) {
  const { d, m } = w;
  const poke = (a, n, v) => { const at = d.peek(PROGS + 16 * d.w + 2) * BANK + a - 0xC000; for (let i = 0; i < n; i++) d.memory.ram[at + i] = (v >> (8 * i)) & 255; };
  const jump = (p) => {
    const from = p ? p - 1 : 1;
    poke(S.CUR, 2, from); poke(S.SELON, 1, 0); m.cur = from; m.selon = false; m.goal = null;
    w.move(p ? 'right' : 'left');
  };
  const sel = (a, b) => { jump(a); poke(S.ANCH, 2, a); poke(S.SELON, 1, 1); m.anch = a; m.selon = true; poke(S.CUR, 2, b - 1); m.cur = b - 1; w.move('right', { caps: true }); };
  return { jump, sel, poke };
}
const longText = (n) => { const words = ['leap', 'write', 'a', 'window', 'processor', 'the', 'of', 'extraordinarily', 'il', 'MMMM']; const r = rng(77); let s = '', col = 0; while (s.length < n) { const x = r.pick(words) + (r.rnd(0, 11) === 0 ? '.\r' : ' '); s += x; } return s.slice(0, n); };
const longAttrs = (n) => Array.from({ length: n + 1 }, (_, i) => [1, 1, 1, 0, 2, 1 | B, 3, 1 | I, 1, 1 | U][Math.floor(i / 211) % 10] | (Math.floor(i / 977) % 4 === 2 ? 0x20 : Math.floor(i / 977) % 4 === 3 ? 0x40 : 0));
const opened = (name, s, attrs, page = 0) => {
  const w = writer({ files: { [name]: wri(s, attrs, page) } });
  load(w, name.toLowerCase()); w.d.settle(); w.m.set(s, plain(s, attrs));
  return w;
};

sections.long_edit = () => {                       // an old (WRI1) file of 30000: edited across pages, saved as WRI2, read again
  const s = longText(30000), attrs = longAttrs(30000);
  const w = opened('BIG.WRI', s, attrs, 1), { d, m } = w, { jump, sel } = placer(w);
  w.check('30000 characters of WRI1 opened');
  must(d.b(S.PAGE), 1, 'its paper');
  for (const p of [4095, 4096, 4097, 8191, 16384, 29999, 30000, 0]) { jump(p); w.check(`the caret at ${p}`, { paint: false }); }
  jump(4096); w.str('across the page\r'); w.check('typed over a page boundary');
  for (let i = 0; i < 20; i++) w.back(); w.check('deleted back over it');
  w.undo(); w.check('and undone');
  sel(4000, 4200); w.bold(); w.check('bold over a page boundary'); w.undo(); w.check('its undo');
  sel(8000, 8400); w.align(0x20); w.check('centred over a page boundary');
  sel(1000, 21000); d.nkPress(NK.del); { m.undo = { kind: 3, pos: 1000, ins: 0, text: m.s.slice(1000, 21000), attrs: m.a.slice(1000, 21000) }; m.s = m.s.slice(0, 1000) + m.s.slice(21000); m.a.splice(1000, 20000); m.cur = 1000; m.selon = false; m.goal = null; m.dirty = true; m.setCursty(); w.visible(); }
  w.check('20000 deleted');
  w.undo(); w.check('and all back');
  sel(12000, 12900); w.copy(); w.check('copied', { paint: false }); jump(24000); w.paste(); w.check('pasted'); w.undo(); w.check('paste undone');
  sel(16000, 16800); w.cut(); w.check('cut'); jump(100); w.paste(); w.check('pasted near the top');
  jump(m.s.length); w.str(' the end.'); w.check('at the end');
  for (let i = 0; i < 4; i++) { w.move('pgup'); } w.check('pages up');
  d.ctrl('s'); d.settle(); d.settle(); m.dirty = false; m.undo = null;
  must(msg(d), 'Saved', 'saved');
  must(unwri(d.disk.get('BIG.WRI')), { s: m.s, a: m.a, page: 1 }, 'BIG.WRI (WRI2)');
  d.ctrl('n'); m.reset(); w.check('New');
  const kept = unwri(d.disk.get('BIG.WRI'));
  load(w, 'big.wri'); d.settle(); m.set(kept.s, kept.a); w.check('read again');
};

sections.long_limit = () => {                      // 32000 characters: nothing is lost without a word
  const s = longText(31990), attrs = longAttrs(31990);
  const w = opened('NEAR.WRI', s, attrs), { d, m } = w, { jump, sel } = placer(w);
  jump(16000); w.str('0123456789'); must([m.s.length, d.wd(S.LEN)], [32000, 32000], 'full'); w.check('filled to the last character');
  d.chr('x'); must(msg(d), 'The text is full (32000)', 'said'); w.check('one more is refused', { paint: false });
  w.back(); w.str('y'); w.check('one out, one in');
  sel(100, 5000); d.ctrl('x'); must(msg(d), 'Too big to copy (4096)', 'a cut the clipboard cannot hold'); w.check('nothing cut');
  d.ctrl('c'); must(msg(d), 'Too big to copy (4096)', 'nor a copy');
  sel(100, 4196); w.copy(); must(msg(d), 'Copied', '4096 fit');
  jump(20000); d.ctrl('v'); must(msg(d), 'The text is full (32000)', 'no room for a paste'); w.check('nothing pasted');
  sel(2000, 4000); d.ctrl('v'); must(msg(d), 'Paste: delete the selection first', 'over a selection in a full text'); w.check('nothing replaced', { paint: false });
  sel(2000, 2100); d.nkPress(NK.del); w.m.undo = { kind: 3, pos: 2000, ins: 0, text: m.s.slice(2000, 2100), attrs: m.a.slice(2000, 2100) }; m.s = m.s.slice(0, 2000) + m.s.slice(2100); m.a.splice(2000, 100); m.cur = 2000; m.selon = false; m.goal = null; m.dirty = true; m.setCursty(); w.visible(); w.check('100 out');
  d.ctrl('v'); d.settle();
  { const text = m.clip.slice(0, 100); must(d.wd(S.LEN), 32000, 'pasted as far as there is room'); must(msg(d), 'The text is full (32000)', 'and said'); must(d.text(), m.s.slice(0, 2000) + text + m.s.slice(2000), 'the first of it'); }
  d.ctrl('z'); d.settle(); w.check('undone', { paint: false });
  sel(0, 31000); d.nkPress(NK.del); d.settle(); d.ctrl('z'); d.settle(); must(d.text(), m.s, '31000 deleted and back'); must(d.attrs(), m.a, 'with their styles');
  d.ctrl('a'); d.nkPress(NK.del); d.settle(); must(d.wd(S.LEN), 0, 'all gone'); d.ctrl('z'); d.settle(); must(d.text(), m.s, 'all back');
};

sections.long_runs = () => {                       // more style runs than Undo keeps: said, and the change stands
  const s = 'ab'.repeat(2500), attrs = Array.from({ length: s.length + 1 }, (_, i) => (i & 1 ? 1 | B : 1));
  const w = opened('RUNS.WRI', s, attrs), { d, m } = w;
  d.ctrl('a'); d.ctrl('i'); d.settle();
  must(msg(d), 'Too long to Undo', 'said');
  must(d.attrs().slice(0, -1).findIndex((v, i) => v !== (m.a[i] | I)), -1, 'italic all the same');
  d.ctrl('z'); d.settle(); must([d.wd(S.LEN), d.attrs().slice(0, -1).findIndex((v) => !(v & I))], [5000, -1], 'and Ctrl+Z leaves it');
};

sections.long_lines = () => {                      // more than 2048 lines (a second table page), and more than the table holds
  const s = 'x\r'.repeat(2100), attrs = Array(s.length + 1).fill(1);
  const w = opened('MANY.WRI', s, attrs), { d } = w, { jump } = placer(w);
  w.check('2101 lines');
  for (const line of [2047, 2048, 2049]) { jump(2 * line); w.str('q'); w.check(`typed on line ${line}`); }
  jump(4090); w.str('\r\r\r'); w.check('returns at the table page boundary'); w.back(); w.back(); w.back(); w.back(); w.check('and lines joined');
  const big = 'y\r'.repeat(6200);
  const w2 = writer({ files: { 'T.TXT': Buffer.from(big.replace(/\r/g, '\n')) } });
  load(w2, 't.txt'); w2.d.settle();
  must([w2.d.wd(S.LEN), w2.d.wd(S.NL), msg(w2.d)], [12400, 6144, 'Too many lines'], 'the table full: the text whole');
  w2.d.str('z\r'); w2.d.ctrl('s'); w2.d.settle(); w2.d.settle();
  must(Buffer.from(w2.d.disk.get('T.TXT')).toString('latin1'), 'z\n' + big.replace(/\r/g, '\n'), 'typed and saved, every line there');
};

sections.long_memory = () => {                     // too few banks: refused, nothing taken; just enough: loaded
  const need = 3 + 16;
  const d = boot(diskOf({ WRITE: LGP.WRITE }), { seed: SEED });
  d.press(['3']);                                 // "Programs" first: it keeps a bank of icons (docs/LAUNCHER.md)
  const bmap = () => d.bytes(BMAP, NBANK), free = bmap().map((v, b) => (v ? -1 : b)).filter((b) => b >= 0);
  ok(free.length >= need, `free banks ${free.length}`);
  for (const b of free.slice(need - 1)) d.poke(BMAP + b, 255);
  const before = bmap(), pic = d.picture();
  const wins = d.order().length;
  d.press(['\n']);
  must([d.order().length, bmap()], [wins, before], `${need - 1} banks: not loaded, none taken`);
  ok(d.picture().some((v, i) => v !== pic[i]), 'a line says so');
  d.press(['z']);
  d.poke(BMAP + free[need - 1], 0);
  d.press(['\n']);
  must([d.order().length, bmap().filter((v) => !v).length], [wins + 1, 0], `${need} banks: loaded, all taken`);
  d.press(['3']); d.press(['x']); d.press(['a'], 1);
  d.paintOk('it runs');
};

sections.long_break = () => {                      // stuck with a code page shown, in a long text: BREAK closes it, all banks back
  const s = longText(9000), attrs = longAttrs(9000);
  const w = opened('B.WRI', s, attrs), { d } = w;
  const banks = () => d.bytes(BMAP, NBANK), mine = d.w + 1, clean = banks().map((v) => (v === mine ? 0 : v));
  d.str('unsaved');
  const page0 = d.peek(PAGES + 32 * d.w) * BANK, at = page0 + S.move - 0xA000;
  d.memory.ram.set([0x18, 0xFE], at);              // the arrows' routine never returns
  d.nk[NK.left >> 3] |= 1 << (NK.left & 7); d.run(8); d.nk[NK.left >> 3] &= ~(1 << (NK.left & 7)); d.run(60);
  d.down(['^', ' ']); d.run(110); d.up(['^', ' ']); d.run(20); d.settle();
  must([d.isOpen(), banks(), d.bytes(PAGES, 448).some((v, i) => v && (i >> 5) !== 2), d.peek(0xF076)], [false, clean, false, 0], 'closed: banks back, no file open');
  d.paintOk('after BREAK');
  d.press(['x']);
  const again = d.load(['WRITE'], { keepList: true }).WRITE; d.w = again; d.settle();
  load(w, 'b.wri'); d.settle(); must(d.text(), s, 'loaded again, and the file is as it was');
};

sections.long_print = () => {                      // the kernel reads the text page by page (API 14)
  const s = longText(30000), attrs = longAttrs(30000);
  const w = opened('P.WRI', s, attrs), { d, m } = w;
  d.ctrl('p');
  d.down(['\n']); d.run(3); d.up(['\n']);        // (longer than settle waits: frames until it says)
  let frames = 3;
  while (msg(d) !== 'Printed to P.PS' && frames < 12000) { d.run(10); frames += 10; }
  console.log(`     write: printing 30000 characters took ${frames} frames (${(frames / 60).toFixed(0)} s in the lab)`);
  d.settle(); d.settle();
  const ps = Buffer.from(d.disk.get('P.PS') ?? []).toString('latin1');
  must(msg(d), 'Printed to P.PS', 'said');
  samePages(ps, modelPages(w, d.b(S.PAGE)), 'every line of it');
  const g = pages(ps);
  if (g) { must([g.status, g.out], [0, ''], 'ghostscript: no errors'); ok(g.n >= 8, `many pages (${g.n})`); }
  w.check('printing changes nothing');
};

// ---- the review's findings ----------------------------------------------------------------------------------------
// BREAK (and Esc) held from a moment after an operation starts, for longer than the second that stops a stuck program
const holding = (d, start, stop, frames = 100) => { start(); d.run(3); stop(); d.down(['^', ' ']); d.run(frames); d.up(['^', ' ']); d.run(600); d.settle(); };
const ctrlHeld = (d, c, frames) => holding(d, () => { d.nk[2] |= 2; d.down([c]); }, () => { d.up([c]); d.nk[2] &= ~2; }, frames);
const enterHeld = (d, frames) => holding(d, () => d.down(['\n']), () => d.up(['\n']), frames);

sections.busy = () => {                            // a long operation is not a stuck program
  const s = longText(31000), attrs = longAttrs(31000);
  const w = writer({ files: { 'BIG.WRI': wri(s, attrs) } }), { d } = w;
  const alive = (what) => ok(d.isOpen(), `${what}: still open`);
  d.ctrl('o'); for (const c of 'big.wri') d.chr(c);
  enterHeld(d); alive('open'); must(d.text(), s, 'open: the text');
  const a0 = d.attrs();
  d.ctrl('a'); ctrlHeld(d, 'b', 250); alive('bold all'); must(d.attrs().slice(0, -1).findIndex((v) => !(v & B)), -1, 'all bold');
  ctrlHeld(d, 'z', 250); alive('its undo'); must(d.attrs(), a0, 'undone');
  d.ctrl('a'); ctrlHeld(d, 'e', 300); alive('centre all');
  d.str(' more'); ctrlHeld(d, 's', 200); alive('save'); must(unwri(d.disk.get('BIG.WRI'))?.s, d.text(), 'saved whole');
  const short = 'x\r'.repeat(5000), w2 = writer({ files: { 'S.WRI': wri(short, Array(short.length + 1).fill(1)) } });
  load(w2, 's.wri'); w2.d.ctrl('a'); ctrlHeld(w2.d, 'r', 400);
  ok(w2.d.isOpen(), '5000 short paragraphs aligned: still open'); must(w2.d.attrs().filter((v) => v & 0x40).length, 5001, 'all of them');
};

sections.cancel = () => {                          // BREAK/Esc during printing: no file, the old one kept, the text safe
  const s = longText(30000), attrs = longAttrs(30000);
  const w = writer({ files: { 'P.WRI': wri(s, attrs) } }), { d } = w;
  load(w, 'p.wri'); d.str('unsaved ');
  const text = d.text(), print = (frames) => { d.ctrl('p'); d.arm(); enterHeld(d, frames); };
  print(100);
  must([d.isOpen(), msg(d), d.disk.get('P.PS') ?? null, d.peek(0xF076), d.b(S.MODE)], [true, 'Not printed', null, 0, 0], 'cancelled');
  must(d.text(), text, 'the text is there'); d.paintOk('after the cancel');
  d.ctrl('p'); d.arm(); d.down(['\n']); d.run(3); d.up(['\n']); d.run(700); d.settle();
  must(msg(d), 'Printed to P.PS', 'and it prints afterwards');
  const good = d.disk.get('P.PS').length;
  d.ctrl('p'); d.arm(); d.press(['\n']); d.settle(); must(d.b(S.MODE), 3, 'replace?');
  enterHeld(d, 100);
  must([msg(d), d.disk.get('P.PS')?.length], ['Not printed', good], 'the old .PS stays');
};

sections.words = () => {                           // the count after Undo of a style
  const w = writer(), { d } = w;
  w.str('one two three four five six seven\reight nine ten'); w.check('typed');
  w.select(4, 30); w.bold(); w.check('bold'); w.undo(); w.check('undone: the words still right');
};

// a WRI2 file as given: styles are font bytes, rulers [mark style, align, left margin]
const wri2 = (s, a, styles, rulers, { b5 = 0, w10 = 0 } = {}) => {
  const out = [...Buffer.from('WRI2'), 0, b5, s.length & 255, s.length >> 8, styles.length, rulers.length, w10 & 255, w10 >> 8];
  for (const f of styles) out.push(f, 0, 0, 0);
  for (const [mark, al, left] of rulers) { const r = Array(32).fill(0); r[0] = mark; r[1] = al; r[4] = left & 255; r[5] = left >> 8; out.push(...r); }
  return new Uint8Array([...out, ...Buffer.from(s, 'latin1'), ...a]);
};
const rawRulers = (b) => { const nsty = b[8], nrul = b[9], n = b[6] | (b[7] << 8), at = 12 + 4 * nsty + 32 * nrul + n; return { of: (i) => { const r = b[at + i]; return { r, al: b[12 + 4 * nsty + 32 * r + 1], left: b[12 + 4 * nsty + 32 * r + 4] }; } }; };

sections.rulers = () => {
  const rulers = Array.from({ length: 192 }, (_, i) => [1, 0, i]);
  // every one in use: no other can be made
  const all = 'p\r'.repeat(191), used = Array.from({ length: all.length + 1 }, (_, i) => (all[i] === '\r' || i === all.length ? i >> 1 : 1));
  let w = writer({ files: { 'R.WRI': wri2(all, used, [0, 1], rulers) } }), d = w.d;
  load(w, 'r.wri'); d.ctrl('e'); d.settle();
  must([msg(d), d.attrs()[1] & 0x60], ['Too many paragraph styles', 0], 'refused, and said');
  d.ctrl('s'); d.settle(); must(rawRulers(d.disk.get('R.WRI')).of(1), { r: 0, al: 0, left: 0 }, 'the paragraph keeps its ruler');
  // most unused: one of them is taken, and the margin goes with it
  const two = 'ab\rcd', a = [1, 1, 5, 1, 1, 0];
  w = writer({ files: { 'R.WRI': wri2(two, a, [0, 1], rulers) } }); d = w.d;
  load(w, 'r.wri'); d.ctrl('e'); d.settle();
  must(d.attrs()[2] & 0x60, 0x20, 'centred');
  d.ctrl('s'); d.settle();
  const got = rawRulers(d.disk.get('R.WRI')).of(2);
  must([got.al, got.left, got.r !== 0 && got.r !== 5], [1, 5, true], 'in a ruler nothing used, its margin kept');
  d.ctrl('z'); d.settle(); must(d.attrs()[2] & 0x60, 0, 'Undo brings the old one back');
  d.ctrl('s'); d.settle(); must(rawRulers(d.disk.get('R.WRI')).of(2), { r: 5, al: 0, left: 5 }, 'as it was');
};

sections.styletable = () => {                      // a file with a full style table: bold still works; reserved fields refused
  const w = writer({ files: { 'F.WRI': wri2('hello', [200, 200, 200, 200, 200, 0], Array(255).fill(1), [[0, 0, 0]]), 'B5.WRI': wri2('abc', [1, 1, 1, 0], [0, 1], [[1, 0, 0]], { b5: 2 }), 'W10.WRI': wri2('abc', [1, 1, 1, 0], [0, 1], [[1, 0, 0]], { w10: 256 }) } }), { d } = w;
  load(w, 'f.wri'); must(d.attrs(), [1, 1, 1, 1, 1, 1], 'read');
  d.ctrl('a'); d.ctrl('b'); d.settle(); must(d.attrs().slice(0, 5), [5, 5, 5, 5, 5], 'bold');
  d.ctrl('n'); d.arm(); d.press(['d']); d.settle();
  for (const name of ['b5.wri', 'w10.wri']) { load(w, name); must([msg(d), d.wd(S.LEN)], ['Not a Write file', 0], name); alert(w, name); }
};

sections.truncated = () => {                       // past the lines that are shown: the last row is one line, inside the text's room
  const shot = (tail) => {
    const text = 'y\n'.repeat(6143) + tail;
    const w = writer({ files: { 'T.TXT': Buffer.from(text) } }), { d } = w;
    load(w, 't.txt');
    const g = d.g(); placer(w).jump(2 * 6143 + 2);       // into the last line shown
    const rows = [], p = d.picture();
    for (let y = 2 * (g.y + TY); y < 2 * (g.y + g.h - 11); y++) rows.push(...p.slice(y * 256 + ((g.x + 1) >> 1), y * 256 + ((g.x + g.w - 1) >> 1)));
    return { w, d, rows };
  };
  const exact = shot('wwww'), cut = shot('wwww\n' + 'WWWWWWWWWW\n'.repeat(60));
  must(cut.d.wd(S.NL), 6144, 'truncated');
  must([exact.d.wd(S.TOP) > 6100, cut.d.wd(S.TOP)], [true, exact.d.wd(S.TOP)], 'the last rows on the screen');
  must(cut.rows.findIndex((v, i) => v !== exact.rows[i]), -1, 'the rows and the scroll bar as with nothing more');
  must(msg(cut.d), 'Too many lines', 'said');
  cut.d.ctrl('a'); cut.d.settle(); cut.d.press(['^', ' ']); cut.d.settle();
  must(msg(cut.d), 'Too many lines', 'and it stays said');
  cut.d.paintOk('truncated');
};

sections.pastecut = () => {                        // cut short is said even when CR LF makes what went in shorter than the room
  const s = longText(31900), w = writer({ files: { 'P.WRI': wri(s, Array(s.length + 1).fill(1)) } }), { d } = w;
  load(w, 'p.wri');
  const clip = Buffer.from('ab\r\n'.repeat(40));
  d.memory.ram.set(clip, (POOL - 1) * BANK);
  d.poke16(sym.get('CLIPLEN'), clip.length);
  d.ctrl('v'); d.settle();
  must([d.wd(S.LEN), msg(d)], [31975, 'The text is full (32000)'], 'pasted as far as it went, and said');
};

sections.badmove = () => {                         // a refused K_MOVE is said
  const w = writer(), { d } = w;
  d.str('abc');
  const at = PAGES + 32 * d.w + S.DOCP, was = d.peek(at);
  d.poke(at, 0); d.chr('d'); d.poke(at, was);
  must(msg(d), 'Memory error: save as a new file', 'said');
};

// ---- the second review ---------------------------------------------------------------------------------------------
const oneEach = () => Array.from({ length: 192 }, (_, i) => [1, 0, i]);

sections.refused = () => {                         // every ruler in use: a refusal is not remembered as an answer
  const ids = [7, 7, ...Array.from({ length: 192 }, (_, i) => i)];
  const s = ids.slice(1).map(() => 'p\r').join('') + 'p', a = ids.flatMap((r) => [1, r]);
  const w = writer({ files: { 'R.WRI': wri2(s, a, [0, 1], oneEach()) } }), { d } = w;
  load(w, 'r.wri'); d.settle(); w.m.set(s, d.attrs());
  const { jump, sel } = placer(w);
  jump(2 * 102); d.ctrl('l'); d.settle();          // found, remembered
  sel(0, 3); d.ctrl('e'); d.settle();
  must([d.pairAt(1)[1], d.pairAt(3)[1]], [7, 7], 'refused: both paragraphs keep ruler 7');
};

sections.pasterulers = () => {                     // a paste that needs a ruler must not take one the text's end uses
  const ids = Array.from({ length: 192 }, (_, i) => i);
  const s = ids.slice(1).map(() => 'p\r').join('') + 'p', a = ids.flatMap((r) => [1, r]);
  const w = writer({ files: { 'R.WRI': wri2(s, a, [0, 1], oneEach()), 'C.WRI': wri2('ab\rcd', [1, 1, 1, 1, 1, 0], [0, 1], [[1, 0, 0], [1, 1, 0]]) } }), { d } = w;
  load(w, 'c.wri'); d.settle(); d.ctrl('a'); d.ctrl('c'); d.settle();
  load(w, 'r.wri'); d.settle(); d.ctrl('v'); d.settle(); d.ctrl('s'); d.settle(); d.settle();
  const f = rawRulers(d.disk.get('R.WRI')), n = d.wd(S.LEN);
  must([n - 4, n - 2, n].map((i) => [f.of(i).left, f.of(i).al]), [[189, 0], [190, 0], [191, 0]], 'the last paragraphs keep their margins and alignment');
};

sections.movesaid = () => {                        // the memory message does not cover a later one, and a new text is clean
  const w = writer(), { d } = w;
  d.str('abc'); d.ctrl('s'); d.press(['\n']); d.settle();
  const at = PAGES + 32 * d.w + S.DOCP, was = d.peek(at);
  d.poke(at, 0); d.chr('d'); d.poke(at, was); d.settle();
  must(msg(d), 'Memory error: save as a new file', 'said');
  d.disk.setReadOnly(true); d.ctrl('s'); d.settle(); d.settle();
  must([msg(d), d.b(S.MODE)], ['Not saved: card full or locked', 5], 'a save that failed is said');
  d.press(['\n']); d.settle(); d.disk.setReadOnly(false); d.ctrl('s'); d.settle(); must(msg(d), 'Saved', 'and one that worked');
  d.ctrl('n'); d.settle(); if (d.b(S.MODE)) { d.arm(); d.press(['d']); d.settle(); }
  d.str('x'); must(msg(d), '', 'a new text starts clean');
};

sections.column = () => {                          // the status line when only the line's start moves
  const line = 'iiii iiii iiii iiii iiii iiii iiii iiii iiii iiii ', w = writer(), { d, m } = w;
  w.str(line.repeat(4));
  const { sel } = placer(w);
  let hit = false;
  for (let a = 0; a < 150 && !hit; a += 3) for (const n of [6, 12, 20]) {
    sel(a, a + n);
    const cl = w.lineOf(w.lines(), m.cur), s0 = w.lines()[cl].s;
    w.bold(); d.settle();
    const now = w.lines(), c2 = w.lineOf(now, m.cur);
    if (cl === c2 && now[c2].s !== s0) { hit = true; d.paintOk('the column after bold moved the line'); break; }
    w.undo();
  }
  ok(hit, 'a case found');
};

sections.stuckfile = () => {                       // a program stuck opening, reading and closing a file is still stopped
  const w = writer({ files: { 'F.WRI': wri('abc', [1, 1, 1, 1]) } }), { d } = w;
  const at = d.peek(PAGES + 32 * d.w) * BANK + S.move - 0xA000, name = S.move + 20;
  const code = [0x21, name & 255, name >> 8, 0xCD, 0xAB, 0x01, 0x11, S.IOBUF & 255, S.IOBUF >> 8, 0x01, 10, 0, 0xCD, 0xAE, 0x01, 0xCD, 0xB1, 0x01, 0x18, 0xEC, ...Buffer.from('F.WRI\0')];
  d.memory.ram.set(code, at);
  d.nk[NK.left >> 3] |= 1 << (NK.left & 7); d.run(8); d.nk[NK.left >> 3] &= ~(1 << (NK.left & 7)); d.run(30);
  ok(d.isOpen(), 'in the loop');
  d.down(['^', ' ']); d.run(150); d.up(['^', ' ']); d.run(20); d.settle();
  must([d.isOpen(), d.peek(0xF076)], [false, 0], 'stopped, no file left open');
};

sections.noend = () => {                           // the search for a paragraph's end stops at the text's end
  const w = writer(), { d } = w;
  d.str('abc');
  d.memory.ram[d.peek(PAGES + 32 * d.w + S.DOCP) * BANK + 6] = 'x'.charCodeAt(0);   // (the end's return gone)
  d.memory.ram[d.peek(PROGS + 16 * d.w + 2) * BANK + S.CHI - 0xC000] = 0xFF;
  d.ctrl('e'); d.settle();
  must([d.pairAt(3)[0], d.attrs()[3] & 0x60], [13, 0x20], 'centred, the end where it belongs');
};

// ---- stage 2: rulers, justifying, spacing, tabs, marks, clicks, dragging text, Revert, the autosave copy ------------------
const RULY = 25;
const rulerAt = (w, pos) => {                      // the ruler of the paragraph at pos, from the table page
  const { d } = w, s = d.text();
  let t = s.indexOf('\r', pos); if (t < 0) t = s.length;
  const n = d.pairAt(t)[1];
  const page = d.memory.ram.subarray(d.peek(PAGES + 32 * d.w + S.TABP) * BANK);
  const r = page.subarray(S.TABRUL + 32 * n, S.TABRUL + 32 * n + 32), w16 = (i) => r[i] | (r[i + 1] << 8);
  return { align: r[1], spacing: r[2], left: w16(4), right: w16(6), indent: (w16(8) << 16) >> 16, tabs: Array.from({ length: r[3] }, (_, i) => w16(12 + 2 * i)) };
};
const onRuler = (w, place, upper = false) => { const g = w.d.g(); return [g.x + TX + place, 2 * (g.y + RULY + (upper ? 2 : 6))]; };
const para = 'The quick brown fox jumps over the lazy dog, and then it does so again and again until the line has wrapped a few times.';

sections.s2_ruler = () => {
  const w = writer(), { d } = w;
  d.str(para); d.settle();
  const plain = rulerAt(w, 0);
  must(plain, { align: 0, spacing: 0, left: 0, right: 0, indent: 0, tabs: [] }, 'the usual ruler');
  d.drag(...onRuler(w, 0), ...onRuler(w, 48)); d.settle();
  must(rulerAt(w, 0).left, 48, 'the left margin dragged'); d.paintOk('after it');
  d.ctrl('z'); d.settle(); must(rulerAt(w, 0), plain, 'and Undo'); d.paintOk('undone');
  d.drag(...onRuler(w, 0, true), ...onRuler(w, 32, true)); d.settle();
  must([rulerAt(w, 0).indent, rulerAt(w, 0).left], [32, 0], 'the first line indent dragged'); d.paintOk('indented');
  const maxw = w.maxw();
  d.drag(...onRuler(w, maxw), ...onRuler(w, maxw - 100)); d.settle();
  must(rulerAt(w, 0).right, maxw - Math.round((maxw - 100) / 8) * 8, 'the right margin dragged, to the nearest eighth of an inch'); d.paintOk('narrower');
  d.click(...onRuler(w, 120)); d.settle(); d.click(...onRuler(w, 200)); d.settle();
  must(rulerAt(w, 0).tabs, [120, 200], 'two tabs by clicking'); d.paintOk('tabs');
  d.drag(...onRuler(w, 120), ...onRuler(w, 240)); d.settle();
  must(rulerAt(w, 0).tabs, [200, 240], 'a tab dragged past the other, in order');
  d.drag(...onRuler(w, 200), onRuler(w, 200)[0], onRuler(w, 200)[1] + 60); d.settle();
  must(rulerAt(w, 0).tabs, [240], 'a tab pulled off the ruler'); d.paintOk('one tab');
  d.ctrl('z'); d.settle(); must(rulerAt(w, 0).tabs, [200, 240], 'Undo of that');
  must(d.text(), para, 'the text is as typed');
};

sections.s2_keys = () => {
  const w = writer(), { d } = w;
  d.str(para); d.settle();
  d.ctrl('y'); must(d.b(S.RKEY), 2, 'the ruler has the keys'); d.paintOk('the left margin chosen');
  d.str('pp'); must(rulerAt(w, 0).left, 16, 'o p move it'); d.str('o'); must(rulerAt(w, 0).left, 8, 'back');
  d.str('t'); must(rulerAt(w, 0).tabs.length, 1, 't: a tab');
  d.str('p'); must(rulerAt(w, 0).tabs.length, 1, 'moved, still one');
  d.str('q'); d.str('q'); must(d.b(S.RKEY), 1, 'q: to the indent'); d.str('pp'); must(rulerAt(w, 0).indent, 16, 'the indent');
  d.str('a'); d.str('a'); d.str('a'); must(d.b(S.RKEY), 3, 'a: to the right margin'); d.str('oo'); must(rulerAt(w, 0).right, 16, 'the right margin');
  d.paintOk('in the mode');
  d.press(['\n']); d.settle(); must(d.b(S.RKEY), 0, 'Enter ends it'); must(d.text(), para, 'no key went to the text');
  d.ctrl('z'); d.settle(); must(rulerAt(w, 0), { align: 0, spacing: 0, left: 0, right: 0, indent: 0, tabs: [] }, 'one Undo for the lot');
  d.str('!'); must(d.text().includes('!'), true, 'and typing again');
};

sections.s2_justify = () => {
  const w = writer(), { d } = w;
  d.str(para + '\rshort'); d.settle(); d.press(['^', ' ']);
  w.m.cur = 0;
  d.ctrl('a'); d.ctrl('j'); d.settle();
  must([rulerAt(w, 0).align, rulerAt(w, para.length + 2).align], [3, 3], 'justified'); d.paintOk('justified');
  const lines = d.lines();
  ok(lines.length >= 3, 'several lines');
  // a click past the right edge of a wrapped line lands at its end, past the last line of a paragraph likewise
  d.press(['^', ' ']); d.settle();
  d.run(60); d.clickIn(TX + w.maxw() - 1, TY + 3); d.settle();
  must(d.wd(S.CUR), lines[1].s - 1, 'the first line ends at the edge');
  d.ctrl('m'); d.settle(); must(d.b(S.MARKS), 1, 'marks on'); d.paintOk('marks');
  d.ctrl('m'); d.settle(); d.paintOk('marks off');
  d.pick(3, 10); d.settle(); must(rulerAt(w, 0).spacing, 1, 'Style > One and a half'); must(d.lines()[0].size, 1, 'size as before'); d.paintOk('one and a half');
  d.pick(3, 11); d.settle(); must(rulerAt(w, 0).spacing, 2, 'double'); d.paintOk('double');
  d.pick(3, 9); d.settle(); must(rulerAt(w, 0).spacing, 0, 'single'); d.paintOk('single');
  d.ctrl('s'); d.press(['\n']); d.settle();
  const f = d.disk.get('DOC.WRI');
  must([String.fromCharCode(...f.slice(0, 4)), f[5]], ['WRI2', 1], 'a justified file says so');
  d.ctrl('n'); d.settle(); load(w, 'doc.wri'); d.settle();
  must(rulerAt(w, 0).align, 3, 'and it comes back');
};

sections.s2_clicks = () => {
  const w = writer(), { d } = w;
  d.str('one two three\rfour five six\rseven'); d.settle();
  d.run(60); const at = [TX + 3, TY + 3 + 8];          // the second line
  d.clickIn(...at); d.clickIn(...at); d.settle(); must([d.wd(S.ANCH), d.wd(S.CUR)], [14, 18], 'the word');
  d.clickIn(...at); d.settle(); must([d.wd(S.ANCH), d.wd(S.CUR)], [14, 28], 'the paragraph'); d.paintOk('selected');
  // drag it to the start
  d.run(60); const g = d.g();
  d.drag(g.x + TX + 30, 2 * (g.y + TY + 11), g.x + TX, 2 * (g.y + TY + 3)); d.settle();
  must(d.text(), 'four five six\rone two three\rseven', 'moved up'); must([d.wd(S.ANCH), d.wd(S.CUR)], [0, 14], 'still selected'); d.paintOk('moved');
  d.ctrl('z'); d.settle(); must(d.text(), 'one two three\rfour five six\rseven', 'and back'); d.paintOk('back');
  // drag down
  d.run(60); d.clickIn(TX + 3, TY + 3); d.clickIn(TX + 3, TY + 3); d.settle(); must([d.wd(S.ANCH), d.wd(S.CUR)], [0, 3], 'word one');
  d.run(60); const g2 = d.g();
  d.drag(g2.x + TX + 6, 2 * (g2.y + TY + 3), g2.x + TX + 200, 2 * (g2.y + TY + 19)); d.settle();
  must(d.text(), ' two three\rfour five six\rsevenone', 'moved to the end');
  d.ctrl('z'); d.settle(); must(d.text(), 'one two three\rfour five six\rseven', 'undone'); d.paintOk('end');
  // a press on the selection without moving is a click
  d.run(60); d.clickIn(TX + 3, TY + 3); d.clickIn(TX + 3, TY + 3); d.run(60); d.clickIn(TX + 8, TY + 3); d.settle();
  must(d.wd(S.ANCH), d.wd(S.CUR), 'the caret');
  must(d.text(), 'one two three\rfour five six\rseven', 'nothing changed');
};

sections.s2_paste = () => {                         // a paragraph keeps its margins into another document
  const w = writer(), { d } = w;
  d.str('indented one\r'); d.settle(); d.press(['^', ' ']);
  d.clickIn(TX + 3, TY + 3); d.settle();
  d.drag(...onRuler(w, 0), ...onRuler(w, 64)); d.settle();
  d.ctrl('a'); d.ctrl('c'); d.settle(); d.ctrl('n'); d.arm(); d.press(['d']); d.settle();
  d.ctrl('v'); d.settle();
  must([d.text(), rulerAt(w, 0).left, rulerAt(w, d.text().length).left], ['indented one\r', 64, 0], 'pasted with its margin'); d.paintOk('pasted');
};

sections.s2_files = () => {
  const w = writer({ files: { 'MINE.ASV': Buffer.from('not a Write file') } }), { d } = w;
  const wait = () => { d.run(1300); d.settle(); };
  d.str('first'); wait();
  must(String.fromCharCode(...(d.disk.get('UNTITLED.ASV') ?? []).slice(0, 4)), 'WRI2', 'an unnamed text is kept as UNTITLED.ASV');
  must(msg(d), 'Autosaved copy (.ASV)', 'said'); must(!!d.b(S.DIRTY), true, 'still changed');
  d.ctrl('s'); d.press(['\n']); d.settle();
  const saved = Array.from(d.disk.get('DOC.WRI'));
  d.str(' and more'); wait();
  must(unwri(d.disk.get('DOC.ASV'))?.s, 'first and more', 'DOC.ASV');
  must(Array.from(d.disk.get('DOC.WRI')), saved, 'DOC.WRI untouched');
  d.ctrl('s'); d.settle(); must(unwri(d.disk.get('DOC.WRI')).s, 'first and more', 'Save writes the file itself');
  d.str(' lost'); d.pick(1, 12); d.settle(); must(d.b(S.MODE), 6, 'Revert asks'); d.paintOk('the question');
  d.press(['\n']); d.settle(); must(d.text(), 'first and more lost', 'Enter is Cancel');
  d.pick(1, 12); d.settle(); d.dlgClick(1); d.settle(); must([d.text(), d.b(S.MODE)], ['first and more lost', 0], 'the right button is Cancel');
  d.pick(1, 12); d.settle(); d.dlgClick(0); d.settle(); must([d.text(), !!d.b(S.DIRTY)], ['first and more', false], 'reverted'); d.paintOk('reverted');
  d.pick(1, 14); d.settle(); must(d.b(S.MODE), 7, 'About'); d.paintOk('the About box'); d.press(['\n']); d.settle(); must(d.b(S.MODE), 0, 'gone');
  // another's file with that name is never written over
  d.ctrl('n'); d.str('x'); d.ctrl('s'); for (const c of 'mine.wri') d.chr(c); d.press(['\n']); d.settle();
  d.str('y'); wait();
  must(chars(d.disk.get('MINE.ASV')), 'not a Write file', 'MINE.ASV kept');
  must(unwri(d.disk.get('MINE.AS2'))?.s, 'x' + 'y', 'and the copy goes to the next name');
};

// ---- the second review's cases ------------------------------------------------------------------------------------------
const rawPara = (w) => { const { d } = w, s = d.text(); const page = d.memory.ram.subarray(d.peek(PAGES + 32 * d.w + S.TABP) * BANK);
  const rul = (n) => { const r = page.subarray(S.TABRUL + 32 * n, S.TABRUL + 32 * n + 32), w16 = (i) => r[i] | (r[i + 1] << 8); return { n, al: r[1], sp: r[2], nt: r[3], left: w16(4), right: w16(6), ind: (w16(8) << 16) >> 16, tabs: Array.from({ length: r[3] }, (_, i) => w16(12 + 2 * i)) }; };
  return { s, rul }; };
// an independent layout with rulers
const layoutModel = (w) => {
  const { d } = w, { s, rul } = rawPara(w), n = s.length, a = Array.from({ length: n + 1 }, (_, i) => d.pairAt(i)[1]);
  const at = d.attrs(), maxw = w.maxw(), out = [];
  const u16 = (x) => x & 0xFFFF;
  let p = 0;
  for (;;) {
    let t = s.indexOf('\r', p); if (t < 0) t = n;
    const R = rul(a[t]);
    let left = R.left + ((p === 0 || s[p - 1] === '\r') ? R.ind : 0); if (left < 0) left = 0; left = Math.min(left, maxw - 16);
    let end = maxw - R.right; if (end < left + 16) end = left + 16;
    let room = end - left, i = p, size = 0, space = 0, spSize = 0, e;
    const grow = (j) => { size = Math.max(size, at[j] & 3); };
    for (;;) {
      if (i === n) { if (i === p) grow(i); e = i; break; }
      const c = s[i];
      if (c === '\r') { if (i === p) grow(i); e = i + 1; break; }
      if (c === '\t') { const x = end - room; let st = R.tabs.find((q) => q > x); if (st === undefined) st = (Math.floor(x / 40) + 1) * 40; room = Math.max(0, room - (st - x)); grow(i); i++; space = i; spSize = size; continue; }
      const wd = adv(c, at[i]);
      if (c === ' ') { room = Math.max(0, room - wd); grow(i); i++; space = i; spSize = size; continue; }
      if (wd <= room) { room -= wd; grow(i); i++; continue; }
      if (space) { e = space; size = spSize; break; }
      if (i > p) { e = i; break; }
      room = 0; grow(i); i++;
    }
    out.push([p, size, R.n]);
    if (e === n && s[e - 1] !== '\r') break;
    if (e === n && p === e) break;
    p = e;
  }
  return out;
};
const lab = (w) => { const { d } = w; const page = (p) => d.memory.ram.subarray(d.peek(PAGES + 32 * d.w + p) * BANK); const tp = page(S.TABP);
  return Array.from({ length: d.wd(S.NL) }, (_, i) => { const o = (i & 2047) * 4, q = page(S.LINEP + (i >> 11)); return [q[o] | (q[o + 1] << 8), [6, 8, 12, 16].indexOf(q[o + 2] * 2 / (2 + tp[S.TABRUL + 32 * q[o + 3] + 2])), q[o + 3]]; }); };
const same = (w, what) => { const A = lab(w), B2 = layoutModel(w); const i = B2.findIndex((x, k) => JSON.stringify(x) !== JSON.stringify(A[k])); return ok(i < 0 && A.length === B2.length, `${what}: line ${i} lab ${JSON.stringify(A[i])} model ${JSON.stringify(B2[i])} (${A.length}/${B2.length})`); };
const setcur = (w, p) => { const { d } = w; const at = d.peek(PROGS + 16 * d.w + 2) * BANK - 0xC000; const pw = (a, v) => { d.memory.ram[at + a] = v & 255; d.memory.ram[at + a + 1] = v >> 8; }; pw(S.CUR, p); pw(S.ANCH, p); d.memory.ram[at + S.SELON] = 0; d.press(['^', ' ']); d.settle(); };

const wriRaw = (s, a, rulers) => new Uint8Array([...Buffer.from('WRI2'), 0, 1, s.length & 255, s.length >> 8, 2, rulers.length, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, ...rulers.flat(), ...Buffer.from(s, 'latin1'), ...a]);
const rawRul = ({ al = 0, sp = 0, left = 0, right = 0, ind = 0, tabs = [] }) => { const r = Array(32).fill(0), p = (i, v) => { r[i] = v & 255; r[i + 1] = (v >> 8) & 255; }; r[0] = 1; r[1] = al; r[2] = sp; r[3] = tabs.length; p(4, left); p(6, right); p(8, ind); tabs.forEach((t, i) => p(12 + 2 * i, t)); return r; };

const asv = (text) => wri2(text, [...Array(text.length).fill(1), 0], [0, 1], [[1, 0, 0]]);
const saved = (d, n) => unwri(d.disk.get(n))?.s;
const rest = (d) => { d.run(1300); d.settle(); };

sections.s2_recover = () => {                        // a copy left behind is never written over
  const kept = 'the only copy of an hour of work';
  const w = writer({ files: { 'L.WRI': wri('old', [1, 1, 1, 1]), 'L.ASV': asv(kept), 'UNTITLED.ASV': asv(kept) } }), { d } = w;
  d.str('x'); rest(d);
  must([saved(d, 'UNTITLED.ASV'), saved(d, 'UNTITLED.AS2')], [kept, 'x'], 'an untitled text goes to the second name');
  d.ctrl('n'); d.settle(); d.arm(); d.press(['d']); d.settle();
  load(w, 'l.wri'); d.settle(); must(msg(d), 'Opened. Copy kept: L.ASV', 'Open says there is a copy');
  d.str('y'); rest(d);
  must([saved(d, 'L.ASV'), saved(d, 'L.AS2')], [kept, 'yold'], 'the copy is kept, the new one beside it');
  d.str('z'); rest(d);
  must([saved(d, 'L.AS2'), d.disk.get('L.AS3') ?? null], ['yzold', null], 'its own copy is written again');
  d.pick(1, 3); d.settle(); for (const c of 'm.wri') d.chr(c); d.press(['\n']); d.settle();
  d.str('q'); rest(d);
  must([saved(d, 'M.ASV'), d.disk.get('L.AS2').length], ['yzqold', 0], 'another name, another copy; the saved text\'s own copy is emptied');
  d.ctrl('n'); d.settle(); if (d.b(S.MODE)) { d.arm(); d.press(['d']); d.settle(); }
  load(w, 'l.asv'); d.settle(); d.ctrl('s'); d.settle(); must(d.b(S.MODE), 1, 'Save of a copy asks for a name');
};

sections.s2_asvsave = () => {                        // "Save" in the question, on an opened copy
  const w = writer({ files: { 'L.ASV': asv('kept text') } }), { d } = w;
  load(w, 'l.asv'); d.settle(); d.str('Z'); d.ctrl('n'); d.settle(); d.arm(); d.press(['s']); d.settle(); d.settle();
  must([d.b(S.MODE), chars(d.disk.get('L.ASV')).slice(0, 4)], [1, 'WRI2'], 'a name is asked for, the copy is as it was');
};

sections.s2_asvfail = () => {                        // a card with no room
  const old = asv('old copy');
  OPT.disk = createMemoryDisk({ 'WRITE.LGP': LGP.WRITE, 'UNTITLED.ASV': old }, { capacity: LGP.WRITE.length + old.length + 5 });
  const d = open(); OPT.disk = null;
  d.str('new text here'); rest(d);
  must([msg(d), !!d.b(S.CHANGED), saved(d, 'UNTITLED.ASV')], ['Autosave failed', true, 'old copy'], 'said, and still to do');
  const at = d.peek(PROGS + 16 * d.w + 2) * BANK + S.MSG - 0xC000; d.memory.ram[at] = d.memory.ram[at + 1] = 0;
  rest(d); must(msg(d), 'Autosave failed', 'and tried again');
};

sections.s2_behind = () => {                         // the spare copy is made behind another window too
  const w = writer({ files: { 'NOTEPAD.LGP': LGP.NOTEPAD } }), { d } = w;
  d.str('abc'); d.settle();
  d.pick(0, 0); d.settle(); d.press(['k']); d.press(['\n']); d.settle();
  ok(d.order()[0] !== d.w, 'another window in front'); rest(d); rest(d);
  must(saved(d, 'UNTITLED.ASV'), 'abc', 'kept from behind');
  d.paintOk('the window in front is whole');
};

sections.s2_hidden = () => {                         // and while hidden by Return to desktop
  const w = writer(), { d } = w;
  d.str('abc'); d.settle();
  d.warp(d.peek16(0x6D05) + 6, 7); d.buttonDown(); d.buttonUp();
  d.warp(d.peek16(MX0) + 20, 2 * (10 + 8 * (d.peek(MN) - 1)) + 7); d.turn(); d.buttonDown(); d.buttonUp(); d.settle();
  ok(!d.isOpen(), 'hidden'); rest(d);
  must(saved(d, 'UNTITLED.ASV'), 'abc', 'kept while hidden');
  d.paintOk('the desktop is whole');
};

sections.s2_dropp = () => {                          // a key while text is dragged
  const w = writer(), { d } = w;
  d.str('one two three\rfour five six\rseven eight'); d.settle(); d.run(60);
  d.clickIn(TX + 3, TY + 3); d.clickIn(TX + 3, TY + 3); d.settle(); d.run(60);
  const g = d.g(); d.warp(g.x + TX + 6, 2 * (g.y + TY + 3)); d.buttonDown(); d.warp(g.x + TX + 60, 2 * (g.y + TY + 19)); d.turn(); d.turn();
  d.chr('Q'); d.settle(); d.buttonUp(); d.settle();
  must(d.wd(S.CARET), d.wd(S.CUR), 'the caret shows where typing goes');
  d.str('abc'); d.settle(); must(d.wd(S.CARET), d.wd(S.CUR), 'still after typing on');
};

sections.s2_wrap = () => {                           // Return at a wrapped line's start, against a layout with rulers
  for (const ind of [32, 0]) {
    const w = writer(), { d } = w; d.str(para + ' ' + para); d.settle();
    if (ind) { d.drag(...onRuler(w, 0, true), ...onRuler(w, ind, true)); d.settle(); }
    same(w, `indent ${ind}: before`);
    setcur(w, lab(w)[2][0]); d.press(['\n']); d.settle();
    same(w, `indent ${ind}: Return at the start of a wrapped line`);
    d.nkPress(NK.del); d.settle(); same(w, `indent ${ind}: and deleted again`);
  }
};

sections.s2_tabs = () => {
  const w = writer(), { d } = w; d.str(para); d.settle();
  const two = () => { d.click(...onRuler(w, 80)); d.settle(); d.click(...onRuler(w, 120)); d.settle(); };
  const slow = (from, to) => { const y = onRuler(w, from)[1]; d.warp(onRuler(w, from)[0], y); d.buttonDown(); for (let x = from + 4; x <= to; x += 4) { d.warp(onRuler(w, x)[0], y); d.turn(); } d.buttonUp(); d.settle(); };
  two(); slow(80, 160); must(rulerAt(w, 0).tabs, [120, 160], 'dragged across another: both remain');
  slow(160, 120) ; d.drag(...onRuler(w, 160), ...onRuler(w, 120)); d.settle(); must(rulerAt(w, 0).tabs, [120], 'let go on another: one');
  d.click(...onRuler(w, 104)); d.settle(); must(rulerAt(w, 0).tabs, [104, 120], 'two again');
  d.ctrl('y'); d.str('a'); d.str('p'); d.str('p'); d.str('p');
  must(rulerAt(w, 0).tabs, [120, 136], 'keyed across another: stepped over');
};

sections.s2_wild = () => {                           // another program's WRI2 with tabs past any place
  const s = 'a\t\tc some words here\tand on until the line has wrapped at least once, or twice, it does\rlast\tone';
  const cr = s.indexOf('\r'), a = Array.from({ length: s.length + 1 }, (_, i) => (i === cr || i === s.length ? 0 : 1));
  for (const tabs of [[65535], [65500, 65510]]) {
    const w = writer({ files: { 'W.WRI': wriRaw(s, a, [rawRul({ tabs })]) } }), { d } = w;
    let st; try { load(w, 'w.wri'); d.settle(); st = msg(d); } catch (e) { st = 'hung: ' + e.message; }
    must(st, 'Opened', `tabs ${tabs}`);
    if (st !== 'Opened') continue;
    ok(rulerAt(w, 0).tabs.every((t) => t <= 1023), 'the tabs are held'); d.paintOk('painted');
  }
};

sections.s2_slot = () => {                           // a ruler's place handed out again: nothing remembered of it holds
  const w = writer(), { d } = w;
  d.str('indented one\r'); d.settle(); d.press(['^', ' ']); d.clickIn(TX + 3, TY + 3); d.settle();
  d.drag(...onRuler(w, 0), ...onRuler(w, 64)); d.settle();
  d.ctrl('a'); d.ctrl('c'); d.settle(); d.ctrl('n'); d.arm(); d.press(['d']); d.settle();
  const page = d.peek(PAGES + 32 * d.w + S.TABP) * BANK;
  d.memory.ram.fill(0, page + S.TABRUL + 32, page + S.TABRUL + 32 * 192);
  const at = (a) => d.peek(PROGS + 16 * d.w + 2) * BANK + a - 0xC000;
  d.memory.ram[at(S.NRUL)] = 192;
  const res = d.peek(PROGS + 16 * d.w) * BANK + S.RCOK - 0x8000; d.memory.ram[res] = 1;
  d.ctrl('v'); d.settle();
  must([d.text(), d.memory.ram[res]], ['indented one\r', 0], 'pasted into a full table');
};

// ---- pages: breaks, header and footer, page numbers, page view, printing them (API 15) -----------------------------------
// the line table's height bytes: units, $40 starts a page, $80 a break after it
const lineBytes = (d) => {
  const n = d.wd(S.NL);
  return Array.from({ length: n }, (_, i) => d.memory.ram[d.peek(PAGES + 32 * d.w + S.LINEP + (i >> 11)) * BANK + (i & 2047) * 4 + 2]);
};
const pageStarts = (d) => lineBytes(d).map((v, i) => (v & 0x40 ? i : -1)).filter((i) => i >= 0);
const lineStarts = (d) => d.lines().map((l) => l.s);
// which lines start a page, worked out again from their heights and breaks
const startsFrom = (d) => {
  const b = lineBytes(d), ph = d.b(S.PAGE) ? 349 : 324, out = [];
  let acc = 0;
  b.forEach((v, i) => { const h = v & 63; if (i && (acc + h > ph || b[i - 1] & 0x80)) { out.push(i); acc = 0; } acc += h; });
  return out;
};
const pagesOk = (d, what) => { must(pageStarts(d), startsFrom(d), what + ': where the pages start'); must(d.wd(S.NPG), startsFrom(d).length + 1, what + ': how many'); };
const statusOf = (d) => d.mem(S.STBUF, 90).map((c) => String.fromCharCode(c)).join('').split('\0')[0];
const choose = (d, row) => { d.pick(2, row); d.settle(); };
const ED = { find: 8, next: 9, prev: 10, change: 11, break: 13, header: 14, footer: 15, numbers: 16, view: 17 };
const ps = (d, name) => Buffer.from(d.disk.get(name) ?? []).toString('latin1');
const printIt = (d) => { d.ctrl('p'); d.arm(); d.press(['\n']); d.settle(); if (d.b(S.MODE) === 3) { d.press(['\n']); d.settle(); } for (let i = 0; i < 100 && !msg(d).startsWith('Printed'); i++) d.run(10); d.settle(); };

sections.pg_break = () => {
  const w = writer(), { d } = w;
  d.str('one two\rthree'); d.settle(); pagesOk(d, 'short'); must(d.wd(S.NPG), 1, 'one page');
  must(statusOf(d).replace(/^.*(Page .*)$/, '$1'), 'Page 1 of 1', 'the status line');
  d.ctrl('d'); d.settle();
  must([d.text(), d.wd(S.CUR)], ['one two\rthree\r', 14], 'a break at the end of a paragraph puts a return in');
  must([d.wd(S.NPG), pageStarts(d)], [2, [2]], 'two pages'); pagesOk(d, 'broken'); d.paintOk('a break, drawn');
  must(statusOf(d).replace(/^.*(Page .*)$/, '$1'), 'Page 2 of 2', 'on the second');
  d.str('four'); d.settle(); d.paintOk('typed on page 2');
  d.ctrl('z'); d.settle(); d.ctrl('z'); d.settle(); d.str('x'); d.settle(); pagesOk(d, 'after undo');
  d.nkPress(NK.del); d.settle(); must([d.text(), d.wd(S.NPG)], ['one two\rthree\r', 2], 'the break stays');
  // Delete just after a break takes the break first, then the return
  d.nkPress(NK.del); d.settle(); must([d.text(), d.wd(S.NPG)], ['one two\rthree\r', 1], 'Delete takes the break'); d.paintOk('gone');
  d.ctrl('z'); d.settle(); must(d.wd(S.NPG), 2, 'and Undo brings it back'); pagesOk(d, 'back');
  d.nkPress(NK.del); d.nkPress(NK.del); d.settle(); must(d.text(), 'one two\rthree', 'then the return');
  // in the middle of a paragraph; at a paragraph's start no return is added
  d.nkPress(NK.left); d.nkPress(NK.left); choose(d, ED.break);
  must([d.text(), pageStarts(d)], ['one two\rthr\ree', [2]], 'split by a break');
  choose(d, ED.break); must([d.text(), d.wd(S.NPG)], ['one two\rthr\ree', 2], 'a second time changes nothing');
  d.nkPress(NK.up); d.nkPress(NK.left, { ctrl: true }); choose(d, ED.break);
  must([d.text(), pageStarts(d)], ['one two\rthr\ree', [1, 2]], 'at a paragraph start: the return before takes it'); pagesOk(d, 'two breaks'); d.paintOk('two breaks');
  // a Return inside a paragraph that has a break after it: still one break, at its end
  d.nkPress(NK.left); d.nkPress(NK.left); d.str('\r'); d.settle();
  must([d.wd(S.NPG), d.wd(S.NL)], [3, 4], 'Return does not double a break'); pagesOk(d, 'returned');
  d.ctrl('z'); d.settle(); must(d.wd(S.NPG), 3, 'undone, the breaks stay'); pagesOk(d, 'undone');
  // saved and opened again
  d.ctrl('s'); d.press(['\n']); d.settle();
  const f = unwri(d.disk.get('DOC.WRI'));
  must([f?.breaks, f?.header, f?.footer], [[7, 11], '', ''], 'the breaks in the file');
  d.ctrl('n'); d.settle(); must(d.wd(S.NPG), 1, 'new: none');
  load(w, 'doc.wri'); must([d.text(), pageStarts(d)], ['one two\rthr\ree', [1, 2]], 'opened again'); d.paintOk('opened');
  printIt(d);
  const got = parsePs(ps(d, 'DOC.PS'));
  must(got?.map((p) => p.map((r) => r.text).join('|')), ['one|two', 'thr', 'ee'], 'printed on three pages');
};

// a long document: pages by their height, printed where they stand, header, footer and numbers
sections.pg_long = () => {
  const s = longText(9000), attrs = longAttrs(9000);
  const w = opened('P.WRI', s, attrs), { d, m } = w;
  pagesOk(d, 'opened'); ok(d.wd(S.NPG) >= 4, `several pages (${d.wd(S.NPG)})`);
  printIt(d); samePages(ps(d, 'P.PS'), modelPages(w, 0), 'no header');
  const type = (t) => { for (const c of t) d.chr(c); d.settle(); };
  choose(d, ED.header); must(d.b(S.MODE), 8, 'typing a header'); type('A draft, page #'); d.paintOk('the prompt');
  must(statusOf(d), 'Header (# = page number): A draft, page #_', 'the prompt');
  d.nkPress(NK.del); type('#'); d.press(['\n']); d.settle(); must([d.b(S.MODE), d.b(S.DIRTY)], [0, 1], 'entered');
  choose(d, ED.numbers); must(d.mem(S.FTR, 3), [1, 35, 0], 'Page numbers puts # in the footer'); d.paintOk('set');
  printIt(d); samePages(ps(d, 'P.PS'), modelPages(w, 0, { header: 'A draft, page #', footer: '#' }), 'header and footer');
  const g = pages(ps(d, 'P.PS'));
  if (g) must([g.status, g.out, g.n], [0, '', d.wd(S.NPG)], 'ghostscript: the same pages');
  choose(d, ED.footer); type('zz'); d.esc(); d.settle(); must([d.b(S.MODE), d.mem(S.FTR, 3)], [0, [1, 35, 0]], 'Esc keeps it as it was');
  choose(d, ED.numbers); must(d.b(S.FTR), 0, 'and takes it away');
  choose(d, ED.footer); type('The end of #'); d.press(['\n']); d.settle();
  choose(d, ED.numbers); must(d.b(S.FTR), 12, 'a footer of its own is left alone');
  d.ctrl('s'); d.settle(); d.settle();
  const f = unwri(d.disk.get('P.WRI'));
  must([f.header, f.footer, f.s], ['A draft, page #', 'The end of #', s], 'saved');
  d.ctrl('n'); d.settle(); must([d.b(S.HDR), d.b(S.FTR)], [0, 0], 'new: none');
  load(w, 'p.wri'); must([d.b(S.HDR), d.b(S.FTR), msg(d)], [15, 12, 'Opened'], 'opened again');
  // A4: other pages
  d.pick(1, 10); d.settle(); must(d.b(S.PAGE), 1, 'A4'); pagesOk(d, 'A4'); d.paintOk('A4');
  printIt(d); samePages(ps(d, 'P.PS'), modelPages(w, 1, { header: 'A draft, page #', footer: 'The end of #' }), 'A4');
};

sections.pg_view = () => {
  const s = longText(9000), attrs = longAttrs(9000);
  const w = opened('P.WRI', s, attrs), { d } = w;
  choose(d, ED.header); for (const c of 'head #') d.chr(c); d.press(['\n']); d.settle();
  choose(d, ED.numbers);
  d.ctrl('f'); d.settle(); must(d.b(S.PVIEW), 1, 'page view'); d.paintOk('page view, the top');
  const go = (k, n, what, every = 1) => { for (let i = 0; i < n; i++) { d.nkPress(NK[k]); if (i % every === 0) d.paintOk(`${what} ${i}`); } pagesOk(d, what); };
  go('pgdn', 14, 'page down', 2); go('down', 30, 'down', 3); go('pgup', 4, 'page up'); go('up', 25, 'up', 4);
  for (const c of 'typed in page view ') d.chr(c); d.settle(); d.paintOk('typed'); pagesOk(d, 'typed');
  d.str('\r\r\r'); d.settle(); d.paintOk('returns'); d.ctrl('d'); d.settle(); d.paintOk('a break'); pagesOk(d, 'a break');
  d.str('after'); d.settle(); d.paintOk('after it'); d.ctrl('z'); d.settle(); d.paintOk('undone');
  // the scroll bar to the end: the last footer
  const g = d.g(); d.clickIn(g.w - 8, TY + Math.max(6, g.h - 46) - 1); d.settle(); d.paintOk('the foot of the document');
  d.nkPress(NK.pgdn); d.nkPress(NK.pgdn); d.settle(); d.paintOk('past it');
  const at = d.wd(S.TOP); d.click(g.x + TX + 40, 2 * (g.y + TY + 4)); d.settle(); d.paintOk('a click'); ok(d.wd(S.TOP) >= at - 1, 'the click keeps the place');
  d.ctrl('f'); d.settle(); must(d.b(S.PVIEW), 0, 'off'); d.paintOk('draft again');
  // a narrow window wraps to itself and says so; printing is still the paper's
  const h = d.g(); d.drag(h.x + h.w - 5, 2 * (h.y + h.h) - 4, h.x + h.w - 205, 2 * (h.y + h.h) - 4); d.settle();
  ok(statusOf(d).endsWith('(narrow)'), `narrow said: ${statusOf(d)}`); d.paintOk('narrow');
  const top = d.wd(S.TOP), lines = lineStarts(d);
  printIt(d);
  must([lineStarts(d), d.wd(S.TOP)], [lines, top], 'the window as it was'); d.paintOk('printed from a narrow window');
  const narrow = ps(d, 'P.PS');
  d.ctrl('f'); d.settle(); ok(d.g().w >= 498, 'page view widens the window'); ok(!statusOf(d).includes('narrow'), 'as printed'); d.paintOk('widened');
  printIt(d); ok(ps(d, 'P.PS') === narrow, 'the same file from either');
};

sections.pg_copy = () => {                          // the autosave copy is emptied by a good Save, and an empty one is free
  const w = writer({ files: { 'L.WRI': wri('old', [1, 1, 1, 1]) } }), { d } = w;
  load(w, 'l.wri'); d.str('x'); rest(d);
  must(saved(d, 'L.ASV'), 'xold', 'a copy');
  d.ctrl('s'); d.settle(); d.settle(); must([msg(d), d.disk.get('L.ASV')?.length], ['Saved', 0], 'emptied by Save');
  d.ctrl('n'); d.settle(); load(w, 'l.wri'); must(msg(d), 'Opened', 'an empty copy is not spoken of');
  d.str('y'); rest(d); must([saved(d, 'L.ASV'), d.disk.get('L.AS2') ?? null], ['yxold', null], 'and its name is used again');
  for (let i = 0; i < 12; i++) { d.str('z'); rest(d); d.ctrl('s'); d.settle(); d.settle(); }
  must([d.disk.get('L.AS2') ?? null, d.disk.get('L.ASV').length], [null, 0], 'copies do not pile up');
};

sections.pg_tabs = () => {                          // many tabs: each stop found at once
  const s = '\t'.repeat(1000), w = writer({ files: { 'T.WRI': wri(s, Array(1001).fill(1)) } }), { d } = w;
  load(w, 't.wri'); d.settle();
  const t = d.m.bus.ticks; d.nk; const start = d.m.bus.ticks;
  let frames = 0; d.down(['q']); d.run(3); d.up(['q']); frames = 3;
  while (d.wd(S.LEN) !== 1001 && frames < 600) { d.run(1); frames++; }
  for (let i = 0; i < 4; i++) d.turn();
  d.settle();
  console.log(`     write: a letter before 1000 tabs: ${frames} frames until it is in`);
  d.str('r'); d.settle(); d.paintOk('tabs');
  ok(frames < 120, `quick enough: ${frames} frames`);
};

// ---- Find and Change ----------------------------------------------------------------------------------------------
const word1 = (c) => /[A-Za-z0-9]/.test(c ?? '');
const hits = (s, p, { cs = false, word = false } = {}) => {
  const out = [], t = cs ? s : s.toUpperCase(), q = cs ? p : p.toUpperCase();
  for (let i = t.indexOf(q); i >= 0; i = t.indexOf(q, i + 1)) if (!word || (!word1(s[i - 1]) && !word1(s[i + p.length]))) out.push(i);
  return out;
};
const apart = (at, len) => { let end = 0; return at.filter((i) => i >= end && !!(end = i + len)); };
// the model's text with each place (in order) changed, in the first old letter's style
const changed = (s, a, at, len, to) => {
  for (const i of [...at].reverse()) { const st = a[i]; s = s.slice(0, i) + to + s.slice(i + len); a = [...a.slice(0, i), ...Array(to.length).fill(st), ...a.slice(i + len)]; }
  return [s, a];
};
const fieldSet = (d, was, now) => { for (let i = 0; i < was.length; i++) d.nkPress(NK.del); for (const c of now) d.chr(c); };
const item = (d, i) => d.click(d.peek16(DBX) + d.peek(DTX) + 6, 2 * (d.peek(DBY) + d.peek(DIY) + 4 + 10 * i));
const button = (d, i) => { d.dlgClick(i); d.settle(); };
const finder = (w) => {
  const { d, m } = w;
  let pat = '', rep = '';
  const sel = (at, len) => { m.anch = at; m.cur = at + len; m.selon = true; m.goal = null; m.setCursty(); w.visible(); };
  return {
    open(p, { cs, word } = {}) {                    // the Find box, up, the pattern in it
      d.ctrl('w'); d.settle(); must(d.b(S.MODE), 10, 'the Find box');
      d.arm(); if (cs) item(d, 0); if (word) item(d, 1);
      fieldSet(d, pat, p); pat = p;
    },
    enter() { d.press(['\n']); d.settle(); },
    chg(to) { d.ctrl('h'); d.settle(); must(d.b(S.MODE), 11, 'the Change box'); if (to !== undefined) { fieldSet(d, rep, to); rep = to; } },
    next() { d.ctrl('q'); d.settle(); },
    sel, get pat() { return pat; }, get rep() { return rep; },
  };
};

sections.find_basic = () => {
  const s = 'The cat sat. Concatenate the CAT,\rcat-like; scat.\rA category of cats; the cat';
  const attrs = Array.from({ length: s.length + 1 }, (_, i) => [1, 1 | B, 2, 1 | I, 1][Math.floor(i / 7) % 5]);
  const w = opened('F.WRI', s, attrs), { d, m } = w, f = finder(w);
  const all = hits(s, 'cat');
  f.open('cat'); d.paintOk('the Find box'); f.enter();
  f.sel(all[0], 3); w.check('found the first'); must(msg(d), '', 'nothing to say');
  for (const at of all.slice(1)) { f.next(); f.sel(at, 3); w.check('next ' + at); }
  f.next(); f.sel(all[0], 3); w.check('round to the top'); must(msg(d), 'Found, from the top', 'said');
  choose(d, ED.prev); f.sel(all.at(-1), 3); w.check('previous, round to the end'); must(msg(d), 'Found, from the end', 'said');
  choose(d, ED.prev); f.sel(all.at(-2), 3); w.check('previous');
  // match case, whole word (the marks stay)
  w.escape(); w.moveTo(0);
  f.open('cat', { cs: true, word: true }); f.enter();
  const cw = hits(s, 'cat', { cs: true, word: true });
  ok(cw.length >= 2 && cw.length < all.length, 'some are left out');
  f.sel(cw[0], 3); w.check('case and word');
  for (const at of cw.slice(1)) { f.next(); f.sel(at, 3); w.check('case and word, next'); }
  // not there
  w.escape(); f.open('dog'); f.enter(); must([msg(d), d.b(S.SELON)], ['Not found', 0], 'not found');
  w.check('unmoved', { paint: false });
  d.ctrl('w'); d.settle(); d.esc(); d.settle(); must(d.b(S.MODE), 0, 'Esc closes');
  const g = d.g(); ok(g, 'alive'); must([d.text(), m.dirty], [s, false], 'finding changes nothing');
};

sections.find_change = () => {
  const s = 'one two one, ONE two onetwo one\rand one more one';
  const attrs = Array.from({ length: s.length + 1 }, (_, i) => [1, 1 | B, 2, 1 | U][Math.floor(i / 5) % 4]);
  const w = opened('F.WRI', s, attrs), { d, m } = w, f = finder(w);
  f.open('one'); f.enter(); f.sel(0, 3); w.check('found');
  // Change: the selected one, and on to the next
  f.chg('three'); d.paintOk('the Change box'); f.enter();
  [m.s, m.a] = changed(s, m.a, [0], 3, 'three'); m.dirty = true; w.visible();
  let at = hits(m.s, 'one').find((i) => i >= 5); f.sel(at, 3); w.check('changed one, the next found'); must(msg(d), 'Changed', 'said');
  d.ctrl('z'); d.settle(); m.s = s; m.a = plain(s, attrs); m.selon = false; m.cur = 3; m.setCursty(); w.visible();
  w.check('undone exactly'); must(d.b(S.UKIND), 0, 'one level');
  // Change with no match selected only finds
  f.chg(); f.enter(); at = hits(m.s, 'one').find((i) => i >= 3); f.sel(at, 3); w.check('found, not changed');
  // Change All: longer, shorter, nothing
  for (const to of ['eleven!', 'I', '', 'one']) {
    const before = [m.s, [...m.a]], places = apart(hits(m.s, f.pat), 3);
    f.chg(to); button(d, 0);
    [m.s, m.a] = changed(m.s, m.a, places, 3, to); m.dirty = true; m.selon = false; m.cur = places.at(-1) + to.length + (places.length - 1) * (to.length - 3); m.goal = null; m.setCursty(); w.visible();
    w.check(`all to "${to}"`); must(msg(d), `Changed ${places.length}`, 'how many');
    d.ctrl('z'); d.settle(); [m.s, m.a] = before; m.selon = false; m.cur = places.at(-1) + 3; m.setCursty(); w.visible();
    w.check(`"${to}" undone`);
  }
  // then typing, and Undo of that, are as ever
  w.escape(); w.moveTo(0); w.str('xy'); w.check('typed after'); w.undo(); w.check('and undone');
  // from the Find box's button
  f.open('two'); button(d, 0); must(d.b(S.MODE), 11, 'Change... goes to the Change box'); d.esc(); d.settle(); must([d.b(S.MODE), d.text()], [0, m.s], 'Cancel changes nothing');
};

sections.find_long = () => {
  const s = longText(20000), attrs = longAttrs(20000);
  const w = opened('L.WRI', s, attrs), { d, m } = w, f = finder(w);
  const same = (t, a, what) => { must(d.text() === t, true, what + ': the text'); must(d.attrs().join() === a.join(), true, what + ': the styles'); must(d.lines().map((l) => l.s), w.lines().map((l) => l.s), what + ': the lines'); };
  const timed = (go, done) => { let n = 0; go(); while (!done() && n < 3000) { d.run(1); n++; } for (let i = 0; i < 4; i++) d.turn(); d.settle(); return n; };
  f.open('processor', { word: true });
  let t = timed(() => d.press(['\n'], 1), () => d.b(S.SELON));
  const places = apart(hits(s, 'processor', { word: true }), 9);
  console.log(`     write: Change All of ${places.length} in ${s.length}`);
  const before = [m.s, [...m.a]];
  for (const to of ['unit', 'microprocessor']) {
    f.chg(to); d.arm();
    d.dlgClick(0); d.settle(); d.run(100); d.settle();
    [m.s, m.a] = changed(before[0], before[1], places, 9, to);
    m.selon = false; m.cur = places.at(-1) + to.length + (places.length - 1) * (to.length - 9);
    same(m.s, m.a, `all to ${to}`); must(msg(d), `Changed ${places.length}`, 'how many'); d.paintOk('after ' + to);
    t = timed(() => { d.ctrl('z'); }, () => d.wd(S.LEN) === s.length);
    d.run(50); d.settle(); [m.s, m.a] = before; m.cur = places.at(-1) + 9;
    same(m.s, m.a, `${to} undone`); d.paintOk('undone');
  }
  d.ctrl('s'); d.settle(); d.settle(); const g = unwri(d.disk.get('L.WRI')); must(g?.s === before[0], true, 'saved');
};

// one that will not fit, and one whose Undo will not: refused, nothing touched, and the earlier Undo stands
sections.find_full = () => {
  const s = longText(30000), attrs = longAttrs(30000);
  const w = opened('L.WRI', s, attrs), { d } = w, f = finder(w);
  d.str('q'); d.settle(); const typed = d.text(), ta = d.attrs();
  for (const [p, to, said] of [['a', 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', 'Not changed: over 32000 characters'], ['e', 'a', 'Not changed: too many to Undo']]) {
    f.open(p); d.press(['\n']); d.settle(); w.escape();
    const kind = d.b(S.UKIND);
    f.chg(to); button(d, 0);
    must([msg(d), d.b(S.MODE), d.b(S.UKIND)], [said, 5, kind], 'refused in a box'); d.paintOk('refused');
    d.press(['\n']); d.settle(); same2(d, typed, ta);
  }
  d.ctrl('z'); d.settle(); must(d.text() === s, true, 'the typing before is still undone');
};
const same2 = (d, t, a) => { must(d.text() === t, true, 'untouched'); must(d.attrs().join() === a.join(), true, 'styles untouched'); };

// Notepad's Find: in either case unless asked, on from the caret and round to the top
sections.find_notepad = () => {
  const d = open({ programs: ['NOTEPAD'] });
  const at = () => [d.wd(0xC004), d.wd(0xC002), d.b(0xC006)];
  d.str('one Two one TWO'); d.settle();
  d.ctrl('w'); d.settle(); must(d.b(0xC014), 4, 'the box'); d.arm(); for (const c of 'two') d.chr(c); d.paintOk('the box'); d.press(['\n']); d.settle();
  must(at(), [4, 7, 1], 'round to the top'); d.paintOk('chosen');
  d.ctrl('q'); d.settle(); must(at(), [12, 15, 1], 'the next');
  d.ctrl('q'); d.settle(); must(at(), [4, 7, 1], 'round again');
  d.ctrl('w'); d.settle(); d.arm(); d.click(d.peek16(DBX) + d.peek(DTX) + 6, 2 * (d.peek(DBY) + d.peek(DIY) + 4)); d.press(['\n']); d.settle();
  must(at(), [4, 7, 1], 'case matched: "two" is nowhere'); must(d.b(0xC014), 0, 'closed');
  d.ctrl('w'); d.settle(); for (let i = 0; i < 3; i++) d.nkPress(NK.del); for (const c of 'Two') d.chr(c); d.press(['\n']); d.settle();
  must(at(), [4, 7, 1], 'found with its case'); d.paintOk('done');
  d.ctrl('w'); d.settle(); d.esc(); d.settle(); must([d.b(0xC014), d.wd(0xC000)], [0, 15], 'Cancel');
};

sections.find_low = () => {                          // a very low window in page view: the typing line stays above the status
  const w = writer(), { d } = w;
  d.ctrl('f'); d.settle(); d.str('low'); d.settle(); must(d.b(S.RGAP), 10, 'the gap above, in a tall window');
  let h = d.g(); d.drag(h.x + h.w - 5, 2 * (h.y + h.h) - 4, h.x + h.w - 5, 2 * (h.y + 57)); d.settle();
  for (const c of ' line') d.chr(c); d.settle();
  console.log(`     write: low window h ${d.g().h}, room ${d.b(S.AREAH)}`);
  must(d.b(S.RGAP), 0, 'no gap above'); ok(d.b(S.AREAH) >= 8 && d.b(S.AREAH) < 18, 'low: ' + d.b(S.AREAH)); d.paintOk('low window');
  d.str('\rnext'); d.settle(); d.paintOk('a second line');
  d.pick(2, ED.view); d.settle(); d.paintOk('draft');
};

// BREAK held through a search that finds a first letter everywhere: the program is busy, not stuck
const holdFrom = (d, start, frames = 900) => { start(); d.run(3); d.down(['^', ' ']); d.run(frames); d.up(['^', ' ']); d.run(300); d.settle(); };
const tapQ = (d) => () => { d.nk[2] |= 2; d.down(['q']); d.run(2); d.up(['q']); d.nk[2] &= ~2; };
const enterTap = (d) => () => { d.down(['\n']); d.run(3); d.up(['\n']); };

sections.find_break = () => {
  const s = 'a'.repeat(32000), w = opened('L.WRI', s, Array(s.length + 1).fill(1)), { d } = w, f = finder(w);
  const kept = (what) => { ok(d.isOpen(), `${what}: still open`); must(d.isOpen() && d.wd(S.LEN), 32000, `${what}: the text`); must(msg(d), 'Not found', what); };
  f.open('ab'); holdFrom(d, enterTap(d)); kept('find');
  holdFrom(d, tapQ(d)); kept('next');
  const tx = d.peek16(0x6D03 + 4); d.warp(tx + 6, 7); d.buttonDown(); d.buttonUp(); d.warp(d.peek16(MX0) + 20, 2 * (10 + 8 * ED.prev) + 7); d.turn();
  holdFrom(d, () => { d.nk[1] |= 0x80; d.run(3); d.nk[1] = 0; }); kept('previous');
};

sections.find_break_note = () => {
  const d = open({ programs: ['NOTEPAD'], files: { 'A.TXT': new Uint8Array(Buffer.from('a'.repeat(7600))) } });
  d.ctrl('o'); d.settle(); d.arm(); d.str('a.txt'); d.press(['\n']); d.settle(); d.settle();
  must(d.wd(0xC000), 7600, 'opened');
  d.ctrl('w'); d.settle(); d.arm(); for (const c of 'a'.repeat(30) + 'b') d.chr(c); holdFrom(d, enterTap(d), 600);
  ok(d.isOpen(), 'find: still open'); must(d.isOpen() && d.wd(0xC000), 7600, 'the text');
  holdFrom(d, tapQ(d), 600); ok(d.isOpen(), 'next: still open'); must(d.isOpen() && d.wd(0xC000), 7600, 'the text');
};

// Cancel leaves the boxes' words and marks as they were
sections.find_cancel = () => {
  const w = opened('F.WRI', 'one two one', Array(12).fill(1)), { d } = w, f = finder(w);
  const str = (a, n = 32) => { let t = ''; for (let i = 0; i < n && d.b(a + i); i++) t += String.fromCharCode(d.b(a + i)); return t; };
  f.open('one'); d.press(['\n']); d.settle();
  d.ctrl('w'); d.settle(); d.arm(); item(d, 0); item(d, 1); for (const c of 'xyz') d.chr(c); d.esc(); d.settle();
  must([str(S.FPAT), d.b(S.FCASE), d.b(S.FWORD), d.b(S.MODE)], ['one', 0, 0, 0], 'Esc in the Find box');
  d.ctrl('w'); d.settle(); d.arm(); for (const c of 'xyz') d.chr(c); button(d, 1); must(str(S.FPAT), 'one', 'the Cancel button');
  d.ctrl('h'); d.settle(); d.arm(); for (const c of '1') d.chr(c); button(d, 0); must(str(S.FRPL), '1', 'used'); d.ctrl('z'); d.settle();
  d.ctrl('h'); d.settle(); d.arm(); for (const c of '23') d.chr(c); d.esc(); d.settle(); must([str(S.FRPL), d.text()], ['1', 'one two one'], 'Esc in the Change box');

  const n = open({ programs: ['NOTEPAD'] }), sym = noteSym(), note = () => { let t = ''; for (let i = 0; n.b(sym.FPAT + i); i++) t += String.fromCharCode(n.b(sym.FPAT + i)); return t; };
  n.str('one'); n.ctrl('w'); n.settle(); n.arm(); for (const c of 'one') n.chr(c); n.press(['\n']); n.settle();
  n.ctrl('w'); n.settle(); n.arm(); n.click(n.peek16(DBX) + n.peek(DTX) + 6, 2 * (n.peek(DBY) + n.peek(DIY) + 4)); for (const c of 'xyz') n.chr(c); n.esc(); n.settle();
  must([note(), n.b(sym.FCASE)], ['one', 0], 'Esc in Notepad');
};
const noteSym = () => {
  execFileSync('sjasmplus', ['--nologo', '--msg=none', '-Isrc', '-Iprograms', `-DOUT="${SYM}.n.bin"`, `--sym=${SYM}.n`, 'programs/notepad.asm'], { cwd: root });
  const out = Object.fromEntries(readFileSync(SYM + '.n', 'utf8').split('\n').map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((m) => [m[1], parseInt(m[2], 16) & 0xFFFF]));
  rmSync(SYM + '.n'); rmSync(SYM + '.n.bin', { force: true });
  return out;
};

// the widest word a box can be given stays inside the Change box
sections.find_wide = () => {
  const w = writer(), { d } = w, f = finder(w);
  d.str('x'); d.settle();
  for (const c of ['W', 'M', 'm']) {
    f.open(c.repeat(31)); d.press(['\n']); d.settle(); d.ctrl('h'); d.settle(); must(d.b(S.MODE), 11, 'the Change box');
    let t = ''; for (let i = 0; d.b(S.QBUF + i); i++) t += String.fromCharCode(d.b(S.QBUF + i));
    const px = [...t].reduce((a, ch) => a + UIW[ch.charCodeAt(0) - 32], 0);
    ok(px <= 312 && t.startsWith('Change "' + c) && t.endsWith('..." to:'), `${c}: ${px} pixels, ${t}`); d.paintOk('a wide word');
    d.esc(); d.settle();
  }
};
const UIW = read('build/font.bin');

// ---- stage 7: pictures ------------------------------------------------------------------------------------------
const PIC = { ins: 6, paste: 7 };
const PAL7 = [...Array(16)].flatMap((_, i) => [(i * 16) & 255, (255 - i * 13) & 255, (i * 77) & 255]);
const dot = (x, y) => ((x >> 3) + (y >> 2) * 3 + ((x * y) >> 9)) % 14 + 1;
// Paint's picture clipboard, as K_PICPUT leaves it
function setClip(d, w, h, px = dot, pal = PAL7) {
  const block = [...Buffer.from('LPIC'), 1, 0, w & 255, w >> 8, h & 255, h >> 8, ...pal];
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x += 2) block.push((px(x, y) << 4) | px(x + 1, y));
  const need = Math.ceil(block.length / BANK);
  const bmap = () => d.bytes(BMAP, NBANK);
  let first = -1;
  for (let b = NBANK - need; b >= POOL && first < 0; b--) if (bmap().slice(b, b + need).every((v) => !v)) first = b;
  for (let i = 0; i < need; i++) d.poke(BMAP + first + i, 255);
  d.memory.ram.set(block, first * BANK);
  const at = (n, i) => 6 * BANK + (sym.get('pict.' + n) & 0x1FFF) + i;
  d.memory.ram[at('PICB', 0)] = first; d.memory.ram[at('PICN', 0)] = need;
  for (const [n, v] of [['PICWW', w], ['PICHH', h]]) { d.memory.ram[at(n, 0)] = v & 255; d.memory.ram[at(n, 1)] = v >> 8; }
  d.run(3); d.settle();                               // (the menu is greyed from the next turn)
}
// the size a picture is kept at, and the factor
const fit = (w, h) => { let f = 1; while ((Math.floor(w / f) & ~1) > 448 || Math.floor(h / f) > 240) f++; return { f, w: Math.max(2, Math.floor(w / f) & ~1), h: Math.max(1, Math.floor(h / f)) }; };
const entry = (d, slot) => { const [page, n, wl, wh, hl, hh, stride, rpp] = d.mem(0xD1F0 + 8 * slot, 8); return { page, n, w: wl | (wh << 8), h: hl | (hh << 8), stride, rpp }; };
const pageOf = (d, p) => d.peek(0x7E00 + 32 * d.w + p) * BANK;
const rowOf = (d, e, y) => Array.from(d.memory.ram.slice(pageOf(d, e.page + Math.floor(y / e.rpp)) + 64 + (y % e.rpp) * e.stride, pageOf(d, e.page + Math.floor(y / e.rpp)) + 64 + (y % e.rpp) * e.stride + e.stride));
const wantRow = (w, h, y, px = dot) => { const k = fit(w, h); return Array.from({ length: k.w / 2 }, (_, i) => (px(2 * i * k.f, y * k.f) << 4) | px((2 * i + 1) * k.f, y * k.f)); };
const picIs = (d, slot, w, h, what, px = dot) => {
  const k = fit(w, h), e = entry(d, slot);
  must([e.w, e.h], [k.w, k.h], what + ': the size');
  let bad = -1;
  for (let y = 0; y < k.h && bad < 0; y++) if (String(rowOf(d, e, y)) !== String(wantRow(w, h, y, px))) bad = y;
  must(bad, -1, what + ': the first wrong row');
};
const chs = (d) => Array.from({ length: d.wd(S.LEN) }, (_, i) => d.pairAt(i)).map(([c, a]) => (a === 255 ? '#' + (c - 128) : String.fromCharCode(c))).join('');
// the colour map Write draws by (docs/API7.md "Pictures"), from a palette of 48 bytes: [a, b] for each colour
const STD = [0,0,0, 80,124,178, 34,72,130, 104,150,200, 248,244,230, 30,72,160, 220,232,255, 80,80,90,
  30,80,190, 170,48,32, 20,115,70, 125,45,155, 235,130,30, 245,205,50, 170,170,180, 255,255,255];
const mapOf = (pal) => [...Array(16)].map((_, n) => {
  if ([0, 1, 2].every((k) => pal[3 * n + k] === STD[3 * n + k])) return [n, n];
  const q = (p, i) => [0, 1, 2].map((k) => p[3 * i + k] >> 2), dist = (x, y) => x.reduce((t, v, k) => t + (v - y[k]) ** 2, 0);
  const c = q(pal, n), desk = [0, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15];
  let best = Infinity, pair;
  for (const a of desk) for (const b of desk) if (b >= a) {
    const A = q(STD, a), B = q(STD, b), v = dist(c, A.map((x, k) => (x + B[k]) >> 1)) + (dist(A, B) >> 4);
    if (v < best) { best = v; pair = [a, b]; }
  }
  return pair;
});
const palOf = (d, e) => Array.from(d.memory.ram.slice(pageOf(d, e.page), pageOf(d, e.page) + 48));
const mapAt = (d, e) => Array.from(d.memory.ram.slice(pageOf(d, e.page) + 48, pageOf(d, e.page) + 64));
// where row y of the picture at line l is on the screen, and whether the dots there are those of its colours
const onScreen = (d, l, slot, what) => {
  const g = d.g(), e = entry(d, slot), ls = d.lines();
  const units = (i) => d.memory.ram[pageOf(d, S.LINEP + (i >> 11)) + (i & 2047) * 4 + 2] & 0x3F;
  let y = TY;
  for (let i = d.wd(S.TOP); i < l; i++) y += units(i) || ((entry(d, d.pairAt(ls[i].s)[0] - 128).h + 1) >> 1) + 1;
  const x = g.x + TX, line = 2 * (g.y + y), room = 2 * (TY + Math.max(6, g.h - 46) - y);
  const map = mapOf(palOf(d, e));
  let bad = null;
  for (let r = 3; r < Math.min(e.h, room) - 3 && !bad; r += 5) for (let c = 3; c < e.w - 3; c += 7) { const b = rowOf(d, e, r)[c >> 1], want = map[c & 1 ? b & 15 : b >> 4][(c + r) & 1]; if (d.pixel(x + c, line + r) !== want) { bad = [c, r, d.pixel(x + c, line + r), want]; break; } }
  must(bad, null, what + ': the dots on the screen');
};
const fresh7 = (d) => { d.ctrl('n'); d.settle(); if (d.b(S.MODE) === 2) { d.arm(); d.press(['d']); d.settle(); } };
const paste7 = (d) => { d.pick(1, PIC.paste); d.settle(); d.settle(); };
const boxGone = (d) => { d.settle(); if (d.b(S.MODE) === 5) { d.press(['\n']); d.settle(); return true; } return false; };

sections.pic_paste = () => {
  const w = writer(), { d } = w;
  d.str('before'); d.settle();
  paste7(d); must([chs(d), d.b(S.MODE)], ['before', 0], 'nothing copied yet: greyed');
  setClip(d, 100, 60);
  paste7(d);
  must(chs(d), 'before#0', 'in the text'); picIs(d, 0, 100, 60, 'as it is (1:1)');
  must(d.lines().length, 2, 'a line of its own'); onScreen(d, 1, 0, 'shown'); d.paintOk('pasted');
  d.str('after'); d.settle();
  must([chs(d), d.lines().length], ['before#0after', 3], 'typing goes on under it'); d.paintOk('typed after');
  d.ctrl('e'); d.settle(); d.paintOk('centred');
  d.ctrl('a'); d.ctrl('b'); d.settle();
  must([chs(d), d.pairAt(6)[1]], ['before#0after', 255], 'a style over it leaves it a picture'); d.paintOk('chosen and bold');
  d.esc(); d.ctrl('z'); d.ctrl('z'); d.settle();
  setClip(d, 512, 384, (x, y) => ((x >> 4) + (y >> 4)) % 14 + 1);
  paste7(d);
  must(chs(d).includes('#1'), true, 'a second one'); picIs(d, 1, 512, 384, 'Paint\'s whole canvas, halved', (x, y) => ((x >> 4) + (y >> 4)) % 14 + 1);
  d.paintOk('two pictures');
  setClip(d, 500, 100);
  paste7(d); picIs(d, 2, 500, 100, 'too wide, halved'); d.paintOk('three');
  setClip(d, 30, 384);
  paste7(d); picIs(d, 3, 30, 384, 'too tall, halved'); d.paintOk('four');
};

sections.pic_edit = () => {                          // delete, Undo, cut, paste, drag, double click
  const w = writer(), { d } = w;
  setClip(d, 80, 40);
  d.str('ab'); paste7(d); d.str('cd'); d.settle();
  must(chs(d), 'ab#0cd', 'set up');
  d.nkPress(NK.left); d.nkPress(NK.left); d.nkPress(NK.del); d.settle();
  must(chs(d), 'abcd', 'Delete takes it'); d.paintOk('deleted');
  d.ctrl('z'); d.settle(); must(chs(d), 'ab#0cd', 'Undo brings it back'); picIs(d, 0, 80, 40, 'whole'); d.paintOk('undone');
  // double click: the picture alone; cut and paste move it
  const g = d.g(), lineY = (u) => g.y + u;
  d.run(50); d.settle(); d.clickIn(TX + 20, TY + 14); d.clickIn(TX + 20, TY + 14); d.settle();
  must([Math.min(d.wd(S.ANCH), d.wd(S.CUR)), Math.max(d.wd(S.ANCH), d.wd(S.CUR))], [2, 3], 'double click takes it alone'); d.paintOk('chosen');
  d.ctrl('x'); d.settle(); must(chs(d), 'abcd', 'cut'); d.paintOk('cut');
  d.nkPress(NK.left); d.nkPress(NK.left); d.nkPress(NK.left); d.nkPress(NK.left);
  d.ctrl('v'); d.settle(); must(chs(d), '#0abcd', 'pasted at the start'); d.paintOk('moved');
  d.ctrl('v'); d.settle(); must(chs(d), '#0#0abcd', 'and again: the same picture twice'); d.paintOk('twice');
  d.ctrl('z'); d.settle();
  // a new document keeps what the clipboard holds
  fresh7(d); must(chs(d), '', 'New');
  d.ctrl('v'); d.settle(); must(chs(d), '#0', 'pasted into the new one'); picIs(d, 0, 80, 40, 'its dots'); d.paintOk('in the new one');
};

sections.pic_scroll = () => {                        // rows with pictures moved by the chip are what a repaint shows
  const w = writer(), { d } = w;
  setClip(d, 200, 90);
  for (let i = 0; i < 4; i++) d.str('line\r');
  paste7(d);
  for (let i = 0; i < 14; i++) { d.str('\rxx'); if (i === 6) paste7(d); }
  d.settle(); d.paintOk('typed past');
  for (let i = 0; i < 26; i++) { d.nkPress(NK.up); if (i % 3 === 0) d.paintOk('up ' + i); }
  for (let i = 0; i < 24; i++) { d.nkPress(NK.down); if (i % 3 === 0) d.paintOk('down ' + i); }
  d.nkPress(NK.pgup); d.paintOk('page up'); d.nkPress(NK.pgdn); d.paintOk('page down');
  // a narrow window shows its place; a low one cuts it off above the status line
  const h = d.g(); d.drag(h.x + h.w - 5, 2 * (h.y + h.h) - 4, h.x + h.w - 355, 2 * (h.y + h.h) - 90); d.settle(); d.paintOk('narrow and low');
  for (let i = 0; i < 12; i++) { d.nkPress(NK.up); if (i % 3 === 0) d.paintOk('narrow up ' + i); }
  d.ctrl('f'); d.settle(); d.paintOk('page view');
};

sections.pic_file = () => {
  const w = writer({ files: { 'BADP.WRI': Buffer.from('x') } }), { d } = w, disk = d.disk;
  setClip(d, 80, 40);
  d.str('ab'); paste7(d); d.str('cd'); setClip(d, 40, 20, (x) => 3 + (x > 20)); paste7(d); d.settle();
  d.ctrl('a'); d.ctrl('c'); d.esc(); d.ctrl('v'); d.settle();
  const text = chs(d);
  must(text, 'ab#0cd#1ab#0cd#1', 'set up');
  d.ctrl('s'); d.press(['\n']); d.settle();
  const f = disk.get('DOC.WRI');
  must([f[5], f[10], f[11]], [3, 2, 0], 'header byte 5 is 3 and the word at 10 counts two: an older Write refuses it');
  must(f.length, 12 + 4 * f[8] + 32 * f[9] + 2 * (f[6] | (f[7] << 8)) + 1 + 104 + (4 + 48 + 40 * 40) + (4 + 48 + 20 * 20), 'its length');
  must(msg(d), 'Saved', 'said');
  fresh7(d); must(chs(d), '', 'New');
  load(w, 'doc.wri'); d.settle();
  const shape = (s) => { const seen = []; return s.replace(/#(\d+)/g, (_, n) => { if (!seen.includes(n)) seen.push(n); return '#' + seen.indexOf(n); }); };
  must(shape(chs(d)), text, 'read back'); picIs(d, d.pairAt(2)[0] - 128, 80, 40, 'the first'); picIs(d, d.pairAt(5)[0] - 128, 40, 20, 'the second', (x) => 3 + (x > 20));
  d.paintOk('opened');
  // the autosave copy has them
  d.str('z'); rest(d);
  must(d.disk.get('DOC.ASV')?.length, f.length + 2, 'the copy holds the pictures');
  // as text: they are left out, and that is said
  disk.put('T.TXT', Buffer.from('plain'));
  fresh7(d); load(w, 't.txt');
  must(chs(d), 'plain', 'a text'); paste7(d); d.ctrl('s'); d.settle();
  if (d.b(S.MODE) === 1) { d.esc(); d.settle(); }
  // a cut file is refused and the text stays
  const cut = f.slice(0, f.length - 30);
  disk.put('CUT.WRI', cut);
  fresh7(d); d.str('keep'); d.settle();
  d.ctrl('o'); if (d.b(S.MODE) === 2) { d.arm(); d.press(['d']); d.settle(); } for (const c of 'cut.wri') d.chr(c); d.press(['\n']); d.settle(); d.settle();
  must([chs(d), msg(d)], ['keep', 'Cannot read the card'], 'a cut file leaves the text');
};

sections.pic_memory = () => {                        // short of memory: refused with a message, nothing lost
  const w = writer(), { d } = w;
  setClip(d, 448, 240);
  d.str('keep'); paste7(d); paste7(d); d.settle();
  d.ctrl('s'); d.press(['\n']); d.settle(); must(msg(d), 'Saved', 'two pictures saved');
  d.ctrl('n'); d.settle(); d.str('mine'); d.settle();
  const bmap = () => d.bytes(BMAP, NBANK), held = [];
  bmap().forEach((v, b) => { if (!v && b >= POOL) held.push(b); });
  for (const b of held) d.poke(BMAP + b, 255);
  paste7(d); must([chs(d), msg(d)], ['mine', 'Not enough memory for the picture'], 'paste refused');
  ok(boxGone(d), 'said in a box'); d.paintOk('after');
  d.ctrl('o'); d.arm(); d.press(['d']); d.settle(); for (const c of 'doc.wri') d.chr(c); d.press(['\n']); d.settle(); d.settle();
  must([chs(d), msg(d)], ['mine', 'Not enough memory for the picture'], 'opening refused: the text stays'); boxGone(d);
  for (const b of held) d.poke(BMAP + b, 0);
  // the pages Write may have run out: said, and nothing lost
  let n = 0;
  while (n < 14) { const before = chs(d); paste7(d); if (chs(d) === before) break; n++; }
  must([msg(d), n], ['Not enough memory for the picture', 2], `full after ${n} (16 pages: two of the largest)`); boxGone(d); d.paintOk('full');
  // pictures deleted for good are given back
  d.ctrl('a'); d.nkPress(NK.del); d.str('q'); d.settle(); d.ctrl('n'); d.arm(); d.press(['d']); d.settle();
  paste7(d); must(chs(d), '#0', 'room again');
};

sections.pic_revert = () => {                        // room only with the old text's pictures gone: they go, the clipboard's stay
  const w = writer(), { d } = w;
  const big = (x, y) => ((x >> 4) + (y >> 3)) % 14 + 1;
  setClip(d, 448, 240, big);
  d.str('keep'); paste7(d); paste7(d); d.settle();
  d.ctrl('s'); d.press(['\n']); d.settle(); must(msg(d), 'Saved', 'two of the largest (14 pages of 16) saved');
  const revert = () => { d.str('z'); d.pick(1, 12); d.settle(); d.dlgClick(0); d.settle(); d.settle(); };
  const whole = (what) => {
    must(chs(d).replace(/#\d+/g, '#'), 'keep##', what + ': the text');
    for (const i of [4, 5]) picIs(d, d.pairAt(i)[0] - 128, 448, 240, what, big);
    d.paintOk(what);
  };
  revert(); whole('reverted');
  // every free bank taken by others: the old pictures' pages are enough
  const held = [];
  d.bytes(BMAP, NBANK).forEach((v, b) => { if (!v) held.push(b); });
  for (const b of held) d.poke(BMAP + b, 255);
  revert(); whole('reverted with no bank free');
  for (const b of held) d.poke(BMAP + b, 0);
  // both on the clipboard: they stay, so there is no room, and the text is left
  d.ctrl('a'); d.ctrl('c'); d.esc(); d.settle();
  d.str('z'); const before = chs(d);
  d.pick(1, 12); d.settle(); d.dlgClick(0); d.settle(); d.settle();
  must([chs(d), msg(d)], [before, 'Not enough memory for the picture'], 'refused: the clipboard holds them too'); boxGone(d); d.paintOk('left as it was');
  // a small one on the clipboard is kept through it
  d.ctrl('n'); d.arm(); d.press(['d']); d.settle();
  setClip(d, 80, 40); paste7(d); d.ctrl('a'); d.ctrl('c'); d.esc(); d.settle();
  d.ctrl('o'); d.arm(); d.press(['d']); d.settle(); for (const c of 'doc.wri') d.chr(c); d.press(['\n']); d.settle(); d.settle(); whole('opened');
  revert(); whole('reverted, the clipboard full');
  d.ctrl('n'); d.settle(); d.ctrl('v'); d.settle(); must(chs(d).length > 1, true, 'the clipboard pastes'); picIs(d, d.pairAt(0)[0] - 128, 80, 40, 'its dots'); d.paintOk('pasted');
};

sections.pic_frame = () => {                          // a picture too small for a second frame inside its frame
  for (const [pw, ph] of [[40, 2], [40, 4], [4, 40]]) {
    const what = pw + 'x' + ph, w = writer(), { d } = w;
    setClip(d, pw, ph); paste7(d); d.str('xxxxxxxx\ryyyyyyyy\rzzzzzzzz zzzzzzzz'); d.settle();       // (the caret ends right of what is compared)
    d.run(50); d.settle();
    const g = d.g(), top = 2 * (g.y + TY + Math.floor((ph + 1) / 2) + 1), end = 2 * (g.y + g.h - 40);
    const below = () => { const a = []; for (let l = top; l < end; l++) for (let x = g.x + TX; x < g.x + TX + 60; x++) a.push(d.pixel(x, l)); return a; };
    const was = below();
    d.clickIn(TX + (pw >> 1), TY); d.clickIn(TX + (pw >> 1), TY); d.settle();
    must([Math.min(d.wd(S.ANCH), d.wd(S.CUR)), Math.max(d.wd(S.ANCH), d.wd(S.CUR))], [0, 1], what + ': chosen');
    must(below().filter((v, i) => v === 8 && was[i] !== 8).length, 0, what + ': no frame drawn below its row');   // (the caret is colour 0)
    d.paintOk(what);
  }
};

sections.pic_print = () => {
  const w = writer(), { d } = w;
  setClip(d, 120, 64);
  d.str('Above the picture\r'); paste7(d); d.ctrl('e'); d.str('Below it'); d.settle();
  printIt(d);
  const f = d.disk.get('UNTITLED.PS');
  ok(!!f, 'printed'); if (!f) return;
  const dir = `${tmpdir()}/write-pic-${process.pid}`; mkdirSync(dir, { recursive: true });
  writeFileSync(dir + '/in.ps', f);
  const r = spawnSync('gs', ['-q', '-dBATCH', '-dNOPAUSE', '-dSAFER', '-sDEVICE=ppmraw', '-r72', '-g612x792', `-sOutputFile=${dir}/p.ppm`, dir + '/in.ps'], { encoding: 'utf8' });
  if (r.error) { console.log('     (no ghostscript)'); return; }
  must([r.status, (r.stdout + r.stderr).trim()], [0, ''], 'ghostscript: no errors');
  const ppm = readFileSync(dir + '/p.ppm'), data = ppm.subarray(ppm.length - 612 * 792 * 3);
  rmSync(dir, { recursive: true });
  const text = Buffer.from(f).toString('latin1'), m = text.match(/gsave (\d+) M add PH (\d+) sub translate 120 64 scale/);
  ok(!!m, 'the image in the file'); if (!m) return;
  const left = 72 + +m[1], top = +m[2] - 64;
  ok(+m[1] === (468 - 120) / 2, `centred: ${m[1]}`);
  let bad = 0, first = null;
  for (let y = 2; y < 62; y += 3) for (let x = 2; x < 118; x += 3) {
    const c = dot(x, y), same = [[1, 0], [-1, 0], [0, 1], [0, -1]].every(([a, b]) => dot(x + a, y + b) === c);
    const at = ((top + y) * 612 + left + x) * 3;
    if (same && ![0, 1, 2].every((i) => Math.abs(data[at + i] - PAL7[c * 3 + i]) < 6)) { bad++; first ??= [x, y, c, [...data.slice(at, at + 3)]]; }
  }
  must([bad, first], [0, null], 'in its own colours, at its place');
  // the words above and below are clear of it
  const inked = (a, b) => { for (let y = a; y < b; y++) for (let x = 72; x < 300; x++) if (data[(y * 612 + x) * 3] < 128) return true; return false; };
  ok(inked(72, top - 1) && inked(top + 65, top + 90), 'text above and below');
};

sections.pic_pnt = () => {                           // Insert picture... from a .PNT file
  const rowsOf = Array.from({ length: 384 }, (_, y) => Array.from({ length: 256 }, (_, i) => (y >= 200 && y < 240 ? 0x22 : y % 16 < 8 ? ((dot(2 * i, y >> 3) << 4) | dot(2 * i + 1, y >> 3)) : (i & 1 ? 0x5A : 0xFF))));
  const out = [...Buffer.from('PNT1'), 0, 2, 128, 1, 0, ...PAL7, ...Array(128).fill(0)];
  rowsOf.forEach((r, y) => {
    const is = (n) => y >= n && String(r) === String(rowsOf[y - n]);
    if (is(1)) out.push(1); else if (is(8)) out.push(2);
    else { out.push(0); for (let i = 0; i < 256;) { let n = 1; while (i + n < 256 && n < 128 && r[i + n] === r[i]) n++; if (n > 2) { out.push(257 - n, r[i]); i += n; } else { n = Math.min(128, 256 - i, 2); out.push(n - 1, ...r.slice(i, i + n)); i += n; } } }
  });
  const px = (x, y) => (x & 1 ? rowsOf[y][x >> 1] & 15 : rowsOf[y][x >> 1] >> 4);
  const file = Buffer.from(out);
  const w = writer({ files: { 'PIC.PNT': file, 'CUT.PNT': file.slice(0, file.length - 40), 'BAD.PNT': Buffer.from('no picture at all') } }), { d } = w;
  const insert = (name) => { d.pick(1, PIC.ins); d.settle(); for (const c of name) d.chr(c); d.press(['\n']); d.settle(); d.run(100); d.settle(); };
  d.str('x'); d.settle();
  insert('cut.pnt'); must([chs(d), msg(d)], ['x', 'Cannot read the picture'], 'a cut file'); boxGone(d);
  insert('bad.pnt'); must([chs(d), msg(d)], ['x', 'Not a picture file'], 'a wrong file'); boxGone(d);
  insert('pic.pnt'); must(chs(d), 'x#0', 'inserted'); picIs(d, 0, 512, 384, 'halved', px); d.paintOk('inserted');
  onScreen(d, 1, 0, 'shown');
  d.ctrl('z'); d.settle(); must(chs(d), 'x', 'Undo');
};

sections.pic_paint = () => {                         // Paint's own Copy, Paint closed, then pasted in Write
  const d = open({ programs: ['PAINT'], files: { 'WRITE.LGP': LGP.WRITE } });
  d.run(60); d.settle();
  d.drag(100, 120, 250, 250); d.settle();
  const held = [];                                 // the banks below 200 taken: the clipboard goes high
  d.bytes(BMAP, 200).forEach((v, b) => { if (!v) held.push(b); });
  for (const b of held) d.poke(BMAP + b, 255);
  d.ctrl('a'); d.ctrl('c'); d.run(60); d.settle();
  for (const b of held) d.poke(BMAP + b, 0);
  const at = (n, k) => d.memory.ram[6 * BANK + (sym.get('pict.' + n) & 0x1FFF) + k];
  const cw = at('PICWW', 0) | (at('PICWW', 1) << 8), ch = at('PICHH', 0) | (at('PICHH', 1) << 8);
  must([cw, ch], [512, 384], 'Paint copied its canvas'); must(at('PICB', 0) >= 200, true, 'into banks from 200 up');
  const clip = d.memory.ram.slice(at('PICB', 0) * BANK + 58, at('PICB', 0) * BANK + 58 + 96 * 1024);
  const px = (x, y) => { const c = clip[y * 256 + (x >> 1)]; return x & 1 ? c & 15 : c >> 4; };
  ok(clip.some((v) => v !== clip[0]), 'something drawn');
  d.closeBox(); d.settle(); if (d.dlg().state) { d.arm(); d.press(['d']); d.settle(); }
  d.w = d.load(['WRITE'], { keepList: true }).WRITE; d.run(60); d.settle();
  paste7(d); must(chs(d), '#0', 'pasted'); picIs(d, 0, 512, 384, 'the canvas, halved', px); d.paintOk('shown');
  onScreen(d, 0, 0, 'on screen');
};

// every dot of the picture at line 0 (the top of the text), as far as the window shows it (but the caret's columns)
const everyDot = (d, slot, px, map, what) => {
  const g = d.g(), e = entry(d, slot), x = g.x + TX, line = 2 * (g.y + TY);
  const rows = Math.min(e.h, 2 * Math.max(6, g.h - 46));
  let bad = null;
  for (let r = 0; r < rows && !bad; r++) for (let c = 2; c < e.w - 2; c++) { const want = map[px(c, r)][(c + r) & 1], got = d.pixel(x + c, line + r); if (got !== want) { bad = [c, r, got, want]; break; } }
  must(bad, null, what + ': every dot');
};
sections.pic_colour = () => {                        // a picture with colours of its own: drawn in the desk's, mixed
  const all = (x, y) => ((x >> 3) + (y >> 3) * 5) % 16;
  const own = [...STD];
  for (const [n, rgb] of [[0, [40, 40, 40]], [2, [200, 40, 40]], [4, [128, 128, 128]], [7, [255, 128, 0]], [9, [60, 10, 10]], [12, [255, 255, 255]], [15, [100, 180, 100]]]) own.splice(3 * n, 3, ...rgb);
  const map = mapOf(own);
  ok([0, 2, 4, 7, 9, 15].some((n) => map[n][0] !== map[n][1]), 'the model mixes some');
  ok(map.every(([a, b], n) => (a === n && b === n) || ![a, b].some((c) => c > 0 && c < 4)), 'never 1-3');
  must([map[1], map[3], map[12]], [[1, 1], [3, 3], [15, 15]], 'the desk\'s own stay; white is white');
  const wide = 100, high = 61;
  // the desk's own colours: dot for dot
  {
    const w = writer(), { d } = w;
    setClip(d, wide, high, all, STD); paste7(d); d.settle();
    must(mapAt(d, entry(d, 0)), [...Array(16)].map((_, n) => n * 17), 'the map of the standard colours');
    everyDot(d, 0, all, mapOf(STD), 'standard colours');
    d.paintOk('standard');
  }
  // its own colours, pasted
  const w = writer(), { d } = w;
  setClip(d, wide, high, all, own); paste7(d); d.settle();
  must(mapAt(d, entry(d, 0)), map.map(([a, b]) => (a << 4) | b), 'pasted: the map');
  must(palOf(d, entry(d, 0)), own, 'its palette as it was');
  picIs(d, 0, wide, high, 'its dots as they were', all);
  everyDot(d, 0, all, map, 'pasted'); d.paintOk('pasted');
  // saved and printed: its own colours
  d.ctrl('s'); d.press(['\n']); d.settle();
  const f = d.disk.get('DOC.WRI'), rows = [...Array(high)].flatMap((_, y) => [...Array(wide / 2)].map((_, i) => (all(2 * i, y) << 4) | all(2 * i + 1, y)));
  must(Array.from(f.slice(f.length - (52 + rows.length))), [wide, 0, high, 0, ...own, ...rows], 'the file holds the picture as it is');
  printIt(d);
  const psf = ps(d, 'DOC.PS'), hex = (a) => Buffer.from(a).toString('hex');
  ok(psf.includes('<' + hex(own) + '>]'), 'the print has its colours');
  ok(psf.split('image\n')[1]?.replace(/\s/g, '').startsWith(hex(rows) + '>'), 'and its dots');
  // opened
  fresh7(d); load(w, 'doc.wri'); d.settle();
  const slot = d.pairAt(0)[0] - 128;
  must(mapAt(d, entry(d, slot)), map.map(([a, b]) => (a << 4) | b), 'opened: the map');
  everyDot(d, slot, all, map, 'opened'); d.paintOk('opened');
  // the map goes with the page when pictures move down
  d.ctrl('n'); d.settle();
  setClip(d, 40, 20, all, STD); paste7(d);
  setClip(d, wide, high, all, own); paste7(d); d.settle();
  const second = d.pairAt(1)[0] - 128, was = entry(d, second).page;
  d.nkPress(NK.up); d.nkPress(NK.up); d.ctrl('a'); d.esc();
  d.clickIn(TX + 20, TY + 5); d.clickIn(TX + 20, TY + 5); d.settle(); d.nkPress(NK.del); d.settle();
  d.ctrl('n'); d.arm(); d.press(['d']); d.settle();
  setClip(d, wide, high, all, own); paste7(d); d.settle();
  ok(entry(d, d.pairAt(0)[0] - 128).page <= was, 'pages reused');
  everyDot(d, d.pairAt(0)[0] - 128, all, map, 'after the pages moved');
};

sections.pic_colour_pnt = () => {
  const all = (x, y) => ((x >> 4) + (y >> 4) * 3) % 16;
  const out = [...Buffer.from('PNT1'), 0, 2, 128, 1, 0, ...PAL7, ...Array(128).fill(0)];
  for (let y = 0; y < 384; y++) { out.push(0); for (let i = 0; i < 256; i += 128) { out.push(127); for (let k = i; k < i + 128; k++) out.push((all(2 * k, y) << 4) | all(2 * k + 1, y)); } }
  const w = writer({ files: { 'PIC.PNT': Buffer.from(out) } }), { d } = w;
  d.pick(1, PIC.ins); d.settle(); for (const c of 'pic.pnt') d.chr(c); d.press(['\n']); d.settle(); d.run(100); d.settle();
  must(chs(d), '#0', 'inserted');
  must(mapAt(d, entry(d, 0)), mapOf(PAL7).map(([a, b]) => (a << 4) | b), 'the map');
  everyDot(d, 0, (c, r) => all(2 * c, 2 * r), mapOf(PAL7), 'inserted'); d.paintOk('inserted');
};

sections.pic_colour_repaint = () => {                // pieces painted, rows moved by the chip: what a whole painting shows
  const w = writer({ programs: ['NOTEPAD', 'WRITE'] }), { d } = w, note = d.ws.NOTEPAD;
  setClip(d, 200, 91);
  d.str('one\r'); paste7(d); d.str('\rtwo'); d.settle(); d.paintOk('set up');
  for (let i = 0; i < 16; i++) d.str('\rxx');
  d.settle(); d.paintOk('scrolled off');
  for (let i = 0; i < 20; i++) { d.nkPress(NK.up); d.paintOk('up ' + i); }
  d.nkPress(NK.pgdn); d.paintOk('page down'); d.nkPress(NK.pgup); d.paintOk('page up');
  for (let i = 0; i < 14; i++) { d.nkPress(NK.down); d.paintOk('down ' + i); }
  d.nkPress(NK.pgup); d.settle();
  // another window over parts of it, moved about: only the uncovered pieces are painted
  const title = (n) => { const g = d.geom(n); return [g.x + 60, 2 * (g.y + 6)]; };
  const to = (n, x, y) => { const [a, b] = title(n); d.drag(a, b, x, y); d.settle(); };
  const g = d.g(); d.click(...title(note)); d.settle();
  for (const [x, u] of [[g.x + 90, g.y + 60], [g.x + 131, g.y + 73], [g.x + 77, g.y + 50], [g.x + 200, g.y + 101]]) { to(note, x, 2 * u + 1); d.paintOk(`Notepad over it at ${x},${u}`); }
  d.click(...[g.x + 60, 2 * (g.y + 6)]); d.settle(); d.paintOk('Write in front again');
  to(d.w, g.x + 91, 2 * (g.y + 21)); d.paintOk('Write moved');
};

sections.fix_styles_full = () => {                 // the style table full: faces become plain, and that is said
  const fill = (d) => { d.memory.ram[d.peek(PROGS + 16 * d.w + 2) * BANK + S.NSTY - 0xC000] = S.MAXSTY; };
  const w = writer(), { d } = w;
  d.pick(5, 1); d.settle(); d.str('faces'); d.ctrl('s'); d.press(['\n']); d.settle(); must(msg(d), 'Saved', 'a serif word saved');
  const file = d.disk.get('DOC.WRI');
  const v = writer({ files: { 'F.WRI': file } });
  fill(v.d); load(v, 'f.wri'); v.d.settle();
  must([v.d.text(), msg(v.d)], ['faces', 'Too many letter styles'], 'said on Open');
  const u = writer(), e = u.d;
  e.str('abc'); e.settle(); fill(e); e.ctrl('a'); e.pick(5, 2); e.settle();
  must(msg(e), 'Too many letter styles', 'said on a change of face');
};

runSections();
