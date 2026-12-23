import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  cloneSettings,
  DEFAULT_SETTINGS,
  ImeSettings,
  normalizeKeyboardLayout,
  normalizeSettings,
  normalizeToolbarShortcutIds
} from './ImeTypes';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerSettings';

interface LegacyKeyboardLayoutSettings {
  keyboardLayout?: number;
}

interface LegacyToolbarShortcutSettings {
  toolbarShortcutIds?: string[];
}

export class SettingsStore {
  private readonly directory: string;
  private readonly path: string;
  private readonly temporaryPath: string;

  constructor(configDirectory: string) {
    this.directory = configDirectory;
    this.path = `${configDirectory}/settings.json`;
    this.temporaryPath = `${configDirectory}/settings.json.tmp`;
  }

  load(): ImeSettings {
    const loaded = this.loadIfExists();
    if (loaded !== null) {
      return loaded;
    }
    return cloneSettings(DEFAULT_SETTINGS);
  }

  loadIfExists(): ImeSettings | null {
    if (!fs.accessSync(this.path)) {
      return null;
    }
    try {
      const text = fs.readTextSync(this.path);
      const parsed = JSON.parse(text) as ImeSettings;
      return normalizeSettings(parsed);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'Failed to read settings: %{public}s', JSON.stringify(error));
      return null;
    }
  }

  loadLegacyKeyboardLayout(): number | null {
    if (!fs.accessSync(this.path)) {
      return null;
    }
    try {
      const parsed = JSON.parse(fs.readTextSync(this.path)) as LegacyKeyboardLayoutSettings;
      if (typeof parsed.keyboardLayout !== 'number') {
        return null;
      }
      return normalizeKeyboardLayout(parsed.keyboardLayout);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'Failed to read legacy keyboard layout: %{public}s',
        JSON.stringify(error));
      return null;
    }
  }

  loadLegacyToolbarShortcutIds(): string[] | null {
    if (!fs.accessSync(this.path)) {
      return null;
    }
    try {
      const parsed = JSON.parse(fs.readTextSync(this.path)) as LegacyToolbarShortcutSettings;
      if (!Array.isArray(parsed.toolbarShortcutIds)) {
        return null;
      }
      return normalizeToolbarShortcutIds(parsed.toolbarShortcutIds);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'Failed to read legacy toolbar shortcuts: %{public}s',
        JSON.stringify(error));
      return null;
    }
  }

  save(settings: ImeSettings): void {
    if (!fs.accessSync(this.directory)) {
      fs.mkdirSync(this.directory, true);
    }
    const file = fs.openSync(
      this.temporaryPath,
      fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY
    );
    try {
      fs.writeSync(file.fd, JSON.stringify(settings, null, 2));
      fs.fsyncSync(file.fd);
    } finally {
      fs.closeSync(file);
    }
    fs.renameSync(this.temporaryPath, this.path);
  }
}
