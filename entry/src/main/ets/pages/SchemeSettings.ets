import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { redirectToOnboardingIfNeeded } from '../inputmethod/ImeSetup';
import {
  DEFAULT_SCHEME_ID,
  IME_SCHEMES,
  ImeScheme,
  normalizeSchemeId
} from '../inputmethod/SchemeCatalog';
import { SettingsStore } from '../inputmethod/SettingsStore';
import { openSharedSettings } from '../inputmethod/SharedStorage';

const HEADER_CONTENT_HEIGHT: number = 56;
const HEADER_CONTROL_SIZE: number = 44;
const HEADER_VISUAL_BOTTOM_INSET: number = (HEADER_CONTENT_HEIGHT - HEADER_CONTROL_SIZE) / 2;
const HEADER_FADE_EXTRA: number = 32;
const HEADER_FADE_RAMP: number = 12;
const LIST_TOP_PADDING: number = 4;

@Entry
@Component
struct SchemeSettings {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State currentSchemeId: string = DEFAULT_SCHEME_ID;
  private mainWindow: window.Window | undefined = undefined;
  private store: SettingsStore | undefined = undefined;
  private checkingSetup: boolean = false;
  private leavingForOnboarding: boolean = false;

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.prepareStore();
    this.initImmersiveInsets();
  }

  onPageShow(): void {
    if (this.store !== undefined) {
      this.loadCurrentScheme();
    }
    this.ensureImeSetup();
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

  private loadCurrentScheme(): void {
    if (this.store === undefined) {
      return;
    }
    try {
      this.currentSchemeId = normalizeSchemeId(this.store.load().schemeId);
    } catch (_error) {
      this.currentSchemeId = DEFAULT_SCHEME_ID;
    }
  }

  private async prepareStore(): Promise<void> {
    try {
      this.store = await openSharedSettings(this.uiContext());
      this.loadCurrentScheme();
    } catch (_error) {
      this.showToast('输入方案设置读取失败');
    }
  }

  private selectScheme(scheme: ImeScheme): void {
    if (this.currentSchemeId === scheme.id) {
      this.showToast(`当前已是${scheme.name}`);
      return;
    }
    if (this.store === undefined) {
      this.showToast('输入方案设置尚未就绪');
      return;
    }
    try {
      const store = this.store;
      const next = store.load();
      next.schemeId = scheme.id;
      store.save(next);
      this.currentSchemeId = scheme.id;
      this.showToast(`已切换到${scheme.name}，弹出键盘后生效`);
    } catch (_error) {
      this.showToast('切换输入方案失败，请重试');
    }
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (_error) {
      // Ignore toast failures when the UI context is unavailable.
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

      Text('输入方案')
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

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column() {
          Column({ space: 16 }) {
            Column({ space: 8 }) {
              Text('内置方案')
                .fontSize(14)
                .lineHeight(21)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
                .padding({ left: 16, right: 16 })

              Column() {
                ForEach(IME_SCHEMES, (scheme: ImeScheme, index: number) => {
                  Row({ space: 12 }) {
                    Column({ space: 4 }) {
                      Text(scheme.name)
                        .fontSize(16)
                        .lineHeight(24)
                        .fontColor($r('app.color.text_primary'))
                      Text(scheme.description)
                        .fontSize(12)
                        .lineHeight(18)
                        .fontColor($r('app.color.text_secondary'))
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    if (this.currentSchemeId === scheme.id) {
                      Row({ space: 4 }) {
                        Text('当前')
                          .fontSize(12)
                          .lineHeight(18)
                          .fontColor($r('app.color.brand_primary'))
                        SymbolGlyph($r('sys.symbol.checkmark'))
                          .fontSize(20)
                          .fontColor([$r('app.color.brand_primary')])
                      }
                      .alignItems(VerticalAlign.Center)
                    }
                  }
                  .width('100%')
                  .constraintSize({ minHeight: 64 })
                  .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                  .alignItems(VerticalAlign.Center)
                  .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
                  .accessibilityText(`${scheme.name}，${this.currentSchemeId === scheme.id ? '当前使用' : '点击切换'}`)
                  .onClick(() => {
                    this.selectScheme(scheme);
                  })

                  if (index < IME_SCHEMES.length - 1) {
                    Divider()
                      .color($r('app.color.divider'))
                      .strokeWidth(1)
                      .margin({ left: 16, right: 16 })
                  }
                }, (scheme: ImeScheme) => scheme.id)
              }
              .width('100%')
              .backgroundColor($r('app.color.bg_surface'))
              .borderRadius(16)
              .clip(true)
            }
            .width('100%')

            Text('切换后写入共享设置，输入法会在下一次弹出键盘时自动切换。各方案使用独立的用户词与学习记录')
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
              .padding({ left: 16, right: 16 })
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
