// The desktop's icons and the Trash (docs/DESKTOP.md). Build first: node tools/build-desk.mjs
//   node tests/desk-icons.mjs        ONLY=draw,windows,select,open,drag,home,reread,keyfirst,shown,closed,during,refused   PLANT=1
import { execFileSync } from 'node:child_process';
import { readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { boot, createMemoryDisk, read, eq, sections, runSections, root, sym, Stop, PLANT, current, DRAG, DLG, ZLIST, ZCNT, PROGS, BANK } from './harness.mjs';
import { icon, smallIcon } from '../tools/icons.mjs';

// Files' own labels
const out = `${tmpdir()}/desk-icons-${process.pid}.sym`;
execFileSync('sjasmplus', ['--nologo', '--msg=none', '-Isrc', `-DOUT="${out}.bin"`, `--sym=${out}`, 'programs/files-mgr.asm'], { cwd: root });
const S = Object.fromEntries(readFileSync(out, 'utf8').split('\n').map((l) => l.match(/^(\S+):\s+EQU\s+0x([0-9A-F]+)/i)).filter(Boolean).map((m) => [m[1], parseInt(m[2], 16) & 0xFFFF]));
rmSync(out); rmSync(out + '.bin', { force: true });
const IDLE = sym.get('IDLE');

const planted = new Set();
const plant = () => PLANT && !planted.has(current()) && !!planted.add(current());
const must = (got, want, what) => eq(got, plant() ? [want, 'planted'] : want, what);

const DSEL = 0xF0E8, DLIT = 0xF0E9, GHOST = 0xE750 + 17 * 8, MSG = 0xE716, MSGLEN = 0xE718;
const FILES = read('build/lgp/FILES.LGP');
// the column: x 424 to 504; cells of 34 units from 14, 38 apart
const CELL = { card: 0, programs: 1, trash: 2 };
const top = (i) => 14 + 38 * i;
const mid = (i) => [464, 2 * (top(i) + 17)];

function machine(files = {}, { files_lgp = true } = {}) {
  const disk = createMemoryDisk({});
  if (files_lgp) disk.put('FILES.LGP', FILES);
  for (const [n, b] of Object.entries(files)) disk.put(n, b);
  const d = boot(disk);
  d.press(['x']); d.press(['x']);
  d.idle = () => { for (let i = 0; i < 40; i++) d.turn(); d.settle(); };
  d.on = (name) => d.click(...mid(CELL[name]));
  d.dbl = (name) => { d.on(name); d.on(name); d.idle(); };
  d.msg = () => { const p = d.peek16(MSG); return p ? String.fromCharCode(...d.bytes(p, d.peek(MSGLEN))) : ''; };
  d.asked = () => d.peek(DLG) >= 3;
  d.front = () => d.order()[0];
  // Files opened from the Card icon; row(i) = the middle of list row i on the screen
  d.files = () => { d.dbl('card'); d.w = d.front(); return d; };
  d.row = (i) => { const g = d.geom(d.w); return [g.x + 60, 2 * (g.y + 22 + 9 * i) + 8]; };
  d.hold = (i, to) => { d.warp(...d.row(i)); d.buttonDown(); d.warp(...to); for (let k = 0; k < 4; k++) d.turn(); };
  d.drop = () => { d.buttonUp(); d.idle(); };
  d.has = (n) => disk.names().includes(n);
  // a byte of Files' data, and the chosen row
  d.at = (a) => d.peek(PROGS + 16 * d.w + 2) * BANK + (a & 0x1FFF);
  d.sel = () => d.memory.ram[d.at(S.SEL)];
  // the front window closed by its box; the front one dragged by its title to the left edge
  d.shut = () => { const g = d.geom(d.front()); d.click(g.x + 20, 2 * (g.y + 5)); d.idle(); };
  d.left = () => { const g = d.geom(d.front()); d.drag(g.x + 100, 2 * g.y + 10, 100, 2 * g.y + 10); d.idle(); };
  return d;
}

// the three icons on the screen against their art, and the desk behind their see-through pixels
function artShows(d, name, behind, what) {
  const i = CELL[name], pix = icon(name), x0 = 424 + 16, y0 = 2 * (top(i) + 1);
  let wrong = 0;
  for (let y = 0; y < 48; y++) for (let x = 0; x < 48; x++) {
    let want = (pix[y * 24 + (x >> 1)] >> (x & 1 ? 0 : 4)) & 15;
    if (want === 1) want = behind(x0 + x, y0 + y);
    if (d.pixel(x0 + x, y0 + y) !== want) wrong++;
  }
  must(wrong, 0, `${what}: the ${name} icon`);
}
const desk = (x, y) => (x % 4 === (y & 1) * 2 ? 2 : 3);
const chosen = () => 6;

sections.draw = () => {
  const d = machine();
  for (const n of Object.keys(CELL)) artShows(d, n, desk, 'at the start');
  d.paintOk('an empty desk');
  d.press(['c', '^']); d.idle();
  for (const n of Object.keys(CELL)) artShows(d, n, desk, 'another desk colour');
  d.paintOk('another colour');
};

// windows lie over the icons, and what they uncover comes back
sections.windows = () => {
  const d = machine();
  d.press(['1']); d.idle(); d.paintOk('a window open beside them');
  const step = (keys, what) => { d.press(keys, 6); d.idle(); d.paintOk(what); };
  for (let i = 0; i < 6; i++) step(['^', '8'], 'moved right ' + i);
  for (let i = 0; i < 6; i++) step(['^', '6'], 'moved down ' + i);
  for (let i = 0; i < 4; i++) step(['p'], 'wider ' + i);
  for (let i = 0; i < 4; i++) step(['q'], 'shorter ' + i);
  step(['o'], 'narrower');
  // dragged about, across the column
  const g = () => d.geom(d.order()[0]);
  for (const [x, y] of [[400, 30], [330, 60], [460, 100], [200, 20], [420, 8], [100, 120]]) {
    const w = g();
    d.drag(w.x + 60, 2 * w.y + 10, x, 2 * y + 10); d.idle();
    d.paintOk(`dragged to ${x},${y}`);
  }
  step(['2'], 'a second window over the first');
  step(['x'], 'closed');
  step(['x'], 'all closed');
  for (const n of Object.keys(CELL)) artShows(d, n, desk, 'uncovered');
};

sections.select = () => {
  const d = machine();
  for (const n of Object.keys(CELL)) {
    d.on(n); d.idle();
    must(d.peek(DSEL), CELL[n] + 1, n + ': chosen');
    artShows(d, n, chosen, 'chosen');
    for (const o of Object.keys(CELL)) if (o !== n) artShows(d, o, desk, 'not chosen');
    d.paintOk(n + ' chosen');
    must(d.peek(ZCNT), 0, n + ': one click opens nothing');
    d.run(40);                                        // (not a double click with the next)
  }
  d.click(200, 200); d.idle();
  must(d.peek(DSEL), 0, 'a click on the desk lets go');
  d.paintOk('let go');
  d.on('card'); d.press(['1']); d.idle();
  const g = d.geom(d.order()[0]);
  d.click(g.x + 60, 2 * (g.y + 30)); d.idle();
  must(d.peek(DSEL), 0, 'a click in a window too');
  d.paintOk('in a window');
  // under a window: the window has the click
  d.drag(g.x + 60, 2 * g.y + 10, 440, 2 * 30); d.idle();
  d.on('trash'); d.idle();
  must(d.peek(DSEL), 0, 'a covered icon is not chosen');
  d.paintOk('covered');
  // two clicks too far apart are two clicks
  d.press(['x']); d.idle();
  d.on('programs'); d.run(60); d.on('programs'); d.idle();
  must([d.peek(ZCNT), d.peek(DSEL)], [0, 2], 'slow clicks open nothing');
};

sections.open = () => {
  let d = machine({ 'A.TXT': new Uint8Array(3) });
  d.dbl('programs');
  must(d.order(), [2], 'Programs opens the launcher');
  d.paintOk('the launcher');
  d.press(['x']); d.idle();
  d.files();
  must([d.order().length, d.title(d.w)], [1, 'Files'], 'Card opens Files');
  d.paintOk('Files');
  d.dbl('programs');
  must([d.front(), d.order().length], [2, 2], 'the launcher over Files');
  d.dbl('card');
  must([d.front(), d.order().length], [d.w, 2], 'and raises Files when it is open');
  d.paintOk('raised');
  d.shut(); d.shut();
  d.dbl('trash');
  must([d.msg(), d.peek(ZCNT)], ['Drag a file from Files here to delete it.', 0], 'the Trash says what it is for');
  d.paintOk('the line');
  const why = 'Cannot open Files: is the card in, with FILES.LGP?';
  d = machine({}, { files_lgp: false });
  d.dbl('card');
  must([d.msg(), d.peek(ZCNT)], [why, 0], 'no FILES.LGP');
  d.paintOk('no program');
  d = machine();
  d.disk.setMedia(false);
  d.dbl('card');
  must([d.msg(), d.peek(ZCNT)], [why, 0], 'no card');
  d.paintOk('no card');
};

sections.drag = () => {
  const text = () => new Uint8Array(10);
  const d = machine({ 'A.TXT': text(), 'B.TXT': text(), 'LEAPG.CFG': text() }).files();
  const trash = mid(2), names = () => d.disk.names();
  d.left();                                           // (room to move it right, over the column, below)
  // held over the Trash: lit, the file's picture with the pointer
  d.hold(0, trash);
  must([d.peek(DRAG), d.peek(DLIT), d.peek(GHOST + 5)], [5, 1, 1], 'held over the Trash');
  must([d.peek16(GHOST), d.peek16(GHOST + 2)], [trash[0] + 8, trash[1] + 6], 'the picture beside the pointer');
  const shape = d.video.ram.slice(49 * 8192 + 512, 49 * 8192 + 768), art = smallIcon('doc-txt');
  must(shape.every((v, i) => v === ((art[i >> 1] >> (i & 1 ? 0 : 4)) & 15)), true, 'and it is the file\'s own icon');
  artShows(d, 'trash', chosen, 'lit');
  d.paintOk('lit');
  d.warp(200, 300); d.turn(); d.turn();
  must([d.peek(DLIT), d.peek(DRAG)], [0, 5], 'moved off: unlit');
  d.paintOk('unlit');
  d.drop();
  must([d.asked(), d.peek(DRAG), d.peek(GHOST + 5), names().includes('A.TXT')], [false, 0, 0, true], 'let go elsewhere: nothing');
  d.paintOk('dropped elsewhere');
  // on another icon: nothing
  d.hold(0, mid(0)); d.drop();
  must([d.asked(), d.order().length], [false, 1], 'let go on the Card: nothing');
  // dropped on the Trash: the question; Cancel keeps, Delete deletes
  d.hold(0, trash); d.drop();
  must([d.asked(), d.peek(DRAG), d.peek(GHOST + 5), d.peek(DLIT)], [true, 0, 0, 0], 'asked');
  d.paintOk('the question');
  d.press(['\n']); d.idle();
  must([d.asked(), names().includes('A.TXT')], [false, true], 'Enter is Cancel');
  d.hold(0, trash); d.drop(); d.dlgClick(0); d.idle();
  must([d.asked(), names().includes('A.TXT'), names().includes('B.TXT')], [false, false, true], 'Delete deletes it');
  d.paintOk('deleted');
  // the warnings are Files' own: the settings file
  const at = () => names().indexOf('LEAPG.CFG');
  d.hold(at(), trash); d.drop();
  must(d.asked(), true, 'LEAPG.CFG: asked');
  d.paintOk('the settings warning');
  d.dlgClick(1); d.idle();
  // a key gives the drag up
  d.hold(0, trash);
  d.press(['q'], 2);
  must([d.peek(DRAG), d.peek(DLIT), d.peek(GHOST + 5)], [0, 0, 0], 'a key: given up');
  d.drop();
  must(d.asked(), false, 'and letting go then does nothing');
  d.paintOk('given up');
  // a press that barely moves is a click; two are a double click
  d.warp(...d.row(0)); d.buttonDown(); d.warp(d.row(0)[0] + 4, d.row(0)[1] + 2); d.turn(); d.turn();
  must(d.peek(DRAG), 0, 'a small movement drags nothing');
  d.drop();
  // under a window the Trash takes nothing
  const g = d.geom(d.w);
  d.drag(g.x + 100, 2 * g.y + 10, g.x + 100 + 128, 2 * g.y + 10); d.idle();
  d.hold(0, [470, trash[1]]);
  must([d.peek(DRAG), d.peek(DLIT)], [5, 0], 'covered: not lit');
  d.drop();
  must(d.asked(), false, 'covered: nothing');
  d.paintOk('over the window');
  // the window's close box or a menu are not reached with a file held; the desk's icons stay as they were
  must(d.peek(DSEL), 0, 'no icon chosen by it');
};

// Files where it opens covers nothing of the column
sections.home = () => {
  const d = machine({ 'A.TXT': new Uint8Array(3) }).files();
  const g = d.geom(d.w);
  must([g.x, g.x + g.w], [32, 416], 'Files opens clear of the icons');
  d.hold(0, mid(2));
  must([d.peek(DRAG), d.peek(DLIT)], [5, 1], 'lit');
  d.drop();
  must(d.asked(), true, 'asked');
  d.dlgClick(0); d.idle();
  must(d.has('A.TXT'), false, 'deleted');
  d.paintOk('after');
};

// a press made while the list is being read again takes nothing: the row under it was another file's
sections.reread = () => {
  const d = machine({ 'A.TXT': new Uint8Array(3), 'B.TXT': new Uint8Array(3) }).files();
  d.dbl('programs');
  d.disk.put('0.TXT', new Uint8Array(3));             // sorts first: every row moves down one
  const g = d.geom(d.front()), sel = d.sel();
  d.warp(g.x + 20, 2 * (g.y + 5)); d.buttonDown(); d.nk[1] = 0;        // the launcher's close box
  for (let n = 0; d.state.pc !== S.scan; n++) { if (n > 1e7) throw new Stop('the card is not read again'); d.m.stepInstruction(); }
  d.warp(...d.row(0)); d.nk[1] |= 0x80;
  for (let k = 0; k < 4; k++) d.turn();
  d.warp(...mid(2)); for (let k = 0; k < 4; k++) d.turn();
  must([d.peek(DRAG), d.sel()], [0, sel + 1], 'nothing is taken, the same file stays chosen');
  d.drop();
  must(d.asked(), false, 'and nothing asked');
  // the next press counts
  d.hold(0, mid(2));
  must(d.peek(DRAG), 5, 'the next one drags');
  d.drop();
};

// a key before the drag has begun may move the choice: nothing is dragged
sections.keyfirst = () => {
  const d = machine({ 'A.TXT': new Uint8Array(3), 'B.TXT': new Uint8Array(3) }).files();
  d.warp(...d.row(0)); d.buttonDown();
  d.press(['b']);
  must(d.sel(), 1, 'the key chose B.TXT');
  d.warp(...mid(2)); for (let k = 0; k < 4; k++) d.turn();
  must([d.peek(DRAG), d.peek(GHOST + 5)], [0, 0], 'no drag');
  d.drop();
  must(d.asked(), false, 'nothing asked');
};

// the sprite is shown only once it is at its place (the interrupt may copy the records between two writes)
sections.shown = () => {
  const d = machine({ 'A.TXT': new Uint8Array(3) }).files();
  d.warp(...d.row(0)); d.buttonDown();
  d.poke16(GHOST, 0x123); d.poke16(GHOST + 2, 0x45);
  d.warp(...mid(2));
  for (let n = 0; d.peek(GHOST + 5) !== 1; n++) { if (n > 1e7) throw new Stop('no drag'); d.m.stepInstruction(); }
  must([d.peek16(GHOST), d.peek16(GHOST + 2)], [mid(2)[0] + 8, mid(2)[1] + 6], 'at its place when first shown');
  for (let k = 0; k < 4; k++) d.turn();
  d.drop();
};

// the last window closes under a drag: the Trash is painted unlit
sections.closed = () => {
  const d = machine({ 'A.TXT': new Uint8Array(3) }).files();
  d.hold(0, mid(2));
  must([d.peek(DRAG), d.peek(DLIT), d.peek(ZCNT)], [5, 1, 1], 'held, lit');
  const sp = (d.state.sp - 2) & 0xFFFF;
  d.poke16(sp, IDLE); Object.assign(d.state, { sp, pc: sym.get('k_close'), halted: 0, prefix: 0 });
  for (let k = 0; k < 6; k++) d.turn();
  must([d.peek(ZCNT), d.peek(DRAG), d.peek(DLIT), d.peek(GHOST + 5)], [0, 0, 0, 0], 'given up');
  artShows(d, 'trash', desk, 'unlit');
  d.paintOk('the last window gone');
  d.drop();
};

// what happens to the list, the card and BREAK while a file is held
sections.during = () => {
  const files = () => ({ 'A.TXT': new Uint8Array(3), 'B.TXT': new Uint8Array(3) });
  const again = (d) => { d.memory.ram[d.at(S.FRESH)] = 1; for (let k = 0; k < 6; k++) d.turn(); };
  // the dragged file goes from the card and the list is read again: another row is chosen, nothing is asked
  let d = machine(files()).files();
  d.hold(0, mid(2));
  d.disk.erase('A.TXT'); again(d);
  d.drop();
  must([d.asked(), d.has('B.TXT')], [false, true], 'the dragged file gone: nothing');
  d.paintOk('gone');
  // another file arrives above it: the question is still about the one dragged
  d = machine(files()).files();
  d.hold(0, mid(2));
  d.disk.put('0.TXT', new Uint8Array(3)); again(d);
  d.drop();
  must(d.asked(), true, 'a file added: asked');
  d.dlgClick(0); d.idle();
  must([d.has('A.TXT'), d.has('0.TXT'), d.has('B.TXT')], [false, true, true], 'the dragged one is deleted');
  // the card pulled: asked as Delete is, and nothing is lost
  d = machine(files()).files();
  d.hold(0, mid(2));
  d.disk.setMedia(false);
  d.drop();
  must(d.asked(), true, 'card out: asked');
  d.dlgClick(0); d.idle();
  if (d.asked()) { d.arm(); d.press(['\n']); d.idle(); }     // what Files says when it cannot delete
  must([d.asked(), d.peek(DRAG), d.peek(DLIT), d.peek(GHOST + 5)], [false, 0, 0, 0], 'card out: over');
  d.paintOk('card out');
  d.disk.setMedia(true);
  must([d.has('A.TXT'), d.has('B.TXT')], [true, true], 'card out: nothing deleted');
  // BREAK gives it up
  d = machine(files()).files();
  d.hold(0, mid(2));
  d.press(['^', ' '], 2);
  must([d.peek(DRAG), d.peek(DLIT), d.peek(GHOST + 5)], [0, 0, 0], 'BREAK: given up');
  d.drop();
  must([d.asked(), d.has('A.TXT')], [false, true], 'BREAK: nothing');
  d.paintOk('BREAK');
};

// K_DRAG is for a row held: a click on the column heads or the bar starts nothing
sections.refused = () => {
  const d = machine({ 'A.TXT': new Uint8Array(3) }).files();
  d.left();
  const g = d.geom(d.w);
  d.warp(g.x + 40, 2 * (g.y + 14)); d.buttonDown(); d.warp(...mid(2)); d.turn(); d.turn();
  must([d.peek(DRAG), d.peek(GHOST + 5)], [0, 0], 'from the column head: nothing');
  d.drop();
  must(d.asked(), false, 'nothing asked');
  d.paintOk('after');
};

runSections();
