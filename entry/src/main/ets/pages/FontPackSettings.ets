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
  fontPackStateLabel,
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

@Component
struct FontPackPrimaryButton {
  @Prop label: string = '';
  @Prop progressMode: boolean = false;
  @Prop active: boolean = false;
  @Prop progress: number = 0;
  @Prop justReady: boolean = false;
  @Prop checkScale: number = 0.4;
  @Prop showSpinner: boolean = false;
  onTap: () => void = () => {};

  private buttonBackground(): Resource {
    if (this.justReady) {
      return $r('app.color.success_primary');
    }
    if (this.progressMode || this.active) {
      return $r('app.color.brand_soft');
    }
    return $r('app.color.brand_primary');
  }

  private labelColor(): Resource {
    if (this.progressMode || this.active) {
      return $r('app.color.brand_primary');
    }
    return $r('app.color.text_inverse');
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Start }) {
        Stack()
          .width('100%')
          .height('100%')
          .borderRadius(24)
          .backgroundColor(this.buttonBackground())
          .animation({ duration: 260, curve: Curve.EaseInOut })
        if (this.progressMode && !this.justReady) {
          Row()
            .width(`${Math.max(0, Math.min(100, this.progress))}%`)
            .height('100%')
            .linearGradient({
              angle: 90,
              colors: [[$r('app.color.brand_muted'), 0], [$r('app.color.brand_muted'), 1]]
            })
            .animation({ duration: 240, curve: Curve.EaseOut })
        }
      }
      .width(this.justReady ? '48vp' : '100%')
      .height(48)
      .borderRadius(24)
      .clip(true)
      .animation({ duration: 280, curve: Curve.EaseInOut })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: this.active ? 1 : 0.98 })

      Row({ space: 0 }) {
        if (this.justReady) {
          Row() {
            LineIcon({
              icon: $r('app.media.ic_check_line'),
              tint: $r('app.color.text_inverse'),
              iconSize: 24
            })
          }
          .scale({ x: this.checkScale, y: this.checkScale })
          .animation({ duration: 260, curve: Curve.EaseOut })
        } else {
          Row() {
            LineIcon({
              icon: $r('app.media.ic_check_line'),
              tint: $r('app.color.brand_primary'),
              iconSize: 18
            })
          }
          .width(this.active ? 18 : 0)
          .height(24)
          .margin({ right: this.active ? 8 : 0 })
          .opacity(this.active ? 1 : 0)
          .clip(true)
          .animation({ duration: 220, curve: Curve.EaseInOut })
          if (this.showSpinner) {
            LoadingProgress()
              .width(18)
              .height(18)
              .margin({ right: 8 })
              .color($r('app.color.brand_primary'))
          }
          Text(this.label)
            .fontSize(16)
            .lineHeight(24)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.labelColor())
            .animation({ duration: 220, curve: Curve.EaseInOut })
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: this.justReady ? 0 : 20, right: this.justReady ? 0 : 20 })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(48)
    .accessibilityText(this.justReady ? '字体包已就绪' : this.label)
    .onClick(() => {
      if (this.justReady) {
        return;
      }
      this.onTap();
    })
  }
}

@Component
struct FontPackCard {
  @Prop packId: string = '';
  @Prop view: FontPackView = defaultFontPackView(FONT_PACK_OFF);
  @Prop fontFiles: string = '';
  @Prop justReady: boolean = false;
  @Prop checkScale: number = 0.4;
  @Prop confirmDeleteId: string = '';
  onPrimary: () => void = () => {};
  onDelete: () => void = () => {};
  onCancelDelete: () => void = () => {};

  private title(): string {
    const descriptor = builtinFontPackDescriptor(this.packId);
    return descriptor === null ? fontPackDisplayName(this.packId) : descriptor.name;
  }

  private subtitle(): string {
    if (this.packId === FONT_PACK_CUSTOM) {
      return this.view.installed
        ? `${this.view.fontCount} 个字体 · 本地导入`
        : '从本地字体文件或压缩包导入';
    }
    return fontPackSummary(this.packId);
  }

  private stateLabel(): string {
    if (this.packId === FONT_PACK_CUSTOM && this.view.state === 'absent') {
      return '未导入';
    }
    return fontPackStateLabel(this.view.state);
  }

  private progressMode(): boolean {
    return this.view.state === 'downloading' || this.view.state === 'paused' ||
      this.view.state === 'verifying' || this.view.state === 'extracting';
  }

  private primaryLabel(): string {
    switch (this.view.state) {
      case 'downloading':
        return `下载中 ${this.view.progress}% · ${this.formatBytes(this.view.downloaded)} / ${this.formatBytes(this.view.total)}`;
      case 'paused':
        return `继续下载 · ${this.view.progress}%`;
      case 'verifying':
        return '正在校验字体包完整性…';
      case 'extracting':
        return '正在解压字体包…';
      case 'ready':
        return this.view.enabled ? '已启用' : '启用';
      case 'corrupt':
        return this.packId === FONT_PACK_CUSTOM ? '重新导入' : '重新下载';
      default:
        return this.packId === FONT_PACK_CUSTOM ? '选择字体导入' : '下载并启用';
    }
  }

  private deleteAvailable(): boolean {
    return this.view.state === 'paused' || this.view.state === 'ready' ||
      this.view.state === 'corrupt';
  }

  private deleteButtonWidth(): number {
    if (!this.deleteAvailable()) {
      return 0;
    }
    return this.confirmDeleteId === this.packId ? 128 : 48;
  }

  private stateTextColor(): Resource {
    if (this.view.state === 'ready') {
      return $r('app.color.brand_primary');
    }
    if (this.view.state === 'corrupt') {
      return $r('app.color.text_danger');
    }
    if (this.view.state === 'downloading' || this.view.state === 'verifying' ||
      this.view.state === 'extracting') {
      return $r('app.color.brand_primary');
    }
    if (this.view.state === 'paused') {
      return $r('app.color.text_warning');
    }
    return $r('app.color.text_secondary');
  }

  private stateBackgroundColor(): Resource {
    if (this.view.state === 'ready') {
      return $r('app.color.brand_soft');
    }
    if (this.view.state === 'corrupt') {
      return $r('app.color.danger_soft');
    }
    if (this.view.state === 'downloading' || this.view.state === 'verifying' ||
      this.view.state === 'extracting') {
      return $r('app.color.brand_soft');
    }
    if (this.view.state === 'paused') {
      return $r('app.color.warning_soft');
    }
    return $r('app.color.bg_surface_nested');
  }

  private messageColor(): Resource {
    return this.view.message.indexOf('失败') >= 0 || this.view.message.indexOf('异常') >= 0 ||
      this.view.message.indexOf('无效') >= 0
      ? $r('app.color.text_danger') : $r('app.color.text_secondary');
  }

  private formatBytes(bytes: number): string {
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

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text(this.title())
            .fontSize(16)
            .lineHeight(24)
            .fontColor($r('app.color.text_primary'))
          Text(this.subtitle())
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (this.view.enabled && this.view.state === 'ready') {
          Text('使用中')
            .fontSize(11)
            .lineHeight(16)
            .fontColor($r('app.color.text_inverse'))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor($r('app.color.brand_primary'))
            .borderRadius(8)
            .transition(TransitionEffect.OPACITY.animation({
              duration: 200,
              curve: Curve.EaseInOut
            }))
        }
        Text(this.stateLabel())
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.stateTextColor())
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .backgroundColor(this.stateBackgroundColor())
          .borderRadius(8)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.fontFiles.length > 0) {
        Text(`字体顺序：${this.fontFiles}`)
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
      }

      if (this.view.message.length > 0) {
        Text(this.view.message)
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.messageColor())
          .width('100%')
      }

      Row({ space: 0 }) {
        if (this.confirmDeleteId === this.packId && this.deleteAvailable()) {
          Button({ type: ButtonType.Normal, stateEffect: true }) {
            Text('取消')
              .fontSize(16)
              .lineHeight(24)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .textAlign(TextAlign.Center)
          }
          .layoutWeight(1)
          .height(48)
          .borderRadius(24)
          .backgroundColor($r('app.color.bg_control'))
          .border({ width: 1, color: $r('app.color.divider'), radius: 24 })
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
          .accessibilityText('取消删除')
          .onClick(() => {
            this.onCancelDelete();
          })
        } else {
          Stack() {
            FontPackPrimaryButton({
              label: this.primaryLabel(),
              progressMode: this.progressMode(),
              active: this.view.state === 'ready' && this.view.enabled,
              progress: this.view.progress,
              justReady: this.justReady,
              checkScale: this.checkScale,
              showSpinner: this.view.state === 'downloading' ||
                this.view.state === 'verifying' || this.view.state === 'extracting',
              onTap: () => {
                this.onPrimary();
              }
            })
          }
          .layoutWeight(1)
        }

        Button({ type: ButtonType.Normal, stateEffect: true }) {
          if (this.confirmDeleteId === this.packId) {
            Text('确认删除')
              .fontSize(14)
              .lineHeight(21)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_danger'))
              .textAlign(TextAlign.Center)
          } else {
            LineIcon({
              icon: $r('app.media.ic_delete_line'),
              tint: $r('app.color.text_danger'),
              iconSize: 20
            })
          }
        }
        .width(this.deleteButtonWidth())
        .height(48)
        .margin({ left: this.deleteAvailable() ? 10 : 0 })
        .borderRadius(24)
        .backgroundColor($r('app.color.danger_soft'))
        .clip(true)
        .opacity(this.deleteAvailable() ? 1 : 0)
        .enabled(this.deleteAvailable())
        .animation({ duration: 220, curve: Curve.EaseInOut })
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.94 })
        .accessibilityText(this.confirmDeleteId === this.packId ? '确认删除字体包' : '删除字体包')
        .onClick(() => {
          this.onDelete();
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(16)
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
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
  @State confirmDeleteId: string = '';
  @State importItems: FontImportItem[] = [];
  @State importNotice: string = '';
  @State importing: boolean = false;
  @State committing: boolean = false;
  @State justReadyPackId: string = '';
  @State readyCheckScale: number = 0.4;
  private manager: FontPackManager | undefined = undefined;
  private store: SettingsStore | undefined = undefined;
  private mainWindow: window.Window | undefined = undefined;
  private disposed: boolean = false;
  private checkingSetup: boolean = false;
  private leavingForOnboarding: boolean = false;
  private readyTimer: number = -1;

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
    this.cancelReadyAnimation();
    if (this.manager !== undefined) {
      if (this.minimalView.state === 'downloading') {
        this.manager.pause(FONT_PACK_MINIMAL);
      }
      if (this.fullView.state === 'downloading') {
        this.manager.pause(FONT_PACK_FULL);
      }
      if (this.importItems.length > 0) {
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
    const previousMinimal = this.minimalView.state;
    const previousFull = this.fullView.state;
    const previousCustom = this.customView.state;
    const nextMinimal = this.manager.view(FONT_PACK_MINIMAL);
    const nextFull = this.manager.view(FONT_PACK_FULL);
    const nextCustom = this.manager.view(FONT_PACK_CUSTOM);
    this.minimalView = nextMinimal;
    this.fullView = nextFull;
    this.customView = nextCustom;
    if (this.justReadyPackId.length > 0 &&
      this.viewFor(this.justReadyPackId).state !== 'ready') {
      this.cancelReadyAnimation();
    }
    if (nextMinimal.state === 'ready' && this.isProgressState(previousMinimal)) {
      this.playReadyAnimation(FONT_PACK_MINIMAL);
    } else if (nextFull.state === 'ready' && this.isProgressState(previousFull)) {
      this.playReadyAnimation(FONT_PACK_FULL);
    } else if (this.committing && nextCustom.state === 'ready' && previousCustom !== 'ready') {
      this.playReadyAnimation(FONT_PACK_CUSTOM);
    }
  }

  private isProgressState(state: string): boolean {
    return state === 'downloading' || state === 'paused' ||
      state === 'verifying' || state === 'extracting';
  }

  private playReadyAnimation(packId: string): void {
    if (this.readyTimer >= 0) {
      clearTimeout(this.readyTimer);
    }
    this.justReadyPackId = packId;
    this.readyCheckScale = 0.4;
    setTimeout(() => {
      if (this.disposed) {
        return;
      }
      this.readyCheckScale = 1.0;
    }, 20);
    this.readyTimer = setTimeout(() => {
      this.readyTimer = -1;
      if (this.disposed) {
        return;
      }
      this.justReadyPackId = '';
    }, 1000);
  }

  private cancelReadyAnimation(): void {
    if (this.readyTimer >= 0) {
      clearTimeout(this.readyTimer);
      this.readyTimer = -1;
    }
    if (this.justReadyPackId.length > 0) {
      this.justReadyPackId = '';
    }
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
    if (packId !== FONT_PACK_OFF) {
      const view = this.viewFor(packId);
      if (view.state !== 'ready' || !view.installed) {
        this.showToast('请先下载或导入该字体包');
        return;
      }
    }
    this.confirmDeleteId = '';
    this.persistEnabled(packId);
    this.showToast(packId === FONT_PACK_OFF
      ? '已切换为系统字体' : `已启用${fontPackDisplayName(packId)}，返回键盘后自动生效`);
  }

  private onPrimaryTap(packId: string): void {
    if (this.manager === undefined) {
      this.showToast('字体包管理尚未就绪');
      return;
    }
    const view = this.viewFor(packId);
    if (view.state === 'ready' && view.enabled && view.installed) {
      return;
    }
    if (view.state === 'downloading') {
      this.manager.pause(packId);
      this.refreshViews();
      return;
    }
    if (view.state === 'verifying' || view.state === 'extracting') {
      return;
    }
    if (packId === FONT_PACK_CUSTOM) {
      if (view.state === 'ready' && view.installed) {
        this.onEnable(packId);
      } else {
        this.pickImportFiles();
      }
      return;
    }
    if (view.state === 'ready' && view.installed) {
      this.onEnable(packId);
      return;
    }
    this.downloadAndEnable(packId);
  }

  private downloadAndEnable(packId: string): void {
    if (this.manager === undefined) {
      return;
    }
    const manager = this.manager;
    this.confirmDeleteId = '';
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

  private onDeleteTap(packId: string): void {
    if (this.manager === undefined) {
      return;
    }
    if (this.confirmDeleteId !== packId) {
      this.confirmDeleteId = packId;
      return;
    }
    this.confirmDeleteId = '';
    this.manager.remove(packId);
    if (this.enabledPackId === packId) {
      this.persistEnabled(FONT_PACK_OFF);
    } else {
      this.refreshViews();
    }
    this.showToast(`${fontPackDisplayName(packId)}已删除`);
  }

  private async pickImportFiles(): Promise<void> {
    if (this.manager === undefined || this.importing || this.committing) {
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
    this.importNotice = '正在读取字体文件…';
    try {
      const draft: FontImportDraft = await manager.prepareImport(uris);
      if (this.disposed || this.manager !== manager) {
        return;
      }
      this.importItems = draft.items;
      this.importNotice = draft.skipped > 0
        ? `已读取 ${draft.items.length} 个字体，跳过 ${draft.skipped} 个无效文件`
        : `已读取 ${draft.items.length} 个字体，请确认顺序`;
    } catch (error) {
      this.importNotice = `导入失败：${(error as Error).message}`;
    } finally {
      this.importing = false;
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
    this.importNotice = '正在写入自定义字体包…';
    try {
      await manager.commitImport(this.importItems);
      if (this.disposed || this.manager !== manager) {
        return;
      }
      this.importItems = [];
      this.importNotice = '';
      this.persistEnabled(FONT_PACK_CUSTOM);
      this.refreshViews();
      this.showToast('自定义字体包已导入并启用，返回键盘后自动生效');
    } catch (error) {
      this.importNotice = `保存失败：${(error as Error).message}`;
    } finally {
      this.committing = false;
    }
  }

  private primaryLabel(view: FontPackView): string {
    switch (view.state) {
      case 'downloading':
        return `下载中 ${view.progress}% · ${this.formatBytes(view.downloaded)} / ${this.formatBytes(view.total)}`;
      case 'paused':
        return `继续下载 · ${view.progress}%`;
      case 'verifying':
        return '正在校验字体包完整性…';
      case 'extracting':
        return '正在解压字体包…';
      case 'ready':
        return view.enabled ? '已启用' : '启用';
      case 'corrupt':
        return view.packId === FONT_PACK_CUSTOM ? '重新导入' : '重新下载';
      default:
        return view.packId === FONT_PACK_CUSTOM ? '选择字体导入' : '下载并启用';
    }
  }

  private packStateLabel(view: FontPackView): string {
    if (view.packId === FONT_PACK_CUSTOM && view.state === 'absent') {
      return '未导入';
    }
    return fontPackStateLabel(view.state);
  }

  private primaryProgressMode(view: FontPackView): boolean {
    return this.isProgressState(view.state);
  }

  private deleteAvailable(view: FontPackView): boolean {
    return view.state === 'paused' || view.state === 'ready' || view.state === 'corrupt';
  }

  private stateTextColor(state: string): Resource {
    if (state === 'ready') {
      return $r('app.color.brand_primary');
    }
    if (state === 'corrupt') {
      return $r('app.color.text_danger');
    }
    if (state === 'downloading' || state === 'verifying' || state === 'extracting') {
      return $r('app.color.brand_primary');
    }
    if (state === 'paused') {
      return $r('app.color.text_warning');
    }
    return $r('app.color.text_secondary');
  }

  private stateBackgroundColor(state: string): Resource {
    if (state === 'ready') {
      return $r('app.color.brand_soft');
    }
    if (state === 'corrupt') {
      return $r('app.color.danger_soft');
    }
    if (state === 'downloading' || state === 'verifying' || state === 'extracting') {
      return $r('app.color.brand_soft');
    }
    if (state === 'paused') {
      return $r('app.color.warning_soft');
    }
    return $r('app.color.bg_surface_nested');
  }

  private messageColor(message: string): Resource {
    if (message.indexOf('失败') >= 0 || message.indexOf('异常') >= 0 ||
      message.indexOf('无效') >= 0) {
      return $r('app.color.text_danger');
    }
    return $r('app.color.text_secondary');
  }

  private fontFilesText(packId: string): string {
    const descriptor = builtinFontPackDescriptor(packId);
    if (descriptor === null) {
      return '';
    }
    return descriptor.fontFiles.join(' → ');
  }

  private packTitle(packId: string): string {
    const descriptor = builtinFontPackDescriptor(packId);
    return descriptor === null ? fontPackDisplayName(packId) : descriptor.name;
  }

  private packSubtitle(packId: string): string {
    if (packId === FONT_PACK_CUSTOM) {
      return this.customView.installed
        ? `${this.customView.fontCount} 个字体 · 本地导入`
        : '从本地字体文件或压缩包导入';
    }
    return fontPackSummary(packId);
  }

  private formatBytes(bytes: number): string {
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
  SystemFontCard() {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text('系统字体')
          .fontSize(16)
          .lineHeight(24)
          .fontColor($r('app.color.text_primary'))
        Text('HarmonyOS Sans（默认回退字体）')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (this.enabledPackId === FONT_PACK_OFF) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(20)
          .fontColor([$r('app.color.brand_primary')])
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .accessibilityText('系统字体')
    .onClick(() => {
      this.onEnable(FONT_PACK_OFF);
    })
  }

  @Builder
  PackCard(packId: string, view: FontPackView, fontFiles: string) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text(this.packTitle(packId))
            .fontSize(16)
            .lineHeight(24)
            .fontColor($r('app.color.text_primary'))
          Text(this.packSubtitle(packId))
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (view.enabled && view.state === 'ready') {
          Text('使用中')
            .fontSize(11)
            .lineHeight(16)
            .fontColor($r('app.color.text_inverse'))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor($r('app.color.brand_primary'))
            .borderRadius(8)
        }
        Text(this.packStateLabel(view))
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.stateTextColor(view.state))
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .backgroundColor(this.stateBackgroundColor(view.state))
          .borderRadius(8)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (fontFiles.length > 0) {
        Text(`字体顺序：${fontFiles}`)
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
      }

      if (view.message.length > 0) {
        Text(view.message)
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.messageColor(view.message))
          .width('100%')
      }

      Row({ space: 10 }) {
        Stack() {
          FontPackPrimaryButton({
            label: this.primaryLabel(view),
            progressMode: this.primaryProgressMode(view),
            progress: view.progress,
            justReady: this.justReadyPackId === packId,
            checkScale: this.readyCheckScale,
            showSpinner: view.state === 'verifying' || view.state === 'extracting',
            onTap: () => {
              this.onPrimaryTap(packId);
            }
          })
        }
        .layoutWeight(1)

        if (this.deleteAvailable(view)) {
          Button({ type: ButtonType.Normal, stateEffect: true }) {
            Text(this.confirmDeleteId === packId ? '确认删除' : '删除')
              .fontSize(14)
              .lineHeight(20)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_danger'))
          }
          .height(48)
          .padding({ left: 16, right: 16 })
          .borderRadius(24)
          .backgroundColor($r('app.color.danger_soft'))
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
          .accessibilityText(this.confirmDeleteId === packId ? '确认删除字体包' : '删除字体包')
          .onClick(() => {
            this.onDeleteTap(packId);
          })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(16)
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
  }

  @Builder
  CustomCard() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text(this.packTitle(FONT_PACK_CUSTOM))
            .fontSize(16)
            .lineHeight(24)
            .fontColor($r('app.color.text_primary'))
          Text(this.packSubtitle(FONT_PACK_CUSTOM))
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (this.customView.enabled && this.customView.state === 'ready') {
          Text('使用中')
            .fontSize(11)
            .lineHeight(16)
            .fontColor($r('app.color.text_inverse'))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor($r('app.color.brand_primary'))
            .borderRadius(8)
        }
        Text(this.packStateLabel(this.customView))
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.stateTextColor(this.customView.state))
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .backgroundColor(this.stateBackgroundColor(this.customView.state))
          .borderRadius(8)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.customView.message.length > 0) {
        Text(this.customView.message)
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.messageColor(this.customView.message))
          .width('100%')
      }

      Row({ space: 10 }) {
        Stack() {
          FontPackPrimaryButton({
            label: this.primaryLabel(this.customView),
            progressMode: false,
            progress: 0,
            justReady: this.justReadyPackId === FONT_PACK_CUSTOM,
            checkScale: this.readyCheckScale,
            showSpinner: false,
            onTap: () => {
              this.onPrimaryTap(FONT_PACK_CUSTOM);
            }
          })
        }
        .layoutWeight(1)

        if (this.deleteAvailable(this.customView)) {
          Button({ type: ButtonType.Normal, stateEffect: true }) {
            Text(this.confirmDeleteId === FONT_PACK_CUSTOM ? '确认删除' : '删除')
              .fontSize(14)
              .lineHeight(20)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_danger'))
          }
          .height(48)
          .padding({ left: 16, right: 16 })
          .borderRadius(24)
          .backgroundColor($r('app.color.danger_soft'))
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
          .onClick(() => {
            this.onDeleteTap(FONT_PACK_CUSTOM);
          })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(16)
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
  }

  @Builder
  ImportCard() {
    Column({ space: 12 }) {
      Column({ space: 4 }) {
        Text('导入本地字体')
          .fontSize(16)
          .lineHeight(24)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        Text('可选择一个或多个 .ttf / .otf / .ttc 字体文件，或选择一个 .zip 字体包')
          .fontSize(13)
          .lineHeight(20)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Text(this.importing ? '正在读取字体…' : '选择字体文件或压缩包')
          .fontSize(15)
          .lineHeight(22)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.brand_primary'))
      }
      .width('100%')
      .height(44)
      .borderRadius(22)
      .backgroundColor($r('app.color.brand_soft'))
      .enabled(!this.importing && !this.committing)
      .opacity(this.importing || this.committing ? 0.6 : 1)
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
      .onClick(() => {
        this.pickImportFiles();
      })

      if (this.importNotice.length > 0) {
        Text(this.importNotice)
          .fontSize(12)
          .lineHeight(18)
          .fontColor(this.messageColor(this.importNotice))
          .width('100%')
      }

      if (this.importItems.length > 0) {
        Column({ space: 8 }) {
          Text(`待导入字体（从上到下依次回退，共 ${this.importItems.length} 个）`)
            .fontSize(13)
            .lineHeight(20)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          ForEach(this.importItems, (item: FontImportItem, index: number) => {
            Row({ space: 8 }) {
              Text(`${index + 1}`)
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
                .width(20)
                .textAlign(TextAlign.Center)
              Column({ space: 2 }) {
                Text(item.file)
                  .fontSize(13)
                  .lineHeight(19)
                  .fontColor($r('app.color.text_primary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(`${this.formatBytes(item.size)}${item.license.length > 0 ? ` · ${item.license}` : ''}`)
                  .fontSize(11)
                  .lineHeight(16)
                  .fontColor($r('app.color.text_tertiary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text('↑')
                .fontSize(16)
                .lineHeight(22)
                .fontColor(index > 0
                  ? $r('app.color.text_primary') : $r('app.color.text_disabled'))
                .padding({ left: 6, right: 6, top: 4, bottom: 4 })
                .onClick(() => {
                  this.moveImportItem(index, -1);
                })
              Text('↓')
                .fontSize(16)
                .lineHeight(22)
                .fontColor(index < this.importItems.length - 1
                  ? $r('app.color.text_primary') : $r('app.color.text_disabled'))
                .padding({ left: 6, right: 6, top: 4, bottom: 4 })
                .onClick(() => {
                  this.moveImportItem(index, 1);
                })
              Text('移除')
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_danger'))
                .padding({ left: 4, right: 4, top: 6, bottom: 6 })
                .onClick(() => {
                  this.removeImportItem(index);
                })
            }
            .width('100%')
            .padding({ left: 8, right: 4, top: 6, bottom: 6 })
            .backgroundColor($r('app.color.bg_surface_nested'))
            .borderRadius(10)
            .alignItems(VerticalAlign.Center)
          }, (item: FontImportItem, index: number) => `${index}-${item.file}-${item.sha256}`)

          Row({ space: 10 }) {
            Button({ type: ButtonType.Normal, stateEffect: true }) {
              Text('取消导入')
                .fontSize(14)
                .lineHeight(20)
                .fontColor($r('app.color.text_primary'))
            }
            .layoutWeight(1)
            .height(40)
            .borderRadius(20)
            .backgroundColor($r('app.color.bg_control'))
            .border({ width: 1, color: $r('app.color.divider'), radius: 20 })
            .enabled(!this.committing)
            .onClick(() => {
              this.cancelImport();
            })
            Button({ type: ButtonType.Normal, stateEffect: true }) {
              Text(this.committing ? '正在保存…' : '确认并启用')
                .fontSize(14)
                .lineHeight(20)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_inverse'))
            }
            .layoutWeight(1)
            .height(40)
            .borderRadius(20)
            .backgroundColor($r('app.color.brand_primary'))
            .enabled(!this.committing && this.importItems.length > 0)
            .opacity(this.committing ? 0.6 : 1)
            .onClick(() => {
              this.commitImport();
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column({ space: 14 }) {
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
                .padding({ left: 16, right: 16 })
            }

            this.SystemFontCard()
            FontPackCard({
              packId: FONT_PACK_MINIMAL,
              view: this.minimalView,
              fontFiles: this.fontFilesText(FONT_PACK_MINIMAL),
              justReady: this.justReadyPackId === FONT_PACK_MINIMAL,
              checkScale: this.readyCheckScale,
              confirmDeleteId: this.confirmDeleteId,
              onPrimary: () => {
                this.onPrimaryTap(FONT_PACK_MINIMAL);
              },
              onDelete: () => {
                this.onDeleteTap(FONT_PACK_MINIMAL);
              },
              onCancelDelete: () => {
                this.confirmDeleteId = '';
              }
            })
            FontPackCard({
              packId: FONT_PACK_FULL,
              view: this.fullView,
              fontFiles: this.fontFilesText(FONT_PACK_FULL),
              justReady: this.justReadyPackId === FONT_PACK_FULL,
              checkScale: this.readyCheckScale,
              confirmDeleteId: this.confirmDeleteId,
              onPrimary: () => {
                this.onPrimaryTap(FONT_PACK_FULL);
              },
              onDelete: () => {
                this.onDeleteTap(FONT_PACK_FULL);
              },
              onCancelDelete: () => {
                this.confirmDeleteId = '';
              }
            })
            if (this.customView.installed || this.customView.state !== 'absent') {
              FontPackCard({
                packId: FONT_PACK_CUSTOM,
                view: this.customView,
                fontFiles: '',
                justReady: this.justReadyPackId === FONT_PACK_CUSTOM,
                checkScale: this.readyCheckScale,
                confirmDeleteId: this.confirmDeleteId,
                onPrimary: () => {
                  this.onPrimaryTap(FONT_PACK_CUSTOM);
                },
                onDelete: () => {
                  this.onDeleteTap(FONT_PACK_CUSTOM);
                },
                onCancelDelete: () => {
                  this.confirmDeleteId = '';
                }
              })
            }
            this.ImportCard()

            Text('字体包保存在本机输入法共享沙箱中，不会上传。导入的字体版权请自行确认')
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
              .padding({ left: 16, right: 16 })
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
  }
}
