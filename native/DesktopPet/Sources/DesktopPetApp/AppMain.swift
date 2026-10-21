import AppKit
import DesktopPetCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: NativeWindowController?
    var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            // Temporary development entry; the packaged app reads its bundled root configuration.
            let root = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HIYORI_PROJECT_ROOT"] ?? FileManager.default.currentDirectoryPath)
            #if DEBUG
            let fixture = CommandLine.arguments.contains("--fixture") || Bundle.main.object(forInfoDictionaryKey: "HiyoriTestFixture") as? Bool == true
            #else
            let fixture = false
            #endif
            let config = try HostConfiguration(projectRoot: root,
                backendURL: URL(string: fixture ? "http://127.0.0.1:12495" : "http://127.0.0.1:12393")!, allowFixture: fixture)
            controller = NativeWindowController(configuration: config)
            installMenus()
            controller?.show()
        } catch {
            let alert = NSAlert()
            alert.messageText = "桌宠启动配置无效"
            alert.informativeText = String(describing: error)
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

    @objc private func showPet() { controller?.show() }
    @objc private func hidePet() { controller?.window?.orderOut(nil) }
    @objc private func petMode() { _ = controller?.setMode(.pet); controller?.show() }
    @objc private func windowMode() { _ = controller?.setMode(.window); controller?.show() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controller?.show()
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
