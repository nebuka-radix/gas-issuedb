mkdir -p gemini-scripts

cat > gemini-scripts/017-normalize-schema-column-names.sh <<'SCRIPT'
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
SCRIPT

chmod +x gemini-scripts/017-normalize-schema-column-names.sh
zsh gemini-scripts/017-normalize-schema-column-names.sh