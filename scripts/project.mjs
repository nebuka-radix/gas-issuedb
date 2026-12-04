import { readFileSync, writeFileSync, copyFileSync, existsSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createInterface } from 'node:readline/promises';
import { parse } from 'dotenv';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
process.chdir(root);

const [action, project] = process.argv.slice(2);
if (!['dev', 'build', 'mock', 'push'].includes(action)) {
  throw new Error('使用方法: npm run dev|build|push -- <project>');
}
if (project && !/^[a-zA-Z0-9][a-zA-Z0-9_-]*$/.test(project)) {
  throw new Error('project は英数字・ハイフン・アンダースコアで指定してください。');
}
if (['build', 'push'].includes(action) && !project) {
  throw new Error('送信先の取り違えを防ぐため project の指定が必要です。');
}

let config = {};
if (project) {
  const path = `.env.${project}.local`;
  if (!existsSync(path)) throw new Error(`${path} がありません。`);
  config = parse(readFileSync(path));
}

const storageBackend = config.STORAGE_BACKEND?.trim() || 'spreadsheet';
if (!['spreadsheet', 'cloudsql'].includes(storageBackend)) {
  throw new Error('STORAGE_BACKEND は spreadsheet / cloudsql を指定してください。');
}

config = {
  ...config,
  STORAGE_BACKEND: storageBackend,
  SPREADSHEET_ATTACHMENT_SHEET:
    config.SPREADSHEET_ATTACHMENT_SHEET?.trim() || 'attachment',
  CLOUD_SQL_PASSWORD_PROPERTY:
    config.CLOUD_SQL_PASSWORD_PROPERTY?.trim() || 'CLOUD_SQL_PASSWORD',
};

const production = ['build', 'push'].includes(action);
const fields = [
  'TITLE', 'SPREADSHEET_ID', 'SPREADSHEET_ISSUE_SHEET',
  'SPREADSHEET_COMMENT_SHEET', 'SPREADSHEET_PERSON_SHEET',
  'DATA_DIR_ID', 'GAS_SCRIPT_ID',
  'STORAGE_BACKEND', 'SPREADSHEET_ATTACHMENT_SHEET',
  'CLOUD_SQL_ENGINE', 'CLOUD_SQL_JDBC_URL',
  'CLOUD_SQL_USER', 'CLOUD_SQL_PASSWORD_PROPERTY',
];

if (production) {
  const commonFields = ['TITLE', 'DATA_DIR_ID', 'GAS_SCRIPT_ID'];
  const spreadsheetFields = [
    'SPREADSHEET_ID',
    'SPREADSHEET_ISSUE_SHEET',
    'SPREADSHEET_COMMENT_SHEET',
    'SPREADSHEET_PERSON_SHEET',
    'SPREADSHEET_ATTACHMENT_SHEET',
  ];
  const cloudFields = [
    'CLOUD_SQL_ENGINE',
    'CLOUD_SQL_JDBC_URL',
    'CLOUD_SQL_USER',
    'CLOUD_SQL_PASSWORD_PROPERTY',
  ];
  const requiredFields = [
    ...commonFields,
    ...(storageBackend === 'spreadsheet' ? spreadsheetFields : cloudFields),
  ];
  const missing = requiredFields.filter(key => !config[key]?.trim());
  if (missing.length) throw new Error(`必須設定が空です: ${missing.join(', ')}`);
  const sheets = fields.filter(key => key.startsWith('SPREADSHEET_') && key.endsWith('_SHEET'))
    .map(key => config[key]);
  if (storageBackend === 'spreadsheet' &&
      new Set(sheets).size !== sheets.length) {
    throw new Error('issue / comment / person / attachment のシート名は別々にしてください。');
  }
}

if (production && storageBackend === 'cloudsql') {
  if (!['postgresql', 'mysql'].includes(config.CLOUD_SQL_ENGINE)) {
    throw new Error('CLOUD_SQL_ENGINE は postgresql / mysql を指定してください。');
  }

  const url = config.CLOUD_SQL_JDBC_URL;
  const valid = config.CLOUD_SQL_ENGINE === 'postgresql'
    ? url.startsWith('jdbc:postgresql://')
    : url.startsWith('jdbc:mysql://') || url.startsWith('jdbc:google:mysql:');

  if (!valid) {
    throw new Error('CLOUD_SQL_ENGINE と JDBC URL の形式が一致しません。');
  }

  if (/password\s*=/i.test(url)) {
    throw new Error('JDBC URL にパスワードを含めないでください。');
  }
}

const env = {
  ...process.env,
  ISSUEDB_TITLE: config.TITLE || 'Issue DB',
  ISSUEDB_PROJECT: project || 'mock',
  ISSUEDB_MOCK: String(!production),
};

function run(command, args) {
  const result = spawnSync(command, args, { stdio: 'inherit', env });
  if (result.error) throw result.error;
  if (result.status !== 0) process.exit(result.status || 1);
}
const bin = name => resolve('node_modules', '.bin', name);

if (action === 'dev') {
  run(bin('vite'), []);
} else {
  run(bin('tsc'), ['--noEmit']);
  run(bin('vite'), ['build']);
  if (production) {
    copyFileSync('gas/Code.js', 'dist/Code.js');
    copyFileSync('gas/appsscript.json', 'dist/appsscript.json');
    const serverConfig = Object.fromEntries(
      fields.filter(key => key !== 'GAS_SCRIPT_ID').map(key => [key, config[key]]),
    );
    writeFileSync('dist/Config.js',
      `function getConfig_() { return ${JSON.stringify(serverConfig)}; }\n`);
    writeFileSync('.clasp.json', JSON.stringify({
      scriptId: config.GAS_SCRIPT_ID,
      rootDir: 'dist',
    }, null, 2) + '\n');
    console.log(`\n対象: ${project}\nタイトル: ${config.TITLE}\nGAS: ${config.GAS_SCRIPT_ID}`);
  }

  if (action === 'push') {
    if (!process.stdin.isTTY) throw new Error('push は対話端末で実行してください。');
    const prompt = createInterface({ input: process.stdin, output: process.stdout });
    let answer;
    try {
      answer = await prompt.question(`送信するにはプロジェクト名「${project}」を入力: `);
    } finally {
      prompt.close();
    }
    if (answer !== project) throw new Error('送信を中止しました。');
    run(bin('clasp'), ['push']);
  }
}
