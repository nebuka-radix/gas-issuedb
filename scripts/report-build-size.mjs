import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { gzipSync } from 'node:zlib';
function files(dir) {
  return readdirSync(dir).flatMap(name => {
    const path = join(dir, name);
    return statSync(path).isDirectory() ? files(path) : [path];
  });
}
const html = readFileSync('dist/index.html');
console.log('[issuedb] ビルドサイズ', {
  htmlBytes: html.length,
  gzipReferenceBytes: gzipSync(html).length,
  note: 'gzip値は比較用です。GASの実転送量を保証しません。',
});
const extra = files('dist').filter(path => /\.(m?js|css)$/.test(path) && !/\/(Code|Config)\.js$/.test(path));
if (extra.length) throw new Error('単一HTMLに含まれないJS/CSSがあります: ' + extra.join(', '));
