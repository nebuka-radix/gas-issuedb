mkdir -p gemini-scripts

cat > gemini-scripts/027-remove-issue-list-heading.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/App.tsx';
const source = readFileSync(path, 'utf8');

const pattern = /^[ \t]*<div className="page-heading">\s*<div><p className="eyebrow">ISSUE TRACKER<\/p>\s*<h1>課題リスト<\/h1>\s*<p className="text-sm text-zinc-500">チームの課題と進捗をひとつの場所に。<\/p>\s*<\/div>\s*<\/div>[ \t]*\r?\n/gm;

const matches = [...source.matchAll(pattern)];
if (matches.length !== 1) {
  throw new Error(
    `見出しブロックが ${matches.length} 件あります。想定と異なるため変更していません。`,
  );
}

const candidate = source.replace(pattern, '');

const parsed = ts.createSourceFile(
  path,
  candidate,
  ts.ScriptTarget.Latest,
  true,
  ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
  for (const diagnostic of parsed.parseDiagnostics) {
    console.error(
      ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'),
    );
  }
  throw new Error('構文エラーを検出したため変更していません。');
}

writeFileSync(path, candidate);
console.log('課題リスト上部の見出しブロックを削除しました。');
NODE

npm run typecheck
npm run build:mock
git diff --check

git add .
git commit -m '課題リスト上部の見出しを削除'
SCRIPT

zsh gemini-scripts/027-remove-issue-list-heading.sh