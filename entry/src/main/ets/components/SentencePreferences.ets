import { cloneSettings, DEFAULT_SETTINGS, ImeSettings, normalizeWhitelist } from '../inputmethod/ImeTypes';
import { SettingsLinkRow, SettingsNumberRow, SettingsSwitchRow } from './SettingsComponents';

@Component
export struct SentencePreferences {
  @Prop settings: ImeSettings = cloneSettings(DEFAULT_SETTINGS);
  @Prop inKeyboard: boolean = false;
  @State editor: string = '';
  @State draft: string = '';
  onNumber: (name: string, value: number) => void = () => {};
  onToggle: (name: string, value: boolean) => void = () => {};
  onWhitelist: (value: string) => void = () => {};
  onReset: () => void = () => {};
  onOpenApp: () => void = () => {};

  private edit(name: string, value: string): void {
    this.draft = value;
    this.editor = name;
  }

  @Builder
  Section(label: string) {
    Text(label)
      .fontSize(13)
      .fontColor($r('app.color.brand_primary'))
      .padding({ left: 16, top: 12, bottom: 4 })
  }

  @Builder
  Line() {
    Divider().color($r('app.color.divider')).margin({ left: 16, right: 16 })
  }

  @Builder
  LimitEditor() {
    Column({ space: 10 }) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach([0, 500, 1000, 1500, 2000, 3000], (limit: number) => {
          Button(limit === 0 ? '不限制' : limit.toString())
            .fontSize(14).height(34).margin({ right: 6, bottom: 6 })
            .backgroundColor(this.settings.commonCharacterLimit === limit ?
              $r('app.color.brand_primary') : $r('app.color.bg_surface_nested'))
            .fontColor(this.settings.commonCharacterLimit === limit ? Color.White : $r('app.color.text_primary'))
            .onClick(() => {
              this.onNumber('commonCharacterLimit', limit);
              this.editor = '';
            })
        })
      }
      if (this.inKeyboard) {
        Button('在主应用中自定义数量').onClick(() => this.onOpenApp())
      } else {
        Row({ space: 8 }) {
          TextInput({ text: this.draft, placeholder: '0 至 20000' })
            .type(InputType.Number).maxLength(5).layoutWeight(1)
            .onChange((value: string) => { this.draft = value; })
          Button('保存').enabled(/^[0-9]{1,5}$/.test(this.draft) && Number(this.draft) <= 20000)
            .onClick(() => {
              this.onNumber('commonCharacterLimit', Number(this.draft));
              this.editor = '';
            })
        }
      }
    }.padding({ left: 16, right: 16, bottom: 12 })
  }

  @Builder
  ListEditor() {
    Column({ space: 10 }) {
      TextArea({ text: this.draft, placeholder: '输入或粘贴汉字' })
        .height(144).fontSize(17)
        .onChange((value: string) => { this.draft = value; })
      Text('共 ' + Array.from(normalizeWhitelist(this.draft)).length + ' 字，保存时仅保留汉字并去重')
        .fontSize(12).fontColor($r('app.color.text_secondary'))
      Row({ space: 12 }) {
        Text('默认名单').fontColor($r('app.color.brand_primary'))
          .onClick(() => { this.draft = DEFAULT_SETTINGS.fullCodeWhitelist; })
        Text('清空').fontColor($r('app.color.text_danger')).onClick(() => { this.draft = ''; })
        Blank()
        Text('取消').fontColor($r('app.color.text_secondary')).onClick(() => { this.editor = ''; })
        Button('保存').onClick(() => {
          this.onWhitelist(normalizeWhitelist(this.draft));
          this.editor = '';
        })
      }.width('100%')
    }.padding({ left: 16, right: 16, bottom: 12 })
  }

  build() {
    Column() {
      this.Section('提前上屏')
      SettingsSwitchRow({
        title: '整句自动提前上屏', subtitle: '提前提交已经确定的句首',
        isOn: this.settings.autoCommit, onToggle: (value: boolean) => this.onToggle('autoCommit', value)
      })
      if (this.settings.autoCommit) {
        this.Line()
        SettingsNumberRow({
          title: '最少提前上屏字数', subtitle: '达到指定字数才提前提交',
          value: this.settings.minimumCommitCharacters, minimum: 1, maximum: 5,
          onDecrease: () => this.onNumber('minimumCommitCharacters', this.settings.minimumCommitCharacters - 1),
          onIncrease: () => this.onNumber('minimumCommitCharacters', this.settings.minimumCommitCharacters + 1)
        })
        this.Line()
        SettingsNumberRow({
          title: '保留最少编码数量', subtitle: '保留尾码继续组句，0 使用默认策略',
          value: this.settings.minimumRetainedRaw, minimum: 0, maximum: 32,
          onDecrease: () => this.onNumber('minimumRetainedRaw', this.settings.minimumRetainedRaw - 1),
          onIncrease: () => this.onNumber('minimumRetainedRaw', this.settings.minimumRetainedRaw + 1)
        })
      }
      this.Line()
      this.Section('整句组词')
      SettingsNumberRow({
        title: '自动选重最低码数', subtitle: '达到指定码数才自动选重，0 关闭',
        value: this.settings.autoSelectMinCodeLength, minimum: 0, maximum: 4,
        onDecrease: () => this.onNumber('autoSelectMinCodeLength', this.settings.autoSelectMinCodeLength - 1),
        onIncrease: () => this.onNumber('autoSelectMinCodeLength', this.settings.autoSelectMinCodeLength + 1)
      })
      this.Line()
      SettingsLinkRow({
        showIcon: false, title: '高频字仅使用最优码组句',
        subtitle: this.settings.commonCharacterLimit === 0 ? '不限制' :
          '前 ' + this.settings.commonCharacterLimit + ' 个高频字，仅使用最优码',
        onTap: () => this.edit(this.editor === 'limit' ? '' : 'limit', this.settings.commonCharacterLimit.toString())
      })
      if (this.editor === 'limit') {
        this.LimitEditor()
      }
      this.Line()
      SettingsLinkRow({
        showIcon: false, title: '允许全码组句白名单',
        subtitle: Array.from(this.settings.fullCodeWhitelist).length + ' 个字可使用全码' +
          (this.inKeyboard ? '，在主应用中编辑' : '，不受高频字限制'),
        onTap: () => {
          if (this.inKeyboard) {
            this.onOpenApp();
          } else if (this.editor !== 'list') {
            this.edit('list', this.settings.fullCodeWhitelist);
          }
        }
      })
      if (this.editor === 'list') {
        this.ListEditor()
      }
      this.Line()
      this.Section('个性化')
      SettingsSwitchRow({
        title: '整句自学习', subtitle: '关闭后暂停学习和使用选词偏好，已有记录会保留',
        isOn: this.settings.selfLearning, onToggle: (value: boolean) => this.onToggle('selfLearning', value)
      })
      this.Line()
      if (this.editor === 'reset') {
        Column({ space: 10 }) {
          Text('恢复整句默认设置和白名单？已有学习记录会保留。')
            .fontSize(14).fontColor($r('app.color.text_primary'))
          Row({ space: 16 }) {
            Button('取消').onClick(() => { this.editor = ''; })
            Button('确认恢复').onClick(() => {
              this.onReset();
              this.editor = '';
            })
          }
        }.width('100%').padding(16)
      } else {
        Text('恢复整句默认设置').fontSize(16).fontColor($r('app.color.brand_primary'))
          .width('100%').height(52).textAlign(TextAlign.Center)
          .onClick(() => { this.editor = 'reset'; })
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
