#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'src/App.tsx';
const source = readFileSync(path, 'utf8');

const pattern = /(<button className="secondary" onClick=\{\(\) => navigate\('#\/'\)\}>一覧に戻る<\/button>\s*<\/div>\s*)<\/>(\}\s*<\/motion\.div>)/g;
const matches = [...source.matchAll(pattern)];

if (matches.length === 1) {
  writeFileSync(path, source.replace(pattern, '$1$2'));
  console.log('src/App.tsx: 余分な Fragment 閉じタグを削除しました。');
} else {
  const fixed = /<button className="secondary" onClick=\{\(\) => navigate\('#\/'\)\}>一覧に戻る<\/button>\s*<\/div>\s*\}\s*<\/motion\.div>/;

  if (matches.length === 0 && fixed.test(source)) {
    console.log('src/App.tsx: 修正済みです。型チェックへ進みます。');
  } else {
    throw new Error(
      `想定した修正箇所を一意に特定できませんでした（${matches.length} 件）。ファイルは変更していません。`
    );
  }
}
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '課題編集画面のJSX構文エラーを修正'
