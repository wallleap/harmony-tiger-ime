import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { SETTINGS_HEADER_CONTENT_TOP_INSET, SettingsImmersiveHeader, SettingsSwitchRow } from '../components/SettingsComponents';
import { cloneSettings, DEFAULT_SETTINGS, ImeSettings } from '../inputmethod/ImeTypes';
import { navigateBackFromMainApp } from '../inputmethod/MainAppNavigation';
import {
  countLearningEntries,
  LearningCommand,
  LearningCommandStore,
  learningJournalPath
} from '../inputmethod/LearningStore';
import { findScheme } from '../inputmethod/SchemeCatalog';
import { withBooleanSetting } from '../inputmethod/SettingsMutations';
import { SettingsStore } from '../inputmethod/SettingsStore';
import { configDirectory, openSharedSettings, resolveStorageRoot } from '../inputmethod/SharedStorage';

@Entry
@Component
struct LearningSettings {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State settings: ImeSettings = cloneSettings(DEFAULT_SETTINGS);
  @State loaded: boolean = false;
  @State schemeName: string = '虎码整句';
  @State learningCount: number = 0;
  @State command: LearningCommand = { clearPending: false, requestedAt: 0, completedAt: 0 };
  @State confirmClear: boolean = false;
  @State notice: string = '';
  private store: SettingsStore | undefined = undefined;
  private commands: LearningCommandStore | undefined = undefined;
  private mainWindow: window.Window | undefined = undefined;

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.initWindow();
    this.refresh();
  }

  onPageShow(): void {
    if (this.loaded) {
      this.refresh();
    }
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

  private async refresh(): Promise<void> {
    try {
      const storage = await resolveStorageRoot(this.uiContext());
      this.store = await openSharedSettings(this.uiContext());
      this.settings = this.store.load();
      this.schemeName = findScheme(this.settings.schemeId).name;
      this.learningCount = countLearningEntries(learningJournalPath(storage.root, this.settings.schemeId));
      this.commands = new LearningCommandStore(configDirectory(storage.root));
      this.command = this.commands.load();
      this.loaded = true;
    } catch (_error) {
      this.notice = '学习设置读取失败，请返回后重试';
    }
  }

  private toggleLearning(value: boolean): void {
    if (this.store === undefined) {
      return;
    }
    try {
      const next = withBooleanSetting(this.store.load(), 'selfLearning', value);
      if (next === null) {
        return;
      }
      this.store.save(next);
      this.settings = next;
    } catch (_error) {
      this.showToast('自学习设置保存失败');
    }
  }

  private requestClear(): void {
    if (!this.confirmClear) {
      this.confirmClear = true;
      return;
    }
    this.confirmClear = false;
    if (this.commands === undefined) {
      return;
    }
    try {
      this.commands.requestClear();
      this.command = this.commands.load();
      this.notice = '已提交清空请求。下次调起键盘时会先清空当前方案的学习记录，再开始输入';
    } catch (_error) {
      this.notice = '清空请求保存失败，请重试';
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
        Column({ space: 14 }) {
          if (!this.loaded && this.notice.length === 0) {
            LoadingProgress()
              .width(32)
              .height(32)
              .color($r('app.color.brand_primary'))
              .margin({ top: 48 })
          } else {
            Column({ space: 4 }) {
              Text(`${this.learningCount}`)
                .fontSize(34)
                .lineHeight(44)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.brand_primary'))
              Text(`${this.schemeName} · 已保存的整句学习记录`)
                .fontSize(13)
                .lineHeight(20)
                .fontColor($r('app.color.text_secondary'))
            }
            .width('100%')
            .padding(16)
            .backgroundColor($r('app.color.bg_surface'))
            .borderRadius(16)
            .alignItems(HorizontalAlign.Center)

            Column() {
              SettingsSwitchRow({
                title: '整句自学习',
                subtitle: '关闭后暂停学习和使用选词偏好，已有记录会保留',
                isOn: this.settings.selfLearning,
                onToggle: (value: boolean) => {
                  this.toggleLearning(value);
                }
              })
            }
            .width('100%')
            .padding({ top: 4, bottom: 4 })
            .backgroundColor($r('app.color.bg_surface'))
            .borderRadius(16)

            Text('学习记录仅保存在本机共享输入法沙箱内，不会上传；密码、验证码等私密输入不会参与学习。各输入方案分别保存学习记录')
              .fontSize(13)
              .lineHeight(20)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
              .padding({ left: 16, right: 16 })

            if (this.command.clearPending) {
              Row({ space: 10 }) {
                LoadingProgress()
                  .width(20)
                  .height(20)
                  .color($r('app.color.brand_primary'))
                Text('已提交清空请求，等待下一次调起键盘时执行。')
                  .fontSize(13)
                  .lineHeight(20)
                  .fontColor($r('app.color.text_secondary'))
                  .layoutWeight(1)
              }
              .width('100%')
              .padding(14)
              .backgroundColor($r('app.color.brand_soft'))
              .borderRadius(14)
              .alignItems(VerticalAlign.Center)
            } else if (this.command.completedAt > 0) {
              Text('上次清空请求已由键盘执行。清空后无法恢复，已选词习惯回到模型默认排序。')
                .fontSize(13)
                .lineHeight(20)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
                .padding(14)
                .backgroundColor($r('app.color.bg_surface'))
                .borderRadius(14)
            }

            if (this.confirmClear) {
              Row({ space: 12 }) {
                Button({ type: ButtonType.Normal, stateEffect: true }) {
                  Text('取消')
                    .fontSize(15)
                    .lineHeight(22)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_primary'))
                }
                .layoutWeight(1)
                .height(44)
                .backgroundColor($r('app.color.bg_control'))
                .border({ width: 1, color: $r('app.color.divider') })
                .borderRadius(22)
                .onClick(() => {
                  this.confirmClear = false;
                })
                Button({ type: ButtonType.Normal, stateEffect: true }) {
                  Text('确认清空')
                    .fontSize(15)
                    .lineHeight(22)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_danger'))
                }
                .layoutWeight(1)
                .height(44)
                .backgroundColor($r('app.color.danger_soft'))
                .borderRadius(22)
                .enabled(!this.command.clearPending)
                .onClick(() => {
                  this.requestClear();
                })
              }
              .width('100%')
            } else {
              Button({ type: ButtonType.Normal, stateEffect: true }) {
                Text(this.command.clearPending ? '等待键盘执行清空' : '清空当前方案学习记录')
                  .fontSize(15)
                  .lineHeight(22)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_danger'))
              }
              .width('100%')
              .height(46)
              .backgroundColor($r('app.color.danger_soft'))
              .borderRadius(23)
              .enabled(!this.command.clearPending)
              .opacity(this.command.clearPending ? 0.55 : 1)
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
              .onClick(() => {
                this.requestClear();
              })
            }

            if (this.notice.length > 0) {
              Text(this.notice)
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
                .padding({ left: 16, right: 16 })
            }

            Text('学习记录由输入法引擎持有。为避免主应用与正在使用的键盘同时修改记录，清空请求会交由输入法在下次调起时安全执行')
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
        title: '学习管理',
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
