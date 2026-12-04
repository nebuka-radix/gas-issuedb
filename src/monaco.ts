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
