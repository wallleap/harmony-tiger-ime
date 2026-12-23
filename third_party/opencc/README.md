# OpenCC 转换数据

本目录保留 [OpenCC](https://github.com/BYVoid/OpenCC) `1.4.2` 中繁体输入功能实际使用的数据与许可证。
上游代码与数据采用 Apache License 2.0，原始版权信息见 `LICENSE` 与 `AUTHORS`。

保留内容：

- `data/config/`：`s2t`、`s2twp`、`s2hk` 与生成区域词表反向映射所用的 `t2s` 配置。
- `data/dictionary/`：上述转换链、Unicode 兼容表归一化及区域短语反向生成所需的原始字典文本。

转换表由仓库根目录的 `tools/generate_traditional_data.py` 生成到
`entry/src/main/cpp/traditional_data.inc`。OpenCC 源码、命令行工具、测试和其他转换方向的字典不随应用打包。
