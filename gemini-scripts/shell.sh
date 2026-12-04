mkdir -p gemini-scripts

cat > gemini-scripts/008-highlight-active-menu.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/App.tsx';
const source = readFileSync(path, 'utf8');

const pattern = /<nav className="activitybar" aria-label="メインナビゲーション">[\s\S]*?<\/nav>/g;
const matches = [...source.matchAll(pattern)];

if (matches.length !== 1) {
  throw new Error(
    `アクティビティバーが ${matches.length} 件あります。ファイルは変更していません。`,
  );
}

const replacement = `<nav className="activitybar" aria-label="メインナビゲーション">
          <button
            type="button"
            className={route !== '#/issues/new' ? 'activity-item is-active' : 'activity-item'}
            aria-current={route !== '#/issues/new' ? 'true' : undefined}
            title="課題一覧"
            aria-label="課題一覧"
            onClick={() => navigate('#/')}
          >
            <ListTodo size={23} />
          </button>
          <button
            type="button"
            className={route === '#/issues/new' ? 'activity-item is-active' : 'activity-item'}
            aria-current={route === '#/issues/new' ? 'true' : undefined}
            title="課題を作成"
            aria-label="課題を作成"
            onClick={() => navigate('#/issues/new')}
          >
            <Plus size={23} />
          </button>
        </nav>`;

const candidate = source.replace(pattern, () => replacement);
const parsed = ts.createSourceFile(
  path, candidate, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length > 0) {
  for (const diagnostic of parsed.parseDiagnostics) {
    const position = parsed.getLineAndCharacterOfPosition(diagnostic.start ?? 0);
    console.error(
      `${path}:${position.line + 1}:${position.character + 1} ` +
      ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'),
    );
  }
  throw new Error('構文エラーを検出したため、ファイルは変更していません。');
}

const cssPath = 'src/style.css';
let css = readFileSync(cssPath, 'utf8');
const start = '/* activity-menu:start */';
const end = '/* activity-menu:end */';

const block = `${start}
.activitybar {
  gap: 4px;
  padding-top: 8px;
}
.activitybar .activity-item {
  position: relative;
  display: flex;
  align-items: center;
  justify-content: center;
  width: 100%;
  height: 48px;
  flex-shrink: 0;
  padding: 0;
  border: 0;
  border-radius: 0;
  color: #929292;
  background: transparent;
  transition: color 120ms ease, background-color 120ms ease;
}
.activitybar .activity-item::before {
  content: "";
  position: absolute;
  top: 0;
  bottom: 0;
  left: 0;
  width: 3px;
  background: transparent;
}
.activitybar .activity-item:hover {
  color: #eeeeee;
  background: #3c3c3c;
}
.activitybar .activity-item.is-active {
  color: #ffffff;
  background: #244356;
}
.activitybar .activity-item.is-active::before {
  background: #38bdf8;
}
.activitybar .activity-item.is-active:hover {
  background: #2b5066;
}
.activitybar .activity-item:focus-visible {
  outline: 2px solid #7dd3fc;
  outline-offset: -3px;
}
${end}`;

const startIndex = css.indexOf(start);
const endIndex = css.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('アクティビティバー用 CSS の管理マーカーが不正です。');
}

if (startIndex === -1) {
  css = css.trimEnd() + '\n\n' + block + '\n';
} else {
  css = css.slice(0, startIndex) + block + css.slice(endIndex + end.length);
}

writeFileSync(path, candidate);
writeFileSync(cssPath, css);
console.log('アクティビティバーに選択中メニューの強調表示を追加しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m 'アクティビティバーの選択中メニューを強調表示'
SCRIPT

chmod +x gemini-scripts/008-highlight-active-menu.sh
zsh gemini-scripts/008-highlight-active-menu.sh