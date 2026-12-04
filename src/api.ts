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
    const savedAt = now();
    const completedAt = issue.status === '完了'
      ? existing?.status === '完了' ? existing.completedAt || '' : savedAt
      : '';
    const saved: Issue = { ...issue, completedAt, title: issue.title.trim(),
      id: issue.id || crypto.randomUUID(),
      createdAt: existing?.createdAt || savedAt, updatedAt: savedAt };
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
    if (method === 'getBootstrap') runner.getBootstrap(args[0] === true);
    else if (method === 'saveIssue') runner.saveIssue(args[0]);
    else if (method === 'addComment') runner.addComment(String(args[0]), String(args[1]));
    else runner.deleteIssue(String(args[0]), String(args[1]));
  });
}

export const api: Repository = __MOCK__ ? mock : {
  load: (forceRefresh = false) => call<Bootstrap>('getBootstrap', forceRefresh),
  save: issue => call<Issue>('saveIssue', issue),
  remove: (id, updatedAt) => call<void>('deleteIssue', id, updatedAt),
  comment: (id, body) => call<Comment>('addComment', id, body),
};
