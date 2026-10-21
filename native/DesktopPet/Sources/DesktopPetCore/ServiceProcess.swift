import Foundation
import Darwin

@MainActor
public final class ServiceProcess: OwnedService {
    private let process = Process()
    private let log: FileHandle
    public var isRunning: Bool { process.isRunning }

    public init(root: URL, launchID: String) throws {
        let runtime = root.appendingPathComponent(".runtime")
        try FileManager.default.createDirectory(at: runtime, withIntermediateDirectories: true)
        let path = runtime.appendingPathComponent("native-launcher.log")
        if !FileManager.default.fileExists(atPath: path.path) { _ = FileManager.default.createFile(atPath: path.path, contents: nil) }
        log = try FileHandle(forWritingTo: path)
        try log.seekToEnd()
        process.executableURL = root.appendingPathComponent(".venv/bin/python")
        process.arguments = ["scripts/run_local.py", "--web"]
        process.currentDirectoryURL = root
        var environment = ProcessInfo.processInfo.environment
        environment["HIYORI_LAUNCH_ID"] = launchID
        environment.removeValue(forKey: "COMPANION_FORCE_MODEL")
        process.environment = environment
        process.standardOutput = log
        process.standardError = log
        try process.run()
    }
    public func terminate() { if process.isRunning { process.terminate() } }
    deinit { try? log.close() }
}

public enum BackendHTTP {
    private struct Identity: Decodable {
        let service: String?
        let api_version: Int?
        let launch_id: String?
    }

    public static func probe(_ base: URL) async -> BackendProbe {
        var request = URLRequest(url: base.appendingPathComponent("health"))
        request.timeoutInterval = 2
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.timeoutIntervalForResource = 2
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let identity = try? JSONDecoder().decode(Identity.self, from: data),
                  identity.service == "hiyori-companion", identity.api_version == 1 else { return .incompatible }
            return .compatible(launchID: identity.launch_id)
        } catch let error as URLError {
            if error.code == .cannotConnectToHost { return .refused }
            return .unavailable("本机服务探测失败：\(error.localizedDescription)")
        } catch { return .unavailable("本机服务探测失败：\(error.localizedDescription)") }
    }

    public static func portAvailable(_ port: Int) -> Bool {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }
        var reuse: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout.size(ofValue: reuse)))
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(port).bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0 }
        }
    }
}

extension BackendLifecycle {
    public convenience init(configuration: HostConfiguration) {
        self.init(probe: { await BackendHTTP.probe(configuration.backendURL) },
            portAvailable: { BackendHTTP.portAvailable(configuration.backendURL.port ?? 12393) },
            start: { try ServiceProcess(root: configuration.projectRoot, launchID: $0) })
    }
}
