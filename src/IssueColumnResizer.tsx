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
