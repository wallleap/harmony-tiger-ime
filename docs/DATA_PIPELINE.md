# 数据生成管线

`data/` 是源数据，`entry/src/main/resources/rawfile/schemes/<方案>/` 是生成产物。规则由
`entry/src/main/cpp/tigirl/LexiconDirectory.cpp`、`LexiconOrder.cpp`、`LexiconImport.cpp`
和 `host-tests/tiger_data_build.cpp` 决定，改数据前先看这一节。

## 一、目录即方案

一个方案一个目录 `data/schemes/<方案名>/`，导入器按文件名/后缀分配角色：

| 文件 | 角色 |
| --- | --- |
| `<方案名>.txt` / `<方案名>.dict.yaml` | 主码表，强制最先加载 |
| 其余 `*.txt` | 码表，按文件名（UTF-16 码点序）排在主表之后 |
| 其余 `*.dict.yaml` | 码表，排在所有 `.txt` 之后按名序 |
| `构词.txt` | 只提供单字构造码，本身不出候选 |
| `补充语料.txt` | 整句补充语料，`词条[空格权重]`，权重默认 1000 |
| `用户调整.txt` | `{添加}`/`{删除}`/`{置顶}`/`{前移}` + TAB + 编码 + TAB + 词条 |
| `*.注释` | 词条→注释，多文件按名序合并，同词条追加（空格连接） |
| `*.拆分` | 词条→拆分，同词条后者覆盖 |
| `自学习*`、`.tigirl-*`、`.tigerclaw-*` | 一律排除 |

拼音段是独立参数，不放在方案目录里：`data/pinyin/*.txt`，格式 `词条<TAB>无空格拼音<TAB>权重`。

主码表文件名必须与方案目录名一致；不一致时主表优先规则失效，实际加载顺序会退回文件名排序。

## 二、合并与排序规则

1. 行格式 `词条<TAB>编码[<TAB>权重]`，权重列在编码前后都识别（靠"是不是纯数字"判定）。
2. 所有码表行汇总后按权重降序稳定排序，再按编码分组：
   编码内候选=权重降序，同权重按"文件加载顺序 → 行号"；同编码同词条去重保留首次。
3. 编码统一转小写。
4. 没有编码的行用 `构词.txt` 或主表单字码推导编码。
5. `#` 起始为注释，`\#` 表示字面 `#`；`.dict.yaml` 中 `...` 之前视为头部跳过。
6. 主表里出现首字符为 `/`、`;`（或 `[`）的编码，才会打开 `/`、`;` 快符入口，
   所以**符号表必须进每个方案自己的主表**，放在公共目录里不生效。

## 三、产物

`tiger_data_build <方案目录> <拼音目录> <输出目录>` 生成：

| 文件 | 用途 | 落地 |
| --- | --- | --- |
| `main.tcd.gz` | 主码表 + 拼音 + 注释 + 拆分 + 全码 | 所有方案 |
| `main.tcd.sentence.tcd.gz` | 整句词图 | 仅 `tiger_sentence`、`wubi86_sentence` |
| `main.tcd.supplement.tcd.gz` | 补充语料图 | 仅 `tiger_sentence`、`wubi86_sentence` |

## 四、源文件映射

| 源文件 | 目标 | 身份 |
| --- | --- | --- |
| `common/常用符号.txt` | 5 个方案 | `符号.txt`（`/xx` 编码） |
| `common/快符.txt` | 5 个方案 | `快符.txt`（`;x` 编码） |
| `common/unicode.注释` | 5 个方案 | `*.注释`（字符→类别） |
| `common/五笔86.拆分` | `wubi86`、`wubi86_sentence` | `*.拆分` |
| `common/虎码.拆分` | `tiger_char`、`tiger_words`、`tiger_sentence` | `*.拆分` |
| `schemes/*/1拼音.注释` | 各自方案 | `*.注释`（词条→拼音） |
| `pinyin/拼音.txt` | 共享拼音目录 | Pinyin 段 |

`bin/build-data` 用软链接把这些文件装配到 `build/data/<方案>/`，不改动 `data/` 源目录。

## 五、已知数据问题

- `tiger_words/tigress.dict.yaml` 有 26 行是 4 列（`的<TAB>10359470<TAB>u<TAB>un`），
  导入器只取第 3 列，第 4 列被静默丢弃；要生效必须拆成两行。
- `tiger_char/` 的主表名是 `tiger.dict.yaml`，与目录名不一致，主表优先规则失效，
  加载顺序改由文件名排序决定。
- `tiger_sentence/` 的主表已改为 `tiger_sentence.txt`，与目录名一致；不要改回其他文件名。
- 文件名排序是码点序，`快符.txt` 排在 `符号.txt` 之前；同权重时这就是候选顺序，
  需要确定顺序时用权重，不要依赖文件名。

## 六、尚未接入的源文件

| 文件 | 现状 | 启用方式 |
| --- | --- | --- |
| `common/一简符号.txt` | 36 行，单字母编码 + 权重 0，会和一简字码同组 | 在 `bin/build-data` 的 `common_codes` 里加一行，并给权重排到字码之后 |
| `core2022/常用字集.dict.yaml` | 9,775 行单字，编码体系与 tiger 主表不同 | 确认归属方案后加进该方案目录 |
| `easy_english/英文.dict.yaml` | 745,757 行 `词条<TAB>编码<TAB>权重` | 需新建 `english` 方案目录并在应用内注册方案 |
| `emoji/emoji.txt` | 引擎无消费者，第二列不是编码，不能直接当码表 | 转成 `*.注释`（词条→表情串）后才有显示效果 |

## 七、使用

```bash
bin/build-data --dry-run          # 只打印生成计划
bin/build-data                    # 生成全部方案并拷到 rawfile/schemes
bin/build-data --scheme wubi86    # 只生成一个方案
bin/build-data --stage-only       # 只装配 build/data，检查源文件组合
```

默认产物直接写 `rawfile/schemes`，想先看结果可用 `--out build/data/preview`。
编译 `tiger_data_build` 报 `tapi error: malformed file` 或 `unknown architecture` 时，
是命令行工具 SDK 比 Xcode 自带 `ld` 新；脚本会自动改用 Xcode 平台自带 SDK，
也可以用 `--tool` 直接指定已编译好的二进制。
