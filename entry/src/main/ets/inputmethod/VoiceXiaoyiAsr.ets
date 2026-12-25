import { speechRecognizer } from '@kit.CoreSpeechKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  filterXiaoyiHotwords,
  SpeechClauseAccumulator
} from './VoiceEnginePolicy';

const LOG_DOMAIN: number = 0x0001;
const LOG_TAG: string = 'TigerVoiceXiaoyi';
const START_TIMEOUT_MS: number = 10000;
const COMPLETE_TIMEOUT_MS: number = 12000;
const SEGMENT_ROLLOVER_MS: number = 50000;
const LEVEL_DECAY_INTERVAL_MS: number = 120;

let sharedEngine: speechRecognizer.SpeechRecognitionEngine | null = null;
let engineCreation: Promise<speechRecognizer.SpeechRecognitionEngine> | null = null;

function loadSharedEngine(): Promise<speechRecognizer.SpeechRecognitionEngine> {
  if (sharedEngine !== null) {
    return Promise.resolve(sharedEngine);
  }
  if (engineCreation !== null) {
    return engineCreation;
  }
  const creating = new Promise<speechRecognizer.SpeechRecognitionEngine>((resolve, reject) => {
    const createParams: speechRecognizer.CreateEngineParams = {
      language: 'zh-CN',
      online: 1,
      extraParams: { 'locate': 'CN', 'recognizerMode': 'short' }
    };
    speechRecognizer.createEngine(createParams).then((engine: speechRecognizer.SpeechRecognitionEngine) => {
      sharedEngine = engine;
      engineCreation = null;
      resolve(engine);
    }).catch((error: BusinessError) => {
      engineCreation = null;
      reject(error);
    });
  });
  engineCreation = creating;
  return creating;
}

export function releaseSharedXiaoyiEngine(): void {
  const engine = sharedEngine;
  sharedEngine = null;
  engineCreation = null;
  if (engine !== null) {
    try {
      engine.shutdown();
    } catch (error) {
      const code = (error as BusinessError).code;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'shutdown xiaoyi engine failed: %{public}d', code);
    }
  }
}

export function xiaoyiErrorMessage(code: number): string {
  if (code === 1002200006) {
    return '小艺语音识别服务正忙，请稍后重试';
  }
  if (code === 1002200012) {
    return '未获得麦克风权限，请允许后重试';
  }
  if (code === 1002200001) {
    return '小艺本地语音模型不可用或初始化失败，请稍后重试或在系统设置中检查语音资源';
  }
  if (code === 1002200007 || code === 1002200008) {
    return '小艺语音引擎未就绪，请重新发起语音输入';
  }
  if (code === 401) {
    return '小艺语音识别参数异常（401）';
  }
  return `小艺语音识别失败（${code}）`;
}

export class XiaoyiVoiceAsr {
  private engine: speechRecognizer.SpeechRecognitionEngine | null = null;
  private hotwords: string[] = [];
  private activeSessionId: string = '';
  private segmentToken: number = 0;
  private sessionCounter: number = 0;
  private segmentStartedAt: number = 0;
  private completedText: string = '';
  private accumulator: SpeechClauseAccumulator = new SpeechClauseAccumulator();
  private segmentCommitted: boolean = false;
  private startTimer: number = -1;
  private rolloverTimer: number = -1;
  private nextSegmentTimer: number = -1;
  private completionTimer: number = -1;
  private levelTimer: number = -1;
  private levelValue: number = 0;
  private started: boolean = false;
  private stopRequested: boolean = false;
  private finished: boolean = false;
  private cancelled: boolean = false;
  private fastEmptyCount: number = 0;
  private readonly onPreview: (text: string) => void;
  private readonly onComplete: (text: string) => void;
  private readonly onFailure: (message: string) => void;
  private readonly onLevel: (level: number) => void;

  constructor(onPreview: (text: string) => void, onComplete: (text: string) => void,
    onFailure: (message: string) => void, onLevel: (level: number) => void) {
    this.onPreview = onPreview;
    this.onComplete = onComplete;
    this.onFailure = onFailure;
    this.onLevel = onLevel;
  }

  async start(hotwords: string[] = []): Promise<void> {
    if (this.started) {
      return;
    }
    this.started = true;
    this.hotwords = filterXiaoyiHotwords(hotwords);
    this.completedText = '';
    this.accumulator = new SpeechClauseAccumulator();
    this.startTimer = setTimeout(() => {
      if (!this.finished && !this.cancelled && this.activeSessionId.length === 0) {
        this.fail('小艺语音识别引擎初始化超时，请稍后重试');
      }
    }, START_TIMEOUT_MS);
    try {
      const engine = await loadSharedEngine();
      if (this.finished || this.cancelled) {
        return;
      }
      this.engine = engine;
      this.clearStartTimer();
      this.startSegment();
    } catch (error) {
      const code = (error as BusinessError).code;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'createEngine failed: %{public}d', code);
      this.fail(xiaoyiErrorMessage(typeof code === 'number' ? code : 1002200001));
    }
  }

  async stop(): Promise<void> {
    if (this.stopRequested || this.finished || this.cancelled) {
      return;
    }
    this.stopRequested = true;
    this.clearSegmentTimers();
    this.stopLevelPulse();
    this.onLevel(0);
    const sessionId = this.activeSessionId;
    if (sessionId.length === 0 || this.engine === null) {
      this.commitActiveSegment();
      this.completeAndFinish();
      return;
    }
    try {
      this.engine.finish(sessionId);
      this.completionTimer = setTimeout(() => {
        if (this.finished || this.cancelled) {
          return;
        }
        this.commitActiveSegment();
        this.completeAndFinish();
      }, COMPLETE_TIMEOUT_MS);
    } catch (error) {
      const code = (error as BusinessError).code;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'finish failed: %{public}d', code);
      this.commitActiveSegment();
      this.completeAndFinish();
    }
  }

  cancel(): void {
    if (this.cancelled) {
      return;
    }
    this.cancelled = true;
    this.finished = true;
    this.clearStartTimer();
    this.clearSegmentTimers();
    this.stopLevelPulse();
    if (this.completionTimer >= 0) {
      clearTimeout(this.completionTimer);
      this.completionTimer = -1;
    }
    const sessionId = this.activeSessionId;
    this.activeSessionId = '';
    if (sessionId.length > 0 && this.engine !== null) {
      try {
        this.engine.cancel(sessionId);
      } catch (_error) {
        // Cancel is best-effort once the session is no longer active.
      }
    }
    this.engine = null;
    this.onLevel(0);
  }

  private startSegment(): void {
    if (this.finished || this.cancelled || this.stopRequested || this.engine === null) {
      return;
    }
    const engine = this.engine;
    const sessionId = `tiger_${Date.now()}_${++this.sessionCounter}`;
    const token = ++this.segmentToken;
    this.activeSessionId = sessionId;
    this.accumulator = new SpeechClauseAccumulator();
    this.segmentCommitted = false;
    this.segmentStartedAt = 0;
    const listener: speechRecognizer.RecognitionListener = {
      onStart: (_id: string, _message: string): void => {
        if (!this.isCurrentSession(sessionId, token)) {
          return;
        }
        this.segmentStartedAt = Date.now();
        this.clearStartTimer();
        if (this.stopRequested && this.completionTimer < 0) {
          this.finishActiveSession(engine, sessionId);
        }
        if (this.stopRequested) {
          return;
        }
        this.rolloverTimer = setTimeout(() => {
          this.rolloverSegment(sessionId, token);
        }, SEGMENT_ROLLOVER_MS);
        this.startLevelPulse();
        this.onPreview(this.currentText());
      },
      onEvent: (_id: string, eventCode: number, _message: string): void => {
        if (!this.isCurrentSession(sessionId, token)) {
          return;
        }
        if (eventCode === 1) {
          this.bumpLevel(0.62);
        }
      },
      onResult: (_id: string, result: speechRecognizer.SpeechRecognitionResult): void => {
        if (!this.isCurrentSession(sessionId, token)) {
          return;
        }
        this.accumulator.accept(result.result ?? '', result.isFinal === true);
        if (result.result !== undefined && result.result.length > 0) {
          this.bumpLevel(0.5 + (this.currentText().length % 5) * 0.09);
        }
        this.onPreview(this.currentText());
        if (result.isLast === true && !this.stopRequested) {
          if (this.rolloverTimer >= 0) {
            clearTimeout(this.rolloverTimer);
          }
          this.rolloverTimer = setTimeout(() => {
            this.rolloverSegment(sessionId, token);
          }, 600);
        }
      },
      onComplete: (_id: string, _message: string): void => {
        if (!this.isCurrentSession(sessionId, token)) {
          return;
        }
        const duration = this.segmentStartedAt > 0 ? Date.now() - this.segmentStartedAt : 0;
        const segmentLength = this.accumulator.text().length;
        this.activeSessionId = '';
        this.clearSegmentTimers();
        this.stopLevelPulse();
        this.commitActiveSegment();
        if (this.stopRequested) {
          this.completeAndFinish();
          return;
        }
        if (this.finished || this.cancelled) {
          return;
        }
        this.onPreview(this.currentText());
        if (duration < 500 && segmentLength === 0) {
          this.fastEmptyCount++;
        } else {
          this.fastEmptyCount = 0;
        }
        if (this.fastEmptyCount >= 4) {
          this.fail('小艺语音识别未能持续接收语音，请重新尝试');
          return;
        }
        this.scheduleNextSegment(this.fastEmptyCount > 0 ? 500 : 0);
      },
      onError: (id: string, errorCode: number, errorMessage: string): void => {
        if (!this.isCurrentSession(sessionId, token)) {
          return;
        }
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'onError session=%{public}s code=%{public}d msg=%{public}s',
          id, errorCode, errorMessage);
        this.activeSessionId = '';
        this.clearSegmentTimers();
        this.stopLevelPulse();
        if (this.stopRequested) {
          this.commitActiveSegment();
          this.completeAndFinish();
          return;
        }
        if (errorCode === 1002200003) {
          this.commitActiveSegment();
          this.onPreview(this.currentText());
          this.scheduleNextSegment(300);
          return;
        }
        this.fail(xiaoyiErrorMessage(errorCode));
      }
    };
    try {
      const recognizerOption: Record<string, boolean> = { 'enablePartialResult': true };
      const extraParams: Record<string, Object> = {
        'recognitionMode': 0,
        'vadEnd': 800,
        'maxAudioDuration': 60000,
        'recognizerOption': recognizerOption
      };
      if (this.hotwords.length > 0) {
        extraParams['sessionGeneralLexicon'] = this.hotwords;
      }
      const startParams: speechRecognizer.StartParams = {
        sessionId: sessionId,
        audioInfo: { audioType: 'pcm', sampleRate: 16000, soundChannel: 1, sampleBit: 16 },
        extraParams: extraParams
      };
      engine.setListener(listener);
      engine.startListening(startParams);
      this.startTimer = setTimeout(() => {
        if (this.isCurrentSession(sessionId, token) && this.segmentStartedAt === 0) {
          this.fail('小艺语音识别启动超时，请稍后重试');
        }
      }, START_TIMEOUT_MS);
    } catch (error) {
      const code = (error as BusinessError).code;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'startListening failed: %{public}d', code);
      if (this.activeSessionId === sessionId) {
        this.activeSessionId = '';
      }
      this.fail(xiaoyiErrorMessage(typeof code === 'number' ? code : 1002200002));
    }
  }

  private finishActiveSession(engine: speechRecognizer.SpeechRecognitionEngine, sessionId: string): void {
    try {
      engine.finish(sessionId);
      this.completionTimer = setTimeout(() => {
        if (this.finished || this.cancelled) {
          return;
        }
        this.commitActiveSegment();
        this.completeAndFinish();
      }, COMPLETE_TIMEOUT_MS);
    } catch (_error) {
      this.commitActiveSegment();
      this.completeAndFinish();
    }
  }

  private rolloverSegment(sessionId: string, token: number): void {
    if (!this.isCurrentSession(sessionId, token) || this.stopRequested || this.engine === null) {
      return;
    }
    this.activeSessionId = '';
    this.clearSegmentTimers();
    this.stopLevelPulse();
    this.commitActiveSegment();
    this.onPreview(this.currentText());
    try {
      this.engine.finish(sessionId);
    } catch (_error) {
      // Old session is already detached; continue with a fresh segment.
    }
    this.scheduleNextSegment(0);
  }

  private scheduleNextSegment(delayMs: number): void {
    if (this.finished || this.cancelled || this.stopRequested) {
      return;
    }
    this.nextSegmentTimer = setTimeout(() => {
      this.nextSegmentTimer = -1;
      if (this.finished || this.cancelled || this.stopRequested) {
        return;
      }
      this.startSegment();
    }, Math.max(0, delayMs));
  }

  private commitActiveSegment(): void {
    if (this.segmentCommitted) {
      return;
    }
    const segmentText = this.accumulator.text();
    if (segmentText.length > 0) {
      this.completedText += segmentText;
    }
    this.accumulator = new SpeechClauseAccumulator();
    this.segmentCommitted = true;
  }

  private currentText(): string {
    return this.completedText + this.accumulator.text();
  }

  private completeAndFinish(): void {
    if (this.finished || this.cancelled) {
      return;
    }
    this.finished = true;
    this.clearStartTimer();
    this.clearSegmentTimers();
    this.stopLevelPulse();
    if (this.completionTimer >= 0) {
      clearTimeout(this.completionTimer);
      this.completionTimer = -1;
    }
    this.activeSessionId = '';
    this.engine = null;
    this.onComplete(this.currentText());
  }

  private fail(message: string): void {
    if (this.finished || this.cancelled) {
      return;
    }
    this.cancel();
    this.onFailure(message);
  }

  private isCurrentSession(sessionId: string, token: number): boolean {
    return !this.finished && !this.cancelled &&
      this.activeSessionId === sessionId && this.segmentToken === token;
  }

  private clearStartTimer(): void {
    if (this.startTimer >= 0) {
      clearTimeout(this.startTimer);
      this.startTimer = -1;
    }
  }

  private clearSegmentTimers(): void {
    this.clearStartTimer();
    if (this.rolloverTimer >= 0) {
      clearTimeout(this.rolloverTimer);
      this.rolloverTimer = -1;
    }
    if (this.nextSegmentTimer >= 0) {
      clearTimeout(this.nextSegmentTimer);
      this.nextSegmentTimer = -1;
    }
  }

  private startLevelPulse(): void {
    this.stopLevelPulse();
    this.bumpLevel(0.25);
    this.levelTimer = setInterval(() => {
      if (this.finished || this.cancelled || this.stopRequested) {
        return;
      }
      this.levelValue = this.levelValue * 0.78;
      if (this.levelValue < 0.01) {
        this.levelValue = 0;
      }
      this.onLevel(this.levelValue);
    }, LEVEL_DECAY_INTERVAL_MS);
  }

  private bumpLevel(target: number): void {
    if (this.finished || this.cancelled || this.stopRequested) {
      return;
    }
    this.levelValue = Math.max(this.levelValue, target);
    this.onLevel(this.levelValue);
  }

  private stopLevelPulse(): void {
    if (this.levelTimer >= 0) {
      clearInterval(this.levelTimer);
      this.levelTimer = -1;
    }
    this.levelValue = 0;
  }
}
