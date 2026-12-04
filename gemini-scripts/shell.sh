mkdir -p gemini-scripts

cat > gemini-scripts/013-refine-pill-selection-style.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/PillToggle.tsx';
let source = readFileSync(path, 'utf8');

source = source.replace(
  /^import \{ Check \} from 'lucide-react';\r?\n/m,
  '',
);

const indicator = /[ \t]*<span className="pill-indicator" aria-hidden="true">\s*\{selected \? <Check size=\{12\} strokeWidth=\{3\} \/> : null\}\s*<\/span>\r?\n/g;
const matches = [...source.matchAll(indicator)];

if (matches.length === 1) {
  source = source.replace(indicator, '');
} else if (matches.length > 1 || source.includes('pill-indicator')) {
  throw new Error('チェックマークの削除対象を特定できません。変更を停止しました。');
}

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
  for (const diagnostic of parsed.parseDiagnostics) {
    console.error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
  }
  throw new Error('構文エラーを検出したため、ファイルは変更していません。');
}

const cssPath = 'src/style.css';
let css = readFileSync(cssPath, 'utf8');

if (!css.includes('/* colored-pill-toggles:v1 */')) {
  throw new Error('前回のピルトグル用 CSS がありません。012 の適用を確認してください。');
}

const start = '/* pill-selection-style:start */';
const end = '/* pill-selection-style:end */';

const block = `${start}
.pill-option {
  gap: 0;
  padding: 6px 13px;
  border-color: #45454b;
  background: #2b2b30;
  color: #a1a1aa;
  box-shadow: none;
  font-weight: 500;
}
.pill-option:hover:not(:disabled) {
  border-color: #64646e;
  background: #36363d;
  color: #dedee3;
}
.pill-option.is-selected {
  border-color: var(--pill-border);
  background: var(--pill-selected);
  color: var(--pill-text);
  box-shadow: inset 0 0 0 1px var(--pill-border);
  font-weight: 600;
}
.pill-option.is-selected:hover:not(:disabled) {
  border-color: var(--pill-border);
  background: var(--pill-selected);
  color: var(--pill-text);
}
${end}`;

const startIndex = css.indexOf(start);
const endIndex = css.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('ピル用 CSS の管理マーカーが不正です。');
}

css = startIndex === -1
  ? css.trimEnd() + '\n\n' + block + '\n'
  : css.slice(0, startIndex) + block + css.slice(endIndex + end.length);

// 使用しなくなったチェックマーク用スタイルを削除します。
css = css.replace(/\.pill-indicator\s*\{[^}]*\}\s*/g, '');

writeFileSync(path, source);
writeFileSync(cssPath, css);
console.log('非選択ピルをグレーに統一し、チェックマークを削除しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m 'ピルの選択色を限定しチェックマークを削除'
SCRIPT

chmod +x gemini-scripts/013-refine-pill-selection-style.sh
zsh gemini-scripts/013-refine-pill-selection-style.sh