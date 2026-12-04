#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/App.tsx';
const source = readFileSync(path, 'utf8');

function diagnostics(text) {
  return ts.createSourceFile(
    path,
    text,
    ts.ScriptTarget.Latest,
    true,
    ts.ScriptKind.TSX,
  ).parseDiagnostics;
}

function report(text, errors) {
  const file = ts.createSourceFile(
    path, text, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
  );
  for (const error of errors) {
    const position = file.getLineAndCharacterOfPosition(error.start ?? 0);
    console.error(
      `${path}:${position.line + 1}:${position.character + 1} ` +
      ts.flattenDiagnosticMessageText(error.messageText, '\n'),
    );
  }
}

const originalErrors = diagnostics(source);

if (originalErrors.length === 0) {
  console.log('JSX 構文エラーはありません。型チェックへ進みます。');
} else {
  const pattern = /^[ \t]*<\/>\}[ \t]*\r?\n(?=[ \t]*<\/motion\.div>)/gm;
  const matches = [...source.matchAll(pattern)];

  if (matches.length !== 1) {
    report(source, originalErrors);
    console.error('\n--- ファイル末尾の確認 ---');
    const lines = source.split(/\r?\n/);
    const start = Math.max(0, lines.length - 85);
    for (let i = start; i < lines.length; i++) {
      console.error(`${String(i + 1).padStart(4)}: ${lines[i]}`);
    }
    throw new Error(
      `修正対象が ${matches.length} 件のため停止しました。ファイルは変更していません。`,
    );
  }

  const candidate = source.replace(pattern, '');
  const candidateErrors = diagnostics(candidate);

  if (candidateErrors.length > 0) {
    report(candidate, candidateErrors);
    throw new Error(
      '修正候補にも構文エラーが残るため停止しました。ファイルは変更していません。',
    );
  }

  writeFileSync(path, candidate);
  console.log('余分な </>} の行を削除しました。構文解析は成功しました。');
}
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '課題画面末尾の余分なJSX閉じタグを削除'
