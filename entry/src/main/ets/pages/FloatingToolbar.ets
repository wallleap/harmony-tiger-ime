import { drawing } from '@kit.ArkGraphics2D';
import { mediaquery } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { vibrator } from '@kit.SensorServiceKit';
import { getImeController, ImeController } from '../inputmethod/ImeController';
import {
  EMPTY_SNAPSHOT,
  FLOATING_TOOLBAR_HEIGHT,
  FLOATING_TOOLBAR_PC_WIDTH,
  FLOATING_TOOLBAR_WIDTH,
  SnapshotView,
  STORAGE_IS_2IN1
} from '../inputmethod/ImeTypes';

const FLOATING_TOOLBAR_ITEM_WIDTH = 42;
const FLOATING_TOOLBAR_SIDE_PADDING = 4;
const FLOATING_TOOLBAR_ICON_SIZE = 22;
const FLOATING_TOOLBAR_APP_ICON_SIZE = 30;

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
      .colorFilter(this.colorFilter(this.darkMode))
      .accessibilityLevel('no')
  }
}

@Entry
@Component
struct FloatingToolbar {
  @StorageLink('imeSnapshot') snapshot: SnapshotView = EMPTY_SNAPSHOT;
  @StorageProp(STORAGE_IS_2IN1) is2in1: boolean = false;
  @State darkSkin: boolean = false;
  private activeTouchId: number = -1;
  private darkModeListener?: mediaquery.MediaQueryListener;
  private readonly onDarkModeChanged = (result: mediaquery.MediaQueryResult): void => {
    this.darkSkin = result.matches;
  };

  aboutToAppear(): void {
    const listener = this.getUIContext().getMediaQuery().matchMediaSync('(dark-mode: true)');
    this.darkSkin = listener.matches;
    listener.on('change', this.onDarkModeChanged);
    this.darkModeListener = listener;
  }

  aboutToDisappear(): void {
    this.darkModeListener?.off('change', this.onDarkModeChanged);
    this.darkModeListener = undefined;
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

  private openSymbols(): void {
    this.controller()?.requestFloatingTool('numbers');
  }

  private openEmoji(): void {
    this.controller()?.requestFloatingTool('emoji');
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

  private handleToolbarTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      if (event.touches.length !== 1) {
        return;
      }
      const touch = event.touches[0];
      this.activeTouchId = touch.id;
      this.startDrag(touch.displayX, touch.displayY);
      return;
    }
    if (this.activeTouchId < 0) {
      return;
    }
    const touch = this.findTouchById(event, this.activeTouchId);
    if (event.type === TouchType.Move) {
      if (touch !== null) {
        this.dragToolbar(touch.displayX, touch.displayY);
      }
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.activeTouchId = -1;
      if (touch !== null) {
        this.finishDrag(touch.displayX, touch.displayY);
      } else {
        this.finishDrag();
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
    .onClick(() => {
      triggerToolbarHaptic();
      onTap();
    })
  }

  build() {
    Row() {
      Row() {
        Row() {
          Image($r('app.media.foreground'))
            .width(FLOATING_TOOLBAR_APP_ICON_SIZE)
            .height(FLOATING_TOOLBAR_APP_ICON_SIZE)
            .objectFit(ImageFit.Contain)
            .accessibilityLevel('no')
        }
        .width(FLOATING_TOOLBAR_ITEM_WIDTH)
        .height(FLOATING_TOOLBAR_HEIGHT)
        .justifyContent(FlexAlign.Center)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
        .accessibilityText('虎码设置')
        .onClick(() => {
          triggerToolbarHaptic();
          this.openSettings();
        })

        Row()
          .width(1)
          .height(20)
          .backgroundColor($r('app.color.divider'))

        Row() {
          Text(this.snapshot.chinese ? '中' : '英')
            .fontSize(18)
            .lineHeight(24)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
        }
        .width(FLOATING_TOOLBAR_ITEM_WIDTH)
        .height(FLOATING_TOOLBAR_HEIGHT)
        .justifyContent(FlexAlign.Center)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
        .accessibilityText(this.snapshot.chinese ? '切换到英文' : '切换到中文')
        .onClick(() => {
          triggerToolbarHaptic();
          this.toggleChinese();
        })

        if (!this.is2in1) {
          this.ToolbarAction($r('app.media.ic_symbols_line'), '符号', () => {
            this.openSymbols();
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
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(Color.Transparent)
  }
}
