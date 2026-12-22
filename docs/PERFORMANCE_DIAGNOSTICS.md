# 输入性能诊断

性能诊断默认关闭。关闭时不输出逐键性能日志，也不要求原生解码器读取计时时钟。

## 开启与采集

1. 打开输入法设置中的「输入与候选」。
2. 开启「性能诊断日志」。
3. 重新弹出键盘使设置应用到当前原生会话。
4. 使用固定的 9 键、14 键、18 键或 26 键序列输入。
5. 采集完成后关闭开关。

日志标签为 `TigerController`，可用以下命令过滤：

```sh
hdc hilog | grep -E 'perf-input|perf-display'
```

每次按键使用同一个 `request_id` 关联：

- `perf-input`：ArkTS 按键总耗时，以及原生按键、提交、学习、解码、快照转换和发布耗时。
- `perf-display`：快照回调后首个候选进入 UI 任务队列的耗时。

日志只包含耗时、布局、编码长度、候选数量、展开路径数量和取消/缓存相关计数，不包含原始编码、候选文本、剪贴板或应用内容。

## 指标说明

| 字段 | 含义 |
|---|---|
| `total_ms` | 从开始处理按键到 ArkTS 发布快照 |
| `engine_ms` | 原生按键状态机 |
| `decode_compute_ms` | `SentenceDecoder::decode` 总耗时 |
| `decode_lock_ms` | 等待解码器互斥锁 |
| `decoder_lock_ms` | 解码器内部锁等待 |
| `decoder_total_ms` | 解码器内部总耗时 |
| `decode_expand_ms` | 展开路径 |
| `decode_emit_ms` | 候选评分、排序和结果构造 |
| `snapshot_convert_ms` | 原生快照复制 |
| `snapshot_napi_ms` | 原生快照转换为 N-API 对象 |
| `snapshot_view_ms` | ArkTS 快照对象转换 |
| `publish_ms` | `AppStorage` 快照发布 |
| `first_candidate_ms` | 到 UI 快照回调后下一任务的时间 |

`first_candidate_ms` 是 UI 回调代理值，不等同于屏幕合成完成时间。真机报告应同时记录系统阻塞事件，避免把未绘制误判为已显示。

## 真机基线

每轮至少记录：

- 机型和系统版本
- 构建版本、Debug 或 Release
- 冷启动或热启动
- 五元模型开启或关闭
- 键盘布局和固定输入序列
- 样本量、P50、P95 和最大值
- `THREAD_BLOCK_3S`、`APP_INPUT_BLOCK` 次数

主机回归测试：

```sh
cmake -S host-tests -B /tmp/tiger-host-build
cmake --build /tmp/tiger-host-build -j 4 --target tiger_core_tests
ctest --test-dir /tmp/tiger-host-build --output-on-failure
```

主机回放使用构造词库，覆盖四种布局、两套候选顺序、每键展开路径、候选顺序、学习边界和自动上屏点，并校验两次运行结果一致。

## 2026-12-23 模拟器功能验证

验证环境为本机 HarmonyOS 7.0.0 手机模拟器，Debug 构建，五元整句模型未下载。该结果
不能替代 Mate 70 Pro+ 冷热启动、五元开关或 Debug/Release 性能验收。

已观察通过：

- 26 键编码即时回显、候选刷新和候选上屏。
- 组合态连续退格立即清空，空组合下物理退格可删除宿主文本。
- 14 键布局切换及固定序列 `QW ER TY UI OP AS DF GH JK ZX CV BN M BN` 回放，候选稳定出现。
- 快速双击空格后首个候选仅上屏一次。
- 物理反引号和 14 键 `ZX` 上滑均可进入临时拼音；14 键 `ER` 可触发拼音分组候选。
- 选择候选后继续输入新的 14 键编码，后续候选正常刷新。
- 焦点短暂移出并回到浏览器输入框期间未观察到跨应用上屏。

验证期间发现并修复了一个异步回归：编辑性退格曾被未完成的整句解码排队阻塞。修复后
退格会丢弃已经因编辑而失效的排队动作，并立即修改当前编码；提交号见 `51b8851`。

仍未完成：

- 隐私模式输入框场景没有合适的目标输入框，未做端到端覆盖；原生隐私不学习逻辑由主机测试覆盖。
- Mate 70 Pro+ 真机、五元模型开/关、冷/热启动、Debug/Release、P50/P95/最大耗时和 10 轮回放仍需真实设备。
