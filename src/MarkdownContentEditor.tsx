import { useEffect, useId, useRef, useState } from 'react';
import { LoaderCircle, RefreshCw } from 'lucide-react';
import { monaco } from './monaco';
import { formatMarkdown } from './formatMarkdown';

interface Props {
  value: string;
  disabled?: boolean;
  onChange(value: string): void;
}

export default function MarkdownContentEditor({
  value, disabled = false, onChange,
}: Props) {
  const labelId = useId();
  const hostRef = useRef<HTMLDivElement>(null);
  const editorRef = useRef<monaco.editor.IStandaloneCodeEditor | null>(null);
  const onChangeRef = useRef(onChange);
  const disabledRef = useRef(disabled);
  const initialValueRef = useRef(value);
  const externalUpdate = useRef(false);
  const formattingRef = useRef(false);
  const [formatting, setFormatting] = useState(false);
  const [error, setError] = useState('');

  onChangeRef.current = onChange;
  disabledRef.current = disabled;

  useEffect(() => {
    const host = hostRef.current;
    if (!host) return;

    const model = monaco.editor.createModel(
      initialValueRef.current,
      'markdown',
    );

    const editor = monaco.editor.create(host, {
      model,
      theme: 'vs-dark',
      ariaLabel: '内容（Markdown）',
      automaticLayout: true,
      // markdown-table-alignment:v1
      fontFamily: 'Menlo, Monaco, "Courier New", monospace',
      fontLigatures: false,
      fontWeight: 'normal',
      letterSpacing: 0,
      wordWrap: 'off',
      wrappingIndent: 'same',
      minimap: { enabled: false },
      fontSize: 13,
      lineHeight: 22,
      tabSize: 2,
      insertSpaces: true,
      lineNumbers: 'on',
      scrollBeyondLastLine: false,
      renderWhitespace: 'selection',
      folding: true,
      padding: { top: 12, bottom: 12 },
      readOnly: disabledRef.current,
      fixedOverflowWidgets: true,
      accessibilitySupport: 'auto',
    });

    editorRef.current = editor;

    const subscription = editor.onDidChangeModelContent(() => {
      if (!externalUpdate.current) {
        setError('');
        onChangeRef.current(editor.getValue());
      }
    });

    return () => {
      editorRef.current = null;
      subscription.dispose();
      editor.dispose();
      model.dispose();
    };
  }, []);

  useEffect(() => {
    const editor = editorRef.current;
    if (!editor || editor.getValue() === value) return;

    externalUpdate.current = true;
    try {
      editor.setValue(value);
    } finally {
      externalUpdate.current = false;
    }
  }, [value]);

  useEffect(() => {
    editorRef.current?.updateOptions({
      readOnly: disabled || formatting,
    });
  }, [disabled, formatting]);

  async function autoFormat() {
    const editor = editorRef.current;
    const model = editor?.getModel();

    if (!editor || !model || disabledRef.current || formattingRef.current) return;

    const version = model.getVersionId();
    const before = model.getValue();

    formattingRef.current = true;
    setFormatting(true);
    setError('');
    editor.updateOptions({ readOnly: true });

    try {
      const formatted = await formatMarkdown(before);

      if (editorRef.current !== editor || model.isDisposed()) return;
      if (disabledRef.current) return;

      if (model.getVersionId() !== version) {
        setError('内容が変更されたため整形を中止しました。もう一度実行してください。');
        return;
      }

      if (formatted.length > 20000) {
        setError('整形後の内容が20,000文字を超えるため、整形を中止しました。');
        return;
      }

      if (formatted !== before) {
        const viewState = editor.saveViewState();
        editor.pushUndoStop();
        editor.executeEdits('markdown-auto-format', [{
          range: model.getFullModelRange(),
          text: formatted,
          forceMoveMarkers: true,
        }]);
        editor.pushUndoStop();

        if (viewState) editor.restoreViewState(viewState);
      }

      editor.focus();
    } catch (e) {
      if (editorRef.current === editor) {
        setError(e instanceof Error ? e.message : 'Markdown の整形に失敗しました。');
      }
    } finally {
      formattingRef.current = false;
      if (editorRef.current === editor) {
        editor.updateOptions({ readOnly: disabledRef.current });
        setFormatting(false);
      }
    }
  }

  return (
    <section className="markdown-content-field" aria-labelledby={labelId}>
      <div className="markdown-content-heading">
        <span id={labelId}>内容</span>
        <button
          type="button"
          className="markdown-format-button"
          aria-label="内容のMarkdownを自動整形"
          title="Markdownを整形（表の列幅も調整）"
          disabled={disabled || formatting}
          onClick={() => void autoFormat()}
        >
          {formatting
            ? <LoaderCircle size={15} className="animate-spin" />
            : <RefreshCw size={15} />}
        </button>
        <span className="markdown-language-label">Markdown</span>
      </div>

      <div className="markdown-editor-frame" aria-busy={formatting}>
        <div ref={hostRef} className="markdown-editor-host" />
      </div>

      <div className="markdown-content-footer">
        <span>更新アイコンで表・Markdownを整形</span>
        <span className={value.length > 20000 ? 'text-red-300' : ''}>
          {value.length.toLocaleString()} / 20,000
        </span>
      </div>

      {value.length > 20000 && (
        <p className="markdown-format-error" role="alert">
          内容が保存上限の20,000文字を超えています。
        </p>
      )}

      {error && <p className="markdown-format-error" role="alert">{error}</p>}
    </section>
  );
}
