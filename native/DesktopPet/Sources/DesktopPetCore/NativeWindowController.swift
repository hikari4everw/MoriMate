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
    private var backendURL: URL?
    private var bridge: NativeBridge
    private var activeDocument: String?
    private var activeNavigation: WKNavigation?
    private var placement: WindowPlacement
    private let defaults: UserDefaults
    private let dragRegion = PetDragRegion()
    private var applyingLayout = false
    private var lastAppliedFrame: CGRect?
    private let pointerLocation: () -> NSPoint
    private var pointerTimer: Timer?
    private var trackingPointer = false
    private var gazePending = false
    private var pointerQueryPending = false

    public init(configuration: HostConfiguration, defaults: UserDefaults = .standard, loadImmediately: Bool = true,
                pointerLocation: @escaping () -> NSPoint = { NSEvent.mouseLocation }) {
        self.defaults = defaults
        self.pointerLocation = pointerLocation
        placement = defaults.data(forKey: "Hiyori.WindowPlacement.v1").flatMap { try? JSONDecoder().decode(WindowPlacement.self, from: $0) } ?? WindowPlacement()
        bridge = NativeBridge(origin: configuration.backendURL)
        let preferences = WKWebViewConfiguration()
        preferences.userContentController.addUserScript(WKUserScript(source: hostBootstrap,
            injectionTime: .atDocumentStart, forMainFrameOnly: true))
        preferences.mediaTypesRequiringUserActionForPlayback = []
        webView = CompanionWebView(frame: .zero, configuration: preferences)
        webView.underPageBackgroundColor = .clear
        let window = PetWindow(contentRect: NSRect(origin: .zero, size: HostMode.pet.defaultSize),
                              styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.title = "Hiyori"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.hasShadow = false
        window.isOpaque = false
        window.ignoresMouseEvents = true
        window.backgroundColor = .clear
        window.level = .floating
        window.contentView = webView
        window.center()
        super.init(window: window)
        window.delegate = self
        webView.navigationDelegate = self
        preferences.userContentController.addScriptMessageHandler(WeakHostHandler(self), contentWorld: .page, name: "companion")
        dragRegion.onTap = { [weak self] location in
            guard let self else { return }
            let point = self.webView.convert(location, from: nil)
            let y = self.webView.isFlipped ? point.y : self.webView.bounds.height - point.y
            self.webView.callAsyncJavaScript("window.dispatchEvent(new Event(window.__hiyoriHitTest?.(x,y) ? 'companion-toggle-chat' : 'companion-close-chat'))",
                arguments: ["x": point.x, "y": y], in: nil, in: .page, completionHandler: nil)
        }
        webView.addSubview(dragRegion)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        applyPlacement()
        backendURL = configuration.backendURL
        if loadImmediately { loadBackend() }
        let timer = Timer(timeInterval: 0.04, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in await self?.refreshPointerRouting() }
        }
        pointerTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    deinit { pointerTimer?.invalidate() }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public func loadBackend() {
        if let backendURL { webView.load(URLRequest(url: backendURL, cachePolicy: .reloadIgnoringLocalCacheData)) }
    }

    public func show() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func setMode(_ mode: HostMode) -> HostState {
        guard bridge.state.mode != mode else { return bridge.state }
        rememberFrame()
        applyingLayout = true
        let state = bridge.setMode(mode)
        window?.styleMask = mode == .pet ? [.borderless] : [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView]
        window?.level = mode == .pet ? .floating : .normal
        window?.hasShadow = mode == .window
        window?.ignoresMouseEvents = mode == .pet
        applyPlacement()
        applyingLayout = false
        publish(state)
        return state
    }

    private func visibleFrame(for proposed: CGRect?) -> CGRect {
        let screens = NSScreen.screens
        if let proposed, let best = screens.max(by: {
            let a = $0.visibleFrame.intersection(proposed), b = $1.visibleFrame.intersection(proposed)
            return (a.isNull ? 0 : a.width * a.height) < (b.isNull ? 0 : b.width * b.height)
        }), best.visibleFrame.intersects(proposed) { return best.visibleFrame }
        return NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
    }

    private func applyPlacement() {
        let mode = bridge.state.mode
        let frame = placement.frame(for: mode, visibleFrame: visibleFrame(for: placement.preferred(mode)))
        applyingLayout = true
        lastAppliedFrame = frame
        window?.setFrame(frame, display: true)
        updateDragRegion()
        applyingLayout = false
    }

    private func rememberFrame() {
        guard !applyingLayout, let frame = window?.frame, frame != lastAppliedFrame else { return }
        lastAppliedFrame = nil
        placement.remember(frame, mode: bridge.state.mode)
        if let data = try? JSONEncoder().encode(placement) { defaults.set(data, forKey: "Hiyori.WindowPlacement.v1") }
    }

    private func updateDragRegion() {
        let size = webView.bounds.size
        dragRegion.isHidden = bridge.state.mode != .pet
        dragRegion.frame = CGRect(x: size.width * 0.2, y: size.height * (webView.isFlipped ? 0.1 : 0.56),
            width: size.width * 0.6, height: size.height * 0.34)
    }

    @objc private func screensChanged() { applyPlacement() }
    public func windowDidMove(_ notification: Notification) { rememberFrame() }
    public func windowDidResize(_ notification: Notification) { updateDragRegion(); rememberFrame() }
    public func windowDidResignKey(_ notification: Notification) {
        guard bridge.state.mode == .pet else { return }
        webView.evaluateJavaScript("window.dispatchEvent(new Event('companion-close-chat'))", completionHandler: nil)
    }

    // Sampling mouseLocation needs no global event monitor or input-monitoring permission.
    func refreshPointerRouting() async {
        guard let window, window.isVisible else { return }
        if trackingPointer, !gazePending, let document = activeDocument {
            let point = webView.convert(window.convertPoint(fromScreen: pointerLocation()), from: nil)
            let y = webView.isFlipped ? point.y : webView.bounds.height - point.y
            gazePending = true
            webView.callAsyncJavaScript("""
                if (window.__hiyoriDocumentID === doc)
                    window.dispatchEvent(new CustomEvent('companion-pointer', {detail: {x, y}}));
                """, arguments: ["doc": document, "x": point.x / webView.pageZoom, "y": y / webView.pageZoom],
                in: nil, in: .page) { [weak self] _ in self?.gazePending = false }
        }
        guard bridge.state.mode == .pet else { window.ignoresMouseEvents = false; return }
        guard !pointerQueryPending, NSEvent.pressedMouseButtons == 0 else { return }
        let location = pointerLocation()
        guard window.frame.contains(location), let document = activeDocument else {
            window.ignoresMouseEvents = true
            return
        }
        let point = webView.convert(window.convertPoint(fromScreen: location), from: nil)
        let y = webView.isFlipped ? point.y : webView.bounds.height - point.y
        let generation = bridge.generation, revision = bridge.state.revision
        pointerQueryPending = true
        defer { pointerQueryPending = false }
        let hit = try? await webView.callAsyncJavaScript("""
            if (window.__hiyoriDocumentID !== documentID) return false;
            return (await window.__hiyoriHitTest?.(x, y)) === true;
            """, arguments: ["documentID": document, "x": point.x, "y": y], in: nil, contentWorld: .page)
        guard bridge.state.mode == .pet, bridge.state.revision == revision,
              bridge.generation == generation, activeDocument == document,
              NSEvent.pressedMouseButtons == 0 else { return }
        let current = pointerLocation()
        guard hypot(current.x - location.x, current.y - location.y) <= 2 else { return }
        window.ignoresMouseEvents = hit as? Bool != true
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
                var validated = self.bridge
                let state = try validated.handle(command: command, mode: body["mode"] as? String,
                    revision: body["revision"] as? Int, source: source, mainFrame: true, document: document)
                if command == "setMode" { _ = self.setMode(state.mode) }
                if command == "trackPointer" || command == "stopPointer" { self.trackingPointer = command == "trackPointer" }
                if command == "hide" { self.window?.orderOut(nil) }
                reply(state.json, nil)
            } catch { reply(nil, String(describing: error)) }
        }
    }

    public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        activeNavigation = navigation
        trackingPointer = false
        activeDocument = nil
        bridge.invalidate()
        if bridge.state.mode == .pet { window?.ignoresMouseEvents = true }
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

@MainActor
private final class PetDragRegion: NSView {
    var onTap: ((NSPoint) -> Void)?
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        let start = NSEvent.mouseLocation
        window?.performDrag(with: event)
        let end = NSEvent.mouseLocation
        if hypot(end.x - start.x, end.y - start.y) < 4 { onTap?(event.locationInWindow) }
    }
}
