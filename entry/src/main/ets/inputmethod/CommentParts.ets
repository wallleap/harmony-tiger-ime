export const COMMENT_SPLIT: string = 'split';
export const COMMENT_PINYIN: string = 'pinyin';
export const COMMENT_FULL_CODE: string = 'full-code';
export const COMMENT_UNICODE: string = 'unicode';

export const COMMENT_NORMAL_DEFAULT_ORDER: string[] = [
  COMMENT_SPLIT,
  COMMENT_PINYIN,
  COMMENT_UNICODE
];

export const COMMENT_TEMP_DEFAULT_ORDER: string[] = [
  COMMENT_SPLIT,
  COMMENT_FULL_CODE,
  COMMENT_PINYIN,
  COMMENT_UNICODE
];

export interface CommentPart {
  id: string;
  text: string;
}

export const TEMPORARY_PINYIN_MODE: number = 4;

function isCjkCharacter(code: number): boolean {
  return (code >= 0x3400 && code <= 0x9fff) ||
    (code >= 0xf900 && code <= 0xfaff) ||
    (code >= 0x20000 && code <= 0x2ffff);
}

function hasCjk(text: string): boolean {
  for (let index = 0; index < text.length; index++) {
    if (isCjkCharacter(text.charCodeAt(index))) {
      return true;
    }
  }
  return false;
}

function startsWithLatin(text: string): boolean {
  if (text.length === 0) {
    return false;
  }
  const code = text.charCodeAt(0);
  return (code >= 0x41 && code <= 0x5a) ||
    (code >= 0x61 && code <= 0x7a) ||
    (code >= 0x00c0 && code <= 0x024f) ||
    (code >= 0x1e00 && code <= 0x1eff);
}

function isCodeLike(text: string): boolean {
  if (text.length === 0) {
    return false;
  }
  for (let index = 0; index < text.length; index++) {
    const code = text.charCodeAt(index);
    const alphaNumeric = (code >= 0x30 && code <= 0x39) ||
      (code >= 0x41 && code <= 0x5a) ||
      (code >= 0x61 && code <= 0x7a);
    const punctuation = code === 0x3b || code === 0x2f || code === 0x5b ||
      code === 0x5d || code === 0x27 || code === 0x2d || code === 0x3d ||
      code === 0x5c || code === 0x00b7;
    if (!alphaNumeric && !punctuation) {
      return false;
    }
  }
  return true;
}

function looksLikeFullCode(text: string): boolean {
  if (!isCodeLike(text)) {
    return false;
  }
  return text.indexOf('·') >= 0 || text.length <= 4;
}

function looksLikeUnicodeCategory(text: string): boolean {
  const markers: string[] = [
    '基本', '部首', '注音', '私用', '扩展', '兼容', '统一', 'CJK',
    '扩', '兼补', '笔画', '汉字结构', '中日韩', '日文平假名', '日文片假名',
    '谚文', '替代符', '平假名', '片假名', '康熙'
  ];
  for (let index = 0; index < markers.length; index++) {
    if (text.indexOf(markers[index]) >= 0) {
      return true;
    }
  }
  return false;
}

function addPart(parts: CommentPart[], id: string, text: string): void {
  const value = text.trim();
  if (value.length === 0) {
    return;
  }
  for (let index = 0; index < parts.length; index++) {
    if (parts[index].id === id) {
      parts[index].text += ` ${value}`;
      return;
    }
  }
  parts.push({ id: id, text: value });
}

function addCommentParts(parts: CommentPart[], comment: string): void {
  const text = comment.trim();
  if (text.length === 0) {
    return;
  }
  let cjkAt = -1;
  for (let index = 0; index < text.length; index++) {
    if (isCjkCharacter(text.charCodeAt(index))) {
      cjkAt = index;
      break;
    }
  }
  if (cjkAt < 0) {
    if (startsWithLatin(text)) {
      addPart(parts, COMMENT_PINYIN, text);
    } else {
      addPart(parts, COMMENT_UNICODE, text);
    }
    return;
  }
  if (cjkAt === 0) {
    addPart(parts, COMMENT_UNICODE, text);
    return;
  }
  addPart(parts, COMMENT_PINYIN, text.substring(0, cjkAt));
  addPart(parts, COMMENT_UNICODE, text.substring(cjkAt));
}

function parseReverseAnnotation(text: string, hasSplit: boolean): CommentPart[] {
  const parts: CommentPart[] = [];
  const segments = text.split(' | ');
  if (segments.length >= 3) {
    if (hasSplit) {
      addPart(parts, COMMENT_SPLIT, segments[0]);
      addPart(parts, COMMENT_FULL_CODE, segments[1]);
      addCommentParts(parts, segments.slice(2).join(' | '));
    } else {
      addPart(parts, COMMENT_FULL_CODE, segments[0]);
      addCommentParts(parts, segments.slice(1).join(' '));
    }
    return parts;
  }
  if (segments.length === 2) {
    const first = segments[0];
    const second = segments[1];
    if (looksLikeFullCode(first)) {
      addPart(parts, COMMENT_FULL_CODE, first);
      addCommentParts(parts, second);
    } else if (hasSplit && looksLikeFullCode(second)) {
      addPart(parts, COMMENT_SPLIT, first);
      addPart(parts, COMMENT_FULL_CODE, second);
    } else if (hasSplit) {
      addPart(parts, COMMENT_SPLIT, first);
      addCommentParts(parts, second);
    } else {
      addCommentParts(parts, first);
      addCommentParts(parts, second);
    }
    return parts;
  }
  if (looksLikeFullCode(text)) {
    addPart(parts, COMMENT_FULL_CODE, text);
  } else if (startsWithLatin(text) || looksLikeUnicodeCategory(text)) {
    addCommentParts(parts, text);
  } else if (hasSplit && hasCjk(text)) {
    addPart(parts, COMMENT_SPLIT, text);
  } else {
    addCommentParts(parts, text);
  }
  return parts;
}

function parseOrdinaryAnnotation(text: string, hasSplit: boolean): CommentPart[] {
  const parts: CommentPart[] = [];
  if (!hasSplit) {
    addCommentParts(parts, text);
    return parts;
  }
  const separated = text.split(' | ');
  if (separated.length > 1) {
    addPart(parts, COMMENT_SPLIT, separated[0]);
    addCommentParts(parts, separated.slice(1).join(' | '));
    return parts;
  }
  const firstSpace = text.indexOf(' ');
  if (firstSpace < 0) {
    if (startsWithLatin(text) || looksLikeUnicodeCategory(text)) {
      addCommentParts(parts, text);
    } else if (hasCjk(text)) {
      addPart(parts, COMMENT_SPLIT, text);
    } else {
      addCommentParts(parts, text);
    }
    return parts;
  }
  const prefix = text.substring(0, firstSpace);
  if (startsWithLatin(prefix) || looksLikeUnicodeCategory(prefix)) {
    addCommentParts(parts, text);
  } else {
    addPart(parts, COMMENT_SPLIT, prefix);
    addCommentParts(parts, text.substring(firstSpace + 1));
  }
  return parts;
}

export function parseAnnotationParts(annotation: string, mode: number, hasSplit: boolean): CommentPart[] {
  const text = annotation.trim();
  if (text.length === 0) {
    return [];
  }
  return mode === TEMPORARY_PINYIN_MODE
    ? parseReverseAnnotation(text, hasSplit)
    : parseOrdinaryAnnotation(text, hasSplit);
}

export function composeAnnotationParts(
  parts: CommentPart[],
  order: string[],
  enabledIds: string[]
): string {
  const values: Map<string, string[]> = new Map<string, string[]>();
  for (let index = 0; index < parts.length; index++) {
    const part = parts[index];
    if (enabledIds.indexOf(part.id) < 0) {
      continue;
    }
    const existing = values.get(part.id);
    if (existing === undefined) {
      values.set(part.id, [part.text]);
    } else {
      existing.push(part.text);
    }
  }
  const result: string[] = [];
  const used: Set<string> = new Set<string>();
  const appendValue = (id: string): void => {
    if (used.has(id)) {
      return;
    }
    used.add(id);
    const items = values.get(id);
    if (items !== undefined) {
      for (let index = 0; index < items.length; index++) {
        if (items[index].length > 0) {
          result.push(items[index]);
        }
      }
    }
  };
  for (let index = 0; index < order.length; index++) {
    appendValue(order[index]);
  }
  values.forEach((_items: string[], id: string) => {
    appendValue(id);
  });
  return result.join(' ');
}

export function normalizeCommentOrder(order: string[]): string[] {
  const result: string[] = [];
  if (Array.isArray(order)) {
    for (let index = 0; index < order.length; index++) {
      const id = order[index];
      if (COMMENT_TEMP_DEFAULT_ORDER.indexOf(id) >= 0 && result.indexOf(id) < 0) {
        result.push(id);
      }
    }
  }
  for (let index = 0; index < COMMENT_TEMP_DEFAULT_ORDER.length; index++) {
    const id = COMMENT_TEMP_DEFAULT_ORDER[index];
    if (result.indexOf(id) < 0) {
      result.push(id);
    }
  }
  return result;
}

export function normalizeNormalCommentOrder(order: string[]): string[] {
  const result: string[] = [];
  if (Array.isArray(order)) {
    for (let index = 0; index < order.length; index++) {
      const id = order[index];
      if (COMMENT_NORMAL_DEFAULT_ORDER.indexOf(id) >= 0 && result.indexOf(id) < 0) {
        result.push(id);
      }
    }
  }
  for (let index = 0; index < COMMENT_NORMAL_DEFAULT_ORDER.length; index++) {
    const id = COMMENT_NORMAL_DEFAULT_ORDER[index];
    if (result.indexOf(id) < 0) {
      result.push(id);
    }
  }
  return result;
}
