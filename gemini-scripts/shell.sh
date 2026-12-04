mkdir -p gemini-scripts

cat > gemini-scripts/010-fullscreen-issue-modal.sh <<'SCRIPT'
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
SCRIPT

chmod +x gemini-scripts/010-fullscreen-issue-modal.sh
zsh gemini-scripts/010-fullscreen-issue-modal.sh