import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { SETTINGS_HEADER_CONTENT_TOP_INSET, SettingsImmersiveHeader, SettingsSwitchRow } from '../components/SettingsComponents';
import { navigateBackFromMainApp } from '../inputmethod/MainAppNavigation';
import {
  notifyPermissionStateChanged,
  STORAGE_PERMISSION_REVISION
} from '../inputmethod/PermissionRefresh';
import { hasMicrophonePermission, requestMicrophonePermissionWithGuide } from '../inputmethod/VoicePermission';
import { VOICE_HOTWORD_LIMIT, VoiceSettingsStore } from '../inputmethod/VoiceSettingsStore';
import { validateVoiceApiKeyConnection } from '../inputmethod/VoiceAsr';
import { resolveVoiceEngine } from '../inputmethod/VoiceEnginePolicy';
import { withBooleanSetting } from '../inputmethod/SettingsMutations';
import { SettingsStore } from '../inputmethod/SettingsStore';
import { configDirectory, openSharedSettings, resolveStorageRoot } from '../inputmethod/SharedStorage';

interface InfoRouteParams {
  type: string;
}

@Component
struct VoiceEngineOption {
  @Prop label: string = '';
  @Prop selected: boolean = false;
  onSelect: () => void = () => {};

  build() {
    Row({ space: 4 }) {
      if (this.selected) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(14)
          .fontColor([Color.White])
      }
      Text(this.label)
        .fontSize(14)
        .fontColor(this.selected ? Color.White : $r('app.color.text_primary'))
        .maxLines(1)
    }
    .layoutWeight(1)
    .height(36)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(18)
    .backgroundColor(this.selected ? $r('app.color.brand_primary') : $r('app.color.bg_control'))
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
    .accessibilityText(this.label)
    .onClick(() => {
      this.onSelect();
    })
  }
}

@Entry
@Component
struct VoiceSettings {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State loaded: boolean = false;
  @State voiceLiveOutput: boolean = false;
  @State voiceEngine: string = 'auto';
  @State keySaved: boolean = false;
  @State keyDraft: string = '';
  @State keyMessage: string = '';
  @State keySaving: boolean = false;
  @State hotwordsDraft: string = '';
  @State hotwordsMessage: string = '';
  @State hotwordsSaving: boolean = false;
  @State microphoneGranted: boolean = false;
  @State requestingMicrophone: boolean = false;
  @StorageLink(STORAGE_PERMISSION_REVISION) @Watch('onPermissionRevisionChanged')
  permissionRevision: number = 0;
  private store: SettingsStore | undefined = undefined;
  private voice: VoiceSettingsStore | undefined = undefined;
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
    this.startPermissionPolling();
    if (this.loaded) {
      this.refresh();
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
    try {
      const storage = await resolveStorageRoot(this.uiContext());
      this.store = await openSharedSettings(this.uiContext());
      this.voice = new VoiceSettingsStore(configDirectory(storage.root));
      const currentSettings = this.store.load();
      this.voiceLiveOutput = currentSettings.voiceLiveOutput;
      this.voiceEngine = currentSettings.voiceEngine;
      this.keySaved = this.voice.hasSavedKey();
      this.hotwordsDraft = (await this.voice.loadHotwords()).join('，');
      this.refreshPermissionState();
      this.loaded = true;
    } catch (_error) {
      this.keyMessage = '语音设置读取失败，请返回后重试';
    }
  }

  private activeEngine(): string {
    return resolveVoiceEngine(this.voiceEngine, this.keySaved);
  }

  private isXiaoyiSelected(): boolean {
    return this.activeEngine() === 'xiaoyi';
  }

  private async selectVoiceEngine(engine: string): Promise<void> {
    if (this.store === undefined || this.voiceEngine === engine) {
      return;
    }
    const previous = this.voiceEngine;
    const nextSettings = this.store.load();
    nextSettings.voiceEngine = engine;
    try {
      this.store.save(nextSettings);
      this.voiceEngine = nextSettings.voiceEngine;
    } catch (_error) {
      this.voiceEngine = previous;
      this.showToast('识别引擎切换失败，请稍后重试');
    }
  }

  private refreshPermissionState(): void {
    this.microphoneGranted = hasMicrophonePermission();
  }

  private startPermissionPolling(): void {
    if (this.permissionRefreshTimer !== -1) {
      return;
    }
    this.refreshPermissionState();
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

  private async toggleLiveOutput(value: boolean): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    try {
      const next = withBooleanSetting(this.store.load(), 'voiceLiveOutput', value);
      if (next === null) {
        return;
      }
      this.store.save(next);
      this.voiceLiveOutput = next.voiceLiveOutput;
    } catch (_error) {
      this.showToast('实时输出设置保存失败');
    }
  }

  private async saveKey(): Promise<void> {
    if (this.keySaving || this.voice === undefined) {
      return;
    }
    const value = this.keyDraft.trim();
    if (value.length === 0) {
      this.keyMessage = '请输入 API Key';
      return;
    }
    this.keySaving = true;
    this.keyMessage = '正在连接语音服务验证 Key…';
    try {
      await validateVoiceApiKeyConnection(value);
      await this.voice.save(value);
      this.keySaved = this.voice.hasSavedKey();
      this.keyDraft = '';
      this.keyMessage = 'API Key 验证通过并已保存';
    } catch (error) {
      const detail = (error as Error).message;
      this.keyMessage = typeof detail === 'string' && detail.length > 0 ? detail : 'API Key 保存失败';
    } finally {
      this.keySaving = false;
    }
  }

  private async clearKey(): Promise<void> {
    if (this.keySaving || this.voice === undefined) {
      return;
    }
    this.keySaving = true;
    try {
      await this.voice.save('');
      this.keySaved = false;
      this.keyDraft = '';
      this.keyMessage = 'API Key 已清除';
    } catch (_error) {
      this.keyMessage = 'API Key 清除失败';
    } finally {
      this.keySaving = false;
    }
  }

  private async saveHotwords(): Promise<void> {
    if (this.hotwordsSaving || this.voice === undefined) {
      return;
    }
    this.hotwordsSaving = true;
    this.hotwordsMessage = '正在保存…';
    try {
      const words = await this.voice.saveHotwords(this.hotwordsDraft);
      this.hotwordsDraft = words.join('，');
      this.hotwordsMessage = words.length > 0 ? `已保存 ${words.length} 个热词` : '已清空语音热词';
    } catch (error) {
      const detail = (error as Error).message;
      this.hotwordsMessage = typeof detail === 'string' && detail.length > 0 ? detail : '语音热词保存失败';
    } finally {
      this.hotwordsSaving = false;
    }
  }

  private async clearHotwords(): Promise<void> {
    if (this.hotwordsSaving || this.voice === undefined) {
      return;
    }
    this.hotwordsSaving = true;
    try {
      await this.voice.saveHotwords('');
      this.hotwordsDraft = '';
      this.hotwordsMessage = '已清空语音热词';
    } catch (_error) {
      this.hotwordsMessage = '语音热词清除失败';
    } finally {
      this.hotwordsSaving = false;
    }
  }

  private async requestMicrophone(): Promise<void> {
    if (this.requestingMicrophone) {
      return;
    }
    this.requestingMicrophone = true;
    try {
      const result = await requestMicrophonePermissionWithGuide(this.uiContext());
      this.microphoneGranted = result.granted || hasMicrophonePermission();
      if (!this.microphoneGranted) {
        this.showToast('尚未允许使用麦克风，可再次点击继续开启');
      }
    } catch (_error) {
      this.showToast('无法申请麦克风权限，请在系统设置中开启');
    } finally {
      this.requestingMicrophone = false;
      notifyPermissionStateChanged();
    }
  }

  private openGuide(): void {
    const params: InfoRouteParams = { type: 'voiceKey' };
    this.getUIContext().getRouter().pushUrl({ url: 'pages/InfoPage', params: params }).catch(() => {
      this.showToast('无法打开获取指引');
    });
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
  PrimaryButton(label: string, enabled: boolean, action: () => void) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Text(label)
        .fontSize(15)
        .lineHeight(22)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_inverse'))
    }
    .height(42)
    .padding({ left: 20, right: 20 })
    .backgroundColor($r('app.color.brand_primary'))
    .borderRadius(21)
    .enabled(enabled)
    .opacity(enabled ? 1 : 0.45)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
    .accessibilityText(label)
    .onClick(() => {
      action();
    })
  }

  @Builder
  TextButton(label: string, danger: boolean, action: () => void) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Text(label)
        .fontSize(14)
        .lineHeight(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(danger ? $r('app.color.text_danger') : $r('app.color.brand_primary'))
    }
    .height(40)
    .padding({ left: 12, right: 12 })
    .backgroundColor(Color.Transparent)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
    .accessibilityText(label)
    .onClick(() => {
      action();
    })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column({ space: 12 }) {
          if (!this.loaded && this.keyMessage.length === 0) {
            LoadingProgress()
              .width(32)
              .height(32)
              .color($r('app.color.brand_primary'))
              .margin({ top: 48 })
          } else {
            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text('按住说话')
                  .fontSize(15)
                  .lineHeight(22)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                Text('长按键盘空格键或左 Alt 说话，可滑向取消、持续识别或换行；点击工具栏麦克风直接持续识别。语音功能需开启完全访问。')
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor($r('app.color.text_secondary'))
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .padding(16)
            .backgroundColor($r('app.color.bg_surface'))
            .borderRadius(16)

            Column({ space: 10 }) {
              Text('识别引擎')
                .fontSize(16)
                .lineHeight(24)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
              Row({ space: 8 }) {
                VoiceEngineOption({
                  label: '小艺（本地离线）',
                  selected: this.isXiaoyiSelected(),
                  onSelect: () => {
                    this.selectVoiceEngine('xiaoyi');
                  }
                })
                VoiceEngineOption({
                  label: '豆包（云端 API）',
                  selected: !this.isXiaoyiSelected(),
                  onSelect: () => {
                    this.selectVoiceEngine('doubao');
                  }
                })
              }
              .width('100%')
              Text(this.isXiaoyiSelected()
                ? '使用华为系统本地语音识别，免 API Key，支持中文普通话。未手动切换前默认在已保存 Key 时使用豆包、未保存时使用小艺。'
                : '使用火山引擎豆包实时语音识别，支持高准确率模型；需要联网并配置 API Key。')
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
            }
            .width('100%')
            .padding(16)
            .backgroundColor($r('app.color.bg_surface'))
            .borderRadius(16)

            Column() {
              SettingsSwitchRow({
                title: '实时输出',
                subtitle: '边说边写入编辑框；关闭后在识别结束时上屏',
                isOn: this.voiceLiveOutput,
                onToggle: (value: boolean) => {
                  this.toggleLiveOutput(value);
                }
              })
              Divider().strokeWidth(1).color($r('app.color.divider')).margin({ left: 16, right: 16 })
              Row({ space: 12 }) {
                Column({ space: 2 }) {
                  Text('麦克风权限')
                    .fontSize(16)
                    .lineHeight(24)
                    .fontColor($r('app.color.text_primary'))
                  Text(this.microphoneGranted ? '已授权使用麦克风' : '尚未授权，语音输入前需要开启')
                    .fontSize(12)
                    .lineHeight(18)
                    .fontColor(this.microphoneGranted ? $r('app.color.text_secondary') : $r('app.color.text_danger'))
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                if (!this.microphoneGranted) {
                  this.PrimaryButton('授权', !this.requestingMicrophone, () => {
                    this.requestMicrophone();
                  })
                }
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 10, bottom: 10 })
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .padding({ top: 4, bottom: 4 })
            .backgroundColor($r('app.color.bg_surface'))
            .borderRadius(16)

            if (!this.isXiaoyiSelected()) {
              Column({ space: 10 }) {
                Text('API Key')
                  .fontSize(16)
                  .lineHeight(24)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                  .width('100%')
                Text(this.keySaved ? '已保存到安全存储，输入新 Key 可覆盖。' : '未配置。密钥由火山引擎语音服务使用，仅在需要时读取。')
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                TextInput({ text: this.keyDraft, placeholder: '输入新的 API Key' })
                  .type(InputType.Password)
                  .height(44)
                  .fontSize(15)
                  .fontColor($r('app.color.text_primary'))
                  .placeholderColor($r('app.color.text_tertiary'))
                  .backgroundColor($r('app.color.bg_surface_nested'))
                  .borderRadius(12)
                  .onChange((value: string) => {
                    this.keyDraft = value;
                    this.keyMessage = '';
                  })
                Row({ space: 8 }) {
                  this.TextButton('获取 API Key', false, () => {
                    this.openGuide();
                  })
                  Blank()
                  if (this.keySaved) {
                    this.TextButton('清除 Key', true, () => {
                      this.clearKey();
                    })
                  }
                  this.PrimaryButton(this.keySaving ? '保存中' : '保存 Key', !this.keySaving && this.keyDraft.trim().length > 0, () => {
                    this.saveKey();
                  })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
                if (this.keyMessage.length > 0) {
                  Text(this.keyMessage)
                    .fontSize(12)
                    .lineHeight(18)
                    .fontColor($r('app.color.text_secondary'))
                    .width('100%')
                }
              }
              .width('100%')
              .padding(16)
              .backgroundColor($r('app.color.bg_surface'))
              .borderRadius(16)
              }

            Column({ space: 10 }) {
              Text('语音热词')
                .fontSize(16)
                .lineHeight(24)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
              Text(this.isXiaoyiSelected()
                ? '使用逗号、顿号或换行分隔；小艺仅采用其中 2–20 个字符的热词（最多 200 个）。'
                : `使用逗号、顿号或换行分隔，最多 ${VOICE_HOTWORD_LIMIT} 个；可改善人名、品牌及专业术语识别。`)
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
              TextArea({ text: this.hotwordsDraft, placeholder: '例如：寅虎输入法，虎码' })
                .height(96)
                .fontSize(15)
                .fontColor($r('app.color.text_primary'))
                .placeholderColor($r('app.color.text_tertiary'))
                .backgroundColor($r('app.color.bg_surface_nested'))
                .borderRadius(12)
                .onChange((value: string) => {
                  this.hotwordsDraft = value;
                  this.hotwordsMessage = '';
                })
              Row({ space: 8 }) {
                if (this.hotwordsDraft.trim().length > 0) {
                  this.TextButton('清空', true, () => {
                    this.clearHotwords();
                  })
                }
                Blank()
                this.PrimaryButton(this.hotwordsSaving ? '保存中' : '保存热词', !this.hotwordsSaving, () => {
                  this.saveHotwords();
                })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              if (this.hotwordsMessage.length > 0) {
                Text(this.hotwordsMessage)
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor($r('app.color.bg_surface'))
            .borderRadius(16)

            Text(this.isXiaoyiSelected()
              ? '小艺语音在设备本地离线识别，录音不会发送至火山引擎'
              : '云语音会将录音发送至火山引擎进行识别；本地键盘输入与整句模型不依赖该服务')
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
        title: '语音输入',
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
