mkdir -p gemini-scripts

cat > gemini-scripts/011-share-statusbar-and-user.sh <<'SCRIPT'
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
SCRIPT

chmod +x gemini-scripts/011-share-statusbar-and-user.sh
zsh gemini-scripts/011-share-statusbar-and-user.sh