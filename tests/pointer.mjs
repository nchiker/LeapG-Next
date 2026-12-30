// The pointer: the 'To test' section of docs/POINTER.md, written from the contract.
//   node tools/build-desk.mjs && node tests/pointer.mjs
// Environment: ONLY=speed,mouse,busy,button,targets,limits,clicks,list,sprites,random; SEED (one seed of the random part; default 1-4);
// OPS (random strokes a seed, default 120). PLANT=1: a fault is put into what each section looks at; every section must fail.
// ALL=1 prints every failure. The pointer is put where a check wants it by writing its position; the arrows themselves are checked in 'speed'.
import { boot, diskOf, assemble, read, ok, eq, sections, runSections, rng, current, PLANT, ARROW, PX, PY, DRAG, MENU, MX0, THEME, PROGS } from './harness.mjs';

const STATIC = assemble('STATIC', 'tests/fixtures/static.asm');
const CLICKS = assemble('CLICKS', 'tests/fixtures/clicks.asm');
const BALLS = assemble('BALLS', 'tests/fixtures/balls.asm');
const COUNTER = read('build/lgp/COUNTER.LGP');
const OLD = Uint8Array.from(CLICKS); OLD[14] = 4;                     // a header from before clicks
const clamp = (v, lo, hi) => Math.max(lo, Math.min(v, hi));

// ---- the model of the contract: windows, front first, and what a stroke of the button does to them
function model(d) {
  const z = d.order(), win = {};
  for (const n of z) win[n] = d.geom(n);
  let drag = null;
  const M = {
    z, win, under: null, old: {},     // old: the place of a window the zoom box has filled the screen with
    down(px, line) {
      const c = line >> 1;
      drag = null;
      if (c < 8) return { at: 'bar' };
      const b = M.z.findIndex((n) => { const r = win[n]; return px >= r.x && px < r.x + r.w && c >= r.y && c < r.y + r.h; });
      if (b < 0) return { at: 'desk' };
      const n = M.z[b], r = win[n], a = c - r.y;
      if (b) { M.z.splice(b, 1); M.z.unshift(n); }
      if (a < 12) {
        if (!b && px >= r.x + 12 && px < r.x + 28 && a >= 3 && a < 9) { drag = { kind: 'close', n }; return { at: 'close', n, behind: false }; }
        if (!b && px >= r.x + r.w - 28 && px < r.x + r.w - 12 && a >= 3 && a < 9) { drag = { kind: 'zoom', n }; return { at: 'zoom', n, behind: false }; }
        drag = { kind: 'move', n, gx: px - r.x, gy: a };
        return { at: 'title', n, behind: b > 0 };
      }
      if (r.x + r.w - px <= 12 && r.y + r.h - c <= 6) { drag = { kind: 'size', n, gx: r.x + r.w - px, gy: r.y + r.h - c }; return { at: 'grow', n, behind: b > 0 }; }
      return { at: 'content', n, behind: b > 0, mx: px - r.x, my: a };
    },
    move(px, line) {
      if (!drag) return;
      const r = win[drag.n], c = line >> 1;
      if (drag.kind === 'move') { r.x = Math.min(Math.max(0, px - drag.gx) & ~1, 512 - r.w); r.y = clamp(c - drag.gy, 8, 192 - r.h); }
      // the pointer so far left that the width asked for is under nothing (the case a kernel fault can show in)
      if (drag.kind === 'size' && px + drag.gx - r.x < 0) M.under = drag.n;
      if (drag.kind === 'size') { r.w = Math.min(Math.max(96, px + drag.gx - r.x) & ~1, 512 - r.x); r.h = clamp(c + drag.gy - r.y, 24, 192 - r.y); delete M.old[drag.n]; }
    },
    up(px, line) {
      M.move(px, line);
      if (drag?.kind === 'close') {
        const r = win[drag.n], a = (line >> 1) - r.y;
        if (px >= r.x + 12 && px < r.x + 28 && a >= 3 && a < 9) M.z.shift();
      }
      if (drag?.kind === 'zoom') {
        const r = win[drag.n], a = (line >> 1) - r.y;
        if (px >= r.x + r.w - 28 && px < r.x + r.w - 12 && a >= 3 && a < 9) {
          if (M.old[drag.n]) { Object.assign(r, M.old[drag.n]); delete M.old[drag.n]; }
          else { M.old[drag.n] = { ...r }; Object.assign(r, { x: 0, y: 8, h: 184, w: 512 }); }
        }
      }
      drag = null;
    },
  };
  return M;
}
const seen = (d) => ({ z: d.order(), win: Object.fromEntries(d.order().map((n) => [n, d.geom(n)])) });
const wanted = (M) => ({ z: M.z, win: Object.fromEntries(M.z.map((n) => [n, M.win[n]])) });
// that case is printed once a section (and counted every time), so that other differences are still shown
const said = new Set();
const matches = (d, M, what) => {
  const got = JSON.stringify(seen(d)), want = JSON.stringify(wanted(M));
  const n = M.under;
  M.under = null;
  if (got === want || n === null || d.geom(n).w !== 512 - d.geom(n).x) return ok(got === want, `${what}: got ${got}, expected ${want}`);
  const first = !said.has(current());
  said.add(current());
  return ok(false, `${what}: sized to the left of the window, it took width ${d.geom(n).w} (the largest), not 96`, { quietly: !first });
};

const resync = (d, M) => { M.z.splice(0, M.z.length, ...d.order()); for (const n of M.z) Object.assign((M.win[n] ??= {}), d.geom(n)); };
// one stroke: down at the first point, through the others, up at the last; the machine and the model side by side
function stroke(d, M, points, what, { paint = false } = {}) {
  const [first, ...rest] = points;
  d.run(32); d.settle();                              // two strokes are never a double click (tests/zoom.mjs has those)
  d.warp(...first);
  const [x, y] = d.ptr();
  d.buttonDown();
  const hit = M.down(x, y);
  M.move(x, y);
  let fine = true;
  for (const p of rest) {
    d.warp(...p); d.turn(); d.settle();
    M.move(...d.ptr());
    fine = matches(d, M, what + ', held at ' + d.ptr()) && fine;
    resync(d, M);                                   // a difference is said once, not at every stroke after it
    if (paint) fine = d.paintOk(what + ', held') && fine;
  }
  const end = d.ptr();
  d.buttonUp();
  M.up(...end);
  fine = matches(d, M, what + ', let go') && fine;
  resync(d, M);
  return { hit, fine };
}

// ---- speed and edges ----------------------------------------------------------------------------------------------
sections.speed = () => {
  const d = boot();
  ok(d.m.keyboard.quiet === true, 'the new keys press no stock key ($24 = 1)');
  const steps = (bits, n) => {                                     // the change in position frame by frame
    const out = [];
    let last = d.ptr();
    d.nk[0] = bits;
    for (let i = 0; i < n; i++) { d.run(1); const p = d.ptr(); out.push([p[0] - last[0], p[1] - last[1]]); last = p; }
    d.nk[0] = 0; d.run(3);
    return out;
  };
  for (const [name, bits, sx, sy] of [['right', ARROW.right, 1, 0], ['left', ARROW.left, -1, 0], ['down', ARROW.down, 0, 1], ['up', ARROW.up, 0, -1],
    ['down and right', ARROW.down | ARROW.right, 1, 1], ['up and left', ARROW.up | ARROW.left, -1, -1]]) {
    d.warp(sx < 0 ? 500 : 4, sy < 0 ? 360 : 4); d.run(2);
    const s = steps(bits, 40);
    const speed = s.map(([x, y]) => Math.abs(sx ? x : y));
    if (PLANT && name === 'right') speed[5] = 4;
    const to4 = speed.indexOf(4), to8 = speed.indexOf(8);
    ok(to4 >= 9 && to4 <= 11 && to8 >= 23 && to8 <= 25 && speed.every((v, i) => v === (i < to4 ? 2 : i < to8 ? 4 : 8)), name + ': 2 a frame, 4 after 10, 8 after 24: ' + speed.join(''));
    ok(s.every(([x, y]) => x === sx * Math.abs(sx ? x : y) && y === sy * Math.abs(sx ? x : y)), name + ': in the right direction');
  }
  // released, it starts slowly again
  d.warp(100, 100); steps(ARROW.right, 30);
  eq(steps(ARROW.right, 3).map((s) => s[0]), [2, 2, 2], 'speed after letting go');
  // the edges: it stops there, at any speed and from an odd place
  for (const [bits, at, want] of [[ARROW.left, [3, 100], [0, 100]], [ARROW.right, [505, 100], [511, 100]], [ARROW.up, [100, 3], [100, 0]], [ARROW.down, [100, 377], [100, 383]]]) {
    d.warp(...at); steps(bits, 45);
    eq(d.ptr(), want, 'the edge ' + want);
    steps(bits, 3); eq(d.ptr(), want, 'stays at ' + want);
  }
  d.warp(20, 20); steps(ARROW.left | ARROW.up, 60); eq(d.ptr(), [0, 0], 'top left corner');
  d.warp(490, 350); steps(ARROW.right | ARROW.down, 60); eq(d.ptr(), [511, 383], 'bottom right corner');
  // the arrows move the pointer only; the stock keys still move the front window
  const before = d.wins(), keys = d.word(0, 0);
  steps(ARROW.left, 30); steps(ARROW.up, 30); d.settle();
  eq([d.wins(), d.word(0, 0)], [before, keys], 'arrows move no window and press no key');
  d.press(['^', '8'], 3);
  eq(d.geom(d.order()[0]).x, before[0].x + 12, 'CAPS SHIFT + 8 still moves the front window');
};

// ---- the mouse ----------------------------------------------------------------------------------------------------
sections.mouse = () => {
  const d = boot(), mouse = d.m.added.mouse;
  // one frame with a movement, and two more for the pointer to follow
  const move = (dx, dy) => { mouse.move(dx, dy); d.run(3); return d.ptr(); };
  d.warp(100, 100); d.run(2);
  eq(d.ptr(), [100, 100], 'no mouse: the pointer stays');
  mouse.plug(); d.run(3);
  eq(d.ptr(), [100, 100], 'a mouse plugged in: no jump');
  eq(move(1, 0), [PLANT ? 103 : 102, 100], 'right');
  eq(move(-3, 0), [96, 100], 'left');
  eq(move(0, 5), [96, 110], 'down');
  eq(move(0, -7), [96, 96], 'up');
  eq(move(99, -48), [294, 0], 'fast, and the top edge');
  eq(move(99, 0), [492, 0], 'the counter past 255');
  eq(move(99, 0), [511, 0], 'the right edge');
  eq(move(-1, 99), [509, 198], 'back from the edge at once');
  eq(move(0, 99), [509, 383], 'the bottom edge');
  for (let i = 0; i < 4; i++) move(-99, -99);
  eq(d.ptr(), [0, 0], 'the top left corner, the counters wrapping');
  // the left button drags the front window; the right one does nothing
  const n = d.order()[0], r = d.geom(n), at = [r.x + 60, 2 * r.y + 4];
  d.warp(...at); mouse.buttons(false, true); d.turn(); move(10, 10); mouse.buttons(false, false); d.turn(); d.settle();
  eq(d.geom(n), r, 'the right button is no button');
  d.warp(...at); mouse.buttons(true, false); d.turn(); d.turn(); move(10, 8); d.turn(); mouse.buttons(false, false); d.turn(); d.settle();
  eq([d.geom(n).x, d.geom(n).y], [r.x + 20, r.y + 8], 'dragged with the mouse');
  eq(d.peek(DRAG), 0, 'let go');
  d.paintOk('dragged with the mouse');
  // unplugged with the button down: it is let go; plugged in again elsewhere in its counting: no jump
  d.warp(d.geom(n).x + 60, 2 * d.geom(n).y + 4); mouse.buttons(true, false); d.turn();
  ok(d.peek(DRAG) !== 0, 'held before it is unplugged');
  mouse.unplug(); d.turn(); d.settle();
  eq(d.peek(DRAG), 0, 'unplugged: the button is let go');
  const was = d.ptr();
  mouse.plug(); d.run(3);
  eq(d.ptr(), was, 'plugged in again: no jump');
};

// ---- the button let go while the loop is busy: what counts is where it was let go ---------------------------------
sections.busy = () => {
  const d = boot(), mouse = d.m.added.mouse;
  mouse.plug(); d.run(3);
  const to = (x, line) => {                                        // by the mouse, so that the interrupt moves it
    for (let [px, py] = d.ptr(); px !== x || py !== line; [px, py] = d.ptr()) {
      mouse.move(clamp((x - px) / 2, -99, 99), clamp((line - py) / 2, -99, 99)); d.run(3);
    }
  };
  const hold = () => { mouse.buttons(true, false); d.run(2); }, letGo = () => { mouse.buttons(false, false); d.run(2); };
  const front = () => d.order()[0];
  const title = () => { const r = d.geom(front()); return [r.x + 60, 2 * r.y + 4]; };
  const place = (x, y) => [x + (PLANT ? 2 : 0), y];
  // a drag: moved on after letting go
  let r = d.geom(front()), at = title();
  d.warp(...at); d.run(2); hold(); d.turn();
  d.whileBusy(() => { to(at[0] + 20, at[1] + 16); letGo(); to(at[0] + 80, at[1] + 60); });
  eq([d.geom(front()).x, d.geom(front()).y], place(r.x + 20, r.y + 8), 'dragged to where it was let go');
  eq(d.peek(DRAG), 0, 'and let go');
  d.paintOk('dragged while busy');
  // pressed again before the loop looked
  r = d.geom(front()); at = title();
  d.warp(...at); d.run(2); hold(); d.turn();
  d.whileBusy(() => { to(at[0] + 20, at[1] + 16); letGo(); to(2, 366); hold(); });
  eq([d.geom(front()).x, d.geom(front()).y], place(r.x + 20, r.y + 8), 'pressed again meanwhile: the drag ends where it was let go');
  letGo(); d.settle();
  // a menu row, the button held from the title
  const row = () => [d.peek16(MX0) + 20, 28];
  let theme = d.peek(THEME);
  d.warp(170, 8); d.run(2); hold(); d.turn(); d.turn();
  eq(d.peek(MENU), 4, 'View open');
  let p = row(); p = [p[0] & ~1, p[1]];
  d.whileBusy(() => { to(...p); letGo(); to(2, 366); });
  eq([d.peek(MENU), d.peek(THEME)], [0, (theme + (PLANT ? 2 : 1)) % 4], 'the row it was let go over is chosen');
  // and a row clicked, press and release both unseen
  theme = d.peek(THEME);
  d.warp(170, 8); d.run(2); hold(); d.turn(); d.turn(); letGo(); d.turn(); d.turn();
  eq(d.peek(MENU), 4, 'View stays open');
  to(...p); d.turn(); d.turn();
  d.whileBusy(() => { hold(); letGo(); to(2, 366); });
  eq([d.peek(MENU), d.peek(THEME)], [0, (theme + 1) % 4], 'a row clicked while busy is chosen');
  // the close box: let go outside and moved in; let go inside and moved out
  const box = () => { const g = d.geom(front()); return [g.x + 20, 2 * (g.y + 5)]; };
  const n = d.order().length, who = front();
  at = box(); d.warp(...at); d.run(2); hold(); d.turn();
  d.whileBusy(() => { to(at[0] + 40, at[1]); letGo(); to(...at); });
  eq([d.order().length, front()], [n, who], 'let go outside the close box: not closed');
  d.warp(...at); d.run(2); hold(); d.turn();
  d.whileBusy(() => { letGo(); to(at[0] + 40, at[1] + 40); });
  ok(!d.order().includes(who), 'let go inside the close box: closed');
  d.paintOk('closed while busy');
};

// ---- the button: Alt, either side, or F1 --------------------------------------------------------------------------
sections.button = () => {
  const d = boot();
  for (const which of ['alt', 'ralt', 'f1']) {
    const back = d.order()[1], r = d.geom(back), front = d.geom(d.order()[0]);
    // a point of the back window that the front one does not cover
    let at = null;
    for (let c = r.y + 14; c < r.y + r.h - 10 && !at; c++) for (let x = r.x + 4; x < r.x + r.w - 20; x += 4) if (!(x >= front.x && x < front.x + front.w && c >= front.y && c < front.y + front.h)) { at = [x, 2 * c]; break; }
    d.click(...at, which);
    eq(d.order()[0], PLANT && which === 'alt' ? 9 : back, which + ' is the button');
    d.paintOk('click with ' + which);
  }
  // held, it is one press: the pointer moved onto another window with it down raises nothing
  const o = d.order();
  d.warp(2, 366); d.buttonDown(); const r = d.geom(o[1]); d.warp(r.x + r.w - 40, 2 * (r.y + r.h - 12)); d.turn(); d.turn(); d.buttonUp();
  eq(d.order(), o, 'a button held from the desk raises nothing');
};

// ---- every click target, front and behind -------------------------------------------------------------------------
sections.targets = () => {
  const disk = diskOf({ A: STATIC, B: STATIC });
  const d = boot(disk);
  d.press(['x']); d.press(['x']);
  const at = d.load(['A', 'B']);
  disk.erase('A.LGP'); disk.erase('B.LGP');
  // lay out: B (front) on the right, A (behind, after the raise below) on the left, not overlapping
  const M = model(d);
  const place = (n, x, y) => { const r = d.geom(n); stroke(d, M, [[r.x + 40, 2 * r.y + 2], [x + 40, 2 * y + 2]], 'lay out ' + n); };
  place(at.B, 260, 20);
  place(at.A, 20, 60);
  const a = () => d.geom(at.A), b = () => d.geom(at.B);
  stroke(d, M, [[b().x + 40, 2 * b().y + 30]], 'start: B in front');
  // the front window's title bar, close box, grow box: their edges
  const f = () => d.geom(M.z[0]);
  const reset = () => { const n = M.z[0]; const r = d.geom(n); stroke(d, M, [[r.x + 40, 2 * r.y], [260 + 40, 40]], 'put back'); };
  const points = [
    ['title, top left', () => [f().x, 2 * f().y], 'title'], ['title, last line', () => [f().x + 50, 2 * (f().y + 11) + 1], 'title'],
    ['title, last pixel', () => [f().x + f().w - 1, 2 * f().y + 10], 'title'], ['first line of the contents', () => [f().x + 50, 2 * (f().y + 12)], 'content'],
    ['left of the close box', () => [f().x + 11, 2 * (f().y + 5)], 'title'], ['right of the close box', () => [f().x + 28, 2 * (f().y + 5)], 'title'],
    ['above the close box', () => [f().x + 20, 2 * (f().y + 2) + 1], 'title'], ['below the close box', () => [f().x + 20, 2 * (f().y + 9)], 'title'],
    ['grow box, top left', () => [f().x + f().w - 12, 2 * (f().y + f().h - 6)], 'grow'], ['grow box, bottom right', () => [f().x + f().w - 1, 2 * (f().y + f().h) - 1], 'grow'],
    ['left of the grow box', () => [f().x + f().w - 13, 2 * (f().y + f().h - 4)], 'content'], ['above the grow box', () => [f().x + f().w - 8, 2 * (f().y + f().h - 7) + 1], 'content'],
    ['right of the window', () => [f().x + f().w, 2 * (f().y + 20)], 'desk'], ['below the window', () => [f().x + 40, 2 * (f().y + f().h)], 'desk'],
    ['left of the window', () => [f().x - 1, 2 * (f().y + 20)], 'desk'], ['above the window', () => [f().x + 40, 2 * f().y - 1], 'desk'],
  ];
  for (const [what, p, want] of points) {
    const from = p();
    const { hit } = stroke(d, M, [from, [from[0] - 20, from[1] + 12]], what);
    eq(hit.at, want, what + ' (the model)');
    d.paintOk(what);
    if (want === 'title') reset();
    if (want === 'grow') { const r = f(); stroke(d, M, [[r.x + r.w - 4, 2 * (r.y + r.h - 2)], [r.x + 200 - 4, 2 * (r.y + 80 - 2)]], 'size back'); }
  }
  // the close box: pressed and let go outside; pressed elsewhere and let go inside; its four corners close
  const cb = (dx, dy, l = 0) => [f().x + dx, 2 * (f().y + dy) + l];
  stroke(d, M, [cb(20, 5), [300, 300]], 'close box, let go outside'); d.paintOk('close box, let go outside');
  stroke(d, M, [cb(20, 5), cb(60, 5), cb(20, 5)], 'close box, out and back', { paint: false });
  let n = 0;
  for (const [dx, dy, l, what] of [[12, 3, 0, 'top left'], [27, 3, 0, 'top right'], [12, 8, 1, 'bottom left'], [27, 8, 1, 'bottom right']]) {
    while (d.order().length < 2) { const id = 'C' + n++; disk.put(id + '.LGP', STATIC); d.load([id]); disk.erase(id + '.LGP'); M.win = M.win; resync(d, M); }
    const who = M.z[0];
    stroke(d, M, [cb(dx, dy, l)], 'close box, ' + what);
    ok(!d.order().includes(who), 'close box, ' + what + ': closed');
    d.paintOk('closed by the close box, ' + what);
  }
  // behind windows
  disk.put('A.LGP', STATIC); disk.put('B.LGP', STATIC);
  const e = boot(disk, { seed: 3 });
  e.press(['x']); e.press(['x']);
  const w = e.load(['A', 'B']);
  disk.erase('A.LGP'); disk.erase('B.LGP');
  const N = model(e);
  const move = (id, x, y) => { const r = e.geom(w[id]); stroke(e, N, [[r.x + 40, 2 * r.y + 2], [x + 40, 2 * y + 2]], 'lay out ' + id); };
  move('B', 260, 20); move('A', 20, 60);
  const g = (id) => e.geom(w[id]), front = (id) => stroke(e, N, [[g(id).x + 50, 2 * (g(id).y + 30)]], 'raise ' + id);
  for (const [what, p, to, want] of [
    ['contents of a window behind', (r) => [r.x + 50, 2 * (r.y + 30)], [30, 10], 'content'],
    ['title bar behind: raised and dragged in one stroke', (r) => [r.x + 60, 2 * r.y + 4], [-30, 20], 'title'],
    ['close box behind: not closed', (r) => [r.x + 20, 2 * (r.y + 5)], [0, 0], 'title'],
    ['grow box behind: raised and sized in one stroke', (r) => [r.x + r.w - 5, 2 * (r.y + r.h - 3)], [24, 10], 'grow'],
  ]) {
    front('B');
    const from = p(g('A'));
    const { hit } = stroke(e, N, to[0] || to[1] ? [from, [from[0] + to[0], from[1] + to[1]]] : [from], what, { paint: true });
    eq([hit.at, hit.behind], [want, true], what + ' (the model)');
    eq([e.order()[0], e.order().length], [w.A, 2], what + ': raised');
    e.paintOk(what);
  }
  // nothing there: the desk and the shadow
  const o = e.wins(), r = g('A');
  for (const p of [[2, 366], [r.x + r.w + 3, 2 * (r.y + 20)], [r.x + 40, 2 * (r.y + r.h + 1)]]) { stroke(e, N, [p, [p[0] + 30, p[1] - 20]], 'desk or shadow ' + p); }
  eq(e.wins(), o, 'the desk and a shadow take no click');
};

// ---- drag and resize to every limit, both at once, against K_PAINTALL ---------------------------------------------
sections.limits = () => {
  // the shortest form of the fault found: size the front window with the pointer to the left of it
  const s = boot();
  const w0 = s.geom(s.order()[0]);                                  // Counter, at 48,24, 288 wide
  s.drag(w0.x + w0.w - 4, 2 * (w0.y + w0.h) - 4, 20, 2 * (w0.y + w0.h) - 4);
  eq(s.geom(s.order()[0]).w, 96, 'sized to the left of its own left edge: the smallest width');
  const d = boot();
  const M = model(d);
  const f = () => d.geom(M.z[0]);
  const title = () => [f().x + 50, 2 * f().y + 4], grow = () => [f().x + f().w - 6, 2 * (f().y + f().h - 3)];
  const go = (from, to, what) => { const r = stroke(d, M, [from, to], what); d.paintOk(what); return r; };
  const corners = [[0, 0], [511, 0], [0, 383], [511, 383], [255, 0], [255, 383], [0, 180], [511, 180]];
  for (const size of ['normal', 'smallest', 'largest']) {
    if (size === 'smallest') go(grow(), [0, 0], 'to the smallest size');
    if (size === 'largest') { go(title(), [0, 0], 'to the top left'); go(grow(), [511, 383], 'to the largest size'); }
    if (size === 'smallest') eq([f().w, f().h], [96, 24], 'the smallest size');
    if (size === 'largest') eq([f().w, f().h], [512, 184], 'the largest size');
    for (const c of corners) go(title(), c, `${size} window dragged to ${c}`);
  }
  // resize with the window in several places: both dimensions at once, every direction, to each limit
  go(grow(), [300, 200], 'back to a middle size');
  for (const at of [[60, 30], [400, 250], [4, 300], [508, 20]]) {
    go(title(), at, 'moved to ' + at);
    for (const to of [[511, 383], [0, 0], [511, 0], [0, 383]]) go(grow(), to, `sized towards ${to} at ${f().x},${f().y}`);
    go(grow(), [f().x + 200, 2 * (f().y + 70)], 'middle size again');
    for (const [dx, dy] of [[2, 2], [-2, -2], [16, -8], [-16, 8], [9, 1], [1, 9]]) { const g = grow(); go(g, [g[0] + dx, g[1] + dy], `sized by ${dx},${dy}`); }
  }
  // live: the picture while the button is still down
  const r = stroke(d, M, [title(), [100, 100], [301, 41], [3, 355], [480, 16]], 'live drag', { paint: true });
  stroke(d, M, [grow(), [200, 300], [500, 60], [20, 20], [320, 240], [330, 200], [300, 260]], 'live size', { paint: true });
  // with the arrows themselves
  d.warp(...title()); const [x0] = d.ptr(); const before = f();
  d.buttonDown(); M.down(...d.ptr());
  d.nk[0] = ARROW.right | ARROW.down; for (let i = 0; i < 20; i++) { d.turn(); } d.nk[0] = 0; d.turn(); d.settle();
  M.move(...d.ptr()); ok(d.ptr()[0] > x0, 'the arrows move the pointer with the button held');
  matches(d, M, 'dragged with the arrows'); d.paintOk('dragged with the arrows');
  const end = d.ptr(); d.buttonUp(); M.up(...end);
  eq(d.peek(DRAG), 0, 'nothing held after the button is let go');
};

// ---- clicks delivered to the program only as stated ----------------------------------------------------------------
sections.clicks = () => {
  const disk = diskOf({ CLICKS, OLD });
  const d = boot(disk);
  d.press(['x']); d.press(['x']);
  const at = d.load(['OLD', 'CLICKS']);
  disk.erase('CLICKS.LGP'); disk.erase('OLD.LGP');
  const c = at.CLICKS, o = at.OLD;
  const got = (n) => ({ clicks: d.word(n, 0), x: d.word(n, 2), y: d.data(n, 8)[4], keys: d.word(n, 6) });
  const M = model(d);
  const g = () => d.geom(c);
  let n = 0;
  for (const [dx, dy, l] of [[1, 12, 0], [50, 30, 1], [g().w - 1, 40, 0], [0, 50, 0], [g().w - 17, g().h - 1, 1], [g().w - 1, g().h - 9, 1], [77, 13, 0]]) {
    stroke(d, M, [[g().x + dx, 2 * (g().y + dy) + l]], 'click in the contents');
    n++;
    eq(got(c), { clicks: n + (PLANT && n === 2 ? 1 : 0), x: dx, y: dy, keys: 0 }, `click at ${dx},${dy} of the window`);
  }
  // one press is one click, however long it is held and wherever the pointer goes
  d.warp(g().x + 30, 2 * (g().y + 20)); d.buttonDown(); for (let i = 0; i < 30; i++) d.turn(); d.warp(g().x + 90, 2 * (g().y + 40)); d.turn(); d.buttonUp(); n++;
  eq(got(c), { clicks: n, x: 30, y: 20, keys: 0 }, 'held');
  // none for the title bar, close box let go outside, grow box, desk, menu bar
  const same = got(c);
  stroke(d, M, [[g().x + 60, 2 * g().y + 4]], 'title');
  stroke(d, M, [[g().x + 20, 2 * (g().y + 5)], [500, 366]], 'close box, let go outside');
  stroke(d, M, [[g().x + g().w - 4, 2 * (g().y + g().h - 2)]], 'grow box');
  stroke(d, M, [[2, 366]], 'desk');
  d.click(300, 6);
  eq(got(c), same, 'no click delivered for the title, close box, grow box, desk or bar');
  // a window behind is only raised: put OLD beside, then click back
  stroke(d, M, [[g().x + 60, 2 * g().y + 4], [60, 2 * 100]], 'CLICKS away to the left');
  const r = () => d.geom(o);
  stroke(d, M, [[r().x + r().w - 40, 2 * (r().y + 20)]], 'raise OLD');
  eq(d.order()[0], o, 'OLD raised');
  stroke(d, M, [[r().x + r().w - 40, 2 * (r().y + 24)]], 'click in OLD');
  eq(got(o), { clicks: 0, x: got(o).x, y: got(o).y, keys: 0 }, 'a program from before API 5 gets no click');
  d.press(['b']); eq(got(o).keys, 1, 'it still gets keys');
  const k = got(c);
  stroke(d, M, [[g().x + 20, 2 * (g().y + 20)]], 'click CLICKS while it is behind');
  eq([d.order()[0], got(c)], [c, k], 'raised by that click, which it does not get');
  stroke(d, M, [[g().x + 20, 2 * (g().y + 20)]], 'the next click');
  eq(got(c).clicks, k.clicks + 1, 'the next one it gets');
};

// ---- "Open a program": click a row to choose it, click it again to open it -----------------------------------------
sections.list = () => {
  const files = {};
  for (let i = 0; i < 14; i++) files['P' + String(i).padStart(2, '0')] = STATIC;
  const d = boot(diskOf(files));
  d.press(['x']); d.press(['x']);
  d.press(['3']);
  const front = () => (d.order()[0] === 2 ? 'list' : String.fromCharCode(...d.bytes(PROGS + 16 * d.order()[0] + 3, 8).filter(Boolean)));
  const g = d.geom(2), rows = (g.h - 24) >> 3;
  const row = (r, l = 0, x = 40) => [g.x + x, 2 * (g.y + 14 + 8 * r) + l];
  d.click(...row(3));
  eq(front(), 'list', 'the first click only chooses'); d.paintOk('row chosen');
  d.click(...row(5));
  eq(front(), 'list', 'a click on another row only chooses');
  d.click(...row(5, 15, g.w - 30));
  eq(front(), PLANT ? 'P09' : 'P05', 'the second click on a row opens it');
  d.press(['3']); d.click(...row(0)); d.press(['\n']); eq(front(), 'P00', 'the chosen row is the one ENTER opens');
  // under the last row and the help line: nothing
  d.press(['3']); d.click(...row(2));
  for (const c of [g.y + 14 + 8 * rows, g.y + g.h - 9, g.y + 12, g.y + 13]) { d.click(g.x + 40, 2 * c); d.click(g.x + 40, 2 * c); }
  eq(front(), 'list', 'clicks outside the rows open nothing');
  d.press(['\n']); eq(front(), 'P02', 'and change no choice');
  // scrolled: the rows are the ones on show
  d.press(['3']);
  for (let i = 0; i < 20; i++) d.press(['j'], 1);
  d.paintOk('scrolled list');
  const top = 14 - rows;
  d.click(...row(1)); d.paintOk('row chosen in a scrolled list'); d.click(...row(1));
  eq(front(), 'P' + String(top + 1).padStart(2, '0'), 'scrolled list: the second row on show');
};

// ---- sprites: the pointer on top, programs' shifted by two ---------------------------------------------------------
sections.sprites = () => {
  const disk = diskOf({ BALLS, A: STATIC });
  const d = boot(disk);
  const video = d.video;
  const rec = (n) => { const s = video.sprite(n, true); return { x: s[0] | (s[1] << 8), line: s[2] | (s[3] << 8), shape: s[4], shown: s[5] & 1 }; };
  const shownFrom = (a, b) => Array.from({ length: b - a }, (_, i) => a + i).filter((n) => rec(n).shown);
  const pointer = (what) => {
    const [x, line] = d.ptr();
    eq([rec(0), rec(1)], [{ x, line, shape: 32, shown: 1 }, { x, line: line + 16, shape: 33, shown: 1 }], what + ': the pointer is sprites 0 and 1');
  };
  d.run(3); pointer('at the start');
  const arrow = read('build/pointer.bin');
  ok(arrow.every((v, i) => video.ram[49 * 8192 + i] === v), 'the pointer\'s shapes are in video bank 49 (shapes 32, 33)');
  d.nk[0] = ARROW.left | ARROW.up; d.run(15); d.nk[0] = 0; d.run(3); pointer('after moving');
  d.press(['x']); d.press(['x']);
  const at = d.load(['A', 'BALLS']);
  d.run(5); d.settle();
  const g = d.geom(at.BALLS);
  eq(rec(2), { x: g.x + 10, line: 2 * (g.y + 20) + (PLANT ? 1 : 0), shape: 3, shown: 1 }, 'the program\'s sprite 0 is hardware sprite 2');
  eq(rec(17), { x: g.x + 40, line: 2 * (g.y + 30), shape: 4, shown: 1 }, 'the program\'s sprite 15 is hardware sprite 17');
  eq(shownFrom(2, 64), [2, 17], 'nothing else shown');
  pointer('with a program\'s sprites');
  // the pointer over a program's sprite: it keeps the lower numbers, which are on top
  d.warp(g.x + 10, 2 * (g.y + 20)); d.nk[0] = ARROW.right; d.run(1); d.nk[0] = 0; d.run(3); pointer('over a sprite');
  // dragged: the sprites follow; behind or closed: gone, the pointer stays
  const tap = () => { d.nk[0] = ARROW.left; d.run(1); d.nk[0] = 0; d.run(3); };
  const M = model(d);
  stroke(d, M, [[g.x + 60, 2 * g.y + 4], [g.x + 110, 2 * g.y + 24]], 'drag the sprite window');
  d.run(5); d.settle();
  const h = d.geom(at.BALLS);
  eq([rec(2).x, rec(2).line, rec(2).shown], [h.x + 10, 2 * (h.y + 20), 1], 'the sprites follow a drag');
  d.press(['3']); d.run(5); d.settle();
  eq(shownFrom(2, 64), [], 'behind: the program\'s sprites are hidden'); tap(); pointer('window behind');
  for (let i = 0; i < 4; i++) d.press(['x']);
  d.run(5); eq(shownFrom(2, 64), [], 'closed: hidden'); tap(); pointer('nothing open');
};

// ---- random strokes over several windows ---------------------------------------------------------------------------
const show = (s) => s.map((p) => p.join(',')).join(' > ');
function randomRun(seed, ops) {
  const { rnd, pick } = rng(seed);
  const disk = diskOf({ A: STATIC, B: COUNTER, C: CLICKS, D: STATIC });
  const d = boot(disk, { seed });
  d.load(['A', 'B', 'C', 'D']);
  for (const n of ['A', 'B', 'C', 'D']) disk.erase(n + '.LGP');
  d.press(['3']);                                                   // the list, now empty: clicks in it do nothing
  const M = model(d);
  const somewhere = () => (rnd(0, 3) ? [rnd(0, 511), rnd(16, 383)] : [pick([0, 1, 2, 95, 96, 255, 484, 503, 504, 511]), pick([16, 17, 40, 300, 358, 359, 367, 368, 382, 383])]);
  const count = {};
  for (let i = 0; i < ops; i++) {
    if (M.z.length < 3 && !rnd(0, 2)) {                                // bring windows back by key
      const k = pick(['1', '2', '3']), n = Number(k) - 1;
      d.press([k]); if (!M.z.includes(n)) M.win[n] = d.geom(n); M.z = M.z.filter((v) => v !== n); M.z.unshift(n);
      continue;
    }
    const n = pick(M.z), r = M.win[n];
    const where = rnd(0, 9);
    const from = !r || where > 8 ? somewhere() : where < 4 ? [r.x + rnd(0, r.w - 1), 2 * r.y + rnd(0, 23)]
      : where < 8 ? [r.x + r.w - rnd(1, 16), 2 * (r.y + r.h) - rnd(1, 16)] : [r.x + rnd(0, r.w - 1), 2 * r.y + rnd(0, 2 * r.h - 1)];
    const path = [from, ...Array.from({ length: rnd(0, 2) }, somewhere), somewhere()];
    if (from[1] < 16) continue;                                     // the menu bar is tests/menus.mjs's
    const closing = M.z.length;
    const { hit } = stroke(d, M, path, `seed ${seed}, stroke ${i} (${show(path)})`);
    count[hit.at] = (count[hit.at] ?? 0) + 1;
    if (M.z.length < closing) count.closed = (count.closed ?? 0) + 1;
    if (!d.paintOk(`seed ${seed}, stroke ${i} (${show(path)})`) || d.peek(MENU)) break;
  }
  return count;
}
sections.random = () => {
  for (const seed of process.env.SEED ? [Number(process.env.SEED)] : [1, 2, 3, 4]) {
    const c = randomRun(seed, Number(process.env.OPS ?? 120));
    console.log(`     random seed ${seed}: ${Object.entries(c).map(([k, v]) => k + ' ' + v).join(', ')}`);
  }
};

runSections();
