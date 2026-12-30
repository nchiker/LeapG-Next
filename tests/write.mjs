// Write (programs/write.asm, docs/API7.md) against a model written from its header comment, and asking before a window
// closes (Write and Notepad). The model has its own layout, from build/fwidth.bin (the advances of G_FTEXT).
//   node tools/build-desk.mjs && node tests/write.mjs
// Environment: ONLY=section,...  SEED (default 1)  OPS (random operations, default 450)  ALL=1  PLANT=1.
import { execFileSync, spawnSync } from 'node:child_process';
import { readFileSync, writeFileSync, mkdirSync, rmSync, readdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { createMemoryDisk } from '../vendor/hw-core/core/storage-part.js';
import { boot, diskOf, read, ok, eq, sections, runSections, rng, root, PLANT, PROGS, BANK, MENU, MX0, current, DBX, DBY, DBTY, DTX, DIY, DXS } from './harness.mjs';

const SEED = Number(process.env.SEED ?? 1);
const LGP = { WRITE: read('build/lgp/WRITE.LGP'), NOTEPAD: read('build/lgp/NOTEPAD.LGP') };
const WIDTHS = read('build/fwidth.bin');
const SYM = `${tmpdir()}/write-test-${process.pid}.sym`;
execFileSync('sjasmplus', ['--nologo', '--msg=none', '-Isrc', '-Iprograms', `-DOUT="${SYM}.bin"`, `--sym=${SYM}`, 'programs/write.asm'], { cwd: root });
const S = Object.fromEntries(readFileSync(SYM, 'utf8').split('\n').map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((m) => [m[1], parseInt(m[2], 16) & 0xFFFF]));
rmSync(SYM); rmSync(SYM + '.bin', { force: true });

const planted = new Set();
const plant = () => PLANT && !planted.has(current()) && !!planted.add(current());
const must = (got, want, what) => eq(got, plant() ? [want, 'planted'] : want, what);

const TX = 12, TY = 25, UNITS = [6, 8, 12, 16], MAX = 4000, UMAX = 1024, B = 4, U = 8, I = 16;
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
  const maxw = () => Math.max(32, d.g().w - 30);
  const area = () => Math.max(6, d.g().h - 36);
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
    else if (kind === 2 && u && u.kind === 2 && pos + 1 === u.pos && u.text.length < UMAX) { u.pos = pos; u.text = m.s[pos] + u.text; u.attrs.unshift(m.a[pos]); }
    else m.undo = del > UMAX ? null : { kind, pos, ins: str.length, text: m.s.slice(pos, pos + del), attrs: m.a.slice(pos, pos + del) };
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
  const attrUndo = (pos, n) => { m.undo = n > UMAX ? null : { kind: 4, pos, attrs: m.a.slice(pos, pos + n) }; };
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
      m.undo = del <= UMAX ? { kind: 3, pos, ins: text.length, ...gone } : null;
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
  const LINES = () => Array.from({ length: d.wd(S.NL) }, (_, i) => { const v = d.wd(S.LINES + 2 * i); return { s: v & 0xFFF, size: (v >> 12) & 3, al: v >> 14 }; });
  const flagOf = (name) => d.b(S[name]);
  let n = 0;
  const check = (what, { paint = true } = {}) => {
    const len = d.wd(S.LEN);
    let fine = must(String.fromCharCode(...d.mem(S.TEXT, len)), m.s, `${what}: the text`);
    fine = must(d.mem(S.ATTR, len + 1), m.a, `${what}: the styles`) && fine;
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
  if (!name.endsWith('.wri')) w.d.boxClick(180, w.d.boxH() - 7);
  for (const c of name.toLowerCase()) w.d.chr(c);
  w.d.press(['\n']); w.d.settle(); w.d.settle();
};
// what failed is said in a box too: it is up, painted right, and Enter puts it away
const alert = (w, what) => { const { d } = w; d.settle(); must([d.b(S.MODE), d.dlg().state], [5, 3], what + ': said in a box'); d.paintOk(what + ': the box'); d.press(['\n']); d.settle(); must(d.b(S.MODE), 0, what + ': OK'); };
const msg = (d) => { const a = d.wd(S.MSG); if (!a) return ''; let s = ''; for (let i = 0; i < 60; i++) { const c = d.b(a + i); if (!c) break; s += String.fromCharCode(c); } return s; };
const wri = (s, a, page = 0) => new Uint8Array([...Buffer.from('WRI1'), page, 0, s.length & 255, s.length >> 8, ...Buffer.from(s, 'latin1'), ...a]);

sections.scroll = () => {
  const s = textOf(1500), attrs = Array.from({ length: s.length + 1 }, (_, i) => [1, 1, 1, 0, 2, 1, 3, 1][Math.floor(i / 61) % 8] | (Math.floor(i / 61) % 5 === 2 ? 0x20 : 0));
  const w = writer({ files: { 'LONG.WRI': wri(s, attrs) } }), { d, m } = w;
  load(w, 'long.wri');
  m.set(s, attrs);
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
  const w = writer({ files: { 'NOTE.TXT': Buffer.from('one two\r\nthree\r\n\tfour'), 'BAD.WRI': Buffer.from('nonsense in here'), 'BIG.TXT': Buffer.from(textOf(4100)), 'FULL.TXT': Buffer.from(textOf(4000)), 'LINES.TXT': Buffer.from('x\n'.repeat(700)) } });
  const { d, m } = w, disk = d.disk;
  w.sizeKey(1); w.str('Head\r'); w.sizeKey(-1); w.italic(); w.str('body text'); w.italic(); w.align(0x40);
  d.ctrl('s'); must(d.b(S.MODE), 1, 'Save with no name asks'); d.paintOk('the Save As list');
  d.press(['\n']); m.dirty = false; m.undo = null;
  w.check('saved'); must(d.title(d.w), 'DOC.WRI', 'the title after saving'); must(msg(d), 'Saved', 'said');
  must(Array.from(disk.get('DOC.WRI') ?? []), Array.from(wri(m.s, m.a)), 'DOC.WRI, byte for byte');
  d.ctrl('n'); m.reset(); w.check('New');
  // the name offered to a new text is not its own: an existing DOC.WRI is asked about
  d.chr('q'); d.ctrl('s'); d.press(['\n']); d.settle(); must(d.b(S.MODE), 1, 'still asking');
  must(Array.from(disk.get('DOC.WRI').slice(8, 12)), Array.from(Buffer.from('Head')), 'DOC.WRI untouched');
  d.esc(); d.esc(); d.settle(); d.ctrl('n'); d.arm(); d.press(['d']); d.settle(); m.reset(); w.check('New again');
  load(w, 'doc.wri'); m.set('Head\rbody text', [2, 2, 2, 2, 2, ...Array(9).fill(1 | I)].map((v, i) => (i === 14 ? v | 0x40 : v)));
  m.a = Array.from(disk.get('DOC.WRI').slice(8 + 14)); m.setCursty(); w.check('opened again');
  // a .TXT: plain, its line ends kept
  load(w, 'note.txt'); m.set('one two\rthree\r\tfour'); w.check('a text file');
  w.str('Z'); d.ctrl('s'); m.dirty = false; m.undo.kind = m.undo.kind; w.check('saved as text');
  must(String.fromCharCode(...disk.get('NOTE.TXT')), 'Zone two\r\nthree\r\n\tfour', 'NOTE.TXT, CR LF and the tab kept');
  // styled now: Save offers NAME.WRI
  w.all(); w.bold(); d.ctrl('s'); must(d.b(S.MODE), 1, 'a styled .TXT asks for a name');
  must(String.fromCharCode(...d.mem(S.FD_NAME, 8)), 'NOTE.WRI', 'the name offered');
  d.press(['\n']); m.dirty = false; m.undo = null; w.check('saved as Write');
  must(Array.from(disk.get('NOTE.WRI') ?? []), Array.from(wri(m.s, m.a)), 'NOTE.WRI');
  // typed .TXT for a styled text: written, and it says the styles are not there
  d.ctrl('s'); w.check('Save again', { paint: false });
  d.pick(1, 3); must(d.b(S.MODE), 1, 'Save As'); for (const c of 'p.txt') d.chr(c); d.press(['\n']); d.settle();
  must(msg(d), 'Saved as text: styles not kept', 'said'); alert(w, 'styles not kept'); m.undo = null; m.dirty = true;
  w.check('still changed'); must(String.fromCharCode(...disk.get('P.TXT')), m.s.replace(/\r/g, '\r\n'), 'P.TXT');
  d.ctrl('n'); must(d.b(S.MODE), 2, 'asked before New'); d.arm(); d.press(['d']); d.settle(); m.reset(); w.check('not saved, new');
  load(w, 'bad.wri'); must(msg(d), 'Not a Write file', 'a bad file'); alert(w, 'a bad file');
  load(w, 'big.txt'); must(msg(d), 'Too big to open', 'a big one'); alert(w, 'a big one');
  load(w, 'full.txt'); m.set(textOf(4000)); w.check('4000 characters open', { paint: false }); d.paintOk('a full document');
  d.chr('y'); w.check('full: a letter is refused', { paint: false }); must(msg(d), 'The text is full (4000)', 'said');
  d.ctrl('a'); d.ctrl('c'); d.press(['^', ' ']); d.ctrl('v'); must(d.wd(S.LEN), 4000, 'a paste into a full text adds nothing'); d.paintOk('after it');
  d.ctrl('a'); d.ctrl('b'); must(msg(d), 'Too long to Undo', 'bold over everything'); d.paintOk('all bold');
  d.ctrl('n'); d.arm(); d.press(['d']); d.settle(); m.reset();
  load(w, 'lines.txt'); must(d.wd(S.NL), 512, 'more lines than it holds'); d.paintOk('the first of them');
  d.ctrl('n'); m.reset(); w.check('New after that');
  // no card, a locked card
  w.str('k'); disk.setMedia(false); d.ctrl('s'); must(d.b(S.MODE), 1, 'Save As with no card'); d.press(['\n']); must(d.b(S.MODE), 1, 'the list stays, saying why'); d.paintOk('no card'); d.esc(); d.settle();
  disk.setMedia(true); disk.setReadOnly(true); d.ctrl('s'); d.press(['\n']); d.settle(); d.boxClick(100, d.boxH() - 7); d.settle(); must(msg(d), 'Not saved: card full or locked', 'locked'); alert(w, 'locked'); d.ctrl('p'); d.press(['\n']); d.settle(); must(msg(d), 'Not printed: card full or locked', 'print, locked'); alert(w, 'print, locked'); d.paintOk('after the failures');
  disk.setReadOnly(false); d.ctrl('s'); d.press(['\n']); d.settle(); d.boxClick(100, d.boxH() - 7); d.settle(); must(String.fromCharCode(...disk.get('DOC.WRI').slice(8, 9)), 'k', 'and then it saves');
};

// the PostScript read back: paragraphs of runs
function parsePs(text) {
  const paras = [];
  let p = null;
  for (const line of text.replace(/\\\n/g, '').split('\n')) {
    let x;
    if ((x = line.match(/^([012]) B$/))) p = { al: +x[1], runs: [] };
    else if (line === 'E' && p) { paras.push(p); p = null; }
    else if (p && (x = line.match(/^\((.*)\) ([0-3]) +(\d+) (true|false) R$/))) p.runs.push({ text: x[1].replace(/\\([()\\])/g, '$1'), f: +x[2], size: +x[3], u: x[4] === 'true' });
    else if (p) return null;
  }
  return paras;
}
function modelParas(m) {
  const out = [];
  let at = 0;
  for (;;) {
    const t = m.term(at), runs = [];
    const run = (text, a) => ({ text, f: (a & B ? 1 : 0) + (a & I ? 2 : 0), size: [9, 12, 18, 24][a & 3], u: !!(a & U) });
    if (t === at) runs.push(run('', m.a[t]));
    else for (let i = at; i < t;) { let j = i; while (j < t && (m.a[j] & 0x1F) === (m.a[i] & 0x1F)) j++; runs.push(run(m.s.slice(i, j), m.a[i])); i = j; }
    out.push({ al: (m.a[t] & 0x60) >> 5, runs });
    if (t >= m.s.length) return out;
    at = t + 1;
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
  must(parsePs(ps.slice(ps.lastIndexOf(',LF') + 1, ps.indexOf('showpage\n%%EOF')).split('}def\n').pop()), modelParas(m), 'the paragraphs in the file');
  ok(ps.startsWith('%!PS') && ps.includes('/PW 612 def') && ps.endsWith('%%EOF\n'), 'a PostScript file for Letter');
  ok(ps.split('\n').every((l) => l.length < 256), 'no line over 255');
  let g = pages(ps);
  if (g) { must([g.status, g.out, g.n], [0, '', 1], 'ghostscript: one page, no errors'); } else console.log('     (no ghostscript: pages not checked)');
  w.check('printing changes nothing');
  d.ctrl('n'); d.arm(); d.press(['d']); d.settle(); m.reset();
  load(w, 'long.wri'); m.set(long, attrs);
  d.ctrl('p'); d.press(['\n']); d.settle(); d.settle();
  ps = Buffer.from(d.disk.get('LONG.PS') ?? []).toString('latin1');
  must(parsePs(ps.slice(0, ps.indexOf('showpage\n%%EOF')).split('}def\n').pop()), modelParas(m), 'the long one');
  ok(ps.includes('/PW 595 def /PH 842 def'), 'on A4, as the file says');
  g = pages(ps);
  if (g) { must([g.status, g.out], [0, ''], 'ghostscript: no errors'); ok(g.n >= 2, `several pages (${g.n})`); }
  w.check('after it');
  // the paper from the menu
  d.pick(1, 6); w.m.dirty = true; must(d.b(S.PAGE), 0, 'Letter chosen'); must(d.b(S.f_letter) & 2, 2, 'ticked'); w.check('Letter');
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
  d.pick(1, 9); ok(d.isOpen(), 'File > Close window asks too'); must(d.b(S.MODE), 2, 'asking');
  d.dlgClick(1); ok(d.isOpen() && !d.b(S.MODE), 'Cancel'); w.check('still there');
  d.closeBox(); d.press(['\n']); must(d.b(S.MODE), 1, 'Save of an unnamed text: Save As'); d.paintOk('the list');
  d.esc(); d.settle(); ok(d.isOpen() && !d.b(S.MODE), 'cancelled: the window stays'); w.check('kept', { paint: false });
  d.closeBox(); d.press(['\n']); d.press(['\n']); d.settle(); ok(!d.isOpen(), 'saved, then closed');
  must(Array.from(d.disk.get('DOC.WRI') ?? []), Array.from(wri(m.s, m.a)), 'what was saved');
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
  d.str('a'); d.ctrl('s'); d.press(['\n']); d.settle(); d.boxClick(100, d.boxH() - 7); d.settle(); d.closeBox(); ok(!d.isOpen(), 'saved: closes at once');
};

// ---- faults found in review: each fails without its fix ------------------------------------------------------------
const chars = (a) => Buffer.from(a ?? []).toString('latin1');
const textNow = (d) => String.fromCharCode(...d.mem(S.TEXT, d.wd(S.LEN)));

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
  must(chars(d.disk.get('README.WRI')).slice(0, 4), 'WRI1', 'written'); must(chars(d.disk.get('README.MD')), 'z' + md, 'the .MD untouched');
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

sections.fix_crlf = () => {                        // a CR LF text grown past what opens is saved with LF
  const src = 'abcdefghijklmnopqr\r\n'.repeat(200).slice(0, 4000);
  const w = writer({ files: { 'C.TXT': Buffer.from(src) } }), { d } = w;
  load(w, 'c.txt'); const len = d.wd(S.LEN);
  for (let i = 0; i < 120; i++) d.chr('z');
  d.ctrl('s'); d.settle(); d.settle();
  must(msg(d), 'Saved with LF: CR LF too big', 'said');
  must(d.disk.get('C.TXT').length, len + 120, 'LF');
  d.ctrl('n'); load(w, 'c.txt'); must([msg(d), d.wd(S.LEN)], ['Opened', len + 120], 'and it opens again');
};

sections.fix_open = () => {                        // a failed Open leaves the text
  const s = textOf(3000), attrs = Array.from({ length: 3001 }, (_, i) => (i % 97 < 40 ? 1 | B : 1));
  const liar = wri('abc', [1, 1, 1, 1]); liar[6] = 9;
  const w = writer({ files: { 'L.WRI': wri(s, attrs), 'BAD.WRI': Buffer.from('nonsense here'), 'LIAR.WRI': liar, 'BIG.TXT': Buffer.from('q'.repeat(4050)), 'HUGE.TXT': Buffer.from('q'.repeat(9000)), 'S.TXT': Buffer.from('short') } }), { d, m } = w;
  load(w, 'l.wri'); m.set(s, attrs);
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

sections.fix_undo = () => {                        // an Undo given up is said; a long one works
  const w = writer({ files: { 'S.TXT': Buffer.from(textOf(1500)), 'M.TXT': Buffer.from(textOf(1000)) } }), { d } = w;
  load(w, 'm.txt'); d.ctrl('a'); d.chr('x'); d.ctrl('z'); d.settle();
  must(textNow(d), textOf(1000), '1000 characters come back');
  const fresh = () => { d.ctrl('n'); d.arm(); d.press(['d']); d.settle(); load(w, 's.txt'); };
  fresh(); d.ctrl('a'); d.chr('x'); d.settle(); must(msg(d), 'Too long to Undo', 'typed over');
  fresh(); d.ctrl('a'); d.nkPress(NK.del); must(msg(d), 'Too long to Undo', 'deleted');
  fresh(); d.ctrl('a'); d.ctrl('c'); d.ctrl('v'); must(msg(d), 'Too long to Undo', 'pasted over');
};

runSections();
