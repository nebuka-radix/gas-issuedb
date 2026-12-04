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
