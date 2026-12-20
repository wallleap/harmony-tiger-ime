import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { redirectToOnboardingIfNeeded } from '../inputmethod/ImeSetup';
import { schemeName } from '../inputmethod/SchemeCatalog';
import { SettingsStore } from '../inputmethod/SettingsStore';
import { DEFAULT_SCHEME_NAME } from '../inputmethod/ImeTypes';
import { VoiceSettingsStore } from '../inputmethod/VoiceSettingsStore';
import { requestMicrophonePermissionWithGuide } from '../inputmethod/VoicePermission';

const READ_PASTEBOARD_PERMISSION: Permissions = 'ohos.permission.READ_PASTEBOARD';
const HEADER_EXPANDED_HEIGHT: number = 152;
const HEADER_COLLAPSED_HEIGHT: number = 56;
const HEADER_COLLAPSE_DISTANCE: number = HEADER_EXPANDED_HEIGHT - HEADER_COLLAPSED_HEIGHT;
const HEADER_FADE_EXTRA: number = 32;
const HEADER_FADE_RAMP: number = 12;
const EXPANDED_ICON_SIZE: number = 72;
const HEADER_VISUAL_BOTTOM_INSET: number = (HEADER_EXPANDED_HEIGHT - EXPANDED_ICON_SIZE) / 2;
const LIST_TOP_PADDING: number = 4;
const COLLAPSED_ICON_SIZE: number = 28;
const EXPANDED_ICON_RADIUS: number = 20;
const COLLAPSED_ICON_RADIUS: number = 8;
const EXPANDED_GAP: number = 16;
const COLLAPSED_GAP: number = 8;
const EXPANDED_TITLE_SIZE: number = 30;
const COLLAPSED_TITLE_SIZE: number = 20;
const PROJECT_URL: string = 'https://github.com/wallleap/harmony-tiger-ime';
const ISSUES_URL: string = 'https://github.com/wallleap/harmony-tiger-ime/issues';

interface InfoRouteParams {
  type: string;
}

@Component
struct SettingsLinkRow {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop padTop: number = 12;
  @Prop padBottom: number = 12;
  @State pressed: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 16 }) {
      Column({ space: 4 }) {
        Text(this.title)
          .fontSize(16)
          .lineHeight(24)
          .fontColor($r('app.color.text_primary'))
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(24)
        .fontColor([$r('app.color.text_tertiary')])
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 16, top: this.padTop, bottom: this.padBottom })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.pressed ? $r('app.color.bg_pressed') : $r('app.color.bg_surface'))
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .accessibilityText(this.title)
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      this.onTap();
    })
  }
}

@Component
struct SettingsStaticRow {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop padTop: number = 12;
  @Prop padBottom: number = 12;

  build() {
    Row() {
      Column({ space: 4 }) {
        Text(this.title)
          .fontSize(16)
          .lineHeight(24)
          .fontColor($r('app.color.text_primary'))
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.text_secondary'))
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 16, top: this.padTop, bottom: this.padBottom })
    .alignItems(VerticalAlign.Center)
  }
}

@Entry
@Component
struct Settings {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State collapseProgress: number = 0;
  @State pasteboardGranted: boolean = false;
  @State pasteboardChecked: boolean = false;
  @State schemeSubtitle: string = `当前：${DEFAULT_SCHEME_NAME}`;
  @State voiceKeyDraft: string = '';
  @State voiceKeySaved: boolean = false;
  @State voiceLiveOutput: boolean = false;
  @State voiceMessage: string = '';
  @State voiceHotwordsDraft: string = '';
  @State voiceHotwordsMessage: string = '';
  @State voiceHotwordsSaving: boolean = false;

  private mainWindow: window.Window | undefined = undefined;
  private scroller: Scroller = new Scroller();
  private store: SettingsStore | undefined = undefined;
  private voiceStore: VoiceSettingsStore | undefined = undefined;
  private checkingSetup: boolean = false;
  private leavingForOnboarding: boolean = false;
  private requestingPasteboard: boolean = false;
  private requestingMicrophone: boolean = false;
  private pasteboardDeniedOnce: boolean = false;

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.initImmersiveInsets();
  }

  onPageShow(): void {
    this.ensureImeSetup();
    this.refreshPasteboardPermission();
    this.refreshSchemeSubtitle();
    this.voiceKeySaved = this.voiceSettingsStore().hasSavedKey();
    this.voiceLiveOutput = this.settingsStore().load().voiceLiveOutput;
    this.voiceSettingsStore().loadHotwords().then((words: string[]) => {
      this.voiceHotwordsDraft = words.join('，');
    }).catch(() => {
      this.voiceHotwordsMessage = '语音热词读取失败';
    });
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

  private refreshPasteboardPermission(): void {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const status = abilityAccessCtrl.createAtManager().checkAccessTokenSync(
        info.appInfo.accessTokenId, READ_PASTEBOARD_PERMISSION);
      this.pasteboardGranted = status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
      this.pasteboardChecked = true;
    } catch (_error) {
      this.pasteboardChecked = false;
    }
  }

  private pasteboardSubtitle(): string {
    if (!this.pasteboardChecked) {
      return '用于记录剪贴板历史并提供快捷粘贴';
    }
    return this.pasteboardGranted ? '已授权，可自动记录复制的文字' : '未授权，点击开启剪贴板读取权限';
  }

  private settingsStore(): SettingsStore {
    if (this.store === undefined) {
      this.store = new SettingsStore(`${this.uiContext().filesDir}/config`);
    }
    return this.store;
  }

  private voiceSettingsStore(): VoiceSettingsStore {
    if (this.voiceStore === undefined) {
      // 共享 data-group-id 获批后，将这里改为共享配置目录即可同时共享 Key 与语音热词。
      this.voiceStore = new VoiceSettingsStore(this.uiContext().filesDir);
    }
    return this.voiceStore;
  }

  private async saveVoiceHotwords(): Promise<void> {
    if (this.voiceHotwordsSaving) {
      return;
    }
    this.voiceHotwordsSaving = true;
    this.voiceHotwordsMessage = '正在保存…';
    try {
      const words = await this.voiceSettingsStore().saveHotwords(this.voiceHotwordsDraft);
      this.voiceHotwordsDraft = words.join('，');
      this.voiceHotwordsMessage = words.length > 0
        ? `已保存 ${words.length} 个热词（键盘当前以输入法面板为准）`
        : '已清空热词（键盘当前以输入法面板为准）';
    } catch (error) {
      const detail = (error as Error).message;
      this.voiceHotwordsMessage = typeof detail === 'string' && detail.length > 0
        ? detail : '语音热词保存失败';
    } finally {
      this.voiceHotwordsSaving = false;
    }
  }

  private async clearVoiceHotwords(): Promise<void> {
    if (this.voiceHotwordsSaving) {
      return;
    }
    this.voiceHotwordsSaving = true;
    try {
      await this.voiceSettingsStore().saveHotwords('');
      this.voiceHotwordsDraft = '';
      this.voiceHotwordsMessage = '已清空热词（键盘当前以输入法面板为准）';
    } catch (error) {
      const detail = (error as Error).message;
      this.voiceHotwordsMessage = typeof detail === 'string' && detail.length > 0
        ? detail : '语音热词清除失败';
    } finally {
      this.voiceHotwordsSaving = false;
    }
  }

  private updateVoiceOutput(value: boolean): void {
    try {
      const next = this.settingsStore().load();
      next.voiceLiveOutput = value;
      this.settingsStore().save(next);
      this.voiceLiveOutput = value;
    } catch (_error) {
      this.showToast('语音输出设置保存失败');
    }
  }

  private async requestMicrophone(): Promise<void> {
    if (this.requestingMicrophone) {
      return;
    }
    this.requestingMicrophone = true;
    try {
      const result = await requestMicrophonePermissionWithGuide(this.uiContext());
      if (result.granted) {
        this.showToast('已允许使用麦克风');
      } else if (result.failed) {
        this.showToast('无法打开麦克风授权引导，请在系统设置中开启');
      } else if (result.settingsGuideUsed) {
        this.showToast('未授予麦克风权限，请按系统引导或到系统设置中开启');
      } else if (!result.dialogShown) {
        this.showToast('当前无法弹出麦克风授权，请到系统设置中开启');
      } else {
        this.showToast('尚未允许，可再次点击“授权麦克风”继续开启');
      }
    } catch (_error) {
      this.showToast('无法申请麦克风权限，请在系统设置中开启');
    } finally {
      this.requestingMicrophone = false;
    }
  }

  private refreshSchemeSubtitle(): void {
    try {
      this.schemeSubtitle = `当前：${schemeName(this.settingsStore().load().schemeId)}`;
    } catch (_error) {
      this.schemeSubtitle = `当前：${DEFAULT_SCHEME_NAME}`;
    }
  }

  private async onPasteboardPermissionTap(): Promise<void> {
    if (this.requestingPasteboard) {
      return;
    }
    this.refreshPasteboardPermission();
    if (this.pasteboardGranted) {
      this.showToast('已获得剪贴板读取权限');
      return;
    }
    this.requestingPasteboard = true;
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      if (this.pasteboardDeniedOnce) {
        const statuses = await atManager.requestPermissionOnSetting(this.uiContext(), [READ_PASTEBOARD_PERMISSION]);
        this.pasteboardGranted = statuses.length > 0 && statuses[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
      } else {
        const result = await atManager.requestPermissionsFromUser(this.uiContext(), [READ_PASTEBOARD_PERMISSION]);
        this.pasteboardGranted = result.authResults.length > 0 &&
          result.authResults[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
        if (!this.pasteboardGranted) {
          this.pasteboardDeniedOnce = true;
        }
      }
      this.pasteboardChecked = true;
      this.showToast(this.pasteboardGranted ? '已允许读取剪贴板' : '未授予剪贴板读取权限');
    } catch (_error) {
      this.showToast('无法申请剪贴板权限，请在系统设置中开启');
    } finally {
      this.requestingPasteboard = false;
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

  private lerp(from: number, to: number, progress: number): number {
    return from + (to - from) * progress;
  }

  private updateCollapse(): void {
    const offset = this.scroller.currentOffset().yOffset;
    const next = Math.min(1, Math.max(0, offset / HEADER_COLLAPSE_DISTANCE));
    if (Math.abs(next - this.collapseProgress) >= 0.002) {
      this.collapseProgress = next;
    }
  }

  private headerContentHeight(): number {
    return this.lerp(HEADER_EXPANDED_HEIGHT, HEADER_COLLAPSED_HEIGHT, this.collapseProgress);
  }

  private headerHeight(): number {
    return this.statusBarHeight + this.headerContentHeight();
  }

  private headerBodyHeight(): number {
    const verticalMargin = (this.headerContentHeight() - this.iconSize()) / 2;
    return this.headerHeight() - verticalMargin;
  }

  private headerShellHeight(): number {
    return this.headerBodyHeight() + HEADER_FADE_EXTRA;
  }

  private headerFadeFullStop(): number {
    const fullHeight = this.headerBodyHeight();
    return Math.max(0, fullHeight - HEADER_FADE_RAMP) / (fullHeight + HEADER_FADE_EXTRA);
  }

  private headerBlurEdgeStop(): number {
    const fullHeight = this.headerBodyHeight();
    return fullHeight / (fullHeight + HEADER_FADE_EXTRA);
  }

  private headerFadeStop(fraction: number): number {
    const edge = this.headerBlurEdgeStop();
    return edge + (1 - edge) * fraction;
  }

  private iconSize(): number {
    return this.lerp(EXPANDED_ICON_SIZE, COLLAPSED_ICON_SIZE, this.collapseProgress);
  }

  private iconRadius(): number {
    return this.lerp(EXPANDED_ICON_RADIUS, COLLAPSED_ICON_RADIUS, this.collapseProgress);
  }

  private headerGap(): number {
    return this.lerp(EXPANDED_GAP, COLLAPSED_GAP, this.collapseProgress);
  }

  private titleSize(): number {
    return this.lerp(EXPANDED_TITLE_SIZE, COLLAPSED_TITLE_SIZE, this.collapseProgress);
  }

  private openInfo(type: string): void {
    const params: InfoRouteParams = { type: type };
    this.getUIContext().getRouter()
      .pushUrl({ url: 'pages/InfoPage', params: params })
      .catch(() => {
        this.showToast('无法打开说明页');
      });
  }

  private openSchemeSettings(): void {
    this.getUIContext().getRouter()
      .pushUrl({ url: 'pages/SchemeSettings' })
      .catch(() => {
        this.showToast('无法打开输入方案');
      });
  }

  private openModelSettings(): void {
    this.getUIContext().getRouter()
      .pushUrl({ url: 'pages/ModelSettings' })
      .catch(() => {
        this.showToast('无法打开模型管理');
      });
  }

  private openPrivacyPolicy(): void {
    this.getUIContext().getRouter()
      .pushUrl({ url: 'pages/PrivacyPolicy' })
      .catch(() => {
        this.showToast('无法打开隐私协议');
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

  @Builder
  GroupTitle(title: string) {
    Text(title)
      .fontSize(14)
      .lineHeight(21)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_secondary'))
      .width('100%')
      .padding({ left: 16, right: 16 })
  }

  @Builder
  RowDivider() {
    Divider()
      .strokeWidth(1)
      .color($r('app.color.divider'))
      .margin({ left: 16, right: 16 })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll(this.scroller) {
        Column() {
          Column({ space: 24 }) {
            Column({ space: 16 }) {
              Column() {
                SettingsLinkRow({
                  title: '输入方案',
                  subtitle: this.schemeSubtitle,
                  onTap: () => {
                    this.openSchemeSettings();
                  }
                })
              }
              .width('100%')
              .backgroundColor($r('app.color.bg_surface'))
              .borderRadius(16)
              .clip(true)

              Column() {
                SettingsLinkRow({
                  title: '模型管理',
                  subtitle: '整句模型下载与管理',
                  onTap: () => {
                    this.openModelSettings();
                  }
                })
              }
              .width('100%')
              .backgroundColor($r('app.color.bg_surface'))
              .borderRadius(16)
              .clip(true)
            }
            .width('100%')

            Column({ space: 8 }) {
              this.GroupTitle('语音输入')
              Column({ space: 12 }) {
                Text('主应用与输入法暂未获得共享沙箱。当前以输入法面板中的 API Key、输出模式和语音热词为准；这里保存的配置暂不在键盘生效。')
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
                Text('如何获取火山引擎 API Key ›')
                  .fontSize(14)
                  .fontColor($r('app.color.brand_primary'))
                  .onClick(() => this.openInfo('voiceKey'))
                TextInput({ placeholder: this.voiceKeySaved ? '已保存，输入新 API Key 以替换' : '火山引擎 API Key',
                  text: this.voiceKeyDraft })
                  .type(InputType.Password)
                  .onChange((value: string) => { this.voiceKeyDraft = value; })
                Row({ space: 16 }) {
                  Column({ space: 2 }) {
                    Text('实时输出')
                      .fontSize(14)
                      .fontColor($r('app.color.text_primary'))
                    Text('开启后软键盘边说边写入编辑框；外接键盘在悬浮胶囊内实时预览，松手后上屏')
                      .fontSize(12)
                      .fontColor($r('app.color.text_secondary'))
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  Toggle({ type: ToggleType.Switch, isOn: this.voiceLiveOutput })
                    .selectedColor($r('app.color.brand_primary'))
                    .onChange((value: boolean) => this.updateVoiceOutput(value))
                }
                Row({ space: 20 }) {
                  Text('保存')
                    .fontColor($r('app.color.brand_primary'))
                    .onClick(() => {
                      if (this.voiceKeyDraft.trim().length === 0) {
                        return;
                      }
                      this.voiceSettingsStore().save(this.voiceKeyDraft.trim()).then(() => {
                        this.voiceKeyDraft = '';
                        this.voiceKeySaved = true;
                        this.voiceMessage = '已加密保存，需在输入法面板配置才会生效';
                      }).catch(() => { this.voiceMessage = '保存失败'; });
                    })
                  Text('清除')
                    .fontColor($r('app.color.text_danger'))
                    .onClick(() => {
                      this.voiceSettingsStore().save('').then(() => {
                        this.voiceKeyDraft = '';
                        this.voiceKeySaved = false;
                        this.voiceMessage = '已清除';
                      }).catch(() => { this.voiceMessage = '清除失败'; });
                    })
                  Text('授权麦克风')
                    .fontColor($r('app.color.brand_primary'))
                    .onClick(() => { this.requestMicrophone(); })
                }
                Text(this.voiceMessage)
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
                Divider()
                  .color($r('app.color.divider'))
                  .strokeWidth(1)
                Text('语音热词（可选）')
                  .fontSize(14)
                  .fontColor($r('app.color.text_primary'))
                Text('用于改善人名、品牌和专业术语的近音误识别；多个词可用逗号、顿号或换行分隔。')
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
                TextArea({
                  placeholder: '例如：接入、虎码、专有名词',
                  text: this.voiceHotwordsDraft
                })
                  .height(80)
                  .onChange((value: string) => { this.voiceHotwordsDraft = value; })
                Row({ space: 20 }) {
                  Text(this.voiceHotwordsSaving ? '保存中' : '保存热词')
                    .fontColor($r('app.color.brand_primary'))
                    .opacity(this.voiceHotwordsSaving ? 0.4 : 1)
                    .onClick(() => { this.saveVoiceHotwords(); })
                  Text('清除热词')
                    .fontColor($r('app.color.text_danger'))
                    .opacity(this.voiceHotwordsSaving ? 0.4 : 1)
                    .onClick(() => { this.clearVoiceHotwords(); })
                }
                Text(this.voiceHotwordsMessage)
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
              }
              .width('100%')
              .padding(16)
              .backgroundColor($r('app.color.bg_surface'))
              .borderRadius(16)
            }
            .width('100%')

            Column({ space: 8 }) {
              this.GroupTitle('使用与帮助')
              Column() {
                SettingsLinkRow({
                  title: '使用说明',
                  subtitle: '启用、切换输入法、在应用内打字的基本步骤',
                  padBottom: 8,
                  onTap: () => {
                    this.openInfo('usage');
                  }
                })
                this.RowDivider()
                SettingsLinkRow({
                  title: '模型下载说明',
                  subtitle: '在输入法面板「设置 > 模型管理」中下载，需开启完全访问',
                  padTop: 8,
                  padBottom: 8,
                  onTap: () => {
                    this.openInfo('model');
                  }
                })
                this.RowDivider()
                SettingsLinkRow({
                  title: '问题反馈',
                  subtitle: 'GitHub Issues',
                  padTop: 8,
                  onTap: () => {
                    this.openExternal(ISSUES_URL);
                  }
                })
              }
              .width('100%')
              .backgroundColor($r('app.color.bg_surface'))
              .borderRadius(16)
              .clip(true)
            }
            .width('100%')

            Column({ space: 8 }) {
              this.GroupTitle('隐私与数据')
              Column() {
                SettingsLinkRow({
                  title: '隐私说明',
                  subtitle: '本地输入不上传；云语音会发送录音至火山引擎',
                  padBottom: 8,
                  onTap: () => {
                    this.openInfo('privacy');
                  }
                })
                this.RowDivider()
                SettingsLinkRow({
                  title: '隐私协议',
                  subtitle: '在应用内查看完整的隐私政策',
                  padTop: 8,
                  padBottom: 8,
                  onTap: () => {
                    this.openPrivacyPolicy();
                  }
                })
                this.RowDivider()
                SettingsLinkRow({
                  title: '剪贴板读取权限',
                  subtitle: this.pasteboardSubtitle(),
                  padTop: 8,
                  onTap: () => {
                    this.onPasteboardPermissionTap();
                  }
                })
              }
              .width('100%')
              .backgroundColor($r('app.color.bg_surface'))
              .borderRadius(16)
              .clip(true)
            }
            .width('100%')

            Column({ space: 8 }) {
              this.GroupTitle('关于')
              Column() {
                SettingsStaticRow({
                  title: '版本信息',
                  subtitle: '1.0.0 · 核心引擎 tigirl',
                  padBottom: 8
                })
                this.RowDivider()
                SettingsLinkRow({
                  title: '开源许可',
                  subtitle: 'GPL-3.0-only · 第三方说明',
                  padTop: 8,
                  padBottom: 8,
                  onTap: () => {
                    this.openInfo('license');
                  }
                })
                this.RowDivider()
                SettingsLinkRow({
                  title: '项目主页',
                  subtitle: 'github.com/wallleap/harmony-tiger-ime',
                  padTop: 8,
                  onTap: () => {
                    this.openExternal(PROJECT_URL);
                  }
                })
              }
              .width('100%')
              .backgroundColor($r('app.color.bg_surface'))
              .borderRadius(16)
              .clip(true)
            }
            .width('100%')
          }
          .width('100%')
          .constraintSize({ maxWidth: 720 })
          .padding({
            left: 16,
            right: 16,
            top: this.statusBarHeight + HEADER_EXPANDED_HEIGHT - HEADER_VISUAL_BOTTOM_INSET +
              HEADER_FADE_EXTRA + LIST_TOP_PADDING,
            bottom: 32 + this.navigationInset()
          })
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .height('100%')
      .scrollable(ScrollDirection.Vertical)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
      .edgeEffect(EdgeEffect.Spring)
      .onDidScroll(() => {
        this.updateCollapse();
      })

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

        Row({ space: this.headerGap() }) {
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.foreground'))
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Contain)
          }
          .width(this.iconSize())
          .height(this.iconSize())
          .borderRadius(this.iconRadius())
          .backgroundColor($r('app.color.brand_primary'))
          .clip(true)

          Text('寅虎输入法')
            .fontSize(this.titleSize())
            .lineHeight(this.titleSize() * 1.5)
            .fontWeight(this.collapseProgress > 0.55 ? FontWeight.Medium : FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .height(this.headerHeight())
        .padding({ left: 16, right: 16, top: this.statusBarHeight })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .height(this.headerShellHeight())
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
  }
}
