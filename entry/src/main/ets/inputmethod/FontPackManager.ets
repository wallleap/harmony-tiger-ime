import { fileIo as fs, hash } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import { BusinessError, zlib } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  builtinFontPackDescriptor,
  BuiltinFontPackDescriptor,
  FONT_PACK_MAX_FONTS,
  FONT_PACK_MAX_IMPORT_TOTAL_BYTES,
  FONT_PACK_MAX_IMPORT_ZIP_BYTES,
  FontPackManifest,
  FontPackManifestFont,
  fontPackDirectory,
  fontPacksRoot,
  isFontFileName,
  isSafeFontFileName,
  loadFontPackManifest,
  stringifyFontPackManifest
} from './FontPackConfig';
import {
  defaultFontPackView,
  FONT_PACK_CUSTOM,
  FONT_PACK_FULL,
  FONT_PACK_MINIMAL,
  FontPackView,
  normalizeFontPackId
} from './ImeTypes';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerFontPack';
const SEGMENT_BYTES: number = 4 * 1024 * 1024;
const SEGMENT_MAX_ATTEMPTS: number = 4;
const SEGMENT_RETRY_DELAY_MS: number = 800;
const COPY_BUFFER_BYTES: number = 256 * 1024;
const CONNECT_TIMEOUT_MS: number = 10000;
const IDLE_TIMEOUT_MS: number = 20000;
const HTTP_TIMEOUT_ERROR_CODE: number = 2300028;

export interface FontImportItem {
  file: string;
  family: string;
  sha256: string;
  size: number;
  license: string;
  collectionIndex: number;
  sourcePath: string;
}

export interface FontImportDraft {
  items: FontImportItem[];
  skipped: number;
}

interface SegmentResult {
  ok: boolean;
  cancelled: boolean;
  error: string;
  timedOut?: boolean;
}

interface ParsedContentRange {
  hasValue: boolean;
  valid: boolean;
  start: number;
  end: number;
  total: number;
}

interface RawImportFont {
  sourcePath: string;
  originalName: string;
  license: string;
  collectionIndex: number;
}

function delay(milliseconds: number): Promise<void> {
  return new Promise<void>((resolve) => {
    setTimeout(() => {
      resolve();
    }, milliseconds);
  });
}

function errorText(error: Error): string {
  if (error.message && error.message.length > 0) {
    return error.message;
  }
  return JSON.stringify(error);
}

function isTimeoutError(error: Error): boolean {
  if ((error as BusinessError).code === HTTP_TIMEOUT_ERROR_CODE) {
    return true;
  }
  const message = errorText(error).toLowerCase();
  return message.indexOf('timeout') >= 0 || message.indexOf('timed out') >= 0 ||
    message.indexOf('超时') >= 0;
}

export class FontPackManager {
  private readonly root: string;
  private readonly packsDirectory: string;
  private readonly onUpdate: () => void;
  private activePackId: string = '';
  private state: string = '';
  private message: string = '';
  private downloaded: number = 0;
  private total: number = 0;
  private progress: number = 0;
  private request: http.HttpRequest | null = null;
  private generation: number = 0;
  private busy: boolean = false;
  private enabledPackId: string = 'off';
  private importRoot: string = '';

  constructor(root: string, onUpdate: () => void) {
    this.root = root;
    this.packsDirectory = fontPacksRoot(root);
    this.onUpdate = onUpdate;
    this.ensureDirectory(this.packsDirectory);
  }

  setEnabledPackId(packId: string): void {
    this.enabledPackId = normalizeFontPackId(packId);
  }

  async initialize(): Promise<void> {
    this.ensureDirectory(this.packsDirectory);
    this.cleanupInterruptedState(FONT_PACK_MINIMAL);
    this.cleanupInterruptedState(FONT_PACK_FULL);
    this.cleanupInterruptedState(FONT_PACK_CUSTOM);
    this.removePath(`${this.packsDirectory}/import`);
    this.importRoot = '';
    this.activePackId = '';
    this.state = '';
    this.message = '';
    this.publish();
  }

  view(packId: string): FontPackView {
    if (this.activePackId === packId && this.state.length > 0 && this.state !== 'ready') {
      return {
        packId: packId,
        state: this.state,
        message: this.message,
        downloaded: this.downloaded,
        total: this.total,
        progress: this.progress,
        fontCount: 0,
        installed: this.state === 'ready' && this.isInstalled(packId),
        enabled: this.enabledPackId === packId
      };
    }
    const result = defaultFontPackView(packId);
    result.enabled = this.enabledPackId === packId;
    const descriptor = builtinFontPackDescriptor(packId);
    if (descriptor !== null) {
      result.total = descriptor.zipSize;
    }
    const manifest = this.readInstalledManifest(packId);
    if (manifest !== null) {
      result.state = 'ready';
      result.installed = true;
      result.fontCount = manifest.fonts.length;
      if (descriptor !== null) {
        result.downloaded = descriptor.zipSize;
        result.total = descriptor.zipSize;
      } else {
        let totalBytes = 0;
        for (let index = 0; index < manifest.fonts.length; index++) {
          totalBytes += manifest.fonts[index].size;
        }
        result.downloaded = totalBytes;
        result.total = totalBytes;
      }
      result.progress = 100;
      return result;
    }
    const installedDirectory = fontPackDirectory(this.root, packId);
    if (fs.accessSync(installedDirectory)) {
      result.state = 'corrupt';
      result.message = packId === FONT_PACK_CUSTOM
        ? '自定义字体包文件异常，请重新导入' : '字体包文件异常，请重新下载';
      return result;
    }
    if (descriptor !== null) {
      const partPath = this.partPath(packId);
      const partSize = fs.accessSync(partPath) ? this.fileSize(partPath) : 0;
      if (partSize > 0) {
        result.downloaded = Math.min(partSize, descriptor.zipSize);
        result.progress = this.computeProgress(result.downloaded, descriptor.zipSize);
        if (partSize >= descriptor.zipSize) {
          result.state = 'paused';
          result.message = '下载已完成，可继续校验安装';
        } else {
          result.state = 'paused';
          result.message = '下载未完成，可继续下载';
        }
        result.total = descriptor.zipSize;
      }
    }
    return result;
  }

  isInstalled(packId: string): boolean {
    return this.readInstalledManifest(packId) !== null;
  }

  async download(packId: string): Promise<void> {
    const descriptor = builtinFontPackDescriptor(packId);
    if (descriptor === null) {
      return;
    }
    if (this.busy) {
      if (this.activePackId === packId) {
        return;
      }
      this.pauseActive();
    }
    if (this.isInstalled(packId)) {
      this.clearActiveState();
      this.publish();
      return;
    }
    this.ensureDirectory(this.packsDirectory);
    const job = ++this.generation;
    this.busy = true;
    this.activePackId = packId;
    this.state = 'downloading';
    this.message = '正在下载字体包…';
    this.total = descriptor.zipSize;
    this.downloaded = 0;
    this.progress = 0;
    const partPath = this.partPath(packId);
    let startOffset = fs.accessSync(partPath) ? this.fileSize(partPath) : 0;
    if (startOffset > descriptor.zipSize) {
      this.unlinkIfExists(partPath);
      startOffset = 0;
    }
    this.downloaded = startOffset;
    this.progress = this.computeProgress(startOffset, descriptor.zipSize);
    this.publish();
    if (startOffset === descriptor.zipSize) {
      await this.verifyPartAndInstall(packId, descriptor, job);
      return;
    }
    const sources = this.downloadSources(descriptor);
    let lastError = '';
    try {
      if (descriptor.priorityUrl.length > 0 && this.downloaded < descriptor.zipSize) {
        let priorityDone = false;
        for (let attempt = 0; attempt < SEGMENT_MAX_ATTEMPTS; attempt++) {
          if (job !== this.generation) {
            return;
          }
          if (attempt > 0) {
            this.message = `下载重试中（第 ${attempt + 1}/${SEGMENT_MAX_ATTEMPTS} 次）…`;
            this.publish();
            await delay(SEGMENT_RETRY_DELAY_MS * attempt);
            if (job !== this.generation) {
              return;
            }
          }
          const result = await this.fetchFullFile(descriptor.priorityUrl, job, descriptor);
          if (job !== this.generation || result.cancelled) {
            return;
          }
          if (result.ok) {
            priorityDone = true;
            break;
          }
          lastError = result.error;
          if (result.timedOut === true) {
            hilog.warn(
              DOMAIN,
              TAG,
              'priority source timeout, switching source: downloaded=%{public}d',
              this.downloaded
            );
            break;
          }
        }
        if (job !== this.generation) {
          return;
        }
        if (!priorityDone && this.downloaded < descriptor.zipSize) {
          this.message = '正在尝试备用下载源…';
          this.publish();
        }
      }
      if (this.downloaded < descriptor.zipSize) {
        for (let sourceIndex = 0; sourceIndex < sources.length; sourceIndex++) {
          if (job !== this.generation) {
            return;
          }
          const source = sources[sourceIndex];
          if (sourceIndex > 0) {
            this.message = `正在尝试备用下载源（${sourceIndex + 1}/${sources.length}）…`;
            this.publish();
          }
          let sourceFailed = false;
          while (this.downloaded < descriptor.zipSize) {
            if (job !== this.generation) {
              return;
            }
            let segmentDone = false;
            for (let attempt = 0; attempt < SEGMENT_MAX_ATTEMPTS; attempt++) {
              if (attempt > 0) {
                this.message = `下载重试中（第 ${attempt + 1}/${SEGMENT_MAX_ATTEMPTS} 次）…`;
                this.publish();
                await delay(SEGMENT_RETRY_DELAY_MS * attempt);
                if (job !== this.generation) {
                  return;
                }
              }
              const result = await this.fetchSegment(source, job, descriptor);
              if (job !== this.generation || result.cancelled) {
                return;
              }
              if (result.ok) {
                segmentDone = true;
                break;
              }
              lastError = result.error;
              if (result.timedOut === true) {
                hilog.warn(
                  DOMAIN,
                  TAG,
                  'segment timeout, switching source: source=%{public}d downloaded=%{public}d',
                  sourceIndex + 1,
                  this.downloaded
                );
                break;
              }
            }
            if (!segmentDone) {
              sourceFailed = true;
              break;
            }
          }
          if (job !== this.generation) {
            return;
          }
          if (!sourceFailed) {
            break;
          }
        }
      }
      if (job !== this.generation) {
        return;
      }
      if (this.downloaded !== descriptor.zipSize) {
        this.busy = false;
        this.state = this.downloaded > 0 ? 'paused' : 'absent';
        this.message = lastError.length > 0
          ? `下载失败：${lastError}`
          : '下载中断，可点击继续下载';
        this.publish();
        return;
      }
      await this.verifyPartAndInstall(packId, descriptor, job);
    } catch (error) {
      if (job !== this.generation) {
        return;
      }
      this.busy = false;
      this.message = `下载失败：${errorText(error as Error)}`;
      if (this.downloaded > 0 && fs.accessSync(partPath)) {
        this.state = 'paused';
      } else if (this.readInstalledManifest(packId) !== null) {
        this.clearActiveState();
      } else {
        this.state = 'absent';
      }
      this.publish();
    }
  }

  pause(packId: string): void {
    if (this.activePackId !== packId || this.state !== 'downloading') {
      return;
    }
    ++this.generation;
    this.busy = false;
    this.destroyRequest();
    this.state = 'paused';
    this.message = '已暂停下载';
    this.publish();
  }

  remove(packId: string): void {
    if (this.activePackId === packId) {
      ++this.generation;
      this.busy = false;
      this.destroyRequest();
      this.clearActiveState();
    }
    this.removePath(fontPackDirectory(this.root, packId));
    this.removePath(this.partPath(packId));
    this.removePath(this.stagingPath(packId));
    this.removePath(this.backupPath(packId));
    this.removePath(`${this.packsDirectory}/${packId}.content`);
    if (packId === FONT_PACK_CUSTOM) {
      this.cancelImport();
    }
    this.publish();
  }

  async prepareImport(uris: string[]): Promise<FontImportDraft> {
    if (uris.length === 0) {
      throw new Error('未选择字体文件');
    }
    this.cancelImport();
    this.ensureDirectory(this.packsDirectory);
    const importRoot = `${this.packsDirectory}/import`;
    this.removePath(importRoot);
    fs.mkdirSync(importRoot, true);
    this.importRoot = importRoot;
    let skipped = 0;
    const rawFonts: RawImportFont[] = [];
    try {
      for (let index = 0; index < uris.length; index++) {
        const uri = uris[index];
        const name = this.uriFileName(uri);
        const lower = name.toLowerCase();
        if (lower.endsWith('.zip')) {
          const zipPath = `${importRoot}/archive-${index}.zip`;
          this.copyFromUri(uri, zipPath);
          if (this.fileSize(zipPath) > FONT_PACK_MAX_IMPORT_ZIP_BYTES) {
            throw new Error('压缩包过大（上限 150 MiB）');
          }
          const extractDirectory = `${importRoot}/extract-${index}`;
          fs.mkdirSync(extractDirectory, true);
          try {
            await zlib.decompressFile(zipPath, extractDirectory);
          } catch (_error) {
            skipped++;
            continue;
          }
          const manifestDirectory = this.findManifestDirectory(extractDirectory, 0);
          let usedManifest = false;
          if (manifestDirectory.length > 0) {
            const manifest = loadFontPackManifest(manifestDirectory);
            if (manifest !== null) {
              usedManifest = true;
              for (let fontIndex = 0; fontIndex < manifest.fonts.length; fontIndex++) {
                const entry = manifest.fonts[fontIndex];
                const fontPath = `${manifestDirectory}/${entry.file}`;
                if (!isSafeFontFileName(entry.file) || !fs.accessSync(fontPath) ||
                  !this.looksLikeFontFile(fontPath)) {
                  skipped++;
                  continue;
                }
                rawFonts.push({
                  sourcePath: fontPath,
                  originalName: entry.file,
                  license: entry.license === undefined ? '' : entry.license,
                  collectionIndex: entry.collectionIndex === undefined ? 0 : entry.collectionIndex
                });
              }
            }
          }
          if (!usedManifest) {
            const found: string[] = [];
            this.scanFontFiles(extractDirectory, found, 0);
            found.sort();
            for (let fontIndex = 0; fontIndex < found.length; fontIndex++) {
              const fontPath = found[fontIndex];
              if (this.looksLikeFontFile(fontPath)) {
                rawFonts.push({
                  sourcePath: fontPath,
                  originalName: fontPath.substring(fontPath.lastIndexOf('/') + 1),
                  license: '',
                  collectionIndex: 0
                });
              } else {
                skipped++;
              }
            }
          }
        } else if (isFontFileName(name)) {
          const copied = `${importRoot}/raw-${index}`;
          try {
            this.copyFromUri(uri, copied);
          } catch (_error) {
            skipped++;
            continue;
          }
          if (!this.looksLikeFontFile(copied)) {
            skipped++;
            continue;
          }
          rawFonts.push({
            sourcePath: copied,
            originalName: name,
            license: '',
            collectionIndex: 0
          });
        } else {
          skipped++;
        }
      }
      const filesDirectory = `${importRoot}/files`;
      fs.mkdirSync(filesDirectory, true);
      const items: FontImportItem[] = [];
      const usedFiles: string[] = [];
      const usedFamilies: string[] = [];
      const seenDigests: string[] = [];
      let totalBytes = 0;
      for (let index = 0; index < rawFonts.length; index++) {
        if (items.length >= FONT_PACK_MAX_FONTS) {
          throw new Error(`字体数量超过上限（最多 ${FONT_PACK_MAX_FONTS} 个）`);
        }
        const raw = rawFonts[index];
        const size = this.fileSize(raw.sourcePath);
        if (size <= 0) {
          skipped++;
          continue;
        }
        totalBytes += size;
        if (totalBytes > FONT_PACK_MAX_IMPORT_TOTAL_BYTES) {
          throw new Error('字体文件总大小超过上限（300 MiB）');
        }
        const digest = (await hash.hash(raw.sourcePath, 'sha256')).toLowerCase();
        if (seenDigests.indexOf(digest) >= 0) {
          skipped++;
          continue;
        }
        seenDigests.push(digest);
        const file = this.safeUniqueFileName(raw.originalName, usedFiles);
        const destPath = `${filesDirectory}/${file}`;
        this.copyPath(raw.sourcePath, destPath);
        if (this.fileSize(destPath) !== size) {
          throw new Error(`写入临时字体文件失败：${file}`);
        }
        const family = this.makeUniqueFamily(`TigerUser_${digest.substring(0, 8)}`, usedFamilies);
        items.push({
          file: file,
          family: family,
          sha256: digest,
          size: size,
          license: raw.license,
          collectionIndex: raw.collectionIndex < 0 ? 0 : raw.collectionIndex,
          sourcePath: destPath
        });
      }
      if (items.length === 0) {
        throw new Error('未找到可用的字体文件');
      }
      this.cleanupImportExtras(importRoot);
      return { items: items, skipped: skipped };
    } catch (error) {
      this.removePath(importRoot);
      this.importRoot = '';
      throw error instanceof Error ? error : new Error(String(error));
    }
  }

  async commitImport(items: FontImportItem[]): Promise<void> {
    if (items.length === 0) {
      throw new Error('没有可导入的字体');
    }
    if (items.length > FONT_PACK_MAX_FONTS) {
      throw new Error(`字体数量超过上限（最多 ${FONT_PACK_MAX_FONTS} 个）`);
    }
    if (this.importRoot.length === 0 || !fs.accessSync(this.importRoot)) {
      throw new Error('导入内容已过期，请重新选择字体');
    }
    const staging = this.stagingPath(FONT_PACK_CUSTOM);
    this.removePath(staging);
    fs.mkdirSync(staging, true);
    const usedFiles: string[] = [];
    const usedFamilies: string[] = [];
    const fonts: FontPackManifestFont[] = [];
    let totalBytes = 0;
    try {
      for (let index = 0; index < items.length; index++) {
        const item = items[index];
        if (!fs.accessSync(item.sourcePath) ||
          item.sourcePath.indexOf(this.importRoot) !== 0) {
          throw new Error('导入文件已失效，请重新选择');
        }
        const file = this.safeUniqueFileName(item.file, usedFiles);
        const family = this.makeUniqueFamily(item.family, usedFamilies);
        const destPath = `${staging}/${file}`;
        this.copyPath(item.sourcePath, destPath);
        const size = this.fileSize(destPath);
        totalBytes += size;
        if (totalBytes > FONT_PACK_MAX_IMPORT_TOTAL_BYTES) {
          throw new Error('字体文件总大小超过上限（300 MiB）');
        }
        const digest = (await hash.hash(destPath, 'sha256')).toLowerCase();
        if (size !== item.size || digest !== item.sha256.toLowerCase()) {
          throw new Error(`字体校验失败：${item.file}`);
        }
        fonts.push({
          file: file,
          family: family,
          sha256: digest,
          size: size,
          license: item.license,
          collectionIndex: item.collectionIndex < 0 ? 0 : item.collectionIndex
        });
      }
      const manifest: FontPackManifest = {
        schemaVersion: 1,
        packId: FONT_PACK_CUSTOM,
        name: '自定义字体包',
        version: `${Date.now()}`,
        fonts: fonts
      };
      this.writeManifest(staging, manifest);
      this.replaceInstalledDirectory(staging, FONT_PACK_CUSTOM);
      this.cancelImport();
      this.clearActiveState();
      this.publish();
    } catch (error) {
      this.removePath(staging);
      throw error instanceof Error ? error : new Error(String(error));
    }
  }

  cancelImport(): void {
    if (this.importRoot.length > 0) {
      this.removePath(this.importRoot);
    }
    this.removePath(`${this.packsDirectory}/import`);
    this.importRoot = '';
  }

  private async fetchFullFile(
    url: string,
    job: number,
    descriptor: BuiltinFontPackDescriptor
  ): Promise<SegmentResult> {
    const startOffset = this.downloaded;
    const targetSize = descriptor.zipSize;
    const request = http.createHttp();
    this.request = request;
    let responseHeaders: Object = new Object();
    let receivedBytes = 0;
    let streamError: Error | null = null;
    let streamTimedOut: boolean = false;
    let lastPublishAt = 0;
    let streamTimeoutTimer: number = -1;
    let resolveEnd: () => void = () => {};
    const endPromise = new Promise<void>((resolve) => {
      resolveEnd = resolve;
    });
    const clearStreamTimeout = (): void => {
      if (streamTimeoutTimer !== -1) {
        clearTimeout(streamTimeoutTimer);
        streamTimeoutTimer = -1;
      }
    };
    const armStreamTimeout = (timeoutMs: number): void => {
      clearStreamTimeout();
      if (job !== this.generation || streamError !== null) {
        return;
      }
      streamTimeoutTimer = setTimeout(() => {
        streamTimeoutTimer = -1;
        if (job !== this.generation || streamError !== null) {
          return;
        }
        streamTimedOut = true;
        streamError = new Error('下载超时');
        this.destroyRequest();
        resolveEnd();
      }, timeoutMs);
    };
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        header: {
          'Accept-Encoding': 'identity'
        },
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: 0,
        usingCache: false,
        maxLimit: targetSize + 1024 * 1024
      };
      request.on('headersReceive', (headers: Object) => {
        responseHeaders = headers;
        armStreamTimeout(IDLE_TIMEOUT_MS);
      });
      request.on('dataReceive', (chunk: ArrayBuffer) => {
        if (job !== this.generation || streamError !== null) {
          return;
        }
        if (chunk.byteLength <= 0) {
          return;
        }
        armStreamTimeout(IDLE_TIMEOUT_MS);
        if (receivedBytes + chunk.byteLength > targetSize) {
          streamError = new Error(`下载源文件大小不一致（超过 ${targetSize} 字节）`);
          this.destroyRequest();
          resolveEnd();
          return;
        }
        let payload: ArrayBuffer = chunk;
        if (receivedBytes < startOffset) {
          const skip = Math.min(chunk.byteLength, startOffset - receivedBytes);
          if (skip >= chunk.byteLength) {
            receivedBytes += chunk.byteLength;
            return;
          }
          payload = chunk.slice(skip);
        }
        try {
          this.appendPart(payload);
        } catch (error) {
          streamError = error as Error;
          this.destroyRequest();
          resolveEnd();
          return;
        }
        receivedBytes += chunk.byteLength;
        this.downloaded = receivedBytes > startOffset ? receivedBytes : startOffset;
        this.state = 'downloading';
        this.message = '正在下载字体包…';
        this.progress = this.computeProgress(this.downloaded, targetSize);
        const now = Date.now();
        if (now - lastPublishAt >= 100 || this.downloaded >= targetSize) {
          lastPublishAt = now;
          this.publish();
        }
      });
      request.on('dataEnd', () => {
        clearStreamTimeout();
        resolveEnd();
      });
      armStreamTimeout(CONNECT_TIMEOUT_MS);
      const status = await request.requestInStream(url, options);
      if (job !== this.generation) {
        return { ok: false, cancelled: true, error: '' };
      }
      await endPromise;
      if (job !== this.generation) {
        return { ok: false, cancelled: true, error: '' };
      }
      if (streamTimedOut) {
        this.reconcilePartSize();
        return { ok: false, cancelled: false, error: '下载超时', timedOut: true };
      }
      if (streamError !== null) {
        this.truncatePart(startOffset);
        return { ok: false, cancelled: false, error: (streamError as Error).message };
      }
      if (status === 408 || status === 504) {
        this.truncatePart(startOffset);
        return { ok: false, cancelled: false, error: `HTTP ${status}`, timedOut: true };
      }
      if (status !== 200) {
        this.truncatePart(startOffset);
        return { ok: false, cancelled: false, error: `HTTP ${status}` };
      }
      const contentLengthText = this.headerValue(responseHeaders, 'content-length').trim();
      if (contentLengthText.length > 0) {
        const contentLength = Number(contentLengthText);
        if (!Number.isFinite(contentLength) || contentLength <= 0 ||
          contentLength !== targetSize) {
          this.truncatePart(startOffset);
          return {
            ok: false,
            cancelled: false,
            error: `下载源文件大小不一致（${contentLengthText} 字节）`
          };
        }
      }
      if (receivedBytes !== targetSize) {
        this.truncatePart(startOffset);
        return {
          ok: false,
          cancelled: false,
          error: `下载文件不完整（${receivedBytes} 字节）`
        };
      }
      this.downloaded = targetSize;
      this.state = 'downloading';
      this.message = '正在下载字体包…';
      this.progress = 100;
      this.publish();
      return { ok: true, cancelled: false, error: '' };
    } catch (error) {
      clearStreamTimeout();
      if (job !== this.generation) {
        return { ok: false, cancelled: true, error: '' };
      }
      const failure = error as Error;
      const timedOut = streamTimedOut || isTimeoutError(failure);
      if (streamTimedOut) {
        this.reconcilePartSize();
        return { ok: false, cancelled: false, error: '下载超时', timedOut: true };
      }
      if (streamError !== null) {
        this.truncatePart(startOffset);
        return {
          ok: false,
          cancelled: false,
          error: (streamError as Error).message,
          timedOut: timedOut
        };
      }
      this.reconcilePartSize();
      return { ok: false, cancelled: false, error: errorText(failure), timedOut: timedOut };
    } finally {
      clearStreamTimeout();
      try {
        request.off('headersReceive');
        request.off('dataReceive');
        request.off('dataEnd');
      } catch (_error) {
        // Ignore listener cleanup failures.
      }
      if (this.request === request) {
        this.request = null;
      }
      try {
        request.destroy();
      } catch (_error) {
        // Ignore request cleanup failures.
      }
    }
  }

  private async fetchSegment(
    url: string,
    job: number,
    descriptor: BuiltinFontPackDescriptor
  ): Promise<SegmentResult> {
    const startOffset = this.downloaded;
    const requestedBytes = Math.min(SEGMENT_BYTES, descriptor.zipSize - startOffset);
    const endOffset = startOffset + requestedBytes - 1;
    const request = http.createHttp();
    this.request = request;
    let responseHeaders: Object = new Object();
    let receivedBytes = 0;
    let streamError: Error | null = null;
    let streamTimedOut: boolean = false;
    let lastPublishAt = 0;
    let streamTimeoutTimer: number = -1;
    let resolveEnd: () => void = () => {};
    const endPromise = new Promise<void>((resolve) => {
      resolveEnd = resolve;
    });
    const clearStreamTimeout = (): void => {
      if (streamTimeoutTimer !== -1) {
        clearTimeout(streamTimeoutTimer);
        streamTimeoutTimer = -1;
      }
    };
    const armStreamTimeout = (timeoutMs: number): void => {
      clearStreamTimeout();
      if (job !== this.generation || streamError !== null) {
        return;
      }
      streamTimeoutTimer = setTimeout(() => {
        streamTimeoutTimer = -1;
        if (job !== this.generation || streamError !== null) {
          return;
        }
        streamTimedOut = true;
        streamError = new Error('下载超时');
        this.destroyRequest();
        resolveEnd();
      }, timeoutMs);
    };
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        header: {
          'Accept-Encoding': 'identity',
          'Range': `bytes=${startOffset}-${endOffset}`
        },
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: 0,
        usingCache: false,
        maxLimit: requestedBytes + 1024 * 1024
      };
      request.on('headersReceive', (headers: Object) => {
        responseHeaders = headers;
        armStreamTimeout(IDLE_TIMEOUT_MS);
      });
      request.on('dataReceive', (chunk: ArrayBuffer) => {
        if (job !== this.generation || streamError !== null) {
          return;
        }
        if (chunk.byteLength <= 0) {
          return;
        }
        armStreamTimeout(IDLE_TIMEOUT_MS);
        if (receivedBytes + chunk.byteLength > requestedBytes) {
          streamError = new Error(`分段大小异常（${receivedBytes + chunk.byteLength} 字节）`);
          this.destroyRequest();
          return;
        }
        try {
          this.appendPart(chunk);
        } catch (error) {
          streamError = error as Error;
          this.destroyRequest();
          return;
        }
        receivedBytes += chunk.byteLength;
        this.downloaded = startOffset + receivedBytes;
        this.state = 'downloading';
        this.message = '正在下载字体包…';
        this.progress = this.computeProgress(this.downloaded, descriptor.zipSize);
        const now = Date.now();
        if (now - lastPublishAt >= 100 || this.downloaded >= descriptor.zipSize) {
          lastPublishAt = now;
          this.publish();
        }
      });
      request.on('dataEnd', () => {
        clearStreamTimeout();
        resolveEnd();
      });
      armStreamTimeout(CONNECT_TIMEOUT_MS);
      const status = await request.requestInStream(url, options);
      if (job !== this.generation) {
        return { ok: false, cancelled: true, error: '' };
      }
      await endPromise;
      if (job !== this.generation) {
        return { ok: false, cancelled: true, error: '' };
      }
      if (streamTimedOut) {
        this.reconcilePartSize();
        return { ok: false, cancelled: false, error: '下载超时', timedOut: true };
      }
      if (streamError !== null) {
        this.truncatePart(startOffset);
        return { ok: false, cancelled: false, error: (streamError as Error).message };
      }
      if (status === 416) {
        this.unlinkIfExists(this.partPath(this.activePackId));
        this.downloaded = 0;
        return { ok: false, cancelled: false, error: 'HTTP 416，已重置下载' };
      }
      if (status === 408 || status === 504) {
        this.truncatePart(startOffset);
        return { ok: false, cancelled: false, error: `HTTP ${status}`, timedOut: true };
      }
      if (status !== 206) {
        this.truncatePart(startOffset);
        return { ok: false, cancelled: false, error: `HTTP ${status}` };
      }
      const contentRange = this.parseContentRange(this.headerValue(responseHeaders, 'content-range'));
      if (contentRange.hasValue && !contentRange.valid) {
        this.truncatePart(startOffset);
        return { ok: false, cancelled: false, error: '下载源返回的 Content-Range 无法解析' };
      }
      if (contentRange.hasValue && contentRange.start !== startOffset) {
        this.truncatePart(startOffset);
        return {
          ok: false,
          cancelled: false,
          error: `下载源分段位置不一致（期望 ${startOffset}，返回 ${contentRange.start}）`
        };
      }
      if (contentRange.hasValue && contentRange.total > 0 &&
        contentRange.total !== descriptor.zipSize) {
        this.truncatePart(startOffset);
        return {
          ok: false,
          cancelled: false,
          error: `下载源文件大小不一致（${contentRange.total} 字节）`
        };
      }
      if (contentRange.hasValue && contentRange.valid &&
        receivedBytes !== contentRange.end - contentRange.start + 1) {
        this.truncatePart(startOffset);
        return {
          ok: false,
          cancelled: false,
          error: `分段长度与 Content-Range 不一致（${receivedBytes} 字节）`
        };
      }
      if (receivedBytes <= 0 || receivedBytes !== requestedBytes) {
        this.truncatePart(startOffset);
        return { ok: false, cancelled: false, error: `分段大小异常（${receivedBytes} 字节）` };
      }
      this.downloaded = startOffset + receivedBytes;
      this.state = 'downloading';
      this.message = '正在下载字体包…';
      this.progress = this.computeProgress(this.downloaded, descriptor.zipSize);
      this.publish();
      return { ok: true, cancelled: false, error: '' };
    } catch (error) {
      clearStreamTimeout();
      if (job !== this.generation) {
        return { ok: false, cancelled: true, error: '' };
      }
      const failure = error as Error;
      const timedOut = streamTimedOut || isTimeoutError(failure);
      if (streamTimedOut) {
        this.reconcilePartSize();
        return { ok: false, cancelled: false, error: '下载超时', timedOut: true };
      }
      if (streamError !== null) {
        this.truncatePart(startOffset);
      } else {
        this.reconcilePartSize();
      }
      return { ok: false, cancelled: false, error: errorText(failure), timedOut: timedOut };
    } finally {
      clearStreamTimeout();
      try {
        request.off('headersReceive');
        request.off('dataReceive');
        request.off('dataEnd');
      } catch (_error) {
        // Ignore listener cleanup failures.
      }
      if (this.request === request) {
        this.request = null;
      }
      try {
        request.destroy();
      } catch (_error) {
        // Ignore request cleanup failures.
      }
    }
  }

  private truncatePart(size: number): void {
    const partPath = this.partPath(this.activePackId);
    if (!fs.accessSync(partPath)) {
      this.downloaded = 0;
      return;
    }
    try {
      fs.truncateSync(partPath, Math.max(0, size));
    } catch (_error) {
      this.unlinkIfExists(partPath);
      this.downloaded = 0;
      return;
    }
    this.downloaded = Math.max(0, size);
    this.progress = this.computeProgress(this.downloaded, this.total);
  }

  private async verifyPartAndInstall(
    packId: string,
    descriptor: BuiltinFontPackDescriptor,
    job: number
  ): Promise<void> {
    const partPath = this.partPath(packId);
    this.state = 'verifying';
    this.message = '正在校验字体包完整性…';
    this.downloaded = descriptor.zipSize;
    this.progress = 100;
    this.publish();
    try {
      const size = this.fileSize(partPath);
      if (size !== descriptor.zipSize) {
        throw new Error(`字体包大小不匹配（${size} 字节）`);
      }
      const digest = await hash.hash(partPath, 'sha256');
      if (job !== this.generation) {
        return;
      }
      if (digest.toLowerCase() !== descriptor.zipSha256.toLowerCase()) {
        throw new Error('字体包 SHA-256 校验失败');
      }
      this.state = 'extracting';
      this.message = '正在解压字体包…';
      this.publish();
      const staging = this.stagingPath(packId);
      this.removePath(staging);
      fs.mkdirSync(staging, true);
      await zlib.decompressFile(partPath, staging);
      if (job !== this.generation) {
        return;
      }
      const manifestDirectory = this.findManifestDirectory(staging, 0);
      if (manifestDirectory.length === 0) {
        throw new Error('字体包中缺少 fontpack.json');
      }
      const manifest = loadFontPackManifest(manifestDirectory);
      if (manifest === null) {
        throw new Error('fontpack.json 格式无效');
      }
      if (manifest.packId !== packId) {
        throw new Error('字体包标识与清单不一致');
      }
      await this.validateManifestFonts(manifestDirectory, manifest, job);
      let contentDirectory = staging;
      if (manifestDirectory !== staging) {
        contentDirectory = `${this.packsDirectory}/${packId}.content`;
        this.removePath(contentDirectory);
        fs.renameSync(manifestDirectory, contentDirectory);
      }
      this.replaceInstalledDirectory(contentDirectory, packId);
      this.removePath(staging);
      this.unlinkIfExists(partPath);
      this.clearActiveState();
      this.busy = false;
      this.publish();
    } catch (error) {
      if (job !== this.generation) {
        return;
      }
      this.busy = false;
      this.removePath(this.stagingPath(packId));
      this.unlinkIfExists(partPath);
      const hadInstalled = this.readInstalledManifest(packId) !== null;
      if (hadInstalled) {
        this.clearActiveState();
      } else {
        this.activePackId = packId;
        this.state = 'corrupt';
        this.message = errorText(error as Error);
        this.downloaded = 0;
        this.progress = 0;
      }
      this.publish();
    }
  }

  private async validateManifestFonts(
    directory: string,
    manifest: FontPackManifest,
    job: number
  ): Promise<void> {
    for (let index = 0; index < manifest.fonts.length; index++) {
      if (job !== this.generation) {
        throw new Error('cancelled');
      }
      const entry = manifest.fonts[index];
      if (!isSafeFontFileName(entry.file)) {
        throw new Error(`字体文件名不安全：${entry.file}`);
      }
      const path = `${directory}/${entry.file}`;
      if (!fs.accessSync(path)) {
        throw new Error(`缺少字体文件：${entry.file}`);
      }
      const stat = fs.statSync(path);
      if (stat.isDirectory() || stat.size !== entry.size) {
        throw new Error(`字体文件大小不匹配：${entry.file}`);
      }
      const digest = (await hash.hash(path, 'sha256')).toLowerCase();
      if (digest !== entry.sha256.toLowerCase()) {
        throw new Error(`字体文件校验失败：${entry.file}`);
      }
    }
  }

  private replaceInstalledDirectory(contentDirectory: string, packId: string): void {
    const finalDirectory = fontPackDirectory(this.root, packId);
    const backup = this.backupPath(packId);
    this.removePath(backup);
    const hadInstalled = fs.accessSync(finalDirectory);
    if (hadInstalled) {
      fs.renameSync(finalDirectory, backup);
    }
    try {
      fs.renameSync(contentDirectory, finalDirectory);
    } catch (error) {
      if (hadInstalled && fs.accessSync(backup) && !fs.accessSync(finalDirectory)) {
        fs.renameSync(backup, finalDirectory);
      }
      throw error instanceof Error ? error : new Error(String(error));
    }
    this.removePath(backup);
  }

  private cleanupInterruptedState(packId: string): void {
    const finalDirectory = fontPackDirectory(this.root, packId);
    const backup = this.backupPath(packId);
    if (!fs.accessSync(finalDirectory) && fs.accessSync(backup)) {
      try {
        fs.renameSync(backup, finalDirectory);
      } catch (_error) {
        // Keep the backup for the next cleanup attempt.
      }
    } else if (fs.accessSync(finalDirectory)) {
      this.removePath(backup);
    }
    this.removePath(this.stagingPath(packId));
    this.removePath(`${this.packsDirectory}/${packId}.content`);
    const descriptor = builtinFontPackDescriptor(packId);
    if (descriptor !== null) {
      const partPath = this.partPath(packId);
      if (fs.accessSync(partPath) && (this.fileSize(partPath) <= 0 ||
        this.fileSize(partPath) > descriptor.zipSize)) {
        this.unlinkIfExists(partPath);
      }
    }
  }

  private readInstalledManifest(packId: string): FontPackManifest | null {
    const directory = fontPackDirectory(this.root, packId);
    const manifest = loadFontPackManifest(directory);
    if (manifest === null || manifest.packId !== packId) {
      return null;
    }
    for (let index = 0; index < manifest.fonts.length; index++) {
      const entry = manifest.fonts[index];
      if (!isSafeFontFileName(entry.file)) {
        return null;
      }
      const path = `${directory}/${entry.file}`;
      if (!fs.accessSync(path)) {
        return null;
      }
      try {
        const stat = fs.statSync(path);
        if (stat.isDirectory() || stat.size !== entry.size) {
          return null;
        }
      } catch (_error) {
        return null;
      }
    }
    return manifest;
  }

  private downloadSources(descriptor: BuiltinFontPackDescriptor): string[] {
    const sources: string[] = [];
    for (let index = 0; index < descriptor.mirrors.length; index++) {
      sources.push(descriptor.mirrors[index]);
    }
    sources.push(descriptor.downloadUrl);
    sources.push(descriptor.fallbackUrl);
    return sources;
  }

  private pauseActive(): void {
    if (!this.busy) {
      return;
    }
    const packId = this.activePackId;
    if (packId.length === 0) {
      return;
    }
    if (this.state === 'downloading') {
      this.pause(packId);
    }
  }

  private clearActiveState(): void {
    this.activePackId = '';
    this.state = '';
    this.message = '';
    this.downloaded = 0;
    this.total = 0;
    this.progress = 0;
  }

  private destroyRequest(): void {
    if (this.request !== null) {
      try {
        this.request.destroy();
      } catch (_error) {
        // Ignore request cleanup failures.
      }
      this.request = null;
    }
  }

  private appendPart(chunk: ArrayBuffer): void {
    const partPath = this.partPath(this.activePackId);
    const currentSize = fs.accessSync(partPath) ? this.fileSize(partPath) : 0;
    if (currentSize !== this.downloaded) {
      throw new Error(`字体包临时文件大小异常（${currentSize} / ${this.downloaded}）`);
    }
    const file = fs.openSync(
      partPath,
      fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.APPEND
    );
    try {
      let offset = 0;
      while (offset < chunk.byteLength) {
        const written = fs.writeSync(file.fd, chunk.slice(offset));
        if (written <= 0) {
          throw new Error('写入字体包文件失败');
        }
        offset += written;
      }
      fs.fsyncSync(file.fd);
    } finally {
      fs.closeSync(file);
    }
  }

  private reconcilePartSize(): void {
    const partPath = this.partPath(this.activePackId);
    if (!fs.accessSync(partPath)) {
      this.downloaded = 0;
      return;
    }
    this.downloaded = this.fileSize(partPath);
    this.progress = this.computeProgress(this.downloaded, this.total);
    this.publish();
  }

  private parseContentRange(value: string): ParsedContentRange {
    const text = value.trim();
    if (text.length === 0) {
      return { hasValue: false, valid: false, start: 0, end: 0, total: 0 };
    }
    const match = text.match(/^bytes\s+(\d+)-(\d+)\/(\d+|\*)$/i);
    if (match === null) {
      return { hasValue: true, valid: false, start: 0, end: 0, total: 0 };
    }
    const start = Number(match[1]);
    const end = Number(match[2]);
    const total = match[3] === '*' ? 0 : Number(match[3]);
    if (!Number.isFinite(start) || !Number.isFinite(end) || end < start ||
      !Number.isFinite(total)) {
      return { hasValue: true, valid: false, start: 0, end: 0, total: 0 };
    }
    return { hasValue: true, valid: true, start, end, total };
  }

  private headerValue(raw: Object, name: string): string {
    try {
      const record = raw as Record<string, Object>;
      const keys = Object.keys(record);
      const wanted = name.toLowerCase();
      for (let index = 0; index < keys.length; index++) {
        const key = keys[index];
        if (key.toLowerCase() !== wanted) {
          continue;
        }
        const value = record[key];
        if (typeof value === 'string') {
          return value as string;
        }
        if (Array.isArray(value) && value.length > 0 && typeof value[0] === 'string') {
          return value[0] as string;
        }
      }
    } catch (_error) {
      // Ignore malformed header maps.
    }
    return '';
  }

  private findManifestDirectory(directory: string, depth: number): string {
    if (fs.accessSync(`${directory}/fontpack.json`)) {
      return directory;
    }
    if (depth >= 2) {
      return '';
    }
    let names: string[] = [];
    try {
      names = fs.listFileSync(directory);
    } catch (_error) {
      return '';
    }
    names.sort();
    for (let index = 0; index < names.length; index++) {
      const name = names[index];
      if (name.startsWith('.') || name === '__MACOSX') {
        continue;
      }
      const path = `${directory}/${name}`;
      try {
        if (!fs.statSync(path).isDirectory()) {
          continue;
        }
      } catch (_error) {
        continue;
      }
      const found = this.findManifestDirectory(path, depth + 1);
      if (found.length > 0) {
        return found;
      }
    }
    return '';
  }

  private scanFontFiles(directory: string, result: string[], depth: number): void {
    if (depth > 4) {
      return;
    }
    let names: string[] = [];
    try {
      names = fs.listFileSync(directory);
    } catch (_error) {
      return;
    }
    names.sort();
    for (let index = 0; index < names.length; index++) {
      const name = names[index];
      if (name.startsWith('.') || name === '__MACOSX') {
        continue;
      }
      const path = `${directory}/${name}`;
      try {
        const stat = fs.statSync(path);
        if (stat.isDirectory()) {
          this.scanFontFiles(path, result, depth + 1);
        } else if (isFontFileName(name)) {
          result.push(path);
        }
      } catch (_error) {
        // Skip unreadable entries.
      }
    }
  }

  private cleanupImportExtras(importRoot: string): void {
    let names: string[] = [];
    try {
      names = fs.listFileSync(importRoot);
    } catch (_error) {
      return;
    }
    for (let index = 0; index < names.length; index++) {
      if (names[index] === 'files') {
        continue;
      }
      this.removePath(`${importRoot}/${names[index]}`);
    }
  }

  private looksLikeFontFile(path: string): boolean {
    let file: fs.File | null = null;
    try {
      file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      const buffer = new ArrayBuffer(4);
      const count = fs.readSync(file.fd, buffer);
      if (count < 4) {
        return false;
      }
      const bytes = new Uint8Array(buffer);
      const b0 = bytes[0];
      const b1 = bytes[1];
      const b2 = bytes[2];
      const b3 = bytes[3];
      if (b0 === 0x00 && b1 === 0x01 && b2 === 0x00 && b3 === 0x00) {
        return true;
      }
      if (b0 === 0x4F && b1 === 0x54 && b2 === 0x54 && b3 === 0x4F) {
        return true;
      }
      if (b0 === 0x74 && b1 === 0x74 && b2 === 0x63 && b3 === 0x66) {
        return true;
      }
      if (b0 === 0x74 && b1 === 0x72 && b2 === 0x75 && b3 === 0x65) {
        return true;
      }
      if (b0 === 0x74 && b1 === 0x79 && b2 === 0x70 && b3 === 0x31) {
        return true;
      }
      return false;
    } catch (_error) {
      return false;
    } finally {
      if (file !== null) {
        try {
          fs.closeSync(file);
        } catch (_error) {
          // Ignore close failures.
        }
      }
    }
  }

  private uriFileName(uri: string): string {
    let value = uri;
    const query = value.indexOf('?');
    if (query >= 0) {
      value = value.substring(0, query);
    }
    const slash = value.lastIndexOf('/');
    if (slash >= 0) {
      value = value.substring(slash + 1);
    }
    try {
      return decodeURIComponent(value);
    } catch (_error) {
      return value;
    }
  }

  private copyFromUri(uri: string, destPath: string): void {
    const input = fs.openSync(uri, fs.OpenMode.READ_ONLY);
    try {
      fs.copyFileSync(input.fd, destPath);
    } finally {
      fs.closeSync(input);
    }
  }

  private copyPath(sourcePath: string, destPath: string): void {
    const input = fs.openSync(sourcePath, fs.OpenMode.READ_ONLY);
    const output = fs.openSync(
      destPath,
      fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY
    );
    const buffer = new ArrayBuffer(COPY_BUFFER_BYTES);
    try {
      while (true) {
        const read = fs.readSync(input.fd, buffer);
        if (read <= 0) {
          break;
        }
        let offset = 0;
        while (offset < read) {
          const written = fs.writeSync(output.fd, read === buffer.byteLength
            ? buffer.slice(offset) : buffer.slice(offset, read));
          if (written <= 0) {
            throw new Error('写入字体文件失败');
          }
          offset += written;
        }
      }
      fs.fsyncSync(output.fd);
    } finally {
      fs.closeSync(output);
      fs.closeSync(input);
    }
  }

  private writeManifest(directory: string, manifest: FontPackManifest): void {
    const path = `${directory}/fontpack.json`;
    const file = fs.openSync(
      path,
      fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY
    );
    try {
      fs.writeSync(file.fd, stringifyFontPackManifest(manifest));
      fs.fsyncSync(file.fd);
    } finally {
      fs.closeSync(file);
    }
  }

  private safeUniqueFileName(originalName: string, used: string[]): string {
    let base = originalName;
    const slash = Math.max(base.lastIndexOf('/'), base.lastIndexOf('\\'));
    if (slash >= 0) {
      base = base.substring(slash + 1);
    }
    if (!isSafeFontFileName(base)) {
      const lower = base.toLowerCase();
      const dot = lower.lastIndexOf('.');
      let extension = '.ttf';
      if (dot >= 0) {
        const tail = lower.substring(dot);
        if (tail === '.ttf' || tail === '.otf' || tail === '.ttc') {
          extension = tail;
        }
      }
      base = `font-${used.length + 1}${extension}`;
    }
    if (base.startsWith('.')) {
      base = `font${base}`;
    }
    if (used.indexOf(base) < 0) {
      used.push(base);
      return base;
    }
    const dot = base.lastIndexOf('.');
    const stem = dot > 0 ? base.substring(0, dot) : base;
    const extension = dot > 0 ? base.substring(dot) : '';
    let sequence = 2;
    while (true) {
      const candidate = `${stem}-${sequence}${extension}`;
      if (used.indexOf(candidate) < 0) {
        used.push(candidate);
        return candidate;
      }
      sequence++;
    }
  }

  private makeUniqueFamily(raw: string, used: string[]): string {
    let base = raw.trim();
    if (base.length === 0 || base.indexOf(',') >= 0 || base.indexOf('\n') >= 0 ||
      base.indexOf('\r') >= 0) {
      base = `TigerUser_${used.length + 1}`;
    }
    let candidate = base;
    let sequence = 2;
    while (used.indexOf(candidate) >= 0) {
      candidate = `${base}_${sequence}`;
      sequence++;
    }
    used.push(candidate);
    return candidate;
  }

  private partPath(packId: string): string {
    return `${this.packsDirectory}/${packId}.part.zip`;
  }

  private stagingPath(packId: string): string {
    return `${this.packsDirectory}/${packId}.staging`;
  }

  private backupPath(packId: string): string {
    return `${this.packsDirectory}/${packId}.old`;
  }

  private computeProgress(downloaded: number, total: number): number {
    if (total <= 0) {
      return 0;
    }
    return Math.max(0, Math.min(100, Math.round((downloaded / total) * 100)));
  }

  private fileSize(path: string): number {
    if (!fs.accessSync(path)) {
      return 0;
    }
    try {
      return fs.statSync(path).size;
    } catch (_error) {
      return 0;
    }
  }

  private ensureDirectory(path: string): void {
    if (!fs.accessSync(path)) {
      fs.mkdirSync(path, true);
    }
  }

  private unlinkIfExists(path: string): void {
    if (!fs.accessSync(path)) {
      return;
    }
    try {
      fs.unlinkSync(path);
    } catch (_error) {
      // Ignore unlink failures.
    }
  }

  private removePath(path: string): void {
    if (!fs.accessSync(path)) {
      return;
    }
    try {
      const stat = fs.statSync(path);
      if (stat.isDirectory()) {
        fs.rmdirSync(path);
      } else {
        fs.unlinkSync(path);
      }
    } catch (_error) {
      hilog.warn(DOMAIN, TAG, 'failed to remove path: %{public}s', path);
    }
  }

  private publish(): void {
    this.onUpdate();
  }
}
