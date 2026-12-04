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
- テーブル名・既定シート名は小文字の snake_case とする
- 1行目 = 列名
- 2行目以降 = データ
- 列名は snake_case（スネークケース）とする
- 日時列のサフィックスは _on とする（created_on / updated_on / completed_on）
- 日付のみの列は意味に合わせて命名する（due_date）
- 操作者を表す列は _by とする（created_by）
- シート名は設定で変更可能とする
- 主キー・外部キー・一意制約・CHECK 制約は GAS 側で検証する
- ID は不透明な文字列として扱う
- 新規 ID はアプリ側で UUID を生成する
- 行番号を ID として使用しない

### シートと設定キー

| 論理テーブル | 既定シート名 | 設定キー                                 |
|--------------|--------------|------------------------------------------|
| issue        | issue        | SPREADSHEET_ISSUE_SHEET                  |
| comment      | comment      | SPREADSHEET_COMMENT_SHEET                |
| person       | person       | SPREADSHEET_PERSON_SHEET                 |
| attachment   | attachment   | SPREADSHEET_ATTACHMENT_SHEET（追加予定） |

画像本体は DATA_DIR_ID が指す Google Drive フォルダ配下に保存する。
シートには画像のメタデータと Drive ファイル ID を保存する。
Base64 データ・画像バイナリ・認証トークンはシートに保存しない。

## 3. 関連

```text
person 1 ─── 0..N issue
                 │
                 ├── 0..N comment
                 │          │
                 │          └── 0..N attachment
                 │
                 └── 0..N attachment
```

- issue.assignee_id は任意。空なら未割当。
- comment は必ず1つの issue に属する。
- attachment は必ず1つの issue に属する。
- attachment.comment_id が空なら課題本文の添付画像。
- attachment.comment_id がある場合はコメントの添付画像。
- コメント添付画像も同じ課題の画像として集計できる。
- コメント添付画像の issue_id は、参照するコメントの issue_id と一致させる。
- 同一の画像レコードを本文・コメントの両方に重複表示しない。

## 4. 論理 DDL

```sql
CREATE TABLE "person" (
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

CREATE TABLE "issue" (
    "id"          TEXT NOT NULL,
    "title"       TEXT NOT NULL,
    "description" TEXT NOT NULL DEFAULT '',
    "status"      TEXT NOT NULL DEFAULT '未着手',
    "priority"    TEXT NOT NULL DEFAULT '中',
    "assignee_id"  TEXT,
    "due_date"     DATE,
    "created_on"   TIMESTAMPTZ NOT NULL,
    "updated_on"   TIMESTAMPTZ NOT NULL,
    "completed_on" TIMESTAMPTZ,

    CONSTRAINT "pk_issue" PRIMARY KEY ("id"),
    CONSTRAINT "fk_issue_assignee"
        FOREIGN KEY ("assignee_id")
        REFERENCES "person" ("id")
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
    CONSTRAINT "ck_issue_updated_on"
        CHECK ("updated_on" >= "created_on"),
    CONSTRAINT "ck_issue_completion"
        CHECK (
            ("status" = '完了' AND "completed_on" IS NOT NULL)
            OR
            ("status" <> '完了' AND "completed_on" IS NULL)
        ),
    CONSTRAINT "ck_issue_completed_on"
        CHECK (
            "completed_on" IS NULL
            OR (
                "completed_on" >= "created_on"
                AND "completed_on" <= "updated_on"
            )
        )
);

CREATE TABLE "comment" (
    "id"        TEXT NOT NULL,
    "issue_id"   TEXT NOT NULL,
    "body"      TEXT NOT NULL,
    "author"    TEXT NOT NULL,
    "created_on" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "pk_comment" PRIMARY KEY ("id"),
    CONSTRAINT "uq_comment_id_issue" UNIQUE ("id", "issue_id"),
    CONSTRAINT "fk_comment_issue"
        FOREIGN KEY ("issue_id")
        REFERENCES "issue" ("id")
        ON DELETE CASCADE,

    CONSTRAINT "ck_comment_id" CHECK (length(trim("id")) > 0),
    CONSTRAINT "ck_comment_body"
        CHECK (length(trim("body")) BETWEEN 1 AND 10000),
    CONSTRAINT "ck_comment_author"
        CHECK (length(trim("author")) > 0)
);

CREATE TABLE "attachment" (
    "id"          TEXT NOT NULL,
    "issue_id"     TEXT NOT NULL,
    "comment_id"   TEXT,
    "drive_file_id" TEXT NOT NULL,
    "file_name"    TEXT NOT NULL,
    "mime_type"    TEXT NOT NULL,
    "size_bytes"   BIGINT NOT NULL,
    "alt_text"     TEXT NOT NULL DEFAULT '',
    "sort_order"   INTEGER NOT NULL DEFAULT 0,
    "created_by"   TEXT NOT NULL,
    "created_on"   TIMESTAMPTZ NOT NULL,

    CONSTRAINT "pk_attachment" PRIMARY KEY ("id"),
    CONSTRAINT "uq_attachment_drive_file" UNIQUE ("drive_file_id"),
    CONSTRAINT "fk_attachment_issue"
        FOREIGN KEY ("issue_id")
        REFERENCES "issue" ("id")
        ON DELETE CASCADE,
    CONSTRAINT "fk_attachment_comment"
        FOREIGN KEY ("comment_id", "issue_id")
        REFERENCES "comment" ("id", "issue_id")
        ON DELETE CASCADE,

    CONSTRAINT "ck_attachment_id"
        CHECK (length(trim("id")) > 0),
    CONSTRAINT "ck_attachment_drive_file"
        CHECK (length(trim("drive_file_id")) > 0),
    CONSTRAINT "ck_attachment_file_name"
        CHECK (length(trim("file_name")) BETWEEN 1 AND 255),
    CONSTRAINT "ck_attachment_mime_type"
        CHECK ("mime_type" IN (
            'image/jpeg',
            'image/png',
            'image/webp',
            'image/gif'
        )),
    CONSTRAINT "ck_attachment_size"
        CHECK ("size_bytes" > 0),
    CONSTRAINT "ck_attachment_alt_text"
        CHECK (length("alt_text") <= 1000),
    CONSTRAINT "ck_attachment_sort_order"
        CHECK ("sort_order" >= 0),
    CONSTRAINT "ck_attachment_created_by"
        CHECK (length(trim("created_by")) > 0)
);
```

添付画像の MIME タイプは初期仕様の許可リスト。
SVG 等は含めない。アップロード機能の実装時に実データも検証する。

## 5. スプレッドシートの列順

既存 GAS は列順を検証するため、以下の順序を契約とする。

### issue

```text
id,title,description,status,priority,assignee_id,due_date,created_on,updated_on,completed_on
```

| 列           | 内容                              | 空欄           |
|--------------|-----------------------------------|----------------|
| id           | 課題 ID                           | 不可           |
| title        | タイトル                          | 不可           |
| description  | 内容。UI 表記のみ「説明」から変更 | 可             |
| status       | 未着手・進行中・保留・完了        | 不可           |
| priority     | 低・中・高                        | 不可           |
| assignee_id  | person.id                         | 可：未割当     |
| due_date     | 期限。YYYY-MM-DD                  | 可：期限なし   |
| created_on   | 作成日時                          | 不可           |
| updated_on   | 更新日時・競合検知用              | 不可           |
| completed_on | 現在の完了状態になった日時        | 完了以外は空欄 |

### comment

```text
id,issue_id,body,author,created_on
```

author は投稿時点のメールアドレス。
取得できない場合は「ユーザー」とする。
person に登録されていない利用者の投稿も可能とするため、外部キーにしない。

コメント本文は必須。
画像のみのコメントは現時点では対象外とする。

### person

```text
id,name,email
```

email は保存時に前後の空白を除去し、小文字に正規化する。
空欄は複数許可するが、空欄以外のメールアドレスは重複させない。

ログイン情報として取得したメールアドレスと照合し、
一致した場合に name をステータスバーの表示名として使用する。
person は認証・認可のためのテーブルではない。

### attachment

```text
id,issue_id,comment_id,drive_file_id,file_name,mime_type,size_bytes,alt_text,sort_order,created_by,created_on
```

| 列            | 内容                                               |
|---------------|----------------------------------------------------|
| id            | 添付画像 ID                                        |
| issue_id      | 所属課題 ID。必須                                  |
| comment_id    | 所属コメント ID。本文添付の場合は空欄              |
| drive_file_id | Google Drive の画像ファイル ID                     |
| file_name     | アップロード元のファイル名                         |
| mime_type     | 検証済み画像形式                                   |
| size_bytes    | ファイルサイズ。正の整数                           |
| alt_text      | 画像の代替テキスト。任意                           |
| sort_order    | 同一添付先の表示順。0以上                          |
| created_by    | 登録時点のメールアドレス。取得不可時は「ユーザー」 |
| created_on    | 登録日時                                           |

同一添付先で sort_order が重複した場合は created_on、id の順で並べる。
Drive の共有 URL は永続化せず、drive_file_id を参照元とする。

## 6. 物理的な保存形式

| 論理型           | スプレッドシート上の形式 |
|------------------|--------------------------|
| TEXT             | 文字列                   |
| DATE             | YYYY-MM-DD の文字列      |
| TIMESTAMPTZ      | UTC の ISO 8601 文字列   |
| INTEGER / BIGINT | 整数の数値セル           |
| NULL             | 空欄                     |

日時例:

```text
2026-12-04T15:00:00.000Z
```

- 日時は GAS 側で生成する。クライアントの日時を信用しない。
- due_date は時刻・タイムゾーンを持たない日付として扱う。
- 日付セルの自動変換を避けるため DATE / TIMESTAMPTZ 列は文字列形式とする。
- 数値列は書き込み時に整数として検証する。
- ユーザー入力文字列を数式として評価させない。
- 文字列と数値を列型に応じて読み書きし、一律の文字列変換は行わない。

## 7. 完了日時の更新規則

| 保存前   | 保存後   | completed_on                 |
|----------|----------|------------------------------|
| 新規     | 完了以外 | 空欄                         |
| 新規     | 完了     | 作成・更新と同じサーバー日時 |
| 完了以外 | 完了     | 今回の更新日時               |
| 完了     | 完了     | 既存値を保持                 |
| 完了     | 完了以外 | 空欄に戻す                   |

- completed_on は「現在の完了状態になった日時」を表す。
- 完了後にタイトルや内容を変更しても completed_on は変更しない。
- 再オープン後に再完了した場合は、新しい完了日時を記録する。
- 過去の完了・再オープンの履歴は本設計では保持しない。
- completed_on をクライアントから任意指定することは許可しない。

## 8. 画面項目との対応

| 画面項目・機能             | 参照／保存先                                    |
|----------------------------|-------------------------------------------------|
| アプリタイトル             | .env の TITLE。DB 保存対象外                    |
| 課題タイトル               | issue.title                                     |
| 内容                       | issue.description                               |
| ステータス                 | issue.status                                    |
| 優先度                     | issue.priority                                  |
| 担当者                     | issue.assignee_id → person.id / name            |
| 期限・日付指定             | issue.due_date                                  |
| Today / Tomorrow           | 日付を計算して issue.due_date に保存            |
| 期限クリア                 | issue.due_date を空欄に更新                     |
| OverDue                    | status <> 完了 かつ due_date < 今日。保存しない |
| 作成・更新・完了日時       | issue.created_on / updated_on / completed_on    |
| コメント本文・投稿者・日時 | comment.body / author / created_on              |
| 本文の複数画像             | attachment。comment_id が空欄                   |
| コメントの複数画像         | attachment。comment_id が対象コメント ID        |
| 検索                       | issue.title / description を対象に算出          |
| ステータス絞り込み         | issue.status を対象に算出                       |
| ステータス別件数           | issue.status を集計                             |
| 完了件数・進捗率           | issue.status を集計                             |
| ログイン表示名             | 実行時のログイン情報と person.email を照合      |
| サイドバー幅               | プロジェクト別 localStorage。DB 保存対象外      |
| モック判定・プロジェクト名 | ビルド設定。DB 保存対象外                       |
| 保存中・未保存等の表示     | クライアント状態。DB 保存対象外                 |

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
失敗時に再試行できるよう、削除対象の drive_file_id を失わない設計を
画像機能の実装時に追加する。

### コメントの削除

コメント削除機能を実装する場合は、そのコメントの添付画像も削除対象とする。
課題本文に直接添付された画像は削除しない。

### 担当者の削除

参照中の課題の assignee_id を空欄にしてから担当者を削除する。
課題・コメント・画像は削除しない。

### 競合制御

- 課題の更新・削除は updated_on の一致を検証する。
- 検証と書き込みは同じ ScriptLock の中で実行する。
- 内容・プロパティ・添付画像の変更時は issue.updated_on を更新する。
- コメント追加のみでは issue.updated_on を変更しない。
- コメント添付画像の登録はコメント登録処理の一部として扱う。
- 同一スプレッドシートを複数 GAS プロジェクトから同時更新する運用は対象外。

スプレッドシートと Drive にまたがるトランザクションはない。
複数行操作・アップロードの途中失敗に備える補償処理は、
画像機能の実装時に設計する。

## 10. 現行実装からの変更点

この文書だけでは次の機能は実装されない。

1. .env.example に SPREADSHEET_ATTACHMENT_SHEET = attachment を追加する。
2. 設定の読み込み・必須検証・GAS 設定生成に添付画像シートを追加する。
3. ISSUE_HEADERS_ の末尾に completed_on を追加する。
4. 既存 issue のヘッダー・データを明示的な移行処理で更新する。
5. 完了日時のサーバー側更新規則を実装する。
6. attachment の読み書き・検証・画像アップロードを実装する。
7. Drive 操作の認可スコープと、画像閲覧・共有方式を設計する。
8. Bootstrap / Repository / モックデータに追加項目を反映する。
9. 課題削除に添付画像の削除処理を組み込む。
10. 完了日時を課題編集画面に表示する。

### 既存の完了済みデータの移行

既存データには実際の完了日時がないため、正確な値を復元できない。

- 非完了課題の completed_on は空欄とする。
- 完了済み課題は移行前にバックアップする。
- 実際の日時が確認できる場合は、その日時を設定する。
- 確認できない場合に updated_on 等を代用するかは、移行時に明示承認する。
- 推定値を実際の完了日時として無断で設定しない。
- completed_on を持たない完了課題を残したまま、新制約の運用を開始しない。

### 追加仕様が必要な事項

- 画像1件あたりの最大サイズ、課題ごとの件数・合計容量上限
- 画像の閲覧権限と安全な配信方式
- Drive 削除失敗時の再試行記録
- アップロード成功・メタデータ保存失敗時の孤立ファイル回収
- コメント編集・削除機能の有無
- 完了履歴が必要になった場合の履歴テーブル

<!-- column-naming:start -->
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

| 現行アプリのプロパティ  | 設計上の列名  |
|-------------------------|---------------|
| assigneeId              | assignee_id   |
| dueDate                 | due_date      |
| createdAt               | created_on    |
| updatedAt               | updated_on    |
| completedAt（追加予定） | completed_on  |
| issueId                 | issue_id      |
| commentId（追加予定）   | comment_id    |
| driveFileId（追加予定） | drive_file_id |
| fileName（追加予定）    | file_name     |
| mimeType（追加予定）    | mime_type     |
| sizeBytes（追加予定）   | size_bytes    |
| altText（追加予定）     | alt_text      |
| sortOrder（追加予定）   | sort_order    |
| createdBy（追加予定）   | created_by    |

実装時は GAS の永続化境界で列名とプロパティ名を変換する。
フロントエンドの既存プロパティ名の一括変更は必須としない。

既存シートの列名変更と、GAS のヘッダー検証・読み書き処理の更新は、
バックアップを取得したうえで、対応する移行処理として実施する。
<!-- column-naming:end -->
