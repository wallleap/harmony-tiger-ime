import { audio } from '@kit.AudioKit';
import { webSocket } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';

const URL: string = 'wss://openspeech.bytedance.com/api/v3/speech-to-text/realtime';

interface AsrEvent {
  type: string;
  item_id?: string;
  partial_transcript?: string;
  transcript?: string;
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
      const transcription: AsrTranscription = {
        model: 'seed-asr-realtime-2.0',
        delay: 'high'
      };
      if (keywords.length > 0) {
        transcription.keywords = keywords;
      }
      this.sendEvent({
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
      });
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
