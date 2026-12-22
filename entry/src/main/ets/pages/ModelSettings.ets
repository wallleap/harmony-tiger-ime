import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { redirectToOnboardingIfNeeded } from '../inputmethod/ImeSetup';
import { ModelManager } from '../inputmethod/ModelManager';
import { findScheme, normalizeSchemeId } from '../inputmethod/SchemeCatalog';
import { SettingsStore } from '../inputmethod/SettingsStore';
import { configDirectory, migrateLegacyStorage, resolveStorageRoot } from '../inputmethod/SharedStorage';
import { DEFAULT_MODEL_VIEW, ModelView } from '../inputmethod/ImeTypes';

const DOMAIN: number = 0x0001;
const TAG: string = 'TigerModelPage';
const HEADER_CONTENT_HEIGHT: number = 56;
const HEADER_CONTROL_SIZE: number = 44;
const HEADER_VISUAL_BOTTOM_INSET: number = (HEADER_CONTENT_HEIGHT - HEADER_CONTROL_SIZE) / 2;
const HEADER_FADE_EXTRA: number = 32;
const HEADER_FADE_RAMP: number = 12;
const LIST_TOP_PADDING: number = 4;

@Component
struct ModelActionButton {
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
      .backgroundColor(this.danger ? $r('app.color.danger_soft') : $r('app.color.brand_primary'))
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

@Entry
@Component
struct ModelSettings {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State model: ModelView = DEFAULT_MODEL_VIEW;
  @State schemeName: string = '虎码字词';
  @State schemeSupportsSentence: boolean = false;
  @State confirmRemove: boolean = false;
  private mainWindow: window.Window | undefined = undefined;
  private manager: ModelManager | undefined = undefined;
  private store: SettingsStore | undefined = undefined;
  private disposed: boolean = false;
  private checkingSetup: boolean = false;
  private leavingForOnboarding: boolean = false;

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.disposed = false;
    this.initImmersiveInsets();
    this.initSharedModelManager();
  }

  onPageShow(): void {
    if (this.store !== undefined) {
      this.loadSharedScheme();
    }
    this.ensureImeSetup();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    if (this.manager !== undefined && this.model.state === 'downloading') {
      this.manager.pause();
    }
    if (this.mainWindow !== undefined) {
      try {
        this.mainWindow.off('avoidAreaChange');
      } catch (_error) {
        // Ignore listener cleanup failures during page teardown.
      }
    }
  }

  private loadSharedScheme(): void {
    if (this.store === undefined) {
      return;
    }
    try {
      const settings = this.store.load();
      const scheme = findScheme(normalizeSchemeId(settings.schemeId));
      this.schemeName = scheme.name;
      this.schemeSupportsSentence = scheme.hasSentence;
    } catch (_error) {
      this.schemeName = '虎码字词';
      this.schemeSupportsSentence = false;
    }
  }

  private async initSharedModelManager(): Promise<void> {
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
      this.loadSharedScheme();
      const manager = new ModelManager(storage.root, (view: ModelView) => {
        if (!this.disposed) {
          this.model = view;
        }
      });
      this.manager = manager;
      manager.setFullAccess(true);
      manager.initialize().catch((error: Error) => {
        hilog.warn(DOMAIN, TAG, 'initialize model failed: %{public}s', error.message);
      });
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'create model manager failed: %{public}s', (error as Error).message);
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

  private headerBodyHeight(): number {
    return this.statusBarHeight + HEADER_CONTENT_HEIGHT - HEADER_VISUAL_BOTTOM_INSET;
  }

  private headerShellHeight(): number {
    return this.headerBodyHeight() + HEADER_FADE_EXTRA;
  }

  private contentTopPadding(): number {
    return this.headerBodyHeight() + HEADER_FADE_EXTRA + LIST_TOP_PADDING;
  }

  private headerFadeFullStop(): number {
    const bodyHeight = this.headerBodyHeight();
    return Math.max(0, bodyHeight - HEADER_FADE_RAMP) / this.headerShellHeight();
  }

  private headerBlurEdgeStop(): number {
    return this.headerBodyHeight() / this.headerShellHeight();
  }

  private headerFadeStop(fraction: number): number {
    const edge = this.headerBlurEdgeStop();
    return edge + (1 - edge) * fraction;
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

  private stateTextColor(): Resource {
    if (this.model.state === 'ready') {
      return $r('app.color.brand_primary');
    }
    if (this.model.state === 'corrupt') {
      return $r('app.color.text_danger');
    }
    return $r('app.color.text_secondary');
  }

  private stateBackgroundColor(): Resource {
    if (this.model.state === 'ready') {
      return $r('app.color.brand_soft');
    }
    if (this.model.state === 'corrupt') {
      return $r('app.color.danger_soft');
    }
    return $r('app.color.bg_surface_nested');
  }

  private messageColor(): Resource {
    if (this.model.state === 'corrupt' || this.model.message.indexOf('失败') >= 0) {
      return $r('app.color.text_danger');
    }
    return $r('app.color.text_secondary');
  }

  private formatMiB(bytes: number): string {
    if (bytes <= 0) {
      return '0 MiB';
    }
    return `${(bytes / (1024 * 1024)).toFixed(1)} MiB`;
  }

  private removeLabel(): string {
    if (this.model.state === 'ready') {
      return '删除模型';
    }
    if (this.model.state === 'corrupt') {
      return '删除损坏文件';
    }
    return '删除未完成文件';
  }

  private startDownload(): void {
    this.confirmRemove = false;
    if (this.manager === undefined) {
      this.showToast('模型管理尚未就绪');
      return;
    }
    this.manager.download().catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'download failed: %{public}s', error.message);
    });
  }

  private pauseDownload(): void {
    if (this.manager !== undefined) {
      this.manager.pause();
    }
  }

  private verifyModel(): void {
    this.confirmRemove = false;
    if (this.manager === undefined) {
      this.showToast('模型管理尚未就绪');
      return;
    }
    this.manager.verify().catch((error: Error) => {
      hilog.warn(DOMAIN, TAG, 'verify failed: %{public}s', error.message);
    });
  }

  private requestRemove(): void {
    if (!this.confirmRemove) {
      this.confirmRemove = true;
      return;
    }
    this.confirmRemove = false;
    if (this.manager === undefined) {
      this.showToast('模型管理尚未就绪');
      return;
    }
    const wasReady = this.model.state === 'ready';
    this.manager.remove();
    this.showToast(wasReady ? '模型已删除' : '未完成文件已删除');
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (_error) {
      // Ignore toast failures when the UI context is unavailable.
    }
  }

  @Builder
  Header() {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(28)
          .fontColor([$r('app.color.text_primary')])
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .backgroundColor($r('app.color.bg_control'))
      .responseRegion({ x: -2, y: -2, width: 48, height: 48 })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
      .accessibilityText('返回')
      .onClick(() => {
        this.getUIContext().getRouter().back();
      })

      Text('模型管理')
        .fontSize(20)
        .lineHeight(30)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(this.statusBarHeight + HEADER_CONTENT_HEIGHT)
    .padding({ left: 16, right: 16, top: this.statusBarHeight })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  RemoveConfirmRow() {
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
          this.confirmRemove = false;
        })

      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Text('确认删除')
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
        .accessibilityText('确认删除')
        .onClick(() => {
          this.requestRemove();
        })
    }
    .width('100%')
  }

  @Builder
  ModelActions() {
    Column({ space: 12 }) {
      if (this.model.state === 'downloading') {
        ModelActionButton({
          label: '暂停下载',
          onTap: () => {
            this.pauseDownload();
          }
        })
      } else if (this.model.state === 'verifying') {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color($r('app.color.brand_primary'))
          Text('正在校验文件完整性…')
            .fontSize(14)
            .lineHeight(21)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .padding({ top: 8, bottom: 8 })
      } else if (this.model.state === 'paused') {
        ModelActionButton({
          label: '继续下载',
          onTap: () => {
            this.startDownload();
          }
        })
        if (this.confirmRemove) {
          this.RemoveConfirmRow()
        } else {
          ModelActionButton({
            label: this.removeLabel(),
            danger: true,
            onTap: () => {
              this.requestRemove();
            }
          })
        }
      } else if (this.model.state === 'ready') {
        ModelActionButton({
          label: '重新校验',
          onTap: () => {
            this.verifyModel();
          }
        })
        if (this.confirmRemove) {
          this.RemoveConfirmRow()
        } else {
          ModelActionButton({
            label: this.removeLabel(),
            danger: true,
            onTap: () => {
              this.requestRemove();
            }
          })
        }
      } else if (this.model.state === 'corrupt') {
        ModelActionButton({
          label: '重新下载',
          onTap: () => {
            this.startDownload();
          }
        })
        ModelActionButton({
          label: '重新校验',
          onTap: () => {
            this.verifyModel();
          }
        })
        if (this.confirmRemove) {
          this.RemoveConfirmRow()
        } else {
          ModelActionButton({
            label: this.removeLabel(),
            danger: true,
            onTap: () => {
              this.requestRemove();
            }
          })
        }
      } else {
        ModelActionButton({
          label: '下载整句模型',
          onTap: () => {
            this.startDownload();
          }
        })
      }
    }
    .width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column() {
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
                  .fontColor(this.stateTextColor())
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor(this.stateBackgroundColor())
                  .borderRadius(8)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Text('五阶本地整句模型（Q8，约 387 MiB）')
                .fontSize(14)
                .lineHeight(21)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')

              Text(this.schemeSupportsSentence
                ? `当前方案：${this.schemeName}，使用整句模型`
                : `当前方案：${this.schemeName}，不使用整句模型；切换到整句方案后可用`)
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')

              if (this.model.state === 'downloading' || this.model.state === 'verifying' ||
                this.model.state === 'paused') {
                Progress({ value: this.model.progress, total: 100, type: ProgressType.Linear })
                  .width('100%')
                  .color($r('app.color.brand_primary'))
                  .backgroundColor($r('app.color.bg_surface_nested'))
                Text(`${this.formatMiB(this.model.downloaded)} / ${this.formatMiB(this.model.total)} · ${this.model.progress}%`)
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
              }

              if (this.model.message.length > 0) {
                Text(this.model.message)
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor(this.messageColor())
                  .width('100%')
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor($r('app.color.bg_surface'))
            .borderRadius(16)

            this.ModelActions()

            Column({ space: 8 }) {
              Text('模型说明')
                .fontSize(16)
                .lineHeight(24)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
              Text('支持断点续传与暂停，镜像下载失败时会自动回退到原始地址。')
                .fontSize(14)
                .lineHeight(21)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
              Text('下载完成后校验文件大小、文件头与 SHA-256，校验失败会清理或回滚。')
                .fontSize(14)
                .lineHeight(21)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
              Text('模型仅用于本地整句解码，不会上传输入内容；下载完成后下一次弹出键盘时由输入法自动加载。')
                .fontSize(14)
                .lineHeight(21)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
            }
            .width('100%')
            .padding(16)
            .backgroundColor($r('app.color.bg_surface'))
            .borderRadius(16)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .constraintSize({ maxWidth: 720 })
          .padding({
            left: 16,
            right: 16,
            top: this.contentTopPadding(),
            bottom: 32 + this.navigationInset()
          })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .height('100%')
      .scrollable(ScrollDirection.Vertical)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })

      Stack({ alignContent: Alignment.TopStart }) {
        Row()
          .width('100%')
          .height(this.headerBodyHeight())
          .backdropBlur(24)
          .hitTestBehavior(HitTestMode.None)

        Row()
          .width('100%')
          .height(this.headerShellHeight())
          .linearGradient({
            angle: 180,
            colors: [
              [$r('app.color.bg_header_blur'), 0],
              [$r('app.color.bg_header_blur'), this.headerFadeFullStop()],
              [$r('app.color.bg_header_blur_strong'), this.headerBlurEdgeStop()],
              [$r('app.color.bg_header_blur_fade_25'), this.headerFadeStop(0.25)],
              [$r('app.color.bg_header_blur_fade_50'), this.headerFadeStop(0.5)],
              [$r('app.color.bg_header_blur_fade_75'), this.headerFadeStop(0.75)],
              [$r('app.color.bg_header_blur_transparent'), 1]
            ]
          })
          .hitTestBehavior(HitTestMode.None)

        this.Header()
      }
      .width('100%')
      .height(this.headerShellHeight())
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
  }
}
