import IssuePresetButtons from './IssuePresetButtons';
import { applyIssuePreset, isIssuePreset, japanDay, myAssigneeIds } from './issuePresets';
import type { IssuePreset } from './issuePresets';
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
  const presetStorageKey = `gas-issuedb:issue-preset:v1:${__PROJECT__}`;
  const [presetStorageError, setPresetStorageError] = useState('');
  const [issuePreset, setIssuePreset] = useState<IssuePreset>(() => {
    try {
      const saved = localStorage.getItem(presetStorageKey);
      return isIssuePreset(saved) ? saved : 'incomplete';
    } catch { return 'incomplete'; }
  });
  const [today, setToday] = useState(() => japanDay());

  useEffect(() => {
    const refresh = () => setToday(japanDay());
    const timer = window.setInterval(refresh, 30000);
    window.addEventListener('focus', refresh);
    return () => {
      window.clearInterval(timer);
      window.removeEventListener('focus', refresh);
    };
  }, []);

  useEffect(() => {
    try {
      localStorage.setItem(presetStorageKey, issuePreset);
      setPresetStorageError('');
    } catch {
      setPresetStorageError('表示プリセットを保存できません。この画面内では引き続き利用できます。');
    }
  }, [issuePreset, presetStorageKey]);


  async function load(forceRefresh = false) {
    const started = performance.now();
    setLoading(true);
    setError('');
    try {
      const loaded = await api.load(forceRefresh);
      const received = performance.now();
      setData(loaded);
      console.info('[issuedb] bootstrap', {
        apiMs: Math.round(received - started),
        sinceNavigationMs: Math.round(received),
        forceRefresh,
        issues: loaded.issues.length,
        comments: loaded.comments.length,
      });
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
      console.info('[issuedb] bootstrap failed', { elapsedMs: Math.round(performance.now() - started) });
    } finally { setLoading(false); }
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
  const sortedIssues = applyIssuePreset(filtered, issuePreset, data, today);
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
                    void load(true);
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

                    

                    <IssuePresetButtons value={issuePreset} onChange={setIssuePreset} />
                    {issuePreset === 'assignedToMe' && myAssigneeIds(data).size === 0 && (
                      <p className="issue-preset-notice" role="status">
                        ログインユーザーのメールアドレスに一致する担当者が見つかりません。PERSON の登録を確認してください。モック環境では現在ユーザーのメールアドレス設定も必要です。
                      </p>
                    )}
                    {presetStorageError && <p className="issue-preset-notice" role="status">{presetStorageError}</p>}
                    <div className="table-scroll">
                      <table>
                        <thead><tr>
                          <th>課題</th><th>ステータス</th><th>優先度</th>
                          <th>担当者</th><th>期限</th><th className="issue-comments-column">コメント</th>
                        </tr></thead>
                        <tbody>{sortedIssues.map(issue => (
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
