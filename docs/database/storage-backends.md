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
