import AppKit
import WebKit

@MainActor
public final class NativeWindowController: NSWindowController, NSWindowDelegate {
    public let webView: WKWebView

    public init(configuration: HostConfiguration) {
        let preferences = WKWebViewConfiguration()
        preferences.mediaTypesRequiringUserActionForPlayback = []
        webView = WKWebView(frame: .zero, configuration: preferences)
        webView.underPageBackgroundColor = .clear
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: HostMode.pet.defaultSize),
                              styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Hiyori"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .floating
        window.contentView = webView
        window.center()
        super.init(window: window)
        window.delegate = self
        webView.load(URLRequest(url: configuration.backendURL))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public func show() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }
}
