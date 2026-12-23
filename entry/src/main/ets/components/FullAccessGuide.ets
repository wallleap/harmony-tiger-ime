import { inputMethodSettingPath } from '../inputmethod/InputMethodSettingsGuide';
import { LineIcon } from './SettingsComponents';

const GUIDE_CYCLE_MS = 1500;
const EXPANDED_MIN_HEIGHT = 420;

@Component
export struct FullAccessGuide {
  @State demoPhase: number = 0;
  @State viewportHeight: number = 0;
  @State demoWidth: number = 0;
  @State opening: boolean = false;
  featureName: string = '';
  onOpenSettings: () => Promise<boolean> = () => Promise.resolve(false);
  onClose: () => void = () => {};
  private phaseTimer: number = -1;

  aboutToAppear(): void {
    if (this.phaseTimer === -1) {
      this.phaseTimer = setInterval(() => {
        this.demoPhase = (this.demoPhase + 1) % 6;
      }, GUIDE_CYCLE_MS);
    }
  }

  aboutToDisappear(): void {
    if (this.phaseTimer !== -1) {
      clearInterval(this.phaseTimer);
      this.phaseTimer = -1;
    }
  }

  private isExpanded(): boolean {
    return this.viewportHeight >= EXPANDED_MIN_HEIGHT;
  }

  private contentMaxWidth(): number {
    return this.isExpanded() ? 420 : 360;
  }

  private cardHeight(): number {
    if (this.viewportHeight <= 0) {
      return 148;
    }
    if (this.isExpanded()) {
      return Math.min(340, Math.max(240, this.viewportHeight - 180));
    }
    return Math.min(184, Math.max(140, this.viewportHeight - 108));
  }

  private outerPadding(): number {
    return this.isExpanded() ? 8 : 6;
  }

  private screenPaddingVertical(): number {
    return this.isExpanded() ? 16 : 6;
  }

  private contentBottom(): number {
    return this.outerPadding() + this.screenPaddingVertical() + this.headerHeight() +
      this.headerGap() + this.rowHeight() * 2 + 1;
  }

  private cardFadeStart(): number {
    return Math.min(1, Math.max(0, this.contentBottom() / this.cardHeight()));
  }

  private screenFadeStart(): number {
    const height = Math.max(1, this.cardHeight() - this.outerPadding() * 2);
    return Math.min(1, Math.max(0, (this.contentBottom() - this.outerPadding()) / height));
  }

  private headerHeight(): number {
    return this.isExpanded() ? 40 : 26;
  }

  private headerGap(): number {
    return this.isExpanded() ? 24 : 12;
  }

  private rowHeight(): number {
    return this.isExpanded() ? 48 : 36;
  }

  private rowRightPadding(): number {
    return this.isExpanded() ? 8 : 6;
  }

  private firstRowCenter(): number {
    return this.headerHeight() + this.headerGap() + this.rowHeight() / 2;
  }

  private secondRowCenter(): number {
    return this.firstRowCenter() + this.rowHeight() + 1;
  }

  private toggleCenterX(): number {
    return Math.max(0, this.demoWidth - this.rowRightPadding() - 17);
  }

  private haloSize(): number {
    return this.isExpanded() ? 36 : 32;
  }

  private isPressedPhase(): boolean {
    return this.demoPhase === 1 || this.demoPhase === 3;
  }

  private slideDistance(): number {
    return this.demoWidth > 0 ? this.demoWidth : 280;
  }

  private guideTitle(): string {
    return this.featureName.length > 0
      ? `${this.featureName}功能要打开「完整体验模式」开关`
      : '打开「完整体验模式」开关';
  }

  private haloY(): number {
    const center = this.secondRowCenter();
    return center - this.haloSize() / 2;
  }

  private haloX(): number {
    return Math.max(0, this.handTargetX() - this.haloSize() / 2);
  }

  private handX(): number {
    return Math.max(0, this.handTargetX() - 13);
  }

  private handTargetX(): number {
    if (this.demoPhase >= 2) {
      return this.toggleCenterX();
    }
    return Math.max(0, this.demoWidth - this.rowRightPadding() - 7);
  }

  private handY(): number {
    const center = this.secondRowCenter();
    return center - 4;
  }

  private async openSettings(): Promise<void> {
    if (this.opening) {
      return;
    }
    this.opening = true;
    let opened = false;
    try {
      opened = await this.onOpenSettings();
    } catch (_error) {
      opened = false;
    }
    if (!opened) {
      this.showSettingsPath();
    }
    this.opening = false;
  }

  private showSettingsPath(): void {
    try {
      this.getUIContext().getPromptAction().showToast({
        message: `无法自动打开系统设置，请前往「${inputMethodSettingPath()}」开启`,
        duration: 4000
      });
    } catch (_error) {
      // Ignore toast failures when the UI context is unavailable.
    }
  }

  @Builder
  DemoHeader(title: string) {
    Row({ space: this.isExpanded() ? 8 : 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        LineIcon({
          icon: $r('app.media.ic_chevron_left_line'),
          tint: $r('app.color.text_primary'),
          iconSize: this.isExpanded() ? 20 : 14
        })
      }
      .width(this.isExpanded() ? 36 : 24)
      .height(this.isExpanded() ? 36 : 24)
      .borderRadius(this.isExpanded() ? 18 : 12)
      .backgroundColor($r('app.color.bg_control'))

      Text(title)
        .fontSize(this.isExpanded() ? 18 : 14)
        .lineHeight(this.isExpanded() ? 26 : 20)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
    }
    .width('100%')
    .height(this.headerHeight())
    .margin({ bottom: this.headerGap() })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  DemoToggle(row: number) {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width('100%')
        .height('100%')
        .borderRadius(10)
        .backgroundColor((row === 1 ? true : this.demoPhase >= 4)
          ? $r('app.color.brand_primary') : $r('app.color.divider_strong'))
        .animation({ duration: 300, curve: Curve.EaseInOut })
      Row()
        .width(14)
        .height(14)
        .borderRadius(7)
        .backgroundColor($r('app.color.text_inverse'))
        .shadow({ radius: 1.5, color: '#22000000', offsetY: 1 })
        .translate({
          x: (row === 1 ? true : this.demoPhase >= 4) ? 17 : 3
        })
        .animation({ duration: 300, curve: Curve.EaseInOut })
    }
    .width(34)
    .height(20)
  }

  @Builder
  DemoRow(title: string, row: number) {
    Row() {
      Text(title)
        .fontSize(this.isExpanded() ? 14 : 13)
        .lineHeight(21)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
      Blank()
      this.DemoToggle(row)
    }
    .width('100%')
    .height(this.rowHeight())
    .padding({ left: this.isExpanded() ? 12 : 10, right: this.rowRightPadding() })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  DemoCheckCircle() {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph($r('sys.symbol.checkmark'))
        .fontSize(this.isExpanded() ? 13 : 12)
        .fontColor([$r('app.color.text_inverse')])
    }
    .width(18)
    .height(18)
    .borderRadius(9)
    .backgroundColor($r('app.color.brand_primary'))
  }

  @Builder
  DemoMethodRow(title: string, status: string, tiger: boolean) {
    Row({ space: this.isExpanded() ? 10 : 8 }) {
      this.DemoCheckCircle()
      if (title.length > 0) {
        Text(title)
          .fontSize(this.isExpanded() ? 14 : 13)
          .lineHeight(21)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
      } else {
        Row()
          .width(64)
          .height(12)
          .borderRadius(4)
          .backgroundColor($r('app.color.bg_pressed'))
      }
      Blank()
      if (status.length > 0) {
        Text(status)
          .fontSize(this.isExpanded() ? 12 : 11)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
      }
      LineIcon({
        icon: $r('app.media.ic_chevron_right_line'),
        tint: $r('app.color.text_tertiary'),
        iconSize: this.isExpanded() ? 16 : 14
      })
    }
    .width('100%')
    .height(this.rowHeight())
    .padding({ left: this.isExpanded() ? 12 : 10, right: this.rowRightPadding() })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(tiger && this.demoPhase === 1 ? $r('app.color.bg_guide_pressed') : Color.Transparent)
    .animation({ duration: 160, curve: Curve.EaseInOut })
  }

  @Builder
  DemoMethodList() {
    Column() {
      this.DemoMethodRow('', '完整体验模式', false)
      Divider()
        .strokeWidth(1)
        .color($r('app.color.divider'))
        .margin({ left: this.isExpanded() ? 40 : 36, right: this.isExpanded() ? 12 : 10 })
      this.DemoMethodRow('寅虎输入法', '启用', true)
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_control'))
    .borderRadius(this.isExpanded() ? 16 : 12)
    .clip(true)
  }

  @Builder
  DemoDetailRows() {
    Column() {
      this.DemoRow('启用寅虎输入法', 1)
      Divider()
        .strokeWidth(1)
        .color($r('app.color.divider'))
        .margin({ left: this.isExpanded() ? 12 : 10, right: this.isExpanded() ? 12 : 10 })
      this.DemoRow('完整体验模式', 2)
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_control'))
    .borderRadius(this.isExpanded() ? 16 : 12)
    .clip(true)
  }

  @Builder
  DemoCard() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        Column() {
          Stack({ alignContent: Alignment.TopStart }) {
            Stack({ alignContent: Alignment.TopStart }) {
              Column() {
                this.DemoHeader('输入法')
                this.DemoMethodList()
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .offset({ x: this.demoPhase >= 2 ? -this.slideDistance() : 0 })
              .animation({ duration: 320, curve: Curve.EaseInOut })

              Column() {
                this.DemoHeader('寅虎输入法')
                this.DemoDetailRows()
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .offset({ x: this.demoPhase >= 2 ? 0 : this.slideDistance() })
              .animation({ duration: 320, curve: Curve.EaseInOut })
            }
            .width('100%')
            .clip(true)

            Row()
              .width(this.haloSize())
              .height(this.haloSize())
              .borderRadius(this.haloSize() / 2)
              .backgroundColor($r('app.color.brand_primary'))
              .opacity(this.isPressedPhase() ? 0.28 : 0)
              .scale({
                x: this.isPressedPhase() ? 1.12 : 0.7,
                y: this.isPressedPhase() ? 1.12 : 0.7
              })
              .position({ x: this.haloX(), y: this.haloY() })
              .animation({ duration: 300, curve: Curve.EaseInOut })
              .hitTestBehavior(HitTestMode.None)

            Image($r('app.media.guide_hand'))
              .width(28)
              .height(28)
              .draggable(false)
              .position({ x: this.handX(), y: this.handY() })
              .scale({
                x: this.isPressedPhase() ? 0.92 : 1,
                y: this.isPressedPhase() ? 0.92 : 1
              })
              .animation({ duration: 300, curve: Curve.EaseInOut })
              .hitTestBehavior(HitTestMode.None)
          }
          .width('100%')
          .onAreaChange((_oldValue: Area, newValue: Area) => {
            const width = Number(newValue.width);
            if (!Number.isNaN(width) && width > 0 && width !== this.demoWidth) {
              this.demoWidth = width;
            }
          })
        }
        .width('100%')
        .height('100%')
        .padding({
          left: this.isExpanded() ? 16 : 8,
          right: this.isExpanded() ? 16 : 8,
          top: this.isExpanded() ? 16 : 6,
          bottom: this.isExpanded() ? 16 : 6
        })
        .linearGradient({
          angle: 180,
          colors: [
            [$r('app.color.bg_guide_screen'), 0],
            [$r('app.color.bg_guide_screen'), this.screenFadeStart()],
            [$r('app.color.keyboard_deck_transparent'), 1]
          ]
        })
        .borderRadius(this.isExpanded() ? 24 : 16)
        .clip(true)
      }
      .width('100%')
      .height('100%')
      .padding(this.isExpanded() ? 8 : 6)
      .linearGradient({
        angle: 180,
        colors: [
          [$r('app.color.bg_surface_elevated'), 0],
          [$r('app.color.bg_surface_elevated'), this.cardFadeStart()],
          [$r('app.color.keyboard_deck_transparent'), 1]
        ]
      })
      .borderRadius(this.isExpanded() ? 32 : 22)
    }
    .width('100%')
    .constraintSize({ maxWidth: this.contentMaxWidth() })
    .height(this.cardHeight())
    .hitTestBehavior(HitTestMode.None)
  }

  build() {
    Column() {
      Row() {
        Stack({ alignContent: Alignment.Center }) {
          LineIcon({
            icon: $r('app.media.ic_chevron_left_line'),
            tint: $r('app.color.text_primary'),
            iconSize: this.isExpanded() ? 22 : 20
          })
        }
        .width(this.isExpanded() ? 40 : 32)
        .height(this.isExpanded() ? 40 : 32)
        .borderRadius(this.isExpanded() ? 20 : 16)
        .backgroundColor($r('app.color.bg_control'))
        .responseRegion({ x: -8, y: -8, width: this.isExpanded() ? 56 : 48, height: this.isExpanded() ? 56 : 48 })
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
        .accessibilityText('返回键盘')
        .onClick(() => {
          this.onClose();
        })

        Text(this.guideTitle())
          .fontSize(this.isExpanded() ? 17 : 14)
          .lineHeight(this.isExpanded() ? 26 : 20)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .textAlign(TextAlign.Center)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Row()
          .width(this.isExpanded() ? 40 : 32)
      }
      .width('100%')
      .constraintSize({
        maxWidth: this.contentMaxWidth(),
        minHeight: this.isExpanded() ? 52 : 36
      })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          this.DemoCard()
        }
        .width('100%')
        .padding({ left: 0, right: 0, top: this.isExpanded() ? 16 : 4 })
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollable(ScrollDirection.Vertical)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
      .edgeEffect(EdgeEffect.None)

      Column() {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Row({ space: 8 }) {
            if (this.opening) {
              LoadingProgress()
                .width(18)
                .height(18)
                .color($r('app.color.text_inverse'))
            }
            Text(this.opening ? '正在打开设置…' : '前往开启')
              .fontSize(16)
              .lineHeight(24)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_inverse'))
            if (!this.opening) {
              LineIcon({
                icon: $r('app.media.ic_chevron_right_line'),
                tint: $r('app.color.text_inverse'),
                iconSize: 20
              })
            }
          }
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .height(48)
        .borderRadius(24)
        .linearGradient({
          angle: 90,
          colors: [[$r('app.color.brand_gradient_start'), 0], [$r('app.color.brand_gradient_end'), 1]]
        })
        .enabled(!this.opening)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
        .accessibilityText(this.opening ? '正在打开设置' : '前往开启完整体验模式')
        .onClick(() => {
          this.openSettings();
        })
      }
      .width('100%')
      .constraintSize({ maxWidth: this.contentMaxWidth() })
      .padding({ left: 0, right: 0, bottom: this.isExpanded() ? 16 : 6 })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({
      top: this.isExpanded() ? 16 : 8,
      left: 16,
      right: 16
    })
    .backgroundColor($r('app.color.keyboard_deck'))
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      const height = Number(newValue.height);
      if (!Number.isNaN(height) && height > 0 && height !== this.viewportHeight) {
        this.viewportHeight = height;
      }
    })
  }
}
