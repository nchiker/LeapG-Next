// A sample document for Write: build/lgp/WELCOME.WRI (WRI2, docs/API7.md), to send to the card with the programs.
import { writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const B = 4, U = 8, I = 16;
const styles = Array.from({ length: 32 }, (_, i) => i);      // style n is font byte n
const rulers = [];                                             // [mark, align, spacing, left, right, indent, tabs]
const ruler = (mark, { align = 0, spacing = 0, left = 0, right = 0, indent = 0, tabs = [] } = {}) => {
  const r = Buffer.alloc(32);
  r[0] = mark; r[1] = align; r[2] = spacing; r[3] = tabs.length;
  r.writeUInt16LE(left, 4); r.writeUInt16LE(right, 6); r.writeInt16LE(indent, 8);
  tabs.forEach((t, i) => r.writeUInt16LE(t, 12 + 2 * i));
  const at = rulers.findIndex((x) => x.equals(r));
  if (at >= 0) return at;
  rulers.push(r);
  return rulers.length - 1;
};
let text = '';
const attrs = [];
// a paragraph: runs of [text, style], then its ruler's settings
const para = (runs, props = {}) => {
  for (const [t, sty] of runs) { text += t; for (let i = 0; i < t.length; i++) attrs.push(sty); }
  text += '\r'; attrs.push(ruler(runs[runs.length - 1][1], props));
};

para([['Welcome to Write', 3 | B]], { align: 1 });
para([['a word processor for LeapNext', 1 | I]], { align: 1 });
para([['', 1]]);
para([['Write has four sizes, ', 1], ['bold', 1 | B], [', ', 1], ['italic', 1 | I], [' and ', 1], ['underline', 1 | U], ['. This paragraph is justified and its first line is indented: drag the little markers on the ruler to change where its lines start and end.', 1]], { align: 3, indent: 24 });
para([['', 1]]);
para([['Tabs line things up:', 1 | B]]);
for (const [a, b, c] of [['Key', 'Does', 'Menu'], ['Ctrl T', 'a tab', 'Edit'], ['Ctrl J', 'justify', 'Style'], ['Ctrl M', 'show marks', 'Style'], ['Ctrl Y', 'ruler keys', 'Edit']]) para([[`${a}\t${b}\t${c}`, 1]], { left: 24, tabs: [128, 272] });
para([['', 1]]);
para([['This one is set in from both sides and spaced a line and a half. Select a few words and drag them somewhere else; click three times to take a whole paragraph.', 1]], { left: 40, right: 40, spacing: 1, align: 3 });
para([['', 1]]);
para([['Save keeps your work on the card, and while you are not typing Write keeps a spare copy of a changed text as NAME.ASV.', 0]], { align: 2 });
text = text.slice(0, -1);                                      // the last paragraph ends with the text
const end = attrs.pop();
attrs.push(end);

const n = text.length;
const head = Buffer.alloc(12);
head.write('WRI2'); head[4] = 0; head[5] = 1; head.writeUInt16LE(n, 6); head[8] = styles.length; head[9] = rulers.length;
const out = Buffer.concat([head, ...styles.map((f) => Buffer.from([f, 0, 0, 0])), ...rulers, Buffer.from(text, 'latin1'), Buffer.from(attrs)]);
const dir = fileURLToPath(new URL('../build/lgp/', import.meta.url));
mkdirSync(dir, { recursive: true });
writeFileSync(dir + 'WELCOME.WRI', out);
console.log('sample document', n, 'characters,', rulers.length, 'rulers');
