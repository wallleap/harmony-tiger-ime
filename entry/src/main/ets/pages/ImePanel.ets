import { SentencePreferences } from '../components/SentencePreferences';
import { drawing } from '@kit.ArkGraphics2D';
import { mediaquery } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { resourceManager } from '@kit.LocalizationKit';
import { vibrator } from '@kit.SensorServiceKit';
import { preferences } from '@kit.ArkData';
import { FullAccessGuide } from '../components/FullAccessGuide';
import { schemePreparationStatus, schemePreparationTitle } from '../components/SchemePreparationOverlay';
import { SchemeGrid } from '../components/SchemeGrid';
import {
  EMPTY_KEYBOARD_INSETS, getImeController, ImeController, KeyboardPanelInsets, LocalTextTarget,
  STORAGE_INPUT_SESSION, STORAGE_KEYBOARD_DARK, STORAGE_KEYBOARD_IMMERSIVE, STORAGE_KEYBOARD_INSETS,
  STORAGE_VOICE_CONTINUOUS
} from '../inputmethod/ImeController';
import { SYMBOL_PANEL_CATEGORIES, SymbolPanelCategory } from '../inputmethod/SymbolPanelData';
import { EMOJI_CATEGORIES, EMOJI_HISTORY_LIMIT, EmojiCategory, KAOMOJI_CATEGORIES } from '../inputmethod/EmojiPanelData';
import { findScheme, IME_SCHEMES, ImeScheme } from '../inputmethod/SchemeCatalog';
import {
  EMPTY_SCHEME_PREPARATION_STATE,
  SchemePreparationState,
  STORAGE_SCHEME_PREPARATION
} from '../inputmethod/SchemeResources';
import {
  COMMENT_FULL_CODE,
  COMMENT_PINYIN,
  COMMENT_SPLIT,
  COMMENT_UNICODE,
  CommentPart,
  composeAnnotationParts,
  normalizeCommentOrder,
  normalizeNormalCommentOrder,
  TEMPORARY_PINYIN_MODE,
  parseAnnotationParts
} from '../inputmethod/CommentParts';
import {
  VOICE_KEY_CONSOLE_URL,
  VOICE_KEY_GUIDE_INTRO,
  VOICE_KEY_GUIDE_SECTIONS,
  VOICE_KEY_OFFICIAL_DOC_URL,
  VoiceKeyGuideSection
} from '../inputmethod/VoiceKeyGuideData';
import {
  CandidateView,
  ClipboardItemView,
  CLIPBOARD_HISTORY_LIMIT,
  cloneSettings,
  cloneTraditionalInputSettings,
  DEFAULT_SCHEME_NAME,
  DEFAULT_MODEL_VIEW,
  DEFAULT_SETTINGS,
  DEFAULT_STATUS_VIEW,
  DEFAULT_TOOLBAR_SHORTCUT_IDS,
  DEFAULT_TRADITIONAL_INPUT_SETTINGS,
  EMPTY_FLOATING_TOOL_REQUEST,
  EditorKeyboardRequest,
  EMPTY_EDITOR_KEYBOARD_REQUEST,
  EMPTY_SNAPSHOT,
  FLOATING_CANDIDATE_BAR_HEIGHT,
  FloatingToolRequest,
  ImeSettings,
  ModelView,
  normalizeToolbarShortcutIds,
  PhraseItemView,
  PHRASE_LIMIT,
  SnapshotView,
  StatusView,
  STORAGE_CLIPBOARD_ITEMS,
  STORAGE_CLIPBOARD_PERMISSION_GRANTED,
  STORAGE_CLIPBOARD_PERMISSION_REQUESTING,
  STORAGE_CANDIDATE_FONT_FAMILY,
  STORAGE_CHINESE,
  STORAGE_EDITOR_KEYBOARD_REQUEST,
  STORAGE_ENTER_ACTION_LABEL,
  STORAGE_FLOATING_CANDIDATES_EXPANDED,
  STORAGE_FLOATING_TOOL_REQUEST,
  STORAGE_FULL_ACCESS_GUIDE_FEATURE,
  STORAGE_HAS_PHYSICAL_KEYBOARD,
  STORAGE_KEYBOARD_LAYOUT,
  STORAGE_PHRASE_ITEMS,
  STORAGE_TEMP_CHARSET,
  STORAGE_TEMPORARY_SOFT_KEYBOARD,
  STORAGE_TOOLBAR_SHORTCUT_IDS,
  STORAGE_TRADITIONAL_INPUT,
  SYSTEM_FONT_FAMILY,
  TRADITIONAL_VARIANT_GENERAL,
  TRADITIONAL_VARIANT_HONG_KONG,
  TRADITIONAL_VARIANT_TAIWAN,
  TraditionalInputSettings,
  STORAGE_VOICE_TEXT,
  STORAGE_VOICE_STATE,
  STORAGE_VOICE_KEY_SAVED,
  STORAGE_VOICE_OPEN_KEY_ENTRY,
  STORAGE_VOICE_HOTWORDS,
  STORAGE_VOICE_LEVEL,
  VOICE_STATE_PERMISSION_DENIED
} from '../inputmethod/ImeTypes';
import { resolveVoiceEngine } from '../inputmethod/VoiceEnginePolicy';

const LETTER_TOP: string[] = ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'];
const LETTER_MIDDLE: string[] = ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'];
const LETTER_BOTTOM: string[] = ['Z', 'X', 'C', 'V', 'B', 'N', 'M'];
const DIGITS: string[] = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'];
type SymbolPanelOrigin = 'letters' | 'numbers' | 'symbols';
const SKIN_DIRECTORY = 'keyboard_skin';
const KEY_COLUMN_GAP = 5;
const LETTER_ROW_GAP = 9;
const SYMBOL_ROW_GAP = 9;
const KEYBOARD_BAR_GRID_GAP = 6;
const KEYBOARD_GRID_BOTTOM_GAP = 7;
const SYMBOL_GRID_TOP_GAP = 9;
const KEYBOARD_BAR_HEIGHT = 51;
const VOICE_KEY_FEEDBACK_ICON_DELAY_MS = 20;
const VOICE_KEY_FEEDBACK_EXPAND_DELAY_MS = 140;
const VOICE_KEY_FEEDBACK_SUCCESS_DURATION_MS = 1800;
const VOICE_KEY_FEEDBACK_ERROR_DURATION_MS = 2600;
const EMOJI_HEADER_HEIGHT = 44;
const EMOJI_CATEGORY_HEIGHT = 42;
const EMOJI_ROWS = 4;
const EMOJI_VISIBLE_COLUMNS = 9;
const KAOMOJI_COLUMNS = 3;
const EMOJI_PANEL_PADDING = 8;
const SYMBOL_RECOMMENDATION_HEIGHT = 48;
const SHOW_KEYBOARD_BAR_BOUNDS = false;
const CLIPBOARD_PANEL_HEADER_HEIGHT = 46;
const CLIPBOARD_PANEL_COUNT_HEIGHT = 30;
const CLIPBOARD_ACTION_BUTTON_SIZE = 38;
const CANDIDATE_ITEM_HEIGHT = 34;
const CANDIDATE_HIGHLIGHT_HEIGHT = 30;
const COMPOSITION_ROW_HEIGHT = 16;
const FLOATING_COMPOSITION_TOP_PADDING = 6;
const TOOLBAR_EDGE_WIDTH = 48;
const TOOLBAR_EDGE_ICON_INSET = TOOLBAR_EDGE_WIDTH / 2;
const TOOLBAR_APP_ICON_SIZE = 34;
const TOOLBAR_ICON_SIZE = 24;
const UPDATE_GUIDE_TEXT_TOP = 48;
const UPDATE_GUIDE_GLOBE_CENTER_X = 48;
const UPDATE_GUIDE_SIDE_GLOBE_CENTER_INSET = 32;
const UPDATE_GUIDE_SIDE_GLOBE_CENTER_BOTTOM = 48;
const UPDATE_GUIDE_ARROW_TIP_OFFSET = 16;
const TOOLBAR_FADE_ICON_GAP = 3;
const TOOLBAR_LEFT_FADE_START = TOOLBAR_EDGE_ICON_INSET + TOOLBAR_APP_ICON_SIZE / 2 + TOOLBAR_FADE_ICON_GAP;
const TOOLBAR_RIGHT_FADE_START = TOOLBAR_EDGE_ICON_INSET + TOOLBAR_ICON_SIZE / 2 + TOOLBAR_FADE_ICON_GAP;
const TOOLBAR_VISIBLE_SHORTCUTS = 6;
const EMOJI_VISIBLE_CATEGORIES = 5;
const TOOLBAR_CUSTOMIZE_SLOT_WIDTH = 60;
const TOOLBAR_CUSTOMIZE_SLOT_GAP = 2;
const TOOLBAR_CUSTOMIZE_ANIM_MS = 200;
const TOOLBAR_AUTO_SCROLL_EDGE = 42;
const TOOLBAR_AUTO_SCROLL_INTERVAL_MS = 16;
const TOOLBAR_AUTO_SCROLL_MIN_STEP = 1.5;
const TOOLBAR_AUTO_SCROLL_MAX_STEP = 5;
const CANDIDATE_PAGE_SWIPE_DISTANCE = 32;
const PHRASE_CANDIDATE_LIMIT = 5;
const EMPTY_PHRASE_CANDIDATES: PhraseItemView[] = [];
const KEY_RADIUS = 7;
const KEY_SWIPE_THRESHOLD = 10;
const CURSOR_SWIPE_THRESHOLD = 20;
function startsCursorSwipe(dx: number, dy: number): boolean {
  return Math.abs(dx) >= CURSOR_SWIPE_THRESHOLD && Math.abs(dx) >= Math.abs(dy) * 1.5;
}
const KEY_FAST_SWIPE_SPEED = 300;
const KEY_SWIPE_SPEED_SAMPLE_MS = 80;
const HORIZONTAL_SWIPE_STEP = 12;
const KEY_LONG_PRESS_PREVIEW_MS = 350;
const KEY_LABEL_SINGLE_HINT_OFFSET = 3;
const KEY_LABEL_BOTH_HINTS_FONT_REDUCTION = 2;
const CHARACTER_PREVIEW_HEIGHT = 44;
const ACTION_PREVIEW_HEIGHT = 44;
const FUNCTION_KEY_FONT_SIZE = 16;
const SYMBOL_KEY_FONT_SIZE = 18;
const BOTTOM_EDGE_KEY_WIDTH = 52.89;
// 九键与数字页共用五列。扣除四道键间距后，中间三列各占一份。
const KEYPAD_SIDE_WEIGHT = 0.8;
const KEYPAD_TOTAL_WEIGHT = 3 + 2 * KEYPAD_SIDE_WEIGHT;
const KEYPAD_SIDE_WIDTH = `calc((100% - ${4 * KEY_COLUMN_GAP}vp) * ${KEYPAD_SIDE_WEIGHT / KEYPAD_TOTAL_WEIGHT})`;
const CHINESE_COMMA_LABEL_OFFSET = 5.2;
const CHINESE_PERIOD_LABEL_OFFSET = 4.8;
const SYMBOL_CHINESE_COMMA_LABEL_OFFSET = 5.2;
const SYMBOL_CHINESE_PERIOD_LABEL_OFFSET = 4.8;
const NINE_KEY_QUICK_SYMBOLS: string[] = ['@', '#', '_', '-', '.', '/', '%'];
const SYMBOL_RECOMMENDATIONS: string[] = ['、', ',', '...', '~', '.', '《', '。'];
const SYMBOL_ROW_ONE: string[] = ['-', '/', ':', ';', '(', ')', '—', '“', '”'];
const SYMBOL_ROW_TWO: string[] = ['@', '...', '~', '、', '?', '!', '.'];
const NINE_SIDE_SYMBOLS: string[] = ['，', '。', '？', '！', '；', '：', '……'];
const NUMBER_SIDE_SYMBOLS: string[] = [
  '+', '-', '=', '/', '*', '÷', '×', '≤', '≥', '≠', '＜', '＞', '±', '≈', '%', '#', '_', ':'
];
const KEYPAD_SIDE_KEY_HEIGHT = 38;
const SYMBOL_PANEL_CATEGORY_WIDTH = 52.89;
const SYMBOL_PANEL_CATEGORY_HEIGHT = 38;
const SYMBOL_PANEL_ITEM_HEIGHT = 44;
const SYMBOL_PANEL_ITEM_SLOTS = 4;
const SYMBOL_PANEL_SCROLL_TOLERANCE = 0.5;
const VOICE_WAVE_COMPACT_INDICES: number[] = [0, 1, 2, 3, 4];
const VOICE_WAVE_FULL_INDICES: number[] = [
  0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19
];
const VOICE_WAVE_SPECTRUM: string[] = [
  '#15B9D2', '#18B6D4', '#1BB4D6', '#1DB1D8', '#20AFD9',
  '#23ACDB', '#26AADD', '#29A7DF', '#2BA4E1', '#2EA2E3',
  '#319FE4', '#349DE6', '#369AE8', '#3997EA', '#3C95EC',
  '#3F92EE', '#4290EF', '#448DF1', '#478BF3', '#4A88F5'
];
const VOICE_ACTION_NONE = 'none';
const VOICE_ACTION_CANCEL = 'cancel';
const VOICE_ACTION_NEWLINE = 'newline';
const VOICE_ACTION_CONTINUE = 'continue';
const VOICE_PILL_HEIGHT_RATIO: number = 0.181;
const VOICE_PILL_MIN_HEIGHT: number = 44;
const VOICE_PILL_MAX_HEIGHT: number = 68;
const VOICE_CONTINUOUS_MAX_WIDTH: number = 88;
const VOICE_CONTINUOUS_SIDE_GAP: number = 10;
const VOICE_PILL_ACTIVE_SCALE: number = 1.14;
const VOICE_PILL_HIT_PADDING: number = 10;
const VOICE_ACTION_TEXT_SPACE: number = 4;
const VOICE_ACTION_LINE_PADDING: number = 6;
const VOICE_HINT_GAP: number = 3;
const VOICE_FOOTER_HEIGHT: number = 18;
const VOICE_TRANSCRIPT_HEIGHT: number = 44;

interface KeyTouchSample {
  y: number;
  time: number;
}

interface VoiceActionGlyph {
  text: string;
  left: number;
  top: number;
  angle: number;
}

class PhraseTextTarget implements LocalTextTarget {
  private readonly onInsert: (text: string) => void;
  private readonly onDeleteBackward: (count: number) => void;
  private readonly onSubmit: () => void;

  constructor(
    onInsert: (text: string) => void,
    onDeleteBackward: (count: number) => void,
    onSubmit: () => void
  ) {
    this.onInsert = onInsert;
    this.onDeleteBackward = onDeleteBackward;
    this.onSubmit = onSubmit;
  }

  insert(text: string): void {
    this.onInsert(text);
  }

  deleteBackward(count: number): void {
    this.onDeleteBackward(count);
  }

  submit(): void {
    this.onSubmit();
  }
}

interface KeyboardShortcut {
  id: string;
  label: string;
  icon: Resource;
  enabled?: boolean;
}

const KEYBOARD_SHORTCUTS: KeyboardShortcut[] = [
  { id: 'emoji', label: '表情', icon: $r('app.media.ic_emoji_line') },
  { id: 'annotation', label: '候选注释', icon: $r('app.media.ic_annotation_line') },
  { id: 'clipboard', label: '剪贴板', icon: $r('app.media.ic_clipboard_line') },
  { id: 'phrases', label: '常用语', icon: $r('app.media.ic_phrase_add_line') },
  { id: 'symbols', label: '符号', icon: $r('app.media.ic_symbols_line') },
  { id: 'voice', label: '语音输入', icon: $r('app.media.ic_voice_line') },
  { id: 'model', label: '模型管理', icon: $r('app.media.ic_model_line') },
  { id: 'learning', label: '学习管理', icon: $r('app.media.ic_learning_line') },
  { id: 'skin', label: '皮肤', icon: $r('app.media.ic_skin_line') },
  { id: 'traditional', label: '繁体输入', icon: $r('app.media.ic_traditional_line') },
  { id: 'charset', label: '检索字集', icon: $r('app.media.ic_charset_line') },
  { id: 'feedback', label: '音效振动', icon: $r('app.media.ic_feedback_line') },
  { id: 'keyboardLayout', label: '键盘布局', icon: $r('app.media.ic_keyboard_line') }
];

interface SettingsEntry {
  id: string;
  label: string;
  icon: Resource;
}

interface TraditionalVariantOption {
  id: string;
  label: string;
  subtitle: string;
  example: string;
}

const TRADITIONAL_VARIANT_OPTIONS: TraditionalVariantOption[] = [
  {
    id: TRADITIONAL_VARIANT_GENERAL,
    label: '通用繁体',
    subtitle: '只转换繁体字形，不套用地区用词',
    example: '里面 → 裏面'
  },
  {
    id: TRADITIONAL_VARIANT_TAIWAN,
    label: '台湾正体',
    subtitle: '使用台湾惯用字形和地区词汇',
    example: '里面/软件/内存 → 裡面/軟體/記憶體'
  },
  {
    id: TRADITIONAL_VARIANT_HONG_KONG,
    label: '香港繁体',
    subtitle: '使用香港习惯字形',
    example: '为/卫 → 為/衞'
  }
];

interface MainAppEntryTarget {
  page: string;
  section: string;
}

interface CommentOption {
  id: string;
  label: string;
  subtitle: string;
}

const SETTINGS_GRID_COLUMNS = 4;
const SETTINGS_GRID_GAP = 10;
const SETTINGS_ENTRY_HEIGHT = 86;
const COMMENT_OPTION_HEIGHT = 64;
const COMMENT_OPTION_STRIDE = COMMENT_OPTION_HEIGHT + 1;
const COMMENT_DRAG_LONG_PRESS_MS = 300;
const COMMENT_DRAG_ANIM_MS = 200;
const COMMENT_GROUP_NORMAL = 'normal';
const COMMENT_GROUP_TEMPORARY = 'temporary';

const SETTINGS_ENTRIES: SettingsEntry[] = [
  { id: 'settingsScheme', label: '输入方案', icon: $r('app.media.ic_method_line') },
  { id: 'settingsTraditional', label: '繁体输入', icon: $r('app.media.ic_traditional_line') },
  { id: 'settingsLayout', label: '键盘布局', icon: $r('app.media.ic_keyboard_line') },
  { id: 'emoji', label: '表情', icon: $r('app.media.ic_emoji_line') },
  { id: 'clipboard', label: '剪贴板', icon: $r('app.media.ic_clipboard_line') },
  { id: 'phrases', label: '常用语', icon: $r('app.media.ic_phrase_add_line') },
  { id: 'settingsComments', label: '候选注释', icon: $r('app.media.ic_annotation_line') },
  { id: 'settingsCandidate', label: '输入与候选', icon: $r('app.media.ic_candidate_line') },
  { id: 'fontpack', label: '候选字体', icon: $r('app.media.ic_document_line') },
  { id: 'settingsBehavior', label: '输入行为', icon: $r('app.media.ic_behavior_line') },
  { id: 'settingsKeys', label: '按键设置', icon: $r('app.media.ic_keycap_line') },
  { id: 'settingsVoice', label: '语音输入', icon: $r('app.media.ic_voice_line') },
  { id: 'settingsSentence', label: '整句输入', icon: $r('app.media.ic_sentence_line') },
  { id: 'model', label: '模型管理', icon: $r('app.media.ic_model_line') },
  { id: 'learning', label: '学习管理', icon: $r('app.media.ic_learning_line') }
];

interface CandidateSwipeStart {
  x: number;
  y: number;
  atStart: boolean;
  atEnd: boolean;
  raw: string;
  page: number;
  selectedCandidate: number;
}

interface KeyGestureBubble {
  keyId: number;
  text: string;
  icon?: Resource;
  background: Resource;
  tint: Resource;
  centerX: number;
  keyTop: number;
  keyWidth: number;
  keyHeight: number;
  character: boolean;
  width: number;
}

let nextKeyId = 0;
let keyHapticFailureLogged = false;

async function triggerKeyHaptic(): Promise<void> {
  const attributes: vibrator.VibrateAttribute = { usage: 'touch' };
  try {
    const effectId = vibrator.HapticFeedback.EFFECT_HARD;
    if (vibrator.isSupportEffectSync(effectId)) {
      await vibrator.startVibration({
        type: 'preset',
        effectId: effectId,
        count: 1,
        intensity: 100
      }, attributes);
      return;
    }
  } catch (_error) {
    // Try a timed pulse when the preset cannot be queried or played.
  }
  try {
    await vibrator.startVibration({ type: 'time', duration: 24 }, attributes);
  } catch (error) {
    if (!keyHapticFailureLogged) {
      keyHapticFailureLogged = true;
      hilog.warn(0x0001, 'TigerKeyHaptic', 'Keyboard vibration unavailable: %{public}s', (error as Error).message);
    }
  }
}

@Component
struct KeyboardIcon {
  @Prop icon: Resource = $r('app.media.ic_keyboard_line');
  @Prop tint: Resource = $r('app.color.text_primary');
  @Prop iconSize: number = 24;
  @Consume('keyboardDarkMode') darkMode: boolean;

  private colorFilter(darkMode: boolean): drawing.ColorFilter {
    let value = darkMode ? 0xFFF5F7FA : 0xFF1F2329;
    try {
      const manager = this.getUIContext().getHostContext()?.resourceManager;
      if (manager !== undefined) {
        const config = manager.getOverrideConfiguration();
        config.colorMode = darkMode ? resourceManager.ColorMode.DARK : resourceManager.ColorMode.LIGHT;
        value = manager.getOverrideResourceManager(config).getColorSync(this.tint.id);
      }
    } catch (_error) {
      // Use a readable icon color if resource lookup is unavailable.
    }
    return drawing.ColorFilter.createBlendModeColorFilter({
      alpha: (value >>> 24) & 0xFF,
      red: (value >>> 16) & 0xFF,
      green: (value >>> 8) & 0xFF,
      blue: value & 0xFF
    }, drawing.BlendMode.SRC_IN);
  }

  build() {
    Image(this.icon)
      .width(this.iconSize)
      .height(this.iconSize)
      .objectFit(ImageFit.Contain)
      .draggable(false)
      .colorFilter(this.colorFilter(this.darkMode))
      .accessibilityLevel('no')
  }
}

@Component
struct LanguageSwitchIcon {
  @Prop chinese: boolean = true;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      KeyboardIcon({
        icon: $r('app.media.ic_language_switch_line'),
        tint: $r('app.color.text_tertiary'),
        iconSize: 24
      }).opacity(0.62)
      KeyboardIcon({
        icon: $r('app.media.ic_language_zh_line'),
        tint: this.chinese ? $r('app.color.text_primary') : $r('app.color.text_tertiary'),
        iconSize: 24
      }).opacity(this.chinese ? 1 : 0.76)
      KeyboardIcon({
        icon: $r('app.media.ic_language_en_line'),
        tint: this.chinese ? $r('app.color.text_tertiary') : $r('app.color.brand_primary'),
        iconSize: 24
      }).opacity(this.chinese ? 0.76 : 1)
    }
    .hitTestBehavior(HitTestMode.None)
  }
}

@Component
struct KeyCap {
  @Prop label: string = '';
  @Prop secondaryLabel: string = '';
  @Prop swipeUpHint: string = '';
  @Prop swipeDownHint: string = '';
  @Prop labelOffsetX: number = 0;
  @Prop swipeUpEnabled: boolean = false;
  @Prop swipeDownEnabled: boolean = false;
  @Prop swipeUpPreview: string = '';
  @Prop swipeDownPreview: string = '';
  @Prop swipeUpPreviewDanger: boolean = false;
  @Prop swipeDownPreviewDanger: boolean = false;
  @Prop swipeUpPreviewIcon: Resource | undefined = undefined;
  @Prop swipeDownPreviewIcon: Resource | undefined = undefined;
  @Prop repeatEnabled: boolean = false;
  @Prop longPressActionEnabled: boolean = false;
  @Prop longPressPreviewEnabled: boolean = false;
  @Prop longPressPreview: string = '';
  @Prop icon: Resource | undefined = undefined;
  @Prop active: boolean = false;
  @Prop accent: boolean = false;
  @Prop muted: boolean = false;
  @Prop isEnabled: boolean = true;
  @Prop languageToggle: boolean = false;
  @Prop fontSize: number = 18;
  @Prop normalSkin: string = '';
  @Prop pressedSkin: string = '';
  @Prop sharedSurface: boolean = false;
  @Prop iconRotation: number = 0;
  @Prop horizontalSwipeEnabled: boolean = false;
  @State pressed: boolean = false;
  @Consume('keyboardGestureBubble') gestureBubble: KeyGestureBubble | null;
  @Consume('keyboardKeyContentHidden') hideContent: boolean;
  private readonly keyId: number = nextKeyId++;
  private touchStartX: number = 0;
  private touchStartY: number = 0;
  private touchArea?: Area;
  private gestureHandled: boolean = false;
  private repeatTriggered: boolean = false;
  private horizontalSwipeActive: boolean = false;
  private horizontalLastStepX: number = 0;
  private activeSwipeDirection: string = '';
  private previewMode: string = '';
  private touchSamples: KeyTouchSample[] = [];
  private lastWindowX: number = 0;
  private lastWindowY: number = 0;
  private longPressTimer: number = -1;
  private repeatTimer: number = -1;
  onTap: () => void = () => {};
  onSwipeUp: () => void = () => {};
  onSwipeDown: () => void = () => {};
  onHorizontalSwipeStart: () => void = () => {};
  onHorizontalSwipeEnd: () => void = () => {};
  onHorizontalSwipe: (direction: number) => void = () => {};
  onRepeatStart: () => void = () => {};
  onRepeat: () => void = () => {};
  onRepeatEnd: () => void = () => {};
  onLongPressStart: (windowX: number, windowY: number) => void = () => {};
  onLongPressMove: (windowX: number, windowY: number) => void = () => {};
  onLongPressEnd: (windowX: number, windowY: number) => void = () => {};
  onLongPressCancel: () => void = () => {};

  private capTextColor(): Resource {
    if (!this.isEnabled) {
      return $r('app.color.text_disabled');
    }
    if (this.accent) {
      return $r('app.color.keyboard_action_label');
    }
    if (this.active && !this.pressed) {
      return $r('app.color.brand_primary');
    }
    return $r('app.color.text_primary');
  }

  private capBackgroundColor(): ResourceColor {
    if (!this.isEnabled) {
      return $r('app.color.bg_disabled');
    }
    if (this.sharedSurface) {
      if (this.pressed) {
        return $r('app.color.bg_control_pressed');
      }
      return this.active ? $r('app.color.brand_soft') : Color.Transparent;
    }
    if (this.accent) {
      return this.pressed ? $r('app.color.brand_pressed') : $r('app.color.brand_primary');
    }
    if (this.muted) {
      return this.pressed ? $r('app.color.keyboard_function_pressed') : $r('app.color.keyboard_function');
    }
    if (this.active) {
      return this.pressed ? $r('app.color.keyboard_function_pressed') : $r('app.color.brand_soft');
    }
    return this.pressed ? $r('app.color.bg_control_pressed') : $r('app.color.bg_control');
  }

  private capSkin(): Resource | undefined {
    const path = this.pressed && this.pressedSkin.length > 0 ? this.pressedSkin : this.normalSkin;
    return path.length > 0 ? $rawfile(path) : undefined;
  }

  private mainLabelOffsetY(): number {
    const hasSwipeUpHint = this.swipeUpHint.length > 0;
    const hasSwipeDownHint = this.swipeDownHint.length > 0;
    if (hasSwipeUpHint === hasSwipeDownHint) {
      return 0;
    }
    return hasSwipeUpHint ? KEY_LABEL_SINGLE_HINT_OFFSET : -KEY_LABEL_SINGLE_HINT_OFFSET;
  }

  private mainLabelFontSize(): number {
    if (this.swipeUpHint.length > 0 && this.swipeDownHint.length > 0) {
      return Math.max(1, this.fontSize - KEY_LABEL_BOTH_HINTS_FONT_REDUCTION);
    }
    return this.fontSize;
  }

  private keyShadowRadius(): number {
    return this.getUIContext().vp2px(1.5);
  }

  private keyShadowOffsetY(): number {
    return this.getUIContext().vp2px(1.25);
  }

  private cancelRepeatTimers(): void {
    if (this.longPressTimer >= 0) {
      clearTimeout(this.longPressTimer);
      this.longPressTimer = -1;
    }
    if (this.repeatTimer >= 0) {
      clearInterval(this.repeatTimer);
      this.repeatTimer = -1;
    }
  }

  private startLongPressAction(): void {
    this.cancelRepeatTimers();
    if (this.longPressActionEnabled) {
      this.longPressTimer = setTimeout(() => {
        this.longPressTimer = -1;
        if (!this.pressed) {
          return;
        }
        this.repeatTriggered = true;
        this.onLongPressStart(this.lastWindowX, this.lastWindowY);
      }, 350);
      return;
    }
    if (this.repeatEnabled) {
      this.longPressTimer = setTimeout(() => {
        this.longPressTimer = -1;
        if (!this.pressed) {
          return;
        }
        this.repeatTriggered = true;
        triggerKeyHaptic();
        this.onRepeatStart();
        this.onRepeat();
        this.repeatTimer = setInterval(() => {
          if (this.pressed) {
            this.onRepeat();
          }
        }, 80);
      }, 450);
      return;
    }
    const preview = this.gestureBubbleText('longPress');
    if (!this.longPressPreviewEnabled || preview.length === 0) {
      return;
    }
    this.longPressTimer = setTimeout(() => {
      this.longPressTimer = -1;
      if (this.pressed) {
        this.showGestureBubble('longPress');
      }
    }, KEY_LONG_PRESS_PREVIEW_MS);
  }

  private gestureBubbleText(mode: string): string {
    if (mode === 'up') {
      return this.swipeUpPreview;
    }
    if (mode === 'down') {
      return this.swipeDownPreview;
    }
    if (mode === 'longPress') {
      return this.longPressPreview.length > 0 ? this.longPressPreview : this.label;
    }
    return '';
  }

  private showGestureBubble(mode: string): void {
    const area = this.touchArea;
    const text = this.gestureBubbleText(mode);
    if (this.previewMode === mode || area === undefined || text.length === 0) {
      return;
    }
    this.previewMode = mode;
    triggerKeyHaptic();
    const character = mode === 'longPress' || text.length === 1;
    const danger = (mode === 'up' && this.swipeUpPreviewDanger) || (mode === 'down' && this.swipeDownPreviewDanger);
    const icon = mode === 'up' ? this.swipeUpPreviewIcon : this.swipeDownPreviewIcon;
    const keyWidth = Number(area.width);
    this.gestureBubble = {
      keyId: this.keyId,
      text: text,
      icon: character ? undefined : icon,
      background: character ? $r('app.color.bg_surface_elevated') :
        (danger ? $r('app.color.keyboard_gesture_danger') : $r('app.color.brand_primary')),
      tint: character ? $r('app.color.text_primary') :
        (danger ? $r('app.color.keyboard_gesture_label') : $r('app.color.keyboard_action_label')),
      centerX: Number(area.globalPosition.x) + keyWidth / 2,
      keyTop: Number(area.globalPosition.y),
      keyWidth: keyWidth,
      keyHeight: Number(area.height),
      character: character,
      width: character ? Math.max(52, keyWidth + 12) : (icon === undefined ? Math.max(54, keyWidth) : 110)
    };
  }

  private hideGestureBubble(): void {
    this.previewMode = '';
    if (this.gestureBubble?.keyId === this.keyId) {
      this.gestureBubble = null;
    }
  }

  private runSwipe(direction: string): void {
    if (direction === 'up') {
      this.onSwipeUp();
    } else if (direction === 'down') {
      this.onSwipeDown();
    }
  }

  private recordTouchSample(y: number, time: number): void {
    this.touchSamples.push({ y: y, time: time });
    while (this.touchSamples.length > 8) {
      this.touchSamples.shift();
    }
  }

  private recentVerticalSwipeSpeed(time: number): number {
    if (this.touchSamples.length < 2) {
      return 0;
    }
    const earliest = time - KEY_SWIPE_SPEED_SAMPLE_MS;
    const last = this.touchSamples[this.touchSamples.length - 1];
    let first = last;
    for (let index = this.touchSamples.length - 1; index >= 0; index--) {
      const sample = this.touchSamples[index];
      if (sample.time < earliest) {
        break;
      }
      first = sample;
    }
    const elapsed = last.time - first.time;
    if (elapsed < 8) {
      return 0;
    }
    return (last.y - first.y) * 1000 / elapsed;
  }

  aboutToDisappear(): void {
    if (this.horizontalSwipeActive) {
      this.horizontalSwipeActive = false;
      this.onHorizontalSwipeEnd();
    }
    if (this.repeatTriggered) {
      if (this.longPressActionEnabled) {
        this.onLongPressCancel();
      } else {
        this.onRepeatEnd();
      }
    }
    this.cancelRepeatTimers();
    this.hideGestureBubble();
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (!this.hideContent) {
        if (this.languageToggle) {
          LanguageSwitchIcon({ chinese: this.active })
        } else if (this.icon !== undefined) {
          KeyboardIcon({ icon: this.icon, tint: this.capTextColor() })
            .rotate({ angle: this.iconRotation })
        } else if (this.secondaryLabel.length > 0) {
          Column() {
            Text(this.secondaryLabel)
              .width('100%')
              .fontSize(9)
              .lineHeight(11)
              .height(11)
              .fontColor($r('app.color.text_tertiary'))
              .textAlign(TextAlign.Center)
              .maxLines(1)
            Text(this.label)
              .width('100%')
              .fontSize(this.mainLabelFontSize())
              .lineHeight(20)
              .height(20)
              .fontWeight(FontWeight.Regular)
              .fontColor(this.capTextColor())
              .textAlign(TextAlign.Center)
              .translate({ x: this.labelOffsetX, y: this.mainLabelOffsetY() })
              .maxLines(1)
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else {
          Text(this.label)
            .fontSize(this.mainLabelFontSize())
            .fontWeight(FontWeight.Regular)
            .fontColor(this.capTextColor())
            .textAlign(TextAlign.Center)
            .translate({ x: this.labelOffsetX, y: this.mainLabelOffsetY() })
            .maxLines(1)
        }
        if (this.swipeUpHint.length > 0) {
          Stack({ alignContent: Alignment.Top }) {
            Text(this.swipeUpHint)
              .fontSize(8)
              .lineHeight(10)
              .height(10)
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(1)
              .margin({ top: 2 })
          }
          .width('100%')
          .height('100%')
          .hitTestBehavior(HitTestMode.None)
        }
        if (this.swipeDownHint.length > 0) {
          Stack({ alignContent: Alignment.Bottom }) {
            Text(this.swipeDownHint)
              .fontSize(8)
              .lineHeight(10)
              .height(10)
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(1)
              .margin({ bottom: 2 })
          }
          .width('100%')
          .height('100%')
          .hitTestBehavior(HitTestMode.None)
        }
      }
    }
      .width('100%')
      .height('100%')
      .backgroundColor(this.capBackgroundColor())
      .backgroundImage(this.capSkin())
      .backgroundImageSize({ width: '100%', height: '100%' })
      .borderRadius(this.sharedSurface ? 0 : KEY_RADIUS)
      .clip(true)
      .shadow({
        radius: this.sharedSurface ? 0 : this.keyShadowRadius(),
        color: this.sharedSurface ? Color.Transparent : $r('app.color.keyboard_key_shadow'),
        offsetX: 0,
        offsetY: this.sharedSurface ? 0 : this.keyShadowOffsetY()
      })
      .enabled(this.isEnabled)
      .accessibilityText(
        `${this.swipeUpHint.length > 0 ? this.swipeUpHint + ' ' : ''}` +
        `${this.secondaryLabel.length > 0 ? this.secondaryLabel + ' ' : ''}` +
        `${this.label}` +
        `${this.swipeDownHint.length > 0 ? ' ' + this.swipeDownHint : ''}`
      )
      .onTouch((event: TouchEvent) => {
        if (this.horizontalSwipeEnabled) {
          event.stopPropagation();
        }
        if (event.type === TouchType.Down && event.touches.length > 0) {
          this.pressed = true;
          this.touchStartX = event.touches[0].x;
          this.touchStartY = event.touches[0].y;
          this.lastWindowX = event.touches[0].windowX;
          this.lastWindowY = event.touches[0].windowY;
          this.touchArea = event.target.area;
          this.touchSamples = [];
          this.recordTouchSample(this.touchStartY, Date.now());
          this.gestureHandled = false;
          this.repeatTriggered = false;
          this.horizontalSwipeActive = false;
          this.horizontalLastStepX = this.touchStartX;
          this.activeSwipeDirection = '';
          this.hideGestureBubble();
          triggerKeyHaptic();
          this.startLongPressAction();
        } else if (event.type === TouchType.Move && event.touches.length > 0) {
          this.lastWindowX = event.touches[0].windowX;
          this.lastWindowY = event.touches[0].windowY;
          if (this.repeatTriggered && this.longPressActionEnabled) {
            this.onLongPressMove(this.lastWindowX, this.lastWindowY);
            return;
          }
          if ((!this.pressed && !this.horizontalSwipeActive) ||
            (this.gestureHandled && !this.horizontalSwipeActive) || this.repeatTriggered) {
            return;
          }
          const moveTime = Date.now();
          this.recordTouchSample(event.touches[0].y, moveTime);
          const deltaX = event.touches[0].x - this.touchStartX;
          const deltaY = event.touches[0].y - this.touchStartY;
          const verticalDistance = Math.abs(deltaY);
          if (this.horizontalSwipeActive) {
            while (Math.abs(event.touches[0].x - this.horizontalLastStepX) >= HORIZONTAL_SWIPE_STEP) {
              const direction = event.touches[0].x > this.horizontalLastStepX ? 1 : -1;
              this.horizontalLastStepX += direction * HORIZONTAL_SWIPE_STEP;
              this.onHorizontalSwipe(direction);
              triggerKeyHaptic();
            }
            return;
          }
          if (this.horizontalSwipeEnabled ?
            (Math.abs(deltaX) >= KEY_SWIPE_THRESHOLD && Math.abs(deltaX) > verticalDistance) :
            startsCursorSwipe(deltaX, deltaY)) {
            this.cancelRepeatTimers();
            this.activeSwipeDirection = '';
            this.hideGestureBubble();
            this.gestureHandled = true;
            this.pressed = false;
            if (this.horizontalSwipeEnabled) {
              this.horizontalSwipeActive = true;
              this.onHorizontalSwipeStart();
              const direction = deltaX > 0 ? 1 : -1;
              this.horizontalLastStepX = this.touchStartX + direction * HORIZONTAL_SWIPE_STEP;
              this.onHorizontalSwipe(direction);
              triggerKeyHaptic();
            }
            return;
          }
          if (verticalDistance >= KEY_SWIPE_THRESHOLD &&
            verticalDistance > Math.abs(deltaX)) {
            this.cancelRepeatTimers();
            let direction = '';
            if (deltaY < 0 && this.swipeUpEnabled) {
              direction = 'up';
            } else if (deltaY > 0 && this.swipeDownEnabled) {
              direction = 'down';
            }
            if (direction.length === 0) {
              this.activeSwipeDirection = '';
              this.hideGestureBubble();
              return;
            }
            const speed = this.recentVerticalSwipeSpeed(moveTime);
            if (this.activeSwipeDirection.length === 0 && Math.sign(deltaY) * speed >= KEY_FAST_SWIPE_SPEED) {
              const hasPreview = this.gestureBubbleText(direction).length > 0;
              this.showGestureBubble(direction);
              if (!hasPreview) {
                triggerKeyHaptic();
              }
              this.gestureHandled = true;
              this.runSwipe(direction);
            } else {
              this.activeSwipeDirection = direction;
              this.showGestureBubble(direction);
            }
          } else if (Math.abs(deltaX) >= KEY_SWIPE_THRESHOLD ||
            verticalDistance >= KEY_SWIPE_THRESHOLD || this.activeSwipeDirection.length > 0) {
            this.cancelRepeatTimers();
            this.activeSwipeDirection = '';
            this.hideGestureBubble();
          }
        } else if (event.type === TouchType.Up) {
          this.pressed = false;
          this.cancelRepeatTimers();
          const swipeDirection = this.activeSwipeDirection;
          const longPress = this.previewMode === 'longPress';
          const horizontalSwipe = this.horizontalSwipeActive;
          this.horizontalSwipeActive = false;
          if (horizontalSwipe) {
            this.onHorizontalSwipeEnd();
          }
          this.activeSwipeDirection = '';
          this.hideGestureBubble();
          if (this.repeatTriggered) {
            if (this.longPressActionEnabled) {
              const lifted = event.changedTouches.length > 0 ? event.changedTouches[0] : undefined;
              const liftX = lifted !== undefined ? lifted.windowX : this.lastWindowX;
              const liftY = lifted !== undefined ? lifted.windowY : this.lastWindowY;
              this.onLongPressEnd(liftX, liftY);
            } else {
              this.onRepeatEnd();
            }
          } else if (swipeDirection.length > 0) {
            this.gestureHandled = true;
            this.runSwipe(swipeDirection);
          } else if (longPress) {
            this.gestureHandled = true;
            this.onTap();
          }
        } else if (event.type === TouchType.Cancel) {
          const horizontalSwipe = this.horizontalSwipeActive;
          this.pressed = false;
          this.gestureHandled = true;
          this.horizontalSwipeActive = false;
          if (horizontalSwipe) {
            this.onHorizontalSwipeEnd();
          }
          this.activeSwipeDirection = '';
          this.touchSamples = [];
          this.cancelRepeatTimers();
          this.hideGestureBubble();
          if (this.repeatTriggered) {
            if (this.longPressActionEnabled) {
              this.onLongPressCancel();
            } else {
              this.onRepeatEnd();
            }
          }
        }
      })
      .onClick(() => {
        if (this.gestureHandled || this.repeatTriggered) {
          this.gestureHandled = false;
          this.repeatTriggered = false;
          return;
        }
        this.onTap();
      })
  }
}

@Component
struct KeyboardGestureBubble {
  @Prop bubble: KeyGestureBubble;
  @Prop keyboardArea: Area;

  private anchorX(): number {
    return this.bubble.centerX - Number(this.keyboardArea.globalPosition.x);
  }

  private left(): number {
    const maxLeft = Math.max(4, Number(this.keyboardArea.width) - this.bubble.width - 4);
    return Math.max(4, Math.min(this.anchorX() - this.bubble.width / 2, maxLeft));
  }

  private top(): number {
    const keyTop = this.bubble.keyTop - Number(this.keyboardArea.globalPosition.y);
    return Math.max(0, keyTop - (this.bubble.character ? CHARACTER_PREVIEW_HEIGHT : ACTION_PREVIEW_HEIGHT + 5));
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.bubble.character) {
        Column()
          .width(this.bubble.keyWidth)
          .height(this.bubble.keyHeight + 8)
          .backgroundColor(this.bubble.background)
          .borderRadius(KEY_RADIUS)
          .position({
            x: this.anchorX() - this.left() - this.bubble.keyWidth / 2,
            y: CHARACTER_PREVIEW_HEIGHT - 8
          })
        Text(this.bubble.text)
          .width(this.bubble.width)
          .height(CHARACTER_PREVIEW_HEIGHT)
          .fontSize(24)
          .textAlign(TextAlign.Center)
          .fontColor(this.bubble.tint)
          .maxLines(1)
          .backgroundColor(this.bubble.background)
          .borderRadius(12)
      } else {
        Row({ space: 6 }) {
          if (this.bubble.icon !== undefined) {
            KeyboardIcon({ icon: this.bubble.icon, tint: this.bubble.tint, iconSize: 16 })
          }
          Text(this.bubble.text)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.bubble.tint)
            .maxLines(1)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.bubble.background)
        .borderRadius(7)
      }
    }
    .width(this.bubble.width)
    .height(this.bubble.character ? CHARACTER_PREVIEW_HEIGHT + this.bubble.keyHeight : ACTION_PREVIEW_HEIGHT)
    .padding(this.bubble.character ? 0 : 5)
    .backgroundColor(this.bubble.character ? Color.Transparent : $r('app.color.bg_surface_elevated'))
    .borderRadius(11)
    .position({ x: this.left(), y: this.top() })
    .zIndex(1)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no-hide-descendants')
  }
}

@Component
struct SettingSwitchRow {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop isOn: boolean = false;
  onToggle: (value: boolean) => void = (_value: boolean) => {};

  build() {
    Row({ space: 16 }) {
      Column({ space: 4 }) {
        Text(this.title)
          .fontSize(16)
          .lineHeight(24)
          .fontColor($r('app.color.text_primary'))
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(2)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn: this.isOn })
        .selectedColor($r('app.color.brand_primary'))
        .accessibilityText(this.title)
        .onChange((value: boolean) => {
          this.onToggle(value);
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .constraintSize({ minHeight: 48 })
  }
}

@Component
struct VoiceEngineSegment {
  @Prop label: string = '';
  @Prop selected: boolean = false;
  onSelect: () => void = () => {};

  build() {
    Row({ space: 4 }) {
      if (this.selected) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(13)
          .fontColor([Color.White])
      }
      Text(this.label)
        .fontSize(13)
        .fontColor(this.selected ? Color.White : $r('app.color.text_primary'))
        .maxLines(1)
    }
    .layoutWeight(1)
    .height(34)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(17)
    .backgroundColor(this.selected ? $r('app.color.brand_primary') : $r('app.color.bg_control'))
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
    .accessibilityText(this.label)
    .onClick(() => {
      this.onSelect();
    })
  }
}

@Component
struct CandidateItemRow {
  @Prop index: number = 0;
  @Prop display: string = '';
  @Prop annotation: string = '';
  @Prop selected: boolean = false;
  @Prop inKeyboard: boolean = false;
  @Prop compact: boolean = false;
  @Prop fontFamily: string = SYSTEM_FONT_FAMILY;
  @Consume('keyboardDarkMode') darkMode: boolean;
  onTap: () => void = () => {};

  private color(color: Resource): ResourceColor {
    try {
      const manager = this.getUIContext().getHostContext()?.resourceManager;
      if (manager !== undefined) {
        const config = manager.getOverrideConfiguration();
        config.colorMode = this.darkMode
          ? resourceManager.ColorMode.DARK
          : resourceManager.ColorMode.LIGHT;
        return manager.getOverrideResourceManager(config).getColorSync(color.id);
      }
    } catch (_error) {
      // Fall back to the resource reference when lookup is unavailable.
    }
    return color;
  }

  private textColor(secondary: boolean): ResourceColor {
    if (this.inKeyboard && this.selected) {
      return this.color($r('app.color.text_inverse'));
    }
    return secondary
      ? this.color($r('app.color.text_secondary'))
      : this.color($r('app.color.text_primary'));
  }

  private maxTextLines(): number {
    // The expanded keyboard panel scrolls vertically, so its rows can grow with the text.
    return this.inKeyboard ? 2147483647 : 1;
  }

  build() {
    Row({ space: this.compact ? 4 : 8 }) {
      Text(`${this.index + 1}`)
        .fontSize(this.inKeyboard ? '10vp' : 12)
        .lineHeight(18)
        .fontFamily(this.fontFamily)
        .fontColor(this.textColor(true))
        .width(this.compact ? 14 : 24)
        .textAlign(TextAlign.Center)
      Text(this.display)
        .fontSize(this.inKeyboard ? '16vp' : 20)
        .lineHeight(this.inKeyboard ? 22 : 30)
        .fontFamily(this.fontFamily)
        .fontColor(this.textColor(false))
        .maxLines(this.maxTextLines())
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (this.annotation.length > 0) {
        Text(this.annotation)
          .fontSize('12vp')
          .lineHeight(18)
          .fontFamily(this.fontFamily)
          .fontColor(this.textColor(true))
          .maxLines(this.maxTextLines())
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '48%' })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: this.inKeyboard ? 34 : 40 })
    .padding({
      left: this.compact ? 8 : 16,
      right: this.compact ? 12 : 16,
      top: this.inKeyboard ? 3 : 4,
      bottom: this.inKeyboard ? 3 : 4
    })
    .backgroundColor(this.selected
      ? (this.inKeyboard ? $r('app.color.keyboard_candidate_selected') : $r('app.color.brand_soft'))
      : Color.Transparent)
    .borderRadius(8)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .accessibilityText(`${this.index + 1} ${this.display}${this.annotation}`)
    .onClick(() => {
      this.onTap();
    })
  }
}

@Component
struct ActionButton {
  @Prop label: string = '';
  @Prop isEnabled: boolean = true;
  @Prop danger: boolean = false;
  onTap: () => void = () => {};

  private actionLabelColor(): ResourceColor {
    if (this.danger) {
      return $r('app.color.text_danger');
    }
    if (!this.isEnabled) {
      return $r('app.color.text_disabled');
    }
    return $r('app.color.text_inverse');
  }

  private actionBackgroundColor(): ResourceColor {
    if (!this.isEnabled) {
      return $r('app.color.bg_disabled');
    }
    if (this.danger) {
      return $r('app.color.danger_soft');
    }
    return $r('app.color.brand_primary');
  }

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Text(this.label)
        .fontSize(16)
        .lineHeight(24)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.actionLabelColor())
        .textAlign(TextAlign.Center)
    }
      .width('100%')
      .padding({ left: 24, right: 24, top: 12, bottom: 12 })
      .backgroundColor(this.actionBackgroundColor())
      .linearGradient({
        angle: 90,
        colors: !this.isEnabled
          ? [[$r('app.color.bg_disabled'), 0], [$r('app.color.bg_disabled'), 1]]
          : (this.danger
            ? [[$r('app.color.danger_soft'), 0], [$r('app.color.danger_soft'), 1]]
            : [[$r('app.color.brand_gradient_start'), 0], [$r('app.color.brand_gradient_end'), 1]])
      })
      .borderRadius(24)
      .enabled(this.isEnabled)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
      .accessibilityText(this.label)
      .onClick(() => {
        this.onTap();
      })
  }
}

@Component
struct VoiceWaveBars {
  @Prop level: number = 0;
  @Prop phase: number = 0;
  @Prop active: boolean = false;
  @Prop compact: boolean = false;

  private normalizedLevel(): number {
    return Math.max(0, Math.min(1, this.level));
  }

  private barHeight(index: number): number {
    const minimum = this.compact ? 4 : 6;
    if (!this.active || this.normalizedLevel() < 0.015) {
      return minimum;
    }
    const count = this.compact ? VOICE_WAVE_COMPACT_INDICES.length : VOICE_WAVE_FULL_INDICES.length;
    const center = (count - 1) / 2;
    const distance = Math.abs(index - center) / Math.max(1, center);
    const centerWeight = 1 - distance * 0.52;
    const waveA = 0.5 + 0.5 * Math.sin(this.phase + index * 0.78);
    const waveB = 0.5 + 0.5 * Math.sin(this.phase * 0.63 - index * 0.41 + 1.15);
    const movement = 0.28 + 0.72 * (waveA * 0.64 + waveB * 0.36);
    const energy = Math.max(0, Math.min(1,
      Math.sqrt(this.normalizedLevel()) * centerWeight * movement));
    const maximum = this.compact ? 18 : 24;
    return minimum + (maximum - minimum) * energy;
  }

  private barOpacity(): number {
    if (!this.compact) {
      return 0.96;
    }
    if (!this.active) {
      return 0.36;
    }
    return 0.52 + 0.48 * Math.min(1, this.normalizedLevel() * 2.6);
  }

  private barColor(index: number): string {
    return VOICE_WAVE_SPECTRUM[Math.min(Math.max(index, 0), VOICE_WAVE_SPECTRUM.length - 1)];
  }

  build() {
    Row({ space: this.compact ? 3 : 2.9 }) {
      ForEach(this.compact ? VOICE_WAVE_COMPACT_INDICES : VOICE_WAVE_FULL_INDICES,
        (index: number) => {
          Row()
            .width(3)
            .height(this.barHeight(index))
            .borderRadius(1.5)
            .linearGradient({
              direction: GradientDirection.Bottom,
              colors: this.compact
                ? [['#2968FF', 0], ['#0056FD', 1]]
                : [[this.barColor(index), 0], [this.barColor(index), 1]]
            })
            .opacity(this.barOpacity())
            .animation({ duration: 70, curve: Curve.EaseOut })
        }, (index: number) => index.toString())
    }
    .height(this.compact ? 24 : 28)
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
  }
}

class CandidateListDataSource implements IDataSource {
  private listeners: DataChangeListener[] = [];
  private items: CandidateView[] = [];
  private selected: number = -1;

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): CandidateView {
    return this.items[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) {
      this.listeners.splice(index, 1);
    }
  }

  setItems(items: CandidateView[], selected: number): void {
    if (this.items === items && this.selected === selected) {
      return;
    }
    this.items = items;
    this.selected = selected;
    for (let index = 0; index < this.listeners.length; index++) {
      this.listeners[index].onDataReloaded();
    }
  }

  reload(): void {
    for (let index = 0; index < this.listeners.length; index++) {
      this.listeners[index].onDataReloaded();
    }
  }
}

@Entry
@Component
struct ImePanel {
  @StorageLink('imeSnapshot') @Watch('onCandidateSnapshotChanged') snapshot: SnapshotView = EMPTY_SNAPSHOT;
  @StorageLink(STORAGE_CHINESE) chinese: boolean = true;
  @StorageLink('imeSettings') settings: ImeSettings = cloneSettings(DEFAULT_SETTINGS);
  @StorageLink(STORAGE_KEYBOARD_LAYOUT) keyboardLayout: number = 26;
  @StorageLink(STORAGE_TOOLBAR_SHORTCUT_IDS) toolbarShortcutIds: string[] = DEFAULT_TOOLBAR_SHORTCUT_IDS.slice();
  @StorageLink(STORAGE_TRADITIONAL_INPUT) traditionalInput: TraditionalInputSettings =
    cloneTraditionalInputSettings(DEFAULT_TRADITIONAL_INPUT_SETTINGS);
  @StorageLink(STORAGE_SCHEME_PREPARATION) schemePreparation: SchemePreparationState =
    EMPTY_SCHEME_PREPARATION_STATE;
  @StorageLink('imeModel') @Watch('onModelChanged') model: ModelView = DEFAULT_MODEL_VIEW;
  @StorageLink('imeStatus') status: StatusView = DEFAULT_STATUS_VIEW;
  @StorageLink('imeReady') @Watch('onReadyChanged') ready: boolean = false;
  @StorageLink('imeInitError') initError: string = '';
  @StorageLink('imeSecurityFull') securityFull: boolean = false;
  @StorageLink(STORAGE_FULL_ACCESS_GUIDE_FEATURE) fullAccessFeature: string = '';
  @StorageLink('imePanelView') @Watch('onPanelViewChanged') panelView: string = 'keyboard';
  @StorageProp('imeSchemeName') schemeName: string = DEFAULT_SCHEME_NAME;
  @StorageLink(STORAGE_HAS_PHYSICAL_KEYBOARD) hasPhysicalKeyboard: boolean = false;
  @StorageLink(STORAGE_TEMPORARY_SOFT_KEYBOARD) temporarySoftKeyboard: boolean = false;
  @StorageLink(STORAGE_TEMP_CHARSET) tempCharsetCommonOnly: boolean = false;
  @StorageLink('imeSoftShift') softShift: boolean = false;
  @StorageLink('imeShiftLocked') shiftLocked: boolean = false;
  @StorageLink('imePrivateInput') privateInput: boolean = false;
  @StorageLink(STORAGE_ENTER_ACTION_LABEL) enterActionLabel: string = '';
  @StorageLink(STORAGE_KEYBOARD_INSETS) keyboardInsets: KeyboardPanelInsets = EMPTY_KEYBOARD_INSETS;
  @StorageLink(STORAGE_KEYBOARD_IMMERSIVE) keyboardImmersive: boolean = false;
  @StorageLink(STORAGE_KEYBOARD_DARK) @Watch('onKeyboardDarkChanged') keyboardDark: boolean = false;
  @StorageLink(STORAGE_CLIPBOARD_ITEMS) @Watch('onClipboardItemsChanged') clipboardItems: ClipboardItemView[] = [];
  @StorageLink(STORAGE_PHRASE_ITEMS) @Watch('onPhraseItemsChanged') phraseItems: PhraseItemView[] = [];
  @StorageLink(STORAGE_CLIPBOARD_PERMISSION_GRANTED) @Watch('onClipboardPermissionChanged')
    clipboardPermissionGranted: boolean = false;
  @StorageLink(STORAGE_CLIPBOARD_PERMISSION_REQUESTING) clipboardPermissionRequesting: boolean = false;
  @StorageLink(STORAGE_INPUT_SESSION) @Watch('onInputSessionChanged') inputSession: number = 0;
  @StorageLink(STORAGE_EDITOR_KEYBOARD_REQUEST) @Watch('onEditorKeyboardRequestChanged') editorKeyboardRequest: EditorKeyboardRequest = EMPTY_EDITOR_KEYBOARD_REQUEST;
  @StorageLink(STORAGE_VOICE_TEXT) voiceText: string = '';
  @StorageLink(STORAGE_VOICE_STATE) @Watch('onVoiceStateChanged') voiceState: string = 'idle';
  @StorageLink(STORAGE_VOICE_LEVEL) voiceLevel: number = 0;
  @StorageLink(STORAGE_VOICE_CONTINUOUS) voiceContinuous: boolean = false;
  @StorageLink(STORAGE_VOICE_KEY_SAVED) voiceKeySaved: boolean = false;
  @StorageLink(STORAGE_VOICE_HOTWORDS) voiceHotwords: string[] = [];
  @StorageLink(STORAGE_VOICE_OPEN_KEY_ENTRY) @Watch('onVoiceKeyEntryRequested') voiceKeyEntryRequest: number = 0;
  @StorageLink(STORAGE_FLOATING_CANDIDATES_EXPANDED) floatingCandidatesExpanded: boolean = false;
  @StorageLink(STORAGE_FLOATING_TOOL_REQUEST) @Watch('onFloatingToolRequestChanged')
    floatingToolRequest: FloatingToolRequest = EMPTY_FLOATING_TOOL_REQUEST;
  @StorageLink(STORAGE_CANDIDATE_FONT_FAMILY) candidateFontFamily: string = SYSTEM_FONT_FAMILY;

  @State symbolMode: boolean = false;
  @State numberMode: boolean = false;
  @State symbolPanelMode: boolean = false;
  @State symbolPanelLocked: boolean = false;
  @State symbolPanelCanPageUp: boolean = false;
  @State symbolPanelCanPageDown: boolean = false;
  @State symbolPanelCategoryIndex: number = 0;
  @State nineKeyQuickSymbolsVisible: boolean = false;
  @State symbolRecommendationsVisible: boolean = false;
  @State clipboardPanelVisible: boolean = false;
  @State candidatesExpanded: boolean = false;
  @State emojiPanelVisible: boolean = false;
  @State kaomojiMode: boolean = false;
  @State emojiCategoryIndex: number = 0;
  @State recentEmoji: string[] = [];
  @State recentKaomoji: string[] = [];
  @State clipboardTab: number = 0;
  @State clipboardMenuVisible: boolean = false;
  @State clipboardCandidateId: string = '';
  @State phraseCandidates: PhraseItemView[] = [];
  @State confirmClearClipboard: boolean = false;
  @State phraseManageVisible: boolean = false;
  @State phraseEditorVisible: boolean = false;
  @State phraseEditorId: string = '';
  @State phraseEditorText: string = '';
  @State modelJustReady: boolean = false;
  @State modelCheckScale: number = 0.4;
  private lastModelState: string = '';
  private modelReadyTimer: number = -1;
  @State phraseEditorCode: string = '';
  @State phraseEditorField: string = '';
  @State phraseEditorError: string = '';
  @State panelNotice: string = '';
  @State schemeSwitchNotice: string = '';
  @State commentDragGroup: string = '';
  @State commentDragIndex: number = -1;
  @State commentDragTargetIndex: number = -1;
  @State commentDragOffsetY: number = 0;
  @State commentDragSettling: boolean = false;
  private commentTouchGroup: string = '';
  private commentTouchIndex: number = -1;
  private commentTouchStartY: number = 0;
  private commentTouchPressed: boolean = false;
  private commentLongPressTimer: number = -1;
  @State toolbarDraftIds: string[] = [];
  @State toolbarDragIndex: number = -1;
  @State toolbarDragTargetIndex: number = -1;
  @State toolbarDragOffsetX: number = 0;
  @State toolbarDragSettling: boolean = false;
  private toolbarCustomizeViewportWidth: number = 0;
  private toolbarCustomizeViewportLeft: number = 0;
  private toolbarCustomizeScrollOffsetX: number = 0;
  private toolbarAutoScrollTimer: number = -1;
  private toolbarAutoScrollDirection: number = 0;
  private toolbarAutoScrollStep: number = 0;
  private toolbarDragGestureOffsetX: number = 0;
  private toolbarDragScrollCompensationX: number = 0;
  @State confirmRemove: boolean = false;
  @State confirmClearLearning: boolean = false;
  @State learningNotice: string = '';
  @State keyboardArea: Area | null = null;
  @State updateGuideArrowArea: Area | null = null;
  @State voiceKeyDraft: string = '';
  @State voiceKeyMessage: string = '';
  @State voiceKeyEditing: boolean = false;
  @State voiceKeySaving: boolean = false;
  @State voiceKeyFeedbackKind: string = '';
  @State voiceKeyFeedbackDetail: string = '';
  @State voiceKeyFeedbackExpanded: boolean = false;
  @State voiceKeyFeedbackIconScale: number = 0.35;
  @State voiceKeyGuideVisible: boolean = false;
  @State voiceHotwordsDraft: string = '';
  @State voiceHotwordsMessage: string = '';
  @State voiceHotwordsEditing: boolean = false;
  @State voiceHotwordsSaving: boolean = false;
  @State voiceWavePhase: number = 0;
  @State voiceGestureAction: string = VOICE_ACTION_NONE;
  @State letterSelectionVisible: boolean = false;
  @State letterSelectionGroup: string = '';
  @State letterSelectionIndex: number = 0;
  private letterSelectionStartX: number = 0;
  private letterSelectionStartY: number = 0;
  @State swipeFeedbackActive: boolean = false;
  @State swipeFeedbackText: string = '';
  @State swipeFeedbackArrowLit: boolean = true;
  @Provide('keyboardGestureBubble') gestureBubble: KeyGestureBubble | null = null;
  @Provide('keyboardDarkMode') keyboardDarkMode: boolean = false;
  @Provide('keyboardKeyContentHidden') keyContentHidden: boolean = false;
  private readonly candidateScroller: Scroller = new Scroller();
  private readonly candidateListSource: CandidateListDataSource = new CandidateListDataSource();
  private readonly expandedCandidateScroller: Scroller = new Scroller();
  private readonly settingsScroller: Scroller = new Scroller();
  private readonly toolbarCustomizeScroller: Scroller = new Scroller();
  private readonly emojiGridScroller: Scroller = new Scroller();
  private readonly kaomojiGridScroller: Scroller = new Scroller();
  private readonly emojiCategoryScroller: Scroller = new Scroller();
  private emojiPreferences?: preferences.Preferences;
  private readonly symbolPanelGridScroller: Scroller = new Scroller();
  private symbolPanelGridHeight: number = 0;
  private symbolPanelContentHeight: number = 0;
  private readonly symbolPanelCategoryScroller: Scroller = new Scroller();
  private symbolPanelOrigin: SymbolPanelOrigin = 'letters';
  private readonly symbolPanelRowsCache: Map<number, string[][]> = new Map<number, string[][]>();
  private candidateSwipeStart?: CandidateSwipeStart;
  private candidatePageGestureHandled: boolean = false;
  private sentenceLimitNotified: boolean = false;
  private annotationCacheMode: number = -1;
  private annotationCacheSettings: ImeSettings | null = null;
  private readonly annotationCache: Map<string, string> = new Map<string, string>();
  private phraseCodeIndexSource: PhraseItemView[] | null = null;
  private phraseCodeIndex: Map<string, PhraseItemView[]> = new Map<string, PhraseItemView[]>();
  private panelCursorTouchStartX: number = 0;
  private panelCursorTouchStartY: number = 0;
  private panelCursorTouchStartTime: number = 0;
  private panelCursorLastStepX: number = 0;
  private panelCursorSwipeActive: boolean = false;
  private swipeFeedbackBlinkTimer: number = -1;
  private settingsScrollOffset: number = 0;
  private settingsScrollRestoreOffset: number = -1;
  private previousPanelView: string = 'keyboard';
  private settingsToolReturn: boolean = false;
  private emojiFromFloatingToolbar: boolean = false;
  private clipboardFromFloatingToolbar: boolean = false;
  private panelNoticeTimer: number = -1;
  private voiceWaveTimer: number = -1;
  private voiceKeyFeedbackIconTimer: number = -1;
  private voiceKeyFeedbackExpandTimer: number = -1;
  private voiceKeyFeedbackDismissTimer: number = -1;
  private voiceKeyReturnToKeyboard: boolean = false;
  private skinFiles: Set<string> = new Set<string>();
  private darkModeListener?: mediaquery.MediaQueryListener;
  private readonly onDarkModeChanged = (result: mediaquery.MediaQueryResult): void => {
    this.applySystemDarkMode(result.matches);
  };

  onKeyboardDarkChanged(): void {
    this.keyboardDarkMode = this.keyboardDark;
    this.applyResourceColorMode(this.keyboardDarkMode);
    this.candidateListSource.reload();
  }

  private applyResourceColorMode(dark: boolean): void {
    try {
      const manager = this.getUIContext().getHostContext()?.resourceManager;
      if (manager !== undefined) {
        const config = manager.getOverrideConfiguration();
        config.colorMode = dark ? resourceManager.ColorMode.DARK : resourceManager.ColorMode.LIGHT;
        manager.updateOverrideConfiguration(config);
      }
    } catch (error) {
      hilog.warn(0x0001, 'TigerPanel', 'update resource color mode failed: %{public}s',
        (error as Error).message);
    }
  }

  private applySystemDarkMode(dark: boolean): void {
    this.keyboardDarkMode = dark;
    const controller = this.controller();
    if (controller !== null) {
      controller.updateKeyboardColorMode(dark);
      this.keyboardDarkMode = controller.keyboardDarkActive();
    }
    this.applyResourceColorMode(this.keyboardDarkMode);
  }

  aboutToAppear(): void {
    this.previousPanelView = this.panelView;
    this.lastModelState = this.model.state;
    this.refreshPhraseCandidates();
    this.presentClipboardCandidateIfNeeded();
    this.applyEditorKeyboardRequest();
    const listener = this.getUIContext().getMediaQuery().matchMediaSync('(dark-mode: true)');
    this.applySystemDarkMode(listener.matches);
    listener.on('change', this.onDarkModeChanged);
    this.darkModeListener = listener;
    if (this.voiceState === 'recording') {
      this.startVoiceWaveTimer();
    }

    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    try {
      const files = context.resourceManager.getRawFileListSync(SKIN_DIRECTORY);
      this.skinFiles = new Set<string>(files.map((name: string) => name.substring(name.lastIndexOf('/') + 1)));
    } catch (_error) {
      // The optional ZIP override is absent. Use the built-in theme.
      this.skinFiles.clear();
    }
  }

  aboutToDisappear(): void {
    if (this.voiceContinuous) {
      this.controller()?.stopVoice();
    }
    this.controller()?.setLocalTextTarget(null);
    this.darkModeListener?.off('change', this.onDarkModeChanged);
    this.darkModeListener = undefined;
    if (this.panelNoticeTimer >= 0) {
      clearTimeout(this.panelNoticeTimer);
      this.panelNoticeTimer = -1;
    }
    this.cancelVoiceKeyFeedback();
    this.cancelModelReadyAnimation();
    this.stopVoiceWaveTimer();
    this.stopSwipeFeedback();
    this.resetCommentDrag();
  }

  onVoiceStateChanged(): void {
    if (this.voiceState !== 'idle') {
      this.clearActiveClipboardCandidate();
    } else {
      this.presentClipboardCandidateIfNeeded();
    }
    if (this.voiceState === 'recording') {
      this.startVoiceWaveTimer();
    } else {
      this.stopVoiceWaveTimer();
      this.voiceWavePhase = 0;
      if (this.voiceState !== 'connecting') {
        this.voiceGestureAction = VOICE_ACTION_NONE;
      }
    }
  }

  private startVoiceWaveTimer(): void {
    if (this.voiceWaveTimer >= 0) {
      return;
    }
    this.voiceWaveTimer = setInterval(() => {
      if (this.voiceState !== 'recording') {
        this.stopVoiceWaveTimer();
        return;
      }
      const next = this.voiceWavePhase + 0.38;
      this.voiceWavePhase = next >= 6.2831853 ? next - 6.2831853 : next;
    }, 55);
  }

  private stopVoiceWaveTimer(): void {
    if (this.voiceWaveTimer >= 0) {
      clearInterval(this.voiceWaveTimer);
      this.voiceWaveTimer = -1;
    }
  }

  private isVoiceCaptureState(): boolean {
    return this.voiceState === 'connecting' || this.voiceState === 'recording' ||
      this.voiceState === 'finishing';
  }

  private startSwipeFeedback(text: string): void {
    if (this.snapshot.raw.length > 0) {
      this.stopSwipeFeedback();
      return;
    }
    if (this.swipeFeedbackActive && this.swipeFeedbackText === text) {
      return;
    }
    if (this.swipeFeedbackBlinkTimer >= 0) {
      clearInterval(this.swipeFeedbackBlinkTimer);
      this.swipeFeedbackBlinkTimer = -1;
    }
    this.swipeFeedbackText = text;
    this.swipeFeedbackActive = true;
    this.keyContentHidden = true;
    this.swipeFeedbackArrowLit = true;
    this.swipeFeedbackBlinkTimer = setInterval(() => {
      this.swipeFeedbackArrowLit = !this.swipeFeedbackArrowLit;
    }, 450);
  }

  private stopSwipeFeedback(): void {
    if (this.swipeFeedbackBlinkTimer >= 0) {
      clearInterval(this.swipeFeedbackBlinkTimer);
      this.swipeFeedbackBlinkTimer = -1;
    }
    if (this.swipeFeedbackActive) {
      this.swipeFeedbackActive = false;
    }
    if (this.keyContentHidden) {
      this.keyContentHidden = false;
    }
    this.swipeFeedbackText = '';
    this.swipeFeedbackArrowLit = true;
  }

  private handlePanelCursorTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.stopSwipeFeedback();
      if (event.touches.length === 0) {
        return;
      }
      this.panelCursorTouchStartX = event.touches[0].x;
      this.panelCursorTouchStartY = event.touches[0].y;
      this.panelCursorTouchStartTime = Date.now();
      this.panelCursorLastStepX = this.panelCursorTouchStartX;
      this.panelCursorSwipeActive = false;
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.stopSwipeFeedback();
      this.panelCursorSwipeActive = false;
      return;
    }
    if (event.type !== TouchType.Move || event.touches.length === 0) {
      return;
    }
    const x = event.touches[0].x;
    if (this.panelCursorSwipeActive) {
      while (Math.abs(x - this.panelCursorLastStepX) >= HORIZONTAL_SWIPE_STEP) {
        const direction = x > this.panelCursorLastStepX ? 1 : -1;
        this.panelCursorLastStepX += direction * HORIZONTAL_SWIPE_STEP;
        this.controller()?.moveCursor(direction, true);
        triggerKeyHaptic();
      }
      return;
    }
    if (this.voiceContinuous || this.isVoiceCaptureState() ||
      Date.now() - this.panelCursorTouchStartTime >= KEY_LONG_PRESS_PREVIEW_MS) {
      return;
    }
    const deltaX = x - this.panelCursorTouchStartX;
    const deltaY = event.touches[0].y - this.panelCursorTouchStartY;
    if (!startsCursorSwipe(deltaX, deltaY)) {
      return;
    }
    this.panelCursorSwipeActive = true;
    this.startSwipeFeedback('滑动移动光标');
    const direction = deltaX > 0 ? 1 : -1;
    this.panelCursorLastStepX = x;
    this.controller()?.moveCursor(direction, true);
    triggerKeyHaptic();
  }

  private voiceOverlayHeight(): number {
    const height = Number(this.keyboardArea?.height ?? 0);
    return Math.max(0, height);
  }

  private voicePanelWidth(): number {
    return Math.max(0, Number(this.keyboardArea?.width ?? 0));
  }

  private voicePanelHeight(): number {
    return Math.max(0, Number(this.keyboardArea?.height ?? 0));
  }

  private voicePillGap(): number {
    return this.voiceContinuousWidth() + 2 * VOICE_CONTINUOUS_SIDE_GAP;
  }

  private voiceContinuousWidth(): number {
    return Math.min(VOICE_CONTINUOUS_MAX_WIDTH, this.voicePanelWidth() * 0.36);
  }

  private voicePillHeight(action: string): number {
    const preferredHeight = Math.max(VOICE_PILL_MIN_HEIGHT,
      Math.min(VOICE_PILL_MAX_HEIGHT, Math.round(this.voicePanelHeight() * VOICE_PILL_HEIGHT_RATIO)));
    if (action === VOICE_ACTION_CONTINUE) {
      return Math.min(preferredHeight, this.voiceContinuousWidth() * 0.65);
    }
    return Math.min(preferredHeight, this.voicePillBaseWidth());
  }

  private voicePillActiveHeight(action: string): number {
    const height = this.voicePillHeight(action);
    return this.voiceGestureAction === action
      ? Math.round(height * VOICE_PILL_ACTIVE_SCALE) : height;
  }

  private voicePillWidth(action: string): number {
    if (action === VOICE_ACTION_CONTINUE) {
      return this.voiceContinuousWidth();
    }
    const baseWidth = this.voicePillBaseWidth();
    if (this.voiceGestureAction !== action) {
      return Math.round(baseWidth);
    }
    return Math.round(baseWidth + this.voicePillActiveHeight(action) - this.voicePillHeight(action));
  }

  private voicePillPathWidth(action: string): number {
    return action === VOICE_ACTION_CONTINUE
      ? this.voicePillWidth(action) : this.voicePillWidth(action) + this.voicePillActiveHeight(action);
  }

  private voicePillPathLeft(action: string): number {
    return action === VOICE_ACTION_CANCEL ? -this.voicePillActiveHeight(action) : 0;
  }

  private voicePillCurveY(panelX: number, action: string): number {
    const center = this.voicePillCenterX(action);
    return this.voicePillActiveHeight(action) / 2 + this.voiceArcY(panelX) - this.voiceArcY(center);
  }

  private voicePillPathHeight(action: string): number {
    const pathLeft = this.voicePillLeft(action) + this.voicePillPathLeft(action);
    const bottom = Math.max(this.voicePillCurveY(pathLeft, action),
      this.voicePillCurveY(pathLeft + this.voicePillPathWidth(action), action));
    return Math.ceil(bottom + this.voicePillActiveHeight(action) / 2 + this.voiceArcRise());
  }

  private voicePillPath(action: string): string {
    const ui = this.getUIContext();
    const pathLeft = this.voicePillLeft(action) + this.voicePillPathLeft(action);
    const radius = this.voicePillActiveHeight(action) / 2;
    const halfSpan = this.voicePillPathWidth(action) / 2 - radius;
    const startX = pathLeft + radius;
    const startY = this.voicePillCurveY(startX, action) + this.voiceArcRise();
    const controlY = startY + this.voiceArcSlope(startX) * halfSpan;
    const endY = this.voicePillCurveY(startX + 2 * halfSpan, action) + this.voiceArcRise();
    return `M${ui.vp2px(radius).toFixed(1)},${ui.vp2px(startY).toFixed(1)} ` +
      `Q${ui.vp2px(radius + halfSpan).toFixed(1)},${ui.vp2px(controlY).toFixed(1)} ` +
      `${ui.vp2px(radius + 2 * halfSpan).toFixed(1)},${ui.vp2px(endY).toFixed(1)}`;
  }

  private voicePillBaseWidth(): number {
    const halfSpan = (this.voicePanelWidth() - this.voicePillGap()) / 2;
    return Math.max(1, Math.floor(halfSpan));
  }

  private voicePillCenterX(action: string): number {
    const center = this.voicePanelWidth() / 2;
    if (action === VOICE_ACTION_CONTINUE) {
      return center;
    }
    const offset = this.voicePillGap() / 2 + this.voicePillBaseWidth() / 2;
    return center + (action === VOICE_ACTION_NEWLINE ? offset : -offset);
  }

  private voicePillCenterY(panelX: number): number {
    return this.voicePanelHeight() * 0.557 + this.voiceArcY(panelX) -
      this.voiceArcY(this.voicePillCenterX(VOICE_ACTION_CANCEL));
  }

  private voicePillLeft(action: string): number {
    return this.voicePillCenterX(action) - this.voicePillWidth(action) / 2;
  }

  private voicePillTop(action: string): number {
    return this.voicePillCenterY(this.voicePillCenterX(action)) - this.voicePillActiveHeight(action) / 2;
  }

  private voiceArcRise(): number {
    return Math.max(1, Math.round(this.voicePanelHeight() * 0.09));
  }

  private voiceArcY(panelX: number): number {
    const offset = 2 * panelX / Math.max(1, this.voicePanelWidth()) - 1;
    return this.voiceArcRise() * offset * offset;
  }

  private voiceArcSlope(panelX: number): number {
    const width = Math.max(1, this.voicePanelWidth());
    return 4 * this.voiceArcRise() * (2 * panelX / width - 1) / width;
  }

  private voiceWaveTop(): number {
    return Math.round(this.voicePanelHeight() * 0.229 - 14);
  }

  private voiceGlowDiameter(): number {
    return Math.round(this.voicePanelWidth() * 0.72);
  }

  private voiceGlowScaleX(): number {
    return 1.36;
  }

  private voiceGlowScaleY(): number {
    const width = this.voicePanelWidth();
    if (width <= 0) {
      return 0.74;
    }
    return Math.max(0.08, Math.min(1, 0.86 * this.voicePanelHeight() / width));
  }

  private voiceGlowLeft(): number {
    return Math.round((this.voicePanelWidth() - this.voiceGlowDiameter()) / 2);
  }

  private voiceGlowTop(): number {
    return Math.round(this.voicePanelHeight() * 0.55 - this.voiceGlowDiameter() / 2);
  }

  private voiceDomeTop(): number {
    return Math.round(this.voicePanelHeight() * 0.69);
  }

  private voiceDomeHeight(): number {
    return Math.max(1, Math.round(this.voicePanelHeight() - this.voiceDomeTop()));
  }

  private voiceDomePath(): string {
    const ui = this.getUIContext();
    const widthPx = ui.vp2px(this.voicePanelWidth());
    const heightPx = ui.vp2px(this.voiceDomeHeight());
    const risePx = ui.vp2px(this.voiceArcRise());
    return `M0,${risePx.toFixed(1)} Q${(widthPx / 2).toFixed(1)},${(-risePx).toFixed(1)} ` +
      `${widthPx.toFixed(1)},${risePx.toFixed(1)} ` +
      `L${widthPx.toFixed(1)},${heightPx.toFixed(1)} L0,${heightPx.toFixed(1)} Z`;
  }

  private voiceFooterTop(): number {
    return Math.round(this.voicePanelHeight() * 0.774 - VOICE_FOOTER_HEIGHT / 2);
  }

  private voiceTranscriptTop(): number {
    return Math.max(8, this.voiceWaveTop() - 8 - VOICE_TRANSCRIPT_HEIGHT);
  }

  private voiceFooterText(): string {
    if (this.voiceState === 'connecting') {
      return '正在连接…';
    }
    if (this.voiceState === 'finishing') {
      return '正在完成识别…';
    }
    if (this.voiceContinuous) {
      return '正在持续识别';
    }
    return '松手结束';
  }

  private voiceHintText(action: string): string {
    if (action === VOICE_ACTION_CONTINUE) {
      return '松手还能接着输入';
    }
    return action === VOICE_ACTION_CANCEL ? '松手 取消输入' : '松手 一键换行';
  }

  private voiceActionFontSize(action: string, hint: boolean): number {
    if (hint) {
      return 12;
    }
    const fontSize = this.voiceGestureAction === action ? 18 : 16;
    if (action === VOICE_ACTION_CONTINUE) {
      const fittedSize = Math.floor(this.voiceContinuousWidth() / 4) - 2;
      return Math.max(1, Math.min(fontSize, fittedSize));
    }
    return fontSize;
  }

  private voiceActionGlyphs(text: string, action: string, hint: boolean): VoiceActionGlyph[] {
    const fontSize = this.voiceActionFontSize(action, hint);
    const glyphWidth = fontSize + 2;
    const halfLineHeight = (fontSize + VOICE_ACTION_LINE_PADDING) / 2;
    const words = text.split(' ');
    const textWidth = words.join('').length * glyphWidth + (words.length - 1) * VOICE_ACTION_TEXT_SPACE;
    const pillWidth = this.voicePillWidth(action);
    const radius = this.voicePillActiveHeight(action) / 2;
    const pillLeft = this.voicePillLeft(action);
    const normalOffset = hint ? radius + VOICE_HINT_GAP + halfLineHeight : 0;
    let centerX = (pillWidth - textWidth + glyphWidth) / 2;
    const glyphs: VoiceActionGlyph[] = [];
    for (const word of words) {
      for (const character of word) {
        const panelX = pillLeft + centerX;
        const centerY = this.voicePillCurveY(panelX, action);
        const tangent = Math.atan(this.voiceArcSlope(panelX));
        const left = centerX + normalOffset * Math.sin(tangent) - glyphWidth / 2;
        const top = centerY - normalOffset * Math.cos(tangent) - halfLineHeight;
        const angle = tangent * 180 / Math.PI;
        glyphs.push({ text: character, left: left, top: top, angle: angle });
        centerX += glyphWidth;
      }
      centerX += VOICE_ACTION_TEXT_SPACE;
    }
    return glyphs;
  }

  private voiceHintColor(): Resource {
    return this.voiceGestureAction === VOICE_ACTION_CANCEL
      ? $r('app.color.voice_cancel_accent') : $r('app.color.voice_hint_text');
  }

  private voicePillTextColor(action: string): Resource {
    if (this.voiceGestureAction !== action) {
      return $r('app.color.text_primary');
    }
    return action === VOICE_ACTION_CANCEL
      ? $r('app.color.voice_cancel_accent') : $r('app.color.text_primary');
  }

  private voiceActionHitAt(relX: number, relY: number, action: string): boolean {
    const centerX = this.voicePillCenterX(action);
    const centerY = this.voicePillCenterY(relX);
    const halfWidth = action === VOICE_ACTION_CONTINUE ? this.voiceContinuousWidth() / 2
      : this.voicePillBaseWidth() / 2 + VOICE_PILL_HIT_PADDING;
    const halfHeight = this.voicePillHeight(action) / 2 + VOICE_PILL_HIT_PADDING;
    return Math.abs(relX - centerX) <= halfWidth && Math.abs(relY - centerY) <= halfHeight;
  }

  private voiceGestureActionAt(windowX: number, windowY: number): string {
    const area = this.keyboardArea;
    if (area === null ||
      (this.voiceState !== 'connecting' && this.voiceState !== 'recording')) {
      return VOICE_ACTION_NONE;
    }
    const width = Number(area.width);
    const height = Number(area.height);
    if (width <= 0 || height <= 0) {
      return VOICE_ACTION_NONE;
    }
    const relX = windowX - Number(area.globalPosition.x);
    const relY = windowY - Number(area.globalPosition.y);
    if (relX < 0 || relX > width || relY < 0 || relY > height) {
      return VOICE_ACTION_NONE;
    }
    if (this.voiceActionHitAt(relX, relY, VOICE_ACTION_CONTINUE)) {
      return VOICE_ACTION_CONTINUE;
    }
    if (this.voiceActionHitAt(relX, relY, VOICE_ACTION_CANCEL)) {
      return VOICE_ACTION_CANCEL;
    }
    if (this.voiceActionHitAt(relX, relY, VOICE_ACTION_NEWLINE)) {
      return VOICE_ACTION_NEWLINE;
    }
    return VOICE_ACTION_NONE;
  }

  private beginVoiceGesture(): void {
    this.voiceGestureAction = VOICE_ACTION_NONE;
    this.controller()?.startVoice();
  }

  private updateVoiceGesture(windowX: number, windowY: number): void {
    const action = this.voiceGestureActionAt(windowX, windowY);
    if (action === this.voiceGestureAction) {
      return;
    }
    this.voiceGestureAction = action;
    if (action !== VOICE_ACTION_NONE) {
      triggerKeyHaptic();
    }
  }

  private finishVoiceGesture(windowX: number, windowY: number): void {
    const action = this.voiceGestureActionAt(windowX, windowY);
    this.voiceGestureAction = VOICE_ACTION_NONE;
    if (action === VOICE_ACTION_CONTINUE && this.controller()?.keepVoiceRecording()) {
      return;
    }
    this.finishVoiceAction(action);
  }

  private finishVoiceAction(action: string): void {
    const controller = this.controller();
    if (controller === null) {
      return;
    }
    if (action === VOICE_ACTION_CANCEL) {
      controller.cancelVoice(false);
    } else if (action === VOICE_ACTION_NEWLINE) {
      controller.stopVoice(true);
    } else {
      controller.stopVoice();
    }
  }

  private cancelVoiceGesture(): void {
    this.voiceGestureAction = VOICE_ACTION_NONE;
    if (!this.voiceContinuous) {
      this.controller()?.cancelVoice();
    }
  }

  onBackPress(): boolean {
    if (this.nineKeyQuickSymbolsVisible) {
      this.nineKeyQuickSymbolsVisible = false;
      return true;
    }
    if (this.voiceContinuous) {
      this.finishVoiceAction(VOICE_ACTION_NONE);
      return true;
    }
    if (this.voiceKeyGuideVisible) {
      this.voiceKeyGuideVisible = false;
      return true;
    }
    if (this.voiceKeyEditing) {
      this.goBack();
      return true;
    }
    if (this.voiceHotwordsEditing) {
      this.goBack();
      return true;
    }
    if (this.emojiPanelVisible) {
      this.closeEmojiPanel(true);
      return true;
    }
    if (this.clipboardPanelVisible) {
      this.closeClipboardPanel(true);
      return true;
    }
    if (this.isManagementView()) {
      return this.controller()?.backPanelView() ?? false;
    }
    if (this.floatingCandidatesExpanded) {
      this.setFloatingCandidatesExpanded(false);
      return true;
    }
    if (!this.clipboardPanelVisible && !this.emojiPanelVisible &&
      !this.symbolMode && !this.symbolPanelMode && !this.numberMode) {
      if (this.temporarySoftKeyboard && this.hasPhysicalKeyboard) {
        return this.controller()?.backPanelView() ?? false;
      }
      return false;
    }
    this.leaveSymbolKeyboard();
    return true;
  }

  onEditorKeyboardRequestChanged(): void {
    this.applyEditorKeyboardRequest();
  }

  private applyEditorKeyboardRequest(): void {
    if (this.editorKeyboardRequest.sequence <= 0) {
      return;
    }
    const kind = this.editorKeyboardRequest.kind;
    this.symbolPanelMode = false;
    if (kind === 'number') {
      this.symbolPanelOrigin = 'numbers';
      this.symbolMode = false;
      this.numberMode = true;
      this.symbolRecommendationsVisible = false;
    } else if (kind === 'symbols') {
      this.symbolPanelOrigin = 'symbols';
      this.symbolMode = true;
      this.numberMode = false;
      this.symbolRecommendationsVisible = true;
    } else {
      this.symbolPanelOrigin = 'letters';
      this.symbolMode = false;
      this.numberMode = false;
      this.symbolRecommendationsVisible = false;
    }
  }

  onInputSessionChanged(): void {
    this.nineKeyQuickSymbolsVisible = false;
    this.cancelVoiceKeyFeedback();
    this.voiceKeyEditing = false;
    this.voiceKeyReturnToKeyboard = false;
    this.voiceKeyGuideVisible = false;
    this.voiceHotwordsEditing = false;
    this.voiceHotwordsDraft = '';
    this.voiceHotwordsMessage = '';
    this.clearActiveClipboardCandidate();
    this.setFloatingCandidatesExpanded(false);
    this.settingsToolReturn = false;
    this.emojiPanelVisible = false;
    this.emojiFromFloatingToolbar = false;
    this.clipboardFromFloatingToolbar = false;
    this.resetToolbarDrag();
    if (this.phraseEditorVisible || this.phraseEditorField.length > 0) {
      this.resetPhraseEditor();
    }
    this.presentClipboardCandidateIfNeeded();
  }

  onPanelViewChanged(): void {
    this.nineKeyQuickSymbolsVisible = false;
    if (this.panelView === 'fullAccessGuide') {
      if (this.phraseEditorVisible || this.phraseEditorField.length > 0) {
        this.resetPhraseEditor();
      }
      this.clipboardPanelVisible = false;
      this.clipboardMenuVisible = false;
      this.confirmClearClipboard = false;
      this.phraseManageVisible = false;
      this.emojiPanelVisible = false;
      this.emojiFromFloatingToolbar = false;
      this.clipboardFromFloatingToolbar = false;
      this.settingsToolReturn = false;
    }
    const leavingToolbarCustomization = this.previousPanelView === 'settingsToolbar' &&
      this.panelView !== 'settingsToolbar';
    const returningToSettings = this.panelView === 'settings' &&
      this.isSettingsDetailView(this.previousPanelView);
    this.previousPanelView = this.panelView;
    if (leavingToolbarCustomization) {
      this.resetToolbarDrag();
      this.toolbarDraftIds = normalizeToolbarShortcutIds(this.toolbarShortcutIds);
    }
    if (returningToSettings && this.settingsScrollOffset > 0) {
      this.settingsScrollRestoreOffset = this.settingsScrollOffset;
    }
    if (!this.isManagementView()) {
      this.presentClipboardCandidateIfNeeded();
    }
  }

  onReadyChanged(): void {
    if (this.ready) {
      this.presentClipboardCandidateIfNeeded();
    }
  }

  onClipboardItemsChanged(): void {
    const item = this.latestClipboardItem();
    if (this.clipboardCandidateId.length > 0 &&
      (item === null || item.id !== this.clipboardCandidateId)) {
      this.clipboardCandidateId = '';
    }
    this.presentClipboardCandidateIfNeeded();
  }

  onClipboardPermissionChanged(): void {
    if (!this.clipboardPermissionGranted) {
      this.clearActiveClipboardCandidate();
    } else {
      this.presentClipboardCandidateIfNeeded();
    }
  }

  private restoreSettingsScroll(): void {
    const offset = this.settingsScrollRestoreOffset;
    if (offset <= 0 || this.panelView !== 'settings') {
      return;
    }
    this.settingsScrollRestoreOffset = -1;
    setTimeout(() => {
      if (this.panelView === 'settings') {
        this.settingsScroller.scrollTo({ xOffset: 0, yOffset: offset });
      }
    }, 0);
  }

  onVoiceKeyEntryRequested(): void {
    if (resolveVoiceEngine(this.settings.voiceEngine, this.voiceKeySaved) === 'xiaoyi') {
      return;
    }
    if (!this.voiceKeyEditing && !this.voiceKeySaving && !this.voiceHotwordsEditing) {
      this.beginVoiceKeyEntry(true);
    }
  }

  onCandidateSnapshotChanged(): void {
    const atLimit = this.isSentenceMode() && this.snapshot.raw.length >= 128;
    if (atLimit && !this.sentenceLimitNotified) {
      this.showToast('编码已达 128 码，请选词上屏或退格后继续');
    }
    this.sentenceLimitNotified = atLimit;
    if (this.nineKeyQuickSymbolsVisible) {
      this.nineKeyQuickSymbolsVisible = false;
    }
    this.candidateListSource.setItems(this.snapshot.allCandidates, this.snapshot.selectedCandidate);
    this.refreshPhraseCandidates();
    const controller = this.controller();
    if (controller !== null) {
      controller.completeCandidateDisplay(
        this.snapshot.raw.length,
        this.snapshot.allCandidates.length,
        this.snapshot.version
      );
    }
    if (this.snapshot.raw.length > 0 || this.hasCandidateContent()) {
      this.clearActiveClipboardCandidate();
    }
    if (!this.hasCandidateContent()) {
      this.setFloatingCandidatesExpanded(false);
    }
    if (this.snapshot.raw.length === 0 && !this.hasCandidateContent()) {
      this.presentClipboardCandidateIfNeeded();
    }
  }

  onPhraseItemsChanged(): void {
    this.phraseCodeIndexSource = null;
    this.refreshPhraseCandidates();
  }

  onFloatingToolRequestChanged(): void {
    const action = this.floatingToolRequest.action;
    if (action === 'symbols') {
      this.openEntry('symbols');
    } else if (action === 'numbers') {
      this.openEntry('numbers');
    } else if (action === 'emoji') {
      this.openEntry('emoji', true);
    } else if (action === 'clipboard') {
      this.openEntry('clipboard', true);
    }
  }

  private skinPath(asset: string): string {
    const name = `${this.keyboardDarkMode ? 'dark' : 'base'}_${asset}.png`;
    return this.skinFiles.has(name) ? `${SKIN_DIRECTORY}/${name}` : '';
  }

  private keyboardBackground(): Resource | undefined {
    const path = this.skinPath('background');
    return path.length > 0 ? $rawfile(path) : undefined;
  }

  private keyboardColor(color: Resource): ResourceColor {
    try {
      const manager = this.getUIContext().getHostContext()?.resourceManager;
      if (manager !== undefined) {
        const config = manager.getOverrideConfiguration();
        config.colorMode = this.keyboardDarkMode
          ? resourceManager.ColorMode.DARK
          : resourceManager.ColorMode.LIGHT;
        return manager.getOverrideResourceManager(config).getColorSync(color.id);
      }
    } catch (_error) {
      // Fall back to the resource reference when lookup is unavailable.
    }
    return color;
  }

  private controller(): ImeController | null {
    return getImeController();
  }

  private isManagementView(): boolean {
    return this.panelView === 'settings' || this.panelView === 'fullAccessGuide' ||
      this.isSettingsDetailView(this.panelView);
  }

  private isSettingsDetailView(view: string): boolean {
    return view === 'model' || view === 'learning' || view === 'settingsScheme' ||
      view === 'settingsCandidate' || view === 'settingsBehavior' ||
      view === 'settingsKeys' || view === 'settingsLayout' || view === 'settingsVoice' ||
      view === 'settingsTraditional' || view === 'settingsSentence' ||
      view === 'settingsComments' || view === 'settingsToolbar';
  }

  private isCandidateWindowActive(): boolean {
    return this.hasPhysicalKeyboard && !this.temporarySoftKeyboard && this.panelView === 'candidate';
  }

  private setFloatingCandidatesExpanded(expanded: boolean): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.setCandidatePanelExpanded(expanded);
    } else {
      this.floatingCandidatesExpanded = expanded;
    }
    if (expanded) {
      this.expandedCandidateScroller.scrollTo({ xOffset: 0, yOffset: 0 });
    }
  }

  private composeText(): string {
    if (this.snapshot.surface.length > 0) {
      return this.snapshot.surface;
    }
    return this.snapshot.raw;
  }

  private compositionCursorPosition(): number {
    const text = this.composeText();
    const rawCursor = Math.max(0, Math.min(this.snapshot.compositionCursor, this.snapshot.raw.length));
    if (text.length === 0 || rawCursor <= 0) {
      return 0;
    }
    if (this.snapshot.compositionGroups.length === this.snapshot.raw.length &&
      this.snapshot.compositionGroups.length > 0) {
      let position = 0;
      let logical = 0;
      while (logical < rawCursor && logical < this.snapshot.compositionGroups.length) {
        while (position < text.length && text.charAt(position) === ' ') {
          position++;
        }
        const group = this.snapshot.compositionGroups[logical];
        position += group.length > 1 ? group.length + 2 : group.length;
        logical++;
      }
      return Math.min(position, text.length);
    }
    if (text === this.snapshot.raw) {
      return Math.min(rawCursor, text.length);
    }
    if (this.isSentenceMode()) {
      let rawSeen = 0;
      let index = 0;
      while (index < text.length && rawSeen < rawCursor) {
        if (text.charAt(index) !== ' ') {
          rawSeen++;
        }
        index++;
      }
      return index;
    }
    const maxCodeLength = Math.max(1, this.settings.maxCodeLength);
    const completed = Math.floor((this.snapshot.raw.length - 1) / maxCodeLength);
    const activeRawLength = this.snapshot.raw.length - completed * maxCodeLength;
    const prefixDisplayLength = Math.max(0, text.length - activeRawLength);
    const boundary = completed * maxCodeLength;
    if (rawCursor >= boundary) {
      return Math.min(text.length, prefixDisplayLength + rawCursor - boundary);
    }
    if (completed <= 0) {
      return Math.min(rawCursor, text.length);
    }
    const segmentIndex = Math.floor(rawCursor / maxCodeLength);
    const offset = rawCursor % maxCodeLength;
    const segmentStart = Math.floor(segmentIndex * prefixDisplayLength / completed);
    if (offset === 0) {
      return Math.min(text.length, segmentStart);
    }
    const segmentEnd = Math.floor((segmentIndex + 1) * prefixDisplayLength / completed);
    return Math.min(text.length, segmentStart + Math.floor(offset * (segmentEnd - segmentStart) / maxCodeLength));
  }

  private compositionBeforeCursor(): string {
    return this.composeText().substring(0, this.compositionCursorPosition());
  }

  private compositionAfterCursor(): string {
    return this.composeText().substring(this.compositionCursorPosition());
  }

  @Builder
  CompositionCode(height: number, topPadding: number, rightPadding: number, leftPadding: number = 0) {
    Row() {
      if (this.isSentenceMode() && this.snapshot.raw.length >= 128) {
        Text('已满，请选词或退格')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.keyboardColor($r('app.color.brand_primary')))
          .margin({ right: 6 })
          .maxLines(1)
          .flexShrink(0)
      }
      Text(this.compositionBeforeCursor())
        .fontSize(12)
        .lineHeight(COMPOSITION_ROW_HEIGHT)
        .fontColor(this.keyboardColor($r('app.color.brand_primary')))
        .maxLines(1)
      Text('')
        .width(1.5)
        .height(13)
        .backgroundColor(this.keyboardColor($r('app.color.brand_primary')))
        .margin({ left: 1, right: 1 })
      Text(this.compositionAfterCursor())
        .fontSize(12)
        .lineHeight(COMPOSITION_ROW_HEIGHT)
        .fontColor(this.keyboardColor($r('app.color.brand_primary')))
        .maxLines(1)
    }
    .width('100%')
    .height(height)
    .padding({ left: leftPadding, top: topPadding, right: rightPadding })
    .alignItems(VerticalAlign.Center)
    .clip(true)
  }

  private refreshPhraseCandidates(): void {
    if (this.phraseCodeIndexSource !== this.phraseItems) {
      this.rebuildPhraseCodeIndex();
    }
    const raw = this.snapshot.raw.trim().toLowerCase();
    const matches = raw.length > 0 && !this.privateInput
      ? (this.phraseCodeIndex.get(raw) ?? EMPTY_PHRASE_CANDIDATES)
      : EMPTY_PHRASE_CANDIDATES;
    if (this.samePhraseCandidates(matches)) {
      return;
    }
    this.phraseCandidates = matches;
  }

  private rebuildPhraseCodeIndex(): void {
    const index = new Map<string, PhraseItemView[]>();
    for (let itemIndex = 0; itemIndex < this.phraseItems.length; itemIndex++) {
      const item = this.phraseItems[itemIndex];
      const code = item.code.trim().toLowerCase();
      if (code.length === 0) {
        continue;
      }
      let bucket = index.get(code);
      if (bucket === undefined) {
        bucket = [];
        index.set(code, bucket);
      }
      if (bucket.length < PHRASE_CANDIDATE_LIMIT) {
        bucket.push(item);
      }
    }
    this.phraseCodeIndex = index;
    this.phraseCodeIndexSource = this.phraseItems;
  }

  private samePhraseCandidates(matches: PhraseItemView[]): boolean {
    const current = this.phraseCandidates;
    if (current.length !== matches.length) {
      return false;
    }
    for (let index = 0; index < current.length; index++) {
      if (current[index].id !== matches[index].id ||
        current[index].text !== matches[index].text ||
        current[index].code !== matches[index].code) {
        return false;
      }
    }
    return true;
  }

  private hasCandidateContent(): boolean {
    return this.snapshot.allCandidates.length > 0 || this.phraseCandidates.length > 0;
  }

  private hasInputCandidates(): boolean {
    return this.snapshot.allCandidates.length > 0;
  }

  private candidateSelected(index: number): boolean {
    return this.snapshot.selectedCandidate === index;
  }

  private candidateNumber(index: number): number {
    return index + 1;
  }

  private chooseCandidateAt(index: number, absolute: boolean): void {
    const controller = this.controller();
    if (controller === null) {
      return;
    }
    if (absolute) {
      controller.selectCandidateAbsolute(index);
    } else {
      controller.selectCandidate(index);
    }
  }

  private candidateCompositionHeight(): number {
    return this.snapshot.raw.length > 0 ? COMPOSITION_ROW_HEIGHT : 0;
  }

  private symbolPanelBottomRowHeight(): number {
    const height = Number(this.keyboardArea?.height ?? 0);
    const letterRowsHeight =
      height - KEYBOARD_BAR_HEIGHT - KEYBOARD_BAR_GRID_GAP - KEYBOARD_GRID_BOTTOM_GAP - 3 * LETTER_ROW_GAP;
    return Math.max(0, letterRowsHeight / 4);
  }

  private toolbarSlotWidth(): number {
    const width = Number(this.keyboardArea?.width ?? 336);
    const count = Math.max(1, this.toolbarShortcuts().length);
    const slots = Math.min(TOOLBAR_VISIBLE_SHORTCUTS, count);
    return Math.max(1, (width - 2 * TOOLBAR_EDGE_WIDTH) / slots);
  }

  private toolbarShortcutById(id: string): KeyboardShortcut | null {
    for (let index = 0; index < KEYBOARD_SHORTCUTS.length; index++) {
      if (KEYBOARD_SHORTCUTS[index].id === id) {
        return KEYBOARD_SHORTCUTS[index];
      }
    }
    return null;
  }

  private toolbarShortcuts(): KeyboardShortcut[] {
    const ids = normalizeToolbarShortcutIds(this.toolbarShortcutIds);
    const shortcuts: KeyboardShortcut[] = [];
    for (let index = 0; index < ids.length; index++) {
      const shortcut = this.toolbarShortcutById(ids[index]);
      if (shortcut !== null) {
        shortcuts.push(shortcut);
      }
    }
    return shortcuts;
  }

  private toolbarAvailableShortcuts(): KeyboardShortcut[] {
    const shortcuts: KeyboardShortcut[] = [];
    for (let index = 0; index < KEYBOARD_SHORTCUTS.length; index++) {
      const shortcut = KEYBOARD_SHORTCUTS[index];
      if (this.toolbarDraftIds.indexOf(shortcut.id) < 0) {
        shortcuts.push(shortcut);
      }
    }
    return shortcuts;
  }

  private toolbarAvailableShortcutRows(): KeyboardShortcut[][] {
    const rows: KeyboardShortcut[][] = [];
    const shortcuts = this.toolbarAvailableShortcuts();
    for (let index = 0; index < shortcuts.length; index += SETTINGS_GRID_COLUMNS) {
      rows.push(shortcuts.slice(index, index + SETTINGS_GRID_COLUMNS));
    }
    return rows;
  }

  private toolbarCustomizeContentWidth(): number {
    const count = this.toolbarDraftIds.length;
    return Math.max(TOOLBAR_CUSTOMIZE_SLOT_WIDTH,
      count * TOOLBAR_CUSTOMIZE_SLOT_WIDTH +
      Math.max(0, count - 1) * TOOLBAR_CUSTOMIZE_SLOT_GAP);
  }

  private keyboardEdgeFadeWidth(): number {
    const shortcutEdgeInset = TOOLBAR_EDGE_WIDTH + (this.toolbarSlotWidth() - TOOLBAR_ICON_SIZE) / 2;
    return Math.max(TOOLBAR_LEFT_FADE_START + 1, shortcutEdgeInset - TOOLBAR_FADE_ICON_GAP);
  }

  private selectScheme(id: string): void {
    const controller = this.controller();
    if (controller === null) {
      this.schemeSwitchNotice = '输入法尚未就绪，请稍后重试';
      return;
    }
    this.schemeSwitchNotice = '';
    controller.switchSchemeWithPreparation(id).then((switched: boolean) => {
      if (!switched) {
        this.schemeSwitchNotice = '切换输入方案失败，请重试';
        return;
      }
      controller.returnToBasePanel();
    }).catch((_error: Error) => {
      this.schemeSwitchNotice = '切换输入方案失败，请重试';
    });
  }

  private openToolbarCustomization(): void {
    this.resetToolbarDrag();
    this.toolbarDraftIds = normalizeToolbarShortcutIds(this.toolbarShortcutIds);
    this.openPanel('settingsToolbar');
    setTimeout(() => {
      if (this.panelView === 'settingsToolbar') {
        this.toolbarCustomizeScrollOffsetX = 0;
        this.toolbarCustomizeScroller.scrollTo({ xOffset: 0, yOffset: 0 });
      }
    }, 0);
  }

  private toolbarDraftDirty(): boolean {
    const saved = normalizeToolbarShortcutIds(this.toolbarShortcutIds);
    return this.toolbarDraftIds.join('|') !== saved.join('|');
  }

  private addToolbarShortcut(id: string): void {
    if (this.toolbarDraftIds.indexOf(id) >= 0) {
      return;
    }
    const next = this.toolbarDraftIds.slice();
    next.push(id);
    this.getUIContext().animateTo({
      duration: TOOLBAR_CUSTOMIZE_ANIM_MS,
      curve: Curve.EaseOut
    }, () => {
      this.toolbarDraftIds = next;
    });
    triggerKeyHaptic();
  }

  private removeToolbarShortcut(id: string): void {
    if (this.toolbarDraftIds.length <= 1) {
      this.showToast('至少保留一个工具栏动作');
      return;
    }
    const next: string[] = [];
    for (let index = 0; index < this.toolbarDraftIds.length; index++) {
      if (this.toolbarDraftIds[index] !== id) {
        next.push(this.toolbarDraftIds[index]);
      }
    }
    if (next.length === this.toolbarDraftIds.length) {
      return;
    }
    this.resetToolbarDrag();
    this.getUIContext().animateTo({
      duration: TOOLBAR_CUSTOMIZE_ANIM_MS,
      curve: Curve.EaseOut
    }, () => {
      this.toolbarDraftIds = next;
    });
    triggerKeyHaptic();
  }

  private saveToolbarCustomization(): void {
    if (!this.toolbarDraftDirty()) {
      return;
    }
    const controller = this.controller();
    if (controller === null || !controller.saveToolbarShortcutIds(this.toolbarDraftIds)) {
      this.showToast('工具栏设置保存失败，请重试');
      return;
    }
    triggerKeyHaptic();
    this.showToast('工具栏设置已保存');
    this.openPanel('keyboard');
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (_error) {
      // Ignore toast failures when the panel UI context is unavailable.
    }
  }

  private beginToolbarDrag(index: number): void {
    if (this.toolbarDragIndex >= 0 || this.toolbarDragSettling ||
      index < 0 || index >= this.toolbarDraftIds.length) {
      return;
    }
    this.stopToolbarAutoScroll();
    this.toolbarCustomizeScrollOffsetX = this.toolbarCustomizeScroller.currentOffset().xOffset;
    this.toolbarDragGestureOffsetX = 0;
    this.toolbarDragScrollCompensationX = 0;
    this.getUIContext().animateTo({
      duration: TOOLBAR_CUSTOMIZE_ANIM_MS,
      curve: Curve.EaseOut
    }, () => {
      this.toolbarDragIndex = index;
      this.toolbarDragTargetIndex = index;
      this.toolbarDragOffsetX = 0;
      this.toolbarDragSettling = false;
    });
    triggerKeyHaptic();
  }

  private updateToolbarDrag(offsetX: number): void {
    if (this.toolbarDragIndex < 0 || this.toolbarDragSettling) {
      return;
    }
    const count = this.toolbarDraftIds.length;
    if (count <= 0) {
      return;
    }
    this.toolbarDragGestureOffsetX = offsetX;
    const from = this.toolbarDragIndex;
    const minOffset = -from * TOOLBAR_CUSTOMIZE_SLOT_WIDTH;
    const maxOffset = (count - 1 - from) * TOOLBAR_CUSTOMIZE_SLOT_WIDTH;
    const dragOffset = this.toolbarDragGestureOffsetX + this.toolbarDragScrollCompensationX;
    const clampedOffset = Math.max(minOffset, Math.min(maxOffset, dragOffset));
    this.applyToolbarDragOffset(clampedOffset);
  }

  private applyToolbarDragOffset(offsetX: number): void {
    const from = this.toolbarDragIndex;
    const count = this.toolbarDraftIds.length;
    if (from < 0 || count <= 0) {
      return;
    }
    const minOffset = -from * TOOLBAR_CUSTOMIZE_SLOT_WIDTH;
    const maxOffset = (count - 1 - from) * TOOLBAR_CUSTOMIZE_SLOT_WIDTH;
    const clampedOffset = Math.max(minOffset, Math.min(maxOffset, offsetX));
    const delta = Math.round(clampedOffset / TOOLBAR_CUSTOMIZE_SLOT_WIDTH);
    const target = Math.max(0, Math.min(count - 1, from + delta));
    this.toolbarDragOffsetX = clampedOffset;
    if (target !== this.toolbarDragTargetIndex) {
      this.getUIContext().animateTo({
        duration: TOOLBAR_CUSTOMIZE_ANIM_MS,
        curve: Curve.EaseOut
      }, () => {
        this.toolbarDragTargetIndex = target;
      });
      triggerKeyHaptic();
    }
  }

  private updateToolbarAutoScroll(windowX: number): void {
    if (this.toolbarDragIndex < 0 || this.toolbarDragSettling ||
      this.toolbarCustomizeViewportWidth <= 0) {
      this.stopToolbarAutoScroll();
      return;
    }
    const localX = windowX - this.toolbarCustomizeViewportLeft;
    const leftDepth = TOOLBAR_AUTO_SCROLL_EDGE - localX;
    const rightDepth = TOOLBAR_AUTO_SCROLL_EDGE -
      (this.toolbarCustomizeViewportWidth - localX);
    let direction = 0;
    let depth = 0;
    if (leftDepth > 0) {
      direction = -1;
      depth = leftDepth;
    } else if (rightDepth > 0) {
      direction = 1;
      depth = rightDepth;
    }
    if (direction === 0) {
      this.stopToolbarAutoScroll();
      return;
    }
    const ratio = Math.max(0, Math.min(1, depth / TOOLBAR_AUTO_SCROLL_EDGE));
    this.toolbarAutoScrollDirection = direction;
    this.toolbarAutoScrollStep = TOOLBAR_AUTO_SCROLL_MIN_STEP +
      ratio * (TOOLBAR_AUTO_SCROLL_MAX_STEP - TOOLBAR_AUTO_SCROLL_MIN_STEP);
    if (this.toolbarAutoScrollTimer < 0) {
      this.toolbarAutoScrollTimer = setInterval(() => {
        this.scrollToolbarForDrag();
      }, TOOLBAR_AUTO_SCROLL_INTERVAL_MS);
    }
  }

  private scrollToolbarForDrag(): void {
    if (this.toolbarDragIndex < 0 || this.toolbarDragSettling ||
      this.toolbarAutoScrollDirection === 0 || this.toolbarCustomizeViewportWidth <= 0) {
      this.stopToolbarAutoScroll();
      return;
    }
    const contentWidth = this.toolbarCustomizeContentWidth();
    const maxOffset = Math.max(0, contentWidth - this.toolbarCustomizeViewportWidth);
    const currentOffset = this.toolbarCustomizeScrollOffsetX;
    const requestedOffset = currentOffset + this.toolbarAutoScrollDirection * this.toolbarAutoScrollStep;
    const nextOffset = Math.max(0, Math.min(maxOffset, requestedOffset));
    const scrolledDistance = nextOffset - currentOffset;
    if (Math.abs(scrolledDistance) < 0.01) {
      this.stopToolbarAutoScroll();
      return;
    }
    this.toolbarCustomizeScrollOffsetX = nextOffset;
    this.toolbarCustomizeScroller.scrollTo({ xOffset: nextOffset, yOffset: 0 });
    this.toolbarDragScrollCompensationX += scrolledDistance;
    this.applyToolbarDragOffset(
      this.toolbarDragGestureOffsetX + this.toolbarDragScrollCompensationX
    );
  }

  private stopToolbarAutoScroll(): void {
    if (this.toolbarAutoScrollTimer >= 0) {
      clearInterval(this.toolbarAutoScrollTimer);
      this.toolbarAutoScrollTimer = -1;
    }
    this.toolbarAutoScrollDirection = 0;
    this.toolbarAutoScrollStep = 0;
  }

  private finishToolbarDrag(): void {
    if (this.toolbarDragIndex < 0 || this.toolbarDragSettling) {
      return;
    }
    this.stopToolbarAutoScroll();
    this.settleToolbarDrag(this.toolbarDragTargetIndex);
  }

  private settleToolbarDrag(targetIndex: number): void {
    const from = this.toolbarDragIndex;
    const count = this.toolbarDraftIds.length;
    if (count <= 0 || from < 0 || from >= count) {
      this.resetToolbarDrag();
      return;
    }
    const target = Math.max(0, Math.min(count - 1, targetIndex));
    const settleOffset = (target - from) * TOOLBAR_CUSTOMIZE_SLOT_WIDTH;
    this.getUIContext().animateTo({
      duration: TOOLBAR_CUSTOMIZE_ANIM_MS,
      curve: Curve.EaseOut,
      onFinish: () => {
        this.commitToolbarDrag(from, target);
      }
    }, () => {
      this.toolbarDragTargetIndex = target;
      this.toolbarDragOffsetX = settleOffset;
      this.toolbarDragSettling = true;
    });
  }

  private commitToolbarDrag(from: number, target: number): void {
    if (!this.toolbarDragSettling || this.toolbarDragIndex !== from) {
      return;
    }
    if (from !== target && from >= 0 && target >= 0 &&
      from < this.toolbarDraftIds.length && target < this.toolbarDraftIds.length) {
      const next = this.toolbarDraftIds.slice();
      const moved = next.splice(from, 1)[0];
      next.splice(target, 0, moved);
      this.toolbarDraftIds = next;
      triggerKeyHaptic();
    }
    this.resetToolbarDrag();
  }

  private cancelToolbarDrag(): void {
    if (this.toolbarDragIndex < 0 || this.toolbarDragSettling) {
      return;
    }
    this.stopToolbarAutoScroll();
    this.settleToolbarDrag(this.toolbarDragIndex);
  }

  private resetToolbarDrag(): void {
    this.stopToolbarAutoScroll();
    this.toolbarDragIndex = -1;
    this.toolbarDragTargetIndex = -1;
    this.toolbarDragOffsetX = 0;
    this.toolbarDragSettling = false;
    this.toolbarDragGestureOffsetX = 0;
    this.toolbarDragScrollCompensationX = 0;
  }

  private toolbarShortcutLifted(index: number): boolean {
    return this.toolbarDragIndex === index && !this.toolbarDragSettling;
  }

  private toolbarShortcutTranslateX(index: number): number {
    if (this.toolbarDragIndex < 0) {
      return 0;
    }
    const from = this.toolbarDragIndex;
    if (index === from) {
      return this.toolbarDragOffsetX;
    }
    const target = this.toolbarDragTargetIndex;
    if (from < target && index > from && index <= target) {
      return -TOOLBAR_CUSTOMIZE_SLOT_WIDTH;
    }
    if (from > target && index >= target && index < from) {
      return TOOLBAR_CUSTOMIZE_SLOT_WIDTH;
    }
    return 0;
  }

  private runKeyboardShortcut(id: string): void {
    this.openEntry(id);
  }

  private openEmojiPanel(fromFloatingToolbar: boolean = false): void {
    this.emojiFromFloatingToolbar = fromFloatingToolbar;
    if (this.isManagementView()) {
      this.settingsToolReturn = true;
      this.openPanel('keyboard');
    } else {
      this.settingsToolReturn = false;
    }
    this.clearActiveClipboardCandidate();
    const context = this.getUIContext().getHostContext();
    if (this.emojiPreferences === undefined && context !== undefined) {
      try {
        this.emojiPreferences = preferences.getPreferencesSync(context, { name: 'emoji_history' });
        this.recentEmoji = this.loadRecentExpressions('emoji', EMOJI_CATEGORIES);
        this.recentKaomoji = this.loadRecentExpressions('kaomoji', KAOMOJI_CATEGORIES);
      } catch (error) {
        hilog.warn(0x0001, 'TigerEmoji', 'Cannot open expression history: %{public}s', (error as Error).message);
      }
    }
    this.kaomojiMode = false;
    this.emojiCategoryIndex = 0;
    this.emojiPanelVisible = true;
  }

  private loadRecentExpressions(key: string, categories: EmojiCategory[]): string[] {
    try {
      const data = this.emojiPreferences?.getSync(key, '');
      if (typeof data !== 'string' || data.length === 0) {
        return [];
      }
      const parsed = JSON.parse(data) as string[];
      if (!Array.isArray(parsed)) {
        return [];
      }
      const recent: string[] = [];
      for (const item of parsed) {
        if (typeof item === 'string' && !recent.includes(item) &&
          categories.some((category: EmojiCategory) => category.items.includes(item))) {
          recent.push(item);
          if (recent.length === EMOJI_HISTORY_LIMIT) {
            break;
          }
        }
      }
      return recent;
    } catch (error) {
      hilog.warn(0x0001, 'TigerEmoji', 'Cannot read expression history: %{public}s', (error as Error).message);
      return [];
    }
  }

  private expressionCategories(): EmojiCategory[] {
    return this.kaomojiMode ? KAOMOJI_CATEGORIES : EMOJI_CATEGORIES;
  }

  private recentExpressions(): string[] {
    return this.kaomojiMode ? this.recentKaomoji : this.recentEmoji;
  }

  private expressionCategoryLabel(index: number): string {
    return index === 0 && this.recentExpressions().length > 0 ? '最近' : this.expressionCategories()[index].label;
  }

  private expressionGroups(items: string[], groupSize: number): string[][] {
    const groups: string[][] = [];
    for (let start = 0; start < items.length; start += groupSize) {
      groups.push(items.slice(start, start + groupSize));
    }
    return groups;
  }

  private selectExpressionCategory(index: number): void {
    this.emojiCategoryIndex = index;
    if (this.kaomojiMode) {
      this.kaomojiGridScroller.scrollTo({ xOffset: 0, yOffset: 0 });
    } else {
      let offset = 0;
      for (let category = 0; category < index; category++) {
        offset += this.emojiSectionWidth(this.emojiItems(category));
      }
      this.emojiGridScroller.scrollTo({ xOffset: offset, yOffset: 0 });
    }
  }

  private emojiItems(index: number): string[] {
    return index === 0 && this.recentEmoji.length > 0 ? this.recentEmoji : EMOJI_CATEGORIES[index].items;
  }

  private emojiSectionWidth(items: string[]): number {
    return Math.max(EMOJI_VISIBLE_COLUMNS, Math.ceil(items.length / EMOJI_ROWS)) * this.expressionCellWidth();
  }

  private emojiCategoryAtViewportCenter(): number {
    let center = this.emojiGridScroller.currentOffset().xOffset +
      EMOJI_VISIBLE_COLUMNS * this.expressionCellWidth() / 2;
    for (let index = 0; index < EMOJI_CATEGORIES.length - 1; index++) {
      center -= this.emojiSectionWidth(this.emojiItems(index));
      if (center < 0) {
        return index;
      }
    }
    return EMOJI_CATEGORIES.length - 1;
  }

  private syncEmojiCategory(index: number): void {
    if (this.kaomojiMode || index < 0 || index >= EMOJI_CATEGORIES.length || this.emojiCategoryIndex === index) {
      return;
    }
    this.emojiCategoryIndex = index;
    const slotWidth = this.emojiCategorySlotWidth();
    const visibleWidth = slotWidth * EMOJI_VISIBLE_CATEGORIES;
    const offset = this.emojiCategoryScroller.currentOffset().xOffset;
    const slotStart = index * slotWidth;
    const closestOffset = Math.max(slotStart + slotWidth - visibleWidth, Math.min(offset, slotStart));
    if (Math.abs(closestOffset - offset) > 1) {
      this.emojiCategoryScroller.scrollTo({ xOffset: closestOffset, yOffset: 0 });
    }
  }

  private selectExpressionMode(kaomoji: boolean): void {
    if (this.kaomojiMode === kaomoji) {
      return;
    }
    this.emojiCategoryIndex = kaomoji ? 1 : 0;
    this.emojiCategoryScroller.scrollTo({ xOffset: 0, yOffset: 0 });
    this.kaomojiMode = kaomoji;
  }

  private insertExpression(text: string): void {
    const controller = this.controller();
    if (controller === null || !this.ready || this.privateInput) {
      return;
    }
    triggerKeyHaptic();
    controller.insertSymbol(text);
    const recent = [text, ...this.recentExpressions().filter((item: string) => item !== text)]
      .slice(0, EMOJI_HISTORY_LIMIT);
    if (this.kaomojiMode) {
      this.recentKaomoji = recent;
    } else {
      this.recentEmoji = recent;
    }
    if (this.emojiCategoryIndex === 0) {
      const scroller = this.kaomojiMode ? this.kaomojiGridScroller : this.emojiGridScroller;
      scroller.scrollTo({ xOffset: 0, yOffset: 0 });
    }
    try {
      this.emojiPreferences?.putSync(this.kaomojiMode ? 'kaomoji' : 'emoji', JSON.stringify(recent));
      this.emojiPreferences?.flush().catch((error: Error) => {
        hilog.warn(0x0001, 'TigerEmoji', 'Cannot flush expression history: %{public}s', error.message);
      });
    } catch (error) {
      hilog.warn(0x0001, 'TigerEmoji', 'Cannot save expression history: %{public}s', (error as Error).message);
    }
  }

  private enterSymbolKeyboard(): void {
    this.clearActiveClipboardCandidate();
    this.symbolPanelMode = false;
    this.symbolPanelOrigin = 'symbols';
    this.symbolMode = true;
    this.numberMode = false;
    this.symbolRecommendationsVisible = true;
  }

  private leaveSymbolKeyboard(): void {
    this.symbolPanelMode = false;
    this.symbolPanelOrigin = 'letters';
    this.symbolMode = false;
    this.numberMode = false;
    this.symbolRecommendationsVisible = false;
    this.presentClipboardCandidateIfNeeded();
  }

  private enterNumberKeyboard(): void {
    this.symbolPanelMode = false;
    this.symbolPanelOrigin = 'numbers';
    this.symbolMode = false;
    this.numberMode = true;
    this.symbolRecommendationsVisible = false;
  }

  private enterSymbolPanel(): void {
    this.clearActiveClipboardCandidate();
    setTimeout(() => {
      if (!this.symbolPanelMode) {
        if (this.numberMode) {
          this.symbolPanelOrigin = 'numbers';
        } else if (this.symbolMode) {
          this.symbolPanelOrigin = 'symbols';
        } else {
          this.symbolPanelOrigin = 'letters';
        }
      }
      this.symbolPanelMode = true;
      this.symbolMode = false;
      this.numberMode = false;
      this.symbolRecommendationsVisible = false;
      this.symbolPanelCategoryIndex = 0;
      this.symbolPanelGridHeight = 0;
      this.symbolPanelContentHeight = 0;
      this.resetSymbolPanelScroll();
      this.symbolPanelCategoryScroller.scrollTo({ xOffset: 0, yOffset: 0 });
    }, 0);
  }

  private leaveSymbolPanel(): void {
    this.symbolPanelMode = false;
    if (this.symbolPanelOrigin === 'numbers') {
      this.symbolMode = false;
      this.numberMode = true;
      this.symbolRecommendationsVisible = false;
    } else if (this.symbolPanelOrigin === 'symbols') {
      this.symbolMode = true;
      this.numberMode = false;
      this.symbolRecommendationsVisible = true;
    } else {
      this.symbolMode = false;
      this.numberMode = false;
      this.symbolRecommendationsVisible = false;
    }
    this.symbolPanelOrigin = 'letters';
    this.presentClipboardCandidateIfNeeded();
  }

  private insertPanelSymbol(symbol: string): void {
    const controller = this.controller();
    if (controller === null) {
      return;
    }
    controller.insertSymbol(symbol);
    if (!this.symbolPanelLocked) {
      this.leaveSymbolPanel();
    }
  }

  private selectSymbolPanelCategory(index: number): void {
    this.symbolPanelCategoryIndex = index;
    this.resetSymbolPanelScroll();
  }

  private resetSymbolPanelScroll(): void {
    this.symbolPanelGridScroller.scrollTo({ xOffset: 0, yOffset: 0 });
    this.updateSymbolPanelPaging(0);
  }

  private updateSymbolPanelPaging(offset: number = this.symbolPanelGridScroller.currentOffset().yOffset): void {
    const maxOffset = Math.max(0, this.symbolPanelContentHeight - this.symbolPanelGridHeight);
    this.symbolPanelCanPageUp = offset > SYMBOL_PANEL_SCROLL_TOLERANCE;
    this.symbolPanelCanPageDown = this.symbolPanelGridHeight > 0 &&
      maxOffset - offset > SYMBOL_PANEL_SCROLL_TOLERANCE;
  }

  private pageSymbolPanelGrid(next: boolean): void {
    if (next ? this.symbolPanelCanPageDown : this.symbolPanelCanPageUp) {
      this.symbolPanelGridScroller.scrollPage({ next: next });
    }
  }

  private symbolPanelItemSlots(symbol: string): number {
    const length = Array.from(symbol).length;
    if (length <= 2) {
      return 1;
    }
    if (length <= 5) {
      return 2;
    }
    if (length <= 10) {
      return 3;
    }
    return SYMBOL_PANEL_ITEM_SLOTS;
  }

  private symbolPanelRows(categoryIndex: number): string[][] {
    const cached = this.symbolPanelRowsCache.get(categoryIndex);
    if (cached !== undefined) {
      return cached;
    }
    const category = SYMBOL_PANEL_CATEGORIES[categoryIndex];
    const rows: string[][] = [];
    let row: string[] = [];
    let usedSlots = 0;
    category.items.forEach((symbol: string) => {
      const slots = this.symbolPanelItemSlots(symbol);
      if (row.length > 0 && usedSlots + slots > SYMBOL_PANEL_ITEM_SLOTS) {
        rows.push(row);
        row = [];
        usedSlots = 0;
      }
      row.push(symbol);
      usedSlots += slots;
    });
    if (row.length > 0) {
      rows.push(row);
    }
    this.symbolPanelRowsCache.set(categoryIndex, rows);
    return rows;
  }

  private symbolPanelItemFontSize(symbol: string): number {
    const length = Array.from(symbol).length;
    if (length <= 2) {
      return 18;
    }
    if (length <= 5) {
      return 15;
    }
    if (length <= 10) {
      return 12;
    }
    return 10;
  }

  private handleCandidateTouch(event: TouchEvent): void {
    if (!this.isCandidateWindowActive()) {
      return;
    }
    const point = event.changedTouches[0];
    if (event.type === TouchType.Down && point !== undefined) {
      this.candidatePageGestureHandled = false;
      const offset = this.candidateScroller.currentOffset().xOffset;
      this.candidateSwipeStart = {
        x: point.windowX,
        y: point.windowY,
        atStart: offset <= 1,
        atEnd: this.candidateScroller.isAtEnd(),
        raw: this.snapshot.raw,
        page: this.snapshot.page,
        selectedCandidate: this.snapshot.selectedCandidate
      };
    } else if (event.type === TouchType.Cancel) {
      this.candidateSwipeStart = undefined;
    } else if (event.type === TouchType.Up) {
      const start = this.candidateSwipeStart;
      this.candidateSwipeStart = undefined;
      if (point === undefined || start === undefined || start.raw !== this.snapshot.raw ||
        start.page !== this.snapshot.page || start.selectedCandidate !== this.snapshot.selectedCandidate) {
        return;
      }
      const deltaX = point.windowX - start.x;
      if (Math.abs(deltaX) < CANDIDATE_PAGE_SWIPE_DISTANCE || Math.abs(deltaX) <= Math.abs(point.windowY - start.y)) {
        return;
      }
      if ((deltaX < 0 && start.atEnd && this.canGoNext()) ||
        (deltaX > 0 && start.atStart && this.canGoPrevious())) {
        this.candidatePageGestureHandled = true;
        this.page(deltaX < 0 ? 1 : -1);
        this.candidateScroller.scrollTo({ xOffset: 0, yOffset: 0 });
      }
    }
  }

  private isSentenceMode(): boolean {
    return this.snapshot.mode === 5;
  }

  private canGoPrevious(): boolean {
    if (this.snapshot.raw.length === 0) {
      return false;
    }
    if (this.isSentenceMode()) {
      return this.snapshot.candidates.length > 0;
    }
    return this.snapshot.page > 0;
  }

  private canGoNext(): boolean {
    if (this.snapshot.raw.length === 0) {
      return false;
    }
    if (this.isSentenceMode()) {
      return this.snapshot.candidates.length > 0;
    }
    return (this.snapshot.page + 1) * this.settings.pageSize < this.snapshot.total;
  }

  private pageLabel(): string {
    if (this.isSentenceMode()) {
      const count = this.snapshot.candidates.length;
      if (count === 0) {
        return '-';
      }
      const current = this.snapshot.selectedCandidate >= 0 &&
        this.snapshot.selectedCandidate < count
        ? this.snapshot.selectedCandidate + 1
        : 1;
      return `${current}/${count}`;
    }
    const pages = Math.max(1, Math.ceil(this.snapshot.total / this.settings.pageSize));
    return `${Math.min(this.snapshot.page + 1, pages)}/${pages}`;
  }

  private pageTitle(): string {
    if (this.panelView === 'settingsScheme') {
      return '输入方案';
    }
    if (this.panelView === 'settingsCandidate') {
      return '输入与候选';
    }
    if (this.panelView === 'settingsBehavior') {
      return '输入行为';
    }
    if (this.panelView === 'settingsLayout') {
      return '键盘布局';
    }
    if (this.panelView === 'settingsKeys') {
      return '按键设置';
    }
    if (this.panelView === 'settingsVoice') {
      return '语音输入';
    }
    if (this.panelView === 'settingsTraditional') {
      return '繁体输入';
    }
    if (this.panelView === 'settingsSentence') {
      return '整句输入';
    }
    if (this.panelView === 'settingsComments') {
      return '候选注释';
    }
    if (this.panelView === 'settingsToolbar') {
      return '定制工具栏';
    }
    if (this.panelView === 'model') {
      return '模型管理';
    }
    if (this.panelView === 'learning') {
      return '学习管理';
    }
    return '设置';
  }

  private modelStateLabel(): string {
    switch (this.model.state) {
      case 'paused':
        return '已暂停';
      case 'downloading':
        return '下载中';
      case 'verifying':
        return '校验中';
      case 'ready':
        return '已就绪';
      case 'corrupt':
        return '文件异常';
      default:
        return '未下载';
    }
  }

  private currentSchemeSupportsSentence(): boolean {
    for (let index = 0; index < IME_SCHEMES.length; index++) {
      if (IME_SCHEMES[index].id === this.settings.schemeId) {
        return IME_SCHEMES[index].hasSentence;
      }
    }
    return false;
  }

  private formatMiB(bytes: number): string {
    if (bytes <= 0) {
      return '0 MiB';
    }
    return `${(bytes / (1024 * 1024)).toFixed(1)} MiB`;
  }

  onModelChanged(): void {
    const previous = this.lastModelState;
    this.lastModelState = this.model.state;
    if (this.model.state !== 'ready') {
      this.cancelModelReadyAnimation();
      return;
    }
    if (previous === 'downloading' || previous === 'verifying' || previous === 'paused') {
      this.playModelReadyAnimation();
    }
  }

  private playModelReadyAnimation(): void {
    if (this.modelReadyTimer >= 0) {
      clearTimeout(this.modelReadyTimer);
    }
    this.modelJustReady = true;
    this.modelCheckScale = 0.4;
    setTimeout(() => {
      this.modelCheckScale = 1.0;
    }, 20);
    this.modelReadyTimer = setTimeout(() => {
      this.modelReadyTimer = -1;
      this.modelJustReady = false;
    }, 1000);
  }

  private cancelModelReadyAnimation(): void {
    if (this.modelReadyTimer >= 0) {
      clearTimeout(this.modelReadyTimer);
      this.modelReadyTimer = -1;
    }
    if (this.modelJustReady) {
      this.modelJustReady = false;
    }
  }

  private modelProgressMode(): boolean {
    return this.model.state === 'downloading' || this.model.state === 'paused' ||
      this.model.state === 'verifying';
  }

  private modelNeedsFullAccess(): boolean {
    return !this.securityFull && this.model.state !== 'ready' && this.model.state !== 'verifying';
  }

  private modelDeleteAvailable(): boolean {
    return this.model.state === 'paused' || this.model.state === 'ready' ||
      this.model.state === 'corrupt' || this.model.state === 'verifying';
  }

  private modelDeleteLabel(): string {
    if (this.model.state === 'paused') {
      return '删除未完成文件';
    }
    if (this.model.state === 'corrupt') {
      return '删除损坏文件';
    }
    return '删除模型';
  }

  private modelPrimaryLabel(): string {
    switch (this.model.state) {
      case 'downloading':
        return `下载中 ${this.model.progress}% · ${this.formatMiB(this.model.downloaded)} / ${this.formatMiB(this.model.total)}`;
      case 'paused':
        return `继续下载 · ${this.model.progress}%`;
      case 'verifying':
        return '正在校验文件完整性…';
      case 'ready':
        return '重新校验';
      case 'corrupt':
        return '重新下载';
      default:
        return '下载整句模型';
    }
  }

  private modelPrimaryBackground(): Resource {
    if (this.modelJustReady) {
      return $r('app.color.success_primary');
    }
    if (this.modelProgressMode()) {
      return $r('app.color.brand_soft');
    }
    return $r('app.color.brand_primary');
  }

  private modelPrimaryTextColor(): Resource {
    if (this.modelProgressMode()) {
      return $r('app.color.brand_primary');
    }
    return $r('app.color.text_inverse');
  }

  private onModelPrimaryTap(): void {
    if (this.modelJustReady || this.model.state === 'verifying') {
      return;
    }
    if (this.modelNeedsFullAccess()) {
      this.controller()?.openFullAccessGuide('模型下载');
      return;
    }
    if (this.model.state === 'downloading') {
      this.pauseDownload();
    } else if (this.model.state === 'ready') {
      this.verifyModel();
    } else {
      this.startDownload();
    }
  }

  private pressLetter(letter: string): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.pressLetter(letter, this.softShift);
    }
  }

  private activeKeyboardLayout(): number {
    if (!this.chinese || this.softShift || this.shiftLocked) {
      return 26;
    }
    return this.keyboardLayout;
  }

  private groupedDigit(group: string, row: number): string {
    if (this.activeKeyboardLayout() === 14) {
      if (row === 0) {
        return DIGITS[this.fourteenRowZero().indexOf(group)];
      }
      if (row === 1) {
        const index = this.fourteenRowOne().indexOf(group);
        return index >= 0 ? DIGITS[(index + 5) % 10] : '';
      }
      return '';
    }
    if (this.activeKeyboardLayout() === 18) {
      if (row === 0) {
        const index = this.eighteenRowZero().indexOf(group);
        return index >= 0 && index < 7 ? DIGITS[index] : '';
      }
      if (row === 1) {
        const index = this.eighteenRowOne().indexOf(group);
        return index >= 0 && index < 3 ? DIGITS[index + 7] : '';
      }
      return '';
    }
    if (this.activeKeyboardLayout() === 9) {
      const letters = ['abc', 'def', 'ghi', 'jkl', 'mno', 'pqrs', 'tuv', 'wxyz'];
      const index = letters.indexOf(group);
      return index >= 0 ? DIGITS[index + 1] : '';
    }
    return '';
  }

  private groupedFirstLetter(group: string): string {
    return group.length > 0 ? group.charAt(0) : '';
  }

  private groupedFontSize(group: string): number {
    if (group.length >= 4) {
      return 14;
    }
    return group.length >= 2 ? 16 : 18;
  }

  private groupedLetterSelectionEnabled(group: string): boolean {
    return group.length > 1;
  }

  private fourteenRowZero(): string[] {
    return ['qw', 'er', 'ty', 'ui', 'op'];
  }

  private fourteenRowOne(): string[] {
    return ['as', 'df', 'gh', 'jk', 'l'];
  }

  private fourteenRowTwo(): string[] {
    return ['zx', 'cv', 'bn', 'm'];
  }

  private eighteenRowZero(): string[] {
    return ['q', 'we', 'rt', 'y', 'u', 'io', 'p'];
  }

  private eighteenRowOne(): string[] {
    return ['a', 'sd', 'fg', 'h', 'jk', 'l'];
  }

  private eighteenRowTwo(): string[] {
    return ['z', 'xc', 'v', 'bn', 'm'];
  }

  private nineRowGroups(row: number): string[] {
    if (row === 0) {
      return ['abc', 'def'];
    }
    if (row === 1) {
      return ['ghi', 'jkl', 'mno'];
    }
    return ['pqrs', 'tuv', 'wxyz'];
  }

  private pressLetterGroup(group: string): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.pressLetterGroup(group);
    }
  }

  private beginLetterSelection(group: string, windowX: number, windowY: number): void {
    this.letterSelectionStartX = windowX;
    this.letterSelectionStartY = windowY;
    this.letterSelectionGroup = group;
    this.letterSelectionVisible = true;
    this.letterSelectionIndex = 0;
  }

  private updateLetterSelection(windowX: number, stepWidth: number): void {
    if (!Number.isFinite(this.letterSelectionStartX)) {
      this.letterSelectionStartX = windowX;
      return;
    }
    const width = stepWidth <= 0 ? Math.max(24, Number(this.keyboardArea?.width ?? 336) /
      Math.max(3, this.letterSelectionGroup.length * 4)) : stepWidth;
    const count = Math.max(1, this.letterSelectionGroup.length);
    const offset = Math.round((windowX - this.letterSelectionStartX) / width);
    this.letterSelectionIndex = Math.max(0, Math.min(count - 1, offset));
  }

  private letterSelectionOverlayX(): number {
    const area = this.keyboardArea;
    if (area === null) {
      return 40;
    }
    const width = this.letterSelectionGroup.length * 32 + 16;
    const localX = this.letterSelectionStartX - Number(area.globalPosition.x) - width / 2;
    return Math.max(0, Math.min(Number(area.width) - width, localX));
  }

  private letterSelectionOverlayY(): number {
    const area = this.keyboardArea;
    if (area === null) {
      return 0;
    }
    const localY = this.letterSelectionStartY - Number(area.globalPosition.y) - 56;
    return Math.max(0, Math.min(Number(area.height) - 48, localY));
  }

  private finishLetterSelection(group: string): void {
    if (this.letterSelectionVisible && this.letterSelectionGroup === group) {
      const index = Math.max(0, Math.min(group.length - 1, this.letterSelectionIndex));
      this.pressLetterGroup(group.charAt(index));
    }
    this.letterSelectionVisible = false;
    this.letterSelectionGroup = '';
  }

  private cancelLetterSelection(): void {
    this.letterSelectionVisible = false;
    this.letterSelectionGroup = '';
  }

  private letterSwipeUpSymbol(letter: string): string {
    const upper = letter.toUpperCase();
    const topIndex = LETTER_TOP.indexOf(upper);
    if (topIndex >= 0) {
      return DIGITS[topIndex];
    }
    switch (upper) {
      case 'A': return '~';
      case 'S': return '@';
      case 'D': return '#';
      case 'F': return '$';
      case 'G': return '%';
      case 'H': return '&';
      case 'J': return '*';
      case 'K': return "'";
      case 'L': return ';';
      case 'Z': return '`';
      case 'X': return '(';
      case 'C': return ')';
      case 'V': return '-';
      case 'B': return '_';
      case 'N': return '+';
      case 'M': return '/';
      default: return '';
    }
  }

  private letterSwipeUpPreview(letter: string): string {
    const upper = letter.toUpperCase();
    if (this.chinese) {
      if (upper === 'Z') {
        return '临时拼音';
      }
      if (upper === 'L') {
        return '次选';
      }
      if (upper === 'M') {
        return '快符';
      }
      if (upper === 'K') {
        return '三选';
      }
    }
    return this.letterSwipeUpSymbol(letter);
  }

  private letterSwipeDownHint(letter: string): string {
    switch (letter.toUpperCase()) {
      case 'Z': return '撤销';
      case 'A': return '全选';
      case 'X': return '剪切';
      case 'C': return '复制';
      case 'V': return '粘贴';
      case 'B': return '重做';
      case 'N': return '左移';
      case 'M': return '右移';
      default: return this.letterSwipeDownSymbol(letter);
    }
  }

  private letterSwipeDownSymbol(letter: string): string {
    switch (letter.toUpperCase()) {
      case 'Q': return '"';
      case 'W': return ':';
      case 'E': return '[';
      case 'R': return ']';
      case 'T': return '{';
      case 'Y': return '}';
      case 'U': return '<';
      case 'I': return '>';
      case 'O': return '=';
      case 'P': return '|';
      case 'S': return '\\';
      case 'D': return '^';
      case 'F': return '、';
      case 'G': return '《';
      case 'H': return '》';
      case 'J': return '【';
      case 'K': return '】';
      case 'L': return '…';
      default: return '';
    }
  }

  private runLetterSwipeUp(letter: string): void {
    const controller = this.controller();
    if (controller === null) {
      return;
    }
    const upper = letter.toUpperCase();
    const topIndex = LETTER_TOP.indexOf(upper);
    if (topIndex >= 0) {
      controller.pressDigit(DIGITS[topIndex]);
      return;
    }
    const symbol = this.letterSwipeUpSymbol(upper);
    if (symbol.length > 0) {
      controller.pressSwipeSymbol(symbol);
    }
  }

  private runLetterSwipeDown(letter: string): void {
    const controller = this.controller();
    if (controller === null) {
      return;
    }
    switch (letter.toUpperCase()) {
      case 'Z':
        controller.undo();
        break;
      case 'A':
        controller.selectAll();
        break;
      case 'X':
        controller.cutSelection();
        break;
      case 'C':
        controller.copySelection();
        break;
      case 'V':
        controller.pasteClipboard();
        break;
      case 'B':
        controller.redo();
        break;
      case 'N':
        controller.moveCursor(-1);
        break;
      case 'M':
        controller.moveCursor(1);
        break;
      default: {
        const symbol = this.letterSwipeDownSymbol(letter);
        if (symbol.length > 0) {
          controller.pressSwipeSymbol(symbol);
        }
        break;
      }
    }
  }

  private pressDigit(digit: string): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.insertSymbol(digit);
    }
  }

  private runSpaceSwipeUp(): void {
    if (!this.hasInputCandidates()) {
      return;
    }
    const controller = this.controller();
    if (controller !== null) {
      controller.pressDigit('2');
    }
  }

  private runSpaceSwipeDown(): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.pressTab();
    }
  }

  private runEnterSwipeUp(): void {
    if (!this.hasInputCandidates()) {
      return;
    }
    const controller = this.controller();
    if (controller === null) {
      return;
    }
    controller.pressDigit('3');
  }

  private runEnterSwipeDown(): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.enterNewline();
    }
  }

  private pressSymbol(symbol: string): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.insertSymbol(symbol);
    }
  }

  private pressComma(): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.pressPunctuation(this.chinese ? '，' : ',');
    }
  }

  private pressPeriod(): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.pressPunctuation(this.chinese ? '。' : '.');
    }
  }

  private chooseCandidate(index: number): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.selectCandidate(index);
    }
  }

  private choosePhraseCandidate(item: PhraseItemView): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.commitPhraseItem(item.id);
    }
  }

  private page(delta: number): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.page(delta);
    }
  }

  private pageExpandedCandidates(delta: number): void {
    this.page(delta);
    this.expandedCandidateScroller.scrollTo({ xOffset: 0, yOffset: 0 });
  }

  private openPanel(view: string): void {
    this.clearActiveClipboardCandidate();
    const controller = this.controller();
    if (controller !== null) {
      controller.setPanelView(view);
    }
  }

  private settingsEntryRows(): SettingsEntry[][] {
    const rows: SettingsEntry[][] = [];
    for (let index = 0; index < SETTINGS_ENTRIES.length; index += SETTINGS_GRID_COLUMNS) {
      rows.push(SETTINGS_ENTRIES.slice(index, index + SETTINGS_GRID_COLUMNS));
    }
    return rows;
  }

  private openSettingsEntry(id: string): void {
    this.openEntry(id);
  }

  private mainAppEntryTarget(entryId: string): MainAppEntryTarget | null {
    switch (entryId) {
      case 'fontpack':
        return { page: 'pages/FontPackSettings', section: '' };
      case 'settingsScheme':
        return { page: 'pages/SchemeSettings', section: '' };
      case 'settingsComments':
        return { page: 'pages/CommentSettings', section: '' };
      case 'settingsCandidate':
        return { page: 'pages/PreferenceSettings', section: 'candidate' };
      case 'settingsBehavior':
        return { page: 'pages/PreferenceSettings', section: 'behavior' };
      case 'settingsKeys':
        return { page: 'pages/PreferenceSettings', section: 'keys' };
      case 'settingsSentence':
        return { page: 'pages/PreferenceSettings', section: 'sentence' };
      case 'settingsVoice':
        return { page: 'pages/VoiceSettings', section: '' };
      case 'phrases':
        return { page: 'pages/PhrasesSettings', section: '' };
      case 'model':
        return { page: 'pages/ModelSettings', section: '' };
      case 'learning':
        return { page: 'pages/LearningSettings', section: '' };
      default:
        return null;
    }
  }

  private toggleTempCharset(): void {
    const controller = this.controller();
    if (controller === null) {
      this.showToast('输入法尚未就绪，请稍后重试');
      return;
    }
    controller.toggleTempCharset();
    this.showToast(this.tempCharsetCommonOnly ? '已临时切换为常用字集' : '已临时切换为全字集');
  }

  private openEntry(id: string, fromFloatingToolbar: boolean = false): void {
    let entryId = id;
    if (entryId === 'annotation') {
      entryId = 'settingsComments';
    } else if (entryId === 'keyboardLayout') {
      entryId = 'settingsLayout';
    }
    if (entryId === 'fontpack') {
      const controller = this.controller();
      if (controller === null) {
        this.showToast('输入法尚未就绪，请稍后重试');
        return;
      }
      controller.openMainApp('pages/FontPackSettings');
      return;
    }
    if (entryId === 'clipboard') {
      if (!this.securityFull) {
        this.controller()?.openFullAccessGuide('剪贴板');
        return;
      }
      this.openClipboardPanel(0, fromFloatingToolbar);
      return;
    }
    if (entryId === 'voice') {
      if (!this.securityFull) {
        this.controller()?.openFullAccessGuide('语音输入');
        return;
      }
      this.voiceGestureAction = VOICE_ACTION_NONE;
      this.controller()?.startVoiceContinuous();
      return;
    }
    const mainTarget = this.mainAppEntryTarget(entryId);
    if (mainTarget !== null && !this.securityFull) {
      this.controller()?.openMainApp(mainTarget.page, mainTarget.section);
      return;
    }
    switch (entryId) {
      case 'emoji':
        this.openEmojiPanel(fromFloatingToolbar);
        break;
      case 'phrases':
        this.openClipboardPanel(1, fromFloatingToolbar);
        break;
      case 'symbols':
        this.enterSymbolPanel();
        break;
      case 'numbers':
        this.enterNumberKeyboard();
        break;
      case 'skin':
        this.showToast('皮肤功能开发中');
        break;
      case 'traditional':
        {
          const controller = this.controller();
          const enabled = !this.traditionalInput.enabled;
          if (controller === null || !controller.setTraditionalEnabled(enabled)) {
            this.showToast('繁体输入切换失败，请重试');
            break;
          }
          this.showToast(enabled ? '已开启繁体输入' : '已关闭繁体输入');
        }
        break;
      case 'charset':
        this.toggleTempCharset();
        break;
      case 'feedback':
        this.showToast('音效振动功能开发中');
        break;
      case 'settingsToolbar':
        this.openToolbarCustomization();
        break;
      case 'settingsScheme':
      case 'settingsComments':
      case 'settingsCandidate':
      case 'settingsBehavior':
      case 'settingsKeys':
      case 'settingsLayout':
      case 'settingsVoice':
      case 'settingsTraditional':
      case 'settingsSentence':
      case 'model':
      case 'learning':
        this.openPanel(entryId);
        break;
    }
  }

  private commentOptionLabel(id: string): string {
    if (id === COMMENT_SPLIT) {
      return '拆分提示';
    }
    if (id === COMMENT_PINYIN) {
      return '拼音';
    }
    if (id === COMMENT_FULL_CODE) {
      return '全码';
    }
    return 'U 区';
  }

  private commentOptionSubtitle(id: string): string {
    if (id === COMMENT_SPLIT) {
      return '显示候选的字形拆分部件';
    }
    if (id === COMMENT_PINYIN) {
      return '显示候选的拼音读音';
    }
    if (id === COMMENT_FULL_CODE) {
      return '临时拼音反查时显示完整编码';
    }
    return '显示 Unicode 分区说明';
  }

  private commentOptions(): CommentOption[] {
    const scheme = findScheme(this.settings.schemeId);
    const supported: string[] = [COMMENT_PINYIN, COMMENT_UNICODE];
    if (scheme.hasSplit) {
      supported.push(COMMENT_SPLIT);
    }
    const order = normalizeNormalCommentOrder(this.settings.commentOrder);
    const result: CommentOption[] = [];
    for (let index = 0; index < order.length; index++) {
      const id = order[index];
      if (supported.indexOf(id) < 0) {
        continue;
      }
      result.push({
        id: id,
        label: this.commentOptionLabel(id),
        subtitle: this.commentOptionSubtitle(id)
      });
    }
    return result;
  }

  private tempCommentOptions(): CommentOption[] {
    const scheme = findScheme(this.settings.schemeId);
    const supported: string[] = [COMMENT_PINYIN, COMMENT_FULL_CODE, COMMENT_UNICODE];
    if (scheme.hasSplit) {
      supported.push(COMMENT_SPLIT);
    }
    const order = normalizeCommentOrder(this.settings.tempCommentOrder);
    const result: CommentOption[] = [];
    for (let index = 0; index < order.length; index++) {
      const id = order[index];
      if (supported.indexOf(id) < 0) {
        continue;
      }
      result.push({
        id: id,
        label: this.commentOptionLabel(id),
        subtitle: this.commentOptionSubtitle(id)
      });
    }
    return result;
  }

  private commentOptionsForGroup(group: string): CommentOption[] {
    return group === COMMENT_GROUP_TEMPORARY ? this.tempCommentOptions() : this.commentOptions();
  }

  private commentOptionEnabled(id: string): boolean {
    if (id === COMMENT_SPLIT) {
      return this.settings.commentSplit;
    }
    if (id === COMMENT_PINYIN) {
      return this.settings.commentPinyin;
    }
    return this.settings.commentUnicode;
  }

  private tempCommentOptionEnabled(id: string): boolean {
    if (id === COMMENT_SPLIT) {
      return this.settings.tempCommentSplit;
    }
    if (id === COMMENT_PINYIN) {
      return this.settings.tempCommentPinyin;
    }
    if (id === COMMENT_FULL_CODE) {
      return this.settings.tempCommentFullCode;
    }
    return this.settings.tempCommentUnicode;
  }

  private commentOptionEnabledForGroup(group: string, id: string): boolean {
    return group === COMMENT_GROUP_TEMPORARY
      ? this.tempCommentOptionEnabled(id) : this.commentOptionEnabled(id);
  }

  private enabledCommentIds(): string[] {
    const result: string[] = [];
    if (this.settings.commentSplit) {
      result.push(COMMENT_SPLIT);
    }
    if (this.settings.commentPinyin) {
      result.push(COMMENT_PINYIN);
    }
    if (this.settings.commentUnicode) {
      result.push(COMMENT_UNICODE);
    }
    return result;
  }

  private enabledTempCommentIds(): string[] {
    const result: string[] = [];
    if (this.settings.tempCommentSplit) {
      result.push(COMMENT_SPLIT);
    }
    if (this.settings.tempCommentFullCode) {
      result.push(COMMENT_FULL_CODE);
    }
    if (this.settings.tempCommentPinyin) {
      result.push(COMMENT_PINYIN);
    }
    if (this.settings.tempCommentUnicode) {
      result.push(COMMENT_UNICODE);
    }
    return result;
  }

  private hasEnabledComment(): boolean {
    const options = this.commentOptions();
    for (let index = 0; index < options.length; index++) {
      if (this.commentOptionEnabled(options[index].id)) {
        return true;
      }
    }
    const tempOptions = this.tempCommentOptions();
    for (let index = 0; index < tempOptions.length; index++) {
      if (this.tempCommentOptionEnabled(tempOptions[index].id)) {
        return true;
      }
    }
    return false;
  }

  private shortcutActive(shortcutId: string): boolean {
    if (shortcutId === 'annotation') {
      return this.hasEnabledComment();
    }
    if (shortcutId === 'traditional') {
      return this.traditionalInput.enabled;
    }
    return shortcutId === 'charset' && this.tempCharsetCommonOnly;
  }

  private shortcutTint(shortcutId: string): Resource {
    return this.shortcutActive(shortcutId)
      ? $r('app.color.brand_primary') : $r('app.color.text_secondary');
  }

  private candidateAnnotation(item: CandidateView): string {
    if (item.annotation.length === 0) {
      return '';
    }
    if (this.annotationCacheMode !== this.snapshot.mode ||
      this.annotationCacheSettings !== this.settings) {
      this.annotationCache.clear();
      this.annotationCacheMode = this.snapshot.mode;
      this.annotationCacheSettings = this.settings;
    }
    const cached = this.annotationCache.get(item.annotation);
    if (cached !== undefined) {
      return cached;
    }
    const scheme = findScheme(this.settings.schemeId);
    const parts: CommentPart[] = parseAnnotationParts(
      item.annotation,
      this.snapshot.mode,
      scheme.hasSplit
    );
    let result = '';
    if (this.snapshot.mode === TEMPORARY_PINYIN_MODE) {
      result = composeAnnotationParts(
        parts,
        normalizeCommentOrder(this.settings.tempCommentOrder),
        this.enabledTempCommentIds()
      );
    } else {
      result = composeAnnotationParts(
        parts,
        normalizeNormalCommentOrder(this.settings.commentOrder),
        this.enabledCommentIds()
      );
    }
    if (this.annotationCache.size >= 512) {
      this.annotationCache.clear();
    }
    this.annotationCache.set(item.annotation, result);
    return result;
  }

  private beginCommentDrag(group: string, index: number): void {
    if (this.commentDragGroup.length > 0 || this.commentDragSettling) {
      return;
    }
    const count = this.commentOptionsForGroup(group).length;
    if (index < 0 || index >= count) {
      return;
    }
    this.getUIContext().animateTo({ duration: COMMENT_DRAG_ANIM_MS, curve: Curve.EaseOut }, () => {
      this.commentDragGroup = group;
      this.commentDragIndex = index;
      this.commentDragTargetIndex = index;
      this.commentDragOffsetY = 0;
      this.commentDragSettling = false;
    });
    triggerKeyHaptic();
  }

  private cancelCommentLongPress(): void {
    if (this.commentLongPressTimer >= 0) {
      clearTimeout(this.commentLongPressTimer);
      this.commentLongPressTimer = -1;
    }
  }

  private clearCommentTouch(): void {
    this.cancelCommentLongPress();
    this.commentTouchGroup = '';
    this.commentTouchIndex = -1;
    this.commentTouchPressed = false;
  }

  private startCommentTouch(group: string, index: number, windowY: number): void {
    if (this.commentDragGroup.length > 0 || this.commentDragSettling) {
      return;
    }
    this.cancelCommentLongPress();
    this.commentTouchGroup = group;
    this.commentTouchIndex = index;
    this.commentTouchStartY = windowY;
    this.commentTouchPressed = true;
    this.commentLongPressTimer = setTimeout(() => {
      this.commentLongPressTimer = -1;
      if (!this.commentTouchPressed || this.commentTouchGroup !== group || this.commentTouchIndex !== index) {
        return;
      }
      this.beginCommentDrag(group, index);
    }, COMMENT_DRAG_LONG_PRESS_MS);
  }

  private moveCommentTouch(group: string, index: number, windowY: number): void {
    if (!this.commentTouchPressed || this.commentTouchGroup !== group || this.commentTouchIndex !== index) {
      return;
    }
    if (this.commentDragGroup === group && this.commentDragIndex === index) {
      this.updateCommentDrag(windowY - this.commentTouchStartY);
      return;
    }
    if (Math.abs(windowY - this.commentTouchStartY) > 8) {
      this.cancelCommentLongPress();
    }
  }

  private endCommentTouch(group: string, index: number, commit: boolean): void {
    this.cancelCommentLongPress();
    const wasPressed = this.commentTouchPressed &&
      this.commentTouchGroup === group && this.commentTouchIndex === index;
    this.commentTouchPressed = false;
    this.commentTouchGroup = '';
    this.commentTouchIndex = -1;
    if (commit && wasPressed && this.commentDragGroup === group && this.commentDragIndex === index) {
      this.finishCommentDrag();
    }
  }

  private updateCommentDrag(offsetY: number): void {
    if (this.commentDragGroup.length === 0 || this.commentDragIndex < 0 || this.commentDragSettling) {
      return;
    }
    const count = this.commentOptionsForGroup(this.commentDragGroup).length;
    if (count <= 0) {
      return;
    }
    const from = this.commentDragIndex;
    const minOffset = -from * COMMENT_OPTION_STRIDE;
    const maxOffset = (count - 1 - from) * COMMENT_OPTION_STRIDE;
    const clampedOffset = Math.max(minOffset, Math.min(maxOffset, offsetY));
    const delta = Math.round(clampedOffset / COMMENT_OPTION_STRIDE);
    const target = Math.max(0, Math.min(count - 1, from + delta));
    this.commentDragOffsetY = clampedOffset;
    if (target !== this.commentDragTargetIndex) {
      this.getUIContext().animateTo({ duration: COMMENT_DRAG_ANIM_MS, curve: Curve.EaseOut }, () => {
        this.commentDragTargetIndex = target;
      });
      triggerKeyHaptic();
    }
  }

  private finishCommentDrag(): void {
    if (this.commentDragGroup.length === 0 || this.commentDragIndex < 0 || this.commentDragSettling) {
      return;
    }
    this.settleCommentDrag(this.commentDragTargetIndex);
  }

  private cancelCommentDrag(): void {
    if (this.commentDragGroup.length === 0 || this.commentDragIndex < 0 || this.commentDragSettling) {
      return;
    }
    this.settleCommentDrag(this.commentDragIndex);
  }

  private settleCommentDrag(targetIndex: number): void {
    const group = this.commentDragGroup;
    const from = this.commentDragIndex;
    const count = this.commentOptionsForGroup(group).length;
    if (count <= 0 || from < 0 || from >= count) {
      this.resetCommentDrag();
      return;
    }
    const target = Math.max(0, Math.min(count - 1, targetIndex));
    const settleOffset = (target - from) * COMMENT_OPTION_STRIDE;
    this.getUIContext().animateTo({
      duration: COMMENT_DRAG_ANIM_MS,
      curve: Curve.EaseOut,
      onFinish: () => {
        this.commitCommentDrag(group, from, target);
      }
    }, () => {
      if (target !== this.commentDragTargetIndex) {
        this.commentDragTargetIndex = target;
      }
      this.commentDragOffsetY = settleOffset;
      this.commentDragSettling = true;
    });
  }

  private commitCommentDrag(group: string, from: number, target: number): void {
    if (this.commentDragGroup !== group || this.commentDragIndex !== from || !this.commentDragSettling) {
      return;
    }
    const options = this.commentOptionsForGroup(group);
    if (from !== target && from >= 0 && from < options.length && target >= 0 && target < options.length) {
      const ids: string[] = [];
      for (let index = 0; index < options.length; index++) {
        ids.push(options[index].id);
      }
      const moved = ids.splice(from, 1)[0];
      ids.splice(target, 0, moved);
      const temporary = group === COMMENT_GROUP_TEMPORARY;
      const order = temporary
        ? normalizeCommentOrder(this.settings.tempCommentOrder)
        : normalizeNormalCommentOrder(this.settings.commentOrder);
      for (let index = 0; index < order.length; index++) {
        if (ids.indexOf(order[index]) < 0) {
          ids.push(order[index]);
        }
      }
      if (temporary) {
        this.controller()?.setTempCommentOrder(ids);
      } else {
        this.controller()?.setCommentOrder(ids);
      }
      triggerKeyHaptic();
    }
    this.resetCommentDrag();
  }

  private resetCommentDrag(): void {
    this.clearCommentTouch();
    this.commentDragGroup = '';
    this.commentDragIndex = -1;
    this.commentDragTargetIndex = -1;
    this.commentDragOffsetY = 0;
    this.commentDragSettling = false;
  }

  private commentRowLifted(group: string, index: number): boolean {
    return this.commentDragGroup === group && this.commentDragIndex === index && !this.commentDragSettling;
  }

  private commentRowTranslateY(group: string, index: number): number {
    if (this.commentDragGroup !== group || this.commentDragIndex < 0) {
      return 0;
    }
    const from = this.commentDragIndex;
    if (index === from) {
      return this.commentDragOffsetY;
    }
    const target = this.commentDragTargetIndex;
    if (from < target && index > from && index <= target) {
      return -COMMENT_OPTION_STRIDE;
    }
    if (from > target && index >= target && index < from) {
      return COMMENT_OPTION_STRIDE;
    }
    return 0;
  }

  private closeEmojiPanel(restoreSettings: boolean = false): void {
    const shouldRestore = restoreSettings && this.settingsToolReturn;
    const shouldHideSoftKeyboard = this.emojiFromFloatingToolbar;
    this.settingsToolReturn = false;
    this.emojiFromFloatingToolbar = false;
    this.emojiPanelVisible = false;
    if (shouldHideSoftKeyboard) {
      this.hideKeyboard();
      return;
    }
    if (shouldRestore) {
      if (this.settingsScrollOffset > 0) {
        this.settingsScrollRestoreOffset = this.settingsScrollOffset;
      }
      this.openPanel('settings');
    }
  }

  private openClipboardPanel(tab: number = 0, fromFloatingToolbar: boolean = false): void {
    this.clipboardFromFloatingToolbar = fromFloatingToolbar;
    if (this.isManagementView()) {
      this.settingsToolReturn = true;
      this.openPanel('keyboard');
    } else {
      this.settingsToolReturn = false;
    }
    this.clearActiveClipboardCandidate();
    this.controller()?.setLocalTextTarget(null);
    this.clipboardPanelVisible = true;
    this.clipboardTab = tab === 1 ? 1 : 0;
    this.clipboardMenuVisible = false;
    this.confirmClearClipboard = false;
    this.phraseManageVisible = false;
    this.phraseEditorVisible = false;
    this.phraseEditorField = '';
    this.phraseEditorError = '';
    this.panelNotice = '';
    const controller = this.controller();
    controller?.reloadClipboardData();
    if (this.clipboardTab === 0) {
      controller?.prepareClipboardPanel();
    }
  }

  private closeClipboardPanel(restoreSettings: boolean = false): void {
    const shouldRestore = restoreSettings && this.settingsToolReturn;
    const shouldHideSoftKeyboard = this.clipboardFromFloatingToolbar;
    this.settingsToolReturn = false;
    this.clipboardFromFloatingToolbar = false;
    this.controller()?.setLocalTextTarget(null);
    this.clipboardPanelVisible = false;
    this.clipboardMenuVisible = false;
    this.confirmClearClipboard = false;
    this.phraseManageVisible = false;
    this.phraseEditorVisible = false;
    this.phraseEditorField = '';
    this.phraseEditorError = '';
    if (shouldHideSoftKeyboard) {
      this.hideKeyboard();
    } else if (shouldRestore) {
      if (this.settingsScrollOffset > 0) {
        this.settingsScrollRestoreOffset = this.settingsScrollOffset;
      }
      this.openPanel('settings');
    } else {
      this.presentClipboardCandidateIfNeeded();
    }
  }

  private showPanelNotice(text: string): void {
    if (this.panelNoticeTimer >= 0) {
      clearTimeout(this.panelNoticeTimer);
    }
    this.panelNotice = text;
    this.panelNoticeTimer = setTimeout(() => {
      this.panelNoticeTimer = -1;
      this.panelNotice = '';
    }, 1600);
  }

  private selectClipboardTab(tab: number): void {
    this.clipboardTab = tab;
    this.clipboardMenuVisible = false;
    this.confirmClearClipboard = false;
    this.phraseManageVisible = false;
    if (tab === 0) {
      this.controller()?.refreshClipboard();
    }
  }

  private openPhraseEditor(id: string): void {
    this.clearActiveClipboardCandidate();
    this.confirmClearClipboard = false;
    let text = '';
    let code = '';
    if (id.length > 0) {
      let found = false;
      for (let index = 0; index < this.phraseItems.length; index++) {
        if (this.phraseItems[index].id === id) {
          text = this.phraseItems[index].text;
          code = this.phraseItems[index].code;
          found = true;
          break;
        }
      }
      if (!found) {
        this.showPanelNotice('未找到要编辑的常用语');
        return;
      }
    }
    this.controller()?.setLocalTextTarget(null);
    this.symbolMode = false;
    this.numberMode = false;
    this.symbolPanelMode = false;
    this.clipboardPanelVisible = true;
    this.clipboardTab = 1;
    this.clipboardMenuVisible = false;
    this.phraseManageVisible = false;
    this.phraseEditorId = id;
    this.phraseEditorText = text;
    this.phraseEditorCode = code;
    this.phraseEditorField = '';
    this.phraseEditorError = '';
    this.phraseEditorVisible = true;
    this.panelNotice = '';
  }

  private resetPhraseEditor(): void {
    this.controller()?.setLocalTextTarget(null);
    this.phraseEditorVisible = false;
    this.phraseEditorId = '';
    this.phraseEditorText = '';
    this.phraseEditorCode = '';
    this.phraseEditorField = '';
    this.phraseEditorError = '';
  }

  private closePhraseEditor(): void {
    this.controller()?.setLocalTextTarget(null);
    this.phraseEditorVisible = false;
    this.phraseEditorField = '';
    this.phraseEditorError = '';
  }

  private beginPhraseFieldCapture(field: string): void {
    const controller = this.controller();
    if (controller === null) {
      return;
    }
    this.phraseEditorField = field;
    this.phraseEditorError = '';
    if (field === 'text') {
      const target = new PhraseTextTarget(
        (text: string): void => {
          this.phraseEditorText += text;
        },
        (count: number): void => {
          this.phraseEditorText = this.dropLastCharacters(this.phraseEditorText, count);
        },
        (): void => {
          this.finishPhraseFieldCapture();
        }
      );
      controller.setLocalTextTarget(target, false);
    } else {
      const target = new PhraseTextTarget(
        (text: string): void => {
          this.phraseEditorCode = this.sanitizePhraseCode(this.phraseEditorCode + text);
        },
        (count: number): void => {
          this.phraseEditorCode = this.dropLastCharacters(this.phraseEditorCode, count);
        },
        (): void => {
          this.finishPhraseFieldCapture();
        }
      );
      controller.setLocalTextTarget(target, true);
    }
  }

  private finishPhraseFieldCapture(): void {
    this.controller()?.setLocalTextTarget(null);
    this.phraseEditorField = '';
  }

  private savePhraseEditor(): void {
    const content = this.phraseEditorText.trim();
    if (content.length === 0) {
      this.phraseEditorError = '请输入常用语内容';
      return;
    }
    const controller = this.controller();
    if (controller === null) {
      return;
    }
    const isNew = this.phraseEditorId.length === 0;
    const ok = isNew
      ? controller.addPhrase(content, this.phraseEditorCode)
      : controller.updatePhrase(this.phraseEditorId, content, this.phraseEditorCode);
    if (!ok) {
      this.phraseEditorError = isNew && this.phraseItems.length >= PHRASE_LIMIT
        ? `最多保存 ${PHRASE_LIMIT} 条常用语`
        : '保存失败，请重试';
      return;
    }
    controller.setLocalTextTarget(null);
    this.phraseEditorVisible = false;
    this.phraseEditorField = '';
    this.phraseEditorError = '';
    this.clipboardPanelVisible = true;
    this.clipboardTab = 1;
    this.phraseManageVisible = false;
    this.showPanelNotice(isNew ? '已添加常用语' : '已更新常用语');
  }

  private dropLastCharacters(value: string, count: number): string {
    let end = value.length;
    for (let removed = 0; removed < count && end > 0; removed++) {
      end--;
      if (end > 0) {
        const unit = value.charCodeAt(end);
        if (unit >= 0xDC00 && unit <= 0xDFFF) {
          const previous = value.charCodeAt(end - 1);
          if (previous >= 0xD800 && previous <= 0xDBFF) {
            end--;
          }
        }
      }
    }
    return value.substring(0, end);
  }

  private sanitizePhraseCode(value: string): string {
    let result = '';
    for (let index = 0; index < value.length; index++) {
      const character = value.charAt(index);
      if ((character >= 'a' && character <= 'z') || (character >= '0' && character <= '9')) {
        result += character;
      } else if (character >= 'A' && character <= 'Z') {
        result += character.toLowerCase();
      }
    }
    return result;
  }

  private hideKeyboard(): void {
    this.resetPhraseEditor();
    this.controller()?.hideKeyboard();
  }

  private commitClipboardItem(item: ClipboardItemView): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.markClipboardCandidateShown(item.id);
      if (controller.commitClipboardItem(item.id)) {
        this.closeClipboardPanel();
      }
    }
  }

  private latestClipboardItem(): ClipboardItemView | null {
    return this.clipboardItems.length > 0 ? this.clipboardItems[0] : null;
  }

  private canPresentClipboardCandidate(): boolean {
    const controller = this.controller();
    if (controller === null || !controller.isInputActive()) {
      return false;
    }
    if (!this.ready || !this.settings.clipboardCandidateDisplay || !this.clipboardPermissionGranted ||
      this.privateInput || this.snapshot.raw.length > 0 || this.snapshot.candidates.length > 0 ||
      this.clipboardPanelVisible || this.clipboardMenuVisible || this.phraseManageVisible ||
      this.phraseEditorVisible || this.phraseEditorField.length > 0 || this.emojiPanelVisible ||
      this.symbolPanelMode || this.nineKeyQuickSymbolsVisible || (this.symbolMode && this.symbolRecommendationsVisible) ||
      this.voiceState !== 'idle' || this.voiceKeyEditing || this.voiceKeyGuideVisible ||
      this.voiceHotwordsEditing || this.isManagementView() || this.isCandidateWindowActive()) {
      return false;
    }
    return true;
  }

  private presentClipboardCandidateIfNeeded(): void {
    if (this.clipboardCandidateId.length > 0 || !this.canPresentClipboardCandidate()) {
      return;
    }
    const item = this.latestClipboardItem();
    if (item === null || item.text.trim().length === 0) {
      return;
    }
    const controller = this.controller();
    if (controller === null || controller.isClipboardCandidateShown(item.id)) {
      return;
    }
    controller.markClipboardCandidateShown(item.id);
    this.clipboardCandidateId = item.id;
  }

  private clearActiveClipboardCandidate(): void {
    if (this.clipboardCandidateId.length > 0) {
      this.clipboardCandidateId = '';
    }
  }

  private hasClipboardCandidate(): boolean {
    if (this.clipboardCandidateId.length === 0 || !this.canPresentClipboardCandidate()) {
      return false;
    }
    const item = this.latestClipboardItem();
    return item !== null && item.text.trim().length > 0 && item.id === this.clipboardCandidateId;
  }

  private clipboardCandidateText(): string {
    const item = this.latestClipboardItem();
    return item === null ? '' : item.text;
  }

  private dismissClipboardCandidate(): void {
    this.clearActiveClipboardCandidate();
  }

  private commitClipboardCandidate(): void {
    const item = this.latestClipboardItem();
    if (item === null) {
      return;
    }
    this.clearActiveClipboardCandidate();
    this.controller()?.commitClipboardItem(item.id);
  }

  private commitPhraseItem(item: PhraseItemView): void {
    const controller = this.controller();
    if (controller !== null && controller.commitPhraseItem(item.id)) {
      this.closeClipboardPanel();
    }
  }

  private addClipboardToPhrases(item: ClipboardItemView): void {
    const controller = this.controller();
    if (controller === null) {
      return;
    }
    const ok = controller.addClipboardToPhrases(item.id);
    this.showPanelNotice(ok ? '已添加到常用语' : `常用语最多保存 ${PHRASE_LIMIT} 条`);
  }

  private deleteClipboardItem(item: ClipboardItemView): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.deleteClipboardItem(item.id);
      this.showPanelNotice('已删除剪贴板内容');
    }
  }

  private deletePhraseItem(item: PhraseItemView): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.deletePhrase(item.id);
      this.showPanelNotice('已删除常用语');
    }
  }

  private clearClipboardItems(): void {
    const controller = this.controller();
    this.clearActiveClipboardCandidate();
    this.confirmClearClipboard = false;
    this.clipboardMenuVisible = false;
    if (controller !== null) {
      controller.clearClipboard();
      this.showPanelNotice('剪贴板记录已清空');
    }
  }

  private goBack(): void {
    if (this.voiceKeyGuideVisible) {
      this.voiceKeyGuideVisible = false;
      return;
    }
    if (this.voiceKeyEditing) {
      if (this.voiceKeySaving) {
        return;
      }
      this.closeVoiceKeyEntry();
      return;
    }
    if (this.voiceHotwordsEditing) {
      if (this.voiceHotwordsSaving) {
        return;
      }
      this.controller()?.setLocalTextTarget(null);
      this.voiceHotwordsEditing = false;
      this.voiceHotwordsDraft = '';
      this.voiceHotwordsMessage = '';
      return;
    }
    const controller = this.controller();
    if (controller !== null) {
      controller.backPanelView();
    }
  }

  private updateBoolean(name: string, value: boolean): void {
    if (name === 'clipboardCandidateDisplay' && !value) {
      this.clearActiveClipboardCandidate();
    }
    const controller = this.controller();
    if (controller !== null) {
      controller.setSettingBoolean(name, value);
    }
  }

  private traditionalEnabled(enabled: boolean): void {
    const controller = this.controller();
    if (controller === null || !controller.setTraditionalEnabled(enabled)) {
      this.showToast('繁体输入保存失败，请重试');
    }
  }

  private selectTraditionalVariant(variant: string): void {
    if (variant === this.traditionalInput.variant) {
      return;
    }
    const controller = this.controller();
    if (controller === null || !controller.setTraditionalVariant(variant)) {
      this.showToast('繁体输入保存失败，请重试');
    }
  }

  private beginVoiceKeyEntry(returnToKeyboard: boolean = false): void {
    this.clearActiveClipboardCandidate();
    this.cancelVoiceKeyFeedback();
    this.voiceKeyEditing = true;
    this.voiceKeySaving = false;
    this.voiceKeyReturnToKeyboard = returnToKeyboard;
    this.voiceKeyDraft = '';
    this.voiceKeyMessage = '';
    const target = new PhraseTextTarget(
      (text: string): void => {
        if (!this.voiceKeySaving) {
          this.cancelVoiceKeyFeedback();
          this.voiceKeyMessage = '';
          this.voiceKeyDraft += text;
        }
      },
      (count: number): void => {
        if (!this.voiceKeySaving) {
          this.cancelVoiceKeyFeedback();
          this.voiceKeyMessage = '';
          this.voiceKeyDraft = this.dropLastCharacters(this.voiceKeyDraft, count);
        }
      },
      (): void => { this.saveVoiceKeyEntry(); }
    );
    this.controller()?.setLocalTextTarget(target, true);
  }

  private saveVoiceKeyEntry(): void {
    this.saveVoiceKeyValue(this.voiceKeyDraft);
  }

  private async saveVoiceKeyValue(value: string): Promise<void> {
    if (this.voiceKeySaving) {
      return;
    }
    this.cancelVoiceKeyFeedback();
    const key = value.trim();
    if (key.length === 0) {
      this.showVoiceKeyFailure('请先粘贴或输入 API Key');
      return;
    }
    const controller = this.controller();
    if (controller === null) {
      this.showVoiceKeyFailure('输入法尚未就绪，请稍后重试');
      return;
    }
    this.voiceKeySaving = true;
    this.voiceKeyMessage = '正在验证并加密保存…';
    try {
      await controller.saveVoiceApiKey(key);
      this.voiceKeyDraft = '';
      this.voiceKeyMessage = '';
      this.showVoiceKeyFeedback('success', '');
    } catch (error) {
      const detail = (error as Error).message;
      this.showVoiceKeyFailure(typeof detail === 'string' && detail.length > 0
        ? detail : '保存失败，请重试');
    } finally {
      this.voiceKeySaving = false;
    }
  }

  private pasteVoiceKey(result: PasteButtonOnClickResult): void {
    if (this.voiceKeySaving) {
      return;
    }
    this.cancelVoiceKeyFeedback();
    if (result !== PasteButtonOnClickResult.SUCCESS) {
      this.showVoiceKeyFailure('无法读取剪贴板');
      return;
    }
    try {
      const key = this.controller()?.pasteVoiceApiKey() ?? '';
      if (key.length > 0) {
        this.voiceKeyDraft = key;
        this.voiceKeyMessage = '';
        this.saveVoiceKeyValue(key);
      } else {
        this.showVoiceKeyFailure('剪贴板中没有文字');
      }
    } catch (_error) {
      this.showVoiceKeyFailure('无法读取剪贴板');
    }
  }

  private cancelVoiceKeyEntry(): void {
    if (this.voiceKeySaving) {
      return;
    }
    this.closeVoiceKeyEntry();
  }

  private closeVoiceKeyEntry(): void {
    const shouldReturnToKeyboard = this.voiceKeyReturnToKeyboard;
    this.cancelVoiceKeyFeedback();
    this.controller()?.setLocalTextTarget(null);
    this.voiceKeyEditing = false;
    this.voiceKeySaving = false;
    this.voiceKeyDraft = '';
    this.voiceKeyMessage = '';
    this.voiceKeyReturnToKeyboard = false;
    if (shouldReturnToKeyboard) {
      this.controller()?.backPanelView();
    }
  }

  private cancelVoiceKeyFeedback(): void {
    if (this.voiceKeyFeedbackIconTimer >= 0) {
      clearTimeout(this.voiceKeyFeedbackIconTimer);
      this.voiceKeyFeedbackIconTimer = -1;
    }
    if (this.voiceKeyFeedbackExpandTimer >= 0) {
      clearTimeout(this.voiceKeyFeedbackExpandTimer);
      this.voiceKeyFeedbackExpandTimer = -1;
    }
    if (this.voiceKeyFeedbackDismissTimer >= 0) {
      clearTimeout(this.voiceKeyFeedbackDismissTimer);
      this.voiceKeyFeedbackDismissTimer = -1;
    }
    this.voiceKeyFeedbackKind = '';
    this.voiceKeyFeedbackDetail = '';
    this.voiceKeyFeedbackExpanded = false;
    this.voiceKeyFeedbackIconScale = 0.35;
  }

  private showVoiceKeyFailure(detail: string): void {
    this.voiceKeyMessage = '';
    this.showVoiceKeyFeedback('error', detail);
  }

  private showVoiceKeyFeedback(kind: string, detail: string): void {
    this.cancelVoiceKeyFeedback();
    this.voiceKeyFeedbackKind = kind;
    this.voiceKeyFeedbackDetail = detail;
    this.voiceKeyFeedbackExpanded = false;
    this.voiceKeyFeedbackIconScale = 0.35;
    this.voiceKeyFeedbackIconTimer = setTimeout(() => {
      this.voiceKeyFeedbackIconTimer = -1;
      if (this.voiceKeyFeedbackKind !== kind) {
        return;
      }
      this.voiceKeyFeedbackIconScale = 1;
    }, VOICE_KEY_FEEDBACK_ICON_DELAY_MS);
    this.voiceKeyFeedbackExpandTimer = setTimeout(() => {
      this.voiceKeyFeedbackExpandTimer = -1;
      if (this.voiceKeyFeedbackKind !== kind) {
        return;
      }
      this.voiceKeyFeedbackExpanded = true;
    }, VOICE_KEY_FEEDBACK_EXPAND_DELAY_MS);
    this.voiceKeyFeedbackDismissTimer = setTimeout(() => {
      this.voiceKeyFeedbackDismissTimer = -1;
      if (this.voiceKeyFeedbackKind !== kind) {
        return;
      }
      if (kind === 'success') {
        this.closeVoiceKeyEntry();
      } else {
        this.cancelVoiceKeyFeedback();
      }
    }, kind === 'success'
      ? VOICE_KEY_FEEDBACK_SUCCESS_DURATION_MS
      : VOICE_KEY_FEEDBACK_ERROR_DURATION_MS);
  }

  private beginVoiceHotwordsEntry(): void {
    this.clearActiveClipboardCandidate();
    this.voiceHotwordsEditing = true;
    this.voiceHotwordsSaving = false;
    this.voiceHotwordsDraft = this.voiceHotwords.join('，');
    this.voiceHotwordsMessage = '';
    const target = new PhraseTextTarget(
      (text: string): void => {
        if (!this.voiceHotwordsSaving) {
          this.voiceHotwordsMessage = '';
          this.voiceHotwordsDraft += text;
        }
      },
      (count: number): void => {
        if (!this.voiceHotwordsSaving) {
          this.voiceHotwordsMessage = '';
          this.voiceHotwordsDraft = this.dropLastCharacters(this.voiceHotwordsDraft, count);
        }
      },
      (): void => { this.saveVoiceHotwordsEntry(); }
    );
    this.controller()?.setLocalTextTarget(target, false);
  }

  private async saveVoiceHotwordsEntry(): Promise<void> {
    if (this.voiceHotwordsSaving) {
      return;
    }
    const controller = this.controller();
    if (controller === null) {
      this.voiceHotwordsMessage = '输入法尚未就绪，请稍后重试';
      return;
    }
    this.voiceHotwordsSaving = true;
    this.voiceHotwordsMessage = '正在保存…';
    try {
      const words = await controller.saveVoiceHotwords(this.voiceHotwordsDraft);
      controller.setLocalTextTarget(null);
      this.voiceHotwordsDraft = words.join('，');
      this.voiceHotwordsMessage = words.length > 0
        ? `已保存 ${words.length} 个语音热词`
        : '已清空语音热词';
      this.voiceHotwordsEditing = false;
    } catch (error) {
      const detail = (error as Error).message;
      this.voiceHotwordsMessage = typeof detail === 'string' && detail.length > 0
        ? detail : '语音热词保存失败，请重试';
    } finally {
      this.voiceHotwordsSaving = false;
    }
  }

  private async clearVoiceHotwords(): Promise<void> {
    if (this.voiceHotwordsSaving) {
      return;
    }
    const controller = this.controller();
    if (controller === null) {
      this.voiceHotwordsMessage = '输入法尚未就绪，请稍后重试';
      return;
    }
    try {
      await controller.saveVoiceHotwords('');
      this.voiceHotwordsDraft = '';
      this.voiceHotwordsMessage = '已清空语音热词';
    } catch (error) {
      const detail = (error as Error).message;
      this.voiceHotwordsMessage = typeof detail === 'string' && detail.length > 0
        ? detail : '语音热词清除失败';
    }
  }

  private voiceHotwordsBarText(): string {
    if (this.voiceHotwordsMessage.length > 0) {
      return this.voiceHotwordsMessage;
    }
    if (this.voiceHotwordsDraft.length === 0) {
      return '输入热词，用逗号或顿号分隔';
    }
    if (this.voiceHotwordsDraft.length <= 16) {
      return this.voiceHotwordsDraft;
    }
    return `…${this.voiceHotwordsDraft.substring(this.voiceHotwordsDraft.length - 16)}`;
  }

  private voiceGuideLinkUrl(line: string): string {
    if (line.indexOf(VOICE_KEY_CONSOLE_URL) >= 0) {
      return VOICE_KEY_CONSOLE_URL;
    }
    if (line.indexOf(VOICE_KEY_OFFICIAL_DOC_URL) >= 0) {
      return VOICE_KEY_OFFICIAL_DOC_URL;
    }
    return '';
  }

  private voiceGuideLinkLabel(line: string, url: string): string {
    const index = line.indexOf(url);
    if (index <= 0) {
      return line;
    }
    return line.substring(0, index).trim();
  }

  private openExternalUrl(url: string): void {
    const controller = this.controller();
    if (controller === null) {
      this.showOpenLinkFailure();
      return;
    }
    controller.openExternalUrl(url).catch((error: Error) => {
      hilog.warn(0x0001, 'TigerImePanel', 'open external url failed: %{public}s', error.message);
      this.showOpenLinkFailure();
    });
  }

  private showOpenLinkFailure(): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: '无法打开浏览器' });
    } catch (_error) {
      // Ignore toast failures when the UI context is unavailable.
    }
  }

  private updateNumber(name: string, current: number, delta: number, minimum: number, maximum: number): void {
    const controller = this.controller();
    if (controller === null) {
      return;
    }
    const next = Math.max(minimum, Math.min(maximum, current + delta));
    controller.setSettingNumber(name, next);
  }

  private canAdjustNumber(current: number, delta: number, minimum: number, maximum: number): boolean {
    const next = current + delta;
    return next >= minimum && next <= maximum;
  }

  private startDownload(): void {
    const controller = this.controller();
    this.confirmRemove = false;
    if (controller !== null) {
      controller.downloadModel();
    }
  }

  private pauseDownload(): void {
    const controller = this.controller();
    if (controller !== null) {
      controller.pauseModel();
    }
  }

  private verifyModel(): void {
    const controller = this.controller();
    this.confirmRemove = false;
    if (controller !== null) {
      controller.verifyModel();
    }
  }

  private removeModel(): void {
    const controller = this.controller();
    this.confirmRemove = false;
    if (controller !== null) {
      controller.removeModel();
    }
  }

  private clearLearning(): void {
    if (!this.confirmClearLearning) {
      this.confirmClearLearning = true;
      return;
    }
    const controller = this.controller();
    this.confirmClearLearning = false;
    if (controller === null) {
      return;
    }
    const ok = controller.clearLearning();
    this.learningNotice = ok ? '学习记录已清空' : '清空失败，请稍后重试';
  }

  build() {
    WithTheme({ colorMode: this.keyboardDarkMode ? ThemeColorMode.DARK : ThemeColorMode.LIGHT }) {
      Column() {
        if (this.schemePreparation.active) {
          this.KeyboardSchemePreparationView()
        } else if (!this.ready) {
          this.KeyboardUpdateGuideView()
        } else if (this.panelView === 'fullAccessGuide') {
          this.FullAccessGuideView()
        } else if (this.voiceKeyGuideVisible) {
          this.VoiceKeyGuideView()
        } else if (this.voiceKeyEditing) {
          this.VoiceKeyEntryView()
        } else if (this.voiceHotwordsEditing) {
          this.VoiceHotwordsEntryView()
        } else if (this.isManagementView()) {
          this.ManagementView()
        } else if (this.isCandidateWindowActive()) {
          this.CandidateWindow()
        } else {
          this.SoftKeyboard()
        }
      }
      .width('100%')
      .height('100%')
      .padding(this.isCandidateWindowActive()
        ? 0
        : {
            left: this.keyboardInsets.left,
            right: this.keyboardInsets.right,
            bottom: this.keyboardInsets.bottom
          })
      .backgroundColor(this.isCandidateWindowActive()
        ? Color.Transparent
        : (this.isManagementView() ? $r('app.color.bg_canvas') : this.keyboardDeckColor()))
    }
  }

  @Builder
  VoiceKeyEntryView() {
    Column() {
      if (this.nineKeyQuickSymbolsVisible) {
        this.SymbolRecommendationBar(true)
      } else if (this.voiceKeyFeedbackKind.length > 0) {
        this.VoiceKeyFeedbackBar()
      } else {
        Row({ space: 12 }) {
          Text('获取 Key ›')
            .fontSize(14)
            .fontColor($r('app.color.brand_primary'))
            .onClick(() => { this.voiceKeyGuideVisible = true; })
          Text(this.voiceKeyMessage.length > 0 ? this.voiceKeyMessage :
            (this.voiceKeyDraft.length > 0 ? '已输入 ' + this.voiceKeyDraft.length + ' 字符' : '粘贴或输入 Key'))
            .fontSize(14)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          PasteButton({
            text: PasteDescription.PASTE,
            buttonType: ButtonType.Capsule
          })
            .fontSize(13)
            .fontColor($r('app.color.brand_primary'))
            .backgroundColor($r('app.color.bg_surface'))
            .height(30)
            .onClick((_event: ClickEvent, result: PasteButtonOnClickResult) => this.pasteVoiceKey(result))
          Text('取消')
            .fontColor($r('app.color.text_secondary'))
            .opacity(this.voiceKeySaving ? 0.4 : 1)
            .onClick(() => this.cancelVoiceKeyEntry())
          Text(this.voiceKeySaving ? '保存中' : '保存')
            .fontColor($r('app.color.brand_primary'))
            .opacity(this.voiceKeySaving ? 0.4 : 1)
            .onClick(() => this.saveVoiceKeyEntry())
        }
        .width('100%')
        .height(KEYBOARD_BAR_HEIGHT)
        .padding({ left: 12, right: 12 })
      }
      if (this.symbolPanelMode) {
        this.SymbolPanel()
      } else if (this.symbolMode) {
        this.SymbolKeyboard()
      } else if (this.numberMode) {
        this.NumberKeyboard()
      } else {
        this.LetterKeyboard()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.keyboard_deck'))
  }

  @Builder
  VoiceKeyFeedbackBar() {
    Row() {
      Row({ space: 10 }) {
        Stack({ alignContent: Alignment.Center }) {
          KeyboardIcon({
            icon: this.voiceKeyFeedbackKind === 'success'
              ? $r('app.media.ic_check_line') : $r('app.media.ic_alert_circle_line'),
            tint: $r('app.color.text_inverse'),
            iconSize: 22
          })
        }
        .width(32)
        .height(32)
        .borderRadius(16)
        .backgroundColor(this.voiceKeyFeedbackKind === 'success'
          ? $r('app.color.success_primary') : $r('app.color.text_danger'))
        .scale({ x: this.voiceKeyFeedbackIconScale, y: this.voiceKeyFeedbackIconScale })
        .animation({ duration: 220, curve: Curve.EaseOut })

        if (this.voiceKeyFeedbackKind === 'error') {
          Column({ space: 1 }) {
            Text('API Key 保存失败')
              .fontSize(13)
              .lineHeight(18)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_inverse'))
              .maxLines(1)
            Text(this.voiceKeyFeedbackDetail)
              .fontSize(11)
              .lineHeight(15)
              .fontColor($r('app.color.text_inverse'))
              .opacity(0.92)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          .opacity(this.voiceKeyFeedbackExpanded ? 1 : 0)
          .translate({ x: this.voiceKeyFeedbackExpanded ? 0 : -8 })
          .animation({ duration: 220, delay: 80, curve: Curve.EaseOut })
        } else {
          Text('API Key 保存成功并生效')
            .fontSize(14)
            .lineHeight(20)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_inverse'))
            .maxLines(1)
            .opacity(this.voiceKeyFeedbackExpanded ? 1 : 0)
            .translate({ x: this.voiceKeyFeedbackExpanded ? 0 : -8 })
            .animation({ duration: 220, delay: 80, curve: Curve.EaseOut })
        }
      }
      .width(this.voiceKeyFeedbackExpanded ? '100%' : '40vp')
      .height(40)
      .padding({ left: 4, right: this.voiceKeyFeedbackExpanded ? 16 : 4 })
      .borderRadius(20)
      .backgroundColor(this.voiceKeyFeedbackKind === 'success'
        ? $r('app.color.success_primary') : $r('app.color.text_danger'))
      .clip(true)
      .animation({ duration: 280, curve: Curve.EaseOut })
    }
    .width('100%')
    .height(KEYBOARD_BAR_HEIGHT)
    .padding({ left: 12, right: 12 })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(this.voiceKeyFeedbackKind === 'success'
      ? 'API Key 保存成功并生效' : 'API Key 保存失败，' + this.voiceKeyFeedbackDetail)
  }

  @Builder
  VoiceHotwordsCaptureBar() {
    Row({ space: 8 }) {
      Text('语音热词')
        .fontSize(12)
        .lineHeight(16)
        .fontColor($r('app.color.text_secondary'))
        .width(52)
        .maxLines(1)
      Row() {
        Text(this.voiceHotwordsBarText())
          .fontSize(14)
          .lineHeight(20)
          .fontColor(this.voiceHotwordsMessage.length > 0
            ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .layoutWeight(1)
      .height(34)
      .padding({ left: 10, right: 10 })
      .justifyContent(FlexAlign.Start)
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.bg_control'))
      .borderRadius(10)
      Text('取消')
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
        .opacity(this.voiceHotwordsSaving ? 0.4 : 1)
        .onClick(() => this.goBack())
      Text(this.voiceHotwordsSaving ? '保存中' : '保存')
        .fontSize(13)
        .fontColor($r('app.color.brand_primary'))
        .opacity(this.voiceHotwordsSaving ? 0.4 : 1)
        .onClick(() => { this.saveVoiceHotwordsEntry(); })
    }
    .width('100%')
    .height(KEYBOARD_BAR_HEIGHT)
    .padding({ left: 12, right: 12 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.keyboard_deck'))
  }

  @Builder
  VoiceHotwordsEntryView() {
    Column() {
      if (this.nineKeyQuickSymbolsVisible) {
        this.SymbolRecommendationBar(true)
      } else if (this.snapshot.raw.length > 0 || this.snapshot.candidates.length > 0) {
        this.CandidateBar()
      } else {
        this.VoiceHotwordsCaptureBar()
      }
      if (this.symbolPanelMode) {
        this.SymbolPanel()
      } else if (this.symbolMode) {
        this.SymbolKeyboard()
      } else if (this.numberMode) {
        this.NumberKeyboard()
      } else {
        this.LetterKeyboard()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.keyboard_deck'))
  }

  @Builder
  VoiceKeyGuideView() {
    Column() {
      Row({ space: 12 }) {
        this.ClipboardCircleButton($r('app.media.ic_chevron_left_line'), $r('app.color.text_secondary'), 20,
          '返回', () => {
            this.goBack();
          })
        Text('获取语音 API Key')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
      }
      .height(KEYBOARD_BAR_HEIGHT)
      .width('100%')
      .padding({ left: 12, right: 12 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column({ space: 12 }) {
          Text(VOICE_KEY_GUIDE_INTRO)
            .fontSize(14)
            .lineHeight(21)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          ForEach(VOICE_KEY_GUIDE_SECTIONS, (section: VoiceKeyGuideSection) => {
            Column({ space: 6 }) {
              Text(section.heading)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
              ForEach(section.lines, (line: string) => {
                if (this.voiceGuideLinkUrl(line).length > 0) {
                  Column({ space: 2 }) {
                    Text(this.voiceGuideLinkLabel(line, this.voiceGuideLinkUrl(line)))
                      .fontSize(13)
                      .lineHeight(19)
                      .fontColor($r('app.color.text_secondary'))
                      .width('100%')
                    Row() {
                      Text(this.voiceGuideLinkUrl(line))
                        .fontSize(13)
                        .lineHeight(19)
                        .fontColor($r('app.color.brand_primary'))
                        .decoration({ type: TextDecorationType.Underline, color: $r('app.color.brand_primary') })
                        .layoutWeight(1)
                    }
                    .width('100%')
                    .padding({ top: 2, bottom: 2 })
                    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
                    .accessibilityText(`在浏览器打开 ${this.voiceGuideLinkUrl(line)}`)
                    .onClick(() => {
                      this.openExternalUrl(this.voiceGuideLinkUrl(line));
                    })
                  }
                  .width('100%')
                  .alignItems(HorizontalAlign.Start)
                } else {
                  Text(line)
                    .fontSize(13)
                    .lineHeight(19)
                    .fontColor($r('app.color.text_secondary'))
                    .width('100%')
                }
              }, (line: string) => line)
            }
            .width('100%')
            .padding(12)
            .backgroundColor($r('app.color.bg_surface'))
            .borderRadius(12)
          }, (section: VoiceKeyGuideSection) => section.heading)
        }
        .width('100%')
        .padding({ left: 12, right: 12, bottom: 16 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
  }

  @Builder
  FullAccessGuideView() {
    FullAccessGuide({
      featureName: this.fullAccessFeature,
      onOpenSettings: (): Promise<boolean> => {
        const controller = this.controller();
        return controller === null ? Promise.resolve(false) : controller.openFullAccessSettings();
      },
      onClose: (): void => {
        this.controller()?.backPanelView();
      }
    })
  }

  @Builder
  KeyboardSchemePreparationView() {
    Column({ space: 12 }) {
      LoadingProgress()
        .width(36)
        .height(36)
        .color($r('app.color.brand_primary'))
      Text(schemePreparationTitle(this.schemePreparation))
        .fontSize(18)
        .lineHeight(27)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .textAlign(TextAlign.Center)
      Text(schemePreparationStatus(this.schemePreparation))
        .fontSize(13)
        .lineHeight(20)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
      Text('请不要切换页面或退出应用\n以免码表准备中断')
        .fontSize(13)
        .lineHeight(20)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
        .margin({ top: 4 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor($r('app.color.bg_canvas'))
    .accessibilityGroup(true)
    .accessibilityText(`${schemePreparationTitle(this.schemePreparation)}，请不要切换页面或退出应用，以免码表准备中断`)
  }

  @Builder
  KeyboardUpdateGuideView() {
    Column() {
      Column({ space: 8 }) {
        Text('输入法有更新')
          .fontSize(20)
          .lineHeight(30)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .textAlign(TextAlign.Center)
        Column({ space: 0 }) {
          Text('长按左下角地球图标，切换到其它输入法')
            .fontSize(14)
            .lineHeight(21)
            .fontColor($r('app.color.text_secondary'))
            .textAlign(TextAlign.Center)
          Text('再长按切回寅虎输入法')
            .fontSize(14)
            .lineHeight(21)
            .fontColor($r('app.color.text_secondary'))
            .textAlign(TextAlign.Center)
        }
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .padding({ left: 24, right: 24, top: UPDATE_GUIDE_TEXT_TOP })
      .alignItems(HorizontalAlign.Center)

      Stack({ alignContent: Alignment.TopStart }) {
        if (this.updateGuideArrowArea !== null) {
          Path({
            width: this.guideArrowPanelWidth(),
            height: this.guideArrowHeight(),
            commands: this.guideArrowShaftPath()
          })
            .position({ left: -this.keyboardInsets.left, top: 0 })
            .fillOpacity(0)
            .stroke($r('app.color.brand_primary'))
            .strokeWidth(2.5)
            .strokeLineCap(LineCapStyle.Round)
            .strokeDashArray([6, 6])
          Path({
            width: this.guideArrowPanelWidth(),
            height: this.guideArrowHeight(),
            commands: this.guideArrowHeadPath()
          })
            .position({ left: -this.keyboardInsets.left, top: 0 })
            .fillOpacity(0)
            .stroke($r('app.color.brand_primary'))
            .strokeWidth(2.5)
            .strokeLineCap(LineCapStyle.Round)
            .strokeLineJoin(LineJoinStyle.Round)
        }
      }
      .width('100%')
      .layoutWeight(1)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
      .onAreaChange((_oldArea: Area, area: Area) => {
        this.updateGuideArrowArea = area;
      })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
  }

  private guideArrowWidth(): number {
    return Math.max(0, Number(this.updateGuideArrowArea?.width ?? 0));
  }

  private guideArrowHeight(): number {
    return Math.max(0, Number(this.updateGuideArrowArea?.height ?? 0));
  }

  private guideArrowPanelWidth(): number {
    return this.guideArrowWidth() + this.keyboardInsets.left + this.keyboardInsets.right;
  }

  private guideArrowGlobeX(): number {
    const insetTarget = this.keyboardInsets.left - UPDATE_GUIDE_SIDE_GLOBE_CENTER_INSET;
    return Math.max(UPDATE_GUIDE_GLOBE_CENTER_X, insetTarget);
  }

  private guideArrowUsesSideGlobe(): boolean {
    return this.guideArrowGlobeX() < this.keyboardInsets.left - 8;
  }

  private guideArrowStartX(): number {
    return this.keyboardInsets.left + this.guideArrowWidth() / 2;
  }

  private guideArrowStartY(): number {
    return 10;
  }

  private guideArrowEndX(): number {
    const startX = this.guideArrowStartX();
    const globeX = this.guideArrowGlobeX();
    const target = this.guideArrowUsesSideGlobe()
      ? globeX + UPDATE_GUIDE_ARROW_TIP_OFFSET : globeX;
    return Math.max(UPDATE_GUIDE_ARROW_TIP_OFFSET,
      Math.min(startX - 40, Math.min(this.guideArrowPanelWidth() - UPDATE_GUIDE_ARROW_TIP_OFFSET, target)));
  }

  private guideArrowEndY(): number {
    const startY = this.guideArrowStartY();
    const height = this.guideArrowHeight();
    if (this.guideArrowUsesSideGlobe()) {
      const aboveContentBottom = Math.max(0,
        UPDATE_GUIDE_SIDE_GLOBE_CENTER_BOTTOM - this.keyboardInsets.bottom);
      return Math.min(height - 2, Math.max(startY + 28, height - aboveContentBottom));
    }
    return Math.max(startY + 28, height - 2);
  }

  private guideArrowControl1X(): number {
    return this.guideArrowStartX();
  }

  private guideArrowControl1Y(): number {
    const startY = this.guideArrowStartY();
    const endY = this.guideArrowEndY();
    const handle = Math.max(14, (endY - startY) * 0.5);
    return startY + handle;
  }

  private guideArrowControl2X(): number {
    const endX = this.guideArrowEndX();
    if (!this.guideArrowUsesSideGlobe()) {
      return endX;
    }
    const startX = this.guideArrowStartX();
    return endX + Math.max(24, (startX - endX) * 0.38);
  }

  private guideArrowControl2Y(): number {
    const endY = this.guideArrowEndY();
    if (this.guideArrowUsesSideGlobe()) {
      return endY;
    }
    const startY = this.guideArrowStartY();
    const handle = Math.max(14, (endY - startY) * 0.5);
    return endY - handle;
  }

  private guideArrowShaftPath(): string {
    const ui = this.getUIContext();
    const height = this.guideArrowHeight();
    if (this.guideArrowWidth() <= 0 || height <= 0) {
      return '';
    }
    const startX = this.guideArrowStartX();
    const startY = this.guideArrowStartY();
    const endX = this.guideArrowEndX();
    const endY = this.guideArrowEndY();
    const control1X = this.guideArrowControl1X();
    const control1Y = this.guideArrowControl1Y();
    const control2X = this.guideArrowControl2X();
    const control2Y = this.guideArrowControl2Y();
    return `M${ui.vp2px(startX).toFixed(2)} ${ui.vp2px(startY).toFixed(2)} ` +
      `C${ui.vp2px(control1X).toFixed(2)} ${ui.vp2px(control1Y).toFixed(2)} ` +
      `${ui.vp2px(control2X).toFixed(2)} ${ui.vp2px(control2Y).toFixed(2)} ` +
      `${ui.vp2px(endX).toFixed(2)} ${ui.vp2px(endY).toFixed(2)}`;
  }

  private guideArrowHeadPath(): string {
    const ui = this.getUIContext();
    const width = this.guideArrowWidth();
    const height = this.guideArrowHeight();
    if (width <= 0 || height <= 0) {
      return '';
    }
    const endX = this.guideArrowEndX();
    const endY = this.guideArrowEndY();
    const control2X = this.guideArrowControl2X();
    const control2Y = this.guideArrowControl2Y();
    const backX = control2X - endX;
    const backY = control2Y - endY;
    const backLength = Math.sqrt(backX * backX + backY * backY);
    const unitX = backLength > 0 ? backX / backLength : 1;
    const unitY = backLength > 0 ? backY / backLength : 0;
    const headLength = Math.max(10, Math.min(16, Math.min(width, height) * 0.09));
    const angle = 0.55;
    const cos = Math.cos(angle);
    const sin = Math.sin(angle);
    const barb1X = endX + (unitX * cos - unitY * sin) * headLength;
    const barb1Y = endY + (unitY * cos + unitX * sin) * headLength;
    const barb2X = endX + (unitX * cos + unitY * sin) * headLength;
    const barb2Y = endY + (unitY * cos - unitX * sin) * headLength;
    return `M${ui.vp2px(barb1X).toFixed(2)} ${ui.vp2px(barb1Y).toFixed(2)} ` +
      `L${ui.vp2px(endX).toFixed(2)} ${ui.vp2px(endY).toFixed(2)} ` +
      `L${ui.vp2px(barb2X).toFixed(2)} ${ui.vp2px(barb2Y).toFixed(2)}`;
  }

  @Builder
  SwipeFeedbackBar() {
    Row({ space: 8 }) {
      KeyboardIcon({
        icon: $r('app.media.ic_chevron_left_line'),
        iconSize: 22,
        tint: $r('app.color.brand_primary')
      })
        .opacity(this.swipeFeedbackArrowLit ? 1 : 0.25)
      Text(this.swipeFeedbackText)
        .fontSize(16)
        .lineHeight(24)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
      KeyboardIcon({
        icon: $r('app.media.ic_chevron_right_line'),
        iconSize: 22,
        tint: $r('app.color.brand_primary')
      })
        .opacity(this.swipeFeedbackArrowLit ? 1 : 0.25)
    }
    .width('100%')
    .height(KEYBOARD_BAR_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.keyboardBarColor(true, false))
    .hitTestBehavior(HitTestMode.None)
    .zIndex(20)
    .accessibilityText(this.swipeFeedbackText)
  }

  @Builder
  SoftKeyboard() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        if (this.candidatesExpanded && this.hasCandidateContent()) {
          this.ExpandedCandidatePanel()
        } else if (this.phraseEditorField.length > 0) {
          if (this.nineKeyQuickSymbolsVisible) {
            this.SymbolRecommendationBar(true)
          } else if (this.phraseEditorField === 'text' &&
            (this.snapshot.raw.length > 0 || this.snapshot.candidates.length > 0)) {
            this.CandidateBar()
          } else {
            this.PhraseCaptureBar()
          }
          if (this.symbolPanelMode) {
            this.SymbolPanel()
          } else if (this.symbolMode) {
            this.SymbolKeyboard()
          } else if (this.numberMode) {
            this.NumberKeyboard()
          } else {
            this.LetterKeyboard()
          }
        } else if (this.clipboardPanelVisible) {
          if (this.phraseEditorVisible) {
            this.PhraseEditorPanel()
          } else {
            this.ClipboardPhrasePanel()
          }
        } else if (this.emojiPanelVisible && !this.privateInput) {
          this.EmojiPanel()
        } else {
          if (!this.symbolPanelMode) {
            if (this.nineKeyQuickSymbolsVisible) {
              this.SymbolRecommendationBar(true)
            } else if (this.privateInput) {
              this.CandidateBar()
            } else if (this.symbolMode && this.symbolRecommendationsVisible) {
              this.SymbolRecommendationBar(false)
            } else if (this.snapshot.raw.length > 0 || this.hasCandidateContent() ||
              this.hasClipboardCandidate()) {
              this.CandidateBar()
            } else {
              this.KeyboardToolbar()
            }
          }
          if (this.symbolPanelMode) {
            this.SymbolPanel()
          } else if (this.symbolMode) {
            this.SymbolKeyboard()
          } else if (this.numberMode) {
            this.NumberKeyboard()
          } else {
            this.LetterKeyboard()
          }
        }
      }
      .width('100%')
      .height('100%')
      .enabled(!this.voiceContinuous)

      if (this.swipeFeedbackActive) {
        this.SwipeFeedbackBar()
      }

      if (this.voiceState !== 'idle' && !this.isVoiceCaptureState()) {
        this.VoiceStatusBar()
      }

      if (this.isVoiceCaptureState() && this.voiceOverlayHeight() > 0 && this.voicePanelWidth() > 0) {
        this.VoiceInputOverlay()
      }

      if (this.gestureBubble !== null && this.keyboardArea !== null) {
        KeyboardGestureBubble({ bubble: this.gestureBubble, keyboardArea: this.keyboardArea })
      }

      if (this.letterSelectionVisible && this.letterSelectionGroup.length > 1) {
        Row() {
          ForEach(this.letterSelectionGroup.split(''), (letter: string, index: number) => {
            Text(letter.toUpperCase())
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.letterSelectionIndex === index
                ? $r('app.color.text_inverse') : $r('app.color.text_primary'))
              .textAlign(TextAlign.Center)
              .width(32)
              .height(36)
              .backgroundColor(this.letterSelectionIndex === index
                ? $r('app.color.brand_primary') : Color.Transparent)
              .borderRadius(8)
          }, (letter: string, index: number) => `${index}-${letter}`)
        }
        .padding({ left: 8, right: 8, top: 6, bottom: 6 })
        .backgroundColor($r('app.color.bg_surface_elevated'))
        .borderRadius(14)
        .shadow({ radius: 16, color: $r('app.color.keyboard_key_shadow'), offsetX: 0, offsetY: 4 })
        .position({ x: this.letterSelectionOverlayX(), y: this.letterSelectionOverlayY() })
        .zIndex(30)
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, area: Area) => {
      this.keyboardArea = area;
    })
    .linearGradient({
      direction: GradientDirection.Bottom,
      colors: [[this.keyboardDeckColor(), 0.82], [
        this.keyboardInsets.extended ? this.keyboardDeckColor() :
          (this.keyboardImmersive ? Color.Transparent : $r('app.color.keyboard_bottom_edge')), 1
      ]]
    })
  }

  private expressionRowHeight(): number {
    const height = Number(this.keyboardArea?.height ?? 268);
    return Math.max(1, (height - EMOJI_HEADER_HEIGHT - KEYBOARD_BAR_HEIGHT) / EMOJI_ROWS);
  }

  private expressionCellWidth(): number {
    const width = Number(this.keyboardArea?.width ?? 336);
    const columns = this.kaomojiMode ? KAOMOJI_COLUMNS : EMOJI_VISIBLE_COLUMNS;
    return Math.max(1, (width - 2 * EMOJI_PANEL_PADDING) / columns);
  }

  private emojiCategorySlotWidth(): number {
    const width = Number(this.keyboardArea?.width ?? 336);
    return Math.max(1, (width - TOOLBAR_EDGE_WIDTH) / EMOJI_VISIBLE_CATEGORIES);
  }

  @Builder
  EmojiPanel() {
    Column() {
      Row({ space: 8 }) {
        this.ClipboardCircleButton($r('app.media.ic_close_circle_line'), $r('app.color.text_secondary'), 20,
          '关闭表情', () => {
            triggerKeyHaptic();
            this.closeEmojiPanel(true);
          })
        Text(this.expressionCategoryLabel(this.emojiCategoryIndex))
          .layoutWeight(1)
          .fontSize('15vp')
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 2 }) {
          this.ExpressionModeTab('Emoji', false)
          this.ExpressionModeTab('颜文字', true)
        }
        .padding(2)
        .borderRadius(16)
        .backgroundColor($r('app.color.keyboard_function'))
      }
      .width('100%')
      .height(EMOJI_HEADER_HEIGHT)
      .padding({ left: 12, right: 10 })

      if (this.kaomojiMode) {
        Scroll(this.kaomojiGridScroller) {
          Column() {
            ForEach(this.expressionGroups(this.emojiCategoryIndex === 0 && this.recentKaomoji.length > 0
              ? this.recentKaomoji : KAOMOJI_CATEGORIES[this.emojiCategoryIndex].items, KAOMOJI_COLUMNS),
              (group: string[]) => {
              Row() {
                ForEach(group, (item: string) => {
                  this.ExpressionCell(item)
                }, (item: string) => item)
              }
              .width('100%')
              .justifyContent(FlexAlign.Start)
            }, (group: string[]) => group.join('\u0000'))
          }
          .width('100%')
          .padding({ left: EMOJI_PANEL_PADDING, right: EMOJI_PANEL_PADDING })
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.None)
      } else {
        Row() {
          Scroll(this.emojiGridScroller) {
            Row() {
              ForEach(EMOJI_CATEGORIES, (_category: EmojiCategory, index: number) => {
                this.EmojiGridSection(this.emojiItems(index))
              }, (category: EmojiCategory) => category.label)
            }
            .height('100%')
          }
          .width('100%')
          .height('100%')
          .align(Alignment.TopStart)
          .clip(true)
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.None)
          .onDidScroll(() => this.syncEmojiCategory(this.emojiCategoryAtViewportCenter()))
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: EMOJI_PANEL_PADDING, right: EMOJI_PANEL_PADDING })
      }

      this.ExpressionCategoryBar()
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  EmojiGridSection(items: string[]) {
    Row() {
      ForEach(this.expressionGroups(items, EMOJI_ROWS), (group: string[]) => {
        Column() {
          ForEach(group, (item: string) => {
            this.ExpressionCell(item)
          }, (item: string) => item)
        }
        .height('100%')
      }, (group: string[]) => group.join('\u0000'))
    }
    .height('100%')
    .width(this.emojiSectionWidth(items))
    .justifyContent(FlexAlign.Start)
  }

  @Builder
  ExpressionModeTab(label: string, kaomoji: boolean) {
    Text(label)
      .height(28)
      .constraintSize({ minWidth: 58 })
      .padding({ left: 10, right: 10 })
      .textAlign(TextAlign.Center)
      .fontSize('13vp')
      .fontWeight(this.kaomojiMode === kaomoji ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.kaomojiMode === kaomoji ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
      .backgroundColor(this.kaomojiMode === kaomoji ? $r('app.color.bg_control') : Color.Transparent)
      .borderRadius(14)
      .accessibilitySelected(this.kaomojiMode === kaomoji)
      .onClick(() => this.selectExpressionMode(kaomoji))
  }

  @Builder
  ExpressionCell(text: string) {
    Row() {
      Text(text)
        .width('100%')
        .height('100%')
        .textAlign(TextAlign.Center)
        .fontSize(this.kaomojiMode ? '15vp' : '29vp')
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .borderRadius(KEY_RADIUS)
        .backgroundColor(this.kaomojiMode ? $r('app.color.bg_control') : Color.Transparent)
    }
    .width(this.expressionCellWidth())
    .height(this.expressionRowHeight())
    .padding(this.kaomojiMode ? 2 : 0)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
    .onClick(() => this.insertExpression(text))
  }

  @Builder
  ExpressionCategoryBar() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll(this.emojiCategoryScroller) {
        Row() {
          ForEach(this.expressionCategories(), (category: EmojiCategory, index: number) => {
            Row() {
              Row() {
                if (category.icon !== undefined) {
                  KeyboardIcon({
                    icon: category.icon,
                    iconSize: TOOLBAR_ICON_SIZE,
                    tint: this.emojiCategoryIndex === index ? $r('app.color.brand_primary')
                      : $r('app.color.text_secondary')
                  })
                } else {
                  Text(category.marker)
                    .fontSize('11vp')
                    .fontColor(this.emojiCategoryIndex === index ? $r('app.color.brand_primary')
                      : $r('app.color.text_secondary'))
                    .maxLines(1)
                }
              }
              .width('100%')
              .height(EMOJI_CATEGORY_HEIGHT)
              .justifyContent(FlexAlign.Center)
              .borderRadius(KEY_RADIUS)
              .backgroundColor(this.emojiCategoryIndex === index
                ? $r('app.color.keyboard_function') : Color.Transparent)
            }
            .width(this.emojiCategorySlotWidth())
            .height(KEYBOARD_BAR_HEIGHT)
            .padding({ left: 2, right: 2 })
            .accessibilityText(this.expressionCategoryLabel(index))
            .accessibilitySelected(this.emojiCategoryIndex === index)
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
            .onClick(() => this.selectExpressionCategory(index))
          }, (category: EmojiCategory) => category.label)
        }
        .width(TOOLBAR_EDGE_WIDTH + this.expressionCategories().length * this.emojiCategorySlotWidth())
        .height(KEYBOARD_BAR_HEIGHT)
        .padding({ right: TOOLBAR_EDGE_WIDTH })
      }
      .width('100%')
      .height(KEYBOARD_BAR_HEIGHT)
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)

      this.KeyboardEdgeFade(false, 0, KEYBOARD_BAR_HEIGHT, false)

      Row() {
        KeyboardIcon({
          icon: $r('app.media.ic_backspace_line'),
          iconSize: TOOLBAR_ICON_SIZE,
          tint: $r('app.color.text_secondary')
        })
      }
      .width(TOOLBAR_EDGE_WIDTH)
      .height(KEYBOARD_BAR_HEIGHT)
      .justifyContent(FlexAlign.Center)
      .position({ right: 0, top: 0 })
      .zIndex(2)
      .accessibilityText('删除')
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
      .onClick(() => {
        triggerKeyHaptic();
        this.controller()?.backspace();
      })
    }
    .width('100%')
    .height(KEYBOARD_BAR_HEIGHT)
    .backgroundColor(this.keyboardBarColor(false, false))
  }

  @Builder
  SymbolRecommendationBar(nineKey: boolean) {
    Row() {
      ForEach(nineKey ? NINE_KEY_QUICK_SYMBOLS : SYMBOL_RECOMMENDATIONS, (symbol: string) => {
        Row() {
          Text(symbol)
            .fontSize(18)
            .lineHeight(24)
            .fontColor($r('app.color.text_primary'))
            .textAlign(TextAlign.Center)
            .maxLines(1)
        }
        .layoutWeight(1)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .borderRadius(8)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            triggerKeyHaptic();
          }
        })
        .accessibilityText(`推荐符号 ${symbol}`)
        .onClick(() => {
          if (nineKey) {
            this.nineKeyQuickSymbolsVisible = false;
          }
          this.pressSymbol(symbol);
        })
      }, (symbol: string) => symbol)

      Row() {
        KeyboardIcon({
          icon: $r('app.media.ic_close_circle_line'),
          tint: $r('app.color.text_secondary')
        })
      }
      .width(TOOLBAR_EDGE_WIDTH)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .borderWidth({ left: 1 })
      .borderColor($r('app.color.keyboard_key_edge'))
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
      .accessibilityText('关闭推荐符号')
      .onClick(() => {
        if (nineKey) {
          this.nineKeyQuickSymbolsVisible = false;
        } else {
          this.symbolRecommendationsVisible = false;
        }
      })
    }
    .width('100%')
    .height(nineKey ? KEYBOARD_BAR_HEIGHT : SYMBOL_RECOMMENDATION_HEIGHT)
    .padding({ left: 4 })
  }

  @Builder
  KeyboardToolbar() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row() {
        Scroll() {
          Row() {
            ForEach(this.toolbarShortcuts(), (shortcut: KeyboardShortcut) => {
              Row() {
                KeyboardIcon({
                  icon: shortcut.icon,
                  iconSize: TOOLBAR_ICON_SIZE,
                  tint: this.shortcutTint(shortcut.id)
                })
              }
              .width(this.toolbarSlotWidth())
              .height(KEYBOARD_BAR_HEIGHT)
              .justifyContent(FlexAlign.Center)
              .enabled(shortcut.enabled !== false)
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
              .accessibilityText(shortcut.label)
              .onClick(() => {
                this.runKeyboardShortcut(shortcut.id);
              })
            }, (shortcut: KeyboardShortcut) => shortcut.id)
          }
          .width(this.toolbarShortcuts().length * this.toolbarSlotWidth())
          .height(KEYBOARD_BAR_HEIGHT)
        }
        .layoutWeight(1)
        .height(KEYBOARD_BAR_HEIGHT)
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.None)
        .clip(true)
      }
      .width('100%')
      .height(KEYBOARD_BAR_HEIGHT)
      .padding({ left: TOOLBAR_EDGE_WIDTH, right: TOOLBAR_EDGE_WIDTH })

      this.KeyboardEdgeFade(true, 0, KEYBOARD_BAR_HEIGHT, false)
      this.KeyboardEdgeFade(false, 0, KEYBOARD_BAR_HEIGHT, false)

      Row() {
        Image($r('app.media.foreground'))
          .width(TOOLBAR_APP_ICON_SIZE)
          .height(TOOLBAR_APP_ICON_SIZE)
          .objectFit(ImageFit.Contain)
          .draggable(false)
          .accessibilityLevel('no')
      }
      .width(TOOLBAR_EDGE_WIDTH)
      .height(KEYBOARD_BAR_HEIGHT)
      .justifyContent(FlexAlign.Center)
      .position({ left: 0, top: 0 })
      .zIndex(2)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
      .accessibilityText('虎码设置')
      .onClick(() => {
        this.openPanel('settings');
      })

      this.HideKeyboardButton(KEYBOARD_BAR_HEIGHT, 0)
    }
    .width('100%')
    .height(KEYBOARD_BAR_HEIGHT)
    .backgroundColor(this.keyboardBarColor(false, false))
  }

  @Builder
  ClipboardCircleButton(icon: Resource, tint: Resource, iconSize: number, label: string, onTap: () => void) {
    Row() {
      KeyboardIcon({ icon: icon, tint: tint, iconSize: iconSize })
    }
    .width(32)
    .height(32)
    .borderRadius(16)
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.keyboard_function'))
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(label)
    .onClick(() => {
      onTap();
    })
  }

  @Builder
  ToolbarCustomizeButton() {
    Row({ space: 5 }) {
      KeyboardIcon({
        icon: $r('app.media.ic_toolbar_customize_line'),
        tint: $r('app.color.text_secondary'),
        iconSize: 16
      })
      Text('定制工具栏')
        .fontSize(13)
        .lineHeight(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
    }
    .height(32)
    .padding({ left: 10, right: 12 })
    .borderRadius(16)
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.keyboard_function'))
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
    .accessibilityText('定制工具栏')
    .onClick(() => {
      this.openToolbarCustomization();
    })
  }

  @Builder
  ToolbarSaveButton() {
    Row() {
      KeyboardIcon({
        icon: $r('app.media.ic_check_line'),
        tint: this.toolbarDraftDirty()
          ? $r('app.color.brand_primary') : $r('app.color.text_disabled'),
        iconSize: 20
      })
    }
    .width(32)
    .height(32)
    .borderRadius(16)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.toolbarDraftDirty()
      ? $r('app.color.brand_soft') : $r('app.color.keyboard_function'))
    .enabled(this.toolbarDraftDirty())
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(this.toolbarDraftDirty() ? '保存工具栏设置' : '工具栏设置无改动')
    .onClick(() => {
      this.saveToolbarCustomization();
    })
  }

  @Builder
  ToolbarCustomizeStrip() {
    Scroll(this.toolbarCustomizeScroller) {
      Row({ space: TOOLBAR_CUSTOMIZE_SLOT_GAP }) {
        ForEach(this.toolbarDraftIds, (id: string, index: number) => {
          if (this.toolbarShortcutById(id) !== null) {
            this.ToolbarShortcutPreview(this.toolbarShortcutById(id) as KeyboardShortcut, index)
          }
        }, (id: string) => id)
      }
      .width(this.toolbarCustomizeContentWidth())
      .height(52)
    }
    .layoutWeight(1)
    .height(52)
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.None)
    .enableScrollInteraction(this.toolbarDragIndex < 0 && !this.toolbarDragSettling)
    .onAreaChange((_oldArea: Area, area: Area) => {
      this.toolbarCustomizeViewportWidth = Number(area.width);
      this.toolbarCustomizeViewportLeft = Number(area.globalPosition.x);
    })
    .accessibilityText('工具栏预览，可左右滑动')
  }

  @Builder
  ClipboardTabSwitch() {
    Row() {
      Row() {
        Text('剪贴板')
          .fontSize(14)
          .lineHeight(20)
          .fontWeight(this.clipboardTab === 0 ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.clipboardTab === 0 ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
      }
      .layoutWeight(1)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.clipboardTab === 0 ? $r('app.color.bg_control') : Color.Transparent)
      .borderRadius(15)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
      .accessibilityText('剪贴板')
      .onClick(() => {
        this.selectClipboardTab(0);
      })

      Row() {
        Text('常用语')
          .fontSize(14)
          .lineHeight(20)
          .fontWeight(this.clipboardTab === 1 ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.clipboardTab === 1 ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
      }
      .layoutWeight(1)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.clipboardTab === 1 ? $r('app.color.bg_control') : Color.Transparent)
      .borderRadius(15)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
      .accessibilityText('常用语')
      .onClick(() => {
        this.selectClipboardTab(1);
      })
    }
    .width(168)
    .height(36)
    .padding(3)
    .backgroundColor($r('app.color.keyboard_function'))
    .borderRadius(18)
  }

  @Builder
  ClipboardPanelHeader() {
    Row() {
      Row() {
        if (this.phraseManageVisible) {
          this.ClipboardCircleButton($r('app.media.ic_chevron_left_line'), $r('app.color.text_secondary'), 20,
            '返回常用语', () => {
              this.phraseManageVisible = false;
            })
        } else {
          this.ClipboardCircleButton($r('app.media.ic_close_circle_line'), $r('app.color.text_secondary'), 20,
            '关闭剪贴板', () => {
              this.closeClipboardPanel(true);
            })
        }
      }
      .layoutWeight(1)
      .justifyContent(FlexAlign.Start)

      if (this.phraseManageVisible) {
        Text('常用语管理')
          .fontSize(16)
          .lineHeight(22)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
      } else {
        this.ClipboardTabSwitch()
      }

      Row({ space: 8 }) {
        if (this.phraseManageVisible) {
          Row() {
            Text('完成')
              .fontSize(13)
              .lineHeight(20)
              .fontColor($r('app.color.text_secondary'))
          }
          .height(32)
          .padding({ left: 12, right: 12 })
          .borderRadius(16)
          .backgroundColor($r('app.color.keyboard_function'))
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
          .accessibilityText('完成管理')
          .onClick(() => {
            this.phraseManageVisible = false;
          })
        } else if (this.clipboardTab === 0) {
          this.ClipboardCircleButton($r('app.media.ic_settings_line'), $r('app.color.text_secondary'), 20,
            '剪贴板设置', () => {
              this.confirmClearClipboard = false;
              this.clipboardMenuVisible = true;
            })
        } else {
          this.ClipboardCircleButton($r('app.media.ic_add_line'), $r('app.color.text_secondary'), 20,
            '添加常用语', () => {
              this.openPhraseEditor('');
            })
          this.ClipboardCircleButton($r('app.media.ic_list_line'), $r('app.color.text_secondary'), 20,
            '管理常用语', () => {
              this.phraseManageVisible = true;
            })
        }
      }
      .layoutWeight(1)
      .justifyContent(FlexAlign.End)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(CLIPBOARD_PANEL_HEADER_HEIGHT)
    .padding({ left: 12, right: 12 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  ClipboardPanelCountRow() {
    Row() {
      Blank()
        .width(78)
      if (this.panelNotice.length > 0) {
        Text(this.panelNotice)
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.brand_primary'))
          .maxLines(1)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
      } else {
        Text(this.clipboardTab === 0
          ? `共 ${this.clipboardItems.length}/${CLIPBOARD_HISTORY_LIMIT} 条内容`
          : `共 ${this.phraseItems.length}/${PHRASE_LIMIT} 条内容`)
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
      }
      Blank()
        .width(78)
    }
    .width('100%')
    .height(CLIPBOARD_PANEL_COUNT_HEIGHT)
    .padding({ left: 10, right: 10 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  ClipboardEmptyState(icon: Resource, title: string, subtitle: string) {
    Column({ space: 8 }) {
      KeyboardIcon({ icon: icon, tint: $r('app.color.text_tertiary'), iconSize: 30 })
      Text(title)
        .fontSize(15)
        .lineHeight(22)
        .fontColor($r('app.color.text_secondary'))
      Text(subtitle)
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.text_tertiary'))
        .textAlign(TextAlign.Center)
        .maxLines(2)
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 24, right: 24, bottom: 12 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  ClipboardPermissionState() {
    Column({ space: 8 }) {
      KeyboardIcon({ icon: $r('app.media.ic_clipboard_line'), tint: $r('app.color.text_tertiary'), iconSize: 30 })
      Text('未获得剪贴板权限')
        .fontSize(15)
        .lineHeight(22)
        .fontColor($r('app.color.text_secondary'))
      Text('用于自动记录复制的文字，并提供快捷粘贴')
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.text_tertiary'))
        .textAlign(TextAlign.Center)
        .maxLines(2)
      Row() {
        Text(this.clipboardPermissionRequesting ? '正在请求授权' : '去开启')
          .fontSize(13)
          .lineHeight(20)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.clipboardPermissionRequesting
            ? $r('app.color.text_secondary') : $r('app.color.text_inverse'))
      }
      .height(34)
      .padding({ left: 20, right: 20 })
      .margin({ top: 4 })
      .borderRadius(17)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .enabled(!this.clipboardPermissionRequesting)
      .backgroundColor(this.clipboardPermissionRequesting
        ? $r('app.color.keyboard_function') : $r('app.color.brand_primary'))
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
      .accessibilityText('去开启剪贴板读取权限')
      .onClick(() => {
        if (!this.clipboardPermissionRequesting) {
          this.controller()?.requestClipboardPermissionAgain();
        }
      })
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 24, right: 24, bottom: 12 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  ClipboardItemCard(item: ClipboardItemView) {
    Row() {
      Text(item.text)
        .fontSize(16)
        .lineHeight(22)
        .fontColor($r('app.color.text_primary'))
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .constraintSize({ minHeight: 46 })
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .backgroundColor($r('app.color.bg_control'))
    .borderRadius(12)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .accessibilityText(item.text)
    .onClick(() => {
      this.commitClipboardItem(item);
    })
  }

  @Builder
  PhraseItemCard(item: PhraseItemView) {
    Row({ space: 12 }) {
      Text(item.text)
        .fontSize(16)
        .lineHeight(22)
        .fontColor($r('app.color.text_primary'))
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (item.code.length > 0) {
        Text(item.code)
          .fontSize(13)
          .lineHeight(18)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 46 })
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .backgroundColor($r('app.color.bg_control'))
    .borderRadius(12)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .accessibilityText(item.code.length > 0 ? `${item.text} ${item.code}` : item.text)
    .onClick(() => {
      this.commitPhraseItem(item);
    })
  }

  @Builder
  ClipboardSwipeActions(item: ClipboardItemView) {
    Row({ space: 8 }) {
      Row() {
        KeyboardIcon({
          icon: $r('app.media.ic_phrase_add_line'),
          tint: $r('app.color.text_inverse'),
          iconSize: 20
        })
      }
      .width(CLIPBOARD_ACTION_BUTTON_SIZE)
      .height(CLIPBOARD_ACTION_BUTTON_SIZE)
      .borderRadius(CLIPBOARD_ACTION_BUTTON_SIZE / 2)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.brand_primary'))
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
      .accessibilityText('添加到常用语')
      .onClick(() => {
        this.addClipboardToPhrases(item);
      })

      Row() {
        KeyboardIcon({
          icon: $r('app.media.ic_delete_line'),
          tint: $r('app.color.text_inverse'),
          iconSize: 20
        })
      }
      .width(CLIPBOARD_ACTION_BUTTON_SIZE)
      .height(CLIPBOARD_ACTION_BUTTON_SIZE)
      .borderRadius(CLIPBOARD_ACTION_BUTTON_SIZE / 2)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.keyboard_gesture_danger'))
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
      .accessibilityText('删除剪贴板内容')
      .onClick(() => {
        this.deleteClipboardItem(item);
      })
    }
    .height('100%')
    .padding({ left: 8, right: 2 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  PhraseSwipeActions(item: PhraseItemView) {
    Row({ space: 8 }) {
      Row() {
        KeyboardIcon({
          icon: $r('app.media.ic_edit_line'),
          tint: $r('app.color.text_inverse'),
          iconSize: 20
        })
      }
      .width(CLIPBOARD_ACTION_BUTTON_SIZE)
      .height(CLIPBOARD_ACTION_BUTTON_SIZE)
      .borderRadius(CLIPBOARD_ACTION_BUTTON_SIZE / 2)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.brand_primary'))
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
      .accessibilityText('编辑常用语')
      .onClick(() => {
        this.openPhraseEditor(item.id);
      })

      Row() {
        KeyboardIcon({
          icon: $r('app.media.ic_delete_line'),
          tint: $r('app.color.text_inverse'),
          iconSize: 20
        })
      }
      .width(CLIPBOARD_ACTION_BUTTON_SIZE)
      .height(CLIPBOARD_ACTION_BUTTON_SIZE)
      .borderRadius(CLIPBOARD_ACTION_BUTTON_SIZE / 2)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.keyboard_gesture_danger'))
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
      .accessibilityText('删除常用语')
      .onClick(() => {
        this.deletePhraseItem(item);
      })
    }
    .height('100%')
    .padding({ left: 8, right: 2 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  ClipboardList() {
    List({ space: 8 }) {
      ForEach(this.clipboardItems, (item: ClipboardItemView) => {
        ListItem() {
          this.ClipboardItemCard(item)
        }
        .swipeAction({
          end: {
            builder: () => {
              this.ClipboardSwipeActions(item);
            },
            actionAreaDistance: 96
          }
        })
      }, (item: ClipboardItemView) => item.id)
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 10, right: 10, bottom: 8 })
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  PhraseList() {
    List({ space: 8 }) {
      ForEach(this.phraseItems, (item: PhraseItemView) => {
        ListItem() {
          this.PhraseItemCard(item)
        }
        .swipeAction({
          end: {
            builder: () => {
              this.PhraseSwipeActions(item);
            },
            actionAreaDistance: 96
          }
        })
      }, (item: PhraseItemView) => item.id)
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 10, right: 10, bottom: 8 })
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  PhraseManageList() {
    List({ space: 8 }) {
      ForEach(this.phraseItems, (item: PhraseItemView) => {
        ListItem() {
          Row({ space: 8 }) {
            Text(item.text)
              .fontSize(15)
              .lineHeight(21)
              .fontColor($r('app.color.text_primary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            if (item.code.length > 0) {
              Text(item.code)
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_tertiary'))
                .maxLines(1)
            }
            Row() {
              KeyboardIcon({
                icon: $r('app.media.ic_edit_line'),
                tint: $r('app.color.brand_primary'),
                iconSize: 18
              })
            }
            .width(30)
            .height(30)
            .borderRadius(15)
            .justifyContent(FlexAlign.Center)
            .backgroundColor($r('app.color.brand_soft'))
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
            .accessibilityText('编辑常用语')
            .onClick(() => {
              this.openPhraseEditor(item.id);
            })
            Row() {
              KeyboardIcon({
                icon: $r('app.media.ic_delete_line'),
                tint: $r('app.color.text_danger'),
                iconSize: 18
              })
            }
            .width(30)
            .height(30)
            .borderRadius(15)
            .justifyContent(FlexAlign.Center)
            .backgroundColor($r('app.color.danger_soft'))
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
            .accessibilityText('删除常用语')
            .onClick(() => {
              this.deletePhraseItem(item);
            })
          }
          .width('100%')
          .constraintSize({ minHeight: 46 })
          .padding({ left: 14, right: 8, top: 8, bottom: 8 })
          .backgroundColor($r('app.color.bg_control'))
          .borderRadius(12)
          .alignItems(VerticalAlign.Center)
        }
      }, (item: PhraseItemView) => item.id)
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 10, right: 10, bottom: 8 })
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  ClipboardSettingsOverlay() {
    Column() {
      Column({ space: 12 }) {
        if (this.confirmClearClipboard) {
          Text('清空剪贴板？')
            .fontSize(16)
            .lineHeight(22)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          Text('清空后将删除全部剪贴板历史记录，且无法恢复')
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
            .textAlign(TextAlign.Center)
          Row({ space: 12 }) {
            Row() {
              Text('取消')
                .fontSize(14)
                .lineHeight(20)
                .fontColor($r('app.color.text_primary'))
            }
            .layoutWeight(1)
            .height(38)
            .justifyContent(FlexAlign.Center)
            .borderRadius(19)
            .backgroundColor($r('app.color.bg_surface_nested'))
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
            .accessibilityText('取消清空剪贴板')
            .onClick(() => {
              this.confirmClearClipboard = false;
            })
            Row() {
              Text('确认清空')
                .fontSize(14)
                .lineHeight(20)
                .fontColor($r('app.color.text_danger'))
            }
            .layoutWeight(1)
            .height(38)
            .justifyContent(FlexAlign.Center)
            .borderRadius(19)
            .backgroundColor($r('app.color.danger_soft'))
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
            .accessibilityText('确认清空剪贴板')
            .onClick(() => {
              this.clearClipboardItems();
            })
          }
          .width('100%')
        } else {
          Row() {
            Text('剪贴板设置')
              .fontSize(16)
              .lineHeight(22)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Blank()
            Row() {
              Text('完成')
                .fontSize(13)
                .lineHeight(20)
                .fontColor($r('app.color.brand_primary'))
            }
            .height(32)
            .padding({ left: 12, right: 12 })
            .borderRadius(16)
            .backgroundColor($r('app.color.keyboard_function'))
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
            .accessibilityText('完成剪贴板设置')
            .onClick(() => {
              this.clipboardMenuVisible = false;
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Column() {
            SettingSwitchRow({
              title: '识别到复制内容在候选栏显示',
              subtitle: '复制文字后，在候选栏显示快捷粘贴项',
              isOn: this.settings.clipboardCandidateDisplay,
              onToggle: (value: boolean) => {
                this.updateBoolean('clipboardCandidateDisplay', value);
              }
            })
            Divider()
              .color($r('app.color.divider'))
              .strokeWidth(1)
              .margin({ left: 16, right: 16 })
            Row({ space: 12 }) {
              Column({ space: 4 }) {
                Text('清空剪贴板')
                  .fontSize(16)
                  .lineHeight(24)
                  .fontColor($r('app.color.text_primary'))
                Text('删除全部剪贴板历史记录')
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor($r('app.color.text_secondary'))
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Row() {
                Text('清空')
                  .fontSize(13)
                  .lineHeight(20)
                  .fontColor($r('app.color.text_danger'))
              }
              .height(32)
              .padding({ left: 14, right: 14 })
              .borderRadius(16)
              .backgroundColor($r('app.color.danger_soft'))
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
              .accessibilityText('清空剪贴板')
              .onClick(() => {
                this.confirmClearClipboard = true;
              })
            }
            .width('100%')
            .constraintSize({ minHeight: 56 })
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .backgroundColor($r('app.color.bg_surface_nested'))
          .borderRadius(12)
          .clip(true)
        }
      }
      .width(300)
      .padding(16)
      .backgroundColor($r('app.color.bg_surface_elevated'))
      .borderRadius(16)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor($r('app.color.bg_scrim'))
  }

  @Builder
  PhraseCaptureBar() {
    Row({ space: 8 }) {
      Text(this.phraseEditorField === 'code' ? '拼音缩写' : '常用语内容')
        .fontSize(12)
        .lineHeight(16)
        .fontColor($r('app.color.text_secondary'))
        .width(60)
        .maxLines(1)
      Row() {
        Text(this.phraseEditorField === 'code'
          ? (this.phraseEditorCode.length > 0 ? this.phraseEditorCode : '输入拼音缩写')
          : (this.phraseEditorText.length > 0 ? this.phraseEditorText : '输入常用语内容'))
          .fontSize(15)
          .lineHeight(20)
          .fontColor(this.phraseEditorField === 'code'
            ? (this.phraseEditorCode.length > 0 ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
            : (this.phraseEditorText.length > 0 ? $r('app.color.text_primary') : $r('app.color.text_tertiary')))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .layoutWeight(1)
      .height(34)
      .padding({ left: 12, right: 12 })
      .justifyContent(FlexAlign.Start)
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.bg_control'))
      .borderRadius(10)

      Row() {
        Text('完成')
          .fontSize(13)
          .lineHeight(20)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_inverse'))
      }
      .height(32)
      .padding({ left: 14, right: 14 })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .borderRadius(16)
      .backgroundColor($r('app.color.brand_primary'))
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
      .accessibilityText('完成输入')
      .onClick(() => {
        this.finishPhraseFieldCapture();
      })
    }
    .width('100%')
    .height(KEYBOARD_BAR_HEIGHT)
    .padding({ left: 12, right: 12 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.keyboard_deck'))
  }

  @Builder
  PhraseEditorPanel() {
    Column() {
      Row() {
        this.ClipboardCircleButton($r('app.media.ic_chevron_left_line'), $r('app.color.text_secondary'), 20,
          '返回常用语', () => {
            this.closePhraseEditor();
          })
        Text(this.phraseEditorId.length > 0 ? '编辑常用语' : '添加常用语')
          .fontSize(16)
          .lineHeight(22)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Row() {
          Text('保存')
            .fontSize(13)
            .lineHeight(20)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_inverse'))
        }
        .height(32)
        .padding({ left: 14, right: 14 })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .borderRadius(16)
        .backgroundColor($r('app.color.brand_primary'))
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
        .accessibilityText('保存常用语')
        .onClick(() => {
          this.savePhraseEditor();
        })
      }
      .width('100%')
      .height(CLIPBOARD_PANEL_HEADER_HEIGHT)
      .padding({ left: 12, right: 12 })
      .alignItems(VerticalAlign.Center)

      Column({ space: 6 }) {
        Text('常用语内容')
          .fontSize(12)
          .lineHeight(16)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
        Row() {
          Text(this.phraseEditorText.length > 0 ? this.phraseEditorText : '点击输入常用语内容')
            .fontSize(15)
            .lineHeight(21)
            .fontColor(this.phraseEditorText.length > 0
              ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .constraintSize({ minHeight: 58, maxHeight: 84 })
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .alignItems(VerticalAlign.Center)
        .backgroundColor($r('app.color.bg_control'))
        .borderRadius(12)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
        .accessibilityText('输入常用语内容')
        .onClick(() => {
          this.beginPhraseFieldCapture('text');
        })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 6 })
      .alignItems(HorizontalAlign.Start)

      Column({ space: 6 }) {
        Text('拼音缩写（选填）')
          .fontSize(12)
          .lineHeight(16)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
        Row() {
          Text(this.phraseEditorCode.length > 0 ? this.phraseEditorCode : '点击输入拼音缩写')
            .fontSize(15)
            .lineHeight(21)
            .fontColor(this.phraseEditorCode.length > 0
              ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
            .maxLines(1)
            .layoutWeight(1)
        }
        .width('100%')
        .height(42)
        .padding({ left: 12, right: 12 })
        .alignItems(VerticalAlign.Center)
        .backgroundColor($r('app.color.bg_control'))
        .borderRadius(12)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
        .accessibilityText('输入拼音缩写')
        .onClick(() => {
          this.beginPhraseFieldCapture('code');
        })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8 })
      .alignItems(HorizontalAlign.Start)

      if (this.phraseEditorError.length > 0) {
        Text(this.phraseEditorError)
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_danger'))
          .width('100%')
          .padding({ left: 14, right: 14, top: 6 })
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  ClipboardPhrasePanel() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        this.ClipboardPanelHeader()
        this.ClipboardPanelCountRow()
        if (this.clipboardTab === 0) {
          if (!this.clipboardPermissionGranted) {
            this.ClipboardPermissionState()
          } else if (this.clipboardItems.length === 0) {
            this.ClipboardEmptyState($r('app.media.ic_clipboard_line'), '暂无剪贴板内容',
              '复制文字后会自动记录，最多保存 100 条')
          } else {
            this.ClipboardList()
          }
        } else if (this.phraseManageVisible) {
          if (this.phraseItems.length === 0) {
            this.ClipboardEmptyState($r('app.media.ic_annotation_line'), '暂无常用语', '点击右上角 + 添加常用语')
          } else {
            this.PhraseManageList()
          }
        } else if (this.phraseItems.length === 0) {
          this.ClipboardEmptyState($r('app.media.ic_annotation_line'), '暂无常用语', '点击右上角 + 添加常用语')
        } else {
          this.PhraseList()
        }
      }
      .width('100%')
      .height('100%')

      if (this.clipboardMenuVisible) {
        this.ClipboardSettingsOverlay()
      }
    }
    .width('100%')
    .height('100%')
  }

  private keyboardDeckColor(): ResourceColor {
    return this.keyboardImmersive ? $r('app.color.keyboard_deck_transparent') : $r('app.color.keyboard_deck');
  }

  private keyboardBarColor(candidate: boolean, transparent: boolean): Resource {
    if (!SHOW_KEYBOARD_BAR_BOUNDS) {
      return transparent || this.keyboardImmersive
        ? $r('app.color.keyboard_deck_transparent') : $r('app.color.keyboard_deck');
    }
    if (candidate) {
      return transparent
        ? $r('app.color.keyboard_candidate_preview_transparent') : $r('app.color.keyboard_candidate_preview');
    }
    return transparent
      ? $r('app.color.keyboard_toolbar_preview_transparent') : $r('app.color.keyboard_toolbar_preview');
  }

  @Builder
  KeyboardEdgeFade(atLeft: boolean, top: number, height: number, candidate: boolean) {
    Row()
      .width(this.keyboardEdgeFadeWidth())
      .height(height)
      .position({ left: atLeft ? 0 : undefined, right: atLeft ? undefined : 0, top: top })
      .linearGradient({
        direction: atLeft ? GradientDirection.Right : GradientDirection.Left,
        colors: [[this.keyboardBarColor(candidate, false), 0],
          [this.keyboardBarColor(candidate, false),
            (atLeft ? TOOLBAR_LEFT_FADE_START : TOOLBAR_RIGHT_FADE_START) / this.keyboardEdgeFadeWidth()],
          [this.keyboardBarColor(candidate, true), 1]]
      })
      .zIndex(1)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
  }

  @Builder
  HideKeyboardButton(height: number, topPadding: number) {
    this.KeyboardBarArrow(height, topPadding, 90, '收起键盘', () => this.hideKeyboard())
  }

  @Builder
  KeyboardBarArrow(height: number, topPadding: number, rotation: number, label: string, onTap: () => void) {
    Row() {
      KeyboardIcon({
        icon: $r('app.media.ic_chevron_right_line'),
        tint: $r('app.color.text_secondary'),
        iconSize: TOOLBAR_ICON_SIZE
      })
        .rotate({ angle: rotation })
    }
    .width(TOOLBAR_EDGE_WIDTH)
    .height(height)
    .padding({ top: topPadding })
    .justifyContent(FlexAlign.Center)
    .position({ right: 0, top: 0 })
    .zIndex(2)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
    .accessibilityText(label)
    .onClick(onTap)
  }

  @Builder
  CandidateHighlight(selected: boolean) {
    Row()
      .width('100%')
      .height(CANDIDATE_HIGHLIGHT_HEIGHT)
      .borderRadius(8)
      .backgroundColor(selected
        ? $r('app.color.keyboard_candidate_selected')
        : Color.Transparent)
  }

  @Builder
  ClipboardCandidateRow() {
    Row() {
      Row({ space: 6 }) {
        KeyboardIcon({
          icon: $r('app.media.ic_clipboard_line'),
          tint: $r('app.color.brand_primary'),
          iconSize: 18
        })
        Text('剪贴板')
          .fontSize('10vp')
          .lineHeight(14)
          .fontColor(this.keyboardColor($r('app.color.text_secondary')))
        Text(this.clipboardCandidateText())
          .fontSize('16vp')
          .lineHeight(22)
          .fontColor(this.keyboardColor($r('app.color.text_primary')))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text('粘贴')
          .fontSize('12vp')
          .lineHeight(18)
          .fontColor(this.keyboardColor($r('app.color.brand_primary')))
      }
      .layoutWeight(1)
      .height('100%')
      .padding({ left: 8, right: 4 })
      .alignItems(VerticalAlign.Center)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
      .accessibilityText('粘贴剪贴板内容')
      .onClick(() => {
        this.commitClipboardCandidate();
      })

      Row() {
        KeyboardIcon({
          icon: $r('app.media.ic_close_circle_line'),
          tint: $r('app.color.text_secondary'),
          iconSize: 18
        })
      }
      .width(32)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
      .accessibilityText('关闭剪贴板候选')
      .onClick(() => {
        this.dismissClipboardCandidate();
      })
    }
    .width('100%')
    .height('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  PhraseCandidateItemRow(item: PhraseItemView, onTap: () => void) {
    Row({ space: 8 }) {
      Text('常用语')
        .fontSize('10vp')
        .lineHeight(14)
        .fontColor(this.keyboardColor($r('app.color.brand_primary')))
        .width(36)
        .textAlign(TextAlign.Center)
      Text(item.text)
        .fontSize('16vp')
        .lineHeight(22)
        .fontColor(this.keyboardColor($r('app.color.text_primary')))
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (item.code.length > 0) {
        Text(item.code)
          .fontSize('12vp')
          .lineHeight(18)
          .fontColor(this.keyboardColor($r('app.color.text_secondary')))
          .maxLines(1)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 34 })
    .padding({ left: 16, right: 16, top: 3, bottom: 3 })
    .backgroundColor(this.keyboardColor($r('app.color.brand_soft')))
    .borderRadius(8)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .accessibilityText(item.code.length > 0
      ? `常用语 ${item.text} ${item.code}` : `常用语 ${item.text}`)
    .onClick(onTap)
  }

  @Builder
  CandidateStripItem(item: CandidateView, index: number, floating: boolean) {
    Row({ space: 4 }) {
      Text(`${this.candidateNumber(index)}`)
        .fontSize('10vp')
        .lineHeight(14)
        .fontFamily(this.candidateFontFamily)
        .fontColor(this.keyboardColor(this.candidateSelected(index)
          ? $r('app.color.text_inverse')
          : $r('app.color.text_secondary')))
      Text(item.display)
        .fontSize('16vp')
        .lineHeight(22)
        .fontFamily(this.candidateFontFamily)
        .fontColor(this.keyboardColor(this.candidateSelected(index)
          ? $r('app.color.text_inverse')
          : $r('app.color.text_primary')))
        .maxLines(1)
      if (this.candidateAnnotation(item).length > 0) {
        Text(this.candidateAnnotation(item))
          .fontSize('10vp')
          .lineHeight(14)
          .fontFamily(this.candidateFontFamily)
          .fontColor(this.keyboardColor(this.candidateSelected(index)
            ? $r('app.color.text_inverse')
            : $r('app.color.text_secondary')))
          .maxLines(1)
          .constraintSize({ maxWidth: 96 })
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .height(CANDIDATE_ITEM_HEIGHT)
    .padding({ left: 8, right: 8 })
    .background(this.CandidateHighlight(this.candidateSelected(index)),
      { align: Alignment.Center })
    .borderRadius(8)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
    .accessibilityText(
      `${this.candidateNumber(index)} ${item.display}${this.candidateAnnotation(item)}`)
    .onClick(() => {
      if (!floating || !this.candidatePageGestureHandled) {
        this.chooseCandidateAt(index, !floating);
      }
    })
  }

  @Builder
  CandidateStrip(floating: boolean) {
    Column() {
      if (this.snapshot.raw.length > 0) {
        this.CompositionCode(
          COMPOSITION_ROW_HEIGHT + (floating ? FLOATING_COMPOSITION_TOP_PADDING : 0),
          floating ? FLOATING_COMPOSITION_TOP_PADDING : 0,
          floating ? 0 : TOOLBAR_EDGE_WIDTH - TOOLBAR_RIGHT_FADE_START
        )
      }
      if (this.hasCandidateContent()) {
        List({ space: 8, scroller: this.candidateScroller }) {
          if (this.phraseCandidates.length > 0) {
            ListItem() {
              Row({ space: 8 }) {
                ForEach(this.phraseCandidates, (item: PhraseItemView, index: number) => {
                  Row({ space: 4 }) {
                    Text('常用语')
                      .fontSize('10vp')
                      .lineHeight(14)
                      .fontColor(this.keyboardColor($r('app.color.brand_primary')))
                    Text(item.text)
                      .fontSize('16vp')
                      .lineHeight(22)
                      .fontColor(this.keyboardColor($r('app.color.text_primary')))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .constraintSize({ maxWidth: 150 })
                  }
                  .height(CANDIDATE_ITEM_HEIGHT)
                  .padding({ left: 8, right: 8 })
                  .backgroundColor(this.keyboardColor($r('app.color.brand_soft')))
                  .borderRadius(8)
                  .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
                  .accessibilityText(`常用语 ${item.text}`)
                  .onClick(() => {
                    if (!floating || !this.candidatePageGestureHandled) {
                      this.choosePhraseCandidate(item);
                    }
                  })
                }, (item: PhraseItemView, index: number) =>
                  `phrase-${item.id}-${item.text}-${item.code}-${index}`)
              }
              .height(CANDIDATE_ITEM_HEIGHT)
            }
          }
          if (floating) {
            ForEach(this.snapshot.candidates, (item: CandidateView, index: number) => {
              ListItem() {
                this.CandidateStripItem(item, index, true)
              }
            }, (item: CandidateView, index: number) =>
              `${index}-${item.display}-${item.annotation}-${this.candidateAnnotation(item)}`)
          } else {
            LazyForEach(this.candidateListSource, (item: CandidateView, index: number) => {
              ListItem() {
                this.CandidateStripItem(item, index, false)
              }
            }, (item: CandidateView, index: number) =>
              `${index}-${item.display}-${item.commit}-${item.annotation}`)
          }
        }
        .listDirection(Axis.Horizontal)
        .alignListItem(ListItemAlign.Center)
        .scrollBar(BarState.Off)
        .width('100%')
        .layoutWeight(1)
        .padding({ right: floating ? 0 : this.keyboardEdgeFadeWidth() - TOOLBAR_RIGHT_FADE_START })
        .onTouch((event: TouchEvent) => {
          this.handleCandidateTouch(event);
        })
      } else if (this.hasClipboardCandidate()) {
        this.ClipboardCandidateRow()
      } else {
        Row() {
          if (this.privateInput) {
            Text('私密输入')
              .fontSize(12)
              .lineHeight(18)
              .fontColor(this.keyboardColor($r('app.color.brand_primary')))
          }
        }
        .width('100%')
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)
      }
    }
    .layoutWeight(1)
    .height('100%')
  }

  @Builder
  VoiceInputOverlay() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row()
        .width(this.voiceGlowDiameter())
        .height(this.voiceGlowDiameter())
        .position({ left: this.voiceGlowLeft(), top: this.voiceGlowTop() })
        .borderRadius(this.voiceGlowDiameter() / 2)
        .radialGradient({
          center: ['50%', '50%'],
          radius: this.voiceGlowDiameter() / 2,
          colors: [
            [$r('app.color.voice_glow_center'), 0],
            [$r('app.color.voice_glow_transparent'), 1]
          ]
        })
        .scale({ x: this.voiceGlowScaleX(), y: this.voiceGlowScaleY() })

      Path({
        width: this.voicePanelWidth(),
        height: this.voiceDomeHeight(),
        commands: this.voiceDomePath()
      })
        .position({ left: 0, top: this.voiceDomeTop() })
        .fill($r('app.color.bg_canvas'))
        .strokeWidth(0)

      Row() {
        VoiceWaveBars({
          level: this.voiceLevel,
          phase: this.voiceWavePhase,
          active: this.voiceState === 'recording',
          compact: false
        })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .position({ left: 0, top: this.voiceWaveTop() })

      this.VoiceActionPill('取消', VOICE_ACTION_CANCEL)
      if (this.voiceContinuous) {
        this.VoiceActionPill('结束识别', VOICE_ACTION_CONTINUE)
      } else {
        this.VoiceActionPill('持续识别', VOICE_ACTION_CONTINUE)
      }
      this.VoiceActionPill('换行', VOICE_ACTION_NEWLINE)

      if (!this.settings.voiceLiveOutput && this.voiceText.trim().length > 0) {
        Row() {
          Text(this.voiceText.trim())
            .fontSize(15)
            .lineHeight(22)
            .fontColor($r('app.color.text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
            .constraintSize({ maxHeight: VOICE_TRANSCRIPT_HEIGHT })
        }
        .width('100%')
        .height(VOICE_TRANSCRIPT_HEIGHT)
        .padding({ left: 24, right: 24 })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .position({ left: 0, top: this.voiceTranscriptTop() })
        .hitTestBehavior(HitTestMode.None)
      }

      Row() {
        Text(this.voiceFooterText())
          .fontSize(12)
          .lineHeight(VOICE_FOOTER_HEIGHT)
          .fontColor($r('app.color.voice_footer_text'))
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .position({ left: 0, top: this.voiceFooterTop() })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
    .clip(true)
    .hitTestBehavior(this.voiceContinuous ? HitTestMode.Default : HitTestMode.None)
    .accessibilityLevel(this.voiceContinuous ? 'auto' : 'no')
  }

  @Builder
  VoiceActionPill(label: string, action: string) {
    Stack({ alignContent: Alignment.Center }) {
      Path({
        width: this.voicePillPathWidth(action),
        height: this.voicePillPathHeight(action),
        commands: this.voicePillPath(action)
      })
        .position({ left: this.voicePillPathLeft(action), top: -this.voiceArcRise() })
        .fillOpacity(0)
        .stroke(this.voiceGestureAction === action || (action === VOICE_ACTION_CONTINUE && this.voiceContinuous)
          ? $r('app.color.bg_surface_elevated') : $r('app.color.voice_pill_fill'))
        .strokeWidth(this.voicePillActiveHeight(action))
        .strokeLineCap(LineCapStyle.Round)
      this.VoiceActionText(label, action, false)
      if (this.voiceGestureAction === action) {
        this.VoiceActionText(this.voiceHintText(action), action, true)
      }
      if (action === VOICE_ACTION_CONTINUE && this.voiceContinuous) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          Row()
        }
        .width('100%')
        .height('100%')
        .position({ left: 0, top: 0 })
        .padding(0)
        .backgroundColor(Color.Transparent)
        .accessibilityText(label)
        .onClick(() => this.finishVoiceAction(VOICE_ACTION_NONE))
      }
    }
    .width(this.voicePillWidth(action))
    .height(this.voicePillActiveHeight(action))
    .position({ left: this.voicePillLeft(action), top: this.voicePillTop(action) })
    .accessibilityText(label)
    .onClick(() => {
      if (this.voiceContinuous && action !== VOICE_ACTION_CONTINUE) {
        this.finishVoiceAction(action);
      }
    })
    .zIndex(this.voiceGestureAction === action ? 1 : 0)
    .animation({ duration: 140, curve: Curve.EaseOut })
  }

  @Builder
  VoiceActionText(text: string, action: string, hint: boolean) {
    ForEach(this.voiceActionGlyphs(text, action, hint), (glyph: VoiceActionGlyph) => {
      Text(glyph.text)
        .fontSize(this.voiceActionFontSize(action, hint))
        .lineHeight(this.voiceActionFontSize(action, hint) + VOICE_ACTION_LINE_PADDING)
        .fontWeight(FontWeight.Medium)
        .fontColor(hint ? this.voiceHintColor() : this.voicePillTextColor(action))
        .width(this.voiceActionFontSize(action, hint) + 2)
        .height(this.voiceActionFontSize(action, hint) + VOICE_ACTION_LINE_PADDING)
        .textAlign(TextAlign.Center)
        .rotate({ angle: glyph.angle })
        .position({ left: glyph.left, top: glyph.top })
    }, (glyph: VoiceActionGlyph) => `${glyph.text}-${glyph.left}-${glyph.top}-${glyph.angle}`)
  }

  @Builder
  VoiceStatusBar(floating: boolean = false) {
    if (this.voiceState === 'idle') {
      if (floating) {
        if (this.floatingCandidatesExpanded && this.hasCandidateContent()) {
          this.FloatingExpandedCandidatePanel()
        } else {
          this.FloatingCandidateBar()
        }
      } else if (!this.symbolPanelMode) {
        this.KeyboardToolbar()
      }
    } else {
      Row({ space: 10 }) {
        if (this.isVoiceCaptureState()) {
          VoiceWaveBars({
            level: this.voiceLevel,
            phase: this.voiceWavePhase,
            active: this.voiceState === 'recording',
            compact: true
          })
        }
        Text(this.voiceStatusText(floating))
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.voiceState === VOICE_STATE_PERMISSION_DENIED) {
          Text('取消')
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .onClick(() => this.controller()?.dismissVoice())
          Text('去开启')
            .fontSize(13)
            .fontColor($r('app.color.brand_primary'))
            .margin({ left: 12 })
            .onClick(() => this.controller()?.requestVoicePermissionAgain())
        } else if (floating || !this.isVoiceCaptureState()) {
          Text('取消')
            .fontSize(13)
            .fontColor($r('app.color.brand_primary'))
            .onClick(() => this.controller()?.dismissVoice())
        }
      }
      .width('100%')
      .height(KEYBOARD_BAR_HEIGHT)
      .padding({ left: 12, right: 12 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.bg_surface'))
    }
  }

  private voiceStatusText(floating: boolean = false): string {
    if (this.voiceText.length > 0) {
      return this.voiceText;
    }
    if (this.voiceState === 'connecting') {
      return floating ? '正在连接语音识别…' : '连接中';
    }
    if (this.voiceState === 'finishing') {
      return floating ? '正在完成识别…' : '完成中';
    }
    if (this.voiceState === 'recording') {
      return floating ? '正在聆听 · 松开结束' : '正在倾听 松手结束';
    }
    if (this.voiceState === VOICE_STATE_PERMISSION_DENIED) {
      return '未获得麦克风权限';
    }
    return this.voiceState === 'idle' ? '' : this.voiceState;
  }

  @Builder
  CandidateBar() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row() {
        this.CandidateStrip(false)
      }
      .width('100%')
      .height('100%')
      .padding({ left: 8, right: this.hasClipboardCandidate() ? 8 : TOOLBAR_RIGHT_FADE_START })
      if (this.hasCandidateContent()) {
        this.KeyboardEdgeFade(false, this.candidateCompositionHeight(),
          KEYBOARD_BAR_HEIGHT - this.candidateCompositionHeight(), true)
        this.KeyboardBarArrow(KEYBOARD_BAR_HEIGHT, this.candidateCompositionHeight(), 0, '展开候选面板', () => {
          this.candidatesExpanded = true;
        })
      }
    }
    .width('100%')
    .height(KEYBOARD_BAR_HEIGHT)
    .backgroundColor(this.keyboardBarColor(true, false))
  }

  @Builder
  ExpandedCandidatePanel() {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        this.CompositionCode(42, 0, TOOLBAR_EDGE_WIDTH, 8)
        this.KeyboardBarArrow(42, 0, 180, '收起候选面板', () => {
          this.candidatesExpanded = false;
        })
      }
      .width('100%')
      .height(42)

      List({ space: 3, scroller: this.expandedCandidateScroller }) {
        ForEach(this.phraseCandidates, (item: PhraseItemView, index: number) => {
          ListItem() {
            this.PhraseCandidateItemRow(item, () => {
              this.candidatesExpanded = false;
              this.choosePhraseCandidate(item);
            })
          }
        }, (item: PhraseItemView, index: number) => `phrase-${item.id}-${item.text}-${item.code}-${index}`)
        LazyForEach(this.candidateListSource, (item: CandidateView, index: number) => {
          ListItem() {
            CandidateItemRow({
              index: index,
              display: item.display,
              annotation: this.candidateAnnotation(item),
              selected: this.snapshot.selectedCandidate === index,
              inKeyboard: true,
              compact: true,
              fontFamily: this.candidateFontFamily,
              onTap: () => {
                this.candidatesExpanded = false;
                this.chooseCandidateAt(index, true);
              }
            })
          }
        }, (item: CandidateView, index: number) =>
          `${index}-${item.display}-${item.commit}-${item.annotation}`)
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 8, right: 8, bottom: 4 })
      .scrollBar(BarState.Off)

    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.keyboardBarColor(true, false))
  }

  @Builder
  LetterKey(letter: string) {
    KeyCap({
      label: !this.chinese && !this.softShift ? letter.toLowerCase() : letter,
      longPressPreviewEnabled: true,
      swipeUpEnabled: this.settings.keySwipeUpEnabled,
      swipeDownEnabled: this.settings.keySwipeDownEnabled && this.letterSwipeDownHint(letter).length > 0,
      swipeUpHint: this.settings.keySwipeUpEnabled ? this.letterSwipeUpSymbol(letter) : '',
      swipeDownHint: this.settings.keySwipeDownEnabled ? this.letterSwipeDownHint(letter) : '',
      swipeUpPreview: this.settings.keySwipeUpEnabled ? this.letterSwipeUpPreview(letter) : '',
      swipeDownPreview: this.settings.keySwipeDownEnabled ? this.letterSwipeDownHint(letter) : '',
      normalSkin: this.skinPath(`${letter.toLowerCase()}_normal`),
      pressedSkin: this.skinPath(`${letter.toLowerCase()}_pressed`),
      onSwipeUp: () => {
        this.runLetterSwipeUp(letter);
      },
      onSwipeDown: () => {
        this.runLetterSwipeDown(letter);
      },
      onTap: () => {
        this.pressLetter(letter);
      }
    }).layoutWeight(1)
  }

  @Builder
  GroupedLetterKey(group: string, row: number) {
    KeyCap({
      label: group.toUpperCase(),
      fontSize: this.groupedFontSize(group),
      swipeUpEnabled: this.settings.keySwipeUpEnabled,
      swipeDownEnabled: this.settings.keySwipeDownEnabled &&
        this.letterSwipeDownHint(this.groupedFirstLetter(group)).length > 0,
      swipeUpHint: this.settings.keySwipeUpEnabled
        ? (this.groupedDigit(group, row).length > 0
          ? this.groupedDigit(group, row)
          : this.letterSwipeUpSymbol(this.groupedFirstLetter(group))) : '',
      swipeDownHint: this.settings.keySwipeDownEnabled
        ? this.letterSwipeDownHint(this.groupedFirstLetter(group)) : '',
      swipeUpPreview: this.settings.keySwipeUpEnabled
        ? (this.groupedDigit(group, row).length > 0
          ? this.groupedDigit(group, row)
          : this.letterSwipeUpPreview(this.groupedFirstLetter(group))) : '',
      swipeDownPreview: this.settings.keySwipeDownEnabled
        ? this.letterSwipeDownHint(this.groupedFirstLetter(group)) : '',
      longPressActionEnabled: this.groupedLetterSelectionEnabled(group),
      onSwipeUp: () => {
        const controller = this.controller();
        if (controller === null) {
          return;
        }
        if (this.groupedDigit(group, row).length > 0) {
          controller.pressDigit(this.groupedDigit(group, row));
        } else {
          this.runLetterSwipeUp(this.groupedFirstLetter(group));
        }
      },
      onSwipeDown: () => {
        this.runLetterSwipeDown(this.groupedFirstLetter(group));
      },
      onLongPressStart: (windowX: number, windowY: number) => {
        this.beginLetterSelection(group, windowX, windowY);
      },
      onLongPressMove: (windowX: number, windowY: number) => {
        const step = Math.max(24, Number(this.keyboardArea?.width ?? 336) / 16);
        this.updateLetterSelection(windowX, step);
      },
      onLongPressEnd: (windowX: number, windowY: number) => {
        this.finishLetterSelection(group);
      },
      onLongPressCancel: () => {
        this.cancelLetterSelection();
      },
      onTap: () => {
        this.pressLetterGroup(group);
      }
    }).layoutWeight(1)
  }

  @Builder
  LayoutBackspaceKey(weight: number) {
    KeyCap({
      label: '退格，左右滑动逐个删除或恢复，上滑清空光标前后内容，下滑撤销删除',
      icon: $r('app.media.ic_backspace_line'),
      muted: true,
      swipeUpEnabled: true,
      swipeDownEnabled: true,
      swipeUpPreview: '上滑清空',
      swipeDownPreview: '下滑撤销',
      swipeUpHint: this.settings.keySwipeUpEnabled ? '清空' : '',
      swipeDownHint: this.settings.keySwipeDownEnabled ? '撤销' : '',
      swipeUpPreviewDanger: true,
      swipeUpPreviewIcon: $r('app.media.ic_backspace_line'),
      swipeDownPreviewIcon: $r('app.media.ic_undo_line'),
      repeatEnabled: true,
      horizontalSwipeEnabled: true,
      onHorizontalSwipeStart: () => this.startSwipeFeedback('滑动删除或恢复'),
      onHorizontalSwipeEnd: () => this.stopSwipeFeedback(),
      onHorizontalSwipe: (direction: number) => {
        const controller = this.controller();
        if (controller === null) {
          return;
        }
        if (direction < 0) {
          controller.backspace();
        } else {
          controller.undoClear();
        }
      },
      onTap: () => {
        this.controller()?.backspace();
      },
      onSwipeUp: () => {
        this.controller()?.clearFromCursor();
      },
      onSwipeDown: () => {
        this.controller()?.undoClear();
      },
      onRepeatStart: () => {
        this.controller()?.beginDeleteRun();
      },
      onRepeat: () => {
        this.controller()?.backspace();
      },
      onRepeatEnd: () => {
        this.controller()?.endDeleteRun();
      }
    }).layoutWeight(weight)
  }

  @Builder
  FourteenRows() {
    Column({ space: LETTER_ROW_GAP }) {
      Row({ space: KEY_COLUMN_GAP }) {
        ForEach(this.fourteenRowZero(), (group: string) => {
          this.GroupedLetterKey(group, 0)
        }, (group: string) => `14r0-${group}`)
      }
      .width('100%')
      .layoutWeight(1)
      Row({ space: KEY_COLUMN_GAP }) {
        ForEach(this.fourteenRowOne(), (group: string) => {
          this.GroupedLetterKey(group, 1)
        }, (group: string) => `14r1-${group}`)
      }
      .width('100%')
      .layoutWeight(1)
      Row({ space: KEY_COLUMN_GAP }) {
        ForEach(this.fourteenRowTwo(), (group: string) => {
          this.GroupedLetterKey(group, 2)
        }, (group: string) => `14r2-${group}`)
        this.LayoutBackspaceKey(1)
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .layoutWeight(3)
  }

  @Builder
  EighteenRows() {
    Column({ space: LETTER_ROW_GAP }) {
      Row({ space: KEY_COLUMN_GAP }) {
        ForEach(this.eighteenRowZero(), (group: string) => {
          this.GroupedLetterKey(group, 0)
        }, (group: string) => `18r0-${group}`)
      }
      .width('100%')
      .layoutWeight(1)
      Row({ space: KEY_COLUMN_GAP }) {
        ForEach(this.eighteenRowOne(), (group: string) => {
          this.GroupedLetterKey(group, 1)
        }, (group: string) => `18r1-${group}`)
      }
      .width('100%')
      .padding({ left: '4%', right: '4%' })
      .layoutWeight(1)
      Row({ space: KEY_COLUMN_GAP }) {
        KeyCap({
          label: this.shiftLocked ? '大写锁定已开启' : (this.softShift ? '上档已开启' : '上档'),
          icon: this.shiftLocked ? $r('app.media.ic_shift_active_line') : $r('app.media.ic_shift_line'),
          active: this.softShift,
          muted: true,
          onTap: () => {
            this.controller()?.toggleSoftShift();
          }
        }).layoutWeight(1.2)
        ForEach(this.eighteenRowTwo(), (group: string) => {
          this.GroupedLetterKey(group, 2)
        }, (group: string) => `18r2-${group}`)
        this.LayoutBackspaceKey(1)
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .layoutWeight(3)
  }

  @Builder
  KeypadSymbolColumn(symbols: string[], nineKey: boolean) {
    Scroll() {
      Column() {
        ForEach(symbols, (symbol: string, index: number) => {
          Column() {
            KeyCap({
              label: symbol,
              labelOffsetX: symbol === '，' ? CHINESE_COMMA_LABEL_OFFSET :
                (symbol === '。' ? CHINESE_PERIOD_LABEL_OFFSET : 0),
              fontSize: SYMBOL_KEY_FONT_SIZE,
              sharedSurface: true,
              onTap: () => {
                if (nineKey && symbol !== '……') {
                  this.controller()?.pressPunctuation(symbol);
                } else {
                  this.pressSymbol(symbol);
                }
              }
            })
              .width('100%')
              .height(KEYPAD_SIDE_KEY_HEIGHT)
            if (index < symbols.length - 1) {
              Divider()
                .width('84%')
                .strokeWidth(0.5)
                .color($r('app.color.divider_strong'))
            }
          }
          .width('100%')
        }, (symbol: string) => symbol)
      }
      .width('100%')
      .backgroundColor($r('app.color.bg_control'))
    }
    .width(KEYPAD_SIDE_WIDTH)
    .height('100%')
    .backgroundColor($r('app.color.bg_control'))
    .borderRadius(KEY_RADIUS)
    .clip(true)
    .shadow({
      radius: this.getUIContext().vp2px(1.5),
      color: $r('app.color.keyboard_key_shadow'),
      offsetX: 0,
      offsetY: this.getUIContext().vp2px(1.25)
    })
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.None)
    .accessibilityText(nineKey ? '九键常用标点' : '数字键盘符号')
  }

  @Builder
  NineRows() {
    Row({ space: KEY_COLUMN_GAP }) {
      this.KeypadSymbolColumn(NINE_SIDE_SYMBOLS, true)
      Column({ space: LETTER_ROW_GAP }) {
        Row({ space: KEY_COLUMN_GAP }) {
          KeyCap({
            label: '@#',
            fontSize: 15,
            swipeUpEnabled: this.settings.keySwipeUpEnabled,
            swipeUpHint: this.settings.keySwipeUpEnabled ? '1' : '',
            swipeUpPreview: '1',
            onTap: () => {
              this.clearActiveClipboardCandidate();
              this.nineKeyQuickSymbolsVisible = true;
            },
            onSwipeUp: () => {
              this.controller()?.pressDigit('1');
            }
          }).layoutWeight(1)
          this.GroupedLetterKey('abc', 0)
          this.GroupedLetterKey('def', 0)
          this.LayoutBackspaceKey(KEYPAD_SIDE_WEIGHT)
        }
        .width('100%')
        .layoutWeight(1)
        Row({ space: KEY_COLUMN_GAP }) {
          this.GroupedLetterKey('ghi', 1)
          this.GroupedLetterKey('jkl', 1)
          this.GroupedLetterKey('mno', 1)
          KeyCap({
            label: '重输',
            fontSize: 12,
            muted: true,
            onTap: () => {
              this.controller()?.cancelComposition();
            }
          }).layoutWeight(KEYPAD_SIDE_WEIGHT)
        }
        .width('100%')
        .layoutWeight(1)
        Row({ space: KEY_COLUMN_GAP }) {
          this.GroupedLetterKey('pqrs', 2)
          this.GroupedLetterKey('tuv', 2)
          this.GroupedLetterKey('wxyz', 2)
          KeyCap({
            label: '拼音',
            fontSize: 12,
            muted: true,
            onTap: () => {
              this.controller()?.pressPunctuation('`');
            }
          }).layoutWeight(KEYPAD_SIDE_WEIGHT)
        }
        .width('100%')
        .layoutWeight(1)
      }
      .layoutWeight(1)
      .height('100%')
    }
    .width('100%')
    .layoutWeight(3)
  }

  @Builder
  LetterKeyboard() {
    Column({ space: LETTER_ROW_GAP }) {
      if (this.activeKeyboardLayout() === 26) {
        Row({ space: KEY_COLUMN_GAP }) {
          ForEach(LETTER_TOP, (letter: string) => {
            this.LetterKey(letter)
          }, (letter: string) => letter)
        }
        .width('100%')
        .layoutWeight(1)

        Row({ space: KEY_COLUMN_GAP }) {
          ForEach(LETTER_MIDDLE, (letter: string) => {
            this.LetterKey(letter)
          }, (letter: string) => letter)
        }
        .width('100%')
        .padding({ left: '5%', right: '5%' })
        .layoutWeight(1)

      Row({ space: KEY_COLUMN_GAP }) {
        KeyCap({
          label: this.shiftLocked ? '大写锁定已开启' : (this.softShift ? '上档已开启' : '上档'),
          icon: this.shiftLocked ? $r('app.media.ic_shift_active_line') : $r('app.media.ic_shift_line'),
          active: this.softShift,
          muted: true,
          onTap: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.toggleSoftShift();
            }
          }
        }).layoutWeight(1.4)
        ForEach(LETTER_BOTTOM, (letter: string) => {
          this.LetterKey(letter)
        }, (letter: string) => letter)
        KeyCap({
          label: '退格，左右滑动逐个删除或恢复，上滑清空光标前后内容，下滑撤销删除',
          icon: $r('app.media.ic_backspace_line'),
          muted: true,
          swipeUpEnabled: true,
          swipeDownEnabled: true,
          swipeUpPreview: '上滑清空',
          swipeDownPreview: '下滑撤销',
          swipeUpHint: this.settings.keySwipeUpEnabled ? '清空' : '',
          swipeDownHint: this.settings.keySwipeDownEnabled ? '撤销' : '',
          swipeUpPreviewDanger: true,
          swipeUpPreviewIcon: $r('app.media.ic_backspace_line'),
          swipeDownPreviewIcon: $r('app.media.ic_undo_line'),
          repeatEnabled: true,
          horizontalSwipeEnabled: true,
          onHorizontalSwipeStart: () => this.startSwipeFeedback('滑动删除或恢复'),
          onHorizontalSwipeEnd: () => this.stopSwipeFeedback(),
          onHorizontalSwipe: (direction: number) => {
            const controller = this.controller();
            if (controller === null) {
              return;
            }
            if (direction < 0) {
              controller.backspace();
            } else {
              controller.undoClear();
            }
          },
          onTap: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.backspace();
            }
          },
          onSwipeUp: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.clearFromCursor();
            }
          },
          onSwipeDown: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.undoClear();
            }
          },
          onRepeatStart: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.beginDeleteRun();
            }
          },
          onRepeat: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.backspace();
            }
          },
          onRepeatEnd: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.endDeleteRun();
            }
          }
        }).layoutWeight(1.4)
      }
      .width('100%')
      .layoutWeight(1)
      } else if (this.activeKeyboardLayout() === 14) {
        this.FourteenRows()
      } else if (this.activeKeyboardLayout() === 18) {
        this.EighteenRows()
      } else if (this.activeKeyboardLayout() === 9) {
        this.NineRows()
      }

      Row({ space: KEY_COLUMN_GAP }) {
        KeyCap({
          label: '符号',
          fontSize: FUNCTION_KEY_FONT_SIZE,
          muted: true,
          onTap: () => {
            if (this.activeKeyboardLayout() === 9) {
              this.enterSymbolPanel();
            } else {
              this.enterSymbolKeyboard();
            }
          }
        }).width(this.activeKeyboardLayout() === 9 ? KEYPAD_SIDE_WIDTH : BOTTOM_EDGE_KEY_WIDTH)
        KeyCap({
          label: '123',
          fontSize: FUNCTION_KEY_FONT_SIZE,
          muted: true,
          onTap: () => {
            this.enterNumberKeyboard();
          }
        }).layoutWeight(1.2)
        if (this.activeKeyboardLayout() !== 9) {
          KeyCap({
            label: this.chinese ? '，' : ',',
            labelOffsetX: this.chinese ? CHINESE_COMMA_LABEL_OFFSET : 0,
            secondaryLabel: '!',
            swipeUpEnabled: true,
            swipeUpPreview: this.chinese ? '！' : '!',
            longPressPreviewEnabled: true,
            onTap: () => {
              this.pressComma();
            },
            onSwipeUp: () => {
              const controller = this.controller();
              if (controller !== null) {
                controller.pressPunctuation('！');
              }
            }
          }).layoutWeight(1)
        }
        KeyCap({
          label: '空格',
          icon: $r('app.media.ic_space_line'),
          longPressActionEnabled: true,
          swipeUpEnabled: this.hasInputCandidates(),
          swipeUpPreview: this.hasInputCandidates() ? '次选' : '',
          swipeDownEnabled: true,
          swipeDownPreview: 'Tab',
          onLongPressStart: (_windowX: number, _windowY: number) => this.beginVoiceGesture(),
          onLongPressMove: (x: number, y: number) => this.updateVoiceGesture(x, y),
          onLongPressEnd: (x: number, y: number) => this.finishVoiceGesture(x, y),
          onLongPressCancel: () => this.cancelVoiceGesture(),
          onTap: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.space();
            }
          },
          onSwipeUp: () => {
            this.runSpaceSwipeUp();
          },
          onSwipeDown: () => {
            this.runSpaceSwipeDown();
          }
        }).layoutWeight(this.activeKeyboardLayout() === 9 ? 5 : 3)
        if (this.activeKeyboardLayout() !== 9) {
          KeyCap({
            label: this.chinese ? '。' : '.',
            labelOffsetX: this.chinese ? CHINESE_PERIOD_LABEL_OFFSET : 0,
            secondaryLabel: '?',
            swipeUpEnabled: true,
            swipeUpPreview: this.chinese ? '？' : '?',
            longPressPreviewEnabled: true,
            onTap: () => {
              this.pressPeriod();
            },
            onSwipeUp: () => {
              const controller = this.controller();
              if (controller !== null) {
                controller.pressPunctuation('？');
              }
            }
          }).layoutWeight(1)
        }
        KeyCap({
          label: this.chinese ? '切换中英文，当前中文' : '切换中英文，当前英文',
          languageToggle: true,
          active: this.chinese,
          muted: true,
          onTap: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.toggleChinese();
            }
          }
        }).layoutWeight(1.2)
        KeyCap({
          label: this.phraseEditorField.length > 0 || this.voiceHotwordsEditing
            ? '完成'
            : (this.enterActionLabel.length > 0 ? this.enterActionLabel : '回车'),
          icon: this.phraseEditorField.length > 0 || this.voiceHotwordsEditing ||
            this.enterActionLabel.length > 0
            ? undefined : $r('app.media.ic_return_line'),
          fontSize: FUNCTION_KEY_FONT_SIZE,
          accent: true,
          swipeUpEnabled: this.hasInputCandidates(),
          swipeUpPreview: this.hasInputCandidates() ? '三选' : '',
          swipeDownEnabled: true,
          swipeDownPreview: '换行',
          onTap: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.enter();
            }
          },
          onSwipeUp: () => {
            this.runEnterSwipeUp();
          },
          onSwipeDown: () => {
            this.runEnterSwipeDown();
          }
        }).width(this.activeKeyboardLayout() === 9 ? KEYPAD_SIDE_WIDTH : BOTTOM_EDGE_KEY_WIDTH)
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .layoutWeight(1)
    .padding({
      left: KEY_COLUMN_GAP, right: KEY_COLUMN_GAP,
      top: KEYBOARD_BAR_GRID_GAP, bottom: KEYBOARD_GRID_BOTTOM_GAP
    })
    .backgroundImage(this.keyboardBackground())
    .backgroundImageSize({ width: '100%', height: '100%' })
    .onTouch((event: TouchEvent) => {
      // 按下键盘时先恢复原栏，「@#」在抬手时打开快捷符号栏。
      if (event.type === TouchType.Down && this.nineKeyQuickSymbolsVisible) {
        this.nineKeyQuickSymbolsVisible = false;
      }
      this.handlePanelCursorTouch(event);
    })
  }

  @Builder
  SymbolPanel() {
    Column({ space: SYMBOL_ROW_GAP }) {
      Row({ space: KEY_COLUMN_GAP }) {
        Scroll(this.symbolPanelCategoryScroller) {
          Column() {
            ForEach(SYMBOL_PANEL_CATEGORIES, (category: SymbolPanelCategory, index: number) => {
              Column() {
                KeyCap({
                  label: category.label,
                  fontSize: 13,
                  sharedSurface: true,
                  active: this.symbolPanelCategoryIndex === index,
                  onTap: () => {
                    this.selectSymbolPanelCategory(index);
                  }
                })
                  .width('100%')
                  .height(SYMBOL_PANEL_CATEGORY_HEIGHT)
                if (index < SYMBOL_PANEL_CATEGORIES.length - 1) {
                  Divider()
                    .width('84%')
                    .strokeWidth(0.5)
                    .color($r('app.color.divider_strong'))
                }
              }
              .width('100%')
            }, (category: SymbolPanelCategory) => category.label)
          }
          .width('100%')
          .backgroundColor($r('app.color.bg_control'))
        }
        .width(SYMBOL_PANEL_CATEGORY_WIDTH)
        .height('100%')
        .backgroundColor($r('app.color.bg_control'))
        .borderRadius(KEY_RADIUS)
        .clip(true)
        .shadow({
          radius: this.getUIContext().vp2px(1.5),
          color: $r('app.color.keyboard_key_shadow'),
          offsetX: 0,
          offsetY: this.getUIContext().vp2px(1.25)
        })
        .scrollable(ScrollDirection.Vertical)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.None)
        .accessibilityText('符号分类')

        Scroll(this.symbolPanelGridScroller) {
          Column() {
            ForEach(this.symbolPanelRows(this.symbolPanelCategoryIndex), (row: string[], rowIndex: number) => {
              Column() {
                Row({ space: 0 }) {
                  ForEach(row, (symbol: string) => {
                    KeyCap({
                      label: symbol,
                      fontSize: this.symbolPanelItemFontSize(symbol),
                      sharedSurface: true,
                      longPressPreviewEnabled: true,
                      onTap: () => {
                        this.insertPanelSymbol(symbol);
                      }
                    })
                      .layoutWeight(this.symbolPanelItemSlots(symbol))
                      .height(SYMBOL_PANEL_ITEM_HEIGHT)
                  }, (symbol: string) => `${rowIndex}-${symbol}`)
                }
                .width('100%')
                .height(SYMBOL_PANEL_ITEM_HEIGHT)
                if (rowIndex < this.symbolPanelRows(this.symbolPanelCategoryIndex).length - 1) {
                  Divider()
                    .width('96%')
                    .strokeWidth(0.5)
                    .color($r('app.color.divider'))
                }
              }
              .width('100%')
            }, (row: string[], rowIndex: number) => `${this.symbolPanelCategoryIndex}-${rowIndex}-${row.length}-${row[0]}`)
          }
          .width('100%')
          .backgroundColor($r('app.color.bg_control'))
          .onAreaChange((_previous: Area, area: Area) => {
            const height = Number(area.height);
            if (height !== this.symbolPanelContentHeight) {
              this.symbolPanelContentHeight = height;
              this.updateSymbolPanelPaging();
            }
          })
        }
        .layoutWeight(1)
        .height('100%')
        .backgroundColor($r('app.color.bg_control'))
        .borderRadius(KEY_RADIUS)
        .clip(true)
        .shadow({
          radius: this.getUIContext().vp2px(1.5),
          color: $r('app.color.keyboard_key_shadow'),
          offsetX: 0,
          offsetY: this.getUIContext().vp2px(1.25)
        })
        .scrollable(ScrollDirection.Vertical)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.None)
        .onAreaChange((_previous: Area, area: Area) => {
          this.symbolPanelGridHeight = Number(area.height);
          this.updateSymbolPanelPaging();
        })
        .onDidScroll(() => this.updateSymbolPanelPaging())
        .accessibilityText('符号列表')
      }
      .width('100%')
      .layoutWeight(1)

      Row({ space: KEY_COLUMN_GAP }) {
        KeyCap({
          label: '返回',
          muted: true,
          fontSize: FUNCTION_KEY_FONT_SIZE,
          onTap: () => {
            this.leaveSymbolPanel();
          }
        }).width(BOTTOM_EDGE_KEY_WIDTH)
        KeyCap({
          label: this.symbolPanelLocked ? '锁定符号面板已开启' : '锁定符号面板',
          icon: this.symbolPanelLocked ? $r('app.media.ic_lock_closed_line') : $r('app.media.ic_lock_open_line'),
          muted: true,
          active: this.symbolPanelLocked,
          onTap: () => {
            this.symbolPanelLocked = !this.symbolPanelLocked;
          }
        }).layoutWeight(1)
        KeyCap({
          label: '符号列表上翻一页',
          icon: $r('app.media.ic_chevron_right_line'),
          iconRotation: 270,
          muted: true,
          isEnabled: this.symbolPanelCanPageUp,
          onTap: () => {
            this.pageSymbolPanelGrid(false);
          }
        }).layoutWeight(1)
        KeyCap({
          label: '符号列表下翻一页',
          icon: $r('app.media.ic_chevron_right_line'),
          iconRotation: 90,
          muted: true,
          isEnabled: this.symbolPanelCanPageDown,
          onTap: () => {
            this.pageSymbolPanelGrid(true);
          }
        }).layoutWeight(1)
        KeyCap({
          label: '退格，左右滑动逐个删除或恢复，上滑清空，下滑撤销',
          icon: $r('app.media.ic_backspace_line'),
          muted: true,
          swipeUpEnabled: true,
          swipeDownEnabled: true,
          swipeUpPreview: '上滑清空',
          swipeDownPreview: '下滑撤销',
          swipeUpHint: this.settings.keySwipeUpEnabled ? '清空' : '',
          swipeDownHint: this.settings.keySwipeDownEnabled ? '撤销' : '',
          swipeUpPreviewDanger: true,
          swipeUpPreviewIcon: $r('app.media.ic_backspace_line'),
          swipeDownPreviewIcon: $r('app.media.ic_undo_line'),
          repeatEnabled: true,
          horizontalSwipeEnabled: true,
          onHorizontalSwipeStart: () => this.startSwipeFeedback('滑动删除或恢复'),
          onHorizontalSwipeEnd: () => this.stopSwipeFeedback(),
          onHorizontalSwipe: (direction: number) => {
            const controller = this.controller();
            if (controller === null) {
              return;
            }
            if (direction < 0) {
              controller.backspace();
            } else {
              controller.undoClear();
            }
          },
          onTap: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.backspace();
            }
          },
          onSwipeUp: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.clearFromCursor();
            }
          },
          onSwipeDown: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.undoClear();
            }
          },
          onRepeatStart: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.beginDeleteRun();
            }
          },
          onRepeat: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.backspace();
            }
          },
          onRepeatEnd: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.endDeleteRun();
            }
          }
        }).width(BOTTOM_EDGE_KEY_WIDTH)
      }
      .width('100%')
      .height(this.symbolPanelBottomRowHeight())
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: KEY_COLUMN_GAP, right: KEY_COLUMN_GAP, top: SYMBOL_GRID_TOP_GAP,
      bottom: KEYBOARD_GRID_BOTTOM_GAP })
    .onTouch((event: TouchEvent) => {
      this.handlePanelCursorTouch(event);
    })
  }

  @Builder
  SymbolKeyboard() {
    Column({ space: SYMBOL_ROW_GAP }) {
      Row({ space: KEY_COLUMN_GAP }) {
        ForEach(DIGITS, (digit: string) => {
          KeyCap({
            label: digit,
            fontSize: SYMBOL_KEY_FONT_SIZE,
            longPressPreviewEnabled: true,
            onTap: () => {
              this.pressDigit(digit);
            }
          }).layoutWeight(1)
        }, (digit: string) => digit)
      }
      .width('100%')
      .layoutWeight(1)

      Row({ space: KEY_COLUMN_GAP }) {
        ForEach(SYMBOL_ROW_ONE, (symbol: string) => {
          KeyCap({
            label: symbol,
            fontSize: SYMBOL_KEY_FONT_SIZE,
            longPressPreviewEnabled: true,
            onTap: () => {
              this.pressSymbol(symbol);
            }
          }).layoutWeight(1)
        }, (symbol: string) => symbol)
      }
      .width('100%')
      .padding({ left: '7%', right: '7%' })
      .layoutWeight(1)

      Row({ space: KEY_COLUMN_GAP }) {
        KeyCap({
          label: '更多',
          muted: true,
          fontSize: FUNCTION_KEY_FONT_SIZE,
          onTap: () => {
            this.enterSymbolPanel();
          }
        }).layoutWeight(1.6)

        ForEach(SYMBOL_ROW_TWO, (symbol: string) => {
          KeyCap({
            label: symbol,
            fontSize: SYMBOL_KEY_FONT_SIZE,
            longPressPreviewEnabled: true,
            onTap: () => {
              this.pressSymbol(symbol);
            }
          }).layoutWeight(1)
        }, (symbol: string) => symbol)

        KeyCap({
          label: '退格，左右滑动逐个删除或恢复，上滑清空光标前后内容，下滑撤销删除',
          icon: $r('app.media.ic_backspace_line'),
          muted: true,
          swipeUpEnabled: true,
          swipeDownEnabled: true,
          swipeUpPreview: '上滑清空',
          swipeDownPreview: '下滑撤销',
          swipeUpHint: this.settings.keySwipeUpEnabled ? '清空' : '',
          swipeDownHint: this.settings.keySwipeDownEnabled ? '撤销' : '',
          swipeUpPreviewDanger: true,
          swipeUpPreviewIcon: $r('app.media.ic_backspace_line'),
          swipeDownPreviewIcon: $r('app.media.ic_undo_line'),
          repeatEnabled: true,
          horizontalSwipeEnabled: true,
          onHorizontalSwipeStart: () => this.startSwipeFeedback('滑动删除或恢复'),
          onHorizontalSwipeEnd: () => this.stopSwipeFeedback(),
          onHorizontalSwipe: (direction: number) => {
            const controller = this.controller();
            if (controller === null) {
              return;
            }
            if (direction < 0) {
              controller.backspace();
            } else {
              controller.undoClear();
            }
          },
          onTap: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.backspace();
            }
          },
          onSwipeUp: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.clearFromCursor();
            }
          },
          onSwipeDown: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.undoClear();
            }
          },
          onRepeatStart: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.beginDeleteRun();
            }
          },
          onRepeat: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.backspace();
            }
          },
          onRepeatEnd: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.endDeleteRun();
            }
          }
        }).layoutWeight(1.6)
      }
      .width('100%')
      .layoutWeight(1)

      Row({ space: KEY_COLUMN_GAP }) {
        KeyCap({
          label: '返回',
          muted: true,
          fontSize: FUNCTION_KEY_FONT_SIZE,
          onTap: () => {
            this.leaveSymbolKeyboard();
          }
        }).width(BOTTOM_EDGE_KEY_WIDTH)
        KeyCap({
          label: this.chinese ? '，' : ',',
          labelOffsetX: this.chinese ? SYMBOL_CHINESE_COMMA_LABEL_OFFSET : 0,
          fontSize: SYMBOL_KEY_FONT_SIZE,
          onTap: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.insertSymbol(this.chinese ? '，' : ',');
            }
          }
        }).layoutWeight(1)
        KeyCap({
          label: '空格',
          icon: $r('app.media.ic_space_line'),
          longPressActionEnabled: true,
          swipeUpEnabled: this.hasInputCandidates(),
          swipeUpPreview: this.hasInputCandidates() ? '次选' : '',
          swipeDownEnabled: true,
          swipeDownPreview: 'Tab',
          onLongPressStart: (_windowX: number, _windowY: number) => this.beginVoiceGesture(),
          onLongPressMove: (x: number, y: number) => this.updateVoiceGesture(x, y),
          onLongPressEnd: (x: number, y: number) => this.finishVoiceGesture(x, y),
          onLongPressCancel: () => this.cancelVoiceGesture(),
          onTap: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.space();
            }
          },
          onSwipeUp: () => {
            this.runSpaceSwipeUp();
          },
          onSwipeDown: () => {
            this.runSpaceSwipeDown();
          }
        }).layoutWeight(5.4)
        KeyCap({
          label: this.chinese ? '。' : '.',
          labelOffsetX: this.chinese ? SYMBOL_CHINESE_PERIOD_LABEL_OFFSET : 0,
          fontSize: SYMBOL_KEY_FONT_SIZE,
          onTap: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.insertSymbol(this.chinese ? '。' : '.');
            }
          }
        }).layoutWeight(1)
        KeyCap({
          label: this.enterActionLabel.length > 0 ? this.enterActionLabel : '回车',
          icon: this.enterActionLabel.length > 0 ? undefined : $r('app.media.ic_return_line'),
          fontSize: FUNCTION_KEY_FONT_SIZE,
          accent: true,
          swipeUpEnabled: this.hasInputCandidates(),
          swipeUpPreview: this.hasInputCandidates() ? '三选' : '',
          swipeDownEnabled: true,
          swipeDownPreview: '换行',
          onTap: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.enter();
            }
          },
          onSwipeUp: () => {
            this.runEnterSwipeUp();
          },
          onSwipeDown: () => {
            this.runEnterSwipeDown();
          }
        }).width(BOTTOM_EDGE_KEY_WIDTH)
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .layoutWeight(1)
    .padding({
      left: KEY_COLUMN_GAP, right: KEY_COLUMN_GAP,
      top: this.symbolRecommendationsVisible && !this.privateInput ? SYMBOL_GRID_TOP_GAP : KEYBOARD_BAR_GRID_GAP,
      bottom: 7
    })
    .onTouch((event: TouchEvent) => {
      this.handlePanelCursorTouch(event);
    })
  }

  @Builder
  NumberKeyboard() {
    Column({ space: SYMBOL_ROW_GAP }) {
      Row({ space: KEY_COLUMN_GAP }) {
        this.KeypadSymbolColumn(NUMBER_SIDE_SYMBOLS, false)

        Column({ space: KEY_COLUMN_GAP }) {
          Row({ space: KEY_COLUMN_GAP }) {
            ForEach(['1', '2', '3'], (digit: string) => {
              KeyCap({
                label: digit,
                fontSize: SYMBOL_KEY_FONT_SIZE,
                onTap: () => {
                  this.pressDigit(digit);
                }
              }).layoutWeight(1)
            }, (digit: string) => digit)
            KeyCap({
              label: '退格，左右滑动逐个删除或恢复，长按连续删除，上滑清空，下滑撤销',
              icon: $r('app.media.ic_backspace_line'),
              muted: true,
              swipeUpEnabled: true,
              swipeDownEnabled: true,
              swipeUpPreview: '上滑清空',
              swipeDownPreview: '下滑撤销',
              swipeUpHint: this.settings.keySwipeUpEnabled ? '清空' : '',
              swipeDownHint: this.settings.keySwipeDownEnabled ? '撤销' : '',
              swipeUpPreviewDanger: true,
              swipeUpPreviewIcon: $r('app.media.ic_backspace_line'),
              swipeDownPreviewIcon: $r('app.media.ic_undo_line'),
              repeatEnabled: true,
              horizontalSwipeEnabled: true,
              onHorizontalSwipeStart: () => this.startSwipeFeedback('滑动删除或恢复'),
              onHorizontalSwipeEnd: () => this.stopSwipeFeedback(),
              onHorizontalSwipe: (direction: number) => {
                const controller = this.controller();
                if (controller === null) {
                  return;
                }
                if (direction < 0) {
                  controller.backspace();
                } else {
                  controller.undoClear();
                }
              },
              onTap: () => {
                const controller = this.controller();
                if (controller !== null) {
                  controller.backspace();
                }
              },
              onSwipeUp: () => {
                const controller = this.controller();
                if (controller !== null) {
                  controller.clearFromCursor();
                }
              },
              onSwipeDown: () => {
                const controller = this.controller();
                if (controller !== null) {
                  controller.undoClear();
                }
              },
              onRepeatStart: () => {
                const controller = this.controller();
                if (controller !== null) {
                  controller.beginDeleteRun();
                }
              },
              onRepeat: () => {
                const controller = this.controller();
                if (controller !== null) {
                  controller.backspace();
                }
              },
              onRepeatEnd: () => {
                const controller = this.controller();
                if (controller !== null) {
                  controller.endDeleteRun();
                }
              }
            }).layoutWeight(KEYPAD_SIDE_WEIGHT)
          }
          .width('100%')
          .layoutWeight(1)

          Row({ space: KEY_COLUMN_GAP }) {
            ForEach(['4', '5', '6'], (digit: string) => {
              KeyCap({
                label: digit,
                fontSize: SYMBOL_KEY_FONT_SIZE,
                onTap: () => {
                  this.pressDigit(digit);
                }
              }).layoutWeight(1)
            }, (digit: string) => digit)
            KeyCap({
              label: '@',
              muted: true,
              fontSize: SYMBOL_KEY_FONT_SIZE,
              onTap: () => {
                this.pressSymbol('@');
              }
            }).layoutWeight(KEYPAD_SIDE_WEIGHT)
          }
          .width('100%')
          .layoutWeight(1)

          Row({ space: KEY_COLUMN_GAP }) {
            ForEach(['7', '8', '9'], (digit: string) => {
              KeyCap({
                label: digit,
                fontSize: SYMBOL_KEY_FONT_SIZE,
                onTap: () => {
                  this.pressDigit(digit);
                }
              }).layoutWeight(1)
            }, (digit: string) => digit)
            KeyCap({
              label: '.',
              muted: true,
              fontSize: SYMBOL_KEY_FONT_SIZE,
              onTap: () => {
                this.pressSymbol('.');
              }
            }).layoutWeight(KEYPAD_SIDE_WEIGHT)
          }
          .width('100%')
          .layoutWeight(1)
        }
        .layoutWeight(1)
        .height('100%')
      }
      .width('100%')
      .layoutWeight(3)

      Row({ space: KEY_COLUMN_GAP }) {
        KeyCap({
          label: '符号',
          muted: true,
          fontSize: FUNCTION_KEY_FONT_SIZE,
          onTap: () => {
            this.enterSymbolPanel();
          }
        }).width(KEYPAD_SIDE_WIDTH)
        KeyCap({
          label: '返回',
          muted: true,
          fontSize: FUNCTION_KEY_FONT_SIZE,
          onTap: () => {
            this.leaveSymbolKeyboard();
          }
        }).layoutWeight(1.5)
        KeyCap({
          label: '0',
          fontSize: SYMBOL_KEY_FONT_SIZE,
          onTap: () => {
            this.pressDigit('0');
          }
        }).layoutWeight(1.8)
        KeyCap({
          label: '空格',
          icon: $r('app.media.ic_space_line'),
          longPressActionEnabled: true,
          swipeUpEnabled: this.hasInputCandidates(),
          swipeUpPreview: this.hasInputCandidates() ? '次选' : '',
          swipeDownEnabled: true,
          swipeDownPreview: 'Tab',
          onLongPressStart: (_windowX: number, _windowY: number) => this.beginVoiceGesture(),
          onLongPressMove: (x: number, y: number) => this.updateVoiceGesture(x, y),
          onLongPressEnd: (x: number, y: number) => this.finishVoiceGesture(x, y),
          onLongPressCancel: () => this.cancelVoiceGesture(),
          onTap: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.space();
            }
          },
          onSwipeUp: () => {
            this.runSpaceSwipeUp();
          },
          onSwipeDown: () => {
            this.runSpaceSwipeDown();
          }
        }).layoutWeight(2)
        KeyCap({
          label: this.enterActionLabel.length > 0 ? this.enterActionLabel : '回车',
          icon: this.enterActionLabel.length > 0 ? undefined : $r('app.media.ic_return_line'),
          fontSize: FUNCTION_KEY_FONT_SIZE,
          accent: true,
          swipeUpEnabled: this.hasInputCandidates(),
          swipeUpPreview: this.hasInputCandidates() ? '三选' : '',
          swipeDownEnabled: true,
          swipeDownPreview: '换行',
          onTap: () => {
            const controller = this.controller();
            if (controller !== null) {
              controller.enter();
            }
          },
          onSwipeUp: () => {
            this.runEnterSwipeUp();
          },
          onSwipeDown: () => {
            this.runEnterSwipeDown();
          }
        }).width(KEYPAD_SIDE_WIDTH)
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .layoutWeight(1)
    .padding({
      left: KEY_COLUMN_GAP, right: KEY_COLUMN_GAP, top: KEYBOARD_BAR_GRID_GAP, bottom: 7
    })
    .onTouch((event: TouchEvent) => {
      this.handlePanelCursorTouch(event);
    })
  }

  @Builder
  FloatingCandidateBar() {
    Row() {
      Row() {
        this.CandidateStrip(true)
      }
      .layoutWeight(1)
      .height('100%')
      .padding({ left: 8 })

      if (this.hasCandidateContent()) {
        Row() {
          KeyboardIcon({
            icon: $r('app.media.ic_chevron_right_line'),
            tint: $r('app.color.text_secondary'),
            iconSize: 22
          })
        }
        .width(38)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
        .accessibilityText('展开候选面板')
        .onClick(() => {
          triggerKeyHaptic();
          this.setFloatingCandidatesExpanded(true);
        })
      }
    }
    .width('100%')
    .height(FLOATING_CANDIDATE_BAR_HEIGHT)
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
    .border({ width: 1, color: $r('app.color.divider') })
    .shadow({ radius: 12, color: '#1A000000', offsetY: 3 })
  }

  @Builder
  FloatingExpandedCandidatePanel() {
    Column() {
      Row() {
        Text(this.composeText())
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.brand_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Row() {
          KeyboardIcon({
            icon: $r('app.media.ic_chevron_right_line'),
            tint: $r('app.color.text_secondary'),
            iconSize: 22
          })
            .rotate({ angle: 180 })
        }
        .width(38)
        .height(38)
        .justifyContent(FlexAlign.Center)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
        .accessibilityText('收起候选面板')
        .onClick(() => {
          triggerKeyHaptic();
          this.setFloatingCandidatesExpanded(false);
        })
      }
      .width('100%')
      .height(38)
      .padding({ left: 12, right: 2 })
      .alignItems(VerticalAlign.Center)

      Divider()
        .color($r('app.color.divider'))
        .strokeWidth(1)

      Scroll(this.expandedCandidateScroller) {
        Column({ space: 3 }) {
          ForEach(this.phraseCandidates, (item: PhraseItemView, index: number) => {
            this.PhraseCandidateItemRow(item, () => {
              this.setFloatingCandidatesExpanded(false);
              this.choosePhraseCandidate(item);
            })
          }, (item: PhraseItemView, index: number) => `phrase-${item.id}-${item.text}-${item.code}-${index}`)
          ForEach(this.snapshot.candidates, (item: CandidateView, index: number) => {
            CandidateItemRow({
              index: index,
              display: item.display,
              annotation: this.candidateAnnotation(item),
              selected: this.snapshot.selectedCandidate === index,
              inKeyboard: true,
              fontFamily: this.candidateFontFamily,
              onTap: () => {
                this.setFloatingCandidatesExpanded(false);
                this.chooseCandidate(index);
              }
            })
          }, (item: CandidateView, index: number) =>
            `${index}-${item.display}-${item.annotation}-${this.candidateAnnotation(item)}`)
        }
        .width('100%')
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)

      if (!this.isSentenceMode() && (this.canGoPrevious() || this.canGoNext())) {
        Row({ space: 8 }) {
          Text('上一页')
            .fontSize(14)
            .lineHeight(20)
            .fontColor(this.canGoPrevious()
              ? $r('app.color.text_primary')
              : $r('app.color.text_secondary'))
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(32)
            .backgroundColor($r('app.color.bg_surface_nested'))
            .borderRadius(10)
            .enabled(this.canGoPrevious())
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
            .accessibilityText('上一页')
            .onClick(() => {
              if (this.canGoPrevious()) {
                this.pageExpandedCandidates(-1);
              }
            })
          Text(this.pageLabel())
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
            .width(42)
            .textAlign(TextAlign.Center)
          Text('下一页')
            .fontSize(14)
            .lineHeight(20)
            .fontColor(this.canGoNext()
              ? $r('app.color.text_primary')
              : $r('app.color.text_secondary'))
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(32)
            .backgroundColor($r('app.color.bg_surface_nested'))
            .borderRadius(10)
            .enabled(this.canGoNext())
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
            .accessibilityText('下一页')
            .onClick(() => {
              if (this.canGoNext()) {
                this.pageExpandedCandidates(1);
              }
            })
        }
        .width('100%')
        .height(42)
        .padding({ left: 8, right: 8, top: 4, bottom: 6 })
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
    .border({ width: 1, color: $r('app.color.divider') })
    .shadow({ radius: 12, color: '#1A000000', offsetY: 3 })
  }

  @Builder
  CandidateWindow() {
    Column() {
      if (this.voiceState !== 'idle') {
        this.VoiceStatusBar(true)
      } else if (this.floatingCandidatesExpanded && this.hasCandidateContent()) {
        this.FloatingExpandedCandidatePanel()
      } else {
        this.FloatingCandidateBar()
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  ManagementView() {
    Column() {
      Row({ space: 8 }) {
        this.ClipboardCircleButton($r('app.media.ic_chevron_left_line'), $r('app.color.text_secondary'), 20,
          '返回', () => {
            this.goBack();
          })
        if (this.panelView === 'settingsToolbar') {
          this.ToolbarCustomizeStrip()
        } else if (this.panelView !== 'settings') {
          Text(this.pageTitle())
            .fontSize(20)
            .lineHeight(30)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
        }
        if (this.panelView !== 'settingsToolbar') {
          Blank()
        }
        if (this.panelView === 'settingsToolbar') {
          this.ToolbarSaveButton()
        } else if (!this.securityFull) {
          Text('基础模式')
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor($r('app.color.bg_surface_nested'))
            .borderRadius(8)
        }
        if (this.panelView === 'settings') {
          this.ToolbarCustomizeButton()
          this.ClipboardCircleButton($r('app.media.ic_settings_line'), $r('app.color.text_secondary'), 20,
            '打开应用主页面', () => {
              this.controller()?.openMainApp();
            })
        }
      }
      .width('100%')
      .height(56)
      .padding({ left: 12, right: 16 })
      .alignItems(VerticalAlign.Center)

      if (this.panelView === 'settingsToolbar') {
        this.ToolbarCustomizationView()
      } else if (this.panelView === 'model') {
        this.ModelManagementView()
      } else if (this.panelView === 'learning') {
        this.LearningManagementView()
      } else if (this.panelView === 'settingsScheme') {
        this.SettingsSchemeView()
      } else if (this.panelView === 'settingsCandidate') {
        this.SettingsCandidateView()
      } else if (this.panelView === 'settingsBehavior') {
        this.SettingsBehaviorView()
      } else if (this.panelView === 'settingsLayout') {
        this.KeyboardLayoutPickerView()
      } else if (this.panelView === 'settingsKeys') {
        this.SettingsKeysView()
      } else if (this.panelView === 'settingsVoice') {
        this.SettingsVoiceView()
      } else if (this.panelView === 'settingsTraditional') {
        this.SettingsTraditionalView()
      } else if (this.panelView === 'settingsSentence') {
        this.SettingsSentenceView()
      } else if (this.panelView === 'settingsComments') {
        this.SettingsCommentsView()
      } else {
        this.SettingsView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
  }

  @Builder
  SettingsEntryTile(entry: SettingsEntry) {
    Column({ space: 8 }) {
      KeyboardIcon({
        icon: entry.icon,
        tint: $r('app.color.text_primary'),
        iconSize: 24
      })
      Text(entry.label)
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height(SETTINGS_ENTRY_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
    .accessibilityText(entry.label)
    .onClick(() => {
      this.openSettingsEntry(entry.id);
    })
  }

  @Builder
  ToolbarShortcutPreview(shortcut: KeyboardShortcut, index: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      Row() {
        KeyboardIcon({
          icon: shortcut.icon,
          iconSize: 24,
          tint: this.shortcutTint(shortcut.id)
        })
      }
      .width(44)
      .height(44)
      .justifyContent(FlexAlign.Center)
      .position({ x: 4, y: 4 })

      if (this.toolbarDragIndex !== index) {
        Row() {
          KeyboardIcon({
            icon: $r('app.media.ic_close_circle_line'),
            tint: $r('app.color.text_danger'),
            iconSize: 16
          })
        }
        .width(20)
        .height(20)
        .borderRadius(10)
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('app.color.danger_soft'))
        .position({ x: 29, y: 2 })
        .zIndex(3)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
        .accessibilityText(`从工具栏移除${shortcut.label}`)
        .onClick(() => {
          this.removeToolbarShortcut(shortcut.id);
        })
      }
    }
    .width(60)
    .height(52)
    .translate({ x: this.toolbarShortcutTranslateX(index) })
    .scale({
      x: this.toolbarShortcutLifted(index) ? 1.05 : 1,
      y: this.toolbarShortcutLifted(index) ? 1.05 : 1
    })
    .zIndex(this.toolbarShortcutLifted(index) ? 10 : 0)
    .gesture(
      GestureGroup(GestureMode.Sequence,
        LongPressGesture({ repeat: false, duration: 300 })
          .onAction(() => {
            this.beginToolbarDrag(index);
          }),
        PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 1 })
          .onActionUpdate((event: GestureEvent) => {
            this.updateToolbarDrag(event.offsetX);
            const finger = event.fingerList[0];
            if (finger !== undefined) {
              this.updateToolbarAutoScroll(finger.globalX);
            } else {
              this.stopToolbarAutoScroll();
            }
          })
          .onActionEnd(() => {
            this.finishToolbarDrag();
          })
          .onActionCancel(() => {
            this.cancelToolbarDrag();
          })
      )
    )
  }

  @Builder
  ToolbarAvailableShortcutTile(shortcut: KeyboardShortcut) {
    Column({ space: 8 }) {
      KeyboardIcon({
        icon: shortcut.icon,
        tint: $r('app.color.text_primary'),
        iconSize: 24
      })
      Text(shortcut.label)
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height(SETTINGS_ENTRY_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
    .accessibilityText(`添加${shortcut.label}到工具栏`)
    .onClick(() => {
      this.addToolbarShortcut(shortcut.id);
    })
  }

  @Builder
  ToolbarCustomizationView() {
    Scroll() {
      Column({ space: 16 }) {
        Text('长按预览图标调整顺序，左右滑动查看更多 · 点击下方动作加入工具栏')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .padding({ left: 2, right: 2 })

        if (this.toolbarAvailableShortcuts().length === 0) {
          Text('所有动作都已加入工具栏')
            .fontSize(13)
            .lineHeight(20)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
            .padding({ left: 2, right: 2, top: 4 })
        } else {
          Column({ space: SETTINGS_GRID_GAP }) {
            ForEach(this.toolbarAvailableShortcutRows(), (row: KeyboardShortcut[]) => {
              Row({ space: SETTINGS_GRID_GAP }) {
                ForEach(row, (shortcut: KeyboardShortcut) => {
                  this.ToolbarAvailableShortcutTile(shortcut)
                }, (shortcut: KeyboardShortcut) => shortcut.id)
                if (row.length < SETTINGS_GRID_COLUMNS) {
                  Row()
                    .layoutWeight(1)
                    .height(SETTINGS_ENTRY_HEIGHT)
                }
              }
              .width('100%')
            }, (row: KeyboardShortcut[]) => row.map((shortcut: KeyboardShortcut) => shortcut.id).join('|'))
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }

  @Builder
  SettingsView() {
    Scroll(this.settingsScroller) {
      Column({ space: 16 }) {
        Column({ space: SETTINGS_GRID_GAP }) {
          ForEach(this.settingsEntryRows(), (row: SettingsEntry[]) => {
            Row({ space: SETTINGS_GRID_GAP }) {
              ForEach(row, (entry: SettingsEntry) => {
                this.SettingsEntryTile(entry)
              }, (entry: SettingsEntry) => entry.id)
              if (row.length < SETTINGS_GRID_COLUMNS) {
                Row()
                  .layoutWeight(SETTINGS_GRID_COLUMNS - row.length)
                  .margin({ left: (SETTINGS_GRID_COLUMNS - row.length - 1) * SETTINGS_GRID_GAP })
                  .height(SETTINGS_ENTRY_HEIGHT)
              }
            }
            .width('100%')
          }, (row: SettingsEntry[]) => row.map((entry: SettingsEntry) => entry.id).join('|'))
        }
        .width('100%')

        Text('寅虎输入法 1.0.0 · GPL-3.0-only · 核心引擎 tigirl')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 8, bottom: 16 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
    .onAppear(() => {
      this.restoreSettingsScroll();
    })
    .onDidScroll(() => {
      this.settingsScrollOffset = Math.max(0, this.settingsScroller.currentOffset().yOffset);
    })
  }

  @Builder
  SettingsSchemeView() {
    Scroll() {
      Column({ space: 16 }) {
        SchemeGrid({
          currentSchemeId: this.settings.schemeId,
          onSelect: (scheme: ImeScheme) => {
            this.selectScheme(scheme.id);
          }
        })

        if (this.schemeSwitchNotice.length > 0) {
          Text(this.schemeSwitchNotice)
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_danger'))
            .width('100%')
            .padding({ left: 16, right: 16 })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }

  @Builder
  SettingsCandidateView() {
    Scroll() {
      Column() {
        Column() {
          Row({ space: 8 }) {
            Column({ space: 4 }) {
              Text('最大码长')
                .fontSize(16)
                .lineHeight(24)
                .fontColor($r('app.color.text_primary'))
              Text('编码达到该长度后参与整句输入')
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Text('−')
              .fontSize(20)
              .lineHeight(30)
              .fontColor(this.canAdjustNumber(this.settings.maxCodeLength, -1, 1, 16)
                ? $r('app.color.text_primary')
                : $r('app.color.text_disabled'))
              .width(40)
              .height(40)
              .textAlign(TextAlign.Center)
              .backgroundColor(this.canAdjustNumber(this.settings.maxCodeLength, -1, 1, 16)
                ? $r('app.color.bg_surface_nested')
                : $r('app.color.bg_disabled'))
              .borderRadius(12)
              .responseRegion({ x: -4, y: -4, width: 48, height: 48 })
              .enabled(this.canAdjustNumber(this.settings.maxCodeLength, -1, 1, 16))
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
              .accessibilityText('减少最大码长')
              .onClick(() => {
                this.updateNumber('maxCodeLength', this.settings.maxCodeLength, -1, 1, 16);
              })
            Text(`${this.settings.maxCodeLength}`)
              .fontSize(16)
              .lineHeight(24)
              .fontColor($r('app.color.text_primary'))
              .width(32)
              .textAlign(TextAlign.Center)
            Text('+')
              .fontSize(20)
              .lineHeight(30)
              .fontColor(this.canAdjustNumber(this.settings.maxCodeLength, 1, 1, 16)
                ? $r('app.color.text_primary')
                : $r('app.color.text_disabled'))
              .width(40)
              .height(40)
              .textAlign(TextAlign.Center)
              .backgroundColor(this.canAdjustNumber(this.settings.maxCodeLength, 1, 1, 16)
                ? $r('app.color.bg_surface_nested')
                : $r('app.color.bg_disabled'))
              .borderRadius(12)
              .responseRegion({ x: -4, y: -4, width: 48, height: 48 })
              .enabled(this.canAdjustNumber(this.settings.maxCodeLength, 1, 1, 16))
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
              .accessibilityText('增加最大码长')
              .onClick(() => {
                this.updateNumber('maxCodeLength', this.settings.maxCodeLength, 1, 1, 16);
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })

          Divider()
            .color($r('app.color.divider'))
            .strokeWidth(1)
            .margin({ left: 16, right: 16 })

          Row({ space: 8 }) {
            Column({ space: 4 }) {
              Text('外接键盘每页候选数')
                .fontSize(16)
                .lineHeight(24)
                .fontColor($r('app.color.text_primary'))
              Text('仅用于外接键盘候选窗，范围 1–10')
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Text('−')
              .fontSize(20)
              .lineHeight(30)
              .fontColor(this.canAdjustNumber(this.settings.pageSize, -1, 1, 10)
                ? $r('app.color.text_primary')
                : $r('app.color.text_disabled'))
              .width(40)
              .height(40)
              .textAlign(TextAlign.Center)
              .backgroundColor(this.canAdjustNumber(this.settings.pageSize, -1, 1, 10)
                ? $r('app.color.bg_surface_nested')
                : $r('app.color.bg_disabled'))
              .borderRadius(12)
              .responseRegion({ x: -4, y: -4, width: 48, height: 48 })
              .enabled(this.canAdjustNumber(this.settings.pageSize, -1, 1, 10))
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
              .accessibilityText('减少外接键盘每页候选数')
              .onClick(() => {
                this.updateNumber('pageSize', this.settings.pageSize, -1, 1, 10);
              })
            Text(`${this.settings.pageSize}`)
              .fontSize(16)
              .lineHeight(24)
              .fontColor($r('app.color.text_primary'))
              .width(32)
              .textAlign(TextAlign.Center)
            Text('+')
              .fontSize(20)
              .lineHeight(30)
              .fontColor(this.canAdjustNumber(this.settings.pageSize, 1, 1, 10)
                ? $r('app.color.text_primary')
                : $r('app.color.text_disabled'))
              .width(40)
              .height(40)
              .textAlign(TextAlign.Center)
              .backgroundColor(this.canAdjustNumber(this.settings.pageSize, 1, 1, 10)
                ? $r('app.color.bg_surface_nested')
                : $r('app.color.bg_disabled'))
              .borderRadius(12)
              .responseRegion({ x: -4, y: -4, width: 48, height: 48 })
              .enabled(this.canAdjustNumber(this.settings.pageSize, 1, 1, 10))
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
              .accessibilityText('增加外接键盘每页候选数')
              .onClick(() => {
                this.updateNumber('pageSize', this.settings.pageSize, 1, 1, 10);
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        }
        .width('100%')
        .padding({ top: 8, bottom: 8 })
        .backgroundColor($r('app.color.bg_surface'))
        .borderRadius(16)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }

  @Builder
  SettingsBehaviorView() {
    Scroll() {
      Column() {
        Column() {
          SettingSwitchRow({
            title: 'Shift 切换中英文',
            subtitle: '轻按 Shift 切换中英文状态',
            isOn: this.settings.shiftToggle,
            onToggle: (value: boolean) => {
              this.updateBoolean('shiftToggle', value);
            }
          })
          Divider()
            .color($r('app.color.divider'))
            .strokeWidth(1)
            .margin({ left: 16, right: 16 })
          SettingSwitchRow({
            title: '英文标点',
            subtitle: '中文输入时使用英文标点符号',
            isOn: this.settings.englishPunctuation,
            onToggle: (value: boolean) => {
              this.updateBoolean('englishPunctuation', value);
            }
          })
          Divider()
            .color($r('app.color.divider'))
            .strokeWidth(1)
            .margin({ left: 16, right: 16 })
          SettingSwitchRow({
            title: '嵌入编码',
            subtitle: '将未提交的编码显示在编辑框中',
            isOn: this.settings.embedCode,
            onToggle: (value: boolean) => {
              this.updateBoolean('embedCode', value);
            }
          })
          Divider()
            .color($r('app.color.divider'))
            .strokeWidth(1)
            .margin({ left: 16, right: 16 })
          SettingSwitchRow({
            title: 'Tab 清空编码',
            subtitle: '无候选时按 Tab 清空当前编码',
            isOn: this.settings.tabClear,
            onToggle: (value: boolean) => {
              this.updateBoolean('tabClear', value);
            }
          })
          Divider()
            .color($r('app.color.divider'))
            .strokeWidth(1)
            .margin({ left: 16, right: 16 })
          SettingSwitchRow({
            title: '无候选时重输',
            subtitle: '输入无匹配编码时从新字符开始',
            isOn: this.settings.clearOnNoCode,
            onToggle: (value: boolean) => {
              this.updateBoolean('clearOnNoCode', value);
            }
          })
          Divider()
            .color($r('app.color.divider'))
            .strokeWidth(1)
            .margin({ left: 16, right: 16 })
          SettingSwitchRow({
            title: '混合输入',
            subtitle: '支持编码与英文混合输入',
            isOn: this.settings.mixedInput,
            onToggle: (value: boolean) => {
              this.updateBoolean('mixedInput', value);
            }
          })
        }
        .width('100%')
        .padding({ top: 8, bottom: 8 })
        .backgroundColor($r('app.color.bg_surface'))
        .borderRadius(16)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }

  @Builder
  KeyboardLayoutTile(layout: number, label: string, icon: Resource) {
    Column({ space: 4 }) {
      KeyboardIcon({
        icon: icon,
        tint: this.keyboardLayout === layout ? $r('app.color.brand_primary') : $r('app.color.text_secondary'),
        iconSize: 44
      })
      Text(label)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.keyboardLayout === layout ? $r('app.color.brand_primary') : $r('app.color.text_primary'))
        .maxLines(1)
    }
    .justifyContent(FlexAlign.Center)
    .layoutWeight(1)
    .height(86)
    .backgroundColor(this.keyboardLayout === layout ? $r('app.color.brand_soft') : $r('app.color.bg_surface'))
    .borderRadius(12)
    .border({
      width: 1,
      color: this.keyboardLayout === layout ? $r('app.color.brand_primary') : Color.Transparent
    })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
    .accessibilityText(this.keyboardLayout === layout ? `${label}，已选中` : label)
    .onClick(() => {
      this.controller()?.setKeyboardLayout(layout);
      this.controller()?.returnToBasePanel();
    })
  }

  @Builder
  KeyboardLayoutPickerView() {
    Scroll() {
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          this.KeyboardLayoutTile(26, '全键盘', $r('app.media.ic_layout_26'))
          this.KeyboardLayoutTile(9, '9 键', $r('app.media.ic_layout_9'))
          this.KeyboardLayoutTile(14, '14 键', $r('app.media.ic_layout_14'))
          this.KeyboardLayoutTile(18, '18 键', $r('app.media.ic_layout_18'))
        }
        .width('100%')
        Text('点按合并键自动匹配，长按滑动可选择单个字母')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .padding({ left: 16, right: 16 })
      }
      .width('100%')
      .constraintSize({ maxWidth: 440 })
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .align(Alignment.Top)
  }

  @Builder
  SettingsKeysView() {
    Scroll() {
      Column() {
        Column() {
          SettingSwitchRow({
            title: '按键上滑数字符号',
            subtitle: '在字母键显示并启用上滑数字和符号；删除键清空提示与手势、逗号句号上滑及有候选时空格/回车上滑不受影响',
            isOn: this.settings.keySwipeUpEnabled,
            onToggle: (value: boolean) => {
              this.updateBoolean('keySwipeUpEnabled', value);
            }
          })
          Divider()
            .color($r('app.color.divider'))
            .strokeWidth(1)
            .margin({ left: 16, right: 16 })
          SettingSwitchRow({
            title: '按键下滑符号功能',
            subtitle: '显示并启用字母键下滑符号及撤销、重做、全选、剪切、复制、粘贴和左右移光标；删除键下滑撤销提示与手势、空格下滑 Tab 及回车下滑换行始终可用',
            isOn: this.settings.keySwipeDownEnabled,
            onToggle: (value: boolean) => {
              this.updateBoolean('keySwipeDownEnabled', value);
            }
          })
        }
        .width('100%')
        .padding({ top: 8, bottom: 8 })
        .backgroundColor($r('app.color.bg_surface'))
        .borderRadius(16)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }

  @Builder
  TraditionalVariantRow(option: TraditionalVariantOption) {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(option.label)
          .fontSize(16)
          .lineHeight(24)
          .fontColor($r('app.color.text_primary'))
        Text(option.subtitle)
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
        Text(option.example)
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(this.traditionalInput.variant === option.id ? '✓' : '')
        .width(22)
        .fontSize(18)
        .textAlign(TextAlign.Center)
        .fontColor($r('app.color.brand_primary'))
    }
    .width('100%')
    .constraintSize({ minHeight: 66 })
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .accessibilityText(this.traditionalInput.variant === option.id
      ? `${option.label}，已选中，${option.subtitle}`
      : `${option.label}，${option.subtitle}`)
    .onClick(() => {
      this.selectTraditionalVariant(option.id);
    })
  }

  @Builder
  SettingsTraditionalView() {
    Scroll() {
      Column({ space: 12 }) {
        Column() {
          SettingSwitchRow({
            title: '繁体输入',
            subtitle: '候选、上屏、语音结果和常用语按所选规范转换为繁体；剪贴板保持原文',
            isOn: this.traditionalInput.enabled,
            onToggle: (value: boolean) => {
              this.traditionalEnabled(value);
            }
          })
        }
        .width('100%')
        .padding({ top: 8, bottom: 8 })
        .backgroundColor($r('app.color.bg_surface'))
        .borderRadius(16)

        Column({ space: 8 }) {
          Text('转换规范')
            .fontSize(14)
            .lineHeight(20)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
            .padding({ left: 16, right: 16 })

          Column() {
            ForEach(TRADITIONAL_VARIANT_OPTIONS, (option: TraditionalVariantOption, index: number) => {
              Column() {
                this.TraditionalVariantRow(option)
                if (index < TRADITIONAL_VARIANT_OPTIONS.length - 1) {
                  Divider()
                    .color($r('app.color.divider'))
                    .strokeWidth(1)
                    .margin({ left: 16, right: 16 })
                }
              }
              .width('100%')
            }, (option: TraditionalVariantOption) => option.id)
          }
          .width('100%')
          .padding({ top: 4, bottom: 4 })
          .backgroundColor($r('app.color.bg_surface'))
          .borderRadius(16)

          Text('未开启繁体输入时也可先选择规范；工具栏切换会沿用这里的选择。')
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
            .padding({ left: 16, right: 16 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }

  @Builder
  SettingsCommentsView() {
    Scroll() {
      Column({ space: 12 }) {
        Text('正常候选与临时拼音分别设置；开启后显示在候选注释中，长按右侧手柄 300ms 后上下拖动可调整显示顺序')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .padding({ left: 16, right: 16 })

        this.SettingsCommentGroup(
          COMMENT_GROUP_NORMAL,
          '正常候选',
          '按当前方案显示候选的拼音、U 区和拆分提示'
        )

        this.SettingsCommentGroup(
          COMMENT_GROUP_TEMPORARY,
          '临时拼音',
          '独立设置临时拼音反查候选的注释内容与顺序'
        )
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollable(ScrollDirection.Vertical)
    .enableScrollInteraction(this.commentDragGroup.length === 0)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }

  @Builder
  SettingsCommentGroup(group: string, title: string, subtitle: string) {
    Column({ space: 8 }) {
      Column({ space: 2 }) {
        Text(title)
          .fontSize(14)
          .lineHeight(20)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Text(subtitle)
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 16, right: 16 })

      Column() {
        ForEach(this.commentOptionsForGroup(group), (option: CommentOption, index: number) => {
          Column() {
            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text(option.label)
                  .fontSize(16)
                  .lineHeight(24)
                  .fontColor($r('app.color.text_primary'))
                Text(option.subtitle)
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor($r('app.color.text_secondary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Toggle({
                type: ToggleType.Switch,
                isOn: this.commentOptionEnabledForGroup(group, option.id)
              })
                .selectedColor($r('app.color.brand_primary'))
                .accessibilityText(option.label)
                .onChange((value: boolean) => {
                  this.updateBoolean(this.commentSettingName(group, option.id), value);
                })

              Row() {
                KeyboardIcon({
                  icon: $r('app.media.ic_list_line'),
                  tint: this.commentDragGroup === group && this.commentDragIndex === index
                    ? $r('app.color.brand_primary')
                    : $r('app.color.text_tertiary'),
                  iconSize: 20
                })
              }
              .width(40)
              .height(COMMENT_OPTION_HEIGHT)
              .justifyContent(FlexAlign.Center)
              .accessibilityText(`长按拖动调整${option.label}顺序`)
              .onTouch((event: TouchEvent) => {
                if (event.type === TouchType.Down && event.touches.length > 0) {
                  this.startCommentTouch(group, index, event.touches[0].windowY);
                } else if (event.type === TouchType.Move && event.touches.length > 0) {
                  this.moveCommentTouch(group, index, event.touches[0].windowY);
                } else if (event.type === TouchType.Up) {
                  this.endCommentTouch(group, index, true);
                } else if (event.type === TouchType.Cancel) {
                  this.endCommentTouch(group, index, false);
                  if (this.commentDragGroup === group && this.commentDragIndex === index) {
                    this.cancelCommentDrag();
                  }
                }
              })
            }
            .width('100%')
            .height(COMMENT_OPTION_HEIGHT)
            .padding({ left: 16, right: 8 })
            .alignItems(VerticalAlign.Center)
            .backgroundColor(this.commentDragGroup === group && this.commentDragIndex === index
              ? $r('app.color.brand_soft')
              : (this.commentDragGroup === group && this.commentDragIndex >= 0 &&
                this.commentDragTargetIndex === index
                ? $r('app.color.bg_surface_nested') : Color.Transparent))
            .borderRadius(12)
            .scale({
              x: this.commentRowLifted(group, index) ? 1.05 : 1,
              y: this.commentRowLifted(group, index) ? 1.05 : 1
            })
            .shadow({
              radius: this.commentRowLifted(group, index) ? 20 : 0,
              color: this.commentRowLifted(group, index)
                ? $r('app.color.keyboard_key_shadow') : Color.Transparent,
              offsetX: 0,
              offsetY: this.commentRowLifted(group, index) ? 8 : 0
            })

            if (index < this.commentOptionsForGroup(group).length - 1) {
              Divider()
                .color($r('app.color.divider'))
                .strokeWidth(1)
                .margin({ left: 16, right: 16 })
            }
          }
          .width('100%')
          .translate({ y: this.commentRowTranslateY(group, index) })
          .zIndex(this.commentDragGroup === group && this.commentDragIndex === index ? 10 : 0)
        }, (option: CommentOption) => `${group}-${option.id}`)
      }
      .width('100%')
      .padding({ top: 4, bottom: 4 })
      .backgroundColor($r('app.color.bg_surface'))
      .borderRadius(16)
    }
    .width('100%')
  }

  private commentSettingName(group: string, id: string): string {
    if (group === COMMENT_GROUP_TEMPORARY) {
      if (id === COMMENT_SPLIT) {
        return 'tempCommentSplit';
      }
      if (id === COMMENT_PINYIN) {
        return 'tempCommentPinyin';
      }
      if (id === COMMENT_FULL_CODE) {
        return 'tempCommentFullCode';
      }
      return 'tempCommentUnicode';
    }
    if (id === COMMENT_SPLIT) {
      return 'commentSplit';
    }
    if (id === COMMENT_PINYIN) {
      return 'commentPinyin';
    }
    return 'commentUnicode';
  }

  private isXiaoyiVoiceSelected(): boolean {
    return resolveVoiceEngine(this.settings.voiceEngine, this.voiceKeySaved) === 'xiaoyi';
  }

  private selectVoiceEngine(engine: string): void {
    const controller = this.controller();
    if (controller === null) {
      return;
    }
    this.voiceKeyMessage = '';
    controller.setVoiceEngine(engine);
  }

  @Builder
  SettingsVoiceView() {
    Scroll() {
      Column({ space: 12 }) {
        Row({ space: 12 }) {
          Row() {
            KeyboardIcon({
              icon: $r('app.media.ic_voice_line'),
              tint: $r('app.color.brand_primary'),
              iconSize: 20
            })
          }
          .width(36)
          .height(36)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .backgroundColor($r('app.color.brand_soft'))
          .borderRadius(18)

          Column({ space: 2 }) {
            Text('按住说话')
              .fontSize(15)
              .lineHeight(22)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Text('长按空格键或左 Alt 说话，可滑向取消、持续识别或换行\n点击工具栏麦克风直接持续识别，再点「取消」「结束识别」或「换行」')
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.text_secondary'))
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding(14)
        .alignItems(VerticalAlign.Center)
        .backgroundColor($r('app.color.bg_surface'))
        .borderRadius(16)

        Column({ space: 8 }) {
          Text('识别引擎')
            .fontSize(16)
            .lineHeight(24)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Row({ space: 8 }) {
            VoiceEngineSegment({
              label: '小艺（本地）',
              selected: this.isXiaoyiVoiceSelected(),
              onSelect: () => this.selectVoiceEngine('xiaoyi')
            })
            VoiceEngineSegment({
              label: '豆包（云端）',
              selected: !this.isXiaoyiVoiceSelected(),
              onSelect: () => this.selectVoiceEngine('doubao')
            })
          }
          .width('100%')
          Text(this.isXiaoyiVoiceSelected()
            ? '系统端侧离线识别，免 API Key，仅支持中文普通话。'
            : '火山引擎豆包实时识别，需联网并配置 API Key。')
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.bg_surface'))
        .borderRadius(16)

        Column() {
          SettingSwitchRow({
            title: '实时输出',
            subtitle: '开启后边说边写入编辑框，关闭后识别结束上屏',
            isOn: this.settings.voiceLiveOutput,
            onToggle: (value: boolean) => this.updateBoolean('voiceLiveOutput', value)
          })

          Divider()
            .color($r('app.color.divider'))
            .strokeWidth(1)
            .margin({ left: 16, right: 16 })

          if (!this.isXiaoyiVoiceSelected()) {
            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text('API Key')
                  .fontSize(16)
                  .lineHeight(24)
                  .fontColor($r('app.color.text_primary'))
                Text(this.voiceKeySaved ? '已保存，点此更换' : '未配置，点此输入')
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor($r('app.color.text_secondary'))
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text(this.voiceKeySaved ? '更换' : '去设置')
                .fontSize(14)
                .lineHeight(20)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.brand_primary'))
              KeyboardIcon({
                icon: $r('app.media.ic_chevron_right_line'),
                tint: $r('app.color.text_tertiary'),
                iconSize: 18
              })
            }
            .width('100%')
            .constraintSize({ minHeight: 56 })
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .alignItems(VerticalAlign.Center)
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
            .accessibilityText('设置 API Key')
            .onClick(() => this.beginVoiceKeyEntry())

            Divider()
              .color($r('app.color.divider'))
              .strokeWidth(1)
              .margin({ left: 16, right: 16 })
          }

          Row({ space: 12 }) {
            Column({ space: 2 }) {
              Text('语音热词')
                .fontSize(16)
                .lineHeight(24)
                .fontColor($r('app.color.text_primary'))
              Text(this.voiceHotwords.length > 0
                ? this.voiceHotwords.join('、')
                : '未配置，可改善人名、品牌及专业术语识别')
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Text(this.voiceHotwords.length > 0 ? '修改' : '去设置')
              .fontSize(14)
              .lineHeight(20)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.brand_primary'))
            KeyboardIcon({
              icon: $r('app.media.ic_chevron_right_line'),
              tint: $r('app.color.text_tertiary'),
              iconSize: 18
            })
          }
          .width('100%')
          .constraintSize({ minHeight: 56 })
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .alignItems(VerticalAlign.Center)
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
          .accessibilityText('设置语音热词')
          .onClick(() => this.beginVoiceHotwordsEntry())
        }
        .width('100%')
        .backgroundColor($r('app.color.bg_surface'))
        .borderRadius(16)

        if (!this.isXiaoyiVoiceSelected()) {
          Row({ space: 16 }) {
            Text('获取 API Key ›')
              .fontSize(14)
              .lineHeight(20)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.brand_primary'))
              .onClick(() => { this.voiceKeyGuideVisible = true; })
            if (this.voiceHotwords.length > 0) {
              Text('清除热词')
                .fontSize(14)
                .lineHeight(20)
                .fontColor($r('app.color.text_danger'))
                .onClick(() => { this.clearVoiceHotwords(); })
            }
            if (this.voiceKeySaved) {
              Text('清除 Key')
                .fontSize(14)
                .lineHeight(20)
                .fontColor($r('app.color.text_danger'))
                .onClick(() => {
                  this.controller()?.saveVoiceApiKey('').then(() => {
                    this.voiceKeyDraft = '';
                    this.voiceKeyMessage = '已清除';
                  }).catch(() => { this.voiceKeyMessage = '清除失败'; });
                })
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .alignItems(VerticalAlign.Center)
        } else if (this.voiceHotwords.length > 0) {
          Text('清除热词')
            .fontSize(14)
            .lineHeight(20)
            .fontColor($r('app.color.text_danger'))
            .padding({ left: 16, right: 16 })
            .onClick(() => { this.clearVoiceHotwords(); })
        }

        if (this.voiceHotwordsMessage.length > 0 || this.voiceKeyMessage.length > 0) {
          Column({ space: 4 }) {
            if (this.voiceHotwordsMessage.length > 0) {
              Text(this.voiceHotwordsMessage)
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
            }
            if (this.voiceKeyMessage.length > 0) {
              Text(this.voiceKeyMessage)
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
        }

        Text(this.isXiaoyiVoiceSelected()
          ? '小艺本地离线识别，录音不上传第三方；需开启完全访问并授予麦克风权限'
          : '豆包高准确率识别；需联网、开启完全访问并授予麦克风权限')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 8 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 24 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }

  @Builder
  SettingsSentenceView() {
    Scroll() {
      Column() {
        Column() {
          SentencePreferences({
            settings: this.settings,
            inKeyboard: true,
            onToggle: (name: string, value: boolean) => this.updateBoolean(name, value),
            onNumber: (name: string, value: number) => this.controller()?.setSettingNumber(name, value),
            onOpenApp: () => this.controller()?.openMainApp('pages/PreferenceSettings', 'sentence'),
            onReset: () => this.controller()?.resetSentenceSettings()
          })
        }
        .width('100%')
        .padding({ top: 8, bottom: 8 })
        .backgroundColor($r('app.color.bg_surface'))
        .borderRadius(16)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }

  @Builder
  ModelPrimaryButton() {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Start }) {
        Stack()
          .width('100%')
          .height('100%')
          .borderRadius(24)
          .backgroundColor(this.modelPrimaryBackground())
        if (this.modelProgressMode() && !this.modelJustReady) {
          Row()
            .width(`${Math.max(0, Math.min(100, this.model.progress))}%`)
            .height('100%')
            .linearGradient({
              angle: 90,
              colors: [[$r('app.color.brand_muted'), 0], [$r('app.color.brand_muted'), 1]]
            })
        }
      }
      .width(this.modelJustReady ? '48vp' : '100%')
      .height(48)
      .borderRadius(24)
      .clip(true)
      .animation({ duration: 280, curve: Curve.EaseInOut })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })

      Row({ space: 8 }) {
        if (this.modelJustReady) {
          KeyboardIcon({
            icon: $r('app.media.ic_check_line'),
            tint: $r('app.color.text_inverse'),
            iconSize: 24
          })
            .scale({ x: this.modelCheckScale, y: this.modelCheckScale })
            .animation({ duration: 260, curve: Curve.EaseOut })
        } else {
          if (this.model.state === 'verifying') {
            LoadingProgress()
              .width(18)
              .height(18)
              .color($r('app.color.brand_primary'))
          }
          Text(this.modelPrimaryLabel())
            .fontSize(16)
            .lineHeight(24)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.modelPrimaryTextColor())
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: this.modelJustReady ? 0 : 20, right: this.modelJustReady ? 0 : 20 })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(48)
    .accessibilityText(this.modelJustReady ? '整句模型下载完成' : this.modelPrimaryLabel())
    .onClick(() => {
      this.onModelPrimaryTap();
    })
  }

  @Builder
  ModelDeleteButton() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      if (this.confirmRemove) {
        Text('确认删除')
          .fontSize(14)
          .lineHeight(21)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_danger'))
          .textAlign(TextAlign.Center)
      } else {
        KeyboardIcon({
          icon: $r('app.media.ic_delete_line'),
          tint: $r('app.color.text_danger'),
          iconSize: 20
        })
      }
    }
    .width(this.confirmRemove ? 128 : 48)
    .height(48)
    .borderRadius(24)
    .backgroundColor($r('app.color.danger_soft'))
    .animation({ duration: 220, curve: Curve.EaseInOut })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
    .accessibilityText(this.confirmRemove ? '确认删除' : this.modelDeleteLabel())
    .onClick(() => {
      if (this.confirmRemove) {
        this.removeModel();
      } else {
        this.confirmRemove = true;
      }
    })
  }

  @Builder
  ModelCancelButton() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Text('取消')
        .fontSize(16)
        .lineHeight(24)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .height(48)
    .backgroundColor($r('app.color.bg_control'))
    .border({ width: 1, color: $r('app.color.divider') })
    .borderRadius(24)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
    .accessibilityText('取消删除')
    .onClick(() => {
      this.confirmRemove = false;
    })
  }

  @Builder
  ModelManagementView() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 8 }) {
          Row() {
            Text('整句模型')
              .fontSize(20)
              .lineHeight(30)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Blank()
            Text(this.modelStateLabel())
              .fontSize(12)
              .lineHeight(18)
              .fontColor(this.model.state === 'ready'
                ? $r('app.color.brand_primary')
                : (this.model.state === 'corrupt' ? $r('app.color.text_danger') : $r('app.color.text_secondary')))
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .backgroundColor(this.model.state === 'ready'
                ? $r('app.color.brand_soft')
                : (this.model.state === 'corrupt'
                  ? $r('app.color.danger_soft')
                  : $r('app.color.bg_surface_nested')))
              .borderRadius(8)
          }
          .width('100%')

          Text('五阶本地整句模型（Q8，约 387 MiB）')
            .fontSize(14)
            .lineHeight(21)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')

          if (!this.currentSchemeSupportsSentence()) {
            Text(`当前为${this.schemeName}，不使用整句模型；切换到整句方案后会自动加载已下载模型。`)
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
          }

          Row({ space: 12 }) {
            if (this.confirmRemove && this.modelDeleteAvailable()) {
              Column() {
                this.ModelCancelButton()
              }
              .layoutWeight(1)
            } else {
              Column() {
                this.ModelPrimaryButton()
              }
              .layoutWeight(1)
            }

            if (this.modelDeleteAvailable()) {
              this.ModelDeleteButton()
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (this.model.message.length > 0) {
            Text(this.model.message)
              .fontSize(12)
              .lineHeight(18)
              .fontColor(this.model.state === 'corrupt' || this.model.message.indexOf('失败') >= 0
                ? $r('app.color.text_danger')
                : $r('app.color.text_secondary'))
              .width('100%')
          }
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.bg_surface'))
        .borderRadius(16)

        Text(this.securityFull
          ? '当前为完整访问模式，可以下载并更新整句模型。'
          : '当前为基础模式，仅支持离线字词输入。请在系统输入法设置中为本输入法开启完全访问后，再下载整句模型。')
          .fontSize(14)
          .lineHeight(21)
          .fontColor(this.securityFull
            ? $r('app.color.text_secondary')
            : $r('app.color.text_danger'))
          .width('100%')
          .padding(16)
          .backgroundColor(this.securityFull
            ? $r('app.color.bg_surface')
            : $r('app.color.danger_soft'))
          .borderRadius(16)

        Column({ space: 8 }) {
          Text('运行状态')
            .fontSize(14)
            .lineHeight(21)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
          Text(`${this.schemeName}码表：${this.status.dictionaryLoaded ? '已加载' : '未加载'}`)
            .fontSize(14)
            .lineHeight(21)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Text(`整句词表：${this.status.sentenceLoaded ? '已加载' : '未加载'}`)
            .fontSize(14)
            .lineHeight(21)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Text(`整句模型：${this.status.modelLoaded ? `已加载（${this.formatMiB(this.status.modelBytes)}）` : '未加载'}`)
            .fontSize(14)
            .lineHeight(21)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          if (this.status.modelError.length > 0) {
            Text(`模型错误：${this.status.modelError}`)
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.text_danger'))
              .width('100%')
          }
          if (this.status.sentenceError.length > 0) {
            Text(`整句错误：${this.status.sentenceError}`)
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.text_danger'))
              .width('100%')
          }
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.bg_surface'))
        .borderRadius(16)

        if (this.model.state === 'corrupt') {
          ActionButton({
            label: '重新校验',
            onTap: () => {
              this.verifyModel();
            }
          })
        }

        Text('模型优先从常用 GitHub 镜像分段下载；超时会立即切换下一个源，其他错误会重试并断点续传，最终以 static.oicode.cn 兜底。下载完成后校验文件大小、文件头与 SHA-256')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 16 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }

  @Builder
  LearningManagementView() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 8 }) {
          Text(`${this.status.learningCount}`)
            .fontSize(30)
            .lineHeight(45)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.brand_primary'))
          Text('已保存的整句学习记录')
            .fontSize(14)
            .lineHeight(21)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.bg_surface'))
        .borderRadius(16)
        .alignItems(HorizontalAlign.Center)

        Column() {
          SettingSwitchRow({
            title: '整句自学习',
            subtitle: '关闭后暂停学习和使用选词偏好，已有记录会保留',
            isOn: this.settings.selfLearning,
            onToggle: (value: boolean) => {
              this.updateBoolean('selfLearning', value);
            }
          })
        }
        .width('100%')
        .padding({ top: 8, bottom: 8 })
        .backgroundColor($r('app.color.bg_surface'))
        .borderRadius(16)

        Text('学习记录仅保存在本机输入法共享沙箱内，不会上传；密码、验证码等私密输入不会参与学习')
          .fontSize(14)
          .lineHeight(21)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .padding({ left: 16, right: 16 })

        if (this.confirmClearLearning) {
          Row({ space: 16 }) {
            Button({ type: ButtonType.Normal, stateEffect: true }) {
              Text('取消')
                .fontSize(14)
                .lineHeight(21)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .textAlign(TextAlign.Center)
            }
              .layoutWeight(1)
              .constraintSize({ minHeight: 40 })
              .padding({ left: 16, right: 16, top: 8, bottom: 8 })
              .backgroundColor($r('app.color.bg_control'))
              .border({ width: 1, color: $r('app.color.divider') })
              .borderRadius(20)
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
              .responseRegion({ x: 0, y: -4, width: '100%', height: 48 })
              .accessibilityText('取消')
              .onClick(() => {
                this.confirmClearLearning = false;
              })
            Button({ type: ButtonType.Normal, stateEffect: true }) {
              Text('确认清空')
                .fontSize(14)
                .lineHeight(21)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_danger'))
                .textAlign(TextAlign.Center)
            }
              .layoutWeight(1)
              .constraintSize({ minHeight: 40 })
              .padding({ left: 16, right: 16, top: 8, bottom: 8 })
              .backgroundColor($r('app.color.danger_soft'))
              .borderRadius(20)
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
              .responseRegion({ x: 0, y: -4, width: '100%', height: 48 })
              .accessibilityText('确认清空')
              .onClick(() => {
                this.clearLearning();
              })
          }
          .width('100%')
        } else {
          ActionButton({
            label: '清空学习记录',
            danger: true,
            onTap: () => {
              this.clearLearning();
            }
          })
        }

        if (this.learningNotice.length > 0) {
          Text(this.learningNotice)
            .fontSize(14)
            .lineHeight(21)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ left: 16, right: 16 })
        }

        Text('提示：清空后无法恢复，已选词习惯将回到模型默认排序')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 16 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }
}
