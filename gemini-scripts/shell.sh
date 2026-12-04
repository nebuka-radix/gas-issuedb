mkdir -p gemini-scripts

cat > gemini-scripts/016-design-database-schema.sh <<'SCRIPT'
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
SCRIPT

chmod +x gemini-scripts/016-design-database-schema.sh
zsh gemini-scripts/016-design-database-schema.sh