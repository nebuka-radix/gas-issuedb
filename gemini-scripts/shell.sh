mkdir -p gemini-scripts

cat > gemini-scripts/018-lowercase-table-names.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'docs/database/scheme.md';
let source = readFileSync(path, 'utf8');

// 単独のテーブル名だけを変更します。
// SPREADSHEET_ISSUE_SHEET や ISSUE_HEADERS_ は変更しません。
for (const name of ['ISSUE', 'COMMENT', 'PERSON', 'ATTACHMENT']) {
  source = source.replace(
    new RegExp(`\\b${name}\\b`, 'g'),
    name.toLowerCase(),
  );
}

const rule = '- テーブル名・既定シート名は小文字の snake_case とする';
if (!source.includes(rule)) {
  const anchor = '- 1テーブル = 1シート';
  if (!source.includes(anchor)) {
    throw new Error('命名規則の挿入位置が見つかりません。変更していません。');
  }
  source = source.replace(anchor, `${anchor}\n${rule}`);
}

const tables = [...source.matchAll(
  /CREATE TABLE\s+"([^"]+)"/g,
)].map(match => match[1]);

const expected = ['issue', 'comment', 'person', 'attachment'];

if (
  tables.length !== expected.length ||
  expected.some(name => tables.filter(table => table === name).length !== 1)
) {
  throw new Error(
    `DDL のテーブル構成が想定と異なります: ${tables.join(', ')}。変更していません。`,
  );
}

const references = [...source.matchAll(
  /REFERENCES\s+"([^"]+)"/g,
)].map(match => match[1]);

for (const name of references) {
  if (!expected.includes(name)) {
    throw new Error(`想定外の参照先があります: ${name}。変更していません。`);
  }
}

writeFileSync(path, source);
console.log(`テーブル名を小文字に統一しました: ${expected.join(', ')}`);
NODE

git diff --check -- docs/database/scheme.md

git add .
git commit -m 'テーブル名と既定シート名を小文字に統一'
SCRIPT

chmod +x gemini-scripts/018-lowercase-table-names.sh
zsh gemini-scripts/018-lowercase-table-names.sh