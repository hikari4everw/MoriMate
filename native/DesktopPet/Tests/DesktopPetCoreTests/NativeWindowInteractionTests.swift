import AppKit
import WebKit
import XCTest
@testable import DesktopPetCore

@MainActor
final class NativeWindowInteractionTests: XCTestCase, WKNavigationDelegate {
    private var loaded: XCTestExpectation?
    private var requested: XCTestExpectation?
    private var requestedCachePolicy: URLRequest.CachePolicy?
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loaded?.fulfill() }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let requested {
            requestedCachePolicy = action.request.cachePolicy
            decisionHandler(.cancel)
            requested.fulfill()
        } else { decisionHandler(.allow) }
    }

    func testPetHasNoResizeChromeAndResigningKeyClosesOnlyPetChat() async throws {
        guard ProcessInfo.processInfo.environment["HIYORI_NATIVE_UI_TEST"] == "1" else {
            throw XCTSkip("Requires WindowServer")
        }
        _ = NSApplication.shared
        let defaults = UserDefaults(suiteName: "Hiyori.WindowTest.\(UUID().uuidString)")!
        let config = try HostConfiguration(projectRoot: URL(fileURLWithPath: "/tmp"))
        let controller = NativeWindowController(configuration: config, defaults: defaults, loadImmediately: false)
        let window = try XCTUnwrap(controller.window)
        XCTAssertFalse(window.styleMask.contains(.resizable), "Idle pet must not show a resizable rectangular frame")
        XCTAssertFalse(window.hasShadow)
        XCTAssertFalse(window.isOpaque)
        XCTAssertTrue(window.ignoresMouseEvents, "Unloaded pet must not intercept a transparent rectangle")
        controller.webView.navigationDelegate = self
        loaded = expectation(description: "dismissal fixture loaded")
        controller.webView.loadHTMLString("<script>var dismissed=0;addEventListener('companion-close-chat',()=>dismissed++);</script>", baseURL: nil)
        await fulfillment(of: [loaded!], timeout: 10)
        (controller as NSWindowDelegate).windowDidResignKey?(Notification(name: NSWindow.didResignKeyNotification, object: window))
        let petCount = try await controller.webView.evaluateJavaScript("dismissed")
        XCTAssertEqual((petCount as? NSNumber)?.intValue, 1)
        _ = controller.setMode(.window)
        XCTAssertTrue(window.styleMask.contains(.resizable), "Expanded settings retain normal window resizing")
        XCTAssertFalse(window.ignoresMouseEvents)
        (controller as NSWindowDelegate).windowDidResignKey?(Notification(name: NSWindow.didResignKeyNotification, object: window))
        let expandedCount = try await controller.webView.evaluateJavaScript("dismissed")
        XCTAssertEqual((expandedCount as? NSNumber)?.intValue, 1)
        _ = controller.setMode(.pet)
        XCTAssertFalse(window.styleMask.contains(.resizable))
        XCTAssertTrue(window.ignoresMouseEvents)
        requested = expectation(description: "fresh renderer request")
        controller.loadBackend()
        await fulfillment(of: [requested!], timeout: 10)
        XCTAssertEqual(requestedCachePolicy, .reloadIgnoringLocalCacheData, "A rebuilt renderer must not reopen an old cached entry page")
        window.orderOut(nil)
    }
}
