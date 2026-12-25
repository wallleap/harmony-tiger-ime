import { bundleManager, common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { SETTINGS_HEADER_CONTENT_TOP_INSET, SettingsImmersiveHeader, SettingsLinkRow } from '../components/SettingsComponents';

interface InfoRouteParams {
  type: string;
}

@Entry
@Component
struct AboutSettings {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State versionName: string = '1.0.0';
  @State versionCode: number = 0;
  private mainWindow: window.Window | undefined = undefined;
  private readonly projectUrl: string = 'https://github.com/wallleap/harmony-tiger-ime';
  private readonly icpUrl: string = 'https://beian.miit.gov.cn/';

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.initWindow();
    this.loadVersion();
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

  private loadVersion(): void {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      this.versionName = info.versionName;
      this.versionCode = info.versionCode;
    } catch (_error) {
      // Keep the bundled fallback version when bundle metadata is unavailable.
    }
  }

  private openInfo(type: string): void {
    const params: InfoRouteParams = { type: type };
    this.getUIContext().getRouter().pushUrl({ url: 'pages/InfoPage', params: params }).catch(() => {
      this.showToast('无法打开说明页');
    });
  }

  private openExternal(url: string): void {
    try {
      this.uiContext().openLink(url, { appLinkingOnly: false }).catch(() => {
        this.showToast('无法打开浏览器');
      });
    } catch (_error) {
      this.showToast('无法打开浏览器');
    }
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

  private async initWindow(): Promise<void> {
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
  DividerRow() {
    Divider().strokeWidth(1).color($r('app.color.divider')).margin({ left: 16, right: 16 })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 8 }) {
            Stack({ alignContent: Alignment.Center }) {
              Image($r('app.media.foreground'))
                .width('100%')
                .height('100%')
                .objectFit(ImageFit.Contain)
                .draggable(false)
            }
            .width(88)
            .height(88)
            .borderRadius(22)
            .backgroundColor($r('app.color.brand_primary'))
            .clip(true)
            Text('寅虎输入法')
              .fontSize(24)
              .lineHeight(36)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text(`版本 ${this.versionName}${this.versionCode > 0 ? `（${this.versionCode}）` : ''}`)
              .fontSize(13)
              .lineHeight(20)
              .fontColor($r('app.color.text_secondary'))
            Text('本地离线输入 · 核心引擎 tigirl')
              .fontSize(13)
              .lineHeight(20)
              .fontColor($r('app.color.text_secondary'))
          }
          .width('100%')
          .padding({ top: 20, bottom: 20 })
          .alignItems(HorizontalAlign.Center)

          Column() {
            SettingsLinkRow({
              title: '版本信息',
              subtitle: `${this.versionName} · 核心引擎 tigirl · 包名 cn.oicode.tiger_ime`,
              showIcon: false
            })
            this.DividerRow()
            SettingsLinkRow({
              title: '开源许可',
              subtitle: 'GPL-3.0-only · 核心引擎与第三方说明',
              showIcon: false,
              onTap: () => this.openInfo('license')
            })
            this.DividerRow()
            SettingsLinkRow({
              title: '项目主页',
              subtitle: 'github.com/wallleap/harmony-tiger-ime',
              showIcon: false,
              onTap: () => this.openExternal(this.projectUrl)
            })
          }
          .width('100%')
          .backgroundColor($r('app.color.bg_surface'))
          .borderRadius(16)
          .clip(true)

          Text('寅虎输入法使用 GPL-3.0-only 许可发布。第三方组件和码表来源可在开源许可中查看')
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .padding({ left: 16, right: 16 })

          Text('赣ICP备20000895号-5A')
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ left: 16, right: 16 })
            .onClick(() => this.openExternal(this.icpUrl))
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
        title: '关于寅虎输入法',
        topInset: this.statusBarHeight,
        onBack: () => {
          this.getUIContext().getRouter().back();
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
  }
}
