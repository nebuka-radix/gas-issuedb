mkdir -p gemini-scripts

cat > gemini-scripts/007-add-resizable-sidebar.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync } from 'node:fs';

const source = readFileSync('src/App.tsx', 'utf8');
if (!source.includes("import SidebarResizer from './SidebarResizer';")) {
  const count = [...source.matchAll(/<\/aside>/g)].length;
  if (count !== 1) {
    throw new Error(`aside の閉じタグが ${count} 件あります。変更を停止しました。`);
  }
}
NODE

cat > src/SidebarResizer.tsx <<'EOF'
import { useEffect, useRef, useState } from 'react';
import type { CSSProperties } from 'react';

const MIN_WIDTH = 160;
const MAX_WIDTH = 480;
const DEFAULT_WIDTH = 210;
const STORAGE_KEY = `gas-issuedb:sidebar-width:${__PROJECT__}`;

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
    // ストレージが利用できなくても幅の変更は可能にします。
  }
  return DEFAULT_WIDTH;
}

export default function SidebarResizer() {
  const [width, setWidth] = useState(readWidth);
  const [dragging, setDragging] = useState(false);
  const drag = useRef<{
    pointerId: number;
    startX: number;
    startWidth: number;
  } | null>(null);

  useEffect(() => {
    document.documentElement.style.setProperty('--sidebar-width', `${width}px`);
    try {
      localStorage.setItem(STORAGE_KEY, String(width));
    } catch {
      // 保存できない場合も現在の画面では変更した幅を使用します。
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
      className={`sidebar-resizer${dragging ? ' is-dragging' : ''}`}
      role="separator"
      aria-label="サイドバーの幅"
      aria-orientation="vertical"
      aria-valuemin={MIN_WIDTH}
      aria-valuemax={MAX_WIDTH}
      aria-valuenow={width}
      aria-valuetext={`${width}ピクセル`}
      tabIndex={0}
      style={{ touchAction: 'none' } as CSSProperties}
      onPointerDown={event => {
        if (!event.isPrimary || event.button !== 0) return;
        event.preventDefault();
        event.currentTarget.focus();
        event.currentTarget.setPointerCapture(event.pointerId);
        drag.current = {
          pointerId: event.pointerId,
          startX: event.clientX,
          startWidth: width,
        };
        setDragging(true);
      }}
      onPointerMove={event => {
        const current = drag.current;
        if (!current || current.pointerId !== event.pointerId) return;
        setWidth(clamp(current.startWidth + event.clientX - current.startX));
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
          setWidth(current => clamp(current - step));
        } else if (event.key === 'ArrowRight') {
          event.preventDefault();
          setWidth(current => clamp(current + step));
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

const path = 'src/App.tsx';
let source = readFileSync(path, 'utf8');
const importLine = "import SidebarResizer from './SidebarResizer';";

if (!source.includes(importLine)) {
  source = `${importLine}\n${source}`;
}

if (!source.includes('<SidebarResizer />')) {
  const matches = [...source.matchAll(/<\/aside>/g)];
  if (matches.length !== 1) {
    throw new Error('境界線の挿入位置を特定できません。');
  }
  source = source.replace('</aside>', '</aside>\n        <SidebarResizer />');
}

writeFileSync(path, source);

const cssPath = 'src/style.css';
let css = readFileSync(cssPath, 'utf8');
const start = '/* sidebar-resize:start */';
const end = '/* sidebar-resize:end */';

const block = `${start}
.sidebar {
  width: var(--sidebar-width, 210px);
  min-width: 160px;
  max-width: 480px;
  border-right: 0;
}
.sidebar-resizer {
  position: relative;
  z-index: 5;
  flex: 0 0 5px;
  align-self: stretch;
  cursor: col-resize;
  background: #171717;
  outline: none;
  user-select: none;
}
.sidebar-resizer::after {
  content: "";
  position: absolute;
  inset: 0 1px;
  background: transparent;
  transition: background-color 120ms ease;
}
.sidebar-resizer:hover::after,
.sidebar-resizer:focus-visible::after,
.sidebar-resizer.is-dragging::after {
  background: #007acc;
}
.sidebar-resizer:focus-visible {
  outline: 1px solid #38bdf8;
  outline-offset: -1px;
}
@media (max-width: 680px) {
  .sidebar-resizer {
    display: none;
  }
}
${end}`;

const startIndex = css.indexOf(start);
const endIndex = css.indexOf(end);

if ((startIndex === -1) !== (endIndex === -1) ||
    (startIndex !== -1 && endIndex < startIndex)) {
  throw new Error('サイドバー用 CSS の管理マーカーが不正です。');
}

if (startIndex !== -1) {
  css = css.slice(0, startIndex) + block + css.slice(endIndex + end.length);
} else {
  css = css.trimEnd() + '\n\n' + block + '\n';
}

writeFileSync(cssPath, css);
console.log('サイドバーの幅変更と localStorage 保存を追加しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m 'サイドバーの幅変更とプロジェクト別の幅保存を追加'
SCRIPT

chmod +x gemini-scripts/007-add-resizable-sidebar.sh
zsh gemini-scripts/007-add-resizable-sidebar.sh