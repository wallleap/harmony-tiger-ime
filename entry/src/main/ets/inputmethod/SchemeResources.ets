import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { gzipRawFileSize, inflateRawFile } from 'libtiger_ime.so';
import { IME_SCHEMES, ImeScheme } from './SchemeCatalog';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerSchemeResources';
const schemePreparationTasks: Map<string, Promise<void>> = new Map<string, Promise<void>>();

function schemeCoreDirectory(root: string, scheme: ImeScheme): string {
  return `${root}/core/schemes/${scheme.id}`;
}

function rawResourceName(scheme: ImeScheme, name: string): string {
  return `schemes/${scheme.id}/${name}.gz`;
}

function ensureDirectory(directory: string): void {
  if (!fs.accessSync(directory)) {
    fs.mkdirSync(directory, true);
  }
}

export function ensureSharedStorageDirectories(root: string): void {
  const directories: string[] = [
    `${root}/core`,
    `${root}/models`,
    `${root}/config`,
    `${root}/learning`,
    `${root}/tmp`
  ];
  for (let index = 0; index < IME_SCHEMES.length; index++) {
    const scheme = IME_SCHEMES[index];
    directories.push(schemeCoreDirectory(root, scheme));
    directories.push(`${root}/config/schemes/${scheme.id}`);
    directories.push(`${root}/learning/schemes/${scheme.id}`);
  }
  for (let index = 0; index < directories.length; index++) {
    try {
      ensureDirectory(directories[index]);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'ensure directory failed: %{public}s (%{public}s)',
        directories[index], JSON.stringify(error));
    }
  }
}

export function ensureSchemeResources(context: common.Context, root: string, scheme: ImeScheme): void {
  const directory = schemeCoreDirectory(root, scheme);
  const temporaryDirectory = `${root}/tmp`;
  ensureDirectory(directory);
  ensureDirectory(temporaryDirectory);
  for (let index = 0; index < scheme.resources.length; index++) {
    const name = scheme.resources[index];
    const rawName = rawResourceName(scheme, name);
    const destination = `${directory}/${name}`;
    const raw = context.resourceManager.getRawFdSync(rawName);
    try {
      const expectedSize = gzipRawFileSize(raw.fd, raw.offset, raw.length);
      if (expectedSize < 0) {
        throw new Error(`内置码表格式无效：${scheme.name}/${name}`);
      }
      let needsCopy = !fs.accessSync(destination);
      if (!needsCopy) {
        try {
          needsCopy = fs.statSync(destination).size !== expectedSize;
        } catch (_error) {
          needsCopy = true;
        }
      }
      if (needsCopy) {
        const temporary = `${temporaryDirectory}/${scheme.id}-${name}.copy`;
        const inflated = inflateRawFile(raw.fd, raw.offset, raw.length, temporary);
        if (inflated !== expectedSize) {
          try {
            if (fs.accessSync(temporary)) {
              fs.unlinkSync(temporary);
            }
          } catch (_error) {
            // Ignore cleanup failures for the temporary copy.
          }
          throw new Error(`复制内置码表失败：${scheme.name}/${name}`);
        }
        if (fs.accessSync(destination)) {
          fs.unlinkSync(destination);
        }
        fs.renameSync(temporary, destination);
      }
    } finally {
      try {
        context.resourceManager.closeRawFdSync(rawName);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'closeRawFdSync failed: %{public}s', JSON.stringify(error));
      }
    }
  }
}

async function prepareAllBuiltInSchemeResources(context: common.Context, root: string): Promise<void> {
  ensureSharedStorageDirectories(root);
  for (let index = 0; index < IME_SCHEMES.length; index++) {
    const scheme = IME_SCHEMES[index];
    try {
      ensureSchemeResources(context, root, scheme);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'prepare scheme resources failed: %{public}s (%{public}s)',
        scheme.id, JSON.stringify(error));
    }
    await new Promise<void>((resolve) => {
      setTimeout(() => resolve(), 0);
    });
  }
}

export async function ensureAllBuiltInSchemeResources(context: common.Context,
  root: string): Promise<void> {
  const existing = schemePreparationTasks.get(root);
  if (existing !== undefined) {
    await existing;
    return;
  }
  const task = prepareAllBuiltInSchemeResources(context, root);
  schemePreparationTasks.set(root, task);
  try {
    await task;
  } finally {
    schemePreparationTasks.delete(root);
  }
}

export function verifySchemeResources(context: common.Context, coreDirectory: string,
  scheme: ImeScheme): void {
  const directory = `${coreDirectory}/schemes/${scheme.id}`;
  for (let index = 0; index < scheme.resources.length; index++) {
    const name = scheme.resources[index];
    const rawName = rawResourceName(scheme, name);
    const destination = `${directory}/${name}`;
    const raw = context.resourceManager.getRawFdSync(rawName);
    try {
      const expectedSize = gzipRawFileSize(raw.fd, raw.offset, raw.length);
      if (expectedSize < 0) {
        throw new Error(`内置码表格式无效：${scheme.name}/${name}`);
      }
      if (!fs.accessSync(destination)) {
        throw new Error(`内置码表尚未准备：${scheme.name}/${name}，请先打开主应用`);
      }
      let actualSize = 0;
      try {
        actualSize = fs.statSync(destination).size;
      } catch (_error) {
        throw new Error(`内置码表无法读取：${scheme.name}/${name}，请先打开主应用`);
      }
      if (actualSize !== expectedSize) {
        throw new Error(`内置码表不完整：${scheme.name}/${name}，请先打开主应用`);
      }
    } finally {
      try {
        context.resourceManager.closeRawFdSync(rawName);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'closeRawFdSync failed: %{public}s', JSON.stringify(error));
      }
    }
  }
}
