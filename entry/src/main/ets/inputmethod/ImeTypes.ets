import { DEFAULT_SCHEME_ID, normalizeSchemeId, schemeName } from './SchemeCatalog';
import { normalizeVoiceEngine } from './VoiceEnginePolicy';
import {
  COMMENT_NORMAL_DEFAULT_ORDER,
  COMMENT_TEMP_DEFAULT_ORDER,
  normalizeCommentOrder,
  normalizeNormalCommentOrder
} from './CommentParts';

export const STORAGE_SNAPSHOT: string = 'imeSnapshot';
export const STORAGE_CHINESE: string = 'imeChinese';
export const STORAGE_SETTINGS: string = 'imeSettings';
export const STORAGE_KEYBOARD_LAYOUT: string = 'imeKeyboardLayout';
export const STORAGE_TOOLBAR_SHORTCUT_IDS: string = 'imeToolbarShortcutIds';
export const STORAGE_TRADITIONAL_INPUT: string = 'imeTraditionalInput';
export const STORAGE_MODEL: string = 'imeModel';
export const STORAGE_STATUS: string = 'imeStatus';
export const STORAGE_READY: string = 'imeReady';
export const STORAGE_INIT_ERROR: string = 'imeInitError';
export const STORAGE_SECURITY_FULL: string = 'imeSecurityFull';
export const STORAGE_FULL_ACCESS_GUIDE_FEATURE: string = 'imeFullAccessGuideFeature';
export const STORAGE_PANEL_VIEW: string = 'imePanelView';
export const STORAGE_SCHEME_NAME: string = 'imeSchemeName';
export const STORAGE_IS_2IN1: string = 'imeIs2in1';
export const STORAGE_HAS_PHYSICAL_KEYBOARD: string = 'imeHasPhysicalKeyboard';
export const STORAGE_TEMPORARY_SOFT_KEYBOARD: string = 'imeTemporarySoftKeyboard';
export const STORAGE_TEMP_CHARSET: string = 'imeTempCharset';
export const STORAGE_VOICE_TEXT: string = 'imeVoiceText';
export const STORAGE_VOICE_STATE: string = 'imeVoiceState';
export const STORAGE_VOICE_KEY_SAVED: string = 'imeVoiceKeySaved';
export const STORAGE_VOICE_OPEN_KEY_ENTRY: string = 'imeVoiceOpenKeyEntry';
export const STORAGE_VOICE_HOTWORDS: string = 'imeVoiceHotwords';
export const STORAGE_VOICE_LEVEL: string = 'imeVoiceLevel';
export const VOICE_STATE_PERMISSION_DENIED: string = 'permission_denied';
export const STORAGE_SOFT_SHIFT: string = 'imeSoftShift';
export const STORAGE_SHIFT_LOCKED: string = 'imeShiftLocked';
export const STORAGE_PRIVATE_INPUT: string = 'imePrivateInput';
export const STORAGE_INPUT_PATTERN: string = 'imeInputPattern';
export const STORAGE_EDITOR_KEYBOARD_REQUEST: string = 'imeEditorKeyboardRequest';
export const STORAGE_ENTER_ACTION_LABEL: string = 'imeEnterActionLabel';
export const STORAGE_CURSOR: string = 'imeCursor';
export const STORAGE_CONTROLLER: string = 'imeController';
export const STORAGE_CLIPBOARD_ITEMS: string = 'imeClipboardItems';
export const STORAGE_PHRASE_ITEMS: string = 'imePhraseItems';
export const STORAGE_CLIPBOARD_AVAILABLE: string = 'imeClipboardAvailable';
export const STORAGE_CLIPBOARD_PERMISSION_GRANTED: string = 'imeClipboardPermissionGranted';
export const STORAGE_CLIPBOARD_PERMISSION_REQUESTING: string = 'imeClipboardPermissionRequesting';
export const STORAGE_FLOATING_CANDIDATES_EXPANDED: string = 'imeFloatingCandidatesExpanded';
export const STORAGE_FLOATING_TOOL_REQUEST: string = 'imeFloatingToolRequest';
export const STORAGE_CANDIDATE_FONT_FAMILY: string = 'imeCandidateFontFamily';
export const SYSTEM_FONT_FAMILY: string = 'HarmonyOS Sans';
export const FONT_PACK_OFF: string = 'off';
export const FONT_PACK_MINIMAL: string = 'tiger-fonts-minimal';
export const FONT_PACK_FULL: string = 'tiger-fonts-full';
export const FONT_PACK_CUSTOM: string = 'custom';
export const FONT_PACK_IDS: string[] = [
  FONT_PACK_MINIMAL,
  FONT_PACK_FULL,
  FONT_PACK_CUSTOM
];
export const FLOATING_TOOLBAR_HEIGHT: number = 48;
export const FLOATING_TOOLBAR_WIDTH: number = 261;
export const FLOATING_TOOLBAR_WINDOW_WIDTH: number = 285;
// 2-in-1 隐藏符号与软键盘入口，工具条保留：设置、中英文、表情、剪贴板。
export const FLOATING_TOOLBAR_PC_WIDTH: number = 177;
export const FLOATING_TOOLBAR_PC_WINDOW_WIDTH: number = 201;
export const FLOATING_TOOLBAR_WINDOW_HEIGHT: number = 72;
export const FLOATING_CANDIDATE_BAR_HEIGHT: number = 64;
export const FLOATING_CANDIDATE_EXPANDED_HEIGHT: number = 252;
export const TOOLBAR_SHORTCUT_IDS: string[] = [
  'emoji',
  'annotation',
  'clipboard',
  'phrases',
  'symbols',
  'voice',
  'model',
  'learning',
  'skin',
  'traditional',
  'charset',
  'feedback',
  'keyboardLayout'
];
export const DEFAULT_TOOLBAR_SHORTCUT_IDS: string[] = [
  'emoji',
  'skin',
  'keyboardLayout',
  'voice',
  'clipboard'
];

export interface FloatingToolbarPosition {
  x: number;
  y: number;
}

export interface FloatingToolRequest {
  id: number;
  action: string;
}

export const EMPTY_FLOATING_TOOL_REQUEST: FloatingToolRequest = { id: 0, action: '' };

export interface EditorKeyboardRequest {
  sequence: number;
  kind: string;
}

export const EMPTY_EDITOR_KEYBOARD_REQUEST: EditorKeyboardRequest = { sequence: 0, kind: '' };

export interface CandidateView {
  display: string;
  commit: string;
  annotation: string;
}

export interface SnapshotView {
  chinese: boolean;
  mode: number;
  raw: string;
  surface: string;
  page: number;
  total: number;
  selectedCandidate: number;
  version: number;
  sentenceDecodePending: boolean;
  compositionCursor: number;
  compositionGroups: string[];
  // Current page for the external-keyboard candidate window.
  candidates: CandidateView[];
  // Complete list for the on-screen keyboard; in physical-keyboard mode this
  // mirrors candidates because only the current page is transferred.
  allCandidates: CandidateView[];
}

export interface ImeSettings {
  schemeId: string;
  candidateFontPackId: string;
  maxCodeLength: number;
  pageSize: number;
  shiftToggle: boolean;
  englishPunctuation: boolean;
  // Legacy fields: settings saved before comment parts were split by mode.
  showComment?: boolean;
  commentFullCode?: boolean;
  commentPinyin: boolean;
  commentSplit: boolean;
  commentUnicode: boolean;
  commentOrder: string[];
  tempCommentPinyin: boolean;
  tempCommentSplit: boolean;
  tempCommentFullCode: boolean;
  tempCommentUnicode: boolean;
  tempCommentOrder: string[];
  embedCode: boolean;
  voiceLiveOutput: boolean;
  voiceEngine: string;
  tabClear: boolean;
  clearOnNoCode: boolean;
  mixedInput: boolean;
  autoCommit: boolean;
  minimumRetainedRaw: number;
  minimumCommitCharacters: number;
  autoSelectMinCodeLength: number;
  commonCharacterLimit: number;
  fullCodeWhitelist: string;
  selfLearning: boolean;
  clipboardCandidateDisplay: boolean;
  keySwipeUpEnabled: boolean;
  keySwipeDownEnabled: boolean;
  performanceDiagnostics: boolean;
  commonCharsetOnly: boolean;
}

export interface ModelView {
  state: string;
  message: string;
  downloaded: number;
  total: number;
  progress: number;
  modelLoaded: boolean;
  modelBytes: number;
  canDownload: boolean;
}

export interface FontPackView {
  packId: string;
  state: string;
  message: string;
  downloaded: number;
  total: number;
  progress: number;
  fontCount: number;
  installed: boolean;
  enabled: boolean;
}

export interface StatusView {
  dictionaryLoaded: boolean;
  sentenceLoaded: boolean;
  modelLoaded: boolean;
  modelBytes: number;
  modelError: string;
  sentenceError: string;
  learningCount: number;
}

export interface CursorView {
  x: number;
  y: number;
  height: number;
  valid: boolean;
}

export interface ClipboardItemView {
  id: string;
  text: string;
}

export interface PhraseItemView {
  id: string;
  text: string;
  code: string;
}

export interface TraditionalInputSettings {
  enabled: boolean;
  variant: string;
}

export const TRADITIONAL_VARIANT_GENERAL: string = 'general';
export const TRADITIONAL_VARIANT_TAIWAN: string = 'taiwan';
export const TRADITIONAL_VARIANT_HONG_KONG: string = 'hongkong';
export const TRADITIONAL_VARIANTS: string[] = [
  TRADITIONAL_VARIANT_GENERAL,
  TRADITIONAL_VARIANT_TAIWAN,
  TRADITIONAL_VARIANT_HONG_KONG
];
export const DEFAULT_TRADITIONAL_INPUT_SETTINGS: TraditionalInputSettings = {
  enabled: false,
  variant: TRADITIONAL_VARIANT_GENERAL
};

export const EMPTY_SNAPSHOT: SnapshotView = {
  chinese: true,
  mode: 1,
  raw: '',
  surface: '',
  page: 0,
  total: 0,
  selectedCandidate: -1,
  version: 0,
  sentenceDecodePending: false,
  compositionCursor: 0,
  compositionGroups: [],
  candidates: [],
  allCandidates: []
};

export const DEFAULT_SETTINGS: ImeSettings = {
  schemeId: DEFAULT_SCHEME_ID,
  candidateFontPackId: FONT_PACK_OFF,
  maxCodeLength: 4,
  pageSize: 5,
  shiftToggle: true,
  englishPunctuation: false,
  commentPinyin: true,
  commentSplit: true,
  commentUnicode: true,
  commentOrder: COMMENT_NORMAL_DEFAULT_ORDER.slice(),
  tempCommentPinyin: true,
  tempCommentSplit: true,
  tempCommentFullCode: true,
  tempCommentUnicode: true,
  tempCommentOrder: COMMENT_TEMP_DEFAULT_ORDER.slice(),
  embedCode: false,
  voiceLiveOutput: false,
  voiceEngine: 'auto',
  tabClear: true,
  clearOnNoCode: true,
  mixedInput: false,
  autoCommit: true,
  minimumRetainedRaw: 0,
  minimumCommitCharacters: 1,
  autoSelectMinCodeLength: 3,
  commonCharacterLimit: 1500,
  fullCodeWhitelist: '便深候整调脸照病增响剑哪微营修愿密脑续假值弹您球激游模静源副座喝富宣呼检救嘴税探脱误释跳睡减蒙镇域洞湾卖暴输缓熟庭俄韩混词授摆诺稳塔潜硬萧侵懂蒋赞赛胸偷烧墙爆操挑撤筑戴植援凭聚凌梁箭圈惨飘旗牌废缩碎挺晓桥赫凝潮掩拔播艘滚兽隆薄愤漫爹撒佩绕',
  selfLearning: true,
  clipboardCandidateDisplay: true,
  keySwipeUpEnabled: true,
  keySwipeDownEnabled: false,
  performanceDiagnostics: false,
  commonCharsetOnly: false
};

export const DEFAULT_MODEL_VIEW: ModelView = {
  state: 'absent',
  message: '',
  downloaded: 0,
  total: 0,
  progress: 0,
  modelLoaded: false,
  modelBytes: 0,
  canDownload: false
};

export const DEFAULT_STATUS_VIEW: StatusView = {
  dictionaryLoaded: false,
  sentenceLoaded: false,
  modelLoaded: false,
  modelBytes: 0,
  modelError: '',
  sentenceError: '',
  learningCount: 0
};

export const EMPTY_CURSOR: CursorView = {
  x: 0,
  y: 0,
  height: 0,
  valid: false
};

export const DEFAULT_SCHEME_NAME: string = schemeName(DEFAULT_SCHEME_ID);
export const CLIPBOARD_HISTORY_LIMIT: number = 100;
export const PHRASE_LIMIT: number = 500;

export function cloneClipboardItems(source: ClipboardItemView[]): ClipboardItemView[] {
  const result: ClipboardItemView[] = [];
  for (let index = 0; index < source.length; index++) {
    const item = source[index];
    const copy: ClipboardItemView = { id: item.id, text: item.text };
    result.push(copy);
  }
  return result;
}

export function clonePhraseItems(source: PhraseItemView[]): PhraseItemView[] {
  const result: PhraseItemView[] = [];
  for (let index = 0; index < source.length; index++) {
    const item = source[index];
    const copy: PhraseItemView = { id: item.id, text: item.text, code: item.code };
    result.push(copy);
  }
  return result;
}

export function cloneSettings(source: ImeSettings): ImeSettings {
  return {
    schemeId: source.schemeId,
    candidateFontPackId: normalizeFontPackId(source.candidateFontPackId),
    maxCodeLength: source.maxCodeLength,
    pageSize: source.pageSize,
    shiftToggle: source.shiftToggle,
    englishPunctuation: source.englishPunctuation,
    commentPinyin: source.commentPinyin,
    commentSplit: source.commentSplit,
    commentUnicode: source.commentUnicode,
    commentOrder: source.commentOrder.slice(),
    tempCommentPinyin: source.tempCommentPinyin,
    tempCommentSplit: source.tempCommentSplit,
    tempCommentFullCode: source.tempCommentFullCode,
    tempCommentUnicode: source.tempCommentUnicode,
    tempCommentOrder: source.tempCommentOrder.slice(),
    embedCode: source.embedCode,
    voiceLiveOutput: source.voiceLiveOutput,
    voiceEngine: normalizeVoiceEngine(source.voiceEngine),
    tabClear: source.tabClear,
    clearOnNoCode: source.clearOnNoCode,
    mixedInput: source.mixedInput,
    autoCommit: source.autoCommit,
    minimumRetainedRaw: source.minimumRetainedRaw,
    minimumCommitCharacters: source.minimumCommitCharacters,
    autoSelectMinCodeLength: source.autoSelectMinCodeLength,
    commonCharacterLimit: source.commonCharacterLimit,
    fullCodeWhitelist: source.fullCodeWhitelist,
    selfLearning: source.selfLearning,
    clipboardCandidateDisplay: source.clipboardCandidateDisplay,
    keySwipeUpEnabled: source.keySwipeUpEnabled,
    keySwipeDownEnabled: source.keySwipeDownEnabled,
    performanceDiagnostics: source.performanceDiagnostics,
    commonCharsetOnly: source.commonCharsetOnly
  };
}

export function normalizeFontPackId(value: string | undefined): string {
  if (value !== undefined && FONT_PACK_IDS.indexOf(value) >= 0) {
    return value;
  }
  return FONT_PACK_OFF;
}

export const DEFAULT_KEYBOARD_LAYOUT: number = 26;

export function normalizeKeyboardLayout(value: number | undefined): number {
  return value === 9 || value === 14 || value === 18 || value === 26
    ? value : DEFAULT_KEYBOARD_LAYOUT;
}

export function normalizeTraditionalVariant(value: string | undefined): string {
  return value !== undefined && TRADITIONAL_VARIANTS.indexOf(value) >= 0
    ? value : TRADITIONAL_VARIANT_GENERAL;
}

export function normalizeTraditionalInputSettings(
  input: TraditionalInputSettings | undefined
): TraditionalInputSettings {
  return {
    enabled: input?.enabled === true,
    variant: normalizeTraditionalVariant(input?.variant)
  };
}

export function cloneTraditionalInputSettings(
  input: TraditionalInputSettings
): TraditionalInputSettings {
  return {
    enabled: input.enabled === true,
    variant: normalizeTraditionalVariant(input.variant)
  };
}

export function traditionalInputMode(input: TraditionalInputSettings): number {
  if (!input.enabled) {
    return 0;
  }
  if (input.variant === TRADITIONAL_VARIANT_TAIWAN) {
    return 2;
  }
  if (input.variant === TRADITIONAL_VARIANT_HONG_KONG) {
    return 3;
  }
  return 1;
}

export function keyboardLayoutName(layout: number): string {
  return `${normalizeKeyboardLayout(layout)} 键`;
}

export function normalizeToolbarShortcutIds(ids: string[] | undefined): string[] {
  if (ids === undefined) {
    return DEFAULT_TOOLBAR_SHORTCUT_IDS.slice();
  }
  const normalized: string[] = [];
  for (let index = 0; index < ids.length; index++) {
    const id = ids[index];
    if (TOOLBAR_SHORTCUT_IDS.indexOf(id) >= 0 && normalized.indexOf(id) < 0) {
      normalized.push(id);
    }
  }
  return normalized.length > 0 ? normalized : DEFAULT_TOOLBAR_SHORTCUT_IDS.slice();
}

export function clampSettingNumber(value: number, fallback: number, minimum: number, maximum: number): number {
  if (!Number.isFinite(value)) {
    return fallback;
  }
  const rounded = Math.round(value);
  return Math.max(minimum, Math.min(maximum, rounded));
}

// Iterate Unicode scalars so extension-plane characters count once.
export function normalizeWhitelist(text: string): string {
  const seen = new Set<string>();
  for (const char of Array.from(text)) {
    const code = char.codePointAt(0) ?? 0;
    if ((code >= 0x3400 && code <= 0x4DBF) || (code >= 0x4E00 && code <= 0x9FFF) ||
      (code >= 0xF900 && code <= 0xFAFF) || (code >= 0x20000 && code <= 0x2EE5F) ||
      (code >= 0x2F800 && code <= 0x2FA1F) || (code >= 0x30000 && code <= 0x3347F) || code === 0x3007) {
      seen.add(char);
    }
  }
  return Array.from(seen).join('');
}

export function normalizeSettings(input: ImeSettings): ImeSettings {
  const legacyCommentEnabled = input.showComment === true;
  const commentPinyin = input.commentPinyin === undefined ? legacyCommentEnabled : input.commentPinyin === true;
  const commentSplit = input.commentSplit === undefined ? legacyCommentEnabled : input.commentSplit === true;
  const commentUnicode = input.commentUnicode === undefined ? legacyCommentEnabled : input.commentUnicode === true;
  const legacyFullCode = input.commentFullCode === undefined
    ? legacyCommentEnabled : input.commentFullCode === true;
  return {
    schemeId: normalizeSchemeId(input.schemeId),
    candidateFontPackId: normalizeFontPackId(input.candidateFontPackId),
    maxCodeLength: clampSettingNumber(input.maxCodeLength, DEFAULT_SETTINGS.maxCodeLength, 1, 16),
    pageSize: clampSettingNumber(input.pageSize, DEFAULT_SETTINGS.pageSize, 1, 10),
    shiftToggle: input.shiftToggle === true,
    englishPunctuation: input.englishPunctuation === true,
    commentPinyin: commentPinyin,
    commentSplit: commentSplit,
    commentUnicode: commentUnicode,
    commentOrder: normalizeNormalCommentOrder(input.commentOrder),
    tempCommentPinyin: input.tempCommentPinyin === undefined ? commentPinyin : input.tempCommentPinyin === true,
    tempCommentSplit: input.tempCommentSplit === undefined ? commentSplit : input.tempCommentSplit === true,
    tempCommentFullCode: input.tempCommentFullCode === undefined
      ? legacyFullCode : input.tempCommentFullCode === true,
    tempCommentUnicode: input.tempCommentUnicode === undefined ? commentUnicode : input.tempCommentUnicode === true,
    tempCommentOrder: input.tempCommentOrder === undefined
      ? normalizeCommentOrder(input.commentOrder) : normalizeCommentOrder(input.tempCommentOrder),
    embedCode: input.embedCode === true,
    voiceLiveOutput: input.voiceLiveOutput === true,
    voiceEngine: normalizeVoiceEngine(input.voiceEngine),
    tabClear: input.tabClear === true,
    clearOnNoCode: input.clearOnNoCode === true,
    mixedInput: input.mixedInput === true,
    autoCommit: input.autoCommit === true,
    minimumRetainedRaw: clampSettingNumber(input.minimumRetainedRaw, DEFAULT_SETTINGS.minimumRetainedRaw, 0, 32),
    minimumCommitCharacters: clampSettingNumber(input.minimumCommitCharacters, DEFAULT_SETTINGS.minimumCommitCharacters, 1, 5),
    autoSelectMinCodeLength: clampSettingNumber(input.autoSelectMinCodeLength, DEFAULT_SETTINGS.autoSelectMinCodeLength, 0, 4),
    commonCharacterLimit: clampSettingNumber(input.commonCharacterLimit, DEFAULT_SETTINGS.commonCharacterLimit, 0, 20000),
    fullCodeWhitelist: typeof input.fullCodeWhitelist === 'string'
      ? normalizeWhitelist(input.fullCodeWhitelist) : DEFAULT_SETTINGS.fullCodeWhitelist,
    selfLearning: input.selfLearning === true,
    clipboardCandidateDisplay: input.clipboardCandidateDisplay !== false,
    keySwipeUpEnabled: input.keySwipeUpEnabled !== false,
    keySwipeDownEnabled: input.keySwipeDownEnabled === true,
    performanceDiagnostics: input.performanceDiagnostics === true,
    commonCharsetOnly: input.commonCharsetOnly === true
  };
}

export function defaultFontPackView(packId: string): FontPackView {
  return {
    packId: packId,
    state: 'absent',
    message: '',
    downloaded: 0,
    total: 0,
    progress: 0,
    fontCount: 0,
    installed: false,
    enabled: false
  };
}
