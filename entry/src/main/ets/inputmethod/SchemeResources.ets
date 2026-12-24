import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { gzipRawFileSize, inflateRawFile } from 'libtiger_ime.so';
import { ImeScheme } from './SchemeCatalog';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerSchemeResources';
const SCHEME_PREPARE_LOCK_WAIT_MS: number = 120;
const SCHEME_PREPARE_LOCK_TIMEOUT_MS: number = 90000;
const SCHEME_LOCK_CONTENTION_CODE: number = 13900034;

export const STORAGE_SCHEME_PREPARATION: string = 'imeSchemePreparation';

export interface SchemePreparationState {
  active: boolean;
  schemeId: string;
  schemeName: string;
  resourceName: string;
  completed: number;
  total: number;
  waiting: boolean;
  error: string;
}

export const EMPTY_SCHEME_PREPARATION_STATE: SchemePreparationState = {
  active: false,
  schemeId: '',
  schemeName: '',
  resourceName: '',
  completed: 0,
  total: 0,
  waiting: false,
  error: ''
};

const schemePreparationTasks: Map<string, Promise<void>> = new Map<string, Promise<void>>();
let schemePreparationSequence: number = 0;

function schemeCoreDirectory(root: string, scheme: ImeScheme): string {
  return `${root}/core/schemes/${scheme.id}`;
}

function rawResourceName(scheme: ImeScheme, name: string): string {
  return `schemes/${scheme.id}/${name}.gz`;
}

function schemePreparationKey(root: string, scheme: ImeScheme): string {
  return `${root}:${scheme.id}`;
}

function schemeLockPath(root: string, scheme: ImeScheme): string {
  return `${root}/tmp/scheme-${scheme.id}.lock`;
}

function ensureDirectory(directory: string): void {
  if (!fs.accessSync(directory)) {
    fs.mkdirSync(directory, true);
  }
}

function yieldToUi(): Promise<void> {
  return new Promise<void>((resolve) => {
    setTimeout(() => resolve(), 0);
  });
}

function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve) => {
    setTimeout(() => resolve(), ms);
  });
}

function publishSchemePreparation(state: SchemePreparationState): void {
  AppStorage.setOrCreate(STORAGE_SCHEME_PREPARATION, state);
}

export function resetSchemePreparationState(): void {
  schemePreparationSequence++;
  publishSchemePreparation({
    active: false,
    schemeId: '',
    schemeName: '',
    resourceName: '',
    completed: 0,
    total: 0,
    waiting: false,
    error: ''
  });
}

function publishActivePreparation(scheme: ImeScheme, sequence: number, resourceName: string,
  completed: number, waiting: boolean): void {
  if (sequence !== schemePreparationSequence) {
    return;
  }
  publishSchemePreparation({
    active: true,
    schemeId: scheme.id,
    schemeName: scheme.name,
    resourceName: resourceName,
    completed: completed,
    total: scheme.resources.length,
    waiting: waiting,
    error: ''
  });
}

function publishFinishedPreparation(scheme: ImeScheme, sequence: number, error: string): void {
  if (sequence !== schemePreparationSequence) {
    return;
  }
  publishSchemePreparation({
    active: false,
    schemeId: scheme.id,
    schemeName: scheme.name,
    resourceName: '',
    completed: error.length === 0 ? scheme.resources.length : 0,
    total: scheme.resources.length,
    waiting: false,
    error: error
  });
}

function cleanupTemporaryFile(path: string): void {
  try {
    if (fs.accessSync(path)) {
      fs.unlinkSync(path);
    }
  } catch (_error) {
    // Ignore cleanup failures for the temporary copy.
  }
}

function ensureSchemeResource(context: common.Context, root: string, scheme: ImeScheme, name: string): void {
  const directory = schemeCoreDirectory(root, scheme);
  const temporaryDirectory = `${root}/tmp`;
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
    if (!needsCopy) {
      return;
    }
    const suffix = `${Date.now()}-${Math.floor(Math.random() * 1000000)}`;
    const temporary = `${temporaryDirectory}/${scheme.id}-${name}-${suffix}.copy`;
    let inflated = 0;
    try {
      inflated = inflateRawFile(raw.fd, raw.offset, raw.length, temporary);
    } catch (error) {
      cleanupTemporaryFile(temporary);
      throw error as Error;
    }
    if (inflated !== expectedSize) {
      cleanupTemporaryFile(temporary);
      throw new Error(`复制内置码表失败：${scheme.name}/${name}`);
    }
    if (fs.accessSync(destination)) {
      fs.unlinkSync(destination);
    }
    fs.renameSync(temporary, destination);
  } finally {
    try {
      context.resourceManager.closeRawFdSync(rawName);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'closeRawFdSync failed: %{public}s', JSON.stringify(error));
    }
  }
}

function ensurePreparationDirectories(root: string, scheme: ImeScheme): void {
  ensureDirectory(`${root}/core`);
  ensureDirectory(`${root}/models`);
  ensureDirectory(`${root}/config`);
  ensureDirectory(`${root}/learning`);
  ensureDirectory(`${root}/tmp`);
  ensureDirectory(`${root}/core/schemes`);
  ensureDirectory(`${root}/config/schemes`);
  ensureDirectory(`${root}/learning/schemes`);
  ensureDirectory(schemeCoreDirectory(root, scheme));
  ensureDirectory(`${root}/config/schemes/${scheme.id}`);
  ensureDirectory(`${root}/learning/schemes/${scheme.id}`);
}

async function prepareSchemeResourcesLocked(context: common.Context, root: string, scheme: ImeScheme,
  sequence: number): Promise<void> {
  ensurePreparationDirectories(root, scheme);
  const lockPath = schemeLockPath(root, scheme);
  const deadline = Date.now() + SCHEME_PREPARE_LOCK_TIMEOUT_MS;
  let waitingPublished = false;
  while (true) {
    if (isSchemeResourcesReady(context, root, scheme)) {
      publishFinishedPreparation(scheme, sequence, '');
      return;
    }
    const lockFile = fs.openSync(lockPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
    let locked = false;
    let canProceed = false;
    try {
      lockFile.tryLock(true);
      locked = true;
      canProceed = true;
    } catch (error) {
      const code = (error as BusinessError).code;
      if (code === SCHEME_LOCK_CONTENTION_CODE) {
        canProceed = false;
      } else {
        hilog.warn(DOMAIN, TAG, 'scheme file lock unavailable: %{public}s', JSON.stringify(error));
        canProceed = true;
      }
    }
    if (!canProceed) {
      try {
        fs.closeSync(lockFile);
      } catch (_error) {
        // Ignore close failures after lock contention.
      }
      if (!waitingPublished) {
        publishActivePreparation(scheme, sequence, '', 0, true);
        waitingPublished = true;
      }
      if (Date.now() >= deadline) {
        throw new Error(`等待${scheme.name}码表准备超时`);
      }
      await delay(SCHEME_PREPARE_LOCK_WAIT_MS);
      continue;
    }
    try {
      for (let index = 0; index < scheme.resources.length; index++) {
        const name = scheme.resources[index];
        publishActivePreparation(scheme, sequence, name, index, false);
        await yieldToUi();
        ensureSchemeResource(context, root, scheme, name);
      }
      publishFinishedPreparation(scheme, sequence, '');
      return;
    } finally {
      if (locked) {
        try {
          lockFile.unlock();
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'unlock scheme file failed: %{public}s', JSON.stringify(error));
        }
      }
      try {
        fs.closeSync(lockFile);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'close scheme lock failed: %{public}s', JSON.stringify(error));
      }
    }
  }
}

export function isSchemeResourcesReady(context: common.Context, root: string, scheme: ImeScheme): boolean {
  try {
    verifySchemeResources(context, `${root}/core`, scheme);
    return true;
  } catch (_error) {
    return false;
  }
}

async function runSchemePreparation(context: common.Context, root: string, scheme: ImeScheme,
  sequence: number): Promise<void> {
  try {
    await prepareSchemeResourcesLocked(context, root, scheme, sequence);
  } catch (error) {
    const message = error instanceof Error ? error.message : JSON.stringify(error);
    publishFinishedPreparation(scheme, sequence, message);
    throw error as Error;
  }
}

export function ensureSchemeResourcesPrepared(context: common.Context, root: string,
  scheme: ImeScheme): Promise<void> {
  const key = schemePreparationKey(root, scheme);
  const existing = schemePreparationTasks.get(key);
  if (existing !== undefined) {
    return existing;
  }
  if (isSchemeResourcesReady(context, root, scheme)) {
    return Promise.resolve();
  }
  const sequence = ++schemePreparationSequence;
  publishActivePreparation(scheme, sequence, '', 0, false);
  const task = runSchemePreparation(context, root, scheme, sequence);
  schemePreparationTasks.set(key, task);
  task.then(() => {
    if (schemePreparationTasks.get(key) === task) {
      schemePreparationTasks.delete(key);
    }
  }, () => {
    if (schemePreparationTasks.get(key) === task) {
      schemePreparationTasks.delete(key);
    }
  });
  return task;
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
        throw new Error(`内置码表尚未准备：${scheme.name}/${name}，请重试或打开主应用`);
      }
      let actualSize = 0;
      try {
        actualSize = fs.statSync(destination).size;
      } catch (_error) {
        throw new Error(`内置码表无法读取：${scheme.name}/${name}，请重试或打开主应用`);
      }
      if (actualSize !== expectedSize) {
        throw new Error(`内置码表不完整：${scheme.name}/${name}，请重试或打开主应用`);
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
