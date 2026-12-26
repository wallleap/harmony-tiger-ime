import { bundleManager, common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { gzipRawFileSize, inflateRawFile, rawFileSha256 } from 'libtiger_ime.so';
import { ImeScheme } from './SchemeCatalog';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerSchemeResources';
const SCHEME_RESOURCE_MANIFEST: string = '.resources-sha256.json';
const SCHEME_PREPARE_LOCK_WAIT_MS: number = 120;
const SCHEME_PREPARE_LOCK_TIMEOUT_MS: number = 90000;
const SCHEME_LOCK_CONTENTION_CODE: number = 13900034;
const SCHEME_RESOURCE_MANIFEST_VERSION: string = '2';
const SCHEME_RESOURCE_MANIFEST_VERSION_KEY: string = '$version';
const SCHEME_RESOURCE_MANIFEST_REVISION_KEY: string = '$sourceRevision';
const SCHEME_RESOURCE_MANIFEST_SIZE_PREFIX: string = '$size:';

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
let cachedSourceRevision: string = '';
let sourceRevisionResolved: boolean = false;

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

function resourceManifestPath(directory: string): string {
  return `${directory}/${SCHEME_RESOURCE_MANIFEST}`;
}

function readResourceManifest(directory: string): Record<string, string> {
  try {
    const path = resourceManifestPath(directory);
    if (!fs.accessSync(path)) {
      return {};
    }
    const parsed = JSON.parse(fs.readTextSync(path)) as Record<string, string>;
    if (parsed === null || typeof parsed !== 'object') {
      return {};
    }
    return parsed;
  } catch (_error) {
    return {};
  }
}

function writeResourceManifest(directory: string, manifest: Record<string, string>): void {
  const target = resourceManifestPath(directory);
  const temporary = `${target}.${Date.now()}.tmp`;
  const file = fs.openSync(temporary, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
  try {
    fs.writeSync(file.fd, JSON.stringify(manifest));
    fs.fsyncSync(file.fd);
  } finally {
    fs.closeSync(file);
  }
  fs.renameSync(temporary, target);
}

function resourceSourceRevision(): string {
  if (sourceRevisionResolved) {
    return cachedSourceRevision;
  }
  sourceRevisionResolved = true;
  try {
    const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    cachedSourceRevision =
      `${info.versionCode}:${info.versionName}:${info.installTime}:${info.updateTime}`;
  } catch (error) {
    hilog.warn(DOMAIN, TAG, 'bundle source revision unavailable: %{public}s', JSON.stringify(error));
    cachedSourceRevision = '';
  }
  return cachedSourceRevision;
}

function storedResourceSize(manifest: Record<string, string>, name: string): number {
  const text = manifest[`${SCHEME_RESOURCE_MANIFEST_SIZE_PREFIX}${name}`];
  if (text === undefined || text.length === 0) {
    return -1;
  }
  const parsed = Number(text);
  if (!Number.isSafeInteger(parsed) || parsed <= 0 || `${parsed}` !== text) {
    return -1;
  }
  return parsed;
}

function initializeManifestMetadata(manifest: Record<string, string>, revision: string): void {
  if (revision.length === 0) {
    return;
  }
  manifest[SCHEME_RESOURCE_MANIFEST_VERSION_KEY] = SCHEME_RESOURCE_MANIFEST_VERSION;
  manifest[SCHEME_RESOURCE_MANIFEST_REVISION_KEY] = revision;
}

function rawArchiveFingerprint(fd: number, offset: number, length: number): string {
  return `${length}:${rawFileSha256(fd, offset, length)}`;
}

function destinationSize(destination: string): number {
  try {
    return fs.accessSync(destination) ? fs.statSync(destination).size : -1;
  } catch (_error) {
    return -1;
  }
}

function ensureSchemeResource(context: common.Context, root: string, scheme: ImeScheme, name: string): string {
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
    const fingerprint = rawArchiveFingerprint(raw.fd, raw.offset, raw.length);
    const manifest = readResourceManifest(directory);
    if (manifest[name] === fingerprint && destinationSize(destination) === expectedSize) {
      return fingerprint;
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
    return fingerprint;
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
      const manifest: Record<string, string> = {};
      const revision = resourceSourceRevision();
      initializeManifestMetadata(manifest, revision);
      for (let index = 0; index < scheme.resources.length; index++) {
        const name = scheme.resources[index];
        publishActivePreparation(scheme, sequence, name, index, false);
        await yieldToUi();
        manifest[name] = ensureSchemeResource(context, root, scheme, name);
        const size = destinationSize(`${schemeCoreDirectory(root, scheme)}/${name}`);
        if (size > 0) {
          manifest[`${SCHEME_RESOURCE_MANIFEST_SIZE_PREFIX}${name}`] = `${size}`;
        }
      }
      writeResourceManifest(schemeCoreDirectory(root, scheme), manifest);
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
  const manifest = readResourceManifest(directory);
  const startedAt = Date.now();
  const revision = resourceSourceRevision();
  if (revision.length > 0 &&
    manifest[SCHEME_RESOURCE_MANIFEST_VERSION_KEY] === SCHEME_RESOURCE_MANIFEST_VERSION &&
    manifest[SCHEME_RESOURCE_MANIFEST_REVISION_KEY] === revision) {
    let complete = true;
    for (let index = 0; index < scheme.resources.length; index++) {
      const name = scheme.resources[index];
      const expectedSize = storedResourceSize(manifest, name);
      if (expectedSize < 0) {
        complete = false;
        break;
      }
      const actualSize = destinationSize(`${directory}/${name}`);
      if (actualSize < 0) {
        throw new Error(`内置码表尚未准备：${scheme.name}/${name}，请重试或打开主应用`);
      }
      if (actualSize !== expectedSize) {
        throw new Error(`内置码表不完整：${scheme.name}/${name}，请重试或打开主应用`);
      }
    }
    if (complete) {
      hilog.info(
        DOMAIN,
        TAG,
        'verified %{public}s resources from cached manifest: %{public}d ms',
        scheme.id,
        Date.now() - startedAt
      );
      return;
    }
  }
  const verifiedManifest: Record<string, string> = {};
  initializeManifestMetadata(verifiedManifest, revision);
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
      const actualSize = destinationSize(destination);
      if (actualSize < 0) {
        throw new Error(`内置码表尚未准备：${scheme.name}/${name}，请重试或打开主应用`);
      }
      const fingerprint = rawArchiveFingerprint(raw.fd, raw.offset, raw.length);
      if (actualSize !== expectedSize || manifest[name] !== fingerprint) {
        throw new Error(`内置码表不完整或版本已更新：${scheme.name}/${name}，请重试或打开主应用`);
      }
      verifiedManifest[name] = fingerprint;
      verifiedManifest[`${SCHEME_RESOURCE_MANIFEST_SIZE_PREFIX}${name}`] = `${expectedSize}`;
    } finally {
      try {
        context.resourceManager.closeRawFdSync(rawName);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'closeRawFdSync failed: %{public}s', JSON.stringify(error));
      }
    }
  }
  if (revision.length > 0) {
    try {
      writeResourceManifest(directory, verifiedManifest);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'update resource manifest failed: %{public}s', JSON.stringify(error));
    }
  }
  hilog.info(
    DOMAIN,
    TAG,
    'verified %{public}s resources: %{public}d ms',
    scheme.id,
    Date.now() - startedAt
  );
}
