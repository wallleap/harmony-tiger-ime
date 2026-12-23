import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  normalizeKeyboardLayout,
  normalizeToolbarShortcutIds,
  normalizeTraditionalInputSettings,
  TraditionalInputSettings
} from './ImeTypes';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerImeLocal';

interface KeyboardLayoutFile {
  keyboardLayout?: number;
}

interface ToolbarShortcutFile {
  toolbarShortcutIds?: string[];
}

interface TraditionalInputFile {
  enabled?: boolean;
  variant?: string;
}

export function imeLocalDirectory(filesDir: string): string {
  return `${filesDir}/ime-local`;
}

export class KeyboardLayoutStore {
  private readonly directory: string;
  private readonly path: string;
  private readonly temporaryPath: string;

  constructor(filesDir: string) {
    this.directory = imeLocalDirectory(filesDir);
    this.path = `${this.directory}/keyboard-layout.json`;
    this.temporaryPath = `${this.path}.tmp`;
  }

  load(): number | null {
    if (!fs.accessSync(this.path)) {
      return null;
    }
    try {
      const parsed = JSON.parse(fs.readTextSync(this.path)) as KeyboardLayoutFile;
      if (typeof parsed.keyboardLayout !== 'number') {
        return null;
      }
      return normalizeKeyboardLayout(parsed.keyboardLayout);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'read keyboard layout failed: %{public}s', JSON.stringify(error));
      return null;
    }
  }

  save(layout: number): void {
    writeLocalJson(this.directory, this.path, this.temporaryPath,
      JSON.stringify({ keyboardLayout: normalizeKeyboardLayout(layout) }));
  }
}

export class ToolbarShortcutStore {
  private readonly directory: string;
  private readonly path: string;
  private readonly temporaryPath: string;

  constructor(filesDir: string) {
    this.directory = imeLocalDirectory(filesDir);
    this.path = `${this.directory}/toolbar-shortcuts.json`;
    this.temporaryPath = `${this.path}.tmp`;
  }

  load(): string[] | null {
    if (!fs.accessSync(this.path)) {
      return null;
    }
    try {
      const parsed = JSON.parse(fs.readTextSync(this.path)) as ToolbarShortcutFile;
      if (!Array.isArray(parsed.toolbarShortcutIds)) {
        return null;
      }
      return normalizeToolbarShortcutIds(parsed.toolbarShortcutIds);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'read toolbar shortcuts failed: %{public}s', JSON.stringify(error));
      return null;
    }
  }

  save(ids: string[]): void {
    writeLocalJson(this.directory, this.path, this.temporaryPath,
      JSON.stringify({ toolbarShortcutIds: normalizeToolbarShortcutIds(ids) }));
  }
}

export class TraditionalInputStore {
  private readonly directory: string;
  private readonly path: string;
  private readonly temporaryPath: string;

  constructor(filesDir: string) {
    this.directory = imeLocalDirectory(filesDir);
    this.path = `${this.directory}/traditional-input.json`;
    this.temporaryPath = `${this.path}.tmp`;
  }

  load(): TraditionalInputSettings | null {
    if (!fs.accessSync(this.path)) {
      return null;
    }
    try {
      const parsed = JSON.parse(fs.readTextSync(this.path)) as TraditionalInputFile;
      if (typeof parsed.enabled !== 'boolean' || typeof parsed.variant !== 'string') {
        return null;
      }
      return normalizeTraditionalInputSettings({
        enabled: parsed.enabled,
        variant: parsed.variant
      });
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'read traditional input failed: %{public}s', JSON.stringify(error));
      return null;
    }
  }

  save(settings: TraditionalInputSettings): void {
    const normalized = normalizeTraditionalInputSettings(settings);
    writeLocalJson(this.directory, this.path, this.temporaryPath, JSON.stringify({
      enabled: normalized.enabled,
      variant: normalized.variant
    }));
  }
}

function writeLocalJson(directory: string, path: string, temporaryPath: string, content: string): void {
  if (!fs.accessSync(directory)) {
    fs.mkdirSync(directory, true);
  }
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
  fs.renameSync(temporaryPath, path);
}
