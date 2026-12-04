mkdir -p gemini-scripts

cat > gemini-scripts/020-resize-issue-right-column.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync } from 'node:fs';

const source = readFileSync('src/IssueEditorModal.tsx', 'utf8');

if (!source.includes("import IssueColumnResizer from './IssueColumnResizer';")) {
  const count = source.split('<aside className="issue-modal-sub">').length - 1;
  if (count !== 1) {
    throw new Error(
      `右カラムが ${count} 件あります。ファイルは変更していません。`,
    );
  }
}
NODE

cat > src/IssueColumnResizer.tsx <<'EOF'
import { useEffect, useRef, useState } from 'react';

const MIN_WIDTH = 240;
const MAX_WIDTH = 560;
const DEFAULT_WIDTH = 280;
const STORAGE_KEY = `gas-issuedb:issue-right-width:${__PROJECT__}`;

function clamp(value: number) {
  return Math.min(MAX_WIDTH, Math.max(MIN_WIDTH, Math.round(value)));
}

function readWidth() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (raw !== null && raw.trim() !== '') {
      const value = Number(raw);
      if (Number.isFinite(value)) return clamp(value);
    }
  } catch {
    // ストレージが使えない場合も幅変更は可能にします。
  }
  return DEFAULT_WIDTH;
}

export default function IssueColumnResizer() {
  const [width, setWidth] = useState(readWidth);
  const [dragging, setDragging] = useState(false);
  const handleRef = useRef<HTMLDivElement>(null);
  const drag = useRef<{
    pointerId: number;
    startX: number;
    startWidth: number;
  } | null>(null);

  useEffect(() => {
    const container = handleRef.current?.parentElement;
    container?.style.setProperty('--issue-right-width', `${width}px`);
    try {
      localStorage.setItem(STORAGE_KEY, String(width));
    } catch {
      // 保存に失敗しても現在の画面には反映します。
    }
  }, [width]);

  useEffect(() => {
    if (!dragging) return;

    const cursor = document.body.style.cursor;
    const userSelect = document.body.style.userSelect;
    document.body.style.cursor = 'col-resize';
    document.body.style.userSelect = 'none';

    return () => {
      document.body.style.cursor = cursor;
      document.body.style.userSelect = userSelect;
    };
  }, [dragging]);

  function finish() {
    drag.current = null;
    setDragging(false);
  }

  return (
    <div
      ref={handleRef}
      className={`issue-column-resizer${dragging ? ' is-dragging' : ''}`}
      role="separator"
      aria-label="右カラムの幅"
      aria-orientation="vertical"
      aria-valuemin={MIN_WIDTH}
      aria-valuemax={MAX_WIDTH}
      aria-valuenow={width}
      aria-valuetext={`${width}ピクセル`}
      tabIndex={0}
      onPointerDown={event => {
        if (!event.isPrimary || event.button !== 0) return;

        event.preventDefault();
        event.currentTarget.focus();
        event.currentTarget.setPointerCapture(event.pointerId);

        const rightColumn = event.currentTarget.nextElementSibling;
        const actualWidth = rightColumn?.getBoundingClientRect().width ?? width;

        drag.current = {
          pointerId: event.pointerId,
          startX: event.clientX,
          startWidth: actualWidth,
        };
        setDragging(true);
      }}
      onPointerMove={event => {
        const current = drag.current;
        if (!current || current.pointerId !== event.pointerId) return;

        setWidth(clamp(
          current.startWidth + current.startX - event.clientX,
        ));
      }}
      onPointerUp={event => {
        if (drag.current?.pointerId !== event.pointerId) return;

        const element = event.currentTarget;
        finish();
        if (element.hasPointerCapture(event.pointerId)) {
          element.releasePointerCapture(event.pointerId);
        }
      }}
      onPointerCancel={finish}
      onLostPointerCapture={finish}
      onKeyDown={event => {
        const step = event.shiftKey ? 30 : 10;

        if (event.key === 'ArrowLeft') {
          event.preventDefault();
          setWidth(current => clamp(current + step));
        } else if (event.key === 'ArrowRight') {
          event.preventDefault();
          setWidth(current => clamp(current - step));
        } else if (event.key === 'Home') {
          event.preventDefault();
          setWidth(MIN_WIDTH);
        } else if (event.key === 'End') {
          event.preventDefault();
          setWidth(MAX_WIDTH);
        }
      }}
    />
  );
}
EOF

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/IssueEditorModal.tsx';
let source = readFileSync(path, 'utf8');
const importLine = "import IssueColumnResizer from './IssueColumnResizer';";

if (!source.includes(importLine)) {
  source = `${importLine}\n${source}`;
}

if (!source.includes('<IssueColumnResizer />')) {
  const target = '<aside className="issue-modal-sub">';
  const count = source.split(target).length - 1;

  if (count !== 1) {
    throw new Error('境界線の挿入位置を一意に特定できません。');
  }

  source = source.replace(
    target,
    '<IssueColumnResizer />\n\n        ' + target,
  );
}

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
  for (const diagnostic of parsed.parseDiagnostics) {
    console.error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
  }
  throw new Error('構文エラーを検出したため、モーダルは変更していません。');
}

const cssPath = 'src/style.css';
let css = readFileSync(cssPath, 'utf8');
const start = '/* issue-column-resize:start */';
const end = '/* issue-column-resize:end */';

const block = `${start}
.issue-modal-body {
  grid-template-columns:
    minmax(0, 1fr)
    5px
    min(var(--issue-right-width, 280px), 55vw);
}
.issue-modal-sub {
  border-left: 0;
}
.issue-column-resizer {
  position: relative;
  z-index: 1;
  min-width: 0;
  align-self: stretch;
  background: #353539;
  cursor: col-resize;
  touch-action: none;
  user-select: none;
}
.issue-column-resizer::after {
  content: "";
  position: absolute;
  inset: 0 1px;
  background: transparent;
  transition: background-color 120ms ease;
}
.issue-column-resizer:hover::after,
.issue-column-resizer:focus-visible::after,
.issue-column-resizer.is-dragging::after {
  background: #38bdf8;
}
.issue-column-resizer:focus-visible {
  outline: 1px solid #7dd3fc;
  outline-offset: -1px;
}
@media (max-width: 680px) {
  .issue-column-resizer {
    display: none;
  }
  .issue-modal-sub {
    border-top: 1px solid #3c3c3c;
  }
}
${end}`;

const startIndex = css.indexOf(start);
const endIndex = css.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('右カラム用 CSS の管理マーカーが不正です。');
}

css = startIndex === -1
  ? css.trimEnd() + '\n\n' + block + '\n'
  : css.slice(0, startIndex) + block + css.slice(endIndex + end.length);

writeFileSync(path, source);
writeFileSync(cssPath, css);
console.log('右カラムのドラッグ幅変更と保存を追加しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '課題編集の右カラム幅をドラッグ変更し保存'
SCRIPT

chmod +x gemini-scripts/020-resize-issue-right-column.sh
zsh gemini-scripts/020-resize-issue-right-column.sh