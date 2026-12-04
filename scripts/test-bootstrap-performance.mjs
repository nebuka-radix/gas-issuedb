import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { createHash } from 'node:crypto';
const source = readFileSync('gas/Code.js', 'utf8');
const store = new Map();
let revision = '0', reads = 0, email = 'a@example.com', uuid = 0;
const context = vm.createContext({
  console: { log() {}, warn() {} },
  CacheService: { getUserCache: () => ({ get: key => store.get(key) || null, put: (key, value) => store.set(key, value) }) },
  PropertiesService: { getScriptProperties: () => ({ getProperty: () => revision, setProperty: (_, value) => { revision = value; } }) },
  Session: { getActiveUser: () => ({ getEmail: () => email }) },
  Utilities: {
    DigestAlgorithm: { SHA_256: 'sha256' },
    computeDigest: (_, text) => createHash('sha256').update(text).digest(),
    base64EncodeWebSafe: bytes => Buffer.from(bytes).toString('base64url'),
    newBlob: text => ({ getBytes: () => Buffer.from(text) }),
    getUuid: () => 'revision-' + (++uuid),
  },
  getConfig_: () => ({ STORAGE_BACKEND: 'spreadsheet', SPREADSHEET_ID: 'test' }),
});
vm.runInContext(source, context);
const originalRows = context.rows_;
let lastRowCalls = 0;
const sheet = { getLastRow: () => { lastRowCalls++; return 2; }, getRange: () => ({ getValues: () => [['a']] }) };
assert.equal(originalRows(sheet, ['id']).length, 1);
assert.equal(lastRowCalls, 1);
context.withLock_ = fn => fn();
context.sheets_ = () => { reads++; return { issues: 'issues', comments: 'comments', persons: 'persons' }; };
context.rows_ = kind => kind === 'persons' ? [{ id: 'p', name: '担当者', email: 'a@example.com' }] : [];
assert.equal(context.getBootstrap().currentUser.name, '担当者');
assert.equal(reads, 1);
email = 'b@example.com';
assert.equal(context.getBootstrap().currentUser.email, email);
assert.equal(context.getBootstrap().currentUser.name, '');
assert.equal(reads, 1);
context.invalidateBootstrapCache_();
context.getBootstrap();
assert.equal(reads, 2);
context.getBootstrap(true);
assert.equal(reads, 3);
for (const key of store.keys()) store.set(key, 'invalid-json');
context.getBootstrap();
assert.equal(reads, 4);
context.getStorageBackend_ = () => 'cloudsql';
assert.throws(() => context.getBootstrap(), /Cloud SQL/);
console.log('キャッシュヒット・更新無効化・強制取得・ユーザー情報非共有・破損時再取得・Cloud SQLガード・重複呼び出し削減を確認しました。');
