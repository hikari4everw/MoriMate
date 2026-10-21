# macOS 原生桌宠 Implementation Plan

> For agentic workers: REQUIRED SUB-SKILL superpowers:executing-plans; inline tasks followed by one independent final review. RED→GREEN before every implementation.

**Goal:** 本机可双击运行、透明置顶可输入和展开设置的Swift桌宠。
**Architecture:** AppKit窗口/菜单/自有服务生命周期，WKWebView复用React/Live2D，保持HTTP/WebSocket。
**Tech Stack:** SwiftPM/AppKit/WebKit/XCTest、Python/FastAPI/pytest、React/TypeScript/Node Test Runner。
**Spec:** docs/superpowers/specs/2026-10-20-macos-native-shell-design.md

## Global Constraints
- Apple Silicon/macOS14+，本地ad-hoc签名，不关闭Gatekeeper、不删隔离属性、不改Electron。
- 桌宠380×620点透明浮动可输入/拖动、不穿透；展开900×670点并恢复位置尺寸；关闭隐藏、菜单退出。
- http://127.0.0.1:12393；不占8080、不自动共享；精确主框架桥接；外链默认浏览器。
- 自动复用兼容后端，否则启动.venv/bin/python scripts/run_local.py --web，不强制模型；只关自有服务。
- 接管POST仅主人Origin，超时5秒503，旧连接4409；启动上限240秒，退出等待40秒，代次防串线。
- 不改人格/记忆/模型/APIKey/浏览器入口；不增麦克风/穿透/开机自启/自动更新/记忆增强。
- 保留CONTEXT.md改动；只暂存本任务文件，本地提交，不push/issue/PR。
- 公开透明配置失败后已暂停并完成隔离评估；2026-10-21用户明确批准正式使用drawsBackground KVC并继续。桌宠闲置只显示角色，交互再展开聊天，Esc收起保留草稿。

## Review Focus
1. Task5：外部服务/旧版/端口竞态不误连、不误杀。
2. Task2/4/5：旧探测、页面回调、旧主人清理不影响新连接。
3. Task3/7：负坐标副屏、缩放、移除屏幕、中文输入可见可用。
4. Task5：加载/停止时退出不冻结、不假报释放。
5. Task2：其他来源、端口、子框架不得调用原生桥。

### Task 1: 建立最小Swift宿主
Files: native/DesktopPet/Package.swift; Sources/DesktopPetCore/HostConfiguration.swift, NativeWindowController.swift; Sources/DesktopPetApp/AppMain.swift; Tests/DesktopPetCoreTests/HostConfigurationTests.swift; tests/fixtures/native_shell_backend.py.
Interfaces: HostMode(pet/window); HostConfiguration(root,origin); @MainActor NativeWindowController.
- [ ] 写默认来源/尺寸/非法来源/独立fixture测试。
- [ ] swift test --package-path native/DesktopPet --build-path .runtime/native-build：预期缺类型FAIL。
- [ ] 最小窗口、公开透明配置、本机HTTP；不申请摄像头/麦克风。
- [ ] Swift测试与构建PASS；不宣称Live2D已验收。
- [ ] commit: feat: add minimal macOS WebKit companion host

### Task 2: 窄桥接与桌宠模式
Files: NativeBridge.swift, desktop/src/renderer/src/companion/desktop-host.ts; modify mode-context.tsx/Companion.tsx; NativeBridgeTests.swift/desktop/tests/desktop-host.test.ts.
Interfaces: companionHost.version1; ready/setMode->{version1,mode,revision}; hide; subscribe; ModeProvider.isDesktop preserves isElectron.
- [ ] 测未知命令/非法模式/错来源/端口/子框架/旧revision/browser无桥。
- [ ] Swift+node --experimental-strip-types --test desktop/tests/desktop-host.test.ts：预期FAIL。
- [ ] 精确主框架来源，导航撤销旧回调；不伪造Electron。
- [ ] 测试PASS；独立12495真实Hiyori/透明/中文/WAV/口型/打断关卡，不通过停止整合。
- [ ] commit: feat: bridge macOS host controls into companion UI

### Task 3: 窗口布局拖动菜单
Files: WindowLayout.swift/WindowLayoutTests.swift; modify NativeWindowController.swift/AppMain.swift.
Interfaces: WindowLayout.fit(proposed:visibleFrame:)->CGRect; setMode->HostState.
- [ ] 测负坐标/小屏/移除屏幕/恢复/重复显示。
- [ ] Swift布局测试：预期FAIL。
- [ ] 原生拖动区；浮动/普通模式；菜单找回/隐藏/切换/退出；保存偏好不被屏幕适配覆盖。
- [ ] 自动测试+实机中文输入/粘贴/快捷键PASS。
- [ ] commit: feat: add persistent native window layout and menu controls

### Task 4: 服务识别和主人接管
Files: companion/app.py/Companion.tsx; tests/test_native_shell_api.py; desktop-host.test.ts.
Interfaces: GET/health service=hiyori-companion api_version1; POST/api/owner-takeover->{status:released}; Origin限定；5秒503；旧WS4409。
- [ ] 测无主人/生成中接管/错Origin/访客隔离/并发唯一主人/旧清理不删新连接。
- [ ] .venv/bin/python -m pytest tests/test_native_shell_api.py -q：预期FAIL。
- [ ] 串行化主人准入接管；等旧连接清理；前端显式接管后重连，4409不自动抢回。
- [ ] 测试PASS，持久聊天/记忆/模型/语气/访客保留。
- [ ] commit: feat: identify companion service and support explicit owner handoff

### Task 5: 自动启动与自有服务退出
Files: BackendLifecycle.swift/ServiceProcess.swift/BackendLifecycleTests.swift; modify AppMain.swift.
Interfaces: @MainActor connectOrStart() async/shutdown() async; idle/probing/starting/attached/failed/stopping; generation; own process only.
- [ ] 假HTTP/时钟/进程测兼容复用、旧服务拒绝、失败、旧结果、启动中退出、不终止外部服务。
- [ ] Swift生命周期测试：预期FAIL。
- [ ] 实现异步探测，空闲才启动run_local --web，240秒上限，UI可操作。
- [ ] 正常终止自有启动器等40秒；超时显示未完成供重试；测试PASS。
- [ ] commit: feat: manage owned companion service lifecycle from macOS app

### Task 6: 可双击本地App
Files: scripts/build_native_app.py; 启动原生桌宠.command; Info.plist; tests/test_native_build.py; AppMain.swift.
Interfaces: build_native_app(root:Path,configuration='release')->Path; .runtime/macos/Hiyori.app; local.hiyori.companion; config仅项目路径。
- [ ] 测资源清单、空格中文路径、失败不打开、不带凭据或模型。
- [ ] .venv/bin/python -m pytest tests/test_native_build.py -q：预期FAIL。
- [ ] release构建、组包、ad-hoc签名、完整性验证；成功后可启动。
- [ ] .venv/bin/python scripts/build_native_app.py及codesign --verify --strict通过，可双击；现有浏览器入口和Electron路径保留。
- [ ] commit: build: package locally signed Hiyori macOS app

### Task 7: 联调、30分钟运行、最终审查
Files: docs/macos-native-validation.md; fixture与回归测试；原生使用说明。
- [ ] 写冷启动/复用/双向接管/首句播放/停止/隐藏/退出断言。
- [ ] 新用例先FAIL，故障可定位，不仅测未崩溃。
- [ ] 最小联调修复；独立数据库+固定输入+本地Roxy，不调用付费API。
- [ ] 全Python/Swift/Node测试、生产构建、node类型检查通过；renderer不新增基线错误；实机约30分钟并记录耗时/签名/未通过项。
- [ ] 一次独立审查，重要问题RED→GREEN+完整回归；commit: test: validate native companion startup playback and shutdown

## 执行期间用户修订（2026-10-21）
用户要求透明空白鼠标穿透、点击其他窗口自动收回聊天，覆盖最初“透明空白暂不鼠标穿透”约束。实现及人工确认记录见 `docs/macos-native-validation.md`；中文输入法候选与物理多屏仍列为未验收，不以自动化替代。
