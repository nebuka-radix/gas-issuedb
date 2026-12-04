mkdir -p gemini-scripts

cat > gemini-scripts/024-show-issue-comment-count.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/App.tsx';
let source = readFileSync(path, 'utf8');

if (source.includes('const commentCounts =')) {
  throw new Error('コメント数の表示は適用済みです。');
}

function replaceOne(target, replacement, label) {
  const count = source.split(target).length - 1;
  if (count !== 1) {
    throw new Error(
      `${label}: 対象が ${count} 件のため停止しました。ファイルは変更していません。`,
    );
  }
  source = source.replace(target, () => replacement);
}

replaceOne(
  '  const filtered = data.issues.filter(issue =>',
  `  const commentCounts = new Map<string, number>();
  for (const item of data.comments) {
    commentCounts.set(
      item.issueId,
      (commentCounts.get(item.issueId) || 0) + 1,
    );
  }

  const filtered = data.issues.filter(issue =>`,
  'コメント数の集計',
);

replaceOne(
  '<th>担当者</th><th>期限</th>',
  '<th>担当者</th><th>期限</th><th className="issue-comments-column">コメント</th>',
  'コメント列のヘッダー',
);

replaceOne(
  "<td>{issue.dueDate || '—'}</td>",
  `<td>{issue.dueDate || '—'}</td>
                            <td className="issue-comments-column">
                              <span
                                className={\`issue-comment-count\${commentCounts.get(issue.id) ? ' has-comments' : ''}\`}
                                aria-label={\`コメント \${commentCounts.get(issue.id) || 0} 件\`}
                                title={\`コメント \${commentCounts.get(issue.id) || 0} 件\`}
                              >
                                <MessageSquare size={16} aria-hidden="true" />
                                <span className="issue-comment-count-badge" aria-hidden="true">
                                  {commentCounts.get(issue.id) || 0}
                                </span>
                              </span>
                            </td>`,
  'コメント数のセル',
);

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

const start = '/* issue-comment-count:start */';
const end = '/* issue-comment-count:end */';

const block = `${start}
.issue-comments-column {
  width: 100px;
  white-space: nowrap;
}
.issue-comment-count {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  color: #777780;
  vertical-align: middle;
}
.issue-comment-count-badge {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-width: 23px;
  height: 20px;
  padding: 0 6px;
  border: 1px solid #44444b;
  border-radius: 999px;
  background: #2b2b30;
  color: #9999a3;
  font-size: 11px;
  line-height: 1;
  font-variant-numeric: tabular-nums;
}
.issue-comment-count.has-comments {
  color: #7dd3fc;
}
.issue-comment-count.has-comments .issue-comment-count-badge {
  border-color: #356582;
  background: #203d50;
  color: #bae6fd;
}
${end}`;

const startIndex = css.indexOf(start);
const endIndex = css.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('コメント数用 CSS の管理マーカーが不正です。');
}

css = startIndex === -1
  ? css.trimEnd() + '\n\n' + block + '\n'
  : css.slice(0, startIndex) + block + css.slice(endIndex + end.length);

writeFileSync(path, source);
writeFileSync(cssPath, css);
console.log('課題リストにコメントアイコンと件数バッジを追加しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '課題リストにコメント数のバッジを表示'
SCRIPT

chmod +x gemini-scripts/024-show-issue-comment-count.sh
zsh gemini-scripts/024-show-issue-comment-count.sh