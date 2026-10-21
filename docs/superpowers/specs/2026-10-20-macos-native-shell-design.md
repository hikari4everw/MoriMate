# macOS 原生桌宠设计

## 已确认需求
在本机 Apple Silicon / macOS14+ 以Swift/AppKit/WKWebView运行现有React/Live2D界面，复用Python/FastAPI的HTTP/WebSocket后端。用户已选择Swift外壳、双击App自动就绪、显式接管主人连接、退出时关闭本次由App启动的服务。

## 约束与体验
- 本地编译ad-hoc签名；不关闭Gatekeeper、不删除隔离属性、不修改受阻Electron，不制作Developer ID/公证分发包。
- 默认380×620点可输入透明置顶桌宠，原生拖动区；空白不穿透。展开900×670点，保存位置尺寸，显示器移除后找回窗口。
- 关闭窗口只隐藏，菜单栏显示/隐藏、桌宠/展开、退出；重复打开找回当前窗口。
- 主人来源固定http://127.0.0.1:12393；桥接仅精确来源主框架、窄窗口操作；外链默认浏览器，拒绝任意文件/命令操作。
- 兼容后端复用；无服务时启动.venv/bin/python scripts/run_local.py --web，不强制模型；非兼容端口占用不误连/误杀。
- 新健康字段service=hiyori-companion、api_version=1。POST /api/owner-takeover仅主人入口且校验Origin，5秒超时503，释放旧主人后当前页面重连；旧连接4409不自动争抢。聊天/记忆/模型/语气/访客保留。
- 生命周期有连接代次、异步探测/等待、240秒启动上限；只关闭自有启动器，40秒正常退出等待超时不假报成功，不按端口杀进程。
- 不改人格、记忆结构、模型、API Key或浏览器入口，不用8080，不自动开启共享；不纳入麦克风、鼠标穿透、开机自启、自动更新、记忆增强。
- 用户CONTEXT.md未提交改动保持原样；只暂存本任务文件，允许本地分步提交，不push/issue/PR。

## 必须先通过的兼容性关卡
独立临时数据库、固定模型输出、测试WAV、端口12495；Hiyori、透明背景、中文输入、口型、真实WAV播放、打断均需实测。先使用公开AppKit/WebKit透明配置；若未通过，不自动引入未文档化KVC或继续后续整合，报告具体阻碍。没有编译或截图成功替代实机验收。

## 原生桥
window.companionHost.version=1；ready()/setMode(pet|window)返回{version:1,mode,revision}；hide()；subscribe(handler)返回取消订阅函数。ModeProvider新增isDesktop、保留Electron分支，不伪造ElectronAPI。导航更新撤销旧回调和过期revision。

## 验收
相关Python/Swift/Node测试、生产构建和node类型检查通过；renderer不新增基线错误。独立真实音频及约30分钟运行覆盖冷启动/复用/接管/隐藏/退出/多屏/输入，不新调付费API。报告未完成项。

## 研究参考
AAAAGENT固定提交2b8863d8f39e6e6fa57de61757528b982b5e870b：参考本地签名、就绪握手/连接代次、布局计算，独立实现，不移植其pet://和stdio通信及其他业务。
https://github.com/phoiex/AAAAGENT/tree/2b8863d8f39e6e6fa57de61757528b982b5e870b/code/desktop-pet/desktop/native

## 2026-10-21 用户批准的修订
隔离评估通过后，用户明确批准正式使用 `drawsBackground` KVC（未文档化，接受系统升级兼容风险），继续原生计划。不得由此修改 Gatekeeper 等系统保护。
桌宠空闲时只看得到角色：隐藏标题栏、头部、聊天、设置和空闲字幕；与角色交互时出现聊天抽屉，Esc／收起关闭并保留草稿；展开窗口保留完整聊天与设置。参考 AAAAGENT 的角色交互与抽屉思路，独立实现。

## 2026-10-21 鼠标交互修订与验收
用户明确要求透明空白不拦截鼠标、点击其他区域自动收回聊天，取代原设计“空白不穿透／不纳入鼠标穿透”的边界。原生宿主按当前指针位置及角色画面 alpha 决定接收鼠标，聊天抽屉单独作为交互区域；失焦关闭聊天但保留草稿。不申请全局输入监听权限。
画面以半 CSS 尺寸最多每100毫秒采样一次，原生最多每40毫秒查询；模式、文档和连接代次变化时丢弃旧结果。代价是极细边缘和快速移动存在采样延迟，未来 WebKit／Live2D 升级需回归。用户已实测确认：“可以，只有角色和聊天区会拦截点击”。
