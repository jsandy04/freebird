import Foundation

public typealias JSON = [String: Any]

public enum DeskError: LocalizedError {
    case notInstalled, stopped, server(String)
    public var errorDescription: String? {
        switch self {
        case .notInstalled: return "I need the ChatGPT app on this Mac before I can work."
        case .stopped: return "The connection to ChatGPT closed."
        case .server(let m): return m
        }
    }
}

/// Talks to `codex app-server`, the engine inside the ChatGPT app, over its stdin and stdout.
/// It uses whatever ChatGPT plan the person is signed in with. There is no API key.
public final class CodexClient: @unchecked Sendable {
    public var onEvent: ((String, JSON) -> Void)?
    public var onRequest: ((Any, String, JSON) -> Void)?
    public var onExit: (() -> Void)?

    private let process = Process()
    private let input = Pipe(), output = Pipe()
    private let lock = NSLock()
    private var buffer = Data()
    private var nextID = 1
    private var waiting: [Int: CheckedContinuation<JSON, Error>] = [:]

    public init() {}

    /// Set only by the tester, to use the stand-in engine.
    nonisolated(unsafe) public static var standIn: String?
    public static func locate() -> String? {
        if let standIn { return standIn }
        let home = NSHomeDirectory()
        return [
            "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
            home + "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
            home + "/.local/bin/codex", "/opt/homebrew/bin/codex", "/usr/local/bin/codex",
        ].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// For finding out where time goes, while developing: FREEBIRD_RAW=1 prints the kind of each message, never what is in it.
    private static let raw = Bundle.main.bundleIdentifier == nil && ProcessInfo.processInfo.environment["FREEBIRD_RAW"] != nil, began = Date()
    public func start() async throws {
        guard let path = Self.locate() else { throw DeskError.notInstalled }
        signal(SIGPIPE, SIG_IGN)
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["app-server"]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil } else { self?.receive(d) }
        }
        process.terminationHandler = { [weak self] _ in
            guard let self else { return }
            self.lock.lock(); let all = self.waiting; self.waiting = [:]; self.lock.unlock()
            all.values.forEach { $0.resume(throwing: DeskError.stopped) }
            DispatchQueue.main.async { self.onExit?() }
        }
        try process.run()
        _ = try await call("initialize", [
            "clientInfo": ["name": "freebird", "title": "Freebird", "version": "0.1.0"],
            "capabilities": ["experimentalApi": true],
        ])
        write(["method": "initialized"])
    }

    public func stop() {
        onExit = nil
        output.fileHandleForReading.readabilityHandler = nil
        try? input.fileHandleForWriting.close()
        if process.isRunning { process.terminate() }
    }

    @discardableResult
    public func call(_ method: String, _ params: JSON? = nil) async throws -> JSON {
        try await withCheckedThrowingContinuation { c in
            lock.lock()
            let id = nextID; nextID += 1
            guard process.isRunning else { lock.unlock(); c.resume(throwing: DeskError.stopped); return }
            waiting[id] = c
            lock.unlock()
            var m: JSON = ["id": id, "method": method]
            if let params { m["params"] = params }
            write(m)
        }
    }

    public func reply(_ id: Any, _ result: JSON) { write(["id": id, "result": result]) }

    private func write(_ m: JSON) {
        guard var d = try? JSONSerialization.data(withJSONObject: m) else { return }
        d.append(10)
        lock.lock(); defer { lock.unlock() }
        try? input.fileHandleForWriting.write(contentsOf: d)
    }

    private func receive(_ d: Data) {
        lock.lock(); buffer.append(d)
        var lines: [Data] = []
        while let i = buffer.firstIndex(of: 10) {
            lines.append(buffer.subdata(in: buffer.startIndex..<i))
            buffer.removeSubrange(buffer.startIndex...i)
        }
        lock.unlock()
        for l in lines {
            guard let o = (try? JSONSerialization.jsonObject(with: l)) as? JSON else { continue }
            if Self.raw { let p = o["params"] as? JSON; print(String(format: "RAW %.1f", Date().timeIntervalSince(Self.began)), o["method"] ?? "answer", (p?["item"] as? JSON)?["type"] ?? "", o["error"] ?? p?["error"] ?? p?["message"] ?? "") }
            if let method = o["method"] as? String {
                let p = o["params"] as? JSON ?? [:]
                let id = o["id"]
                DispatchQueue.main.async {
                    if let id { self.onRequest?(id, method, p) } else { self.onEvent?(method, p) }
                }
            } else if let id = o["id"] as? Int {
                lock.lock(); let c = waiting.removeValue(forKey: id); lock.unlock()
                if let e = o["error"] as? JSON {
                    c?.resume(throwing: DeskError.server(e["message"] as? String ?? "Something went wrong."))
                } else { c?.resume(returning: o["result"] as? JSON ?? [:]) }
            }
        }
    }
}
