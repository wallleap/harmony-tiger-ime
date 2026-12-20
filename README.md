# 寅虎输入法（HarmonyOS）

面向 HarmonyOS 5+ 的寅虎输入法，核心输入引擎移植自开源项目
[tigirl](https://github.com/lvyww/tigirl)（上游提交
`20ee45facd22721490a8b8c83a23e91b3c7863ee`）。项目以
**GPL-3.0-only** 许可发布，完整许可证见 [LICENSE](LICENSE)。

## 功能

- **手机 / 平板**：底部软键盘，包含候选栏、翻页、编码键盘、符号与数字页、
  空格、退格、回车、Shift 与中英文切换。
- **默认键盘皮肤**：26 键、符号与数字页和候选栏随系统深浅色切换，功能键使用
  统一的线性图标，按下时用底色反馈。
- **物理键盘 / 2-in-1 设备**：手机、平板或 2-in-1 当前存在物理键盘（支持热插拔
  检测）时，编码输入在光标附近显示悬浮候选窗，提交后自动隐藏；候选窗内可点击
  「显示软键盘」临时切回完整固定软键盘，并进入设置、模型管理和学习管理。
  物理键盘悬浮工具条在手机、平板与 2-in-1 上均仅随输入框焦点显示，失焦后隐藏；
  打开完整软键盘或进入管理页时隐藏。2-in-1 的悬浮工具条保留设置、中英文、
  表情和剪贴板入口，隐藏符号与显示软键盘入口。
- **五套内置输入方案**：支持五笔86、五笔86整句、虎码单字、虎码字词、虎码整句，
  默认使用虎码整句。方案资源位于 `entry/src/main/resources/rawfile/schemes/<id>/`，
  首次切换时复制到输入法扩展沙箱。各方案包含候选注释、拼音与 U 区/Unicode 分区
  注释，虎码单字、虎码字词、虎码整句额外包含拆分；五笔86与五笔86整句暂不包含拆分。
- **整句输入**：五笔86整句、虎码整句加载本地五阶 `TCSKNM03` Q8 模型后启用整句
  解码、候选切换、自学习与学习记录清理；按 Tab / 方向键 / `-` `=` 切换候选，
  空格或回车提交。物理键盘翻页统一使用 `-` / `=`，`[` / `]` 保留用于输入 `【】`。
- **模型下载**：在主应用设置页的「模型管理」或输入法面板的「设置 > 模型管理」
  中下载，支持断点续传、文件大小 / 文件头 / SHA-256 校验、校验失败回滚和暂停。
- **剪贴板读取权限**：点击剪贴板工具时立即检查 `READ_PASTEBOARD` 权限；未授权会
  打开主应用按与麦克风相同的流程授权，首次显示系统授权弹窗，拒绝后改为系统设置
  引导。返回输入法后未授权状态会显示「未获得剪贴板权限」与「去开启」。
  剪贴板面板左侧为返回按钮，右侧设置弹层提供「识别到复制内容在候选栏显示」开关
  （默认开启）与「清空剪贴板」（清空前需二次确认）；开启后仅会把最新一条尚未展示过的
  复制内容在无组合输入时显示到候选栏，点击即可上屏；已展示过的内容在粘贴、关闭候选、
  开始输入或直接收起输入法后都不再重复显示。
- **隐私保护**：密码、锁屏密码、数字密码、新密码与一次性验证码输入框不参与
  学习；整句学习记录与设置仅保存在输入法扩展沙箱，不会上传。
- **嵌入编码**：输入法面板设置中的开关默认关闭；关闭时未提交的编码只显示在
  候选栏或悬浮候选窗，开启后也会预上屏到应用编辑框，提交候选时写入最终文字。
- **云语音输入**：长按软键盘空格键或物理键盘左 Alt 录音，可在输入法面板选择
  实时写入编辑框或松手后上屏；录音时显示随麦克风音量律动的声波反馈，2-in-1
  与连接外接物理键盘的设备（手机、平板）在输入时会将悬浮工具条切换为语音胶囊，
  胶囊内同步显示声波与已识别文字，松开 Alt 后一次性上屏并恢复工具条。软键盘长按空格录音时，
  滑到「取消」松手可撤回本次输入，滑到「换行」松手可提交文字并换行，在其他位置松手则正常上屏。
  滑到中间的「持续识别」松手可继续说话。随后可点「结束识别」提交，或点「取消」「换行」执行对应操作。
  收起键盘或离开输入框时停止持续录音。需要开启输入法完整体验模式、授予麦克风权限，
  并在输入法面板配置自己的火山引擎 API Key。识别使用
  `seed-asr-realtime-2.0` 的 `high` 高准确率档位，并支持配置语音热词来改善
  人名、品牌和专业术语的近音误识别。音频会发送至火山引擎识别，可能
  产生费用；密码类输入框不启用语音。首次请求被拒绝后，可按输入法提示“去开启”
  或再次长按语音键打开系统权限设置引导；连续拒绝后需到系统设置中开启。
  主应用也提供 API Key、实时输出和语音热词配置；在输入法应用内数据共享能力
  获批、配置共享沙箱前，主应用与输入法扩展沙箱隔离，键盘语音以输入法面板为准。
- **沉浸式主界面**：主窗口开启全屏布局并将状态栏、导航条设为透明；引导页初始
  内容按避让区下移，滚动内容可延伸到状态栏下方，底部按钮仍避让导航条。
- **启动分流与启用引导**：进入应用及从后台回到前台时都会检测「寅虎输入法已启用」
  与「已选为默认输入法」两项；任一未满足时显示引导页，页面可见期间持续刷新状态，
  并在两项都满足后自动进入设置页。引导页顶部循环演示「输入法管理 → 开启寅虎输入法」
  操作动画；演示卡片采用底部渐隐过渡，不显示完整边框；品牌色固定为图标蓝
  `#0056FD`，主要操作按钮使用蓝色渐变。
- **设置页**：首屏展示应用图标与「寅虎输入法」大标题，随页面上滑收起并固定在
  左上角；下方提供输入方案、模型管理卡片，以及「使用与帮助」「隐私与数据」
  「关于」三组入口。输入方案页可切换五套内置方案并写入共享设置；模型管理页可
  查看状态、下载、暂停、继续、校验和删除整句模型。

## 环境与构建

- HarmonyOS SDK：编译 / 目标 API 26，最低兼容 API 15（HarmonyOS 5.0.3）。
- 语言：ArkTS + C++20（N-API 桥接）。
- 本机调试签名保留在未跟踪的 `build-profile.json5` 和 `signature/` 中。
  CI 使用不含签名的 `build-profile.ci.json5`，发版工作流通过 GitHub Secrets
  读取发布材料并完成签名。不要提交密码、私钥、Profile 或本地签名配置。

DevEco Studio 中打开工程后执行 `entry` 模块的 `assembleHap` 即可。命令行构建：

```bash
export DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk
export PATH=/Applications/DevEco-Studio.app/Contents/tools/node/bin:/Applications/DevEco-Studio.app/Contents/tools/ohpm/bin:/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin:$PATH
export JAVA_HOME=/Applications/DevEco-Studio.app/Contents/jbr/Contents/Home
hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
```

构建产物位于 `entry/build/default/outputs/default/`。

## CI/CD 与发版

- 推送分支或提 PR 时，`Build Check` 运行 C++ 主机测试，并检查 debug、release
  两种未签名 HAP 构建。构建不会发布版本。
- 推送 `vX.Y.Z-beta.N` 或 `vX.Y.Z` tag 时，`Release` 构建未签名的 release APP，
  用发布材料签名并校验证书后上传 AGC。Beta 登记到测试发布通道并标记为 GitHub
  预发布；正式版登记到 AGC 正式版本，提审由维护者在 AGC 完成。
- 正式版日志覆盖上一个正式版到当前正式版的提交；Beta 日志从同一版本的上一轮
  Beta 起算，首轮 Beta 从上一个正式版起算。无历史 tag 时显示至初始提交。
- 版本号唯一来源是 tag。Beta 的包内版本为 `X.Y.Z.N`，正式版为 `X.Y.Z`；
  `versionCode = (X * 1000000 + Y * 1000 + Z) * 100 + 槽位`，Beta 槽位为
  `N`（1–98），正式版为 `99`。版本规则和发版入口复用 HarkForward 的方式，
  完整说明见 [docs/RELEASE.md](docs/RELEASE.md)。

应用图标的完整预览为项目根目录的 [`app_icon.png`](app_icon.png)。`AppScope/resources/base/media/` 和 `entry/src/main/resources/base/media/` 各包含一套 1024 × 1024 px 的分层资源，由透明的 `foreground.png` 和不透明的 `background.png` 组成。

页面 SVG 图标的生成提示词、技术规范、显式尺寸与颜色要求见
[`docs/ICON_GENERATION.md`](docs/ICON_GENERATION.md)。

应用内布局、间距、圆角、颜色、字体、按钮、交互反馈与动效规范见
[`docs/UI_UX_GUIDELINES.md`](docs/UI_UX_GUIDELINES.md)。

系统启动页使用由应用图标前景缩放得到的 144 × 144 px 透明图 `start_window_icon.png`。浅色和深色模式的启动页背景统一使用应用图标的蓝色 `#0056FD`。

### 主机测试（C++ 核心与桥接）

主机测试覆盖普通输入与候选、用户词库重排持久化、快捷键配置、整句解码与
选择、自学习与清除、私密输入不学习、缺失模型拒绝加载、rawfile 区间复制等：

```bash
cmake -S host-tests -B /tmp/tiger-host-build
cmake --build /tmp/tiger-host-build -j 8
/tmp/tiger-host-build/tiger_core_tests
```

## 整句模型

模型信息集中在
[`entry/src/main/ets/inputmethod/ModelConfig.ets`](entry/src/main/ets/inputmethod/ModelConfig.ets)：

| 项目 | 值 |
| --- | --- |
| 文件名 | `sentence-fivegram-mobile.bin` |
| 大小 | `405663171` 字节（约 387 MiB） |
| 文件头 | `TCSKNM03` |
| SHA-256 | `756f6c92cf43ad6e8e3087ce66b711ac6ad0fc41e6f3fb82b3766e35ecab8681` |
| 原始下载地址 | `https://github.com/wallleap/huma-rime-config/releases/download/LTS/sentence-fivegram-mobile.bin` |
| 下载镜像 | `https://gh-proxy.com/…`、`https://ghproxy.net/…` |

`MODEL_DOWNLOAD_URL` 保留 GitHub 原始地址；实际下载时优先使用
`MODEL_DOWNLOAD_MIRRORS` 中的常用 GitHub 加速镜像，镜像失败、超时或数据未完成时
自动回退到原始地址，并支持跨源 Range 续传。两个镜像均已确认支持 `Range` 与
`Content-Range`。如替换模型文件，需同步更新 `MODEL_SIZE_BYTES`、`MODEL_SHA256`
与下载地址，否则下载后会校验失败。

下载入口只在系统授予输入法 `SecurityMode.FULL`（完全访问）时可用；基础模式下
只使用离线字词输入，不能下载模型。模型文件不会打入 HAP，也不会上传到任何
第三方服务。

## 使用说明

1. 安装并启用「寅虎输入法」：进入应用后会自动检测启用状态。未启用时，点击
   底部「第一步 启用寅虎输入法」，在系统弹出的输入法设置 Sheet 中开启
   「寅虎输入法」；检测到已启用后第一步变为已完成、第二步高亮，点击
   「第二步 选择寅虎输入法」，在同一个 Sheet 的「默认输入法」中选择
   「寅虎输入法」即可。也可前往「设置 > 系统 > 输入法」手动启用和切换。
   两项都满足后自动进入设置页；之后再次打开应用会直接进入设置页，从后台回到
   前台时也会重新检测，若启用或默认输入法状态被取消会再次显示引导页。
2. 在文本输入框聚焦后使用寅虎输入法。未检测到物理键盘时显示完整软键盘；
   手机、平板或 2-in-1 当前存在物理键盘时使用悬浮候选模式，编码输入时在光标
   附近显示候选窗，提交后隐藏；点击候选窗中的「显示软键盘」可临时切回完整
   软键盘。外接键盘插入或拔出后会自动切换模式。
3. 点击软键盘候选栏右上角齿轮，或悬浮候选窗中的「设置 / 模型 / 学习」进入
   面板内管理页；字母键盘工具栏也可直接进入模型管理和学习管理。管理页返回时
   回到进入前的页面，从设置页进入模型或学习管理时保留设置页原来的滚动位置。
4. 在主应用或输入法面板的「设置 > 输入方案」中切换五套内置方案；主应用切换后
   会在下一次弹出键盘时生效。各方案使用独立的用户词记录与整句学习记录，默认
   虎码字词沿用升级前的数据路径。
5. 在主应用设置页的「模型管理」或输入法面板的「设置 > 模型管理」下载整句模型；
   下载完成后会自动校验，输入法在下一次弹出键盘时加载模型，切换到整句方案时
   自动使用已下载的模型，状态变为「已就绪」。
6. 在「学习管理」可关闭整句自学习或清空已有学习记录（清空需二次确认）。
7. 如需云语音输入，先在系统输入法设置中开启「完整体验模式」。首次长按空格键
   或物理键盘左 Alt 时会检查麦克风权限；未授权会打开主应用请求授权。首次拒绝后
   再次长按或点击输入法状态栏的「去开启」，主应用会调用系统权限设置引导，不再
   循环自动弹窗；连续拒绝后请在系统设置中开启麦克风权限。授权后再检查输入法面板
   保存的火山引擎 API Key，未配置会打开输入法的 Key 输入面板。
   授权过程会中断本次按住说话，返回输入框后需再次长按。也可以预先在输入法
   面板「设置 > 语音输入」配置 Key；Key 输入界面的「粘贴」按钮会在粘贴后自动加密保存，手动输入需点击「保存」。主应用设置页和输入法面板的语音配置区
   均提供「如何获取火山引擎 API Key」说明，包含服务开通、创建与保存步骤，并
   都提供实时输出和语音热词配置。热词可用逗号、顿号或换行分隔；当前键盘以
   输入法面板中的设置为准，共享沙箱获批后再改为共用。默认结束识别后上屏，可在
   同处开启实时输出。录音会传至火山引擎；未授权、基础
   模式、无网络及私密输入框无法使用。

### 试用小艺 26 键皮肤素材

使用 Theme Studio Pro **批量导入用的素材 ZIP**。ZIP 根目录中的 `base/` 和
`dark/` 分别对应系统浅色和深色模式，可只提供其中一种。寅虎输入法 读取
`26key_a_normal_background_image.png` 至 `26key_z_normal_background_image.png`
形式的字母键背景，按下态文件名将 `normal` 替换为 `pressed`。整块键盘背景
的 PNG 文件名通过 `--background-name` 指定。
[华为资源文件命名规范](https://developer.huawei.com/consumer/cn/doc/content/keyboard_designguide_filesname-0000002801098965/)

在工程根目录使用 Python 3.10 或更新版本运行以下命令，背景名换成 ZIP
里的实际文件名。只导入键帽时，省略 `--background-name`。

```bash
python3 tools/import_celia_skin.py /path/to/skin.zip --background-name keyboard_background.png
```

脚本将静态 PNG 写入 `entry/src/main/resources/rawfile/keyboard_skin/`。
重新构建并安装 HAP 后，在字母键盘查看效果。按下态缺图时沿用普通态，其他缺图
使用当前系统模式的内置样式。更换皮肤前可先移出旧的 `keyboard_skin/` 目录，
再运行脚本。移出该目录后重新构建可恢复内置皮肤。

这一版是构建时导入，支持整块键盘背景和字母键帽。安装后的导入入口、成品主题包、
符号页、候选栏皮肤、键位和按键动作配置属于后续范围。

## 目录结构

- `entry/src/main/cpp/tigirl/`：移植的 tigirl 原生核心。
- `entry/src/main/cpp/ime_bridge.cpp`、`napi_init.cpp`：N-API 会话桥接。
- `entry/src/main/ets/inputmethod/`：输入法扩展生命周期、控制器、模型管理、
  设置存储、类型定义与启用/默认输入法检测（`ImeSetup.ets`）。
- `entry/src/main/ets/pages/ImePanel.ets`：软键盘、悬浮候选窗与管理页。
- `entry/src/main/ets/pages/Onboarding.ets`：主应用启用引导、循环演示动画与
  沉浸式布局。
- `entry/src/main/ets/pages/Settings.ets`：主应用设置页，包含随滚动收缩并固定在
  左上角的图标与大标题，以及使用与帮助、隐私与数据、关于分组列表。
- `entry/src/main/ets/pages/SchemeSettings.ets`：主应用输入方案页，读写共享设置
  并在五套内置方案间切换。
- `entry/src/main/ets/pages/ModelSettings.ets`：主应用模型管理页，管理共享目录
  中的整句模型，支持下载、暂停、继续、校验与删除。
- `entry/src/main/ets/pages/InfoPage.ets`：使用说明、模型下载说明、隐私说明与
  开源许可的简单详情页。
- `entry/src/main/resources/rawfile/schemes/`：五套内置输入方案码表与整句伴随文件。
- `host-tests/`：Linux / macOS 主机核心与桥接测试。

## 当前限制

- 未包含 `.ssf` 皮肤、共享沙箱、跨设备同步、任务栏语言栏；主应用与输入法扩展
  共享应用沙箱内的设置和模型文件，主应用切换方案后在下一次弹出键盘时生效；
  系统未下发的全局快捷键也不在范围内。
- 物理键盘悬浮候选窗在提交后自动隐藏；无系统全局快捷键时，需要先输入编码显示
  候选窗，再点击「显示软键盘」或进入设置 / 模型 / 学习管理。
- 输入法面板内不使用子窗口与 `CustomDialog`，管理页以面板内页面切换实现。
- 引导页拆分为两个独立步骤，两步均打开系统输入法设置：在 API 23+ 手机和平板上
  调用 `settings.openInputMethodSettings()`；在 2-in-1 上通过
  `com.huawei.hmos.settings.MainAbility` 传入 `uri: 'pc_keyboard'` 直达系统
  「键盘」页的输入法区域，并使用居中限宽布局和更宽的演示卡片；其他低版本设备
  回退为 `uri: 'set_input'`。若个别设备无法自动打开，请按页面提示手动进入
  「设置 > 键盘 > 输入法」（PC）或「设置 > 系统 > 输入法」启用并切换。
- 真机 / 模拟器上的系统输入法跳转与选择框弹出行为仍需按系统版本验证；已执行
  主机测试与 HAP 构建验证。

## 许可证与第三方说明

本项目原创代码与移植代码按 GPL-3.0-only 发布。第三方代码、生成数据、码表与
模型权重的授权情况见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
再分发安装包或模型文件前，请自行确认码表、模型权重及外部资源的许可与来源。
