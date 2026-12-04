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
                          <th>担当者</th><th>期限</th>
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
                          </tr>
                        ))}</tbody>
                      </table>
                      {!filtered.length && <div className="empty">該当する課題がありません。</div>}
                    </div>
                  </> : draft ? <>
                    <div className="page-heading">
                      <div>
                        <button className="back-link" disabled={busy}
                          onClick={() => navigate('#/')}><ArrowLeft size={15} /> 課題リストに戻る</button>
                        <h1>{draft.id ? '課題を編集' : '新しい課題'}</h1>
                      </div>
                      <button className="primary" disabled={busy || !draft.title.trim()}
                        onClick={() => void save()}>
                        {busy ? <LoaderCircle size={16} className="animate-spin" /> : <Save size={16} />}
                        保存
                      </button>
                    </div>

                    <fieldset disabled={busy} className="editor-grid">
                      <section className="space-y-5">
                        <label className="field">タイトル
                          <input value={draft.title} maxLength={200} required
                            placeholder="課題のタイトルを入力"
                            onChange={e => update({ title: e.target.value })} />
                        </label>
                        <label className="field">説明
                          <textarea rows={10} value={draft.description} maxLength={20000}
                            placeholder="背景、対応内容、完了条件など"
                            onChange={e => update({ description: e.target.value })} />
                        </label>

                        <div className="comments-heading"><MessageSquare size={16} />
                          コメント <span className="text-zinc-500">{comments.length}</span>
                        </div>
                        {comments.map(item => <article key={item.id} className="comment">
                          <div className="mb-2 flex flex-wrap gap-3 text-xs text-zinc-500">
                            <span className="text-zinc-300">{item.author}</span>
                            <time>{formatDate(item.createdAt)}</time>
                          </div>
                          <p className="whitespace-pre-wrap break-words">{item.body}</p>
                        </article>)}
                        {draft.id ? <div className="space-y-3">
                          <textarea aria-label="新しいコメント" rows={3}
                            placeholder="コメントを入力..." maxLength={10000}
                            value={comment} onChange={e => setComment(e.target.value)} />
                          <button className="secondary" disabled={!comment.trim() || busy}
                            onClick={() => void postComment()}>コメントを追加</button>
                        </div> : <p className="text-sm text-zinc-500">
                          コメントは課題の保存後に追加できます。
                        </p>}
                      </section>

                      <section className="properties space-y-5">
                        <h2>プロパティ</h2>
                        <label className="field">ステータス
                          <select value={draft.status}
                            onChange={e => update({ status: e.target.value as Issue['status'] })}>
                            {statuses.map(value => <option key={value}>{value}</option>)}
                          </select>
                        </label>
                        <label className="field">優先度
                          <select value={draft.priority}
                            onChange={e => update({ priority: e.target.value as Issue['priority'] })}>
                            {priorities.map(value => <option key={value}>{value}</option>)}
                          </select>
                        </label>
                        <label className="field">担当者
                          <select value={draft.assigneeId}
                            onChange={e => update({ assigneeId: e.target.value })}>
                            <option value="">未割当</option>
                            {data.persons.map(person =>
                              <option key={person.id} value={person.id}>{person.name}</option>)}
                          </select>
                        </label>
                        <label className="field">期限
                          <input type="date" value={draft.dueDate}
                            onChange={e => update({ dueDate: e.target.value })} />
                        </label>
                        <div className="space-y-2 border-t border-zinc-700 pt-4 text-xs text-zinc-500">
                          <p>作成: {formatDate(draft.createdAt)}</p>
                          <p>更新: {formatDate(draft.updatedAt)}</p>
                        </div>
                      </section>
                    </fieldset>
                  </> : <div className="empty">
                    課題が見つかりません。
                    <button className="secondary" onClick={() => navigate('#/')}>一覧に戻る</button>
                  </div>}
                </motion.div>
              </AnimatePresence>
            )}
          </div>
        </main>
      </div>

      <footer className="statusbar">
        <span className="flex items-center gap-1"><GitBranch size={13} /> {__PROJECT__}</span>
        <span className="flex items-center gap-1"><Check size={13} />
          {busy ? '保存中' : loading ? '読み込み中' : dirty ? '未保存' : '準備完了'}
        </span>
        <span className="ml-auto">{__MOCK__ ? 'モック / localStorage' : 'Google Apps Script'}</span>
        <span>UTF-8</span>
      </footer>
    </div>
  );
}
