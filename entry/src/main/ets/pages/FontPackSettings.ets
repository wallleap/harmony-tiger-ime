import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  LineIcon,
  SETTINGS_HEADER_CONTENT_TOP_INSET,
  SettingsImmersiveHeader
} from '../components/SettingsComponents';
import {
  builtinFontPackDescriptor,
  FONT_PACK_MAX_FONTS,
  fontPackDisplayName,
  fontPackSummary
} from '../inputmethod/FontPackConfig';
import {
  FontImportDraft,
  FontImportItem,
  FontPackManager
} from '../inputmethod/FontPackManager';
import { redirectToOnboardingIfNeeded } from '../inputmethod/ImeSetup';
import { navigateBackFromMainApp } from '../inputmethod/MainAppNavigation';
import { withCandidateFontPackId } from '../inputmethod/SettingsMutations';
import { SettingsStore } from '../inputmethod/SettingsStore';
import {
  configDirectory,
  migrateLegacyStorage,
  resolveStorageRoot
} from '../inputmethod/SharedStorage';
import {
  defaultFontPackView,
  FONT_PACK_CUSTOM,
  FONT_PACK_FULL,
  FONT_PACK_MINIMAL,
  FONT_PACK_OFF,
  FontPackView,
  normalizeFontPackId
} from '../inputmethod/ImeTypes';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerFontPackPage';
const SHEET_MODE_MENU: string = 'menu';
const SHEET_MODE_IMPORT: string = 'import';
const SHEET_CONTENT_TOP_PADDING: number = 24;
const SHEET_CONTENT_BOTTOM_PADDING: number = 24;

function isFontPackFailureMessage(message: string): boolean {
  return message.indexOf('失败') >= 0 || message.indexOf('异常') >= 0 ||
    message.indexOf('无效') >= 0 || message.indexOf('错误') >= 0;
}

function formatFontPackBytes(bytes: number): string {
  if (bytes <= 0) {
    return '0 MiB';
  }
  if (bytes >= 1024 * 1024) {
    return `${(bytes / (1024 * 1024)).toFixed(1)} MiB`;
  }
  if (bytes >= 1024) {
    return `${Math.round(bytes / 1024)} KiB`;
  }
  return `${bytes} B`;
}

function fontPackTitleText(packId: string): string {
  if (packId.length === 0) {
    return '';
  }
  const descriptor = builtinFontPackDescriptor(packId);
  return descriptor === null ? fontPackDisplayName(packId) : descriptor.name;
}

function fontPackHasProgressBar(state: string): boolean {
  return state === 'downloading' || state === 'paused';
}

function fontPackViewSubtitle(packId: string, view: FontPackView, importing: boolean): string {
  if (packId === FONT_PACK_CUSTOM && importing) {
    return '正在读取字体文件…';
  }
  if (view.state === 'downloading') {
    return `下载中 ${Math.round(view.progress)}% · ${formatFontPackBytes(view.downloaded)} / ${formatFontPackBytes(view.total)}`;
  }
  if (view.state === 'paused') {
    if (isFontPackFailureMessage(view.message)) {
      return `${view.message} · ${Math.round(view.progress)}%`;
    }
    return `已暂停 · ${Math.round(view.progress)}%`;
  }
  if (view.state === 'verifying') {
    return '正在校验字体包完整性…';
  }
  if (view.state === 'extracting') {
    return '正在解压字体包…';
  }
  if (view.state === 'corrupt') {
    if (view.message.length > 0) {
      return view.message;
    }
    return packId === FONT_PACK_CUSTOM
      ? '字体文件无效，请重新导入' : '字体包校验失败，请重新下载';
  }
  if (packId === FONT_PACK_CUSTOM) {
    if (view.state === 'ready' && view.installed && view.fontCount > 0) {
      return `${view.fontCount} 个字体 · 本地导入`;
    }
    return '从本地字体或压缩包导入';
  }
  return fontPackSummary(packId);
}

@Component
struct FontTile {
  @Prop glyph: string = '';
  @Prop icon: Resource = $r('app.media.ic_font_pack_package_line');
  @Prop tint: Resource = $r('app.color.brand_primary');
  @Prop tileBackground: Resource = $r('app.color.brand_soft');

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.glyph.length > 0) {
        Text(this.glyph)
          .fontSize(15)
          .lineHeight(18)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(-0.5)
          .fontColor(this.tint)
          .textAlign(TextAlign.Center)
      } else {
        LineIcon({
          icon: this.icon,
          tint: this.tint,
          iconSize: 20
        })
      }
    }
    .width(36)
    .height(36)
    .borderRadius(11)
    .backgroundColor(this.tileBackground)
    .accessibilityLevel('no-hide-descendants')
  }
}

@Component
struct FontActiveBadge {
  @State badgeScale: number = 0.4;
  @State badgeOpacity: number = 0.2;
  private appearTimer: number = -1;

  aboutToAppear(): void {
    this.badgeScale = 0.4;
    this.badgeOpacity = 0.2;
    this.appearTimer = setTimeout(() => {
      this.appearTimer = -1;
      this.badgeScale = 1;
      this.badgeOpacity = 1;
    }, 20);
  }

  aboutToDisappear(): void {
    if (this.appearTimer >= 0) {
      clearTimeout(this.appearTimer);
      this.appearTimer = -1;
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      LineIcon({
        icon: $r('app.media.ic_check_line'),
        tint: $r('app.color.text_inverse'),
        iconSize: 15
      })
    }
    .width(24)
    .height(24)
    .borderRadius(12)
    .backgroundColor($r('app.color.brand_primary'))
    .scale({ x: this.badgeScale, y: this.badgeScale })
    .opacity(this.badgeOpacity)
    .animation({ duration: 260, curve: Curve.EaseOut })
    .accessibilityText('使用中')
  }
}

@Component
struct FontPillButton {
  @Prop label: string = '';
  @Prop variant: string = 'primary';
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  private labelColor(): Resource {
    if (this.variant === 'soft') {
      return $r('app.color.brand_primary');
    }
    if (this.variant === 'danger') {
      return $r('app.color.text_danger');
    }
    return $r('app.color.text_inverse');
  }

  private pillBackground(): Resource {
    if (this.variant === 'soft') {
      return $r('app.color.brand_soft');
    }
    if (this.variant === 'danger') {
      return $r('app.color.danger_soft');
    }
    return $r('app.color.brand_primary');
  }

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Text(this.label)
        .fontSize(13)
        .lineHeight(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.labelColor())
        .animation({ duration: 180, curve: Curve.EaseInOut })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
    }
    .height(32)
    .padding({ left: 12, right: 12, top: 0, bottom: 0 })
    .borderRadius(16)
    .backgroundColor(this.pillBackground())
    .enabled(this.isEnabled)
    .opacity(this.isEnabled ? 1 : 0.45)
    .animation({ duration: 180, curve: Curve.EaseInOut })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
    .accessibilityText(this.label)
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}

@Component
struct FontIconButton {
  @Prop icon: Resource = $r('app.media.ic_more_line');
  @Prop tint: Resource = $r('app.color.text_tertiary');
  @Prop iconSize: number = 20;
  @Prop buttonSize: number = 32;
  @Prop isEnabled: boolean = true;
  @Prop label: string = '';
  onTap: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.Center }) {
      LineIcon({
        icon: this.icon,
        tint: this.tint,
        iconSize: this.iconSize
      })
    }
    .width(this.buttonSize)
    .height(this.buttonSize)
    .borderRadius(this.buttonSize / 2)
    .opacity(this.isEnabled ? 1 : 0.3)
    .enabled(this.isEnabled)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(this.label)
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}

@Component
struct SystemFontSourceRow {
  @Prop active: boolean = true;
  onEnable: () => void = () => {};
  onRowActivate: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      Row({ space: 12 }) {
        FontTile({
          glyph: 'Aa',
          tint: $r('app.color.brand_primary'),
          tileBackground: $r('app.color.brand_soft')
        })
        Column({ space: 2 }) {
          Text('系统字体')
            .fontSize(16)
            .lineHeight(24)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text('HarmonyOS Sans（默认回退字体）')
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .constraintSize({ minHeight: 50 })
      .alignItems(VerticalAlign.Center)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
      .accessibilityText('系统字体，HarmonyOS Sans（默认回退字体）')
      .onClick(() => {
        this.onRowActivate();
      })

      Row({ space: 4 }) {
        if (this.active) {
          FontActiveBadge()
        } else {
          FontPillButton({
            label: '启用',
            variant: 'soft',
            onTap: () => {
              this.onEnable();
            }
          })
        }
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .constraintSize({ minHeight: 74 })
    .padding({ left: 16, right: 10, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.bg_surface'))
  }
}

@Component
struct FontSourceRow {
  @Prop packId: string = FONT_PACK_MINIMAL;
  @Prop view: FontPackView = defaultFontPackView(FONT_PACK_MINIMAL);
  @Prop importing: boolean = false;
  onEnable: () => void = () => {};
  onPrimary: () => void = () => {};
  onPause: () => void = () => {};
  onMore: () => void = () => {};
  onRowActivate: () => void = () => {};

  private title(): string {
    return fontPackTitleText(this.packId);
  }

  private subtitle(): string {
    return fontPackViewSubtitle(this.packId, this.view, this.importing);
  }

  private subtitleColor(): Resource {
    if (this.view.state === 'corrupt' ||
      (this.view.state === 'paused' && isFontPackFailureMessage(this.view.message))) {
      return $r('app.color.text_danger');
    }
    return $r('app.color.text_secondary');
  }

  private packIcon(): Resource {
    if (this.packId === FONT_PACK_FULL) {
      return $r('app.media.ic_font_pack_layers_line');
    }
    if (this.packId === FONT_PACK_CUSTOM) {
      return $r('app.media.ic_font_import_line');
    }
    return $r('app.media.ic_font_pack_package_line');
  }

  private packTint(): Resource {
    if (this.packId === FONT_PACK_FULL) {
      return $r('app.color.settings_purple_fg');
    }
    if (this.packId === FONT_PACK_CUSTOM) {
      return $r('app.color.settings_green_fg');
    }
    return $r('app.color.settings_orange_fg');
  }

  private packTileBackground(): Resource {
    if (this.packId === FONT_PACK_FULL) {
      return $r('app.color.settings_purple_bg');
    }
    if (this.packId === FONT_PACK_CUSTOM) {
      return $r('app.color.settings_green_bg');
    }
    return $r('app.color.settings_orange_bg');
  }

  @Builder
  TrailingContent() {
    Row({ space: 4 }) {
      if (this.packId === FONT_PACK_CUSTOM && this.importing) {
        LoadingProgress()
          .width(20)
          .height(20)
          .color($r('app.color.brand_primary'))
          .margin({ right: 5 })
      } else if (this.view.state === 'ready') {
        if (this.view.enabled && this.view.installed) {
          FontActiveBadge()
        } else {
          FontPillButton({
            label: '启用',
            variant: 'soft',
            onTap: () => {
              this.onEnable();
            }
          })
        }
        FontIconButton({
          icon: $r('app.media.ic_more_line'),
          tint: $r('app.color.text_tertiary'),
          iconSize: 20,
          buttonSize: 32,
          label: `${this.title()}更多操作`,
          onTap: () => {
            this.onMore();
          }
        })
      } else if (this.view.state === 'downloading') {
        FontPillButton({
          label: '暂停',
          variant: 'soft',
          onTap: () => {
            this.onPause();
          }
        })
      } else if (this.view.state === 'paused') {
        FontPillButton({
          label: '继续',
          variant: 'soft',
          onTap: () => {
            this.onPrimary();
          }
        })
        FontIconButton({
          icon: $r('app.media.ic_more_line'),
          tint: $r('app.color.text_tertiary'),
          iconSize: 20,
          buttonSize: 32,
          label: `${this.title()}更多操作`,
          onTap: () => {
            this.onMore();
          }
        })
      } else if (this.view.state === 'corrupt') {
        FontPillButton({
          label: this.packId === FONT_PACK_CUSTOM ? '重新导入' : '重试',
          variant: 'danger',
          onTap: () => {
            this.onPrimary();
          }
        })
        FontIconButton({
          icon: $r('app.media.ic_more_line'),
          tint: $r('app.color.text_tertiary'),
          iconSize: 20,
          buttonSize: 32,
          label: `${this.title()}更多操作`,
          onTap: () => {
            this.onMore();
          }
        })
      } else if (this.view.state === 'verifying' || this.view.state === 'extracting') {
        LoadingProgress()
          .width(20)
          .height(20)
          .color($r('app.color.brand_primary'))
          .margin({ right: 5 })
      } else {
        FontPillButton({
          label: this.packId === FONT_PACK_CUSTOM ? '导入' : '下载',
          variant: 'primary',
          onTap: () => {
            this.onPrimary();
          }
        })
      }
    }
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Row({ space: 12 }) {
      Row({ space: 12 }) {
        FontTile({
          icon: this.packIcon(),
          tint: this.packTint(),
          tileBackground: this.packTileBackground()
        })
        Column({ space: 2 }) {
          Text(this.title())
            .fontSize(16)
            .lineHeight(24)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(this.subtitle())
            .fontSize(12)
            .lineHeight(18)
            .fontColor(this.subtitleColor())
            .animation({ duration: 200, curve: Curve.EaseInOut })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          if (fontPackHasProgressBar(this.view.state)) {
            Stack({ alignContent: Alignment.Start }) {
              Row()
                .width('100%')
                .height(3)
                .borderRadius(2)
                .backgroundColor($r('app.color.divider'))
              Row()
                .width(`${Math.max(0, Math.min(100, this.view.progress))}%`)
                .height(3)
                .borderRadius(2)
                .backgroundColor(this.view.state === 'paused'
                  ? $r('app.color.settings_orange_fg')
                  : $r('app.color.brand_primary'))
                .animation({ duration: 220, curve: Curve.EaseOut })
            }
            .width('100%')
            .height(3)
            .margin({ top: 5 })
            .borderRadius(2)
            .clip(true)
            .accessibilityLevel('no-hide-descendants')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .constraintSize({ minHeight: 50 })
      .alignItems(VerticalAlign.Center)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
      .accessibilityText(`${this.title()}，${this.subtitle()}`)
      .onClick(() => {
        this.onRowActivate();
      })

      this.TrailingContent()
    }
    .width('100%')
    .constraintSize({ minHeight: 74 })
    .padding({ left: 16, right: 10, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.bg_surface'))
  }
}

@Entry
@Component
struct FontPackSettings {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State enabledPackId: string = FONT_PACK_OFF;
  @State minimalView: FontPackView = defaultFontPackView(FONT_PACK_MINIMAL);
  @State fullView: FontPackView = defaultFontPackView(FONT_PACK_FULL);
  @State customView: FontPackView = defaultFontPackView(FONT_PACK_CUSTOM);
  @State loaded: boolean = false;
  @State notice: string = '';
  @State importItems: FontImportItem[] = [];
  @State importNotice: string = '';
  @State importing: boolean = false;
  @State committing: boolean = false;
  @State sheetVisible: boolean = false;
  @State sheetMode: string = '';
  @State sheetPackId: string = '';
  private manager: FontPackManager | undefined = undefined;
  private store: SettingsStore | undefined = undefined;
  private mainWindow: window.Window | undefined = undefined;
  private disposed: boolean = false;
  private checkingSetup: boolean = false;
  private leavingForOnboarding: boolean = false;
  private pendingReimport: boolean = false;

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.disposed = false;
    this.initImmersiveInsets();
    this.initManager();
  }

  onPageShow(): void {
    this.ensureImeSetup();
    if (this.loaded) {
      this.refreshViews();
    }
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.sheetVisible = false;
    this.sheetMode = '';
    this.sheetPackId = '';
    this.pendingReimport = false;
    if (this.manager !== undefined) {
      if (this.minimalView.state === 'downloading') {
        this.manager.pause(FONT_PACK_MINIMAL);
      }
      if (this.fullView.state === 'downloading') {
        this.manager.pause(FONT_PACK_FULL);
      }
      if (!this.committing && this.importItems.length > 0) {
        this.manager.cancelImport();
      }
    }
    if (this.mainWindow !== undefined) {
      try {
        this.mainWindow.off('avoidAreaChange');
      } catch (_error) {
        // Ignore listener cleanup failures during page teardown.
      }
    }
  }

  private async ensureImeSetup(): Promise<void> {
    if (this.checkingSetup || this.leavingForOnboarding) {
      return;
    }
    this.checkingSetup = true;
    try {
      this.leavingForOnboarding = await redirectToOnboardingIfNeeded(
        this.getUIContext(), this.uiContext().abilityInfo.bundleName);
    } catch (_error) {
      this.leavingForOnboarding = false;
    } finally {
      this.checkingSetup = false;
    }
  }

  private async initManager(): Promise<void> {
    try {
      const context = this.uiContext();
      const storage = await resolveStorageRoot(context);
      if (this.disposed) {
        return;
      }
      if (storage.shared) {
        migrateLegacyStorage(context.filesDir, storage.root, false);
      }
      this.store = new SettingsStore(configDirectory(storage.root));
      const settings = this.store.load();
      this.enabledPackId = normalizeFontPackId(settings.candidateFontPackId);
      const manager = new FontPackManager(storage.root, () => {
        if (!this.disposed) {
          this.refreshViews();
        }
      });
      this.manager = manager;
      manager.setEnabledPackId(this.enabledPackId);
      await manager.initialize();
      if (this.disposed) {
        return;
      }
      this.loaded = true;
      this.refreshViews();
      this.reconcileEnabledPack();
    } catch (error) {
      this.notice = '字体包管理初始化失败，请返回后重试';
      hilog.warn(DOMAIN, TAG, 'init font pack manager failed: %{public}s',
        (error as Error).message);
    }
  }

  private refreshViews(): void {
    if (this.manager === undefined) {
      return;
    }
    this.minimalView = this.manager.view(FONT_PACK_MINIMAL);
    this.fullView = this.manager.view(FONT_PACK_FULL);
    this.customView = this.manager.view(FONT_PACK_CUSTOM);
  }

  private reconcileEnabledPack(): void {
    if (this.manager === undefined || this.enabledPackId === FONT_PACK_OFF) {
      return;
    }
    if (!this.manager.isInstalled(this.enabledPackId)) {
      this.persistEnabled(FONT_PACK_OFF);
      this.notice = '原字体包文件缺失，已回退为系统字体';
    }
  }

  private persistEnabled(packId: string): void {
    if (this.store === undefined) {
      return;
    }
    try {
      const next = withCandidateFontPackId(this.store.load(), packId);
      this.store.save(next);
      this.enabledPackId = next.candidateFontPackId;
      if (this.manager !== undefined) {
        this.manager.setEnabledPackId(this.enabledPackId);
      }
      this.refreshViews();
    } catch (_error) {
      this.showToast('字体设置保存失败，请重试');
    }
  }

  private viewFor(packId: string): FontPackView {
    if (packId === FONT_PACK_MINIMAL) {
      return this.minimalView;
    }
    if (packId === FONT_PACK_FULL) {
      return this.fullView;
    }
    return this.customView;
  }

  private onEnable(packId: string): void {
    if (packId === this.enabledPackId) {
      return;
    }
    if (packId !== FONT_PACK_OFF) {
      const view = this.viewFor(packId);
      if (view.state !== 'ready' || !view.installed) {
        this.showToast('请先下载或导入该字体包');
        return;
      }
    }
    this.persistEnabled(packId);
    this.showToast(packId === FONT_PACK_OFF
      ? '已切换为系统字体' : `已启用${fontPackDisplayName(packId)}，返回键盘后自动生效`);
  }

  private onSystemRowTap(): void {
    if (this.enabledPackId !== FONT_PACK_OFF) {
      this.onEnable(FONT_PACK_OFF);
    }
  }

  private onPackRowTap(packId: string): void {
    if (packId === FONT_PACK_CUSTOM && this.importing) {
      return;
    }
    const view = this.viewFor(packId);
    if (view.state === 'ready' && view.installed && !view.enabled) {
      this.onEnable(packId);
    }
  }

  private downloadAndEnable(packId: string): void {
    if (this.manager === undefined) {
      return;
    }
    const manager = this.manager;
    this.notice = '';
    manager.download(packId).then(() => {
      if (this.disposed || this.manager !== manager) {
        return;
      }
      const view = manager.view(packId);
      if (view.state === 'ready' && view.installed) {
        this.persistEnabled(packId);
        this.showToast(`${fontPackDisplayName(packId)}已启用，返回键盘后自动生效`);
      } else if (view.message.indexOf('下载失败') >= 0) {
        this.notice = view.message;
      }
      this.refreshViews();
    }).catch((error: Error) => {
      if (this.disposed) {
        return;
      }
      this.notice = `下载失败：${error.message}`;
      this.refreshViews();
    });
  }

  private pauseDownload(packId: string): void {
    if (this.manager === undefined) {
      return;
    }
    this.manager.pause(packId);
    this.refreshViews();
  }

  private onPackPrimaryTap(packId: string): void {
    if (this.manager === undefined) {
      this.showToast('字体包管理尚未就绪');
      return;
    }
    if (packId === FONT_PACK_CUSTOM) {
      this.pickImportFiles();
      return;
    }
    this.downloadAndEnable(packId);
  }

  private openPackMenu(packId: string): void {
    this.sheetMode = SHEET_MODE_MENU;
    this.sheetPackId = packId;
    this.sheetVisible = true;
  }

  private closeSheet(): void {
    this.sheetVisible = false;
  }

  private handleSheetDisappear(): void {
    const wasImport = this.sheetMode === SHEET_MODE_IMPORT;
    const shouldReimport = this.pendingReimport;
    this.pendingReimport = false;
    this.sheetVisible = false;
    this.sheetMode = '';
    this.sheetPackId = '';
    if (wasImport) {
      this.cancelImport();
    } else if (shouldReimport && !this.disposed) {
      this.pickImportFiles();
    }
  }

  private onReimportFromMenu(): void {
    this.pendingReimport = true;
    this.sheetVisible = false;
  }

  private deletePackFromSheet(packId: string): void {
    this.sheetMode = '';
    this.sheetPackId = '';
    this.sheetVisible = false;
    this.deletePack(packId);
  }

  private deletePack(packId: string): void {
    if (this.manager === undefined) {
      return;
    }
    const wasActive = this.enabledPackId === packId;
    this.manager.remove(packId);
    if (packId === FONT_PACK_CUSTOM) {
      this.importItems = [];
      this.importNotice = '';
    }
    if (wasActive) {
      this.persistEnabled(FONT_PACK_OFF);
    } else {
      this.refreshViews();
    }
    this.showToast(wasActive
      ? `${fontPackDisplayName(packId)}已移除，已切换为系统字体`
      : `${fontPackDisplayName(packId)}已移除`);
  }

  private async pickImportFiles(): Promise<void> {
    if (this.disposed || this.manager === undefined || this.importing || this.committing) {
      return;
    }
    const options: picker.DocumentSelectOptions = {
      maxSelectNumber: FONT_PACK_MAX_FONTS,
      fileSuffixFilters: [
        '字体文件 (.ttf, .otf, .ttc)|.ttf,.otf,.ttc',
        '字体压缩包 (.zip)|.zip'
      ]
    };
    const documentPicker = new picker.DocumentViewPicker(this.uiContext());
    let uris: string[] = [];
    try {
      uris = await documentPicker.select(options);
    } catch (_error) {
      return;
    }
    if (uris.length === 0 || this.disposed || this.manager === undefined) {
      return;
    }
    const manager = this.manager;
    this.importing = true;
    this.importItems = [];
    this.importNotice = '';
    try {
      const draft: FontImportDraft = await manager.prepareImport(uris);
      if (this.disposed || this.manager !== manager) {
        return;
      }
      this.importItems = draft.items;
      this.importNotice = draft.skipped > 0
        ? `已读取 ${draft.items.length} 个字体，跳过 ${draft.skipped} 个无效文件`
        : '';
      this.sheetMode = SHEET_MODE_IMPORT;
      this.sheetPackId = FONT_PACK_CUSTOM;
      this.sheetVisible = true;
    } catch (error) {
      if (this.disposed || this.manager !== manager) {
        return;
      }
      const message = `导入失败：${(error as Error).message}`;
      this.importNotice = message;
      this.showToast(message);
    } finally {
      if (!this.disposed) {
        this.importing = false;
      }
    }
  }

  private cancelImport(): void {
    if (this.manager !== undefined) {
      this.manager.cancelImport();
    }
    this.importItems = [];
    this.importNotice = '';
  }

  private moveImportItem(index: number, delta: number): void {
    const target = index + delta;
    if (target < 0 || target >= this.importItems.length) {
      return;
    }
    const next = this.importItems.slice();
    const item = next[index];
    next[index] = next[target];
    next[target] = item;
    this.importItems = next;
  }

  private removeImportItem(index: number): void {
    if (index < 0 || index >= this.importItems.length) {
      return;
    }
    const next = this.importItems.slice();
    next.splice(index, 1);
    this.importItems = next;
  }

  private async commitImport(): Promise<void> {
    if (this.manager === undefined || this.importing || this.committing ||
      this.importItems.length === 0) {
      return;
    }
    const manager = this.manager;
    this.committing = true;
    this.importNotice = '';
    try {
      await manager.commitImport(this.importItems);
      if (this.disposed || this.manager !== manager) {
        return;
      }
      this.sheetVisible = false;
      this.persistEnabled(FONT_PACK_CUSTOM);
      this.refreshViews();
      this.showToast('自定义字体包已导入并启用，返回键盘后自动生效');
    } catch (error) {
      if (this.disposed || this.manager !== manager) {
        return;
      }
      this.importNotice = `保存失败：${(error as Error).message}`;
    } finally {
      if (!this.disposed) {
        this.committing = false;
      }
    }
  }

  private messageColor(message: string): Resource {
    if (isFontPackFailureMessage(message)) {
      return $r('app.color.text_danger');
    }
    if (message.indexOf('跳过') >= 0) {
      return $r('app.color.text_warning');
    }
    return $r('app.color.text_secondary');
  }

  private sheetPackSubtitle(): string {
    if (this.sheetPackId.length === 0) {
      return '';
    }
    return fontPackViewSubtitle(this.sheetPackId, this.viewFor(this.sheetPackId), this.importing);
  }

  private importListHeight(): number {
    const count = this.importItems.length;
    if (count <= 0) {
      return 0;
    }
    const height = count * 58 + Math.max(0, count - 1);
    return Math.min(360, height);
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (_error) {
      // Ignore toast failures when the UI context is unavailable.
    }
  }

  private applyAvoidArea(type: window.AvoidAreaType, area: window.AvoidArea): void {
    const uiContext = this.getUIContext();
    if (type === window.AvoidAreaType.TYPE_SYSTEM) {
      this.statusBarHeight = uiContext.px2vp(area.topRect.height);
      this.systemBottomHeight = uiContext.px2vp(area.bottomRect.height);
    } else if (type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
      this.navigationIndicatorHeight = uiContext.px2vp(area.bottomRect.height);
    }
  }

  private navigationInset(): number {
    return Math.max(this.systemBottomHeight, this.navigationIndicatorHeight);
  }

  private async initImmersiveInsets(): Promise<void> {
    try {
      const mainWindow = await window.getLastWindow(this.uiContext());
      this.mainWindow = mainWindow;
      this.applyAvoidArea(window.AvoidAreaType.TYPE_SYSTEM,
        mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM));
      this.applyAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR,
        mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR));
      mainWindow.on('avoidAreaChange', (data: window.AvoidAreaOptions) => {
        this.applyAvoidArea(data.type, data.area);
      });
    } catch (_error) {
      // Fall back to the system safe area if avoid-area querying is unavailable.
    }
  }

  @Builder
  RowDivider() {
    Divider()
      .strokeWidth(1)
      .color($r('app.color.divider'))
      .margin({ left: 64, right: 16 })
  }

  @Builder
  PendingImportRow(item: FontImportItem, index: number) {
    Row({ space: 10 }) {
      Text(`${index + 1}`)
        .width(22)
        .height(22)
        .borderRadius(11)
        .backgroundColor($r('app.color.bg_surface'))
        .fontSize(11)
        .lineHeight(22)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
      Column({ space: 1 }) {
        Text(item.file)
          .fontSize(13)
          .lineHeight(20)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(`${formatFontPackBytes(item.size)}${item.license.length > 0 ? ` · ${item.license}` : ''}`)
          .fontSize(11)
          .lineHeight(16)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Row({ space: 0 }) {
        FontIconButton({
          icon: $r('app.media.ic_chevron_up_line'),
          tint: $r('app.color.text_secondary'),
          iconSize: 16,
          buttonSize: 30,
          isEnabled: index > 0,
          label: '上移',
          onTap: () => {
            this.moveImportItem(index, -1);
          }
        })
        FontIconButton({
          icon: $r('app.media.ic_chevron_down_line'),
          tint: $r('app.color.text_secondary'),
          iconSize: 16,
          buttonSize: 30,
          isEnabled: index < this.importItems.length - 1,
          label: '下移',
          onTap: () => {
            this.moveImportItem(index, 1);
          }
        })
        FontIconButton({
          icon: $r('app.media.ic_close_line'),
          tint: $r('app.color.text_tertiary'),
          iconSize: 16,
          buttonSize: 30,
          label: '移除',
          onTap: () => {
            this.removeImportItem(index);
          }
        })
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .constraintSize({ minHeight: 58 })
    .padding({ left: 12, right: 6, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  MenuSheetContent() {
    Column({ space: 12 }) {
      Column({ space: 4 }) {
        Text(fontPackTitleText(this.sheetPackId))
          .fontSize(19)
          .lineHeight(27)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.sheetPackSubtitle())
          .fontSize(13)
          .lineHeight(19)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 4, right: 4 })

      Column() {
        if (this.sheetPackId === FONT_PACK_CUSTOM) {
          Row({ space: 12 }) {
            LineIcon({
              icon: $r('app.media.ic_font_import_line'),
              tint: $r('app.color.text_secondary'),
              iconSize: 20
            })
            Text('重新导入本地字体')
              .fontSize(15)
              .lineHeight(22)
              .fontColor($r('app.color.text_primary'))
          }
          .width('100%')
          .height(52)
          .padding({ left: 16, right: 16 })
          .alignItems(VerticalAlign.Center)
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
          .accessibilityText('重新导入本地字体')
          .onClick(() => {
            this.onReimportFromMenu();
          })
          Divider()
            .strokeWidth(1)
            .color($r('app.color.divider'))
        }

        Row({ space: 12 }) {
          LineIcon({
            icon: $r('app.media.ic_delete_line'),
            tint: $r('app.color.text_danger'),
            iconSize: 20
          })
          Text('移除字体包')
            .fontSize(15)
            .lineHeight(22)
            .fontColor($r('app.color.text_danger'))
        }
        .width('100%')
        .height(52)
        .padding({ left: 16, right: 16 })
        .alignItems(VerticalAlign.Center)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
        .accessibilityText('移除字体包')
        .onClick(() => {
          this.deletePackFromSheet(this.sheetPackId);
        })
      }
      .width('100%')
      .borderRadius(16)
      .backgroundColor($r('app.color.bg_surface_nested'))
      .clip(true)

      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Text('取消')
          .fontSize(14)
          .lineHeight(20)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .height(44)
      .borderRadius(22)
      .backgroundColor($r('app.color.bg_surface_nested'))
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.985 })
      .accessibilityText('取消')
      .onClick(() => {
        this.closeSheet();
      })
    }
    .width('100%')
    .padding({
      left: 16,
      right: 16,
      top: SHEET_CONTENT_TOP_PADDING,
      bottom: SHEET_CONTENT_BOTTOM_PADDING + this.navigationInset()
    })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ImportSheetContent() {
    Column({ space: 12 }) {
      Column({ space: 4 }) {
        Text('导入本地字体')
          .fontSize(19)
          .lineHeight(27)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        Text(this.importItems.length > 0
          ? `已选择 ${this.importItems.length} 个字体 · 可上下调整`
          : '支持 .ttf / .otf / .ttc 字体文件或 .zip 压缩包')
          .fontSize(13)
          .lineHeight(19)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 4, right: 4 })

      if (this.importItems.length > 0) {
        Scroll() {
          Column() {
            ForEach(this.importItems, (item: FontImportItem, index: number) => {
              this.PendingImportRow(item, index)
              if (index < this.importItems.length - 1) {
                Divider()
                  .strokeWidth(1)
                  .color($r('app.color.divider'))
                  .margin({ left: 42, right: 10 })
              }
            }, (item: FontImportItem, index: number) => `${index}-${item.file}-${item.sha256}`)
          }
          .width('100%')
        }
        .width('100%')
        .height(this.importListHeight())
        .scrollable(ScrollDirection.Vertical)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .borderRadius(15)
        .backgroundColor($r('app.color.bg_surface_nested'))
        .clip(true)
      } else {
        Text('还没有选择字体文件')
          .width('100%')
          .constraintSize({ minHeight: 58 })
          .padding({ left: 12, right: 12, top: 18, bottom: 18 })
          .fontSize(13)
          .lineHeight(20)
          .fontColor($r('app.color.text_tertiary'))
          .borderRadius(15)
          .backgroundColor($r('app.color.bg_surface_nested'))
      }

      if (this.importNotice.length > 0) {
        Text(this.importNotice)
          .width('100%')
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.messageColor(this.importNotice))
          .padding({ left: 4, right: 4 })
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }

      Row({ space: 10 }) {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text('取消')
            .fontSize(14)
            .lineHeight(20)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .textAlign(TextAlign.Center)
        }
        .layoutWeight(1)
        .height(44)
        .borderRadius(22)
        .backgroundColor($r('app.color.bg_surface_nested'))
        .enabled(!this.committing)
        .opacity(this.committing ? 0.45 : 1)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.985 })
        .onClick(() => {
          this.closeSheet();
        })

        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text(this.committing ? '正在保存…' : '导入并启用')
            .fontSize(14)
            .lineHeight(20)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_inverse'))
            .textAlign(TextAlign.Center)
        }
        .layoutWeight(1)
        .height(44)
        .borderRadius(22)
        .backgroundColor($r('app.color.brand_primary'))
        .enabled(!this.committing && this.importItems.length > 0)
        .opacity(!this.committing && this.importItems.length > 0 ? 1 : 0.45)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.985 })
        .onClick(() => {
          this.commitImport();
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ top: 2 })
    }
    .width('100%')
    .padding({
      left: 16,
      right: 16,
      top: SHEET_CONTENT_TOP_PADDING,
      bottom: SHEET_CONTENT_BOTTOM_PADDING + this.navigationInset()
    })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  FontSheetBuilder() {
    Column() {
      if (this.sheetMode === SHEET_MODE_IMPORT) {
        this.ImportSheetContent()
      } else {
        this.MenuSheetContent()
      }
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_surface'))
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column() {
          if (!this.loaded && this.notice.length === 0) {
            LoadingProgress()
              .width(32)
              .height(32)
              .color($r('app.color.brand_primary'))
              .margin({ top: 48 })
          } else {
            if (this.notice.length > 0) {
              Text(this.notice)
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_danger'))
                .width('100%')
                .padding({ left: 16, right: 16, bottom: 10 })
            }

            Text('字体来源')
              .fontSize(14)
              .lineHeight(21)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
              .padding({ left: 16, right: 16 })
              .margin({ bottom: 8 })

            Column() {
              SystemFontSourceRow({
                active: this.enabledPackId === FONT_PACK_OFF,
                onEnable: () => {
                  this.onEnable(FONT_PACK_OFF);
                },
                onRowActivate: () => {
                  this.onSystemRowTap();
                }
              })
              this.RowDivider()
              FontSourceRow({
                packId: FONT_PACK_MINIMAL,
                view: this.minimalView,
                onEnable: () => {
                  this.onEnable(FONT_PACK_MINIMAL);
                },
                onPrimary: () => {
                  this.onPackPrimaryTap(FONT_PACK_MINIMAL);
                },
                onPause: () => {
                  this.pauseDownload(FONT_PACK_MINIMAL);
                },
                onMore: () => {
                  this.openPackMenu(FONT_PACK_MINIMAL);
                },
                onRowActivate: () => {
                  this.onPackRowTap(FONT_PACK_MINIMAL);
                }
              })
              this.RowDivider()
              FontSourceRow({
                packId: FONT_PACK_FULL,
                view: this.fullView,
                onEnable: () => {
                  this.onEnable(FONT_PACK_FULL);
                },
                onPrimary: () => {
                  this.onPackPrimaryTap(FONT_PACK_FULL);
                },
                onPause: () => {
                  this.pauseDownload(FONT_PACK_FULL);
                },
                onMore: () => {
                  this.openPackMenu(FONT_PACK_FULL);
                },
                onRowActivate: () => {
                  this.onPackRowTap(FONT_PACK_FULL);
                }
              })
              this.RowDivider()
              FontSourceRow({
                packId: FONT_PACK_CUSTOM,
                view: this.customView,
                importing: this.importing,
                onEnable: () => {
                  this.onEnable(FONT_PACK_CUSTOM);
                },
                onPrimary: () => {
                  this.onPackPrimaryTap(FONT_PACK_CUSTOM);
                },
                onPause: () => {
                  this.pauseDownload(FONT_PACK_CUSTOM);
                },
                onMore: () => {
                  this.openPackMenu(FONT_PACK_CUSTOM);
                },
                onRowActivate: () => {
                  this.onPackRowTap(FONT_PACK_CUSTOM);
                }
              })
            }
            .width('100%')
            .backgroundColor($r('app.color.bg_surface'))
            .borderRadius(16)
            .clip(true)

            Text('字体包保存在本机输入法共享沙箱中，不会上传。导入的字体版权请自行确认')
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
              .padding({ left: 16, right: 16, top: 14 })
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: 720 })
        .padding({
          left: 16,
          right: 16,
          top: this.statusBarHeight + SETTINGS_HEADER_CONTENT_TOP_INSET,
          bottom: 24 + this.navigationInset()
        })
      }
      .width('100%')
      .height('100%')
      .scrollable(ScrollDirection.Vertical)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
      .edgeEffect(EdgeEffect.Spring)

      SettingsImmersiveHeader({
        title: '候选字体',
        topInset: this.statusBarHeight,
        onBack: () => {
          navigateBackFromMainApp(this.getUIContext());
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
    .bindSheet($$this.sheetVisible, this.FontSheetBuilder(), {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: false,
      backgroundColor: $r('app.color.bg_surface'),
      maskColor: $r('app.color.bg_scrim'),
      preferType: SheetType.BOTTOM,
      shouldDismiss: (sheetDismiss: SheetDismiss) => {
        if (this.committing) {
          return;
        }
        this.sheetVisible = false;
        sheetDismiss.dismiss();
      },
      onDisappear: () => {
        this.handleSheetDisappear();
      }
    })
  }
}
