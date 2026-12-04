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
