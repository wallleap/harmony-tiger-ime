import { drawing } from '@kit.ArkGraphics2D';

export const SETTINGS_HEADER_CONTENT_HEIGHT: number = 56;
export const SETTINGS_HEADER_FADE_EXTRA: number = 32;
export const SETTINGS_HEADER_CONTENT_TOP_INSET: number = 86;

const HEADER_CONTROL_SIZE: number = 44;
const HEADER_VISUAL_BOTTOM_INSET: number = (SETTINGS_HEADER_CONTENT_HEIGHT - HEADER_CONTROL_SIZE) / 2;
const HEADER_FADE_RAMP: number = 12;

@Component
export struct LineIcon {
  @Prop icon: Resource = $r('app.media.ic_settings_line');
  @Prop tint: Resource = $r('app.color.text_primary');
  @Prop iconSize: number = 20;

  private colorFilter(): drawing.ColorFilter {
    let value = 0xFF1F2329;
    try {
      const manager = this.getUIContext().getHostContext()?.resourceManager;
      if (manager !== undefined) {
        value = manager.getColorSync(this.tint.id);
      }
    } catch (_error) {
      // Keep a readable fallback if the theme resource cannot be resolved.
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
      .colorFilter(this.colorFilter())
      .accessibilityLevel('no-hide-descendants')
  }
}

@Component
export struct SettingsImmersiveHeader {
  @Prop title: string = '';
  @Prop topInset: number = 0;
  onBack: () => void = () => {};

  private headerBodyHeight(): number {
    return this.topInset + SETTINGS_HEADER_CONTENT_HEIGHT - HEADER_VISUAL_BOTTOM_INSET;
  }

  private headerShellHeight(): number {
    return this.headerBodyHeight() + SETTINGS_HEADER_FADE_EXTRA;
  }

  private headerFadeFullStop(): number {
    const bodyHeight = this.headerBodyHeight();
    return Math.max(0, bodyHeight - HEADER_FADE_RAMP) / this.headerShellHeight();
  }

  private headerBlurEdgeStop(): number {
    return this.headerBodyHeight() / this.headerShellHeight();
  }

  private headerFadeStop(fraction: number): number {
    const edge = this.headerBlurEdgeStop();
    return edge + (1 - edge) * fraction;
  }

  build() {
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

      Row({ space: 8 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(28)
            .fontColor([$r('app.color.text_primary')])
        }
        .width(HEADER_CONTROL_SIZE)
        .height(HEADER_CONTROL_SIZE)
        .borderRadius(22)
        .backgroundColor($r('app.color.bg_control'))
        .responseRegion({ x: -2, y: -2, width: 48, height: 48 })
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
        .accessibilityText('返回')
        .onClick(() => {
          this.onBack();
        })

        Text(this.title)
          .fontSize(20)
          .lineHeight(30)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .height(this.topInset + SETTINGS_HEADER_CONTENT_HEIGHT)
      .padding({ left: 16, right: 16, top: this.topInset })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(this.headerShellHeight())
    .hitTestBehavior(HitTestMode.Transparent)
  }
}

@Component
export struct SettingsLinkRow {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop icon: Resource = $r('app.media.ic_settings_line');
  @Prop tint: Resource = $r('app.color.brand_primary');
  @Prop iconBackground: Resource = $r('app.color.settings_blue_bg');
  @Prop showIcon: boolean = true;
  @State pressed: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      if (this.showIcon) {
        Stack({ alignContent: Alignment.Center }) {
          LineIcon({ icon: this.icon, tint: this.tint, iconSize: 20 })
        }
        .width(32)
        .height(32)
        .borderRadius(9)
        .backgroundColor(this.iconBackground)
      }
      Column({ space: 2 }) {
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
        .fontSize(20)
        .fontColor([$r('app.color.text_tertiary')])
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 14, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.pressed ? $r('app.color.bg_pressed') : Color.Transparent)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .accessibilityText(this.subtitle.length > 0 ? `${this.title}，${this.subtitle}` : this.title)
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
export struct SettingsSwitchRow {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop isOn: boolean = false;
  onToggle: (value: boolean) => void = (_value: boolean) => {};

  build() {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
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
      Toggle({ type: ToggleType.Switch, isOn: this.isOn })
        .selectedColor($r('app.color.brand_primary'))
        .accessibilityText(this.title)
        .onChange((value: boolean) => {
          if (value !== this.isOn) {
            this.onToggle(value);
          }
        })
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
  }
}

@Component
struct CharsetSegment {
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
      if (!this.selected) {
        this.onSelect();
      }
    })
  }
}

@Component
export struct SettingsCharsetRow {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop commonOnly: boolean = false;
  onSelect: (commonOnly: boolean) => void = (_commonOnly: boolean) => {};

  build() {
    Column({ space: 8 }) {
      Column({ space: 2 }) {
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
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Row({ space: 8 }) {
        CharsetSegment({
          label: '常用字集',
          selected: this.commonOnly,
          onSelect: () => this.onSelect(true)
        })
        CharsetSegment({
          label: '全字集',
          selected: !this.commonOnly,
          onSelect: () => this.onSelect(false)
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }
}

@Component
export struct SettingsNumberRow {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop value: number = 1;
  @Prop minimum: number = 1;
  @Prop maximum: number = 10;
  onDecrease: () => void = () => {};
  onIncrease: () => void = () => {};

  private canChange(delta: number): boolean {
    const next = this.value + delta;
    return next >= this.minimum && next <= this.maximum;
  }

  build() {
    Row({ space: 8 }) {
      Column({ space: 2 }) {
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
      Text('−')
        .fontSize(20)
        .lineHeight(30)
        .fontColor(this.canChange(-1) ? $r('app.color.text_primary') : $r('app.color.text_disabled'))
        .width(40)
        .height(40)
        .textAlign(TextAlign.Center)
        .backgroundColor(this.canChange(-1) ? $r('app.color.bg_surface_nested') : $r('app.color.bg_disabled'))
        .borderRadius(12)
        .enabled(this.canChange(-1))
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
        .accessibilityText(`减少${this.title}`)
        .onClick(() => {
          this.onDecrease();
        })
      Text(`${this.value}`)
        .fontSize(16)
        .lineHeight(24)
        .fontColor($r('app.color.text_primary'))
        .width(28)
        .textAlign(TextAlign.Center)
      Text('+')
        .fontSize(20)
        .lineHeight(30)
        .fontColor(this.canChange(1) ? $r('app.color.text_primary') : $r('app.color.text_disabled'))
        .width(40)
        .height(40)
        .textAlign(TextAlign.Center)
        .backgroundColor(this.canChange(1) ? $r('app.color.bg_surface_nested') : $r('app.color.bg_disabled'))
        .borderRadius(12)
        .enabled(this.canChange(1))
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
        .accessibilityText(`增加${this.title}`)
        .onClick(() => {
          this.onIncrease();
        })
    }
    .width('100%')
    .constraintSize({ minHeight: 60 })
    .padding({ left: 16, right: 12, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
  }
}
