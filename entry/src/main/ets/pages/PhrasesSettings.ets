import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import {
  LineIcon,
  SETTINGS_HEADER_CONTENT_TOP_INSET,
  SettingsImmersiveHeader
} from '../components/SettingsComponents';
import { ClipboardStore } from '../inputmethod/ClipboardStore';
import { navigateBackFromMainApp } from '../inputmethod/MainAppNavigation';
import { clonePhraseItems, PHRASE_LIMIT, PhraseItemView } from '../inputmethod/ImeTypes';
import { configDirectory, migrateLegacyStorage, resolveStorageRoot } from '../inputmethod/SharedStorage';

@Entry
@Component
struct PhrasesSettings {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  @State items: PhraseItemView[] = [];
  @State loaded: boolean = false;
  @State editingId: string = '';
  @State editorVisible: boolean = false;
  @State textDraft: string = '';
  @State codeDraft: string = '';
  @State errorMessage: string = '';
  private store: ClipboardStore | undefined = undefined;
  private mainWindow: window.Window | undefined = undefined;

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.initWindow();
    this.refresh();
  }

  onPageShow(): void {
    if (this.loaded) {
      this.refresh();
    }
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

  private async refresh(): Promise<void> {
    try {
      const storage = await resolveStorageRoot(this.uiContext());
      if (storage.shared) {
        migrateLegacyStorage(this.uiContext().filesDir, storage.root, false);
      }
      this.store = new ClipboardStore(configDirectory(storage.root));
      this.items = clonePhraseItems(this.store.loadPhrases());
      this.loaded = true;
    } catch (_error) {
      this.errorMessage = '常用语读取失败，请返回后重试';
    }
  }

  private beginAdd(): void {
    this.editingId = '';
    this.textDraft = '';
    this.codeDraft = '';
    this.errorMessage = '';
    this.editorVisible = true;
  }

  private beginEdit(item: PhraseItemView): void {
    this.editingId = item.id;
    this.textDraft = item.text;
    this.codeDraft = item.code;
    this.errorMessage = '';
    this.editorVisible = true;
  }

  private closeEditor(): void {
    this.editorVisible = false;
    this.editingId = '';
    this.textDraft = '';
    this.codeDraft = '';
    this.errorMessage = '';
  }

  private sanitizeCode(value: string): string {
    let result = '';
    for (let index = 0; index < value.length; index++) {
      const character = value.charAt(index);
      if ((character >= 'a' && character <= 'z') || (character >= '0' && character <= '9')) {
        result += character;
      } else if (character >= 'A' && character <= 'Z') {
        result += character.toLowerCase();
      }
    }
    return result;
  }

  private saveEditor(): void {
    if (this.store === undefined) {
      return;
    }
    const content = this.textDraft.trim();
    const code = this.sanitizeCode(this.codeDraft).trim();
    if (content.length === 0) {
      this.errorMessage = '请输入常用语内容';
      return;
    }
    try {
      const latest = clonePhraseItems(this.store.loadPhrases());
      if (this.editingId.length === 0) {
        if (latest.length >= PHRASE_LIMIT) {
          this.errorMessage = `最多保存 ${PHRASE_LIMIT} 条常用语`;
          return;
        }
        latest.unshift({ id: `phrase-${Date.now()}`, text: content, code: code });
      } else {
        let found = false;
        for (let index = 0; index < latest.length; index++) {
          if (latest[index].id === this.editingId) {
            latest[index] = { id: latest[index].id, text: content, code: code };
            found = true;
            break;
          }
        }
        if (!found) {
          this.errorMessage = '这条常用语已被删除，请返回列表重试';
          return;
        }
      }
      this.store.savePhrases(latest);
      this.items = latest;
      this.closeEditor();
    } catch (_error) {
      this.errorMessage = '常用语保存失败，请重试';
    }
  }

  private remove(item: PhraseItemView): void {
    if (this.store === undefined) {
      return;
    }
    try {
      const latest = clonePhraseItems(this.store.loadPhrases());
      const remaining: PhraseItemView[] = [];
      for (let index = 0; index < latest.length; index++) {
        if (latest[index].id !== item.id) {
          remaining.push(latest[index]);
        }
      }
      this.store.savePhrases(remaining);
      this.items = remaining;
    } catch (_error) {
      this.showToast('删除失败，请重试');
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
  EditorCard() {
    Column({ space: 10 }) {
      Text(this.editingId.length === 0 ? '添加常用语' : '编辑常用语')
        .fontSize(16)
        .lineHeight(24)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
      TextInput({ text: this.textDraft, placeholder: '常用语内容' })
        .height(44)
        .fontSize(15)
        .fontColor($r('app.color.text_primary'))
        .placeholderColor($r('app.color.text_tertiary'))
        .backgroundColor($r('app.color.bg_surface_nested'))
        .borderRadius(12)
        .onChange((value: string) => {
          this.textDraft = value;
          this.errorMessage = '';
        })
      TextInput({ text: this.codeDraft, placeholder: '快捷编码（选填，仅小写字母和数字）' })
        .height(44)
        .fontSize(15)
        .fontColor($r('app.color.text_primary'))
        .placeholderColor($r('app.color.text_tertiary'))
        .backgroundColor($r('app.color.bg_surface_nested'))
        .borderRadius(12)
        .onChange((value: string) => {
          this.codeDraft = this.sanitizeCode(value);
          this.errorMessage = '';
        })
      if (this.errorMessage.length > 0) {
        Text(this.errorMessage)
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_danger'))
          .width('100%')
      }
      Row({ space: 8 }) {
        Blank()
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text('取消')
            .fontSize(15)
            .lineHeight(22)
            .fontColor($r('app.color.text_primary'))
        }
        .height(40)
        .padding({ left: 18, right: 18 })
        .backgroundColor($r('app.color.bg_control'))
        .borderRadius(20)
        .onClick(() => {
          this.closeEditor();
        })
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text(this.editingId.length === 0 ? '添加' : '保存')
            .fontSize(15)
            .lineHeight(22)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_inverse'))
        }
        .height(40)
        .padding({ left: 20, right: 20 })
        .backgroundColor($r('app.color.brand_primary'))
        .borderRadius(20)
        .enabled(this.textDraft.trim().length > 0)
        .opacity(this.textDraft.trim().length > 0 ? 1 : 0.45)
        .onClick(() => {
          this.saveEditor();
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor($r('app.color.bg_surface'))
    .borderRadius(16)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column({ space: 12 }) {
          if (!this.loaded) {
            LoadingProgress()
              .width(32)
              .height(32)
              .color($r('app.color.brand_primary'))
              .margin({ top: 48 })
          } else {
            Row() {
              Text(`${this.items.length} / ${PHRASE_LIMIT} 条常用语`)
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('app.color.text_secondary'))
              Blank()
              Button({ type: ButtonType.Normal, stateEffect: true }) {
                Row({ space: 4 }) {
                  LineIcon({ icon: $r('app.media.ic_add_line'), tint: $r('app.color.text_inverse'), iconSize: 18 })
                  Text('添加常用语')
                    .fontSize(14)
                    .lineHeight(20)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_inverse'))
                }
              }
              .height(40)
              .padding({ left: 14, right: 16 })
              .backgroundColor($r('app.color.brand_primary'))
              .borderRadius(20)
              .enabled(!this.editorVisible && this.items.length < PHRASE_LIMIT)
              .opacity(!this.editorVisible && this.items.length < PHRASE_LIMIT ? 1 : 0.45)
              .accessibilityText('添加常用语')
              .onClick(() => {
                this.beginAdd();
              })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            if (this.editorVisible) {
              this.EditorCard()
            }

            if (this.items.length === 0) {
              Column({ space: 6 }) {
                Text('还没有常用语')
                  .fontSize(16)
                  .lineHeight(24)
                  .fontColor($r('app.color.text_primary'))
                Text('添加后可在键盘的常用语面板中快速选择，也可通过编码调用。')
                  .fontSize(12)
                  .lineHeight(18)
                  .fontColor($r('app.color.text_secondary'))
                  .textAlign(TextAlign.Center)
              }
              .width('100%')
              .padding({ top: 40, bottom: 40, left: 20, right: 20 })
              .backgroundColor($r('app.color.bg_surface'))
              .borderRadius(16)
            } else {
              Column() {
                ForEach(this.items, (item: PhraseItemView, index: number) => {
                  Column() {
                    Row({ space: 8 }) {
                      Column({ space: 2 }) {
                        Text(item.text)
                          .fontSize(16)
                          .lineHeight(24)
                          .fontColor($r('app.color.text_primary'))
                          .maxLines(2)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                        Text(item.code.length > 0 ? `快捷编码：${item.code}` : '未设置快捷编码')
                          .fontSize(12)
                          .lineHeight(18)
                          .fontColor($r('app.color.text_secondary'))
                      }
                      .layoutWeight(1)
                      .alignItems(HorizontalAlign.Start)
                      Button({ type: ButtonType.Normal, stateEffect: true }) {
                        LineIcon({ icon: $r('app.media.ic_edit_line'), tint: $r('app.color.text_secondary'), iconSize: 20 })
                      }
                      .width(40)
                      .height(40)
                      .backgroundColor(Color.Transparent)
                      .accessibilityText(`编辑${item.text}`)
                      .onClick(() => {
                        this.beginEdit(item);
                      })
                      Button({ type: ButtonType.Normal, stateEffect: true }) {
                        LineIcon({ icon: $r('app.media.ic_delete_line'), tint: $r('app.color.text_danger'), iconSize: 20 })
                      }
                      .width(40)
                      .height(40)
                      .backgroundColor(Color.Transparent)
                      .accessibilityText(`删除${item.text}`)
                      .onClick(() => {
                        this.remove(item);
                      })
                    }
                    .width('100%')
                    .padding({ left: 16, right: 8, top: 8, bottom: 8 })
                    .alignItems(VerticalAlign.Center)
                    if (index < this.items.length - 1) {
                      Divider().strokeWidth(1).color($r('app.color.divider')).margin({ left: 16, right: 16 })
                    }
                  }
                  .width('100%')
                }, (item: PhraseItemView) => item.id)
              }
              .width('100%')
              .backgroundColor($r('app.color.bg_surface'))
              .borderRadius(16)
              .clip(true)
            }
            Text('常用语与键盘面板共用同一份数据，修改后再次调起键盘生效')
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
        title: '常用语',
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
