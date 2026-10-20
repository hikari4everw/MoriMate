import XCTest
@testable import DesktopPetCore

final class NativeBridgeTests: XCTestCase {
    let origin = URL(string: "http://127.0.0.1:12393")!

    func testOnlyExactMainFrameOriginCanControlWindow() throws {
        var bridge = NativeBridge(origin: origin)
        bridge.activate(document: "current")
        for address in ["http://127.0.0.1:12394", "https://127.0.0.1:12393", "http://localhost:12393", "http://evil:12393"] {
            XCTAssertThrowsError(try bridge.handle(command: "ready", mode: nil, revision: nil,
                source: URL(string: address)!, mainFrame: true, document: "current"))
        }
        XCTAssertThrowsError(try bridge.handle(command: "hide", mode: nil, revision: nil,
            source: origin, mainFrame: false, document: "current"))
        XCTAssertEqual(try bridge.handle(command: "ready", mode: nil, revision: nil,
            source: origin, mainFrame: true, document: "current").mode, .pet)
    }

    func testCommandsRevisionAndNavigationInvalidation() throws {
        var bridge = NativeBridge(origin: origin)
        bridge.activate(document: "first")
        XCTAssertThrowsError(try bridge.handle(command: "execute", mode: nil, revision: nil, source: origin, mainFrame: true, document: "first"))
        XCTAssertThrowsError(try bridge.handle(command: "setMode", mode: "invalid", revision: 0, source: origin, mainFrame: true, document: "first"))
        let state = try bridge.handle(command: "setMode", mode: "window", revision: 0, source: origin, mainFrame: true, document: "first")
        XCTAssertEqual(state.revision, 1)
        XCTAssertEqual(state.mode, .window)
        XCTAssertThrowsError(try bridge.handle(command: "setMode", mode: "pet", revision: 0, source: origin, mainFrame: true, document: "first"))
        bridge.invalidate()
        XCTAssertThrowsError(try bridge.handle(command: "hide", mode: nil, revision: nil, source: origin, mainFrame: true, document: "first"))
        bridge.activate(document: "second")
        XCTAssertThrowsError(try bridge.handle(command: "ready", mode: nil, revision: nil, source: origin, mainFrame: true, document: "first"))
        XCTAssertEqual(bridge.setMode(.pet).revision, 2)
    }
}
