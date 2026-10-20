import AppKit
import DesktopPetCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: NativeWindowController?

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
            controller?.show()
        } catch {
            let alert = NSAlert()
            alert.messageText = "桌宠启动配置无效"
            alert.informativeText = String(describing: error)
            alert.runModal()
            NSApp.terminate(nil)
        }
    }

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
