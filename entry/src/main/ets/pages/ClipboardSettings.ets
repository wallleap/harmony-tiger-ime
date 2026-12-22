import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { SETTINGS_HEADER_CONTENT_TOP_INSET, SettingsImmersiveHeader, SettingsSwitchRow } from '../components/SettingsComponents';
import {
  hasClipboardPermission,
  requestClipboardPermissionWithGuide
} from '../inputmethod/ClipboardPermission';
import { cloneSettings, DEFAULT_SETTINGS, ImeSettings } from '../inputmethod/ImeTypes';
import {
  notifyPermissionStateChanged,
  STORAGE_PERMISSION_REVISION
} from '../inputmethod/PermissionRefresh';
import { withBooleanSetting } from '../inputmethod/SettingsMutations';
import { SettingsStore } from '../inputmethod/SettingsStore';
import { openSharedSettings } from '../inputmethod/SharedStorage';

@Entry
@Component
struct ClipboardSettings {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State settings: ImeSettings = cloneSettings(DEFAULT_SETTINGS);
  @State granted: boolean = false;
  @State loaded: boolean = false;
  @State requesting: boolean = false;
  @StorageLink(STORAGE_PERMISSION_REVISION) @Watch('onPermissionRevisionChanged')
  permissionRevision: number = 0;
  private store: SettingsStore | undefined = undefined;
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
    this.granted = hasClipboardPermission();
    this.startPermissionPolling();
    if (this.loaded) {
      this.loadSettings();
    }
  }

  private onPermissionRevisionChanged(): void {
    this.refreshPermissionState();
  }

  onPageHide(): void {
    this.stopPermissionPolling();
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

  private async refresh(): Promise<void> {
    this.refreshPermissionState();
    await this.loadSettings();
  }

  private refreshPermissionState(): void {
    this.granted = hasClipboardPermission();
  }

  private startPermissionPolling(): void {
    if (this.permissionRefreshTimer !== -1) {
      return;
    }
    this.permissionRefreshTimer = setInterval(() => {
      this.refreshPermissionState();
    }, 500);
  }

  private stopPermissionPolling(): void {
    if (this.permissionRefreshTimer === -1) {
      return;
    }
    clearInterval(this.permissionRefreshTimer);
    this.permissionRefreshTimer = -1;
  }

  private async loadSettings(): Promise<void> {
    try {
      this.store = await openSharedSettings(this.uiContext());
      this.settings = this.store.load();
      this.loaded = true;
    } catch (_error) {
      this.showToast('剪贴板设置读取失败');
    }
  }

  private toggleCandidate(value: boolean): void {
    if (this.store === undefined) {
      return;
    }
    try {
      const next = withBooleanSetting(this.store.load(), 'clipboardCandidateDisplay', value);
      if (next === null) {
        return;
      }
      this.store.save(next);
      this.settings = next;
    } catch (_error) {
      this.showToast('剪贴板设置保存失败');
    }
  }

  private async requestPermission(): Promise<void> {
    if (this.requesting) {
      return;
    }
    this.requesting = true;
    try {
      const result = await requestClipboardPermissionWithGuide(this.uiContext());
      this.granted = result.granted || hasClipboardPermission();
      if (!this.granted) {
        this.showToast('尚未允许读取剪贴板，可再次点击继续开启');
      }
    } catch (_error) {
      this.showToast('无法申请剪贴板权限，请在系统设置中开启');
    } finally {
      this.requesting = false;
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
          if (!this.loaded) {
            LoadingProgress()
              .width(32)
              .height(32)
              .color($r('app.color.brand_primary'))
              .margin({ top: 48 })
          } else {
            Column() {
              SettingsSwitchRow({
                title: '在候选中显示剪贴板',
                subtitle: '复制文字后，可在候选栏快捷粘贴最近一条剪贴板内容',
                isOn: this.settings.clipboardCandidateDisplay,
                onToggle: (value: boolean) => {
                  this.toggleCandidate(value);
                }
              })
              Divider().strokeWidth(1).color($r('app.color.divider')).margin({ left: 16, right: 16 })
              Row({ space: 12 }) {
                Column({ space: 2 }) {
                  Text('剪贴板读取权限')
                    .fontSize(16)
                    .lineHeight(24)
                    .fontColor($r('app.color.text_primary'))
                  Text(this.granted ? '已授权，可记录复制的文字' : '未授权，开启后才能读取剪贴板')
                    .fontSize(12)
                    .lineHeight(18)
                    .fontColor(this.granted ? $r('app.color.text_secondary') : $r('app.color.text_danger'))
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                if (!this.granted) {
                  Button({ type: ButtonType.Normal, stateEffect: true }) {
                    Text(this.requesting ? '申请中' : '授权')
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
                  .accessibilityText('授权剪贴板读取')
                  .onClick(() => {
                    this.requestPermission();
                  })
                }
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 12, bottom: 12 })
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .padding({ top: 4, bottom: 4 })
            .backgroundColor($r('app.color.bg_surface'))
            .borderRadius(16)

            Column({ space: 8 }) {
              Text('数据如何保存')
                .fontSize(14)
                .lineHeight(21)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
              Text('剪贴板历史仅保存在本机输入法沙箱中，不会上传。此页面只管理权限和候选开关，不会读取或显示你的剪贴板历史。')
                .fontSize(13)
                .lineHeight(20)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
              Text('密码、验证码等私密输入不会记录为剪贴板候选。')
                .fontSize(13)
                .lineHeight(20)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
            }
            .width('100%')
            .padding(16)
            .backgroundColor($r('app.color.bg_surface'))
            .borderRadius(16)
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
        title: '剪贴板',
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
