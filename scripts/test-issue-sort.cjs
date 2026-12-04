const assert = require('node:assert/strict');
const fs = require('node:fs');
const ts = require('typescript');
require.extensions['.ts'] = (module, filename) => {
  const { outputText } = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
    fileName: filename,
  });
  module._compile(outputText, filename);
};
const { sortIssues, normalizeSortRules } = require('../src/issueSort.ts');
const issue = (id, patch = {}) => ({
  id, title: id, description: '', status: '未着手', priority: '中',
  assigneeId: '', dueDate: '', createdAt: '', updatedAt: '', ...patch,
});
const ids = items => items.map(item => item.id);
const counts = new Map([['a', 2], ['b', 12], ['c', 1]]);
const input = [
  issue('c'),
  issue('a', { dueDate: '2026-12-06' }),
  issue('b', { dueDate: '2026-12-06' }),
];
const original = JSON.stringify(input);
const rules = [{ field: 'dueDate', direction: 'asc' }, { field: 'commentCount', direction: 'desc' }];
assert.deepEqual(ids(sortIssues(input, rules, [], counts)), ['b', 'a', 'c']);
assert.deepEqual(ids(sortIssues(input, [{ field: 'dueDate', direction: 'desc' }], [], counts)), ['a', 'b', 'c']);
assert.equal(JSON.stringify(input), original);
assert.deepEqual(ids(sortIssues(input, [], [], counts)), ['c', 'a', 'b']);
assert.deepEqual(ids(sortIssues([issue('b'), issue('a')], [{ field: 'commentCount', direction: 'asc' }], [], new Map())), ['a', 'b']);
assert.deepEqual(ids(sortIssues([issue('a', { priority: '低' }), issue('b', { priority: '高' })], [{ field: 'priority', direction: 'desc' }], [], counts)), ['b', 'a']);
assert.deepEqual(ids(sortIssues([issue('a', { assigneeId: 'p' }), issue('b')], [{ field: 'assigneeId', direction: 'desc' }], [{ id: 'p', name: '佐藤', email: '' }], counts)), ['a', 'b']);
assert.deepEqual(ids(sortIssues([issue('b', { title: '課題10' }), issue('a', { title: '課題2' })], [{ field: 'title', direction: 'asc' }], [], counts)), ['a', 'b']);
assert.deepEqual(ids(sortIssues([issue('a', { createdAt: '2026-12-05T10:00:00+09:00' }), issue('b', { createdAt: '2026-12-05T02:00:00Z' }), issue('c', { createdAt: 'bad' })], [{ field: 'createdAt', direction: 'asc' }], [], counts)), ['a', 'b', 'c']);
assert.deepEqual(normalizeSortRules([null, { field: 'bad', direction: 'asc' }, ...rules, rules[0], { field: 'title', direction: 'bad' }]), rules);
assert.deepEqual(normalizeSortRules({}), []);
console.log('複数条件・未設定値・数値・優先度・担当者・日時・元配列保持・保存値検証のテストに成功しました。');

const dated = [
  issue('new', { status: '完了', completedAt: '2026-12-05T02:00:00Z' }),
  issue('unknown', { status: '完了' }),
  issue('old', { status: '完了', completedAt: '2026-12-04T02:00:00Z' }),
  issue('open'),
];
assert.deepEqual(ids(sortIssues(dated, [{ field: 'completedAt', direction: 'asc' }], [], new Map())), ['old', 'new', 'open', 'unknown']);
assert.deepEqual(ids(sortIssues(dated, [{ field: 'completedAt', direction: 'desc' }], [], new Map())), ['new', 'old', 'open', 'unknown']);
console.log('完了日時の昇順・降順と、未設定値を末尾にするテストに成功しました。');
