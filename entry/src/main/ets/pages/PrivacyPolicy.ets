import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { redirectToOnboardingIfNeeded } from '../inputmethod/ImeSetup';

const PRIVACY_POLICY_URL: string =
  'https://agreement-drcn.hispace.dbankcloud.cn/index.html?lang=zh&agreementId=2109398833787061632';
const HEADER_CONTENT_HEIGHT: number = 56;
const HEADER_CONTROL_SIZE: number = 44;
const HEADER_VISUAL_BOTTOM_INSET: number = (HEADER_CONTENT_HEIGHT - HEADER_CONTROL_SIZE) / 2;
const HEADER_FADE_EXTRA: number = 32;
const HEADER_FADE_RAMP: number = 12;
const LIST_TOP_PADDING: number = 4;

@Entry
@Component
struct PrivacyPolicyPage {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State loadingProgress: number = 0;
  @State loadFailed: boolean = false;
  private readonly controller: webview.WebviewController = new webview.WebviewController();
  private mainWindow: window.Window | undefined = undefined;
  private checkingSetup: boolean = false;
  private leavingForOnboarding: boolean = false;
  private webPageLoaded: boolean = false;

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.initImmersiveInsets();
  }

  aboutToDisappear(): void {
    if (this.mainWindow !== undefined) {
      try {
        this.mainWindow.off('avoidAreaChange');
      } catch (_error) {
        // Ignore listener cleanup failures during page teardown.
      }
    }
  }

  onPageShow(): void {
    this.ensureImeSetup();
  }

  onBackPress(): boolean {
    try {
      if (this.controller.accessBackward()) {
        this.controller.backward();
        return true;
      }
    } catch (_error) {
      // The Web controller may not be attached yet during early back navigation.
    }
    return false;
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
    this.updateWebInsets();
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
    return this.headerShellHeight() + LIST_TOP_PADDING;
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

  private handleBack(): void {
    try {
      if (this.controller.accessBackward()) {
        this.controller.backward();
        return;
      }
    } catch (_error) {
      // No Web history is available, so leave the page.
    }
    this.getUIContext().getRouter().back();
  }

  private reloadPage(): void {
    this.loadFailed = false;
    this.loadingProgress = 0;
    this.webPageLoaded = false;
    try {
      this.controller.loadUrl(PRIVACY_POLICY_URL);
    } catch (_error) {
      this.loadFailed = true;
    }
  }

  private updateWebInsets(): void {
    if (!this.webPageLoaded) {
      return;
    }
    const top = Math.max(0, Math.ceil(this.contentTopPadding()));
    const bottom = Math.max(0, Math.ceil(this.navigationInset()));
    const script = `(() => {
      const root = document.documentElement;
      root.style.setProperty('--tiger-privacy-safe-top', '${top}px');
      root.style.setProperty('--tiger-privacy-safe-bottom', '${bottom}px');
      let style = document.getElementById('tiger-privacy-safe-style');
      if (!style) {
        style = document.createElement('style');
        style.id = 'tiger-privacy-safe-style';
        (document.head || root).appendChild(style);
      }
      style.textContent = 'body{padding-top:var(--tiger-privacy-safe-top) !important;padding-bottom:var(--tiger-privacy-safe-bottom) !important;box-sizing:border-box !important;}';
    })();`;
    try {
      this.controller.runJavaScript(script).catch(() => {
        // Content stays usable if the page cannot receive the inset adjustment.
      });
    } catch (_error) {
      // Ignore DOM injection failures while the Web controller is not attached.
    }
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (_error) {
      // Ignore toast failures when the UI context is not ready.
    }
  }

  private allowInAppNavigation(url: string): boolean {
    if (url.startsWith('https://') || url.startsWith('http://') ||
      url.startsWith('about:') || url.startsWith('data:')) {
      return true;
    }
    this.showToast('隐私协议仅支持在应用内查看');
    return false;
  }

  @Builder
  Header() {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(28)
          .fontColor([$r('app.color.text_primary')])
      }
      .width(HEADER_CONTROL_SIZE)
      .height(HEADER_CONTROL_SIZE)
      .borderRadius(22)
      .backgroundColor($r('app.color.bg_control'))
      .responseRegion({ x: -2, y: -2, width: 48, height: 48 })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
      .accessibilityText('返回')
      .onClick(() => {
        this.handleBack();
      })

      Text('隐私协议')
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
  LoadFailedView() {
    Column({ space: 12 }) {
      Text('隐私协议加载失败')
        .fontSize(16)
        .lineHeight(24)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))

      Text('请检查网络连接后重试')
        .fontSize(14)
        .lineHeight(21)
        .fontColor($r('app.color.text_secondary'))

      Button('重新加载', { type: ButtonType.Capsule })
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_inverse'))
        .backgroundColor($r('app.color.brand_primary'))
        .constraintSize({ minHeight: 48 })
        .padding({ left: 24, right: 24 })
        .margin({ top: 4 })
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
        .onClick(() => {
          this.reloadPage();
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding({
      left: 24,
      right: 24,
      top: this.headerShellHeight() + 24,
      bottom: this.navigationInset() + 24
    })
    .backgroundColor($r('app.color.bg_surface'))
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Web({ src: PRIVACY_POLICY_URL, controller: this.controller })
        .width('100%')
        .height('100%')
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .cacheMode(CacheMode.Online)
        .zoomAccess(false)
        .multiWindowAccess(false)
        .backgroundColor($r('app.color.bg_surface'))
        .onProgressChange((event) => {
          this.loadingProgress = event.newProgress;
        })
        .onPageBegin(() => {
          this.webPageLoaded = false;
          this.loadFailed = false;
        })
        .onPageEnd(() => {
          this.loadingProgress = 100;
          this.loadFailed = false;
          this.webPageLoaded = true;
          this.updateWebInsets();
        })
        .onErrorReceive((event) => {
          if (event.request.isMainFrame()) {
            this.loadFailed = true;
          }
        })
        .onLoadIntercept((event) => {
          return !this.allowInAppNavigation(event.data.getRequestUrl());
        })

      if (this.loadingProgress < 100 && !this.loadFailed) {
        Progress({ value: this.loadingProgress, total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(2)
          .margin({ top: this.headerShellHeight() })
          .color($r('app.color.brand_primary'))
          .backgroundColor(Color.Transparent)
      }

      if (this.loadFailed) {
        this.LoadFailedView()
      }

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
