const ISSUE_HEADERS_ = [
  'id', 'title', 'description', 'status', 'priority',
  'assigneeId', 'dueDate', 'createdAt', 'updatedAt', 'completedAt'
];
const COMMENT_HEADERS_ = ['id', 'issueId', 'body', 'author', 'createdAt'];
const PERSON_HEADERS_ = ['id', 'name', 'email'];

function doGet() {
  return HtmlService.createHtmlOutputFromFile('index')
    .setTitle(getConfig_().TITLE)
    .addMetaTag('viewport', 'width=device-width, initial-scale=1.0');
}

function withLock_(callback) {
  const lock = LockService.getScriptLock();
  lock.waitLock(30000);
  try { return callback(); }
  finally { lock.releaseLock(); }
}

function sheets_() {
  const backend = getStorageBackend_();
  if (backend !== 'spreadsheet') {
    throw new Error(
      'STORAGE_BACKEND=cloudsql が指定されていますが、Cloud SQL アダプターは未実装です。' +
      'スプレッドシートへの読み書きは行いません。'
    );
  }
  const config = getConfig_();
  const book = SpreadsheetApp.openById(config.SPREADSHEET_ID);
  function open(name, headers) {
    const sheet = book.getSheetByName(name) || book.insertSheet(name);
    if (sheet.getLastRow() === 0) {
      sheet.getRange(1, 1, 1, headers.length).setValues([headers]);
      sheet.setFrozenRows(1);
    }
    const actual = sheet.getRange(1, 1, 1, headers.length).getValues()[0];
    if (headers.some((value, index) => actual[index] !== value)) {
      throw new Error(name + ' のヘッダーが想定と異なります。既存データは変更しません。');
    }
    return sheet;
  }
  return {
    issues: open(config.SPREADSHEET_ISSUE_SHEET, ISSUE_HEADERS_),
    comments: open(config.SPREADSHEET_COMMENT_SHEET, COMMENT_HEADERS_),
    persons: open(config.SPREADSHEET_PERSON_SHEET, PERSON_HEADERS_)
  };
}

function rows_(sheet, headers) {
  const lastRow = sheet.getLastRow();
  if (lastRow < 2) return [];
  return sheet.getRange(2, 1, lastRow - 1, headers.length)
    .getValues()
    .map(function(values, index) {
      const result = { _row: index + 2 };
      headers.forEach(function(key, column) {
        const value = values[column];
        result[key] = value instanceof Date
          ? (key === 'dueDate'
              ? Utilities.formatDate(value, 'Asia/Tokyo', 'yyyy-MM-dd')
              : value.toISOString())
          : String(value == null ? '' : value);
      });
      return result;
    })
    .filter(function(row) { return row.id; });
}

function clean_(row) {
  const result = Object.assign({}, row);
  delete result._row;
  return result;
}

function text_(value, name, max, required) {
  if (typeof value !== 'string') throw new Error(name + ' の形式が不正です。');
  if (required && !value.trim()) throw new Error(name + ' は必須です。');
  if (value.length > max) throw new Error(name + ' が長すぎます。');
  return value;
}

// 数式として評価される文字列を、シートの文字列として保存します。
function cell_(value) {
  const text = String(value == null ? '' : value);
  return /^[=+\-@']/.test(text) ? "'" + text : text;
}

function write_(sheet, headers, row, rowNumber) {
  invalidateBootstrapCache_();
  const values = headers.map(function(key) { return cell_(row[key]); });
  sheet.getRange(rowNumber || sheet.getLastRow() + 1, 1, 1, headers.length)
    .setNumberFormat('@')
    .setValues([values]);
  SpreadsheetApp.flush();
}

function getBootstrap(forceRefresh) {
  const started = Date.now();
  const metrics = { event: 'issuedb.bootstrap', cache: 'miss', lockMs: 0, readMs: 0 };
  try {
    return withLock_(function() {
      metrics.lockMs = Date.now() - started;
      if (getStorageBackend_() !== 'spreadsheet') {
        throw new Error('Cloud SQL アダプターは未実装です。スプレッドシートへのフォールバックは行いません。');
      }
      const config = getConfig_();
      const signature = JSON.stringify([
        config.SPREADSHEET_ID, config.SPREADSHEET_ISSUE_SHEET,
        config.SPREADSHEET_COMMENT_SHEET, config.SPREADSHEET_PERSON_SHEET,
        ISSUE_HEADERS_, COMMENT_HEADERS_, PERSON_HEADERS_
      ]);
      const digest = Utilities.base64EncodeWebSafe(
        Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_256, signature)
      );
      const revision = PropertiesService.getScriptProperties().getProperty('issuedb.bootstrap.revision') || '0';
      const key = 'issuedb.bootstrap.v1:' + digest + ':' + revision;
      let cache = null;
      let payload = null;
      try {
        cache = CacheService.getUserCache();
        if (forceRefresh !== true) {
          const raw = cache.get(key);
          if (raw) {
            const parsed = JSON.parse(raw);
            if ([parsed.issues, parsed.comments, parsed.persons].every(Array.isArray)) payload = parsed;
          }
        }
      } catch (e) {
        console.warn('[issuedb] キャッシュ読み込みをスキップしました。');
      }
      if (!payload) {
        const readStarted = Date.now();
        const sheets = sheets_();
        payload = {
          issues: rows_(sheets.issues, ISSUE_HEADERS_).map(clean_),
          comments: rows_(sheets.comments, COMMENT_HEADERS_).map(clean_),
          persons: rows_(sheets.persons, PERSON_HEADERS_).map(clean_)
        };
        metrics.readMs = Date.now() - readStarted;
        metrics.cache = forceRefresh === true ? 'bypass' : 'miss';
        try {
          const raw = JSON.stringify(payload);
          const bytes = Utilities.newBlob(raw).getBytes().length;
          if (cache && bytes <= 90000) cache.put(key, raw, 30);
          else metrics.cache = 'skip-size';
        } catch (e) {
          console.warn('[issuedb] キャッシュ保存をスキップしました。');
        }
      } else {
        metrics.cache = 'hit';
      }
      const email = Session.getActiveUser().getEmail() || '';
      const normalizedEmail = email.trim().toLowerCase();
      const person = normalizedEmail ? payload.persons.find(function(item) {
        return item.email.trim().toLowerCase() === normalizedEmail;
      }) : null;
      return Object.assign({}, payload, {
        currentUser: { name: person && person.name.trim() ? person.name : '', email: email }
      });
    });
  } finally {
    metrics.totalMs = Date.now() - started;
    console.log(JSON.stringify(metrics));
  }
}

function invalidateBootstrapCache_() {
  // Called under the existing script lock, before any mutation.
  PropertiesService.getScriptProperties().setProperty(
    'issuedb.bootstrap.revision', Utilities.getUuid()
  );
}

function saveIssue(input) {
  return withLock_(function() {
    if (!input || typeof input !== 'object') throw new Error('入力が不正です。');
    const sheets = sheets_();
    const id = text_(input.id, '課題ID', 100, false);
    const existing = id
      ? rows_(sheets.issues, ISSUE_HEADERS_).find(function(row) { return row.id === id; })
      : null;
    if (id && !existing) throw new Error('課題が見つかりません。');
    if (existing && existing.updatedAt !== input.updatedAt) {
      throw new Error('別の画面で更新されています。内容を控えて再読み込みしてください。');
    }
    if (['未着手', '進行中', '保留', '完了'].indexOf(input.status) < 0) {
      throw new Error('ステータスが不正です。');
    }
    if (['低', '中', '高'].indexOf(input.priority) < 0) {
      throw new Error('優先度が不正です。');
    }
    const assigneeId = text_(input.assigneeId, '担当者', 100, false);
    if (assigneeId && !rows_(sheets.persons, PERSON_HEADERS_).some(function(person) {
      return person.id === assigneeId;
    })) throw new Error('担当者が存在しません。');

    const dueDate = text_(input.dueDate, '期限', 10, false);
    if (dueDate) {
      const date = new Date(dueDate + 'T00:00:00Z');
      if (!/^\d{4}-\d{2}-\d{2}$/.test(dueDate) ||
          isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== dueDate) {
        throw new Error('期限が不正です。');
      }
    }

    const now = new Date().toISOString();
    const saved = {
      id: existing ? existing.id : Utilities.getUuid(),
      title: text_(input.title, 'タイトル', 200, true).trim(),
      description: text_(input.description, '説明', 20000, false),
      status: input.status,
      priority: input.priority,
      assigneeId: assigneeId,
      dueDate: dueDate,
      createdAt: existing ? existing.createdAt : now,
      updatedAt: now,
      completedAt: input.status === '完了'
        ? (existing && existing.status === '完了' ? existing.completedAt || '' : now)
        : ''
    };
    write_(sheets.issues, ISSUE_HEADERS_, saved, existing && existing._row);
    return saved;
  });
}

function addComment(issueId, body) {
  return withLock_(function() {
    const sheets = sheets_();
    text_(issueId, '課題ID', 100, true);
    if (!rows_(sheets.issues, ISSUE_HEADERS_).some(function(row) {
      return row.id === issueId;
    })) throw new Error('課題が存在しません。');
    const comment = {
      id: Utilities.getUuid(),
      issueId: issueId,
      body: text_(body, 'コメント', 10000, true).trim(),
      author: Session.getActiveUser().getEmail() || 'ユーザー',
      createdAt: new Date().toISOString()
    };
    write_(sheets.comments, COMMENT_HEADERS_, comment);
    return comment;
  });
}

function deleteIssue(id, updatedAt) {
  return withLock_(function() {
    text_(id, '課題ID', 100, true);
    text_(updatedAt, '更新日時', 100, true);
    const sheets = sheets_();
    const existing = rows_(sheets.issues, ISSUE_HEADERS_).find(function(row) {
      return row.id === id;
    });
    if (!existing) throw new Error('課題が見つかりません。');
    if (existing.updatedAt !== updatedAt) {
      throw new Error('別の画面で更新されています。再読み込みしてください。');
    }

    const comments = rows_(sheets.comments, COMMENT_HEADERS_)
      .filter(function(row) { return row.issueId === id; })
      .sort(function(a, b) { return b._row - a._row; });

    invalidateBootstrapCache_();
    comments.forEach(function(row) {
      sheets.comments.deleteRow(row._row);
    });
    sheets.issues.deleteRow(existing._row);
    SpreadsheetApp.flush();
    return { deleted: true };
  });
}

function getStorageBackend_() {
  const backend = getConfig_().STORAGE_BACKEND || 'spreadsheet';
  if (['spreadsheet', 'cloudsql'].indexOf(backend) < 0) {
    throw new Error('STORAGE_BACKEND が不正です。');
  }
  return backend;
}
