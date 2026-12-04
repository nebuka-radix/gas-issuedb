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
