import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import {
  LineIcon,
  SETTINGS_HEADER_CONTENT_TOP_INSET,
  SettingsImmersiveHeader
} from '../components/SettingsComponents';
import {
  hasClipboardPermission,
  requestClipboardPermissionWithGuide
} from '../inputmethod/ClipboardPermission';
import {
  notifyPermissionStateChanged,
  STORAGE_PERMISSION_REVISION
} from '../inputmethod/PermissionRefresh';
import {
  inputMethodSettingPath,
  openInputMethodSettings as openSystemInputMethodSettings
} from '../inputmethod/InputMethodSettingsGuide';
import { hasMicrophonePermission, requestMicrophonePermissionWithGuide } from '../inputmethod/VoicePermission';

@Component
struct PermissionCard {
  @Prop icon: Resource = $r('app.media.ic_voice_line');
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop granted: boolean = false;
  @Prop requesting: boolean = false;
  @Prop actionLabel: string = '授权';
  onAction: () => void = () => {};

  build() {
    Column() {
      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) {
          LineIcon({
            icon: this.icon,
            tint: this.granted ? $r('app.color.settings_green_fg') : $r('app.color.settings_slate_fg'),
            iconSize: 20
          })
        }
        .width(36)
        .height(36)
        .borderRadius(10)
        .backgroundColor(this.granted ? $r('app.color.settings_green_bg') : $r('app.color.settings_slate_bg'))
        Column({ space: 2 }) {
          Text(this.title)
            .fontSize(16)
            .lineHeight(24)
            .fontColor($r('app.color.text_primary'))
          Text(this.granted ? '已授权' : '未授权')
            .fontSize(12)
            .lineHeight(18)
            .fontColor(this.granted ? $r('app.color.settings_green_fg') : $r('app.color.text_danger'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (!this.granted) {
          Button({ type: ButtonType.Normal, stateEffect: true }) {
            Text(this.requesting ? '申请中' : this.actionLabel)
              .fontSize(14)
              .lineHeight(20)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_inverse'))
          }
          .height(40)
          .padding({ left: 18, right: 18 })
          .backgroundColor($r('app.color.brand_primary'))
          .borderRadius(20)
          .enabled(!this.requesting)
          .accessibilityText(this.actionLabel)
          .onClick(() => {
            this.onAction();
          })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .alignItems(VerticalAlign.Center)
      Divider().strokeWidth(1).color($r('app.color.divider')).margin({ left: 16, right: 16 })
      Text(this.subtitle)
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 14 })
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
  }
}

@Entry
@Component
struct PermissionsSettings {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State microphoneGranted: boolean = false;
  @State clipboardGranted: boolean = false;
  @State microphoneRequesting: boolean = false;
  @State clipboardRequesting: boolean = false;
  @StorageLink(STORAGE_PERMISSION_REVISION) @Watch('onPermissionRevisionChanged')
  permissionRevision: number = 0;
  private mainWindow: window.Window | undefined = undefined;
  private permissionRefreshTimer: number = -1;

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.initWindow();
    this.refresh();
  }

  onPageShow(): void {
    this.refresh();
    this.startPermissionPolling();
  }

  onPageHide(): void {
    this.stopPermissionPolling();
  }

  private onPermissionRevisionChanged(): void {
    this.refresh();
  }

  aboutToDisappear(): void {
    this.stopPermissionPolling();
    if (this.mainWindow !== undefined) {
      try {
        this.mainWindow.off('avoidAreaChange');
      } catch (_error) {
        // Ignore listener cleanup failures during page teardown.
      }
    }
  }

  private refresh(): void {
    this.microphoneGranted = hasMicrophonePermission();
    this.clipboardGranted = hasClipboardPermission();
  }

  private startPermissionPolling(): void {
    if (this.permissionRefreshTimer !== -1) {
      return;
    }
    this.permissionRefreshTimer = setInterval(() => {
      this.refresh();
    }, 500);
  }

  private stopPermissionPolling(): void {
    if (this.permissionRefreshTimer === -1) {
      return;
    }
    clearInterval(this.permissionRefreshTimer);
    this.permissionRefreshTimer = -1;
  }

  private async requestMicrophone(): Promise<void> {
    if (this.microphoneRequesting) {
      return;
    }
    this.microphoneRequesting = true;
    try {
      await requestMicrophonePermissionWithGuide(this.uiContext());
      this.microphoneGranted = hasMicrophonePermission();
      if (!this.microphoneGranted) {
        this.showToast('尚未允许使用麦克风，可再次点击继续开启');
      }
    } catch (_error) {
      this.showToast('无法申请麦克风权限，请在系统设置中开启');
    } finally {
      this.microphoneRequesting = false;
      notifyPermissionStateChanged();
    }
  }

  private async requestClipboard(): Promise<void> {
    if (this.clipboardRequesting) {
      return;
    }
    this.clipboardRequesting = true;
    try {
      await requestClipboardPermissionWithGuide(this.uiContext());
      this.clipboardGranted = hasClipboardPermission();
      if (!this.clipboardGranted) {
        this.showToast('尚未允许读取剪贴板，可再次点击继续开启');
      }
    } catch (_error) {
      this.showToast('无法申请剪贴板权限，请在系统设置中开启');
    } finally {
      this.clipboardRequesting = false;
      notifyPermissionStateChanged();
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

  private async openInputMethodSettings(): Promise<void> {
    const opened = await openSystemInputMethodSettings(this.uiContext());
    if (!opened) {
      this.showToast(`无法自动打开，请前往「${inputMethodSettingPath()}」`);
    }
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

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column({ space: 12 }) {
          PermissionCard({
            icon: $r('app.media.ic_voice_line'),
            title: '麦克风',
            subtitle: '仅在使用语音输入时申请。授权后录音会发送至你配置的火山引擎语音服务进行识别；不使用语音输入时不会录音。',
            granted: this.microphoneGranted,
            requesting: this.microphoneRequesting,
            actionLabel: '授权',
            onAction: () => {
              this.requestMicrophone();
            }
          })
          PermissionCard({
            icon: $r('app.media.ic_clipboard_line'),
            title: '剪贴板读取',
            subtitle: '用于记录剪贴板历史并在候选栏提供快捷粘贴。主应用设置页不会主动读取剪贴板历史。',
            granted: this.clipboardGranted,
            requesting: this.clipboardRequesting,
            actionLabel: '授权',
            onAction: () => {
              this.requestClipboard();
            }
          })
          Column({ space: 10 }) {
            Row({ space: 8 }) {
              Text('输入法完整体验模式')
                .fontSize(16)
                .lineHeight(24)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text('由系统控制')
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .backgroundColor($r('app.color.bg_surface_nested'))
                .borderRadius(8)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            Text('语音输入和模型下载需要开启完整体验模式（即完全访问）。外接键盘悬浮工具条未显示时，手机和平板会自动显示软键盘，可按下方步骤开启')
              .fontSize(13)
              .lineHeight(20)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
            Text(`请前往「${inputMethodSettingPath()}」`)
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
            Button({ type: ButtonType.Normal, stateEffect: true }) {
              Text('前往系统输入法设置')
                .fontSize(14)
                .lineHeight(20)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_inverse'))
            }
            .width('100%')
            .height(42)
            .backgroundColor($r('app.color.brand_primary'))
            .borderRadius(12)
            .accessibilityText('前往系统输入法设置开启完整体验模式')
            .onClick(() => {
              this.openInputMethodSettings();
            })
          }
          .width('100%')
          .padding(16)
          .backgroundColor($r('app.color.bg_surface'))
          .borderRadius(16)
          Text('权限只在你主动使用相关功能时申请。拒绝授权不影响离线字词输入')
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .padding({ left: 16, right: 16 })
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
        title: '权限管理',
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
