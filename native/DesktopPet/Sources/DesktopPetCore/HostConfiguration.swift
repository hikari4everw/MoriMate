import Foundation

public enum HostMode: String, Codable {
    case pet, window

    public var defaultSize: CGSize {
        self == .pet ? CGSize(width: 380, height: 620) : CGSize(width: 900, height: 670)
    }
}

public struct HostConfiguration {
    public let projectRoot: URL
    public let backendURL: URL

    public init(projectRoot: URL, backendURL: URL = URL(string: "http://127.0.0.1:12393")!,
                allowFixture: Bool = false) throws {
        let valid = ["http://127.0.0.1:12393"] + (allowFixture ? ["http://127.0.0.1:12495"] : [])
        guard valid.contains(backendURL.absoluteString), projectRoot.isFileURL else {
            throw ConfigurationError.invalidOrigin
        }
        self.projectRoot = projectRoot.standardizedFileURL
        self.backendURL = backendURL
    }
    public static func packagedRoot(from data: Data) throws -> URL {
        struct Root: Decodable { let project_root: String }
        let path = try JSONDecoder().decode(Root.self, from: data).project_root
        guard path.hasPrefix("/") else { throw ConfigurationError.missingBundleConfiguration }
        return URL(fileURLWithPath: path)
    }

    public func validateProject() throws {
        for path in [".venv/bin/python", "scripts/run_local.py", "desktop/out/renderer/index.html"] {
            guard FileManager.default.fileExists(atPath: projectRoot.appendingPathComponent(path).path) else {
                throw ConfigurationError.projectMoved
            }
        }
    }

}

public enum ConfigurationError: LocalizedError {
    case invalidOrigin, missingBundleConfiguration, projectMoved
    public var errorDescription: String? {
        switch self {
        case .invalidOrigin: return "桌宠地址必须是指定的本机地址"
        case .missingBundleConfiguration: return "App 缺少项目路径配置，请重新运行启动原生桌宠.command"
        case .projectMoved: return "项目路径不存在或依赖不完整；若移动了项目，请在新位置重新运行启动原生桌宠.command"
        }
    }
}
