// "Leap > Return to board menu" (docs/MENUS.md): register $0A, the box, what is saved first.
//   node tools/build-desk.mjs && node tests/boardmenu.mjs
// PLANT=1: what each section looks at is made wrong; every section must fail.
import { boot, diskOf, createMemoryDisk, read, ok, eq, sections, runSections, PLANT, MENU, MN, MX0, DLG, DANS, THEME } from './harness.mjs';

const NOTEPAD = read('build/lgp/NOTEPAD.LGP');
const LABEL = 'Return to board menu', ROW = 2, FOPEN = 0xF076, DBLK = 0xE522, BREAKKEYS = ['^', ' '];

function machine(disk = diskOf({}), { reads = null } = {}) {
  const d = boot(disk), regs = d.m.added.hwregs;
  if (reads !== null) {                                 // $0A reads this: a board or lab from before it reads 0
    const was = regs.portRead;
    let selected = 0;
    const write = regs.portWrite;
    regs.portWrite = (port, v, t) => { if ((port & 0xFF) === 0x27) selected = v; write(port, v, t); };
    regs.portRead = (port, t) => ((port & 0xFF) !== 0x27 && selected === 0x0A ? reads : was(port, t));
  }
  const labels = () => Array.from({ length: d.peek(MN) }, (_, r) => { const a = 0xF080 + 4 * r; return String.fromCharCode(...d.bytes(d.peek16(a), d.peek(a + 2))); });
  const openLeap = () => { d.warp(22, 7); d.buttonDown(); d.buttonUp(); };
  const rowAt = (r) => [d.peek16(MX0) + 20, 2 * (10 + 8 * r) + 7];
  const choose = () => { openLeap(); d.warp(...rowAt(ROW)); d.buttonDown(); d.buttonUp(); };
  const text = (a) => { let s = ''; for (let c; (c = d.peek(a)); a++) s += String.fromCharCode(c); return s; };
  // the box's lines, as its block gives them
  const lines = () => { const b = d.peek16(DBLK), n = d.peek(b + 2) & 7; return Array.from({ length: n }, (_, i) => text(d.peek16(b + 3 + 2 * i))); };
  const asked = () => regs.takeMenuAsked();
  return Object.assign(d, { labels, openLeap, rowAt, choose, lines, asked });
}
const config = (d) => { const b = d.disk.get('LEAPG.CFG'); return b ? b[3] : null; };

sections.item = () => {
  const d = machine();
  d.openLeap();
  eq(d.labels(), ['Programs...', PLANT ? 'x' : '', LABEL], 'the Leap menu: under a line');
  d.press(['x']);
  eq(d.peek(MENU), 0, 'closed');
  d.paintOk('menu opened and put away');
};

sections.older = () => {
  for (const reads of [0, 0xFF]) {
    const d = machine(diskOf({}), { reads: PLANT ? 1 : reads });
    d.openLeap();
    eq(d.labels(), ['Programs...'], `$0A reads ${reads}: the menu as before`);
    d.press(['x']);
  }
};

sections.version = () => {
  for (const reads of [2, 0xFE]) {
    const d = machine(diskOf({}), { reads: PLANT ? 0 : reads });
    d.openLeap();
    eq(d.labels()[ROW], LABEL, `$0A reads ${reads}: a later version has the row`);
    d.press(['x']);
  }
};

sections.cancel = () => {
  const d = machine();
  const ways = { Enter: () => d.press(['\n']), Esc: () => d.press(['^', ' ']), click: () => d.dlgClick(1), letter: () => { d.arm(); d.press(['c']); } };
  for (const [name, way] of Object.entries(ways)) {
    d.choose();
    eq(d.peek(DLG), 3, name + ': the box is up');
    eq(d.lines(), ["Return to the board's menu?", 'The desktop stops, and memory is lost.'], name + ': its lines, nothing unsaved');
    d.paintOk(name + ': the box');
    way();
    eq([d.peek(DLG), d.peek(DANS), d.asked()], [0, PLANT ? 0 : 1, false], name + ': cancelled, nothing asked of the board');
    d.paintOk(name + ': gone');
  }
  eq(d.order().length, 2, 'the windows are still there');
  // BREAK already held when the box opens: no key to cancel it, and the 3 s way out closes no program
  d.down(BREAKKEYS); d.run(2); d.choose(); d.run(300); d.up(BREAKKEYS); d.settle();
  eq([d.order().length, d.asked()], [2, false], 'BREAK held on the box stops nothing');
};

sections.goes = () => {
  for (const [name, way] of [['click', (d) => d.dlgClick(0)], ['letter', (d) => { d.arm(); d.press(['r']); }]]) {
    const d = machine();
    d.press(['^', 'c']);                                 // the desk's next colour: not saved yet
    const theme = d.peek(THEME);
    eq([theme, config(d)], [1, null], name + ': changed, not yet saved');
    d.choose();
    eq(d.asked(), false, name + ': nothing before the answer');
    d.poke(FOPEN, 1);                                   // a file left open for writing
    way(d);
    eq(d.asked(), !PLANT, name + ': the board is asked for its menu');
    eq(d.peek(FOPEN), 0, name + ': no file left open');
    eq(config(d), theme, name + ': the settings were saved first');
  }
  const d = machine();                                  // a box opened with no window at all
  d.press(['x']); d.press(['x']);
  eq(d.order(), [], 'no window');
  d.choose(); d.dlgClick(0);
  eq(d.asked(), !PLANT, 'it goes with no window open');
};

// Return with nothing changed leaves the settings file alone, whatever the start made of it
sections.kept = () => {
  const was = machine(diskOf({ NOTEPAD }));
  was.load(['NOTEPAD']);
  was.press(['^', 'c']);
  was.choose(); was.dlgClick(0);
  const good = Uint8Array.from(was.disk.get('LEAPG.CFG'));
  const leave = (disk, what, after = () => {}) => {
    const d = machine(disk);
    after(d);
    d.choose(); d.dlgClick(0);
    eq(d.asked(), true, what + ': it goes');
    eq(Array.from(disk.get('LEAPG.CFG')), PLANT ? [] : Array.from(good), what + ': the file is unchanged');
  };
  // the card gives no file at the start
  const card = createMemoryDisk({ 'LEAPG.CFG': good, 'NOTEPAD.LGP': NOTEPAD });
  let broken = true;
  leave({ ...card, open: (...a) => (broken ? { error: 1 } : card.open(...a)) }, 'card opens fail at the start', () => { broken = false; });
  // a program the file names is not on the card
  leave(createMemoryDisk({ 'LEAPG.CFG': good }), 'a program is missing');
};

// (Notepad takes the plain keys, so windows are raised by the View menu and "Programs" opened by the Leap menu; load()
// leaves the list)
const leap = (d, row) => { d.openLeap(); d.warp(...d.rowAt(row)); d.buttonDown(); d.buttonUp(); };

sections.unsaved = () => {
  const d = machine(diskOf({ NOTEPAD }));
  const at = d.load(['NOTEPAD'], { keepList: true });
  d.choose();
  eq(d.lines().length, 2, 'Notepad with nothing typed: no warning');
  d.press(['\n']);
  d.press(['a']);
  d.choose();
  eq(d.lines(), ["Return to the board's menu?", 'The desktop stops, and memory is lost.', 'Unsaved changes will be lost in:', PLANT ? '' : d.title(at.NOTEPAD)], 'the warning names it');
  d.paintOk('the warning');
  d.press(['\n']);
  eq([d.peek(DLG), d.asked()], [0, false], 'Cancel is the default');
  // hidden ("Return to desktop", its first menu's last row): still warned of
  d.click(d.peek16(0x6D03 + 2) + 6, 7); d.click(...d.rowAt(d.peek(MN) - 1));
  eq(d.order().includes(at.NOTEPAD), false, 'Notepad hidden');
  d.choose();
  eq(d.lines()[3], d.title(at.NOTEPAD), 'a hidden window with changes is named');
  d.press(['\n']);
  d.click(d.peek16(0x6D03 + 2 * (d.peek(0x6D01) - 1)) + 6, 7); d.click(...d.rowAt(d.peek(MN) - 1));   // View, its last row
  eq(d.order()[0], at.NOTEPAD, 'brought back');
  d.click(d.peek16(0x6D03 + 2 * (d.peek(0x6D01) - 1)) + 6, 7); d.click(...d.rowAt(1 + d.order().indexOf(0)));   // View
  eq(d.order()[0], 0, 'Counter in front, Notepad behind');
  d.choose();
  eq(d.lines()[3], d.title(at.NOTEPAD), 'found behind another window');
  d.press(['\n']);
  // Notepad's own box after ours is still answered to Notepad, not taken for ours
  d.click(114 + 6, 7);                                   // View, and Notepad's row
  d.click(...d.rowAt(1 + d.order().indexOf(at.NOTEPAD)));
  eq(d.order()[0], at.NOTEPAD, 'Notepad in front');
  const g = d.geom(at.NOTEPAD);
  d.click(g.x + 20, 2 * (g.y + 6));
  eq(d.peek(DLG), 3, 'its close box: Notepad asks');
  d.dlgClick(0);
  eq([d.order().includes(at.NOTEPAD), d.asked()], [false, false], "Don't save closes Notepad, and the board is not asked");
  d.choose();
  eq(d.lines().length, 2, 'closed: nothing unsaved');
  d.press(['\n']);
};

sections.others = () => {
  const d = machine(diskOf({ NOTEPAD, NOTE2: NOTEPAD }));
  d.load(['NOTEPAD'], { keepList: true }); d.press(['a']);
  leap(d, 0);                                           // "Programs", on the one last chosen
  d.press(['k'], 1); d.press(['\n']);
  d.press(['a']);
  d.choose();
  eq(d.order().length, 5, 'both are open');
  const last = d.lines()[3] ?? '';
  ok(last.endsWith(PLANT ? '!' : ' and others'), 'two with changes: ' + last);
  d.paintOk('two with changes');
  d.press(['\n']);
  eq(d.asked(), false, 'cancelled');
};

runSections();
