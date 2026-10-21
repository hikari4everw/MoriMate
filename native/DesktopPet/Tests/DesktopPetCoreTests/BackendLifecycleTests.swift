import XCTest
@testable import DesktopPetCore

@MainActor
private final class FakeService: OwnedService {
    var isRunning = true
    var terminations = 0
    var ignoreTermination = false
    func terminate() { terminations += 1; if !ignoreTermination { isRunning = false } }
}

@MainActor
final class BackendLifecycleTests: XCTestCase {
    func testCompatibleExternalServiceIsReusedAndNeverTerminated() async {
        var starts = 0
        let life = BackendLifecycle(probe: { .compatible(launchID: nil) }, portAvailable: { true }, start: { _ in starts += 1; return FakeService() })
        await life.connectOrStart()
        XCTAssertEqual(life.phase, .attached)
        XCTAssertFalse(life.ownsService)
        let stopped = await life.shutdown()
        XCTAssertTrue(stopped)
        XCTAssertEqual(starts, 0)
    }

    func testForeignOrOccupiedPortNeverStartsAProcess() async {
        for probe in [BackendProbe.incompatible, .refused] {
            var starts = 0
            let life = BackendLifecycle(probe: { probe }, portAvailable: { false }, start: { _ in starts += 1; return FakeService() })
            await life.connectOrStart()
            XCTAssertEqual(life.phase, .failed)
            XCTAssertEqual(starts, 0)
        }
    }

    func testOwnedStartupRequiresMatchingInstanceAndStopsOnlyItsLauncher() async {
        let process = FakeService()
        var token: String?
        var clock = 0.0
        let life = BackendLifecycle(probe: { token == nil ? .refused : .compatible(launchID: token) },
            portAvailable: { true }, start: { value in token = value; return process },
            now: { clock }, sleep: { clock += $0 })
        await life.connectOrStart()
        XCTAssertEqual(life.phase, .attached)
        XCTAssertTrue(life.ownsService)
        // Once the launcher is gone, health no longer reports our instance.
        token = nil
        let stopped = await life.shutdown()
        XCTAssertTrue(stopped)
        XCTAssertEqual(process.terminations, 1)
        XCTAssertFalse(life.ownsService)
    }

    func testPortRaceCannotAttachToAnotherInstance() async {
        var started = false
        var clock = 0.0
        let life = BackendLifecycle(probe: { started ? .compatible(launchID: "other") : .refused },
            portAvailable: { true }, start: { _ in started = true; return FakeService() },
            now: { clock }, sleep: { clock += $0 })
        await life.connectOrStart()
        XCTAssertEqual(life.phase, .failed)
        XCTAssertTrue(life.ownsService)
    }

    func testStartupFailureAndTimeoutDoNotPretendToAttach() async {
        for exits in [true, false] {
            let process = FakeService()
            process.isRunning = !exits
            var clock = 0.0
            let life = BackendLifecycle(probe: { .refused }, portAvailable: { true }, start: { _ in process },
                now: { clock }, sleep: { clock += $0 })
            await life.connectOrStart()
            XCTAssertEqual(life.phase, .failed)
            XCTAssertLessThanOrEqual(clock, 241)
            let stopped = await life.shutdown()
        XCTAssertTrue(stopped)
        }
    }

    func testQuitDuringProbeInvalidatesLateResultWithoutStartingAnything() async {
        var pending: CheckedContinuation<BackendProbe, Never>?
        var starts = 0
        let life = BackendLifecycle(probe: { await withCheckedContinuation { pending = $0 } },
            portAvailable: { true }, start: { _ in starts += 1; return FakeService() })
        let connecting = Task { await life.connectOrStart() }
        while pending == nil { await Task.yield() }
        let stopped = await life.shutdown()
        XCTAssertTrue(stopped)
        pending?.resume(returning: .refused)
        await connecting.value
        XCTAssertEqual(life.phase, .idle)
        XCTAssertEqual(starts, 0)
    }

    func testOldProbeCannotOverwriteNewConnection() async {
        var pending: CheckedContinuation<BackendProbe, Never>?
        var calls = 0
        let life = BackendLifecycle(probe: {
            calls += 1
            if calls == 1 { return await withCheckedContinuation { pending = $0 } }
            return .compatible(launchID: nil)
        }, portAvailable: { true }, start: { _ in FakeService() })
        let old = Task { await life.connectOrStart() }
        while pending == nil { await Task.yield() }
        await life.connectOrStart()
        pending?.resume(returning: .incompatible)
        await old.value
        XCTAssertEqual(life.phase, .attached)
    }

    func testRetryAfterFailedLauncherCanStartAgain() async {
        let dead = FakeService(); dead.isRunning = false
        let live = FakeService()
        var starts = 0, clock = 0.0
        var token: String?
        let life = BackendLifecycle(probe: { starts >= 2 ? .compatible(launchID: token) : .refused },
            portAvailable: { true }, start: { id in starts += 1; token = id; return starts == 1 ? dead : live },
            now: { clock }, sleep: { clock += $0 })
        await life.connectOrStart()
        XCTAssertEqual(life.phase, .failed)
        await life.connectOrStart()
        XCTAssertEqual(life.phase, .attached)
        XCTAssertEqual(starts, 2)
    }

    func testQuitWhileOwnedServiceIsLoadingCannotReviveOldConnectLoop() async {
        let process = FakeService()
        var pending: CheckedContinuation<Void, Never>?
        var clock = 0.0
        let life = BackendLifecycle(probe: { .refused }, portAvailable: { true }, start: { _ in process },
            now: { clock }, sleep: { interval in
                clock += interval
                await withCheckedContinuation { pending = $0 }
            })
        let connecting = Task { await life.connectOrStart() }
        while pending == nil { await Task.yield() }
        let stopped = await life.shutdown()
        XCTAssertTrue(stopped)
        pending?.resume()
        await connecting.value
        XCTAssertEqual(life.phase, .idle)
        XCTAssertEqual(process.terminations, 1)
        XCTAssertFalse(life.ownsService)
    }

    func testShutdownTimeoutRetainsOwnershipAndCanRetry() async {
        let process = FakeService()
        process.ignoreTermination = true
        var started = false, clock = 0.0
        var token: String?
        let life = BackendLifecycle(probe: { started && process.isRunning ? .compatible(launchID: token) : .refused },
            portAvailable: { true }, start: { id in started = true; token = id; return process },
            now: { clock }, sleep: { clock += $0 })
        await life.connectOrStart()
        let firstStop = await life.shutdown()
        XCTAssertFalse(firstStop)
        XCTAssertEqual(life.phase, .failed)
        XCTAssertTrue(life.ownsService)
        XCTAssertGreaterThanOrEqual(clock, 40)
        process.isRunning = false
        let stopped = await life.shutdown()
        XCTAssertTrue(stopped)
        XCTAssertFalse(life.ownsService)
    }
}
