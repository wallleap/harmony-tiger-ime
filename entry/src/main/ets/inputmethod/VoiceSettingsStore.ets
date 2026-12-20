import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { huks } from '@kit.UniversalKeystoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';

const KEY_ALIAS: string = 'tiger-ime-voice-api-key';
const FILE_NAME: string = 'voice-key.json';
const HOTWORDS_FILE_NAME: string = 'voice-hotwords.json';
export const VOICE_HOTWORD_LIMIT: number = 100;
export const VOICE_HOTWORD_MAX_LENGTH: number = 32;

interface EncryptedKey {
  nonce: number[];
  ciphertext: number[];
}

interface HotwordsRecord {
  hotwords: string[];
}

export function parseVoiceHotwords(input: string): string[] {
  const parts = input.split(/[,\n\r，、;；]+/);
  const result: string[] = [];
  const seen: Set<string> = new Set<string>();
  for (const part of parts) {
    const word = part.trim();
    if (word.length === 0 || seen.has(word)) {
      continue;
    }
    if (word.length > VOICE_HOTWORD_MAX_LENGTH) {
      throw new Error(`单个语音热词不能超过 ${VOICE_HOTWORD_MAX_LENGTH} 个字符`);
    }
    if (result.length >= VOICE_HOTWORD_LIMIT) {
      throw new Error(`最多保存 ${VOICE_HOTWORD_LIMIT} 个语音热词`);
    }
    seen.add(word);
    result.push(word);
  }
  return result;
}

export class VoiceSettingsStore {
  private readonly path: string;
  private readonly hotwordsPath: string;

  constructor(directory: string) {
    this.path = `${directory}/${FILE_NAME}`;
    this.hotwordsPath = `${directory}/${HOTWORDS_FILE_NAME}`;
  }

  private async ensureKey(): Promise<void> {
    const empty: huks.HuksOptions = { properties: [] };
    if (await huks.hasKeyItem(KEY_ALIAS, empty)) {
      return;
    }
    const properties: huks.HuksParam[] = [
      { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
      { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_128 },
      { tag: huks.HuksTag.HUKS_TAG_PURPOSE,
        value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT | huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT }
    ];
    await huks.generateKeyItem(KEY_ALIAS, { properties: properties });
  }

  private options(encrypt: boolean, nonce: Uint8Array, cipher?: Uint8Array): huks.HuksOptions {
    const properties: huks.HuksParam[] = [
      { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
      { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_128 },
      { tag: huks.HuksTag.HUKS_TAG_PURPOSE,
        value: encrypt ? huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT : huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT },
      { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
      { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
      { tag: huks.HuksTag.HUKS_TAG_NONCE, value: nonce }
    ];
    if (!encrypt && cipher !== undefined) {
      properties.push({ tag: huks.HuksTag.HUKS_TAG_AE_TAG, value: cipher.slice(cipher.length - 16) });
    }
    return { properties: properties };
  }

  async save(apiKey: string): Promise<void> {
    const temporaryPath = this.path + '.tmp';
    if (apiKey.length === 0) {
      if (fs.accessSync(this.path)) {
        fs.unlinkSync(this.path);
      }
      if (fs.accessSync(temporaryPath)) {
        fs.unlinkSync(temporaryPath);
      }
      return;
    }
    await this.ensureKey();
    const nonce = cryptoFramework.createRandom().generateRandomSync(12).data;
    const input = new util.TextEncoder().encodeInto(apiKey);
    const options = this.options(true, nonce);
    options.inData = input;
    const session = await huks.initSession(KEY_ALIAS, options);
    const result = await huks.finishSession(session.handle, options);
    const cipher = result.outData as Uint8Array;
    const record: EncryptedKey = { nonce: Array.from(nonce), ciphertext: Array.from(cipher) };
    const file = fs.openSync(temporaryPath, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
    try {
      fs.writeSync(file.fd, JSON.stringify(record));
      fs.fsyncSync(file.fd);
    } finally {
      fs.closeSync(file);
    }
    let renamed = false;
    try {
      fs.renameSync(temporaryPath, this.path);
      renamed = true;
      const stored = await this.load();
      if (stored !== apiKey) {
        throw new Error('语音凭证校验失败');
      }
    } catch (error) {
      if (renamed && fs.accessSync(this.path)) {
        try {
          fs.unlinkSync(this.path);
        } catch (_removeError) {
          // Preserve the original save failure.
        }
      }
      if (fs.accessSync(temporaryPath)) {
        try {
          fs.unlinkSync(temporaryPath);
        } catch (_cleanupError) {
          // Preserve the original save failure.
        }
      }
      const code = (error as BusinessError).code;
      throw new Error(code === undefined ? '语音凭证保存失败' : `语音凭证保存失败（${code}）`);
    }
  }

  async load(): Promise<string> {
    if (!fs.accessSync(this.path)) {
      return '';
    }
    const record = JSON.parse(fs.readTextSync(this.path)) as EncryptedKey;
    const nonce = new Uint8Array(record.nonce);
    const cipher = new Uint8Array(record.ciphertext);
    if (nonce.length !== 12 || cipher.length <= 16) {
      throw new Error('语音凭证数据无效');
    }
    const options = this.options(false, nonce, cipher);
    options.inData = cipher.slice(0, cipher.length - 16);
    const session = await huks.initSession(KEY_ALIAS, options);
    const result = await huks.finishSession(session.handle, options);
    return new util.TextDecoder().decode(result.outData as Uint8Array);
  }

  hasSavedKey(): boolean {
    return fs.accessSync(this.path);
  }

  async loadHotwords(): Promise<string[]> {
    if (!fs.accessSync(this.hotwordsPath)) {
      return [];
    }
    try {
      const record = JSON.parse(fs.readTextSync(this.hotwordsPath)) as HotwordsRecord;
      if (!Array.isArray(record.hotwords)) {
        return [];
      }
      const result: string[] = [];
      const seen: Set<string> = new Set<string>();
      for (const item of record.hotwords) {
        if (typeof item !== 'string') {
          continue;
        }
        const word = item.trim();
        if (word.length === 0 || word.length > VOICE_HOTWORD_MAX_LENGTH ||
          seen.has(word) || result.length >= VOICE_HOTWORD_LIMIT) {
          continue;
        }
        seen.add(word);
        result.push(word);
      }
      return result;
    } catch (_error) {
      return [];
    }
  }

  async saveHotwords(input: string): Promise<string[]> {
    const words = parseVoiceHotwords(input);
    const temporaryPath = this.hotwordsPath + '.tmp';
    if (words.length === 0) {
      if (fs.accessSync(this.hotwordsPath)) {
        fs.unlinkSync(this.hotwordsPath);
      }
      if (fs.accessSync(temporaryPath)) {
        fs.unlinkSync(temporaryPath);
      }
      return [];
    }
    const record: HotwordsRecord = { hotwords: words };
    let renamed = false;
    try {
      const file = fs.openSync(temporaryPath, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
      try {
        fs.writeSync(file.fd, JSON.stringify(record));
        fs.fsyncSync(file.fd);
      } finally {
        fs.closeSync(file);
      }
      fs.renameSync(temporaryPath, this.hotwordsPath);
      renamed = true;
      const stored = await this.loadHotwords();
      if (stored.length !== words.length) {
        throw new Error('语音热词校验失败');
      }
      for (let index = 0; index < words.length; index++) {
        if (stored[index] !== words[index]) {
          throw new Error('语音热词校验失败');
        }
      }
      return words;
    } catch (error) {
      if (renamed && fs.accessSync(this.hotwordsPath)) {
        try {
          fs.unlinkSync(this.hotwordsPath);
        } catch (_removeError) {
          // Preserve the original save failure.
        }
      }
      if (fs.accessSync(temporaryPath)) {
        try {
          fs.unlinkSync(temporaryPath);
        } catch (_cleanupError) {
          // Preserve the original save failure.
        }
      }
      const detail = (error as Error).message;
      if (typeof detail === 'string' && detail.startsWith('语音热词校验失败')) {
        throw new Error(detail);
      }
      const code = (error as BusinessError).code;
      throw new Error(code === undefined ? '语音热词保存失败' : `语音热词保存失败（${code}）`);
    }
  }
}
