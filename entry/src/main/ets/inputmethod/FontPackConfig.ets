import { fileIo as fs } from '@kit.CoreFileKit';
import {
  FONT_PACK_CUSTOM,
  FONT_PACK_FULL,
  FONT_PACK_MINIMAL,
  FONT_PACK_OFF
} from './ImeTypes';

export const FONT_PACK_MAX_FONTS: number = 50;
export const FONT_PACK_MAX_IMPORT_ZIP_BYTES: number = 150 * 1024 * 1024;
export const FONT_PACK_MAX_IMPORT_TOTAL_BYTES: number = 300 * 1024 * 1024;

export interface FontPackManifestFont {
  file: string;
  family: string;
  sha256: string;
  size: number;
  license?: string;
  collectionIndex?: number;
}

export interface FontPackManifest {
  schemaVersion: number;
  packId: string;
  name: string;
  version: string;
  fonts: FontPackManifestFont[];
}

export interface BuiltinFontPackDescriptor {
  packId: string;
  name: string;
  version: string;
  description: string;
  priorityUrl: string;
  downloadUrl: string;
  fallbackUrl: string;
  mirrors: string[];
  zipSize: number;
  zipSha256: string;
  fontFiles: string[];
}

export const FONT_PACK_MINIMAL_PRIORITY_URL: string =
  'https://gitee.com/wallleap/harmony-tiger-ime/releases/download/lts/tiger-fonts-minimal.zip';
export const FONT_PACK_FULL_PRIORITY_URL: string =
  'https://gitee.com/wallleap/harmony-tiger-ime/releases/download/lts/tiger-fonts-full.zip';
export const FONT_PACK_MINIMAL_URL: string =
  'https://github.com/wallleap/harmony-tiger-ime/releases/download/lts/tiger-fonts-minimal.zip';
export const FONT_PACK_FULL_URL: string =
  'https://github.com/wallleap/harmony-tiger-ime/releases/download/lts/tiger-fonts-full.zip';
export const FONT_PACK_MINIMAL_FALLBACK_URL: string =
  'https://static.oicode.cn/tiger/tiger-fonts-minimal.zip';
export const FONT_PACK_FULL_FALLBACK_URL: string =
  'https://static.oicode.cn/tiger/tiger-fonts-full.zip';
export const FONT_PACK_MINIMAL_SIZE_BYTES: number = 15149616;
export const FONT_PACK_MINIMAL_SHA256: string =
  'f6afc7ba8ce8c21bc43a454824183a718acc702de029ce8a6d2fef6a84eacf8d';
export const FONT_PACK_FULL_SIZE_BYTES: number = 69996737;
export const FONT_PACK_FULL_SHA256: string =
  'adec80d8dcb942d5b4aa8be79602c4e830093e387862f67aa4daa2c38db03ed8';

export const FONT_PACK_MINIMAL_FILES: string[] = [
  'TumanPUA.ttf',
  'WubiPUA.ttf',
  'LXGWWenKaiGBScreen.ttf',
  'CJK-extJ.ttf'
];
export const FONT_PACK_FULL_FILES: string[] = [
  'Consolas.ttf',
  'PingFangSC-Medium.otf',
  'TumanPUA.ttf',
  'WubiPUA.ttf',
  'TH-Times.ttc',
  'TH-Tshyn-P0.ttf',
  'TH-Tshyn-P1.ttf',
  'TH-Tshyn-P2.ttf',
  'TH-Tshyn-P16.ttf',
  'LXGWWenKaiGBScreen.ttf',
  'CJK-extJ.ttf'
];

export const FONT_PACK_MINIMAL_MIRRORS: string[] = [
  `https://gh-proxy.com/${FONT_PACK_MINIMAL_URL}`,
  `https://ghproxy.net/${FONT_PACK_MINIMAL_URL}`
];
export const FONT_PACK_FULL_MIRRORS: string[] = [
  `https://gh-proxy.com/${FONT_PACK_FULL_URL}`,
  `https://ghproxy.net/${FONT_PACK_FULL_URL}`
];

export const FONT_PACK_MINIMAL_DESCRIPTOR: BuiltinFontPackDescriptor = {
  packId: FONT_PACK_MINIMAL,
  name: '最小版字体包',
  version: '2026.12.24',
  description: '4 个字体 · 适合日常输入',
  priorityUrl: FONT_PACK_MINIMAL_PRIORITY_URL,
  downloadUrl: FONT_PACK_MINIMAL_URL,
  fallbackUrl: FONT_PACK_MINIMAL_FALLBACK_URL,
  mirrors: FONT_PACK_MINIMAL_MIRRORS,
  zipSize: FONT_PACK_MINIMAL_SIZE_BYTES,
  zipSha256: FONT_PACK_MINIMAL_SHA256,
  fontFiles: FONT_PACK_MINIMAL_FILES
};

export const FONT_PACK_FULL_DESCRIPTOR: BuiltinFontPackDescriptor = {
  packId: FONT_PACK_FULL,
  name: '全面版字体包',
  version: '2026.12.24',
  description: '11 个字体 · 覆盖更多生僻字与符号',
  priorityUrl: FONT_PACK_FULL_PRIORITY_URL,
  downloadUrl: FONT_PACK_FULL_URL,
  fallbackUrl: FONT_PACK_FULL_FALLBACK_URL,
  mirrors: FONT_PACK_FULL_MIRRORS,
  zipSize: FONT_PACK_FULL_SIZE_BYTES,
  zipSha256: FONT_PACK_FULL_SHA256,
  fontFiles: FONT_PACK_FULL_FILES
};

export const FONT_PACK_DESCRIPTORS: BuiltinFontPackDescriptor[] = [
  FONT_PACK_MINIMAL_DESCRIPTOR,
  FONT_PACK_FULL_DESCRIPTOR
];

export function builtinFontPackDescriptor(packId: string): BuiltinFontPackDescriptor | null {
  for (let index = 0; index < FONT_PACK_DESCRIPTORS.length; index++) {
    if (FONT_PACK_DESCRIPTORS[index].packId === packId) {
      return FONT_PACK_DESCRIPTORS[index];
    }
  }
  return null;
}

export function fontPackDisplayName(packId: string): string {
  if (packId === FONT_PACK_MINIMAL) {
    return '最小版字体包';
  }
  if (packId === FONT_PACK_FULL) {
    return '全面版字体包';
  }
  if (packId === FONT_PACK_CUSTOM) {
    return '自定义字体包';
  }
  return '系统字体';
}

export function fontPackSummary(packId: string): string {
  if (packId === FONT_PACK_MINIMAL) {
    return '4 个字体 · 约 14.4 MiB';
  }
  if (packId === FONT_PACK_FULL) {
    return '11 个字体 · 约 66.8 MiB';
  }
  return '';
}

export function fontPackDirectory(root: string, packId: string): string {
  return `${root}/fontpacks/${packId}`;
}

export function fontPacksRoot(root: string): string {
  return `${root}/fontpacks`;
}

export function isSafeFontFileName(name: string): boolean {
  if (name.length === 0 || name.length > 128) {
    return false;
  }
  if (name.indexOf('/') >= 0 || name.indexOf('\\') >= 0 || name.indexOf('..') >= 0 ||
    name.indexOf(':') >= 0 || name.startsWith('.')) {
    return false;
  }
  const lower = name.toLowerCase();
  return lower.endsWith('.ttf') || lower.endsWith('.otf') || lower.endsWith('.ttc');
}

export function isFontFileName(name: string): boolean {
  return isSafeFontFileName(name);
}

function isHexSha256(value: string): boolean {
  if (value.length !== 64) {
    return false;
  }
  for (let index = 0; index < value.length; index++) {
    const code = value.charCodeAt(index);
    const isDigit = code >= 48 && code <= 57;
    const isLower = code >= 97 && code <= 102;
    const isUpper = code >= 65 && code <= 70;
    if (!isDigit && !isLower && !isUpper) {
      return false;
    }
  }
  return true;
}

function isValidFamilyName(name: string): boolean {
  if (name.length === 0 || name.length > 128) {
    return false;
  }
  return name.indexOf(',') < 0 && name.indexOf('\n') < 0 && name.indexOf('\r') < 0;
}

function normalizeManifestFont(raw: FontPackManifestFont): FontPackManifestFont | null {
  if (typeof raw.file !== 'string' || typeof raw.family !== 'string' ||
    typeof raw.sha256 !== 'string' || typeof raw.size !== 'number') {
    return null;
  }
  if (!isSafeFontFileName(raw.file) || !isValidFamilyName(raw.family.trim()) ||
    !isHexSha256(raw.sha256)) {
    return null;
  }
  if (!Number.isFinite(raw.size) || raw.size <= 0 || Math.floor(raw.size) !== raw.size) {
    return null;
  }
  let collectionIndex = 0;
  if (raw.collectionIndex !== undefined) {
    if (typeof raw.collectionIndex !== 'number' || !Number.isFinite(raw.collectionIndex) ||
      raw.collectionIndex < 0 || Math.floor(raw.collectionIndex) !== raw.collectionIndex) {
      return null;
    }
    collectionIndex = raw.collectionIndex;
  }
  const license = typeof raw.license === 'string' ? raw.license : '';
  return {
    file: raw.file,
    family: raw.family.trim(),
    sha256: raw.sha256.toLowerCase(),
    size: raw.size,
    license: license,
    collectionIndex: collectionIndex
  };
}

export function normalizeFontPackManifest(raw: FontPackManifest): FontPackManifest | null {
  if (raw === null || raw === undefined || typeof raw !== 'object') {
    return null;
  }
  if (raw.schemaVersion !== 1 || typeof raw.packId !== 'string' || raw.packId.length === 0 ||
    typeof raw.name !== 'string' || typeof raw.version !== 'string' || !Array.isArray(raw.fonts) ||
    raw.fonts.length === 0 || raw.fonts.length > FONT_PACK_MAX_FONTS) {
    return null;
  }
  const fonts: FontPackManifestFont[] = [];
  const files: string[] = [];
  const families: string[] = [];
  for (let index = 0; index < raw.fonts.length; index++) {
    const normalized = normalizeManifestFont(raw.fonts[index]);
    if (normalized === null) {
      return null;
    }
    if (files.indexOf(normalized.file) >= 0 || families.indexOf(normalized.family) >= 0) {
      return null;
    }
    files.push(normalized.file);
    families.push(normalized.family);
    fonts.push(normalized);
  }
  return {
    schemaVersion: 1,
    packId: raw.packId,
    name: raw.name.length > 0 ? raw.name : fontPackDisplayName(raw.packId),
    version: raw.version.length > 0 ? raw.version : '',
    fonts: fonts
  };
}

export function parseFontPackManifest(text: string): FontPackManifest | null {
  try {
    const parsed = JSON.parse(text) as FontPackManifest;
    return normalizeFontPackManifest(parsed);
  } catch (_error) {
    return null;
  }
}

export function loadFontPackManifest(directory: string): FontPackManifest | null {
  const path = `${directory}/fontpack.json`;
  if (!fs.accessSync(path)) {
    return null;
  }
  try {
    return parseFontPackManifest(fs.readTextSync(path));
  } catch (_error) {
    return null;
  }
}

export function stringifyFontPackManifest(manifest: FontPackManifest): string {
  return JSON.stringify(manifest, null, 2);
}

export function fontPackStateLabel(state: string): string {
  switch (state) {
    case 'downloading':
      return '下载中';
    case 'paused':
      return '已暂停';
    case 'verifying':
      return '校验中';
    case 'extracting':
      return '解压中';
    case 'ready':
      return '已就绪';
    case 'corrupt':
      return '文件异常';
    default:
      return '未下载';
  }
}

export function normalizePackIdForDisplay(packId: string): string {
  if (packId === FONT_PACK_MINIMAL || packId === FONT_PACK_FULL || packId === FONT_PACK_CUSTOM) {
    return packId;
  }
  return FONT_PACK_OFF;
}
