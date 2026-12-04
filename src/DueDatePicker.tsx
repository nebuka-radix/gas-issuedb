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
