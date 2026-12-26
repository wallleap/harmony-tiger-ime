import {
  InputMethodExtensionContext,
  inputMethodEngine
} from '@kit.IMEKit';
import { display } from '@kit.ArkUI';
import { BusinessError, deviceInfo, pasteboard, systemDateTime } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { Action as InputAction, inputDevice, KeyCode, KeyEvent as InputKeyEvent } from '@kit.InputKit';
import { resourceManager } from '@kit.LocalizationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { bundleManager, Want } from '@kit.AbilityKit';
import {
  cancel as nativeCancel,
  beginPerformanceRequest as nativeBeginPerformanceRequest,
  clearLearning as nativeClearLearning,
  configureShortcut,
  createEngine,
  decodeSentence,
  takeSentenceAutoCommit,
  takeSentenceTrace,
  destroyEngine,
  focusChanged,
  getSnapshot,
  getPerformanceMetrics,
  getStatus,
  processKey,
  processLetterGroup as nativeProcessLetterGroup,
  requestSentenceDecode as nativeRequestSentenceDecode,
  selectCandidateChecked as nativeSelectCandidateChecked,
  sentenceDecodePending as nativeSentenceDecodePending,
  setChinese as nativeSetChinese,
  setCompositionGroups as nativeSetCompositionGroups,
  setCompositionRaw as nativeSetCompositionRaw,
  setPrivateInput,
  setTraditionalMode as nativeSetTraditionalMode,
  convertTraditionalText as nativeConvertTraditionalText,
  setSentenceDecodeListener,
  setPerformanceDiagnostics as nativeSetPerformanceDiagnostics,
  ConfigureOptions as NativeConfigureOptions,
  KeyInput as NativeKeyInput,
  KeyOutcome as NativeKeyOutcome,
  PerformanceMetrics as NativePerformanceMetrics,
  SessionStatus as NativeSessionStatus,
  SnapshotData as NativeSnapshotData
} from 'libtiger_ime.so';
import {
  CandidateView,
  ClipboardItemView,
  CLIPBOARD_HISTORY_LIMIT,
  cloneClipboardItems,
  clonePhraseItems,
  cloneSettings,
  cloneTraditionalInputSettings,
  CursorView,
  DEFAULT_KEYBOARD_LAYOUT,
  DEFAULT_MODEL_VIEW,
  DEFAULT_SETTINGS,
  DEFAULT_STATUS_VIEW,
  DEFAULT_TOOLBAR_SHORTCUT_IDS,
  DEFAULT_TRADITIONAL_INPUT_SETTINGS,
  EMPTY_FLOATING_TOOL_REQUEST,
  EMPTY_CURSOR,
  EMPTY_SNAPSHOT,
  FLOATING_CANDIDATE_BAR_HEIGHT,
  FLOATING_CANDIDATE_EXPANDED_HEIGHT,
  FLOATING_TOOLBAR_PC_WINDOW_WIDTH,
  FLOATING_TOOLBAR_WINDOW_HEIGHT,
  FLOATING_TOOLBAR_WINDOW_WIDTH,
  FloatingToolRequest,
  FloatingToolbarPosition,
  ImeSettings,
  ModelView,
  normalizeKeyboardLayout,
  normalizeSettings,
  normalizeToolbarShortcutIds,
  normalizeTraditionalInputSettings,
  normalizeTraditionalVariant,
  PhraseItemView,
  PHRASE_LIMIT,
  SnapshotView,
  StatusView,
  traditionalInputMode,
  TraditionalInputSettings,
  STORAGE_CLIPBOARD_AVAILABLE,
  STORAGE_CLIPBOARD_ITEMS,
  STORAGE_CLIPBOARD_PERMISSION_GRANTED,
  STORAGE_CLIPBOARD_PERMISSION_REQUESTING,
  STORAGE_CANDIDATE_FONT_FAMILY,
  STORAGE_CONTROLLER,
  STORAGE_CURSOR,
  EditorKeyboardRequest,
  EMPTY_EDITOR_KEYBOARD_REQUEST,
  STORAGE_EDITOR_KEYBOARD_REQUEST,
  STORAGE_ENTER_ACTION_LABEL,
  STORAGE_FLOATING_CANDIDATES_EXPANDED,
  STORAGE_FLOATING_TOOL_REQUEST,
  STORAGE_FULL_ACCESS_GUIDE_FEATURE,
  STORAGE_HAS_PHYSICAL_KEYBOARD,
  STORAGE_INIT_ERROR,
  STORAGE_INPUT_PATTERN,
  STORAGE_IS_2IN1,
  STORAGE_KEYBOARD_LAYOUT,
  STORAGE_MODEL,
  STORAGE_PANEL_VIEW,
  STORAGE_PHRASE_ITEMS,
  STORAGE_PRIVATE_INPUT,
  STORAGE_READY,
  STORAGE_SCHEME_NAME,
  STORAGE_SECURITY_FULL,
  STORAGE_SETTINGS,
  STORAGE_SHIFT_LOCKED,
  STORAGE_SNAPSHOT,
  STORAGE_CHINESE,
  STORAGE_SOFT_SHIFT,
  STORAGE_STATUS,
  STORAGE_TEMP_CHARSET,
  STORAGE_TEMPORARY_SOFT_KEYBOARD,
  STORAGE_TOOLBAR_SHORTCUT_IDS,
  STORAGE_TRADITIONAL_INPUT,
  STORAGE_VOICE_TEXT,
  STORAGE_VOICE_STATE,
  STORAGE_VOICE_KEY_SAVED,
  STORAGE_VOICE_OPEN_KEY_ENTRY,
  STORAGE_VOICE_HOTWORDS,
  STORAGE_VOICE_LEVEL,
  SYSTEM_FONT_FAMILY,
  VOICE_STATE_PERMISSION_DENIED
} from './ImeTypes';
import { keyboardKindForPattern, wantsEnglishForPattern } from './KeyboardPatternPolicy';
import { hasClipboardPermission } from './ClipboardPermission';
import { ClipboardStore } from './ClipboardStore';
import { CandidateFontRuntime } from './CandidateFontRuntime';
import {
  imeLocalDirectory,
  KeyboardLayoutStore,
  ToolbarShortcutStore,
  TraditionalInputStore
} from './ImeLocalStore';
import { openInputMethodSettings } from './InputMethodSettingsGuide';
import { LearningCommandStore } from './LearningStore';
import { ModelManager } from './ModelManager';
import { findScheme, ImeScheme, normalizeSchemeId, schemeName } from './SchemeCatalog';
import {
  ensureSchemeResourcesPrepared,
  isSchemeResourcesReady,
  resetSchemePreparationState,
  verifySchemeResources
} from './SchemeResources';
import { SettingsStore } from './SettingsStore';
import { configDirectory, migrateLegacyStorage, resolveStorageRoot } from './SharedStorage';
import {
  withBooleanSetting,
  withCandidateFontPackId,
  withCommentOrder,
  withNumberSetting,
  withSentenceDefaults
} from './SettingsMutations';
import { validateVoiceApiKeyConnection, VoiceAsr } from './VoiceAsr';
import { resolveVoiceEngine, VoiceEngineName } from './VoiceEnginePolicy';
import { hasMicrophonePermission } from './VoicePermission';
import { VoiceSettingsStore } from './VoiceSettingsStore';
import { releaseSharedXiaoyiEngine, XiaoyiVoiceAsr } from './VoiceXiaoyiAsr';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerController';
// The unprefixed journal and learning files predate scheme switching and belong to the original default scheme.
const LEGACY_DATA_SCHEME_ID: string = 'tiger_words';

export interface KeyboardPanelInsets {
  extended: boolean;
  left: number;
  right: number;
  bottom: number;
}

export interface LocalTextTarget {
  insert(text: string): void;
  deleteBackward(count: number): void;
  submit(): void;
}

interface UndoEntry {
  kind: string;
  text: string;
  position: number;
  replacement: string;
}

interface ActivePerformanceRequest {
  requestId: number;
  source: string;
  startedNanos: number;
  snapshotViewMicros: number;
  snapshotReads: number;
}

interface PublishedPerformanceRequest {
  requestId: number;
  source: string;
  startedNanos: number;
}

const ACTION_KEY = 0;
const ACTION_CANDIDATE = 1;
const ACTION_SYMBOL = 2;
const ACTION_LITERAL = 3;
const ACTION_MAPPED = 4;

interface PendingNativeAction {
  kind: number;
  input: NativeKeyInput;
  index: number;
  version: number;
  commit: string;
  text: string;
}

interface PendingInputStart {
  keyboardController: inputMethodEngine.KeyboardController;
  inputClient: inputMethodEngine.InputClient;
}

function performanceNanos(): number {
  try {
    return systemDateTime.getUptime(systemDateTime.TimeType.STARTUP, true);
  } catch (_error) {
    return Date.now() * 1000000;
  }
}

function elapsedMicros(startNanos: number): number {
  return Math.max(0, Math.round((performanceNanos() - startNanos) / 1000));
}

export const STORAGE_INPUT_SESSION = 'imeInputSession';
export const STORAGE_VOICE_CONTINUOUS = 'imeVoiceContinuous';
export const STORAGE_KEYBOARD_IMMERSIVE = 'imeKeyboardImmersive';
export const STORAGE_KEYBOARD_DARK = 'imeKeyboardDark';
export const EMPTY_KEYBOARD_INSETS: KeyboardPanelInsets = { extended: false, left: 0, right: 0, bottom: 0 };
export const STORAGE_KEYBOARD_INSETS = 'imeKeyboardPanelInsets';
const PORTRAIT_SOFT_KEYBOARD_HEIGHT = 278;
const LANDSCAPE_SOFT_KEYBOARD_HEIGHT = 238;
const IMMERSIVE_GRADIENT_SCREEN_RATIO = 0.15;
const SHIFT_DOUBLE_TAP_MS = 350;
const EDITOR_HOST_READ_TIMEOUT_MS = 60;
const FOCUS_PROBE_TIMEOUT_MS = 120;
const FOCUS_WATCHDOG_INTERVAL_MS = 600;
const FOCUS_LOSS_CONFIRM_DELAY_MS = 120;
const INPUT_METHOD_CLIENT_ERROR_CODE = 12800003;
const INPUT_METHOD_CLIENT_DETACHED_ERROR_CODE = 12800009;
const INPUT_METHOD_CLIENT_NOT_EDITABLE_ERROR_CODE = 12800016;
const FOCUS_PROBE_UNKNOWN = 0;
const FOCUS_PROBE_FOCUSED = 1;
const FOCUS_PROBE_UNFOCUSED = 2;
const EDITOR_MIRROR_UNKNOWN = '\uFFFC';
const DELETE_UNDO_MAX_ENTRIES = 50;
const DELETE_UNDO_MAX_CHARS = 32 * 1024;
const CLEAR_AFTER_CURSOR_MAX_CHARS = 64 * 1024;
const CLIPBOARD_ENTRY_MAX_CHARS = 64 * 1024;
const UNDO_MAX_ENTRIES = 100;
const UNDO_MAX_CHARS = 64 * 1024;

let sharedController: ImeController | null = null;

export function registerImeController(controller: ImeController): void {
  sharedController = controller;
  AppStorage.setOrCreate(STORAGE_CONTROLLER, controller);
}

export function getImeController(): ImeController | null {
  return sharedController;
}

function errorText(error: Error): string {
  try {
    const code = (error as BusinessError).code;
    if (error.message && error.message.length > 0) {
      return code === undefined ? error.message : `${code}: ${error.message}`;
    }
    const serialized = JSON.stringify(error);
    return serialized && serialized.length > 0 ? serialized : 'unknown error';
  } catch (_error) {
    return 'unknown error';
  }
}

function inputFocusLostError(error: Error): boolean {
  const code = (error as BusinessError).code;
  return code === INPUT_METHOD_CLIENT_ERROR_CODE ||
    code === INPUT_METHOD_CLIENT_DETACHED_ERROR_CODE ||
    code === INPUT_METHOD_CLIENT_NOT_EDITABLE_ERROR_CODE;
}

function emptyOutcome(): NativeKeyOutcome {
  return {
    handled: false,
    cancelComposition: false,
    awaitSentenceDecode: false,
    openAddWord: false,
    commit: ''
  };
}

function queuedOutcome(): NativeKeyOutcome {
  return {
    handled: true,
    cancelComposition: false,
    awaitSentenceDecode: true,
    openAddWord: false,
    commit: ''
  };
}

function emptyPendingAction(kind: number): PendingNativeAction {
  return {
    kind: kind,
    input: { vk: 0, down: false },
    index: 0,
    version: 0,
    commit: '',
    text: ''
  };
}

function mergeOutcome(first: NativeKeyOutcome, second: NativeKeyOutcome): NativeKeyOutcome {
  return {
    handled: first.handled || second.handled,
    cancelComposition: first.cancelComposition || second.cancelComposition,
    awaitSentenceDecode: first.awaitSentenceDecode || second.awaitSentenceDecode,
    openAddWord: first.openAddWord || second.openAddWord,
    commit: first.commit + second.commit
  };
}

function toSnapshotView(
  data: NativeSnapshotData,
  previous: SnapshotView | null,
  traditionalModeUnchanged: boolean
): SnapshotView {
  const reusable = traditionalModeUnchanged && previous !== null && data.version !== 0 &&
    data.version === previous.version && data.raw === previous.raw && data.mode === previous.mode;
  const prior = previous as SnapshotView;
  const allCandidates: CandidateView[] = reusable ? prior.allCandidates : data.allCandidates;
  const candidates: CandidateView[] = reusable ? prior.candidates :
    (data.page === 0 && data.candidates.length === allCandidates.length ? allCandidates : data.candidates);
  return {
    chinese: data.chinese,
    mode: data.mode,
    raw: data.raw,
    surface: data.surface,
    page: data.page,
    total: data.total,
    selectedCandidate: data.selectedCandidate,
    version: data.version,
    sentenceDecodePending: data.sentenceDecodePending,
    compositionCursor: data.raw.length,
    compositionGroups: reusable ? prior.compositionGroups :
      (data.compositionGroups === undefined ? [] : data.compositionGroups),
    candidates: candidates,
    allCandidates: allCandidates
  };
}

function enterActionLabel(enterKeyType: number): string {
  if (enterKeyType === inputMethodEngine.ENTER_KEY_TYPE_GO) {
    return '前往';
  }
  if (enterKeyType === inputMethodEngine.ENTER_KEY_TYPE_SEARCH) {
    return '搜索';
  }
  if (enterKeyType === inputMethodEngine.ENTER_KEY_TYPE_SEND) {
    return '发送';
  }
  if (enterKeyType === inputMethodEngine.ENTER_KEY_TYPE_NEXT) {
    return '下一项';
  }
  if (enterKeyType === inputMethodEngine.ENTER_KEY_TYPE_DONE) {
    return '完成';
  }
  if (enterKeyType === inputMethodEngine.ENTER_KEY_TYPE_PREVIOUS) {
    return '上一项';
  }
  return '';
}

export class ImeController {
  private readonly context: InputMethodExtensionContext;
  private coreDirectory: string;
  private modelsDirectory: string;
  private configDirectory: string;
  private learningDirectory: string;
  private tmpDirectory: string;
  private storageRoot: string;
  private readonly localConfigDirectory: string;
  private readonly imeLocalDirectory: string;
  private readonly keyboardLayoutStore: KeyboardLayoutStore;
  private readonly toolbarShortcutStore: ToolbarShortcutStore;
  private readonly traditionalInputStore: TraditionalInputStore;
  private settingsStore: SettingsStore;
  private clipboardStore: ClipboardStore;
  private modelManager: ModelManager;
  private candidateFontRuntime: CandidateFontRuntime;
  private keyboardLayout: number = DEFAULT_KEYBOARD_LAYOUT;
  private toolbarShortcutIds: string[] = DEFAULT_TOOLBAR_SHORTCUT_IDS.slice();
  private traditionalInput: TraditionalInputSettings =
    cloneTraditionalInputSettings(DEFAULT_TRADITIONAL_INPUT_SETTINGS);

  private handle: number = 0;
  private ready: boolean = false;
  private destroyed: boolean = false;
  private engineInitializationSequence: number = 0;
  private settings: ImeSettings = cloneSettings(DEFAULT_SETTINGS);
  private snapshot: SnapshotView = EMPTY_SNAPSHOT;
  private snapshotTraditionalMode: number = 0;
  private statusView: StatusView = DEFAULT_STATUS_VIEW;
  private cursor: CursorView = EMPTY_CURSOR;

  private inputMethodAbility: inputMethodEngine.InputMethodAbility | null = null;
  private keyboardDelegate: inputMethodEngine.KeyboardDelegate | null = null;
  private keyboardController: inputMethodEngine.KeyboardController | null = null;
  private inputClient: inputMethodEngine.InputClient | null = null;
  private editorAttribute: inputMethodEngine.EditorAttribute | null = null;
  private lastEditorKeyboardPattern: number = -1;
  private editorKeyboardRequestSequence: number = 0;
  private panel: inputMethodEngine.Panel | null = null;
  private toolbarPanel: inputMethodEngine.Panel | null = null;
  private panelFlag: number = -1;
  private softKeyboardLayoutKey: string = '';
  private panelSized: boolean = false;
  private systemPanelInsetsSequence: number = 0;
  private darkKeyboard: boolean = false;
  private panelView: string = 'keyboard';
  private panelReturnView: string = '';
  private is2in1: boolean = false;
  private hasPhysicalKeyboard: boolean = false;
  private temporarySoftKeyboard: boolean = false;
  // Session-scoped override of the persistent commonCharsetOnly setting. Null
  // means "follow settings"; reset whenever the input session ends.
  private tempCharsetOverride: boolean | null = null;
  private panelInitializing: boolean = false;
  private controllerStarted: boolean = false;
  private pendingInputStart: PendingInputStart | null = null;
  private toolbarPanelTask: Promise<inputMethodEngine.Panel | null> | null = null;
  private inputDeviceRefreshSequence: number = 0;
  private candidatePanelExpanded: boolean = false;
  private candidateShown: boolean = false;
  private candidatePanelPositionTask: Promise<void> | null = null;
  private candidatePanelPositionPending: boolean = false;
  private candidatePanelSizeKey: string = '';
  private candidatePanelX: number = -1;
  private candidatePanelY: number = -1;
  private candidatePanelGeometryVersion: number = 0;
  private toolbarShown: boolean = false;
  private toolbarPositionX: number = -1;
  private toolbarPositionY: number = -1;
  private toolbarDragOriginX: number = 0;
  private toolbarDragOriginY: number = 0;
  private toolbarDragStartPointerX: number = 0;
  private toolbarDragStartPointerY: number = 0;
  private toolbarMoveTargetX: number = 0;
  private toolbarMoveTargetY: number = 0;
  private toolbarMoving: boolean = false;
  private toolbarNativeMoving: boolean = false;
  private toolbarDragClamped: boolean = false;
  private toolbarLayoutKey: string = '';
  private toolbarSyncSequence: number = 0;
  private toolbarRequestSequence: number = 0;
  private toolbarRecoverSequence: number = 0;
  private focusReconcileSequence: number = 0;
  private focusWatchdogSequence: number = 0;
  private focusWatchdogTimer: number = -1;
  private previewSupported: boolean = false;
  private previewActive: boolean = false;
  private fallbackPreviewLength: number = 0;
  private previewStart: number = -1;
  private undoHistory: UndoEntry[] = [];
  private redoHistory: UndoEntry[] = [];
  private activeDeleteRunText: string = '';
  private deleteRunActive: boolean = false;
  private deleteRunStartCursor: number = -1;
  private compositionCursor: number = 0;
  private readonly editedPhysicalKeys: Set<number> = new Set<number>();
  private selectionBegin: number = -1;
  private selectionEnd: number = -1;
  private editorMirrorText: string = '';
  private editorMirrorValid: boolean = false;
  private privateInput: boolean = false;
  private softShift: boolean = false;
  private shiftLocked: boolean = false;
  private lastShiftTapAt: number = 0;
  private displayCallback: ((event: number) => void) | null = null;
  private clipboardItems: ClipboardItemView[] = [];
  private phraseItems: PhraseItemView[] = [];
  private clipboardBoard: pasteboard.SystemPasteboard | null = null;
  private clipboardListening: boolean = false;
  private clipboardAvailable: boolean = true;
  private clipboardPermissionGranted: boolean = false;
  private clipboardPermissionRequesting: boolean = false;
  private clipboardPermissionTimer: number = -1;
  private clipboardPermissionDeadline: number = 0;
  private clipboardCandidateShownIds: Set<string> = new Set<string>();
  private entrySequence: number = 0;
  private performanceRequestSequence: number = 0;
  private activePerformanceRequest: ActivePerformanceRequest | null = null;
  private publishedPerformanceRequest: PublishedPerformanceRequest | null = null;
  private performanceDisplayTimer: number = -1;
  private queuedNativeActions: PendingNativeAction[] = [];
  private editorSessionGeneration: number = 0;
  private editorQueue: Promise<void> = Promise.resolve();
  private decodeListenerHandle: number = 0;
  private latestDecodeRequestSequence: number = 0;
  private tracePublishStart: number = 0;
  private tracePublishVersion: number = 0;
  private tracePublishSequence: number = 0;
  private decodeEditorGeneration: number = -1;
  private localTarget: LocalTextTarget | null = null;
  private localLiteralMode: boolean = false;
  private voice: VoiceAsr | XiaoyiVoiceAsr | null = null;
  private voiceText: string = '';
  private voiceSequence: number = 0;
  private voiceExpectedCursor: number = -1;
  private voicePreviewLength: number = 0;
  private voicePreviewMaxLength: number = 0;
  private voicePreviewInEditor: boolean = false;
  private voicePhysicalTrigger: boolean = false;
  private voiceToolbarTrigger: boolean = false;
  private voiceContinuousPending: boolean = false;
  private voiceHoldActive: boolean = false;
  private voicePreflight: boolean = false;
  private voiceNewlinePending: boolean = false;
  private voicePermissionTimer: number = -1;
  private voicePermissionDeadline: number = 0;
  private voicePermissionAwaitingResult: boolean = false;
  private voiceKeyEntryPending: boolean = false;
  private voiceKeyStore: VoiceSettingsStore;
  private savedVoiceKey: string = '';
  private pastedVoiceKey: string = '';
  private voiceKeyClipboardReady: boolean = false;
  private altVoiceTimer: number = -1;
  private altDown: boolean = false;
  private preservePanelOnMainAppLaunch: boolean = false;

  private readonly onInputStartCallback = (
    keyboardController: inputMethodEngine.KeyboardController,
    inputClient: inputMethodEngine.InputClient
  ): void => {
    if (!this.controllerStarted) {
      this.pendingInputStart = { keyboardController: keyboardController, inputClient: inputClient };
      return;
    }
    this.cancelVoice();
    this.cancelClipboardPermissionWait();
    this.refreshClipboardPermissionState();
    hilog.info(DOMAIN, TAG, 'inputStart');
    this.invalidateEditorSession(true);
    this.queuedNativeActions = [];
    this.focusReconcileSequence++;
    this.keyboardController = keyboardController;
    this.inputClient = inputClient;
    this.localTarget = null;
    this.localLiteralMode = false;
    const session = AppStorage.get<number>(STORAGE_INPUT_SESSION);
    AppStorage.setOrCreate(STORAGE_INPUT_SESSION, (session === undefined ? 0 : session) + 1);
    this.lastEditorKeyboardPattern = -1;
    this.publishEditorKeyboardRequest('letters');
    this.previewActive = false;
    this.fallbackPreviewLength = 0;
    this.previewStart = -1;
    this.undoHistory = [];
    this.redoHistory = [];
    this.compositionCursor = 0;
    this.editedPhysicalKeys.clear();
    this.selectionBegin = -1;
    this.selectionEnd = -1;
    this.resetEditorMirror();
    this.activeDeleteRunText = '';
    this.deleteRunActive = false;
    this.deleteRunStartCursor = -1;
    if (this.panel === null) {
      this.initializePanel().catch((error: Error) => {
        hilog.error(DOMAIN, TAG, 'late panel initialization failed: %{public}s', errorText(error));
      });
    }
    this.previewSupported = false;
    const generation = this.editorSessionGeneration;
    inputClient.getEditorAttribute().then((attribute: inputMethodEngine.EditorAttribute) => {
      if (this.destroyed || generation !== this.editorSessionGeneration || this.inputClient !== inputClient) {
        return;
      }
      this.applyEditorAttribute(attribute);
      this.applySystemPanelAppearance();
    }).catch((error: Error) => {
      if (this.destroyed || generation !== this.editorSessionGeneration || this.inputClient !== inputClient) {
        return;
      }
      hilog.warn(DOMAIN, TAG, 'getEditorAttribute failed: %{public}s', errorText(error));
      this.previewSupported = false;
    });
    this.applySystemPanelAppearance();
    this.refreshSecurityMode();
    this.syncSharedState();
    this.preservePanelOnMainAppLaunch = false;
    if (this.handle > 0) {
      try {
        focusChanged(this.handle);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'focusChanged failed: %{public}s', errorText(error as Error));
      }
    }
    this.refreshStatus();
    this.ensureFloatingToolbarVisible();
    if (this.voicePermissionAwaitingResult) {
      try {
        if (!this.completeVoicePermissionIfGranted()) {
          this.finishVoicePermissionWait(VOICE_STATE_PERMISSION_DENIED);
        }
      } catch (_error) {
        this.finishVoicePermissionWait(VOICE_STATE_PERMISSION_DENIED);
      }
    }
    if (this.voiceKeyEntryPending) {
      this.openVoiceKeyEntry();
    }
  };

  private readonly onInputStopCallback = (): void => {
    this.pendingInputStart = null;
    hilog.info(DOMAIN, TAG, 'inputStop');
    this.finishInputSession();
  };

  private finishInputSession(): void {
    this.clearPerformanceRequest();
    this.invalidateEditorSession(true);
    this.inputClient = null;
    this.keyboardController = null;
    this.queuedNativeActions = [];
    this.cancelVoice();
    this.cancelClipboardPermissionWait();
    this.focusReconcileSequence++;
    this.localTarget = null;
    this.localLiteralMode = false;
    if (this.handle > 0) {
      try {
        nativeCancel(this.handle);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'cancel on input finish failed: %{public}s', errorText(error as Error));
      }
    }
    this.editorAttribute = null;
    this.lastEditorKeyboardPattern = -1;
    this.publishKeyboardImmersive();
    this.previewSupported = false;
    this.previewActive = false;
    this.previewStart = -1;
    this.undoHistory = [];
    this.redoHistory = [];
    this.compositionCursor = 0;
    this.selectionBegin = -1;
    this.selectionEnd = -1;
    this.resetEditorMirror();
    this.activeDeleteRunText = '';
    this.deleteRunActive = false;
    this.deleteRunStartCursor = -1;
    this.setTemporarySoftKeyboard(false);
    this.clearTempCharset();
    this.hideFloatingToolbar().catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'hide floating toolbar failed: %{public}s', errorText(error));
    });
    if (this.handle > 0) {
      const view = this.readSnapshotView();
      this.publishSnapshot(view);
    }
    if (!this.preservePanelOnMainAppLaunch && this.panelView !== this.basePanelView()) {
      this.setPanelView(this.basePanelView());
    } else if (!this.preservePanelOnMainAppLaunch) {
      this.panelReturnView = '';
    }
  }

  private editorSessionActive(generation: number): boolean {
    return !this.destroyed && generation === this.editorSessionGeneration && this.inputClient !== null;
  }

  private invalidateEditorSession(cleanupFallback: boolean): void {
    const previousClient = this.inputClient;
    const fallbackLength = this.fallbackPreviewLength;
    this.editorSessionGeneration++;
    this.tracePublishStart = 0;
    this.editorQueue = Promise.resolve();
    this.previewActive = false;
    this.fallbackPreviewLength = 0;
    this.previewStart = -1;
    if (cleanupFallback && previousClient !== null && fallbackLength > 0) {
      this.fireHostCall(() => previousClient.deleteForward(fallbackLength), 'cleanup fallback');
    }
  }

  private enqueueEditorOperation(
    operation: (client: inputMethodEngine.InputClient, generation: number) => Promise<void>
  ): void {
    const client = this.inputClient;
    if (client === null) {
      return;
    }
    const generation = this.editorSessionGeneration;
    const run = async (): Promise<void> => {
      if (!this.editorSessionActive(generation)) {
        return;
      }
      try {
        await operation(client, generation);
      } catch (error) {
        if (this.editorSessionActive(generation)) {
          hilog.warn(DOMAIN, TAG, 'editor operation failed: %{public}s', errorText(error as Error));
        }
      }
    };
    this.editorQueue = this.editorQueue.then(run).catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'editor queue failed: %{public}s', errorText(error));
    });
  }

  private cachedEditorCursorIndex(): number {
    if (this.selectionBegin >= 0 && this.selectionBegin === this.selectionEnd) {
      return this.selectionBegin;
    }
    return -1;
  }

  private localEditorCursorPosition(): number {
    const cached = this.cachedEditorCursorIndex();
    return cached >= 0 ? cached : 0;
  }

  private resetEditorMirror(): void {
    this.editorMirrorText = '';
    this.editorMirrorValid = false;
  }

  private mirrorInsertText(position: number, text: string): void {
    if (text.length === 0) {
      return;
    }
    const target = Math.max(0, position);
    if (!this.editorMirrorValid) {
      this.editorMirrorText = target > 0 ? EDITOR_MIRROR_UNKNOWN.repeat(target) : '';
      this.editorMirrorValid = true;
    }
    if (target > this.editorMirrorText.length) {
      this.editorMirrorText += EDITOR_MIRROR_UNKNOWN.repeat(target - this.editorMirrorText.length);
    }
    this.editorMirrorText =
      this.editorMirrorText.slice(0, target) + text + this.editorMirrorText.slice(target);
  }

  private mirrorDeleteText(position: number, length: number, beforeCursor: boolean): string {
    if (!this.editorMirrorValid || length <= 0 || position < 0) {
      return '';
    }
    let start = 0;
    let end = 0;
    if (beforeCursor) {
      if (position > this.editorMirrorText.length) {
        this.resetEditorMirror();
        return '';
      }
      start = Math.max(0, position - length);
      end = position;
    } else {
      start = Math.min(position, this.editorMirrorText.length);
      end = Math.min(this.editorMirrorText.length, start + length);
    }
    const removed = this.editorMirrorText.slice(start, end);
    this.editorMirrorText = this.editorMirrorText.slice(0, start) + this.editorMirrorText.slice(end);
    return removed;
  }

  private mirrorReplaceRange(start: number, end: number, text: string): void {
    if (!this.editorMirrorValid) {
      return;
    }
    const from = Math.max(0, Math.min(start, this.editorMirrorText.length));
    const to = Math.max(from, Math.min(end, this.editorMirrorText.length));
    this.editorMirrorText = this.editorMirrorText.slice(0, from) + text + this.editorMirrorText.slice(to);
  }

  private restorableMirrorText(removed: string): string {
    if (removed.length === 0) {
      return '';
    }
    if (removed.indexOf(EDITOR_MIRROR_UNKNOWN) >= 0) {
      let result = '';
      for (let index = 0; index < removed.length; index++) {
        const ch = removed.charAt(index);
        if (ch !== EDITOR_MIRROR_UNKNOWN) {
          result += ch;
        }
      }
      return result;
    }
    return removed;
  }

  private mirrorSelectedText(begin: number, end: number): string {
    if (!this.editorMirrorValid || begin < 0 || end <= begin || end > this.editorMirrorText.length) {
      return '';
    }
    return this.restorableMirrorText(this.editorMirrorText.slice(begin, end));
  }

  private fireHostCall<T>(invoke: () => Promise<T>, label: string): void {
    try {
      invoke().then((_result: T) => {
      }).catch((error: Error) => {
        hilog.warn(DOMAIN, TAG, '%{public}s failed: %{public}s', label, errorText(error));
      });
    } catch (error) {
      hilog.warn(DOMAIN, TAG, '%{public}s failed: %{public}s', label, errorText(error as Error));
    }
  }

  private hostCallWithTimeout<T>(
    invoke: () => Promise<T>,
    fallback: T,
    label: string,
    timeoutMs: number = EDITOR_HOST_READ_TIMEOUT_MS
  ): Promise<T> {
    return new Promise<T>((resolve: (value: T) => void) => {
      let settled = false;
      let timer = -1;
      const finish = (value: T): void => {
        if (settled) {
          return;
        }
        settled = true;
        if (timer >= 0) {
          clearTimeout(timer);
        }
        resolve(value);
      };
      timer = setTimeout(() => {
        if (settled) {
          return;
        }
        settled = true;
        hilog.warn(DOMAIN, TAG, '%{public}s timed out', label);
        resolve(fallback);
      }, timeoutMs);
      try {
        invoke().then((value: T) => {
          finish(value);
        }).catch((error: Error) => {
          if (settled) {
            return;
          }
          hilog.warn(DOMAIN, TAG, '%{public}s failed: %{public}s', label, errorText(error));
          finish(fallback);
        });
      } catch (error) {
        if (!settled) {
          hilog.warn(DOMAIN, TAG, '%{public}s failed: %{public}s', label, errorText(error as Error));
        }
        finish(fallback);
      }
    });
  }

  private queryInputFocus(onResult: (focused: boolean) => void): void {
    const client = this.inputClient;
    if (client === null) {
      onResult(false);
      return;
    }
    const generation = this.editorSessionGeneration;
    this.hostCallWithTimeout<number>(
      () => client.getTextIndexAtCursor(),
      -1,
      'getTextIndexAtCursor'
    ).then((index: number) => {
      if (this.destroyed || generation !== this.editorSessionGeneration || this.inputClient !== client) {
        return;
      }
      onResult(index >= 0);
    });
  }

  private probeInputFocus(
    client: inputMethodEngine.InputClient,
    generation: number,
    onResult: (state: number) => void
  ): void {
    let settled = false;
    let timer = -1;
    const finish = (state: number): void => {
      if (settled) {
        return;
      }
      settled = true;
      if (timer >= 0) {
        clearTimeout(timer);
      }
      if (this.destroyed || generation !== this.editorSessionGeneration || this.inputClient !== client) {
        return;
      }
      onResult(state);
    };
    timer = setTimeout(() => {
      finish(FOCUS_PROBE_UNKNOWN);
    }, FOCUS_PROBE_TIMEOUT_MS);
    try {
      client.getTextIndexAtCursor().then((_index: number) => {
        finish(FOCUS_PROBE_FOCUSED);
      }).catch((error: Error) => {
        finish(inputFocusLostError(error) ? FOCUS_PROBE_UNFOCUSED : FOCUS_PROBE_UNKNOWN);
      });
    } catch (error) {
      finish(inputFocusLostError(error as Error) ? FOCUS_PROBE_UNFOCUSED : FOCUS_PROBE_UNKNOWN);
    }
  }

  private stopFocusWatchdog(): void {
    this.focusWatchdogSequence++;
    if (this.focusWatchdogTimer >= 0) {
      clearTimeout(this.focusWatchdogTimer);
      this.focusWatchdogTimer = -1;
    }
  }

  private armFocusWatchdog(
    delayMs: number = FOCUS_WATCHDOG_INTERVAL_MS,
    confirmUnfocused: boolean = false
  ): void {
    if (this.destroyed || !this.canShowFloatingToolbar()) {
      this.stopFocusWatchdog();
      return;
    }
    const sequence = ++this.focusWatchdogSequence;
    if (this.focusWatchdogTimer >= 0) {
      clearTimeout(this.focusWatchdogTimer);
    }
    this.focusWatchdogTimer = setTimeout(() => {
      this.focusWatchdogTimer = -1;
      if (this.destroyed || sequence !== this.focusWatchdogSequence || !this.canShowFloatingToolbar()) {
        return;
      }
      const client = this.inputClient;
      if (client === null) {
        this.finishInputSession();
        return;
      }
      const generation = this.editorSessionGeneration;
      this.probeInputFocus(client, generation, (state: number) => {
        if (this.destroyed || sequence !== this.focusWatchdogSequence ||
          !this.canShowFloatingToolbar() || generation !== this.editorSessionGeneration ||
          this.inputClient !== client) {
          return;
        }
        if (state === FOCUS_PROBE_UNFOCUSED) {
          if (!confirmUnfocused) {
            this.armFocusWatchdog(FOCUS_LOSS_CONFIRM_DELAY_MS, true);
            return;
          }
          hilog.info(DOMAIN, TAG, 'input focus lost, hide floating toolbar');
          this.finishInputSession();
          return;
        }
        this.armFocusWatchdog();
      });
    }, delayMs);
  }

  private reconcileInputFocus(delayMs: number): void {
    const sequence = ++this.focusReconcileSequence;
    const check = (): void => {
      if (this.destroyed || sequence !== this.focusReconcileSequence) {
        return;
      }
      if (this.inputClient !== null) {
        this.queryInputFocus((focused: boolean) => {
          if (this.destroyed || sequence !== this.focusReconcileSequence) {
            return;
          }
          if (!focused) {
            this.finishInputSession();
          }
        });
      }
    };
    if (delayMs <= 0) {
      check();
      return;
    }
    setTimeout(check, delayMs);
  }

  private readonly onKeyboardHide = (): void => {
    this.traceSentenceEvent('keyboard_hide');
    if (this.destroyed) {
      return;
    }
    // 物理键盘候选模式下，输入框失焦时系统只下发 keyboardHide，不一定会回调 inputStop。
    this.queryInputFocus((focused: boolean) => {
      if (this.destroyed) {
        return;
      }
      if (!this.temporarySoftKeyboard && !focused) {
        this.finishInputSession();
        return;
      }
      if (AppStorage.get<boolean>(STORAGE_VOICE_CONTINUOUS) === true) {
        if (focused) {
          this.stopVoice();
        } else {
          this.cancelVoice();
        }
      }
      // 软键盘收起或切换窗口时焦点状态可能稍后才更新，延迟复核一次。
      this.reconcileInputFocus(80);
    });
  };

  private readonly onEditorAttributeChanged = (attribute: inputMethodEngine.EditorAttribute): void => {
    this.applyEditorAttribute(attribute);
    this.applySystemPanelAppearance();
  };

  private readonly onSecurityModeChanged = (mode: inputMethodEngine.SecurityMode): void => {
    this.applySecurityMode(mode);
  };

  private readonly onPhysicalKey = (event: InputKeyEvent): boolean => {
    return this.handlePhysicalKey(event);
  };

  private readonly onInputDeviceChanged = (event: inputDevice.DeviceListener): void => {
    if (this.destroyed) {
      return;
    }
    hilog.info(DOMAIN, TAG, 'input device changed: %{public}s %{public}d', event.type, event.deviceId);
    this.refreshPhysicalKeyboardState().catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'refresh input device failed: %{public}s', errorText(error));
    });
  };

  private readonly onPanelHide = (): void => {
    this.traceSentenceEvent('panel_hide');
    if (this.destroyed || !this.temporarySoftKeyboard) {
      return;
    }
    this.setTemporarySoftKeyboard(false);
    if (this.isManagementView()) {
      return;
    }
    this.queryInputFocus((focused: boolean) => {
      if (this.destroyed) {
        return;
      }
      if (!focused) {
        this.finishInputSession();
        return;
      }
      this.restoreCandidatePanelMode();
    });
  };

  private readonly onPanelShow = (): void => {
    this.traceSentenceEvent('panel_show');
    this.syncCandidateFontFromSettings();
    this.refreshSystemPanelInsets().catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'refresh system panel insets failed: %{public}s', errorText(error));
    });
  };

  private readonly onPanelSizeChange = (): void => {
    this.refreshSystemPanelInsets().catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'refresh system panel insets failed: %{public}s', errorText(error));
    });
  };

  private readonly onToolbarPanelHide = (): void => {
    hilog.info(DOMAIN, TAG, 'toolbar panel hide');
    this.toolbarShown = false;
    this.stopFocusWatchdog();
    if (this.destroyed || !this.canShowFloatingToolbar()) {
      return;
    }
    this.queryInputFocus((focused: boolean) => {
      if (this.destroyed || !this.canShowFloatingToolbar()) {
        return;
      }
      if (!focused) {
        this.finishInputSession();
        return;
      }
      this.scheduleToolbarRecovery();
    });
  };

  private scheduleToolbarRecovery(): void {
    const sequence = ++this.toolbarRecoverSequence;
    setTimeout(() => {
      if (this.destroyed || sequence !== this.toolbarRecoverSequence || !this.canShowFloatingToolbar()) {
        return;
      }
      this.ensureFloatingToolbarVisible();
    }, 120);
  };

  private readonly onCursorContextChanged = (x: number, y: number, height: number): void => {
    if (this.voice !== null) {
      this.voiceCheckCursorOnContextChange();
    }
    if (this.cursor.valid && this.cursor.x === x && this.cursor.y === y && this.cursor.height === height) {
      return;
    }
    this.cursor = { x: x, y: y, height: height, valid: true };
    if (this.hasActiveCandidatePanel() && this.panelView === 'candidate') {
      this.positionCandidatePanel().catch((error: Error) => {
        hilog.warn(DOMAIN, TAG, 'position candidate failed: %{public}s', errorText(error));
      });
    }
  };

  private readonly onSelectionChanged = (
    _oldBegin: number,
    _oldEnd: number,
    newBegin: number,
    newEnd: number
  ): void => {
    this.selectionBegin = newBegin;
    this.selectionEnd = newEnd;
  };

  private readonly onClipboardUpdate = (): void => {
    this.syncSystemClipboard();
  };

  constructor(context: InputMethodExtensionContext) {
    this.context = context;
    this.localConfigDirectory = configDirectory(context.filesDir);
    this.imeLocalDirectory = imeLocalDirectory(context.filesDir);
    this.keyboardLayoutStore = new KeyboardLayoutStore(context.filesDir);
    this.toolbarShortcutStore = new ToolbarShortcutStore(context.filesDir);
    this.traditionalInputStore = new TraditionalInputStore(context.filesDir);
    this.coreDirectory = `${context.filesDir}/core`;
    this.modelsDirectory = `${context.filesDir}/models`;
    this.storageRoot = context.filesDir;
    this.configDirectory = this.localConfigDirectory;
    this.voiceKeyStore = new VoiceSettingsStore(this.configDirectory);
    this.learningDirectory = `${context.filesDir}/learning`;
    this.tmpDirectory = `${context.filesDir}/tmp`;
    this.settingsStore = new SettingsStore(this.configDirectory);
    this.clipboardStore = new ClipboardStore(this.configDirectory, this.imeLocalDirectory);
    this.modelManager = new ModelManager(context.filesDir, (view: ModelView) => {
      AppStorage.setOrCreate(STORAGE_MODEL, view);
    });
    this.candidateFontRuntime = new CandidateFontRuntime(this.storageRoot);
  }

  onCreate(): void {
    this.destroyed = false;
    this.registerListeners();
    resolveStorageRoot(this.context).then((storage) => {
      if (this.destroyed) {
        return;
      }
      if (storage.shared) {
        migrateLegacyStorage(this.context.filesDir, storage.root, true);
        this.configureStorage(storage.root);
      }
      this.startController();
    }).catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'resolve shared storage failed: %{public}s', errorText(error));
      if (!this.destroyed) {
        this.startController();
      }
    });
  }

  private configureStorage(root: string): void {
    this.storageRoot = root;
    this.coreDirectory = `${root}/core`;
    this.modelsDirectory = `${root}/models`;
    this.configDirectory = configDirectory(root);
    this.learningDirectory = `${root}/learning`;
    this.tmpDirectory = `${root}/tmp`;
    this.voiceKeyStore = new VoiceSettingsStore(this.configDirectory);
    this.settingsStore = new SettingsStore(this.configDirectory);
    this.clipboardStore = new ClipboardStore(this.configDirectory, this.imeLocalDirectory);
    this.modelManager = new ModelManager(root, (view: ModelView) => {
      AppStorage.setOrCreate(STORAGE_MODEL, view);
    });
    this.candidateFontRuntime.setRoot(root);
  }

  private startController(): void {
    this.ensureDirectories();
    this.clipboardStore.migrateClipboardFrom(this.configDirectory);
    this.clipboardStore.migrateClipboardFrom(this.localConfigDirectory);
    this.keyboardLayout = this.loadKeyboardLayout();
    this.toolbarShortcutIds = this.loadToolbarShortcutIds();
    this.traditionalInput = this.loadTraditionalInput();
    this.settings = this.settingsStore.load();
    this.publishSettings();
    AppStorage.setOrCreate(STORAGE_CANDIDATE_FONT_FAMILY, SYSTEM_FONT_FAMILY);
    this.candidateFontRuntime.sync(this.settings.candidateFontPackId);
    this.loadClipboardData();
    this.is2in1 = deviceInfo.deviceType === '2in1';
    this.hasPhysicalKeyboard = false;
    this.panelView = 'keyboard';
    this.panelReturnView = '';
    this.clipboardPermissionGranted = hasClipboardPermission();
    this.clipboardPermissionRequesting = false;
    this.clipboardPermissionTimer = -1;
    AppStorage.setOrCreate(STORAGE_READY, false);
    AppStorage.setOrCreate(STORAGE_INIT_ERROR, '');
    AppStorage.setOrCreate(STORAGE_SNAPSHOT, EMPTY_SNAPSHOT);
    AppStorage.setOrCreate(STORAGE_CHINESE, EMPTY_SNAPSHOT.chinese);
    AppStorage.setOrCreate(STORAGE_STATUS, DEFAULT_STATUS_VIEW);
    AppStorage.setOrCreate(STORAGE_MODEL, DEFAULT_MODEL_VIEW);
    AppStorage.setOrCreate(STORAGE_SECURITY_FULL, false);
    AppStorage.setOrCreate(STORAGE_FULL_ACCESS_GUIDE_FEATURE, '');
    AppStorage.setOrCreate(STORAGE_IS_2IN1, this.is2in1);
    AppStorage.setOrCreate(STORAGE_HAS_PHYSICAL_KEYBOARD, false);
    AppStorage.setOrCreate(STORAGE_TEMPORARY_SOFT_KEYBOARD, false);
    AppStorage.setOrCreate(STORAGE_FLOATING_CANDIDATES_EXPANDED, false);
    AppStorage.setOrCreate(STORAGE_FLOATING_TOOL_REQUEST, EMPTY_FLOATING_TOOL_REQUEST);
    AppStorage.setOrCreate(STORAGE_CLIPBOARD_PERMISSION_GRANTED, this.clipboardPermissionGranted);
    AppStorage.setOrCreate(STORAGE_CLIPBOARD_PERMISSION_REQUESTING, false);
    AppStorage.setOrCreate(STORAGE_PANEL_VIEW, this.panelView);
    AppStorage.setOrCreate(STORAGE_SCHEME_NAME, schemeName(this.settings.schemeId));
    this.publishKeyboardInsets(EMPTY_KEYBOARD_INSETS);
    AppStorage.setOrCreate(STORAGE_KEYBOARD_IMMERSIVE, false);
    AppStorage.setOrCreate(STORAGE_KEYBOARD_DARK, false);
    AppStorage.setOrCreate(STORAGE_SOFT_SHIFT, false);
    AppStorage.setOrCreate(STORAGE_SHIFT_LOCKED, false);
    AppStorage.setOrCreate(STORAGE_PRIVATE_INPUT, false);
    AppStorage.setOrCreate(STORAGE_INPUT_PATTERN, 0);
    AppStorage.setOrCreate(STORAGE_EDITOR_KEYBOARD_REQUEST, EMPTY_EDITOR_KEYBOARD_REQUEST);
    AppStorage.setOrCreate(STORAGE_ENTER_ACTION_LABEL, '');
    AppStorage.setOrCreate(STORAGE_CURSOR, EMPTY_CURSOR);
    AppStorage.setOrCreate(STORAGE_VOICE_TEXT, '');
    AppStorage.setOrCreate(STORAGE_VOICE_STATE, 'idle');
    AppStorage.setOrCreate(STORAGE_VOICE_CONTINUOUS, false);
    AppStorage.setOrCreate(STORAGE_VOICE_KEY_SAVED, this.voiceKeyStore.hasSavedKey());
    AppStorage.setOrCreate(STORAGE_VOICE_OPEN_KEY_ENTRY, 0);
    AppStorage.setOrCreate(STORAGE_VOICE_HOTWORDS, []);
    AppStorage.setOrCreate(STORAGE_VOICE_LEVEL, 0);
    this.loadSavedVoiceHotwords();
    registerImeController(this);
    this.startClipboardMonitor();
    this.prepareAndInitializeEngine();
    this.refreshPhysicalKeyboardState().catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'initial physical keyboard check failed: %{public}s', errorText(error));
    });
    this.initializePanel().catch((error: Error) => {
      hilog.error(DOMAIN, TAG, 'panel initialization failed: %{public}s', errorText(error));
    });
    this.refreshSecurityMode();
    this.controllerStarted = true;
    const pending = this.pendingInputStart;
    this.pendingInputStart = null;
    if (pending !== null && !this.destroyed) {
      this.onInputStartCallback(pending.keyboardController, pending.inputClient);
    }
  }

  private loadKeyboardLayout(): number {
    const localLayout = this.keyboardLayoutStore.load();
    if (localLayout !== null) {
      return localLayout;
    }
    let legacyLayout = this.settingsStore.loadLegacyKeyboardLayout();
    if (legacyLayout === null) {
      legacyLayout = new SettingsStore(this.localConfigDirectory).loadLegacyKeyboardLayout();
    }
    const layout = legacyLayout !== null ? legacyLayout : DEFAULT_KEYBOARD_LAYOUT;
    try {
      this.keyboardLayoutStore.save(layout);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'save keyboard layout migration failed: %{public}s',
        errorText(error as Error));
    }
    return layout;
  }

  private loadToolbarShortcutIds(): string[] {
    const localIds = this.toolbarShortcutStore.load();
    if (localIds !== null) {
      return localIds;
    }
    let legacyIds = this.settingsStore.loadLegacyToolbarShortcutIds();
    if (legacyIds === null) {
      legacyIds = new SettingsStore(this.localConfigDirectory).loadLegacyToolbarShortcutIds();
    }
    const ids = legacyIds !== null ? legacyIds : DEFAULT_TOOLBAR_SHORTCUT_IDS.slice();
    try {
      this.toolbarShortcutStore.save(ids);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'save toolbar shortcut migration failed: %{public}s',
        errorText(error as Error));
    }
    return ids;
  }

  private loadTraditionalInput(): TraditionalInputSettings {
    const stored = this.traditionalInputStore.load();
    if (stored !== null) {
      return normalizeTraditionalInputSettings(stored);
    }
    return cloneTraditionalInputSettings(DEFAULT_TRADITIONAL_INPUT_SETTINGS);
  }

  private async loadSavedVoiceHotwords(): Promise<void> {
    try {
      const hotwords = await this.voiceKeyStore.loadHotwords();
      if (!this.destroyed) {
        AppStorage.setOrCreate(STORAGE_VOICE_HOTWORDS, hotwords);
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'load voice hotwords failed: %{public}s', errorText(error as Error));
    }
  }

  onDestroy(): void {
    this.clearPerformanceRequest();
    this.cancelVoice();
    releaseSharedXiaoyiEngine();
    this.cancelClipboardPermissionWait();
    this.destroyed = true;
    this.candidateFontRuntime.dispose();
    this.engineInitializationSequence++;
    this.invalidateEditorSession(false);
    this.controllerStarted = false;
    this.pendingInputStart = null;
    this.savedVoiceKey = '';
    this.pastedVoiceKey = '';
    this.voicePermissionAwaitingResult = false;
    if (this.voicePermissionTimer >= 0) {
      clearTimeout(this.voicePermissionTimer);
      this.voicePermissionTimer = -1;
    }
    this.focusReconcileSequence++;
    this.stopFocusWatchdog();
    this.stopClipboardMonitor();
    this.unregisterListeners();
    this.queuedNativeActions = [];
    this.detachDecodeListener();
    if (this.handle > 0) {
      try {
        destroyEngine(this.handle);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'destroyEngine failed: %{public}s', errorText(error as Error));
      }
      this.handle = 0;
    }
    this.ready = false;
    if (this.panel !== null) {
      try {
        this.panel.off('hide', this.onPanelHide);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'panel hide listener unregister failed: %{public}s', errorText(error as Error));
      }
      try {
        this.panel.off('show', this.onPanelShow);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'panel show listener unregister failed: %{public}s', errorText(error as Error));
      }
      try {
        this.panel.off('sizeChange', this.onPanelSizeChange);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'panel size change listener unregister failed: %{public}s',
          errorText(error as Error));
      }
      try {
        inputMethodEngine.getInputMethodAbility().destroyPanel(this.panel);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'destroyPanel failed: %{public}s', errorText(error as Error));
      }
      this.panel = null;
      this.panelSized = false;
    }
    if (this.toolbarPanel !== null) {
      try {
        this.toolbarPanel.off('hide', this.onToolbarPanelHide);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'toolbar hide listener unregister failed: %{public}s', errorText(error as Error));
      }
      try {
        inputMethodEngine.getInputMethodAbility().destroyPanel(this.toolbarPanel);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'destroy toolbar panel failed: %{public}s', errorText(error as Error));
      }
      this.toolbarPanel = null;
      this.toolbarShown = false;
      this.toolbarLayoutKey = '';
    }
  }

  isReady(): boolean {
    return this.ready;
  }

  isTwoInOne(): boolean {
    return this.is2in1;
  }

  getCurrentSnapshot(): SnapshotView {
    return this.snapshot;
  }

  getSettings(): ImeSettings {
    return this.settings;
  }

  completeCandidateDisplay(rawLength: number, candidateCount: number, version: number): void {
    if (this.tracePublishStart > 0 && this.tracePublishVersion === version) {
      if (this.settings.performanceDiagnostics && !this.privateInput) {
        hilog.info(DOMAIN, 'TigerSentence', 'seq=%{public}d panel=%{public}d candidates=%{public}d',
          this.tracePublishSequence, elapsedMicros(this.tracePublishStart), candidateCount);
      }
      this.tracePublishStart = 0;
    }
    if (!this.settings.performanceDiagnostics || rawLength === 0 || candidateCount === 0) {
      return;
    }
    const pending = this.publishedPerformanceRequest;
    if (pending === null) {
      return;
    }
    const requestId = pending.requestId;
    if (this.performanceDisplayTimer >= 0) {
      clearTimeout(this.performanceDisplayTimer);
    }
    this.performanceDisplayTimer = setTimeout(() => {
      this.performanceDisplayTimer = -1;
      const current = this.publishedPerformanceRequest;
      if (current === null || current.requestId !== requestId) {
        return;
      }
      hilog.info(
        DOMAIN,
        TAG,
        'perf-display request_id=%{public}d source=%{public}s layout=%{public}d first_candidate_ms=%{public}s raw_length=%{public}d candidates=%{public}d',
        current.requestId,
        current.source,
        this.keyboardLayout,
        (elapsedMicros(current.startedNanos) / 1000).toFixed(3),
        rawLength,
        candidateCount
      );
      this.publishedPerformanceRequest = null;
    }, 0);
  }

  private beginPerformanceRequest(source: string): void {
    if (!this.settings.performanceDiagnostics || this.handle <= 0) {
      return;
    }
    if (this.activePerformanceRequest !== null &&
      elapsedMicros(this.activePerformanceRequest.startedNanos) < 1000000) {
      return;
    }
    if (this.performanceDisplayTimer >= 0) {
      clearTimeout(this.performanceDisplayTimer);
      this.performanceDisplayTimer = -1;
    }
    this.publishedPerformanceRequest = null;
    const requestId = ++this.performanceRequestSequence;
    this.activePerformanceRequest = {
      requestId: requestId,
      source: source,
      startedNanos: performanceNanos(),
      snapshotViewMicros: 0,
      snapshotReads: 0
    };
    try {
      nativeBeginPerformanceRequest(this.handle, requestId);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'beginPerformanceRequest failed: %{public}s', errorText(error as Error));
    }
  }

  private clearPerformanceRequest(): void {
    this.activePerformanceRequest = null;
    this.publishedPerformanceRequest = null;
    if (this.performanceDisplayTimer >= 0) {
      clearTimeout(this.performanceDisplayTimer);
      this.performanceDisplayTimer = -1;
    }
  }

  isInputActive(): boolean {
    return !this.destroyed && this.keyboardController !== null && this.inputClient !== null;
  }

  setLocalTextTarget(target: LocalTextTarget | null, literalMode: boolean = false): void {
    if (this.localTarget === target && this.localLiteralMode === (target !== null && literalMode)) {
      return;
    }
    if (this.localTarget !== null || target !== null) {
      this.cancelComposition();
    }
    this.localTarget = target;
    this.localLiteralMode = target !== null && literalMode;
  }

  isLocalTextTargetActive(): boolean {
    return this.localTarget !== null;
  }

  private compositionMinCursor(): number {
    return this.snapshot.raw.startsWith('·') ? 1 : 0;
  }

  private replaceCompositionRaw(raw: string, cursor: number): void {
    if (!this.ready || this.handle <= 0) {
      return;
    }
    if (this.snapshot.mode === 5 && raw.length > 128) {
      this.traceSentenceEvent('live_limit');
      return;
    }
    this.beginPerformanceRequest('composition-edit');
    this.queuedNativeActions = [];
    const minimum = raw.startsWith('·') ? 1 : 0;
    if (raw.length <= minimum) {
      try {
        nativeCancel(this.handle);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'cancel composition failed: %{public}s', errorText(error as Error));
      }
      this.compositionCursor = 0;
      const emptyView = this.readSnapshotView();
      this.applyEditorState('', emptyView, true);
      return;
    }
    try {
      const editStart = Math.min(this.compositionCursor, cursor);
      if (!nativeSetCompositionRaw(this.handle, raw, editStart)) {
        this.traceSentenceEvent(raw.length > 128 ? 'live_limit' : 'edit_rejected');
        return;
      }
      this.compositionCursor = Math.max(minimum, Math.min(cursor, raw.length));
      this.traceSentenceEvent('composition_edit');
      this.ensureSentenceDecodedAsync();
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'set composition raw failed: %{public}s', errorText(error as Error));
      return;
    }
    const view = this.readSnapshotView();
    this.applyEditorState('', view, true, this.compositionCursor);
  }

  private replaceCompositionGroups(groups: string[], cursor: number): void {
    if (!this.ready || this.handle <= 0) {
      return;
    }
    if (this.snapshot.mode === 5 && groups.length > 128) {
      this.traceSentenceEvent('live_limit');
      return;
    }
    this.beginPerformanceRequest('composition-edit');
    this.queuedNativeActions = [];
    if (groups.length === 0) {
      try {
        nativeCancel(this.handle);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'cancel composition failed: %{public}s', errorText(error as Error));
      }
      this.compositionCursor = 0;
      const emptyView = this.readSnapshotView();
      this.applyEditorState('', emptyView, true);
      return;
    }
    try {
      const editStart = Math.min(this.compositionCursor, cursor);
      if (!nativeSetCompositionGroups(this.handle, groups, editStart)) {
        this.traceSentenceEvent(groups.length > 128 ? 'live_limit' : 'edit_rejected');
        return;
      }
      this.compositionCursor = Math.max(0, Math.min(cursor, groups.length));
      this.traceSentenceEvent('group_edit');
      this.ensureSentenceDecodedAsync();
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'set composition groups failed: %{public}s', errorText(error as Error));
      return;
    }
    const view = this.readSnapshotView();
    this.applyEditorState('', view, true, this.compositionCursor);
  }

  private groupedCompositionActive(): boolean {
    return this.snapshot.compositionGroups.length === this.snapshot.raw.length &&
      this.snapshot.compositionGroups.some((group: string) => group.length > 1);
  }

  // Use the same logical code positions as the native sentence decoder.
  // Shifted punctuation and system shortcuts stay on their normal paths.
  private editSentenceKey(vk: number, physical: boolean): boolean {
    if (this.snapshot.mode !== 5 || this.snapshot.raw.length === 0 ||
      (this.localTarget !== null && this.localLiteralMode)) {
      return false;
    }
    if (physical && (vk === 37 || vk === 39)) {
      this.moveCursor(vk === 37 ? -1 : 1);
      return true;
    }
    if (this.compositionCursor >= this.snapshot.raw.length) {
      return false;
    }
    if (physical && vk === 8) {
      this.deleteCompositionBeforeCursor();
      return true;
    }
    if (physical && vk === 46) {
      const cursor = this.compositionCursor;
      if (this.groupedCompositionActive()) {
        const groups = this.snapshot.compositionGroups.slice();
        groups.splice(cursor, 1);
        this.replaceCompositionGroups(groups, cursor);
      } else {
        this.replaceCompositionRaw(this.snapshot.raw.slice(0, cursor) + this.snapshot.raw.slice(cursor + 1), cursor);
      }
      return true;
    }
    let code = '';
    if (vk >= 48 && vk <= 57) {
      code = String.fromCharCode(vk);
    } else if (physical && vk >= 96 && vk <= 105) {
      code = String.fromCharCode(vk - 96 + 48);
    } else if (vk === 186 || vk === 222) {
      code = vk === 186 ? ';' : "'";
    } else if (physical && vk >= 65 && vk <= 90) {
      code = String.fromCharCode(vk + 32);
    }
    if (code.length === 0) {
      return false;
    }
    this.insertCompositionText(code);
    return true;
  }

  private insertCompositionText(text: string): void {
    if (this.snapshot.raw.length === 0 || text.length === 0) {
      return;
    }
    const cursor = Math.max(this.compositionMinCursor(), Math.min(this.compositionCursor, this.snapshot.raw.length));
    if (this.groupedCompositionActive()) {
      const groups = this.snapshot.compositionGroups.slice();
      groups.splice(cursor, 0, text);
      this.replaceCompositionGroups(groups, cursor + 1);
      return;
    }
    const next = this.snapshot.raw.slice(0, cursor) + text + this.snapshot.raw.slice(cursor);
    this.replaceCompositionRaw(next, cursor + text.length);
  }

  private deleteCompositionBeforeCursor(): void {
    const raw = this.snapshot.raw;
    if (raw.length === 0) {
      return;
    }
    const minimum = this.compositionMinCursor();
    const cursor = Math.max(minimum, Math.min(this.compositionCursor, raw.length));
    if (cursor <= minimum) {
      return;
    }
    if (this.groupedCompositionActive()) {
      const groups = this.snapshot.compositionGroups.slice();
      groups.splice(cursor - 1, 1);
      this.replaceCompositionGroups(groups, cursor - 1);
      return;
    }
    const next = raw.slice(0, cursor - 1) + raw.slice(cursor);
    this.replaceCompositionRaw(next, cursor - 1);
  }

  pressLetterGroup(letters: string): void {
    if (!this.ready || this.handle <= 0 || letters.length === 0 || this.inputClient === null) {
      return;
    }
    if (this.localTarget !== null && this.localLiteralMode) {
      this.insertTextDirect(letters.length === 1 ? letters : letters.charAt(0));
      return;
    }
    if (letters.length === 1) {
      this.pressLetter(letters, false);
      return;
    }
    if (this.snapshot.raw.length > 0 && this.compositionCursor < this.snapshot.raw.length) {
      if (this.groupedCompositionActive() || this.snapshot.mode === 5) {
        const cursor = Math.max(0, Math.min(this.compositionCursor, this.snapshot.raw.length));
        const groups = this.snapshot.compositionGroups.length === this.snapshot.raw.length ?
          this.snapshot.compositionGroups.slice() : this.snapshot.raw.split('');
        groups.splice(cursor, 0, letters);
        this.replaceCompositionGroups(groups, cursor + 1);
        return;
      }
      return;
    }
    this.beginPerformanceRequest('letter-group');
    let outcome: NativeKeyOutcome;
    try {
      outcome = this.runNativeLetterGroup(letters);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'process letter group failed: %{public}s', errorText(error as Error));
      return;
    }
    const view = this.readSnapshotView();
    if (outcome.handled) {
      this.applyEditorState(outcome.commit, view, true);
    }
  }

  private runNativeLetterGroup(letters: string): NativeKeyOutcome {
    try {
      const result = nativeProcessLetterGroup(this.handle, letters);
      this.ensureSentenceDecodedAsync();
      return result;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'process letter group failed: %{public}s', errorText(error as Error));
      return emptyOutcome();
    }
  }

  moveCursor(delta: number, fromSwipe: boolean = false): void {
    if (delta === 0 || !this.ready || this.handle <= 0) {
      return;
    }
    if (this.snapshot.raw.length > 0) {
      const minimum = this.compositionMinCursor();
      const next = Math.max(minimum, Math.min(this.compositionCursor + delta, this.snapshot.raw.length));
      if (next !== this.compositionCursor) {
        this.compositionCursor = next;
        this.traceSentenceEvent(fromSwipe ? 'cursor_swipe' : 'cursor_step');
        this.publishSnapshot(this.snapshot);
      }
      return;
    }
    if (this.localTarget !== null || this.inputClient === null) {
      return;
    }
    const cached = this.cachedEditorCursorIndex();
    if (cached >= 0) {
      let next = Math.max(0, cached + delta);
      if (this.editorMirrorValid) {
        next = Math.min(next, this.editorMirrorText.length);
      }
      this.selectionBegin = next;
      this.selectionEnd = next;
    }
    const direction = delta < 0 ? 3 : 4;
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      if (!this.editorSessionActive(generation)) {
        return;
      }
      this.dispatchCursorMoveSteps(client, direction, 1);
    });
  }

  pressSwipeSymbol(symbol: string): void {
    if (symbol.length === 0) {
      return;
    }
    if (symbol === "'") {
      this.pressMappedKey(222, false, false, false, "'");
    } else if (symbol === ';') {
      this.pressMappedKey(186, false, false, false, ';');
    } else if (symbol === '/') {
      this.pressMappedKey(191, false, false, false, '/');
    } else if (symbol === '`') {
      this.pressMappedKey(192, false, false, false, '`');
    } else {
      this.insertSymbol(symbol);
    }
  }

  pressLetter(letter: string, uppercase: boolean): void {
    if (!this.ready || this.handle <= 0 || letter.length === 0 || this.inputClient === null) {
      return;
    }
    const upper = letter.toUpperCase();
    if (this.localTarget !== null && this.localLiteralMode) {
      this.insertTextDirect(uppercase ? upper : letter.toLowerCase());
      if (uppercase && !this.shiftLocked) {
        this.lastShiftTapAt = 0;
        this.setSoftShift(false);
      }
      return;
    }
    this.beginPerformanceRequest('letter');
    const keyStart = this.settings.performanceDiagnostics && !this.privateInput ? performanceNanos() : 0;
    if (this.snapshot.raw.length > 0 && this.compositionCursor < this.snapshot.raw.length) {
      const mixed = this.snapshot.surface.length > 0 && this.snapshot.mode !== 5;
      const text = uppercase && mixed ? upper : letter.toLowerCase();
      this.insertCompositionText(text);
      if (uppercase && !this.shiftLocked) {
        this.lastShiftTapAt = 0;
        this.setSoftShift(false);
      }
      return;
    }
    const vk = upper.charCodeAt(0);
    const shiftForEngine = uppercase;
    const downInput: NativeKeyInput = {
      vk: vk,
      down: true,
      shift: shiftForEngine,
      ctrl: false,
      alt: false,
      win: false,
      caps: false,
      num: true
    };
    const down = this.runNativeKey(downInput);
    const upInput: NativeKeyInput = {
      vk: vk,
      down: false,
      shift: shiftForEngine,
      ctrl: false,
      alt: false,
      win: false,
      caps: false,
      num: true
    };
    const up = this.runNativeKey(upInput);
    const combined = mergeOutcome(down, up);
    const view = this.readSnapshotView();
    if (keyStart > 0 && view.mode === 5) {
      if (this.queuedNativeActions.length > 0) {
        this.traceSentenceEvent('letter_queued', keyStart);
      } else if (view.raw.length >= 128 && view.raw === this.snapshot.raw) {
        this.traceSentenceEvent('live_limit', keyStart);
      } else if (elapsedMicros(keyStart) >= 50000) {
        this.traceSentenceEvent('slow_letter', keyStart);
      }
    }
    if (view.sentenceDecodePending && !combined.awaitSentenceDecode) {
      this.ensureSentenceDecodedAsync();
    }
    if (combined.handled) {
      this.applyEditorState(combined.commit, view, true);
    } else {
      this.applyEditorState('', view, true);
      const text = uppercase ? upper : letter.toLowerCase();
      this.insertTextDirect(text);
    }
    if (uppercase && !this.shiftLocked) {
      this.lastShiftTapAt = 0;
      this.setSoftShift(false);
    }
  }

  pressDigit(digit: string): void {
    if (digit.length === 0) {
      return;
    }
    if (this.localTarget !== null && this.localLiteralMode) {
      this.insertTextDirect(digit);
      return;
    }
    const vk = 48 + (digit.charCodeAt(0) - 48);
    this.pressMappedKey(vk, false, false, false, digit);
  }

  pressPunctuation(symbol: string): void {
    if (this.localTarget !== null && this.localLiteralMode) {
      return;
    }
    if (symbol === '，' || symbol === ',') {
      this.pressMappedKey(188, false, false, false, this.snapshot.chinese ? '，' : ',');
    } else if (symbol === '。' || symbol === '.') {
      this.pressMappedKey(190, false, false, false, this.snapshot.chinese ? '。' : '.');
    } else if (symbol === '？' || symbol === '?') {
      this.pressMappedKey(191, true, false, false, '?');
    } else if (symbol === '！' || symbol === '!') {
      this.pressMappedKey(49, true, false, false, '!');
    } else if (symbol === '、' || symbol === '/') {
      this.pressMappedKey(191, false, false, false, this.snapshot.chinese ? '、' : '/');
    } else if (symbol === '；' || symbol === ';') {
      this.pressMappedKey(186, false, false, false, this.snapshot.chinese ? '；' : ';');
    } else if (symbol === '：' || symbol === ':') {
      this.pressMappedKey(186, true, false, false, ':');
    } else if (symbol === '（' || symbol === '(') {
      this.pressMappedKey(57, true, false, false, '(');
    } else if (symbol === '）' || symbol === ')') {
      this.pressMappedKey(48, true, false, false, ')');
    } else if (symbol === '《') {
      this.pressMappedKey(188, true, false, false, '《');
    } else if (symbol === '》') {
      this.pressMappedKey(190, true, false, false, '》');
    } else if (symbol === '“' || symbol === '”' || symbol === '‘' || symbol === '’' ||
      symbol === '"' || symbol === "'") {
      this.pressMappedKey(222, symbol === '“' || symbol === '”', false, false,
        symbol === '"' || symbol === '“' || symbol === '”' ? '"' : "'");
    } else if (symbol === '`') {
      this.pressMappedKey(192, false, false, false, '`');
    } else {
      this.commitLiteral(symbol);
    }
  }

  commitLiteral(text: string): void {
    if (!this.ready || this.handle <= 0 || this.inputClient === null || text.length === 0) {
      return;
    }
    if (this.pendingNativeWork()) {
      const action = emptyPendingAction(ACTION_LITERAL);
      action.text = text;
      this.queuedNativeActions.push(action);
      return;
    }
    this.commitLiteralNow(text);
  }

  private commitLiteralNow(text: string): void {
    try {
      nativeCancel(this.handle);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'cancel literal failed: %{public}s', errorText(error as Error));
    }
    const view = this.readSnapshotView();
    this.applyEditorState('', view, true);
    this.insertTextDirect(text);
  }

  backspace(): void {
    if (!this.ready || this.handle <= 0 || this.inputClient === null) {
      return;
    }
    if (this.localTarget !== null) {
      if (!this.localLiteralMode && this.snapshot.raw.length > 0) {
        this.cancelComposition();
        return;
      }
      this.localTarget.deleteBackward(1);
      return;
    }
    const composing = this.snapshot.raw.length > 0;
    if (composing) {
      const minimum = this.compositionMinCursor();
      if (this.compositionCursor < this.snapshot.raw.length) {
        this.deleteCompositionBeforeCursor();
        return;
      }
      if (this.compositionCursor <= minimum) {
        return;
      }
    }
    this.beginPerformanceRequest('backspace');
    this.pressMappedKey(8, false, false, false, '', false, false);
  }

  beginDeleteRun(): void {
    if (this.inputClient === null) {
      this.activeDeleteRunText = '';
      this.deleteRunActive = true;
      this.deleteRunStartCursor = this.cachedEditorCursorIndex();
      return;
    }
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      if (!this.editorSessionActive(generation)) {
        return;
      }
      this.activeDeleteRunText = '';
      this.deleteRunActive = true;
      this.deleteRunStartCursor = this.cachedEditorCursorIndex();
    });
  }

  endDeleteRun(): void {
    if (this.inputClient === null) {
      this.finishDeleteRun();
      return;
    }
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      if (!this.editorSessionActive(generation) || !this.deleteRunActive) {
        return;
      }
      this.deleteRunActive = false;
      const start = this.deleteRunStartCursor >= 0
        ? this.deleteRunStartCursor
        : Math.max(0, this.cachedEditorCursorIndex());
      if (!this.editorSessionActive(generation)) {
        return;
      }
      this.rememberDeletedText(this.activeDeleteRunText,
        Math.max(0, start - this.activeDeleteRunText.length));
      this.activeDeleteRunText = '';
      this.deleteRunStartCursor = -1;
    });
  }

  private finishDeleteRun(): void {
    if (!this.deleteRunActive) {
      return;
    }
    this.deleteRunActive = false;
    const start = this.deleteRunStartCursor >= 0 ? this.deleteRunStartCursor : 0;
    this.rememberDeletedText(this.activeDeleteRunText,
      Math.max(0, start - this.activeDeleteRunText.length));
    this.activeDeleteRunText = '';
    this.deleteRunStartCursor = -1;
  }

  clearFromCursor(): void {
    if (!this.ready || this.handle <= 0 || this.inputClient === null) {
      return;
    }
    if (this.localTarget !== null) {
      return;
    }
    if (this.snapshot.raw.length > 0) {
      this.clearCompositionFromCursor();
      return;
    }
    try {
      nativeCancel(this.handle);
      const view = this.readSnapshotView();
      this.applyEditorState('', view, true);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'clearFromCursor failed: %{public}s', errorText(error as Error));
      return;
    }
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      if (!this.editorSessionActive(generation)) {
        return;
      }
      const cached = this.cachedEditorCursorIndex();
      const cursor = cached >= 0 ? cached : -1;
      if (cursor > 0) {
        const removed = this.mirrorDeleteText(cursor, CLEAR_AFTER_CURSOR_MAX_CHARS, true);
        this.fireHostCall(() => client.deleteForward(CLEAR_AFTER_CURSOR_MAX_CHARS), 'deleteForward');
        const restorable = this.restorableMirrorText(removed);
        if (restorable.length > 0) {
          this.rememberDeletedText(restorable, 0);
        }
        this.selectionBegin = 0;
        this.selectionEnd = 0;
        this.refreshStatus();
        return;
      }
      if (cursor === 0) {
        const removed = this.mirrorDeleteText(0, CLEAR_AFTER_CURSOR_MAX_CHARS, false);
        this.fireHostCall(() => client.deleteBackward(CLEAR_AFTER_CURSOR_MAX_CHARS), 'deleteBackward');
        const restorable = this.restorableMirrorText(removed);
        if (restorable.length > 0) {
          this.rememberDeletedText(restorable, 0);
        }
        this.selectionBegin = 0;
        this.selectionEnd = 0;
        this.refreshStatus();
        return;
      }
      const removed = this.restorableMirrorText(this.editorMirrorText);
      this.resetEditorMirror();
      this.fireHostCall(() => client.deleteForward(CLEAR_AFTER_CURSOR_MAX_CHARS), 'deleteForward');
      this.fireHostCall(() => client.deleteBackward(CLEAR_AFTER_CURSOR_MAX_CHARS), 'deleteBackward');
      if (removed.length > 0) {
        this.rememberDeletedText(removed, 0);
      }
      this.selectionBegin = 0;
      this.selectionEnd = 0;
      this.refreshStatus();
    });
  }

  private clearCompositionFromCursor(): void {
    const raw = this.snapshot.raw;
    if (raw.length === 0) {
      return;
    }
    const minimum = this.compositionMinCursor();
    const cursor = Math.max(minimum, Math.min(this.compositionCursor, raw.length));
    if (cursor <= minimum) {
      this.cancelComposition();
      return;
    }
    if (this.groupedCompositionActive()) {
      const groups = this.snapshot.compositionGroups.slice();
      groups.splice(minimum, cursor - minimum);
      this.replaceCompositionGroups(groups, minimum);
      return;
    }
    this.replaceCompositionRaw(raw.slice(0, minimum) + raw.slice(cursor), minimum);
  }

  undoClear(): void {
    if (!this.ready || this.handle <= 0 || this.inputClient === null) {
      return;
    }
    if (this.localTarget !== null) {
      return;
    }
    for (let index = this.undoHistory.length - 1; index >= 0; index--) {
      if (this.undoHistory[index].kind !== 'delete') {
        continue;
      }
      const removed = this.undoHistory.splice(index, 1);
      if (removed.length > 0) {
        this.applyUndoEntry(removed[0]);
        this.redoHistory.push(removed[0]);
      }
      return;
    }
  }

  undo(): void {
    if (!this.ready || this.handle <= 0 || this.inputClient === null) {
      return;
    }
    if (this.localTarget !== null) {
      return;
    }
    if (this.snapshot.raw.length > 0) {
      const minimum = this.compositionMinCursor();
      if (this.compositionCursor > minimum) {
        this.deleteCompositionBeforeCursor();
      } else {
        this.cancelComposition();
      }
      return;
    }
    const entry = this.undoHistory.pop();
    if (entry !== undefined) {
      this.applyUndoEntry(entry);
      this.redoHistory.push(entry);
    }
  }

  redo(): void {
    if (!this.ready || this.handle <= 0 || this.inputClient === null) {
      return;
    }
    if (this.localTarget !== null) {
      return;
    }
    if (this.snapshot.raw.length > 0) {
      return;
    }
    const entry = this.redoHistory.pop();
    if (entry !== undefined) {
      this.applyRedoEntry(entry);
      this.appendUndo(entry);
    }
  }

  private applyUndoEntry(entry: UndoEntry): void {
    if (this.inputClient === null) {
      return;
    }
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      if (!this.editorSessionActive(generation)) {
        return;
      }
      let cursor = this.localEditorCursorPosition();
      if (entry.kind === 'insert') {
        cursor = this.moveEditorCursorTo(client, entry.position + entry.text.length, cursor);
        this.fireHostCall(() => client.deleteForward(entry.text.length), 'undo deleteForward');
        this.mirrorDeleteText(entry.position + entry.text.length, entry.text.length, true);
        cursor = entry.position;
      } else if (entry.kind === 'delete') {
        cursor = this.moveEditorCursorTo(client, entry.position, cursor);
        this.fireHostCall(() => client.insertText(entry.text), 'undo insertText');
        this.mirrorInsertText(entry.position, entry.text);
        cursor = entry.position + entry.text.length;
      } else if (entry.kind === 'replace') {
        if (entry.replacement.length > 0) {
          cursor = this.moveEditorCursorTo(client, entry.position + entry.replacement.length, cursor);
          this.fireHostCall(() => client.deleteForward(entry.replacement.length), 'undo deleteForward');
          this.mirrorDeleteText(entry.position + entry.replacement.length, entry.replacement.length, true);
          cursor = entry.position;
        }
        if (entry.text.length > 0) {
          cursor = this.moveEditorCursorTo(client, entry.position, cursor);
          this.fireHostCall(() => client.insertText(entry.text), 'undo insertText');
          this.mirrorInsertText(entry.position, entry.text);
          cursor = entry.position + entry.text.length;
        }
      }
      this.selectionBegin = cursor;
      this.selectionEnd = cursor;
    });
  }

  private applyRedoEntry(entry: UndoEntry): void {
    if (this.inputClient === null) {
      return;
    }
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      if (!this.editorSessionActive(generation)) {
        return;
      }
      let cursor = this.localEditorCursorPosition();
      if (entry.kind === 'insert') {
        cursor = this.moveEditorCursorTo(client, entry.position, cursor);
        this.fireHostCall(() => client.insertText(entry.text), 'redo insertText');
        this.mirrorInsertText(entry.position, entry.text);
        cursor = entry.position + entry.text.length;
      } else if (entry.kind === 'delete') {
        cursor = this.moveEditorCursorTo(client, entry.position + entry.text.length, cursor);
        this.fireHostCall(() => client.deleteForward(entry.text.length), 'redo deleteForward');
        this.mirrorDeleteText(entry.position + entry.text.length, entry.text.length, true);
        cursor = entry.position;
      } else if (entry.kind === 'replace') {
        if (entry.text.length > 0) {
          cursor = this.moveEditorCursorTo(client, entry.position + entry.text.length, cursor);
          this.fireHostCall(() => client.deleteForward(entry.text.length), 'redo deleteForward');
          this.mirrorDeleteText(entry.position + entry.text.length, entry.text.length, true);
          cursor = entry.position;
        }
        if (entry.replacement.length > 0) {
          cursor = this.moveEditorCursorTo(client, entry.position, cursor);
          this.fireHostCall(() => client.insertText(entry.replacement), 'redo insertText');
          this.mirrorInsertText(entry.position, entry.replacement);
          cursor = entry.position + entry.replacement.length;
        }
      }
      this.selectionBegin = cursor;
      this.selectionEnd = cursor;
    });
  }

  private dispatchCursorMoveSteps(
    client: inputMethodEngine.InputClient,
    direction: number,
    steps: number
  ): void {
    for (let step = 0; step < steps; step++) {
      this.fireHostCall(() => client.moveCursor(direction), 'moveCursor');
    }
  }

  private moveEditorCursorTo(
    client: inputMethodEngine.InputClient,
    position: number,
    from: number
  ): number {
    const current = from >= 0 ? from : 0;
    const delta = position - current;
    if (delta === 0) {
      return position;
    }
    const direction = delta > 0 ? 4 : 3;
    const steps = Math.min(Math.abs(delta), 4096);
    this.dispatchCursorMoveSteps(client, direction, steps);
    return position;
  }

  private sendExtendAction(action: inputMethodEngine.ExtendAction): boolean {
    if (this.inputClient === null || this.localTarget !== null) {
      return false;
    }
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      if (!this.editorSessionActive(generation)) {
        return;
      }
      this.fireHostCall(() => client.sendExtendAction(action), 'sendExtendAction');
    });
    return true;
  }

  private selectionBounds(): number[] {
    if (this.selectionBegin < 0 || this.selectionEnd < 0) {
      return [];
    }
    const begin = Math.min(this.selectionBegin, this.selectionEnd);
    const end = Math.max(this.selectionBegin, this.selectionEnd);
    return begin === end ? [] : [begin, end];
  }

  private async readSelectedTextAsync(
    client: inputMethodEngine.InputClient,
    generation: number,
    begin: number,
    end: number
  ): Promise<string> {
    if (end <= begin) {
      return '';
    }
    const mirrored = this.mirrorSelectedText(begin, end);
    if (mirrored.length > 0) {
      return mirrored;
    }
    try {
      const cursors: number[] = [this.selectionEnd, this.selectionBegin];
      if (this.cachedEditorCursorIndex() < 0) {
        const current = await this.hostCallWithTimeout<number>(
          () => client.getTextIndexAtCursor(),
          -1,
          'getTextIndexAtCursor'
        );
        if (!this.editorSessionActive(generation)) {
          return '';
        }
        if (current >= 0) {
          cursors.push(Math.max(0, current));
        }
      }
      for (let index = 0; index < cursors.length; index++) {
        const cursor = cursors[index];
        if (cursor === end) {
          const text = await this.hostCallWithTimeout<string>(
            () => client.getForward(end - begin),
            '',
            'getForward'
          );
          return this.editorSessionActive(generation) ? text : '';
        }
        if (cursor === begin) {
          const text = await this.hostCallWithTimeout<string>(
            () => client.getBackward(end - begin),
            '',
            'getBackward'
          );
          return this.editorSessionActive(generation) ? text : '';
        }
      }
    } catch (error) {
      if (this.editorSessionActive(generation)) {
        hilog.warn(DOMAIN, TAG, 'read selected text failed: %{public}s', errorText(error as Error));
      }
    }
    return '';
  }

  selectAll(): void {
    this.sendExtendAction(inputMethodEngine.ExtendAction.SELECT_ALL);
  }

  copySelection(): void {
    this.sendExtendAction(inputMethodEngine.ExtendAction.COPY);
  }

  cutSelection(): void {
    if (this.inputClient === null || this.localTarget !== null) {
      return;
    }
    const bounds = this.selectionBounds();
    const position = bounds.length === 2 ? bounds[0] : 0;
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      let oldText = '';
      if (bounds.length === 2) {
        oldText = await this.readSelectedTextAsync(client, generation, bounds[0], bounds[1]);
        if (!this.editorSessionActive(generation)) {
          return;
        }
      }
      if (!this.editorSessionActive(generation)) {
        return;
      }
      this.fireHostCall(
        () => client.sendExtendAction(inputMethodEngine.ExtendAction.CUT),
        'sendExtendAction cut'
      );
      if (bounds.length === 2) {
        this.mirrorReplaceRange(bounds[0], bounds[1], '');
        this.selectionBegin = bounds[0];
        this.selectionEnd = bounds[0];
      }
      let cutText = oldText;
      if (cutText.length === 0) {
        try {
          const text = pasteboard.getSystemPasteboard().getDataSync().getPrimaryText();
          cutText = typeof text === 'string' ? text : '';
        } catch (_error) {
          cutText = '';
        }
      }
      if (cutText.length > 0) {
        this.pushUndo({ kind: 'replace', text: cutText, position: position, replacement: '' });
      }
    });
  }

  pasteClipboard(): void {
    if (this.inputClient === null || this.localTarget !== null) {
      return;
    }
    let newText = '';
    try {
      const text = pasteboard.getSystemPasteboard().getDataSync().getPrimaryText();
      newText = typeof text === 'string' ? text : '';
    } catch (_error) {
      newText = '';
    }
    const bounds = this.selectionBounds();
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      let position = 0;
      let oldText = '';
      if (bounds.length === 2) {
        position = bounds[0];
        oldText = await this.readSelectedTextAsync(client, generation, bounds[0], bounds[1]);
        if (!this.editorSessionActive(generation)) {
          return;
        }
      } else {
        position = this.localEditorCursorPosition();
      }
      if (!this.editorSessionActive(generation)) {
        return;
      }
      this.fireHostCall(
        () => client.sendExtendAction(inputMethodEngine.ExtendAction.PASTE),
        'sendExtendAction paste'
      );
      if (bounds.length === 2) {
        this.mirrorReplaceRange(bounds[0], bounds[1], newText);
      } else if (newText.length > 0) {
        this.mirrorInsertText(position, newText);
      }
      if (newText.length > 0) {
        this.selectionBegin = position + newText.length;
        this.selectionEnd = position + newText.length;
      }
      if (newText.length > 0) {
        this.pushUndo({ kind: 'replace', text: oldText, position: position, replacement: newText });
      }
    });
  }

  enter(): void {
    if (this.localTarget !== null) {
      if (!this.localLiteralMode && this.snapshot.raw.length > 0) {
        const index = this.snapshot.selectedCandidate >= 0 ? this.snapshot.selectedCandidate : 0;
        this.selectCandidate(index);
        if (this.snapshot.raw.length === 0) {
          this.localTarget.submit();
        }
        return;
      }
      this.localTarget.submit();
      return;
    }
    this.pressMappedKey(13, false, false, false, '');
  }

  enterNewline(): void {
    if (!this.ready || this.handle <= 0 || this.inputClient === null) {
      return;
    }
    if (this.localTarget !== null) {
      if (!this.localLiteralMode) {
        this.localTarget.insert('\n');
      }
      return;
    }
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      if (!this.editorSessionActive(generation)) {
        return;
      }
      const position = this.localEditorCursorPosition();
      this.fireHostCall(
        () => client.sendKeyFunction(inputMethodEngine.ENTER_KEY_TYPE_NEWLINE),
        'sendKeyFunction'
      );
      this.recordInsertedText('\n', position);
    });
  }

  space(): void {
    this.pressMappedKey(32, false, false, false, ' ');
  }

  page(delta: number): void {
    if (delta === 0 || this.snapshot.raw.length === 0) {
      return;
    }
    if (this.snapshot.mode === 5) {
      this.pressMappedKey(delta > 0 ? 40 : 38, false, false, false, '');
    } else {
      this.pressMappedKey(delta > 0 ? 187 : 189, false, false, false, '');
    }
  }

  selectCandidate(index: number): void {
    if (!this.ready || this.handle <= 0 || this.inputClient === null) {
      return;
    }
    const nativeIndex = this.snapshot.mode === 5
      ? index
      : this.snapshot.page * this.settings.pageSize + index;
    const expectedCommit = this.candidateCommitAt(index);
    if (expectedCommit.length === 0) {
      return;
    }
    if (this.pendingNativeWork()) {
      const action = emptyPendingAction(ACTION_CANDIDATE);
      action.index = nativeIndex;
      action.version = this.snapshot.version;
      action.commit = expectedCommit;
      this.queuedNativeActions.push(action);
      return;
    }
    this.beginPerformanceRequest('candidate-select');
    try {
      const outcome = this.selectCandidateNow(nativeIndex, this.snapshot.version, expectedCommit);
      const view = this.readSnapshotView();
      this.applyEditorState(outcome.commit, view, true);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'selectCandidate failed: %{public}s', errorText(error as Error));
    }
  }

  selectCandidateAbsolute(index: number): void {
    this.selectCandidateByNativeIndex(index);
  }

  private selectCandidateByNativeIndex(nativeIndex: number): void {
    if (!this.ready || this.handle <= 0 || this.inputClient === null) {
      return;
    }
    const expectedCommit = this.candidateCommitAtAbsolute(nativeIndex);
    if (expectedCommit.length === 0) {
      return;
    }
    if (this.pendingNativeWork()) {
      const action = emptyPendingAction(ACTION_CANDIDATE);
      action.index = nativeIndex;
      action.version = this.snapshot.version;
      action.commit = expectedCommit;
      this.queuedNativeActions.push(action);
      return;
    }
    this.beginPerformanceRequest('candidate-select');
    try {
      const outcome = this.selectCandidateNow(nativeIndex, this.snapshot.version, expectedCommit);
      const view = this.readSnapshotView();
      this.applyEditorState(outcome.commit, view, true);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'selectCandidate failed: %{public}s', errorText(error as Error));
    }
  }

  insertSymbol(text: string): void {
    if (!this.ready || this.handle <= 0 || this.inputClient === null || text.length === 0) {
      return;
    }
    if (this.localTarget !== null && this.localLiteralMode) {
      if (text.length === 1) {
        const code = text.charCodeAt(0);
        const letter = (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
        const digit = code >= 48 && code <= 57;
        if (letter || digit) {
          this.insertTextDirect(text.toLowerCase());
        }
      }
      return;
    }
    if (this.pendingNativeWork()) {
      const action = emptyPendingAction(ACTION_SYMBOL);
      action.text = text;
      this.queuedNativeActions.push(action);
      return;
    }
    this.insertSymbolNow(text);
  }

  private insertSymbolNow(text: string): void {
    this.beginPerformanceRequest('symbol');
    let prefix = '';
    if (this.snapshot.raw.length > 0) {
      try {
        const displayedIndex = this.snapshot.mode === 5
          ? (this.snapshot.selectedCandidate >= 0 ? this.snapshot.selectedCandidate : 0)
          : 0;
        const candidateIndex = this.snapshot.mode === 5
          ? displayedIndex
          : this.snapshot.page * this.settings.pageSize;
        const expectedCommit = this.candidateCommitAt(displayedIndex);
        const outcome = expectedCommit.length > 0
          ? this.selectCandidateNow(candidateIndex, this.snapshot.version, expectedCommit)
          : emptyOutcome();
        prefix = outcome.commit;
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'commit before symbol failed: %{public}s', errorText(error as Error));
      }
      const after = this.readSnapshotView();
      if (after.raw.length > 0) {
        try {
          nativeCancel(this.handle);
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'cancel before symbol failed: %{public}s', errorText(error as Error));
        }
      }
    }
    const view = this.readSnapshotView();
    this.applyEditorState(prefix + text, view, true);
  }

  toggleChinese(): void {
    if (!this.ready || this.handle <= 0) {
      return;
    }
    this.beginPerformanceRequest('language-toggle');
    try {
      const outcome = nativeSetChinese(this.handle, !this.snapshot.chinese);
      const view = this.readSnapshotView();
      this.applyEditorState(outcome.commit, view, true);
      if (outcome.commit.length > 0) {
        this.refreshStatus();
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'setChinese failed: %{public}s', errorText(error as Error));
    }
  }

  cancelComposition(): void {
    if (!this.ready || this.handle <= 0) {
      return;
    }
    this.queuedNativeActions = [];
    this.beginPerformanceRequest('cancel-composition');
    try {
      nativeCancel(this.handle);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'cancel failed: %{public}s', errorText(error as Error));
    }
    const view = this.readSnapshotView();
    this.applyEditorState('', view, true);
  }

  toggleSoftShift(): void {
    const now = Date.now();
    if (this.shiftLocked) {
      this.setShiftLocked(false);
      this.lastShiftTapAt = 0;
      this.setSoftShift(false);
      return;
    }
    if (this.softShift && now - this.lastShiftTapAt <= SHIFT_DOUBLE_TAP_MS) {
      this.setShiftLocked(true);
      this.lastShiftTapAt = 0;
      this.setSoftShift(true);
      return;
    }
    this.lastShiftTapAt = now;
    this.setSoftShift(!this.softShift);
  }

  private setSoftShift(value: boolean): void {
    this.softShift = value;
    AppStorage.setOrCreate(STORAGE_SOFT_SHIFT, value);
  }

  private setShiftLocked(value: boolean): void {
    this.shiftLocked = value;
    AppStorage.setOrCreate(STORAGE_SHIFT_LOCKED, value);
  }

  private traceSentenceEvent(event: string, start: number = 0): void {
    if (!this.settings.performanceDiagnostics || this.privateInput || this.destroyed) {
      return;
    }
    hilog.info(DOMAIN, 'TigerSentence',
      'event=%{public}s live=%{public}d queued=%{public}d elapsed=%{public}d cursor=%{public}d',
      event, this.snapshot.raw.length, this.queuedNativeActions.length, start > 0 ? elapsedMicros(start) : 0,
      this.compositionCursor);
  }

  hideKeyboard(): void {
    const start = this.settings.performanceDiagnostics && !this.privateInput ? performanceNanos() : 0;
    this.traceSentenceEvent('hide_request');
    this.setLocalTextTarget(null);
    if (this.keyboardController !== null) {
      this.keyboardController.hide().then(() => {
        if (start > 0) {
          this.traceSentenceEvent('hide_resolved', start);
        }
      }).catch((error: Error) => {
        if (start > 0) {
          this.traceSentenceEvent('hide_failed', start);
        }
        hilog.warn(DOMAIN, TAG, 'hide keyboard failed: %{public}s', errorText(error));
      });
    } else {
      this.traceSentenceEvent('hide_no_controller');
    }
  }

  setPanelView(view: string): void {
    if (view !== 'keyboard' && view !== 'candidate' && view !== 'settings' &&
      view !== 'model' && view !== 'learning' && view !== 'fullAccessGuide' &&
      !this.isSettingsGroupView(view)) {
      return;
    }
    const viewChanged = view !== this.panelView;
    if (viewChanged) {
      if (view === 'fullAccessGuide') {
        this.panelReturnView = this.isManagementView() ? 'settings' : this.basePanelView();
      } else if (view === 'settingsLayout') {
        this.panelReturnView = this.panelView;
      } else if (view === 'model' || view === 'learning' || view === 'settingsComments') {
        this.panelReturnView = this.isManagementView() ? 'settings' : this.panelView;
      } else {
        this.panelReturnView = '';
      }
    }
    this.panelView = view;
    AppStorage.setOrCreate(STORAGE_PANEL_VIEW, view);
    if (viewChanged && (view === 'settings' || view === 'model' || view === 'learning' ||
      this.isSettingsGroupView(view))) {
      this.refreshStatus();
    }
    if (this.panel !== null) {
      const showFixedPanel = view === 'keyboard' &&
        (this.temporarySoftKeyboard || this.panelFlag !== inputMethodEngine.PanelFlag.FLG_FIXED);
      this.applyPanelLayout(showFixedPanel).catch((error: Error) => {
        hilog.warn(DOMAIN, TAG, 'switch panel view failed: %{public}s', errorText(error));
      });
    }
  }

  openFullAccessGuide(featureName: string = ''): void {
    if (AppStorage.get<boolean>(STORAGE_SECURITY_FULL) === true) {
      return;
    }
    AppStorage.setOrCreate(STORAGE_FULL_ACCESS_GUIDE_FEATURE, featureName);
    this.setPanelView('fullAccessGuide');
  }

  async openFullAccessSettings(): Promise<boolean> {
    return openInputMethodSettings(this.context);
  }

  updateKeyboardColorMode(dark: boolean): void {
    this.darkKeyboard = dark;
    this.publishKeyboardImmersive();
    this.applySystemPanelAppearance();
  }

  basePanelView(): string {
    return this.hasActiveCandidatePanel() ? 'candidate' : 'keyboard';
  }

  returnToBasePanel(): void {
    this.panelReturnView = '';
    this.setPanelView(this.basePanelView());
  }

  showSoftKeyboard(): void {
    if (!this.hasPhysicalKeyboard) {
      return;
    }
    this.setCandidatePanelExpanded(false);
    this.hideFloatingToolbar().catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'hide floating toolbar failed: %{public}s', errorText(error));
    });
    this.setTemporarySoftKeyboard(true);
    this.setPanelView('keyboard');
  }

  openFloatingSettings(): void {
    if (!this.hasActiveCandidatePanel()) {
      return;
    }
    this.setCandidatePanelExpanded(false);
    this.hideFloatingToolbar().catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'hide floating toolbar failed: %{public}s', errorText(error));
    });
    this.setPanelView('settings');
  }

  requestFloatingTool(action: string): void {
    if (!this.hasPhysicalKeyboard) {
      return;
    }
    if (action === 'clipboard' && AppStorage.get<boolean>(STORAGE_SECURITY_FULL) !== true) {
      this.openFullAccessGuide('剪贴板');
      return;
    }
    this.showSoftKeyboard();
    const request: FloatingToolRequest = {
      id: ++this.toolbarRequestSequence,
      action: action
    };
    AppStorage.setOrCreate(STORAGE_FLOATING_TOOL_REQUEST, request);
  }

  beginFloatingToolbarDrag(pointerXVp: number, pointerYVp: number): void {
    if (this.toolbarPanel === null || !this.toolbarShown || this.destroyed) {
      return;
    }
    this.toolbarDragOriginX = this.toolbarPositionX;
    this.toolbarDragOriginY = this.toolbarPositionY;
    this.toolbarDragStartPointerX = pointerXVp;
    this.toolbarDragStartPointerY = pointerYVp;
    this.toolbarNativeMoving = false;
    this.toolbarDragClamped = false;
    try {
      this.toolbarPanel.startMoving();
      this.toolbarNativeMoving = true;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'toolbar startMoving failed: %{public}s', errorText(error as Error));
    }
  }

  moveFloatingToolbarBy(pointerXVp: number, pointerYVp: number): void {
    if (this.toolbarPanel === null || !this.toolbarShown || this.destroyed) {
      return;
    }
    this.updateFloatingToolbarPosition(pointerXVp, pointerYVp);
    if (this.toolbarNativeMoving || this.toolbarMoving) {
      return;
    }
    this.toolbarMoving = true;
    this.flushFloatingToolbarMove().catch((error: Error) => {
      this.toolbarMoving = false;
      hilog.warn(DOMAIN, TAG, 'move floating toolbar failed: %{public}s', errorText(error));
    });
  }

  endFloatingToolbarDrag(pointerXVp?: number, pointerYVp?: number): void {
    if (pointerXVp !== undefined && pointerYVp !== undefined) {
      this.updateFloatingToolbarPosition(pointerXVp, pointerYVp);
    }
    const wasNativeMoving = this.toolbarNativeMoving;
    this.toolbarNativeMoving = false;
    if (this.toolbarPanel === null || !this.toolbarShown || this.destroyed) {
      this.toolbarDragClamped = false;
      return;
    }
    if (!wasNativeMoving) {
      if (!this.toolbarMoving) {
        this.toolbarMoving = true;
        this.flushFloatingToolbarMove().catch((error: Error) => {
          this.toolbarMoving = false;
          hilog.warn(DOMAIN, TAG, 'settle floating toolbar failed: %{public}s', errorText(error));
        });
      }
      this.toolbarDragClamped = false;
      return;
    }
    if (!this.toolbarDragClamped) {
      return;
    }
    this.toolbarDragClamped = false;
    if (this.toolbarMoving) {
      return;
    }
    this.toolbarMoving = true;
    this.flushFloatingToolbarMove().catch((error: Error) => {
      this.toolbarMoving = false;
      hilog.warn(DOMAIN, TAG, 'settle floating toolbar failed: %{public}s', errorText(error));
    });
  }

  private updateFloatingToolbarPosition(pointerXVp: number, pointerYVp: number): void {
    const screen = display.getDefaultDisplaySync();
    const density = screen.densityPixels > 0 ? screen.densityPixels : 1;
    const width = Math.min(Math.round(this.floatingToolbarWindowWidth() * density), screen.width);
    const height = Math.min(Math.round(FLOATING_TOOLBAR_WINDOW_HEIGHT * density),
      Math.floor(screen.height * 0.7));
    const rawX = this.toolbarDragOriginX +
      Math.round((pointerXVp - this.toolbarDragStartPointerX) * density);
    const rawY = this.toolbarDragOriginY +
      Math.round((pointerYVp - this.toolbarDragStartPointerY) * density);
    const position = this.clampFloatingToolbarPosition(screen, width, height, rawX, rawY);
    this.toolbarDragClamped = position.x !== rawX || position.y !== rawY;
    this.toolbarPositionX = position.x;
    this.toolbarPositionY = position.y;
    this.toolbarMoveTargetX = position.x;
    this.toolbarMoveTargetY = position.y;
  }

  private async flushFloatingToolbarMove(): Promise<void> {
    while (this.toolbarPanel !== null && this.toolbarShown && !this.destroyed) {
      const targetX = this.toolbarMoveTargetX;
      const targetY = this.toolbarMoveTargetY;
      await this.toolbarPanel.moveTo(targetX, targetY);
      if (targetX === this.toolbarMoveTargetX && targetY === this.toolbarMoveTargetY) {
        this.toolbarMoving = false;
        return;
      }
    }
    this.toolbarMoving = false;
  }

  private floatingToolbarWindowWidth(): number {
    return this.is2in1 ? FLOATING_TOOLBAR_PC_WINDOW_WIDTH : FLOATING_TOOLBAR_WINDOW_WIDTH;
  }

  setCandidatePanelExpanded(expanded: boolean): void {
    if (this.candidatePanelExpanded === expanded) {
      return;
    }
    this.candidatePanelExpanded = expanded;
    AppStorage.setOrCreate(STORAGE_FLOATING_CANDIDATES_EXPANDED, expanded);
    if (this.panel === null || !this.hasActiveCandidatePanel() || this.isManagementView()) {
      return;
    }
    this.positionCandidatePanel().catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'resize candidate panel failed: %{public}s', errorText(error));
    });
  }

  private restoreCandidatePanelMode(): void {
    this.panelView = 'candidate';
    this.panelReturnView = '';
    AppStorage.setOrCreate(STORAGE_PANEL_VIEW, 'candidate');
    if (this.panel === null || this.panelFlag === inputMethodEngine.PanelFlag.FLAG_CANDIDATE) {
      return;
    }
    this.invalidateCandidatePanelGeometry();
    try {
      this.panel.changeFlag(inputMethodEngine.PanelFlag.FLAG_CANDIDATE);
      this.panelFlag = inputMethodEngine.PanelFlag.FLAG_CANDIDATE;
      this.candidateShown = false;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'restore candidate flag failed: %{public}s', errorText(error as Error));
      return;
    }
    this.positionCandidatePanel().catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'restore candidate position failed: %{public}s', errorText(error));
    });
    this.ensureFloatingToolbarVisible(false);
  }

  backPanelView(): boolean {
    if (this.panelView === 'fullAccessGuide') {
      const returnView = this.panelReturnView === 'keyboard' ||
        this.panelReturnView === 'candidate' || this.panelReturnView === 'settings'
        ? this.panelReturnView : this.basePanelView();
      this.panelReturnView = '';
      this.setPanelView(returnView);
      return true;
    }
    if (this.isSettingsGroupView(this.panelView)) {
      if (this.panelView === 'settingsLayout' && this.panelReturnView.length > 0) {
        this.setPanelView(this.panelReturnView);
        return true;
      }
      if (this.panelView === 'settingsComments' && this.panelReturnView.length > 0) {
        const returnView = this.panelReturnView === 'keyboard' ||
          this.panelReturnView === 'candidate' || this.panelReturnView === 'settings'
          ? this.panelReturnView : 'settings';
        this.panelReturnView = '';
        this.setPanelView(returnView);
        return true;
      }
      this.setPanelView('settings');
      return true;
    }
    if (this.panelView === 'model' || this.panelView === 'learning') {
      const returnView = this.panelReturnView === 'keyboard' ||
        this.panelReturnView === 'candidate' || this.panelReturnView === 'settings'
        ? this.panelReturnView : 'settings';
      this.panelReturnView = '';
      this.setPanelView(returnView);
      return true;
    }
    if (this.panelView === 'settings') {
      this.panelReturnView = '';
      this.setPanelView(this.basePanelView());
      return true;
    }
    if (this.temporarySoftKeyboard) {
      this.setTemporarySoftKeyboard(false);
      this.setPanelView('candidate');
      return true;
    }
    return false;
  }

  openMainApp(page: string = 'pages/Settings', section: string = ''): void {
    this.preservePanelOnMainAppLaunch = this.panelView === 'settings';
    const want: Want = {
      bundleName: bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).name,
      abilityName: 'EntryAbility',
      parameters: {
        openMainPage: true,
        openMainPageRoute: page,
        openMainPageSection: section
      }
    };
    this.context.startAbility(want).catch((error: Error) => {
      this.preservePanelOnMainAppLaunch = false;
      hilog.warn(DOMAIN, TAG, 'launch main app failed: %{public}s', errorText(error));
    });
  }

  openExternalUrl(url: string): Promise<void> {
    const value = url.trim();
    if (value.length === 0) {
      return Promise.reject(new Error('empty external url'));
    }
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: value
    };
    try {
      return this.context.startAbility(want);
    } catch (error) {
      return Promise.reject(error as Error);
    }
  }

  private isSettingsGroupView(view: string): boolean {
    return view === 'settingsScheme' || view === 'settingsCandidate' ||
      view === 'settingsBehavior' || view === 'settingsKeys' || view === 'settingsLayout' ||
      view === 'settingsVoice' || view === 'settingsTraditional' ||
      view === 'settingsSentence' || view === 'settingsComments' || view === 'settingsToolbar';
  }

  setSettingBoolean(name: string, value: boolean): void {
    if (name === 'voiceLiveOutput' && this.voice !== null) {
      this.cancelVoice();
    }
    const next = withBooleanSetting(this.settings, name, value);
    if (next === null) {
      return;
    }
    this.applySettings(next);
  }

  setCommentOrder(order: string[]): void {
    this.applySettings(withCommentOrder(this.settings, false, order));
  }

  saveToolbarShortcutIds(ids: string[]): boolean {
    const normalized = normalizeToolbarShortcutIds(ids);
    try {
      this.toolbarShortcutStore.save(normalized);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'save toolbar shortcut settings failed: %{public}s', errorText(error as Error));
      return false;
    }
    this.toolbarShortcutIds = normalized;
    this.publishSettings();
    return true;
  }

  toggleTraditionalInput(): boolean {
    return this.setTraditionalEnabled(!this.traditionalInput.enabled);
  }

  setTraditionalEnabled(enabled: boolean): boolean {
    return this.applyTraditionalInputSettings({
      enabled: enabled,
      variant: this.traditionalInput.variant
    });
  }

  setTraditionalVariant(variant: string): boolean {
    return this.applyTraditionalInputSettings({
      enabled: this.traditionalInput.enabled,
      variant: normalizeTraditionalVariant(variant)
    });
  }

  private applyTraditionalInputSettings(input: TraditionalInputSettings): boolean {
    const next = normalizeTraditionalInputSettings(input);
    if (next.enabled === this.traditionalInput.enabled && next.variant === this.traditionalInput.variant) {
      return true;
    }
    try {
      this.traditionalInputStore.save(next);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'save traditional input failed: %{public}s', errorText(error as Error));
      return false;
    }

    this.traditionalInput = next;
    this.publishSettings();
    if (this.handle > 0) {
      try {
        nativeSetTraditionalMode(this.handle, traditionalInputMode(next));
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'set traditional mode failed: %{public}s', errorText(error as Error));
      }
    }
    const view = this.readSnapshotView();
    this.applyEditorState('', view, true, this.compositionCursor);
    return true;
  }

  convertTraditionalLiteral(text: string): string {
    const mode = traditionalInputMode(this.traditionalInput);
    if (mode === 0 || text.length === 0) {
      return text;
    }
    try {
      return nativeConvertTraditionalText(text, mode);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'convert traditional literal failed: %{public}s', errorText(error as Error));
      return text;
    }
  }

  setTempCommentOrder(order: string[]): void {
    this.applySettings(withCommentOrder(this.settings, true, order));
  }

  resetSentenceSettings(): void {
    this.applySettings(withSentenceDefaults(this.settings));
  }

  setSettingNumber(name: string, value: number): void {
    const next = withNumberSetting(this.settings, name, value);
    if (next === null) {
      return;
    }
    this.applySettings(next);
  }

  setKeyboardLayout(value: number): void {
    this.keyboardLayout = normalizeKeyboardLayout(value);
    try {
      this.keyboardLayoutStore.save(this.keyboardLayout);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'save keyboard layout failed: %{public}s', errorText(error as Error));
    }
    AppStorage.setOrCreate(STORAGE_KEYBOARD_LAYOUT, this.keyboardLayout);
    this.applyNativeSettings();
  }

  switchScheme(id: string): boolean {
    if (!this.ready || this.handle <= 0) {
      return false;
    }
    const target = findScheme(normalizeSchemeId(id));
    if (target.id === this.settings.schemeId) {
      return true;
    }
    let newHandle = 0;
    try {
      const wasChinese = this.snapshot.chinese;
      this.verifyCoreResources(target);
      const dictionaryPath = `${this.schemeDirectory(target)}/main.tcd`;
      const sentencePath = target.hasSentence
        ? `${this.schemeDirectory(target)}/main.tcd.sentence.tcd`
        : '';
      const userJournalPath = this.userJournalPathFor(target);
      const learningPath = this.learningPathFor(target);
      newHandle = createEngine(
        dictionaryPath,
        sentencePath,
        '',
        userJournalPath,
        learningPath
      );
      if (newHandle <= 0) {
        throw new Error('创建输入方案引擎失败');
      }
      if (!wasChinese) {
        nativeSetChinese(newHandle, false);
      }
      this.cancelComposition();
      const previousHandle = this.handle;
      const next = cloneSettings(this.settings);
      next.schemeId = target.id;
      this.handle = newHandle;
      newHandle = 0;
      this.attachDecodeListener();
      this.settings = normalizeSettings(next);
      this.applyNativeSettings();
      this.modelManager.setEngineHandle(this.handle, target.hasSentence);
      this.undoHistory = [];
      this.redoHistory = [];
      this.activeDeleteRunText = '';
      this.deleteRunActive = false;
      this.deleteRunStartCursor = -1;
      this.previewStart = -1;
      if (previousHandle > 0) {
        try {
          destroyEngine(previousHandle);
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'destroy previous scheme failed: %{public}s', errorText(error as Error));
        }
      }
      try {
        this.settingsStore.save(this.settings);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'save scheme setting failed: %{public}s', errorText(error as Error));
      }
      this.publishSettings();
      AppStorage.setOrCreate(STORAGE_SCHEME_NAME, target.name);
      const view = this.readSnapshotView();
      this.publishSnapshot(view);
      this.refreshStatus();
      return true;
    } catch (error) {
      if (newHandle > 0) {
        try {
          destroyEngine(newHandle);
        } catch (_error) {
          // The new handle was never adopted.
        }
      }
      hilog.warn(DOMAIN, TAG, 'switch scheme failed: %{public}s', errorText(error as Error));
      return false;
    }
  }

  switchSchemeWithPreparation(id: string): Promise<boolean> {
    if (!this.ready || this.handle <= 0) {
      return Promise.resolve(false);
    }
    const target = findScheme(normalizeSchemeId(id));
    if (target.id === this.settings.schemeId) {
      return Promise.resolve(true);
    }
    if (isSchemeResourcesReady(this.context, this.storageRoot, target)) {
      resetSchemePreparationState();
      return Promise.resolve(this.switchScheme(target.id));
    }
    return ensureSchemeResourcesPrepared(this.context, this.storageRoot, target).then(() => {
      if (this.destroyed) {
        return false;
      }
      return this.switchScheme(target.id);
    }).catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'prepare scheme before switch failed: %{public}s', errorText(error));
      return false;
    });
  }

  clearLearning(): boolean {
    if (!this.ready || this.handle <= 0) {
      return false;
    }
    let ok = false;
    try {
      ok = nativeClearLearning(this.handle);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'clearLearning failed: %{public}s', errorText(error as Error));
    }
    this.refreshStatus();
    return ok;
  }

  refreshClipboard(): boolean {
    if (!this.refreshClipboardPermissionState()) {
      this.setClipboardAvailable(false);
      return false;
    }
    this.syncSystemClipboard();
    return this.clipboardAvailable;
  }

  prepareClipboardPanel(): boolean {
    if (this.refreshClipboardPermissionState()) {
      this.cancelClipboardPermissionWait();
      this.syncSystemClipboard();
      return true;
    }
    this.setClipboardAvailable(false);
    this.launchClipboardPermissionRequest();
    return false;
  }

  requestClipboardPermissionAgain(): void {
    if (this.destroyed) {
      return;
    }
    if (this.refreshClipboardPermissionState()) {
      this.syncSystemClipboard();
      return;
    }
    if (this.clipboardPermissionRequesting) {
      return;
    }
    this.launchClipboardPermissionRequest();
  }

  reloadClipboardData(): void {
    this.loadClipboardData();
  }

  commitClipboardItem(id: string): boolean {
    const item = this.findClipboardItem(id);
    if (item === null) {
      return false;
    }
    this.commitLiteral(item.text);
    return true;
  }

  isClipboardCandidateShown(id: string): boolean {
    return this.clipboardCandidateShownIds.has(id);
  }

  markClipboardCandidateShown(id: string): void {
    if (id.length === 0 || this.clipboardCandidateShownIds.has(id)) {
      return;
    }
    this.clipboardCandidateShownIds.add(id);
    this.saveClipboardShownIds();
  }

  commitPhraseItem(id: string): boolean {
    const item = this.findPhraseItem(id);
    if (item === null) {
      return false;
    }
    this.commitLiteral(this.convertTraditionalLiteral(item.text));
    return true;
  }

  deleteClipboardItem(id: string): void {
    const index = this.clipboardItems.findIndex((item: ClipboardItemView) => item.id === id);
    if (index < 0) {
      return;
    }
    this.clipboardItems.splice(index, 1);
    this.saveClipboardItems();
  }

  clearClipboard(): void {
    this.clipboardCandidateShownIds.clear();
    if (this.clipboardItems.length > 0) {
      this.clipboardItems = [];
      this.saveClipboardItems();
    } else {
      this.saveClipboardShownIds();
    }
  }

  addClipboardToPhrases(id: string): boolean {
    const clipboard = this.findClipboardItem(id);
    if (clipboard === null) {
      return false;
    }
    for (let index = 0; index < this.phraseItems.length; index++) {
      if (this.phraseItems[index].text === clipboard.text) {
        return true;
      }
    }
    if (this.phraseItems.length >= PHRASE_LIMIT) {
      return false;
    }
    this.phraseItems.unshift({
      id: this.nextEntryId('phrase'),
      text: clipboard.text,
      code: ''
    });
    this.savePhraseItems();
    return true;
  }

  addPhrase(text: string, code: string): boolean {
    const content = text.trim();
    if (content.length === 0 || this.phraseItems.length >= PHRASE_LIMIT) {
      return false;
    }
    this.phraseItems.unshift({
      id: this.nextEntryId('phrase'),
      text: content,
      code: code.trim()
    });
    this.savePhraseItems();
    return true;
  }

  updatePhrase(id: string, text: string, code: string): boolean {
    const content = text.trim();
    if (content.length === 0) {
      return false;
    }
    const index = this.phraseItems.findIndex((item: PhraseItemView) => item.id === id);
    if (index < 0) {
      return false;
    }
    this.phraseItems[index] = {
      id: this.phraseItems[index].id,
      text: content,
      code: code.trim()
    };
    this.savePhraseItems();
    return true;
  }

  deletePhrase(id: string): void {
    const index = this.phraseItems.findIndex((item: PhraseItemView) => item.id === id);
    if (index < 0) {
      return;
    }
    this.phraseItems.splice(index, 1);
    this.savePhraseItems();
  }

  clearPhrases(): void {
    if (this.phraseItems.length === 0) {
      return;
    }
    this.phraseItems = [];
    this.savePhraseItems();
  }

  private loadClipboardData(): void {
    this.clipboardItems = this.clipboardStore.loadClipboard();
    this.phraseItems = this.clipboardStore.loadPhrases();
    const shownIds = this.clipboardStore.loadShownClipboardIds();
    this.clipboardCandidateShownIds = new Set<string>();
    for (let index = 0; index < shownIds.length; index++) {
      if (this.findClipboardItem(shownIds[index]) !== null) {
        this.clipboardCandidateShownIds.add(shownIds[index]);
      }
    }
    this.publishClipboardItems();
    this.publishPhraseItems();
  }

  private startClipboardMonitor(): void {
    try {
      const board = pasteboard.getSystemPasteboard();
      board.on('update', this.onClipboardUpdate);
      this.clipboardBoard = board;
      this.clipboardListening = true;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'clipboard monitor unavailable: %{public}s', errorText(error as Error));
    }
    this.voiceKeyStore.load().then((key: string) => {
      if (this.destroyed) {
        return;
      }
      this.savedVoiceKey = key;
      this.voiceKeyClipboardReady = true;
      if (key.length > 0) {
        this.scrubVoiceKeyFromClipboardHistory(key);
      }
      this.syncSystemClipboard();
    }).catch(() => {
      if (this.destroyed) {
        return;
      }
      this.voiceKeyClipboardReady = true;
      this.syncSystemClipboard();
    });
  }

  private stopClipboardMonitor(): void {
    if (!this.clipboardListening || this.clipboardBoard === null) {
      return;
    }
    try {
      this.clipboardBoard.off('update', this.onClipboardUpdate);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'clipboard monitor unregister failed: %{public}s', errorText(error as Error));
    }
    this.clipboardListening = false;
    this.clipboardBoard = null;
  }

  private syncSystemClipboard(): void {
    if (this.destroyed || !this.voiceKeyClipboardReady) {
      return;
    }
    if (!this.refreshClipboardPermissionState()) {
      this.setClipboardAvailable(false);
      return;
    }
    try {
      const board = pasteboard.getSystemPasteboard();
      const data = board.getDataSync();
      this.setClipboardAvailable(true);
      const text = data.getPrimaryText();
      if (typeof text === 'string' && text.trim().length > 0 && text.length <= CLIPBOARD_ENTRY_MAX_CHARS &&
        text.trim() !== this.savedVoiceKey && text !== this.pastedVoiceKey) {
        this.recordClipboardText(text);
      }
    } catch (error) {
      this.setClipboardAvailable(false);
      hilog.warn(DOMAIN, TAG, 'sync system clipboard failed: %{public}s', errorText(error as Error));
    }
  }

  private setClipboardAvailable(value: boolean): void {
    if (this.clipboardAvailable === value) {
      return;
    }
    this.clipboardAvailable = value;
    AppStorage.setOrCreate(STORAGE_CLIPBOARD_AVAILABLE, value);
  }

  private refreshClipboardPermissionState(): boolean {
    const granted = hasClipboardPermission();
    this.setClipboardPermissionGranted(granted);
    return granted;
  }

  private setClipboardPermissionGranted(value: boolean): void {
    if (this.clipboardPermissionGranted === value) {
      return;
    }
    this.clipboardPermissionGranted = value;
    AppStorage.setOrCreate(STORAGE_CLIPBOARD_PERMISSION_GRANTED, value);
  }

  private setClipboardPermissionRequesting(value: boolean): void {
    if (this.clipboardPermissionRequesting === value) {
      return;
    }
    this.clipboardPermissionRequesting = value;
    AppStorage.setOrCreate(STORAGE_CLIPBOARD_PERMISSION_REQUESTING, value);
  }

  private cancelClipboardPermissionWait(): void {
    if (this.clipboardPermissionTimer >= 0) {
      clearTimeout(this.clipboardPermissionTimer);
      this.clipboardPermissionTimer = -1;
    }
    this.setClipboardPermissionRequesting(false);
  }

  private completeClipboardPermissionIfGranted(): boolean {
    if (!this.clipboardPermissionRequesting || !hasClipboardPermission()) {
      return false;
    }
    this.cancelClipboardPermissionWait();
    this.setClipboardPermissionGranted(true);
    this.syncSystemClipboard();
    return true;
  }

  private launchClipboardPermissionRequest(): void {
    if (this.destroyed || this.clipboardPermissionTimer >= 0) {
      return;
    }
    this.clipboardPermissionDeadline = Date.now() + 30000;
    this.setClipboardPermissionRequesting(true);
    const poll = (): void => {
      try {
        if (this.completeClipboardPermissionIfGranted()) {
          return;
        }
      } catch (_error) {
        // Keep polling while the permission dialog is active.
      }
      if (Date.now() >= this.clipboardPermissionDeadline || this.destroyed) {
        this.cancelClipboardPermissionWait();
        return;
      }
      this.clipboardPermissionTimer = setTimeout(poll, 500);
    };
    this.clipboardPermissionTimer = setTimeout(poll, 500);
    const want: Want = {
      bundleName: bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).name,
      abilityName: 'EntryAbility',
      parameters: { clipboardPermissionRequest: true }
    };
    this.context.startAbility(want).catch((error: Error) => {
      this.cancelClipboardPermissionWait();
      hilog.warn(DOMAIN, TAG, 'launch clipboard permission request failed: %{public}s',
        errorText(error));
    });
  }

  private recordClipboardText(text: string): void {
    let item: ClipboardItemView = { id: '', text: '' };
    const existingIndex = this.clipboardItems.findIndex((entry: ClipboardItemView) => entry.text === text);
    if (existingIndex >= 0) {
      item = this.clipboardItems[existingIndex];
      this.clipboardItems.splice(existingIndex, 1);
    } else {
      item = { id: this.nextEntryId('clipboard'), text: text };
    }
    this.clipboardItems.unshift(item);
    while (this.clipboardItems.length > CLIPBOARD_HISTORY_LIMIT) {
      this.clipboardItems.pop();
    }
    this.saveClipboardItems();
  }

  private findClipboardItem(id: string): ClipboardItemView | null {
    for (let index = 0; index < this.clipboardItems.length; index++) {
      if (this.clipboardItems[index].id === id) {
        return this.clipboardItems[index];
      }
    }
    return null;
  }

  private findPhraseItem(id: string): PhraseItemView | null {
    for (let index = 0; index < this.phraseItems.length; index++) {
      if (this.phraseItems[index].id === id) {
        return this.phraseItems[index];
      }
    }
    return null;
  }

  private saveClipboardItems(): void {
    this.pruneClipboardShownIds();
    try {
      this.clipboardStore.saveClipboard(this.clipboardItems);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'save clipboard history failed: %{public}s', errorText(error as Error));
    }
    this.saveClipboardShownIds();
    this.publishClipboardItems();
  }

  private pruneClipboardShownIds(): void {
    if (this.clipboardCandidateShownIds.size === 0) {
      return;
    }
    const existingIds = new Set<string>();
    for (let index = 0; index < this.clipboardItems.length; index++) {
      existingIds.add(this.clipboardItems[index].id);
    }
    const staleIds: string[] = [];
    this.clipboardCandidateShownIds.forEach((id: string) => {
      if (!existingIds.has(id)) {
        staleIds.push(id);
      }
    });
    for (let index = 0; index < staleIds.length; index++) {
      this.clipboardCandidateShownIds.delete(staleIds[index]);
    }
  }

  private saveClipboardShownIds(): void {
    const ids: string[] = [];
    for (let index = 0; index < this.clipboardItems.length; index++) {
      const id = this.clipboardItems[index].id;
      if (this.clipboardCandidateShownIds.has(id)) {
        ids.push(id);
      }
    }
    try {
      this.clipboardStore.saveShownClipboardIds(ids);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'save shown clipboard ids failed: %{public}s', errorText(error as Error));
    }
  }

  private savePhraseItems(): void {
    try {
      this.clipboardStore.savePhrases(this.phraseItems);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'save phrases failed: %{public}s', errorText(error as Error));
    }
    this.publishPhraseItems();
  }

  private publishClipboardItems(): void {
    AppStorage.setOrCreate(STORAGE_CLIPBOARD_ITEMS, cloneClipboardItems(this.clipboardItems));
  }

  private publishPhraseItems(): void {
    AppStorage.setOrCreate(STORAGE_PHRASE_ITEMS, clonePhraseItems(this.phraseItems));
  }

  private nextEntryId(prefix: string): string {
    this.entrySequence++;
    return `${prefix}-${Date.now()}-${this.entrySequence}`;
  }

  downloadModel(): void {
    this.modelManager.download().then(() => {
      this.refreshStatus();
    }).catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'download model failed: %{public}s', errorText(error));
      this.refreshStatus();
    });
  }

  pauseModel(): void {
    this.modelManager.pause();
  }

  verifyModel(): void {
    this.modelManager.verify().then(() => {
      this.refreshStatus();
    }).catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'verify model failed: %{public}s', errorText(error));
      this.refreshStatus();
    });
  }

  removeModel(): void {
    this.modelManager.remove();
    this.refreshStatus();
  }

  private applySettings(next: ImeSettings): void {
    const embedCodeChanged = next.embedCode !== this.settings.embedCode;
    this.settings = normalizeSettings(next);
    try {
      this.settingsStore.save(this.settings);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'save settings failed: %{public}s', errorText(error as Error));
    }
    this.publishSettings();
    this.applyNativeSettings();
    this.candidateFontRuntime.sync(this.settings.candidateFontPackId);
    if (this.handle > 0) {
      const view = this.readSnapshotView();
      if (embedCodeChanged) {
        const preview = this.settings.embedCode && view.raw.length > 0
          ? (view.surface.length > 0 ? view.surface : view.raw) : '';
        this.updateEditorPreview('', preview);
      }
      this.publishSnapshot(view);
      if (view.sentenceDecodePending) {
        this.ensureSentenceDecodedAsync();
      }
    }
  }

  private syncSharedState(): void {
    try {
      const stored = this.settingsStore.loadIfExists();
      if (stored !== null && JSON.stringify(stored) !== JSON.stringify(this.settings)) {
        const schemeChanged = normalizeSchemeId(stored.schemeId) !== this.settings.schemeId;
        if (schemeChanged && this.ready && this.handle > 0) {
          const nextSettings = normalizeSettings(stored);
          this.switchSchemeWithPreparation(stored.schemeId).then((switched: boolean) => {
            if (!switched || this.destroyed) {
              return;
            }
            this.settings = nextSettings;
            this.publishSettings();
            this.applyNativeSettings();
          }).catch((error: Error) => {
            hilog.warn(DOMAIN, TAG, 'sync scheme switch failed: %{public}s', errorText(error));
          });
        } else if (!schemeChanged || !this.ready || this.handle <= 0) {
          this.settings = normalizeSettings(stored);
          this.publishSettings();
          this.applyNativeSettings();
          if (schemeChanged) {
            this.prepareAndInitializeEngine();
          }
        }
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'sync shared settings failed: %{public}s', errorText(error as Error));
    }
    this.loadClipboardData();
    this.loadSavedVoiceHotwords();
    AppStorage.setOrCreate(STORAGE_VOICE_KEY_SAVED, this.voiceKeyStore.hasSavedKey());
    this.modelManager.syncFromDisk();
    this.consumeLearningCommand();
    this.candidateFontRuntime.sync(this.settings.candidateFontPackId);
  }

  private syncCandidateFontFromSettings(): void {
    try {
      const stored = this.settingsStore.loadIfExists();
      if (stored !== null && stored.candidateFontPackId !== this.settings.candidateFontPackId) {
        this.settings = withCandidateFontPackId(this.settings, stored.candidateFontPackId);
        this.publishSettings();
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'sync candidate font settings failed: %{public}s',
        errorText(error as Error));
    }
    this.candidateFontRuntime.sync(this.settings.candidateFontPackId);
  }

  private consumeLearningCommand(): void {
    if (!this.ready || this.handle <= 0) {
      return;
    }
    try {
      const commands = new LearningCommandStore(this.configDirectory);
      const command = commands.load();
      if (!command.clearPending) {
        return;
      }
      if (nativeClearLearning(this.handle)) {
        commands.save({
          clearPending: false,
          requestedAt: command.requestedAt,
          completedAt: Date.now()
        });
        this.refreshStatus();
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'clear learning command failed: %{public}s', errorText(error as Error));
    }
  }

  private publishSettings(): void {
    AppStorage.setOrCreate(STORAGE_SETTINGS, cloneSettings(this.settings));
    AppStorage.setOrCreate(STORAGE_KEYBOARD_LAYOUT, this.keyboardLayout);
    AppStorage.setOrCreate(STORAGE_TOOLBAR_SHORTCUT_IDS, this.toolbarShortcutIds.slice());
    AppStorage.setOrCreate(STORAGE_TRADITIONAL_INPUT, cloneTraditionalInputSettings(this.traditionalInput));
    this.publishTempCharset();
  }

  private applyNativeSettings(): void {
    if (this.handle <= 0) {
      return;
    }
    const options: NativeConfigureOptions = {
      maxCodeLength: this.settings.maxCodeLength,
      pageSize: this.settings.pageSize,
      shiftToggle: this.settings.shiftToggle,
      englishPunctuation: this.settings.englishPunctuation,
      // Keep the complete annotation string in the native snapshot. The
      // keyboard UI filters and reorders the visible parts locally.
      showComment: true,
      tabClear: this.settings.tabClear,
      clearOnNoCode: this.settings.clearOnNoCode,
      mixedInput: this.settings.mixedInput,
      autoCommit: this.settings.autoCommit,
      minimumRetainedRaw: this.settings.minimumRetainedRaw,
      minimumCommitCharacters: this.settings.minimumCommitCharacters,
      autoSelectMinCodeLength: this.settings.autoSelectMinCodeLength,
      commonCharacterLimit: this.settings.commonCharacterLimit,
      fullCodeWhitelist: this.settings.fullCodeWhitelist,
      selfLearning: this.settings.selfLearning,
      commonCharsetOnly: this.effectiveCharsetCommonOnly()
    };
    try {
      configureShortcut(this.handle, options);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'configureShortcut failed: %{public}s', errorText(error as Error));
    }
    try {
      nativeSetTraditionalMode(this.handle, traditionalInputMode(this.traditionalInput));
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'set traditional mode failed: %{public}s', errorText(error as Error));
    }
    try {
      nativeSetPerformanceDiagnostics(this.handle, this.settings.performanceDiagnostics);
      if (!this.settings.performanceDiagnostics) {
        this.tracePublishStart = 0;
        this.clearPerformanceRequest();
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'set performance diagnostics failed: %{public}s',
        errorText(error as Error));
    }
  }

  private prepareAndInitializeEngine(): void {
    const sequence = ++this.engineInitializationSequence;
    resetSchemePreparationState();
    const scheme = findScheme(this.settings.schemeId);
    if (isSchemeResourcesReady(this.context, this.storageRoot, scheme)) {
      this.initializeEngine();
      return;
    }
    ensureSchemeResourcesPrepared(this.context, this.storageRoot, scheme).then(() => {
      if (this.destroyed || sequence !== this.engineInitializationSequence) {
        return;
      }
      const latest = findScheme(this.settingsStore.load().schemeId);
      if (!isSchemeResourcesReady(this.context, this.storageRoot, latest)) {
        this.prepareAndInitializeEngine();
        return;
      }
      this.initializeEngine();
    }).catch((error: Error) => {
      if (this.destroyed || sequence !== this.engineInitializationSequence) {
        return;
      }
      this.ready = false;
      this.handle = 0;
      AppStorage.setOrCreate(STORAGE_READY, false);
      AppStorage.setOrCreate(STORAGE_INIT_ERROR, errorText(error));
      hilog.error(DOMAIN, TAG, 'scheme preparation failed: %{public}s', errorText(error));
    });
  }

  private initializeEngine(): void {
    try {
      this.settings = this.settingsStore.load();
      const scheme = findScheme(this.settings.schemeId);
      this.verifyCoreResources(scheme);
      this.publishSettings();
      const installedModel = scheme.hasSentence && this.modelManager.hasInstalledModel()
        ? this.modelManager.getModelPath()
        : '';
      const dictionaryPath = `${this.schemeDirectory(scheme)}/main.tcd`;
      const sentencePath = scheme.hasSentence
        ? `${this.schemeDirectory(scheme)}/main.tcd.sentence.tcd`
        : '';
      const userJournalPath = this.userJournalPathFor(scheme);
      const learningPath = this.learningPathFor(scheme);
      this.handle = createEngine(
        dictionaryPath,
        sentencePath,
        installedModel,
        userJournalPath,
        learningPath
      );
      this.ready = true;
      this.attachDecodeListener();
      this.modelManager.setEngineHandle(this.handle, scheme.hasSentence);
      this.applyNativeSettings();
      AppStorage.setOrCreate(STORAGE_READY, true);
      AppStorage.setOrCreate(STORAGE_INIT_ERROR, '');
      AppStorage.setOrCreate(STORAGE_SCHEME_NAME, scheme.name);
      const view = this.readSnapshotView();
      this.publishSnapshot(view);
      this.refreshStatus();
      this.modelManager.initialize().then(() => {
        this.refreshStatus();
      }).catch((error: Error) => {
        hilog.warn(DOMAIN, TAG, 'model initialize failed: %{public}s', errorText(error));
      });
    } catch (error) {
      this.ready = false;
      this.handle = 0;
      const message = errorText(error as Error);
      AppStorage.setOrCreate(STORAGE_READY, false);
      AppStorage.setOrCreate(STORAGE_INIT_ERROR, message);
      hilog.error(DOMAIN, TAG, 'engine initialization failed: %{public}s', message);
    }
  }

  private ensureDirectories(): void {
    const directories: string[] = [
      this.coreDirectory,
      this.modelsDirectory,
      this.configDirectory,
      this.learningDirectory,
      this.tmpDirectory,
      this.imeLocalDirectory
    ];
    for (let index = 0; index < directories.length; index++) {
      const directory = directories[index];
      try {
        if (!fs.accessSync(directory)) {
          fs.mkdirSync(directory, true);
        }
      } catch (error) {
        hilog.warn(
          DOMAIN,
          TAG,
          'ensure directory failed: %{public}s (%{public}s)',
          directory,
          errorText(error as Error)
        );
      }
    }
  }

  private schemeDirectory(scheme: ImeScheme): string {
    return `${this.coreDirectory}/schemes/${scheme.id}`;
  }

  private userJournalPathFor(scheme: ImeScheme): string {
    if (scheme.id === LEGACY_DATA_SCHEME_ID) {
      return `${this.configDirectory}/user-journal.txt`;
    }
    return `${this.configDirectory}/schemes/${scheme.id}/user-journal.txt`;
  }

  private learningPathFor(scheme: ImeScheme): string {
    if (scheme.id === LEGACY_DATA_SCHEME_ID) {
      return `${this.learningDirectory}/sentence-learning.tsv`;
    }
    return `${this.learningDirectory}/schemes/${scheme.id}/sentence-learning.tsv`;
  }

  private verifyCoreResources(scheme: ImeScheme): void {
    verifySchemeResources(this.context, this.coreDirectory, scheme);
  }

  private registerListeners(): void {
    const ability = inputMethodEngine.getInputMethodAbility();
    this.inputMethodAbility = ability;
    ability.on('inputStart', this.onInputStartCallback);
    ability.on('inputStop', this.onInputStopCallback);
    ability.on('securityModeChange', this.onSecurityModeChanged);
    ability.on('keyboardHide', this.onKeyboardHide);

    const keyboardDelegate = inputMethodEngine.getKeyboardDelegate();
    this.keyboardDelegate = keyboardDelegate;
    keyboardDelegate.on('keyEvent', this.onPhysicalKey);
    keyboardDelegate.on('editorAttributeChanged', this.onEditorAttributeChanged);
    keyboardDelegate.on('cursorContextChange', this.onCursorContextChanged);
    keyboardDelegate.on('selectionChange', this.onSelectionChanged);

    this.displayCallback = (event: number): void => {
      if (this.destroyed) {
        return;
      }
      this.applyPanelLayout(false).then(() => this.refreshSystemPanelInsets()).catch((error: Error) => {
        hilog.warn(DOMAIN, TAG, 'display change layout failed: %{public}s', errorText(error));
      });
    };
    display.on('change', this.displayCallback);
    try {
      inputDevice.on('change', this.onInputDeviceChanged);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'input device listener register failed: %{public}s', errorText(error as Error));
    }
  }

  private unregisterListeners(): void {
    if (this.inputMethodAbility !== null) {
      try {
        this.inputMethodAbility.off('inputStart', this.onInputStartCallback);
        this.inputMethodAbility.off('inputStop', this.onInputStopCallback);
        this.inputMethodAbility.off('securityModeChange', this.onSecurityModeChanged);
        this.inputMethodAbility.off('keyboardHide', this.onKeyboardHide);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'ability unregister failed: %{public}s', errorText(error as Error));
      }
      this.inputMethodAbility = null;
    }
    if (this.keyboardDelegate !== null) {
      try {
        this.keyboardDelegate.off('keyEvent', this.onPhysicalKey);
        this.keyboardDelegate.off('editorAttributeChanged', this.onEditorAttributeChanged);
        this.keyboardDelegate.off('cursorContextChange', this.onCursorContextChanged);
        this.keyboardDelegate.off('selectionChange', this.onSelectionChanged);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'delegate unregister failed: %{public}s', errorText(error as Error));
      }
      this.keyboardDelegate = null;
    }
    if (this.displayCallback !== null) {
      try {
        display.off('change', this.displayCallback);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'display unregister failed: %{public}s', errorText(error as Error));
      }
      this.displayCallback = null;
    }
    try {
      inputDevice.off('change', this.onInputDeviceChanged);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'input device listener unregister failed: %{public}s', errorText(error as Error));
    }
  }

  private refreshSecurityMode(): void {
    if (this.inputMethodAbility === null) {
      return;
    }
    try {
      this.applySecurityMode(this.inputMethodAbility.getSecurityMode());
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'getSecurityMode failed: %{public}s', errorText(error as Error));
      this.applySecurityMode(inputMethodEngine.SecurityMode.BASIC);
    }
  }

  private applySecurityMode(mode: inputMethodEngine.SecurityMode): void {
    const fullAccess = mode === inputMethodEngine.SecurityMode.FULL;
    AppStorage.setOrCreate(STORAGE_SECURITY_FULL, fullAccess);
    this.modelManager.setFullAccess(fullAccess);
    if (fullAccess) {
      if (this.panelView === 'fullAccessGuide') {
        const returnView = this.panelReturnView === 'keyboard' ||
          this.panelReturnView === 'candidate' || this.panelReturnView === 'settings'
          ? this.panelReturnView : this.basePanelView();
        this.panelReturnView = '';
        this.setPanelView(returnView);
      }
      this.updateCandidateVisibility();
    } else {
      this.cancelVoice();
    }
    this.ensureFloatingToolbarVisible();
  }

  private applyEditorAttribute(attribute: inputMethodEngine.EditorAttribute): void {
    this.editorAttribute = attribute;
    this.publishKeyboardImmersive();
    const privateInput = this.isPrivatePattern(attribute.inputPattern);
    if (privateInput && !this.privateInput && this.voice !== null) {
      this.cancelVoiceWithoutEditor();
    }
    if (privateInput !== this.privateInput) {
      this.privateInput = privateInput;
      this.tracePublishStart = 0;
      if (this.handle > 0) {
        try {
          setPrivateInput(this.handle, privateInput);
          if (privateInput) {
            nativeCancel(this.handle);
          }
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'setPrivateInput failed: %{public}s', errorText(error as Error));
        }
      }
      AppStorage.setOrCreate(STORAGE_PRIVATE_INPUT, privateInput);
      if (privateInput) {
        const view = this.readSnapshotView();
        this.applyEditorState('', view, true);
      }
    }
    this.previewSupported = attribute.isTextPreviewSupported;
    AppStorage.setOrCreate(STORAGE_INPUT_PATTERN, attribute.inputPattern);
    AppStorage.setOrCreate(STORAGE_ENTER_ACTION_LABEL, enterActionLabel(attribute.enterKeyType));
    this.applyKeyboardForPattern(attribute.inputPattern);
  }

  private applyKeyboardForPattern(inputPattern: number): void {
    if (this.lastEditorKeyboardPattern === inputPattern) {
      return;
    }
    const previous = this.lastEditorKeyboardPattern;
    this.lastEditorKeyboardPattern = inputPattern;
    const kind = keyboardKindForPattern(inputPattern);
    this.publishEditorKeyboardRequest(kind);
    const english = wantsEnglishForPattern(inputPattern);
    hilog.info(DOMAIN, TAG, 'editor keyboard pattern=%{public}d prev=%{public}d kind=%{public}s english=%{public}s',
      inputPattern, previous, kind, english ? 'true' : 'false');
    if (english && this.handle > 0) {
      try {
        nativeSetChinese(this.handle, false);
        this.refreshStatus();
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'setEnglish for editor failed: %{public}s', errorText(error as Error));
      }
    }
  }

  private publishEditorKeyboardRequest(kind: string): void {
    this.editorKeyboardRequestSequence++;
    const request: EditorKeyboardRequest = {
      sequence: this.editorKeyboardRequestSequence,
      kind: kind
    };
    AppStorage.setOrCreate(STORAGE_EDITOR_KEYBOARD_REQUEST, request);
  }

  private isPrivatePattern(pattern: number): boolean {
    const password = pattern === inputMethodEngine.PATTERN_PASSWORD ||
      pattern === inputMethodEngine.PATTERN_PASSWORD_SCREEN_LOCK ||
      pattern === inputMethodEngine.PATTERN_PASSWORD_NUMBER;
    if (password) {
      return true;
    }
    if (deviceInfo.sdkApiVersion >= 20) {
      return pattern === inputMethodEngine.PATTERN_NEW_PASSWORD ||
        pattern === inputMethodEngine.PATTERN_ONE_TIME_CODE;
    }
    return false;
  }

  async saveVoiceApiKey(key: string): Promise<void> {
    const value = key.trim();
    if (value.length > 0) {
      try {
        await validateVoiceApiKeyConnection(value);
      } catch (error) {
        const detail = errorText(error as Error);
        hilog.warn(DOMAIN, TAG, 'validateVoiceApiKey failed: %{public}s', detail);
        throw new Error(detail);
      }
    }
    try {
      await this.voiceKeyStore.save(value);
    } catch (error) {
      const detail = errorText(error as Error);
      hilog.warn(DOMAIN, TAG, 'saveVoiceApiKey failed: %{public}s', detail);
      throw new Error(detail);
    }
    this.savedVoiceKey = value;
    if (this.voice !== null) {
      this.cancelVoice();
    }
    if (value.length > 0) {
      this.scrubVoiceKeyFromClipboardHistory(value);
    }
    AppStorage.setOrCreate(STORAGE_VOICE_KEY_SAVED, this.voiceKeyStore.hasSavedKey());
  }

  async saveVoiceHotwords(input: string): Promise<string[]> {
    let words: string[];
    try {
      words = await this.voiceKeyStore.saveHotwords(input);
    } catch (error) {
      const detail = errorText(error as Error);
      hilog.warn(DOMAIN, TAG, 'saveVoiceHotwords failed: %{public}s', detail);
      throw new Error(detail);
    }
    if (this.voice !== null) {
      this.cancelVoice();
    }
    AppStorage.setOrCreate(STORAGE_VOICE_HOTWORDS, words);
    return words;
  }

  pasteVoiceApiKey(): string {
    const text = pasteboard.getSystemPasteboard().getDataSync().getPrimaryText();
    if (typeof text !== 'string') {
      return '';
    }
    const key = text.trim();
    if (key.length > 0) {
      this.pastedVoiceKey = text;
      this.scrubVoiceKeyFromClipboardHistory(text);
    }
    return key;
  }

  private scrubVoiceKeyFromClipboardHistory(key: string): void {
    const remaining = this.clipboardItems.filter((item: ClipboardItemView) => item.text.trim() !== key.trim());
    if (remaining.length !== this.clipboardItems.length) {
      this.clipboardItems = remaining;
      this.saveClipboardItems();
    }
  }

  private openVoiceKeyEntry(): void {
    if (AppStorage.get<boolean>(STORAGE_SECURITY_FULL) !== true) {
      this.openFullAccessGuide('语音输入');
      return;
    }
    if (this.inputClient === null || this.privateInput) {
      this.voiceKeyEntryPending = true;
      return;
    }
    this.voiceKeyEntryPending = false;
    this.setPanelView('settings');
    const request = AppStorage.get<number>(STORAGE_VOICE_OPEN_KEY_ENTRY) ?? 0;
    AppStorage.setOrCreate(STORAGE_VOICE_OPEN_KEY_ENTRY, request + 1);
  }

  private async checkVoiceKey(sequence: number): Promise<void> {
    try {
      if (resolveVoiceEngine(this.settings.voiceEngine, this.voiceKeyStore.hasSavedKey()) === 'xiaoyi') {
        let xiaoyiHotwords: string[] = [];
        try {
          xiaoyiHotwords = await this.voiceKeyStore.loadHotwords();
        } catch (_error) {
          xiaoyiHotwords = [];
        }
        if (sequence !== this.voiceSequence) {
          return;
        }
        this.voicePreflight = false;
        if (!this.voiceHoldActive || this.inputClient === null) {
          AppStorage.setOrCreate(STORAGE_VOICE_LEVEL, 0);
          AppStorage.setOrCreate(STORAGE_VOICE_STATE, 'idle');
          this.voiceToolbarTrigger = false;
          this.voiceContinuousPending = false;
          return;
        }
        this.connectVoice('', xiaoyiHotwords, sequence);
        return;
      }
      const key = await this.voiceKeyStore.load();
      let hotwords: string[] = [];
      try {
        hotwords = await this.voiceKeyStore.loadHotwords();
      } catch (_error) {
        hotwords = [];
      }
      if (sequence !== this.voiceSequence) {
        return;
      }
      this.voicePreflight = false;
      if (key.length === 0) {
        AppStorage.setOrCreate(STORAGE_VOICE_KEY_SAVED, false);
        this.voiceContinuousPending = false;
        AppStorage.setOrCreate(STORAGE_VOICE_STATE, '请配置语音 API Key');
        this.openVoiceKeyEntry();
        return;
      }
      if (!this.voiceHoldActive || this.inputClient === null) {
        AppStorage.setOrCreate(STORAGE_VOICE_LEVEL, 0);
        AppStorage.setOrCreate(STORAGE_VOICE_STATE, 'idle');
        this.voiceToolbarTrigger = false;
        this.voiceContinuousPending = false;
        return;
      }
      this.connectVoice(key, hotwords, sequence);
    } catch (_error) {
      if (sequence === this.voiceSequence) {
        this.voicePreflight = false;
        this.voiceContinuousPending = false;
        AppStorage.setOrCreate(STORAGE_VOICE_STATE, '语音凭证读取失败');
      }
    }
  }

  private waitForMicrophonePermission(): void {
    if (this.voicePermissionTimer >= 0) {
      clearTimeout(this.voicePermissionTimer);
    }
    this.voicePermissionDeadline = Date.now() + 30000;
    this.voicePermissionAwaitingResult = true;
    const poll = (): void => {
      try {
        if (this.completeVoicePermissionIfGranted()) {
          return;
        }
      } catch (_error) {
        // Keep polling while the permission dialog is active.
      }
      if (Date.now() >= this.voicePermissionDeadline || this.destroyed) {
        if (this.destroyed) {
          this.voicePermissionAwaitingResult = false;
          this.voicePermissionTimer = -1;
          return;
        }
        this.finishVoicePermissionWait(VOICE_STATE_PERMISSION_DENIED);
        return;
      }
      this.voicePermissionTimer = setTimeout(poll, 500);
    };
    this.voicePermissionTimer = setTimeout(poll, 500);
  }

  private completeVoicePermissionIfGranted(): boolean {
    if (!this.voicePermissionAwaitingResult || !hasMicrophonePermission()) {
      return false;
    }
    this.voiceHoldActive = false;
    this.finishVoicePermissionWait('idle');
    return true;
  }

  private finishVoicePermissionWait(state: string): void {
    this.voicePermissionAwaitingResult = false;
    this.voicePreflight = false;
    this.voiceToolbarTrigger = false;
    this.voiceContinuousPending = false;
    if (this.voicePermissionTimer >= 0) {
      clearTimeout(this.voicePermissionTimer);
      this.voicePermissionTimer = -1;
    }
    if (!this.destroyed) {
      AppStorage.setOrCreate(STORAGE_VOICE_LEVEL, 0);
      AppStorage.setOrCreate(STORAGE_VOICE_STATE, state);
    }
  }

  private launchMicrophonePermissionRequest(): void {
    AppStorage.setOrCreate(STORAGE_VOICE_STATE, '正在请求麦克风权限');
    const want: Want = {
      bundleName: bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).name,
      abilityName: 'EntryAbility',
      parameters: { voiceMicrophoneRequest: true }
    };
    this.waitForMicrophonePermission();
    this.context.startAbility(want).catch(() => {
      this.finishVoicePermissionWait('无法打开麦克风授权页');
    });
  }

  requestVoicePermissionAgain(): void {
    if (this.destroyed || this.voicePermissionTimer >= 0) {
      return;
    }
    if (this.inputClient === null || this.privateInput || this.localTarget !== null) {
      AppStorage.setOrCreate(STORAGE_VOICE_STATE, '当前输入框无法使用语音');
      return;
    }
    if (AppStorage.get<boolean>(STORAGE_SECURITY_FULL) !== true) {
      AppStorage.setOrCreate(STORAGE_VOICE_STATE, 'idle');
      this.voiceHoldActive = false;
      this.voicePhysicalTrigger = false;
      this.voicePreflight = false;
      this.openFullAccessGuide('语音输入');
      return;
    }
    this.voiceSequence++;
    this.voicePreflight = false;
    this.voiceHoldActive = false;
    try {
      this.launchMicrophonePermissionRequest();
    } catch (_error) {
      this.finishVoicePermissionWait('麦克风权限检查失败');
    }
  }

  dismissVoice(): void {
    if (this.voicePermissionAwaitingResult || this.voicePermissionTimer >= 0) {
      this.finishVoicePermissionWait('idle');
    }
    this.cancelVoice();
  }

  startVoice(physicalKeyboard: boolean = false): void {
    AppStorage.setOrCreate(STORAGE_VOICE_LEVEL, 0);
    this.voiceToolbarTrigger = false;
    this.voiceContinuousPending = false;
    if (AppStorage.get<boolean>(STORAGE_SECURITY_FULL) !== true) {
      AppStorage.setOrCreate(STORAGE_VOICE_STATE, 'idle');
      this.voiceHoldActive = false;
      this.voicePhysicalTrigger = false;
      this.voicePreflight = false;
      this.openFullAccessGuide('语音输入');
      return;
    }
    if (this.voicePreflight) {
      this.voiceHoldActive = true;
      return;
    }
    if (this.voicePermissionTimer >= 0) {
      AppStorage.setOrCreate(STORAGE_VOICE_STATE, '正在等待麦克风授权');
      return;
    }
    if (this.voice !== null || this.inputClient === null || this.privateInput ||
      this.localTarget !== null) {
      AppStorage.setOrCreate(STORAGE_VOICE_STATE, '当前输入框无法使用语音');
      return;
    }
    this.voiceHoldActive = true;
    this.voicePhysicalTrigger = physicalKeyboard;
    const sequence = ++this.voiceSequence;
    try {
      if (!hasMicrophonePermission()) {
        this.voiceHoldActive = false;
        this.voicePreflight = false;
        this.launchMicrophonePermissionRequest();
        return;
      }
    } catch (_error) {
      this.voiceHoldActive = false;
      AppStorage.setOrCreate(STORAGE_VOICE_STATE, '麦克风权限检查失败');
      return;
    }
    this.voicePreflight = true;
    this.checkVoiceKey(sequence);
  }

  startVoiceFromToolbar(): void {
    this.startVoice();
    if (this.voiceHoldActive && !this.voicePhysicalTrigger) {
      this.voiceToolbarTrigger = true;
    }
  }

  isVoiceToolbarTriggered(): boolean {
    return this.voiceToolbarTrigger;
  }

  startVoiceContinuous(): void {
    this.startVoice();
    if (!this.voiceHoldActive || this.voicePhysicalTrigger) {
      return;
    }
    if (this.voice !== null) {
      AppStorage.setOrCreate(STORAGE_VOICE_CONTINUOUS, true);
      return;
    }
    this.voiceContinuousPending = true;
  }

  setVoiceEngine(engine: string): void {
    if (engine !== 'xiaoyi' && engine !== 'doubao') {
      return;
    }
    if (this.settings.voiceEngine === engine) {
      return;
    }
    if (this.voice !== null) {
      this.cancelVoice();
    }
    const next = cloneSettings(this.settings);
    next.voiceEngine = engine;
    this.applySettings(next);
  }

  private connectVoice(key: string, hotwords: string[], sequence: number): void {
    this.voiceText = '';
    this.voiceExpectedCursor = -1;
    this.voicePreviewLength = 0;
    this.voicePreviewMaxLength = 0;
    this.voicePreviewInEditor = this.settings.voiceLiveOutput && !this.voicePhysicalTrigger;
    this.voiceNewlinePending = false;
    AppStorage.setOrCreate(STORAGE_VOICE_TEXT, '');
    AppStorage.setOrCreate(STORAGE_VOICE_LEVEL, 0);
    if (this.voiceContinuousPending) {
      this.voiceContinuousPending = false;
      AppStorage.setOrCreate(STORAGE_VOICE_CONTINUOUS, true);
    }
    AppStorage.setOrCreate(STORAGE_VOICE_STATE, 'connecting');
    const engine: VoiceEngineName = resolveVoiceEngine(this.settings.voiceEngine, key.length > 0);
    let voice: VoiceAsr | XiaoyiVoiceAsr | null = null;
    const onPreview = (text: string): void => {
      if (voice === null || sequence !== this.voiceSequence) {
        return;
      }
      if (this.voicePreviewInEditor && !this.voiceEditorCursorUnchanged()) {
        this.cancelVoiceAfterEditorChange();
        return;
      }
      const convertedText = this.convertTraditionalLiteral(text);
      this.voiceText = convertedText;
      AppStorage.setOrCreate(STORAGE_VOICE_TEXT, convertedText);
      if (AppStorage.get<string>(STORAGE_VOICE_STATE) !== 'finishing') {
        AppStorage.setOrCreate(STORAGE_VOICE_STATE, 'recording');
      }
      if (this.voicePreviewInEditor) {
        this.updateEditorPreview('', convertedText);
        this.voicePreviewLength = convertedText.length;
        this.voicePreviewMaxLength = Math.max(this.voicePreviewMaxLength, convertedText.length);
      }
    };
    const onComplete = (text: string): void => {
      if (voice === null || sequence !== this.voiceSequence) {
        return;
      }
      if (this.voicePreviewInEditor && !this.voiceEditorCursorUnchanged()) {
        this.cancelVoiceAfterEditorChange();
        return;
      }
      const convertedText = this.convertTraditionalLiteral(text);
      this.voiceText = convertedText;
      this.updateEditorPreview(convertedText, '');
      this.voice = null;
      this.voiceToolbarTrigger = false;
      this.voicePreviewInEditor = false;
      this.voicePhysicalTrigger = false;
      this.voicePreviewLength = 0;
      this.voicePreviewMaxLength = 0;
      this.voiceExpectedCursor = -1;
      const newline = this.voiceNewlinePending;
      this.voiceNewlinePending = false;
      AppStorage.setOrCreate(STORAGE_VOICE_CONTINUOUS, false);
      AppStorage.setOrCreate(STORAGE_VOICE_TEXT, '');
      AppStorage.setOrCreate(STORAGE_VOICE_LEVEL, 0);
      AppStorage.setOrCreate(STORAGE_VOICE_STATE, 'idle');
      if (newline) {
        this.enterNewline();
      }
    };
    const onFailure = (message: string): void => {
      if (voice === null || sequence !== this.voiceSequence) {
        return;
      }
      this.cancelVoice();
      AppStorage.setOrCreate(STORAGE_VOICE_STATE, message);
    };
    const onLevel = (level: number): void => {
      if (voice === null || sequence !== this.voiceSequence) {
        return;
      }
      const state = AppStorage.get<string>(STORAGE_VOICE_STATE);
      if (state === 'finishing' || state === 'idle') {
        AppStorage.setOrCreate(STORAGE_VOICE_LEVEL, 0);
        return;
      }
      AppStorage.setOrCreate(STORAGE_VOICE_LEVEL, level);
      if (state !== 'recording') {
        AppStorage.setOrCreate(STORAGE_VOICE_STATE, 'recording');
      }
    };
    voice = engine === 'xiaoyi'
      ? new XiaoyiVoiceAsr(onPreview, onComplete, onFailure, onLevel)
      : new VoiceAsr(onPreview, onComplete, onFailure, onLevel);
    this.voice = voice;
    if (this.snapshot.raw.length > 0) {
      this.space();
    }
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      if (!this.editorSessionActive(generation) || sequence !== this.voiceSequence || this.voice !== voice) {
        return;
      }
      const cached = this.cachedEditorCursorIndex();
      if (cached >= 0) {
        this.voiceExpectedCursor = cached;
        return;
      }
      const cursor = await this.hostCallWithTimeout<number>(
        () => client.getTextIndexAtCursor(),
        -1,
        'voice getTextIndexAtCursor'
      );
      if (!this.editorSessionActive(generation) || sequence !== this.voiceSequence || this.voice !== voice) {
        return;
      }
      if (cursor >= 0) {
        this.voiceExpectedCursor = Math.max(0, cursor);
      } else {
        this.voiceExpectedCursor = -1;
      }
    });
    const startPromise = engine === 'xiaoyi'
      ? (voice as XiaoyiVoiceAsr).start(hotwords)
      : (voice as VoiceAsr).start(key, hotwords);
    startPromise.catch(() => {
      if (sequence !== this.voiceSequence) {
        return;
      }
      this.cancelVoice();
      AppStorage.setOrCreate(STORAGE_VOICE_STATE, engine === 'xiaoyi'
        ? '小艺语音识别启动失败' : '语音识别连接失败');
    });
  }

  private voiceEditorCursorUnchanged(): boolean {
    if (!this.voicePreviewInEditor || this.voiceExpectedCursor < 0) {
      return true;
    }
    const cursor = this.cachedEditorCursorIndex();
    if (cursor < 0) {
      return true;
    }
    const lower = this.voiceExpectedCursor;
    const upper = lower + Math.max(this.voicePreviewLength, this.voicePreviewMaxLength);
    return cursor >= lower && cursor <= upper;
  }

  private voiceCheckCursorOnContextChange(): void {
    if (this.voice === null || !this.voicePreviewInEditor || this.voiceExpectedCursor < 0) {
      return;
    }
    if (!this.voiceEditorCursorUnchanged()) {
      this.cancelVoiceAfterEditorChange();
      return;
    }
    if (this.cachedEditorCursorIndex() >= 0 || this.inputClient === null) {
      return;
    }
    const client = this.inputClient;
    const generation = this.editorSessionGeneration;
    const sequence = this.voiceSequence;
    this.hostCallWithTimeout<number>(
      () => client.getTextIndexAtCursor(),
      -1,
      'voice cursor read'
    ).then((index: number) => {
      if (this.destroyed || sequence !== this.voiceSequence ||
        generation !== this.editorSessionGeneration || this.voice === null) {
        return;
      }
      const lower = this.voiceExpectedCursor;
      if (lower < 0) {
        return;
      }
      if (index < 0) {
        // 某些编辑框在预览文本更新期间无法读取光标，停止校验以免误取消语音。
        this.voiceExpectedCursor = -1;
        return;
      }
      const cursor = Math.max(0, index);
      const upper = lower + Math.max(this.voicePreviewLength, this.voicePreviewMaxLength);
      if (cursor < lower || cursor > upper) {
        this.cancelVoiceAfterEditorChange();
      }
    });
  }

  keepVoiceRecording(): boolean {
    const state = AppStorage.get<string>(STORAGE_VOICE_STATE);
    if (!this.voiceHoldActive || this.voicePhysicalTrigger || this.voice === null ||
      (state !== 'connecting' && state !== 'recording')) {
      return false;
    }
    this.voiceHoldActive = false;
    AppStorage.setOrCreate(STORAGE_VOICE_CONTINUOUS, true);
    return true;
  }

  stopVoice(newline: boolean = false): void {
    this.voiceHoldActive = false;
    this.voiceToolbarTrigger = false;
    this.voiceContinuousPending = false;
    AppStorage.setOrCreate(STORAGE_VOICE_CONTINUOUS, false);
    AppStorage.setOrCreate(STORAGE_VOICE_LEVEL, 0);
    if (this.voice === null) {
      this.voiceNewlinePending = false;
      return;
    }
    this.voiceNewlinePending = newline;
    AppStorage.setOrCreate(STORAGE_VOICE_STATE, 'finishing');
    this.voice.stop().catch(() => {
      this.cancelVoice();
      AppStorage.setOrCreate(STORAGE_VOICE_STATE, '语音识别结束失败');
    });
  }

  cancelVoice(retainText: boolean = true): void {
    this.voiceSequence++;
    this.voiceHoldActive = false;
    this.voiceToolbarTrigger = false;
    this.voiceContinuousPending = false;
    this.voicePreflight = false;
    this.voiceNewlinePending = false;
    AppStorage.setOrCreate(STORAGE_VOICE_CONTINUOUS, false);
    if (this.altVoiceTimer >= 0) {
      clearTimeout(this.altVoiceTimer);
      this.altVoiceTimer = -1;
    }
    this.altDown = false;
    const voice = this.voice;
    this.voice = null;
    if (voice !== null) {
      voice.cancel();
      if (this.voicePreviewInEditor && this.voiceText.length > 0) {
        this.updateEditorPreview(retainText ? this.voiceText : '', '');
      }
    }
    this.voiceText = '';
    this.voiceExpectedCursor = -1;
    this.voicePreviewLength = 0;
    this.voicePreviewMaxLength = 0;
    this.voicePreviewInEditor = false;
    this.voicePhysicalTrigger = false;
    AppStorage.setOrCreate(STORAGE_VOICE_TEXT, '');
    AppStorage.setOrCreate(STORAGE_VOICE_LEVEL, 0);
    AppStorage.setOrCreate(STORAGE_VOICE_STATE, 'idle');
  }

  private cancelVoiceAfterEditorChange(): void {
    this.voiceSequence++;
    this.voiceNewlinePending = false;
    this.voiceContinuousPending = false;
    AppStorage.setOrCreate(STORAGE_VOICE_CONTINUOUS, false);
    const voice = this.voice;
    this.voice = null;
    voice?.cancel();
    if (this.previewActive && this.inputClient !== null) {
      this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
        if (!this.editorSessionActive(generation)) {
          return;
        }
        this.fireHostCall(() => client.finishTextPreview(), 'finishTextPreview');
      });
    }
    this.previewActive = false;
    this.fallbackPreviewLength = 0;
    this.previewStart = -1;
    this.voiceText = '';
    this.voiceExpectedCursor = -1;
    this.voicePreviewLength = 0;
    this.voicePreviewMaxLength = 0;
    this.voicePreviewInEditor = false;
    this.voicePhysicalTrigger = false;
    AppStorage.setOrCreate(STORAGE_VOICE_TEXT, '');
    AppStorage.setOrCreate(STORAGE_VOICE_LEVEL, 0);
    AppStorage.setOrCreate(STORAGE_VOICE_STATE, 'idle');
  }

  private cancelVoiceWithoutEditor(): void {
    this.voiceSequence++;
    this.voiceNewlinePending = false;
    this.voiceContinuousPending = false;
    AppStorage.setOrCreate(STORAGE_VOICE_CONTINUOUS, false);
    const voice = this.voice;
    this.voice = null;
    voice?.cancel();
    this.previewActive = false;
    this.fallbackPreviewLength = 0;
    this.previewStart = -1;
    this.voiceText = '';
    this.voiceExpectedCursor = -1;
    this.voicePreviewLength = 0;
    this.voicePreviewMaxLength = 0;
    this.voicePreviewInEditor = false;
    this.voicePhysicalTrigger = false;
    AppStorage.setOrCreate(STORAGE_VOICE_TEXT, '');
    AppStorage.setOrCreate(STORAGE_VOICE_LEVEL, 0);
    AppStorage.setOrCreate(STORAGE_VOICE_STATE, 'idle');
  }

  private handlePhysicalKey(event: InputKeyEvent): boolean {
    if (event.key.code === KeyCode.KEYCODE_ALT_LEFT) {
      if (event.action === InputAction.DOWN && this.altDown) {
        // 长按时系统会持续发送 Alt 重复按下事件，不能让这些事件进入编辑框或打断语音。
        return true;
      }
      if (event.action === InputAction.DOWN && !this.altDown && !event.ctrlKey &&
        !event.shiftKey && !event.logoKey) {
        this.altDown = true;
        this.altVoiceTimer = setTimeout(() => {
          this.altVoiceTimer = -1;
          if (this.altDown) {
            this.startVoice(true);
          }
        }, 350);
      } else if (event.action === InputAction.UP || event.action === InputAction.CANCEL) {
        const wasHeld = this.altDown;
        this.altDown = false;
        if (this.altVoiceTimer >= 0) {
          clearTimeout(this.altVoiceTimer);
          this.altVoiceTimer = -1;
        } else if (wasHeld && event.action === InputAction.UP) {
          this.stopVoice();
          return true;
        } else if (wasHeld) {
          this.cancelVoice();
          return true;
        }
      }
    } else if (event.action === InputAction.DOWN && this.altDown) {
      this.altDown = false;
      if (this.altVoiceTimer >= 0) {
        clearTimeout(this.altVoiceTimer);
        this.altVoiceTimer = -1;
      }
      this.cancelVoice();
    }
    if (!this.ready || this.handle <= 0 || this.inputClient === null) {
      return false;
    }
    if (event.action === InputAction.CANCEL) {
      this.editedPhysicalKeys.clear();
      this.cancelComposition();
      return false;
    }
    const down = event.action === InputAction.DOWN;
    if (!down && event.action !== InputAction.UP) {
      return false;
    }
    if (down) {
      this.beginPerformanceRequest('physical-key');
    }
    const vk = this.mapKeyCode(event.key.code);
    if (vk <= 0) {
      return false;
    }
    // Consume the matching release even if the edit emptied the composition.
    if (!down && this.editedPhysicalKeys.delete(event.key.code)) {
      return true;
    }
    if (down && !event.shiftKey && !event.ctrlKey && !event.altKey && !event.logoKey && !event.capsLock &&
      this.editSentenceKey(vk, true)) {
      this.editedPhysicalKeys.add(event.key.code);
      return true;
    }
    const input: NativeKeyInput = {
      vk: vk,
      scan: 0,
      down: down,
      shift: event.shiftKey,
      ctrl: event.ctrlKey,
      alt: event.altKey,
      win: event.logoKey,
      caps: event.capsLock,
      num: event.numLock,
      extended: false
    };
    try {
      const outcome = this.runNativeKey(input);
      if (!outcome.handled && outcome.commit.length === 0 &&
        !outcome.cancelComposition && !outcome.awaitSentenceDecode && !outcome.openAddWord &&
        this.queuedNativeActions.length === 0 && this.activePerformanceRequest === null &&
        !(!down && this.physicalKeyUpChangesSnapshot(vk))) {
        return false;
      }
      const view = this.readSnapshotView();
      if (view.sentenceDecodePending && !outcome.awaitSentenceDecode) {
        this.ensureSentenceDecodedAsync();
      }
      const commit = outcome.handled ? outcome.commit : '';
      this.applyEditorState(commit, view, true);
      return outcome.handled;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'physical key failed: %{public}s', errorText(error as Error));
      return false;
    }
  }

  private physicalKeyUpChangesSnapshot(vk: number): boolean {
    return vk === 16 || vk === 160 || vk === 161 || vk === 222;
  }

  private pressMappedKey(
    vk: number,
    shift: boolean,
    ctrl: boolean,
    alt: boolean,
    fallback: string,
    clearUndo: boolean = true,
    allowQueue: boolean = true
  ): void {
    if (!this.ready || this.handle <= 0 || this.inputClient === null) {
      return;
    }
    if (!shift && !ctrl && !alt && this.editSentenceKey(vk, false)) {
      return;
    }
    if (!allowQueue && this.pendingNativeWork()) {
      this.queuedNativeActions = [];
    }
    if (allowQueue && this.pendingNativeWork()) {
      const action = emptyPendingAction(ACTION_MAPPED);
      action.input = {
        vk: vk,
        down: true,
        shift: shift,
        ctrl: ctrl,
        alt: alt,
        win: false,
        caps: false,
        num: true
      };
      action.text = fallback;
      this.queuedNativeActions.push(action);
      return;
    }
    this.pressMappedKeyNow(vk, shift, ctrl, alt, fallback, clearUndo);
  }

  private pressMappedKeyNow(
    vk: number,
    shift: boolean,
    ctrl: boolean,
    alt: boolean,
    fallback: string,
    clearUndo: boolean
  ): void {
    this.beginPerformanceRequest('mapped-key');
    const requestId = this.activePerformanceRequest?.requestId ?? 0;
    const downInput: NativeKeyInput = {
      vk: vk,
      down: true,
      shift: shift,
      ctrl: ctrl,
      alt: alt,
      win: false,
      caps: false,
      num: true
    };
    const down = this.processKeyNow(downInput);
    if (down.awaitSentenceDecode) {
      const action = emptyPendingAction(ACTION_MAPPED);
      action.input = downInput;
      action.text = fallback;
      this.queuedNativeActions.push(action);
      this.ensureSentenceDecodedAsync();
      return;
    }
    const upInput: NativeKeyInput = {
      vk: vk,
      down: false,
      shift: shift,
      ctrl: ctrl,
      alt: alt,
      win: false,
      caps: false,
      num: true
    };
    const up = this.processKeyNow(upInput);
    const combined = mergeOutcome(down, up);
    if (combined.awaitSentenceDecode) {
      const action = emptyPendingAction(ACTION_KEY);
      action.input = upInput;
      this.queuedNativeActions.push(action);
      this.ensureSentenceDecodedAsync();
      const view = this.readSnapshotView();
      this.applyEditorState(down.commit, view, true);
      return;
    }
    const changed = combined.handled || combined.commit.length > 0 ||
      combined.cancelComposition || combined.openAddWord;
    if (!changed && this.queuedNativeActions.length === 0 && this.activePerformanceRequest === null) {
      if (this.snapshot.sentenceDecodePending) {
        this.ensureSentenceDecodedAsync();
      }
      this.applyMappedFallback(vk, fallback, requestId);
      return;
    }
    const view = this.readSnapshotView();
    if (view.sentenceDecodePending) {
      this.ensureSentenceDecodedAsync();
    }
    if (combined.handled) {
      this.applyEditorState(combined.commit, view, true);
      return;
    }
    this.applyEditorState('', view, true);
    this.applyMappedFallback(vk, fallback, requestId);
  }

  private applyMappedFallback(vk: number, fallback: string, requestId: number = 0): void {
    if (vk === 8) {
      if (this.localTarget !== null) {
        this.localTarget.deleteBackward(1);
      } else {
        this.deleteBackwardFallback(requestId);
      }
    } else if (vk === 13) {
      if (this.localTarget !== null) {
        this.localTarget.submit();
      } else {
        this.sendEnterFunction();
      }
    } else if (fallback.length > 0) {
      this.insertTextDirect(fallback);
    }
  }

  private deleteBackwardFallback(requestId: number): void {
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      if (!this.editorSessionActive(generation)) {
        return;
      }
      const operationStart = this.performanceStageStart();
      const cursorBefore = this.cachedEditorCursorIndex();
      if (cursorBefore > 0) {
        const removed = this.mirrorDeleteText(cursorBefore, 1, true);
        const deletedText = this.restorableMirrorText(removed);
        const cursorAfter = Math.max(0, cursorBefore - 1);
        if (deletedText.length > 0) {
          if (this.deleteRunActive) {
            this.activeDeleteRunText = deletedText + this.activeDeleteRunText;
          } else {
            this.rememberDeletedText(deletedText, cursorAfter);
          }
        }
        this.selectionBegin = cursorAfter;
        this.selectionEnd = cursorAfter;
      } else if (cursorBefore === 0) {
        this.selectionBegin = 0;
        this.selectionEnd = 0;
      } else {
        this.selectionBegin = -1;
        this.selectionEnd = -1;
      }
      const deleteStart = this.performanceStageStart();
      this.fireHostCall(() => client.deleteForward(1), 'deleteForward');
      if (!this.editorSessionActive(generation)) {
        return;
      }
      this.logPerformanceStage('backspace-delete', deleteStart, requestId);
      this.logPerformanceStage('backspace-total', operationStart, requestId);
    });
  }

  private sendEnterFunction(
    enterKeyType: number = this.editorAttribute !== null
      ? this.editorAttribute.enterKeyType
      : inputMethodEngine.ENTER_KEY_TYPE_NEWLINE
  ): void {
    if (this.inputClient === null) {
      return;
    }
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      if (!this.editorSessionActive(generation)) {
        return;
      }
      this.fireHostCall(() => client.sendKeyFunction(enterKeyType), 'sendKeyFunction');
    });
  }

  private insertTextDirect(text: string): void {
    if (text.length === 0) {
      return;
    }
    if (this.localTarget !== null) {
      this.localTarget.insert(text);
      return;
    }
    if (this.inputClient === null) {
      return;
    }
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      if (!this.editorSessionActive(generation)) {
        return;
      }
      const position = this.localEditorCursorPosition();
      this.fireHostCall(() => client.insertText(text), 'insertText');
      this.recordInsertedText(text, position);
    });
  }

  private rememberDeletedText(text: string, position: number): void {
    if (text.length === 0) {
      return;
    }
    this.pushUndo({ kind: 'delete', text: text, position: Math.max(0, position), replacement: '' });
  }

  private recordInsertedText(text: string, position: number): void {
    if (text.length === 0 || this.inputClient === null || this.localTarget !== null) {
      return;
    }
    this.mirrorInsertText(position, text);
    this.pushUndo({ kind: 'insert', text: text, position: Math.max(0, position), replacement: '' });
    this.selectionBegin = position + text.length;
    this.selectionEnd = position + text.length;
  }

  private pushUndo(entry: UndoEntry): void {
    if (entry.text.length === 0 && entry.replacement.length === 0) {
      return;
    }
    this.redoHistory = [];
    this.appendUndo(entry);
  }

  private appendUndo(entry: UndoEntry): void {
    this.undoHistory.push(entry);
    let totalChars = 0;
    for (let index = 0; index < this.undoHistory.length; index++) {
      totalChars += this.undoHistory[index].text.length + this.undoHistory[index].replacement.length;
    }
    while (this.undoHistory.length > UNDO_MAX_ENTRIES || totalChars > UNDO_MAX_CHARS) {
      const removed = this.undoHistory.shift();
      if (removed === undefined) {
        break;
      }
      totalChars -= removed.text.length + removed.replacement.length;
    }
  }

  private runNativeKey(input: NativeKeyInput): NativeKeyOutcome {
    if (this.queuedNativeActions.length > 0) {
      const action = emptyPendingAction(ACTION_KEY);
      action.input = input;
      this.queuedNativeActions.push(action);
      return queuedOutcome();
    }
    try {
      const result = this.processKeyNow(input);
      if (result.awaitSentenceDecode) {
        const action = emptyPendingAction(ACTION_KEY);
        action.input = input;
        this.queuedNativeActions.push(action);
        this.ensureSentenceDecodedAsync();
        return queuedOutcome();
      }
      return result;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'process key failed: %{public}s', errorText(error as Error));
      return emptyOutcome();
    }
  }

  private processKeyNow(input: NativeKeyInput): NativeKeyOutcome {
    try {
      return processKey(this.handle, input);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'process key failed: %{public}s', errorText(error as Error));
      return emptyOutcome();
    }
  }

  private ensureSentenceDecodedAsync(): number {
    if (this.handle <= 0) {
      return 0;
    }
    try {
      const sequence = nativeRequestSentenceDecode(this.handle);
      if (sequence > 0) {
        this.latestDecodeRequestSequence = sequence;
        this.decodeEditorGeneration = this.editorSessionGeneration;
      }
      return sequence;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'request sentence decode failed: %{public}s', errorText(error as Error));
    }
    return 0;
  }

  private pendingNativeWork(): boolean {
    return this.queuedNativeActions.length > 0 || this.snapshot.sentenceDecodePending;
  }

  private sentenceDecodePending(): boolean {
    if (this.handle <= 0) {
      return false;
    }
    try {
      return nativeSentenceDecodePending(this.handle);
    } catch (_error) {
      return false;
    }
  }

  private candidateCommitAt(index: number): string {
    if (index < 0 || index >= this.snapshot.candidates.length) {
      return '';
    }
    return this.snapshot.candidates[index].commit;
  }

  private candidateCommitAtAbsolute(nativeIndex: number): string {
    if (nativeIndex < 0 || nativeIndex >= this.snapshot.allCandidates.length) {
      return '';
    }
    return this.snapshot.allCandidates[nativeIndex].commit;
  }

  private selectCandidateNow(
    nativeIndex: number,
    version: number,
    expectedCommit: string
  ): NativeKeyOutcome {
    const outcome = nativeSelectCandidateChecked(
      this.handle, nativeIndex, version, expectedCommit);
    this.ensureSentenceDecodedAsync();
    return outcome;
  }

  private attachDecodeListener(): void {
    if (this.handle <= 0 || this.decodeListenerHandle === this.handle) {
      return;
    }
    if (this.decodeListenerHandle > 0) {
      setSentenceDecodeListener(this.decodeListenerHandle, null);
      this.decodeListenerHandle = 0;
    }
    try {
      const handle = this.handle;
      this.latestDecodeRequestSequence = 0;
      setSentenceDecodeListener(handle, (sequence: number, applied: boolean) => {
        if (this.handle === handle) {
          this.handleSentenceDecodeCompletion(sequence, applied);
        }
      });
      this.decodeListenerHandle = this.handle;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'attach decode listener failed: %{public}s', errorText(error as Error));
    }
  }

  private detachDecodeListener(): void {
    if (this.decodeListenerHandle <= 0) {
      return;
    }
    try {
      setSentenceDecodeListener(this.decodeListenerHandle, null);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'detach decode listener failed: %{public}s', errorText(error as Error));
    }
    this.decodeListenerHandle = 0;
  }

  private handleSentenceDecodeCompletion(sequence: number, applied: boolean): void {
    if (this.destroyed || this.handle <= 0 || this.inputClient === null ||
      sequence !== this.latestDecodeRequestSequence || this.decodeEditorGeneration !== this.editorSessionGeneration) {
      return;
    }
    const hadQueuedInputs = this.queuedNativeActions.length > 0;
    let queuedOutcomeTotal = emptyOutcome();
    try {
      let completedSequence = applied ? sequence : -1;
      queuedOutcomeTotal = this.flushNativeActions();
      if (this.queuedNativeActions.length === 0) {
        if (!applied && sequence === this.latestDecodeRequestSequence && nativeSentenceDecodePending(this.handle)) {
          const decodeStart = this.performanceStageStart();
          this.traceSentenceEvent('sync_start');
          try {
            if (decodeSentence(this.handle)) {
              completedSequence = 0;
            }
          } finally {
            this.logPerformanceStage('sync-decode-fallback', decodeStart);
            this.traceSentenceEvent('sync_end', decodeStart);
          }
        }
        // Drain explicit selections first. Native verifies the exact ticket
        // before advancing the prefix, including for the synchronous fallback.
        if (completedSequence >= 0 && !hadQueuedInputs && this.settings.autoCommit) {
          queuedOutcomeTotal.commit = takeSentenceAutoCommit(this.handle, completedSequence, this.compositionCursor);
        }
        this.ensureSentenceDecodedAsync();
      }
      const trace = this.settings.performanceDiagnostics && !this.privateInput && applied;
      const snapshotStart = trace ? performanceNanos() : 0;
      const view = this.readSnapshotView();
      if (trace) {
        const snapshotTime = elapsedMicros(snapshotStart);
        try {
          const detail = takeSentenceTrace(this.handle, sequence);
          if (detail.length > 0) {
            hilog.info(DOMAIN, 'TigerSentence', '%{public}s', detail + ' snapshot=' + snapshotTime);
            this.tracePublishSequence = sequence;
            this.tracePublishVersion = view.version;
            this.tracePublishStart = performanceNanos();
          }
        } catch (_error) {
          // Diagnostics must never interrupt delivery of an approved prefix.
          this.tracePublishStart = 0;
        }
      }
      if (hadQueuedInputs || queuedOutcomeTotal.commit.length > 0) {
        this.applyEditorState(queuedOutcomeTotal.commit, view, true);
      } else {
        const previewChanged = view.raw !== this.snapshot.raw || view.surface !== this.snapshot.surface;
        this.applyEditorState('', view, previewChanged);
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'decode completion failed: %{public}s', errorText(error as Error));
    }
  }

  private applyQueuedCommit(outcome: NativeKeyOutcome): void {
    if (outcome.commit.length === 0 && !outcome.openAddWord) {
      return;
    }
    const view = this.readSnapshotView();
    this.applyEditorState(outcome.commit, view, true);
    outcome.commit = '';
    outcome.openAddWord = false;
  }

  private flushNativeActions(): NativeKeyOutcome {
    let combined = emptyOutcome();
    while (this.queuedNativeActions.length > 0) {
      const action = this.queuedNativeActions[0];
      if (action.kind === ACTION_KEY) {
        const result = processKey(this.handle, action.input);
        combined = mergeOutcome(combined, result);
        if (result.awaitSentenceDecode) {
          this.ensureSentenceDecodedAsync();
          this.applyQueuedCommit(combined);
          return combined;
        }
        this.queuedNativeActions.shift();
        continue;
      }
      if (action.kind === ACTION_CANDIDATE) {
        const result = this.selectCandidateNow(
          action.index, action.version, action.commit);
        combined = mergeOutcome(combined, result);
        this.queuedNativeActions.shift();
        if (result.awaitSentenceDecode) {
          this.ensureSentenceDecodedAsync();
          this.applyQueuedCommit(combined);
          return combined;
        }
        continue;
      }
      if (action.kind === ACTION_MAPPED) {
        const down = this.processKeyNow(action.input);
        if (down.awaitSentenceDecode) {
          this.ensureSentenceDecodedAsync();
          this.applyQueuedCommit(combined);
          return combined;
        }
        const upInput: NativeKeyInput = {
          vk: action.input.vk,
          down: false,
          shift: action.input.shift,
          ctrl: action.input.ctrl,
          alt: action.input.alt,
          win: action.input.win,
          caps: action.input.caps,
          num: action.input.num
        };
        const up = this.processKeyNow(upInput);
        const mapped = mergeOutcome(down, up);
        combined = mergeOutcome(combined, mapped);
        this.queuedNativeActions.shift();
        if (mapped.awaitSentenceDecode) {
          this.ensureSentenceDecodedAsync();
          this.applyQueuedCommit(combined);
          return combined;
        }
        if (!mapped.handled) {
          this.applyQueuedCommit(combined);
          this.applyMappedFallback(action.input.vk, action.text);
        }
        continue;
      }
      if (this.sentenceDecodePending() && this.ensureSentenceDecodedAsync() > 0) {
        this.applyQueuedCommit(combined);
        return combined;
      }
      this.applyQueuedCommit(combined);
      this.queuedNativeActions.shift();
      if (action.kind === ACTION_SYMBOL) {
        this.insertSymbolNow(action.text);
      } else {
        this.commitLiteralNow(action.text);
      }
    }
    return combined;
  }

  private readSnapshotView(): SnapshotView {
    if (this.handle <= 0) {
      return EMPTY_SNAPSHOT;
    }
    try {
      const traditionalMode = traditionalInputMode(this.traditionalInput);
      const traditionalModeUnchanged = traditionalMode === this.snapshotTraditionalMode;
      this.snapshotTraditionalMode = traditionalMode;
      const data = getSnapshot(this.handle, this.hasActiveCandidatePanel());
      const conversionStart = this.activePerformanceRequest !== null ? performanceNanos() : 0;
      const view = toSnapshotView(data, this.snapshot, traditionalModeUnchanged);
      if (this.activePerformanceRequest !== null) {
        this.activePerformanceRequest.snapshotViewMicros += elapsedMicros(conversionStart);
        this.activePerformanceRequest.snapshotReads++;
      }
      return view;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'getSnapshot failed: %{public}s', errorText(error as Error));
      return this.snapshot;
    }
  }

  private publishSnapshot(view: SnapshotView): void {
    const performance = this.activePerformanceRequest;
    if (performance !== null) {
      this.publishedPerformanceRequest = {
        requestId: performance.requestId,
        source: performance.source,
        startedNanos: performance.startedNanos
      };
      this.activePerformanceRequest = null;
    }
    const publishStart = performance !== null ? performanceNanos() : 0;
    this.compositionCursor = Math.max(0, Math.min(this.compositionCursor, view.raw.length));
    const published: SnapshotView = {
      chinese: view.chinese,
      mode: view.mode,
      raw: view.raw,
      surface: view.surface,
      page: view.page,
      total: view.total,
      selectedCandidate: view.selectedCandidate,
      version: view.version,
      sentenceDecodePending: view.sentenceDecodePending,
      compositionCursor: this.compositionCursor,
      compositionGroups: view.compositionGroups,
      candidates: view.candidates,
      allCandidates: view.allCandidates
    };
    const previous = this.snapshot;
    const unchanged = previous.chinese === published.chinese &&
      previous.mode === published.mode &&
      previous.raw === published.raw &&
      previous.surface === published.surface &&
      previous.page === published.page &&
      previous.total === published.total &&
      previous.selectedCandidate === published.selectedCandidate &&
      previous.version === published.version &&
      previous.sentenceDecodePending === published.sentenceDecodePending &&
      previous.compositionCursor === published.compositionCursor &&
      previous.compositionGroups === published.compositionGroups &&
      previous.candidates === published.candidates &&
      previous.allCandidates === published.allCandidates;
    if (!unchanged) {
      this.snapshot = published;
      AppStorage.setOrCreate(STORAGE_SNAPSHOT, published);
      if (previous.chinese !== published.chinese) {
        AppStorage.setOrCreate(STORAGE_CHINESE, published.chinese);
      }
    } else if (performance !== null) {
      this.publishedPerformanceRequest = null;
    }
    if (performance !== null) {
      this.logPerformanceMetrics(performance, elapsedMicros(publishStart), published);
    }
    if (!unchanged && this.hasPhysicalKeyboard) {
      this.updateCandidateVisibility();
      this.ensureFloatingToolbarVisible(false);
    }
  }

  private logPerformanceMetrics(
    request: ActivePerformanceRequest,
    publishMicros: number,
    view: SnapshotView
  ): void {
    try {
      const metrics: NativePerformanceMetrics = getPerformanceMetrics(this.handle, request.requestId);
      hilog.info(
        DOMAIN,
        TAG,
        '%{public}s',
        `perf-input request_id=${request.requestId} source=${request.source} layout=${this.keyboardLayout}` +
        ` total_ms=${elapsedMicros(request.startedNanos) / 1000}` +
        ` key_lock_ms=${metrics.keyLockWaitMicros / 1000} engine_ms=${metrics.keyEngineMicros / 1000}` +
        ` key_commit_ms=${metrics.keyCommitMicros / 1000} key_learning_ms=${metrics.keyLearningMicros / 1000}` +
        ` decode_session_lock_ms=${metrics.decodeSessionLockWaitMicros / 1000}` +
        ` decode_lock_ms=${metrics.decodeLockWaitMicros / 1000} decode_request_ms=${metrics.decodeRequestMicros / 1000}` +
        ` decode_learning_ms=${metrics.decodeLearningMicros / 1000} decode_compute_ms=${metrics.decodeComputeMicros / 1000}` +
        ` decoder_lock_ms=${metrics.decoderLockWaitMicros / 1000} decoder_total_ms=${metrics.decoderTotalMicros / 1000}` +
        ` decode_expand_ms=${metrics.decodeExpandMicros / 1000} decode_emit_ms=${metrics.decodeEmitMicros / 1000}` +
        ` decode_apply_ms=${metrics.decodeApplyMicros / 1000} snapshot_engine_ms=${metrics.snapshotEngineMicros / 1000}` +
        ` snapshot_convert_ms=${metrics.snapshotConvertMicros / 1000} snapshot_napi_ms=${metrics.snapshotNapiMicros / 1000}` +
        ` snapshot_traditional_ms=${metrics.snapshotTraditionalMicros / 1000}` +
        ` commit_traditional_ms=${metrics.commitTraditionalMicros / 1000}` +
        ` snapshot_view_ms=${request.snapshotViewMicros / 1000} publish_ms=${publishMicros / 1000}` +
        ` decodes=${metrics.decodeCount} expanded=${metrics.expandedStates} raw_length=${view.raw.length}` +
        ` candidates=${view.candidates.length} all_candidates=${view.allCandidates.length}` +
        ` traditional_cache=${metrics.traditionalCacheHits}/${metrics.traditionalCacheHits + metrics.traditionalCacheMisses}` +
        ` snapshot_reads=${request.snapshotReads}`
      );
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'getPerformanceMetrics failed: %{public}s', errorText(error as Error));
    }
  }

  private performanceStageStart(): number {
    return this.settings.performanceDiagnostics ? performanceNanos() : 0;
  }

  private logPerformanceStage(stage: string, startedNanos: number, requestId: number = 0): void {
    if (startedNanos > 0) {
      hilog.info(
        DOMAIN,
        TAG,
        '%{public}s',
        `perf-stage request_id=${requestId} stage=${stage} elapsed_ms=${elapsedMicros(startedNanos) / 1000}`
      );
    }
  }

  private applyEditorState(
    commit: string,
    view: SnapshotView,
    updateEditor: boolean,
    cursorOverride: number = -1
  ): void {
    const previousRaw = this.snapshot.raw;
    if (view.raw.length === 0) {
      this.compositionCursor = 0;
    } else if (cursorOverride >= 0) {
      this.compositionCursor = Math.max(0, Math.min(cursorOverride, view.raw.length));
    } else if (previousRaw.length === 0 || this.compositionCursor >= previousRaw.length) {
      this.compositionCursor = view.raw.length;
    } else if (commit.length > 0 && view.mode === 5 && previousRaw.endsWith(view.raw)) {
      // The committed prefix disappeared to the left of the editing caret.
      this.compositionCursor = Math.max(0, this.compositionCursor - (previousRaw.length - view.raw.length));
    } else {
      this.compositionCursor = Math.min(this.compositionCursor, view.raw.length);
    }
    const nextPreview = this.settings.embedCode && view.raw.length > 0
      ? (view.surface.length > 0 ? view.surface : view.raw)
      : '';
    if (updateEditor) {
      this.updateEditorPreview(commit, nextPreview);
    }
    this.publishSnapshot(view);
  }

  private updateEditorPreview(commit: string, nextPreview: string): void {
    if (this.localTarget !== null) {
      if (commit.length > 0) {
        this.localTarget.insert(commit);
      }
      this.previewActive = false;
      this.fallbackPreviewLength = 0;
      this.previewStart = -1;
      return;
    }
    if (this.inputClient === null) {
      this.previewActive = false;
      this.fallbackPreviewLength = 0;
      this.previewStart = -1;
      return;
    }
    if (commit.length === 0 && nextPreview.length === 0 &&
      !this.previewActive && this.fallbackPreviewLength === 0) {
      return;
    }
    const requestId = this.activePerformanceRequest?.requestId ?? 0;
    this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, generation: number) => {
      if (!this.editorSessionActive(generation)) {
        return;
      }
      if (commit.length === 0 && nextPreview.length === 0 &&
        !this.previewActive && this.fallbackPreviewLength === 0) {
        return;
      }
      const editorStart = this.performanceStageStart();
      try {
        if (this.previewSupported) {
          await this.updatePreviewText(client, generation, commit, nextPreview);
        } else {
          await this.updateFallbackText(client, generation, commit, nextPreview);
        }
      } finally {
        if (this.editorSessionActive(generation)) {
          this.logPerformanceStage('editor-update', editorStart, requestId);
        }
      }
    });
  }

  private async updatePreviewText(
    client: inputMethodEngine.InputClient,
    generation: number,
    commit: string,
    nextPreview: string
  ): Promise<void> {
    if (!this.editorSessionActive(generation)) {
      return;
    }
    if (this.fallbackPreviewLength > 0) {
      const length = this.fallbackPreviewLength;
      this.fireHostCall(() => client.deleteForward(length), 'clear fallback preview');
      this.fallbackPreviewLength = 0;
      const cached = this.cachedEditorCursorIndex();
      if (cached >= 0) {
        this.mirrorDeleteText(cached, length, true);
        const adjusted = Math.max(0, cached - length);
        this.selectionBegin = adjusted;
        this.selectionEnd = adjusted;
      }
    }
    let canFallbackToNewPreview = commit.length === 0 && !this.previewActive;
    let cursor = this.localEditorCursorPosition();
    if (!this.editorSessionActive(generation)) {
      return;
    }
    if (commit.length > 0) {
      if (this.previewActive) {
        const position = this.previewStart >= 0
          ? this.previewStart
          : Math.max(0, cursor - commit.length);
        this.dispatchSetPreviewText(client, generation, commit, '');
        this.fireHostCall(() => client.finishTextPreview(), 'finishTextPreview');
        this.previewActive = false;
        this.previewStart = -1;
        this.recordInsertedText(commit, position);
        cursor = position + commit.length;
      } else {
        const position = cursor;
        this.fireHostCall(() => client.insertText(commit), 'insertText');
        this.recordInsertedText(commit, position);
        cursor = position + commit.length;
      }
      canFallbackToNewPreview = true;
    }
    if (nextPreview.length > 0) {
      if (!this.previewActive) {
        this.previewStart = cursor;
      }
      this.dispatchSetPreviewText(
        client, generation, nextPreview, canFallbackToNewPreview ? nextPreview : '');
      this.previewActive = true;
    } else if (this.previewActive) {
      this.dispatchSetPreviewText(client, generation, '', '');
      this.previewActive = false;
      this.previewStart = -1;
    }
    if (!this.previewActive) {
      this.selectionBegin = cursor;
      this.selectionEnd = cursor;
    }
  }

  private async updateFallbackText(
    client: inputMethodEngine.InputClient,
    generation: number,
    commit: string,
    nextPreview: string
  ): Promise<void> {
    if (!this.editorSessionActive(generation)) {
      return;
    }
    if (this.previewActive) {
      this.dispatchSetPreviewText(client, generation, '', '');
      this.previewActive = false;
      this.previewStart = -1;
    }
    let cursor = this.localEditorCursorPosition();
    if (!this.editorSessionActive(generation)) {
      return;
    }
    if (this.fallbackPreviewLength > 0) {
      const length = this.fallbackPreviewLength;
      this.fireHostCall(() => client.deleteForward(length), 'clear fallback preview');
      this.mirrorDeleteText(cursor, length, true);
      cursor = Math.max(0, cursor - length);
      this.fallbackPreviewLength = 0;
    }
    if (commit.length > 0) {
      this.fireHostCall(() => client.insertText(commit), 'insertText');
      this.recordInsertedText(commit, cursor);
      cursor += commit.length;
    }
    if (nextPreview.length > 0 && !this.privateInput) {
      this.fireHostCall(() => client.insertText(nextPreview), 'insert preview');
      this.mirrorInsertText(cursor, nextPreview);
      this.fallbackPreviewLength = nextPreview.length;
      cursor += nextPreview.length;
    }
    this.selectionBegin = cursor;
    this.selectionEnd = cursor;
  }

  private dispatchSetPreviewText(
    client: inputMethodEngine.InputClient,
    generation: number,
    text: string,
    fallbackPreview: string
  ): void {
    try {
      client.setPreviewText(text, { start: -1, end: -1 }).catch((error: Error) => {
        this.handlePreviewHostError(generation, error, fallbackPreview);
      });
    } catch (error) {
      this.handlePreviewHostError(generation, error as Error, fallbackPreview);
    }
  }

  private handlePreviewHostError(generation: number, error: Error, fallbackPreview: string): void {
    if (!this.editorSessionActive(generation)) {
      return;
    }
    const previewUnsupported = (error as BusinessError).code === 12800011;
    hilog.warn(DOMAIN, TAG, 'editor preview update failed: %{public}s', errorText(error));
    if (previewUnsupported) {
      this.previewSupported = false;
    }
    this.previewActive = false;
    this.previewStart = -1;
    if (previewUnsupported && fallbackPreview.length > 0 && this.inputClient !== null) {
      this.enqueueEditorOperation(async (client: inputMethodEngine.InputClient, activeGeneration: number) => {
        if (activeGeneration !== generation) {
          return;
        }
        await this.updateFallbackText(client, activeGeneration, '', fallbackPreview);
      });
    }
  }

  private refreshStatus(): void {
    if (this.handle <= 0) {
      return;
    }
    try {
      const status: NativeSessionStatus = getStatus(this.handle);
      const view: StatusView = {
        dictionaryLoaded: status.dictionaryLoaded,
        sentenceLoaded: status.sentenceLoaded,
        modelLoaded: status.modelLoaded,
        modelBytes: status.modelBytes,
        modelError: status.modelError,
        sentenceError: status.sentenceError,
        learningCount: status.learningCount
      };
      const previous = this.statusView;
      if (previous.dictionaryLoaded === view.dictionaryLoaded &&
        previous.sentenceLoaded === view.sentenceLoaded &&
        previous.modelLoaded === view.modelLoaded &&
        previous.modelBytes === view.modelBytes &&
        previous.modelError === view.modelError &&
        previous.sentenceError === view.sentenceError &&
        previous.learningCount === view.learningCount) {
        return;
      }
      this.statusView = view;
      AppStorage.setOrCreate(STORAGE_STATUS, view);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'getStatus failed: %{public}s', errorText(error as Error));
    }
  }

  private async initializePanel(): Promise<void> {
    if (this.panel !== null || this.panelInitializing) {
      return;
    }
    this.panelInitializing = true;
    try {
      const panelFlag = inputMethodEngine.PanelFlag.FLG_FIXED;
      const info: inputMethodEngine.PanelInfo = {
        type: inputMethodEngine.PanelType.SOFT_KEYBOARD,
        flag: panelFlag
      };
      const panel = await inputMethodEngine.getInputMethodAbility().createPanel(this.context, info);
      if (this.destroyed || this.panel !== null) {
        try {
          inputMethodEngine.getInputMethodAbility().destroyPanel(panel);
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'destroy late panel failed: %{public}s', errorText(error as Error));
        }
        return;
      }
      await panel.setUiContent('pages/ImePanel');
      if (this.destroyed || this.panel !== null) {
        try {
          inputMethodEngine.getInputMethodAbility().destroyPanel(panel);
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'destroy late panel failed: %{public}s', errorText(error as Error));
        }
        return;
      }
      this.panel = panel;
      this.panelSized = false;
      this.panelFlag = panelFlag;
      this.invalidateCandidatePanelGeometry();
      try {
        panel.on('hide', this.onPanelHide);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'panel hide listener register failed: %{public}s', errorText(error as Error));
      }
      try {
        panel.on('show', this.onPanelShow);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'panel show listener register failed: %{public}s', errorText(error as Error));
      }
      try {
        panel.on('sizeChange', this.onPanelSizeChange);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'panel size change listener register failed: %{public}s',
          errorText(error as Error));
      }
      await this.applyPanelLayout(this.temporarySoftKeyboard);
    } finally {
      this.panelInitializing = false;
    }
  }

  private async applyPanelLayout(showFixedPanel: boolean = false): Promise<void> {
    if (this.panel === null) {
      return;
    }
    if (this.isManagementView()) {
      if (this.hasActiveCandidatePanel()) {
        await this.showPcManagementPanel();
      } else {
        await this.showFixedKeyboardPanel(showFixedPanel);
      }
    } else if (this.hasActiveCandidatePanel()) {
      await this.showPcCandidatePanel();
    } else {
      await this.showFixedKeyboardPanel(showFixedPanel);
    }
  }

  private hasActiveCandidatePanel(): boolean {
    return this.hasPhysicalKeyboard && !this.temporarySoftKeyboard;
  }

  private effectiveCharsetCommonOnly(): boolean {
    return this.tempCharsetOverride !== null ? this.tempCharsetOverride : this.settings.commonCharsetOnly;
  }

  toggleTempCharset(): void {
    if (this.tempCharsetOverride === null) {
      this.tempCharsetOverride = !this.settings.commonCharsetOnly;
    } else {
      this.tempCharsetOverride = !this.tempCharsetOverride;
    }
    this.publishTempCharset();
    this.applyNativeSettings();
    this.refreshSnapshotScope();
  }

  private publishTempCharset(): void {
    AppStorage.setOrCreate(STORAGE_TEMP_CHARSET, this.effectiveCharsetCommonOnly());
  }

  private clearTempCharset(): void {
    if (this.tempCharsetOverride === null) {
      return;
    }
    this.tempCharsetOverride = null;
    this.publishTempCharset();
    this.applyNativeSettings();
    this.refreshSnapshotScope();
  }

  private setTemporarySoftKeyboard(value: boolean): void {
    if (this.temporarySoftKeyboard === value) {
      return;
    }
    this.temporarySoftKeyboard = value;
    AppStorage.setOrCreate(STORAGE_TEMPORARY_SOFT_KEYBOARD, value);
    this.refreshSnapshotScope();
  }

  private refreshSnapshotScope(): void {
    if (this.destroyed || !this.ready || this.handle <= 0) {
      return;
    }
    const view = this.readSnapshotView();
    this.publishSnapshot(view);
    if (view.sentenceDecodePending) {
      this.ensureSentenceDecodedAsync();
    }
  }

  private isPhysicalKeyboard(deviceId: number, device: inputDevice.InputDeviceData): boolean {
    const virtual = deviceInfo.sdkApiVersion >= 23 && device.isVirtual === true;
    if (!device.sources.includes('keyboard') || virtual) {
      return false;
    }
    const name = device.name.toLowerCase();
    if (name.includes('virtual') || name.includes('模拟')) {
      return false;
    }
    try {
      const keyboardType = inputDevice.getKeyboardTypeSync(deviceId);
      if (keyboardType === inputDevice.KeyboardType.ALPHABETIC_KEYBOARD) {
        return true;
      }
      if (keyboardType === inputDevice.KeyboardType.DIGITAL_KEYBOARD ||
        keyboardType === inputDevice.KeyboardType.HANDWRITING_PEN ||
        keyboardType === inputDevice.KeyboardType.REMOTE_CONTROL) {
        return false;
      }
      const supported = inputDevice.supportKeysSync(deviceId, [KeyCode.KEYCODE_A, KeyCode.KEYCODE_SPACE]);
      return supported.length === 2 && supported[0] && supported[1];
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'query keyboard type failed: %{public}s', errorText(error as Error));
      return false;
    }
  }

  private async refreshPhysicalKeyboardState(): Promise<void> {
    const sequence = ++this.inputDeviceRefreshSequence;
    try {
      const deviceIds = await inputDevice.getDeviceList();
      let hasKeyboard = false;
      for (let index = 0; index < deviceIds.length; index++) {
        try {
          const device = inputDevice.getDeviceInfoSync(deviceIds[index]);
          if (this.isPhysicalKeyboard(deviceIds[index], device)) {
            hasKeyboard = true;
            break;
          }
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'getDeviceInfoSync failed: %{public}s', errorText(error as Error));
        }
      }
      if (this.destroyed || sequence !== this.inputDeviceRefreshSequence) {
        return;
      }
      this.applyPhysicalKeyboardState(hasKeyboard);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'getDeviceList failed: %{public}s', errorText(error as Error));
    }
  }

  private applyPhysicalKeyboardState(hasKeyboard: boolean): void {
    if (this.hasPhysicalKeyboard === hasKeyboard) {
      return;
    }
    this.hasPhysicalKeyboard = hasKeyboard;
    AppStorage.setOrCreate(STORAGE_HAS_PHYSICAL_KEYBOARD, hasKeyboard);
    const wasTemporary = this.temporarySoftKeyboard;
    this.setTemporarySoftKeyboard(false);
    if (!wasTemporary) {
      this.refreshSnapshotScope();
    }
    hilog.info(DOMAIN, TAG, 'physical keyboard state: %{public}s', hasKeyboard ? 'true' : 'false');
    if (this.isManagementView()) {
      if (this.panel !== null) {
        this.applyPanelLayout(false).catch((error: Error) => {
          hilog.warn(DOMAIN, TAG, 'apply physical keyboard layout failed: %{public}s', errorText(error));
        });
      }
      return;
    }
    const nextView = this.basePanelView();
    if (this.panelView !== nextView) {
      this.setPanelView(nextView);
    } else if (this.panel !== null) {
      this.applyPanelLayout(false).catch((error: Error) => {
        hilog.warn(DOMAIN, TAG, 'apply physical keyboard layout failed: %{public}s', errorText(error));
      });
    }
  }

  private isManagementView(): boolean {
    return this.panelView === 'settings' || this.panelView === 'model' ||
      this.panelView === 'learning' || this.panelView === 'fullAccessGuide' ||
      this.isSettingsGroupView(this.panelView);
  }

  private resolveImmersiveMode(): inputMethodEngine.ImmersiveMode {
    const expected = this.editorAttribute?.immersiveMode ?? inputMethodEngine.ImmersiveMode.NONE_IMMERSIVE;
    if (expected === inputMethodEngine.ImmersiveMode.LIGHT_IMMERSIVE) {
      return inputMethodEngine.ImmersiveMode.LIGHT_IMMERSIVE;
    }
    if (expected === inputMethodEngine.ImmersiveMode.DARK_IMMERSIVE) {
      return inputMethodEngine.ImmersiveMode.DARK_IMMERSIVE;
    }
    if (expected === inputMethodEngine.ImmersiveMode.IMMERSIVE) {
      return this.darkKeyboard
        ? inputMethodEngine.ImmersiveMode.DARK_IMMERSIVE
        : inputMethodEngine.ImmersiveMode.LIGHT_IMMERSIVE;
    }
    return inputMethodEngine.ImmersiveMode.NONE_IMMERSIVE;
  }

  private keyboardImmersiveActive(): boolean {
    const mode = this.resolveImmersiveMode();
    return mode === inputMethodEngine.ImmersiveMode.LIGHT_IMMERSIVE ||
      mode === inputMethodEngine.ImmersiveMode.DARK_IMMERSIVE;
  }

  keyboardDarkActive(): boolean {
    const mode = this.resolveImmersiveMode();
    if (mode === inputMethodEngine.ImmersiveMode.DARK_IMMERSIVE) {
      return true;
    }
    if (mode === inputMethodEngine.ImmersiveMode.LIGHT_IMMERSIVE) {
      return false;
    }
    return this.darkKeyboard;
  }

  private publishKeyboardImmersive(): void {
    AppStorage.setOrCreate(STORAGE_KEYBOARD_IMMERSIVE, this.keyboardImmersiveActive());
    AppStorage.setOrCreate(STORAGE_KEYBOARD_DARK, this.keyboardDarkActive());
  }

  private resolveColor(resId: number, dark: boolean): number {
    const manager = this.context.resourceManager;
    const config = manager.getOverrideConfiguration();
    config.colorMode = dark ? resourceManager.ColorMode.DARK : resourceManager.ColorMode.LIGHT;
    return manager.getOverrideResourceManager(config).getColorSync(resId);
  }

  private applySystemPanelAppearance(): void {
    const panel = this.panel;
    if (panel === null || !this.panelSized || this.panelFlag !== inputMethodEngine.PanelFlag.FLG_FIXED) {
      return;
    }
    this.publishKeyboardImmersive();
    const mode = this.resolveImmersiveMode();
    try {
      panel.setImmersiveMode(mode);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'set keyboard immersive mode failed: %{public}s', errorText(error as Error));
    }
    if (deviceInfo.sdkApiVersion >= 20) {
      try {
        const screen = display.getDefaultDisplaySync();
        const shortEdge = Math.min(screen.width, screen.height);
        const gradientHeight = mode === inputMethodEngine.ImmersiveMode.NONE_IMMERSIVE || shortEdge <= 0
          ? 0
          : Math.floor(shortEdge * IMMERSIVE_GRADIENT_SCREEN_RATIO);
        panel.setImmersiveEffect({
          gradientHeight: gradientHeight,
          gradientMode: gradientHeight > 0
            ? inputMethodEngine.GradientMode.LINEAR_GRADIENT
            : inputMethodEngine.GradientMode.NONE
        });
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'set keyboard immersive effect failed: %{public}s', errorText(error as Error));
      }
    }
    if (deviceInfo.sdkApiVersion >= 22) {
      try {
        const fill = this.resolveColor($r('app.color.text_secondary').id, this.keyboardDarkActive());
        // The second argument styles the system function key's pressed state.
        panel.setSystemPanelButtonColor(
          `#${(fill & 0xFFFFFF).toString(16).padStart(6, '0')}`,
          undefined
        ).catch((error: Error) => {
          hilog.warn(DOMAIN, TAG, 'set system panel colors failed: %{public}s', errorText(error));
        });
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'set system panel colors failed: %{public}s', errorText(error as Error));
      }
    }
  }

  private async applySoftKeyboardLayout(): Promise<void> {
    const panel = this.panel;
    if (panel === null) {
      return;
    }
    const screen = display.getDefaultDisplaySync();
    const density = screen.densityPixels > 0 ? screen.densityPixels : 1;
    const layoutKey = `${screen.id}:${screen.width}:${screen.height}:${screen.rotation}:${density}`;
    if (layoutKey === this.softKeyboardLayoutKey) {
      return;
    }
    this.softKeyboardLayoutKey = layoutKey;
    const landscape = screen.width > screen.height;
    const desiredVp = landscape ? LANDSCAPE_SOFT_KEYBOARD_HEIGHT : PORTRAIT_SOFT_KEYBOARD_HEIGHT;
    const desired = Math.round(desiredVp * density);
    const maximum = Math.floor(screen.height * 0.65);
    const height = Math.max(1, Math.min(desired, maximum));
    if (deviceInfo.sdkApiVersion >= 21) {
      try {
        const insets = await panel.getSystemPanelCurrentInsets(screen.id);
        if (this.panel !== panel || this.softKeyboardLayoutKey !== layoutKey) {
          return;
        }
        const short = Math.min(screen.width, screen.height);
        const long = Math.max(screen.width, screen.height);
        const portraitHeight = Math.min(
          Math.min(Math.round(PORTRAIT_SOFT_KEYBOARD_HEIGHT * density), Math.floor(long * 0.65)) + insets.bottom,
          Math.floor(long * 0.7));
        const landscapeHeight = Math.min(
          Math.min(Math.round(LANDSCAPE_SOFT_KEYBOARD_HEIGHT * density), Math.floor(short * 0.65)) + insets.bottom,
          Math.floor(short * 0.7));
        // Include the system inset in the window, then reserve it in ArkUI for the system controls.
        const panelRect: inputMethodEngine.EnhancedPanelRect = {
          fullScreenMode: false,
          portraitRect: { left: 0, top: long - portraitHeight, width: short, height: portraitHeight },
          landscapeRect: { left: 0, top: short - landscapeHeight, width: long, height: landscapeHeight },
          portraitAvoidY: 0,
          landscapeAvoidY: 0,
          portraitInputRegion: [{
            left: 0,
            top: 0,
            width: short,
            height: Math.max(1, portraitHeight - insets.bottom)
          }],
          landscapeInputRegion: [{
            left: 0,
            top: 0,
            width: long,
            height: Math.max(1, landscapeHeight - insets.bottom)
          }]
        };
        if (deviceInfo.sdkApiVersion >= 26) {
          await panel.updatePanelRect(inputMethodEngine.PanelFlag.FLG_FIXED, panelRect);
        } else {
          panel.adjustPanelRect(inputMethodEngine.PanelFlag.FLG_FIXED, panelRect);
        }
        if (this.panel !== panel || this.softKeyboardLayoutKey !== layoutKey) {
          return;
        }
        this.panelSized = true;
        const keyboardInsets: KeyboardPanelInsets = {
          extended: true,
          left: insets.left / density,
          right: insets.right / density,
          bottom: insets.bottom / density
        };
        this.publishKeyboardInsets(keyboardInsets);
        this.applySystemPanelAppearance();
        return;
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'extend keyboard panel failed: %{public}s', errorText(error as Error));
      }
    }
    if (this.panel !== panel || this.softKeyboardLayoutKey !== layoutKey) {
      return;
    }
    this.publishKeyboardInsets(EMPTY_KEYBOARD_INSETS);
    try {
      await panel.resize(screen.width, height);
    } catch (error) {
      if (this.softKeyboardLayoutKey === layoutKey) {
        this.softKeyboardLayoutKey = '';
      }
      throw error as Error;
    }
    this.panelSized = true;
    this.applySystemPanelAppearance();
  }

  private publishKeyboardInsets(insets: KeyboardPanelInsets): void {
    const current = AppStorage.get<KeyboardPanelInsets>(STORAGE_KEYBOARD_INSETS);
    if (current !== undefined &&
      current.extended === insets.extended &&
      current.left === insets.left &&
      current.right === insets.right &&
      current.bottom === insets.bottom) {
      return;
    }
    AppStorage.setOrCreate(STORAGE_KEYBOARD_INSETS, insets);
  }

  private async refreshSystemPanelInsets(): Promise<void> {
    const panel = this.panel;
    if (panel === null || this.destroyed || deviceInfo.sdkApiVersion < 21 ||
      this.panelFlag !== inputMethodEngine.PanelFlag.FLG_FIXED) {
      return;
    }
    const sequence = ++this.systemPanelInsetsSequence;
    try {
      const screen = display.getDefaultDisplaySync();
      const density = screen.densityPixels > 0 ? screen.densityPixels : 1;
      const insets = await panel.getSystemPanelCurrentInsets(screen.id);
      if (sequence !== this.systemPanelInsetsSequence || this.destroyed || this.panel !== panel ||
        this.panelFlag !== inputMethodEngine.PanelFlag.FLG_FIXED) {
        return;
      }
      this.publishKeyboardInsets({
        extended: true,
        left: insets.left / density,
        right: insets.right / density,
        bottom: insets.bottom / density
      });
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'refresh system panel insets failed: %{public}s', errorText(error as Error));
    }
  }

  private async showPcCandidatePanel(): Promise<void> {
    if (this.panel === null) {
      return;
    }
    this.invalidateCandidatePanelGeometry();
    this.publishKeyboardInsets(EMPTY_KEYBOARD_INSETS);
    const flagChanged = this.panelFlag !== inputMethodEngine.PanelFlag.FLAG_CANDIDATE;
    if (flagChanged) {
      this.panel.changeFlag(inputMethodEngine.PanelFlag.FLAG_CANDIDATE);
      this.panelFlag = inputMethodEngine.PanelFlag.FLAG_CANDIDATE;
      this.candidateShown = false;
      try {
        await this.panel.hide();
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'reset candidate visibility failed: %{public}s', errorText(error as Error));
      }
    }
    await this.positionCandidatePanel();
    this.updateCandidateVisibility();
    if (!await this.showFloatingToolbarIfNeeded()) {
      this.showSoftKeyboardFallback();
    }
  }

  private positionCandidatePanel(): Promise<void> {
    if (this.panel === null || this.destroyed) {
      return Promise.resolve();
    }
    if (this.candidatePanelPositionTask !== null) {
      this.candidatePanelPositionPending = true;
      return this.candidatePanelPositionTask;
    }
    const task = this.flushCandidatePanelPosition();
    this.candidatePanelPositionTask = task;
    return task;
  }

  private async flushCandidatePanelPosition(): Promise<void> {
    await Promise.resolve();
    try {
      while (!this.destroyed && this.panel !== null) {
        this.candidatePanelPositionPending = false;
        await this.applyCandidatePanelPosition();
        if (!this.candidatePanelPositionPending || this.destroyed || this.panel === null) {
          return;
        }
      }
    } finally {
      this.candidatePanelPositionTask = null;
    }
  }

  private invalidateCandidatePanelGeometry(): void {
    this.candidatePanelGeometryVersion++;
    this.candidatePanelSizeKey = '';
    this.candidatePanelX = -1;
    this.candidatePanelY = -1;
  }

  private async applyCandidatePanelPosition(): Promise<void> {
    const panel = this.panel;
    if (panel === null) {
      return;
    }
    const geometryVersion = this.candidatePanelGeometryVersion;
    const screen = display.getDefaultDisplaySync();
    const density = screen.densityPixels > 0 ? screen.densityPixels : 1;
    const margin = Math.round(8 * density);
    const width = Math.min(Math.round(420 * density), Math.max(1, screen.width - 2 * margin));
    const contentHeight = this.candidatePanelExpanded
      ? FLOATING_CANDIDATE_EXPANDED_HEIGHT
      : FLOATING_CANDIDATE_BAR_HEIGHT;
    const height = Math.min(Math.round(contentHeight * density), Math.floor(screen.height * 0.6));
    const maxX = Math.max(margin, screen.width - width - margin);
    let x = maxX;
    let y = Math.max(margin, screen.height - height - Math.round(132 * density));
    if (this.cursor.valid) {
      const gap = Math.round(10 * density);
      const candidateX = Math.min(Math.max(margin, this.cursor.x), maxX);
      const below = this.cursor.y + this.cursor.height + gap;
      const above = this.cursor.y - height - gap;
      const belowFits = below + height <= screen.height - margin;
      const aboveFits = above >= margin;
      const cursorInLowerHalf = this.cursor.y + this.cursor.height > screen.height * 0.55;
      x = candidateX;
      if (aboveFits && (!belowFits || cursorInLowerHalf)) {
        // Cursor context only exposes the caret line, not the full editor bounds.
        // Prefer above the caret near the bottom so a multi-line input box is not covered.
        y = above;
      } else if (belowFits) {
        y = below;
      } else if (aboveFits) {
        y = above;
      } else {
        y = Math.max(margin, screen.height - height - margin);
      }
    }
    const sizeKey = `${this.panelFlag}:${width}:${height}`;
    if (this.candidatePanelSizeKey !== sizeKey) {
      await panel.resize(width, height);
      if (this.panel !== panel || this.candidatePanelGeometryVersion !== geometryVersion) {
        return;
      }
      this.candidatePanelSizeKey = sizeKey;
    }
    const nextX = Math.round(x);
    const nextY = Math.round(y);
    if (this.candidatePanelX === nextX && this.candidatePanelY === nextY) {
      return;
    }
    await panel.moveTo(nextX, nextY);
    if (this.panel !== panel || this.candidatePanelGeometryVersion !== geometryVersion) {
      return;
    }
    this.candidatePanelX = nextX;
    this.candidatePanelY = nextY;
  }

  private async showPcManagementPanel(): Promise<void> {
    if (this.panel === null) {
      return;
    }
    this.invalidateCandidatePanelGeometry();
    await this.hideFloatingToolbar();
    if (this.panelFlag !== inputMethodEngine.PanelFlag.FLG_FLOATING) {
      this.panel.changeFlag(inputMethodEngine.PanelFlag.FLG_FLOATING);
      this.panelFlag = inputMethodEngine.PanelFlag.FLG_FLOATING;
    }
    const screen = display.getDefaultDisplaySync();
    const density = screen.densityPixels > 0 ? screen.densityPixels : 1;
    const width = Math.min(Math.round(640 * density), screen.width);
    const height = Math.min(Math.round(720 * density), Math.floor(screen.height * 0.86));
    const x = Math.max(0, Math.round((screen.width - width) / 2));
    const y = Math.max(0, Math.round((screen.height - height) / 2));
    await this.panel.resize(width, height);
    await this.panel.moveTo(x, y);
    await this.panel.show();
    this.candidateShown = true;
  }

  private async showFixedKeyboardPanel(showPanel: boolean): Promise<void> {
    const panel = this.panel;
    if (panel === null) {
      return;
    }
    this.invalidateCandidatePanelGeometry();
    await this.hideFloatingToolbar();
    if (this.panelFlag !== inputMethodEngine.PanelFlag.FLG_FIXED) {
      panel.changeFlag(inputMethodEngine.PanelFlag.FLG_FIXED);
      this.panelFlag = inputMethodEngine.PanelFlag.FLG_FIXED;
      this.softKeyboardLayoutKey = '';
      this.candidateShown = false;
    }
    await this.applySoftKeyboardLayout();
    if (showPanel && this.panel === panel) {
      this.candidateShown = false;
      await panel.show();
    }
  }

  private updateCandidateVisibility(): void {
    if (!this.hasActiveCandidatePanel() || this.panelFlag !== inputMethodEngine.PanelFlag.FLAG_CANDIDATE ||
      this.panel === null || this.isManagementView()) {
      return;
    }
    const shouldShow = this.snapshot.raw.length > 0;
    if (!shouldShow && this.candidatePanelExpanded) {
      this.candidatePanelExpanded = false;
      AppStorage.setOrCreate(STORAGE_FLOATING_CANDIDATES_EXPANDED, false);
      this.positionCandidatePanel().catch((error: Error) => {
        hilog.warn(DOMAIN, TAG, 'reset candidate size failed: %{public}s', errorText(error));
      });
    }
    if (shouldShow && !this.candidateShown) {
      this.candidateShown = true;
      this.panel.show().catch((error: Error) => {
        this.candidateShown = false;
        hilog.warn(DOMAIN, TAG, 'candidate show failed: %{public}s', errorText(error));
      });
    } else if (!shouldShow && this.candidateShown) {
      this.candidateShown = false;
      this.panel.hide().catch((error: Error) => {
        hilog.warn(DOMAIN, TAG, 'candidate hide failed: %{public}s', errorText(error));
      });
    }
  }

  private ensureFloatingToolbarVisible(allowSoftKeyboardFallback: boolean = true): void {
    if (this.destroyed) {
      return;
    }
    if (!this.canShowFloatingToolbar()) {
      if (allowSoftKeyboardFallback) {
        this.showSoftKeyboardFallback();
      }
      return;
    }
    if (this.toolbarPanel !== null && this.toolbarShown) {
      this.armFocusWatchdog();
      return;
    }
    this.showFloatingToolbarIfNeeded().then((shown: boolean) => {
      if (!shown && allowSoftKeyboardFallback) {
        this.showSoftKeyboardFallback();
      }
    }).catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'show floating toolbar failed: %{public}s', errorText(error));
      if (allowSoftKeyboardFallback) {
        this.showSoftKeyboardFallback();
      }
    });
  }

  private canShowFloatingToolbar(): boolean {
    if (!this.hasPhysicalKeyboard || this.temporarySoftKeyboard || this.isManagementView()) {
      return false;
    }
    // 物理键盘模式（手机、平板与 2-in-1）下，悬浮工具条仅在输入框聚焦时显示。
    return this.keyboardController !== null;
  }

  private showSoftKeyboardFallback(): void {
    if (this.destroyed || this.is2in1 || !this.hasPhysicalKeyboard ||
      this.temporarySoftKeyboard || this.isManagementView() || this.keyboardController === null) {
      return;
    }
    hilog.info(DOMAIN, TAG, 'floating toolbar unavailable, show fixed soft keyboard');
    this.showSoftKeyboard();
  }

  private ensureToolbarPanel(): Promise<inputMethodEngine.Panel | null> {
    if (this.toolbarPanel !== null) {
      return Promise.resolve(this.toolbarPanel);
    }
    if (this.toolbarPanelTask !== null) {
      return this.toolbarPanelTask;
    }
    const task = this.createToolbarPanel();
    this.toolbarPanelTask = task;
    task.then(() => {
      if (this.toolbarPanelTask === task) {
        this.toolbarPanelTask = null;
      }
    }, () => {
      if (this.toolbarPanelTask === task) {
        this.toolbarPanelTask = null;
      }
    });
    return task;
  }

  private async createToolbarPanel(): Promise<inputMethodEngine.Panel | null> {
    try {
      const info: inputMethodEngine.PanelInfo = {
        type: inputMethodEngine.PanelType.STATUS_BAR
      };
      const panel = await inputMethodEngine.getInputMethodAbility().createPanel(this.context, info);
      if (this.destroyed || this.toolbarPanel !== null) {
        inputMethodEngine.getInputMethodAbility().destroyPanel(panel);
        return this.toolbarPanel;
      }
      await panel.setUiContent('pages/FloatingToolbar');
      if (this.destroyed || this.toolbarPanel !== null) {
        inputMethodEngine.getInputMethodAbility().destroyPanel(panel);
        return this.toolbarPanel;
      }
      this.toolbarPanel = panel;
      try {
        panel.on('hide', this.onToolbarPanelHide);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'toolbar hide listener register failed: %{public}s', errorText(error as Error));
      }
      return panel;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'create floating toolbar panel failed: %{public}s', errorText(error as Error));
      return null;
    }
  }

  private async showFloatingToolbarIfNeeded(): Promise<boolean> {
    if (this.destroyed || !this.canShowFloatingToolbar()) {
      return false;
    }
    const sequence = ++this.toolbarSyncSequence;
    const panel = await this.ensureToolbarPanel();
    if (panel === null) {
      return false;
    }
    if (sequence !== this.toolbarSyncSequence || !this.canShowFloatingToolbar()) {
      return true;
    }
    const screen = display.getDefaultDisplaySync();
    const density = screen.densityPixels > 0 ? screen.densityPixels : 1;
    const width = Math.min(Math.round(this.floatingToolbarWindowWidth() * density), screen.width);
    const height = Math.min(Math.round(FLOATING_TOOLBAR_WINDOW_HEIGHT * density),
      Math.floor(screen.height * 0.7));
    const defaultX = Math.round((screen.width - width) / 2);
    const defaultY = Math.max(0, screen.height - height - Math.round(132 * density));
    const rawX = this.toolbarPositionX < 0 ? defaultX : this.toolbarPositionX;
    const rawY = this.toolbarPositionY < 0 ? defaultY : this.toolbarPositionY;
    const position = this.clampFloatingToolbarPosition(screen, width, height,
      rawX, rawY);
    const layoutKey = `${screen.width}:${screen.height}:${screen.rotation}:${density}:${width}`;
    const needsLayout = this.toolbarLayoutKey !== layoutKey;
    if (needsLayout) {
      try {
        await panel.resize(width, height);
        await panel.moveTo(position.x, position.y);
        this.toolbarLayoutKey = layoutKey;
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'layout floating toolbar failed: %{public}s', errorText(error as Error));
      }
    }
    if (sequence !== this.toolbarSyncSequence || !this.canShowFloatingToolbar()) {
      return true;
    }
    this.toolbarPositionX = position.x;
    this.toolbarPositionY = position.y;
    this.toolbarMoveTargetX = position.x;
    this.toolbarMoveTargetY = position.y;
    if (!this.toolbarShown) {
      this.toolbarShown = true;
      try {
        hilog.info(DOMAIN, TAG, 'show floating toolbar');
        await panel.show();
        this.armFocusWatchdog();
      } catch (error) {
        this.toolbarShown = false;
        hilog.warn(DOMAIN, TAG, 'show floating toolbar failed: %{public}s', errorText(error as Error));
        return false;
      }
    }
    return true;
  }

  private async hideFloatingToolbar(): Promise<void> {
    this.toolbarRecoverSequence++;
    this.toolbarSyncSequence++;
    this.stopFocusWatchdog();
    const panel = this.toolbarPanel;
    if (panel === null || !this.toolbarShown) {
      return;
    }
    this.toolbarShown = false;
    try {
      hilog.info(DOMAIN, TAG, 'hide floating toolbar');
      await panel.hide();
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'hide floating toolbar failed: %{public}s', errorText(error as Error));
    }
  }

  private clampFloatingToolbarPosition(
    screen: display.Display,
    width: number,
    height: number,
    rawX: number,
    rawY: number
  ): FloatingToolbarPosition {
    const margin = 0;
    const maxX = Math.max(margin, screen.width - width - margin);
    const maxY = Math.max(margin, screen.height - height - margin);
    return {
      x: Math.max(margin, Math.min(Math.round(rawX), maxX)),
      y: Math.max(margin, Math.min(Math.round(rawY), maxY))
    };
  }

  private mapKeyCode(code: number): number {
    if (code >= KeyCode.KEYCODE_0 && code <= KeyCode.KEYCODE_9) {
      return 48 + (code - KeyCode.KEYCODE_0);
    }
    if (code >= KeyCode.KEYCODE_A && code <= KeyCode.KEYCODE_Z) {
      return 65 + (code - KeyCode.KEYCODE_A);
    }
    if (code >= KeyCode.KEYCODE_NUMPAD_0 && code <= KeyCode.KEYCODE_NUMPAD_9) {
      return 96 + (code - KeyCode.KEYCODE_NUMPAD_0);
    }
    switch (code) {
      case KeyCode.KEYCODE_DPAD_UP:
        return 38;
      case KeyCode.KEYCODE_DPAD_DOWN:
        return 40;
      case KeyCode.KEYCODE_DPAD_LEFT:
        return 37;
      case KeyCode.KEYCODE_DPAD_RIGHT:
        return 39;
      case KeyCode.KEYCODE_COMMA:
        return 188;
      case KeyCode.KEYCODE_PERIOD:
        return 190;
      case KeyCode.KEYCODE_ALT_LEFT:
        return 164;
      case KeyCode.KEYCODE_ALT_RIGHT:
        return 165;
      case KeyCode.KEYCODE_SHIFT_LEFT:
        return 160;
      case KeyCode.KEYCODE_SHIFT_RIGHT:
        return 161;
      case KeyCode.KEYCODE_TAB:
        return 9;
      case KeyCode.KEYCODE_SPACE:
        return 32;
      case KeyCode.KEYCODE_ENTER:
        return 13;
      case KeyCode.KEYCODE_DEL:
        return 8;
      case KeyCode.KEYCODE_GRAVE:
        return 192;
      case KeyCode.KEYCODE_MINUS:
        return 189;
      case KeyCode.KEYCODE_EQUALS:
        return 187;
      case KeyCode.KEYCODE_LEFT_BRACKET:
        return 219;
      case KeyCode.KEYCODE_RIGHT_BRACKET:
        return 221;
      case KeyCode.KEYCODE_BACKSLASH:
        return 220;
      case KeyCode.KEYCODE_SEMICOLON:
        return 186;
      case KeyCode.KEYCODE_APOSTROPHE:
        return 222;
      case KeyCode.KEYCODE_SLASH:
        return 191;
      case KeyCode.KEYCODE_PLUS:
        return 187;
      case KeyCode.KEYCODE_PAGE_UP:
        return 33;
      case KeyCode.KEYCODE_PAGE_DOWN:
        return 34;
      case KeyCode.KEYCODE_ESCAPE:
        return 27;
      case KeyCode.KEYCODE_FORWARD_DEL:
        return 46;
      case KeyCode.KEYCODE_CTRL_LEFT:
        return 162;
      case KeyCode.KEYCODE_CTRL_RIGHT:
        return 163;
      case KeyCode.KEYCODE_CAPS_LOCK:
        return 20;
      case KeyCode.KEYCODE_META_LEFT:
        return 91;
      case KeyCode.KEYCODE_META_RIGHT:
        return 92;
      case KeyCode.KEYCODE_NUMPAD_ENTER:
        return 13;
      case KeyCode.KEYCODE_NUMPAD_DIVIDE:
        return 191;
      case KeyCode.KEYCODE_NUMPAD_MULTIPLY:
        return 42;
      case KeyCode.KEYCODE_NUMPAD_SUBTRACT:
        return 189;
      case KeyCode.KEYCODE_NUMPAD_ADD:
        return 187;
      case KeyCode.KEYCODE_NUMPAD_DOT:
        return 190;
      case KeyCode.KEYCODE_NUMPAD_COMMA:
        return 188;
      default:
        return 0;
    }
  }
}
