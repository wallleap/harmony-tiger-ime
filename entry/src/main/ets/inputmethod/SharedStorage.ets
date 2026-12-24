import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SettingsStore } from './SettingsStore';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerSharedStorage';
const MIGRATION_MARKER: string = '.ime-legacy-migrated';

// Issued with the approved input method data sharing capability in AGC.
export const SHARED_DATA_GROUP_ID: string = 'group.1516753898738609173';

export interface StorageRoot {
  root: string;
  shared: boolean;
}

export interface OpenedSharedStorage {
  storage: StorageRoot;
  store: SettingsStore;
}

export function configDirectory(root: string): string {
  return `${root}/config`;
}

export async function resolveStorageRoot(context: common.Context): Promise<StorageRoot> {
  if (SHARED_DATA_GROUP_ID.length === 0) {
    return { root: context.filesDir, shared: false };
  }
  try {
    const groupDirectory = await context.getGroupDir(SHARED_DATA_GROUP_ID);
    if (typeof groupDirectory === 'string' && groupDirectory.length > 0) {
      hilog.info(DOMAIN, TAG, 'Shared directory resolved: %{public}s', groupDirectory);
      return { root: groupDirectory, shared: true };
    }
    hilog.warn(DOMAIN, TAG, 'Shared directory is unavailable for the configured group');
  } catch (error) {
    hilog.warn(DOMAIN, TAG, 'Failed to resolve shared directory: %{public}s', JSON.stringify(error));
  }
  return { root: context.filesDir, shared: false };
}

function copyMissingTree(sourceDirectory: string, targetDirectory: string, overwrite: boolean): void {
  if (!fs.accessSync(sourceDirectory)) {
    return;
  }
  if (!fs.accessSync(targetDirectory)) {
    fs.mkdirSync(targetDirectory, true);
  }
  const names = fs.listFileSync(sourceDirectory);
  for (let index = 0; index < names.length; index++) {
    const name = names[index];
    if (name.endsWith('.tmp') || name.endsWith('.lock')) {
      continue;
    }
    const source = `${sourceDirectory}/${name}`;
    const target = `${targetDirectory}/${name}`;
    if (fs.statSync(source).isDirectory()) {
      copyMissingTree(source, target, overwrite);
    } else if (overwrite || !fs.accessSync(target)) {
      fs.copyFileSync(source, target);
    }
  }
}

export function migrateLegacyStorage(localRoot: string, sharedRoot: string, preferLocalConfig: boolean): void {
  if (localRoot === sharedRoot) {
    return;
  }
  let stage = 'prepare shared directory';
  try {
    if (!fs.accessSync(sharedRoot)) {
      fs.mkdirSync(sharedRoot, true);
    }
    const marker = `${sharedRoot}/${MIGRATION_MARKER}`;
    if (preferLocalConfig && !fs.accessSync(marker)) {
      stage = 'copy preferred local config';
      copyMissingTree(`${localRoot}/config`, `${sharedRoot}/config`, true);
      stage = 'copy local models';
      copyMissingTree(`${localRoot}/models`, `${sharedRoot}/models`, false);
      stage = 'copy local learning data';
      copyMissingTree(`${localRoot}/learning`, `${sharedRoot}/learning`, false);
      stage = 'write migration marker';
      const file = fs.openSync(marker, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
      fs.closeSync(file);
      return;
    }
    stage = 'copy missing local config';
    copyMissingTree(`${localRoot}/config`, `${sharedRoot}/config`, false);
    stage = 'copy missing local models';
    copyMissingTree(`${localRoot}/models`, `${sharedRoot}/models`, false);
    stage = 'copy missing local learning data';
    copyMissingTree(`${localRoot}/learning`, `${sharedRoot}/learning`, false);
  } catch (error) {
    hilog.warn(
      DOMAIN,
      TAG,
      'Failed to migrate legacy storage during %{public}s: %{public}s',
      stage,
      JSON.stringify(error)
    );
  }
}

export async function openSharedSettings(context: common.Context): Promise<SettingsStore> {
  const opened = await openSharedStorage(context);
  return opened.store;
}

export async function openSharedStorage(context: common.Context): Promise<OpenedSharedStorage> {
  const storage = await resolveStorageRoot(context);
  if (storage.shared) {
    migrateLegacyStorage(context.filesDir, storage.root, false);
  }
  return {
    storage: storage,
    store: new SettingsStore(configDirectory(storage.root))
  };
}
