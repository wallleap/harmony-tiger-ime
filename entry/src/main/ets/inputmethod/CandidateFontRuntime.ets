import { text } from '@kit.ArkGraphics2D';
import { deviceInfo } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  FontPackManifest,
  FontPackManifestFont,
  fontPackDirectory,
  loadFontPackManifest
} from './FontPackConfig';
import {
  FONT_PACK_CUSTOM,
  FONT_PACK_OFF,
  normalizeFontPackId,
  STORAGE_CANDIDATE_FONT_FAMILY,
  SYSTEM_FONT_FAMILY
} from './ImeTypes';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerCandidateFont';
const FONT_LOAD_DELAY_MS: number = 24;
const SYSTEM_EMOJI_FONT_FAMILY: string = 'HMOS Color Emoji';
const SYSTEM_EMOJI_FLAGS_FONT_FAMILY: string = 'HMOS Color Emoji Flags';
const SYSTEM_SYMBOL_FONT_FAMILY: string = 'Noto Sans Symbols';
const SYSTEM_SYMBOL_EXT_FONT_FAMILY: string = 'Noto Sans Symbols 2';
const SYSTEM_GLYPH_FALLBACK_FAMILIES: string = [
  SYSTEM_EMOJI_FONT_FAMILY,
  SYSTEM_EMOJI_FLAGS_FONT_FAMILY,
  SYSTEM_SYMBOL_FONT_FAMILY,
  SYSTEM_SYMBOL_EXT_FONT_FAMILY
].join(',');

export class CandidateFontRuntime {
  private root: string;
  private signature: string = '';
  private generation: number = 0;
  private timer: number = -1;
  private loadedFamilies: string[] = [];
  private activePackId: string = FONT_PACK_OFF;

  constructor(root: string) {
    this.root = root;
  }

  setRoot(root: string): void {
    if (this.root === root) {
      return;
    }
    this.root = root;
    this.stopCurrent();
    this.signature = '';
  }

  sync(packId: string): void {
    const normalized = normalizeFontPackId(packId);
    this.activePackId = normalized;
    if (normalized === FONT_PACK_OFF) {
      if (this.signature === 'off') {
        return;
      }
      this.stopCurrent();
      this.signature = 'off';
      this.publishFamily();
      return;
    }
    const directory = fontPackDirectory(this.root, normalized);
    const manifest = this.readValidManifest(directory, normalized);
    if (manifest === null) {
      const missingSignature = `missing:${normalized}`;
      if (this.signature === missingSignature) {
        return;
      }
      this.stopCurrent();
      this.signature = missingSignature;
      this.publishFamily();
      return;
    }
    const signature = this.manifestSignature(normalized, directory, manifest);
    if (signature === this.signature) {
      return;
    }
    this.stopCurrent();
    this.signature = signature;
    this.publishFamily();
    const fonts = this.availableFonts(directory, manifest);
    if (fonts.length === 0) {
      return;
    }
    this.scheduleNext(this.generation, directory, fonts, 0);
  }

  dispose(): void {
    this.stopCurrent();
    this.signature = '';
    this.activePackId = FONT_PACK_OFF;
    this.publishFamily();
  }

  getLoadedFamilies(): string[] {
    return this.loadedFamilies.slice();
  }

  private readValidManifest(directory: string, packId: string): FontPackManifest | null {
    const manifest = loadFontPackManifest(directory);
    if (manifest === null || manifest.packId !== packId) {
      return null;
    }
    return manifest;
  }

  private manifestSignature(
    packId: string,
    directory: string,
    manifest: FontPackManifest
  ): string {
    const parts: string[] = [packId, manifest.version];
    for (let index = 0; index < manifest.fonts.length; index++) {
      const entry = manifest.fonts[index];
      const collectionIndex = entry.collectionIndex === undefined ? 0 : entry.collectionIndex;
      parts.push(`${entry.file}:${entry.family}:${entry.sha256}:${entry.size}:${collectionIndex}`);
    }
    try {
      const stat = fs.statSync(directory);
      parts.push(`dir:${stat.mtime}:${stat.size}`);
    } catch (_error) {
      parts.push('dir:unknown');
    }
    return parts.join('|');
  }

  private availableFonts(directory: string, manifest: FontPackManifest): FontPackManifestFont[] {
    const result: FontPackManifestFont[] = [];
    for (let index = 0; index < manifest.fonts.length; index++) {
      const entry = manifest.fonts[index];
      const path = `${directory}/${entry.file}`;
      if (!fs.accessSync(path)) {
        hilog.warn(DOMAIN, TAG, 'font file missing: %{public}s', entry.file);
        continue;
      }
      try {
        const stat = fs.statSync(path);
        if (stat.isDirectory() || stat.size <= 0) {
          continue;
        }
      } catch (_error) {
        continue;
      }
      result.push(entry);
    }
    return result;
  }

  private scheduleNext(
    job: number,
    directory: string,
    fonts: FontPackManifestFont[],
    index: number
  ): void {
    if (job !== this.generation || index >= fonts.length) {
      return;
    }
    this.timer = setTimeout(() => {
      this.timer = -1;
      if (job !== this.generation) {
        return;
      }
      this.loadFont(directory, fonts[index]);
      if (job !== this.generation) {
        return;
      }
      this.scheduleNext(job, directory, fonts, index + 1);
    }, index === 0 ? 0 : FONT_LOAD_DELAY_MS);
  }

  private loadFont(directory: string, entry: FontPackManifestFont): void {
    const path = `${directory}/${entry.file}`;
    const uri = `file://${path}`;
    const lower = entry.file.toLowerCase();
    try {
      const collection = text.FontCollection.getGlobalInstance();
      if (lower.endsWith('.ttc')) {
        if (deviceInfo.sdkApiVersion < 23) {
          hilog.warn(
            DOMAIN,
            TAG,
            'skip ttc font on api %{public}d: %{public}s',
            deviceInfo.sdkApiVersion,
            entry.file
          );
          return;
        }
        const collectionIndex = entry.collectionIndex === undefined ? 0 : entry.collectionIndex;
        collection.loadFontSyncWithCheck(entry.family, uri, collectionIndex);
      } else {
        collection.loadFontSync(entry.family, uri);
      }
      this.loadedFamilies.push(entry.family);
      this.publishFamily();
    } catch (error) {
      hilog.warn(
        DOMAIN,
        TAG,
        'load font failed: file=%{public}s error=%{public}s',
        entry.file,
        (error as Error).message
      );
    }
  }

  private publishFamily(): void {
    let chain = `${SYSTEM_FONT_FAMILY},${SYSTEM_GLYPH_FALLBACK_FAMILIES},${SYSTEM_FONT_FAMILY}`;
    if (this.loadedFamilies.length > 0) {
      const families = this.loadedFamilies.join(',');
      // System emoji and symbol fonts must precede fallback packs. HarmonyOS Sans
      // does not contain emoji or many symbols, so pack fonts would otherwise
      // win with monochrome glyphs before the system fallback is reached.
      chain = this.activePackId === FONT_PACK_CUSTOM
        ? `${families},${SYSTEM_FONT_FAMILY},${SYSTEM_GLYPH_FALLBACK_FAMILIES},${SYSTEM_FONT_FAMILY}`
        : `${SYSTEM_FONT_FAMILY},${SYSTEM_GLYPH_FALLBACK_FAMILIES},${families},${SYSTEM_FONT_FAMILY}`;
    }
    AppStorage.setOrCreate(STORAGE_CANDIDATE_FONT_FAMILY, chain);
  }

  private stopCurrent(): void {
    ++this.generation;
    if (this.timer >= 0) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
    this.unloadLoaded();
  }

  private unloadLoaded(): void {
    if (this.loadedFamilies.length === 0) {
      return;
    }
    const families = this.loadedFamilies;
    this.loadedFamilies = [];
    if (deviceInfo.sdkApiVersion < 20) {
      return;
    }
    try {
      const collection = text.FontCollection.getGlobalInstance();
      for (let index = 0; index < families.length; index++) {
        try {
          collection.unloadFontSync(families[index]);
        } catch (error) {
          hilog.warn(
            DOMAIN,
            TAG,
            'unload font failed: %{public}s',
            (error as Error).message
          );
        }
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'unload fonts failed: %{public}s', (error as Error).message);
    }
  }
}
