mkdir -p gemini-scripts

cat > gemini-scripts/023-fix-markdown-table-alignment.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

# 提示された入力に対して、Prettier の表整形結果を検証します。
node --input-type=module <<'NODE'
import assert from 'node:assert/strict';
import { format } from 'prettier/standalone';
import * as markdown from 'prettier/plugins/markdown';

const input = [
  'トップ画面と課題編集画面の基本的な操作を確認します。',
  '',
  '',
  '# sdflkgj',
  '## sdfg',
  '',
  '',
  '| no | name | value | ',
  '| --- | --- | --- | ',
  '| 1 | aaa | 111 | ',
  '',
].join('\n');

const formatted = await format(input, {
  parser: 'markdown',
  plugins: [markdown],
  proseWrap: 'preserve',
  embeddedLanguageFormatting: 'off',
  endOfLine: 'lf',
  tabWidth: 2,
  printWidth: 100,
});

const rows = formatted.split('\n').filter(line => line.startsWith('|'));
assert.equal(rows.length, 3, '表の3行を検出できません。');

const pipePositions = line =>
  [...line.matchAll(/\|/g)].map(match => match.index);

const expected = pipePositions(rows[0]);
for (const row of rows) {
  assert.deepEqual(
    pipePositions(row),
    expected,
    '整形後の表で区切り位置が揃っていません。',
  );
}

console.log('整形後のMarkdown:\n');
console.log(formatted);
console.log('表の区切り位置:', expected);
console.log('提示された表の整形テストに成功しました。');
NODE

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/MarkdownContentEditor.tsx';
let source = readFileSync(path, 'utf8');

const marker = '// markdown-table-alignment:v1';

if (!source.includes(marker)) {
  const anchor = "      wordWrap: 'on',";
  const count = source.split(anchor).length - 1;

  if (count !== 1) {
    throw new Error(
      `Monaco の折り返し設定が ${count} 件あります。ファイルは変更していません。`,
    );
  }

  source = source.replace(
    anchor,
    `      ${marker}
      fontFamily: 'Menlo, Monaco, "Courier New", monospace',
      fontLigatures: false,
      fontWeight: 'normal',
      letterSpacing: 0,
      wordWrap: 'off',`,
  );
}

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
  for (const diagnostic of parsed.parseDiagnostics) {
    console.error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
  }
  throw new Error('構文エラーを検出したため変更していません。');
}

writeFileSync(path, source);
console.log('Monaco に等幅フォントを指定し、折り返しを無効にしました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m 'Markdown表の整形を検証し等幅表示を明示'
SCRIPT

chmod +x gemini-scripts/023-fix-markdown-table-alignment.sh
zsh gemini-scripts/023-fix-markdown-table-alignment.sh