import { useId, useState } from 'react';
import { ArrowDown, ArrowUp, ArrowUpDown, Plus, X } from 'lucide-react';
import { sortFields } from './issueSort';
import type { SortField, SortRule } from './issueSort';

interface Props {
  rules: SortRule[];
  onChange(rules: SortRule[]): void;
  storageError: string;
}

export default function IssueSortPanel({ rules, onChange, storageError }: Props) {
  const [open, setOpen] = useState(false);
  const panelId = useId();
  function change(index: number, patch: Partial<SortRule>) {
    onChange(rules.map((rule, i) => i === index ? { ...rule, ...patch } : rule));
  }
  function move(index: number, offset: number) {
    const next = [...rules];
    const target = index + offset;
    if (target < 0 || target >= next.length) return;
    [next[index], next[target]] = [next[target], next[index]];
    onChange(next);
  }
  const summary = rules.map((rule, index) =>
    `${index + 1}. ${sortFields.find(item => item.value === rule.field)?.label} ${rule.direction === 'asc' ? '昇順' : '降順'}`,
  ).join(' → ');

  return (
    <section className="issue-sort" aria-label="課題の並び替え">
      <div className="issue-sort-toolbar">
        <button type="button" className="secondary" aria-expanded={open}
          aria-controls={panelId} onClick={() => setOpen(current => !current)}>
          <ArrowUpDown size={16} aria-hidden="true" />
          並び替え{rules.length ? ` (${rules.length})` : ''}
        </button>
        <span className="issue-sort-summary">{summary || '元の一覧順'}</span>
      </div>
      <div id={panelId} hidden={!open} className="issue-sort-panel">
        <p className="issue-sort-help">上から順に比較します。未設定値は常に末尾です。</p>
        {!rules.length && <p className="issue-sort-help">条件は未指定です。「条件を追加」から設定してください。</p>}
        <ol className="issue-sort-rules">
          {rules.map((rule, index) => (
            <li key={rule.field} className="issue-sort-row">
              <span className="issue-sort-index">{index + 1}</span>
              <select aria-label={`第${index + 1}条件の項目`} value={rule.field}
                onChange={event => change(index, { field: event.target.value as SortField })}>
                {sortFields.map(field => (
                  <option key={field.value} value={field.value}
                    disabled={rules.some((other, i) => i !== index && other.field === field.value)}>
                    {field.label}
                  </option>
                ))}
              </select>
              <select aria-label={`第${index + 1}条件の順序`} value={rule.direction}
                onChange={event => change(index, { direction: event.target.value as SortRule['direction'] })}>
                <option value="asc">昇順</option><option value="desc">降順</option>
              </select>
              <div className="issue-sort-actions">
                <button type="button" className="secondary" disabled={index === 0}
                  aria-label={`第${index + 1}条件を上へ`} onClick={() => move(index, -1)}>
                  <ArrowUp size={15} aria-hidden="true" />
                </button>
                <button type="button" className="secondary" disabled={index === rules.length - 1}
                  aria-label={`第${index + 1}条件を下へ`} onClick={() => move(index, 1)}>
                  <ArrowDown size={15} aria-hidden="true" />
                </button>
                <button type="button" className="secondary" aria-label={`第${index + 1}条件を削除`}
                  onClick={() => onChange(rules.filter((_, i) => i !== index))}>
                  <X size={15} aria-hidden="true" />
                </button>
              </div>
            </li>
          ))}
        </ol>
        <div className="issue-sort-bottom">
          <button type="button" className="secondary" disabled={rules.length >= sortFields.length}
            onClick={() => {
              const field = sortFields.find(item => !rules.some(rule => rule.field === item.value));
              if (field) onChange([...rules, { field: field.value, direction: 'asc' }]);
            }}><Plus size={15} aria-hidden="true" />条件を追加</button>
          <button type="button" className="secondary" disabled={!rules.length}
            onClick={() => onChange([])}>リセット</button>
        </div>
        <p className="issue-sort-help">優先度の昇順：低 → 中 → 高。ステータスの昇順：未着手 → 進行中 → 保留 → 完了。</p>
      </div>
      {storageError && <p className="issue-sort-storage-error" role="status">{storageError}</p>}
    </section>
  );
}
