# 发版与 AGC 交付

## 本地发版

版本号来自 Git tag，工程文件只在 CI 的构建副本中注入版本，发版不会产生版本提交。
先推送要发布的 `main`，然后运行：

```bash
bin/release --bump patch --stage beta --dry-run
bin/release --bump patch --stage beta
bin/release --bump current --stage beta
bin/release --bump current --stage stable
```

`major`、`minor`、`patch` 开始新版本；`current` 只接续最近的 Beta 或发布该 Beta
对应的正式版。交互执行可省略参数，会用 ↑/↓ 方向键选择版本增量、发布阶段和最终确认
（Enter 确认、Esc 取消，也可按数字键跳选或输入 j/k 移动），菜单中直接预览目标 tag；
非终端环境回退为编号输入。实际发版会创建带注释的 tag 并推送，由 Release
工作流继续签名、上传和发布。

也可以在 GitHub Actions 手动运行 `Release`：填写 `version`，保持 `dry_run=true`
只验证构建、签名并保存签名产物；将 `dry_run` 设为 `false` 才会登记 AGC 并创建
GitHub Release。手动运行不会创建或推送 tag，正式发版仍以 tag 为准。

## Release 日志范围

| 当前 tag | 日志起点 |
| --- | --- |
| `v1.2.3-beta.1` | 上一个正式版（如 `v1.2.2`） |
| `v1.2.3-beta.2` | 同版本上一轮 `v1.2.3-beta.1` |
| `v1.2.3` | 上一个正式版（如 `v1.2.2`） |

合并提交不单独列出。首个版本显示至初始提交的日志。正式版包括该版本周期内所有
提交，因此也包含期间 Beta 中已交付的改动。

## GitHub 配置

工作流参考 [HarkForward](https://github.com/wallleap/HarkForward) 的版本与 tag
规则，以及 [xiaoqiao](https://github.com/wallleap/xiaoqiao) 的签名、AGC 上传结构。
在仓库 `Settings → Secrets and variables → Actions` 配置：

| Secret | 内容 |
| --- | --- |
| `RELEASE_P12_B64` | 发布私钥容器 `.p12` 的 Base64 |
| `RELEASE_CER_B64` | 与私钥匹配的发布证书链 `.cer` 的 Base64 |
| `RELEASE_P7B_B64` | 绑定 `cn.oicode.tiger_ime` 和该证书的发布 Profile `.p7b` 的 Base64 |
| `SIGN_STORE_PASSWORD` | `.p12` 的存储密码 |
| `SIGN_KEY_PASSWORD` | 私钥密码 |
| `SIGN_KEY_ALIAS` | 私钥别名 |
| `AGC_APP_ID` | AGC 中包名为 `cn.oicode.tiger_ime` 的应用 ID |
| `AGC_CLIENT_ID` | AGC Connect API 客户端 ID |
| `AGC_CLIENT_SECRET` | AGC Connect API 客户端密钥 |

材料只应在签名 job 中解码到临时目录，结束或失败时清理。GitHub Release 上传已签名
APP、解压后的安装包 ZIP 和 SHA-256 校验文件。APP 是 AGC 上传格式；需要安装到设备时
从 APP 提取 HAP，并遵循 AGC 的分发方式。

可选仓库 Variable `CI_IMAGE` 可覆盖默认构建镜像
`ghcr.io/wallleap/harmonyos-ci:latest`；`OHPM_REGISTRY` 可覆盖 OHPM 源。

## AGC 流程边界

- Beta：`releaseType=6`，通过测试发布接口登记软件包。AGC 解析后，将已登记的软件包
  关联到测试版本并分发给测试用户。
- 正式版：`releaseType=1`，登记到正式版本的待处理软件包。工作流不会自动提交审核或
  发布到应用市场。
- AGC 对软件包的解析是异步的。接口登记成功不等于审核通过或用户已经可以安装。
- 工作流不会在仓库中写入任何签名材料。轮换证书时需同时更新 `.p12`、`.cer`、`.p7b`
  及对应密码 Secrets，并重新验证包内证书。
