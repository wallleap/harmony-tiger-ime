import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  ClipboardItemView,
  CLIPBOARD_HISTORY_LIMIT,
  PhraseItemView,
  PHRASE_LIMIT
} from './ImeTypes';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerClipboardStore';

export class ClipboardStore {
  private readonly clipboardDirectory: string;
  private readonly phraseDirectory: string;
  private readonly clipboardPath: string;
  private readonly clipboardTemporaryPath: string;
  private readonly clipboardShownPath: string;
  private readonly clipboardShownTemporaryPath: string;
  private readonly phrasePath: string;
  private readonly phraseTemporaryPath: string;

  constructor(phraseDirectory: string, clipboardDirectory: string = phraseDirectory) {
    this.phraseDirectory = phraseDirectory;
    this.clipboardDirectory = clipboardDirectory;
    this.clipboardPath = `${clipboardDirectory}/clipboard.json`;
    this.clipboardTemporaryPath = `${clipboardDirectory}/clipboard.json.tmp`;
    this.clipboardShownPath = `${clipboardDirectory}/clipboard-shown.json`;
    this.clipboardShownTemporaryPath = `${clipboardDirectory}/clipboard-shown.json.tmp`;
    this.phrasePath = `${phraseDirectory}/phrases.json`;
    this.phraseTemporaryPath = `${phraseDirectory}/phrases.json.tmp`;
  }

  loadClipboard(): ClipboardItemView[] {
    if (!fs.accessSync(this.clipboardPath)) {
      return [];
    }
    try {
      const parsed = JSON.parse(fs.readTextSync(this.clipboardPath)) as ClipboardItemView[];
      if (!Array.isArray(parsed)) {
        return [];
      }
      const items: ClipboardItemView[] = [];
      for (let index = 0; index < parsed.length && items.length < CLIPBOARD_HISTORY_LIMIT; index++) {
        const item = parsed[index];
        if (item === null || item === undefined || typeof item.text !== 'string' ||
          item.text.trim().length === 0) {
          continue;
        }
        const id = typeof item.id === 'string' && item.id.length > 0
          ? item.id
          : `clipboard-${index}-${Date.now()}`;
        items.push({ id: id, text: item.text });
      }
      return items;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'Failed to read clipboard history: %{public}s', JSON.stringify(error));
      return [];
    }
  }

  saveClipboard(items: ClipboardItemView[]): void {
    this.ensureDirectory(this.clipboardDirectory);
    this.writeAtomically(this.clipboardTemporaryPath, this.clipboardPath, JSON.stringify(items));
  }

  loadShownClipboardIds(): string[] {
    if (!fs.accessSync(this.clipboardShownPath)) {
      return [];
    }
    try {
      const parsed = JSON.parse(fs.readTextSync(this.clipboardShownPath)) as string[];
      if (!Array.isArray(parsed)) {
        return [];
      }
      const ids: string[] = [];
      for (let index = 0; index < parsed.length; index++) {
        const id = parsed[index];
        if (typeof id === 'string' && id.length > 0) {
          ids.push(id);
        }
      }
      return ids;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'Failed to read shown clipboard ids: %{public}s', JSON.stringify(error));
      return [];
    }
  }

  saveShownClipboardIds(ids: string[]): void {
    this.ensureDirectory(this.clipboardDirectory);
    this.writeAtomically(this.clipboardShownTemporaryPath, this.clipboardShownPath, JSON.stringify(ids));
  }

  loadPhrases(): PhraseItemView[] {
    if (!fs.accessSync(this.phrasePath)) {
      return [];
    }
    try {
      const parsed = JSON.parse(fs.readTextSync(this.phrasePath)) as PhraseItemView[];
      if (!Array.isArray(parsed)) {
        return [];
      }
      const items: PhraseItemView[] = [];
      for (let index = 0; index < parsed.length && items.length < PHRASE_LIMIT; index++) {
        const item = parsed[index];
        if (item === null || item === undefined || typeof item.text !== 'string' ||
          item.text.trim().length === 0) {
          continue;
        }
        const id = typeof item.id === 'string' && item.id.length > 0
          ? item.id
          : `phrase-${index}-${Date.now()}`;
        const code = typeof item.code === 'string' ? item.code.trim() : '';
        items.push({ id: id, text: item.text, code: code });
      }
      return items;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'Failed to read phrases: %{public}s', JSON.stringify(error));
      return [];
    }
  }

  savePhrases(items: PhraseItemView[]): void {
    this.ensureDirectory(this.phraseDirectory);
    this.writeAtomically(this.phraseTemporaryPath, this.phrasePath, JSON.stringify(items));
  }

  migrateClipboardFrom(legacyDirectory: string): void {
    this.copyFileIfMissing(`${legacyDirectory}/clipboard.json`, this.clipboardPath);
    this.copyFileIfMissing(`${legacyDirectory}/clipboard-shown.json`, this.clipboardShownPath);
  }

  private copyFileIfMissing(sourcePath: string, targetPath: string): void {
    if (sourcePath === targetPath || fs.accessSync(targetPath) || !fs.accessSync(sourcePath)) {
      return;
    }
    try {
      this.ensureDirectory(this.clipboardDirectory);
      fs.copyFileSync(sourcePath, targetPath);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'migrate clipboard history failed: %{public}s', JSON.stringify(error));
    }
  }

  private ensureDirectory(directory: string): void {
    if (!fs.accessSync(directory)) {
      fs.mkdirSync(directory, true);
    }
  }

  private writeAtomically(temporaryPath: string, targetPath: string, content: string): void {
    const file = fs.openSync(
      temporaryPath,
      fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY
    );
    try {
      fs.writeSync(file.fd, content);
      fs.fsyncSync(file.fd);
    } finally {
      fs.closeSync(file);
    }
    fs.renameSync(temporaryPath, targetPath);
  }
}
