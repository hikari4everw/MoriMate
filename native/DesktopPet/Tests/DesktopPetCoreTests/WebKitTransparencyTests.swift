import AppKit
import WebKit
import XCTest

private final class TransparentProbeWebView: WKWebView {
    override var isOpaque: Bool { false }
}

@MainActor
final class WebKitTransparencyTests: XCTestCase, WKNavigationDelegate {
    private var loaded: XCTestExpectation?

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loaded?.fulfill() }

    func testPublicBackgroundConfigurationProducesTransparentPixels() async throws {
        guard ProcessInfo.processInfo.environment["HIYORI_NATIVE_UI_TEST"] == "1" else {
            throw XCTSkip("Opt-in real WebKit gate; currently BLOCKED, see docs/macos-native-validation.md")
        }
        _ = NSApplication.shared
        let web = TransparentProbeWebView(frame: NSRect(x: 0, y: 0, width: 200, height: 200))
        web.underPageBackgroundColor = .clear
        web.wantsLayer = true
        web.layer?.backgroundColor = NSColor.clear.cgColor
        web.navigationDelegate = self
        let window = NSWindow(contentRect: web.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = web
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        loaded = expectation(description: "transparent page loaded")
        web.loadHTMLString("<html style='background:transparent;color-scheme:dark'><body style='background:transparent'>透明测试</body></html>", baseURL: nil)
        await fulfillment(of: [loaded!], timeout: 10)
        let image = try await web.takeSnapshot(configuration: nil)
        let data = try XCTUnwrap(image.tiffRepresentation)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: data))
        let pixel = try XCTUnwrap(bitmap.colorAt(x: bitmap.pixelsWide - 10, y: bitmap.pixelsHigh - 10))
        XCTAssertLessThan(pixel.alphaComponent, 0.05, "Transparent body must expose the desktop; observed \(pixel)")
    }
}
