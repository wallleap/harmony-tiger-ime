import { audio } from '@kit.AudioKit';
import { http, webSocket } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const URL: string = 'wss://openspeech.bytedance.com/api/v3/speech-to-text/realtime';
const PROBE_URL: string = 'https://openspeech.bytedance.com/api/v3/speech-to-text/realtime';
const LOG_DOMAIN: number = 0x0001;
const LOG_TAG: string = 'TigerVoice';
const VERIFY_TIMEOUT_MS: number = 10000;

interface AsrErrorDetail {
  type?: string;
  code?: string;
  message?: string;
}

interface AsrEvent {
  type: string;
  item_id?: string;
  partial_transcript?: string;
  transcript?: string;
  error?: AsrErrorDetail;
}

interface AsrFailureResponse {
  status: number;
  body: string;
}

interface WebSocketErrorDetail {
  code?: number;
  message?: string;
  name?: string;
}

interface AsrFormat {
  type: string;
  rate: number;
}

interface AsrTranscription {
  model: string;
  delay: string;
  keywords?: string[];
}

interface AsrTurnDetection {
  type: string;
  silence_duration_ms: number;
}

interface AsrInput {
  format: AsrFormat;
  transcription: AsrTranscription;
  turn_detection: AsrTurnDetection;
}

interface AsrAudio {
  input: AsrInput;
}

interface AsrSession {
  type: string;
  audio: AsrAudio;
}

interface AsrRequest {
  type: string;
  session?: AsrSession;
  audio?: string;
}

function conciseErrorText(value: string, maxLength: number = 96): string {
  const text = value.replace(/\s+/g, ' ').trim();
  return text.length > maxLength ? `${text.substring(0, maxLength)}…` : text;
}

function socketErrorCode(error: Error): number {
  const detail = error as WebSocketErrorDetail;
  return typeof detail.code === 'number' ? detail.code : 0;
}

function socketErrorText(error: Error): string {
  const detail = error as WebSocketErrorDetail;
  if (typeof detail.message === 'string' && detail.message.length > 0) {
    return detail.message;
  }
  const name = typeof detail.name === 'string' ? detail.name.trim() : '';
  if (name.length > 0) {
    return name;
  }
  return '';
}

function parseFailureEvent(text: string): AsrEvent | null {
  const trimmed = text.trim();
  if (trimmed.length === 0 || trimmed.charAt(0) !== '{') {
    return null;
  }
  try {
    return JSON.parse(trimmed) as AsrEvent;
  } catch (_error) {
    return null;
  }
}

function serverFailureMessage(event: AsrEvent, fallback: string): string {
  const detail = event.error;
  if (detail !== undefined) {
    const type = typeof detail.type === 'string' ? detail.type.trim() : '';
    const code = typeof detail.code === 'string' ? detail.code.trim() : '';
    const message = typeof detail.message === 'string' ? detail.message.trim() : '';
    if (type === 'authentication_error' || code === 'unauthorized' ||
      message.toLowerCase().indexOf('invalid x-api-key') >= 0) {
      return 'API Key 无效，请检查是否复制完整或已重新生成';
    }
    if (code === 'invalid_parameters' && message.toLowerCase().indexOf('app key not found') >= 0) {
      return '请求中未包含 API Key，请重新粘贴后再试';
    }
    if (type === 'rate_limit_error' || code === 'rate_limit_exceeded') {
      return '语音服务请求过于频繁，请稍后重试';
    }
    if (type === 'permission_error' || code === 'permission_denied' ||
      code === 'insufficient_quota') {
      return conciseErrorText(message.length > 0
        ? `语音服务未授权或额度不足：${message}` : '语音服务未授权或额度不足，请检查服务开通状态');
    }
    const category = [type, code].filter((part: string) => part.length > 0).join('/');
    if (category.length > 0 && message.length > 0) {
      return conciseErrorText(`${category}：${message}`);
    }
    if (message.length > 0) {
      return conciseErrorText(message);
    }
    if (category.length > 0) {
      return `语音服务拒绝请求（${category}）`;
    }
  }
  return fallback;
}

function handshakeFailureMessage(response: AsrFailureResponse): string {
  const event = parseFailureEvent(response.body);
  if (event !== null && (event.type === 'session.failed' || event.type === 'error')) {
    return serverFailureMessage(event, `语音服务拒绝连接（HTTP ${response.status}）`);
  }
  if (response.status === 401 || response.status === 403) {
    return 'API Key 无效或无权使用语音服务，请检查 Key 与服务开通状态';
  }
  if (response.status === 404) {
    return '语音服务地址不存在，请检查服务配置';
  }
  if (response.status === 429) {
    return '语音服务请求过于频繁或额度不足，请稍后重试';
  }
  if (response.status === 426) {
    return 'API Key 鉴权通过，但实时识别连接仍被服务端拒绝';
  }
  if (response.status >= 500) {
    return `语音服务暂时不可用（HTTP ${response.status}），请稍后重试`;
  }
  const bodyText = conciseErrorText(response.body, 64);
  if (bodyText.length > 0) {
    return `语音服务拒绝连接（HTTP ${response.status}：${bodyText}）`;
  }
  return `语音服务拒绝连接（HTTP ${response.status}）`;
}

async function probeApiKeyStatus(apiKey: string): Promise<AsrFailureResponse> {
  const request = http.createHttp();
  try {
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.GET,
      header: { 'X-Api-Key': apiKey },
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 5000,
      readTimeout: 5000,
      usingCache: false,
      maxLimit: 4096
    };
    const response = await request.request(PROBE_URL, options);
    const body = typeof response.result === 'string' ? response.result : '';
    return {
      status: response.responseCode as number,
      body: conciseErrorText(body, 512)
    };
  } finally {
    request.destroy();
  }
}

function extractHandshakeResponse(error: Error): AsrFailureResponse | null {
  const businessError = error as BusinessError;
  const rawMessage = conciseErrorText(socketErrorText(error), 220);
  const statusMatch = rawMessage.match(/(?:response code|status code|http)[:=\s]*([1-5]\d{2})/i);
  let status = typeof businessError.code === 'number' && businessError.code >= 100 && businessError.code <= 599
    ? businessError.code : 0;
  if (statusMatch !== null) {
    status = Number(statusMatch[1]);
  }
  let body = '';
  const objectStart = rawMessage.indexOf('{');
  const objectEnd = rawMessage.lastIndexOf('}');
  if (objectStart >= 0 && objectEnd > objectStart) {
    body = rawMessage.substring(objectStart, objectEnd + 1);
  }
  if (status === 0 && body.length === 0) {
    return null;
  }
  return { status: status, body: body };
}

function connectionErrorMessage(error: Error): string {
  const code = socketErrorCode(error);
  const rawMessage = conciseErrorText(socketErrorText(error), 80);
  const handshakeFailure = extractHandshakeResponse(error);
  if (handshakeFailure !== null && (handshakeFailure.status >= 400 || handshakeFailure.body.length > 0)) {
    return handshakeFailureMessage(handshakeFailure);
  }
  if (code === 201) {
    return '缺少网络访问权限，请检查应用权限配置';
  }
  if (code === 2302001) {
    return '语音服务地址无效';
  }
  if (code === 2302998) {
    return '系统限制访问语音服务域名';
  }
  if (code === 2302003) {
    return '语音服务验证连接已存在，请稍后重试';
  }
  if (code === 200) {
    return '语音服务拒绝了实时识别握手，请检查 API Key 是否有效及服务是否开通';
  }
  const normalized = rawMessage.toLowerCase();
  if (normalized.indexOf('certificate') >= 0 || normalized.indexOf('ssl') >= 0 ||
    normalized.indexOf('tls') >= 0) {
    return '语音服务证书校验失败，请检查系统时间与网络环境';
  }
  if (normalized.indexOf('resolve') >= 0 || normalized.indexOf('name resolution') >= 0 ||
    normalized.indexOf('dns') >= 0) {
    return '无法解析语音服务域名，请检查网络 DNS';
  }
  if (normalized.indexOf('timed out') >= 0 || normalized.indexOf('timeout') >= 0) {
    return '连接语音服务超时，请检查网络连通性';
  }
  if (normalized.indexOf('refused') >= 0) {
    return '语音服务拒绝建立连接，请稍后重试';
  }
  if (rawMessage.length > 0) {
    return `连接语音服务失败（${rawMessage}）`;
  }
  return '连接语音服务失败，请稍后重试';
}

function transcriptionSessionRequest(keywords: string[] = []): AsrRequest {
  const transcription: AsrTranscription = {
    model: 'seed-asr-realtime-2.0',
    delay: 'high'
  };
  if (keywords.length > 0) {
    transcription.keywords = keywords;
  }
  return {
    type: 'session.create',
    session: {
      type: 'transcription',
      audio: {
        input: {
          format: { type: 'pcm', rate: 16000 },
          transcription: transcription,
          turn_detection: { type: 'server_vad', silence_duration_ms: 800 }
        }
      }
    }
  };
}

export async function validateVoiceApiKeyConnection(apiKey: string): Promise<void> {
  const trimmedKey = apiKey.trim();
  if (trimmedKey.length === 0) {
    throw new Error('请先粘贴或输入 API Key');
  }
  await new Promise<void>((resolve, reject) => {
    let completed = false;
    let connectionTimer: number = -1;
    let socket: webSocket.WebSocket | null = null;

    const closeSocket = (): void => {
      const activeSocket = socket;
      socket = null;
      if (activeSocket !== null) {
        activeSocket.close().catch(() => {});
      }
    };

    const finishFailure = (message: string): void => {
      if (completed) {
        return;
      }
      completed = true;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'voice key validation failed: %{public}s', message);
      if (connectionTimer >= 0) {
        clearTimeout(connectionTimer);
        connectionTimer = -1;
      }
      closeSocket();
      reject(new Error(message));
    };

    const finishSuccess = (): void => {
      if (completed) {
        return;
      }
      completed = true;
      hilog.info(LOG_DOMAIN, LOG_TAG, 'voice key validation passed: session.created');
      if (connectionTimer >= 0) {
        clearTimeout(connectionTimer);
        connectionTimer = -1;
      }
      closeSocket();
      resolve();
    };

    try {
      socket = webSocket.createWebSocket();
      const activeSocket = socket;
      connectionTimer = setTimeout(() => finishFailure('语音服务验证超时，请检查网络连通性'), VERIFY_TIMEOUT_MS);
      activeSocket.on('open', () => {
        activeSocket.send(JSON.stringify(transcriptionSessionRequest())).catch((error: Error) => {
          hilog.warn(LOG_DOMAIN, LOG_TAG, 'voice key validation send failed: %{public}s',
            conciseErrorText(socketErrorText(error), 160));
          finishFailure('语音服务请求发送失败');
        });
      });
      activeSocket.on('message', (_error, data) => {
        if (typeof data !== 'string') {
          return;
        }
        try {
          const event = JSON.parse(data) as AsrEvent;
          if (event.type === 'session.created') {
            finishSuccess();
          } else if (event.type === 'session.failed' || event.type === 'error') {
            finishFailure(serverFailureMessage(event, 'API Key 验证失败，请检查 Key 与服务开通状态'));
          }
        } catch (_error) {
          finishFailure('语音服务返回了无法识别的验证结果');
        }
      });
      activeSocket.on('error', (error: Error) => {
        const code = socketErrorCode(error);
        const detail = conciseErrorText(socketErrorText(error), 180);
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'voice key validation socket error: code=%{public}d message=%{public}s',
          code, detail);
        if (code === 200) {
          probeApiKeyStatus(trimmedKey).then((response: AsrFailureResponse) => {
            hilog.warn(LOG_DOMAIN, LOG_TAG,
              'voice key handshake probe: status=%{public}d body=%{public}s',
              response.status, conciseErrorText(response.body, 220));
            finishFailure(handshakeFailureMessage(response));
          }).catch((probeError: Error) => {
            const probeCode = socketErrorCode(probeError);
            const probeDetail = conciseErrorText(socketErrorText(probeError), 160);
            hilog.warn(LOG_DOMAIN, LOG_TAG,
              'voice key handshake probe failed: code=%{public}d message=%{public}s',
              probeCode, probeDetail);
            finishFailure(probeDetail.length > 0
              ? `实时识别握手被拒绝，鉴权复检失败（${probeDetail}）`
              : '实时识别握手被拒绝，鉴权复检未能取得具体原因');
          });
          return;
        }
        try {
          finishFailure(connectionErrorMessage(error));
        } catch (callbackError) {
          hilog.warn(LOG_DOMAIN, LOG_TAG, 'voice key validation error callback failed: %{public}s',
            conciseErrorText(socketErrorText(callbackError as Error), 160));
          finishFailure(code === 200
            ? '语音服务拒绝了实时识别握手，请检查 API Key 是否有效及服务是否开通'
            : `语音服务连接失败（code ${code}）`);
        }
      });
      activeSocket.on('close', (_error, result: webSocket.CloseResult) => {
        try {
          const reasonText = typeof result.reason === 'string' ? result.reason : '';
          const reason = reasonText.length > 0 ? `：${conciseErrorText(reasonText, 64)}` : '';
          finishFailure(`语音服务提前断开（code ${result.code}${reason}）`);
        } catch (_callbackError) {
          finishFailure('语音服务连接已断开');
        }
      });
      activeSocket.connect(URL, { header: { 'X-Api-Key': trimmedKey } }).catch((error: Error) => {
        const code = socketErrorCode(error);
        const detail = conciseErrorText(socketErrorText(error), 180);
        hilog.warn(LOG_DOMAIN, LOG_TAG,
          'voice key validation connect rejected: code=%{public}d message=%{public}s',
          code, detail);
        finishFailure(connectionErrorMessage(error));
      });
    } catch (error) {
      const detail = conciseErrorText(socketErrorText(error as Error), 160);
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'voice key validation setup failed: %{public}s',
        detail);
      finishFailure('无法发起语音服务验证，请稍后重试');
    }
  });
}

export class VoiceAsr {
  private socket: webSocket.WebSocket | null = null;
  private capturer: audio.AudioCapturer | null = null;
  private opened: boolean = false;
  private finished: boolean = false;
  private closing: boolean = false;
  private connectionTimer: number = -1;
  private completionTimer: number = -1;
  private lastLevelAt: number = 0;
  private smoothedLevel: number = 0;
  private pending: Promise<boolean> = Promise.resolve(true);
  private readonly itemOrder: string[] = [];
  private readonly finalTexts: Map<string, string> = new Map();
  private readonly partialTexts: Map<string, string> = new Map();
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

  async start(apiKey: string, hotwords: string[] = []): Promise<void> {
    if (this.socket !== null) {
      return;
    }
    const keywords = hotwords.slice();
    const socket = webSocket.createWebSocket();
    this.socket = socket;
    this.connectionTimer = setTimeout(() => this.fail('语音识别连接超时'), 10000);
    socket.on('open', () => {
      if (this.finished) {
        this.closeSocket();
        return;
      }
      this.opened = true;
      this.sendEvent(transcriptionSessionRequest(keywords));
    });
    socket.on('message', (_error, data) => {
      if (typeof data !== 'string' || this.finished) {
        return;
      }
      try {
        this.handleEvent(JSON.parse(data) as AsrEvent);
      } catch (_error) {
        this.fail('语音识别响应无效');
      }
    });
    socket.on('error', () => this.fail('语音识别连接失败'));
    socket.on('close', () => {
      if (!this.finished) {
        this.fail('语音识别连接已断开');
      }
    });
    try {
      await socket.connect(URL, { header: { 'X-Api-Key': apiKey } });
    } catch (_error) {
      this.fail('语音识别连接失败');
    }
  }

  private handleEvent(event: AsrEvent): void {
    if (event.type === 'session.created') {
      if (this.connectionTimer >= 0) {
        clearTimeout(this.connectionTimer);
        this.connectionTimer = -1;
      }
      this.startCapture().catch(() => this.fail('麦克风启动失败'));
      return;
    }
    if (event.type === 'conversation.item.input_audio_transcription.partial' ||
      event.type === 'conversation.item.input_audio_transcription.completed') {
      const id = event.item_id ?? '';
      if (id.length === 0) {
        return;
      }
      if (!this.itemOrder.includes(id)) {
        this.itemOrder.push(id);
      }
      if (event.type.endsWith('.partial')) {
        this.partialTexts.set(id, event.partial_transcript ?? '');
      } else {
        this.finalTexts.set(id, event.transcript ?? '');
        this.partialTexts.delete(id);
      }
      this.onPreview(this.currentText());
      return;
    }
    if (event.type === 'session.closed') {
      this.finished = true;
      this.onComplete(this.currentText());
      this.closeSocket();
      return;
    }
    if (event.type === 'session.failed' || event.type === 'error') {
      this.fail('语音识别请求失败，请检查 API Key 与服务开通状态');
    }
  }

  private currentText(): string {
    let text = '';
    for (const id of this.itemOrder) {
      text += this.finalTexts.get(id) ?? this.partialTexts.get(id) ?? '';
    }
    return text;
  }

  private async startCapture(): Promise<void> {
    if (this.finished || this.closing) {
      return;
    }
    const options: audio.AudioCapturerOptions = {
      streamInfo: {
        samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
        channels: audio.AudioChannel.CHANNEL_1,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
      },
      capturerInfo: { source: audio.SourceType.SOURCE_TYPE_VOICE_RECOGNITION, capturerFlags: 0 }
    };
    const capturer = await audio.createAudioCapturer(options);
    if (this.finished || this.closing) {
      await capturer.release();
      return;
    }
    this.capturer = capturer;
    const base64 = new util.Base64Helper();
    capturer.on('readData', (buffer: ArrayBuffer) => {
      if (this.closing || this.finished) {
        return;
      }
      this.reportAudioLevel(buffer);
      const encoded = base64.encodeToStringSync(new Uint8Array(buffer));
      this.sendEvent({ type: 'input_audio_buffer.append', audio: encoded });
    });
    await capturer.start();
    if (!this.closing && !this.finished) {
      this.smoothedLevel = 0;
      this.lastLevelAt = 0;
      this.onLevel(0);
      this.onPreview(this.currentText());
    }
  }

  private reportAudioLevel(buffer: ArrayBuffer): void {
    const now = Date.now();
    if (now - this.lastLevelAt < 45 || buffer.byteLength < 2) {
      return;
    }
    this.lastLevelAt = now;
    const samples = new Int16Array(buffer, 0, Math.min(Math.floor(buffer.byteLength / 2), 512));
    if (samples.length === 0) {
      return;
    }
    let sum = 0;
    for (let index = 0; index < samples.length; index++) {
      const sample = samples[index] / 32768;
      sum += sample * sample;
    }
    const rms = Math.sqrt(sum / samples.length);
    const normalized = Math.max(0, Math.min(1, (rms - 0.006) / 0.14));
    const target = Math.sqrt(normalized);
    const smoothing = target > this.smoothedLevel ? 0.58 : 0.24;
    this.smoothedLevel += (target - this.smoothedLevel) * smoothing;
    if (this.smoothedLevel < 0.01) {
      this.smoothedLevel = 0;
    }
    this.onLevel(this.smoothedLevel);
  }

  private sendEvent(event: AsrRequest): void {
    const socket = this.socket;
    if (socket === null || this.finished) {
      return;
    }
    const payload = JSON.stringify(event);
    this.pending = this.pending.then(() => socket.send(payload)).catch(() => {
      this.fail('语音识别发送失败');
      return false;
    });
  }

  async stop(): Promise<void> {
    if (this.finished || this.closing) {
      return;
    }
    this.closing = true;
    const capturer = this.capturer;
    this.capturer = null;
    if (capturer !== null) {
      try {
        await capturer.stop();
      } finally {
        await capturer.release();
      }
    }
    if (this.opened) {
      this.sendEvent({ type: 'session.close' });
      this.completionTimer = setTimeout(() => this.fail('语音识别结果超时'), 12000);
    } else {
      this.cancel();
      this.onComplete('');
    }
  }

  cancel(): void {
    this.finished = true;
    if (this.connectionTimer >= 0) {
      clearTimeout(this.connectionTimer);
      this.connectionTimer = -1;
    }
    if (this.completionTimer >= 0) {
      clearTimeout(this.completionTimer);
      this.completionTimer = -1;
    }
    const capturer = this.capturer;
    this.capturer = null;
    if (capturer !== null) {
      capturer.stop().then(() => capturer.release()).catch(() => capturer.release());
    }
    this.closeSocket();
  }

  private fail(message: string): void {
    if (this.finished) {
      return;
    }
    this.onFailure(message);
    this.cancel();
  }

  private closeSocket(): void {
    if (this.completionTimer >= 0) {
      clearTimeout(this.completionTimer);
      this.completionTimer = -1;
    }
    const socket = this.socket;
    this.socket = null;
    if (socket !== null) {
      socket.close().catch(() => {});
    }
  }
}
