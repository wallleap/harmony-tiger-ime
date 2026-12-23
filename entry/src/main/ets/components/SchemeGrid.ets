import { IME_SCHEMES, ImeScheme } from '../inputmethod/SchemeCatalog';
import { LineIcon } from './SettingsComponents';

@Component
export struct SchemeGrid {
  @Prop currentSchemeId: string = '';
  onSelect: (scheme: ImeScheme) => void = () => {};

  @Builder
  SchemeTile(scheme: ImeScheme) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column({ space: 6 }) {
        LineIcon({
          icon: scheme.id.startsWith('wubi86') ? $r('app.media.ic_scheme_wubi_line') :
            $r('app.media.ic_scheme_tiger_line'),
          tint: this.currentSchemeId === scheme.id ? $r('app.color.brand_primary') : $r('app.color.text_primary'),
          iconSize: 32
        })
        Text(scheme.name)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .constraintSize({ minHeight: 80 })
      .padding({ left: 4, right: 4, top: 10, bottom: 10 })
      .justifyContent(FlexAlign.Center)

      if (this.currentSchemeId === scheme.id) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(14)
          .fontColor([$r('app.color.brand_primary')])
          .margin({ top: 8, right: 8 })
      }
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
    .accessibilityGroup(true)
    .accessibilityText(scheme.name)
    .accessibilitySelected(this.currentSchemeId === scheme.id)
    .onClick(() => {
      this.onSelect(scheme);
    })
  }

  build() {
    GridRow({ columns: 3, gutter: 8 }) {
      ForEach(IME_SCHEMES, (scheme: ImeScheme) => {
        GridCol() {
          this.SchemeTile(scheme)
        }
      }, (scheme: ImeScheme) => scheme.id)
    }
    .width('100%')
  }
}
