// The kernel's overlays in slot 2 (src/overlay.asm, docs/MEMORY_PLAN.md): calls into them from programs, nested calls, an
// interrupt at every instruction of the call's machinery, and BREAK inside one.
//   node tools/build-desk.mjs && node tests/overlay.mjs
import { boot, diskOf, assemble, ok, eq, sections, runSections, PROGS, BANK, DLG, PLANT, Stop, sym, current } from './harness.mjs';

const OLD = assemble('OLD', 'tests/fixtures/ovold.asm');
const SYS = 2, BOX = 4, MENU_ = 0xE7E0;
const planted = new Set();
const plant = () => PLANT && !planted.has(current()) && !!planted.add(current());
const must = (got, want, what) => eq(got, plant() ? [want, 'planted'] : want, what);

function machine(seed = 1, disk = null) {
  disk ??= (() => { const k = diskOf({ OLD }); k.put('NOTE.TXT', Buffer.from('hello')); return k; })();
  const d = boot(disk, { seed });
  d.press(['x']); d.press(['x']);
  const w = d.load(['OLD']).OLD;
  d.w = w;
  d.b = (a) => d.memory.ram[d.peek(PROGS + 16 * w + 2) * BANK + (a & 0x1FFF)];
  d.str = (a) => { let s = ''; for (let i = 0; d.b(a + i); i++) s += String.fromCharCode(d.b(a + i)); return s; };
  // what slot 2 shows: the register, and the kernel's note of it
  d.slot = () => [d.memory.read(0x12), d.peek(sym.get('OVBANK'))];
  return d;
}
const atRest = (d, what) => must(d.slot(), [SYS, SYS], what + ': slot 2 is SYS again');

sections.old = () => {
  const d = machine();
  must(d.b(0xC000), 1, 'init found the file (fd_find)'); atRest(d, 'after init');
  d.press(['o']); must(d.b(0xDF00), 1, 'the list is up (fd_open)'); atRest(d, 'after fd_open'); d.paintOk('the list (fd_draw)');
  for (const c of 'note') d.press([c]);
  d.press(['\n']); must([d.b(0xC001), d.str(0xDF08)], [1, 'NOTE.TXT'], 'chosen (fd_key)'); atRest(d, 'after fd_key'); d.paintOk('the list gone');
  d.press(['s']); d.press(['^', ' ']); must([d.b(0xC001), d.b(0xDF00)], [2, 0], 'Save As, cancelled');
};

// the list in a program's own window, with no box up: its buttons are where they are drawn and a click on each acts; what
// the kernel keeps for dialogs is not touched (the button count was once read through an empty block: 255 entries written)
sections.list = () => {
  const d = machine();
  const kept = () => [[0xE522, 0xE533], [0xE541, 0xE55A]].flatMap(([a, b]) => Array.from({ length: b - a }, (_, i) => d.peek(a + i)));
  const before = kept();
  d.press(['o']); d.paintOk('the list');
  must(kept(), before, 'the dialog state after fd_open');
  const g = () => d.order().includes(d.w) && d.geom(d.w);
  const click = (x) => { const w = g(); d.click(w.x + x, 2 * (w.y + w.h - 12 + 5) + 1); };
  click(40); must([d.b(0xDF00), d.b(0xDF05)], [1, 1], 'All files'); d.paintOk('all files');
  must(kept(), before, 'the dialog state after a click');
  click(200); must([d.b(0xDF00), d.b(0xC001)], [0, 2], 'Cancel'); d.paintOk('cancelled');
  d.press(['o']); for (const c of 'note') d.press([c]);
  click(280); must([d.b(0xDF00), d.b(0xC001)], [0, 1], 'Open'); d.paintOk('opened');
};

// an overlay called from inside an overlay: a dialog's answer is given from the BOX, and the program looks from there; and
// a restart, where loading the settings (SYS) starts a program that looks (BOX) and then goes on loading
sections.nested = () => {
  const d = machine();
  d.press(['d']); must(d.peek(DLG), 3, 'the box is up'); atRest(d, 'box up'); d.paintOk('the box');
  d.press(['\n']); must([d.b(0xC002), d.peek(DLG)], [1, 0], 'looked from inside the answer'); atRest(d, 'after the answer'); d.paintOk('after');
  d.run(600); d.settle();
  const e = boot(d.disk, { seed: 3 });
  eq(e.order().length, d.order().length, 'the windows are back after a restart');
  must([e.memory.read(0x12), e.peek(sym.get('OVBANK'))], [SYS, SYS], 'after the restart: slot 2 is SYS');
  e.paintOk('restored');
  // a menu (SYS) over the list (BOX draws it)
  const slot = () => [e.memory.read(0x12), e.peek(sym.get('OVBANK'))];
  e.press(['o']); e.paintOk('the list up again');
  e.click(20, 7); must([e.peek(MENU_) !== 0, ...slot()], [true, SYS, SYS], 'a menu over the list');
  e.press(['z']); e.paintOk('menu gone'); must(slot(), [SYS, SYS], 'after the menu');
};

// a call of fd_find from outside: its answer and every register, with `inject` run before the instruction numbered `at` of
// those in the overlay call's own code
function call(d, at, inject) {
  const s = d.state, idle = sym.get('IDLE'), idleSP = s.sp, NAME = 0x6800;
  [...'NOTE.TXT\0'].forEach((c, i) => d.poke(NAME + i, c.charCodeAt(0)));
  const mine = (pc) => (pc >= sym.get('ov_sys') && pc < sym.get('x_savecfg')) || pc === sym.get('x_fd_find');
  const sp = (idleSP - 2) & 0xFFFF;
  d.poke(sp, idle & 255); d.poke(sp + 1, idle >> 8);
  Object.assign(s, { sp, pc: sym.get('x_fd_find'), h: NAME >> 8, l: NAME & 255, b: 0x12, c: 0x34, ix: 0x5678, halted: 0, prefix: 0 });
  let seen = 0, hit = null;
  for (let n = 0; !(s.pc === idle && s.sp === idleSP); n++) {
    if (n > 2e6) throw new Stop('the call did not return, pc=$' + s.pc.toString(16));
    if (mine(s.pc) && seen++ === at) { hit = s.pc; if (inject() === 'stop') return { seen, hit, dropped: true }; }
    d.m.stepInstruction();
  }
  return { seen, hit, out: [s.a, s.f, s.b, s.c, s.h, s.l, s.ix, ...d.slot(), d.b(0xDF28)] };
}
// an interrupt taken now, as the chip takes one
const interrupt = (d) => {
  const s = d.state;
  s.sp = (s.sp - 2) & 0xFFFF; d.poke(s.sp, s.pc & 255); d.poke(s.sp + 1, s.pc >> 8);
  s.pc = 0x38; s.halted = 0; s.iff1 = s.iff2 = 0;
};

sections.interrupt = () => {
  const d = machine();
  d.run(2); d.settle();
  const clean = call(d, -1);
  must([clean.out[0], clean.out[7], clean.out[8], clean.out[9]], [0, SYS, SYS, 5], 'found, 5 bytes');
  ok(clean.seen > 30, 'instructions of the call: ' + clean.seen);
  for (let at = 0; at < clean.seen; at++) {
    const r = call(d, at, () => interrupt(d));
    if (!ok(JSON.stringify(r.out) === JSON.stringify(clean.out), `interrupted at $${r.hit?.toString(16)}: ${r.out} for ${clean.out}`)) break;
  }
};

sections.breakat = () => {
  // BREAK's interrupt at instructions all through the call's machinery, a program's routine running
  let d = machine();
  d.run(2); d.settle();
  const total = call(d, -1).seen;
  for (let at = 0; at < total; at += 3) {
    d = machine(at + 2);
    const s = d.state;
    let sawBox = 0;
    const r = call(d, at, () => {
      sawBox = d.memory.read(0x12);
      d.poke(sym.get('INPROG'), 1); d.poke(sym.get('BRKN'), 59); d.poke(sym.get('PWHO'), d.w); d.down(['^', ' ']);
      interrupt(d);
      return 'stop';
    });
    for (let n = 0; !(s.pc === sym.get('IDLE')); n++) { if (n > 3e6) throw new Stop('no recovery from $' + r.hit.toString(16)); d.m.stepInstruction(); }
    d.up(['^', ' ']); d.settle();
    if (!must([...d.slot(), d.order().includes(d.w)], [SYS, SYS, false], `BREAK at $${r.hit.toString(16)} (slot 2 was ${sawBox}): slot, the program still open`)) break;
  }
};

sections.breakprog = () => {
  // and by itself: a program that never stops looking for a file is stopped by BREAK held, wherever that finds it
  let inBox = 0;
  for (let k = 0; k < 6; k++) {
    const d = machine(k + 11);
    d.down(['h']); d.run(4); d.up(['h']); d.run(3 + k);
    for (let n = 0; !(d.state.pc >= 0x4000 && d.state.pc < 0x6000 && d.memory.read(0x12) === BOX); n++) { if (n > 2e6) throw new Stop('never in the overlay'); d.m.stepInstruction(); }
    inBox++;
    d.poke(sym.get('BRKN'), 59); d.down(['^', ' ']); interrupt(d); d.run(20); d.up(['^', ' ']); d.run(5); d.settle();
    must(d.order().includes(d.w), false, 'stopped from inside the overlay');
    atRest(d, 'after BREAK');
    d.press(['3']); d.paintOk('the list of programs'); d.click(20, 7); ok(d.peek(MENU_) !== 0, 'a menu opens'); d.press(['z']); d.paintOk('and gone');
  }
  eq(inBox, 6, 'each time inside');
  // held for real, the same
  const d = machine(5);
  d.down(['h']); d.run(4); d.up(['h']); d.down(['^', ' ']); d.run(90); d.up(['^', ' ']); d.run(5); d.settle();
  must(d.order().includes(d.w), false, 'held a second');
  atRest(d, 'after BREAK held');
};

runSections();
