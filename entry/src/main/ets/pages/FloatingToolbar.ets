import { drawing } from '@kit.ArkGraphics2D';
import { mediaquery } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { vibrator } from '@kit.SensorServiceKit';
import { getImeController, ImeController } from '../inputmethod/ImeController';
import {
  FLOATING_TOOLBAR_HEIGHT,
  FLOATING_TOOLBAR_PC_WIDTH,
  FLOATING_TOOLBAR_WIDTH,
  STORAGE_CHINESE,
  STORAGE_IS_2IN1,
  STORAGE_VOICE_LEVEL,
  STORAGE_VOICE_STATE,
  STORAGE_VOICE_TEXT
} from '../inputmethod/ImeTypes';

const FLOATING_TOOLBAR_ITEM_WIDTH = 42;
const FLOATING_TOOLBAR_SIDE_PADDING = 4;
const FLOATING_TOOLBAR_ICON_SIZE = 22;
const FLOATING_TOOLBAR_APP_ICON_SIZE = 30;
const FLOATING_TOOLBAR_DRAG_THRESHOLD = 6;
const FLOATING_VOICE_CAPSULE_WIDTH = 152;
const FLOATING_VOICE_CAPSULE_PC_WIDTH = 186;
const FLOATING_VOICE_CAPSULE_WIDE_WIDTH = 236;
const TOOLBAR_VOICE_WAVE_INDICES: number[] = [0, 1, 2, 3, 4, 5, 6];

let toolbarHapticFailureLogged = false;

async function triggerToolbarHaptic(): Promise<void> {
  const attributes: vibrator.VibrateAttribute = { usage: 'touch' };
  try {
    const effectId = vibrator.HapticFeedback.EFFECT_HARD;
    if (vibrator.isSupportEffectSync(effectId)) {
      await vibrator.startVibration({
        type: 'preset',
        effectId: effectId,
        count: 1,
        intensity: 100
      }, attributes);
      return;
    }
  } catch (_error) {
    // Try a timed pulse when the preset cannot be queried or played.
  }
  try {
    await vibrator.startVibration({ type: 'time', duration: 24 }, attributes);
  } catch (error) {
    if (!toolbarHapticFailureLogged) {
      toolbarHapticFailureLogged = true;
      hilog.warn(0x0001, 'TigerToolbarHaptic', 'Toolbar vibration unavailable: %{public}s',
        (error as Error).message);
    }
  }
}

@Component
struct ToolbarIcon {
  @Prop icon: Resource = $r('app.media.ic_keyboard_line');
  @Prop tint: Resource = $r('app.color.text_primary');
  @Prop iconSize: number = FLOATING_TOOLBAR_ICON_SIZE;
  @Prop darkMode: boolean = false;

  private colorFilter(darkMode: boolean): drawing.ColorFilter {
    let value = darkMode ? 0xFFF5F7FA : 0xFF1F2329;
    try {
      const manager = this.getUIContext().getHostContext()?.resourceManager;
      if (manager !== undefined) {
        value = manager.getColorSync(this.tint.id);
      }
    } catch (_error) {
      // Use a readable icon color if resource lookup is unavailable.
    }
    return drawing.ColorFilter.createBlendModeColorFilter({
      alpha: (value >>> 24) & 0xFF,
      red: (value >>> 16) & 0xFF,
      green: (value >>> 8) & 0xFF,
      blue: value & 0xFF
    }, drawing.BlendMode.SRC_IN);
  }

  build() {
    Image(this.icon)
      .width(this.iconSize)
      .height(this.iconSize)
      .objectFit(ImageFit.Contain)
      .draggable(false)
      .colorFilter(this.colorFilter(this.darkMode))
      .accessibilityLevel('no')
  }
}

@Component
struct ToolbarVoiceWave {
  @Prop level: number = 0;
  @Prop phase: number = 0;
  @Prop active: boolean = false;

  private normalizedLevel(): number {
    return Math.max(0, Math.min(1, this.level));
  }

  private barHeight(index: number): number {
    const minimum = 3;
    if (!this.active || this.normalizedLevel() < 0.015) {
      return minimum;
    }
    const center = (TOOLBAR_VOICE_WAVE_INDICES.length - 1) / 2;
    const distance = Math.abs(index - center) / Math.max(1, center);
    const centerWeight = 1 - distance * 0.48;
    const waveA = 0.5 + 0.5 * Math.sin(this.phase + index * 0.86);
    const waveB = 0.5 + 0.5 * Math.sin(this.phase * 0.64 - index * 0.43 + 1.1);
    const movement = 0.26 + 0.74 * (waveA * 0.64 + waveB * 0.36);
    const energy = Math.max(0, Math.min(1,
      Math.sqrt(this.normalizedLevel()) * centerWeight * movement));
    return minimum + 27 * energy;
  }

  private barOpacity(): number {
    if (!this.active) {
      return 0.34;
    }
    return 0.5 + 0.5 * Math.min(1, this.normalizedLevel() * 2.6);
  }

  build() {
    Row({ space: 3 }) {
      ForEach(TOOLBAR_VOICE_WAVE_INDICES, (index: number) => {
        Row()
          .width(3)
          .height(this.barHeight(index))
          .borderRadius(1.5)
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [[$r('app.color.brand_gradient_start'), 0],
              [$r('app.color.brand_gradient_end'), 1]]
          })
          .opacity(this.barOpacity())
          .animation({ duration: 70, curve: Curve.EaseOut })
      }, (index: number) => index.toString())
    }
    .width(39)
    .height(30)
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
  }
}

@Entry
@Component
struct FloatingToolbar {
  @StorageLink(STORAGE_CHINESE) chinese: boolean = true;
  @StorageProp(STORAGE_IS_2IN1) is2in1: boolean = false;
  @StorageLink(STORAGE_VOICE_STATE) @Watch('onVoiceStateChanged') voiceState: string = 'idle';
  @StorageLink(STORAGE_VOICE_LEVEL) voiceLevel: number = 0;
  @StorageLink(STORAGE_VOICE_TEXT) voiceText: string = '';
  @State darkSkin: boolean = false;
  @State voiceWavePhase: number = 0;
  private activeTouchId: number = -1;
  private voiceWaveTimer: number = -1;
  private touchStartX: number = 0;
  private touchStartY: number = 0;
  private touchMoved: boolean = false;
  private suppressToolbarClick: boolean = false;
  private darkModeListener?: mediaquery.MediaQueryListener;
  private readonly onDarkModeChanged = (result: mediaquery.MediaQueryResult): void => {
    this.darkSkin = result.matches;
  };

  aboutToAppear(): void {
    const listener = this.getUIContext().getMediaQuery().matchMediaSync('(dark-mode: true)');
    this.darkSkin = listener.matches;
    listener.on('change', this.onDarkModeChanged);
    this.darkModeListener = listener;
    if (this.voiceState === 'recording') {
      this.startVoiceWaveTimer();
    }
  }

  aboutToDisappear(): void {
    this.darkModeListener?.off('change', this.onDarkModeChanged);
    this.darkModeListener = undefined;
    this.stopVoiceWaveTimer();
  }

  onVoiceStateChanged(): void {
    if (this.voiceState === 'recording') {
      this.startVoiceWaveTimer();
    } else {
      this.stopVoiceWaveTimer();
      this.voiceWavePhase = 0;
    }
  }

  private startVoiceWaveTimer(): void {
    if (this.voiceWaveTimer >= 0) {
      return;
    }
    this.voiceWaveTimer = setInterval(() => {
      if (this.voiceState !== 'recording') {
        this.stopVoiceWaveTimer();
        return;
      }
      const next = this.voiceWavePhase + 0.38;
      this.voiceWavePhase = next >= 6.2831853 ? next - 6.2831853 : next;
    }, 55);
  }

  private stopVoiceWaveTimer(): void {
    if (this.voiceWaveTimer >= 0) {
      clearInterval(this.voiceWaveTimer);
      this.voiceWaveTimer = -1;
    }
  }

  private isVoiceCaptureState(): boolean {
    return this.voiceState === 'connecting' || this.voiceState === 'recording' ||
      this.voiceState === 'finishing';
  }

  private showVoiceCapsule(): boolean {
    return this.isVoiceCaptureState();
  }

  private voiceCapsuleTitle(): string {
    if (this.voiceState === 'connecting') {
      return '连接中';
    }
    if (this.voiceState === 'finishing') {
      return '完成中';
    }
    return '聆听中';
  }

  private voiceCapsuleHint(): string {
    const toolbarTriggered = this.isToolbarVoiceTriggered();
    if (this.voiceState === 'connecting') {
      return toolbarTriggered ? '请稍候' : '按住 Alt';
    }
    if (this.voiceState === 'finishing') {
      return '请稍候';
    }
    return toolbarTriggered ? '点击结束' : '松开 Alt 结束';
  }

  private isToolbarVoiceTriggered(): boolean {
    return this.controller()?.isVoiceToolbarTriggered() === true;
  }

  private voiceCapsuleSnippet(): string {
    const text = this.voiceText.replace(/\s+/g, ' ').trim();
    if (text.length === 0) {
      return '';
    }
    const limit = this.is2in1 ? 8 : 12;
    return text.length > limit ? `…${text.slice(text.length - limit)}` : text;
  }

  private voiceCapsuleTitleText(): string {
    const snippet = this.voiceCapsuleSnippet();
    return snippet.length > 0 ? snippet : this.voiceCapsuleTitle();
  }

  private voiceCapsuleWidth(): number {
    if (this.voiceCapsuleSnippet().length === 0) {
      return FLOATING_VOICE_CAPSULE_WIDTH;
    }
    return this.is2in1 ? FLOATING_VOICE_CAPSULE_PC_WIDTH : FLOATING_VOICE_CAPSULE_WIDE_WIDTH;
  }

  private controller(): ImeController | null {
    return getImeController();
  }

  private openSettings(): void {
    this.controller()?.openFloatingSettings();
  }

  private toggleChinese(): void {
    this.controller()?.toggleChinese();
  }

  private openEmoji(): void {
    this.controller()?.requestFloatingTool('emoji');
  }

  private startToolbarVoice(): void {
    this.controller()?.startVoiceFromToolbar();
  }

  private openClipboard(): void {
    this.controller()?.requestFloatingTool('clipboard');
  }

  private showSoftKeyboard(): void {
    this.controller()?.showSoftKeyboard();
  }

  private startDrag(pointerX: number, pointerY: number): void {
    this.controller()?.beginFloatingToolbarDrag(pointerX, pointerY);
  }

  private dragToolbar(pointerX: number, pointerY: number): void {
    this.controller()?.moveFloatingToolbarBy(pointerX, pointerY);
  }

  private finishDrag(pointerX?: number, pointerY?: number): void {
    this.controller()?.endFloatingToolbarDrag(pointerX, pointerY);
  }

  private findTouchById(event: TouchEvent, id: number): TouchObject | null {
    for (let index = 0; index < event.touches.length; index++) {
      if (event.touches[index].id === id) {
        return event.touches[index];
      }
    }
    for (let index = 0; index < event.changedTouches.length; index++) {
      if (event.changedTouches[index].id === id) {
        return event.changedTouches[index];
      }
    }
    return null;
  }

  private isPointerMoved(x: number, y: number): boolean {
    return Math.abs(x - this.touchStartX) > FLOATING_TOOLBAR_DRAG_THRESHOLD ||
      Math.abs(y - this.touchStartY) > FLOATING_TOOLBAR_DRAG_THRESHOLD;
  }

  private updateTouchMoved(touch: TouchObject | null): void {
    if (touch !== null && this.isPointerMoved(touch.displayX, touch.displayY)) {
      this.touchMoved = true;
    }
  }

  private handleToolbarClick(event: ClickEvent, onTap: () => void): void {
    const pointerClickMoved = event.sourceTool !== SourceTool.Unknown &&
      this.isPointerMoved(event.displayX, event.displayY);
    const shouldSuppress = this.suppressToolbarClick || this.touchMoved || pointerClickMoved;
    this.suppressToolbarClick = false;
    this.touchMoved = false;
    if (shouldSuppress) {
      return;
    }
    triggerToolbarHaptic();
    onTap();
  }

  private handleToolbarTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      if (event.touches.length !== 1) {
        return;
      }
      const touch = event.touches[0];
      this.activeTouchId = touch.id;
      this.touchStartX = touch.displayX;
      this.touchStartY = touch.displayY;
      this.touchMoved = false;
      this.suppressToolbarClick = false;
      this.startDrag(touch.displayX, touch.displayY);
      return;
    }
    if (this.activeTouchId < 0) {
      return;
    }
    const touch = this.findTouchById(event, this.activeTouchId);
    if (event.type === TouchType.Move) {
      if (touch !== null) {
        this.updateTouchMoved(touch);
        this.dragToolbar(touch.displayX, touch.displayY);
      }
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.activeTouchId = -1;
      this.updateTouchMoved(touch);
      this.suppressToolbarClick = this.touchMoved || event.type === TouchType.Cancel;
      const finishVoiceByTap = event.type === TouchType.Up && !this.touchMoved &&
        this.showVoiceCapsule() && this.isToolbarVoiceTriggered();
      if (touch !== null) {
        this.finishDrag(touch.displayX, touch.displayY);
      } else {
        this.finishDrag();
      }
      if (finishVoiceByTap) {
        triggerToolbarHaptic();
        this.controller()?.stopVoice();
      }
    }
  }

  @Builder
  ToolbarAction(icon: Resource, label: string, onTap: () => void) {
    Row() {
      ToolbarIcon({
        icon: icon,
        iconSize: FLOATING_TOOLBAR_ICON_SIZE,
        tint: $r('app.color.text_primary'),
        darkMode: this.darkSkin
      })
    }
    .width(FLOATING_TOOLBAR_ITEM_WIDTH)
    .height(FLOATING_TOOLBAR_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .borderRadius(20)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
    .accessibilityText(label)
    .onClick((event: ClickEvent) => {
      this.handleToolbarClick(event, onTap);
    }, FLOATING_TOOLBAR_DRAG_THRESHOLD)
  }

  @Builder
  VoiceCapsule() {
    Row({ space: 8 }) {
      ToolbarVoiceWave({
        level: this.voiceLevel,
        phase: this.voiceWavePhase,
        active: this.voiceState === 'recording'
      })
      Column({ space: 1 }) {
        Text(this.voiceCapsuleTitleText())
          .fontSize(13)
          .lineHeight(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.voiceCapsuleHint())
          .fontSize(10)
          .lineHeight(14)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center)
    }
    .width(this.voiceCapsuleWidth())
    .height(FLOATING_TOOLBAR_HEIGHT)
    .padding({ left: 14, right: 14 })
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .animation({ duration: 140, curve: Curve.EaseOut })
    .backgroundColor($r('app.color.bg_surface'))
    .linearGradient({
      angle: 90,
      colors: [[$r('app.color.bg_surface'), 0], [$r('app.color.brand_soft'), 1]]
    })
    .borderRadius(FLOATING_TOOLBAR_HEIGHT / 2)
    .border({ width: 1, color: $r('app.color.brand_muted') })
    .shadow({ radius: 10, color: '#1A000000', offsetY: 2 })
    .onTouch((event: TouchEvent) => {
      this.handleToolbarTouch(event);
    })
    .accessibilityText(this.voiceCapsuleSnippet().length > 0
      ? `${this.voiceCapsuleSnippet()}，${this.voiceCapsuleHint()}`
      : `${this.voiceCapsuleTitle()}，${this.voiceCapsuleHint()}`)
  }

  build() {
    Row() {
      if (this.showVoiceCapsule()) {
        this.VoiceCapsule()
      } else {
        Row() {
          Row() {
            Image($r('app.media.foreground'))
              .width(FLOATING_TOOLBAR_APP_ICON_SIZE)
              .height(FLOATING_TOOLBAR_APP_ICON_SIZE)
              .objectFit(ImageFit.Contain)
              .draggable(false)
              .accessibilityLevel('no')
          }
          .width(FLOATING_TOOLBAR_ITEM_WIDTH)
          .height(FLOATING_TOOLBAR_HEIGHT)
          .justifyContent(FlexAlign.Center)
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
          .accessibilityText('虎码设置')
          .onClick((event: ClickEvent) => {
            this.handleToolbarClick(event, () => {
              this.openSettings();
            });
          }, FLOATING_TOOLBAR_DRAG_THRESHOLD)

          Row()
            .width(1)
            .height(20)
            .backgroundColor($r('app.color.divider'))

          Row() {
            Text(this.chinese ? '中' : '英')
              .fontSize(18)
              .lineHeight(24)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
          }
          .width(FLOATING_TOOLBAR_ITEM_WIDTH)
          .height(FLOATING_TOOLBAR_HEIGHT)
          .justifyContent(FlexAlign.Center)
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
          .accessibilityText(this.chinese ? '切换到英文' : '切换到中文')
          .onClick((event: ClickEvent) => {
            this.handleToolbarClick(event, () => {
              this.toggleChinese();
            });
          }, FLOATING_TOOLBAR_DRAG_THRESHOLD)

          if (!this.is2in1) {
            this.ToolbarAction($r('app.media.ic_voice_line'), '语音输入', () => {
              this.startToolbarVoice();
            })
          }
          this.ToolbarAction($r('app.media.ic_emoji_line'), '表情', () => {
            this.openEmoji();
          })
          this.ToolbarAction($r('app.media.ic_clipboard_line'), '剪贴板', () => {
            this.openClipboard();
          })
          if (!this.is2in1) {
            this.ToolbarAction($r('app.media.ic_keyboard_line'), '显示软键盘', () => {
              this.showSoftKeyboard();
            })
          }
        }
        .width(this.is2in1 ? FLOATING_TOOLBAR_PC_WIDTH : FLOATING_TOOLBAR_WIDTH)
        .height(FLOATING_TOOLBAR_HEIGHT)
        .padding({ left: FLOATING_TOOLBAR_SIDE_PADDING, right: FLOATING_TOOLBAR_SIDE_PADDING })
        .alignItems(VerticalAlign.Center)
        .backgroundColor($r('app.color.bg_surface'))
        .borderRadius(FLOATING_TOOLBAR_HEIGHT / 2)
        .border({ width: 1, color: $r('app.color.divider') })
        .shadow({ radius: 10, color: '#1A000000', offsetY: 2 })
        .onTouch((event: TouchEvent) => {
          this.handleToolbarTouch(event);
        })
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(Color.Transparent)
  }
}
