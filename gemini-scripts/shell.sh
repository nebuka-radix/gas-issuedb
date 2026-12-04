mkdir -p gemini-scripts

cat > gemini-scripts/015-refine-due-date-layout.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'src/IssueEditorModal.tsx';
let source = readFileSync(path, 'utf8');

const pattern = /<DueDatePicker\s+value=\{draft\.dueDate\}(\s+status=\{draft\.status\})?/g;
const matches = [...source.matchAll(pattern)];

if (matches.length !== 1) {
  throw new Error(
    `期限コンポーネントが ${matches.length} 件あります。ファイルは変更していません。`,
  );
}

source = source.replace(
  pattern,
  '<DueDatePicker\n              value={draft.dueDate}\n              status={draft.status}',
);

writeFileSync(path, source);
console.log('期限コンポーネントにステータスを渡すよう変更しました。');
NODE

cat > src/DueDatePicker.tsx <<'EOF'
import { useId, useRef } from 'react';
import { X } from 'lucide-react';
import type { Status } from './types';

interface Props {
  value: string;
  status: Status;
  disabled?: boolean;
  onChange(value: string): void;
}

function localDate(offset = 0) {
  const date = new Date();
  date.setHours(12, 0, 0, 0);
  date.setDate(date.getDate() + offset);

  return [
    date.getFullYear(),
    String(date.getMonth() + 1).padStart(2, '0'),
    String(date.getDate()).padStart(2, '0'),
  ].join('-');
}

export default function DueDatePicker({
  value, status, disabled = false, onChange,
}: Props) {
  const labelId = useId();
  const inputId = useId();
  const overdueId = useId();
  const inputRef = useRef<HTMLInputElement>(null);

  const today = localDate();
  const tomorrow = localDate(1);

  const active = !value ? null
    : value === today ? 'today'
    : value === tomorrow ? 'tomorrow'
    : 'date';

  const overdue = status !== '完了' && Boolean(value) && value < today;

  function openDatePicker() {
    const input = inputRef.current;
    if (!input) return;

    input.focus();
    try {
      input.showPicker?.();
    } catch {
      // ピッカーを開けない環境では、フォーカスした入力欄から指定します。
    }
  }

  return (
    <div className="due-date-field">
      <label id={labelId} htmlFor={inputId} className="pill-field-label">
        期限
      </label>

      <div className="due-date-actions" role="group" aria-labelledby={labelId}>
        <button
          type="button"
          className={`pill-option pill-blue${active === 'today' ? ' is-selected' : ''}`}
          aria-pressed={active === 'today'}
          disabled={disabled}
          onClick={() => onChange(today)}
        >
          Today
        </button>

        <button
          type="button"
          className={`pill-option pill-amber${active === 'tomorrow' ? ' is-selected' : ''}`}
          aria-pressed={active === 'tomorrow'}
          disabled={disabled}
          onClick={() => onChange(tomorrow)}
        >
          Tomorrow
        </button>

        <span className="due-date-custom-actions">
          <button
            type="button"
            className={`pill-option pill-green${active === 'date' ? ' is-selected' : ''}`}
            aria-pressed={active === 'date'}
            aria-controls={inputId}
            disabled={disabled}
            onClick={openDatePicker}
          >
            日付指定
          </button>

          <button
            type="button"
            className="due-date-clear"
            aria-label="期限をクリア"
            title="期限をクリア"
            disabled={disabled || !value}
            onClick={() => onChange('')}
          >
            <X size={16} />
          </button>
        </span>
      </div>

      <div className="due-date-input-row">
        <input
          ref={inputRef}
          id={inputId}
          type="date"
          value={value}
          disabled={disabled}
          aria-describedby={overdue ? overdueId : undefined}
          onChange={event => onChange(event.target.value)}
        />

        <span className="due-date-overdue-slot" aria-live="polite">
          {overdue && (
            <span id={overdueId} className="due-date-overdue">
              OverDue
            </span>
          )}
        </span>
      </div>
    </div>
  );
}
EOF

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'src/style.css';
let source = readFileSync(path, 'utf8');

const start = '/* due-date-layout:start */';
const end = '/* due-date-layout:end */';

const block = `${start}
.due-date-actions {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
}
.due-date-actions .pill-option {
  padding: 6px 10px;
}
.due-date-custom-actions {
  display: inline-flex;
  flex: 0 0 auto;
  align-items: center;
  gap: 4px;
  white-space: nowrap;
}
.due-date-custom-actions .due-date-clear {
  flex: 0 0 24px;
  width: 24px;
  height: 28px;
}
.due-date-input-row {
  display: flex;
  align-items: center;
  gap: 8px;
  min-width: 0;
}
.due-date-input-row > input {
  flex: 1 1 0;
  min-width: 0;
  width: 0;
  padding: 8px 6px;
  font-size: 12px;
}
.due-date-overdue-slot {
  display: inline-flex;
  flex: 0 0 52px;
  align-items: center;
  min-height: 20px;
}
.due-date-overdue {
  color: #ff8585;
  font-size: 11px;
  font-weight: 600;
  white-space: nowrap;
}
${end}`;

const startIndex = source.indexOf(start);
const endIndex = source.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('期限レイアウト用 CSS の管理マーカーが不正です。');
}

source = startIndex === -1
  ? source.trimEnd() + '\n\n' + block + '\n'
  : source.slice(0, startIndex) + block + source.slice(endIndex + end.length);

writeFileSync(path, source);
console.log('期限ピル、クリアアイコン、OverDue ラベルの配置を変更しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '期限クリアの配置と期限超過ラベルの表示条件を変更'
SCRIPT

chmod +x gemini-scripts/015-refine-due-date-layout.sh
zsh gemini-scripts/015-refine-due-date-layout.sh