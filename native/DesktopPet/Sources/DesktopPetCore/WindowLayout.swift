import Foundation

public enum WindowLayout {
    public static func fit(proposed: CGRect, visibleFrame: CGRect) -> CGRect {
        let width = min(proposed.width, visibleFrame.width)
        let height = min(proposed.height, visibleFrame.height)
        return CGRect(x: max(visibleFrame.minX, min(proposed.minX, visibleFrame.maxX - width)),
                      y: max(visibleFrame.minY, min(proposed.minY, visibleFrame.maxY - height)),
                      width: width, height: height)
    }
}

public struct WindowPlacement: Codable {
    public private(set) var petFrame: CGRect?
    public private(set) var windowFrame: CGRect?
    public init() {}
    public mutating func remember(_ frame: CGRect, mode: HostMode) {
        if mode == .pet { petFrame = frame } else { windowFrame = frame }
    }
    public func preferred(_ mode: HostMode) -> CGRect? { mode == .pet ? petFrame : windowFrame }
    public func frame(for mode: HostMode, visibleFrame: CGRect) -> CGRect {
        let size = mode.defaultSize
        let proposed = preferred(mode) ?? CGRect(x: visibleFrame.midX - size.width / 2,
            y: visibleFrame.midY - size.height / 2, width: size.width, height: size.height)
        return WindowLayout.fit(proposed: proposed, visibleFrame: visibleFrame)
    }
}
