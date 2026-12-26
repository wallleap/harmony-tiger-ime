export interface KeyInput {
  vk: number;
  scan?: number;
  down: boolean;
  shift?: boolean;
  ctrl?: boolean;
  alt?: boolean;
  win?: boolean;
  caps?: boolean;
  num?: boolean;
  extended?: boolean;
}

export interface KeyOutcome {
  handled: boolean;
  cancelComposition: boolean;
  awaitSentenceDecode: boolean;
  openAddWord: boolean;
  commit: string;
}

export interface CandidateData {
  display: string;
  commit: string;
  annotation: string;
}

export interface SnapshotData {
  chinese: boolean;
  mode: number;
  raw: string;
  surface: string;
  page: number;
  total: number;
  selectedCandidate: number;
  version: number;
  sentenceDecodePending: boolean;
  compositionGroups: string[];
  candidates: CandidateData[];
  allCandidates: CandidateData[];
}

export interface SessionStatus {
  dictionaryLoaded: boolean;
  sentenceLoaded: boolean;
  modelLoaded: boolean;
  modelBytes: number;
  modelError: string;
  sentenceError: string;
  learningCount: number;
}

export interface PerformanceMetrics {
  requestId: number;
  keyLockWaitMicros: number;
  keyEngineMicros: number;
  keyCommitMicros: number;
  keyLearningMicros: number;
  decodeSessionLockWaitMicros: number;
  decodeLockWaitMicros: number;
  decodeRequestMicros: number;
  decodeLearningMicros: number;
  decodeComputeMicros: number;
  decoderLockWaitMicros: number;
  decoderTotalMicros: number;
  decodeExpandMicros: number;
  decodeEmitMicros: number;
  decodeApplyMicros: number;
  snapshotEngineMicros: number;
  snapshotConvertMicros: number;
  snapshotTraditionalMicros: number;
  snapshotNapiMicros: number;
  commitTraditionalMicros: number;
  decodeCount: number;
  snapshotCount: number;
  expandedStates: number;
  rawLength: number;
  candidateCount: number;
  allCandidateCount: number;
  traditionalCacheHits: number;
  traditionalCacheMisses: number;
}

export interface ConfigureOptions {
  maxCodeLength: number;
  pageSize: number;
  shiftToggle: boolean;
  englishPunctuation: boolean;
  showComment: boolean;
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
  commonCharsetOnly: boolean;
}

export interface LoadModelResult {
  ok: boolean;
  error: string;
}

export const getVersion: () => string;
export const createEngine: (
  dictionaryPath: string,
  sentenceDictionaryPath: string,
  modelPath: string,
  userJournalPath: string,
  learningJournalPath: string
) => number;
export const destroyEngine: (handle: number) => void;
export const processKey: (handle: number, input: KeyInput) => KeyOutcome;
export const processLetterGroup: (handle: number, letters: string) => KeyOutcome;
export const selectCandidate: (handle: number, index: number) => KeyOutcome;
export const selectCandidateChecked: (
  handle: number,
  index: number,
  version: number,
  commit: string
) => KeyOutcome;
export const setChinese: (handle: number, chinese: boolean) => KeyOutcome;
export const setCompositionRaw: (handle: number, raw: string, editStart?: number) => boolean;
export const setCompositionGroups: (handle: number, groups: string[], editStart?: number) => boolean;
export const takeSentenceTrace: (handle: number, sequence: number) => string;
export const takeSentenceAutoCommit: (handle: number, sequence: number, liveCursor?: number) => string;
export const decodeSentence: (handle: number) => boolean;
export const sentenceDecodePending: (handle: number) => boolean;
export const requestSentenceDecode: (handle: number) => number;
export const setSentenceDecodeListener: (
  handle: number,
  listener: ((sequence: number, applied: boolean) => void) | null
) => void;
export const getSnapshot: (handle: number, pageOnly?: boolean) => SnapshotData;
export const cancel: (handle: number) => void;
export const focusChanged: (handle: number) => void;
export const loadModel: (handle: number, modelPath: string) => LoadModelResult;
export const unloadModel: (handle: number) => void;
export const getStatus: (handle: number) => SessionStatus;
export const configureShortcut: (handle: number, options: ConfigureOptions) => boolean;
export const setPrivateInput: (handle: number, privateInput: boolean) => void;
export const setTraditionalMode: (handle: number, mode: number) => boolean;
export const convertTraditionalText: (text: string, mode: number) => string;
export const clearLearning: (handle: number) => boolean;
export const getLearningCount: (handle: number) => number;
export const setPerformanceDiagnostics: (handle: number, enabled: boolean) => void;
export const beginPerformanceRequest: (handle: number, requestId: number) => void;
export const getPerformanceMetrics: (handle: number, requestId: number) => PerformanceMetrics;
export const copyRawFile: (
  sourceFd: number,
  offset: number,
  length: number,
  destination: string
) => boolean;
export const gzipRawFileSize: (
  sourceFd: number,
  offset: number,
  length: number
) => number;
export const rawFileSha256: (
  sourceFd: number,
  offset: number,
  length: number
) => string;
export const inflateRawFile: (
  sourceFd: number,
  offset: number,
  length: number,
  destination: string
) => number;
