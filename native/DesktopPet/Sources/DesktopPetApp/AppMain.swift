import AppKit
import DesktopPetCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: NativeWindowController?
    var statusItem: NSStatusItem?
    var lifecycle: BackendLifecycle?
    var startupPanel: NSPanel?
    var startupText: NSTextField?
    var retryButton: NSButton?
    var quitting = false
    var loadedBackend = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            #if DEBUG
            let fixture = CommandLine.arguments.contains("--fixture") || Bundle.main.object(forInfoDictionaryKey: "HiyoriTestFixture") as? Bool == true
            #else
            let fixture = false
            #endif
            let root: URL
            if let configURL = Bundle.main.url(forResource: "host", withExtension: "json") {
                root = try HostConfiguration.packagedRoot(from: Data(contentsOf: configURL))
            } else {
                #if DEBUG
                root = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HIYORI_PROJECT_ROOT"] ?? FileManager.default.currentDirectoryPath)
                #else
                throw ConfigurationError.missingBundleConfiguration
                #endif
            }
            let config = try HostConfiguration(projectRoot: root,
                backendURL: URL(string: fixture ? "http://127.0.0.1:12495" : "http://127.0.0.1:12393")!, allowFixture: fixture)
            if !fixture { try config.validateProject() }
            controller = NativeWindowController(configuration: config, loadImmediately: fixture)
            installMenus()
            if fixture { controller?.show() }
            else {
                let service = BackendLifecycle(configuration: config)
                lifecycle = service
                service.onChange = { [weak self] in self?.updateBackendState() }
                Task { await service.connectOrStart() }
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "桌宠启动配置无效"
            alert.informativeText = error.localizedDescription
            alert.runModal()
            NSApp.terminate(nil)
        }
    }

    private func menuItem(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func controlsMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(menuItem("显示桌宠", #selector(showPet)))
        menu.addItem(menuItem("隐藏", #selector(hidePet)))
        menu.addItem(.separator())
        menu.addItem(menuItem("桌宠模式", #selector(petMode)))
        menu.addItem(menuItem("展开聊天与设置", #selector(windowMode)))
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "退出 Hiyori", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
        return menu
    }

    private func installMenus() {
        let main = NSMenu()
        let applicationMenu = NSMenuItem(title: "Hiyori", action: nil, keyEquivalent: "")
        applicationMenu.submenu = controlsMenu()
        main.addItem(applicationMenu)
        let edit = NSMenu(title: "编辑")
        for (title, action, key) in [("撤销", "undo:", "z"), ("剪切", "cut:", "x"),
            ("复制", "copy:", "c"), ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a")] {
            edit.addItem(NSMenuItem(title: title, action: NSSelectorFromString(action), keyEquivalent: key))
        }
        let editItem = NSMenuItem(title: "编辑", action: nil, keyEquivalent: "")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "Hiyori 桌宠")
        item.button?.image?.isTemplate = true
        item.menu = controlsMenu()
        statusItem = item
    }

    @objc private func showPet() {
        if let lifecycle, lifecycle.phase != .attached { updateBackendState() }
        else { controller?.show() }
    }
    @objc private func hidePet() { controller?.window?.orderOut(nil) }
    @objc private func petMode() { _ = controller?.setMode(.pet); showPet() }
    @objc private func windowMode() { _ = controller?.setMode(.window); showPet() }

    private func updateBackendState() {
        guard let lifecycle else { return }
        if lifecycle.phase == .attached {
            startupPanel?.orderOut(nil)
            if !loadedBackend { controller?.loadBackend(); loadedBackend = true }
            controller?.show()
            return
        }
        if lifecycle.phase == .idle { startupPanel?.orderOut(nil); return }
        if startupPanel == nil {
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 190),
                styleMask: [.titled, .closable, .utilityWindow], backing: .buffered, defer: false)
            panel.title = "Hiyori 服务"
            panel.isReleasedWhenClosed = false
            let text = NSTextField(wrappingLabelWithString: "")
            text.frame = NSRect(x: 20, y: 65, width: 380, height: 100)
            panel.contentView?.addSubview(text)
            let retry = NSButton(title: "重试连接", target: self, action: #selector(retryService))
            retry.frame = NSRect(x: 20, y: 18, width: 130, height: 32)
            panel.contentView?.addSubview(retry)
            let quit = NSButton(title: "退出", target: NSApp, action: #selector(NSApplication.terminate(_:)))
            quit.frame = NSRect(x: 280, y: 18, width: 120, height: 32)
            panel.contentView?.addSubview(quit)
            panel.center()
            startupPanel = panel; startupText = text; retryButton = retry
        }
        let labels: [BackendPhase: String] = [.probing: "正在检查本机服务…", .starting: "正在启动模型与声音服务，最长等待240秒…", .stopping: "正在关闭本次启动的服务，请稍候…", .failed: lifecycle.error]
        startupText?.stringValue = labels[lifecycle.phase] ?? lifecycle.error
        retryButton?.title = lifecycle.stoppingRequested ? "重试退出" : "重试连接"
        retryButton?.isEnabled = lifecycle.phase == .failed
        startupPanel?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func retryService() {
        guard let lifecycle else { return }
        if retryButton?.title == "重试退出" { NSApp.terminate(nil) }
        else { Task { await lifecycle.connectOrStart() } }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let lifecycle else { return .terminateNow }
        guard !quitting else { return .terminateCancel }
        quitting = true
        Task {
            let stopped = await lifecycle.shutdown()
            quitting = false
            NSApp.reply(toApplicationShouldTerminate: stopped)
        }
        return .terminateLater
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPet()
        return true
    }
}

@main
@MainActor
struct AppMain {
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { application.run() }
    }
}
