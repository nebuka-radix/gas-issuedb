mkdir -p gemini-scripts

cat > gemini-scripts/019-add-storage-backend-config.sh <<'SCRIPT'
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
SCRIPT

chmod +x gemini-scripts/019-add-storage-backend-config.sh
zsh gemini-scripts/019-add-storage-backend-config.sh