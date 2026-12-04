#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

command -v node >/dev/null || { print -u2 'Node.js が必要です。'; exit 1; }
command -v npm >/dev/null || { print -u2 'npm が必要です。'; exit 1; }

node --input-type=module -e '
const [major, minor] = process.versions.node.split(".").map(Number);
if (!(major === 20 && minor >= 19 || major === 22 && minor >= 12 || major > 22)) {
  throw new Error("Node.js 20.19+ または 22.12+ を使用してください。");
}
'

if [[ -n "$(git status --porcelain --untracked-files=all -- . ':!gemini-scripts/001-initialize-issue-app.sh')" ]]; then
  print -u2 '未コミットの変更があります。コミットまたは退避してから実行してください。'
  git status --short
  exit 1
fi

mkdir -p src scripts gas

cat > .gitignore <<'EOF'
node_modules/
dist/
.env
.env.local
.env.*.local
.clasp.json
.DS_Store
*.tsbuildinfo
EOF

cat > .env.example <<'EOF'
# アプリケーションタイトル
TITLE =
# スプレッドシートID
SPREADSHEET_ID =
# スプレッドシート／シート名：課題リスト
SPREADSHEET_ISSUE_SHEET = ISSUE
# スプレッドシート／シート名：コメント
SPREADSHEET_COMMENT_SHEET = COMMENT
# スプレッドシート／シート名：担当リスト
SPREADSHEET_PERSON_SHEET = PERSON
# 画像データ配置用ディレクトリID
DATA_DIR_ID =
# Google Apps Script ID
GAS_SCRIPT_ID =
EOF

cat > package.json <<'EOF'
{
  "name": "gas-issuedb",
  "version": "0.1.0",
  "private": true,
  "type": "module",
  "scripts": {
    "dev": "node scripts/project.mjs dev",
    "typecheck": "tsc --noEmit",
    "build": "node scripts/project.mjs build",
    "build:mock": "node scripts/project.mjs mock",
    "push": "node scripts/project.mjs push",
    "clasp:login": "clasp login"
  },
  "dependencies": {
    "framer-motion": "^12.0.0",
    "lucide-react": "^0.468.0",
    "react": "^19.0.0",
    "react-dom": "^19.0.0"
  },
  "devDependencies": {
    "@google/clasp": "^3.0.0",
    "@tailwindcss/vite": "^4.0.0",
    "@types/node": "^22.0.0",
    "@types/react": "^19.0.0",
    "@types/react-dom": "^19.0.0",
    "@vitejs/plugin-react": "^4.4.0",
    "dotenv": "^16.4.0",
    "tailwindcss": "^4.0.0",
    "typescript": "~5.7.0",
    "vite": "^6.3.0",
    "vite-plugin-singlefile": "^2.3.0"
  }
}
EOF

cat > tsconfig.json <<'EOF'
{
  "compilerOptions": {
    "target": "ES2022",
    "lib": ["ES2022", "DOM", "DOM.Iterable"],
    "module": "ESNext",
    "moduleResolution": "Bundler",
    "jsx": "react-jsx",
    "strict": true,
    "skipLibCheck": true,
    "esModuleInterop": true,
    "resolveJsonModule": true,
    "isolatedModules": true,
    "noEmit": true,
    "types": ["vite/client", "node"]
  },
  "include": ["src", "vite.config.ts"]
}
EOF

cat > vite.config.ts <<'EOF'
import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';
import { viteSingleFile } from 'vite-plugin-singlefile';

export default defineConfig({
  plugins: [react(), tailwindcss(), viteSingleFile()],
  envDir: false,
  define: {
    __APP_TITLE__: JSON.stringify(process.env.ISSUEDB_TITLE || 'Issue DB'),
    __PROJECT__: JSON.stringify(process.env.ISSUEDB_PROJECT || 'mock'),
    __MOCK__: JSON.stringify(process.env.ISSUEDB_MOCK !== 'false'),
  },
  build: {
    outDir: 'dist',
    emptyOutDir: true,
    target: 'es2020',
  },
});
EOF

cat > index.html <<'EOF'
<!doctype html>
<html lang="ja">
  <head>
    <meta charset="UTF-8" />
    <base target="_top" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
    <title>Issue DB</title>
  </head>
  <body>
    <div id="root"></div>
    <script type="module" src="/src/main.tsx"></script>
  </body>
</html>
EOF

cat > scripts/project.mjs <<'EOF'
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

const production = ['build', 'push'].includes(action);
const fields = [
  'TITLE', 'SPREADSHEET_ID', 'SPREADSHEET_ISSUE_SHEET',
  'SPREADSHEET_COMMENT_SHEET', 'SPREADSHEET_PERSON_SHEET',
  'DATA_DIR_ID', 'GAS_SCRIPT_ID',
];

if (production) {
  const missing = fields.filter(key => !config[key]?.trim());
  if (missing.length) throw new Error(`必須設定が空です: ${missing.join(', ')}`);
  const sheets = fields.filter(key => key.startsWith('SPREADSHEET_') && key.endsWith('_SHEET'))
    .map(key => config[key]);
  if (new Set(sheets).size !== sheets.length) {
    throw new Error('ISSUE / COMMENT / PERSON のシート名は別々にしてください。');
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
EOF

cat > src/env.d.ts <<'EOF'
/// <reference types="vite/client" />
declare const __APP_TITLE__: string;
declare const __PROJECT__: string;
declare const __MOCK__: boolean;

interface GasRunner {
  withSuccessHandler(callback: (value: unknown) => void): GasRunner;
  withFailureHandler(callback: (error: { message?: string }) => void): GasRunner;
  getBootstrap(): void;
  saveIssue(issue: unknown): void;
  addComment(issueId: string, body: string): void;
}

interface Window {
  google?: { script?: { run: GasRunner } };
}
EOF

cat > src/types.ts <<'EOF'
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

export interface Bootstrap {
  issues: Issue[];
  comments: Comment[];
  persons: Person[];
}

export interface Repository {
  load(): Promise<Bootstrap>;
  save(issue: Issue): Promise<Issue>;
  comment(issueId: string, body: string): Promise<Comment>;
}
EOF

cat > src/api.ts <<'EOF'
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
    return read();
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
  method: 'getBootstrap' | 'saveIssue' | 'addComment',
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
    else runner.addComment(String(args[0]), String(args[1]));
  });
}

export const api: Repository = __MOCK__ ? mock : {
  load: () => call<Bootstrap>('getBootstrap'),
  save: issue => call<Issue>('saveIssue', issue),
  comment: (id, body) => call<Comment>('addComment', id, body),
};
EOF

cat > src/main.tsx <<'EOF'
import React from 'react';
import { createRoot } from 'react-dom/client';
import App from './App';
import './style.css';

document.title = __APP_TITLE__;
createRoot(document.getElementById('root')!).render(
  <React.StrictMode><App /></React.StrictMode>,
);
EOF

cat > src/App.tsx <<'EOF'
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
  const [status, setStatus] = useState('');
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
    (!status || issue.status === status) &&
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
          <button title="課題一覧" aria-label="課題一覧"
            onClick={() => navigate('#/')}><ListTodo /></button>
          <button title="課題を作成" aria-label="課題を作成"
            onClick={() => navigate('#/issues/new')}><Plus /></button>
        </nav>

        <aside className="sidebar">
          <div className="sidebar-heading">EXPLORER</div>
          <div className="px-4 py-3 text-xs text-zinc-400">ワークスペース</div>
          <button className="sidebar-item" onClick={() => navigate('#/')}>
            <ListTodo size={16} /> 課題リスト
            <span className="ml-auto text-zinc-500">{data.issues.length}</span>
          </button>
          <div className="mt-8 px-4 text-xs text-zinc-500">進捗状況</div>
          <div className="px-4 py-3 text-sm text-zinc-400">
            {completed} / {data.issues.length} 件完了
            <div className="mt-3 h-1 overflow-hidden rounded bg-zinc-700">
              <div className="h-full bg-sky-500" style={{
                width: `${data.issues.length ? completed / data.issues.length * 100 : 0}%`,
              }} />
            </div>
          </div>
        </aside>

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
                      <button className="primary" onClick={() => navigate('#/issues/new')}>
                        <Plus size={16} /> 新規課題
                      </button>
                    </div>

                    <div className="toolbar">
                      <label className="searchbox">
                        <Search size={16} />
                        <input aria-label="課題を検索" placeholder="課題を検索..."
                          value={query} onChange={e => setQuery(e.target.value)} />
                      </label>
                      <select aria-label="ステータスで絞り込み"
                        value={status} onChange={e => setStatus(e.target.value)}>
                        <option value="">すべてのステータス</option>
                        {statuses.map(value => <option key={value}>{value}</option>)}
                      </select>
                      <button className="secondary" aria-label="再読み込み"
                        onClick={() => void load()}><RefreshCw size={16} /></button>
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
                  </>}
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
EOF

cat > src/style.css <<'EOF'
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
EOF

cat > gas/appsscript.json <<'EOF'
{
  "timeZone": "Asia/Tokyo",
  "dependencies": {},
  "exceptionLogging": "STACKDRIVER",
  "runtimeVersion": "V8",
  "oauthScopes": [
    "https://www.googleapis.com/auth/spreadsheets",
    "https://www.googleapis.com/auth/userinfo.email"
  ]
}
EOF

cat > gas/Code.js <<'EOF'
const ISSUE_HEADERS_ = [
  'id', 'title', 'description', 'status', 'priority',
  'assigneeId', 'dueDate', 'createdAt', 'updatedAt'
];
const COMMENT_HEADERS_ = ['id', 'issueId', 'body', 'author', 'createdAt'];
const PERSON_HEADERS_ = ['id', 'name', 'email'];

function doGet() {
  return HtmlService.createHtmlOutputFromFile('index')
    .setTitle(getConfig_().TITLE)
    .addMetaTag('viewport', 'width=device-width, initial-scale=1.0');
}

function withLock_(callback) {
  const lock = LockService.getScriptLock();
  lock.waitLock(30000);
  try { return callback(); }
  finally { lock.releaseLock(); }
}

function sheets_() {
  const config = getConfig_();
  const book = SpreadsheetApp.openById(config.SPREADSHEET_ID);
  function open(name, headers) {
    const sheet = book.getSheetByName(name) || book.insertSheet(name);
    if (sheet.getLastRow() === 0) {
      sheet.getRange(1, 1, 1, headers.length).setValues([headers]);
      sheet.setFrozenRows(1);
    }
    const actual = sheet.getRange(1, 1, 1, headers.length).getValues()[0];
    if (headers.some((value, index) => actual[index] !== value)) {
      throw new Error(name + ' のヘッダーが想定と異なります。既存データは変更しません。');
    }
    return sheet;
  }
  return {
    issues: open(config.SPREADSHEET_ISSUE_SHEET, ISSUE_HEADERS_),
    comments: open(config.SPREADSHEET_COMMENT_SHEET, COMMENT_HEADERS_),
    persons: open(config.SPREADSHEET_PERSON_SHEET, PERSON_HEADERS_)
  };
}

function rows_(sheet, headers) {
  if (sheet.getLastRow() < 2) return [];
  return sheet.getRange(2, 1, sheet.getLastRow() - 1, headers.length)
    .getValues()
    .map(function(values, index) {
      const result = { _row: index + 2 };
      headers.forEach(function(key, column) {
        const value = values[column];
        result[key] = value instanceof Date
          ? (key === 'dueDate'
              ? Utilities.formatDate(value, 'Asia/Tokyo', 'yyyy-MM-dd')
              : value.toISOString())
          : String(value == null ? '' : value);
      });
      return result;
    })
    .filter(function(row) { return row.id; });
}

function clean_(row) {
  const result = Object.assign({}, row);
  delete result._row;
  return result;
}

function text_(value, name, max, required) {
  if (typeof value !== 'string') throw new Error(name + ' の形式が不正です。');
  if (required && !value.trim()) throw new Error(name + ' は必須です。');
  if (value.length > max) throw new Error(name + ' が長すぎます。');
  return value;
}

// 数式として評価される文字列を、シートの文字列として保存します。
function cell_(value) {
  const text = String(value == null ? '' : value);
  return /^[=+\-@']/.test(text) ? "'" + text : text;
}

function write_(sheet, headers, row, rowNumber) {
  const values = headers.map(function(key) { return cell_(row[key]); });
  sheet.getRange(rowNumber || sheet.getLastRow() + 1, 1, 1, headers.length)
    .setNumberFormat('@')
    .setValues([values]);
  SpreadsheetApp.flush();
}

function getBootstrap() {
  return withLock_(function() {
    const sheets = sheets_();
    return {
      issues: rows_(sheets.issues, ISSUE_HEADERS_).map(clean_),
      comments: rows_(sheets.comments, COMMENT_HEADERS_).map(clean_),
      persons: rows_(sheets.persons, PERSON_HEADERS_).map(clean_)
    };
  });
}

function saveIssue(input) {
  return withLock_(function() {
    if (!input || typeof input !== 'object') throw new Error('入力が不正です。');
    const sheets = sheets_();
    const id = text_(input.id, '課題ID', 100, false);
    const existing = id
      ? rows_(sheets.issues, ISSUE_HEADERS_).find(function(row) { return row.id === id; })
      : null;
    if (id && !existing) throw new Error('課題が見つかりません。');
    if (existing && existing.updatedAt !== input.updatedAt) {
      throw new Error('別の画面で更新されています。内容を控えて再読み込みしてください。');
    }
    if (['未着手', '進行中', '保留', '完了'].indexOf(input.status) < 0) {
      throw new Error('ステータスが不正です。');
    }
    if (['低', '中', '高'].indexOf(input.priority) < 0) {
      throw new Error('優先度が不正です。');
    }
    const assigneeId = text_(input.assigneeId, '担当者', 100, false);
    if (assigneeId && !rows_(sheets.persons, PERSON_HEADERS_).some(function(person) {
      return person.id === assigneeId;
    })) throw new Error('担当者が存在しません。');

    const dueDate = text_(input.dueDate, '期限', 10, false);
    if (dueDate) {
      const date = new Date(dueDate + 'T00:00:00Z');
      if (!/^\d{4}-\d{2}-\d{2}$/.test(dueDate) ||
          isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== dueDate) {
        throw new Error('期限が不正です。');
      }
    }

    const now = new Date().toISOString();
    const saved = {
      id: existing ? existing.id : Utilities.getUuid(),
      title: text_(input.title, 'タイトル', 200, true).trim(),
      description: text_(input.description, '説明', 20000, false),
      status: input.status,
      priority: input.priority,
      assigneeId: assigneeId,
      dueDate: dueDate,
      createdAt: existing ? existing.createdAt : now,
      updatedAt: now
    };
    write_(sheets.issues, ISSUE_HEADERS_, saved, existing && existing._row);
    return saved;
  });
}

function addComment(issueId, body) {
  return withLock_(function() {
    const sheets = sheets_();
    text_(issueId, '課題ID', 100, true);
    if (!rows_(sheets.issues, ISSUE_HEADERS_).some(function(row) {
      return row.id === issueId;
    })) throw new Error('課題が存在しません。');
    const comment = {
      id: Utilities.getUuid(),
      issueId: issueId,
      body: text_(body, 'コメント', 10000, true).trim(),
      author: Session.getActiveUser().getEmail() || 'ユーザー',
      createdAt: new Date().toISOString()
    };
    write_(sheets.comments, COMMENT_HEADERS_, comment);
    return comment;
  });
}
EOF

# GAS の送信対象は dist のみ。ルートの初期ファイルは gas/ に移行します。
rm -f Code.js appsscript.json

cat > README.md <<'EOF'
# gas-issuedb

React / TypeScript / Vite / Tailwind CSS / Google Apps Script による課題管理アプリ。

## 開発

```sh
npm install
npm run dev
```

ローカルではモックデータを使用し、localStorage に保存します。
GAS・スプレッドシートへの通信は行いません。

```sh
cp .env.example .env.sample.local
npm run dev -- sample
```

プロジェクト指定時はタイトルとモック保存領域を切り替えます。
ローカル開発では空の接続IDを許容します。

## 検証

```sh
npm run typecheck
npm run build:mock
```

## GAS 用ビルド

.env.<project>.local の全項目を設定してください。

```sh
npm run build -- sample
```

- .env.<project>.local を直接読み込みます。
- 共通 .env / .env.local からの補完はしません。
- フロントエンドに埋め込む設定はタイトル・プロジェクト名・モック判定のみです。
- スプレッドシートID・DriveフォルダIDは GAS 側 Config.js に出力します。
- GAS_SCRIPT_ID は .clasp.json の送信先に使用します。
- dist、実設定ファイル、.clasp.json は Git 管理しません。
- dist は各ビルドで上書きします。

## GAS への送信

GAS プロジェクトをあらかじめ作成し、Apps Script API を有効にしてください。

```sh
npm run clasp:login
npm run push -- sample
```

対象の情報を表示し、プロジェクト名の入力後に clasp push します。
デプロイの作成・更新は自動化していません。
初回は Apps Script エディターで権限の承認と Web アプリのデプロイを行ってください。

想定運用:
- 実行ユーザー: デプロイしたユーザー
- アクセス対象: 組織内など、必要な利用者に限定
- アプリ内の利用者別権限制御: 未実装

GAS の push ではサーバー上のソースを更新します。
既存の GAS プロジェクトに送信する場合は、事前に既存ソースを確認してください。

## データ構成

初回アクセス時にシートとヘッダーを作成します。
既存シートのヘッダーが異なる場合はエラーで停止します。
新規の専用スプレッドシートを推奨します。

ISSUE:
id,title,description,status,priority,assigneeId,dueDate,createdAt,updatedAt

COMMENT:
id,issueId,body,author,createdAt

PERSON:
id,name,email

PERSON のデータ行はスプレッドシート上で登録します。
id は一意で空でない文字列にしてください。

例:
p1,佐藤,sato@example.com

ステータス: 未着手 / 進行中 / 保留 / 完了
優先度: 低 / 中 / 高
期限: YYYY-MM-DD
作成・更新日時: ISO 8601

保存時に更新日時を照合し、同じ GAS プロジェクト内ではロックで同時更新を保護します。
同じスプレッドシートを複数 GAS プロジェクトから同時更新する運用は対象外です。

コメント投稿者のメールアドレスを取得できない場合は「ユーザー」と表示します。

## 未実装

- 画像アップロード（DATA_DIR_ID は設定保持のみ）
- 課題の削除
- 担当者マスターの編集画面
- 利用者別の権限制御
- ページング、大量データ向けの最適化
- ブラウザーの戻る・進むによる遷移時の未保存確認
  （画面内の遷移・ページ離脱では確認します）
EOF

npm install
npm run typecheck
npm run build:mock

git add .
git commit -m '課題管理アプリの開発基盤と基本画面を追加'
