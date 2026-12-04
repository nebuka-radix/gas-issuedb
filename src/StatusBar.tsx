import { createPortal } from 'react-dom';
import { AlertCircle, Check, GitBranch, LoaderCircle, UserRound } from 'lucide-react';
import type { CurrentUser } from './types';

interface Props {
  user?: CurrentUser;
  loading: boolean;
  busy: boolean;
  dirty: boolean;
  error: boolean;
}

export default function StatusBar({
  user, loading, busy, dirty, error,
}: Props) {
  const account = loading
    ? 'アカウント読み込み中'
    : user?.name || user?.email || 'アカウント取得不可';

  const state = busy ? '保存中'
    : loading ? '読み込み中'
    : error ? 'エラーあり'
    : dirty ? '未保存'
    : '準備完了';

  return createPortal(
    <footer className="statusbar shared-statusbar" aria-label="共通ステータスバー">
      <span className="statusbar-project">
        <GitBranch size={13} />
        {__PROJECT__}
      </span>

      <span className="statusbar-state" role="status">
        {busy || loading
          ? <LoaderCircle size={13} className="animate-spin" />
          : error ? <AlertCircle size={13} /> : <Check size={13} />}
        {state}
      </span>

      <span className="statusbar-environment">
        {__MOCK__ ? 'モック / localStorage' : 'Google Apps Script'}
      </span>

      <span
        className="statusbar-account"
        title={user?.email ? `${account}\n${user.email}` : account}
      >
        <UserRound size={13} />
        <span className="statusbar-account-name">{account}</span>
      </span>
    </footer>,
    document.body,
  );
}
