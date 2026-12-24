import { fileIo as fs, hash } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import * as tigerNative from 'libtiger_ime.so';
import {
  MODEL_DOWNLOAD_FALLBACK_URL,
  MODEL_DOWNLOAD_MIRRORS,
  MODEL_DOWNLOAD_URL,
  MODEL_FILE_NAME,
  MODEL_MAGIC,
  MODEL_SHA256,
  MODEL_SIZE_BYTES
} from './ModelConfig';
import { DEFAULT_MODEL_VIEW, ModelView } from './ImeTypes';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerModel';
const SEGMENT_BYTES: number = 8 * 1024 * 1024;
const SEGMENT_MAX_ATTEMPTS: number = 4;
const CONNECT_TIMEOUT_MS: number = 10000;
const READ_TIMEOUT_MS: number = 20000;
const SEGMENT_RETRY_DELAY_MS: number = 800;
const HTTP_TIMEOUT_ERROR_CODE: number = 2300028;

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

export class ModelManager {
  private readonly modelsDirectory: string;
  private readonly modelPath: string;
  private readonly partPath: string;
  private readonly markerPath: string;
  private readonly backupPath: string;
  private readonly onUpdate: (view: ModelView) => void;
  private engineHandle: number = 0;
  private sentenceSupported: boolean = false;
  private fullAccess: boolean = false;
  private state: string = 'absent';
  private message: string = '';
  private downloaded: number = 0;
  private modelLoaded: boolean = false;
  private modelBytes: number = 0;
  private readyInstalled: boolean = false;
  private request: http.HttpRequest | null = null;
  private generation: number = 0;
  private busy: boolean = false;
  private lastDiskSignature: string = '';
  private lastModelSignature: string = '';

  constructor(filesDirectory: string, onUpdate: (view: ModelView) => void) {
    this.modelsDirectory = `${filesDirectory}/models`;
    this.modelPath = `${this.modelsDirectory}/${MODEL_FILE_NAME}`;
    this.partPath = `${this.modelPath}.part`;
    this.markerPath = `${this.modelPath}.sha256`;
    this.backupPath = `${this.modelPath}.old`;
    this.onUpdate = onUpdate;
    this.publish();
  }

  setEngineHandle(handle: number, sentenceSupported: boolean): void {
    this.engineHandle = handle;
    this.sentenceSupported = sentenceSupported;
    this.refreshNativeStatus();
    if (sentenceSupported && handle > 0 && !this.modelLoaded &&
      this.hasInstalledModel() && this.markerMatches()) {
      const loadError = this.loadIntoEngine(this.modelPath);
      if (loadError.length === 0) {
        this.state = 'ready';
        this.message = '';
        this.downloaded = MODEL_SIZE_BYTES;
        this.readyInstalled = true;
      } else {
        this.state = 'corrupt';
        this.message = loadError;
        this.readyInstalled = false;
      }
    }
    this.publish();
  }

  setFullAccess(fullAccess: boolean): void {
    if (this.fullAccess === fullAccess) {
      return;
    }
    this.fullAccess = fullAccess;
    if (!fullAccess && this.state === 'downloading') {
      this.pause();
      return;
    }
    this.publish();
  }

  getModelPath(): string {
    return this.modelPath;
  }

  hasInstalledModel(): boolean {
    return fs.accessSync(this.modelPath);
  }

  syncFromDisk(): void {
    if (this.busy || this.state === 'downloading' || this.state === 'verifying') {
      return;
    }
    const diskSignature = this.diskSignature();
    if (diskSignature === this.lastDiskSignature) {
      return;
    }
    const modelSignature = this.modelSignature();
    const modelChanged = modelSignature !== this.lastModelSignature;
    this.lastDiskSignature = diskSignature;
    this.lastModelSignature = modelSignature;
    if (modelChanged && this.modelLoaded && this.engineHandle > 0) {
      try {
        tigerNative.unloadModel(this.engineHandle);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'sync unload model failed: %{public}s', errorText(error as Error));
      }
      this.modelLoaded = false;
      this.modelBytes = 0;
      this.readyInstalled = false;
    }
    this.initialize().catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'sync model state failed: %{public}s', errorText(error));
    });
  }

  async initialize(): Promise<void> {
    const job = ++this.generation;
    if (!fs.accessSync(this.modelPath)) {
      const partSize = fs.accessSync(this.partPath) ? this.fileSize(this.partPath) : 0;
      if (partSize === MODEL_SIZE_BYTES) {
        this.state = 'verifying';
        this.message = '正在校验下载的模型…';
        this.downloaded = MODEL_SIZE_BYTES;
        this.publish();
        await this.verifyPartAndInstall(job);
        return;
      } else if (partSize > 0 && partSize < MODEL_SIZE_BYTES) {
        this.state = 'paused';
        this.message = '下载未完成，可继续下载';
        this.downloaded = partSize;
      } else {
        if (partSize > MODEL_SIZE_BYTES) {
          this.unlinkIfExists(this.partPath);
        }
        this.state = 'absent';
        this.message = '';
        this.downloaded = 0;
      }
      this.readyInstalled = false;
      this.modelLoaded = false;
      this.modelBytes = 0;
      this.publish();
      return;
    }
    const size = this.fileSize(this.modelPath);
    if (size !== MODEL_SIZE_BYTES) {
      this.state = 'corrupt';
      this.message = `模型大小不匹配（${size} 字节）`;
      this.downloaded = size;
      this.readyInstalled = false;
      this.publish();
      return;
    }
    if (this.markerMatches()) {
      const loadError = this.loadIntoEngine(this.modelPath);
      if (job !== this.generation) {
        return;
      }
      if (loadError.length === 0) {
        this.state = 'ready';
        this.message = '';
        this.downloaded = MODEL_SIZE_BYTES;
        this.readyInstalled = true;
        this.publish();
        return;
      }
      this.state = 'corrupt';
      this.message = loadError;
      this.readyInstalled = false;
      this.publish();
      return;
    }
    await this.verifyInstalled(job);
  }

  async download(): Promise<void> {
    if (!this.fullAccess) {
      this.message = '基础模式下不能下载模型，请在系统输入法设置中切换为完整体验模式';
      this.publish();
      return;
    }
    if (this.busy || this.state === 'downloading' || this.state === 'verifying') {
      return;
    }
    if (this.readyInstalled && fs.accessSync(this.modelPath) &&
      this.fileSize(this.modelPath) === MODEL_SIZE_BYTES) {
      this.state = 'ready';
      this.message = '';
      this.publish();
      return;
    }
    this.ensureModelsDirectory();
    const job = ++this.generation;
    this.busy = true;
    this.state = 'downloading';
    this.message = '正在下载整句模型…';

    let startOffset = fs.accessSync(this.partPath) ? this.fileSize(this.partPath) : 0;
    if (startOffset > MODEL_SIZE_BYTES) {
      this.unlinkIfExists(this.partPath);
      startOffset = 0;
    } else if (startOffset > 0 && !this.hasValidMagic(this.partPath)) {
      this.unlinkIfExists(this.partPath);
      startOffset = 0;
    }
    this.downloaded = startOffset;
    this.publish();

    if (startOffset === MODEL_SIZE_BYTES) {
      this.busy = false;
      await this.verifyPartAndInstall(job);
      return;
    }

    const sources = this.downloadSources();
    let lastError = '';
    try {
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
        while (this.downloaded < MODEL_SIZE_BYTES) {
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
            const result = await this.fetchSegment(source, job);
            if (job !== this.generation || result.cancelled) {
              return;
            }
            if (result.ok) {
              segmentDone = true;
              break;
            }
            lastError = result.error;
            hilog.warn(
              DOMAIN,
              TAG,
              'segment attempt failed: source=%{public}d attempt=%{public}d downloaded=%{public}d error=%{public}s',
              sourceIndex + 1,
              attempt + 1,
              this.downloaded,
              result.error
            );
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
        if (sourceFailed) {
          hilog.warn(
            DOMAIN,
            TAG,
            'download source exhausted: source=%{public}d downloaded=%{public}d',
            sourceIndex + 1,
            this.downloaded
          );
          continue;
        }
      }
      if (job !== this.generation) {
        return;
      }
      if (this.downloaded !== MODEL_SIZE_BYTES) {
        this.busy = false;
        this.state = this.downloaded > 0 ? 'paused' : 'absent';
        this.message = lastError.length > 0
          ? `下载失败：${lastError}`
          : '下载中断，可点击继续下载';
        this.publish();
        return;
      }
      this.busy = false;
      await this.verifyPartAndInstall(job);
    } catch (error) {
      if (job !== this.generation) {
        return;
      }
      this.busy = false;
      this.message = `下载失败：${errorText(error as Error)}`;
      if (this.readyInstalled && fs.accessSync(this.modelPath)) {
        this.state = 'ready';
      } else if (this.downloaded > 0 && fs.accessSync(this.partPath)) {
        this.state = 'paused';
      } else if (fs.accessSync(this.modelPath)) {
        this.state = 'corrupt';
      } else {
        this.state = 'absent';
      }
      this.publish();
    }
  }

  private async fetchSegment(url: string, job: number): Promise<SegmentResult> {
    const startOffset = this.downloaded;
    const requestedBytes = Math.min(SEGMENT_BYTES, MODEL_SIZE_BYTES - startOffset);
    const endOffset = startOffset + requestedBytes - 1;
    const request = http.createHttp();
    this.request = request;
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        header: {
          'Accept-Encoding': 'identity',
          'Range': `bytes=${startOffset}-${endOffset}`
        },
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: READ_TIMEOUT_MS,
        usingCache: false,
        maxLimit: requestedBytes + 1024 * 1024
      };
      const response = await request.request(url, options);
      if (job !== this.generation) {
        return { ok: false, cancelled: true, error: '' };
      }
      const status = response.responseCode as number;
      if (status === 416) {
        this.unlinkIfExists(this.partPath);
        this.downloaded = 0;
        return { ok: false, cancelled: false, error: 'HTTP 416，已重置下载' };
      }
      if (status === 408 || status === 504) {
        return { ok: false, cancelled: false, error: `HTTP ${status}`, timedOut: true };
      }
      if (status !== 206) {
        return { ok: false, cancelled: false, error: `HTTP ${status}` };
      }
      const contentRange = this.parseContentRange(this.headerValue(response.header, 'content-range'));
      if (contentRange.hasValue && !contentRange.valid) {
        return { ok: false, cancelled: false, error: '下载源返回的 Content-Range 无法解析' };
      }
      if (contentRange.hasValue && contentRange.start !== startOffset) {
        return {
          ok: false,
          cancelled: false,
          error: `下载源分段位置不一致（期望 ${startOffset}，返回 ${contentRange.start}）`
        };
      }
      if (contentRange.hasValue && contentRange.total > 0 &&
        contentRange.total !== MODEL_SIZE_BYTES) {
        return {
          ok: false,
          cancelled: false,
          error: `下载源文件大小不一致（${contentRange.total} 字节）`
        };
      }
      const result = response.result;
      if (!(result instanceof ArrayBuffer)) {
        return { ok: false, cancelled: false, error: '下载源返回了非二进制数据' };
      }
      const chunk = result as ArrayBuffer;
      if (chunk.byteLength <= 0 || chunk.byteLength > requestedBytes) {
        return { ok: false, cancelled: false, error: `分段大小异常（${chunk.byteLength} 字节）` };
      }
      if (contentRange.hasValue && contentRange.valid &&
        chunk.byteLength !== contentRange.end - contentRange.start + 1) {
        return {
          ok: false,
          cancelled: false,
          error: `分段长度与 Content-Range 不一致（${chunk.byteLength} 字节）`
        };
      }
      this.appendPart(chunk);
      this.downloaded = startOffset + chunk.byteLength;
      this.state = 'downloading';
      this.message = '正在下载整句模型…';
      this.publish();
      return { ok: true, cancelled: false, error: '' };
    } catch (error) {
      if (job !== this.generation) {
        return { ok: false, cancelled: true, error: '' };
      }
      const failure = error as Error;
      const timedOut = isTimeoutError(failure);
      this.reconcilePartSize();
      return { ok: false, cancelled: false, error: errorText(failure), timedOut: timedOut };
    } finally {
      if (this.request === request) {
        this.request = null;
      }
      try {
        request.destroy();
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'request cleanup failed: %{public}s', errorText(error as Error));
      }
    }
  }

  private appendPart(chunk: ArrayBuffer): void {
    const currentSize = fs.accessSync(this.partPath) ? this.fileSize(this.partPath) : 0;
    if (currentSize !== this.downloaded) {
      throw new Error(`模型临时文件大小异常（${currentSize} / ${this.downloaded}）`);
    }
    const file = fs.openSync(
      this.partPath,
      fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.APPEND
    );
    try {
      let offset = 0;
      while (offset < chunk.byteLength) {
        const written = fs.writeSync(file.fd, chunk.slice(offset));
        if (written <= 0) {
          throw new Error('写入模型文件失败');
        }
        offset += written;
      }
      fs.fsyncSync(file.fd);
    } finally {
      fs.closeSync(file);
    }
  }

  private reconcilePartSize(): void {
    if (!fs.accessSync(this.partPath)) {
      this.downloaded = 0;
      return;
    }
    const size = this.fileSize(this.partPath);
    if (size > MODEL_SIZE_BYTES) {
      this.unlinkIfExists(this.partPath);
      this.downloaded = 0;
      return;
    }
    this.downloaded = size;
    if (size > 0) {
      this.state = 'downloading';
    }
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

  private downloadSources(): string[] {
    const sources: string[] = [];
    for (let index = 0; index < MODEL_DOWNLOAD_MIRRORS.length; index++) {
      sources.push(MODEL_DOWNLOAD_MIRRORS[index]);
    }
    sources.push(MODEL_DOWNLOAD_URL);
    sources.push(MODEL_DOWNLOAD_FALLBACK_URL);
    return sources;
  }

  pause(): void {
    if (this.state !== 'downloading') {
      return;
    }
    ++this.generation;
    this.busy = false;
    if (this.request !== null) {
      try {
        this.request.destroy();
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'pause request failed: %{public}s', errorText(error as Error));
      }
      this.request = null;
    }
    this.state = this.downloaded > 0 ? 'paused' : 'absent';
    this.message = '已暂停下载';
    this.publish();
  }

  async verify(): Promise<void> {
    if (this.state === 'downloading' || this.busy) {
      return;
    }
    const job = ++this.generation;
    if (!fs.accessSync(this.modelPath)) {
      this.state = 'absent';
      this.message = '';
      this.downloaded = 0;
      this.publish();
      return;
    }
    this.busy = true;
    await this.verifyInstalled(job);
  }

  remove(): void {
    ++this.generation;
    this.busy = false;
    if (this.request !== null) {
      try {
        this.request.destroy();
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'remove request failed: %{public}s', errorText(error as Error));
      }
      this.request = null;
    }
    if (this.engineHandle > 0) {
      try {
        tigerNative.unloadModel(this.engineHandle);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'unload model failed: %{public}s', errorText(error as Error));
      }
    }
    this.unlinkIfExists(this.modelPath);
    this.unlinkIfExists(this.partPath);
    this.unlinkIfExists(this.markerPath);
    this.unlinkIfExists(this.backupPath);
    this.modelLoaded = false;
    this.modelBytes = 0;
    this.downloaded = 0;
    this.readyInstalled = false;
    this.state = 'absent';
    this.message = '模型已卸载';
    this.publish();
  }

  private async verifyInstalled(job: number): Promise<void> {
    this.state = 'verifying';
    this.message = '正在校验模型…';
    this.publish();
    try {
      const size = this.fileSize(this.modelPath);
      if (size !== MODEL_SIZE_BYTES) {
        throw new Error(`模型大小不匹配（${size} 字节）`);
      }
      if (!this.hasValidMagic(this.modelPath)) {
        throw new Error('模型文件头不是 TCSKNM03');
      }
      const digest = await hash.hash(this.modelPath, 'sha256');
      if (job !== this.generation) {
        return;
      }
      if (digest.toLowerCase() !== MODEL_SHA256.toLowerCase()) {
        throw new Error('模型 SHA-256 校验失败');
      }
      this.writeMarker();
      const loadError = this.loadIntoEngine(this.modelPath);
      if (job !== this.generation) {
        return;
      }
      if (loadError.length > 0) {
        throw new Error(loadError);
      }
      this.state = 'ready';
      this.message = '';
      this.downloaded = MODEL_SIZE_BYTES;
      this.readyInstalled = true;
    } catch (error) {
      if (job !== this.generation) {
        return;
      }
      this.state = 'corrupt';
      this.message = errorText(error as Error);
      this.downloaded = fs.accessSync(this.modelPath) ? this.fileSize(this.modelPath) : 0;
      this.readyInstalled = false;
    } finally {
      if (job === this.generation) {
        this.busy = false;
        this.publish();
      }
    }
  }

  private async verifyPartAndInstall(job: number): Promise<void> {
    this.state = 'verifying';
    this.message = '正在校验下载的模型…';
    this.progressToFull();
    this.publish();
    try {
      const size = this.fileSize(this.partPath);
      if (size !== MODEL_SIZE_BYTES) {
        throw new Error(`下载文件大小不匹配（${size} 字节）`);
      }
      if (!this.hasValidMagic(this.partPath)) {
        throw new Error('下载文件头不是 TCSKNM03');
      }
      const digest = await hash.hash(this.partPath, 'sha256');
      if (job !== this.generation) {
        return;
      }
      if (digest.toLowerCase() !== MODEL_SHA256.toLowerCase()) {
        throw new Error('下载文件 SHA-256 校验失败');
      }
      const partLoadError = this.loadIntoEngine(this.partPath);
      if (job !== this.generation) {
        return;
      }
      if (partLoadError.length > 0) {
        throw new Error(partLoadError);
      }

      const hadInstalled = fs.accessSync(this.modelPath);
      if (hadInstalled) {
        this.unlinkIfExists(this.backupPath);
        fs.renameSync(this.modelPath, this.backupPath);
      }
      try {
        fs.renameSync(this.partPath, this.modelPath);
        const finalLoadError = this.loadIntoEngine(this.modelPath);
        if (finalLoadError.length > 0) {
          throw new Error(finalLoadError);
        }
      } catch (error) {
        this.unlinkIfExists(this.modelPath);
        if (hadInstalled && fs.accessSync(this.backupPath)) {
          fs.renameSync(this.backupPath, this.modelPath);
          this.loadIntoEngine(this.modelPath);
        }
        throw error instanceof Error ? error : new Error(String(error));
      }
      this.unlinkIfExists(this.backupPath);
      this.writeMarker();
      this.state = 'ready';
      this.message = '';
      this.downloaded = MODEL_SIZE_BYTES;
      this.readyInstalled = true;
    } catch (error) {
      if (job !== this.generation) {
        return;
      }
      this.unlinkIfExists(this.partPath);
      this.downloaded = 0;
      this.message = errorText(error as Error);
      if (this.readyInstalled && fs.accessSync(this.modelPath)) {
        this.state = 'ready';
      } else {
        this.state = 'corrupt';
      }
    } finally {
      if (job === this.generation) {
        this.busy = false;
        this.publish();
      }
    }
  }

  private loadIntoEngine(path: string): string {
    if (this.engineHandle <= 0) {
      this.modelLoaded = false;
      this.modelBytes = 0;
      return '';
    }
    if (!this.sentenceSupported) {
      this.modelLoaded = false;
      this.modelBytes = 0;
      return '';
    }
    let ok = false;
    let error = '';
    try {
      const result = tigerNative.loadModel(this.engineHandle, path);
      ok = result.ok;
      error = result.error;
    } catch (error) {
      return errorText(error as Error);
    }
    if (ok) {
      this.refreshNativeStatus();
      return '';
    }
    return error.length > 0 ? error : '模型加载失败';
  }

  private refreshNativeStatus(): void {
    if (this.engineHandle <= 0) {
      this.modelLoaded = false;
      this.modelBytes = 0;
      return;
    }
    try {
      const status = tigerNative.getStatus(this.engineHandle);
      this.modelLoaded = status.modelLoaded;
      this.modelBytes = status.modelBytes;
    } catch (error) {
      this.modelLoaded = false;
      this.modelBytes = 0;
    }
  }

  private publish(): void {
    this.rememberDiskSignature();
    const progress = MODEL_SIZE_BYTES > 0
      ? Math.max(0, Math.min(100, Math.round((this.downloaded / MODEL_SIZE_BYTES) * 100)))
      : 0;
    const view: ModelView = {
      state: this.state,
      message: this.message,
      downloaded: this.downloaded,
      total: MODEL_SIZE_BYTES,
      progress: progress,
      modelLoaded: this.modelLoaded,
      modelBytes: this.modelBytes,
      canDownload: this.fullAccess
    };
    this.onUpdate(view);
  }

  private rememberDiskSignature(): void {
    this.lastDiskSignature = this.diskSignature();
    this.lastModelSignature = this.modelSignature();
  }

  private modelSignature(): string {
    if (!fs.accessSync(this.modelPath)) {
      return `0:${fs.accessSync(this.markerPath) ? 1 : 0}`;
    }
    try {
      const stat = fs.statSync(this.modelPath);
      return `1:${stat.size}:${stat.mtime}:${fs.accessSync(this.markerPath) ? 1 : 0}`;
    } catch (error) {
      return 'error';
    }
  }

  private diskSignature(): string {
    let partExists = false;
    let partSize = 0;
    let partMtime = 0;
    try {
      if (fs.accessSync(this.partPath)) {
        const stat = fs.statSync(this.partPath);
        partExists = true;
        partSize = stat.size;
        partMtime = stat.mtime;
      }
    } catch (error) {
      partExists = false;
    }
    return `${this.modelSignature()}|${partExists ? 1 : 0}:${partSize}:${partMtime}:${fs.accessSync(this.backupPath) ? 1 : 0}`;
  }

  private progressToFull(): void {
    this.downloaded = MODEL_SIZE_BYTES;
  }

  private ensureModelsDirectory(): void {
    if (!fs.accessSync(this.modelsDirectory)) {
      fs.mkdirSync(this.modelsDirectory, true);
    }
  }

  private fileSize(path: string): number {
    if (!fs.accessSync(path)) {
      return 0;
    }
    return fs.statSync(path).size;
  }

  private markerMatches(): boolean {
    if (!fs.accessSync(this.markerPath)) {
      return false;
    }
    try {
      return fs.readTextSync(this.markerPath).trim().toLowerCase() === MODEL_SHA256.toLowerCase();
    } catch (error) {
      return false;
    }
  }

  private writeMarker(): void {
    const file = fs.openSync(
      this.markerPath,
      fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY
    );
    try {
      fs.writeSync(file.fd, MODEL_SHA256);
      fs.fsyncSync(file.fd);
    } finally {
      fs.closeSync(file);
    }
  }

  private hasValidMagic(path: string): boolean {
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const buffer = new ArrayBuffer(MODEL_MAGIC.length);
      const count = fs.readSync(file.fd, buffer);
      if (count !== MODEL_MAGIC.length) {
        return false;
      }
      const bytes = new Uint8Array(buffer);
      for (let index = 0; index < MODEL_MAGIC.length; index++) {
        if (bytes[index] !== MODEL_MAGIC.charCodeAt(index)) {
          return false;
        }
      }
      return true;
    } finally {
      fs.closeSync(file);
    }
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
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'header parse failed: %{public}s', errorText(error as Error));
    }
    return '';
  }

  private unlinkIfExists(path: string): void {
    if (!fs.accessSync(path)) {
      return;
    }
    try {
      fs.unlinkSync(path);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'unlink failed: %{public}s', errorText(error as Error));
    }
  }
}
