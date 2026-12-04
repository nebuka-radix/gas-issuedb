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
