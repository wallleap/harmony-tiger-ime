import { common, Want } from '@kit.AbilityKit';
import { drawing } from '@kit.ArkGraphics2D';
import { deviceInfo, settings } from '@kit.BasicServicesKit';
import { window } from '@kit.ArkUI';
import { SchemePreparationOverlay } from '../components/SchemePreparationOverlay';
import { checkImeSetup } from '../inputmethod/ImeSetup';
import { findScheme } from '../inputmethod/SchemeCatalog';
import { ensureSchemeResourcesPrepared } from '../inputmethod/SchemeResources';
import { openSharedStorage } from '../inputmethod/SharedStorage';

function createIconColorFilter(alpha: number, red: number, green: number, blue: number): drawing.ColorFilter {
  return drawing.ColorFilter.createBlendModeColorFilter({
    alpha: alpha,
    red: red,
    green: green,
    blue: blue
  }, drawing.BlendMode.SRC_IN);
}

interface DemoSelectionParams {
  isDefault: boolean;
}

@Entry
@Component
struct Onboarding {
  @State opening: boolean = false;
  @State notice: string = '';
  @State noticeIsError: boolean = false;
  @State imeEnabled: boolean = false;
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State demoPhase: number = 0;
  @State pageReady: boolean = false;
  @State stepOneListSlide: boolean = false;
  @State stepOneDetailSlide: boolean = false;
  @State stepOneListVisible: boolean = true;
  @State stepOneDetailVisible: boolean = false;
  @State stepOneViewportWidth: number = 0;
  @State scrollViewportHeight: number = 0;

  private checkingEnabled: boolean = false;
  private leaving: boolean = false;
  private mainWindow: window.Window | undefined = undefined;
  private phaseTimer: number = -1;
  private statusTimer: number = -1;
  private entranceTimer: number = -1;
  private secondaryIconFilter: drawing.ColorFilter = createIconColorFilter(255, 91, 102, 117);
  private inverseIconFilter: drawing.ColorFilter = createIconColorFilter(255, 255, 255, 255);

  private showNotice(message: string, isError: boolean): void {
    this.notice = message;
    this.noticeIsError = isError;
  }

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.refreshIconFilters();
    this.refreshSetupState();
    this.initImmersiveInsets();
    this.startDemoAnimation();
    this.startStatusPolling();
    this.entranceTimer = setTimeout(() => {
      this.pageReady = true;
    }, 60);
  }

  aboutToDisappear(): void {
    this.stopDemoAnimation();
    this.stopStatusPolling();
    if (this.entranceTimer !== -1) {
      clearTimeout(this.entranceTimer);
      this.entranceTimer = -1;
    }
    if (this.mainWindow !== undefined) {
      try {
        this.mainWindow.off('avoidAreaChange');
      } catch (_error) {
        // Ignore listener cleanup failures during page teardown.
      }
    }
  }

  onPageShow(): void {
    this.refreshIconFilters();
    this.refreshSetupState();
    this.startStatusPolling();
    this.startDemoAnimation();
  }

  onPageHide(): void {
    this.stopDemoAnimation();
    this.stopStatusPolling();
  }

  private startStatusPolling(): void {
    if (this.statusTimer === -1) {
      this.statusTimer = setInterval(() => {
        this.refreshSetupState();
      }, 1200);
    }
  }

  private stopStatusPolling(): void {
    if (this.statusTimer !== -1) {
      clearInterval(this.statusTimer);
      this.statusTimer = -1;
    }
  }

  private startDemoAnimation(): void {
    if (this.phaseTimer === -1) {
      this.phaseTimer = setInterval(() => {
        this.advanceDemoPhase();
      }, 1500);
    }
  }

  private stepOneSlideDistance(): number {
    return this.stepOneViewportWidth > 0 ? this.stepOneViewportWidth : 280;
  }

  private isPcDevice(): boolean {
    return deviceInfo.deviceType === '2in1';
  }

  private contentMaxWidth(): number {
    return this.isPcDevice() ? 760 : 10000;
  }

  private demoCardMaxWidth(): number {
    return this.isPcDevice() ? 640 : 340;
  }

  private demoContentWidth(): number {
    if (this.stepOneViewportWidth > 0) {
      return Math.max(220, this.stepOneViewportWidth - 32);
    }
    return this.isPcDevice() ? 592 : 292;
  }

  private isCompactGuide(): boolean {
    if (this.scrollViewportHeight <= 0) {
      return false;
    }
    return this.scrollViewportHeight - this.standardNonCardHeight() < 380;
  }

  private standardNonCardHeight(): number {
    return 40 + this.statusBarHeight + 52 + 24 + 16;
  }

  private compactNonCardHeight(): number {
    return 16 + this.statusBarHeight + 52 + 16 + 16;
  }

  private guideTopPadding(): number {
    return (this.isCompactGuide() ? 16 : 40) + this.statusBarHeight;
  }

  private guideSectionGap(): number {
    return this.isCompactGuide() ? 16 : 24;
  }

  private guideCardHeight(): number {
    const nonCard = this.isCompactGuide() ? this.compactNonCardHeight() : this.standardNonCardHeight();
    const available = Math.max(0, this.scrollViewportHeight - nonCard);
    const maxHeight = this.isPcDevice() ? 400 : 480;
    if (!this.isCompactGuide()) {
      return Math.min(maxHeight, Math.max(this.isPcDevice() ? 300 : 340, available));
    }
    return Math.min(maxHeight, Math.max(this.isPcDevice() ? 300 : 316, available));
  }

  private guideFadeHeight(): number {
    const cardHeight = this.guideCardHeight();
    return Math.min(232, Math.max(0, cardHeight - 240));
  }

  private advanceDemoPhase(): void {
    const next = (this.demoPhase + 1) % 6;
    if (!this.imeEnabled) {
      if (next === 2) {
        this.stepOneDetailVisible = true;
        this.getUIContext().animateTo({ duration: 420, curve: Curve.FastOutSlowIn }, () => {
          this.stepOneListSlide = true;
          this.stepOneDetailSlide = true;
        });
        setTimeout(() => {
          if (!this.imeEnabled && this.demoPhase >= 2 && this.demoPhase <= 5) {
            this.stepOneListVisible = false;
          }
        }, 440);
      } else if (next === 0) {
        this.stepOneListSlide = false;
        this.getUIContext().animateTo({ duration: 380, curve: Curve.EaseInOut }, () => {
          this.stepOneListVisible = true;
          this.stepOneDetailVisible = false;
        });
        setTimeout(() => {
          if (!this.imeEnabled && this.demoPhase < 2) {
            this.stepOneDetailSlide = false;
          }
        }, 420);
      }
    }
    this.demoPhase = next;
  }

  private stopDemoAnimation(): void {
    if (this.phaseTimer !== -1) {
      clearInterval(this.phaseTimer);
      this.phaseTimer = -1;
    }
  }

  private resolveIconFilter(color: Resource, fallback: drawing.ColorFilter): drawing.ColorFilter {
    try {
      const value = this.uiContext().resourceManager.getColorSync(color.id);
      return createIconColorFilter(
        (value >>> 24) & 0xFF,
        (value >>> 16) & 0xFF,
        (value >>> 8) & 0xFF,
        value & 0xFF
      );
    } catch (_error) {
      return fallback;
    }
  }

  private refreshIconFilters(): void {
    this.secondaryIconFilter = this.resolveIconFilter($r('app.color.text_secondary'), this.secondaryIconFilter);
    this.inverseIconFilter = this.resolveIconFilter($r('app.color.text_inverse'), this.inverseIconFilter);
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

  private async refreshSetupState(): Promise<void> {
    if (this.checkingEnabled || this.leaving) {
      return;
    }
    this.checkingEnabled = true;
    try {
      const state = await checkImeSetup(this.uiContext().abilityInfo.bundleName);
      if (state.ready) {
        this.leaving = true;
        this.stopStatusPolling();
        this.stopDemoAnimation();
        try {
          await this.getUIContext().getRouter().replaceUrl({ url: 'pages/Settings' });
        } catch (_error) {
          this.leaving = false;
          this.startStatusPolling();
          this.startDemoAnimation();
          this.showNotice('无法打开设置页，请稍后重试。', true);
        }
        return;
      }
      const previousEnabled = this.imeEnabled;
      if (state.enabled !== previousEnabled) {
        this.imeEnabled = state.enabled;
        this.demoPhase = 0;
        this.stepOneListSlide = false;
        this.stepOneDetailSlide = false;
        this.stepOneListVisible = true;
        this.stepOneDetailVisible = false;
        this.startDemoAnimation();
      }
    } catch (_error) {
      // Keep the previous state if the system query is temporarily unavailable.
    } finally {
      this.checkingEnabled = false;
    }
  }

  private async openSystemInputMethodSettings(): Promise<boolean> {
    const canUseSettingsSheet = deviceInfo.sdkApiVersion >= 23
      && (deviceInfo.deviceType === 'phone' || deviceInfo.deviceType === 'tablet');
    if (canUseSettingsSheet) {
      try {
        settings.openInputMethodSettings(this.uiContext());
        return true;
      } catch (_error) {
        // Fall back to the explicit Settings ability on devices without the sheet entry.
      }
    }
    try {
      const want: Want = {
        bundleName: 'com.huawei.hmos.settings',
        abilityName: 'com.huawei.hmos.settings.MainAbility',
        uri: this.isPcDevice() ? 'pc_keyboard' : 'set_input'
      };
      await this.uiContext().startAbility(want);
      return true;
    } catch (_error) {
      return false;
    }
  }

  private async openInputMethodSettingsSheet(): Promise<void> {
    if (this.opening) {
      return;
    }
    this.opening = true;
    this.notice = '';
    this.noticeIsError = false;
    try {
      const opened = await this.openSystemInputMethodSettings();
      if (!opened) {
        this.showNotice(`系统未打开输入法设置，请前往“${this.inputMethodSettingPath()}”中启用并选择“寅虎输入法”。`, true);
      }
    } catch (_error) {
      this.showNotice(`无法自动打开输入法设置，请前往“${this.inputMethodSettingPath()}”中启用并选择“寅虎输入法”。`, true);
    } finally {
      this.opening = false;
    }
    this.prepareSchemeResources();
  }

  private async prepareSchemeResources(): Promise<void> {
    try {
      const context = this.uiContext();
      const opened = await openSharedStorage(context);
      const scheme = findScheme(opened.store.load().schemeId);
      await ensureSchemeResourcesPrepared(context, opened.storage.root, scheme);
    } catch (_error) {
      // Continue to settings; the keyboard reports missing scheme resources if preparation failed.
    }
  }

  private inputMethodSettingPath(): string {
    return this.isPcDevice() ? '设置 > 键盘 > 输入法' : '设置 > 系统 > 输入法';
  }

  private chooseInputMethod(): void {
    this.openInputMethodSettingsSheet();
  }

  private selectionPopupOpen(): boolean {
    return this.demoPhase >= 2 && this.demoPhase <= 4;
  }

  private guideFadeColors(): Array<[ResourceColor, number]> {
    return [
      [$r('app.color.bg_guide_transparent'), 0],
      [$r('app.color.bg_guide_bottom'), 0.85],
      [$r('app.color.bg_guide_bottom'), 1]
    ];
  }

  @Builder
  DemoHeader(title: string) {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(24)
          .fontColor([$r('app.color.text_primary')])
      }
      .width(36)
      .height(36)
      .backgroundColor($r('app.color.bg_control'))
      .borderRadius(18)
      Text(title)
        .fontSize(18)
        .lineHeight(26)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
    }
    .width('100%')
    .height(40)
    .margin({ bottom: 24 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  DemoSwitch(row: number) {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width('100%')
        .height('100%')
        .borderRadius(10)
        .backgroundColor((row === 1 ? this.demoPhase >= 3 : this.demoPhase >= 5)
          ? $r('app.color.brand_primary') : $r('app.color.divider_strong'))
        .animation({ duration: 300, curve: Curve.EaseInOut })
      Row()
        .width(14)
        .height(14)
        .borderRadius(7)
        .backgroundColor($r('app.color.text_inverse'))
        .shadow({ radius: 1.5, color: '#22000000', offsetY: 1 })
        .translate({
          x: (row === 1 ? this.demoPhase >= 3 : this.demoPhase >= 5) ? 17 : 3
        })
        .animation({ duration: 300, curve: Curve.EaseInOut })
    }
    .width(34)
    .height(20)
  }

  @Builder
  DemoRadioEmpty() {
    Row()
      .width(18)
      .height(18)
      .borderRadius(9)
      .backgroundColor($r('app.color.bg_control'))
      .border({ width: 1.5, color: $r('app.color.text_disabled') })
  }

  @Builder
  DemoSkeletonMethodRow(checked: boolean, showStatus: boolean) {
    Row({ space: 8 }) {
      if (checked) {
        this.DemoSelectionMark({ isDefault: false })
      } else {
        this.DemoRadioEmpty()
      }
      this.DemoSkeletonBar()
      Blank()
      if (showStatus) {
        Text('未启用')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
      }
      Image($r('app.media.ic_chevron_right_line'))
        .width(14)
        .height(14)
        .objectFit(ImageFit.Contain)
        .draggable(false)
        .colorFilter(this.secondaryIconFilter)
    }
    .width('100%')
    .height(40)
    .padding({ left: 12, right: 12 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  InputMethodListDemo() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column({ space: 8 }) {
        this.DemoHeader('输入法')
        Text('输入法管理')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .padding({ left: 12 })

        Row() {
          this.DemoSkeletonBar()
        }
        .width('100%')
        .height(40)
        .padding({ left: 12, right: 12 })
        .backgroundColor($r('app.color.bg_control'))
        .borderRadius(12)
        .alignItems(VerticalAlign.Center)

        Column() {
          this.DemoSkeletonMethodRow(true, false)
          Divider()
            .strokeWidth(1)
            .color($r('app.color.divider'))
            .margin({ left: 38, right: 12 })
          this.DemoSkeletonMethodRow(false, true)
          Divider()
            .strokeWidth(1)
            .color($r('app.color.divider'))
            .margin({ left: 38, right: 12 })
          Stack({ alignContent: Alignment.Center }) {
            Row() {
              Row()
                .width('100%')
                .height('100%')
                .backgroundColor($r('app.color.bg_guide_pressed'))
                .borderRadius(12)
                .opacity(this.demoPhase === 1 ? 1 : 0)
                .scale({ x: this.demoPhase === 1 ? 1 : 0.98, y: this.demoPhase === 1 ? 1 : 0.98 })
                .animation({ duration: 140, curve: Curve.EaseInOut })
            }
            .width('100%')
            .height('100%')
            .padding(2)
            .hitTestBehavior(HitTestMode.None)
            Row({ space: 8 }) {
              this.DemoRadioEmpty()
              Text('寅虎输入法')
                .fontSize(14)
                .lineHeight(21)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text('未启用')
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
              Image($r('app.media.ic_chevron_right_line'))
                .width(14)
                .height(14)
                .objectFit(ImageFit.Contain)
                .draggable(false)
                .colorFilter(this.secondaryIconFilter)
            }
            .width('100%')
            .height('100%')
            .padding({ left: 12, right: 12 })
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .height(40)
        }
        .width('100%')
        .backgroundColor($r('app.color.bg_control'))
        .borderRadius(12)
        .clip(true)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Image($r('app.media.guide_hand'))
        .width(28)
        .height(28)
        .draggable(false)
        .position({ x: Math.round(this.demoContentWidth() * 0.44), y: 242 })
        .opacity(this.demoPhase <= 1 ? 1 : 0)
        .scale({ x: this.demoPhase === 1 ? 0.92 : 1, y: this.demoPhase === 1 ? 0.92 : 1 })
        .animation({ duration: 280, curve: Curve.EaseInOut })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  InputMethodDetailDemo() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column({ space: 8 }) {
        this.DemoHeader('寅虎输入法')
        Column() {
          Row() {
            Text('启用寅虎输入法')
              .fontSize(14)
              .lineHeight(21)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Blank()
            this.DemoSwitch(1)
          }
          .width('100%')
          .height(48)
          .padding({ left: 12, right: 8 })
          .alignItems(VerticalAlign.Center)

          Column() {
            Divider()
              .strokeWidth(1)
              .color($r('app.color.divider'))
              .margin({ left: 12, right: 12 })
            Row() {
              Text('完整体验模式')
                .fontSize(14)
                .lineHeight(21)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
              this.DemoSwitch(2)
            }
            .width('100%')
            .height(48)
            .padding({ left: 12, right: 8 })
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .height(this.demoPhase >= 3 ? 49 : 0)
          .opacity(this.demoPhase >= 3 ? 1 : 0)
          .translate({ y: this.demoPhase >= 3 ? 0 : -6 })
          .clip(true)
          .animation({ duration: 320, curve: Curve.EaseInOut })
        }
        .width('100%')
        .backgroundColor($r('app.color.bg_control'))
        .borderRadius(12)
        .clip(true)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Row()
        .width(36)
        .height(36)
        .borderRadius(18)
        .backgroundColor($r('app.color.brand_primary'))
        .opacity(this.demoPhase === 3 || this.demoPhase === 5 ? 0.28 : 0)
        .scale({
          x: this.demoPhase === 3 || this.demoPhase === 5 ? 1.12 : 0.7,
          y: this.demoPhase === 3 || this.demoPhase === 5 ? 1.12 : 0.7
        })
        .position({ x: Math.max(0, this.demoContentWidth() - 71), y: this.demoPhase >= 4 ? 127 : 78 })
        .animation({ duration: 300, curve: Curve.EaseInOut })
        .hitTestBehavior(HitTestMode.None)

      Image($r('app.media.guide_hand'))
        .width(28)
        .height(28)
        .draggable(false)
        .position({ x: Math.max(0, this.demoContentWidth() - 66), y: this.demoPhase >= 4 ? 142 : 93 })
        .opacity(this.demoPhase >= 2 ? 1 : 0)
        .scale({
          x: this.demoPhase === 3 || this.demoPhase === 5 ? 0.92 : 1,
          y: this.demoPhase === 3 || this.demoPhase === 5 ? 0.92 : 1
        })
        .animation({ duration: 300, curve: Curve.EaseInOut })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  DemoSelectionMark($$: DemoSelectionParams) {
    Stack({ alignContent: Alignment.Center }) {
      Image($r('app.media.ic_check_line'))
        .width(20)
        .height(20)
        .objectFit(ImageFit.Contain)
        .draggable(false)
        .colorFilter(this.inverseIconFilter)
    }
    .width(18)
    .height(18)
    .borderRadius(9)
    .backgroundColor($$.isDefault ? $r('app.color.brand_primary') : $r('app.color.brand_muted'))
  }

  @Builder
  DemoSkeletonBar() {
    Row()
      .width(64)
      .height(12)
      .borderRadius(4)
      .backgroundColor($r('app.color.bg_pressed'))
  }

  @Builder
  InputMethodSelectionDemo() {
    Column({ space: 8 }) {
      this.DemoHeader('输入法')
      Text('输入法管理')
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
        .padding({ left: 16 })

      Stack({ alignContent: Alignment.TopEnd }) {
        Column({ space: 8 }) {
          Row() {
            Text('默认输入法')
              .fontSize(14)
              .lineHeight(21)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Blank()
            Stack({ alignContent: Alignment.End }) {
              Row()
                .width(64)
                .height(12)
                .borderRadius(4)
                .backgroundColor($r('app.color.bg_control_pressed'))
                .opacity(this.demoPhase === 5 ? 0 : 1)
                .animation({ duration: 240, curve: Curve.EaseInOut })
              Text('寅虎输入法')
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.brand_primary'))
                .opacity(this.demoPhase === 5 ? 1 : 0)
                .animation({ duration: 240, curve: Curve.EaseInOut })
            }
            .width(64)
            .height(18)
            SymbolGlyph($r('sys.symbol.arrowtriangle_down_fill'))
              .fontSize(10)
              .fontColor([$r('app.color.text_tertiary')])
              .margin({ left: 6 })
          }
          .width('100%')
          .height(44)
          .padding({ left: 16, right: 16 })
          .backgroundColor(this.demoPhase === 2
            ? $r('app.color.bg_control_pressed')
            : $r('app.color.bg_control'))
          .borderRadius(12)
          .alignItems(VerticalAlign.Center)
          .animation({ duration: 220, curve: Curve.EaseInOut })
        }
        .width('100%')

        Column() {
          Row() {
            this.DemoSkeletonBar()
            Blank()
            Image($r('app.media.ic_check_line'))
              .width(16)
              .height(16)
              .objectFit(ImageFit.Contain)
              .draggable(false)
              .colorFilter(this.secondaryIconFilter)
              .opacity(this.selectionPopupOpen() ? 1 : 0)
              .animation({ duration: 220, curve: Curve.EaseInOut })
          }
          .width('100%')
          .height(44)
          .padding({ left: 16, right: 16 })
          .alignItems(VerticalAlign.Center)

          Divider()
            .strokeWidth(1)
            .color($r('app.color.divider'))
            .margin({ left: 16, right: 16 })

          Row() {
            Text('寅虎输入法')
              .fontSize(14)
              .lineHeight(21)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Blank()
          }
          .width('100%')
          .height(44)
          .padding({ left: 16, right: 16 })
          .backgroundColor(this.demoPhase === 4
            ? $r('app.color.brand_soft')
            : $r('app.color.bg_surface_elevated'))
          .alignItems(VerticalAlign.Center)
          .animation({ duration: 220, curve: Curve.EaseInOut })
        }
        .width(176)
        .margin({ top: 46, right: 8 })
        .backgroundColor($r('app.color.bg_surface_elevated'))
        .borderRadius(16)
        .border({ width: 1, color: $r('app.color.divider_strong') })
        .clip(true)
        .opacity(this.selectionPopupOpen() ? 1 : 0)
        .translate({ y: this.selectionPopupOpen() ? 0 : -6 })
        .scale({
          x: this.selectionPopupOpen() ? 1 : 0.96,
          y: this.selectionPopupOpen() ? 1 : 0.96
        })
        .animation({ duration: 240, curve: Curve.EaseInOut })
        .hitTestBehavior(HitTestMode.None)

        Row()
          .width(26)
          .height(26)
          .borderRadius(13)
          .backgroundColor($r('app.color.brand_primary'))
          .margin({ top: 9, right: 8 })
          .opacity(this.demoPhase === 2 ? 0.32 : 0)
          .scale({
            x: this.demoPhase === 2 ? 1.15 : 0.7,
            y: this.demoPhase === 2 ? 1.15 : 0.7
          })
          .animation({ duration: 320, curve: Curve.EaseInOut })
          .hitTestBehavior(HitTestMode.None)

        Row()
          .width(26)
          .height(26)
          .borderRadius(13)
          .backgroundColor($r('app.color.brand_primary'))
          .margin({ top: 100, right: 37 })
          .opacity(this.demoPhase === 4 ? 0.32 : 0)
          .scale({
            x: this.demoPhase === 4 ? 1.15 : 0.7,
            y: this.demoPhase === 4 ? 1.15 : 0.7
          })
          .animation({ duration: 320, curve: Curve.EaseInOut })
          .hitTestBehavior(HitTestMode.None)

        Image($r('app.media.guide_hand'))
          .width(28)
          .height(28)
          .draggable(false)
          .margin({ top: 16, right: 114 })
          .opacity(this.demoPhase >= 1 && this.demoPhase <= 4 ? 1 : 0)
          .translate({
            x: this.demoPhase <= 2 ? 108 : 79,
            y: this.demoPhase <= 2
              ? (this.demoPhase === 2 ? 4 : 0)
              : (this.demoPhase === 3 ? 92 : 96)
          })
          .scale({
            x: this.demoPhase === 2 || this.demoPhase === 4 ? 0.92 : 1,
            y: this.demoPhase === 2 || this.demoPhase === 4 ? 0.92 : 1
          })
          .animation({ duration: 320, curve: Curve.EaseInOut })
          .hitTestBehavior(HitTestMode.None)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  EnableDemoCard() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        Column() {
          Stack({ alignContent: Alignment.TopStart }) {
            if (this.imeEnabled) {
              Column() {
                this.InputMethodSelectionDemo()
              }
              .width('100%')
              .padding(16)
            } else {
              Column() {
                this.InputMethodListDemo()
              }
              .width('100%')
              .height('100%')
              .padding(16)
              .backgroundColor($r('app.color.bg_guide_screen'))
              .opacity(this.stepOneListVisible ? 1 : 0)
              .translate({ y: this.stepOneListVisible ? 0 : -8 })
              .offset({ x: this.stepOneListSlide ? -this.stepOneSlideDistance() : 0 })

              Column() {
                this.InputMethodDetailDemo()
              }
              .width('100%')
              .height('100%')
              .padding(16)
              .backgroundColor($r('app.color.bg_guide_screen'))
              .opacity(this.stepOneDetailVisible ? 1 : 0)
              .translate({ y: this.stepOneDetailVisible ? 0 : 8 })
              .offset({ x: this.stepOneDetailSlide ? 0 : this.stepOneSlideDistance() })
            }
          }
          .width('100%')
          .height('100%')
          .clip(true)
          .onAreaChange((_oldValue: Area, newValue: Area) => {
            const width = Number(newValue.width);
            if (!Number.isNaN(width) && width > 0 && width !== this.stepOneViewportWidth) {
              this.stepOneViewportWidth = width;
            }
          })
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor($r('app.color.bg_guide_screen'))
        .borderRadius(24)
        .clip(true)
      }
      .width('100%')
      .height('100%')
      .padding(8)
      .backgroundColor($r('app.color.bg_surface_elevated'))
      .borderRadius(32)

      Row()
        .width('100%')
        .height(this.guideFadeHeight())
        .linearGradient({
          angle: 180,
          colors: this.guideFadeColors()
        })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .constraintSize({ maxWidth: this.demoCardMaxWidth() })
    .height(this.guideCardHeight())
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .onClick(() => {
      if (this.imeEnabled) {
        this.chooseInputMethod();
      } else if (!this.opening) {
        this.openInputMethodSettingsSheet();
      }
    })
  }

  @Builder
  OnboardingContent() {
    Column() {
      Scroll() {
        Column({ space: this.guideSectionGap() }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.imeEnabled) {
              Text('寅虎输入法已启用\n点击下方按钮选择寅虎输入法')
                .fontSize(16)
                .lineHeight(24)
                .fontColor($r('app.color.text_primary'))
                .textAlign(TextAlign.Center)
                .width('100%')
            } else {
              Text(this.isPcDevice()
                ? '点击下方按钮，\n在「键盘 > 输入法」中找到寅虎输入法启用'
                : '点击下方按钮，\n在「输入法」中找到寅虎输入法启用')
                .fontSize(16)
                .lineHeight(24)
                .fontColor($r('app.color.text_primary'))
                .textAlign(TextAlign.Center)
                .width('100%')
                .opacity(this.demoPhase < 2 ? 1 : 0)
                .translate({ y: this.demoPhase < 2 ? 0 : -6 })
                .animation({ duration: 380, curve: Curve.EaseInOut })
              Text('打开「启用寅虎输入法」开关')
                .fontSize(16)
                .lineHeight(24)
                .fontColor($r('app.color.text_primary'))
                .textAlign(TextAlign.Center)
                .width('100%')
                .opacity(this.demoPhase >= 2 && this.demoPhase < 4 ? 1 : 0)
                .translate({
                  y: this.demoPhase < 2 ? 6 : (this.demoPhase < 4 ? 0 : -6)
                })
                .animation({ duration: 380, curve: Curve.EaseInOut })
              Text('打开「完整体验模式」开关')
                .fontSize(16)
                .lineHeight(24)
                .fontColor($r('app.color.text_primary'))
                .textAlign(TextAlign.Center)
                .width('100%')
                .opacity(this.demoPhase >= 4 ? 1 : 0)
                .translate({ y: this.demoPhase >= 4 ? 0 : 6 })
                .animation({ duration: 380, curve: Curve.EaseInOut })
            }
          }
          .width('100%')
          .constraintSize({ minHeight: 52 })
          .padding({ left: 16, right: 16 })

          Row() {
            this.EnableDemoCard()
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .justifyContent(FlexAlign.Center)

          if (this.notice.length > 0) {
            Text(this.notice)
              .fontSize(12)
              .lineHeight(18)
              .fontColor(this.noticeIsError ? $r('app.color.text_danger') : $r('app.color.text_link'))
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ left: 16, right: 16 })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: this.guideTopPadding(), bottom: 16 })
        .alignItems(HorizontalAlign.Center)
        .opacity(this.pageReady ? 1 : 0)
        .translate({ y: this.pageReady ? 0 : 16 })
        .animation({ duration: 420, curve: Curve.EaseOut })
      }
      .width('100%')
      .constraintSize({ maxWidth: this.contentMaxWidth() })
      .layoutWeight(1)
      .scrollable(ScrollDirection.Vertical)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
      .onAreaChange((_oldValue: Area, newValue: Area) => {
        const height = Number(newValue.height);
        if (!Number.isNaN(height) && height > 0 && height !== this.scrollViewportHeight) {
          this.scrollViewportHeight = height;
        }
      })

      Column({ space: 16 }) {
        Row() {
          if (this.opening) {
            LoadingProgress()
              .width(18)
              .height(18)
              .color($r('app.color.text_inverse'))
              .margin({ right: 8 })
          } else if (this.imeEnabled) {
            Image($r('app.media.ic_check_line'))
              .width(16)
              .height(16)
              .objectFit(ImageFit.Contain)
              .draggable(false)
              .colorFilter(this.secondaryIconFilter)
              .margin({ right: 8 })
          }
          Text(this.imeEnabled ? '已启用寅虎输入法' : (this.opening ? '正在打开设置…' : '第一步  启用寅虎输入法'))
            .fontSize(16)
            .lineHeight(24)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.imeEnabled ? $r('app.color.text_disabled') : $r('app.color.text_inverse'))
          if (!this.imeEnabled && !this.opening) {
            Blank()
            Image($r('app.media.ic_chevron_right_line'))
              .width(22)
              .height(22)
              .objectFit(ImageFit.Contain)
              .draggable(false)
              .colorFilter(this.inverseIconFilter)
          }
        }
        .width('100%')
        .padding({ left: 24, right: 24, top: 16, bottom: 16 })
        .borderRadius(28)
        .alignItems(VerticalAlign.Center)
        .linearGradient({
          angle: 90,
          colors: this.imeEnabled
            ? [[$r('app.color.bg_disabled'), 0], [$r('app.color.bg_disabled'), 1]]
            : [[$r('app.color.brand_gradient_start'), 0], [$r('app.color.brand_gradient_end'), 1]]
        })
        .enabled(!this.imeEnabled && !this.opening)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
        .accessibilityText(this.imeEnabled ? '寅虎输入法已启用' : '第一步 启用寅虎输入法')
        .onClick(() => {
          if (!this.imeEnabled && !this.opening) {
            this.openInputMethodSettingsSheet();
          }
        })

        Row() {
          Text('第二步  选择寅虎输入法')
            .fontSize(16)
            .lineHeight(24)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.imeEnabled ? $r('app.color.text_inverse') : $r('app.color.text_disabled'))
          Blank()
          Image($r('app.media.ic_chevron_right_line'))
            .width(22)
            .height(22)
            .objectFit(ImageFit.Contain)
            .draggable(false)
            .colorFilter(this.imeEnabled ? this.inverseIconFilter : this.secondaryIconFilter)
        }
        .width('100%')
        .padding({ left: 24, right: 24, top: 16, bottom: 16 })
        .borderRadius(28)
        .alignItems(VerticalAlign.Center)
        .linearGradient({
          angle: 90,
          colors: this.imeEnabled
            ? [[$r('app.color.brand_gradient_start'), 0], [$r('app.color.brand_gradient_end'), 1]]
            : [[$r('app.color.bg_disabled'), 0], [$r('app.color.bg_disabled'), 1]]
        })
        .enabled(this.imeEnabled)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
        .accessibilityText('第二步 选择寅虎输入法')
        .onClick(() => {
          if (this.imeEnabled) {
            this.chooseInputMethod();
          }
        })

        if (this.isPcDevice()) {
          Text('如启用或切换后未生效，请重启电脑')
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
            .textAlign(TextAlign.Center)
            .width('100%')
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: this.contentMaxWidth() })
      .padding({ left: 16, right: 16, top: 8, bottom: 16 + this.navigationInset() })
    }
    .width('100%')
    .height('100%')
    .linearGradient({
      angle: 180,
      colors: [
        [$r('app.color.bg_guide_top'), 0],
        [$r('app.color.bg_guide_bottom'), 0.46],
        [$r('app.color.bg_guide_bottom'), 1]
      ]
    })
  }

  build() {
    Stack() {
      this.OnboardingContent()

      SchemePreparationOverlay()
    }
    .width('100%')
    .height('100%')
  }
}
