mkdir -p gemini-scripts

cat > gemini-scripts/004-fix-empty-state-closing-tag.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/App.tsx';
const source = readFileSync(path, 'utf8');

const pattern = /(<button className="secondary" onClick=\{\(\) => navigate\('#\/'\)\}>一覧に戻る<\/button>\s*)<\/>(\}\s*<\/motion\.div>)/g;
const fixedPattern = /<button className="secondary" onClick=\{\(\) => navigate\('#\/'\)\}>一覧に戻る<\/button>\s*<\/div>\}\s*<\/motion\.div>/;

const matches = [...source.matchAll(pattern)];
let candidate = source;

if (matches.length === 1) {
  candidate = source.replace(pattern, '$1</div>$2');
} else if (matches.length === 0 && fixedPattern.test(source)) {
  console.log('対象箇所は修正済みです。構文を確認します。');
} else {
  throw new Error(
    `修正対象を一意に特定できませんでした（${matches.length} 件）。ファイルは変更していません。`,
  );
}

const parsed = ts.createSourceFile(
  path,
  candidate,
  ts.ScriptTarget.Latest,
  true,
  ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length > 0) {
  for (const diagnostic of parsed.parseDiagnostics) {
    const position = parsed.getLineAndCharacterOfPosition(diagnostic.start ?? 0);
    console.error(
      `${path}:${position.line + 1}:${position.character + 1} ` +
      ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'),
    );
  }
  throw new Error('構文エラーが残るため、ファイルは変更していません。');
}

if (candidate !== source) {
  writeFileSync(path, candidate);
  console.log('課題が見つからない場合の閉じタグを </div>} に修正しました。');
}
console.log('TypeScript の構文解析に成功しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '課題未検出画面のJSX閉じタグを修正'
SCRIPT

chmod +x gemini-scripts/004-fix-empty-state-closing-tag.sh
zsh gemini-scripts/004-fix-empty-state-closing-tag.sh