export type VoiceEngineName = 'xiaoyi' | 'doubao';
export type VoiceEnginePreference = 'auto' | VoiceEngineName;

export const VOICE_ENGINE_AUTO: string = 'auto';
export const VOICE_ENGINE_XIAOYI: string = 'xiaoyi';
export const VOICE_ENGINE_DOUBAO: string = 'doubao';

export const XIAOYI_HOTWORD_MIN_LENGTH: number = 2;
export const XIAOYI_HOTWORD_MAX_LENGTH: number = 20;
export const XIAOYI_HOTWORD_LIMIT: number = 200;

export function normalizeVoiceEngine(value: string | undefined): string {
  if (value === VOICE_ENGINE_XIAOYI || value === VOICE_ENGINE_DOUBAO || value === VOICE_ENGINE_AUTO) {
    return value;
  }
  return VOICE_ENGINE_AUTO;
}

export function resolveVoiceEngine(preference: string | undefined, hasSavedKey: boolean): VoiceEngineName {
  const normalized = normalizeVoiceEngine(preference);
  if (normalized === VOICE_ENGINE_AUTO) {
    return hasSavedKey ? 'doubao' : 'xiaoyi';
  }
  return normalized === VOICE_ENGINE_XIAOYI ? 'xiaoyi' : 'doubao';
}

export function filterXiaoyiHotwords(words: string[]): string[] {
  const result: string[] = [];
  const seen: Set<string> = new Set<string>();
  for (const item of words) {
    const word = item.trim();
    if (word.length < XIAOYI_HOTWORD_MIN_LENGTH || word.length > XIAOYI_HOTWORD_MAX_LENGTH ||
      seen.has(word) || result.length >= XIAOYI_HOTWORD_LIMIT) {
      continue;
    }
    seen.add(word);
    result.push(word);
  }
  return result;
}

export class SpeechClauseAccumulator {
  private readonly finalParts: string[] = [];
  private lastCallbackText: string = '';
  private lastCallbackIsFinal: boolean = false;
  private partialText: string = '';

  accept(text: string, isFinal: boolean): string {
    const trimmed = text.trim();
    if (isFinal) {
      if (trimmed.length > 0 && !(this.lastCallbackIsFinal && trimmed === this.lastCallbackText)) {
        this.finalParts.push(trimmed);
      }
      this.partialText = '';
    } else {
      this.partialText = trimmed;
    }
    this.lastCallbackText = trimmed;
    this.lastCallbackIsFinal = isFinal;
    return this.text();
  }

  text(): string {
    return this.finalParts.join('') + this.partialText;
  }
}

