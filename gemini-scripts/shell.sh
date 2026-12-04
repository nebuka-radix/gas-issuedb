mkdir -p gemini-scripts

cat > gemini-scripts/005-add-project-npm-commands.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync, existsSync, copyFileSync } from 'node:fs';

const path = 'package.json';
const pkg = JSON.parse(readFileSync(path, 'utf8'));

if (!existsSync('scripts/project.mjs')) {
  throw new Error('scripts/project.mjs がありません。変更を停止しました。');
}
if (!existsSync('.env.example')) {
  throw new Error('.env.example がありません。変更を停止しました。');
}

pkg.scripts = {
  ...pkg.scripts,
  dev: 'node scripts/project.mjs dev',
  'build:project1': 'node scripts/project.mjs build project1',
  'deploy:project1': 'node scripts/project.mjs push project1',
};

writeFileSync(path, JSON.stringify(pkg, null, 2) + '\n');

const envPath = '.env.project1.local';
if (!existsSync(envPath)) {
  copyFileSync('.env.example', envPath);
  console.log(`${envPath} を作成しました。接続設定を入力してください。`);
} else {
  console.log(`${envPath} は既存の内容を保持しました。`);
}

console.log('npm コマンドを設定しました。');
for (const name of ['dev', 'build:project1', 'deploy:project1']) {
  console.log(`  ${name}: ${pkg.scripts[name]}`);
}
NODE

# 実設定ファイルが Git の除外対象であることを確認します。
if ! git check-ignore -q .env.project1.local; then
  print -u2 '.env.project1.local が Git の除外対象ではありません。コミットを停止します。'
  exit 1
fi

if git ls-files --error-unmatch .env.project1.local >/dev/null 2>&1; then
  print -u2 '.env.project1.local がすでに Git 管理されています。コミットを停止します。'
  exit 1
fi

npm run typecheck
npm run build:mock

git add .
git commit -m 'project1用のビルドとデプロイコマンドを追加'
SCRIPT

chmod +x gemini-scripts/005-add-project-npm-commands.sh
zsh gemini-scripts/005-add-project-npm-commands.sh