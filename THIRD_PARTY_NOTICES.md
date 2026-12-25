# 第三方版权与授权说明

本项目自身代码与文档采用 **GPL-3.0-only**，见 [README.md](README.md) 与
[LICENSE](LICENSE)。本声明不改变任何第三方作品原有的版权与许可，也不将第三方
作品的版权归于本项目作者。上游文件附带的版权、许可与免责声明应予保留。

## tigirl 上游项目

- 项目：<https://github.com/lvyww/tigirl>
- 移植基准提交：`20ee45facd22721490a8b8c83a23e91b3c7863ee`
- 上游许可证：GPL-3.0-only（与本项目 [LICENSE](LICENSE) 一致）

`entry/src/main/cpp/tigirl/` 下的核心源码移植自该提交。上游项目中的
`SampleIME/` 目录没有复制到本鸿蒙移植工程；本项目仅使用其跨平台原生输入核心及
本工程新增的 N-API 桥接与 ArkTS 适配代码。

## OpenCC 繁体转换数据

- 项目：OpenCC 1.4.2，<https://github.com/BYVoid/OpenCC>
- 许可证：Apache-2.0，许可证全文见
  [`third_party/opencc/LICENSE`](third_party/opencc/LICENSE)
- 保留内容：`third_party/opencc/data/` 下用于生成通用繁体、台湾正体和香港繁体
  转换表的 OpenCC 配置与字典文件，以及上游 `README.md`、`AUTHORS` 和 `LICENSE`。
- 生成文件：`entry/src/main/cpp/traditional_data.inc` 由
  [`tools/generate_traditional_data.py`](tools/generate_traditional_data.py) 根据上述
  OpenCC 数据生成，随输入法原生库编译。生成表只保留转换所需的最长匹配前缀树，
  不包含 OpenCC 的运行时实现。

## Unicode 字符属性数据

移植核心中的 `GraphemeData.inc` 与 `UnicodeData.inc` 为生成表，文件头标注生成
自 Windows ICU Unicode 15.1.0，运行时不依赖 ICU。再分发时请保留生成表来源说明，
并核对 Unicode / ICU 的许可声明。

## 内置码表

- `entry/src/main/resources/rawfile/schemes/` 下的五套方案为五笔86、五笔86整句、
  虎码单字、虎码字词、虎码整句。码表所含词典数据的原始来源与再分发条件需单独
  确认，GPL-3.0-only 不自动覆盖外部取得的数据或模型权重。
- 五笔86、五笔86整句、虎码字词、虎码整句的源码表，以及单字拼音、Unicode 分区
  注释和虎码拆分数据来自上述 tigirl 基准提交的 `resources/DefaultData/`。
- 拆分数据按方案区分：虎码单字、虎码字词、虎码整句使用 `data/common/虎码.拆分`，
  五笔86与五笔86整句使用 `data/common/五笔86.拆分`，均随对应 TCD 一并分发。
  五笔86 拆分数据的原始来源与再分发条件同样需单独确认。
- 仓库 `data/` 目录存放上述码表、拼音、符号、拆分与注释的源文件，构建产物由
  `bin/build-data` 生成。其中 `data/core2022/常用字集.dict.yaml`、
  `data/easy_english/英文.dict.yaml`、`data/emoji/emoji.txt` 目前尚未接入任何
  方案，来源与许可待确认后再随构建产物分发。
- 虎码单字表来自 [`zhhmn/huma-rime`](https://github.com/zhhmn/huma-rime) 的
  `tiger.dict.yaml`（提交 `fafb978e739fe41d91e02f35290f81c42b5f6162`）。
  该仓库未附带独立的 LICENSE 文件，README 说明文件取自虎码网盘安装包；使用与
  再分发前需确认原始数据许可。
- 词组拼音注释参考同一 `huma-rime` 提交中的 `opencc/PYPhrases.txt`，清洗后仅保留
  各方案词表命中的词条，随对应 TCD 一并分发。使用与再分发前同样需确认该文件和
  上游 OpenCC 数据的许可与归属。

## 整句模型

- 整句模型 `sentence-fivegram-mobile.bin`（`TCSKNM03`，约 387 MiB）不随 HAP
  打包，而是在用户授权后从 `ModelConfig.ets` 中配置的地址下载：原始地址为
  <https://github.com/wallleap/harmony-tiger-ime/releases/download/lts/sentence-fivegram-mobile.bin>
  （tigirl 开发者修改版，托管于本项目 `lts` Release），
  下载时优先使用常用 GitHub 镜像并在失败时回退原始地址。再分发前应确认该模型
  权重、训练与评测语料、码表及其他外部资源的许可与来源。

## 上游第三方说明原文要点

tigirl 上游的 `THIRD_PARTY_NOTICES.md` 还记录：

- 上游 `SampleIME/` 包含 Microsoft SampleIME 来源代码，相关文件保留 Microsoft
  的版权及免责声明；来源：
  <https://github.com/microsoft/Windows-classic-samples/tree/main/Samples/IME>。
  本移植工程未包含该目录，若后续从上游引入 SampleIME 代码，需同时引入对应
  LICENSE 副本与声明。
- 上游的可选词先验文件 `sentence-lexical-v1.bin` 派生自
  [`fcxxxz/rime-mohu`](https://github.com/fcxxxz/rime-mohu) 的
  `mohu_flypy.base.dict.yaml`（CC BY 4.0）。本工程当前**未打包**该文件，因此
  未随 HAP 分发；若后续加入该文件，需补充 CC BY 4.0 归属与来源说明。
- 外部取得的模型权重、语料、字体、图片、音效等资源不因与程序一同存放或打包而
  自动采用 GPL。使用或再分发前应核对各自许可证。

## 再分发

发布程序及安装包时，应保留项目 LICENSE、本文件以及实际包含的第三方组件所要
求的声明，并按 GPL v3 提供相应的完整对应源码及构建、安装脚本。本文件不是完整
依赖清单或对所有二进制发布包的合规验收。
