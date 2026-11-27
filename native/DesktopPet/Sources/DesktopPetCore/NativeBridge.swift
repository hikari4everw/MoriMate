import Foundation

public struct HostState: Codable, Equatable {
    public let version = 1
    public let mode: HostMode
    public let revision: Int

    public var json: [String: Any] { ["version": version, "mode": mode.rawValue, "revision": revision] }
}

public struct NativeBridge {
    public private(set) var state = HostState(mode: .pet, revision: 0)
    private let origin: URL
    private var document: String?
    public private(set) var generation = 0
    private var acceptingDocument = false

    public init(origin: URL) { self.origin = origin }
    @discardableResult
    public mutating func activate(document: String, generation: Int) -> Bool {
        guard acceptingDocument, generation == self.generation else { return false }
        self.document = document
        return true
    }

    public mutating func invalidate() {
        generation += 1
        acceptingDocument = false
        document = nil
    }

    public mutating func commitNavigation() {
        generation += 1
        acceptingDocument = true
        document = nil
    }

    // A failed provisional load leaves the previously committed page visible.
    // It may handshake again, but no verification started before failure survives.
    public mutating func recoverProvisionalNavigation() { commitNavigation() }

    public func trusts(_ source: URL) -> Bool {
        source.scheme == origin.scheme && source.host == origin.host && source.port == origin.port
            && source.user == nil && source.password == nil
    }

    public mutating func setMode(_ mode: HostMode) -> HostState {
        if state.mode != mode { state = HostState(mode: mode, revision: state.revision + 1) }
        return state
    }

    public mutating func handle(command: String, mode: String?, revision: Int?, source: URL,
                                mainFrame: Bool, document: String) throws -> HostState {
        guard acceptingDocument, mainFrame, trusts(source), self.document == document else { throw BridgeError.untrusted }
        switch command {
        case "ready", "hide", "trackPointer", "stopPointer": return state
        case "setMode":
            guard let mode, let parsed = HostMode(rawValue: mode) else { throw BridgeError.invalidMode }
            guard revision == state.revision else { throw BridgeError.staleRevision }
            return setMode(parsed)
        default: throw BridgeError.unknownCommand
        }
    }
}

public enum BridgeError: Error { case untrusted, invalidMode, staleRevision, unknownCommand }

// A new closure and document nonce are created at document start, never shared with subframes.
let hostBootstrap = #"""
(() => {
  const documentID = crypto.randomUUID();
  Object.defineProperty(window, '__hiyoriDocumentID', { value: documentID });
  let state = null;
  const listeners = new Set();
  const accept = value => {
    if (!value || value.version !== 1 || !['pet','window'].includes(value.mode) ||
        !Number.isSafeInteger(value.revision) || value.revision < 0 ||
        (state && value.revision < state.revision)) return;
    const changed = !state || value.revision > state.revision;
    state = value;
    if (changed) listeners.forEach(fn => fn(value));
  };
  const request = async (command, mode) => {
    const result = await window.webkit.messageHandlers.companion.postMessage({
      command, mode, revision: state?.revision, document: documentID
    });
    accept(result);
    return result;
  };
  Object.defineProperty(window, '__hiyoriHostState', { value: (id, value) => {
    if (id === documentID) accept(value);
  }});
  Object.defineProperty(window, 'companionHost', { value: Object.freeze({
    version: 1,
    ready: () => request('ready'),
    setMode: async mode => { if (!state) await request('ready'); return request('setMode', mode); },
    trackPointer: active => request(active ? 'trackPointer' : 'stopPointer'),
    hide: async () => { await request('hide'); },
    subscribe: fn => { listeners.add(fn); return () => listeners.delete(fn); }
  })});
})();
"""#
