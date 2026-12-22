import { fileIo as fs } from '@kit.CoreFileKit';
import { findScheme, normalizeSchemeId } from './SchemeCatalog';

const LEGACY_DATA_SCHEME_ID: string = 'tiger_words';

export interface LearningCommand {
  clearPending: boolean;
  requestedAt: number;
  completedAt: number;
}

export function learningJournalPath(root: string, schemeId: string): string {
  const scheme = findScheme(normalizeSchemeId(schemeId));
  if (scheme.id === LEGACY_DATA_SCHEME_ID) {
    return `${root}/learning/sentence-learning.tsv`;
  }
  return `${root}/learning/schemes/${scheme.id}/sentence-learning.tsv`;
}

export function countLearningEntries(path: string): number {
  if (!fs.accessSync(path)) {
    return 0;
  }
  try {
    const content = fs.readTextSync(path);
    const lines = content.split('\n');
    let count = 0;
    for (let index = 0; index < lines.length; index++) {
      const line = lines[index].trim();
      if (line.length === 0 || line.startsWith('#')) {
        continue;
      }
      const fields = line.split('\t');
      if (fields.length !== 9) {
        continue;
      }
      if (fields[0] === '学习') {
        count++;
      } else if (fields[0] === '撤销') {
        count = Math.max(0, count - 1);
      } else if (fields[0] === '清空') {
        count = 0;
      }
    }
    return count;
  } catch (_error) {
    return 0;
  }
}

export class LearningCommandStore {
  private readonly path: string;

  constructor(configDirectory: string) {
    this.path = `${configDirectory}/learning-command.json`;
  }

  load(): LearningCommand {
    if (!fs.accessSync(this.path)) {
      return { clearPending: false, requestedAt: 0, completedAt: 0 };
    }
    try {
      const parsed = JSON.parse(fs.readTextSync(this.path)) as LearningCommand;
      return {
        clearPending: parsed.clearPending === true,
        requestedAt: typeof parsed.requestedAt === 'number' ? parsed.requestedAt : 0,
        completedAt: typeof parsed.completedAt === 'number' ? parsed.completedAt : 0
      };
    } catch (_error) {
      return { clearPending: false, requestedAt: 0, completedAt: 0 };
    }
  }

  save(command: LearningCommand): void {
    const temporaryPath = `${this.path}.tmp`;
    const file = fs.openSync(temporaryPath, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
    try {
      fs.writeSync(file.fd, JSON.stringify(command));
      fs.fsyncSync(file.fd);
    } finally {
      fs.closeSync(file);
    }
    fs.renameSync(temporaryPath, this.path);
  }

  requestClear(): void {
    this.save({ clearPending: true, requestedAt: Date.now(), completedAt: this.load().completedAt });
  }
}
