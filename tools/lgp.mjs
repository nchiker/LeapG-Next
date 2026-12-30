// The icon block of a .LGP file (docs/LAUNCHER.md, "The file"): put in after the first 57 bytes, and bit 7 of the
// header's version byte set. Works for "LG" and "LX" images.
export const HEAD = 57, ICON_BYTES = 1152, BLOCK = 4 + 16 + ICON_BYTES;
export function withIcon(file, name, pixels) {
  if (pixels.length !== ICON_BYTES) throw new Error('an icon is ' + ICON_BYTES + ' bytes');
  if (!/^[\x20-\x7E]{1,15}$/.test(name)) throw new Error('a name is 1 to 15 plain letters: ' + name);
  const head = Buffer.alloc(HEAD);
  Buffer.from(file.subarray(0, HEAD)).copy(head);
  if (head[14] & 0x80) throw new Error('it has a block already');
  head[14] |= 0x80;
  const block = Buffer.alloc(BLOCK);
  block.write('IC', 0, 'latin1');
  block.writeUInt16LE(BLOCK, 2);
  block.write(name, 4, 'latin1');
  block.set(pixels, 20);
  return Buffer.concat([head, block, Buffer.from(file.subarray(HEAD))]);
}
