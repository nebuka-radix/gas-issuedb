import type { Bootstrap, Issue } from './types';

export const issuePresets = [
  { id: 'incomplete', label: '未完了のタスク' },
  { id: 'completedToday', label: '今日 完了したタスク' },
  { id: 'assignedToMe', label: '自分が担当のタスク' },
  { id: 'recentlyUpdated', label: '最近更新された順' },
  { id: 'dueSoon', label: '期限が近い順' },
  { id: 'recentComments', label: 'コメントが新しい順' },
] as const;
export type IssuePreset = typeof issuePresets[number]['id'];
export function isIssuePreset(value: unknown): value is IssuePreset {
  return issuePresets.some(item => item.id === value);
}
export function japanDay(value = new Date()): string {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Tokyo', year: 'numeric', month: '2-digit', day: '2-digit',
  }).formatToParts(value);
  const get = (type: string) => parts.find(part => part.type === type)?.value || '';
  return `${get('year')}-${get('month')}-${get('day')}`;
}
function timestamp(value?: string): number | null {
  const time = Date.parse(value || '');
  return Number.isFinite(time) ? time : null;
}
export function myAssigneeIds(data: Bootstrap): Set<string> {
  const email = data.currentUser?.email?.trim().toLowerCase();
  return new Set(email ? data.persons.filter(person =>
    person.email.trim().toLowerCase() === email,
  ).map(person => person.id) : []);
}
export function applyIssuePreset(
  issues: readonly Issue[], preset: IssuePreset, data: Bootstrap, today: string,
): Issue[] {
  const mine = myAssigneeIds(data);
  const latestComments = new Map<string, number>();
  for (const comment of data.comments) {
    const time = timestamp(comment.createdAt);
    if (time !== null && time > (latestComments.get(comment.issueId) ?? -Infinity)) {
      latestComments.set(comment.issueId, time);
    }
  }
  const filtered = issues.filter(issue => {
    if (preset === 'incomplete') return issue.status !== '完了';
    if (preset === 'assignedToMe') return mine.has(issue.assigneeId);
    if (preset === 'completedToday') {
      const completed = timestamp(issue.completedAt);
      return issue.status === '完了' && completed !== null && japanDay(new Date(completed)) === today;
    }
    return true;
  });
  function compare(a: number | null, b: number | null, descending: boolean): number {
    if (a === null && b === null) return 0;
    if (a === null) return 1;
    if (b === null) return -1;
    return descending ? b - a : a - b;
  }
  return filtered.sort((a, b) => {
    let compared = 0;
    if (preset === 'dueSoon') {
      compared = compare(timestamp(a.dueDate ? a.dueDate + 'T00:00:00Z' : ''),
        timestamp(b.dueDate ? b.dueDate + 'T00:00:00Z' : ''), false);
    } else if (preset === 'recentComments') {
      compared = compare(latestComments.get(a.id) ?? null, latestComments.get(b.id) ?? null, true);
    } else if (preset === 'completedToday') {
      compared = compare(timestamp(a.completedAt), timestamp(b.completedAt), true);
    }
    return compared || compare(timestamp(a.updatedAt), timestamp(b.updatedAt), true) ||
      (a.id < b.id ? -1 : a.id > b.id ? 1 : 0);
  });
}
