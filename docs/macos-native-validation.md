# macOS 原生宿主验证记录（2026-10-20）

**状态：未完成，按批准计划的 Task 2 透明兼容性关卡暂停。**

## 已交付的部分

- SwiftPM / AppKit / WKWebView 最小宿主；默认连接 `http://127.0.0.1:12393`，本地 Debug 独立测试入口为 12495。
- 原生 `window.companionHost` 窄桥接，ready / setMode / hide / subscribe；精确来源、端口、主框架检查，当前文档随机标识与导航代次校验，revision 防回退。
- 前端 ModeProvider 增加 isDesktop，保留 Electron 和普通浏览器行为。
- 隔离 fixture：临时数据库、固定两句回复、第二句延迟 3 秒、确定性 WAV，复用只读前端与 Hiyori 资源；不读取生产聊天、云连接和模型选择。

## 关键失败：公开 WebKit 配置未获得透明页面

本机 macOS 27.0.1 / Apple Silicon / Xcode Swift。窗口设置 `isOpaque=false`、clear 背景，WKWebView 设置公开 `underPageBackgroundColor=.clear`。原生窗口能正常显示 Hiyori，但模型周围仍为不透明深灰色。

使用不含 React、Live2D 或 canvas 的最小透明 HTML 复现，WKWebView 真实快照空白像素为：

```
NSCalibratedRGBColorSpace 0.117647 0.117647 0.117647 1
```

预期 alpha < 0.05，实际 alpha=1。额外试验公开 NSView `isOpaque=false` 覆写及透明 CALayer，结果相同；该试验留在测试内，未加入宿主实现。SDK 对 underPageBackgroundColor 的描述针对页面背后的区域（例如滚动回弹），不能凭设置值声称整页透明。

复现命令（当前应失败）：

```sh
HIYORI_NATIVE_UI_TEST=1 swift test --package-path native/DesktopPet --build-path .runtime/native-build --filter WebKitTransparencyTests
```

默认 `swift test` 将此依赖 WindowServer 的验收用例报告为 **SKIP**；不能据此认为透明验收通过。没有调用 `drawsBackground` KVC、关闭 Gatekeeper、删除隔离属性或修改 Electron。

## 实机观察

使用临时本地 ad-hoc 签名的 Debug 宿主 `.runtime/native-gate/Hiyori Gate.app`，仅连接独立 12495 fixture；这不是最终发行产物。

| 项目 | 结果 |
| --- | --- |
| Swift 构建、本地签名完整性 | 通过 |
| Hiyori 显示 | 通过，背景实色，透明失败 |
| 桌宠→展开桥接 | 窗口改变尺寸且前端切换，聊天保留 |
| 中文文本设置和发送 | 已送达并展示固定中文回复；不等于真实输入法组合输入已验收 |
| 确定性 WAV 播放 | 页面收到实际 audio-play-start，首句总计 0.108 秒；第二句 3 秒后生成，首句无需等整篇 |
| 真实 Roxy 音质、口型时序、中文 IME/粘贴快捷键 | 尚未验收 |
| 多屏恢复、自动启动、主人接管、自有服务退出 | Task 3–6 未开始 |
| 30 分钟运行 | 未进行；透明关卡未通过，不进入后续整合 |

测试 WAV 是可播放的固定波形，不能代替真实语音验收。初次 fixture 使用拷贝配置里的旧音色标签，但实际为测试 WAV；现已改为明确测试标签。

## 自动化与后续

执行前 Python 基线为 214 passed / 2 skipped；renderer 类型检查已有 585 项错误。此次对后端业务和生产数据没有修改。本轮回归为 Python 215 passed / 2 skipped，Swift 单元用例 7 passed / 1 UI gate skipped，Node 12 passed。前端生产构建与 node 类型检查通过；renderer 仍为 585 项，逐条对比新增 0 项。显式透明验收命令已两次失败，不计入通过项。

实机截图保存在 `.runtime/native-validation/public-transparency.jpg`（本机测试产物，不提交）。独立审查发现 1 项 Important：provisional 导航期间旧文档可重新激活桥接。已先用现有接口复现 `XCTAssertThrowsError failed: did not throw`，再修复：加载期间禁止激活，提交和失败恢复各自更新代次，回调核对代次；控制器忽略旧 WKNavigation 的提交／失败事件。新增覆盖提交边界与失败恢复的测试。修复后 Swift 7 passed / 1 UI gate skipped；Python 215 passed / 2 skipped、Node 12 passed、生产构建及 node 类型检查通过。没有第二轮审查或延后的小问题。

Task 1 已完成；Task 2 的桥接单元测试通过，但整体任务被兼容性关卡阻塞；Task 3–7 未执行。待用户决定是否允许另行评估未文档化 WebKit 开关，或调整渲染方案后，再恢复后续计划。没有生成最终 `.runtime/macos/Hiyori.app` 或新增正式启动命令。

## 2026-10-21：获准的隔离 KVC 评估

用户明确允许仅在隔离原型评估 AAAAGENT 的 `drawsBackground` KVC。可复现构建脚本：

```sh
.venv/bin/python tests/fixtures/build_native_transparency_probe.py
```

该脚本将原生包复制到 `.runtime/native-transparency-probe/package`，仅修改副本；正式 `native/DesktopPet/Sources` 没有加入 KVC。构建出的 `.runtime/native-transparency-probe/Hiyori Transparency Probe.app` 为 Debug、端口 12495、本地 ad-hoc 签名，并通过签名完整性校验。

隔离副本执行以下命令，透明空白像素断言通过（1 passed）：

```sh
HIYORI_NATIVE_UI_TEST=1 swift test --package-path .runtime/native-transparency-probe/package --build-path .runtime/native-transparency-probe/build --filter WebKitTransparencyTests
```

实机测试中，Hiyori、模式切换和中文测试消息可用，确定性 WAV 的实际首句播放反馈约 0.087 秒（第二句延迟 3 秒生成）。截图保存在 `.runtime/native-validation/private-transparency.jpg`；截图工具输出为已铺底 JPEG，截图白底不能单独证明桌面合成透明，需结合 WebKit alpha 断言及用户实机观察。首次长时间闲置后截图未显示角色，切换模式后恢复，尚未确定原因；后续启动与长运行验证应覆盖此项。

本次评估未证明系统升级后的兼容性、真实中文 IME、真实 Roxy 音质或 30 分钟稳定性。正式采用与聊天区默认收起设计正在等待用户确认。
