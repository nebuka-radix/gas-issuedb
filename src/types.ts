export const statuses = ['未着手', '進行中', '保留', '完了'] as const;
export const priorities = ['低', '中', '高'] as const;
export type Status = typeof statuses[number];
export type Priority = typeof priorities[number];

export interface Issue {
  id: string;
  title: string;
  description: string;
  status: Status;
  priority: Priority;
  assigneeId: string;
  dueDate: string;
  createdAt: string;
  updatedAt: string;
  completedAt?: string;
}

export interface Comment {
  id: string;
  issueId: string;
  body: string;
  author: string;
  createdAt: string;
}

export interface Person {
  id: string;
  name: string;
  email: string;
}

export interface CurrentUser {
  name: string;
  email: string;
}

export interface Bootstrap {
  currentUser?: CurrentUser;
  issues: Issue[];
  comments: Comment[];
  persons: Person[];
}

export interface Repository {
  load(forceRefresh?: boolean): Promise<Bootstrap>;
  save(issue: Issue): Promise<Issue>;
  remove(id: string, updatedAt: string): Promise<void>;
  comment(issueId: string, body: string): Promise<Comment>;
}
