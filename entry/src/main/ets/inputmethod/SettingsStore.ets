import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  cloneSettings,
  DEFAULT_SETTINGS,
  ImeSettings,
  normalizeSettings
} from './ImeTypes';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerSettings';

export class SettingsStore {
  private readonly path: string;
  private readonly temporaryPath: string;

  constructor(configDirectory: string) {
    this.path = `${configDirectory}/settings.json`;
    this.temporaryPath = `${configDirectory}/settings.json.tmp`;
  }

  load(): ImeSettings {
    if (!fs.accessSync(this.path)) {
      return cloneSettings(DEFAULT_SETTINGS);
    }
    try {
      const text = fs.readTextSync(this.path);
      const parsed = JSON.parse(text) as ImeSettings;
      return normalizeSettings(parsed);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'Failed to read settings: %{public}s', JSON.stringify(error));
      return cloneSettings(DEFAULT_SETTINGS);
    }
  }

  save(settings: ImeSettings): void {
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
