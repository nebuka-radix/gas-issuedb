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
