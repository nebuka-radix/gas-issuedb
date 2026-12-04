# cat2 export

- Profile: Gemini Pro
- Tokenizer: model:gpt-4o
- Encoding: o200k_base
- Limit: 64000 estimated tokens per file
- Counts are tiktoken estimates, not Gemini token counts.

````gemini-scripts/009-switch-sidebar-content.sh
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
````

````gemini-scripts/010-fullscreen-issue-modal.sh
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const changes = new Map();

function edit(path, callback) {
  const source = changes.get(path) ?? readFileSync(path, 'utf8');
  changes.set(path, callback(source));
}

function replaceOne(source, target, replacement, label) {
  const count = source.split(target).length - 1;
  if (count !== 1) {
    throw new Error(`${label}: 対象が ${count} 件のため停止しました。`);
  }
  return source.replace(target, () => replacement);
}

edit('src/App.tsx', source => {
  if (source.includes("import IssueEditorModal from './IssueEditorModal';")) {
    throw new Error('適用済みです。このスクリプトの再適用は不要です。');
  }

  const pattern = /<\/> : draft \? <>[\s\S]*?(?=\s*<\/motion\.div>)/g;
  const matches = [...source.matchAll(pattern)];
  if (matches.length !== 1) {
    throw new Error(`編集画面の対象が ${matches.length} 件あります。変更を停止します。`);
  }

  source = source.replace(pattern, () => `</> : draft ? (
                    <IssueEditorModal
                      draft={draft}
                      persons={data.persons}
                      comments={comments}
                      comment={comment}
                      busy={busy}
                      dirty={dirty}
                      error={error}
                      onChange={update}
                      onCommentChange={setComment}
                      onSave={() => void save()}
                      onPostComment={() => void postComment()}
                      onDelete={() => void deleteCurrentIssue()}
                      onClose={() => navigate('#/')}
                    />
                  ) : <div className="empty">
                    課題が見つかりません。
                    <button className="secondary" onClick={() => navigate('#/')}>
                      一覧に戻る
                    </button>
                  </div>}`);

  source = replaceOne(
    source,
    '  const filtered = data.issues.filter(issue =>',
    `  async function deleteCurrentIssue() {
    if (!draft?.id || busy) return;
    if (!confirm('この課題と関連するコメントを削除します。この操作は取り消せません。削除しますか？')) return;
    const target = draft;
    setBusy(true);
    setError('');
    try {
      await api.remove(target.id, target.updatedAt);
      setData(current => ({
        ...current,
        issues: current.issues.filter(item => item.id !== target.id),
        comments: current.comments.filter(item => item.issueId !== target.id),
      }));
      setDirty(false);
      setDraft(null);
      location.hash = '#/';
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }

  const filtered = data.issues.filter(issue =>`,
    '削除処理の挿入位置',
  );

  return "import IssueEditorModal from './IssueEditorModal';\n" + source;
});

edit('src/types.ts', source => replaceOne(
  source,
  '  save(issue: Issue): Promise<Issue>;',
  '  save(issue: Issue): Promise<Issue>;\n  remove(id: string, updatedAt: string): Promise<void>;',
  'Repository の削除定義',
));

edit('src/env.d.ts', source => replaceOne(
  source,
  '  saveIssue(issue: unknown): void;',
  '  saveIssue(issue: unknown): void;\n  deleteIssue(id: string, updatedAt: string): void;',
  'GAS 通信の削除定義',
));

edit('src/api.ts', source => {
  source = replaceOne(
    source,
    '  async comment(issueId, body) {',
    `  async remove(id, updatedAt) {
    await pause();
    const data = read();
    const existing = data.issues.find(item => item.id === id);
    if (!existing) throw new Error('課題が見つかりません。');
    if (existing.updatedAt !== updatedAt) {
      throw new Error('別の画面で更新されています。再読み込みしてください。');
    }
    data.issues = data.issues.filter(item => item.id !== id);
    data.comments = data.comments.filter(item => item.issueId !== id);
    localStorage.setItem(storageKey, JSON.stringify(data));
  },
  async comment(issueId, body) {`,
    'モックの削除処理',
  );

  source = replaceOne(
    source,
    "method: 'getBootstrap' | 'saveIssue' | 'addComment',",
    "method: 'getBootstrap' | 'saveIssue' | 'addComment' | 'deleteIssue',",
    'GAS メソッドの型',
  );

  source = replaceOne(
    source,
    'else runner.addComment(String(args[0]), String(args[1]));',
    `else if (method === 'addComment') runner.addComment(String(args[0]), String(args[1]));
    else runner.deleteIssue(String(args[0]), String(args[1]));`,
    'GAS 削除呼び出し',
  );

  return replaceOne(
    source,
    "  save: issue => call<Issue>('saveIssue', issue),",
    `  save: issue => call<Issue>('saveIssue', issue),
  remove: (id, updatedAt) => call<void>('deleteIssue', id, updatedAt),`,
    'GAS Repository の削除処理',
  );
});

edit('gas/Code.js', source => {
  if (source.includes('function deleteIssue(')) {
    throw new Error('GAS 側に deleteIssue がすでにあります。');
  }
  return source.trimEnd() + `

function deleteIssue(id, updatedAt) {
  return withLock_(function() {
    text_(id, '課題ID', 100, true);
    text_(updatedAt, '更新日時', 100, true);
    const sheets = sheets_();
    const existing = rows_(sheets.issues, ISSUE_HEADERS_).find(function(row) {
      return row.id === id;
    });
    if (!existing) throw new Error('課題が見つかりません。');
    if (existing.updatedAt !== updatedAt) {
      throw new Error('別の画面で更新されています。再読み込みしてください。');
    }

    const comments = rows_(sheets.comments, COMMENT_HEADERS_)
      .filter(function(row) { return row.issueId === id; })
      .sort(function(a, b) { return b._row - a._row; });

    comments.forEach(function(row) {
      sheets.comments.deleteRow(row._row);
    });
    sheets.issues.deleteRow(existing._row);
    SpreadsheetApp.flush();
    return { deleted: true };
  });
}
`;
});

for (const [path, text] of changes) {
  if (!/\.(tsx|ts)$/.test(path)) continue;
  const parsed = ts.createSourceFile(
    path, text, ts.ScriptTarget.Latest, true,
    path.endsWith('.tsx') ? ts.ScriptKind.TSX : ts.ScriptKind.TS,
  );
  if (parsed.parseDiagnostics.length) {
    for (const diagnostic of parsed.parseDiagnostics) {
      console.error(
        path + ': ' +
        ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'),
      );
    }
    throw new Error('構文エラーを検出したため変更を停止しました。');
  }
}

for (const [path, text] of changes) writeFileSync(path, text);
console.log('編集画面と削除 API の接続を更新しました。');
NODE

cat > src/IssueEditorModal.tsx <<'EOF'
import { useLayoutEffect, useRef } from 'react';
import { createPortal } from 'react-dom';
import { LoaderCircle, MessageSquare, Save, Trash2, X } from 'lucide-react';
import { priorities, statuses } from './types';
import type { Comment, Issue, Person } from './types';

interface Props {
  draft: Issue;
  persons: Person[];
  comments: Comment[];
  comment: string;
  busy: boolean;
  dirty: boolean;
  error: string;
  onChange(patch: Partial<Issue>): void;
  onCommentChange(value: string): void;
  onSave(): void;
  onPostComment(): void;
  onDelete(): void;
  onClose(): void;
}

const formatDate = (value: string) =>
  value ? new Date(value).toLocaleString('ja-JP') : '—';

export default function IssueEditorModal(props: Props) {
  const dialogRef = useRef<HTMLDivElement>(null);
  const titleRef = useRef<HTMLInputElement>(null);
  const { draft, busy } = props;

  useLayoutEffect(() => {
    const previousFocus = document.activeElement;
    const previousOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    titleRef.current?.focus();

    const root = document.getElementById('root');
    const previousInert = root?.inert;
    if (root) root.inert = true;

    return () => {
      document.body.style.overflow = previousOverflow;
      if (root) root.inert = previousInert ?? false;
      if (previousFocus instanceof HTMLElement && previousFocus.isConnected) {
        previousFocus.focus();
      }
    };
  }, []);

  return createPortal(
    <div
      ref={dialogRef}
      className="issue-modal"
      role="dialog"
      aria-modal="true"
      aria-label={draft.id ? '課題を編集' : '新しい課題'}
      aria-busy={busy}
      onKeyDown={event => {
        if (event.key === 'Escape') {
          event.preventDefault();
          if (!busy) props.onClose();
        }

        if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 's') {
          event.preventDefault();
          if (!busy && draft.title.trim()) props.onSave();
        }

        if (event.key === 'Tab') {
          const elements = Array.from(
            dialogRef.current?.querySelectorAll<HTMLElement>(
              'button:not(:disabled), input:not(:disabled), select:not(:disabled), textarea:not(:disabled), [tabindex="0"]',
            ) ?? [],
          ).filter(element => element.getClientRects().length > 0);

          const first = elements[0];
          const last = elements[elements.length - 1];
          if (!first || !last) {
            event.preventDefault();
            return;
          }
          if (event.shiftKey && document.activeElement === first) {
            event.preventDefault();
            last.focus();
          } else if (!event.shiftKey && document.activeElement === last) {
            event.preventDefault();
            first.focus();
          }
        }
      }}
    >
      <header className="issue-modal-topbar">
        <input
          ref={titleRef}
          className="issue-modal-title"
          aria-label="タイトル"
          placeholder="課題のタイトル"
          value={draft.title}
          maxLength={200}
          readOnly={busy}
          onChange={event => props.onChange({ title: event.target.value })}
        />
        {props.dirty && (
          <span className="issue-modal-unsaved" aria-label="未保存">●</span>
        )}
        <button
          type="button"
          className="primary"
          disabled={busy || !draft.title.trim()}
          onClick={props.onSave}
        >
          {busy
            ? <LoaderCircle size={16} className="animate-spin" />
            : <Save size={16} />}
          保存
        </button>
        <button
          type="button"
          className="issue-modal-close"
          aria-label="編集画面を閉じる"
          title="閉じる（Esc）"
          disabled={busy}
          onClick={props.onClose}
        >
          <X size={20} />
        </button>
      </header>

      {props.error && (
        <div className="issue-modal-error" role="alert">{props.error}</div>
      )}

      <div className="issue-modal-body">
        <main className="issue-modal-main">
          <label className="field">
            内容
            <textarea
              rows={12}
              value={draft.description}
              maxLength={20000}
              disabled={busy}
              placeholder="背景、対応内容、完了条件など"
              onChange={event => props.onChange({ description: event.target.value })}
            />
          </label>

          <section className="issue-modal-comments" aria-labelledby="modal-comments-title">
            <h2 id="modal-comments-title" className="issue-modal-section-title">
              <MessageSquare size={16} />
              コメント
              <span className="text-zinc-500">{props.comments.length}</span>
            </h2>

            <div className="space-y-4">
              {props.comments.map(item => (
                <article key={item.id} className="comment">
                  <div className="mb-2 flex flex-wrap gap-3 text-xs text-zinc-500">
                    <span className="text-zinc-300">{item.author}</span>
                    <time>{formatDate(item.createdAt)}</time>
                  </div>
                  <p className="whitespace-pre-wrap break-words">{item.body}</p>
                </article>
              ))}
            </div>

            {draft.id ? (
              <div className="mt-5 space-y-3">
                <textarea
                  aria-label="新しいコメント"
                  rows={4}
                  placeholder="コメントを入力..."
                  value={props.comment}
                  maxLength={10000}
                  disabled={busy}
                  onChange={event => props.onCommentChange(event.target.value)}
                />
                <button
                  type="button"
                  className="secondary"
                  disabled={busy || !props.comment.trim()}
                  onClick={props.onPostComment}
                >
                  コメントを追加
                </button>
              </div>
            ) : (
              <p className="mt-4 text-sm text-zinc-500">
                コメントは課題の保存後に追加できます。
              </p>
            )}
          </section>
        </main>

        <aside className="issue-modal-sub">
          <fieldset disabled={busy} className="issue-modal-fields">
            <label className="field">
              ステータス
              <select
                value={draft.status}
                onChange={event => props.onChange({
                  status: event.target.value as Issue['status'],
                })}
              >
                {statuses.map(value => <option key={value}>{value}</option>)}
              </select>
            </label>
            <label className="field">
              優先度
              <select
                value={draft.priority}
                onChange={event => props.onChange({
                  priority: event.target.value as Issue['priority'],
                })}
              >
                {priorities.map(value => <option key={value}>{value}</option>)}
              </select>
            </label>
            <label className="field">
              担当者
              <select
                value={draft.assigneeId}
                onChange={event => props.onChange({ assigneeId: event.target.value })}
              >
                <option value="">未割当</option>
                {props.persons.map(person => (
                  <option key={person.id} value={person.id}>{person.name}</option>
                ))}
              </select>
            </label>
            <label className="field">
              期限
              <input
                type="date"
                value={draft.dueDate}
                onChange={event => props.onChange({ dueDate: event.target.value })}
              />
            </label>
          </fieldset>

          <div className="issue-modal-metadata">
            <p>作成：{formatDate(draft.createdAt)}</p>
            <p>更新：{formatDate(draft.updatedAt)}</p>
          </div>

          <button
            type="button"
            className="issue-delete-button"
            disabled={busy || !draft.id}
            onClick={props.onDelete}
          >
            <Trash2 size={16} />
            削除
          </button>
          {!draft.id && (
            <p className="mt-2 text-xs text-zinc-500">
              未保存の課題は、閉じるボタンで破棄できます。
            </p>
          )}
        </aside>
      </div>
    </div>,
    document.body,
  );
}
EOF

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'src/style.css';
const source = readFileSync(path, 'utf8');
const marker = '/* fullscreen-issue-modal */';

if (source.includes(marker)) {
  throw new Error('モーダル用 CSS がすでにあります。');
}

writeFileSync(path, source.trimEnd() + `

${marker}
.issue-modal {
  position: fixed;
  inset: 0;
  z-index: 1000;
  display: flex;
  flex-direction: column;
  height: 100dvh;
  min-width: 0;
  background: #1e1e1e;
  color: #d4d4d4;
}
.issue-modal-topbar {
  display: flex;
  flex-wrap: nowrap;
  align-items: center;
  gap: 12px;
  min-height: 60px;
  flex-shrink: 0;
  padding: 10px 20px;
  border-bottom: 1px solid #404044;
  background: #2b2b2e;
}
.issue-modal-title {
  flex: 1 1 0;
  min-width: 0;
  width: 0;
  padding: 8px 10px;
  border-color: transparent;
  background: transparent;
  font-size: 18px;
  font-weight: 500;
  text-overflow: ellipsis;
}
.issue-modal-title:hover,
.issue-modal-title:focus {
  background: #252526;
  border-color: #555;
}
.issue-modal-topbar > button {
  flex-shrink: 0;
}
.issue-modal-unsaved {
  flex-shrink: 0;
  color: #b7b7b7;
  font-size: 10px;
}
.issue-modal-close {
  display: flex;
  align-items: center;
  justify-content: center;
  width: 34px;
  height: 34px;
  border-radius: 4px;
  color: #ccc;
}
.issue-modal-close:hover:not(:disabled) {
  background: #48484c;
  color: white;
}
.issue-modal-error {
  flex-shrink: 0;
  max-height: 120px;
  overflow-y: auto;
  padding: 10px 20px;
  background: #4a2424;
  color: #ffc2c2;
}
.issue-modal-body {
  display: grid;
  grid-template-columns: minmax(0, 1fr) 280px;
  flex: 1;
  min-height: 0;
  overflow: hidden;
}
.issue-modal-main {
  min-width: 0;
  overflow-y: auto;
  padding: 28px clamp(20px, 3vw, 48px);
}
.issue-modal-main > .field > textarea {
  min-height: 260px;
}
.issue-modal-comments {
  margin-top: 30px;
}
.issue-modal-section-title {
  display: flex;
  align-items: center;
  gap: 8px;
  padding-bottom: 14px;
  margin-bottom: 20px;
  font-size: 13px;
  color: #ccc;
}
.issue-modal-sub {
  min-width: 0;
  overflow-y: auto;
  padding: 26px 20px;
  border-left: 1px solid #3c3c3c;
  background: #252526;
}
.issue-modal-fields {
  display: flex;
  flex-direction: column;
  gap: 22px;
  margin: 0;
  padding: 0;
  border: 0;
  min-width: 0;
}
.issue-modal-metadata {
  display: flex;
  flex-direction: column;
  gap: 10px;
  margin-top: 28px;
  padding-top: 20px;
  border-top: 1px solid #3c3c3c;
  color: #888;
  font-size: 11px;
  overflow-wrap: anywhere;
}
.issue-delete-button {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  width: 100%;
  margin-top: 26px;
  padding: 9px 14px;
  border: 1px solid #c44747;
  border-radius: 4px;
  background: #ac3030;
  color: #ffffff;
}
.issue-delete-button:hover:not(:disabled) {
  background: #c33b3b;
}
@media (max-width: 680px) {
  .issue-modal-topbar {
    gap: 6px;
    padding: 8px 10px;
  }
  .issue-modal-title {
    font-size: 15px;
    padding: 8px 4px;
  }
  .issue-modal-body {
    display: block;
    overflow-y: auto;
  }
  .issue-modal-main,
  .issue-modal-sub {
    overflow: visible;
    padding: 20px 16px;
  }
  .issue-modal-sub {
    border-left: 0;
    border-top: 1px solid #3c3c3c;
  }
}
`);
console.log('全画面モーダル用 CSS を追加しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '課題編集を全画面モーダル化し課題削除機能を追加'
````

````gemini-scripts/011-share-statusbar-and-user.sh
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const changes = new Map();

function edit(path, callback) {
  changes.set(path, callback(readFileSync(path, 'utf8')));
}

function replaceOne(source, target, replacement, label) {
  const count = source.split(target).length - 1;
  if (count !== 1) {
    throw new Error(`${label}: 対象が ${count} 件のため停止しました。`);
  }
  return source.replace(target, () => replacement);
}

edit('src/types.ts', source => replaceOne(
  source,
  'export interface Bootstrap {',
  `export interface CurrentUser {
  name: string;
  email: string;
}

export interface Bootstrap {
  currentUser?: CurrentUser;`,
  'ユーザー情報の型',
));

edit('src/api.ts', source => replaceOne(
  source,
  `  async load() {
    await pause();
    return read();
  },`,
  `  async load() {
    await pause();
    return {
      ...read(),
      currentUser: {
        name: 'ローカルユーザー（モック）',
        email: '',
      },
    };
  },`,
  'モックのログイン情報',
));

edit('gas/Code.js', source => {
  source = replaceOne(
    source,
    `function getBootstrap() {
  return withLock_(function() {
    const sheets = sheets_();
    return {`,
    `function getBootstrap() {
  return withLock_(function() {
    const sheets = sheets_();
    const persons = rows_(sheets.persons, PERSON_HEADERS_).map(clean_);
    const email = Session.getActiveUser().getEmail() || '';
    const person = email ? persons.find(function(item) {
      return item.email.trim().toLowerCase() === email.toLowerCase();
    }) : null;

    return {
      currentUser: {
        name: person && person.name.trim() ? person.name : '',
        email: email
      },`,
    'GAS のログイン情報',
  );

  return replaceOne(
    source,
    'persons: rows_(sheets.persons, PERSON_HEADERS_).map(clean_)',
    'persons: persons',
    '担当者リストの共用',
  );
});

edit('src/App.tsx', source => {
  if (source.includes("import StatusBar from './StatusBar';")) {
    throw new Error('共通ステータスバーは適用済みです。');
  }

  const footer = /<footer className="statusbar">[\s\S]*?<\/footer>/g;
  if ([...source.matchAll(footer)].length !== 1) {
    throw new Error('置き換えるステータスバーを一意に特定できません。');
  }

  source = source.replace(footer, () => `<StatusBar
        user={data.currentUser}
        loading={loading}
        busy={busy}
        dirty={dirty}
        error={Boolean(error)}
      />`);

  return "import StatusBar from './StatusBar';\n" + source;
});

for (const [path, source] of changes) {
  if (!/\.(ts|tsx)$/.test(path)) continue;
  const parsed = ts.createSourceFile(
    path, source, ts.ScriptTarget.Latest, true,
    path.endsWith('.tsx') ? ts.ScriptKind.TSX : ts.ScriptKind.TS,
  );
  if (parsed.parseDiagnostics.length) {
    for (const diagnostic of parsed.parseDiagnostics) {
      console.error(
        path + ': ' +
        ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'),
      );
    }
    throw new Error('構文エラーを検出したため変更を停止しました。');
  }
}

for (const [path, source] of changes) writeFileSync(path, source);
console.log('共通ステータスバーへの接続とログイン情報の取得を追加しました。');
NODE

cat > src/StatusBar.tsx <<'EOF'
import { createPortal } from 'react-dom';
import { AlertCircle, Check, GitBranch, LoaderCircle, UserRound } from 'lucide-react';
import type { CurrentUser } from './types';

interface Props {
  user?: CurrentUser;
  loading: boolean;
  busy: boolean;
  dirty: boolean;
  error: boolean;
}

export default function StatusBar({
  user, loading, busy, dirty, error,
}: Props) {
  const account = loading
    ? 'アカウント読み込み中'
    : user?.name || user?.email || 'アカウント取得不可';

  const state = busy ? '保存中'
    : loading ? '読み込み中'
    : error ? 'エラーあり'
    : dirty ? '未保存'
    : '準備完了';

  return createPortal(
    <footer className="statusbar shared-statusbar" aria-label="共通ステータスバー">
      <span className="statusbar-project">
        <GitBranch size={13} />
        {__PROJECT__}
      </span>

      <span className="statusbar-state" role="status">
        {busy || loading
          ? <LoaderCircle size={13} className="animate-spin" />
          : error ? <AlertCircle size={13} /> : <Check size={13} />}
        {state}
      </span>

      <span className="statusbar-environment">
        {__MOCK__ ? 'モック / localStorage' : 'Google Apps Script'}
      </span>

      <span
        className="statusbar-account"
        title={user?.email ? `${account}\n${user.email}` : account}
      >
        <UserRound size={13} />
        <span className="statusbar-account-name">{account}</span>
      </span>
    </footer>,
    document.body,
  );
}
EOF

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'src/style.css';
const source = readFileSync(path, 'utf8');
const marker = '/* shared-statusbar:v1 */';

if (source.includes(marker)) {
  throw new Error('共通ステータスバーの CSS は適用済みです。');
}

writeFileSync(path, source.trimEnd() + `

${marker}
:root {
  --statusbar-height: 25px;
}
.app-shell {
  height: calc(100dvh - var(--statusbar-height));
}
.shared-statusbar {
  position: fixed;
  inset: auto 0 0;
  z-index: 1100;
  height: var(--statusbar-height);
  min-width: 0;
  gap: 18px;
}
.statusbar-project,
.statusbar-state,
.statusbar-account {
  display: flex;
  align-items: center;
  gap: 5px;
  min-width: 0;
}
.statusbar-project,
.statusbar-state {
  flex-shrink: 0;
}
.statusbar-project {
  max-width: 25vw;
  overflow: hidden;
  white-space: nowrap;
}
.statusbar-environment {
  margin-left: auto;
  white-space: nowrap;
}
.statusbar-account {
  max-width: 40vw;
  margin-left: auto;
}
.statusbar-account svg {
  flex-shrink: 0;
}
.statusbar-account-name {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.issue-modal {
  bottom: var(--statusbar-height);
  height: calc(100dvh - var(--statusbar-height));
}
@media (max-width: 680px) {
  .shared-statusbar {
    gap: 10px;
    padding: 0 8px;
  }
  .statusbar-environment {
    display: none;
  }
  .statusbar-account {
    max-width: 45vw;
  }
}
`);
console.log('メイン画面とモーダルの表示領域を共通ステータスバーに合わせました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '共通ステータスバーにログインアカウントを表示'
````

````gemini-scripts/012-use-colored-pill-toggles.sh
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/IssueEditorModal.tsx';
let source = readFileSync(path, 'utf8');

if (source.includes("import PillToggle from './PillToggle';")) {
  throw new Error('ピル形式のトグルは適用済みです。');
}

function replaceOne(pattern, replacement, label) {
  const matches = [...source.matchAll(pattern)];
  if (matches.length !== 1) {
    throw new Error(
      `${label}: 対象が ${matches.length} 件のため停止しました。ファイルは変更していません。`,
    );
  }
  source = source.replace(pattern, () => replacement);
}

replaceOne(
  /<label className="field">\s*ステータス\s*<select[\s\S]*?<\/select>\s*<\/label>/g,
  `<PillToggle
              label="ステータス"
              value={draft.status}
              options={statuses.map(value => ({
                value,
                label: value,
                tone: value === '進行中' ? 'blue'
                  : value === '保留' ? 'amber'
                  : value === '完了' ? 'green'
                  : 'gray',
              }))}
              disabled={busy}
              onChange={value => props.onChange({
                status: value as Issue['status'],
              })}
            />`,
  'ステータス',
);

replaceOne(
  /<label className="field">\s*優先度\s*<select[\s\S]*?<\/select>\s*<\/label>/g,
  `<PillToggle
              label="優先度"
              value={draft.priority}
              options={priorities.map(value => ({
                value,
                label: value,
                tone: value === '高' ? 'red'
                  : value === '中' ? 'blue'
                  : 'gray',
              }))}
              disabled={busy}
              onChange={value => props.onChange({
                priority: value as Issue['priority'],
              })}
            />`,
  '優先度',
);

source = "import PillToggle from './PillToggle';\n" + source;

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
  for (const diagnostic of parsed.parseDiagnostics) {
    console.error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
  }
  throw new Error('構文エラーを検出したため、ファイルは変更していません。');
}

writeFileSync(path, source);
console.log('ステータスと優先度をピル形式へ変更しました。');
NODE

cat > src/PillToggle.tsx <<'EOF'
import { useId, useRef } from 'react';
import { Check } from 'lucide-react';

type Tone = 'gray' | 'blue' | 'amber' | 'green' | 'red';

interface Option {
  value: string;
  label: string;
  tone: Tone;
}

interface Props {
  label: string;
  value: string;
  options: Option[];
  disabled?: boolean;
  onChange(value: string): void;
}

export default function PillToggle({
  label, value, options, disabled = false, onChange,
}: Props) {
  const labelId = useId();
  const buttons = useRef<Array<HTMLButtonElement | null>>([]);
  const selectedIndex = options.findIndex(option => option.value === value);

  function choose(index: number) {
    if (disabled || !options.length) return;
    const target = (index + options.length) % options.length;
    onChange(options[target].value);
    buttons.current[target]?.focus();
  }

  return (
    <div className="pill-field">
      <span id={labelId} className="pill-field-label">{label}</span>
      <div
        className="pill-group"
        role="radiogroup"
        aria-labelledby={labelId}
        aria-disabled={disabled}
      >
        {options.map((option, index) => {
          const selected = value === option.value;
          return (
            <button
              key={option.value}
              ref={element => { buttons.current[index] = element; }}
              type="button"
              role="radio"
              aria-checked={selected}
              tabIndex={selected || (selectedIndex < 0 && index === 0) ? 0 : -1}
              disabled={disabled}
              className={`pill-option pill-${option.tone}${selected ? ' is-selected' : ''}`}
              onClick={() => onChange(option.value)}
              onKeyDown={event => {
                if (event.key === 'ArrowRight' || event.key === 'ArrowDown') {
                  event.preventDefault();
                  choose(index + 1);
                } else if (event.key === 'ArrowLeft' || event.key === 'ArrowUp') {
                  event.preventDefault();
                  choose(index - 1);
                } else if (event.key === 'Home') {
                  event.preventDefault();
                  choose(0);
                } else if (event.key === 'End') {
                  event.preventDefault();
                  choose(options.length - 1);
                }
              }}
            >
              <span className="pill-indicator" aria-hidden="true">
                {selected ? <Check size={12} strokeWidth={3} /> : null}
              </span>
              {option.label}
            </button>
          );
        })}
      </div>
    </div>
  );
}
EOF

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'src/style.css';
const source = readFileSync(path, 'utf8');
const marker = '/* colored-pill-toggles:v1 */';

if (source.includes(marker)) {
  throw new Error('ピル用 CSS は適用済みです。');
}

writeFileSync(path, source.trimEnd() + `

${marker}
.pill-field {
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;
}
.pill-field-label {
  color: #aaa;
  font-size: 12px;
}
.pill-group {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.pill-option {
  --pill-text: #c4c4ca;
  --pill-border: #62626c;
  --pill-hover: #34343b;
  --pill-selected: #42424b;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 5px;
  min-height: 32px;
  padding: 5px 10px;
  border: 1px solid var(--pill-border);
  border-radius: 999px;
  background: transparent;
  color: var(--pill-text);
  font-size: 12px;
  line-height: 1.4;
  white-space: nowrap;
  transition: background-color 120ms ease, box-shadow 120ms ease;
}
.pill-blue {
  --pill-text: #a4d8ff;
  --pill-border: #397fae;
  --pill-hover: #20394c;
  --pill-selected: #164b70;
}
.pill-amber {
  --pill-text: #f3d48c;
  --pill-border: #9c7d36;
  --pill-hover: #40371f;
  --pill-selected: #59451c;
}
.pill-green {
  --pill-text: #a2e3be;
  --pill-border: #438360;
  --pill-hover: #243d30;
  --pill-selected: #24513b;
}
.pill-red {
  --pill-text: #ffb6b6;
  --pill-border: #a65c5c;
  --pill-hover: #462929;
  --pill-selected: #6a3030;
}
.pill-option:hover:not(:disabled) {
  background: var(--pill-hover);
}
.pill-option.is-selected {
  background: var(--pill-selected);
  box-shadow: inset 0 0 0 1px var(--pill-border);
  font-weight: 600;
}
.pill-option.is-selected:hover:not(:disabled) {
  background: var(--pill-selected);
}
.pill-option:focus-visible {
  outline: 2px solid #e0f2fe;
  outline-offset: 3px;
}
.pill-indicator {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 12px;
  height: 12px;
  flex-shrink: 0;
}
`);
console.log('ピルの配色と選択中のスタイルを追加しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m 'ステータスと優先度を色付きピルトグルに変更'
````

````gemini-scripts/013-refine-pill-selection-style.sh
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
````

````gemini-scripts/014-add-due-date-pills.sh
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/IssueEditorModal.tsx';
let source = readFileSync(path, 'utf8');

if (source.includes("import DueDatePicker from './DueDatePicker';")) {
  throw new Error('期限のピル表示は適用済みです。');
}

const pattern = /<label className="field">\s*期限\s*<input\s+type="date"[\s\S]*?\/>\s*<\/label>/g;
const matches = [...source.matchAll(pattern)];

if (matches.length !== 1) {
  throw new Error(
    `期限欄が ${matches.length} 件あります。ファイルは変更していません。`,
  );
}

source = source.replace(pattern, () => `<DueDatePicker
              value={draft.dueDate}
              disabled={busy}
              onChange={value => props.onChange({ dueDate: value })}
            />`);

source = "import DueDatePicker from './DueDatePicker';\n" + source;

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
console.log('課題編集画面の期限欄を変更しました。');
NODE

cat > src/DueDatePicker.tsx <<'EOF'
import { useId, useState } from 'react';
import { X } from 'lucide-react';

interface Props {
  value: string;
  disabled?: boolean;
  onChange(value: string): void;
}

type PickerMode = 'past' | 'date' | null;

// UTC 変換を使わず、ブラウザーのローカル日付で計算します。
function localDate(offset = 0) {
  const date = new Date();
  date.setHours(12, 0, 0, 0);
  date.setDate(date.getDate() + offset);
  return [
    date.getFullYear(),
    String(date.getMonth() + 1).padStart(2, '0'),
    String(date.getDate()).padStart(2, '0'),
  ].join('-');
}

export default function DueDatePicker({
  value, disabled = false, onChange,
}: Props) {
  const labelId = useId();
  const inputId = useId();
  const [pickerMode, setPickerMode] = useState<PickerMode>(null);

  const today = localDate();
  const tomorrow = localDate(1);
  const yesterday = localDate(-1);

  const active = !value ? null
    : value < today ? 'past'
    : value === today ? 'today'
    : value === tomorrow ? 'tomorrow'
    : 'date';

  const showPicker = pickerMode !== null || active === 'past' || active === 'date';
  const effectiveMode = pickerMode ?? (active === 'past' ? 'past' : 'date');

  function quickSelect(date: string) {
    setPickerMode(null);
    onChange(date);
  }

  return (
    <div className="due-date-field">
      <div className="due-date-heading">
        <span id={labelId} className="pill-field-label">期限</span>
        <button
          type="button"
          className="due-date-clear"
          aria-label="期限をクリア"
          title="期限をクリア"
          disabled={disabled || (!value && pickerMode === null)}
          onClick={() => {
            setPickerMode(null);
            onChange('');
          }}
        >
          <X size={16} />
        </button>
      </div>

      <div className="pill-group" role="group" aria-labelledby={labelId}>
        <button
          type="button"
          className={`pill-option pill-blue${active === 'today' ? ' is-selected' : ''}`}
          aria-pressed={active === 'today'}
          disabled={disabled}
          onClick={() => quickSelect(today)}
        >
          Today
        </button>
        <button
          type="button"
          className={`pill-option pill-amber${active === 'tomorrow' ? ' is-selected' : ''}`}
          aria-pressed={active === 'tomorrow'}
          disabled={disabled}
          onClick={() => quickSelect(tomorrow)}
        >
          Tomorrow
        </button>
        <button
          type="button"
          className={`pill-option pill-red${active === 'past' ? ' is-selected' : ''}`}
          aria-pressed={active === 'past'}
          aria-controls={inputId}
          disabled={disabled}
          onClick={() => setPickerMode('past')}
        >
          OverDue
        </button>
        <button
          type="button"
          className={`pill-option pill-green${active === 'date' ? ' is-selected' : ''}`}
          aria-pressed={active === 'date'}
          aria-controls={inputId}
          disabled={disabled}
          onClick={() => setPickerMode('date')}
        >
          日付指定
        </button>
      </div>

      {showPicker && (
        <label className="field due-date-input-label">
          {effectiveMode === 'past' ? '過去の日付を指定' : '日付を指定'}
          <input
            id={inputId}
            type="date"
            value={effectiveMode === 'past' && value >= today ? '' : value}
            max={effectiveMode === 'past' ? yesterday : undefined}
            disabled={disabled}
            onChange={event => {
              const next = event.target.value;
              if (effectiveMode === 'past' && next && next >= today) return;
              onChange(next);
              setPickerMode(null);
            }}
          />
        </label>
      )}

      <p className={`due-date-value${active === 'past' ? ' is-overdue' : ''}`}>
        {value ? `設定日：${value.replaceAll('-', '/')}` : '期限なし'}
      </p>
    </div>
  );
}
EOF

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'src/style.css';
const source = readFileSync(path, 'utf8');
const marker = '/* due-date-pills:v1 */';

if (source.includes(marker)) {
  throw new Error('期限ピル用 CSS は適用済みです。');
}

writeFileSync(path, source.trimEnd() + `

${marker}
.due-date-field {
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;
}
.due-date-heading {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  min-height: 26px;
}
.due-date-clear {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 26px;
  height: 26px;
  border: 1px solid transparent;
  border-radius: 4px;
  background: transparent;
  color: #a1a1aa;
}
.due-date-clear:hover:not(:disabled) {
  border-color: #884747;
  background: #482828;
  color: #ffb6b6;
}
.due-date-clear:disabled {
  opacity: .3;
}
.due-date-input-label {
  margin-top: 2px;
  font-size: 11px;
}
.due-date-input-label input {
  width: 100%;
  min-width: 0;
}
.due-date-value {
  margin: 0;
  color: #999;
  font-size: 11px;
  font-variant-numeric: tabular-nums;
}
.due-date-value.is-overdue {
  color: #ffaaaa;
}
`);
console.log('期限ピルとクリアボタンのスタイルを追加しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '期限をピル形式に変更しワンクリック解除を追加'
````

````gemini-scripts/015-refine-due-date-layout.sh
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'src/IssueEditorModal.tsx';
let source = readFileSync(path, 'utf8');

const pattern = /<DueDatePicker\s+value=\{draft\.dueDate\}(\s+status=\{draft\.status\})?/g;
const matches = [...source.matchAll(pattern)];

if (matches.length !== 1) {
  throw new Error(
    `期限コンポーネントが ${matches.length} 件あります。ファイルは変更していません。`,
  );
}

source = source.replace(
  pattern,
  '<DueDatePicker\n              value={draft.dueDate}\n              status={draft.status}',
);

writeFileSync(path, source);
console.log('期限コンポーネントにステータスを渡すよう変更しました。');
NODE

cat > src/DueDatePicker.tsx <<'EOF'
import { useId, useRef } from 'react';
import { X } from 'lucide-react';
import type { Status } from './types';

interface Props {
  value: string;
  status: Status;
  disabled?: boolean;
  onChange(value: string): void;
}

function localDate(offset = 0) {
  const date = new Date();
  date.setHours(12, 0, 0, 0);
  date.setDate(date.getDate() + offset);

  return [
    date.getFullYear(),
    String(date.getMonth() + 1).padStart(2, '0'),
    String(date.getDate()).padStart(2, '0'),
  ].join('-');
}

export default function DueDatePicker({
  value, status, disabled = false, onChange,
}: Props) {
  const labelId = useId();
  const inputId = useId();
  const overdueId = useId();
  const inputRef = useRef<HTMLInputElement>(null);

  const today = localDate();
  const tomorrow = localDate(1);

  const active = !value ? null
    : value === today ? 'today'
    : value === tomorrow ? 'tomorrow'
    : 'date';

  const overdue = status !== '完了' && Boolean(value) && value < today;

  function openDatePicker() {
    const input = inputRef.current;
    if (!input) return;

    input.focus();
    try {
      input.showPicker?.();
    } catch {
      // ピッカーを開けない環境では、フォーカスした入力欄から指定します。
    }
  }

  return (
    <div className="due-date-field">
      <label id={labelId} htmlFor={inputId} className="pill-field-label">
        期限
      </label>

      <div className="due-date-actions" role="group" aria-labelledby={labelId}>
        <button
          type="button"
          className={`pill-option pill-blue${active === 'today' ? ' is-selected' : ''}`}
          aria-pressed={active === 'today'}
          disabled={disabled}
          onClick={() => onChange(today)}
        >
          Today
        </button>

        <button
          type="button"
          className={`pill-option pill-amber${active === 'tomorrow' ? ' is-selected' : ''}`}
          aria-pressed={active === 'tomorrow'}
          disabled={disabled}
          onClick={() => onChange(tomorrow)}
        >
          Tomorrow
        </button>

        <span className="due-date-custom-actions">
          <button
            type="button"
            className={`pill-option pill-green${active === 'date' ? ' is-selected' : ''}`}
            aria-pressed={active === 'date'}
            aria-controls={inputId}
            disabled={disabled}
            onClick={openDatePicker}
          >
            日付指定
          </button>

          <button
            type="button"
            className="due-date-clear"
            aria-label="期限をクリア"
            title="期限をクリア"
            disabled={disabled || !value}
            onClick={() => onChange('')}
          >
            <X size={16} />
          </button>
        </span>
      </div>

      <div className="due-date-input-row">
        <input
          ref={inputRef}
          id={inputId}
          type="date"
          value={value}
          disabled={disabled}
          aria-describedby={overdue ? overdueId : undefined}
          onChange={event => onChange(event.target.value)}
        />

        <span className="due-date-overdue-slot" aria-live="polite">
          {overdue && (
            <span id={overdueId} className="due-date-overdue">
              OverDue
            </span>
          )}
        </span>
      </div>
    </div>
  );
}
EOF

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'src/style.css';
let source = readFileSync(path, 'utf8');

const start = '/* due-date-layout:start */';
const end = '/* due-date-layout:end */';

const block = `${start}
.due-date-actions {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
}
.due-date-actions .pill-option {
  padding: 6px 10px;
}
.due-date-custom-actions {
  display: inline-flex;
  flex: 0 0 auto;
  align-items: center;
  gap: 4px;
  white-space: nowrap;
}
.due-date-custom-actions .due-date-clear {
  flex: 0 0 24px;
  width: 24px;
  height: 28px;
}
.due-date-input-row {
  display: flex;
  align-items: center;
  gap: 8px;
  min-width: 0;
}
.due-date-input-row > input {
  flex: 1 1 0;
  min-width: 0;
  width: 0;
  padding: 8px 6px;
  font-size: 12px;
}
.due-date-overdue-slot {
  display: inline-flex;
  flex: 0 0 52px;
  align-items: center;
  min-height: 20px;
}
.due-date-overdue {
  color: #ff8585;
  font-size: 11px;
  font-weight: 600;
  white-space: nowrap;
}
${end}`;

const startIndex = source.indexOf(start);
const endIndex = source.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('期限レイアウト用 CSS の管理マーカーが不正です。');
}

source = startIndex === -1
  ? source.trimEnd() + '\n\n' + block + '\n'
  : source.slice(0, startIndex) + block + source.slice(endIndex + end.length);

writeFileSync(path, source);
console.log('期限ピル、クリアアイコン、OverDue ラベルの配置を変更しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '期限クリアの配置と期限超過ラベルの表示条件を変更'
````

````gemini-scripts/016-design-database-schema.sh
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

mkdir -p docs/database

cat > docs/database/scheme.md <<'EOF'
# スプレッドシート・データベース設計

## 1. 目的と適用範囲

トップ画面・課題編集画面で使用する永続データを定義する。

- 課題の一覧・検索・ステータス絞り込み
- タイトル・内容・ステータス・優先度・担当者・期限
- 作成日時・更新日時・完了日時
- 1課題に対する複数コメント
- 1課題に対する複数添付画像
- コメントに対する複数添付画像
- ログインアカウントのメールアドレスに対応する担当者名

この文書は設計仕様であり、既存シートの自動移行は行わない。

## 2. 記法と物理配置

DDL は PostgreSQL 形式の論理定義とする。
スプレッドシートで直接実行する SQL ではない。

- 1テーブル = 1シート
- 1行目 = 列名
- 2行目以降 = データ
- 列名は既存実装に合わせて camelCase とする
- シート名は設定で変更可能とする
- 主キー・外部キー・一意制約・CHECK 制約は GAS 側で検証する
- ID は不透明な文字列として扱う
- 新規 ID はアプリ側で UUID を生成する
- 行番号を ID として使用しない

### シートと設定キー

| 論理テーブル | 既定シート名 | 設定キー |
|---|---|---|
| ISSUE | ISSUE | SPREADSHEET_ISSUE_SHEET |
| COMMENT | COMMENT | SPREADSHEET_COMMENT_SHEET |
| PERSON | PERSON | SPREADSHEET_PERSON_SHEET |
| ATTACHMENT | ATTACHMENT | SPREADSHEET_ATTACHMENT_SHEET（追加予定） |

画像本体は DATA_DIR_ID が指す Google Drive フォルダ配下に保存する。
シートには画像のメタデータと Drive ファイル ID を保存する。
Base64 データ・画像バイナリ・認証トークンはシートに保存しない。

## 3. 関連

```text
PERSON 1 ─── 0..N ISSUE
                 │
                 ├── 0..N COMMENT
                 │          │
                 │          └── 0..N ATTACHMENT
                 │
                 └── 0..N ATTACHMENT
```

- ISSUE.assigneeId は任意。空なら未割当。
- COMMENT は必ず1つの ISSUE に属する。
- ATTACHMENT は必ず1つの ISSUE に属する。
- ATTACHMENT.commentId が空なら課題本文の添付画像。
- ATTACHMENT.commentId がある場合はコメントの添付画像。
- コメント添付画像も同じ課題の画像として集計できる。
- コメント添付画像の issueId は、参照するコメントの issueId と一致させる。
- 同一の画像レコードを本文・コメントの両方に重複表示しない。

## 4. 論理 DDL

```sql
CREATE TABLE "PERSON" (
    "id"    TEXT NOT NULL,
    "name"  TEXT NOT NULL,
    "email" TEXT,

    CONSTRAINT "pk_person" PRIMARY KEY ("id"),
    CONSTRAINT "uq_person_email" UNIQUE ("email"),
    CONSTRAINT "ck_person_id" CHECK (length(trim("id")) > 0),
    CONSTRAINT "ck_person_name"
        CHECK (length(trim("name")) BETWEEN 1 AND 200),
    CONSTRAINT "ck_person_email"
        CHECK (
            "email" IS NULL
            OR (
                length(trim("email")) > 0
                AND "email" = lower(trim("email"))
            )
        )
);

CREATE TABLE "ISSUE" (
    "id"          TEXT NOT NULL,
    "title"       TEXT NOT NULL,
    "description" TEXT NOT NULL DEFAULT '',
    "status"      TEXT NOT NULL DEFAULT '未着手',
    "priority"    TEXT NOT NULL DEFAULT '中',
    "assigneeId"  TEXT,
    "dueDate"     DATE,
    "createdAt"   TIMESTAMPTZ NOT NULL,
    "updatedAt"   TIMESTAMPTZ NOT NULL,
    "completedAt" TIMESTAMPTZ,

    CONSTRAINT "pk_issue" PRIMARY KEY ("id"),
    CONSTRAINT "fk_issue_assignee"
        FOREIGN KEY ("assigneeId")
        REFERENCES "PERSON" ("id")
        ON DELETE SET NULL,

    CONSTRAINT "ck_issue_id" CHECK (length(trim("id")) > 0),
    CONSTRAINT "ck_issue_title"
        CHECK (length(trim("title")) BETWEEN 1 AND 200),
    CONSTRAINT "ck_issue_description"
        CHECK (length("description") <= 20000),
    CONSTRAINT "ck_issue_status"
        CHECK ("status" IN ('未着手', '進行中', '保留', '完了')),
    CONSTRAINT "ck_issue_priority"
        CHECK ("priority" IN ('低', '中', '高')),
    CONSTRAINT "ck_issue_updated_at"
        CHECK ("updatedAt" >= "createdAt"),
    CONSTRAINT "ck_issue_completion"
        CHECK (
            ("status" = '完了' AND "completedAt" IS NOT NULL)
            OR
            ("status" <> '完了' AND "completedAt" IS NULL)
        ),
    CONSTRAINT "ck_issue_completed_at"
        CHECK (
            "completedAt" IS NULL
            OR (
                "completedAt" >= "createdAt"
                AND "completedAt" <= "updatedAt"
            )
        )
);

CREATE TABLE "COMMENT" (
    "id"        TEXT NOT NULL,
    "issueId"   TEXT NOT NULL,
    "body"      TEXT NOT NULL,
    "author"    TEXT NOT NULL,
    "createdAt" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "pk_comment" PRIMARY KEY ("id"),
    CONSTRAINT "uq_comment_id_issue" UNIQUE ("id", "issueId"),
    CONSTRAINT "fk_comment_issue"
        FOREIGN KEY ("issueId")
        REFERENCES "ISSUE" ("id")
        ON DELETE CASCADE,

    CONSTRAINT "ck_comment_id" CHECK (length(trim("id")) > 0),
    CONSTRAINT "ck_comment_body"
        CHECK (length(trim("body")) BETWEEN 1 AND 10000),
    CONSTRAINT "ck_comment_author"
        CHECK (length(trim("author")) > 0)
);

CREATE TABLE "ATTACHMENT" (
    "id"          TEXT NOT NULL,
    "issueId"     TEXT NOT NULL,
    "commentId"   TEXT,
    "driveFileId" TEXT NOT NULL,
    "fileName"    TEXT NOT NULL,
    "mimeType"    TEXT NOT NULL,
    "sizeBytes"   BIGINT NOT NULL,
    "altText"     TEXT NOT NULL DEFAULT '',
    "sortOrder"   INTEGER NOT NULL DEFAULT 0,
    "createdBy"   TEXT NOT NULL,
    "createdAt"   TIMESTAMPTZ NOT NULL,

    CONSTRAINT "pk_attachment" PRIMARY KEY ("id"),
    CONSTRAINT "uq_attachment_drive_file" UNIQUE ("driveFileId"),
    CONSTRAINT "fk_attachment_issue"
        FOREIGN KEY ("issueId")
        REFERENCES "ISSUE" ("id")
        ON DELETE CASCADE,
    CONSTRAINT "fk_attachment_comment"
        FOREIGN KEY ("commentId", "issueId")
        REFERENCES "COMMENT" ("id", "issueId")
        ON DELETE CASCADE,

    CONSTRAINT "ck_attachment_id"
        CHECK (length(trim("id")) > 0),
    CONSTRAINT "ck_attachment_drive_file"
        CHECK (length(trim("driveFileId")) > 0),
    CONSTRAINT "ck_attachment_file_name"
        CHECK (length(trim("fileName")) BETWEEN 1 AND 255),
    CONSTRAINT "ck_attachment_mime_type"
        CHECK ("mimeType" IN (
            'image/jpeg',
            'image/png',
            'image/webp',
            'image/gif'
        )),
    CONSTRAINT "ck_attachment_size"
        CHECK ("sizeBytes" > 0),
    CONSTRAINT "ck_attachment_alt_text"
        CHECK (length("altText") <= 1000),
    CONSTRAINT "ck_attachment_sort_order"
        CHECK ("sortOrder" >= 0),
    CONSTRAINT "ck_attachment_created_by"
        CHECK (length(trim("createdBy")) > 0)
);
```

添付画像の MIME タイプは初期仕様の許可リスト。
SVG 等は含めない。アップロード機能の実装時に実データも検証する。

## 5. スプレッドシートの列順

既存 GAS は列順を検証するため、以下の順序を契約とする。

### ISSUE

```text
id,title,description,status,priority,assigneeId,dueDate,createdAt,updatedAt,completedAt
```

| 列 | 内容 | 空欄 |
|---|---|---|
| id | 課題 ID | 不可 |
| title | タイトル | 不可 |
| description | 内容。UI 表記のみ「説明」から変更 | 可 |
| status | 未着手・進行中・保留・完了 | 不可 |
| priority | 低・中・高 | 不可 |
| assigneeId | PERSON.id | 可：未割当 |
| dueDate | 期限。YYYY-MM-DD | 可：期限なし |
| createdAt | 作成日時 | 不可 |
| updatedAt | 更新日時・競合検知用 | 不可 |
| completedAt | 現在の完了状態になった日時 | 完了以外は空欄 |

### COMMENT

```text
id,issueId,body,author,createdAt
```

author は投稿時点のメールアドレス。
取得できない場合は「ユーザー」とする。
PERSON に登録されていない利用者の投稿も可能とするため、外部キーにしない。

コメント本文は必須。
画像のみのコメントは現時点では対象外とする。

### PERSON

```text
id,name,email
```

email は保存時に前後の空白を除去し、小文字に正規化する。
空欄は複数許可するが、空欄以外のメールアドレスは重複させない。

ログイン情報として取得したメールアドレスと照合し、
一致した場合に name をステータスバーの表示名として使用する。
PERSON は認証・認可のためのテーブルではない。

### ATTACHMENT

```text
id,issueId,commentId,driveFileId,fileName,mimeType,sizeBytes,altText,sortOrder,createdBy,createdAt
```

| 列 | 内容 |
|---|---|
| id | 添付画像 ID |
| issueId | 所属課題 ID。必須 |
| commentId | 所属コメント ID。本文添付の場合は空欄 |
| driveFileId | Google Drive の画像ファイル ID |
| fileName | アップロード元のファイル名 |
| mimeType | 検証済み画像形式 |
| sizeBytes | ファイルサイズ。正の整数 |
| altText | 画像の代替テキスト。任意 |
| sortOrder | 同一添付先の表示順。0以上 |
| createdBy | 登録時点のメールアドレス。取得不可時は「ユーザー」 |
| createdAt | 登録日時 |

同一添付先で sortOrder が重複した場合は createdAt、id の順で並べる。
Drive の共有 URL は永続化せず、driveFileId を参照元とする。

## 6. 物理的な保存形式

| 論理型 | スプレッドシート上の形式 |
|---|---|
| TEXT | 文字列 |
| DATE | YYYY-MM-DD の文字列 |
| TIMESTAMPTZ | UTC の ISO 8601 文字列 |
| INTEGER / BIGINT | 整数の数値セル |
| NULL | 空欄 |

日時例:

```text
2026-12-04T15:00:00.000Z
```

- 日時は GAS 側で生成する。クライアントの日時を信用しない。
- dueDate は時刻・タイムゾーンを持たない日付として扱う。
- 日付セルの自動変換を避けるため DATE / TIMESTAMPTZ 列は文字列形式とする。
- 数値列は書き込み時に整数として検証する。
- ユーザー入力文字列を数式として評価させない。
- 文字列と数値を列型に応じて読み書きし、一律の文字列変換は行わない。

## 7. 完了日時の更新規則

| 保存前 | 保存後 | completedAt |
|---|---|---|
| 新規 | 完了以外 | 空欄 |
| 新規 | 完了 | 作成・更新と同じサーバー日時 |
| 完了以外 | 完了 | 今回の更新日時 |
| 完了 | 完了 | 既存値を保持 |
| 完了 | 完了以外 | 空欄に戻す |

- completedAt は「現在の完了状態になった日時」を表す。
- 完了後にタイトルや内容を変更しても completedAt は変更しない。
- 再オープン後に再完了した場合は、新しい完了日時を記録する。
- 過去の完了・再オープンの履歴は本設計では保持しない。
- completedAt をクライアントから任意指定することは許可しない。

## 8. 画面項目との対応

| 画面項目・機能 | 参照／保存先 |
|---|---|
| アプリタイトル | .env の TITLE。DB 保存対象外 |
| 課題タイトル | ISSUE.title |
| 内容 | ISSUE.description |
| ステータス | ISSUE.status |
| 優先度 | ISSUE.priority |
| 担当者 | ISSUE.assigneeId → PERSON.id / name |
| 期限・日付指定 | ISSUE.dueDate |
| Today / Tomorrow | 日付を計算して ISSUE.dueDate に保存 |
| 期限クリア | ISSUE.dueDate を空欄に更新 |
| OverDue | status <> 完了 かつ dueDate < 今日。保存しない |
| 作成・更新・完了日時 | ISSUE.createdAt / updatedAt / completedAt |
| コメント本文・投稿者・日時 | COMMENT.body / author / createdAt |
| 本文の複数画像 | ATTACHMENT。commentId が空欄 |
| コメントの複数画像 | ATTACHMENT。commentId が対象コメント ID |
| 検索 | ISSUE.title / description を対象に算出 |
| ステータス絞り込み | ISSUE.status を対象に算出 |
| ステータス別件数 | ISSUE.status を集計 |
| 完了件数・進捗率 | ISSUE.status を集計 |
| ログイン表示名 | 実行時のログイン情報と PERSON.email を照合 |
| サイドバー幅 | プロジェクト別 localStorage。DB 保存対象外 |
| モック判定・プロジェクト名 | ビルド設定。DB 保存対象外 |
| 保存中・未保存等の表示 | クライアント状態。DB 保存対象外 |

Today / Tomorrow / OverDue の日付判定は現行 UI に合わせて
ブラウザーのローカル日付を使用する。

検索条件と選択中ステータスは、現行どおりクライアントの状態として保持する。

## 9. 整合性・削除・競合

### 課題の削除

論理的には以下をまとめて削除する。

1. 所属する添付画像のメタデータ
2. 所属するコメント
3. 課題

Drive の画像本体は専用の後処理で削除する。
DB 上の削除成功と Drive 上の削除成功は別に扱う。
失敗時に再試行できるよう、削除対象の driveFileId を失わない設計を
画像機能の実装時に追加する。

### コメントの削除

コメント削除機能を実装する場合は、そのコメントの添付画像も削除対象とする。
課題本文に直接添付された画像は削除しない。

### 担当者の削除

参照中の課題の assigneeId を空欄にしてから担当者を削除する。
課題・コメント・画像は削除しない。

### 競合制御

- 課題の更新・削除は updatedAt の一致を検証する。
- 検証と書き込みは同じ ScriptLock の中で実行する。
- 内容・プロパティ・添付画像の変更時は ISSUE.updatedAt を更新する。
- コメント追加のみでは ISSUE.updatedAt を変更しない。
- コメント添付画像の登録はコメント登録処理の一部として扱う。
- 同一スプレッドシートを複数 GAS プロジェクトから同時更新する運用は対象外。

スプレッドシートと Drive にまたがるトランザクションはない。
複数行操作・アップロードの途中失敗に備える補償処理は、
画像機能の実装時に設計する。

## 10. 現行実装からの変更点

この文書だけでは次の機能は実装されない。

1. .env.example に SPREADSHEET_ATTACHMENT_SHEET = ATTACHMENT を追加する。
2. 設定の読み込み・必須検証・GAS 設定生成に添付画像シートを追加する。
3. ISSUE_HEADERS_ の末尾に completedAt を追加する。
4. 既存 ISSUE のヘッダー・データを明示的な移行処理で更新する。
5. 完了日時のサーバー側更新規則を実装する。
6. ATTACHMENT の読み書き・検証・画像アップロードを実装する。
7. Drive 操作の認可スコープと、画像閲覧・共有方式を設計する。
8. Bootstrap / Repository / モックデータに追加項目を反映する。
9. 課題削除に添付画像の削除処理を組み込む。
10. 完了日時を課題編集画面に表示する。

### 既存の完了済みデータの移行

既存データには実際の完了日時がないため、正確な値を復元できない。

- 非完了課題の completedAt は空欄とする。
- 完了済み課題は移行前にバックアップする。
- 実際の日時が確認できる場合は、その日時を設定する。
- 確認できない場合に updatedAt 等を代用するかは、移行時に明示承認する。
- 推定値を実際の完了日時として無断で設定しない。
- completedAt を持たない完了課題を残したまま、新制約の運用を開始しない。

### 追加仕様が必要な事項

- 画像1件あたりの最大サイズ、課題ごとの件数・合計容量上限
- 画像の閲覧権限と安全な配信方式
- Drive 削除失敗時の再試行記録
- アップロード成功・メタデータ保存失敗時の孤立ファイル回収
- コメント編集・削除機能の有無
- 完了履歴が必要になった場合の履歴テーブル
EOF

git diff --check -- docs/database/scheme.md

git add .
git commit -m '課題とコメントと添付画像のテーブル設計を追加'
````

````gemini-scripts/017-normalize-schema-column-names.sh
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'docs/database/scheme.md';
let source = readFileSync(path, 'utf8');

const replacements = {
  assigneeId: 'assignee_id',
  dueDate: 'due_date',
  createdAt: 'created_on',
  updatedAt: 'updated_on',
  completedAt: 'completed_on',
  issueId: 'issue_id',
  commentId: 'comment_id',
  driveFileId: 'drive_file_id',
  fileName: 'file_name',
  mimeType: 'mime_type',
  sizeBytes: 'size_bytes',
  altText: 'alt_text',
  sortOrder: 'sort_order',
  createdBy: 'created_by',

  // DDL の制約名も日時列の命名に合わせます。
  ck_issue_updated_at: 'ck_issue_updated_on',
  ck_issue_completed_at: 'ck_issue_completed_on',
};

for (const [before, after] of Object.entries(replacements)) {
  source = source.replace(
    new RegExp(`\\b${before}\\b`, 'g'),
    after,
  );
}

source = source.replace(
  '- 列名は既存実装に合わせて camelCase とする',
  `- 列名は snake_case（スネークケース）とする
- 日時列のサフィックスは _on とする（created_on / updated_on / completed_on）
- 日付のみの列は意味に合わせて命名する（due_date）
- 操作者を表す列は _by とする（created_by）`,
);

const start = '<!-- column-naming:start -->';
const end = '<!-- column-naming:end -->';

const section = `${start}
## 11. 列名とアプリケーションのプロパティ名

本設計の DDL・スプレッドシート列名には、以下の規則を適用する。

- 単語の区切りはアンダースコアとする。
- 英字は小文字とする。
- 日時は created_on / updated_on / completed_on とする。
- 期限は日付のみのため due_date とする。
- 登録者は created_by とし、日時列と区別する。

### 現行アプリとの対応

現行コードは camelCase のプロパティ名を使用している。
この設計書の変更だけでは、現行コードや実際のシートは変更されない。

| 現行アプリのプロパティ | 設計上の列名 |
|---|---|
| assigneeId | assignee_id |
| dueDate | due_date |
| createdAt | created_on |
| updatedAt | updated_on |
| completedAt（追加予定） | completed_on |
| issueId | issue_id |
| commentId（追加予定） | comment_id |
| driveFileId（追加予定） | drive_file_id |
| fileName（追加予定） | file_name |
| mimeType（追加予定） | mime_type |
| sizeBytes（追加予定） | size_bytes |
| altText（追加予定） | alt_text |
| sortOrder（追加予定） | sort_order |
| createdBy（追加予定） | created_by |

実装時は GAS の永続化境界で列名とプロパティ名を変換する。
フロントエンドの既存プロパティ名の一括変更は必須としない。

既存シートの列名変更と、GAS のヘッダー検証・読み書き処理の更新は、
バックアップを取得したうえで、対応する移行処理として実施する。
${end}`;

const startIndex = source.indexOf(start);
const endIndex = source.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('命名規則セクションの管理マーカーが不正です。');
}

source = startIndex === -1
  ? source.trimEnd() + '\n\n' + section + '\n'
  : source.slice(0, startIndex) + section + source.slice(endIndex + end.length);

// DDL 部分の列名を確認します。
const ddlBlocks = [...source.matchAll(/```sql\s*\n([\s\S]*?)```/g)];
if (ddlBlocks.length === 0) {
  throw new Error('DDL ブロックが見つかりません。変更を停止しました。');
}

for (const [, ddl] of ddlBlocks) {
  const columns = [...ddl.matchAll(
    /^\s+"([^"]+)"\s+(?:TEXT|DATE|TIMESTAMPTZ|INTEGER|BIGINT)\b/gm,
  )].map(match => match[1]);

  if (columns.length === 0) {
    throw new Error('DDL の列定義を検出できません。');
  }

  for (const column of columns) {
    if (!/^[a-z][a-z0-9]*(?:_[a-z0-9]+)*$/.test(column)) {
      throw new Error(`スネークケースではない列名があります: ${column}`);
    }
    if (column.endsWith('_at')) {
      throw new Error(`日時サフィックスが _at の列があります: ${column}`);
    }
  }
}

writeFileSync(path, source);
console.log('DDL・列順・説明をスネークケースと _on に統一しました。');
NODE

git diff --check -- docs/database/scheme.md

git add .
git commit -m 'DDLの列名をスネークケースと日時サフィックスonに統一'
````

````gemini-scripts/018-lowercase-table-names.sh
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
````

````gemini-scripts/019-add-storage-backend-config.sh
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const changes = new Map();

function edit(path, callback) {
  changes.set(path, callback(readFileSync(path, 'utf8')));
}

function replaceOne(source, target, replacement, label) {
  const count = source.split(target).length - 1;
  if (count !== 1) {
    throw new Error(`${label}: 対象が ${count} 件のため停止しました。`);
  }
  return source.replace(target, () => replacement);
}

edit('.env.example', source => {
  if (source.includes('STORAGE_BACKEND')) {
    throw new Error('STORAGE_BACKEND が設定済みです。重複適用を停止しました。');
  }

  return source.trimEnd() + `

# データ保存先：spreadsheet / cloudsql
STORAGE_BACKEND = spreadsheet

# スプレッドシート／シート名：添付画像（画像機能の実装時に使用）
SPREADSHEET_ATTACHMENT_SHEET = attachment

# Cloud SQL：postgresql / mysql
CLOUD_SQL_ENGINE =

# JDBC 接続 URL（パスワードを含めない）
CLOUD_SQL_JDBC_URL =

# DB 接続ユーザー
CLOUD_SQL_USER =

# DB パスワードを登録した GAS スクリプトプロパティのキー名
CLOUD_SQL_PASSWORD_PROPERTY = CLOUD_SQL_PASSWORD
`;
});

edit('scripts/project.mjs', source => {
  if (source.includes('const storageBackend =')) {
    throw new Error('保存先切り替えの設定処理は適用済みです。');
  }

  source = replaceOne(
    source,
    "const production = ['build', 'push'].includes(action);",
    `const storageBackend = config.STORAGE_BACKEND?.trim() || 'spreadsheet';
if (!['spreadsheet', 'cloudsql'].includes(storageBackend)) {
  throw new Error('STORAGE_BACKEND は spreadsheet / cloudsql を指定してください。');
}

config = {
  ...config,
  STORAGE_BACKEND: storageBackend,
  SPREADSHEET_ATTACHMENT_SHEET:
    config.SPREADSHEET_ATTACHMENT_SHEET?.trim() || 'attachment',
  CLOUD_SQL_PASSWORD_PROPERTY:
    config.CLOUD_SQL_PASSWORD_PROPERTY?.trim() || 'CLOUD_SQL_PASSWORD',
};

const production = ['build', 'push'].includes(action);`,
    '保存先設定の初期化',
  );

  source = replaceOne(
    source,
    "  'DATA_DIR_ID', 'GAS_SCRIPT_ID',",
    `  'DATA_DIR_ID', 'GAS_SCRIPT_ID',
  'STORAGE_BACKEND', 'SPREADSHEET_ATTACHMENT_SHEET',
  'CLOUD_SQL_ENGINE', 'CLOUD_SQL_JDBC_URL',
  'CLOUD_SQL_USER', 'CLOUD_SQL_PASSWORD_PROPERTY',`,
    '出力対象の設定キー',
  );

  source = replaceOne(
    source,
    '  const missing = fields.filter(key => !config[key]?.trim());',
    `  const commonFields = ['TITLE', 'DATA_DIR_ID', 'GAS_SCRIPT_ID'];
  const spreadsheetFields = [
    'SPREADSHEET_ID',
    'SPREADSHEET_ISSUE_SHEET',
    'SPREADSHEET_COMMENT_SHEET',
    'SPREADSHEET_PERSON_SHEET',
    'SPREADSHEET_ATTACHMENT_SHEET',
  ];
  const cloudFields = [
    'CLOUD_SQL_ENGINE',
    'CLOUD_SQL_JDBC_URL',
    'CLOUD_SQL_USER',
    'CLOUD_SQL_PASSWORD_PROPERTY',
  ];
  const requiredFields = [
    ...commonFields,
    ...(storageBackend === 'spreadsheet' ? spreadsheetFields : cloudFields),
  ];
  const missing = requiredFields.filter(key => !config[key]?.trim());`,
    '方式別の必須チェック',
  );

  source = replaceOne(
    source,
    '  if (new Set(sheets).size !== sheets.length) {',
    `  if (storageBackend === 'spreadsheet' &&
      new Set(sheets).size !== sheets.length) {`,
    'シート名の重複チェック',
  );

  source = replaceOne(
    source,
    "throw new Error('ISSUE / COMMENT / PERSON のシート名は別々にしてください。');",
    "throw new Error('issue / comment / person / attachment のシート名は別々にしてください。');",
    'シート名チェックのメッセージ',
  );

  source = replaceOne(
    source,
    '\nconst env = {',
    `
if (production && storageBackend === 'cloudsql') {
  if (!['postgresql', 'mysql'].includes(config.CLOUD_SQL_ENGINE)) {
    throw new Error('CLOUD_SQL_ENGINE は postgresql / mysql を指定してください。');
  }

  const url = config.CLOUD_SQL_JDBC_URL;
  const valid = config.CLOUD_SQL_ENGINE === 'postgresql'
    ? url.startsWith('jdbc:postgresql://')
    : url.startsWith('jdbc:mysql://') || url.startsWith('jdbc:google:mysql:');

  if (!valid) {
    throw new Error('CLOUD_SQL_ENGINE と JDBC URL の形式が一致しません。');
  }

  if (/password\\s*=/i.test(url)) {
    throw new Error('JDBC URL にパスワードを含めないでください。');
  }
}

const env = {`,
    'Cloud SQL 設定の検証',
  );

  return source;
});

edit('gas/Code.js', source => {
  if (source.includes('function getStorageBackend_()')) {
    throw new Error('GAS 側の保存先ガードは適用済みです。');
  }

  source = replaceOne(
    source,
    'function sheets_() {\n',
    `function sheets_() {
  const backend = getStorageBackend_();
  if (backend !== 'spreadsheet') {
    throw new Error(
      'STORAGE_BACKEND=cloudsql が指定されていますが、Cloud SQL アダプターは未実装です。' +
      'スプレッドシートへの読み書きは行いません。'
    );
  }
`,
    'スプレッドシートの誤アクセス防止',
  );

  return source.trimEnd() + `

function getStorageBackend_() {
  const backend = getConfig_().STORAGE_BACKEND || 'spreadsheet';
  if (['spreadsheet', 'cloudsql'].indexOf(backend) < 0) {
    throw new Error('STORAGE_BACKEND が不正です。');
  }
  return backend;
}
`;
});

for (const [path, source] of changes) writeFileSync(path, source);
console.log('保存先切り替え設定と誤アクセス防止を追加しました。');
NODE

mkdir -p docs/database

cat > docs/database/storage-backends.md <<'EOF'
# 保存先切り替え設計

## 設定

.env.<project>.local の STORAGE_BACKEND で切り替える。

- spreadsheet: Google スプレッドシート
- cloudsql: Google Cloud SQL
- 未指定: 既存互換のため spreadsheet

画像本体は両方式とも Google Drive の DATA_DIR_ID 配下に保存する。

## 共通必須設定

- TITLE
- STORAGE_BACKEND
- DATA_DIR_ID
- GAS_SCRIPT_ID

## spreadsheet の必須設定

- SPREADSHEET_ID
- SPREADSHEET_ISSUE_SHEET
- SPREADSHEET_COMMENT_SHEET
- SPREADSHEET_PERSON_SHEET
- SPREADSHEET_ATTACHMENT_SHEET

SPREADSHEET_ATTACHMENT_SHEET の未指定時は attachment。
添付画像の CRUD は画像機能の実装時に追加する。

## cloudsql の必須設定

- CLOUD_SQL_ENGINE: postgresql / mysql
- CLOUD_SQL_JDBC_URL
- CLOUD_SQL_USER
- CLOUD_SQL_PASSWORD_PROPERTY

CLOUD_SQL_PASSWORD_PROPERTY は、パスワードを保存した
GAS スクリプトプロパティのキー名。
未指定時は CLOUD_SQL_PASSWORD。

パスワードはクライアントに返さない。
JDBC URL にパスワードを埋め込まない。
スクリプトプロパティは GAS プロジェクトの編集者に対する秘匿境界ではない。
編集者権限の管理も必要。

## 接続方式

PostgreSQL:
Jdbc.getConnection(url, user, password)

MySQL:
- jdbc:google:mysql: 形式: Jdbc.getCloudSqlConnection
- jdbc:mysql:// 形式: Jdbc.getConnection

Cloud SQL インスタンスの作成・ネットワーク・接続許可・
DB ユーザー・認可スコープの設定は別途実施する。

## アダプターの方針

公開 API は保存先に依存させない。

React
  → GAS の公開 API
    → 保存先別 Repository
      → Spreadsheet / Cloud SQL

添付画像本体の操作は共通の Drive サービスに分離する。

## 現時点の実装範囲

- .env の保存先設定
- ビルド時の方式別必須チェック
- GAS 設定ファイルへの出力
- cloudsql 指定時のスプレッドシート誤アクセス防止

未実装:
- Cloud SQL Repository
- SQL マイグレーション
- DB パスワードを使用した実接続
- クラウド DB の初期化・バックアップ
- 添付画像機能
- scheme.md に合わせた既存シートの列名移行

cloudsql 指定時はエラーで停止し、spreadsheet へ自動フォールバックしない。
設定を切り替えても、データの自動移行・同期は行わない。

ローカル開発は保存先設定にかかわらずモックを使用する。
EOF

node --check scripts/project.mjs
node --check gas/Code.js
npm run typecheck
npm run build:mock

git diff --check -- .env.example scripts/project.mjs gas/Code.js docs/database/storage-backends.md

git add .
git commit -m '保存先の切り替え設定と方式別の検証を追加'
````

````gemini-scripts/020-resize-issue-right-column.sh
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync } from 'node:fs';

const source = readFileSync('src/IssueEditorModal.tsx', 'utf8');

if (!source.includes("import IssueColumnResizer from './IssueColumnResizer';")) {
  const count = source.split('<aside className="issue-modal-sub">').length - 1;
  if (count !== 1) {
    throw new Error(
      `右カラムが ${count} 件あります。ファイルは変更していません。`,
    );
  }
}
NODE

cat > src/IssueColumnResizer.tsx <<'EOF'
import { useEffect, useRef, useState } from 'react';

const MIN_WIDTH = 240;
const MAX_WIDTH = 560;
const DEFAULT_WIDTH = 280;
const STORAGE_KEY = `gas-issuedb:issue-right-width:${__PROJECT__}`;

function clamp(value: number) {
  return Math.min(MAX_WIDTH, Math.max(MIN_WIDTH, Math.round(value)));
}

function readWidth() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (raw !== null && raw.trim() !== '') {
      const value = Number(raw);
      if (Number.isFinite(value)) return clamp(value);
    }
  } catch {
    // ストレージが使えない場合も幅変更は可能にします。
  }
  return DEFAULT_WIDTH;
}

export default function IssueColumnResizer() {
  const [width, setWidth] = useState(readWidth);
  const [dragging, setDragging] = useState(false);
  const handleRef = useRef<HTMLDivElement>(null);
  const drag = useRef<{
    pointerId: number;
    startX: number;
    startWidth: number;
  } | null>(null);

  useEffect(() => {
    const container = handleRef.current?.parentElement;
    container?.style.setProperty('--issue-right-width', `${width}px`);
    try {
      localStorage.setItem(STORAGE_KEY, String(width));
    } catch {
      // 保存に失敗しても現在の画面には反映します。
    }
  }, [width]);

  useEffect(() => {
    if (!dragging) return;

    const cursor = document.body.style.cursor;
    const userSelect = document.body.style.userSelect;
    document.body.style.cursor = 'col-resize';
    document.body.style.userSelect = 'none';

    return () => {
      document.body.style.cursor = cursor;
      document.body.style.userSelect = userSelect;
    };
  }, [dragging]);

  function finish() {
    drag.current = null;
    setDragging(false);
  }

  return (
    <div
      ref={handleRef}
      className={`issue-column-resizer${dragging ? ' is-dragging' : ''}`}
      role="separator"
      aria-label="右カラムの幅"
      aria-orientation="vertical"
      aria-valuemin={MIN_WIDTH}
      aria-valuemax={MAX_WIDTH}
      aria-valuenow={width}
      aria-valuetext={`${width}ピクセル`}
      tabIndex={0}
      onPointerDown={event => {
        if (!event.isPrimary || event.button !== 0) return;

        event.preventDefault();
        event.currentTarget.focus();
        event.currentTarget.setPointerCapture(event.pointerId);

        const rightColumn = event.currentTarget.nextElementSibling;
        const actualWidth = rightColumn?.getBoundingClientRect().width ?? width;

        drag.current = {
          pointerId: event.pointerId,
          startX: event.clientX,
          startWidth: actualWidth,
        };
        setDragging(true);
      }}
      onPointerMove={event => {
        const current = drag.current;
        if (!current || current.pointerId !== event.pointerId) return;

        setWidth(clamp(
          current.startWidth + current.startX - event.clientX,
        ));
      }}
      onPointerUp={event => {
        if (drag.current?.pointerId !== event.pointerId) return;

        const element = event.currentTarget;
        finish();
        if (element.hasPointerCapture(event.pointerId)) {
          element.releasePointerCapture(event.pointerId);
        }
      }}
      onPointerCancel={finish}
      onLostPointerCapture={finish}
      onKeyDown={event => {
        const step = event.shiftKey ? 30 : 10;

        if (event.key === 'ArrowLeft') {
          event.preventDefault();
          setWidth(current => clamp(current + step));
        } else if (event.key === 'ArrowRight') {
          event.preventDefault();
          setWidth(current => clamp(current - step));
        } else if (event.key === 'Home') {
          event.preventDefault();
          setWidth(MIN_WIDTH);
        } else if (event.key === 'End') {
          event.preventDefault();
          setWidth(MAX_WIDTH);
        }
      }}
    />
  );
}
EOF

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/IssueEditorModal.tsx';
let source = readFileSync(path, 'utf8');
const importLine = "import IssueColumnResizer from './IssueColumnResizer';";

if (!source.includes(importLine)) {
  source = `${importLine}\n${source}`;
}

if (!source.includes('<IssueColumnResizer />')) {
  const target = '<aside className="issue-modal-sub">';
  const count = source.split(target).length - 1;

  if (count !== 1) {
    throw new Error('境界線の挿入位置を一意に特定できません。');
  }

  source = source.replace(
    target,
    '<IssueColumnResizer />\n\n        ' + target,
  );
}

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
  for (const diagnostic of parsed.parseDiagnostics) {
    console.error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
  }
  throw new Error('構文エラーを検出したため、モーダルは変更していません。');
}

const cssPath = 'src/style.css';
let css = readFileSync(cssPath, 'utf8');
const start = '/* issue-column-resize:start */';
const end = '/* issue-column-resize:end */';

const block = `${start}
.issue-modal-body {
  grid-template-columns:
    minmax(0, 1fr)
    5px
    min(var(--issue-right-width, 280px), 55vw);
}
.issue-modal-sub {
  border-left: 0;
}
.issue-column-resizer {
  position: relative;
  z-index: 1;
  min-width: 0;
  align-self: stretch;
  background: #353539;
  cursor: col-resize;
  touch-action: none;
  user-select: none;
}
.issue-column-resizer::after {
  content: "";
  position: absolute;
  inset: 0 1px;
  background: transparent;
  transition: background-color 120ms ease;
}
.issue-column-resizer:hover::after,
.issue-column-resizer:focus-visible::after,
.issue-column-resizer.is-dragging::after {
  background: #38bdf8;
}
.issue-column-resizer:focus-visible {
  outline: 1px solid #7dd3fc;
  outline-offset: -1px;
}
@media (max-width: 680px) {
  .issue-column-resizer {
    display: none;
  }
  .issue-modal-sub {
    border-top: 1px solid #3c3c3c;
  }
}
${end}`;

const startIndex = css.indexOf(start);
const endIndex = css.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('右カラム用 CSS の管理マーカーが不正です。');
}

css = startIndex === -1
  ? css.trimEnd() + '\n\n' + block + '\n'
  : css.slice(0, startIndex) + block + css.slice(endIndex + end.length);

writeFileSync(path, source);
writeFileSync(cssPath, css);
console.log('右カラムのドラッグ幅変更と保存を追加しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '課題編集の右カラム幅をドラッグ変更し保存'
````

````gemini-scripts/021-add-comment-author-header.sh
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/IssueEditorModal.tsx';
let source = readFileSync(path, 'utf8');

if (!source.includes('function getCommentAuthor(')) {
  const anchor = 'export default function IssueEditorModal(';
  if (source.split(anchor).length - 1 !== 1) {
    throw new Error('投稿者名の解決処理を追加する位置が見つかりません。');
  }

  source = source.replace(
    anchor,
    `function getCommentAuthor(author: string, persons: Person[]) {
  const normalized = author.trim().toLowerCase();
  const person = normalized
    ? persons.find(item => item.email.trim().toLowerCase() === normalized)
    : undefined;

  return person?.name.trim() || author.trim() || 'ユーザー';
}

${anchor}`,
  );
}

if (!source.includes('className="comment-header"')) {
  const pattern = /<div className="mb-2 flex flex-wrap gap-3 text-xs text-zinc-500">\s*<span className="text-zinc-300">\{item\.author\}<\/span>\s*<time>\{formatDate\(item\.createdAt\)\}<\/time>\s*<\/div>/g;
  const matches = [...source.matchAll(pattern)];

  if (matches.length !== 1) {
    throw new Error(
      `コメントヘッダーが ${matches.length} 件あります。ファイルは変更していません。`,
    );
  }

  source = source.replace(pattern, () => `<div className="comment-header">
                    <time dateTime={item.createdAt}>
                      {formatDate(item.createdAt)}
                    </time>
                    <span>
                      wrote by{' '}
                      <span className="comment-author">
                        {getCommentAuthor(item.author, props.persons)}
                      </span>
                    </span>
                  </div>`);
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

const cssPath = 'src/style.css';
let css = readFileSync(cssPath, 'utf8');

const start = '/* comment-author-header:start */';
const end = '/* comment-author-header:end */';

const block = `${start}
.comment-header {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  column-gap: 8px;
  row-gap: 3px;
  margin-bottom: 10px;
  color: #92929c;
  font-size: 11px;
  line-height: 1.6;
  overflow-wrap: anywhere;
}
.comment-header time {
  font-variant-numeric: tabular-nums;
}
.comment-author {
  color: #d4d4d8;
  font-weight: 500;
}
${end}`;

const startIndex = css.indexOf(start);
const endIndex = css.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('コメントヘッダー用 CSS の管理マーカーが不正です。');
}

css = startIndex === -1
  ? css.trimEnd() + '\n\n' + block + '\n'
  : css.slice(0, startIndex) + block + css.slice(endIndex + end.length);

writeFileSync(path, source);
writeFileSync(cssPath, css);
console.log('コメントに「日時 wrote by 投稿者名」を表示するよう変更しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m 'コメントヘッダーに投稿日時とアカウント名を表示'
````

````gemini-scripts/022-add-monaco-markdown-editor.sh
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync } from 'node:fs';

const source = readFileSync('src/IssueEditorModal.tsx', 'utf8');
if (source.includes("import MarkdownContentEditor from './MarkdownContentEditor';")) {
  throw new Error('Monaco Editor は適用済みです。');
}

const pattern = /<label className="field">\s*内容\s*<textarea[\s\S]*?\/>\s*<\/label>/g;
if ([...source.matchAll(pattern)].length !== 1) {
  throw new Error('内容欄を一意に特定できません。ファイルは変更していません。');
}
NODE

npm install 'monaco-editor@^0.52.2' 'prettier@^3.0.0'

cat > src/monaco.ts <<'EOF'
import * as monaco from 'monaco-editor/esm/vs/editor/editor.api';
import EditorWorker from 'monaco-editor/esm/vs/editor/editor.worker?worker&inline';
import 'monaco-editor/esm/vs/basic-languages/markdown/markdown.contribution';

const environment = globalThis as typeof globalThis & {
  MonacoEnvironment?: monaco.Environment;
};

environment.MonacoEnvironment = {
  ...environment.MonacoEnvironment,
  getWorker() {
    return new EditorWorker();
  },
};

export { monaco };
EOF

cat > src/formatMarkdown.ts <<'EOF'
import { format } from 'prettier/standalone';
import * as markdown from 'prettier/plugins/markdown';

export function formatMarkdown(value: string): Promise<string> {
  return format(value, {
    parser: 'markdown',
    plugins: [markdown],
    proseWrap: 'preserve',
    embeddedLanguageFormatting: 'off',
    endOfLine: 'lf',
    tabWidth: 2,
    printWidth: 100,
  });
}
EOF

cat > src/MarkdownContentEditor.tsx <<'EOF'
import { useEffect, useId, useRef, useState } from 'react';
import { LoaderCircle, RefreshCw } from 'lucide-react';
import { monaco } from './monaco';
import { formatMarkdown } from './formatMarkdown';

interface Props {
  value: string;
  disabled?: boolean;
  onChange(value: string): void;
}

export default function MarkdownContentEditor({
  value, disabled = false, onChange,
}: Props) {
  const labelId = useId();
  const hostRef = useRef<HTMLDivElement>(null);
  const editorRef = useRef<monaco.editor.IStandaloneCodeEditor | null>(null);
  const onChangeRef = useRef(onChange);
  const disabledRef = useRef(disabled);
  const initialValueRef = useRef(value);
  const externalUpdate = useRef(false);
  const formattingRef = useRef(false);
  const [formatting, setFormatting] = useState(false);
  const [error, setError] = useState('');

  onChangeRef.current = onChange;
  disabledRef.current = disabled;

  useEffect(() => {
    const host = hostRef.current;
    if (!host) return;

    const model = monaco.editor.createModel(
      initialValueRef.current,
      'markdown',
    );

    const editor = monaco.editor.create(host, {
      model,
      theme: 'vs-dark',
      ariaLabel: '内容（Markdown）',
      automaticLayout: true,
      wordWrap: 'on',
      wrappingIndent: 'same',
      minimap: { enabled: false },
      fontSize: 13,
      lineHeight: 22,
      tabSize: 2,
      insertSpaces: true,
      lineNumbers: 'on',
      scrollBeyondLastLine: false,
      renderWhitespace: 'selection',
      folding: true,
      padding: { top: 12, bottom: 12 },
      readOnly: disabledRef.current,
      fixedOverflowWidgets: true,
      accessibilitySupport: 'auto',
    });

    editorRef.current = editor;

    const subscription = editor.onDidChangeModelContent(() => {
      if (!externalUpdate.current) {
        setError('');
        onChangeRef.current(editor.getValue());
      }
    });

    return () => {
      editorRef.current = null;
      subscription.dispose();
      editor.dispose();
      model.dispose();
    };
  }, []);

  useEffect(() => {
    const editor = editorRef.current;
    if (!editor || editor.getValue() === value) return;

    externalUpdate.current = true;
    try {
      editor.setValue(value);
    } finally {
      externalUpdate.current = false;
    }
  }, [value]);

  useEffect(() => {
    editorRef.current?.updateOptions({
      readOnly: disabled || formatting,
    });
  }, [disabled, formatting]);

  async function autoFormat() {
    const editor = editorRef.current;
    const model = editor?.getModel();

    if (!editor || !model || disabledRef.current || formattingRef.current) return;

    const version = model.getVersionId();
    const before = model.getValue();

    formattingRef.current = true;
    setFormatting(true);
    setError('');
    editor.updateOptions({ readOnly: true });

    try {
      const formatted = await formatMarkdown(before);

      if (editorRef.current !== editor || model.isDisposed()) return;
      if (disabledRef.current) return;

      if (model.getVersionId() !== version) {
        setError('内容が変更されたため整形を中止しました。もう一度実行してください。');
        return;
      }

      if (formatted.length > 20000) {
        setError('整形後の内容が20,000文字を超えるため、整形を中止しました。');
        return;
      }

      if (formatted !== before) {
        const viewState = editor.saveViewState();
        editor.pushUndoStop();
        editor.executeEdits('markdown-auto-format', [{
          range: model.getFullModelRange(),
          text: formatted,
          forceMoveMarkers: true,
        }]);
        editor.pushUndoStop();

        if (viewState) editor.restoreViewState(viewState);
      }

      editor.focus();
    } catch (e) {
      if (editorRef.current === editor) {
        setError(e instanceof Error ? e.message : 'Markdown の整形に失敗しました。');
      }
    } finally {
      formattingRef.current = false;
      if (editorRef.current === editor) {
        editor.updateOptions({ readOnly: disabledRef.current });
        setFormatting(false);
      }
    }
  }

  return (
    <section className="markdown-content-field" aria-labelledby={labelId}>
      <div className="markdown-content-heading">
        <span id={labelId}>内容</span>
        <button
          type="button"
          className="markdown-format-button"
          aria-label="内容のMarkdownを自動整形"
          title="Markdownを整形（表の列幅も調整）"
          disabled={disabled || formatting}
          onClick={() => void autoFormat()}
        >
          {formatting
            ? <LoaderCircle size={15} className="animate-spin" />
            : <RefreshCw size={15} />}
        </button>
        <span className="markdown-language-label">Markdown</span>
      </div>

      <div className="markdown-editor-frame" aria-busy={formatting}>
        <div ref={hostRef} className="markdown-editor-host" />
      </div>

      <div className="markdown-content-footer">
        <span>更新アイコンで表・Markdownを整形</span>
        <span className={value.length > 20000 ? 'text-red-300' : ''}>
          {value.length.toLocaleString()} / 20,000
        </span>
      </div>

      {value.length > 20000 && (
        <p className="markdown-format-error" role="alert">
          内容が保存上限の20,000文字を超えています。
        </p>
      )}

      {error && <p className="markdown-format-error" role="alert">{error}</p>}
    </section>
  );
}
EOF

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/IssueEditorModal.tsx';
let source = readFileSync(path, 'utf8');

const pattern = /<label className="field">\s*内容\s*<textarea[\s\S]*?\/>\s*<\/label>/g;
const matches = [...source.matchAll(pattern)];

if (matches.length !== 1) {
  throw new Error('内容欄の構造が想定と異なります。モーダルは変更していません。');
}

source = source.replace(pattern, () => `<MarkdownContentEditor
            value={draft.description}
            disabled={busy}
            onChange={value => props.onChange({ description: value })}
          />`);

source = "import MarkdownContentEditor from './MarkdownContentEditor';\n" + source;

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
  for (const diagnostic of parsed.parseDiagnostics) {
    console.error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
  }
  throw new Error('構文エラーを検出したため、モーダルは変更していません。');
}

writeFileSync(path, source);
NODE

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'src/style.css';
const source = readFileSync(path, 'utf8');
const marker = '/* monaco-markdown-content:v1 */';

if (source.includes(marker)) {
  throw new Error('Monaco 用 CSS は適用済みです。');
}

writeFileSync(path, source.trimEnd() + `

${marker}
.markdown-content-field {
  min-width: 0;
}
.markdown-content-heading {
  display: flex;
  align-items: center;
  gap: 7px;
  min-height: 28px;
  margin-bottom: 8px;
  color: #aaa;
  font-size: 12px;
}
.markdown-format-button {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 27px;
  height: 27px;
  border: 1px solid transparent;
  border-radius: 4px;
  background: transparent;
  color: #aaa;
}
.markdown-format-button:hover:not(:disabled) {
  border-color: #475569;
  background: #293744;
  color: #7dd3fc;
}
.markdown-language-label {
  margin-left: auto;
  color: #777;
  font-size: 10px;
}
.markdown-editor-frame {
  position: relative;
  height: clamp(300px, 48dvh, 720px);
  min-height: 220px;
  overflow: hidden;
  resize: vertical;
  border: 1px solid #454545;
  border-radius: 4px;
  background: #1e1e1e;
}
.markdown-editor-frame:focus-within {
  border-color: #38bdf8;
}
.markdown-editor-host {
  position: absolute;
  inset: 0;
}
.markdown-content-footer {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 5px 12px;
  margin-top: 7px;
  color: #777;
  font-size: 10px;
}
.markdown-format-error {
  margin-top: 8px;
  color: #ffb6b6;
  font-size: 12px;
  white-space: pre-wrap;
  overflow-wrap: anywhere;
}
`);
NODE

node --input-type=module <<'NODE'
import assert from 'node:assert/strict';
import { format } from 'prettier/standalone';
import * as markdown from 'prettier/plugins/markdown';

const options = {
  parser: 'markdown',
  plugins: [markdown],
  proseWrap: 'preserve',
  embeddedLanguageFormatting: 'off',
  endOfLine: 'lf',
  tabWidth: 2,
  printWidth: 100,
};

const input = '| Name | Value |\n|---|---|\n| A | 12345 |\n| Long name | 1 |\n';
const result = await format(input, options);
assert.notEqual(result, input);
assert.ok(result.includes('Long name'));
assert.equal(await format(result, options), result);

const code = '```js\nconst x={a:1}\n```\n';
assert.equal(await format(code, options), code);

console.log('Markdown の表整形・再整形の安定性・コードブロック保持を確認しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '内容欄にMonacoとMarkdownの表整形機能を追加'
````

````gemini-scripts/023-fix-markdown-table-alignment.sh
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
````

````gemini-scripts/024-show-issue-comment-count.sh
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/App.tsx';
let source = readFileSync(path, 'utf8');

if (source.includes('const commentCounts =')) {
  throw new Error('コメント数の表示は適用済みです。');
}

function replaceOne(target, replacement, label) {
  const count = source.split(target).length - 1;
  if (count !== 1) {
    throw new Error(
      `${label}: 対象が ${count} 件のため停止しました。ファイルは変更していません。`,
    );
  }
  source = source.replace(target, () => replacement);
}

replaceOne(
  '  const filtered = data.issues.filter(issue =>',
  `  const commentCounts = new Map<string, number>();
  for (const item of data.comments) {
    commentCounts.set(
      item.issueId,
      (commentCounts.get(item.issueId) || 0) + 1,
    );
  }

  const filtered = data.issues.filter(issue =>`,
  'コメント数の集計',
);

replaceOne(
  '<th>担当者</th><th>期限</th>',
  '<th>担当者</th><th>期限</th><th className="issue-comments-column">コメント</th>',
  'コメント列のヘッダー',
);

replaceOne(
  "<td>{issue.dueDate || '—'}</td>",
  `<td>{issue.dueDate || '—'}</td>
                            <td className="issue-comments-column">
                              <span
                                className={\`issue-comment-count\${commentCounts.get(issue.id) ? ' has-comments' : ''}\`}
                                aria-label={\`コメント \${commentCounts.get(issue.id) || 0} 件\`}
                                title={\`コメント \${commentCounts.get(issue.id) || 0} 件\`}
                              >
                                <MessageSquare size={16} aria-hidden="true" />
                                <span className="issue-comment-count-badge" aria-hidden="true">
                                  {commentCounts.get(issue.id) || 0}
                                </span>
                              </span>
                            </td>`,
  'コメント数のセル',
);

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
  for (const diagnostic of parsed.parseDiagnostics) {
    console.error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
  }
  throw new Error('構文エラーを検出したため変更していません。');
}

const cssPath = 'src/style.css';
let css = readFileSync(cssPath, 'utf8');

const start = '/* issue-comment-count:start */';
const end = '/* issue-comment-count:end */';

const block = `${start}
.issue-comments-column {
  width: 100px;
  white-space: nowrap;
}
.issue-comment-count {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  color: #777780;
  vertical-align: middle;
}
.issue-comment-count-badge {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-width: 23px;
  height: 20px;
  padding: 0 6px;
  border: 1px solid #44444b;
  border-radius: 999px;
  background: #2b2b30;
  color: #9999a3;
  font-size: 11px;
  line-height: 1;
  font-variant-numeric: tabular-nums;
}
.issue-comment-count.has-comments {
  color: #7dd3fc;
}
.issue-comment-count.has-comments .issue-comment-count-badge {
  border-color: #356582;
  background: #203d50;
  color: #bae6fd;
}
${end}`;

const startIndex = css.indexOf(start);
const endIndex = css.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('コメント数用 CSS の管理マーカーが不正です。');
}

css = startIndex === -1
  ? css.trimEnd() + '\n\n' + block + '\n'
  : css.slice(0, startIndex) + block + css.slice(endIndex + end.length);

writeFileSync(path, source);
writeFileSync(cssPath, css);
console.log('課題リストにコメントアイコンと件数バッジを追加しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '課題リストにコメント数のバッジを表示'
````

````gemini-scripts/shell.sh
mkdir -p gemini-scripts

cat > gemini-scripts/024-show-issue-comment-count.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/App.tsx';
let source = readFileSync(path, 'utf8');

if (source.includes('const commentCounts =')) {
  throw new Error('コメント数の表示は適用済みです。');
}

function replaceOne(target, replacement, label) {
  const count = source.split(target).length - 1;
  if (count !== 1) {
    throw new Error(
      `${label}: 対象が ${count} 件のため停止しました。ファイルは変更していません。`,
    );
  }
  source = source.replace(target, () => replacement);
}

replaceOne(
  '  const filtered = data.issues.filter(issue =>',
  `  const commentCounts = new Map<string, number>();
  for (const item of data.comments) {
    commentCounts.set(
      item.issueId,
      (commentCounts.get(item.issueId) || 0) + 1,
    );
  }

  const filtered = data.issues.filter(issue =>`,
  'コメント数の集計',
);

replaceOne(
  '<th>担当者</th><th>期限</th>',
  '<th>担当者</th><th>期限</th><th className="issue-comments-column">コメント</th>',
  'コメント列のヘッダー',
);

replaceOne(
  "<td>{issue.dueDate || '—'}</td>",
  `<td>{issue.dueDate || '—'}</td>
                            <td className="issue-comments-column">
                              <span
                                className={\`issue-comment-count\${commentCounts.get(issue.id) ? ' has-comments' : ''}\`}
                                aria-label={\`コメント \${commentCounts.get(issue.id) || 0} 件\`}
                                title={\`コメント \${commentCounts.get(issue.id) || 0} 件\`}
                              >
                                <MessageSquare size={16} aria-hidden="true" />
                                <span className="issue-comment-count-badge" aria-hidden="true">
                                  {commentCounts.get(issue.id) || 0}
                                </span>
                              </span>
                            </td>`,
  'コメント数のセル',
);

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
  for (const diagnostic of parsed.parseDiagnostics) {
    console.error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
  }
  throw new Error('構文エラーを検出したため変更していません。');
}

const cssPath = 'src/style.css';
let css = readFileSync(cssPath, 'utf8');

const start = '/* issue-comment-count:start */';
const end = '/* issue-comment-count:end */';

const block = `${start}
.issue-comments-column {
  width: 100px;
  white-space: nowrap;
}
.issue-comment-count {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  color: #777780;
  vertical-align: middle;
}
.issue-comment-count-badge {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-width: 23px;
  height: 20px;
  padding: 0 6px;
  border: 1px solid #44444b;
  border-radius: 999px;
  background: #2b2b30;
  color: #9999a3;
  font-size: 11px;
  line-height: 1;
  font-variant-numeric: tabular-nums;
}
.issue-comment-count.has-comments {
  color: #7dd3fc;
}
.issue-comment-count.has-comments .issue-comment-count-badge {
  border-color: #356582;
  background: #203d50;
  color: #bae6fd;
}
${end}`;

const startIndex = css.indexOf(start);
const endIndex = css.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('コメント数用 CSS の管理マーカーが不正です。');
}

css = startIndex === -1
  ? css.trimEnd() + '\n\n' + block + '\n'
  : css.slice(0, startIndex) + block + css.slice(endIndex + end.length);

writeFileSync(path, source);
writeFileSync(cssPath, css);
console.log('課題リストにコメントアイコンと件数バッジを追加しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '課題リストにコメント数のバッジを表示'
SCRIPT

chmod +x gemini-scripts/024-show-issue-comment-count.sh
zsh gemini-scripts/024-show-issue-comment-count.sh
````

````docs/database/scheme.md
# スプレッドシート・データベース設計

## 1. 目的と適用範囲

トップ画面・課題編集画面で使用する永続データを定義する。

- 課題の一覧・検索・ステータス絞り込み
- タイトル・内容・ステータス・優先度・担当者・期限
- 作成日時・更新日時・完了日時
- 1課題に対する複数コメント
- 1課題に対する複数添付画像
- コメントに対する複数添付画像
- ログインアカウントのメールアドレスに対応する担当者名

この文書は設計仕様であり、既存シートの自動移行は行わない。

## 2. 記法と物理配置

DDL は PostgreSQL 形式の論理定義とする。
スプレッドシートで直接実行する SQL ではない。

- 1テーブル = 1シート
- テーブル名・既定シート名は小文字の snake_case とする
- 1行目 = 列名
- 2行目以降 = データ
- 列名は snake_case（スネークケース）とする
- 日時列のサフィックスは _on とする（created_on / updated_on / completed_on）
- 日付のみの列は意味に合わせて命名する（due_date）
- 操作者を表す列は _by とする（created_by）
- シート名は設定で変更可能とする
- 主キー・外部キー・一意制約・CHECK 制約は GAS 側で検証する
- ID は不透明な文字列として扱う
- 新規 ID はアプリ側で UUID を生成する
- 行番号を ID として使用しない

### シートと設定キー

| 論理テーブル | 既定シート名 | 設定キー                                 |
|--------------|--------------|------------------------------------------|
| issue        | issue        | SPREADSHEET_ISSUE_SHEET                  |
| comment      | comment      | SPREADSHEET_COMMENT_SHEET                |
| person       | person       | SPREADSHEET_PERSON_SHEET                 |
| attachment   | attachment   | SPREADSHEET_ATTACHMENT_SHEET（追加予定） |

画像本体は DATA_DIR_ID が指す Google Drive フォルダ配下に保存する。
シートには画像のメタデータと Drive ファイル ID を保存する。
Base64 データ・画像バイナリ・認証トークンはシートに保存しない。

## 3. 関連

```text
person 1 ─── 0..N issue
                 │
                 ├── 0..N comment
                 │          │
                 │          └── 0..N attachment
                 │
                 └── 0..N attachment
```

- issue.assignee_id は任意。空なら未割当。
- comment は必ず1つの issue に属する。
- attachment は必ず1つの issue に属する。
- attachment.comment_id が空なら課題本文の添付画像。
- attachment.comment_id がある場合はコメントの添付画像。
- コメント添付画像も同じ課題の画像として集計できる。
- コメント添付画像の issue_id は、参照するコメントの issue_id と一致させる。
- 同一の画像レコードを本文・コメントの両方に重複表示しない。

## 4. 論理 DDL

```sql
CREATE TABLE "person" (
    "id"    TEXT NOT NULL,
    "name"  TEXT NOT NULL,
    "email" TEXT,

    CONSTRAINT "pk_person" PRIMARY KEY ("id"),
    CONSTRAINT "uq_person_email" UNIQUE ("email"),
    CONSTRAINT "ck_person_id" CHECK (length(trim("id")) > 0),
    CONSTRAINT "ck_person_name"
        CHECK (length(trim("name")) BETWEEN 1 AND 200),
    CONSTRAINT "ck_person_email"
        CHECK (
            "email" IS NULL
            OR (
                length(trim("email")) > 0
                AND "email" = lower(trim("email"))
            )
        )
);

CREATE TABLE "issue" (
    "id"          TEXT NOT NULL,
    "title"       TEXT NOT NULL,
    "description" TEXT NOT NULL DEFAULT '',
    "status"      TEXT NOT NULL DEFAULT '未着手',
    "priority"    TEXT NOT NULL DEFAULT '中',
    "assignee_id"  TEXT,
    "due_date"     DATE,
    "created_on"   TIMESTAMPTZ NOT NULL,
    "updated_on"   TIMESTAMPTZ NOT NULL,
    "completed_on" TIMESTAMPTZ,

    CONSTRAINT "pk_issue" PRIMARY KEY ("id"),
    CONSTRAINT "fk_issue_assignee"
        FOREIGN KEY ("assignee_id")
        REFERENCES "person" ("id")
        ON DELETE SET NULL,

    CONSTRAINT "ck_issue_id" CHECK (length(trim("id")) > 0),
    CONSTRAINT "ck_issue_title"
        CHECK (length(trim("title")) BETWEEN 1 AND 200),
    CONSTRAINT "ck_issue_description"
        CHECK (length("description") <= 20000),
    CONSTRAINT "ck_issue_status"
        CHECK ("status" IN ('未着手', '進行中', '保留', '完了')),
    CONSTRAINT "ck_issue_priority"
        CHECK ("priority" IN ('低', '中', '高')),
    CONSTRAINT "ck_issue_updated_on"
        CHECK ("updated_on" >= "created_on"),
    CONSTRAINT "ck_issue_completion"
        CHECK (
            ("status" = '完了' AND "completed_on" IS NOT NULL)
            OR
            ("status" <> '完了' AND "completed_on" IS NULL)
        ),
    CONSTRAINT "ck_issue_completed_on"
        CHECK (
            "completed_on" IS NULL
            OR (
                "completed_on" >= "created_on"
                AND "completed_on" <= "updated_on"
            )
        )
);

CREATE TABLE "comment" (
    "id"        TEXT NOT NULL,
    "issue_id"   TEXT NOT NULL,
    "body"      TEXT NOT NULL,
    "author"    TEXT NOT NULL,
    "created_on" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "pk_comment" PRIMARY KEY ("id"),
    CONSTRAINT "uq_comment_id_issue" UNIQUE ("id", "issue_id"),
    CONSTRAINT "fk_comment_issue"
        FOREIGN KEY ("issue_id")
        REFERENCES "issue" ("id")
        ON DELETE CASCADE,

    CONSTRAINT "ck_comment_id" CHECK (length(trim("id")) > 0),
    CONSTRAINT "ck_comment_body"
        CHECK (length(trim("body")) BETWEEN 1 AND 10000),
    CONSTRAINT "ck_comment_author"
        CHECK (length(trim("author")) > 0)
);

CREATE TABLE "attachment" (
    "id"          TEXT NOT NULL,
    "issue_id"     TEXT NOT NULL,
    "comment_id"   TEXT,
    "drive_file_id" TEXT NOT NULL,
    "file_name"    TEXT NOT NULL,
    "mime_type"    TEXT NOT NULL,
    "size_bytes"   BIGINT NOT NULL,
    "alt_text"     TEXT NOT NULL DEFAULT '',
    "sort_order"   INTEGER NOT NULL DEFAULT 0,
    "created_by"   TEXT NOT NULL,
    "created_on"   TIMESTAMPTZ NOT NULL,

    CONSTRAINT "pk_attachment" PRIMARY KEY ("id"),
    CONSTRAINT "uq_attachment_drive_file" UNIQUE ("drive_file_id"),
    CONSTRAINT "fk_attachment_issue"
        FOREIGN KEY ("issue_id")
        REFERENCES "issue" ("id")
        ON DELETE CASCADE,
    CONSTRAINT "fk_attachment_comment"
        FOREIGN KEY ("comment_id", "issue_id")
        REFERENCES "comment" ("id", "issue_id")
        ON DELETE CASCADE,

    CONSTRAINT "ck_attachment_id"
        CHECK (length(trim("id")) > 0),
    CONSTRAINT "ck_attachment_drive_file"
        CHECK (length(trim("drive_file_id")) > 0),
    CONSTRAINT "ck_attachment_file_name"
        CHECK (length(trim("file_name")) BETWEEN 1 AND 255),
    CONSTRAINT "ck_attachment_mime_type"
        CHECK ("mime_type" IN (
            'image/jpeg',
            'image/png',
            'image/webp',
            'image/gif'
        )),
    CONSTRAINT "ck_attachment_size"
        CHECK ("size_bytes" > 0),
    CONSTRAINT "ck_attachment_alt_text"
        CHECK (length("alt_text") <= 1000),
    CONSTRAINT "ck_attachment_sort_order"
        CHECK ("sort_order" >= 0),
    CONSTRAINT "ck_attachment_created_by"
        CHECK (length(trim("created_by")) > 0)
);
```

添付画像の MIME タイプは初期仕様の許可リスト。
SVG 等は含めない。アップロード機能の実装時に実データも検証する。

## 5. スプレッドシートの列順

既存 GAS は列順を検証するため、以下の順序を契約とする。

### issue

```text
id,title,description,status,priority,assignee_id,due_date,created_on,updated_on,completed_on
```

| 列           | 内容                              | 空欄           |
|--------------|-----------------------------------|----------------|
| id           | 課題 ID                           | 不可           |
| title        | タイトル                          | 不可           |
| description  | 内容。UI 表記のみ「説明」から変更 | 可             |
| status       | 未着手・進行中・保留・完了        | 不可           |
| priority     | 低・中・高                        | 不可           |
| assignee_id  | person.id                         | 可：未割当     |
| due_date     | 期限。YYYY-MM-DD                  | 可：期限なし   |
| created_on   | 作成日時                          | 不可           |
| updated_on   | 更新日時・競合検知用              | 不可           |
| completed_on | 現在の完了状態になった日時        | 完了以外は空欄 |

### comment

```text
id,issue_id,body,author,created_on
```

author は投稿時点のメールアドレス。
取得できない場合は「ユーザー」とする。
person に登録されていない利用者の投稿も可能とするため、外部キーにしない。

コメント本文は必須。
画像のみのコメントは現時点では対象外とする。

### person

```text
id,name,email
```

email は保存時に前後の空白を除去し、小文字に正規化する。
空欄は複数許可するが、空欄以外のメールアドレスは重複させない。

ログイン情報として取得したメールアドレスと照合し、
一致した場合に name をステータスバーの表示名として使用する。
person は認証・認可のためのテーブルではない。

### attachment

```text
id,issue_id,comment_id,drive_file_id,file_name,mime_type,size_bytes,alt_text,sort_order,created_by,created_on
```

| 列            | 内容                                               |
|---------------|----------------------------------------------------|
| id            | 添付画像 ID                                        |
| issue_id      | 所属課題 ID。必須                                  |
| comment_id    | 所属コメント ID。本文添付の場合は空欄              |
| drive_file_id | Google Drive の画像ファイル ID                     |
| file_name     | アップロード元のファイル名                         |
| mime_type     | 検証済み画像形式                                   |
| size_bytes    | ファイルサイズ。正の整数                           |
| alt_text      | 画像の代替テキスト。任意                           |
| sort_order    | 同一添付先の表示順。0以上                          |
| created_by    | 登録時点のメールアドレス。取得不可時は「ユーザー」 |
| created_on    | 登録日時                                           |

同一添付先で sort_order が重複した場合は created_on、id の順で並べる。
Drive の共有 URL は永続化せず、drive_file_id を参照元とする。

## 6. 物理的な保存形式

| 論理型           | スプレッドシート上の形式 |
|------------------|--------------------------|
| TEXT             | 文字列                   |
| DATE             | YYYY-MM-DD の文字列      |
| TIMESTAMPTZ      | UTC の ISO 8601 文字列   |
| INTEGER / BIGINT | 整数の数値セル           |
| NULL             | 空欄                     |

日時例:

```text
2026-12-04T15:00:00.000Z
```

- 日時は GAS 側で生成する。クライアントの日時を信用しない。
- due_date は時刻・タイムゾーンを持たない日付として扱う。
- 日付セルの自動変換を避けるため DATE / TIMESTAMPTZ 列は文字列形式とする。
- 数値列は書き込み時に整数として検証する。
- ユーザー入力文字列を数式として評価させない。
- 文字列と数値を列型に応じて読み書きし、一律の文字列変換は行わない。

## 7. 完了日時の更新規則

| 保存前   | 保存後   | completed_on                 |
|----------|----------|------------------------------|
| 新規     | 完了以外 | 空欄                         |
| 新規     | 完了     | 作成・更新と同じサーバー日時 |
| 完了以外 | 完了     | 今回の更新日時               |
| 完了     | 完了     | 既存値を保持                 |
| 完了     | 完了以外 | 空欄に戻す                   |

- completed_on は「現在の完了状態になった日時」を表す。
- 完了後にタイトルや内容を変更しても completed_on は変更しない。
- 再オープン後に再完了した場合は、新しい完了日時を記録する。
- 過去の完了・再オープンの履歴は本設計では保持しない。
- completed_on をクライアントから任意指定することは許可しない。

## 8. 画面項目との対応

| 画面項目・機能             | 参照／保存先                                    |
|----------------------------|-------------------------------------------------|
| アプリタイトル             | .env の TITLE。DB 保存対象外                    |
| 課題タイトル               | issue.title                                     |
| 内容                       | issue.description                               |
| ステータス                 | issue.status                                    |
| 優先度                     | issue.priority                                  |
| 担当者                     | issue.assignee_id → person.id / name            |
| 期限・日付指定             | issue.due_date                                  |
| Today / Tomorrow           | 日付を計算して issue.due_date に保存            |
| 期限クリア                 | issue.due_date を空欄に更新                     |
| OverDue                    | status <> 完了 かつ due_date < 今日。保存しない |
| 作成・更新・完了日時       | issue.created_on / updated_on / completed_on    |
| コメント本文・投稿者・日時 | comment.body / author / created_on              |
| 本文の複数画像             | attachment。comment_id が空欄                   |
| コメントの複数画像         | attachment。comment_id が対象コメント ID        |
| 検索                       | issue.title / description を対象に算出          |
| ステータス絞り込み         | issue.status を対象に算出                       |
| ステータス別件数           | issue.status を集計                             |
| 完了件数・進捗率           | issue.status を集計                             |
| ログイン表示名             | 実行時のログイン情報と person.email を照合      |
| サイドバー幅               | プロジェクト別 localStorage。DB 保存対象外      |
| モック判定・プロジェクト名 | ビルド設定。DB 保存対象外                       |
| 保存中・未保存等の表示     | クライアント状態。DB 保存対象外                 |

Today / Tomorrow / OverDue の日付判定は現行 UI に合わせて
ブラウザーのローカル日付を使用する。

検索条件と選択中ステータスは、現行どおりクライアントの状態として保持する。

## 9. 整合性・削除・競合

### 課題の削除

論理的には以下をまとめて削除する。

1. 所属する添付画像のメタデータ
2. 所属するコメント
3. 課題

Drive の画像本体は専用の後処理で削除する。
DB 上の削除成功と Drive 上の削除成功は別に扱う。
失敗時に再試行できるよう、削除対象の drive_file_id を失わない設計を
画像機能の実装時に追加する。

### コメントの削除

コメント削除機能を実装する場合は、そのコメントの添付画像も削除対象とする。
課題本文に直接添付された画像は削除しない。

### 担当者の削除

参照中の課題の assignee_id を空欄にしてから担当者を削除する。
課題・コメント・画像は削除しない。

### 競合制御

- 課題の更新・削除は updated_on の一致を検証する。
- 検証と書き込みは同じ ScriptLock の中で実行する。
- 内容・プロパティ・添付画像の変更時は issue.updated_on を更新する。
- コメント追加のみでは issue.updated_on を変更しない。
- コメント添付画像の登録はコメント登録処理の一部として扱う。
- 同一スプレッドシートを複数 GAS プロジェクトから同時更新する運用は対象外。

スプレッドシートと Drive にまたがるトランザクションはない。
複数行操作・アップロードの途中失敗に備える補償処理は、
画像機能の実装時に設計する。

## 10. 現行実装からの変更点

この文書だけでは次の機能は実装されない。

1. .env.example に SPREADSHEET_ATTACHMENT_SHEET = attachment を追加する。
2. 設定の読み込み・必須検証・GAS 設定生成に添付画像シートを追加する。
3. ISSUE_HEADERS_ の末尾に completed_on を追加する。
4. 既存 issue のヘッダー・データを明示的な移行処理で更新する。
5. 完了日時のサーバー側更新規則を実装する。
6. attachment の読み書き・検証・画像アップロードを実装する。
7. Drive 操作の認可スコープと、画像閲覧・共有方式を設計する。
8. Bootstrap / Repository / モックデータに追加項目を反映する。
9. 課題削除に添付画像の削除処理を組み込む。
10. 完了日時を課題編集画面に表示する。

### 既存の完了済みデータの移行

既存データには実際の完了日時がないため、正確な値を復元できない。

- 非完了課題の completed_on は空欄とする。
- 完了済み課題は移行前にバックアップする。
- 実際の日時が確認できる場合は、その日時を設定する。
- 確認できない場合に updated_on 等を代用するかは、移行時に明示承認する。
- 推定値を実際の完了日時として無断で設定しない。
- completed_on を持たない完了課題を残したまま、新制約の運用を開始しない。

### 追加仕様が必要な事項

- 画像1件あたりの最大サイズ、課題ごとの件数・合計容量上限
- 画像の閲覧権限と安全な配信方式
- Drive 削除失敗時の再試行記録
- アップロード成功・メタデータ保存失敗時の孤立ファイル回収
- コメント編集・削除機能の有無
- 完了履歴が必要になった場合の履歴テーブル

<!-- column-naming:start -->
## 11. 列名とアプリケーションのプロパティ名

本設計の DDL・スプレッドシート列名には、以下の規則を適用する。

- 単語の区切りはアンダースコアとする。
- 英字は小文字とする。
- 日時は created_on / updated_on / completed_on とする。
- 期限は日付のみのため due_date とする。
- 登録者は created_by とし、日時列と区別する。

### 現行アプリとの対応

現行コードは camelCase のプロパティ名を使用している。
この設計書の変更だけでは、現行コードや実際のシートは変更されない。

| 現行アプリのプロパティ  | 設計上の列名  |
|-------------------------|---------------|
| assigneeId              | assignee_id   |
| dueDate                 | due_date      |
| createdAt               | created_on    |
| updatedAt               | updated_on    |
| completedAt（追加予定） | completed_on  |
| issueId                 | issue_id      |
| commentId（追加予定）   | comment_id    |
| driveFileId（追加予定） | drive_file_id |
| fileName（追加予定）    | file_name     |
| mimeType（追加予定）    | mime_type     |
| sizeBytes（追加予定）   | size_bytes    |
| altText（追加予定）     | alt_text      |
| sortOrder（追加予定）   | sort_order    |
| createdBy（追加予定）   | created_by    |

実装時は GAS の永続化境界で列名とプロパティ名を変換する。
フロントエンドの既存プロパティ名の一括変更は必須としない。

既存シートの列名変更と、GAS のヘッダー検証・読み書き処理の更新は、
バックアップを取得したうえで、対応する移行処理として実施する。
<!-- column-naming:end -->
````

````docs/database/storage-backends.md
# 保存先切り替え設計

## 設定

.env.<project>.local の STORAGE_BACKEND で切り替える。

- spreadsheet: Google スプレッドシート
- cloudsql: Google Cloud SQL
- 未指定: 既存互換のため spreadsheet

画像本体は両方式とも Google Drive の DATA_DIR_ID 配下に保存する。

## 共通必須設定

- TITLE
- STORAGE_BACKEND
- DATA_DIR_ID
- GAS_SCRIPT_ID

## spreadsheet の必須設定

- SPREADSHEET_ID
- SPREADSHEET_ISSUE_SHEET
- SPREADSHEET_COMMENT_SHEET
- SPREADSHEET_PERSON_SHEET
- SPREADSHEET_ATTACHMENT_SHEET

SPREADSHEET_ATTACHMENT_SHEET の未指定時は attachment。
添付画像の CRUD は画像機能の実装時に追加する。

## cloudsql の必須設定

- CLOUD_SQL_ENGINE: postgresql / mysql
- CLOUD_SQL_JDBC_URL
- CLOUD_SQL_USER
- CLOUD_SQL_PASSWORD_PROPERTY

CLOUD_SQL_PASSWORD_PROPERTY は、パスワードを保存した
GAS スクリプトプロパティのキー名。
未指定時は CLOUD_SQL_PASSWORD。

パスワードはクライアントに返さない。
JDBC URL にパスワードを埋め込まない。
スクリプトプロパティは GAS プロジェクトの編集者に対する秘匿境界ではない。
編集者権限の管理も必要。

## 接続方式

PostgreSQL:
Jdbc.getConnection(url, user, password)

MySQL:
- jdbc:google:mysql: 形式: Jdbc.getCloudSqlConnection
- jdbc:mysql:// 形式: Jdbc.getConnection

Cloud SQL インスタンスの作成・ネットワーク・接続許可・
DB ユーザー・認可スコープの設定は別途実施する。

## アダプターの方針

公開 API は保存先に依存させない。

React
  → GAS の公開 API
    → 保存先別 Repository
      → Spreadsheet / Cloud SQL

添付画像本体の操作は共通の Drive サービスに分離する。

## 現時点の実装範囲

- .env の保存先設定
- ビルド時の方式別必須チェック
- GAS 設定ファイルへの出力
- cloudsql 指定時のスプレッドシート誤アクセス防止

未実装:
- Cloud SQL Repository
- SQL マイグレーション
- DB パスワードを使用した実接続
- クラウド DB の初期化・バックアップ
- 添付画像機能
- scheme.md に合わせた既存シートの列名移行

cloudsql 指定時はエラーで停止し、spreadsheet へ自動フォールバックしない。
設定を切り替えても、データの自動移行・同期は行わない。

ローカル開発は保存先設定にかかわらずモックを使用する。
````

````scripts/project.mjs
import { readFileSync, writeFileSync, copyFileSync, existsSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createInterface } from 'node:readline/promises';
import { parse } from 'dotenv';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
process.chdir(root);

const [action, project] = process.argv.slice(2);
if (!['dev', 'build', 'mock', 'push'].includes(action)) {
  throw new Error('使用方法: npm run dev|build|push -- <project>');
}
if (project && !/^[a-zA-Z0-9][a-zA-Z0-9_-]*$/.test(project)) {
  throw new Error('project は英数字・ハイフン・アンダースコアで指定してください。');
}
if (['build', 'push'].includes(action) && !project) {
  throw new Error('送信先の取り違えを防ぐため project の指定が必要です。');
}

let config = {};
if (project) {
  const path = `.env.${project}.local`;
  if (!existsSync(path)) throw new Error(`${path} がありません。`);
  config = parse(readFileSync(path));
}

const storageBackend = config.STORAGE_BACKEND?.trim() || 'spreadsheet';
if (!['spreadsheet', 'cloudsql'].includes(storageBackend)) {
  throw new Error('STORAGE_BACKEND は spreadsheet / cloudsql を指定してください。');
}

config = {
  ...config,
  STORAGE_BACKEND: storageBackend,
  SPREADSHEET_ATTACHMENT_SHEET:
    config.SPREADSHEET_ATTACHMENT_SHEET?.trim() || 'attachment',
  CLOUD_SQL_PASSWORD_PROPERTY:
    config.CLOUD_SQL_PASSWORD_PROPERTY?.trim() || 'CLOUD_SQL_PASSWORD',
};

const production = ['build', 'push'].includes(action);
const fields = [
  'TITLE', 'SPREADSHEET_ID', 'SPREADSHEET_ISSUE_SHEET',
  'SPREADSHEET_COMMENT_SHEET', 'SPREADSHEET_PERSON_SHEET',
  'DATA_DIR_ID', 'GAS_SCRIPT_ID',
  'STORAGE_BACKEND', 'SPREADSHEET_ATTACHMENT_SHEET',
  'CLOUD_SQL_ENGINE', 'CLOUD_SQL_JDBC_URL',
  'CLOUD_SQL_USER', 'CLOUD_SQL_PASSWORD_PROPERTY',
];

if (production) {
  const commonFields = ['TITLE', 'DATA_DIR_ID', 'GAS_SCRIPT_ID'];
  const spreadsheetFields = [
    'SPREADSHEET_ID',
    'SPREADSHEET_ISSUE_SHEET',
    'SPREADSHEET_COMMENT_SHEET',
    'SPREADSHEET_PERSON_SHEET',
    'SPREADSHEET_ATTACHMENT_SHEET',
  ];
  const cloudFields = [
    'CLOUD_SQL_ENGINE',
    'CLOUD_SQL_JDBC_URL',
    'CLOUD_SQL_USER',
    'CLOUD_SQL_PASSWORD_PROPERTY',
  ];
  const requiredFields = [
    ...commonFields,
    ...(storageBackend === 'spreadsheet' ? spreadsheetFields : cloudFields),
  ];
  const missing = requiredFields.filter(key => !config[key]?.trim());
  if (missing.length) throw new Error(`必須設定が空です: ${missing.join(', ')}`);
  const sheets = fields.filter(key => key.startsWith('SPREADSHEET_') && key.endsWith('_SHEET'))
    .map(key => config[key]);
  if (storageBackend === 'spreadsheet' &&
      new Set(sheets).size !== sheets.length) {
    throw new Error('issue / comment / person / attachment のシート名は別々にしてください。');
  }
}

if (production && storageBackend === 'cloudsql') {
  if (!['postgresql', 'mysql'].includes(config.CLOUD_SQL_ENGINE)) {
    throw new Error('CLOUD_SQL_ENGINE は postgresql / mysql を指定してください。');
  }

  const url = config.CLOUD_SQL_JDBC_URL;
  const valid = config.CLOUD_SQL_ENGINE === 'postgresql'
    ? url.startsWith('jdbc:postgresql://')
    : url.startsWith('jdbc:mysql://') || url.startsWith('jdbc:google:mysql:');

  if (!valid) {
    throw new Error('CLOUD_SQL_ENGINE と JDBC URL の形式が一致しません。');
  }

  if (/password\s*=/i.test(url)) {
    throw new Error('JDBC URL にパスワードを含めないでください。');
  }
}

const env = {
  ...process.env,
  ISSUEDB_TITLE: config.TITLE || 'Issue DB',
  ISSUEDB_PROJECT: project || 'mock',
  ISSUEDB_MOCK: String(!production),
};

function run(command, args) {
  const result = spawnSync(command, args, { stdio: 'inherit', env });
  if (result.error) throw result.error;
  if (result.status !== 0) process.exit(result.status || 1);
}
const bin = name => resolve('node_modules', '.bin', name);

if (action === 'dev') {
  run(bin('vite'), []);
} else {
  run(bin('tsc'), ['--noEmit']);
  run(bin('vite'), ['build']);
  if (production) {
    copyFileSync('gas/Code.js', 'dist/Code.js');
    copyFileSync('gas/appsscript.json', 'dist/appsscript.json');
    const serverConfig = Object.fromEntries(
      fields.filter(key => key !== 'GAS_SCRIPT_ID').map(key => [key, config[key]]),
    );
    writeFileSync('dist/Config.js',
      `function getConfig_() { return ${JSON.stringify(serverConfig)}; }\n`);
    writeFileSync('.clasp.json', JSON.stringify({
      scriptId: config.GAS_SCRIPT_ID,
      rootDir: 'dist',
    }, null, 2) + '\n');
    console.log(`\n対象: ${project}\nタイトル: ${config.TITLE}\nGAS: ${config.GAS_SCRIPT_ID}`);
  }

  if (action === 'push') {
    if (!process.stdin.isTTY) throw new Error('push は対話端末で実行してください。');
    const prompt = createInterface({ input: process.stdin, output: process.stdout });
    let answer;
    try {
      answer = await prompt.question(`送信するにはプロジェクト名「${project}」を入力: `);
    } finally {
      prompt.close();
    }
    if (answer !== project) throw new Error('送信を中止しました。');
    run(bin('clasp'), ['push']);
  }
}
````

````src/App.tsx
import StatusBar from './StatusBar';
import IssueEditorModal from './IssueEditorModal';
import SidebarResizer from './SidebarResizer';
import { useEffect, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import {
  ArrowLeft, Check, CircleDot, Code2, FileText,
  GitBranch, ListTodo, LoaderCircle, MessageSquare,
  Plus, RefreshCw, Save, Search, X,
} from 'lucide-react';
import { api } from './api';
import { priorities, statuses } from './types';
import type { Bootstrap, Issue } from './types';

const blank = (): Issue => ({
  id: '', title: '', description: '', status: '未着手',
  priority: '中', assigneeId: '', dueDate: '', createdAt: '', updatedAt: '',
});
const formatDate = (value: string) =>
  value ? new Date(value).toLocaleString('ja-JP') : '—';

export default function App() {
  const [data, setData] = useState<Bootstrap>({ issues: [], comments: [], persons: [] });
  const [route, setRoute] = useState(location.hash || '#/');
  const [draft, setDraft] = useState<Issue | null>(null);
  const [dirty, setDirty] = useState(false);
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [query, setQuery] = useState('');
  const [selectedStatuses, setSelectedStatuses] = useState<string[]>(() => [...statuses]);
  const [comment, setComment] = useState('');

  async function load() {
    setLoading(true);
    setError('');
    try { setData(await api.load()); }
    catch (e) { setError(e instanceof Error ? e.message : String(e)); }
    finally { setLoading(false); }
  }

  useEffect(() => { void load(); }, []);

  useEffect(() => {
    const onHash = () => setRoute(location.hash || '#/');
    addEventListener('hashchange', onHash);
    return () => removeEventListener('hashchange', onHash);
  }, []);

  useEffect(() => {
    const onClose = (event: BeforeUnloadEvent) => {
      if (dirty) { event.preventDefault(); event.returnValue = ''; }
    };
    addEventListener('beforeunload', onClose);
    return () => removeEventListener('beforeunload', onClose);
  }, [dirty]);

  const editor = route.startsWith('#/issues/');
  const id = route.slice('#/issues/'.length);
  const selected = id === 'new' ? null : data.issues.find(item => item.id === id);

  useEffect(() => {
    if (editor) {
      setDraft(id === 'new' ? blank() : selected ? { ...selected } : null);
      setComment('');
      setDirty(false);
    }
  }, [route, selected, editor, id]);

  function navigate(hash: string) {
    if (busy) return;
    if (dirty && !confirm('未保存の変更を破棄しますか？')) return;
    setDirty(false);
    if (hash === location.hash) {
      if (hash === '#/issues/new') setDraft(blank());
      return;
    }
    location.hash = hash;
  }

  function update(patch: Partial<Issue>) {
    setDraft(current => current ? { ...current, ...patch } : current);
    setDirty(true);
  }

  async function save() {
    if (!draft || busy) return;
    setBusy(true);
    setError('');
    try {
      const saved = await api.save(draft);
      setData(current => ({ ...current,
        issues: [saved, ...current.issues.filter(item => item.id !== saved.id)] }));
      setDraft(saved);
      setDirty(false);
      location.hash = `#/issues/${saved.id}`;
    } catch (e) { setError(e instanceof Error ? e.message : String(e)); }
    finally { setBusy(false); }
  }

  async function postComment() {
    if (!draft?.id || !comment.trim() || busy) return;
    setBusy(true);
    setError('');
    try {
      const added = await api.comment(draft.id, comment);
      setData(current => ({ ...current, comments: [...current.comments, added] }));
      setComment('');
    } catch (e) { setError(e instanceof Error ? e.message : String(e)); }
    finally { setBusy(false); }
  }

  async function deleteCurrentIssue() {
    if (!draft?.id || busy) return;
    if (!confirm('この課題と関連するコメントを削除します。この操作は取り消せません。削除しますか？')) return;
    const target = draft;
    setBusy(true);
    setError('');
    try {
      await api.remove(target.id, target.updatedAt);
      setData(current => ({
        ...current,
        issues: current.issues.filter(item => item.id !== target.id),
        comments: current.comments.filter(item => item.issueId !== target.id),
      }));
      setDirty(false);
      setDraft(null);
      location.hash = '#/';
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    } finally {
      setBusy(false);
    }
  }

  const commentCounts = new Map<string, number>();
  for (const item of data.comments) {
    commentCounts.set(
      item.issueId,
      (commentCounts.get(item.issueId) || 0) + 1,
    );
  }

  const filtered = data.issues.filter(issue =>
    selectedStatuses.includes(issue.status) &&
    `${issue.title} ${issue.description}`.toLowerCase().includes(query.toLowerCase()),
  );
  const comments = data.comments.filter(item => item.issueId === draft?.id);
  const completed = data.issues.filter(item => item.status === '完了').length;

  return (
    <div className="app-shell">
      <header className="topbar">
        <Code2 size={19} className="text-sky-400" />
        <span className="truncate">{__APP_TITLE__}</span>
        <span className="topbar-subtitle">— 課題管理</span>
        <span className="ml-auto mode">{__MOCK__ ? 'LOCAL MOCK' : 'GAS'}</span>
      </header>

      <div className="workspace">
        <nav className="activitybar" aria-label="メインナビゲーション">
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
        </nav>

        <aside className="sidebar">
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
                    onChange={event => setQuery(event.target.value)}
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
                      width: `${data.issues.length ? completed / data.issues.length * 100 : 0}%`,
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
        </aside>
        <SidebarResizer />

        <main className="main-panel">
          <div className="tabbar">
            <div className="tab"><FileText size={15} className="text-sky-400" />
              {editor ? '課題編集' : '課題リスト'}{dirty ? ' ●' : ''}
            </div>
          </div>

          {error && <div role="alert" className="error-banner">
            <span>{error}</span>
            <button type="button" aria-label="エラーを閉じる" onClick={() => setError('')}>
              <X size={16} />
            </button>
          </div>}

          <div className="content">
            {loading ? <div className="empty" role="status">
              <LoaderCircle className="animate-spin" /> 読み込み中…
            </div> : (
              <AnimatePresence mode="wait">
                <motion.div key={editor ? route : 'list'}
                  initial={{ opacity: 0, y: 5 }} animate={{ opacity: 1, y: 0 }}
                  exit={{ opacity: 0 }} transition={{ duration: 0.12 }}>
                  {!editor ? <>
                    <div className="page-heading">
                      <div><p className="eyebrow">ISSUE TRACKER</p>
                        <h1>課題リスト</h1>
                        <p className="text-sm text-zinc-500">チームの課題と進捗をひとつの場所に。</p>
                      </div>
                      
                    </div>

                    

                    <div className="table-scroll">
                      <table>
                        <thead><tr>
                          <th>課題</th><th>ステータス</th><th>優先度</th>
                          <th>担当者</th><th>期限</th><th className="issue-comments-column">コメント</th>
                        </tr></thead>
                        <tbody>{filtered.map(issue => (
                          <tr key={issue.id}>
                            <td><button className="issue-link"
                              onClick={() => navigate(`#/issues/${issue.id}`)}>
                              <CircleDot size={16}
                                className={issue.status === '完了' ? 'text-emerald-400' : 'text-sky-400'} />
                              {issue.title}
                            </button></td>
                            <td><span className={`badge ${issue.status === '完了' ? 'done' : ''}`}>
                              {issue.status}
                            </span></td>
                            <td className={issue.priority === '高' ? 'text-orange-300' : 'text-zinc-400'}>
                              {issue.priority}
                            </td>
                            <td>{data.persons.find(person => person.id === issue.assigneeId)?.name || '未割当'}</td>
                            <td>{issue.dueDate || '—'}</td>
                            <td className="issue-comments-column">
                              <span
                                className={`issue-comment-count${commentCounts.get(issue.id) ? ' has-comments' : ''}`}
                                aria-label={`コメント ${commentCounts.get(issue.id) || 0} 件`}
                                title={`コメント ${commentCounts.get(issue.id) || 0} 件`}
                              >
                                <MessageSquare size={16} aria-hidden="true" />
                                <span className="issue-comment-count-badge" aria-hidden="true">
                                  {commentCounts.get(issue.id) || 0}
                                </span>
                              </span>
                            </td>
                          </tr>
                        ))}</tbody>
                      </table>
                      {!filtered.length && <div className="empty">該当する課題がありません。</div>}
                    </div>
                  </> : draft ? (
                    <IssueEditorModal
                      draft={draft}
                      persons={data.persons}
                      comments={comments}
                      comment={comment}
                      busy={busy}
                      dirty={dirty}
                      error={error}
                      onChange={update}
                      onCommentChange={setComment}
                      onSave={() => void save()}
                      onPostComment={() => void postComment()}
                      onDelete={() => void deleteCurrentIssue()}
                      onClose={() => navigate('#/')}
                    />
                  ) : <div className="empty">
                    課題が見つかりません。
                    <button className="secondary" onClick={() => navigate('#/')}>
                      一覧に戻る
                    </button>
                  </div>}
                </motion.div>
              </AnimatePresence>
            )}
          </div>
        </main>
      </div>

      <StatusBar
        user={data.currentUser}
        loading={loading}
        busy={busy}
        dirty={dirty}
        error={Boolean(error)}
      />
    </div>
  );
}
````

````src/DueDatePicker.tsx
import { useId, useRef } from 'react';
import { X } from 'lucide-react';
import type { Status } from './types';

interface Props {
  value: string;
  status: Status;
  disabled?: boolean;
  onChange(value: string): void;
}

function localDate(offset = 0) {
  const date = new Date();
  date.setHours(12, 0, 0, 0);
  date.setDate(date.getDate() + offset);

  return [
    date.getFullYear(),
    String(date.getMonth() + 1).padStart(2, '0'),
    String(date.getDate()).padStart(2, '0'),
  ].join('-');
}

export default function DueDatePicker({
  value, status, disabled = false, onChange,
}: Props) {
  const labelId = useId();
  const inputId = useId();
  const overdueId = useId();
  const inputRef = useRef<HTMLInputElement>(null);

  const today = localDate();
  const tomorrow = localDate(1);

  const active = !value ? null
    : value === today ? 'today'
    : value === tomorrow ? 'tomorrow'
    : 'date';

  const overdue = status !== '完了' && Boolean(value) && value < today;

  function openDatePicker() {
    const input = inputRef.current;
    if (!input) return;

    input.focus();
    try {
      input.showPicker?.();
    } catch {
      // ピッカーを開けない環境では、フォーカスした入力欄から指定します。
    }
  }

  return (
    <div className="due-date-field">
      <label id={labelId} htmlFor={inputId} className="pill-field-label">
        期限
      </label>

      <div className="due-date-actions" role="group" aria-labelledby={labelId}>
        <button
          type="button"
          className={`pill-option pill-blue${active === 'today' ? ' is-selected' : ''}`}
          aria-pressed={active === 'today'}
          disabled={disabled}
          onClick={() => onChange(today)}
        >
          Today
        </button>

        <button
          type="button"
          className={`pill-option pill-amber${active === 'tomorrow' ? ' is-selected' : ''}`}
          aria-pressed={active === 'tomorrow'}
          disabled={disabled}
          onClick={() => onChange(tomorrow)}
        >
          Tomorrow
        </button>

        <span className="due-date-custom-actions">
          <button
            type="button"
            className={`pill-option pill-green${active === 'date' ? ' is-selected' : ''}`}
            aria-pressed={active === 'date'}
            aria-controls={inputId}
            disabled={disabled}
            onClick={openDatePicker}
          >
            日付指定
          </button>

          <button
            type="button"
            className="due-date-clear"
            aria-label="期限をクリア"
            title="期限をクリア"
            disabled={disabled || !value}
            onClick={() => onChange('')}
          >
            <X size={16} />
          </button>
        </span>
      </div>

      <div className="due-date-input-row">
        <input
          ref={inputRef}
          id={inputId}
          type="date"
          value={value}
          disabled={disabled}
          aria-describedby={overdue ? overdueId : undefined}
          onChange={event => onChange(event.target.value)}
        />

        <span className="due-date-overdue-slot" aria-live="polite">
          {overdue && (
            <span id={overdueId} className="due-date-overdue">
              OverDue
            </span>
          )}
        </span>
      </div>
    </div>
  );
}
````

````src/IssueColumnResizer.tsx
import { useEffect, useRef, useState } from 'react';

const MIN_WIDTH = 240;
const MAX_WIDTH = 560;
const DEFAULT_WIDTH = 280;
const STORAGE_KEY = `gas-issuedb:issue-right-width:${__PROJECT__}`;

function clamp(value: number) {
  return Math.min(MAX_WIDTH, Math.max(MIN_WIDTH, Math.round(value)));
}

function readWidth() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (raw !== null && raw.trim() !== '') {
      const value = Number(raw);
      if (Number.isFinite(value)) return clamp(value);
    }
  } catch {
    // ストレージが使えない場合も幅変更は可能にします。
  }
  return DEFAULT_WIDTH;
}

export default function IssueColumnResizer() {
  const [width, setWidth] = useState(readWidth);
  const [dragging, setDragging] = useState(false);
  const handleRef = useRef<HTMLDivElement>(null);
  const drag = useRef<{
    pointerId: number;
    startX: number;
    startWidth: number;
  } | null>(null);

  useEffect(() => {
    const container = handleRef.current?.parentElement;
    container?.style.setProperty('--issue-right-width', `${width}px`);
    try {
      localStorage.setItem(STORAGE_KEY, String(width));
    } catch {
      // 保存に失敗しても現在の画面には反映します。
    }
  }, [width]);

  useEffect(() => {
    if (!dragging) return;

    const cursor = document.body.style.cursor;
    const userSelect = document.body.style.userSelect;
    document.body.style.cursor = 'col-resize';
    document.body.style.userSelect = 'none';

    return () => {
      document.body.style.cursor = cursor;
      document.body.style.userSelect = userSelect;
    };
  }, [dragging]);

  function finish() {
    drag.current = null;
    setDragging(false);
  }

  return (
    <div
      ref={handleRef}
      className={`issue-column-resizer${dragging ? ' is-dragging' : ''}`}
      role="separator"
      aria-label="右カラムの幅"
      aria-orientation="vertical"
      aria-valuemin={MIN_WIDTH}
      aria-valuemax={MAX_WIDTH}
      aria-valuenow={width}
      aria-valuetext={`${width}ピクセル`}
      tabIndex={0}
      onPointerDown={event => {
        if (!event.isPrimary || event.button !== 0) return;

        event.preventDefault();
        event.currentTarget.focus();
        event.currentTarget.setPointerCapture(event.pointerId);

        const rightColumn = event.currentTarget.nextElementSibling;
        const actualWidth = rightColumn?.getBoundingClientRect().width ?? width;

        drag.current = {
          pointerId: event.pointerId,
          startX: event.clientX,
          startWidth: actualWidth,
        };
        setDragging(true);
      }}
      onPointerMove={event => {
        const current = drag.current;
        if (!current || current.pointerId !== event.pointerId) return;

        setWidth(clamp(
          current.startWidth + current.startX - event.clientX,
        ));
      }}
      onPointerUp={event => {
        if (drag.current?.pointerId !== event.pointerId) return;

        const element = event.currentTarget;
        finish();
        if (element.hasPointerCapture(event.pointerId)) {
          element.releasePointerCapture(event.pointerId);
        }
      }}
      onPointerCancel={finish}
      onLostPointerCapture={finish}
      onKeyDown={event => {
        const step = event.shiftKey ? 30 : 10;

        if (event.key === 'ArrowLeft') {
          event.preventDefault();
          setWidth(current => clamp(current + step));
        } else if (event.key === 'ArrowRight') {
          event.preventDefault();
          setWidth(current => clamp(current - step));
        } else if (event.key === 'Home') {
          event.preventDefault();
          setWidth(MIN_WIDTH);
        } else if (event.key === 'End') {
          event.preventDefault();
          setWidth(MAX_WIDTH);
        }
      }}
    />
  );
}
````

````src/IssueEditorModal.tsx
import MarkdownContentEditor from './MarkdownContentEditor';
import IssueColumnResizer from './IssueColumnResizer';
import DueDatePicker from './DueDatePicker';
import PillToggle from './PillToggle';
import { useLayoutEffect, useRef } from 'react';
import { createPortal } from 'react-dom';
import { LoaderCircle, MessageSquare, Save, Trash2, X } from 'lucide-react';
import { priorities, statuses } from './types';
import type { Comment, Issue, Person } from './types';

interface Props {
  draft: Issue;
  persons: Person[];
  comments: Comment[];
  comment: string;
  busy: boolean;
  dirty: boolean;
  error: string;
  onChange(patch: Partial<Issue>): void;
  onCommentChange(value: string): void;
  onSave(): void;
  onPostComment(): void;
  onDelete(): void;
  onClose(): void;
}

const formatDate = (value: string) =>
  value ? new Date(value).toLocaleString('ja-JP') : '—';

function getCommentAuthor(author: string, persons: Person[]) {
  const normalized = author.trim().toLowerCase();
  const person = normalized
    ? persons.find(item => item.email.trim().toLowerCase() === normalized)
    : undefined;

  return person?.name.trim() || author.trim() || 'ユーザー';
}

export default function IssueEditorModal(props: Props) {
  const dialogRef = useRef<HTMLDivElement>(null);
  const titleRef = useRef<HTMLInputElement>(null);
  const { draft, busy } = props;

  useLayoutEffect(() => {
    const previousFocus = document.activeElement;
    const previousOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    titleRef.current?.focus();

    const root = document.getElementById('root');
    const previousInert = root?.inert;
    if (root) root.inert = true;

    return () => {
      document.body.style.overflow = previousOverflow;
      if (root) root.inert = previousInert ?? false;
      if (previousFocus instanceof HTMLElement && previousFocus.isConnected) {
        previousFocus.focus();
      }
    };
  }, []);

  return createPortal(
    <div
      ref={dialogRef}
      className="issue-modal"
      role="dialog"
      aria-modal="true"
      aria-label={draft.id ? '課題を編集' : '新しい課題'}
      aria-busy={busy}
      onKeyDown={event => {
        if (event.key === 'Escape') {
          event.preventDefault();
          if (!busy) props.onClose();
        }

        if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 's') {
          event.preventDefault();
          if (!busy && draft.title.trim()) props.onSave();
        }

        if (event.key === 'Tab') {
          const elements = Array.from(
            dialogRef.current?.querySelectorAll<HTMLElement>(
              'button:not(:disabled), input:not(:disabled), select:not(:disabled), textarea:not(:disabled), [tabindex="0"]',
            ) ?? [],
          ).filter(element => element.getClientRects().length > 0);

          const first = elements[0];
          const last = elements[elements.length - 1];
          if (!first || !last) {
            event.preventDefault();
            return;
          }
          if (event.shiftKey && document.activeElement === first) {
            event.preventDefault();
            last.focus();
          } else if (!event.shiftKey && document.activeElement === last) {
            event.preventDefault();
            first.focus();
          }
        }
      }}
    >
      <header className="issue-modal-topbar">
        <input
          ref={titleRef}
          className="issue-modal-title"
          aria-label="タイトル"
          placeholder="課題のタイトル"
          value={draft.title}
          maxLength={200}
          readOnly={busy}
          onChange={event => props.onChange({ title: event.target.value })}
        />
        {props.dirty && (
          <span className="issue-modal-unsaved" aria-label="未保存">●</span>
        )}
        <button
          type="button"
          className="primary"
          disabled={busy || !draft.title.trim()}
          onClick={props.onSave}
        >
          {busy
            ? <LoaderCircle size={16} className="animate-spin" />
            : <Save size={16} />}
          保存
        </button>
        <button
          type="button"
          className="issue-modal-close"
          aria-label="編集画面を閉じる"
          title="閉じる（Esc）"
          disabled={busy}
          onClick={props.onClose}
        >
          <X size={20} />
        </button>
      </header>

      {props.error && (
        <div className="issue-modal-error" role="alert">{props.error}</div>
      )}

      <div className="issue-modal-body">
        <main className="issue-modal-main">
          <MarkdownContentEditor
            value={draft.description}
            disabled={busy}
            onChange={value => props.onChange({ description: value })}
          />

          <section className="issue-modal-comments" aria-labelledby="modal-comments-title">
            <h2 id="modal-comments-title" className="issue-modal-section-title">
              <MessageSquare size={16} />
              コメント
              <span className="text-zinc-500">{props.comments.length}</span>
            </h2>

            <div className="space-y-4">
              {props.comments.map(item => (
                <article key={item.id} className="comment">
                  <div className="comment-header">
                    <time dateTime={item.createdAt}>
                      {formatDate(item.createdAt)}
                    </time>
                    <span>
                      wrote by{' '}
                      <span className="comment-author">
                        {getCommentAuthor(item.author, props.persons)}
                      </span>
                    </span>
                  </div>
                  <p className="whitespace-pre-wrap break-words">{item.body}</p>
                </article>
              ))}
            </div>

            {draft.id ? (
              <div className="mt-5 space-y-3">
                <textarea
                  aria-label="新しいコメント"
                  rows={4}
                  placeholder="コメントを入力..."
                  value={props.comment}
                  maxLength={10000}
                  disabled={busy}
                  onChange={event => props.onCommentChange(event.target.value)}
                />
                <button
                  type="button"
                  className="secondary"
                  disabled={busy || !props.comment.trim()}
                  onClick={props.onPostComment}
                >
                  コメントを追加
                </button>
              </div>
            ) : (
              <p className="mt-4 text-sm text-zinc-500">
                コメントは課題の保存後に追加できます。
              </p>
            )}
          </section>
        </main>

        <IssueColumnResizer />

        <aside className="issue-modal-sub">
          <fieldset disabled={busy} className="issue-modal-fields">
            <PillToggle
              label="ステータス"
              value={draft.status}
              options={statuses.map(value => ({
                value,
                label: value,
                tone: value === '進行中' ? 'blue'
                  : value === '保留' ? 'amber'
                  : value === '完了' ? 'green'
                  : 'gray',
              }))}
              disabled={busy}
              onChange={value => props.onChange({
                status: value as Issue['status'],
              })}
            />
            <PillToggle
              label="優先度"
              value={draft.priority}
              options={priorities.map(value => ({
                value,
                label: value,
                tone: value === '高' ? 'red'
                  : value === '中' ? 'blue'
                  : 'gray',
              }))}
              disabled={busy}
              onChange={value => props.onChange({
                priority: value as Issue['priority'],
              })}
            />
            <label className="field">
              担当者
              <select
                value={draft.assigneeId}
                onChange={event => props.onChange({ assigneeId: event.target.value })}
              >
                <option value="">未割当</option>
                {props.persons.map(person => (
                  <option key={person.id} value={person.id}>{person.name}</option>
                ))}
              </select>
            </label>
            <DueDatePicker
              value={draft.dueDate}
              status={draft.status}
              disabled={busy}
              onChange={value => props.onChange({ dueDate: value })}
            />
          </fieldset>

          <div className="issue-modal-metadata">
            <p>作成：{formatDate(draft.createdAt)}</p>
            <p>更新：{formatDate(draft.updatedAt)}</p>
          </div>

          <button
            type="button"
            className="issue-delete-button"
            disabled={busy || !draft.id}
            onClick={props.onDelete}
          >
            <Trash2 size={16} />
            削除
          </button>
          {!draft.id && (
            <p className="mt-2 text-xs text-zinc-500">
              未保存の課題は、閉じるボタンで破棄できます。
            </p>
          )}
        </aside>
      </div>
    </div>,
    document.body,
  );
}
````

````src/MarkdownContentEditor.tsx
import { useEffect, useId, useRef, useState } from 'react';
import { LoaderCircle, RefreshCw } from 'lucide-react';
import { monaco } from './monaco';
import { formatMarkdown } from './formatMarkdown';

interface Props {
  value: string;
  disabled?: boolean;
  onChange(value: string): void;
}

export default function MarkdownContentEditor({
  value, disabled = false, onChange,
}: Props) {
  const labelId = useId();
  const hostRef = useRef<HTMLDivElement>(null);
  const editorRef = useRef<monaco.editor.IStandaloneCodeEditor | null>(null);
  const onChangeRef = useRef(onChange);
  const disabledRef = useRef(disabled);
  const initialValueRef = useRef(value);
  const externalUpdate = useRef(false);
  const formattingRef = useRef(false);
  const [formatting, setFormatting] = useState(false);
  const [error, setError] = useState('');

  onChangeRef.current = onChange;
  disabledRef.current = disabled;

  useEffect(() => {
    const host = hostRef.current;
    if (!host) return;

    const model = monaco.editor.createModel(
      initialValueRef.current,
      'markdown',
    );

    const editor = monaco.editor.create(host, {
      model,
      theme: 'vs-dark',
      ariaLabel: '内容（Markdown）',
      automaticLayout: true,
      // markdown-table-alignment:v1
      fontFamily: 'Menlo, Monaco, "Courier New", monospace',
      fontLigatures: false,
      fontWeight: 'normal',
      letterSpacing: 0,
      wordWrap: 'off',
      wrappingIndent: 'same',
      minimap: { enabled: false },
      fontSize: 13,
      lineHeight: 22,
      tabSize: 2,
      insertSpaces: true,
      lineNumbers: 'on',
      scrollBeyondLastLine: false,
      renderWhitespace: 'selection',
      folding: true,
      padding: { top: 12, bottom: 12 },
      readOnly: disabledRef.current,
      fixedOverflowWidgets: true,
      accessibilitySupport: 'auto',
    });

    editorRef.current = editor;

    const subscription = editor.onDidChangeModelContent(() => {
      if (!externalUpdate.current) {
        setError('');
        onChangeRef.current(editor.getValue());
      }
    });

    return () => {
      editorRef.current = null;
      subscription.dispose();
      editor.dispose();
      model.dispose();
    };
  }, []);

  useEffect(() => {
    const editor = editorRef.current;
    if (!editor || editor.getValue() === value) return;

    externalUpdate.current = true;
    try {
      editor.setValue(value);
    } finally {
      externalUpdate.current = false;
    }
  }, [value]);

  useEffect(() => {
    editorRef.current?.updateOptions({
      readOnly: disabled || formatting,
    });
  }, [disabled, formatting]);

  async function autoFormat() {
    const editor = editorRef.current;
    const model = editor?.getModel();

    if (!editor || !model || disabledRef.current || formattingRef.current) return;

    const version = model.getVersionId();
    const before = model.getValue();

    formattingRef.current = true;
    setFormatting(true);
    setError('');
    editor.updateOptions({ readOnly: true });

    try {
      const formatted = await formatMarkdown(before);

      if (editorRef.current !== editor || model.isDisposed()) return;
      if (disabledRef.current) return;

      if (model.getVersionId() !== version) {
        setError('内容が変更されたため整形を中止しました。もう一度実行してください。');
        return;
      }

      if (formatted.length > 20000) {
        setError('整形後の内容が20,000文字を超えるため、整形を中止しました。');
        return;
      }

      if (formatted !== before) {
        const viewState = editor.saveViewState();
        editor.pushUndoStop();
        editor.executeEdits('markdown-auto-format', [{
          range: model.getFullModelRange(),
          text: formatted,
          forceMoveMarkers: true,
        }]);
        editor.pushUndoStop();

        if (viewState) editor.restoreViewState(viewState);
      }

      editor.focus();
    } catch (e) {
      if (editorRef.current === editor) {
        setError(e instanceof Error ? e.message : 'Markdown の整形に失敗しました。');
      }
    } finally {
      formattingRef.current = false;
      if (editorRef.current === editor) {
        editor.updateOptions({ readOnly: disabledRef.current });
        setFormatting(false);
      }
    }
  }

  return (
    <section className="markdown-content-field" aria-labelledby={labelId}>
      <div className="markdown-content-heading">
        <span id={labelId}>内容</span>
        <button
          type="button"
          className="markdown-format-button"
          aria-label="内容のMarkdownを自動整形"
          title="Markdownを整形（表の列幅も調整）"
          disabled={disabled || formatting}
          onClick={() => void autoFormat()}
        >
          {formatting
            ? <LoaderCircle size={15} className="animate-spin" />
            : <RefreshCw size={15} />}
        </button>
        <span className="markdown-language-label">Markdown</span>
      </div>

      <div className="markdown-editor-frame" aria-busy={formatting}>
        <div ref={hostRef} className="markdown-editor-host" />
      </div>

      <div className="markdown-content-footer">
        <span>更新アイコンで表・Markdownを整形</span>
        <span className={value.length > 20000 ? 'text-red-300' : ''}>
          {value.length.toLocaleString()} / 20,000
        </span>
      </div>

      {value.length > 20000 && (
        <p className="markdown-format-error" role="alert">
          内容が保存上限の20,000文字を超えています。
        </p>
      )}

      {error && <p className="markdown-format-error" role="alert">{error}</p>}
    </section>
  );
}
````

````src/PillToggle.tsx
import { useId, useRef } from 'react';

type Tone = 'gray' | 'blue' | 'amber' | 'green' | 'red';

interface Option {
  value: string;
  label: string;
  tone: Tone;
}

interface Props {
  label: string;
  value: string;
  options: Option[];
  disabled?: boolean;
  onChange(value: string): void;
}

export default function PillToggle({
  label, value, options, disabled = false, onChange,
}: Props) {
  const labelId = useId();
  const buttons = useRef<Array<HTMLButtonElement | null>>([]);
  const selectedIndex = options.findIndex(option => option.value === value);

  function choose(index: number) {
    if (disabled || !options.length) return;
    const target = (index + options.length) % options.length;
    onChange(options[target].value);
    buttons.current[target]?.focus();
  }

  return (
    <div className="pill-field">
      <span id={labelId} className="pill-field-label">{label}</span>
      <div
        className="pill-group"
        role="radiogroup"
        aria-labelledby={labelId}
        aria-disabled={disabled}
      >
        {options.map((option, index) => {
          const selected = value === option.value;
          return (
            <button
              key={option.value}
              ref={element => { buttons.current[index] = element; }}
              type="button"
              role="radio"
              aria-checked={selected}
              tabIndex={selected || (selectedIndex < 0 && index === 0) ? 0 : -1}
              disabled={disabled}
              className={`pill-option pill-${option.tone}${selected ? ' is-selected' : ''}`}
              onClick={() => onChange(option.value)}
              onKeyDown={event => {
                if (event.key === 'ArrowRight' || event.key === 'ArrowDown') {
                  event.preventDefault();
                  choose(index + 1);
                } else if (event.key === 'ArrowLeft' || event.key === 'ArrowUp') {
                  event.preventDefault();
                  choose(index - 1);
                } else if (event.key === 'Home') {
                  event.preventDefault();
                  choose(0);
                } else if (event.key === 'End') {
                  event.preventDefault();
                  choose(options.length - 1);
                }
              }}
            >
              {option.label}
            </button>
          );
        })}
      </div>
    </div>
  );
}
````

````src/SidebarResizer.tsx
import { useEffect, useRef, useState } from 'react';
import type { CSSProperties } from 'react';

const MIN_WIDTH = 160;
const MAX_WIDTH = 480;
const DEFAULT_WIDTH = 210;
const STORAGE_KEY = `gas-issuedb:sidebar-width:${__PROJECT__}`;

function clamp(value: number) {
  return Math.min(MAX_WIDTH, Math.max(MIN_WIDTH, Math.round(value)));
}

function readWidth() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (raw !== null && raw.trim() !== '') {
      const value = Number(raw);
      if (Number.isFinite(value)) return clamp(value);
    }
  } catch {
    // ストレージが利用できなくても幅の変更は可能にします。
  }
  return DEFAULT_WIDTH;
}

export default function SidebarResizer() {
  const [width, setWidth] = useState(readWidth);
  const [dragging, setDragging] = useState(false);
  const drag = useRef<{
    pointerId: number;
    startX: number;
    startWidth: number;
  } | null>(null);

  useEffect(() => {
    document.documentElement.style.setProperty('--sidebar-width', `${width}px`);
    try {
      localStorage.setItem(STORAGE_KEY, String(width));
    } catch {
      // 保存できない場合も現在の画面では変更した幅を使用します。
    }
  }, [width]);

  useEffect(() => {
    if (!dragging) return;

    const cursor = document.body.style.cursor;
    const userSelect = document.body.style.userSelect;
    document.body.style.cursor = 'col-resize';
    document.body.style.userSelect = 'none';

    return () => {
      document.body.style.cursor = cursor;
      document.body.style.userSelect = userSelect;
    };
  }, [dragging]);

  function finish() {
    drag.current = null;
    setDragging(false);
  }

  return (
    <div
      className={`sidebar-resizer${dragging ? ' is-dragging' : ''}`}
      role="separator"
      aria-label="サイドバーの幅"
      aria-orientation="vertical"
      aria-valuemin={MIN_WIDTH}
      aria-valuemax={MAX_WIDTH}
      aria-valuenow={width}
      aria-valuetext={`${width}ピクセル`}
      tabIndex={0}
      style={{ touchAction: 'none' } as CSSProperties}
      onPointerDown={event => {
        if (!event.isPrimary || event.button !== 0) return;
        event.preventDefault();
        event.currentTarget.focus();
        event.currentTarget.setPointerCapture(event.pointerId);
        drag.current = {
          pointerId: event.pointerId,
          startX: event.clientX,
          startWidth: width,
        };
        setDragging(true);
      }}
      onPointerMove={event => {
        const current = drag.current;
        if (!current || current.pointerId !== event.pointerId) return;
        setWidth(clamp(current.startWidth + event.clientX - current.startX));
      }}
      onPointerUp={event => {
        if (drag.current?.pointerId !== event.pointerId) return;
        const element = event.currentTarget;
        finish();
        if (element.hasPointerCapture(event.pointerId)) {
          element.releasePointerCapture(event.pointerId);
        }
      }}
      onPointerCancel={finish}
      onLostPointerCapture={finish}
      onKeyDown={event => {
        const step = event.shiftKey ? 30 : 10;
        if (event.key === 'ArrowLeft') {
          event.preventDefault();
          setWidth(current => clamp(current - step));
        } else if (event.key === 'ArrowRight') {
          event.preventDefault();
          setWidth(current => clamp(current + step));
        } else if (event.key === 'Home') {
          event.preventDefault();
          setWidth(MIN_WIDTH);
        } else if (event.key === 'End') {
          event.preventDefault();
          setWidth(MAX_WIDTH);
        }
      }}
    />
  );
}
````

````src/StatusBar.tsx
import { createPortal } from 'react-dom';
import { AlertCircle, Check, GitBranch, LoaderCircle, UserRound } from 'lucide-react';
import type { CurrentUser } from './types';

interface Props {
  user?: CurrentUser;
  loading: boolean;
  busy: boolean;
  dirty: boolean;
  error: boolean;
}

export default function StatusBar({
  user, loading, busy, dirty, error,
}: Props) {
  const account = loading
    ? 'アカウント読み込み中'
    : user?.name || user?.email || 'アカウント取得不可';

  const state = busy ? '保存中'
    : loading ? '読み込み中'
    : error ? 'エラーあり'
    : dirty ? '未保存'
    : '準備完了';

  return createPortal(
    <footer className="statusbar shared-statusbar" aria-label="共通ステータスバー">
      <span className="statusbar-project">
        <GitBranch size={13} />
        {__PROJECT__}
      </span>

      <span className="statusbar-state" role="status">
        {busy || loading
          ? <LoaderCircle size={13} className="animate-spin" />
          : error ? <AlertCircle size={13} /> : <Check size={13} />}
        {state}
      </span>

      <span className="statusbar-environment">
        {__MOCK__ ? 'モック / localStorage' : 'Google Apps Script'}
      </span>

      <span
        className="statusbar-account"
        title={user?.email ? `${account}\n${user.email}` : account}
      >
        <UserRound size={13} />
        <span className="statusbar-account-name">{account}</span>
      </span>
    </footer>,
    document.body,
  );
}
````

````src/api.ts
import type { Bootstrap, Comment, Issue, Repository } from './types';

const storageKey = `gas-issuedb:v1:${__PROJECT__}`;
const now = () => new Date().toISOString();
const pause = () => new Promise(resolve => setTimeout(resolve, 180));

function seed(): Bootstrap {
  const time = now();
  return {
    persons: [
      { id: 'p1', name: '佐藤', email: 'sato@example.com' },
      { id: 'p2', name: '鈴木', email: 'suzuki@example.com' },
    ],
    issues: [
      { id: 'sample-1', title: '課題管理アプリの画面構成を確認する',
        description: 'トップ画面と課題編集画面の基本的な操作を確認します。',
        status: '進行中', priority: '高', assigneeId: 'p1',
        dueDate: '', createdAt: time, updatedAt: time },
      { id: 'sample-2', title: 'プロジェクト別の接続設定を準備する',
        description: '.env.example をコピーして設定してください。',
        status: '未着手', priority: '中', assigneeId: 'p2',
        dueDate: '', createdAt: time, updatedAt: time },
      { id: 'sample-3', title: 'ローカルモックで動作を確認する',
        description: '保存したデータはブラウザー内に保持されます。',
        status: '完了', priority: '低', assigneeId: '',
        dueDate: '', createdAt: time, updatedAt: time },
    ],
    comments: [],
  };
}

function read(): Bootstrap {
  const raw = localStorage.getItem(storageKey);
  if (!raw) return seed();
  const data = JSON.parse(raw) as Bootstrap;
  if (![data.issues, data.comments, data.persons].every(Array.isArray)) {
    throw new Error('モックデータが破損しています。localStorage を確認してください。');
  }
  return data;
}

const mock: Repository = {
  async load() {
    await pause();
    return {
      ...read(),
      currentUser: {
        name: 'ローカルユーザー（モック）',
        email: '',
      },
    };
  },
  async save(issue) {
    await pause();
    const data = read();
    const existing = data.issues.find(item => item.id === issue.id);
    if (existing && existing.updatedAt !== issue.updatedAt) {
      throw new Error('別の画面で更新されています。再読み込みしてください。');
    }
    const saved: Issue = { ...issue, title: issue.title.trim(),
      id: issue.id || crypto.randomUUID(),
      createdAt: existing?.createdAt || now(), updatedAt: now() };
    data.issues = [saved, ...data.issues.filter(item => item.id !== saved.id)];
    localStorage.setItem(storageKey, JSON.stringify(data));
    return saved;
  },
  async remove(id, updatedAt) {
    await pause();
    const data = read();
    const existing = data.issues.find(item => item.id === id);
    if (!existing) throw new Error('課題が見つかりません。');
    if (existing.updatedAt !== updatedAt) {
      throw new Error('別の画面で更新されています。再読み込みしてください。');
    }
    data.issues = data.issues.filter(item => item.id !== id);
    data.comments = data.comments.filter(item => item.issueId !== id);
    localStorage.setItem(storageKey, JSON.stringify(data));
  },
  async comment(issueId, body) {
    await pause();
    const data = read();
    if (!data.issues.some(issue => issue.id === issueId)) throw new Error('課題がありません。');
    const comment: Comment = { id: crypto.randomUUID(), issueId,
      body: body.trim(), author: 'ローカルユーザー', createdAt: now() };
    data.comments.push(comment);
    localStorage.setItem(storageKey, JSON.stringify(data));
    return comment;
  },
};

function call<T>(
  method: 'getBootstrap' | 'saveIssue' | 'addComment' | 'deleteIssue',
  ...args: unknown[]
): Promise<T> {
  return new Promise((resolve, reject) => {
    const run = window.google?.script?.run;
    if (!run) {
      reject(new Error('GAS の通信 API がありません。ローカルでは npm run dev を使用してください。'));
      return;
    }
    const runner = run
      .withSuccessHandler(value => resolve(value as T))
      .withFailureHandler(error => reject(new Error(error.message || '通信に失敗しました。')));
    if (method === 'getBootstrap') runner.getBootstrap();
    else if (method === 'saveIssue') runner.saveIssue(args[0]);
    else if (method === 'addComment') runner.addComment(String(args[0]), String(args[1]));
    else runner.deleteIssue(String(args[0]), String(args[1]));
  });
}

export const api: Repository = __MOCK__ ? mock : {
  load: () => call<Bootstrap>('getBootstrap'),
  save: issue => call<Issue>('saveIssue', issue),
  remove: (id, updatedAt) => call<void>('deleteIssue', id, updatedAt),
  comment: (id, body) => call<Comment>('addComment', id, body),
};
````

````src/env.d.ts
/// <reference types="vite/client" />
declare const __APP_TITLE__: string;
declare const __PROJECT__: string;
declare const __MOCK__: boolean;

interface GasRunner {
  withSuccessHandler(callback: (value: unknown) => void): GasRunner;
  withFailureHandler(callback: (error: { message?: string }) => void): GasRunner;
  getBootstrap(): void;
  saveIssue(issue: unknown): void;
  deleteIssue(id: string, updatedAt: string): void;
  addComment(issueId: string, body: string): void;
}

interface Window {
  google?: { script?: { run: GasRunner } };
}
````

````src/formatMarkdown.ts
import { format } from 'prettier/standalone';
import * as markdown from 'prettier/plugins/markdown';

export function formatMarkdown(value: string): Promise<string> {
  return format(value, {
    parser: 'markdown',
    plugins: [markdown],
    proseWrap: 'preserve',
    embeddedLanguageFormatting: 'off',
    endOfLine: 'lf',
    tabWidth: 2,
    printWidth: 100,
  });
}
````

````src/main.tsx
import React from 'react';
import { createRoot } from 'react-dom/client';
import App from './App';
import './style.css';

document.title = __APP_TITLE__;
createRoot(document.getElementById('root')!).render(
  <React.StrictMode><App /></React.StrictMode>,
);
````

````src/monaco.ts
import * as monaco from 'monaco-editor/esm/vs/editor/editor.api';
import EditorWorker from 'monaco-editor/esm/vs/editor/editor.worker?worker&inline';
import 'monaco-editor/esm/vs/basic-languages/markdown/markdown.contribution';

const environment = globalThis as typeof globalThis & {
  MonacoEnvironment?: monaco.Environment;
};

environment.MonacoEnvironment = {
  ...environment.MonacoEnvironment,
  getWorker() {
    return new EditorWorker();
  },
};

export { monaco };
````

````src/style.css
@import "tailwindcss";

:root {
  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", "Noto Sans JP", sans-serif;
  color: #d4d4d4;
  background: #1e1e1e;
  color-scheme: dark;
  font-size: 13px;
}
* { box-sizing: border-box; }
body { margin: 0; }
button, input, select, textarea { font: inherit; }
button { cursor: pointer; }
button:disabled { opacity: .45; cursor: not-allowed; }
button:focus-visible, input:focus-visible, select:focus-visible, textarea:focus-visible {
  outline: 2px solid #38bdf8; outline-offset: 2px;
}
input, textarea, select {
  border: 1px solid #454545; border-radius: 4px; background: #252526;
  padding: 9px 11px; color: #ddd; min-width: 0;
}
textarea { width: 100%; resize: vertical; }
.app-shell { height: 100dvh; display: flex; flex-direction: column; overflow: hidden; }
.topbar {
  height: 40px; flex-shrink: 0; display: flex; align-items: center;
  gap: 10px; padding: 0 16px; background: #323233; border-bottom: 1px solid #171717;
}
.topbar-subtitle { color: #969696; white-space: nowrap; }
.mode { font-size: 10px; letter-spacing: .08em; color: #aaa; white-space: nowrap; }
.workspace { display: flex; flex: 1; min-height: 0; }
.activitybar {
  width: 48px; flex-shrink: 0; background: #333;
  display: flex; align-items: center; flex-direction: column; gap: 8px; padding-top: 12px;
}
.activitybar button { padding: 9px; color: #bcbcbc; border-radius: 4px; }
.activitybar button:hover { color: white; background: #444; }
.sidebar { width: 210px; flex-shrink: 0; background: #252526; border-right: 1px solid #171717; }
.sidebar-heading { padding: 18px 16px; font-size: 11px; letter-spacing: .09em; }
.sidebar-item {
  display: flex; align-items: center; gap: 9px; width: 100%;
  padding: 9px 16px; background: #37373d; text-align: left;
}
.main-panel { min-width: 0; flex: 1; display: flex; flex-direction: column; }
.tabbar { height: 36px; background: #252526; display: flex; flex-shrink: 0; }
.tab {
  display: flex; align-items: center; gap: 8px; padding: 0 18px;
  background: #1e1e1e; border-top: 1px solid #007acc; font-size: 12px;
}
.content { flex: 1; overflow: auto; padding: 30px clamp(16px, 3vw, 48px); }
.content > div { max-width: 1360px; margin: auto; }
.page-heading { display: flex; justify-content: space-between; align-items: center; gap: 16px; margin-bottom: 28px; }
h1 { font-size: 24px; font-weight: 600; margin: 4px 0 8px; }
h2 { font-size: 12px; color: #aaa; padding-bottom: 12px; border-bottom: 1px solid #3c3c3c; }
.eyebrow { color: #777; font-size: 10px; letter-spacing: .16em; margin-bottom: 8px; }
.primary, .secondary {
  display: inline-flex; align-items: center; justify-content: center;
  gap: 7px; padding: 8px 13px; border-radius: 4px; white-space: nowrap;
}
.primary { background: #0e639c; color: white; border: 1px solid #147ab5; }
.primary:hover:not(:disabled) { background: #1177bb; }
.secondary { background: #303033; border: 1px solid #484848; }
.secondary:hover:not(:disabled) { background: #3a3a3d; }
.toolbar { display: flex; align-items: center; flex-wrap: wrap; gap: 10px; margin-bottom: 18px; }
.searchbox {
  display: flex; align-items: center; gap: 8px; padding: 0 11px;
  border: 1px solid #454545; background: #252526; border-radius: 4px;
  flex: 1; min-width: 180px; color: #888;
}
.searchbox input { border: 0; background: transparent; width: 100%; padding-left: 0; }
.table-scroll { overflow-x: auto; border: 1px solid #333; border-radius: 5px; }
table { width: 100%; border-collapse: collapse; text-align: left; white-space: nowrap; }
th { background: #252526; color: #999; font-weight: 500; font-size: 11px; padding: 12px 16px; }
td { padding: 14px 16px; border-top: 1px solid #303030; font-size: 12px; }
tbody tr:hover { background: #25252a; }
.issue-link { display: flex; align-items: center; gap: 10px; text-align: left; }
.issue-link:hover { color: #7dd3fc; }
.badge { padding: 3px 8px; background: #31363e; border: 1px solid #46515e; border-radius: 4px; font-size: 11px; }
.badge.done { color: #91d6b1; background: #203b31; border-color: #305442; }
.editor-grid { display: grid; grid-template-columns: minmax(0, 1fr) 250px; gap: 32px; border: 0; margin: 0; padding: 0; min-width: 0; }
.editor-grid section { min-width: 0; }
.field { display: flex; flex-direction: column; gap: 8px; color: #aaa; font-size: 12px; }
.field input, .field textarea, .field select { color: #ddd; font-size: 13px; }
.properties { background: #252526; padding: 20px; border: 1px solid #333; border-radius: 5px; align-self: start; }
.back-link { display: flex; align-items: center; gap: 6px; color: #888; margin-bottom: 10px; font-size: 12px; }
.comments-heading { display: flex; align-items: center; gap: 8px; padding-top: 12px; border-top: 1px solid #333; }
.comment { background: #252526; border: 1px solid #363636; border-radius: 4px; padding: 14px; }
.empty { padding: 60px 20px; color: #888; display: flex; align-items: center; justify-content: center; gap: 12px; }
.error-banner { background: #4a2424; color: #ffc2c2; padding: 12px 18px; display: flex; justify-content: space-between; gap: 12px; }
.statusbar { height: 25px; flex-shrink: 0; display: flex; align-items: center; gap: 20px; padding: 0 12px; background: #007acc; color: white; font-size: 11px; }
@media (max-width: 1000px) {
  .sidebar { width: 170px; }
  .editor-grid { grid-template-columns: minmax(0, 1fr); gap: 24px; }
}
@media (max-width: 680px) {
  .sidebar, .topbar-subtitle { display: none; }
  .activitybar { width: 42px; }
  .content { padding: 20px 14px; }
  .page-heading { align-items: flex-start; }
  h1 { font-size: 21px; }
  .statusbar { gap: 12px; }
}
@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after { animation: none !important; transition: none !important; }
}

/* sidebar-resize:start */
.sidebar {
  width: var(--sidebar-width, 210px);
  min-width: 160px;
  max-width: 480px;
  border-right: 0;
}
.sidebar-resizer {
  position: relative;
  z-index: 5;
  flex: 0 0 5px;
  align-self: stretch;
  cursor: col-resize;
  background: #171717;
  outline: none;
  user-select: none;
}
.sidebar-resizer::after {
  content: "";
  position: absolute;
  inset: 0 1px;
  background: transparent;
  transition: background-color 120ms ease;
}
.sidebar-resizer:hover::after,
.sidebar-resizer:focus-visible::after,
.sidebar-resizer.is-dragging::after {
  background: #007acc;
}
.sidebar-resizer:focus-visible {
  outline: 1px solid #38bdf8;
  outline-offset: -1px;
}
@media (max-width: 680px) {
  .sidebar-resizer {
    display: none;
  }
}
/* sidebar-resize:end */

/* activity-menu:start */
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
/* activity-menu:end */

/* dynamic-sidebar:start */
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
/* dynamic-sidebar:end */

/* fullscreen-issue-modal */
.issue-modal {
  position: fixed;
  inset: 0;
  z-index: 1000;
  display: flex;
  flex-direction: column;
  height: 100dvh;
  min-width: 0;
  background: #1e1e1e;
  color: #d4d4d4;
}
.issue-modal-topbar {
  display: flex;
  flex-wrap: nowrap;
  align-items: center;
  gap: 12px;
  min-height: 60px;
  flex-shrink: 0;
  padding: 10px 20px;
  border-bottom: 1px solid #404044;
  background: #2b2b2e;
}
.issue-modal-title {
  flex: 1 1 0;
  min-width: 0;
  width: 0;
  padding: 8px 10px;
  border-color: transparent;
  background: transparent;
  font-size: 18px;
  font-weight: 500;
  text-overflow: ellipsis;
}
.issue-modal-title:hover,
.issue-modal-title:focus {
  background: #252526;
  border-color: #555;
}
.issue-modal-topbar > button {
  flex-shrink: 0;
}
.issue-modal-unsaved {
  flex-shrink: 0;
  color: #b7b7b7;
  font-size: 10px;
}
.issue-modal-close {
  display: flex;
  align-items: center;
  justify-content: center;
  width: 34px;
  height: 34px;
  border-radius: 4px;
  color: #ccc;
}
.issue-modal-close:hover:not(:disabled) {
  background: #48484c;
  color: white;
}
.issue-modal-error {
  flex-shrink: 0;
  max-height: 120px;
  overflow-y: auto;
  padding: 10px 20px;
  background: #4a2424;
  color: #ffc2c2;
}
.issue-modal-body {
  display: grid;
  grid-template-columns: minmax(0, 1fr) 280px;
  flex: 1;
  min-height: 0;
  overflow: hidden;
}
.issue-modal-main {
  min-width: 0;
  overflow-y: auto;
  padding: 28px clamp(20px, 3vw, 48px);
}
.issue-modal-main > .field > textarea {
  min-height: 260px;
}
.issue-modal-comments {
  margin-top: 30px;
}
.issue-modal-section-title {
  display: flex;
  align-items: center;
  gap: 8px;
  padding-bottom: 14px;
  margin-bottom: 20px;
  font-size: 13px;
  color: #ccc;
}
.issue-modal-sub {
  min-width: 0;
  overflow-y: auto;
  padding: 26px 20px;
  border-left: 1px solid #3c3c3c;
  background: #252526;
}
.issue-modal-fields {
  display: flex;
  flex-direction: column;
  gap: 22px;
  margin: 0;
  padding: 0;
  border: 0;
  min-width: 0;
}
.issue-modal-metadata {
  display: flex;
  flex-direction: column;
  gap: 10px;
  margin-top: 28px;
  padding-top: 20px;
  border-top: 1px solid #3c3c3c;
  color: #888;
  font-size: 11px;
  overflow-wrap: anywhere;
}
.issue-delete-button {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  width: 100%;
  margin-top: 26px;
  padding: 9px 14px;
  border: 1px solid #c44747;
  border-radius: 4px;
  background: #ac3030;
  color: #ffffff;
}
.issue-delete-button:hover:not(:disabled) {
  background: #c33b3b;
}
@media (max-width: 680px) {
  .issue-modal-topbar {
    gap: 6px;
    padding: 8px 10px;
  }
  .issue-modal-title {
    font-size: 15px;
    padding: 8px 4px;
  }
  .issue-modal-body {
    display: block;
    overflow-y: auto;
  }
  .issue-modal-main,
  .issue-modal-sub {
    overflow: visible;
    padding: 20px 16px;
  }
  .issue-modal-sub {
    border-left: 0;
    border-top: 1px solid #3c3c3c;
  }
}

/* shared-statusbar:v1 */
:root {
  --statusbar-height: 25px;
}
.app-shell {
  height: calc(100dvh - var(--statusbar-height));
}
.shared-statusbar {
  position: fixed;
  inset: auto 0 0;
  z-index: 1100;
  height: var(--statusbar-height);
  min-width: 0;
  gap: 18px;
}
.statusbar-project,
.statusbar-state,
.statusbar-account {
  display: flex;
  align-items: center;
  gap: 5px;
  min-width: 0;
}
.statusbar-project,
.statusbar-state {
  flex-shrink: 0;
}
.statusbar-project {
  max-width: 25vw;
  overflow: hidden;
  white-space: nowrap;
}
.statusbar-environment {
  margin-left: auto;
  white-space: nowrap;
}
.statusbar-account {
  max-width: 40vw;
  margin-left: auto;
}
.statusbar-account svg {
  flex-shrink: 0;
}
.statusbar-account-name {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.issue-modal {
  bottom: var(--statusbar-height);
  height: calc(100dvh - var(--statusbar-height));
}
@media (max-width: 680px) {
  .shared-statusbar {
    gap: 10px;
    padding: 0 8px;
  }
  .statusbar-environment {
    display: none;
  }
  .statusbar-account {
    max-width: 45vw;
  }
}

/* colored-pill-toggles:v1 */
.pill-field {
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;
}
.pill-field-label {
  color: #aaa;
  font-size: 12px;
}
.pill-group {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.pill-option {
  --pill-text: #c4c4ca;
  --pill-border: #62626c;
  --pill-hover: #34343b;
  --pill-selected: #42424b;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 5px;
  min-height: 32px;
  padding: 5px 10px;
  border: 1px solid var(--pill-border);
  border-radius: 999px;
  background: transparent;
  color: var(--pill-text);
  font-size: 12px;
  line-height: 1.4;
  white-space: nowrap;
  transition: background-color 120ms ease, box-shadow 120ms ease;
}
.pill-blue {
  --pill-text: #a4d8ff;
  --pill-border: #397fae;
  --pill-hover: #20394c;
  --pill-selected: #164b70;
}
.pill-amber {
  --pill-text: #f3d48c;
  --pill-border: #9c7d36;
  --pill-hover: #40371f;
  --pill-selected: #59451c;
}
.pill-green {
  --pill-text: #a2e3be;
  --pill-border: #438360;
  --pill-hover: #243d30;
  --pill-selected: #24513b;
}
.pill-red {
  --pill-text: #ffb6b6;
  --pill-border: #a65c5c;
  --pill-hover: #462929;
  --pill-selected: #6a3030;
}
.pill-option:hover:not(:disabled) {
  background: var(--pill-hover);
}
.pill-option.is-selected {
  background: var(--pill-selected);
  box-shadow: inset 0 0 0 1px var(--pill-border);
  font-weight: 600;
}
.pill-option.is-selected:hover:not(:disabled) {
  background: var(--pill-selected);
}
.pill-option:focus-visible {
  outline: 2px solid #e0f2fe;
  outline-offset: 3px;
}
/* pill-selection-style:start */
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
/* pill-selection-style:end */

/* due-date-pills:v1 */
.due-date-field {
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;
}
.due-date-heading {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  min-height: 26px;
}
.due-date-clear {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 26px;
  height: 26px;
  border: 1px solid transparent;
  border-radius: 4px;
  background: transparent;
  color: #a1a1aa;
}
.due-date-clear:hover:not(:disabled) {
  border-color: #884747;
  background: #482828;
  color: #ffb6b6;
}
.due-date-clear:disabled {
  opacity: .3;
}
.due-date-input-label {
  margin-top: 2px;
  font-size: 11px;
}
.due-date-input-label input {
  width: 100%;
  min-width: 0;
}
.due-date-value {
  margin: 0;
  color: #999;
  font-size: 11px;
  font-variant-numeric: tabular-nums;
}
.due-date-value.is-overdue {
  color: #ffaaaa;
}

/* due-date-layout:start */
.due-date-actions {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
}
.due-date-actions .pill-option {
  padding: 6px 10px;
}
.due-date-custom-actions {
  display: inline-flex;
  flex: 0 0 auto;
  align-items: center;
  gap: 4px;
  white-space: nowrap;
}
.due-date-custom-actions .due-date-clear {
  flex: 0 0 24px;
  width: 24px;
  height: 28px;
}
.due-date-input-row {
  display: flex;
  align-items: center;
  gap: 8px;
  min-width: 0;
}
.due-date-input-row > input {
  flex: 1 1 0;
  min-width: 0;
  width: 0;
  padding: 8px 6px;
  font-size: 12px;
}
.due-date-overdue-slot {
  display: inline-flex;
  flex: 0 0 52px;
  align-items: center;
  min-height: 20px;
}
.due-date-overdue {
  color: #ff8585;
  font-size: 11px;
  font-weight: 600;
  white-space: nowrap;
}
/* due-date-layout:end */

/* issue-column-resize:start */
.issue-modal-body {
  grid-template-columns:
    minmax(0, 1fr)
    5px
    min(var(--issue-right-width, 280px), 55vw);
}
.issue-modal-sub {
  border-left: 0;
}
.issue-column-resizer {
  position: relative;
  z-index: 1;
  min-width: 0;
  align-self: stretch;
  background: #353539;
  cursor: col-resize;
  touch-action: none;
  user-select: none;
}
.issue-column-resizer::after {
  content: "";
  position: absolute;
  inset: 0 1px;
  background: transparent;
  transition: background-color 120ms ease;
}
.issue-column-resizer:hover::after,
.issue-column-resizer:focus-visible::after,
.issue-column-resizer.is-dragging::after {
  background: #38bdf8;
}
.issue-column-resizer:focus-visible {
  outline: 1px solid #7dd3fc;
  outline-offset: -1px;
}
@media (max-width: 680px) {
  .issue-column-resizer {
    display: none;
  }
  .issue-modal-sub {
    border-top: 1px solid #3c3c3c;
  }
}
/* issue-column-resize:end */

/* comment-author-header:start */
.comment-header {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  column-gap: 8px;
  row-gap: 3px;
  margin-bottom: 10px;
  color: #92929c;
  font-size: 11px;
  line-height: 1.6;
  overflow-wrap: anywhere;
}
.comment-header time {
  font-variant-numeric: tabular-nums;
}
.comment-author {
  color: #d4d4d8;
  font-weight: 500;
}
/* comment-author-header:end */

/* monaco-markdown-content:v1 */
.markdown-content-field {
  min-width: 0;
}
.markdown-content-heading {
  display: flex;
  align-items: center;
  gap: 7px;
  min-height: 28px;
  margin-bottom: 8px;
  color: #aaa;
  font-size: 12px;
}
.markdown-format-button {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 27px;
  height: 27px;
  border: 1px solid transparent;
  border-radius: 4px;
  background: transparent;
  color: #aaa;
}
.markdown-format-button:hover:not(:disabled) {
  border-color: #475569;
  background: #293744;
  color: #7dd3fc;
}
.markdown-language-label {
  margin-left: auto;
  color: #777;
  font-size: 10px;
}
.markdown-editor-frame {
  position: relative;
  height: clamp(300px, 48dvh, 720px);
  min-height: 220px;
  overflow: hidden;
  resize: vertical;
  border: 1px solid #454545;
  border-radius: 4px;
  background: #1e1e1e;
}
.markdown-editor-frame:focus-within {
  border-color: #38bdf8;
}
.markdown-editor-host {
  position: absolute;
  inset: 0;
}
.markdown-content-footer {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 5px 12px;
  margin-top: 7px;
  color: #777;
  font-size: 10px;
}
.markdown-format-error {
  margin-top: 8px;
  color: #ffb6b6;
  font-size: 12px;
  white-space: pre-wrap;
  overflow-wrap: anywhere;
}

/* issue-comment-count:start */
.issue-comments-column {
  width: 100px;
  white-space: nowrap;
}
.issue-comment-count {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  color: #777780;
  vertical-align: middle;
}
.issue-comment-count-badge {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-width: 23px;
  height: 20px;
  padding: 0 6px;
  border: 1px solid #44444b;
  border-radius: 999px;
  background: #2b2b30;
  color: #9999a3;
  font-size: 11px;
  line-height: 1;
  font-variant-numeric: tabular-nums;
}
.issue-comment-count.has-comments {
  color: #7dd3fc;
}
.issue-comment-count.has-comments .issue-comment-count-badge {
  border-color: #356582;
  background: #203d50;
  color: #bae6fd;
}
/* issue-comment-count:end */
````

````src/types.ts
export const statuses = ['未着手', '進行中', '保留', '完了'] as const;
export const priorities = ['低', '中', '高'] as const;
export type Status = typeof statuses[number];
export type Priority = typeof priorities[number];

export interface Issue {
  id: string;
  title: string;
  description: string;
  status: Status;
  priority: Priority;
  assigneeId: string;
  dueDate: string;
  createdAt: string;
  updatedAt: string;
}

export interface Comment {
  id: string;
  issueId: string;
  body: string;
  author: string;
  createdAt: string;
}

export interface Person {
  id: string;
  name: string;
  email: string;
}

export interface CurrentUser {
  name: string;
  email: string;
}

export interface Bootstrap {
  currentUser?: CurrentUser;
  issues: Issue[];
  comments: Comment[];
  persons: Person[];
}

export interface Repository {
  load(): Promise<Bootstrap>;
  save(issue: Issue): Promise<Issue>;
  remove(id: string, updatedAt: string): Promise<void>;
  comment(issueId: string, body: string): Promise<Comment>;
}
````

