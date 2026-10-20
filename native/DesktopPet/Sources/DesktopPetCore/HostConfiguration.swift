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
}

public enum ConfigurationError: Error {
    case invalidOrigin
}
