mkdir -p gemini-scripts

cat > gemini-scripts/012-use-colored-pill-toggles.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/IssueEditorModal.tsx';
let source = readFileSync(path, 'utf8');

if (source.includes("import PillToggle from './PillToggle';")) {
  throw new Error('ピル形式のトグルは適用済みです。');
}

function replaceOne(pattern, replacement, label) {
  const matches = [...source.matchAll(pattern)];
  if (matches.length !== 1) {
    throw new Error(
      `${label}: 対象が ${matches.length} 件のため停止しました。ファイルは変更していません。`,
    );
  }
  source = source.replace(pattern, () => replacement);
}

replaceOne(
  /<label className="field">\s*ステータス\s*<select[\s\S]*?<\/select>\s*<\/label>/g,
  `<PillToggle
              label="ステータス"
              value={draft.status}
              options={statuses.map(value => ({
                value,
                label: value,
                tone: value === '進行中' ? 'blue'
                  : value === '保留' ? 'amber'
                  : value === '完了' ? 'green'
                  : 'gray',
              }))}
              disabled={busy}
              onChange={value => props.onChange({
                status: value as Issue['status'],
              })}
            />`,
  'ステータス',
);

replaceOne(
  /<label className="field">\s*優先度\s*<select[\s\S]*?<\/select>\s*<\/label>/g,
  `<PillToggle
              label="優先度"
              value={draft.priority}
              options={priorities.map(value => ({
                value,
                label: value,
                tone: value === '高' ? 'red'
                  : value === '中' ? 'blue'
                  : 'gray',
              }))}
              disabled={busy}
              onChange={value => props.onChange({
                priority: value as Issue['priority'],
              })}
            />`,
  '優先度',
);

source = "import PillToggle from './PillToggle';\n" + source;

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
  for (const diagnostic of parsed.parseDiagnostics) {
    console.error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
  }
  throw new Error('構文エラーを検出したため、ファイルは変更していません。');
}

writeFileSync(path, source);
console.log('ステータスと優先度をピル形式へ変更しました。');
NODE

cat > src/PillToggle.tsx <<'EOF'
import { useId, useRef } from 'react';
import { Check } from 'lucide-react';

type Tone = 'gray' | 'blue' | 'amber' | 'green' | 'red';

interface Option {
  value: string;
  label: string;
  tone: Tone;
}

interface Props {
  label: string;
  value: string;
  options: Option[];
  disabled?: boolean;
  onChange(value: string): void;
}

export default function PillToggle({
  label, value, options, disabled = false, onChange,
}: Props) {
  const labelId = useId();
  const buttons = useRef<Array<HTMLButtonElement | null>>([]);
  const selectedIndex = options.findIndex(option => option.value === value);

  function choose(index: number) {
    if (disabled || !options.length) return;
    const target = (index + options.length) % options.length;
    onChange(options[target].value);
    buttons.current[target]?.focus();
  }

  return (
    <div className="pill-field">
      <span id={labelId} className="pill-field-label">{label}</span>
      <div
        className="pill-group"
        role="radiogroup"
        aria-labelledby={labelId}
        aria-disabled={disabled}
      >
        {options.map((option, index) => {
          const selected = value === option.value;
          return (
            <button
              key={option.value}
              ref={element => { buttons.current[index] = element; }}
              type="button"
              role="radio"
              aria-checked={selected}
              tabIndex={selected || (selectedIndex < 0 && index === 0) ? 0 : -1}
              disabled={disabled}
              className={`pill-option pill-${option.tone}${selected ? ' is-selected' : ''}`}
              onClick={() => onChange(option.value)}
              onKeyDown={event => {
                if (event.key === 'ArrowRight' || event.key === 'ArrowDown') {
                  event.preventDefault();
                  choose(index + 1);
                } else if (event.key === 'ArrowLeft' || event.key === 'ArrowUp') {
                  event.preventDefault();
                  choose(index - 1);
                } else if (event.key === 'Home') {
                  event.preventDefault();
                  choose(0);
                } else if (event.key === 'End') {
                  event.preventDefault();
                  choose(options.length - 1);
                }
              }}
            >
              <span className="pill-indicator" aria-hidden="true">
                {selected ? <Check size={12} strokeWidth={3} /> : null}
              </span>
              {option.label}
            </button>
          );
        })}
      </div>
    </div>
  );
}
EOF

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'src/style.css';
const source = readFileSync(path, 'utf8');
const marker = '/* colored-pill-toggles:v1 */';

if (source.includes(marker)) {
  throw new Error('ピル用 CSS は適用済みです。');
}

writeFileSync(path, source.trimEnd() + `

${marker}
.pill-field {
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;
}
.pill-field-label {
  color: #aaa;
  font-size: 12px;
}
.pill-group {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}
.pill-option {
  --pill-text: #c4c4ca;
  --pill-border: #62626c;
  --pill-hover: #34343b;
  --pill-selected: #42424b;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 5px;
  min-height: 32px;
  padding: 5px 10px;
  border: 1px solid var(--pill-border);
  border-radius: 999px;
  background: transparent;
  color: var(--pill-text);
  font-size: 12px;
  line-height: 1.4;
  white-space: nowrap;
  transition: background-color 120ms ease, box-shadow 120ms ease;
}
.pill-blue {
  --pill-text: #a4d8ff;
  --pill-border: #397fae;
  --pill-hover: #20394c;
  --pill-selected: #164b70;
}
.pill-amber {
  --pill-text: #f3d48c;
  --pill-border: #9c7d36;
  --pill-hover: #40371f;
  --pill-selected: #59451c;
}
.pill-green {
  --pill-text: #a2e3be;
  --pill-border: #438360;
  --pill-hover: #243d30;
  --pill-selected: #24513b;
}
.pill-red {
  --pill-text: #ffb6b6;
  --pill-border: #a65c5c;
  --pill-hover: #462929;
  --pill-selected: #6a3030;
}
.pill-option:hover:not(:disabled) {
  background: var(--pill-hover);
}
.pill-option.is-selected {
  background: var(--pill-selected);
  box-shadow: inset 0 0 0 1px var(--pill-border);
  font-weight: 600;
}
.pill-option.is-selected:hover:not(:disabled) {
  background: var(--pill-selected);
}
.pill-option:focus-visible {
  outline: 2px solid #e0f2fe;
  outline-offset: 3px;
}
.pill-indicator {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 12px;
  height: 12px;
  flex-shrink: 0;
}
`);
console.log('ピルの配色と選択中のスタイルを追加しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m 'ステータスと優先度を色付きピルトグルに変更'
SCRIPT

chmod +x gemini-scripts/012-use-colored-pill-toggles.sh
zsh gemini-scripts/012-use-colored-pill-toggles.sh