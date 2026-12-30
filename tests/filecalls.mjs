// API 18: K_DELETE, K_FREE, K_FCOPY, K_RUNDOC, K_DOCGET, KEY_DOC. Build first: node tools/build-desk.mjs
//   node tests/filecalls.mjs        (ONLY=delete,free,copy,failures,break,rundoc,refused)
import { assemble, boot, createMemoryDisk, eq, ok, sections, runSections, sym, Stop, DLG, PEND, PROGS } from './harness.mjs';
const { createSlowDisk, createFailingDisk, PENDING } = await import('../vendor/hw-core/core/storage-part.js');

const DOCA = assemble('DOCA', 'tests/fixtures/doc.asm');
const HANG = assemble('DOCHANG', 'tests/fixtures/doc.asm', ['-DHANG']);
const patched = (b, at, v) => { const c = Uint8Array.from(b); c[at] = v; return c; };
const OLD = patched(DOCA, 14, 17);
const K = { DELETE: 0x1F9, FREE: 0x1FC, FCOPY: 0x1FF, RUNDOC: 0x202, DOCGET: 0x205, WOPEN: 0x163, WCLOSE: 0x169, SAVE: 0x12D };
const NAME1 = 0x6C80, NAME2 = 0x6CC0, IDLE = sym.get('IDLE'), CPSIZE = 0xE5E2, FOPEN = 0xF076, FOPEN2 = 0xF07F, DOCWIN = 0xE5E0;
const pattern = (n, seed = 1) => Uint8Array.from({ length: n }, (_, i) => (i * 7 + (i >> 8) * 13 + seed) & 255);
const same = (a, b) => !!a && !!b && a.length === b.length && a.every((v, i) => v === b[i]);

// a disk whose calls can be watched, and made to say nothing (PENDING) for ever
function watched(inner) {
  const w = { inner, seen: {}, on: null, hang: null };
  for (const k of ['open', 'read', 'write', 'close', 'discard', 'erase', 'dir', 'info']) {
    w[k] = (...a) => {
      if (w.hang?.(k, a)) return PENDING;
      const r = inner[k](...a);
      if (r !== PENDING) { w.seen[k] = (w.seen[k] ?? 0) + 1; w.on?.(k, w.seen[k]); }
      return r;
    };
  }
  for (const k of ['status', 'reset', 'abort', 'setMedia', 'setReadOnly', 'get', 'put', 'names']) w[k] = (...a) => inner[k]?.(...a);
  Object.defineProperty(w, 'openFiles', { get: () => inner.openFiles });
  return w;
}

function machine(host) {
  const d = boot(host);
  const s = d.state;
  d.str = (at, t) => [...t, '\0'].forEach((c, i) => d.poke(at + i, c.charCodeAt(0)));
  d.call = (addr, regs = {}) => {
    const idleSP = s.sp, sp = (idleSP - 2) & 0xFFFF;
    d.poke(sp, IDLE & 255); d.poke(sp + 1, IDLE >> 8);
    Object.assign(s, regs, { sp, pc: addr, halted: 0, prefix: 0 });
    for (let n = 0; !(s.pc === IDLE && s.sp === idleSP); n++) { if (n > 6e7) throw new Stop('call $' + addr.toString(16) + ' did not return, pc=$' + s.pc.toString(16)); d.m.stepInstruction(); }
    return { carry: !!(s.f & 1), a: s.a, hl: s.h * 256 + s.l, de: s.d * 256 + s.e };
  };
  const hl = (v) => ({ h: v >> 8, l: v & 255 }), de = (v) => ({ d: v >> 8, e: v & 255 });
  d.del = (name) => { d.str(NAME1, name); return d.call(K.DELETE, hl(NAME1)); };
  d.free = () => d.call(K.FREE);
  d.copy = (from, to) => { d.str(NAME1, from); d.str(NAME2, to); return d.call(K.FCOPY, { ...hl(NAME1), ...de(NAME2) }); };
  d.rundoc = (prog, doc) => { d.str(NAME1, prog); d.str(NAME2, doc); d.call(K.RUNDOC, { ...hl(NAME1), ...de(NAME2) }); d.settle(); };
  return d;
}
// after anything: nothing open, anywhere
const shut = (d, disk, what) => eq([d.peek(FOPEN), d.peek(FOPEN2), disk.openFiles], [0, 0, 0], what + ': nothing left open');
const failed = (r, code, what) => eq([r.carry, r.a], [true, code], what);

sections.delete = () => {
  const disk = createMemoryDisk({ 'A.TXT': pattern(10), 'B.TXT': pattern(20) });
  const d = machine(disk);
  ok(!d.del('A.TXT').carry && !disk.get('A.TXT') && !!disk.get('B.TXT'), 'deleted');
  failed(d.del('A.TXT'), 2, 'absent');
  failed(d.del('bad name'), 3, 'bad name');
  disk.setReadOnly(true); failed(d.del('B.TXT'), 5, 'read only'); disk.setReadOnly(false);
  d.str(NAME1, 'C.TXT'); d.call(K.WOPEN, { h: NAME1 >> 8, l: NAME1 & 255 });
  failed(d.del('B.TXT'), 0, 'a file is open');
  eq(d.peek(FOPEN), 1, 'and stays open');
  ok(!d.call(K.WCLOSE).carry, 'and can be closed');
  disk.setMedia(false); failed(d.del('B.TXT'), 1, 'no card'); disk.setMedia(true);
  ok(!!disk.get('B.TXT'), 'B is still there');
  shut(d, disk, 'delete');
};

sections.free = () => {
  const cap = 3 * 1024 * 1024 + 123;
  const disk = createMemoryDisk({ 'A.BIN': pattern(1000) }, { capacity: cap });
  const d = machine(disk);
  let r = d.free();
  eq([r.carry, r.de * 65536 + r.hl], [false, cap - disk.names().reduce((n, x) => n + disk.get(x).length, 0)], 'free bytes');
  disk.setMedia(false); failed(d.free(), 1, 'no card'); disk.setMedia(true);
  r = d.free(); ok(!r.carry && r.de > 0, 'again, with the card back');
  shut(d, disk, 'free');
};

sections.copy = () => {
  for (const [kind, make] of [['quick', (x) => x], ['slow', (x) => createSlowDisk(x, 3000)]]) {
    const inner = createMemoryDisk(), disk = make(inner);
    const d = machine(disk);
    for (const len of kind === 'quick' ? [0, 1, 255, 256, 257, 512, 1000, 70000, 200000] : [0, 257, 3000]) {
      inner.put('FROM.BIN', pattern(len, len));
      for (const to of ['NEW.BIN', 'OLD.BIN']) {
        inner.put('OLD.BIN', pattern(777, 9));
        const r = d.copy('FROM.BIN', to);
        ok(!r.carry && same(inner.get(to), pattern(len, len)), `${kind} ${len} to ${to}: carry ${r.carry} A ${r.a}, ${inner.get(to)?.length} bytes`);
        ok(same(inner.get('FROM.BIN'), pattern(len, len)), `${kind} ${len}: the source is as it was`);
        shut(d, inner, `${kind} ${len}`);
      }
      if (inner.get('NEW.BIN')) ok(!d.del('NEW.BIN').carry, 'tidied');
    }
  }
};

sections.failures = () => {
  const LEN = 5000, old = pattern(900, 3), src = pattern(LEN, 5);
  // from, to, how the card is, the code; with "to" existing and not
  const cases = [
    ['same name', 'FROM.BIN', 'FROM.BIN', 0], ['same name, another case', 'FROM.BIN', 'from.bin', 0],
    ['no source', 'NONE.BIN', 'TO.BIN', 2], ['bad destination', 'FROM.BIN', 'bad name', 3], ['bad source', 'a?', 'TO.BIN', 3],
    ['no card', 'FROM.BIN', 'TO.BIN', 1, (x) => x.setMedia(false)], ['read only', 'FROM.BIN', 'TO.BIN', 5, (x) => x.setReadOnly(true)],
    ['full card', 'FROM.BIN', 'TO.BIN', 4, null, { capacity: LEN + 900 + 300 }],
    ['full only at the flush', 'FROM.BIN', 'TO.BIN', 4, null, { capacity: 2 * LEN - 1 }],
    ...[1, 2, 9, 20].map((n) => [`write ${n} fails`, 'FROM.BIN', 'TO.BIN', 6, null, {}, (x) => createFailingDisk(x, { method: 'write', after: n })]),
    ...[1, 2, 9, 20].map((n) => [`read ${n} fails`, 'FROM.BIN', 'TO.BIN', 6, null, {}, (x) => createFailingDisk(x, { method: 'read', after: n })]),
    ['open fails', 'FROM.BIN', 'TO.BIN', 6, null, {}, (x) => createFailingDisk(x, { method: 'open', after: 3 })],
    ...[3, 15].map((n) => [`card taken out at read ${n}`, 'FROM.BIN', 'TO.BIN', 1, null, {}, (x) => { const w = watched(x); w.arm = () => { w.seen = {}; w.on = (k, c) => { if (k === 'read' && c === n) x.setMedia(false); }; }; return w; }]),
    ['card taken out at a write', 'FROM.BIN', 'TO.BIN', 1, null, {}, (x) => { const w = watched(x); w.arm = () => { w.seen = {}; w.on = (k, c) => { if (k === 'write' && c === 4) x.setMedia(false); }; }; return w; }],
    ['the file is shorter than its size', 'FROM.BIN', 'TO.BIN', 6, null, {}, (x) => ({ ...watched(x), open: (n, mode) => { const r = x.open(n, mode); return mode === 'read' && n === 'FROM.BIN' ? { ...r, size: r.size + 10 } : r; }, read: (f, n) => x.read(f, n) })],
    // the kernel's own count of the size, put out by hand: fewer bytes than promised, and more
    ...[['fewer', LEN + 1], ['more', 300]].map(([which, size]) => [`${which} bytes than the size`, 'FROM.BIN', 'TO.BIN', 0, null, {}, (x) => { const w = watched(x); w.arm = (d) => { w.seen = {}; w.on = (k, c) => { if (k === 'write' && c === 1) { d.poke(CPSIZE, size & 255); d.poke(CPSIZE + 1, size >> 8); } }; }; return w; }]),
  ];
  for (const [what, from, to, code, set, opts, wrap] of cases) {
    for (const there of [true, false]) {
      // (the card has a settings file or not: the capacities above count FROM and TO alone)
      const inner = createMemoryDisk(there ? { 'FROM.BIN': src, 'TO.BIN': old } : { 'FROM.BIN': src }, opts);
      if (what.startsWith('full') && !there) continue;
      const disk = wrap ? wrap(inner) : inner;
      const d = machine(disk);
      d.str(NAME1, 'x');
      disk.arm?.(d);
      set?.(inner);
      const w = `${what}, ${there ? 'old file there' : 'no old file'}`;
      const r = d.copy(from, to);
      failed(r, code, w);
      inner.setMedia(true); inner.setReadOnly(false);
      ok(same(inner.get('FROM.BIN'), src), w + ': source unharmed');
      ok(there ? same(inner.get('TO.BIN'), old) : !inner.get('TO.BIN'), `${w}: destination as it was (${inner.get('TO.BIN')?.length})`);
      shut(d, inner, w);
      if (!/fails/.test(what)) {                    // the card is still usable (a failing disk fails for ever)
        inner.put('S.BIN', pattern(300));
        ok(!d.copy('S.BIN', 'T.BIN').carry || /bytes than|shorter|full/.test(what), w + ': the next copy works');
      }
    }
  }
  // a file of the program's own open (printing has one): refused, and the file goes on
  const disk = createMemoryDisk({ 'FROM.BIN': src });
  const d = machine(disk);
  d.str(NAME1, 'P.BIN'); d.call(K.WOPEN, { h: NAME1 >> 8, l: NAME1 & 255 });
  failed(d.copy('FROM.BIN', 'TO.BIN'), 0, 'a file is open');
  eq(d.peek(FOPEN), 1, 'it stays open');
  ok(!d.call(K.WCLOSE).carry && !!disk.get('P.BIN') && !disk.get('TO.BIN'), 'and closes');
};

sections.break = () => {
  const src = pattern(60000, 2), old = pattern(100, 8);
  const card = () => watched(createMemoryDisk({ 'FROM.BIN': src, 'BIG.BIN': src, 'OUT.BIN': old, 'DOCA.LGP': DOCA }));
  // held during a long copy: the copy stops and says so
  let disk = card(), d = machine(disk);
  disk.seen = {}; disk.on = (k, n) => { if (k === 'write' && n === 40) d.down(['^', ' ']); };
  failed(d.copy('FROM.BIN', 'OUT.BIN'), 128, 'BREAK from outside a program');
  d.up(['^', ' ']); d.settle();
  ok(disk.seen.write < 60, 'stopped soon: ' + disk.seen.write);
  ok(same(disk.get('OUT.BIN'), old), 'the old file stands');
  shut(d, disk, 'BREAK');
  // by a program: it gets the answer and stays
  disk = card(); d = machine(disk);
  const w = d.load(['DOCA']).DOCA;
  disk.seen = {}; disk.on = (k, n) => { if (k === 'write' && n === 40) d.down(['^', ' ']); };
  d.down(['f']); d.run(200); d.up(['f', '^', ' ']); d.settle();
  eq([...d.data(w, 8)].slice(5), [1, 128, 1], 'the program was told: carry, stopped, returned');
  ok(d.order().includes(w) && same(disk.get('OUT.BIN'), old), 'it is still open, the old file stands');
  shut(d, disk, 'BREAK in a program');
  // the card stops answering in the middle and BREAK is held: the program is stopped, both handles are given up
  for (const [what, method, at] of [['a read', 'read', 30], ['a write', 'write', 30], ['the second open', 'open', 1]]) {
    disk = card(); d = machine(disk);
    const p = d.load(['DOCA']).DOCA;
    disk.seen = {};
    disk.hang = (k, args) => k === method && (method === 'open' ? args[0] === 'OUT.BIN' : (disk.seen[k] ?? 0) >= at);
    d.down(['f']); d.run(10); d.up(['f']); d.run(20);
    eq([d.peek(FOPEN), d.peek(FOPEN2)].map((x) => x > 0), [true, true], what + ': hung in the copy');
    d.down(['^', ' ']); d.run(90); d.up(['^', ' ']); disk.hang = null; d.run(60); d.settle();
    ok(!d.order().includes(p), what + ': the stuck program is closed');
    ok(same(disk.get('OUT.BIN'), old) && same(disk.get('BIG.BIN'), src), what + ': the files stand');
    shut(d, disk, 'BREAK while stuck at ' + what);
    ok(!d.copy('BIG.BIN', 'OUT.BIN').carry && same(disk.get('OUT.BIN'), src), what + ': and the next copy works');
  }
};

sections.rundoc = () => {
  const text = (w, at) => { const b = d.data(w, at + 13).slice(at), n = b.indexOf(0); return String.fromCharCode(...b.slice(0, n)); };
  const s = (w) => [...d.data(w, 5)];
  const disk = createMemoryDisk({ 'DOCA.LGP': DOCA, 'DOCB.LGP': DOCA, 'OLD.LGP': OLD });
  let d = machine(disk);
  // not open: opened, the document is there in init, once
  d.rundoc('DOCA.LGP', 'FIRST.TXT');
  const a = d.order()[0];
  eq([s(a).slice(0, 3), text(a, 16)], [[1, 0, 0], 'FIRST.TXT'], 'a new program has it in init, no key');
  d.press(['g']); eq(d.data(a, 5)[4], 1, 'once');
  // open: raised, told
  d.press(['1']);                       // (DOCA takes every key; so by the call)
  d.rundoc('DOCB', 'B.PNT');
  const b = d.order()[0];
  eq([b !== a, text(b, 16)], [true, 'B.PNT'], 'the second program');
  d.rundoc('DOCA', 'SECOND.WRI');
  eq([d.order()[0], s(a).slice(0, 4), text(a, 32)], [a, [1, 0, 1, 0], 'SECOND.WRI'], 'raised, KEY_DOC, the name');
  d.press(['g']); eq(d.data(a, 5)[4], 1, 'once');
  eq(d.peek(DOCWIN), 0, 'nothing pending');
  // from a program: another, twice in a row (the last wins), a name of twelve, itself, with K_RUN after
  d.press(['r']); eq([d.order()[0], text(b, 32), s(b)[2]], [b, 'ONE.TXT', 1], 'r: the other is raised and told');
  d.rundoc('DOCA', 'X'); d.press(['t']); eq([d.order()[0], text(b, 32), s(b)[2]], [b, 'TWELVE12.TXT', 2], 'two in a row: one key, the last');
  d.rundoc('DOCA', 'X'); d.press(['u']); eq([d.order()[0], s(b)[2], d.peek(DOCWIN)], [b, 2, 0], 'K_RUN after: opened only');
  d.rundoc('DOCA', 'X'); const n = s(a)[2]; d.press(['s']); eq([d.order()[0], s(a)[2], text(a, 32)], [a, n + 1, 'ONE.TXT'], 'itself');
  d.press(['c']); eq([d.order().includes(a), d.order()[0], s(b)[2], text(b, 32)], [false, b, 3, 'ONE.TXT'], 'and closing the caller');
  // no document: as K_RUN
  d.rundoc('DOCB', ''); eq([s(b)[2], d.peek(DOCWIN), d.peek(PEND)], [3, 0, 0], 'no name, no key');
  d.rundoc('', 'Y.TXT'); eq([d.peek(DOCWIN), d.peek(PEND)], [0, 0], 'no program, nothing');
  // a box asked for by the caller: the other waits until it is answered
  d = machine(disk);
  d.rundoc('DOCB', 'X'); const q = d.order()[0]; d.rundoc('DOCA', 'X'); const p = d.order()[0];
  d.down(['d']); d.turn(); d.turn(); d.up(['d']);
  for (let i = 0; i < 40; i++) d.turn();
  eq([d.peek(DLG), d.peek(PEND), d.order()[0], s(q)[2]], [3, 2, p, 0], 'the box is up, the other not yet told');
  d.arm(); d.down(['\n']); d.turn(); d.turn(); d.up(['\n']); d.settle();
  eq([d.peek(DLG), d.order()[0], s(q)[2], text(q, 32)], [0, q, 1, 'ONE.TXT'], 'answered: raised and told');
  // a program whose header says 17: opened and raised, told nothing
  d = machine(disk);
  d.rundoc('OLD', 'Z.TXT');
  const o = d.order()[0];
  eq([s(o).slice(0, 3), d.peek(DOCWIN)], [[1, 1, 0], 0], 'old program, new: nothing');
  d.rundoc('DOCA', 'Q'); d.rundoc('OLD', 'Z.TXT');
  eq([d.order()[0], s(o)[2], d.peek(DOCWIN)], [o, 0, 0], 'old program, open: raised, no key');
  d.paintOk('after it all');
};

sections.refused = () => {
  const disk = createMemoryDisk({ 'DOCA.LGP': DOCA, 'HANG.LGP': HANG, 'BAD.LGP': DOCA.slice(0, 10) });
  const d = machine(disk);
  const none = (what) => {
    eq([d.peek(DOCWIN), d.peek(PEND), d.peek(0xE5E1)], [0, 0, 0], what + ': nothing pending');
    d.press(['3']); d.press(['x']);
  };
  d.rundoc('NOPE', 'A.TXT'); none('no such program');
  d.rundoc('BAD', 'A.TXT'); none('not a program');
  disk.setMedia(false); d.rundoc('DOCA', 'A.TXT'); disk.setMedia(true); none('no card');
  d.str(NAME1, 'HANG'); d.str(NAME2, 'A.TXT'); d.call(K.RUNDOC, { h: NAME1 >> 8, l: NAME1 & 255, d: NAME2 >> 8, e: NAME2 & 255 });
  d.run(20); d.down(['^', ' ']); d.run(90); d.up(['^', ' ']); d.run(10); d.settle();
  eq(d.order().length, 2, 'the hung one is gone'); none('stopped in init');
  // and the next open of a program gets none
  d.load(['DOCA']);
  const w = d.order()[0];
  eq([...d.data(w, 3)], [1, 1, 0], 'a later open: no document, no key');
};

runSections();
