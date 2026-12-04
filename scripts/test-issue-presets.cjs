const assert = require('node:assert/strict');
const fs = require('node:fs');
const ts = require('typescript');
require.extensions['.ts'] = (module, filename) => {
  const { outputText } = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 }, fileName: filename,
  });
  module._compile(outputText, filename);
};
const { applyIssuePreset, japanDay, isIssuePreset } = require('../src/issuePresets.ts');
const issue = (id, patch = {}) => ({ id, title: id, description: '', status: '未着手', priority: '中', assigneeId: '', dueDate: '', createdAt: '', updatedAt: '', ...patch });
const issues = [
  issue('a', { updatedAt: '2026-12-04T20:00:00Z', dueDate: '2026-12-06', assigneeId: 'p' }),
  issue('b', { status: '完了', updatedAt: '2026-12-04T22:00:00Z', completedAt: '2026-12-04T16:00:00Z', dueDate: '2026-12-04' }),
  issue('c', { status: '完了', updatedAt: '2026-12-04T21:00:00Z', completedAt: '2026-12-04T14:59:59Z' }),
  issue('d', { status: '保留', updatedAt: '2026-12-04T19:00:00Z' }),
];
const data = { issues, persons: [{ id: 'p', name: '担当者', email: ' ME@example.com ' }], currentUser: { name: '', email: 'me@EXAMPLE.com' }, comments: [
  { id: '1', issueId: 'a', createdAt: '2026-12-04T10:00:00Z' },
  { id: '2', issueId: 'd', createdAt: '2026-12-04T11:00:00Z' },
  { id: '3', issueId: 'a', createdAt: 'bad' },
] };
const original = JSON.stringify(data);
const run = preset => applyIssuePreset(issues, preset, data, '2026-12-05').map(item => item.id);
assert.deepEqual(run('incomplete'), ['a', 'd']);
assert.deepEqual(run('completedToday'), ['b']);
assert.deepEqual(run('assignedToMe'), ['a']);
assert.deepEqual(run('recentlyUpdated'), ['b', 'c', 'a', 'd']);
assert.deepEqual(run('dueSoon'), ['b', 'a', 'c', 'd']);
assert.deepEqual(run('recentComments'), ['d', 'a', 'b', 'c']);
assert.equal(japanDay(new Date('2026-12-04T15:00:00Z')), '2026-12-05');
assert.equal(japanDay(new Date('2026-12-04T14:59:59Z')), '2026-12-04');
assert.deepEqual(applyIssuePreset(issues, 'assignedToMe', { ...data, currentUser: undefined }, '2026-12-05'), []);
assert.deepEqual(applyIssuePreset([issue('unknown', { status: '完了' })], 'completedToday', data, '2026-12-05'), []);
assert.deepEqual(applyIssuePreset([], 'recentComments', data, '2026-12-05'), []);
assert.equal(isIssuePreset('bad'), false);
assert.equal(JSON.stringify(data), original);
console.log('6プリセット・日本時間の日付境界・本人判定・未設定値・元データ保持のテストに成功しました。');
