# 图标生成规范

本文件用于约束寅虎输入法（HarmonyOS）后续新增 SVG 图标的设计、生成与落地方式。
当前覆盖启用引导页（`Onboarding.ets`）和默认键盘面板（`ImePanel.ets`）。

## 通用要求

- 统一使用 `viewBox="0 0 24 24"`、`width="24"`、`height="24"`。
- 线性风格统一使用 `fill="none"`、`stroke="currentColor"`、`stroke-width="1.75"`、
  `stroke-linecap="round"`、`stroke-linejoin="round"`。
- 使用基本 SVG 图形和路径；保持透明背景，不使用渐变、阴影、滤镜或嵌入位图。
- 图标应围绕 24 × 24 画布居中，左右对称，按键、箭头、勾选等元素之间留出清晰空隙。
- 同时按 24 px 和 16 px 检查辨识度；16 px 下显拥挤时，优先减少细节、保留主轮廓。
- 单色图标在 SVG 中使用 `currentColor`，实际显示颜色在页面引用时显式指定，不在 SVG
  内写死主题色。
- 项目中引用图标时必须显式指定显示尺寸和颜色，不得依赖 SVG 原始 24 × 24 尺寸或
  `currentColor` 的隐式继承。
- 所有 `Image` 图标必须显式设置 `.draggable(false)`，禁止长按拖动图标或拖出图标副本；
  图标只承担展示和点击语义，拖动行为仅允许出现在明确需要拖拽的容器上。

## 项目落地要求

- 尺寸：每个 `Image` 必须显式设置 `width` 和 `height`，例如 `.width(18).height(18)`；
  列表项常用 12–18 vp，按钮内常用 18–20 vp，功能入口常用 20–24 vp。
- 颜色：每个 `Image` 必须显式设置着色，颜色优先取自 `app.color.*` 明暗主题资源；
  蓝色按钮内使用 `Color.White`。不要依赖 `currentColor` 在 ArkUI 中自动取色。
- 线性图标不要使用 `Image.fillColor`：HarmonyOS 原始 SVG 解析可能把线框或路径填充为
  实心，且该属性只替换填充色，不能可靠地给描边着色。
- 本项目线性图标统一通过 `drawing.ColorFilter.createBlendModeColorFilter(..., drawing.BlendMode.SRC_IN)`
  配合 `Image.colorFilter(...)` 着色；主题色在页面初始化时通过
  `resourceManager.getColorSync(...)` 解析，浅色与深色模式分别取对应的 `app.color.*` 值。

## 命名与存放

- 引导页和键盘面板图标统一放在 `entry/src/main/resources/base/media/`。
- 线性图标统一命名为 `ic_<语义>_line.svg`，语义使用小写英文和连字符。
- 新增图标后同步在本文件的图标清单中登记用途。

## 引导页图标清单

| 文件 | 用途 | 建议尺寸 | 颜色 | 状态 |
| --- | --- | --- | --- | --- |
| `guide_hand.svg` | 演示卡片中的手势点击提示 | 28 vp | 图形内置描边色 | 既有 |
| `ic_keyboard_line.svg` | 键盘语义图标（引导页演示暂未引用，保留备用） | 18 vp | `brand_primary` | 新增 |
| `ic_chevron_left_line.svg` | 演示页返回（已改用系统 Symbol，保留备用） | 24 vp | `text_primary` | 新增 |
| `ic_chevron_right_line.svg` | 列表项进入 | 14 vp | `text_secondary` | 新增 |
| `ic_chevron_right_line.svg` | 引导按钮进入 | 22 vp | 可用时白色，禁用时 `text_secondary` | 新增 |
| `ic_check_line.svg` | 第一步已完成状态、演示卡片选择态勾选、下拉菜单选中勾选、模型下载完成态 | 16–20 vp（模型完成态 24 vp） | `text_secondary` / `text_inverse` / `brand_primary` | 新增 |

## 默认键盘图标清单

| 文件 | 用途 | 显示尺寸 | 颜色 |
| --- | --- | --- | --- |
| `ic_shift_line.svg` | 上档键，默认和临时大写 | 18 vp | 默认和按下时用 `text_primary`，临时大写松手后用 `brand_primary` |
| `ic_shift_active_line.svg` | 大写锁定，图标带下划线 | 18 vp | `brand_primary`，按下时 `text_primary` |
| `ic_backspace_line.svg` | 退格 | 18 vp | `text_primary` |
| `ic_lock_open_line.svg` | 符号面板未锁定 | 18 vp | `text_primary` |
| `ic_lock_closed_line.svg` | 符号面板锁定 | 18 vp | `brand_primary` |
| `ic_space_line.svg` | 空格 | 18 vp | `text_primary` |
| `ic_return_line.svg` | 回车 | 18 vp | `keyboard_action_label` |
| `ic_settings_line.svg` | 候选栏设置入口 | 20 vp | `text_secondary` |
| `ic_chevron_left_line.svg`、`ic_chevron_right_line.svg` | 候选栏翻页 | 20 vp | `text_primary` / `text_disabled` |
| `ic_chevron_right_line.svg` | 手机工具栏和候选栏收起键盘，图标旋转 90° | 24 vp | `text_secondary` |
| `ic_close_circle_line.svg` | 符号推荐栏关闭推荐符号 | 24 vp | `text_secondary` |
| `foreground.png` | 手机工具栏左侧，使用应用图标的透明前景图层 | 34 vp | 原色 |
| `ic_symbols_line.svg`、`ic_annotation_line.svg`、`ic_model_line.svg`、`ic_learning_line.svg` | 符号、候选注释、模型管理、学习管理 | 24 vp | `text_secondary`，开启候选注释时使用 `brand_primary` |
| `ic_traditional_line.svg` | 繁体输入（「繁」字） | 24 vp | 工具栏和预览用 `text_secondary`，待添加列表用 `text_primary` |
| `ic_charset_line.svg` | 检索字集工具栏快捷项（「字」字） | 24 vp | 默认 `text_secondary`，常用字集生效时使用 `brand_primary` |
| `ic_clipboard_line.svg`、`ic_emoji_line.svg` | 手机工具栏的剪贴板与表情图标占位 | 24 vp | `text_secondary` |
| `ic_method_line.svg` | 「输入方案」入口，四角定位框内为「中」字 | 24 vp | `text_primary` |
| `ic_scheme_wubi_line.svg`、`ic_scheme_tiger_line.svg` | 主应用和键盘面板的方案宫格，键盘右下角分别为「五」「虎」 | 32 vp | `text_primary` / `brand_primary` |
| `ic_keyboard_line.svg` | 「键盘布局」入口及工具栏快捷项 | 24 vp | 宫格用 `text_primary`，工具栏用 `text_secondary` |
| `ic_keycap_line.svg` | 「按键设置」入口，单键帽与上滑箭头 | 24 vp | `text_primary` |
| `ic_candidate_line.svg` | 键盘设置「输入与候选」入口 | 24 vp | `text_primary` |
| `ic_behavior_line.svg` | 键盘设置「输入行为」入口 | 24 vp | `text_primary` |
| `ic_voice_line.svg` | 键盘设置「语音输入」入口 | 24 vp | `text_primary` |
| `ic_sentence_line.svg` | 键盘设置「整句输入」入口 | 24 vp | `text_primary` |
| `ic_model_line.svg`、`ic_learning_line.svg` | 键盘设置「模型管理」「学习管理」入口 | 24 vp | `text_primary` |
| `ic_settings_line.svg` | 键盘设置首页右上角主页面入口 | 20 vp | `text_secondary` |
| `ic_toolbar_customize_line.svg` | 键盘设置首页「定制工具栏」胶囊按钮 | 16 vp | `text_secondary` |
| `ic_language_zh_line.svg`、`ic_language_en_line.svg`、`ic_language_switch_line.svg` | 中英文切换，「中」在左上，「英」在右下，两段弧线连接 | 24 vp | 中文激活用 `text_primary`，英文激活用 `brand_primary`，非激活字形和弧线用 `text_tertiary`，不透明度分别为 76% 和 62% |

「繁」字笔画较密，使用 1.15 vp 描边，字形含描边约占 17 × 18 vp，与同排图标保持视觉平衡。

「字」字使用 1.3 vp 描边，保持与「繁」字相近的视觉重量。

方案图标的键盘轮廓与角标使用标准描边，「五」「虎」分别使用 1 和 0.9 vp 描边。

「中」字描边为 1.45 vp，「英」字和弧线为 1.25 vp。「英」字中间笔画留出更多空隙，避免缩小后粘连。

键帽按下时保留原图标位置和尺寸，通过底色反馈。上档键松手后使用普通功能键底色。
每个图标键由外层点击区域提供无障碍名称。

## 校验清单

- [ ] `viewBox="0 0 24 24"`、宽高均为 24。
- [ ] `fill="none"`、`stroke="currentColor"`、`stroke-width="1.75"`。
- [ ] 端点与转角均为圆头、圆角。
- [ ] 24 px 与 16 px 下主体清楚，按键或线条不粘连。
- [ ] 图形居中、左右对称，描边外缘留白均衡。
- [ ] 无渐变、阴影、滤镜、位图或写死的主题颜色。
- [ ] 页面引用时显式设置 `width`、`height` 和颜色着色方式。
- [ ] 页面引用时显式设置 `.draggable(false)`，图标不可拖动。

## 后续图标提示词模板

```text
生成一个用于网页或 App 界面的「<图标名称>」线性 SVG 图标。

构图
- <主轮廓与内部结构>
- <关键尺寸、圆角、间距与对齐要求>
- <对称性与视觉平衡要求>

SVG 规范
- 使用 viewBox="0 0 24 24"，width="24"，height="24"。
- 使用 fill="none"，stroke="currentColor"，stroke-width="1.75"。
- 使用 stroke-linecap="round" 和 stroke-linejoin="round"。
- 使用基本 SVG 图形和路径。保持背景透明，避免渐变、阴影、滤镜和嵌入位图。
- 只输出一个完整、可独立使用的 <svg> 元素，包含 xmlns 属性。
```

## 键盘图标（`ic_keyboard_line.svg`）

```text
生成一个用于网页或 App 界面的「键盘」线性 SVG 图标。

构图
- 用横向圆角矩形表示键盘外框，内部放两排简化按键。
- 上排放 5 个等距圆点。下排居中放一条圆头短线作为空格键，两侧各放 1 个圆点。
- 外框宽约 18.5，高约 13，圆角半径 rx="2.75"。四角要明显圆润，横边和竖边保留平直的段落。
- 按键圆点使用短描边和圆头形成，空格键两端也用圆头。

视觉平衡
- 外框、上排中间的按键和空格键对齐到同一条垂直中轴。
- 左右按键对称分布，上下两排到外框的留白接近。
- 以描边外缘为准检查留白。左右各留约 2 个单位，上下根据横向轮廓自然留白。
- 按键之间、按键与边框之间留出清晰的空隙。以 24 px 和 16 px 两种尺寸检查辨识度。如果 16 px 下按键显得拥挤，优先简化按键数量，保留清楚的外框和空格键。

SVG 规范
- 使用 viewBox="0 0 24 24"，width="24"，height="24"。
- 使用 fill="none"，stroke="currentColor"，stroke-width="1.75"。
- 使用 stroke-linecap="round" 和 stroke-linejoin="round"。
- 使用基本 SVG 图形和路径。保持背景透明，避免渐变、阴影、滤镜和嵌入位图。
- 只输出一个完整、可独立使用的 <svg> 元素，包含 xmlns 属性。
```

## 主应用设置中心图标清单

主应用设置入口使用 32 vp 圆角底板与 20 vp 线性图标，底板和着色均使用
`app.color.settings_*` 语义资源，并同时提供浅色与深色值。原有键盘图标直接复用，
以下图标用于补齐设置分类：

| 文件 | 用途 | 显示尺寸 |
| --- | --- | --- |
| `ic_scheme_line.svg` | 输入方案切换 | 20 vp |
| `ic_shield_line.svg` | 权限管理 | 20 vp |
| `ic_shield_check_line.svg` | 隐私说明 | 20 vp |
| `ic_document_line.svg` | 隐私协议 | 20 vp |
| `ic_book_line.svg` | 使用说明 | 20 vp |
| `ic_message_line.svg` | 问题反馈 | 20 vp |
| `ic_info_line.svg` | 关于寅虎输入法 | 20 vp |

五个分组依次使用蓝、紫、橙、绿、蓝灰配色。所有图标保持
`viewBox="0 0 24 24"`、1.75 描边、圆头与透明背景，页面中通过 `LineIcon` 显式
指定尺寸、语义色和 `draggable(false)`。
