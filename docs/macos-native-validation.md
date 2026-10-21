# macOS 原生桌宠验证记录（2026-10-21）

状态：原生实现、独立审查及自动化回归已完成；透明空白穿透和外部点击收起已获用户实测确认。Task7仍保留真实IME候选输入、物理多屏及主观音质／精确口型的人工验收项，不将它们视为通过。

## 产物与范围

正式 App：`.runtime/macos/Hiyori.app`，入口：`启动原生桌宠.command`，使用说明：[macos-native.md](macos-native.md)。AppKit管理透明置顶窗口、菜单、布局和服务生命周期，WKWebView复用现有React/Live2D页面。闲置时只显示角色，点击展开聊天，再次点击角色、点击其他窗口、Esc／收起保留草稿，展开模式保留完整设置。

用户在公开透明配置失败后，先批准隔离评估，再明确批准正式采用 `drawsBackground=false` KVC。因此原计划的禁用KVC限制已被后续授权取代。公开 `underPageBackgroundColor=.clear` 的最小网页实测 alpha=1；正式 CompanionWebView 的空白像素透明断言通过。KVC是未文档化兼容风险，不是公开API保证。

没有关闭Gatekeeper、移除隔离属性或修改受阻Electron。没有修改人格、记忆结构、模型文件和API Key保存方式；没有新增付费调用或自动开启共享。用户的CONTEXT.md改动保留。

## 自动化证据

| 检查 | 当前结果 |
| --- | --- |
| 全Python回归 | 232 passed / 2 skipped |
| Swift（显式UI gate） | 25 passed，分为24项显式UI／鼠标路由测试和1项真进程测试；两组分开运行避免12495端口冲突 |
| 真进程独立fixture测试 | 1 passed，末次启动0.517秒／停止0.208秒，退出后12495连接拒绝 |
| Node测试 | 20 passed |
| 前端生产构建、node类型检查 | 通过 |
| renderer完整类型检查 | 已有585项，精确比较新增0项；不宣称全类型检查通过 |
| 本机release构建及 `codesign --verify --strict` | 通过 |

测试覆盖严格桥接来源／端口／主框架、文档与导航代次、过期revision、负坐标副屏与屏幕缩小布局、端口占用、错误服务、启动竞态、旧探测结果、启动中退出、超时重试、外部服务不被终止、主人接管串行化与访客隔离。

复现主要检查：

```sh
.venv/bin/python -m pytest -q
HIYORI_NATIVE_UI_TEST=1 HIYORI_NATIVE_POINTER_TEST=1 swift test --package-path native/DesktopPet --build-path .runtime/native-build --skip RealServiceTests
node --experimental-strip-types --test desktop/tests/*.test.ts
npm --prefix desktop run build
npm --prefix desktop run typecheck:node
.venv/bin/python scripts/build_native_app.py
```

24项UI测试需先单独启动12495 fixture：`.venv/bin/python tests/fixtures/native_shell_backend.py`，结束后正常停止fixture。真进程测试使用 `tests/fixtures/native_shell_backend.py --service-project <临时目录>`，再设置 `HIYORI_NATIVE_SERVICE_TEST_ROOT` 运行 `swift test --package-path native/DesktopPet --build-path .runtime/native-build --filter RealServiceTests`。0.517秒是固定输出fixture的服务启动时间，不是27B真实模型冷启动时间。

## 实机联调

正式release App已实际自动启动本机保存的27B模型与Roxy，health均ready，使用自有launch_id匹配。启动期间点击退出，界面未冻结，主人端口12393、模型端口18080和Roxy9880均释放。

为避免写入生产聊天，其他发消息验收使用 `--owner-fixture`：12393、独立临时数据库、固定两句输出、第二句延迟12秒，托管本地Roxy，模型及参考素材只读。该服务对App属于外部服务。

- 正式窗口中Hiyori、字符独立显示、点击展开、Esc收起及中文粘贴可用；实际中文输入法候选组合尚需人工验收。
- 真实Roxy首句合成1.687秒，原生WKWebView回传 audio-play-start 在首句输出后1.857秒；第二句在12秒才输出，证明首句不等待整篇。次轮首句合成1.609秒。
- 次轮点击停止语音，再停止回复：收到speech-stopped和model-cancelled，第二句被取消；旧音频未再次出现。
- 浏览器主动点击接管后已连接、保留测试聊天；原生窗口显示“主人会话已切换到另一个窗口”，原生点击接管后恢复。不会自动抢回。
- 截图工具输出铺底JPEG，白底截图本身不能证明桌面透明；透明结果来自真实WebKit alpha断言。真实音质与精确口型同步仍以用户试听为准。

事件日志仅保存标识及耗时，无敏感正文，位于本机 `.runtime/native-validation/native-owner-fixture-events.jsonl`，不提交运行数据。

## 稳定性与退出

单App运行1802.0秒，61/61次健康采样通过，进程未更换、无采样错误。App自身RSS为52.0–121.5 MiB，末次60.0 MiB；不包含WebKit子进程、Metal、模型与语音引擎，不能当作总内存。该测试使用固定模型输出及真实Roxy，末约11分钟屏幕锁定，不等于30分钟连续人工操作；测试早于最后一轮鼠标穿透修复，后者另有自动化回归与用户实测。记录位于 `.runtime/native-validation/long-run-single-app.jsonl`。

此前两次运行因App正常退出而中断（OS记录exit0，没有匹配崩溃报告），均不计为稳定性通过；原因未确定。当时存在多个测试宿主交替操作，未凭猜测增加生产修复。

就绪自有服务：正式App自动启动保存的27B与Roxy，通过CmdQ正常退出后，App及其启动器结束，12393／18080／9880均释放。启动中退出也通过。

外部服务：最终release App连接独立主人fixture（launch_id=null），中文草稿输入／Esc收起／重开保留已验证；CmdQ后App结束，同一fixture进程仍在，health及Roxy仍ready。随后正常停止该测试服务，再打开正式App恢复保存的真实模型。

独立审查已完成，发现3项Important、无Critical或Minor。三项均先复现失败再修复：字幕移到抽屉上方；短屏隐藏规则仅用于展开模式；接管5秒截止覆盖锁等待与清理等待。真实WebKit380×620与380×480布局断言通过，并发接管测试通过，完整回归通过。

## 鼠标穿透与仍需人工验收的项目

用户已明确实测确认：“可以，只有角色和聊天区会拦截点击”。闲置画面只显示角色，透明空白可操作下层窗口；点击其他窗口收起聊天，草稿保留。移除桌宠模式原生缩放边框，展开模式仍可缩放。像素命中、空白点击不展开、模式／文档过期结果被丢弃、失焦收起均有回归覆盖。

透明由当前系统上的真实WebKit alpha断言及用户操作确认；额外裸XCTest GPU诊断未能渲染完整SDK画面，保留为诊断失败记录，不作为通过证据。正式App角色显示正常。

真实中文IME候选输入、物理副屏与不同缩放仍需设备场景验收；布局单元测试不能替代这些。主观音质和精确口型同步仍需用户判断。

## 执行取舍记录

以下完整保留执行期间的决定及其代价；早期暂停决定已被后续用户授权取代。

| 决定 | 原因与代价 |
| --- | --- |
| 复用当前codex/cloud-memory检出，仅提交本任务文件 | 需要现成本机运行时；代价是验证依赖该环境，不是全新隔离安装 |
| 临时Debug App承载早期UI关卡 | UI工具不能绑定裸SwiftPM执行文件；代价是需维护一次性测试包 |
| 真实WebKit测试显式启用 | 依赖WindowServer；代价是默认单元测试的SKIP不能作为透明验收，本次已显式执行 |
| 早期透明失败后暂缓Task3–7 | 遵守原计划兼容性关卡；代价是集成推迟，后续授权后已恢复实施 |
| 不把当前公开透明失败推广为所有公开方案均不可行；保留CONTEXT.md | 避免无证据推论或未经授权采用私有设置；代价是需额外研究和用户选择 |
| health增加非秘密launch_id | 兼容服务标识不足以区分启动竞态；代价是增加字段，无token旧兼容服务仍作为外部服务连接 |
| 启动器校验实际保存的本地模型选择 | 避免错误校验默认27B导致已保存模型无法启动；代价是修正一处既有行为，显式参数优先级不变 |
| 打包前先构建前端 | 防止App成功构建但载入旧页面；代价是构建多用数秒 |
| 最终UI稳定性使用独立主人fixture | 避免生产聊天被测试写入，并排除多个测试宿主交替干扰；代价是不能代表生产大模型30分钟稳定性，早期中断记录保留 |
| 接受用户批准的KVC用于当前系统 | 当前透明实测通过；代价是未来系统升级可能需要更换实现 |
| 未执行受阻Electron | 保留旧API并通过共享前端构建与回归；代价是Electron本体视觉兼容性未实测 |
| 不暂存用户CONTEXT.md | 保留用户既有工作；代价是本任务不更新其领域上下文 |
| 人工设备验收保持明确 | 自动化播放计时、中文粘贴和布局计算不能证明音质、精确口型、真实IME与物理多屏；代价是这些项目仍需用户验证 |
| 采用用户要求的逐像素鼠标穿透 | 透明空白不再挡住下层窗口，用户已实测接受；代价是半尺寸10Hz alpha采样及25Hz原生查询，极细边缘／快速移动有采样延迟 |
| 保留GPU诊断失败，不把它计为通过 | 裸XCTest无法代表正式App完整SDK渲染；代价是角色画面采用正式App显示及用户实测证明 |
| 入口页启动时刷新缓存 | 避免新App载入旧前端，静态资源仍保留缓存；代价是每次启动重新请求入口HTML |
| Task7保留人工验收状态 | 尚未得到真实IME候选和物理多屏结果；代价是交付可用App但不宣称全部硬件验收完成 |
