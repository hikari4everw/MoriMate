import AppKit
import WebKit
import XCTest
@testable import DesktopPetCore

@MainActor
final class PointerRoutingTests: XCTestCase {
    func testVisiblePixelsRouteMouseAndStalePageCannotChangeNewWindowMode() async throws {
        guard ProcessInfo.processInfo.environment["HIYORI_NATIVE_POINTER_TEST"] == "1" else {
            throw XCTSkip("Requires independent renderer fixture on12495")
        }
        _ = NSApplication.shared
        var pointer = NSPoint.zero
        let config = try HostConfiguration(projectRoot: URL(fileURLWithPath: "/tmp"),
            backendURL: URL(string: "http://127.0.0.1:12495")!, allowFixture: true)
        let controller = NativeWindowController(configuration: config,
            defaults: UserDefaults(suiteName: "Hiyori.PointerTest.\(UUID().uuidString)")!, pointerLocation: { pointer })
        let window = try XCTUnwrap(controller.window)
        controller.show()
        defer { window.orderOut(nil) }
        var ready = false
        for _ in 0..<100 {
            ready = (try? await controller.webView.evaluateJavaScript("!!document.querySelector('.companion.pet')")) as? Bool == true
            if ready { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertTrue(ready)
        _ = try await controller.webView.evaluateJavaScript("window.__hiyoriHitTest=(x,y)=>x>=150&&x<230&&y>=120&&y<400;true")
        func screen(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            let view = controller.webView
            return window.convertPoint(toScreen: view.convert(NSPoint(x: x, y: view.isFlipped ? y : view.bounds.height - y), to: nil))
        }
        _ = try await controller.webView.callAsyncJavaScript("""
            window.addEventListener('companion-pointer', event => window.lastPointer = event.detail);
            await window.companionHost.trackPointer(true);
            """, arguments: [:], in: nil, contentWorld: .page)
        pointer = screen(-25, 150)
        var outsideX: Double?
        for _ in 0..<30 {
            await controller.refreshPointerRouting()
            outsideX = try await controller.webView.evaluateJavaScript("window.lastPointer?.x ?? null") as? Double
            if outsideX == -25 { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(outsideX, -25)
        XCTAssertTrue(window.ignoresMouseEvents)
        pointer = screen(10, 10)
        await controller.refreshPointerRouting()
        XCTAssertTrue(window.ignoresMouseEvents)
        pointer = screen(190, 200)
        for _ in 0..<20 {
            await controller.refreshPointerRouting()
            if !window.ignoresMouseEvents { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertFalse(window.ignoresMouseEvents, "Only visible pixels receive the character click")
        _ = try await controller.webView.evaluateJavaScript("window.__probeStarted=0;window.__hiyoriHitTest=()=>{window.__probeStarted++;return new Promise(r=>setTimeout(()=>r(false),150))};true")
        let pending = Task { await controller.refreshPointerRouting() }
        for _ in 0..<20 {
            if (try await controller.webView.evaluateJavaScript("window.__probeStarted") as? NSNumber)?.intValue ?? 0 > 0 { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        _ = controller.setMode(.window)
        await pending.value
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertFalse(window.ignoresMouseEvents, "A stale pet response cannot make settings click-through")
        _ = controller.setMode(.pet)
        _ = try await controller.webView.evaluateJavaScript("window.__probeStarted=0;window.__hiyoriHitTest=()=>{window.__probeStarted++;return new Promise(r=>setTimeout(()=>r(true),150))};true")
        let oldPage = Task { await controller.refreshPointerRouting() }
        for _ in 0..<20 {
            if (try await controller.webView.evaluateJavaScript("window.__probeStarted") as? NSNumber)?.intValue ?? 0 > 0 { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        controller.webView(controller.webView, didStartProvisionalNavigation: nil)
        await oldPage.value
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertTrue(window.ignoresMouseEvents, "Old page hit results cannot reactivate a new document")
    }
}
