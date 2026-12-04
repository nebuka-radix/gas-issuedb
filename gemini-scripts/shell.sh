mkdir -p gemini-scripts

cat > gemini-scripts/022-add-monaco-markdown-editor.sh <<'SCRIPT'
#!/bin/zsh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

node --input-type=module <<'NODE'
import { readFileSync } from 'node:fs';

const source = readFileSync('src/IssueEditorModal.tsx', 'utf8');
if (source.includes("import MarkdownContentEditor from './MarkdownContentEditor';")) {
  throw new Error('Monaco Editor は適用済みです。');
}

const pattern = /<label className="field">\s*内容\s*<textarea[\s\S]*?\/>\s*<\/label>/g;
if ([...source.matchAll(pattern)].length !== 1) {
  throw new Error('内容欄を一意に特定できません。ファイルは変更していません。');
}
NODE

npm install 'monaco-editor@^0.52.2' 'prettier@^3.0.0'

cat > src/monaco.ts <<'EOF'
import * as monaco from 'monaco-editor/esm/vs/editor/editor.api';
import EditorWorker from 'monaco-editor/esm/vs/editor/editor.worker?worker&inline';
import 'monaco-editor/esm/vs/basic-languages/markdown/markdown.contribution';

const environment = globalThis as typeof globalThis & {
  MonacoEnvironment?: monaco.Environment;
};

environment.MonacoEnvironment = {
  ...environment.MonacoEnvironment,
  getWorker() {
    return new EditorWorker();
  },
};

export { monaco };
EOF

cat > src/formatMarkdown.ts <<'EOF'
import { format } from 'prettier/standalone';
import * as markdown from 'prettier/plugins/markdown';

export function formatMarkdown(value: string): Promise<string> {
  return format(value, {
    parser: 'markdown',
    plugins: [markdown],
    proseWrap: 'preserve',
    embeddedLanguageFormatting: 'off',
    endOfLine: 'lf',
    tabWidth: 2,
    printWidth: 100,
  });
}
EOF

cat > src/MarkdownContentEditor.tsx <<'EOF'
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
      wordWrap: 'on',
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
EOF

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
import ts from 'typescript';

const path = 'src/IssueEditorModal.tsx';
let source = readFileSync(path, 'utf8');

const pattern = /<label className="field">\s*内容\s*<textarea[\s\S]*?\/>\s*<\/label>/g;
const matches = [...source.matchAll(pattern)];

if (matches.length !== 1) {
  throw new Error('内容欄の構造が想定と異なります。モーダルは変更していません。');
}

source = source.replace(pattern, () => `<MarkdownContentEditor
            value={draft.description}
            disabled={busy}
            onChange={value => props.onChange({ description: value })}
          />`);

source = "import MarkdownContentEditor from './MarkdownContentEditor';\n" + source;

const parsed = ts.createSourceFile(
  path, source, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX,
);

if (parsed.parseDiagnostics.length) {
  for (const diagnostic of parsed.parseDiagnostics) {
    console.error(ts.flattenDiagnosticMessageText(diagnostic.messageText, '\n'));
  }
  throw new Error('構文エラーを検出したため、モーダルは変更していません。');
}

writeFileSync(path, source);
NODE

node --input-type=module <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';

const path = 'src/style.css';
const source = readFileSync(path, 'utf8');
const marker = '/* monaco-markdown-content:v1 */';

if (source.includes(marker)) {
  throw new Error('Monaco 用 CSS は適用済みです。');
}

writeFileSync(path, source.trimEnd() + `

${marker}
.markdown-content-field {
  min-width: 0;
}
.markdown-content-heading {
  display: flex;
  align-items: center;
  gap: 7px;
  min-height: 28px;
  margin-bottom: 8px;
  color: #aaa;
  font-size: 12px;
}
.markdown-format-button {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 27px;
  height: 27px;
  border: 1px solid transparent;
  border-radius: 4px;
  background: transparent;
  color: #aaa;
}
.markdown-format-button:hover:not(:disabled) {
  border-color: #475569;
  background: #293744;
  color: #7dd3fc;
}
.markdown-language-label {
  margin-left: auto;
  color: #777;
  font-size: 10px;
}
.markdown-editor-frame {
  position: relative;
  height: clamp(300px, 48dvh, 720px);
  min-height: 220px;
  overflow: hidden;
  resize: vertical;
  border: 1px solid #454545;
  border-radius: 4px;
  background: #1e1e1e;
}
.markdown-editor-frame:focus-within {
  border-color: #38bdf8;
}
.markdown-editor-host {
  position: absolute;
  inset: 0;
}
.markdown-content-footer {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 5px 12px;
  margin-top: 7px;
  color: #777;
  font-size: 10px;
}
.markdown-format-error {
  margin-top: 8px;
  color: #ffb6b6;
  font-size: 12px;
  white-space: pre-wrap;
  overflow-wrap: anywhere;
}
`);
NODE

node --input-type=module <<'NODE'
import assert from 'node:assert/strict';
import { format } from 'prettier/standalone';
import * as markdown from 'prettier/plugins/markdown';

const options = {
  parser: 'markdown',
  plugins: [markdown],
  proseWrap: 'preserve',
  embeddedLanguageFormatting: 'off',
  endOfLine: 'lf',
  tabWidth: 2,
  printWidth: 100,
};

const input = '| Name | Value |\n|---|---|\n| A | 12345 |\n| Long name | 1 |\n';
const result = await format(input, options);
assert.notEqual(result, input);
assert.ok(result.includes('Long name'));
assert.equal(await format(result, options), result);

const code = '```js\nconst x={a:1}\n```\n';
assert.equal(await format(code, options), code);

console.log('Markdown の表整形・再整形の安定性・コードブロック保持を確認しました。');
NODE

npm run typecheck
npm run build:mock

git add .
git commit -m '内容欄にMonacoとMarkdownの表整形機能を追加'
SCRIPT

chmod +x gemini-scripts/022-add-monaco-markdown-editor.sh
zsh gemini-scripts/022-add-monaco-markdown-editor.sh