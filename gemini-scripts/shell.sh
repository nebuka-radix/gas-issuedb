mkdir -p gemini-scripts

cat > gemini-scripts/014-add-due-date-pills.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/IssueEditorModal.tsx';
let source = readFileSync(path, 'utf8');

if (source.includes("import DueDatePicker from './DueDatePicker';")) {
  throw new Error('期限のピル表示は適用済みです。');
}

const pattern = /<label className="field">\s*期限\s*<input\s+type="date"[\s\S]*?\/>\s*<\/label>/g;
const matches = [...source.matchAll(pattern)];

if (matches.length !== 1) {
  throw new Error(
    `期限欄が ${matches.length} 件あります。ファイルは変更していません。`,
  );
}

source = source.replace(pattern, () => `<DueDatePicker
              value={draft.dueDate}
              disabled={busy}
              onChange={value => props.onChange({ dueDate: value })}
            />`);

source = "import DueDatePicker from './DueDatePicker';\n" + source;

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
  for (const diagnostic of parsed.parseDiagnostics) {
    console.error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
  }
  throw new Error('構文エラーを検出したため変更していません。');
}

writeFileSync(path, source);
console.log('課題編集画面の期限欄を変更しました。');
NODE

cat > src/DueDatePicker.tsx <<'EOF'
import { useId, useState } from 'react';
import { X } from 'lucide-react';

interface Props {
  value: string;
  disabled?: boolean;
  onChange(value: string): void;
}

type PickerMode = 'past' | 'date' | null;

// UTC 変換を使わず、ブラウザーのローカル日付で計算します。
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
  value, disabled = false, onChange,
}: Props) {
  const labelId = useId();
  const inputId = useId();
  const [pickerMode, setPickerMode] = useState<PickerMode>(null);

  const today = localDate();
  const tomorrow = localDate(1);
  const yesterday = localDate(-1);

  const active = !value ? null
    : value < today ? 'past'
    : value === today ? 'today'
    : value === tomorrow ? 'tomorrow'
    : 'date';

  const showPicker = pickerMode !== null || active === 'past' || active === 'date';
  const effectiveMode = pickerMode ?? (active === 'past' ? 'past' : 'date');

  function quickSelect(date: string) {
    setPickerMode(null);
    onChange(date);
  }

  return (
    <div className="due-date-field">
      <div className="due-date-heading">
        <span id={labelId} className="pill-field-label">期限</span>
        <button
          type="button"
          className="due-date-clear"
          aria-label="期限をクリア"
          title="期限をクリア"
          disabled={disabled || (!value && pickerMode === null)}
          onClick={() => {
            setPickerMode(null);
            onChange('');
          }}
        >
          <X size={16} />
        </button>
      </div>

      <div className="pill-group" role="group" aria-labelledby={labelId}>
        <button
          type="button"
          className={`pill-option pill-blue${active === 'today' ? ' is-selected' : ''}`}
          aria-pressed={active === 'today'}
          disabled={disabled}
          onClick={() => quickSelect(today)}
        >
          Today
        </button>
        <button
          type="button"
          className={`pill-option pill-amber${active === 'tomorrow' ? ' is-selected' : ''}`}
          aria-pressed={active === 'tomorrow'}
          disabled={disabled}
          onClick={() => quickSelect(tomorrow)}
        >
          Tomorrow
        </button>
        <button
          type="button"
          className={`pill-option pill-red${active === 'past' ? ' is-selected' : ''}`}
          aria-pressed={active === 'past'}
          aria-controls={inputId}
          disabled={disabled}
          onClick={() => setPickerMode('past')}
        >
          OverDue
        </button>
        <button
          type="button"
          className={`pill-option pill-green${active === 'date' ? ' is-selected' : ''}`}
          aria-pressed={active === 'date'}
          aria-controls={inputId}
          disabled={disabled}
          onClick={() => setPickerMode('date')}
        >
          日付指定
        </button>
      </div>

      {showPicker && (
        <label className="field due-date-input-label">
          {effectiveMode === 'past' ? '過去の日付を指定' : '日付を指定'}
          <input
            id={inputId}
            type="date"
            value={effectiveMode === 'past' && value >= today ? '' : value}
            max={effectiveMode === 'past' ? yesterday : undefined}
            disabled={disabled}
            onChange={event => {
              const next = event.target.value;
              if (effectiveMode === 'past' && next && next >= today) return;
              onChange(next);
              setPickerMode(null);
            }}
          />
        </label>
      )}

      <p className={`due-date-value${active === 'past' ? ' is-overdue' : ''}`}>
        {value ? `設定日：${value.replaceAll('-', '/')}` : '期限なし'}
      </p>
    </div>
  );
}
EOF

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'src/style.css';
const source = readFileSync(path, 'utf8');
const marker = '/* due-date-pills:v1 */';

if (source.includes(marker)) {
  throw new Error('期限ピル用 CSS は適用済みです。');
}

writeFileSync(path, source.trimEnd() + `

${marker}
.due-date-field {
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;
}
.due-date-heading {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  min-height: 26px;
}
.due-date-clear {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 26px;
  height: 26px;
  border: 1px solid transparent;
  border-radius: 4px;
  background: transparent;
  color: #a1a1aa;
}
.due-date-clear:hover:not(:disabled) {
  border-color: #884747;
  background: #482828;
  color: #ffb6b6;
}
.due-date-clear:disabled {
  opacity: .3;
}
.due-date-input-label {
  margin-top: 2px;
  font-size: 11px;
}
.due-date-input-label input {
  width: 100%;
  min-width: 0;
}
.due-date-value {
  margin: 0;
  color: #999;
  font-size: 11px;
  font-variant-numeric: tabular-nums;
}
.due-date-value.is-overdue {
  color: #ffaaaa;
}
`);
console.log('期限ピルとクリアボタンのスタイルを追加しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '期限をピル形式に変更しワンクリック解除を追加'
SCRIPT

chmod +x gemini-scripts/014-add-due-date-pills.sh
zsh gemini-scripts/014-add-due-date-pills.sh