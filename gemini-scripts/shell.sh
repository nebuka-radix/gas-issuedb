mkdir -p gemini-scripts

cat > gemini-scripts/030-return-to-list-after-save.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/App.tsx';
const source = readFileSync(path, 'utf8');

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

const targets = [];
function visit(node) {
  if (ts.isFunctionDeclaration(node) && node.name?.text === 'save') {
    targets.push(node);
  }
  ts.forEachChild(node, visit);
}
visit(parsed);

if (targets.length !== 1) {
  throw new Error('保存処理を一意に特定できません。変更していません。');
}

const save = targets[0];
const start = save.getStart(parsed);
const body = source.slice(start, save.end);

const before = 'location.hash = `#/issues/${saved.id}`;';
const after = "location.hash = '#/';";

if (body.split(before).length - 1 !== 1) {
  throw new Error(
    '保存後の遷移処理が想定と異なります。適用済みか確認してください。変更していません。',
  );
}

const updated = body.replace(before, () => after);
const candidate =
  source.slice(0, start) + updated + source.slice(save.end);

const checked = ts.createSourceFile(
  path, candidate, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (checked.parseDiagnostics.length) {
  throw new Error('構文エラーを検出したため変更していません。');
}

writeFileSync(path, candidate);
console.log('保存成功後に課題リストへ戻るように変更しました。');
NODE

npm run typecheck
npm run build:mock
git diff --check

git add .
git commit -m '課題保存後にメイン画面へ戻るよう変更'
SCRIPT

zsh gemini-scripts/030-return-to-list-after-save.sh