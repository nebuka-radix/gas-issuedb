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
