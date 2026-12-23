import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import {
  LineIcon,
  SETTINGS_HEADER_CONTENT_TOP_INSET,
  SettingsImmersiveHeader
} from '../components/SettingsComponents';
import {
  COMMENT_FULL_CODE,
  COMMENT_PINYIN,
  COMMENT_SPLIT,
  COMMENT_UNICODE,
  normalizeCommentOrder,
  normalizeNormalCommentOrder
} from '../inputmethod/CommentParts';
import { navigateBackFromMainApp } from '../inputmethod/MainAppNavigation';
import { cloneSettings, DEFAULT_SETTINGS, ImeSettings } from '../inputmethod/ImeTypes';
import { withBooleanSetting, withCommentOrder } from '../inputmethod/SettingsMutations';
import { SettingsStore } from '../inputmethod/SettingsStore';
import { openSharedSettings } from '../inputmethod/SharedStorage';

const OPTION_HEIGHT: number = 64;
const OPTION_STRIDE: number = 65;
const LONG_PRESS_MS: number = 300;
const DRAG_ANIM_MS: number = 200;

interface CommentOption {
  id: string;
  label: string;
  subtitle: string;
}

const NORMAL_OPTIONS: CommentOption[] = [
  { id: COMMENT_SPLIT, label: '拆分提示', subtitle: '显示字形的拆分部件' },
  { id: COMMENT_PINYIN, label: '拼音', subtitle: '显示候选的拼音注释' },
  { id: COMMENT_UNICODE, label: 'Unicode 分区', subtitle: '显示汉字所属的 Unicode 区域' }
];

const TEMPORARY_OPTIONS: CommentOption[] = [
  { id: COMMENT_SPLIT, label: '拆分提示', subtitle: '显示字形的拆分部件' },
  { id: COMMENT_FULL_CODE, label: '完整编码', subtitle: '显示反查得到的完整编码' },
  { id: COMMENT_PINYIN, label: '拼音', subtitle: '显示候选的拼音注释' },
  { id: COMMENT_UNICODE, label: 'Unicode 分区', subtitle: '显示汉字所属的 Unicode 区域' }
];

@Entry
@Component
struct CommentSettings {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State settings: ImeSettings = cloneSettings(DEFAULT_SETTINGS);
  @State loaded: boolean = false;
  @State dragGroup: string = '';
  @State dragIndex: number = -1;
  @State dragTarget: number = -1;
  @State dragOffset: number = 0;
  @State dragSettling: boolean = false;
  private store: SettingsStore | undefined = undefined;
  private mainWindow: window.Window | undefined = undefined;
  private dragStartY: number = 0;
  private dragTimer: number = -1;
  private dragTouchGroup: string = '';
  private dragTouchIndex: number = -1;
  private dragPressed: boolean = false;

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.initWindow();
    this.loadSettings();
  }

  onPageShow(): void {
    if (this.loaded) {
      this.loadSettings();
    }
  }

  aboutToDisappear(): void {
    this.cancelTimer();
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
    } catch (_error) {
      this.showToast('候选注释设置读取失败');
    }
  }

  private cancelTimer(): void {
    if (this.dragTimer >= 0) {
      clearTimeout(this.dragTimer);
      this.dragTimer = -1;
    }
  }

  private orderFor(group: string): string[] {
    return group === 'temporary'
      ? normalizeCommentOrder(this.settings.tempCommentOrder)
      : normalizeNormalCommentOrder(this.settings.commentOrder);
  }

  private optionsFor(group: string): CommentOption[] {
    const source = group === 'temporary' ? TEMPORARY_OPTIONS : NORMAL_OPTIONS;
    const order = this.orderFor(group);
    const result: CommentOption[] = [];
    for (let index = 0; index < order.length; index++) {
      for (let optionIndex = 0; optionIndex < source.length; optionIndex++) {
        if (source[optionIndex].id === order[index]) {
          result.push(source[optionIndex]);
          break;
        }
      }
    }
    return result;
  }

  private settingName(group: string, id: string): string {
    if (group === 'temporary') {
      if (id === COMMENT_SPLIT) {
        return 'tempCommentSplit';
      }
      if (id === COMMENT_FULL_CODE) {
        return 'tempCommentFullCode';
      }
      if (id === COMMENT_PINYIN) {
        return 'tempCommentPinyin';
      }
      return 'tempCommentUnicode';
    }
    if (id === COMMENT_SPLIT) {
      return 'commentSplit';
    }
    if (id === COMMENT_PINYIN) {
      return 'commentPinyin';
    }
    return 'commentUnicode';
  }

  private optionEnabled(group: string, id: string): boolean {
    if (group === 'temporary') {
      if (id === COMMENT_SPLIT) {
        return this.settings.tempCommentSplit;
      }
      if (id === COMMENT_FULL_CODE) {
        return this.settings.tempCommentFullCode;
      }
      if (id === COMMENT_PINYIN) {
        return this.settings.tempCommentPinyin;
      }
      return this.settings.tempCommentUnicode;
    }
    if (id === COMMENT_SPLIT) {
      return this.settings.commentSplit;
    }
    if (id === COMMENT_PINYIN) {
      return this.settings.commentPinyin;
    }
    return this.settings.commentUnicode;
  }

  private toggleOption(group: string, id: string, value: boolean): void {
    if (this.store === undefined) {
      return;
    }
    try {
      const next = withBooleanSetting(this.store.load(), this.settingName(group, id), value);
      if (next === null) {
        return;
      }
      this.store.save(next);
      this.settings = next;
    } catch (_error) {
      this.showToast('候选注释保存失败');
    }
  }

  private beginDrag(group: string, index: number): void {
    if (this.dragGroup.length > 0 || this.dragSettling) {
      return;
    }
    const count = this.optionsFor(group).length;
    if (index < 0 || index >= count) {
      return;
    }
    this.getUIContext().animateTo({ duration: DRAG_ANIM_MS, curve: Curve.EaseOut }, () => {
      this.dragGroup = group;
      this.dragIndex = index;
      this.dragTarget = index;
      this.dragOffset = 0;
      this.dragSettling = false;
    });
  }

  private clearDragTouch(): void {
    this.cancelTimer();
    this.dragTouchGroup = '';
    this.dragTouchIndex = -1;
    this.dragPressed = false;
  }

  private startTouch(group: string, index: number, windowY: number): void {
    if (this.dragGroup.length > 0 || this.dragSettling) {
      return;
    }
    this.cancelTimer();
    this.dragTouchGroup = group;
    this.dragTouchIndex = index;
    this.dragStartY = windowY;
    this.dragPressed = true;
    this.dragTimer = setTimeout(() => {
      this.dragTimer = -1;
      if (!this.dragPressed || this.dragTouchGroup !== group || this.dragTouchIndex !== index) {
        return;
      }
      this.beginDrag(group, index);
    }, LONG_PRESS_MS);
  }

  private moveTouch(group: string, index: number, windowY: number): void {
    if (!this.dragPressed || this.dragTouchGroup !== group || this.dragTouchIndex !== index) {
      return;
    }
    if (this.dragGroup === group && this.dragIndex === index) {
      this.updateDrag(windowY - this.dragStartY);
      return;
    }
    if (Math.abs(windowY - this.dragStartY) > 8) {
      this.cancelTimer();
    }
  }

  private endTouch(group: string, index: number, commit: boolean): void {
    this.cancelTimer();
    const wasPressed = this.dragPressed && this.dragTouchGroup === group && this.dragTouchIndex === index;
    this.dragPressed = false;
    this.dragTouchGroup = '';
    this.dragTouchIndex = -1;
    if (!wasPressed || this.dragGroup !== group || this.dragIndex !== index) {
      return;
    }
    if (commit) {
      this.finishDrag();
    } else {
      this.cancelDrag();
    }
  }

  private updateDrag(offset: number): void {
    if (this.dragGroup.length === 0 || this.dragIndex < 0 || this.dragSettling) {
      return;
    }
    const count = this.optionsFor(this.dragGroup).length;
    if (count <= 0) {
      return;
    }
    const from = this.dragIndex;
    const minOffset = -from * OPTION_STRIDE;
    const maxOffset = (count - 1 - from) * OPTION_STRIDE;
    const clampedOffset = Math.max(minOffset, Math.min(maxOffset, offset));
    const target = Math.max(0, Math.min(count - 1, from + Math.round(clampedOffset / OPTION_STRIDE)));
    this.dragOffset = clampedOffset;
    if (target !== this.dragTarget) {
      this.getUIContext().animateTo({ duration: DRAG_ANIM_MS, curve: Curve.EaseOut }, () => {
        this.dragTarget = target;
      });
    }
  }

  private finishDrag(): void {
    if (this.dragGroup.length === 0 || this.dragIndex < 0 || this.dragSettling) {
      return;
    }
    this.settleDrag(this.dragTarget);
  }

  private cancelDrag(): void {
    if (this.dragGroup.length === 0 || this.dragIndex < 0 || this.dragSettling) {
      return;
    }
    this.settleDrag(this.dragIndex);
  }

  private settleDrag(targetIndex: number): void {
    const group = this.dragGroup;
    const from = this.dragIndex;
    const count = this.optionsFor(group).length;
    if (count <= 0 || from < 0 || from >= count) {
      this.resetDrag();
      return;
    }
    const target = Math.max(0, Math.min(count - 1, targetIndex));
    const settleOffset = (target - from) * OPTION_STRIDE;
    this.getUIContext().animateTo({
      duration: DRAG_ANIM_MS,
      curve: Curve.EaseOut,
      onFinish: () => {
        this.commitDrag(group, from, target);
      }
    }, () => {
      if (this.dragTarget !== target) {
        this.dragTarget = target;
      }
      this.dragOffset = settleOffset;
      this.dragSettling = true;
    });
  }

  private commitDrag(group: string, from: number, target: number): void {
    if (this.dragGroup !== group || this.dragIndex !== from || !this.dragSettling) {
      return;
    }
    if (from === target || this.store === undefined) {
      this.resetDrag();
      return;
    }
    try {
      const current = this.store.load();
      const order = group === 'temporary'
        ? normalizeCommentOrder(current.tempCommentOrder)
        : normalizeNormalCommentOrder(current.commentOrder);
      const moved = order.splice(from, 1);
      if (moved.length === 0) {
        this.resetDrag();
        return;
      }
      order.splice(target, 0, moved[0]);
      const next = withCommentOrder(current, group === 'temporary', order);
      this.store.save(next);
      this.settings = next;
    } catch (_error) {
      this.showToast('候选注释顺序保存失败');
    }
    this.resetDrag();
  }

  private resetDrag(): void {
    this.clearDragTouch();
    this.dragGroup = '';
    this.dragIndex = -1;
    this.dragTarget = -1;
    this.dragOffset = 0;
    this.dragSettling = false;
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

  private rowTranslate(group: string, index: number): number {
    if (this.dragGroup !== group || this.dragIndex < 0) {
      return 0;
    }
    const from = this.dragIndex;
    if (index === from) {
      return this.dragOffset;
    }
    if (from < this.dragTarget && index > from && index <= this.dragTarget) {
      return -OPTION_STRIDE;
    }
    if (from > this.dragTarget && index >= this.dragTarget && index < from) {
      return OPTION_STRIDE;
    }
    return 0;
  }

  private rowLifted(group: string, index: number): boolean {
    return this.dragGroup === group && this.dragIndex === index && !this.dragSettling;
  }

  @Builder
  CommentGroup(group: string, title: string, subtitle: string) {
    Column({ space: 8 }) {
      Column({ space: 2 }) {
        Text(title)
          .fontSize(14)
          .lineHeight(21)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Text(subtitle)
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 16, right: 16 })

      Column() {
        ForEach(this.optionsFor(group), (option: CommentOption, index: number) => {
          Column() {
            Row({ space: 8 }) {
              Column({ space: 2 }) {
                Text(option.label)
                  .fontSize(16)
                  .lineHeight(24)
                  .fontColor($r('app.color.text_primary'))
                Text(option.subtitle)
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor($r('app.color.text_secondary'))
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Toggle({ type: ToggleType.Switch, isOn: this.optionEnabled(group, option.id) })
                .selectedColor($r('app.color.brand_primary'))
                .accessibilityText(option.label)
                .onChange((value: boolean) => {
                  this.toggleOption(group, option.id, value);
                })

              Row() {
                LineIcon({ icon: $r('app.media.ic_list_line'), tint: $r('app.color.text_tertiary'), iconSize: 20 })
              }
              .width(40)
              .height(OPTION_HEIGHT)
              .justifyContent(FlexAlign.Center)
              .accessibilityText(`长按拖动调整${option.label}顺序`)
              .onTouch((event: TouchEvent) => {
                if (event.type === TouchType.Down && event.touches.length > 0) {
                  this.startTouch(group, index, event.touches[0].windowY);
                } else if (event.type === TouchType.Move && event.touches.length > 0) {
                  this.moveTouch(group, index, event.touches[0].windowY);
                } else if (event.type === TouchType.Up) {
                  this.endTouch(group, index, true);
                } else if (event.type === TouchType.Cancel) {
                  this.endTouch(group, index, false);
                }
              })
            }
            .width('100%')
            .height(OPTION_HEIGHT)
            .padding({ left: 16, right: 8 })
            .alignItems(VerticalAlign.Center)
            .backgroundColor(this.dragGroup === group && this.dragIndex === index
              ? $r('app.color.brand_soft')
              : (this.dragGroup === group && this.dragTarget === index
                ? $r('app.color.bg_surface_nested') : Color.Transparent))
            .borderRadius(12)
            .scale({
              x: this.rowLifted(group, index) ? 1.05 : 1,
              y: this.rowLifted(group, index) ? 1.05 : 1
            })
            .shadow({
              radius: this.rowLifted(group, index) ? 20 : 0,
              color: this.rowLifted(group, index)
                ? $r('app.color.keyboard_key_shadow') : Color.Transparent,
              offsetX: 0,
              offsetY: this.rowLifted(group, index) ? 8 : 0
            })

            if (index < this.optionsFor(group).length - 1) {
              Divider()
                .strokeWidth(1)
                .color($r('app.color.divider'))
                .margin({ left: 16, right: 16 })
            }
          }
          .width('100%')
          .translate({ y: this.rowTranslate(group, index) })
          .zIndex(this.dragGroup === group && this.dragIndex === index ? 10 : 0)
        }, (option: CommentOption) => `${group}-${option.id}`)
      }
      .width('100%')
      .padding({ top: 4, bottom: 4 })
      .backgroundColor($r('app.color.bg_surface'))
      .borderRadius(16)
    }
    .width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column({ space: 16 }) {
          if (!this.loaded) {
            LoadingProgress()
              .width(32)
              .height(32)
              .color($r('app.color.brand_primary'))
              .margin({ top: 48 })
          } else {
            Text('正常候选与临时拼音分别设置。开启后显示在候选注释中，长按右侧手柄 300ms 后上下拖动可调整顺序')
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
              .padding({ left: 16, right: 16 })
            this.CommentGroup('normal', '正常候选', '按当前方案显示候选的拼音、拆分提示与 Unicode 分区')
            this.CommentGroup('temporary', '临时拼音反查', '独立设置临时拼音反查候选的注释内容与顺序')
            Text('可按需关闭任意注释或全部注释；顺序会实时保存并在下一次弹出键盘时生效')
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
      .enableScrollInteraction(this.dragIndex < 0)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
      .edgeEffect(EdgeEffect.Spring)

      SettingsImmersiveHeader({
        title: '候选注释',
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
