import Foundation

public enum BackendPhase: Equatable { case idle, probing, starting, attached, failed, stopping }
public enum BackendProbe: Equatable {
    case compatible(launchID: String?)
    case refused, incompatible
    case unavailable(String)
}

@MainActor
public protocol OwnedService: AnyObject {
    var isRunning: Bool { get }
    func terminate()
}

@MainActor
public final class BackendLifecycle {
    public private(set) var phase: BackendPhase = .idle { didSet { onChange?() } }
    public private(set) var error = ""
    public private(set) var generation = 0
    public var ownsService: Bool { owned != nil }
    public var stoppingRequested: Bool { stopRequested }
    public var onChange: (() -> Void)?
    private var owned: (any OwnedService)?
    private var launchID: String?
    private var stopRequested = false
    private let probe: () async -> BackendProbe
    private let portAvailable: () -> Bool
    private let start: (String) throws -> any OwnedService
    private let now: () -> TimeInterval
    private let sleep: (TimeInterval) async throws -> Void

    public init(probe: @escaping () async -> BackendProbe, portAvailable: @escaping () -> Bool,
                start: @escaping (String) throws -> any OwnedService,
                now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
                sleep: @escaping (TimeInterval) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }) {
        self.probe = probe; self.portAvailable = portAvailable; self.start = start
        self.now = now; self.sleep = sleep
    }

    private func fail(_ message: String) { error = message; phase = .failed }

    public func connectOrStart() async {
        generation += 1
        let current = generation
        if stopRequested { fail("停止尚未完成，请重试退出"); return }
        error = ""
        phase = .probing
        var result = await probe()
        guard generation == current else { return }
        if let previous = owned, !previous.isRunning {
            guard result == .refused else { fail("旧启动器已退出，但未确认旧服务已释放；请先重试退出"); return }
            owned = nil
            launchID = nil
        }
        if owned == nil {
            switch result {
            case .compatible:
                phase = .attached
                return
            case .refused:
                guard portAvailable() else { fail("12393 端口被占用，未启动或终止任何其他服务"); return }
                do {
                    let token = UUID().uuidString
                    owned = try start(token)
                    launchID = token
                } catch { fail("启动失败：\(error.localizedDescription)"); return }
            case .incompatible:
                fail("12393 不是兼容的 Hiyori 服务，请自行检查已运行的程序")
                return
            case .unavailable(let message): fail(message); return
            }
        }
        phase = .starting
        let deadline = now() + 240
        while generation == current {
            guard let process = owned, process.isRunning else { fail("本次启动器已退出，请检查 .runtime/native-launcher.log"); return }
            if case .compatible(let token) = result {
                guard token == launchID else { fail("端口出现其他服务实例，已拒绝连接；只保留本次启动器的所有权"); return }
                phase = .attached
                return
            }
            if case .incompatible = result { fail("启动期间端口被其他程序占用，已拒绝连接"); return }
            guard now() < deadline else { fail("启动等待超过240秒，可重试或退出关闭本次服务"); return }
            do { try await sleep(max(0, min(0.5, deadline - now()))) }
            catch { if generation == current { fail("启动等待已取消") }; return }
            guard generation == current else { return }
            result = await probe()
        }
    }

    @discardableResult
    public func shutdown() async -> Bool {
        generation += 1
        let current = generation
        stopRequested = true
        guard let process = owned else { phase = .idle; return true }
        error = ""
        phase = .stopping
        if process.isRunning { process.terminate() }
        let deadline = now() + 40
        while process.isRunning {
            guard generation == current else { return false }
            guard now() < deadline else { fail("服务仍在停止，40秒内未完成。请稍后重试退出；不会按端口杀进程。"); return false }
            do { try await sleep(max(0, min(0.2, deadline - now()))) }
            catch { if generation == current { fail("停止等待被取消，尚未确认退出") }; return false }
        }
        let remaining = await probe()
        guard generation == current else { return false }
        if case .compatible(let token) = remaining, token == launchID {
            fail("启动器已结束，但本次后端仍响应；尚未确认服务退出，请重试")
            return false
        }
        if case .unavailable = remaining {
            fail("暂时无法确认后端是否停止，请重试退出")
            return false
        }
        owned = nil
        launchID = nil
        phase = .idle
        return true
    }
}
