import AppKit
import WebKit
import XCTest
@testable import DesktopPetCore

@MainActor
final class PetLayoutTests: XCTestCase, WKNavigationDelegate {
    private var loaded: XCTestExpectation?
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loaded?.fulfill() }

    func testPetRemainsVisibleAndReplyClearsDrawerAtSmallSizes() async throws {
        guard ProcessInfo.processInfo.environment["HIYORI_NATIVE_UI_TEST"] == "1" else {
            throw XCTSkip("Requires real WebKit; see macos-native-validation.md")
        }
        _ = NSApplication.shared
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let css = try String(contentsOf: root.appendingPathComponent("desktop/src/renderer/src/companion/companion.css"))
        for height in [620, 480] {
            let web = CompanionWebView(frame: NSRect(x: 0, y: 0, width: 380, height: height), configuration: WKWebViewConfiguration())
            web.navigationDelegate = self
            let window = NSWindow(contentRect: web.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = web
            window.orderFront(nil)
            defer { window.orderOut(nil) }
            loaded = expectation(description: "pet layout \(height)")
            web.loadHTMLString("""
                <style>\(css)</style><main class="companion pet chat-open">
                <section class="stage"><div class="avatar"></div><div class="subtitle">可见的中文回复</div></section>
                <section class="panel"><div class="pet-chat-actions"><button>收起</button><button>展开设置</button></div>
                <div class="controls"><button>静音</button><button>停止当前语音</button></div>
                <form><input placeholder="中文消息"><button>发送</button></form></section></main>
                """, baseURL: nil)
            await fulfillment(of: [loaded!], timeout: 10)
            let result = try await web.evaluateJavaScript("""
                (() => { const stage=document.querySelector('.stage'), reply=document.querySelector('.subtitle'), panel=document.querySelector('.panel');
                return {visible:getComputedStyle(stage).visibility, replyBottom:reply.getBoundingClientRect().bottom, panelTop:panel.getBoundingClientRect().top}; })()
                """)
            let layout = try XCTUnwrap(result as? [String: Any])
            XCTAssertEqual(layout["visible"] as? String, "visible", "Character must remain reachable at height \(height)")
            XCTAssertLessThanOrEqual(try XCTUnwrap(layout["replyBottom"] as? Double), try XCTUnwrap(layout["panelTop"] as? Double), "Reply must not be covered by drawer at height \(height)")
        }
    }
}
