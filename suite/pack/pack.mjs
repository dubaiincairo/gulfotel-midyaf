// Packs the program's own script and style files once, while the image is built. Rails sends a ready <file>.br or <file>.gz by itself when it is
// there. Without this the web server packs the 17 MB main file again for every first visit, three times bigger (14 seconds, 27 December 2026).
//   node pack.mjs <folder with the files> <folder for the packed ones>
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { brotliCompressSync, constants as z, gzipSync } from 'node:zlib';
import path from 'node:path';

const [from, to] = process.argv.slice(2);
let files = 0, before = 0, after = 0;
for (const name of readdirSync(from, { recursive: true })) {
  if (!/\.(js|css|svg)$/.test(name)) continue;
  const data = readFileSync(path.join(from, name));
  if (data.length < 1024) continue;
  const br = brotliCompressSync(data, { params: { [z.BROTLI_PARAM_QUALITY]: 10, [z.BROTLI_PARAM_LGWIN]: 24, [z.BROTLI_PARAM_SIZE_HINT]: data.length } });
  mkdirSync(path.dirname(path.join(to, name)), { recursive: true });
  writeFileSync(path.join(to, name + '.br'), br);
  writeFileSync(path.join(to, name + '.gz'), gzipSync(data, { level: 9 }));
  files++; before += data.length; after += br.length;
}
if (!files) throw new Error('no files found in ' + from);
console.log(`${files} files, ${(before / 1e6).toFixed(1)} MB packed to ${(after / 1e6).toFixed(1)} MB`);
