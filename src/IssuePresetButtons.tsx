import { issuePresets } from './issuePresets';
import type { IssuePreset } from './issuePresets';
interface Props {
  value: IssuePreset;
  onChange(value: IssuePreset): void;
}
export default function IssuePresetButtons({ value, onChange }: Props) {
  return (
    <div className="issue-presets" role="group" aria-label="課題リストの表示プリセット">
      {issuePresets.map(preset => (
        <button key={preset.id} type="button"
          className={`issue-preset-button${value === preset.id ? ' is-selected' : ''}`}
          aria-pressed={value === preset.id} onClick={() => onChange(preset.id)}>
          {preset.label}
        </button>
      ))}
    </div>
  );
}
