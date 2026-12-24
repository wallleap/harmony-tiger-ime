import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { redirectToOnboardingIfNeeded } from '../inputmethod/ImeSetup';
import { VOICE_KEY_GUIDE_INTRO, VOICE_KEY_GUIDE_SECTIONS } from '../inputmethod/VoiceKeyGuideData';

const HEADER_CONTENT_HEIGHT: number = 56;
const HEADER_CONTROL_SIZE: number = 44;
const HEADER_VISUAL_BOTTOM_INSET: number = (HEADER_CONTENT_HEIGHT - HEADER_CONTROL_SIZE) / 2;
const HEADER_FADE_EXTRA: number = 32;
const HEADER_FADE_RAMP: number = 12;
const LIST_TOP_PADDING: number = 4;

interface InfoSection {
  heading: string;
  lines: string[];
}

interface InfoContent {
  title: string;
  intro: string;
  sections: InfoSection[];
}

interface InfoRouteParams {
  type?: string;
}

function usageContent(): InfoContent {
  return {
    title: '使用说明',
    intro: '完成启用与默认输入法选择后，即可在任意输入框中使用寅虎输入法，并可在输入法面板中切换内置方案。',
    sections: [
      {
        heading: '启用与选择',
        lines: [
          '打开「设置 > 系统 > 输入法」，启用「寅虎输入法」。',
          '在同一页面的「默认输入法」中选择「寅虎输入法」。',
          '两项都满足后，应用会自动进入设置页；再次打开应用会直接进入设置页。'
        ]
      },
      {
        heading: '开始输入',
        lines: [
          '聚焦任意文本输入框，系统会弹出寅虎输入法键盘。',
          '输入当前方案的编码后点击候选词，或使用空格、回车提交。',
          '在键盘中可切换符号、数字和中英文状态。'
        ]
      },
      {
        heading: '切换与设置',
        lines: [
          '在系统输入法切换入口或键盘面板中选择「寅虎输入法」。',
          '在主应用「设置 > 输入方案」或输入法面板的「设置 > 输入方案」中，可在虎码单字、虎码字词、虎码整句、五笔86、五笔86整句之间切换。',
          '轻按 Shift 切换中英文前，可在输入法面板的「设置 > 输入行为」中开启对应开关。'
        ]
      },
      {
        heading: '外接键盘悬浮条',
        lines: [
          '连接外接键盘后，手机和平板会优先显示悬浮工具条；悬浮工具条不可用时会直接显示软键盘。',
          '可从主应用「隐私与权限 > 权限管理」前往系统输入法设置，开启「完整体验模式」以使用语音输入和模型下载等完整功能。'
        ]
      }
    ]
  };
}

function modelContent(): InfoContent {
  return {
    title: '模型下载说明',
    intro: '整句输入使用本地五阶模型 sentence-fivegram-mobile.bin（约 387 MiB），模型不会随安装包一起打包。',
    sections: [
      {
        heading: '下载步骤',
        lines: [
          '打开寅虎输入法应用，进入设置页的「模型管理」；或调出输入法键盘后点击候选栏右上角齿轮，进入「设置 > 模型管理」。',
          '在主应用中可直接点击下载；在输入法面板中需先按提示开启输入法的完全访问权限。',
          '下载完成后会自动校验文件大小、文件头与 SHA-256，校验通过后自动加载。'
        ]
      },
      {
        heading: '说明',
        lines: [
          '下载支持断点续传和暂停；超时会立即切换下一个下载源，并以 static.oicode.cn 兜底。',
          '基础模式下仅支持离线字词输入，不能下载或加载整句模型。'
        ]
      }
    ]
  };
}

function schemeContent(): InfoContent {
  return {
    title: '输入方案',
    intro: '内置五套输入方案，可在主应用或输入法面板的「设置 > 输入方案」中切换。',
    sections: [
      {
        heading: '虎码方案',
        lines: [
          '虎码单字：单字输入，包含注释、拆分、拼音与 U 区/Unicode 分区注释。',
          '虎码字词：字词输入，包含注释、拆分、拼音与 U 区/Unicode 分区注释。',
          '虎码整句：整句输入，包含注释、拆分、拼音与 U 区/Unicode 分区注释。'
        ]
      },
      {
        heading: '五笔 86 方案',
        lines: [
          '五笔86：字词输入，包含注释、拼音与 U 区/Unicode 分区注释，暂不包含拆分。',
          '五笔86整句：整句输入，包含注释、拼音与 U 区/Unicode 分区注释，暂不包含拆分。'
        ]
      },
      {
        heading: '整句输入',
        lines: [
          '虎码整句和五笔86整句会使用本地五阶整句模型，下载并校验通过后自动加载。',
          '虎码单字、虎码字词和五笔86使用离线码表输入，不加载整句模型。'
        ]
      },
      {
        heading: '码表资源',
        lines: [
          '五套码表以 gzip 压缩形式位于 rawfile/schemes/，首次使用对应方案时会解压到输入法扩展沙箱。',
          '各方案分别保存用户词记录与整句学习记录，默认虎码字词沿用升级前的数据路径。'
        ]
      }
    ]
  };
}

function modelManageContent(): InfoContent {
  return {
    title: '模型管理',
    intro: '整句模型用于在本地进行五阶整句解码，文件约 387 MiB，不会随安装包一起打包。',
    sections: [
      {
        heading: '当前入口',
        lines: [
          '主应用设置页的「模型管理」可直接下载、暂停、继续、校验和删除模型；输入法面板的「设置 > 模型管理」提供同样的管理能力。两者均以主操作按钮的背景填充表示下载、暂停和校验进度，右侧保留圆形删除按钮，点击后会展开「取消 / 确认删除」，校验中也不会收起；校验完成后主按钮播放勾选就绪动画。'
        ]
      },
      {
        heading: '下载与校验',
        lines: [
          '主应用可直接下载，输入法面板需开启完全访问；按 8 MiB 分段下载，超时会立即切换下一个下载源，其他错误在同一来源尝试 4 次后切换，最终以 static.oicode.cn 兜底；支持断点续传与暂停。下载完成后校验文件大小、文件头与 SHA-256，校验失败会自动回滚。'
        ]
      },
      {
        heading: '基础模式',
        lines: [
          '基础模式下仅支持离线字词输入，不能下载或加载整句模型。'
        ]
      }
    ]
  };
}

function privacyContent(): InfoContent {
  return {
    title: '隐私说明',
    intro: '键盘编码与整句学习在本机处理；使用云语音输入时，录制的音频会发送至火山引擎识别。',
    sections: [
      {
        heading: '本地处理',
        lines: [
          '输入内容仅在设备本地参与候选解码。',
          '整句自学习记录、常用语与设置保存在本机输入法共享沙箱内，不会上传到任何第三方服务。',
          '密码、锁屏密码、数字密码、新密码与一次性验证码输入框不参与学习。'
        ]
      },
      {
        heading: '网络访问',
        lines: [
          '下载整句模型时会访问 GitHub 原始地址、常用加速镜像或 static.oicode.cn 兜底地址，请求仅涉及模型文件，不包含输入内容。',
          '长按空格键或左 Alt 使用语音输入时，麦克风音频会实时发送至火山引擎进行转写；此功能使用你自行配置的 API Key，可能产生服务费用。',
          '云语音需要麦克风授权及输入法完整体验模式；首次拒绝后可按输入法提示再次打开系统权限引导，连续拒绝后需到系统设置中开启。密码类输入框不启用语音。'
        ]
      }
    ]
  };
}

function voiceKeyContent(): InfoContent {
  return {
    title: '获取语音 API Key',
    intro: VOICE_KEY_GUIDE_INTRO,
    sections: VOICE_KEY_GUIDE_SECTIONS
  };
}

function licenseContent(): InfoContent {
  return {
    title: '开源许可',
    intro: '寅虎输入法以 GPL-3.0-only 许可发布，完整许可证见项目仓库的 LICENSE 文件。',
    sections: [
      {
        heading: '核心引擎',
        lines: [
          '移植自 tigirl（https://github.com/lvyww/tigirl），基准提交 20ee45facd22721490a8b8c83a23e91b3c7863ee。'
        ]
      },
      {
        heading: '内置码表',
        lines: [
          '五笔86、五笔86整句、虎码字词、虎码整句及单字拼音、Unicode 分区、虎码拆分数据来自 tigirl 项目（基准提交 20ee45facd22721490a8b8c83a23e91b3c7863ee）。',
          '虎码单字码表来自 zhhmn/huma-rime（提交 fafb978e739fe41d91e02f35290f81c42b5f6162），词组拼音注释参考该仓库的 opencc/PYPhrases.txt 并按各方案词表筛选。'
        ]
      },
      {
        heading: '整句模型',
        lines: [
          'sentence-fivegram-mobile.bin 为 tigirl 开发者修改版，托管在本项目 GitHub Release（lts），不随安装包打包，使用与再分发前需确认其许可与来源。'
        ]
      },
      {
        heading: '第三方说明',
        lines: [
          'Unicode 字符属性数据生成自 Windows ICU Unicode 15.1.0；更多说明见项目仓库 THIRD_PARTY_NOTICES.md。'
        ]
      },
      {
        heading: '再分发',
        lines: [
          '发布程序及安装包时，应保留 LICENSE 与第三方声明，并按 GPL v3 提供对应源码及构建、安装脚本。'
        ]
      }
    ]
  };
}

function resolveInfoContent(type: string | undefined): InfoContent {
  if (type === 'model') {
    return modelContent();
  }
  if (type === 'scheme') {
    return schemeContent();
  }
  if (type === 'modelManage') {
    return modelManageContent();
  }
  if (type === 'privacy') {
    return privacyContent();
  }
  if (type === 'voiceKey') {
    return voiceKeyContent();
  }
  if (type === 'license') {
    return licenseContent();
  }
  return usageContent();
}

@Entry
@Component
struct InfoPage {
  @State statusBarHeight: number = 0;
  @State systemBottomHeight: number = 0;
  @State navigationIndicatorHeight: number = 0;
  private info: InfoContent = usageContent();
  private mainWindow: window.Window | undefined = undefined;
  private checkingSetup: boolean = false;
  private leavingForOnboarding: boolean = false;

  private uiContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    try {
      const params = this.getUIContext().getRouter().getParams() as InfoRouteParams;
      this.info = resolveInfoContent(params !== undefined ? params.type : undefined);
    } catch (_error) {
      this.info = usageContent();
    }
    this.initImmersiveInsets();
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

  onPageShow(): void {
    this.ensureImeSetup();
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

  private headerBodyHeight(): number {
    return this.statusBarHeight + HEADER_CONTENT_HEIGHT - HEADER_VISUAL_BOTTOM_INSET;
  }

  private headerShellHeight(): number {
    return this.headerBodyHeight() + HEADER_FADE_EXTRA;
  }

  private contentTopPadding(): number {
    return this.headerBodyHeight() + HEADER_FADE_EXTRA + LIST_TOP_PADDING;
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

  @Builder
  Header() {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(28)
          .fontColor([$r('app.color.text_primary')])
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .backgroundColor($r('app.color.bg_control'))
      .responseRegion({ x: -2, y: -2, width: 48, height: 48 })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.96 })
      .accessibilityText('返回')
      .onClick(() => {
        this.getUIContext().getRouter().back();
      })

      Text(this.info.title)
        .fontSize(20)
        .lineHeight(30)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(this.statusBarHeight + HEADER_CONTENT_HEIGHT)
    .padding({ left: 16, right: 16, top: this.statusBarHeight })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll() {
        Column() {
          Column({ space: 16 }) {
            Text(this.info.intro)
              .fontSize(16)
              .lineHeight(24)
              .fontColor($r('app.color.text_primary'))
              .width('100%')
              .padding(16)
              .backgroundColor($r('app.color.bg_surface'))
              .borderRadius(16)

            ForEach(this.info.sections, (section: InfoSection) => {
              Column({ space: 8 }) {
                Text(section.heading)
                  .fontSize(16)
                  .lineHeight(24)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                  .width('100%')
                ForEach(section.lines, (line: string) => {
                  Text(line)
                    .fontSize(14)
                    .lineHeight(21)
                    .fontColor($r('app.color.text_secondary'))
                    .width('100%')
                }, (line: string) => line)
              }
              .width('100%')
              .padding(16)
              .backgroundColor($r('app.color.bg_surface'))
              .borderRadius(16)
              .alignItems(HorizontalAlign.Start)
            }, (section: InfoSection) => section.heading)
          }
          .width('100%')
          .constraintSize({ maxWidth: 720 })
          .padding({
            left: 16,
            right: 16,
            top: this.contentTopPadding(),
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
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })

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

        this.Header()
      }
      .width('100%')
      .height(this.headerShellHeight())
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_canvas'))
  }
}
