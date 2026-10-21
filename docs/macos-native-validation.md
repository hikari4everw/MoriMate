# macOS 原生桌宠验证记录（2026-10-21）

状态：Task1–6已实现；Task7联调及最终审查进行中。不能将本页的未完成项视为通过。

## 产物与范围

正式 App：`.runtime/macos/Hiyori.app`，入口：`启动原生桌宠.command`，使用说明：[macos-native.md](macos-native.md)。AppKit管理透明置顶窗口、菜单、布局和服务生命周期，WKWebView复用现有React/Live2D页面。闲置时只显示角色，点击展开聊天，Esc／收起保留草稿，展开模式保留完整设置。

用户在公开透明配置失败后，先批准隔离评估，再明确批准正式采用 `drawsBackground=false` KVC。因此原计划的禁用KVC限制已被后续授权取代。公开 `underPageBackgroundColor=.clear` 的最小网页实测 alpha=1；正式 CompanionWebView 的空白像素透明断言通过。KVC是未文档化兼容风险，不是公开API保证。

没有关闭Gatekeeper、移除隔离属性或修改受阻Electron。没有修改人格、记忆结构、模型文件和API Key保存方式；没有新增付费调用或自动开启共享。用户的CONTEXT.md改动保留。

## 自动化证据

| 检查 | 当前结果 |
| --- | --- |
| 全Python回归 | 231 passed / 2 skipped |
| Swift（显式UI gate） | 21 passed / 1独立进程测试需环境变量而skip |
| 真进程独立fixture测试 | 1 passed，启动0.531秒／停止0.212秒，退出后12495连接拒绝 |
| Node测试 | 15 passed |
| 前端生产构建、node类型检查 | 通过 |
| renderer完整类型检查 | 已有585项，精确比较新增0项；不宣称全类型检查通过 |
| 本机release构建及 `codesign --verify --strict` | 通过 |

测试覆盖严格桥接来源／端口／主框架、文档与导航代次、过期revision、负坐标副屏与屏幕缩小布局、端口占用、错误服务、启动竞态、旧探测结果、启动中退出、超时重试、外部服务不被终止、主人接管串行化与访客隔离。

复现主要检查：

```sh
.venv/bin/python -m pytest -q
HIYORI_NATIVE_UI_TEST=1 swift test --package-path native/DesktopPet --build-path .runtime/native-build
node --experimental-strip-types --test desktop/tests/*.test.ts
npm --prefix desktop run build
npm --prefix desktop run typecheck:node
.venv/bin/python scripts/build_native_app.py
```

真进程测试使用 `tests/fixtures/native_shell_backend.py --service-project <临时目录>`，再设置 `HIYORI_NATIVE_SERVICE_TEST_ROOT` 运行 `RealServiceTests`。0.531秒是固定输出fixture的服务启动时间，不是27B真实模型冷启动时间。

## 实机联调

正式release App已实际自动启动本机保存的27B模型与Roxy，health均ready，使用自有launch_id匹配。启动期间点击退出，界面未冻结，主人端口12393、模型端口18080和Roxy9880均释放。

为避免写入生产聊天，其他发消息验收使用 `--owner-fixture`：12393、独立临时数据库、固定两句输出、第二句延迟12秒，托管本地Roxy，模型及参考素材只读。该服务对App属于外部服务。

- 正式窗口中Hiyori、字符独立显示、点击展开、Esc收起及中文粘贴可用；实际中文输入法候选组合尚需人工验收。
- 真实Roxy首句合成1.687秒，原生WKWebView回传 audio-play-start 在首句输出后1.857秒；第二句在12秒才输出，证明首句不等待整篇。次轮首句合成1.609秒。
- 次轮点击停止语音，再停止回复：收到speech-stopped和model-cancelled，第二句被取消；旧音频未再次出现。
- 浏览器主动点击接管后已连接、保留测试聊天；原生窗口显示“主人会话已切换到另一个窗口”，原生点击接管后恢复。不会自动抢回。
- 截图工具输出铺底JPEG，白底截图本身不能证明桌面透明；透明结果来自真实WebKit alpha断言。真实音质与精确口型同步仍以用户试听为准。

事件日志仅保存标识及耗时，无敏感正文，位于本机 `.runtime/native-validation/native-owner-fixture-events.jsonl`，不提交运行数据。

## 尚待完成／限制

单App约30分钟运行采样正在进行。此前两次运行因App正常退出而中断（OS记录exit0，没有匹配崩溃报告），均不计为稳定性通过；原因未确定。当时存在多个测试宿主交替操作，当前仅运行正式App排除干扰，不凭猜测增加生产修复。

尚待实测：单App30分钟、明确正常退出时外部服务保留、就绪自有服务正常退出、最终独立审查。真实中文IME候选输入、物理副屏与不同缩放需用户设备场景验收；布局单元测试不能替代这些。
