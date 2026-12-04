mkdir -p gemini-scripts

cat > gemini-scripts/021-add-comment-author-header.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/IssueEditorModal.tsx';
let source = readFileSync(path, 'utf8');

if (!source.includes('function getCommentAuthor(')) {
  const anchor = 'export default function IssueEditorModal(';
  if (source.split(anchor).length - 1 !== 1) {
    throw new Error('投稿者名の解決処理を追加する位置が見つかりません。');
  }

  source = source.replace(
    anchor,
    `function getCommentAuthor(author: string, persons: Person[]) {
  const normalized = author.trim().toLowerCase();
  const person = normalized
    ? persons.find(item => item.email.trim().toLowerCase() === normalized)
    : undefined;

  return person?.name.trim() || author.trim() || 'ユーザー';
}

${anchor}`,
  );
}

if (!source.includes('className="comment-header"')) {
  const pattern = /<div className="mb-2 flex flex-wrap gap-3 text-xs text-zinc-500">\s*<span className="text-zinc-300">\{item\.author\}<\/span>\s*<time>\{formatDate\(item\.createdAt\)\}<\/time>\s*<\/div>/g;
  const matches = [...source.matchAll(pattern)];

  if (matches.length !== 1) {
    throw new Error(
      `コメントヘッダーが ${matches.length} 件あります。ファイルは変更していません。`,
    );
  }

  source = source.replace(pattern, () => `<div className="comment-header">
                    <time dateTime={item.createdAt}>
                      {formatDate(item.createdAt)}
                    </time>
                    <span>
                      wrote by{' '}
                      <span className="comment-author">
                        {getCommentAuthor(item.author, props.persons)}
                      </span>
                    </span>
                  </div>`);
}

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
  for (const diagnostic of parsed.parseDiagnostics) {
    console.error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
  }
  throw new Error('構文エラーを検出したため変更していません。');
}

const cssPath = 'src/style.css';
let css = readFileSync(cssPath, 'utf8');

const start = '/* comment-author-header:start */';
const end = '/* comment-author-header:end */';

const block = `${start}
.comment-header {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  column-gap: 8px;
  row-gap: 3px;
  margin-bottom: 10px;
  color: #92929c;
  font-size: 11px;
  line-height: 1.6;
  overflow-wrap: anywhere;
}
.comment-header time {
  font-variant-numeric: tabular-nums;
}
.comment-author {
  color: #d4d4d8;
  font-weight: 500;
}
${end}`;

const startIndex = css.indexOf(start);
const endIndex = css.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('コメントヘッダー用 CSS の管理マーカーが不正です。');
}

css = startIndex === -1
  ? css.trimEnd() + '\n\n' + block + '\n'
  : css.slice(0, startIndex) + block + css.slice(endIndex + end.length);

writeFileSync(path, source);
writeFileSync(cssPath, css);
console.log('コメントに「日時 wrote by 投稿者名」を表示するよう変更しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m 'コメントヘッダーに投稿日時とアカウント名を表示'
SCRIPT

chmod +x gemini-scripts/021-add-comment-author-header.sh
zsh gemini-scripts/021-add-comment-author-header.sh