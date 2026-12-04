/// <reference types="vite/client" />
declare const __APP_TITLE__: string;
declare const __PROJECT__: string;
declare const __MOCK__: boolean;

interface GasRunner {
  withSuccessHandler(callback: (value: unknown) => void): GasRunner;
  withFailureHandler(callback: (error: { message?: string }) => void): GasRunner;
  getBootstrap(forceRefresh?: boolean): void;
  saveIssue(issue: unknown): void;
  deleteIssue(id: string, updatedAt: string): void;
  addComment(issueId: string, body: string): void;
}

interface Window {
  google?: { script?: { run: GasRunner } };
}
