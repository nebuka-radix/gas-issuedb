mkdir -p gemini-scripts

cat > gemini-scripts/009-switch-sidebar-content.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/App.tsx';
let source = readFileSync(path, 'utf8');
const marker = '/* dynamic-sidebar:v1 */';

function replaceOne(pattern, replacement, label) {
  const matches = [...source.matchAll(pattern)];
  if (matches.length !== 1) {
    throw new Error(
      `${label}: 対象が ${matches.length} 件のため停止しました。ファイルは変更していません。`,
    );
  }
  source = source.replace(pattern, () => replacement);
}

if (!source.includes(marker)) {
  replaceOne(
    /const \[status, setStatus\] = useState\(''\);/g,
    `const [selectedStatuses, setSelectedStatuses] = useState<string[]>(() => [...statuses]);`,
    'ステータス選択の state',
  );

  replaceOne(
    /\(!status \|\| issue\.status === status\)/g,
    'selectedStatuses.includes(issue.status)',
    'ステータスの絞り込み',
  );

  replaceOne(
    /<aside className="sidebar">[\s\S]*?<\/aside>/g,
    `<aside className="sidebar">
          {/* dynamic-sidebar:v1 */}
          {route === '#/issues/new' ? (
            <>
              <div className="sidebar-heading">NEW ISSUE</div>
              <div className="sidebar-section">
                <h2 className="sidebar-section-title">新しい課題</h2>
                <p className="sidebar-description">
                  タイトルや説明、担当者などを入力し、画面右上の保存ボタンで登録します。
                </p>
                <button
                  type="button"
                  className="secondary sidebar-action"
                  disabled={busy}
                  onClick={() => navigate('#/')}
                >
                  <ArrowLeft size={16} />
                  エクスプローラに戻る
                </button>
              </div>
            </>
          ) : (
            <>
              <div className="sidebar-heading">EXPLORER</div>

              <div className="sidebar-section space-y-3">
                <button
                  type="button"
                  className="primary sidebar-action"
                  disabled={busy}
                  onClick={() => navigate('#/issues/new')}
                >
                  <Plus size={16} />
                  新規課題
                </button>

                <button
                  type="button"
                  className="secondary sidebar-action"
                  disabled={loading || busy}
                  onClick={() => {
                    if (dirty && !confirm('未保存の変更を破棄してリロードしますか？')) return;
                    setDirty(false);
                    location.hash = '#/';
                    void load();
                  }}
                >
                  <RefreshCw size={16} className={loading ? 'animate-spin' : ''} />
                  リロード
                </button>
              </div>

              <div className="sidebar-section">
                <label className="sidebar-filter-label" htmlFor="sidebar-search">
                  課題を検索
                </label>
                <div className="searchbox sidebar-searchbox">
                  <Search size={16} className="shrink-0" />
                  <input
                    id="sidebar-search"
                    type="search"
                    placeholder="検索..."
                    value={query}
                    onChange={event => {
                      setQuery(event.target.value);
                      if (editor) navigate('#/');
                    }}
                  />
                </div>
              </div>

              <fieldset className="sidebar-section sidebar-statuses">
                <legend className="sidebar-filter-label">ステータス</legend>
                {statuses.map(value => (
                  <label key={value} className="sidebar-checkbox">
                    <input
                      type="checkbox"
                      checked={selectedStatuses.includes(value)}
                      onChange={event => {
                        const checked = event.target.checked;
                        setSelectedStatuses(current => checked
                          ? [...current, value]
                          : current.filter(item => item !== value));
                      }}
                    />
                    <span>{value}</span>
                    <span className="sidebar-status-count">
                      {data.issues.filter(issue => issue.status === value).length}
                    </span>
                  </label>
                ))}
              </fieldset>

              <div className="sidebar-section sidebar-summary">
                <div className="flex items-center justify-between gap-2">
                  <span>表示対象</span>
                  <span>{filtered.length} / {data.issues.length} 件</span>
                </div>
                <div className="mt-4">
                  完了 {completed} / {data.issues.length} 件
                </div>
                <div className="mt-2 h-1 overflow-hidden rounded bg-zinc-700">
                  <div
                    className="h-full bg-sky-500"
                    style={{
                      width: \`\${data.issues.length ? completed / data.issues.length * 100 : 0}%\`,
                    }}
                  />
                </div>
                {editor && (
                  <button
                    type="button"
                    className="secondary sidebar-action mt-4"
                    disabled={busy}
                    onClick={() => navigate('#/')}
                  >
                    <ListTodo size={16} />
                    課題一覧を表示
                  </button>
                )}
              </div>
            </>
          )}
        </aside>`,
    'サイドバー',
  );

  replaceOne(
    /<div className="toolbar">[\s\S]*?<\/div>/g,
    '',
    '一覧上部の検索ツールバー',
  );

  replaceOne(
    /<button className="primary" onClick=\{\(\) => navigate\('#\/issues\/new'\)\}>\s*<Plus size=\{16\} \/> 新規課題\s*<\/button>/g,
    '',
    '一覧上部の新規課題ボタン',
  );

  // 検索入力は絞り込み条件の変更に限定します。
  // 編集画面から一覧への移動は専用ボタンで行います。
  source = source.replace(
    `onChange={event => {
                      setQuery(event.target.value);
                      if (editor) navigate('#/');
                    }}`,
    'onChange={event => setQuery(event.target.value)}',
  );
}

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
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
const start = '/* dynamic-sidebar:start */';
const end = '/* dynamic-sidebar:end */';

const block = `${start}
.sidebar {
  overflow-y: auto;
  overflow-x: hidden;
}
.sidebar-section {
  margin: 0;
  padding: 14px 12px;
  min-width: 0;
  border: 0;
  border-top: 1px solid #333337;
}
.sidebar-action {
  width: 100%;
  min-width: 0;
  white-space: normal;
  overflow-wrap: anywhere;
}
.sidebar-section-title {
  margin: 0 0 12px;
  padding: 0;
  border: 0;
  font-size: 13px;
  color: #ddd;
}
.sidebar-description {
  margin-bottom: 16px;
  color: #999;
  font-size: 12px;
  line-height: 1.8;
  overflow-wrap: anywhere;
}
.sidebar-filter-label {
  display: block;
  margin-bottom: 10px;
  color: #aaa;
  font-size: 11px;
}
.sidebar-searchbox {
  min-width: 0;
  width: 100%;
  padding-right: 6px;
}
.sidebar-searchbox input {
  min-width: 0;
  font-size: 12px;
}
.sidebar-statuses legend {
  margin: 0;
  padding: 0 4px;
}
.sidebar-checkbox {
  display: flex;
  align-items: center;
  gap: 9px;
  padding: 8px 4px;
  border-radius: 3px;
  color: #bbb;
  font-size: 12px;
  cursor: pointer;
}
.sidebar-checkbox:hover {
  background: #303034;
}
.sidebar-checkbox input[type="checkbox"] {
  flex-shrink: 0;
  width: 14px;
  height: 14px;
  margin: 0;
  padding: 0;
  accent-color: #007acc;
  cursor: pointer;
}
.sidebar-status-count {
  margin-left: auto;
  color: #858585;
  font-size: 11px;
  font-variant-numeric: tabular-nums;
}
.sidebar-summary {
  color: #999;
  font-size: 11px;
}
${end}`;

const startIndex = css.indexOf(start);
const endIndex = css.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('サイドバー CSS の管理マーカーが不正です。');
}

css = startIndex === -1
  ? css.trimEnd() + '\n\n' + block + '\n'
  : css.slice(0, startIndex) + block + css.slice(endIndex + end.length);

writeFileSync(path, source);
writeFileSync(cssPath, css);
console.log('メニュー連動サイドバーとステータスの複数選択を追加しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m 'メニューに連動するサイドバーと課題検索フィルターを追加'
SCRIPT

chmod +x gemini-scripts/009-switch-sidebar-content.sh
zsh gemini-scripts/009-switch-sidebar-content.sh