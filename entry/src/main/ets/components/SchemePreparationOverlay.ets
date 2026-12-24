import {
  EMPTY_SCHEME_PREPARATION_STATE,
  SchemePreparationState,
  STORAGE_SCHEME_PREPARATION
} from '../inputmethod/SchemeResources';

export function schemePreparationTitle(state: SchemePreparationState): string {
  return state.schemeName.length > 0 ? `正在准备${state.schemeName}码表` : '正在准备码表';
}

export function schemePreparationStatus(state: SchemePreparationState): string {
  if (state.waiting) {
    return '正在等待其他任务完成…';
  }
  if (state.resourceName.length > 0) {
    const current = Math.min(state.total, state.completed + 1);
    return `正在解压 ${state.resourceName}（${current}/${state.total}）`;
  }
  return '正在检查码表资源…';
}

@Component
export struct SchemePreparationOverlay {
  @StorageLink(STORAGE_SCHEME_PREPARATION) state: SchemePreparationState = EMPTY_SCHEME_PREPARATION_STATE;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.state.active) {
        Column({ space: 16 }) {
          LoadingProgress()
            .width(48)
            .height(48)
            .color($r('app.color.brand_primary'))
          Text(schemePreparationTitle(this.state))
            .fontSize(20)
            .lineHeight(30)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .textAlign(TextAlign.Center)
          Text(schemePreparationStatus(this.state))
            .fontSize(14)
            .lineHeight(21)
            .fontColor($r('app.color.text_secondary'))
            .textAlign(TextAlign.Center)
          Text('请不要切换页面或退出应用\n以免码表准备中断')
            .fontSize(14)
            .lineHeight(21)
            .fontColor($r('app.color.text_secondary'))
            .textAlign(TextAlign.Center)
            .margin({ top: 8 })
        }
        .width('100%')
        .padding({ left: 32, right: 32 })
        .alignItems(HorizontalAlign.Center)
      }
    }
    .width(this.state.active ? '100%' : 0)
    .height(this.state.active ? '100%' : 0)
    .backgroundColor($r('app.color.bg_canvas'))
    .hitTestBehavior(this.state.active ? HitTestMode.Block : HitTestMode.None)
    .zIndex(1000)
    .visibility(this.state.active ? Visibility.Visible : Visibility.None)
    .accessibilityGroup(this.state.active)
    .accessibilityText(this.state.active
      ? `${schemePreparationTitle(this.state)}，请不要切换页面或退出应用，以免码表准备中断`
      : '')
  }
}
