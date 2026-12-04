import { priorities, statuses } from './types';
import type { Issue, Person } from './types';

export const sortFields = [
  { value: 'dueDate', label: '期限' },
  { value: 'priority', label: '優先度' },
  { value: 'status', label: 'ステータス' },
  { value: 'title', label: 'タイトル' },
  { value: 'assigneeId', label: '担当者' },
  { value: 'commentCount', label: 'コメント数' },
  { value: 'createdAt', label: '作成日時' },
  { value: 'updatedAt', label: '更新日時' },
  { value: 'completedAt', label: '完了日時' },
] as const;
export type SortField = typeof sortFields[number]['value'];
export interface SortRule { field: SortField; direction: 'asc' | 'desc' }
const collator = new Intl.Collator('ja', { numeric: true, sensitivity: 'base' });

export function normalizeSortRules(input: unknown): SortRule[] {
  if (!Array.isArray(input)) return [];
  const result: SortRule[] = [];
  for (const value of input) {
    if (!value || typeof value !== 'object') continue;
    const rule = value as Record<string, unknown>;
    if (!sortFields.some(item => item.value === rule.field) ||
        !['asc', 'desc'].includes(String(rule.direction)) ||
        result.some(item => item.field === rule.field)) continue;
    result.push({ field: rule.field as SortField, direction: rule.direction as SortRule['direction'] });
  }
  return result;
}

export function sortIssues(
  issues: readonly Issue[], rules: readonly SortRule[],
  persons: readonly Person[], counts: ReadonlyMap<string, number>,
): Issue[] {
  if (!rules.length) return [...issues];
  const names = new Map(persons.map(person => [person.id, person.name]));
  function value(issue: Issue, field: SortField): string | number | null {
    switch (field) {
      case 'commentCount': return counts.get(issue.id) ?? 0;
      case 'priority': {
        const rank = priorities.indexOf(issue.priority);
        return rank < 0 ? null : rank;
      }
      case 'status': {
        const rank = statuses.indexOf(issue.status);
        return rank < 0 ? null : rank;
      }
      case 'assigneeId': return names.get(issue.assigneeId)?.trim() || null;
      case 'createdAt':
      case 'updatedAt':
      case 'completedAt': {
        const time = Date.parse(issue[field] || '');
        return Number.isFinite(time) ? time : null;
      }
      default: return issue[field]?.trim() || null;
    }
  }
  return [...issues].sort((a, b) => {
    for (const rule of rules) {
      const left = value(a, rule.field);
      const right = value(b, rule.field);
      if (left === null && right === null) continue;
      if (left === null) return 1;
      if (right === null) return -1;
      const compared = typeof left === 'number' && typeof right === 'number'
        ? left - right : collator.compare(String(left), String(right));
      if (compared) return rule.direction === 'asc' ? compared : -compared;
    }
    return a.id < b.id ? -1 : a.id > b.id ? 1 : 0;
  });
}
