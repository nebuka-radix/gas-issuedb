#!/bin/zsh
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';
const patches = {"src/types.ts": [["  updatedAt: string;", "  updatedAt: string;\n  completedAt?: string;"]], "src/issueSort.ts": [["  { value: 'updatedAt', label: '更新日時' },", "  { value: 'updatedAt', label: '更新日時' },\n  { value: 'completedAt', label: '完了日時' },"], ["      case 'updatedAt': {", "      case 'updatedAt':\n      case 'completedAt': {"], ["const time = Date.parse(issue[field]);", "const time = Date.parse(issue[field] || '');"]], "src/api.ts": [["    const saved: Issue = { ...issue, title: issue.title.trim(),", "    const savedAt = now();\n    const completedAt = issue.status === '完了'\n      ? existing?.status === '完了' ? existing.completedAt || '' : savedAt\n      : '';\n    const saved: Issue = { ...issue, completedAt, title: issue.title.trim(),"], ["createdAt: existing?.createdAt || now(), updatedAt: now()", "createdAt: existing?.createdAt || savedAt, updatedAt: savedAt"]], "gas/Code.js": [["  'assigneeId', 'dueDate', 'createdAt', 'updatedAt'", "  'assigneeId', 'dueDate', 'createdAt', 'updatedAt', 'completedAt'"], ["      updatedAt: now\n", "      updatedAt: now,\n      completedAt: input.status === '完了'\n        ? (existing && existing.status === '完了' ? existing.completedAt || '' : now)\n        : ''\n"]]};
const files = new Map();
for (const [path, replacements] of Object.entries(patches)) {
  let source = readFileSync(path, 'utf8');
  for (const [before, after] of replacements) {
    if (source.split(before).length - 1 !== 1) throw new Error(path + ': 対象が想定と異なります。変更していません: ' + before);
    source = source.replace(before, () => after);
  }
  files.set(path, source);
}
const testPath = 'scripts/test-issue-sort.cjs';
const oldTest = readFileSync(testPath, 'utf8');
if (oldTest.includes("field: 'completedAt'")) throw new Error('完了日時のテストは適用済みです。');
files.set(testPath, oldTest.trimEnd() + '\n' + "\nconst dated = [\n  issue('new', { status: '完了', completedAt: '2026-12-05T02:00:00Z' }),\n  issue('unknown', { status: '完了' }),\n  issue('old', { status: '完了', completedAt: '2026-12-04T02:00:00Z' }),\n  issue('open'),\n];\nassert.deepEqual(ids(sortIssues(dated, [{ field: 'completedAt', direction: 'asc' }], [], new Map())), ['old', 'new', 'open', 'unknown']);\nassert.deepEqual(ids(sortIssues(dated, [{ field: 'completedAt', direction: 'desc' }], [], new Map())), ['new', 'old', 'open', 'unknown']);\nconsole.log('完了日時の昇順・降順と、未設定値を末尾にするテストに成功しました。');\n");
for (const [path, source] of files) {
  const parsed = ts.createSourceFile(path, source, ts.ScriptTarget.Latest, true,
    path.endsWith('.ts') ? ts.ScriptKind.TS : ts.ScriptKind.JS);
  if (parsed.parseDiagnostics.length) throw new Error(path + ': 構文エラーを検出したため停止しました。');
}
for (const [path, source] of files) writeFileSync(path, source);

NODE

node scripts/test-issue-sort.cjs
npm run typecheck
npm run build:mock
git diff --check

git add .
git commit -m '並び替えに完了日時を追加し保存時に記録'
