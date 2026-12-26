import { SentencePreferences } from '../components/SentencePreferences';
import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { SETTINGS_HEADER_CONTENT_TOP_INSET, SettingsCharsetRow, SettingsImmersiveHeader, SettingsNumberRow, SettingsSwitchRow } from '../components/SettingsComponents';
import { navigateBackFromMainApp } from '../inputmethod/MainAppNavigation';
import { cloneSettings, DEFAULT_SETTINGS, ImeSettings } from '../inputmethod/ImeTypes';
import { findScheme } from '../inputmethod/SchemeCatalog';
import { withBooleanSetting, withNumberSetting, withSentenceDefaults } from '../inputmethod/SettingsMutations';
import { SettingsStore } from '../inputmethod/SettingsStore';
import { openSharedSettings } from '../inputmethod/SharedStorage';

interface PreferenceRouteParams {
  section?: string;
}

@Entry
@Component
struct PreferenceSettings {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State section: string = 'candidate';
  @State settings: ImeSettings = cloneSettings(DEFAULT_SETTINGS);
  @State loaded: boolean = false;
  @State loadError: string = '';
  private store: SettingsStore | undefined = undefined;
  private mainWindow: window.Window | undefined = undefined;

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as PreferenceRouteParams | undefined;
    if (params !== undefined && typeof params.section === 'string') {
      this.section = params.section;
    }
    this.initWindow();
    this.loadSettings();
  }

  onPageShow(): void {
    if (this.loaded) {
      this.loadSettings();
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

  private async loadSettings(): Promise<void> {
    try {
      this.store = await openSharedSettings(this.uiContext());
      this.settings = this.store.load();
      this.loaded = true;
      this.loadError = '';
    } catch (_error) {
      this.loadError = '设置读取失败，请返回后重试';
    }
  }

  private title(): string {
    if (this.section === 'behavior') {
      return '输入行为';
    }
    if (this.section === 'keys') {
      return '按键设置';
    }
    if (this.section === 'sentence') {
      return '整句输入';
    }
    if (this.section === 'lab') {
      return '实验室';
    }
    return '输入与候选';
  }

  private saveBoolean(name: string, value: boolean): void {
    if (this.store === undefined) {
      return;
    }
    try {
      const next = withBooleanSetting(this.store.load(), name, value);
      if (next === null) {
        return;
      }
      this.store.save(next);
      this.settings = next;
    } catch (_error) {
      this.showToast('设置保存失败，请重试');
    }
  }

  private saveSentence(name: string, value: number, whitelist: string = ''): void {
    if (this.store === undefined) {
      return;
    }
    try {
      const current = this.store.load();
      let next: ImeSettings | null = current;
      if (name === 'reset') {
        next = withSentenceDefaults(current);
      } else if (name === 'fullCodeWhitelist') {
        next.fullCodeWhitelist = whitelist;
      } else {
        next = withNumberSetting(current, name, value);
      }
      if (next !== null) {
        this.store.save(next);
        this.settings = next;
      }
    } catch (_error) {
      this.showToast('设置保存失败，请重试');
    }
  }

  private saveNumber(name: string, delta: number): void {
    if (this.store === undefined) {
      return;
    }
    try {
      const current = this.store.load();
      const value = name === 'maxCodeLength' ? current.maxCodeLength : current.pageSize;
      const next = withNumberSetting(current, name, value + delta);
      if (next === null) {
        return;
      }
      this.store.save(next);
      this.settings = next;
    } catch (_error) {
      this.showToast('设置保存失败，请重试');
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
    Divider()
      .strokeWidth(1)
      .color($r('app.color.divider'))
      .margin({ left: 16, right: 16 })
  }

  @Builder
  CardShell() {
    Column() {
      if (this.section === 'candidate') {
        SettingsNumberRow({
          title: '最大码长',
          subtitle: '输入编码允许的最长字符数（1–16）',
          value: this.settings.maxCodeLength,
          minimum: 1,
          maximum: 16,
          onDecrease: () => this.saveNumber('maxCodeLength', -1),
          onIncrease: () => this.saveNumber('maxCodeLength', 1)
        })
        this.DividerRow()
        SettingsNumberRow({
          title: '外接键盘每页候选数',
          subtitle: '仅用于外接键盘候选窗，软键盘显示全部候选（1–10）',
          value: this.settings.pageSize,
          minimum: 1,
          maximum: 10,
          onDecrease: () => this.saveNumber('pageSize', -1),
          onIncrease: () => this.saveNumber('pageSize', 1)
        })
        this.DividerRow()
        SettingsSwitchRow({
          title: '嵌入编码',
          subtitle: '将未提交的编码显示在编辑框中',
          isOn: this.settings.embedCode,
          onToggle: (value: boolean) => this.saveBoolean('embedCode', value)
        })
        this.DividerRow()
        SettingsCharsetRow({
          title: '检索字集',
          subtitle: '选择常用字集或包含生僻字的全字集；仅影响单字候选',
          commonOnly: this.settings.commonCharsetOnly,
          onSelect: (value: boolean) => this.saveBoolean('commonCharsetOnly', value)
        })
      } else if (this.section === 'lab') {
        SettingsSwitchRow({
          title: '性能诊断日志',
          subtitle: '记录按键、解码、快照和候选显示耗时；不记录输入内容，仅用于排查卡顿',
          isOn: this.settings.performanceDiagnostics,
          onToggle: (value: boolean) => this.saveBoolean('performanceDiagnostics', value)
        })
      } else if (this.section === 'behavior') {
        SettingsSwitchRow({
          title: 'Shift 切换中英文',
          subtitle: '轻按 Shift 切换中英文状态',
          isOn: this.settings.shiftToggle,
          onToggle: (value: boolean) => this.saveBoolean('shiftToggle', value)
        })
        this.DividerRow()
        SettingsSwitchRow({
          title: '英文标点',
          subtitle: '中文输入时使用英文标点符号',
          isOn: this.settings.englishPunctuation,
          onToggle: (value: boolean) => this.saveBoolean('englishPunctuation', value)
        })
        this.DividerRow()
        SettingsSwitchRow({
          title: 'Tab 清空编码',
          subtitle: '无候选时按 Tab 清空当前编码',
          isOn: this.settings.tabClear,
          onToggle: (value: boolean) => this.saveBoolean('tabClear', value)
        })
        this.DividerRow()
        SettingsSwitchRow({
          title: '无候选时重输',
          subtitle: '输入无匹配编码时从新字符开始',
          isOn: this.settings.clearOnNoCode,
          onToggle: (value: boolean) => this.saveBoolean('clearOnNoCode', value)
        })
        this.DividerRow()
        SettingsSwitchRow({
          title: '混合输入',
          subtitle: '支持编码与英文混合输入',
          isOn: this.settings.mixedInput,
          onToggle: (value: boolean) => this.saveBoolean('mixedInput', value)
        })
      } else if (this.section === 'keys') {
        SettingsSwitchRow({
          title: '按键上滑数字符号',
          subtitle: '在字母键显示并启用上滑数字和符号；删除键清空提示与手势、逗号句号上滑及有候选时空格/回车上滑不受影响',
          isOn: this.settings.keySwipeUpEnabled,
          onToggle: (value: boolean) => this.saveBoolean('keySwipeUpEnabled', value)
        })
        this.DividerRow()
        SettingsSwitchRow({
          title: '按键下滑符号功能',
          subtitle: '显示并启用字母键下滑符号及撤销、重做、全选、剪切、复制、粘贴和左右移光标；删除键下滑撤销提示与手势、空格下滑 Tab 及回车下滑换行始终可用',
          isOn: this.settings.keySwipeDownEnabled,
          onToggle: (value: boolean) => this.saveBoolean('keySwipeDownEnabled', value)
        })
      } else {
        SentencePreferences({
          settings: this.settings,
          onToggle: (name: string, value: boolean) => this.saveBoolean(name, value),
          onNumber: (name: string, value: number) => this.saveSentence(name, value),
          onWhitelist: (value: string) => this.saveSentence('fullCodeWhitelist', 0, value),
          onReset: () => this.saveSentence('reset', 0)
        })
      }
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
  }

  private noteText(): string {
    if (this.section === 'candidate') {
      return '修改会写入共享设置，并在下一次弹出键盘时生效';
    }
    if (this.section === 'keys') {
      return '关闭开关会隐藏对应提示并停用字母键手势，基础编辑手势仍按上述说明保留';
    }
    if (this.section === 'sentence') {
      const scheme = findScheme(this.settings.schemeId);
      return scheme.hasSentence
        ? `当前方案为${scheme.name}，已启用本地整句解码。可在「模型管理」查看或下载模型`
        : `当前方案为${scheme.name}，不使用整句模型。切换到虎码整句或五笔86整句后生效`;
    }
    if (this.section === 'lab') {
      return '性能诊断日志仅用于排查卡顿，不记录输入内容；修改会写入共享设置，并在下一次弹出键盘时生效';
    }
    return '修改会立即保存，键盘在下一次弹出时读取最新配置';
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column({ space: 12 }) {
          if (!this.loaded && this.loadError.length === 0) {
            LoadingProgress()
              .width(32)
              .height(32)
              .color($r('app.color.brand_primary'))
              .margin({ top: 48 })
          } else if (this.loadError.length > 0) {
            Text(this.loadError)
              .fontSize(14)
              .fontColor($r('app.color.text_danger'))
              .padding({ top: 32 })
          } else {
            this.CardShell()
            Text(this.noteText())
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.text_secondary'))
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
        title: this.title(),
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
