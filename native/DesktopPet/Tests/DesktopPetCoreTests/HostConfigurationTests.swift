import XCTest
@testable import DesktopPetCore

final class HostConfigurationTests: XCTestCase {
    func testProductionDefaultsAndSizes() throws {
        let config = try HostConfiguration(projectRoot: URL(fileURLWithPath: "/tmp/中文 项目"))
        XCTAssertEqual(config.backendURL.absoluteString, "http://127.0.0.1:12393")
        XCTAssertEqual(config.projectRoot.path, "/tmp/中文 项目")
        XCTAssertEqual(HostMode.pet.defaultSize, CGSize(width: 380, height: 620))
        XCTAssertEqual(HostMode.window.defaultSize, CGSize(width: 900, height: 670))
    }

    func testOnlyProductionAndExplicitFixtureOriginsAllowed() throws {
        for address in ["https://127.0.0.1:12393", "http://evil:12393", "http://localhost:12393",
                        "http://127.0.0.1:8080", "http://127.0.0.1:12393/other", "http://user@127.0.0.1:12393",
                        "http://127.0.0.1:12393?q=1", "http://127.0.0.1:12495"] {
            XCTAssertThrowsError(try HostConfiguration(projectRoot: URL(fileURLWithPath: "/tmp"), backendURL: URL(string: address)!))
        }
        let fixture = try HostConfiguration(projectRoot: URL(fileURLWithPath: "/tmp"),
            backendURL: URL(string: "http://127.0.0.1:12495")!, allowFixture: true)
        XCTAssertEqual(fixture.backendURL.port, 12495)
    }
}
