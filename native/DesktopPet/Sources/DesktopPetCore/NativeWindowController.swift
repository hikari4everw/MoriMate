import AppKit
import WebKit

// This undocumented WebKit switch was explicitly approved after an isolated pixel test.
// Revalidate transparency when changing the macOS/WebKit version.
@MainActor
public final class CompanionWebView: WKWebView {
    public override init(frame: NSRect, configuration: WKWebViewConfiguration) {
        super.init(frame: frame, configuration: configuration)
        underPageBackgroundColor = .clear
        setValue(false, forKey: "drawsBackground")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

@MainActor
public final class NativeWindowController: NSWindowController, NSWindowDelegate, WKNavigationDelegate {
    public let webView: WKWebView
    private var bridge: NativeBridge
    private var activeDocument: String?
    private var activeNavigation: WKNavigation?

    public init(configuration: HostConfiguration) {
        bridge = NativeBridge(origin: configuration.backendURL)
        let preferences = WKWebViewConfiguration()
        preferences.userContentController.addUserScript(WKUserScript(source: hostBootstrap,
            injectionTime: .atDocumentStart, forMainFrameOnly: true))
        preferences.mediaTypesRequiringUserActionForPlayback = []
        webView = CompanionWebView(frame: .zero, configuration: preferences)
        webView.underPageBackgroundColor = .clear
        let window = PetWindow(contentRect: NSRect(origin: .zero, size: HostMode.pet.defaultSize),
                              styleMask: [.borderless, .resizable],
                              backing: .buffered, defer: false)
        window.title = "Hiyori"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.hasShadow = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .floating
        window.contentView = webView
        window.center()
        super.init(window: window)
        window.delegate = self
        webView.navigationDelegate = self
        preferences.userContentController.addScriptMessageHandler(WeakHostHandler(self), contentWorld: .page, name: "companion")
        webView.load(URLRequest(url: configuration.backendURL))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public func show() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func setMode(_ mode: HostMode) -> HostState {
        let state = bridge.setMode(mode)
        window?.styleMask = mode == .pet ? [.borderless, .resizable] : [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView]
        window?.level = mode == .pet ? .floating : .normal
        window?.hasShadow = mode == .window
        window?.setContentSize(mode.defaultSize)
        publish(state)
        return state
    }

    private func publish(_ state: HostState) {
        guard let activeDocument,
              let json = try? JSONSerialization.data(withJSONObject: [activeDocument, state.json]),
              let args = String(data: json, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__hiyoriHostState?.(...\(args))", completionHandler: nil)
    }

    fileprivate func receive(_ message: WKScriptMessage, reply: @escaping (Any?, String?) -> Void) {
        let security = message.frameInfo.securityOrigin
        var origin = URLComponents()
        origin.scheme = security.protocol
        origin.host = security.host
        origin.port = security.port
        guard message.webView === webView, message.frameInfo.isMainFrame,
              let source = origin.url, bridge.trusts(source),
              let body = message.body as? [String: Any], let command = body["command"] as? String,
              let document = body["document"] as? String else { reply(nil, "Untrusted host request"); return }
        let generation = bridge.generation
        webView.evaluateJavaScript("window.__hiyoriDocumentID") { [weak self] value, error in
            guard let self, error == nil, value as? String == document,
                  self.bridge.activate(document: document, generation: generation) else { reply(nil, "Stale document"); return }
            self.activeDocument = document
            do {
                let state = try self.bridge.handle(command: command, mode: body["mode"] as? String,
                    revision: body["revision"] as? Int, source: source, mainFrame: true, document: document)
                if command == "setMode" { _ = self.setMode(state.mode) }
                if command == "hide" { self.window?.orderOut(nil) }
                reply(state.json, nil)
            } catch { reply(nil, String(describing: error)) }
        }
    }

    public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        activeNavigation = navigation
        activeDocument = nil
        bridge.invalidate()
    }

    public func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard let navigation, navigation === activeNavigation else { return }
        activeDocument = nil
        bridge.commitNavigation()
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                        withError error: Error) {
        guard let navigation, navigation === activeNavigation else { return }
        activeNavigation = nil
        activeDocument = nil
        bridge.recoverProvisionalNavigation()
    }

    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        if bridge.trusts(url), navigationAction.targetFrame?.isMainFrame == true {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
            if navigationAction.navigationType == .linkActivated, ["https", "http"].contains(url.scheme) {
                NSWorkspace.shared.open(url)
            }
        }
    }

    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }
}

@MainActor
private final class WeakHostHandler: NSObject, WKScriptMessageHandlerWithReply {
    weak var controller: NativeWindowController?
    init(_ controller: NativeWindowController) { self.controller = controller }
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard let controller else { replyHandler(nil, "Host closed"); return }
        controller.receive(message, reply: replyHandler)
    }
}

private final class PetWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
