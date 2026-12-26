import { cloneSettings, DEFAULT_SETTINGS, ImeSettings, normalizeSettings } from './ImeTypes';

export function withBooleanSetting(current: ImeSettings, name: string, value: boolean): ImeSettings | null {
  const next = cloneSettings(current);
  if (name === 'shiftToggle') {
    next.shiftToggle = value;
  } else if (name === 'englishPunctuation') {
    next.englishPunctuation = value;
  } else if (name === 'commentPinyin') {
    next.commentPinyin = value;
  } else if (name === 'commentSplit') {
    next.commentSplit = value;
  } else if (name === 'commentUnicode') {
    next.commentUnicode = value;
  } else if (name === 'tempCommentPinyin') {
    next.tempCommentPinyin = value;
  } else if (name === 'tempCommentSplit') {
    next.tempCommentSplit = value;
  } else if (name === 'tempCommentFullCode') {
    next.tempCommentFullCode = value;
  } else if (name === 'tempCommentUnicode') {
    next.tempCommentUnicode = value;
  } else if (name === 'embedCode') {
    next.embedCode = value;
  } else if (name === 'voiceLiveOutput') {
    next.voiceLiveOutput = value;
  } else if (name === 'tabClear') {
    next.tabClear = value;
  } else if (name === 'clearOnNoCode') {
    next.clearOnNoCode = value;
  } else if (name === 'mixedInput') {
    next.mixedInput = value;
  } else if (name === 'autoCommit') {
    next.autoCommit = value;
  } else if (name === 'selfLearning') {
    next.selfLearning = value;
  } else if (name === 'clipboardCandidateDisplay') {
    next.clipboardCandidateDisplay = value;
  } else if (name === 'keySwipeUpEnabled') {
    next.keySwipeUpEnabled = value;
  } else if (name === 'keySwipeDownEnabled') {
    next.keySwipeDownEnabled = value;
  } else if (name === 'performanceDiagnostics') {
    next.performanceDiagnostics = value;
  } else if (name === 'commonCharsetOnly') {
    next.commonCharsetOnly = value;
  } else {
    return null;
  }
  return normalizeSettings(next);
}

export function withNumberSetting(current: ImeSettings, name: string, value: number): ImeSettings | null {
  const next = cloneSettings(current);
  if (name === 'maxCodeLength') {
    next.maxCodeLength = value;
  } else if (name === 'minimumRetainedRaw') {
    next.minimumRetainedRaw = value;
  } else if (name === 'minimumCommitCharacters') {
    next.minimumCommitCharacters = value;
  } else if (name === 'autoSelectMinCodeLength') {
    next.autoSelectMinCodeLength = value;
  } else if (name === 'commonCharacterLimit') {
    next.commonCharacterLimit = value;
  } else if (name === 'pageSize') {
    next.pageSize = value;
  } else {
    return null;
  }
  return normalizeSettings(next);
}

export function withSentenceDefaults(current: ImeSettings): ImeSettings {
  const next = cloneSettings(current);
  next.minimumRetainedRaw = DEFAULT_SETTINGS.minimumRetainedRaw;
  next.minimumCommitCharacters = DEFAULT_SETTINGS.minimumCommitCharacters;
  next.autoSelectMinCodeLength = DEFAULT_SETTINGS.autoSelectMinCodeLength;
  next.commonCharacterLimit = DEFAULT_SETTINGS.commonCharacterLimit;
  next.fullCodeWhitelist = DEFAULT_SETTINGS.fullCodeWhitelist;
  next.autoCommit = DEFAULT_SETTINGS.autoCommit;
  next.selfLearning = DEFAULT_SETTINGS.selfLearning;
  return next;
}

export function withCommentOrder(current: ImeSettings, temporary: boolean, order: string[]): ImeSettings {
  const next = cloneSettings(current);
  if (temporary) {
    next.tempCommentOrder = order.slice();
  } else {
    next.commentOrder = order.slice();
  }
  return normalizeSettings(next);
}

export function withCandidateFontPackId(current: ImeSettings, packId: string): ImeSettings {
  const next = cloneSettings(current);
  next.candidateFontPackId = packId;
  return normalizeSettings(next);
}
