#!/bin/zsh
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync, existsSync, unlinkSync } from 'node:fs';
import ts from 'typescript';
const path = 'src/App.tsx';
let source = readFileSync(path, 'utf8');
const files = new Map([["src/issuePresets.ts", "import type { Bootstrap, Issue } from './types';\n\nexport const issuePresets = [\n  { id: 'incomplete', label: '未完了のタスク' },\n  { id: 'completedToday', label: '今日 完了したタスク' },\n  { id: 'assignedToMe', label: '自分が担当のタスク' },\n  { id: 'recentlyUpdated', label: '最近更新された順' },\n  { id: 'dueSoon', label: '期限が近い順' },\n  { id: 'recentComments', label: 'コメントが新しい順' },\n] as const;\nexport type IssuePreset = typeof issuePresets[number]['id'];\nexport function isIssuePreset(value: unknown): value is IssuePreset {\n  return issuePresets.some(item => item.id === value);\n}\nexport function japanDay(value = new Date()): string {\n  const parts = new Intl.DateTimeFormat('en-US', {\n    timeZone: 'Asia/Tokyo', year: 'numeric', month: '2-digit', day: '2-digit',\n  }).formatToParts(value);\n  const get = (type: string) => parts.find(part => part.type === type)?.value || '';\n  return `${get('year')}-${get('month')}-${get('day')}`;\n}\nfunction timestamp(value?: string): number | null {\n  const time = Date.parse(value || '');\n  return Number.isFinite(time) ? time : null;\n}\nexport function myAssigneeIds(data: Bootstrap): Set<string> {\n  const email = data.currentUser?.email?.trim().toLowerCase();\n  return new Set(email ? data.persons.filter(person =>\n    person.email.trim().toLowerCase() === email,\n  ).map(person => person.id) : []);\n}\nexport function applyIssuePreset(\n  issues: readonly Issue[], preset: IssuePreset, data: Bootstrap, today: string,\n): Issue[] {\n  const mine = myAssigneeIds(data);\n  const latestComments = new Map<string, number>();\n  for (const comment of data.comments) {\n    const time = timestamp(comment.createdAt);\n    if (time !== null && time > (latestComments.get(comment.issueId) ?? -Infinity)) {\n      latestComments.set(comment.issueId, time);\n    }\n  }\n  const filtered = issues.filter(issue => {\n    if (preset === 'incomplete') return issue.status !== '完了';\n    if (preset === 'assignedToMe') return mine.has(issue.assigneeId);\n    if (preset === 'completedToday') {\n      const completed = timestamp(issue.completedAt);\n      return issue.status === '完了' && completed !== null && japanDay(new Date(completed)) === today;\n    }\n    return true;\n  });\n  function compare(a: number | null, b: number | null, descending: boolean): number {\n    if (a === null && b === null) return 0;\n    if (a === null) return 1;\n    if (b === null) return -1;\n    return descending ? b - a : a - b;\n  }\n  return filtered.sort((a, b) => {\n    let compared = 0;\n    if (preset === 'dueSoon') {\n      compared = compare(timestamp(a.dueDate ? a.dueDate + 'T00:00:00Z' : ''),\n        timestamp(b.dueDate ? b.dueDate + 'T00:00:00Z' : ''), false);\n    } else if (preset === 'recentComments') {\n      compared = compare(latestComments.get(a.id) ?? null, latestComments.get(b.id) ?? null, true);\n    } else if (preset === 'completedToday') {\n      compared = compare(timestamp(a.completedAt), timestamp(b.completedAt), true);\n    }\n    return compared || compare(timestamp(a.updatedAt), timestamp(b.updatedAt), true) ||\n      (a.id < b.id ? -1 : a.id > b.id ? 1 : 0);\n  });\n}\n"], ["src/IssuePresetButtons.tsx", "import { issuePresets } from './issuePresets';\nimport type { IssuePreset } from './issuePresets';\ninterface Props {\n  value: IssuePreset;\n  onChange(value: IssuePreset): void;\n}\nexport default function IssuePresetButtons({ value, onChange }: Props) {\n  return (\n    <div className=\"issue-presets\" role=\"group\" aria-label=\"課題リストの表示プリセット\">\n      {issuePresets.map(preset => (\n        <button key={preset.id} type=\"button\"\n          className={`issue-preset-button${value === preset.id ? ' is-selected' : ''}`}\n          aria-pressed={value === preset.id} onClick={() => onChange(preset.id)}>\n          {preset.label}\n        </button>\n      ))}\n    </div>\n  );\n}\n"], ["scripts/test-issue-presets.cjs", "const assert = require('node:assert/strict');\nconst fs = require('node:fs');\nconst ts = require('typescript');\nrequire.extensions['.ts'] = (module, filename) => {\n  const { outputText } = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {\n    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 }, fileName: filename,\n  });\n  module._compile(outputText, filename);\n};\nconst { applyIssuePreset, japanDay, isIssuePreset } = require('../src/issuePresets.ts');\nconst issue = (id, patch = {}) => ({ id, title: id, description: '', status: '未着手', priority: '中', assigneeId: '', dueDate: '', createdAt: '', updatedAt: '', ...patch });\nconst issues = [\n  issue('a', { updatedAt: '2026-12-04T20:00:00Z', dueDate: '2026-12-06', assigneeId: 'p' }),\n  issue('b', { status: '完了', updatedAt: '2026-12-04T22:00:00Z', completedAt: '2026-12-04T16:00:00Z', dueDate: '2026-12-04' }),\n  issue('c', { status: '完了', updatedAt: '2026-12-04T21:00:00Z', completedAt: '2026-12-04T14:59:59Z' }),\n  issue('d', { status: '保留', updatedAt: '2026-12-04T19:00:00Z' }),\n];\nconst data = { issues, persons: [{ id: 'p', name: '担当者', email: ' ME@example.com ' }], currentUser: { name: '', email: 'me@EXAMPLE.com' }, comments: [\n  { id: '1', issueId: 'a', createdAt: '2026-12-04T10:00:00Z' },\n  { id: '2', issueId: 'd', createdAt: '2026-12-04T11:00:00Z' },\n  { id: '3', issueId: 'a', createdAt: 'bad' },\n] };\nconst original = JSON.stringify(data);\nconst run = preset => applyIssuePreset(issues, preset, data, '2026-12-05').map(item => item.id);\nassert.deepEqual(run('incomplete'), ['a', 'd']);\nassert.deepEqual(run('completedToday'), ['b']);\nassert.deepEqual(run('assignedToMe'), ['a']);\nassert.deepEqual(run('recentlyUpdated'), ['b', 'c', 'a', 'd']);\nassert.deepEqual(run('dueSoon'), ['b', 'a', 'c', 'd']);\nassert.deepEqual(run('recentComments'), ['d', 'a', 'b', 'c']);\nassert.equal(japanDay(new Date('2026-12-04T15:00:00Z')), '2026-12-05');\nassert.equal(japanDay(new Date('2026-12-04T14:59:59Z')), '2026-12-04');\nassert.deepEqual(applyIssuePreset(issues, 'assignedToMe', { ...data, currentUser: undefined }, '2026-12-05'), []);\nassert.deepEqual(applyIssuePreset([issue('unknown', { status: '完了' })], 'completedToday', data, '2026-12-05'), []);\nassert.deepEqual(applyIssuePreset([], 'recentComments', data, '2026-12-05'), []);\nassert.equal(isIssuePreset('bad'), false);\nassert.equal(JSON.stringify(data), original);\nconsole.log('6プリセット・日本時間の日付境界・本人判定・未設定値・元データ保持のテストに成功しました。');\n"]]);
for (const path of files.keys()) if (existsSync(path)) throw new Error('既存ファイルを保護して停止: ' + path);
if (!readFileSync('src/types.ts', 'utf8').includes('completedAt?: string;')) {
  throw new Error('先に026の完了日時対応を適用してください。');
}
function replaceOne(before, after) {
  if (source.split(before).length - 1 !== 1) throw new Error('対象コードが想定と異なります。変更していません: ' + before);
  source = source.replace(before, () => after);
}
replaceOne("import IssueSortPanel from './IssueSortPanel';", "import IssuePresetButtons from './IssuePresetButtons';");
replaceOne("import { normalizeSortRules, sortIssues } from './issueSort';", "import { applyIssuePreset, isIssuePreset, japanDay, myAssigneeIds } from './issuePresets';");
replaceOne("import type { SortRule } from './issueSort';", "import type { IssuePreset } from './issuePresets';");
const statePattern = /  const sortStorageKey = `gas-issuedb:issue-sort:v1:\$\{__PROJECT__\}`;[\s\S]*?  \}, \[sortRules, sortStorageKey\]\);/g;
if ([...source.matchAll(statePattern)].length !== 1) throw new Error('旧ソート設定の構造が想定と異なります。');
source = source.replace(statePattern, () => "  const presetStorageKey = `gas-issuedb:issue-preset:v1:${__PROJECT__}`;\n  const [presetStorageError, setPresetStorageError] = useState('');\n  const [issuePreset, setIssuePreset] = useState<IssuePreset>(() => {\n    try {\n      const saved = localStorage.getItem(presetStorageKey);\n      return isIssuePreset(saved) ? saved : 'incomplete';\n    } catch { return 'incomplete'; }\n  });\n  const [today, setToday] = useState(() => japanDay());\n\n  useEffect(() => {\n    const refresh = () => setToday(japanDay());\n    const timer = window.setInterval(refresh, 30000);\n    window.addEventListener('focus', refresh);\n    return () => {\n      window.clearInterval(timer);\n      window.removeEventListener('focus', refresh);\n    };\n  }, []);\n\n  useEffect(() => {\n    try {\n      localStorage.setItem(presetStorageKey, issuePreset);\n      setPresetStorageError('');\n    } catch {\n      setPresetStorageError('表示プリセットを保存できません。この画面内では引き続き利用できます。');\n    }\n  }, [issuePreset, presetStorageKey]);");
replaceOne('  const sortedIssues = sortIssues(filtered, sortRules, data.persons, commentCounts);',
  '  const sortedIssues = applyIssuePreset(filtered, issuePreset, data, today);');
const panelPattern = /<IssueSortPanel\s+rules=\{sortRules\}\s+onChange=\{next => setSortRules\(normalizeSortRules\(next\)\)\}\s+storageError=\{sortStorageError\}\s*\/>/g;
if ([...source.matchAll(panelPattern)].length !== 1) throw new Error('旧ソートパネルの構造が想定と異なります。');
source = source.replace(panelPattern, () => `<IssuePresetButtons value={issuePreset} onChange={setIssuePreset} />
                    {issuePreset === 'assignedToMe' && myAssigneeIds(data).size === 0 && (
                      <p className="issue-preset-notice" role="status">
                        ログインユーザーのメールアドレスに一致する担当者が見つかりません。PERSON の登録を確認してください。モック環境では現在ユーザーのメールアドレス設定も必要です。
                      </p>
                    )}
                    {presetStorageError && <p className="issue-preset-notice" role="status">{presetStorageError}</p>}`);
files.set(path, source);
const cssPath = 'src/style.css';
let css = readFileSync(cssPath, 'utf8');
const cssMarker = '/* multi-issue-sort:v1 */';
const start = css.indexOf(cssMarker);
if (start < 0 || css.indexOf(cssMarker, start + 1) >= 0) throw new Error('旧ソートCSSを一意に特定できません。');
const nextComment = css.indexOf('/*', start + cssMarker.length);
css = css.slice(0, start) + (nextComment < 0 ? '' : css.slice(nextComment));
files.set(cssPath, css.trimEnd() + '\n' + "\n/* issue-presets:v1 */\n.issue-presets { display: flex; flex-wrap: wrap; gap: 8px; margin-bottom: 20px; }\n.issue-preset-button {\n  display: inline-flex; align-items: center; justify-content: center;\n  padding: 8px 12px; border: 1px solid #45454b; border-radius: 5px;\n  background: #2b2b30; color: #b7b7c0; font-size: 12px; line-height: 1.5;\n}\n.issue-preset-button:hover { border-color: #64748b; background: #36363d; color: #eee; }\n.issue-preset-button.is-selected { border-color: #38bdf8; background: #164b70; color: #e0f2fe; }\n.issue-preset-button:focus-visible { outline: 2px solid #7dd3fc; outline-offset: 3px; }\n.issue-preset-notice { margin: -8px 0 16px; color: #f3d48c; font-size: 12px; line-height: 1.7; }\n");
const obsolete = ['src/IssueSortPanel.tsx', 'src/issueSort.ts', 'scripts/test-issue-sort.cjs'];
for (const file of obsolete) if (!existsSync(file)) throw new Error('旧ファイルがありません: ' + file);
const packageSource = readFileSync('package.json', 'utf8');
if (packageSource.includes('test-issue-sort.cjs')) throw new Error('package.json から旧テストが参照されています。削除前に設定の確認が必要です。');
for (const [file, text] of files) {
  if (!/\.(tsx?|cjs)$/.test(file)) continue;
  const parsed = ts.createSourceFile(file, text, ts.ScriptTarget.Latest, true,
    file.endsWith('.tsx') ? ts.ScriptKind.TSX : file.endsWith('.ts') ? ts.ScriptKind.TS : ts.ScriptKind.JS);
  if (parsed.parseDiagnostics.length) throw new Error(file + ': 構文エラーを検出したため変更していません。');
}
for (const [file, text] of files) writeFileSync(file, text);
for (const file of obsolete) unlinkSync(file);

NODE

node scripts/test-issue-presets.cjs
npm run typecheck
npm run build:mock
git diff --check

git add .
git commit -m '課題リストの条件指定を6種類のプリセットに変更'
