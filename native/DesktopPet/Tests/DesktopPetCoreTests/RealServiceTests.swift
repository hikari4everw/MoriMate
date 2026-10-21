import XCTest
@testable import DesktopPetCore

@MainActor
final class RealServiceTests: XCTestCase {
    func testRealOwnedFixtureStartsAndStops() async throws {
        guard let path = ProcessInfo.processInfo.environment["HIYORI_NATIVE_SERVICE_TEST_ROOT"] else {
            throw XCTSkip("Requires disposable service fixture project on port12495")
        }
        let config = try HostConfiguration(projectRoot: URL(fileURLWithPath: path),
            backendURL: URL(string: "http://127.0.0.1:12495")!, allowFixture: true)
        let life = BackendLifecycle(configuration: config)
        let start = Date()
        await life.connectOrStart()
        XCTAssertEqual(life.phase, .attached, life.error)
        XCTAssertTrue(life.ownsService)
        print("NATIVE_FIXTURE_START_SECONDS \(Date().timeIntervalSince(start))")
        let stopping = Date()
        let stopped = await life.shutdown()
        XCTAssertTrue(stopped, life.error)
        XCTAssertFalse(life.ownsService)
        let result = await BackendHTTP.probe(config.backendURL)
        XCTAssertEqual(result, .refused)
        print("NATIVE_FIXTURE_STOP_SECONDS \(Date().timeIntervalSince(stopping))")
    }
}
