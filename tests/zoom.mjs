// Windows that reach the last line, the zoom box and the double click on a title (API 11, docs/API11.md).
//   node tools/build-desk.mjs && node tests/zoom.mjs
import { boot, diskOf, assemble, ok, eq, sections, runSections } from './harness.mjs';

const STATIC = assemble('STATIC', 'tests/fixtures/static.asm');
const NEW = Uint8Array.from(STATIC); NEW[14] = 99;                  // a program for a newer kernel: refused, with a line
const FULL = { x: 0, y: 8, h: 184, w: 512 };

const start = (files = { A: STATIC }) => {
  const d = boot(diskOf(files));
  d.press(['x']); d.press(['x']);
  return d;
};
const front = (d) => d.geom(d.order()[0]);
const zoombox = (d) => { const r = front(d); return [r.x + r.w - 20, 2 * (r.y + 5)]; };
const title = (d) => { const r = front(d); return [r.x + 60, 2 * r.y + 4]; };
const later = (d) => { d.run(40); d.settle(); };

sections.box = () => {
  const d = start();
  d.load(['A']);
  const home = front(d);
  later(d); d.click(...zoombox(d));
  eq(front(d), FULL, 'the zoom box fills the area under the menu bar'); d.paintOk('zoomed');
  later(d); d.click(...zoombox(d));
  eq(front(d), home, 'and puts it back'); d.paintOk('put back');
  // let go outside: nothing
  later(d); d.warp(...zoombox(d)); d.buttonDown(); d.warp(200, 200); d.turn(); d.buttonUp();
  eq(front(d), home, 'let go outside the box: nothing'); d.paintOk('let go outside');
};

sections.double = () => {
  const d = start();
  d.load(['A']);
  const home = front(d);
  later(d); d.click(...title(d)); d.click(...title(d));
  eq(front(d), FULL, 'a double click on the title zooms'); d.paintOk('double click');
  later(d); d.click(...title(d)); d.click(...title(d));
  eq(front(d), home, 'and again puts it back'); d.paintOk('double click back');
  later(d); d.click(...title(d)); later(d); d.click(...title(d));
  eq(front(d), home, 'two slow clicks do nothing');
  later(d); d.click(...title(d)); const [x, y] = title(d); d.click(x + 40, y);
  eq(front(d), home, 'two clicks far apart do nothing');
};

sections.forget = () => {
  const d = start();
  d.load(['A']);
  later(d); d.click(...zoombox(d));
  d.press(['q'], 8);                                                // shorter by keys
  const small = front(d);
  ok(small.h < 184 && small.w === 512, 'resized after the zoom: ' + JSON.stringify(small));
  later(d); d.click(...zoombox(d));
  eq(front(d), FULL, 'the old place is forgotten: the box fills again');
  later(d); d.click(...zoombox(d));
  eq(front(d), small, 'and goes back to the size it had');
};

sections.reused = () => {
  const d = start({ A: STATIC, B: STATIC });
  d.load(['A']);
  later(d); d.click(...zoombox(d));
  d.press(['x']);
  d.load(['B']);
  const home = front(d);
  later(d); d.click(...zoombox(d));
  eq(front(d), FULL, "the next program in the window is not zoomed: the box fills");
  later(d); d.click(...zoombox(d));
  eq(front(d), home, 'and puts it back');
};

sections.edges = () => {
  const d = start();
  d.load(['A']);
  let r = front(d);
  d.drag(r.x + 60, 2 * r.y + 4, 511, 383);
  r = front(d);
  eq([r.x + r.w, r.y + r.h], [512, 192], 'dragged to the bottom right: the last pixel and line'); d.paintOk('bottom right corner');
  d.drag(r.x + r.w - 4, 2 * (r.y + r.h) - 4, 0, 0);
  r = front(d);
  d.drag(r.x + 60, 2 * r.y + 4, 0, 0);
  r = front(d);
  d.drag(r.x + r.w - 4, 2 * (r.y + r.h) - 4, 511, 383);
  eq(front(d), FULL, 'sized to the whole area by the grow box'); d.paintOk('whole area');
};

sections.message = () => {
  const d = start({ A: STATIC, NEW });
  d.load(['A']);
  later(d); d.click(...zoombox(d));
  const clean = d.picture();
  d.press(['1']);                                                   // (the built-in windows are shut: the list shows them)
  d.press(['3']); d.press(['j']); d.press(['\n']);
  ok(d.peek16(0xE716) !== 0, 'a line is up');
  d.paintOk('the line over the windows');
  d.press(['z']); eq(d.peek16(0xE716), 0, 'gone at the next key'); d.paintOk('the line gone');
};

sections.saved = () => {
  const disk = diskOf({ A: STATIC }), d = boot(disk);
  d.press(['x']); d.press(['x']);
  d.load(['A']);
  later(d); d.click(...zoombox(d));
  d.run(600); d.settle();
  const e = boot(disk, { seed: 2 });
  eq(front(e), FULL, 'a full screen window comes back after a restart'); e.paintOk('restored');
  const home = { x: 40, y: 40, h: 80, w: 200 };                      // its header's
  later(e); e.click(...zoombox(e)); eq(front(e), home, "no old place: the header's size"); e.paintOk('unzoomed');
  later(e); e.click(...zoombox(e)); eq(front(e), FULL, 'and fills again');
  later(e); e.click(...zoombox(e)); eq(front(e), home, 'and back');
};

// a program whose header asks for all of the area: the box still does something, both ways
sections.fullheader = () => {
  const big = Uint8Array.from(STATIC); big.set([0, 0, 8, 184, 0, 2], 15);
  const d = start({ A: big });
  d.load(['A']);
  eq(front(d), FULL, 'opens full');
  const small = { x: 32, y: 24, h: 144, w: 448 };
  for (let i = 0; i < 2; i++) {
    later(d); d.click(...zoombox(d));
    eq(front(d), small, 'the box makes it smaller'); d.paintOk('smaller');
    later(d); d.click(...zoombox(d));
    eq(front(d), FULL, 'and fills again'); d.paintOk('full again');
  }
};

runSections();
