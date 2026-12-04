mkdir -p gemini-scripts

cat > gemini-scripts/006-add-project-dev-command.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { existsSync, readFileSync, writeFileSync } from 'node:fs';

if (!existsSync('scripts/project.mjs')) {
  throw new Error('scripts/project.mjs がありません。変更を停止しました。');
}
if (!existsSync('.env.project1.local')) {
  throw new Error('.env.project1.local がありません。設定ファイルを作成してください。');
}

const path = 'package.json';
const pkg = JSON.parse(readFileSync(path, 'utf8'));

pkg.scripts = {
  ...pkg.scripts,
  'dev:project1': 'node scripts/project.mjs dev project1',
};

writeFileSync(path, JSON.stringify(pkg, null, 2) + '\n');
console.log(`dev:project1: ${pkg.scripts['dev:project1']}`);
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m 'project1用の開発サーバー起動コマンドを追加'
SCRIPT

chmod +x gemini-scripts/006-add-project-dev-command.sh
zsh gemini-scripts/006-add-project-dev-command.sh