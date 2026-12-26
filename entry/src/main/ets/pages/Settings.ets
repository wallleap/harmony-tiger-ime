import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { fileIo as fs } from '@kit.CoreFileKit';
import {
  hasClipboardPermission,
  requestClipboardPermissionWithGuide
} from '../inputmethod/ClipboardPermission';
import { redirectToOnboardingIfNeeded } from '../inputmethod/ImeSetup';
import { MODEL_FILE_NAME } from '../inputmethod/ModelConfig';
import { fontPackDisplayName } from '../inputmethod/FontPackConfig';
import {
  notifyPermissionStateChanged,
  STORAGE_PERMISSION_REVISION
} from '../inputmethod/PermissionRefresh';
import { schemeName } from '../inputmethod/SchemeCatalog';
import { SettingsStore } from '../inputmethod/SettingsStore';
import { configDirectory, openSharedSettings, resolveStorageRoot } from '../inputmethod/SharedStorage';
import { DEFAULT_SCHEME_NAME, FONT_PACK_OFF } from '../inputmethod/ImeTypes';
import { hasMicrophonePermission } from '../inputmethod/VoicePermission';
import { VoiceSettingsStore } from '../inputmethod/VoiceSettingsStore';
import { SettingsLinkRow } from '../components/SettingsComponents';
import { SchemePreparationOverlay } from '../components/SchemePreparationOverlay';

const HEADER_EXPANDED_HEIGHT: number = 152;
const HEADER_COLLAPSED_HEIGHT: number = 56;
const HEADER_COLLAPSE_DISTANCE: number = HEADER_EXPANDED_HEIGHT - HEADER_COLLAPSED_HEIGHT;
const HEADER_FADE_EXTRA: number = 32;
const HEADER_FADE_RAMP: number = 12;
const EXPANDED_ICON_SIZE: number = 72;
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

interface RouteParams {
  section?: string;
  type?: string;
}

@Entry
@Component
struct Settings {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State collapseProgress: number = 0;
  @State schemeSubtitle: string = `当前：${DEFAULT_SCHEME_NAME}`;
  @State selfLearningSubtitle: string = '管理整句自学习与已有记录';
  @State modelSubtitle: string = '下载、更新与运行状态';
  @State fontPackSubtitle: string = '使用系统字体';
  @State voiceSubtitle: string = 'API Key、实时输出与语音热词';
  @State clipboardSubtitle: string = '读取权限与候选显示';
  @State labSubtitle: string = '性能诊断日志与实验功能';
  @State permissionSubtitle: string = '查看麦克风与剪贴板授权状态';
  @State pasteboardGranted: boolean = false;
  @StorageLink(STORAGE_PERMISSION_REVISION) @Watch('onPermissionRevisionChanged')
  permissionRevision: number = 0;

  private mainWindow: window.Window | undefined = undefined;
  private scroller: Scroller = new Scroller();
  private store: SettingsStore | undefined = undefined;
  private checkingSetup: boolean = false;
  private leavingForOnboarding: boolean = false;
  private requestingPasteboard: boolean = false;
  private refreshing: boolean = false;
  private permissionRefreshTimer: number = -1;

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.initImmersiveInsets();
  }

  onPageShow(): void {
    this.ensureImeSetup();
    this.refresh();
    this.startPermissionPolling();
  }

  onPageHide(): void {
    this.stopPermissionPolling();
  }

  private onPermissionRevisionChanged(): void {
    this.refreshPermissionState();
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
    if (this.refreshing) {
      return;
    }
    this.refreshing = true;
    try {
      const storage = await resolveStorageRoot(this.uiContext());
      this.store = await openSharedSettings(this.uiContext());
      const settings = this.store.load();
      this.schemeSubtitle = `当前：${schemeName(settings.schemeId)}`;
      this.selfLearningSubtitle = settings.selfLearning
        ? '自学习已开启 · 查看与清理记录'
        : '自学习已关闭 · 查看已有记录';
      this.modelSubtitle = fs.accessSync(`${storage.root}/models/${MODEL_FILE_NAME}`)
        ? '整句模型已下载' : '下载、更新与运行状态';
      const fontPackId = settings.candidateFontPackId;
      if (fontPackId === FONT_PACK_OFF) {
        this.fontPackSubtitle = '使用系统字体 HarmonyOS Sans';
      } else {
        const installed = fs.accessSync(
          `${storage.root}/fontpacks/${fontPackId}/fontpack.json`);
        this.fontPackSubtitle = installed
          ? `当前：${fontPackDisplayName(fontPackId)}`
          : `当前：${fontPackDisplayName(fontPackId)}（文件缺失）`;
      }
      this.refreshPermissionState();
      const voice = new VoiceSettingsStore(configDirectory(storage.root));
      const voiceKeySaved = voice.hasSavedKey();
      const words = await voice.loadHotwords();
      if (settings.voiceEngine === 'xiaoyi' || (settings.voiceEngine === 'auto' && !voiceKeySaved)) {
        this.voiceSubtitle = '小艺本地离线识别 · 实时输出与热词';
      } else {
        this.voiceSubtitle = voiceKeySaved
          ? `豆包云语音 · API Key 已配置${words.length > 0 ? ` · ${words.length} 个热词` : ''}`
          : (words.length > 0 ? '豆包云语音 · 未配置 API Key' : '豆包云语音 · 待配置 API Key');
      }
      this.labSubtitle = settings.performanceDiagnostics
        ? '性能诊断日志已开启' : '性能诊断日志与实验功能';
    } catch (_error) {
      this.showToast('设置读取失败，请稍后重试');
    } finally {
      this.refreshing = false;
    }
  }

  private refreshPermissionState(): void {
    this.pasteboardGranted = hasClipboardPermission();
    this.clipboardSubtitle = this.pasteboardGranted
      ? '已授权 · 管理候选显示' : '未授权 · 开启剪贴板读取';
    const microphoneGranted = hasMicrophonePermission();
    this.permissionSubtitle =
      `麦克风${microphoneGranted ? '已授权' : '未授权'} · 剪贴板${this.pasteboardGranted ? '已授权' : '未授权'}`;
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

  private async onClipboardTap(): Promise<void> {
    if (this.requestingPasteboard) {
      return;
    }
    if (hasClipboardPermission()) {
      this.openRoute('pages/ClipboardSettings');
      return;
    }
    this.requestingPasteboard = true;
    try {
      const result = await requestClipboardPermissionWithGuide(this.uiContext());
      this.pasteboardGranted = result.granted || hasClipboardPermission();
      this.clipboardSubtitle = this.pasteboardGranted
        ? '已授权 · 管理候选显示' : '未授权 · 开启剪贴板读取';
      if (!this.pasteboardGranted) {
        this.showToast('尚未允许读取剪贴板，可再次点击继续开启');
      }
    } catch (_error) {
      this.showToast('无法申请剪贴板权限，请在系统设置中开启');
    } finally {
      this.requestingPasteboard = false;
      this.refreshPermissionState();
      notifyPermissionStateChanged();
    }
  }

  private openRoute(url: string, params?: RouteParams): void {
    this.getUIContext().getRouter().pushUrl(params === undefined ? { url: url } : { url: url, params: params })
      .catch(() => {
        this.showToast('无法打开该设置页');
      });
  }

  private openInfo(type: string): void {
    const params: RouteParams = { type: type };
    this.openRoute('pages/InfoPage', params);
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

  private cardTopPadding(): number {
    return this.headerShellHeight() + LIST_TOP_PADDING;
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
      .margin({ left: 60, right: 16 })
  }

  @Builder
  Card() {
    Column() {
      SettingsLinkRow({
        title: '输入方案',
        subtitle: this.schemeSubtitle,
        icon: $r('app.media.ic_scheme_line'),
        tint: $r('app.color.brand_primary'),
        iconBackground: $r('app.color.settings_blue_bg'),
        onTap: () => this.openRoute('pages/SchemeSettings')
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '输入与候选',
        subtitle: '最大码长、候选数量与编码显示',
        icon: $r('app.media.ic_candidate_line'),
        tint: $r('app.color.brand_primary'),
        iconBackground: $r('app.color.settings_blue_bg'),
        onTap: () => this.openRoute('pages/PreferenceSettings', { section: 'candidate' })
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '候选注释',
        subtitle: '正常候选与临时拼音反查独立设置',
        icon: $r('app.media.ic_annotation_line'),
        tint: $r('app.color.brand_primary'),
        iconBackground: $r('app.color.settings_blue_bg'),
        onTap: () => this.openRoute('pages/CommentSettings')
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '输入行为',
        subtitle: '中英文标点、Tab、空码与混合输入',
        icon: $r('app.media.ic_behavior_line'),
        tint: $r('app.color.brand_primary'),
        iconBackground: $r('app.color.settings_blue_bg'),
        onTap: () => this.openRoute('pages/PreferenceSettings', { section: 'behavior' })
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '按键设置',
        subtitle: '字母键上滑数字符号与下滑功能',
        icon: $r('app.media.ic_keyboard_line'),
        tint: $r('app.color.brand_primary'),
        iconBackground: $r('app.color.settings_blue_bg'),
        onTap: () => this.openRoute('pages/PreferenceSettings', { section: 'keys' })
      })
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
    .clip(true)
  }

  @Builder
  SmartCard() {
    Column() {
      SettingsLinkRow({
        title: '整句输入',
        subtitle: '提前上屏、自动选重、组句与自学习',
        icon: $r('app.media.ic_sentence_line'),
        tint: $r('app.color.settings_purple_fg'),
        iconBackground: $r('app.color.settings_purple_bg'),
        onTap: () => this.openRoute('pages/PreferenceSettings', { section: 'sentence' })
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '模型管理',
        subtitle: this.modelSubtitle,
        icon: $r('app.media.ic_model_line'),
        tint: $r('app.color.settings_purple_fg'),
        iconBackground: $r('app.color.settings_purple_bg'),
        onTap: () => this.openRoute('pages/ModelSettings')
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '学习管理',
        subtitle: this.selfLearningSubtitle,
        icon: $r('app.media.ic_learning_line'),
        tint: $r('app.color.settings_purple_fg'),
        iconBackground: $r('app.color.settings_purple_bg'),
        onTap: () => this.openRoute('pages/LearningSettings')
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '语音输入',
        subtitle: this.voiceSubtitle,
        icon: $r('app.media.ic_voice_line'),
        tint: $r('app.color.settings_purple_fg'),
        iconBackground: $r('app.color.settings_purple_bg'),
        onTap: () => this.openRoute('pages/VoiceSettings')
      })
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
    .clip(true)
  }

  @Builder
  ToolsCard() {
    Column() {
      SettingsLinkRow({
        title: '候选字体',
        subtitle: this.fontPackSubtitle,
        icon: $r('app.media.ic_document_line'),
        tint: $r('app.color.settings_orange_fg'),
        iconBackground: $r('app.color.settings_orange_bg'),
        onTap: () => this.openRoute('pages/FontPackSettings')
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '常用语',
        subtitle: '管理键盘中快捷输入的短语',
        icon: $r('app.media.ic_phrase_add_line'),
        tint: $r('app.color.settings_orange_fg'),
        iconBackground: $r('app.color.settings_orange_bg'),
        onTap: () => this.openRoute('pages/PhrasesSettings')
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '剪贴板',
        subtitle: this.clipboardSubtitle,
        icon: $r('app.media.ic_clipboard_line'),
        tint: $r('app.color.settings_orange_fg'),
        iconBackground: $r('app.color.settings_orange_bg'),
        onTap: () => {
          this.onClipboardTap();
        }
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '实验室',
        subtitle: this.labSubtitle,
        icon: $r('app.media.ic_lab_line'),
        tint: $r('app.color.settings_orange_fg'),
        iconBackground: $r('app.color.settings_orange_bg'),
        onTap: () => this.openRoute('pages/PreferenceSettings', { section: 'lab' })
      })
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
    .clip(true)
  }

  @Builder
  PrivacyCard() {
    Column() {
      SettingsLinkRow({
        title: '权限管理',
        subtitle: this.permissionSubtitle,
        icon: $r('app.media.ic_shield_line'),
        tint: $r('app.color.settings_green_fg'),
        iconBackground: $r('app.color.settings_green_bg'),
        onTap: () => this.openRoute('pages/PermissionsSettings')
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '隐私说明',
        subtitle: '了解本地输入与语音数据处理',
        icon: $r('app.media.ic_shield_check_line'),
        tint: $r('app.color.settings_green_fg'),
        iconBackground: $r('app.color.settings_green_bg'),
        onTap: () => this.openInfo('privacy')
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '隐私协议',
        subtitle: '在应用内查看完整的隐私政策',
        icon: $r('app.media.ic_document_line'),
        tint: $r('app.color.settings_green_fg'),
        iconBackground: $r('app.color.settings_green_bg'),
        onTap: () => this.openRoute('pages/PrivacyPolicy')
      })
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
    .clip(true)
  }

  @Builder
  HelpCard() {
    Column() {
      SettingsLinkRow({
        title: '使用说明',
        subtitle: '启用、切换输入法与基础操作',
        icon: $r('app.media.ic_book_line'),
        tint: $r('app.color.settings_slate_fg'),
        iconBackground: $r('app.color.settings_slate_bg'),
        onTap: () => this.openInfo('usage')
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '问题反馈',
        subtitle: '通过 GitHub Issues 反馈问题',
        icon: $r('app.media.ic_message_line'),
        tint: $r('app.color.settings_slate_fg'),
        iconBackground: $r('app.color.settings_slate_bg'),
        onTap: () => this.openExternal(ISSUES_URL)
      })
      this.RowDivider()
      SettingsLinkRow({
        title: '关于寅虎输入法',
        subtitle: '版本、开源许可与项目主页',
        icon: $r('app.media.ic_info_line'),
        tint: $r('app.color.settings_slate_fg'),
        iconBackground: $r('app.color.settings_slate_bg'),
        onTap: () => this.openRoute('pages/AboutSettings')
      })
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
    .clip(true)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll(this.scroller) {
        Column() {
          Column({ space: 20 }) {
            Column({ space: 6 }) {
              this.GroupTitle('输入设置')
              this.Card()
            }
            .width('100%')
            Column({ space: 6 }) {
              this.GroupTitle('智能输入')
              this.SmartCard()
            }
            .width('100%')
            Column({ space: 6 }) {
              this.GroupTitle('个性化与工具')
              this.ToolsCard()
            }
            .width('100%')
            Column({ space: 6 }) {
              this.GroupTitle('隐私与权限')
              this.PrivacyCard()
            }
            .width('100%')
            Column({ space: 6 }) {
              this.GroupTitle('帮助与支持')
              this.HelpCard()
            }
            .width('100%')
          }
          .width('100%')
          .constraintSize({ maxWidth: 720 })
          .padding({
            left: 16,
            right: 16,
            top: this.cardTopPadding(),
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
              .draggable(false)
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

      SchemePreparationOverlay()
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
  }
}
