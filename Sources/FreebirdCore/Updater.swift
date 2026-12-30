import CryptoKit
import Foundation

/// Keeps the app up to date by itself, so nobody ever has to. An update is only accepted if it was signed with the maker's
/// private key, so getting into the download page is not enough to change what runs on anyone's Mac.
public enum Updater {
    public static let makersKey = "7tMMxhR+LCy+JZzB0Q0kLtpHrb2MYQ570dlBnC/iB9Q="
    public struct Release { public let version: String, news: String; let zip: URL, signature: URL }
    public struct Refused: LocalizedError { public let errorDescription: String?; init(_ s: String) { errorDescription = s } }
    private static let page = URL(string: "https://api.github.com/repos/jsandy04/freebird/releases/latest")!

    public static func newer(_ a: String, than b: String) -> Bool {
        func n(_ s: String) -> [Int]? { let p = s.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }; return p.isEmpty || p.contains(nil) ? nil : p.compactMap { $0 } }
        guard var x = n(a), var y = n(b) else { return false }
        while x.count < y.count { x.append(0) }; while y.count < x.count { y.append(0) }
        for (i, j) in zip(x, y) where i != j { return i > j }
        return false
    }
    public static func genuine(zip: Data, version: String, signature: String, key: String = makersKey) -> Bool {
        guard let k = Data(base64Encoded: key).flatMap({ try? Curve25519.Signing.PublicKey(rawRepresentation: $0) }), let s = Data(base64Encoded: signature.trimmingCharacters(in: .whitespacesAndNewlines)) else { return false }
        // The version is part of what is signed, so an old release can't be passed off as a new one.
        return k.isValidSignature(s, for: Data("freebird \(version)\n".utf8) + Data(SHA256.hash(data: zip)))
    }
    private static func get(_ u: URL, most: Int) async throws -> Data {
        var r = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60); r.setValue("Freebird", forHTTPHeaderField: "User-Agent")
        let (d, a) = try await URLSession(configuration: .ephemeral).data(for: r)
        guard (a as? HTTPURLResponse)?.statusCode == 200, d.count <= most else { throw Refused("The download page didn't answer properly.") }
        return d
    }
    /// Only looks. Sends nothing about the person or their Mac.
    public static func check(current: String) async throws -> Release? {
        guard let o = try JSONSerialization.jsonObject(with: try await get(page, most: 2_000_000)) as? JSON, let tag = o["tag_name"] as? String else { return nil }
        let v = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag; guard newer(v, than: current) else { return nil }
        func file(_ n: String) -> URL? { (o["assets"] as? [JSON])?.first { $0["name"] as? String == n }.flatMap { ($0["browser_download_url"] as? String).flatMap(URL.init(string:)) }.flatMap { $0.scheme == "https" ? $0 : nil } }
        guard let z = file("Freebird.zip"), let s = file("Freebird.zip.sig") else { return nil }
        let news = (o["body"] as? String ?? "").split(separator: "\n").first.map(String.init) ?? ""
        return Release(version: v, news: String(news.prefix(220)), zip: z, signature: s)
    }
    /// Downloads and unpacks, and returns the new app only if everything about it checks out.
    public static func fetch(_ r: Release, into folder: URL) async throws -> URL {
        let sig = String(decoding: try await get(r.signature, most: 4_000), as: UTF8.self), zip = try await get(r.zip, most: 200_000_000)
        return try unpack(zip: zip, version: r.version, signature: sig, into: folder)
    }
    public static func unpack(zip: Data, version: String, signature: String, key: String = makersKey, into folder: URL) throws -> URL {
        guard genuine(zip: zip, version: version, signature: signature, key: key) else { throw Refused("That update wasn't signed by the maker, so it was thrown away.") }
        let fm = FileManager.default; try? fm.removeItem(at: folder); try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let z = folder.appending(path: "Freebird.zip"), app = folder.appending(path: "new/Freebird.app"); try zip.write(to: z)
        guard run("/usr/bin/ditto", ["-x", "-k", z.path, folder.appending(path: "new").path]), run("/usr/bin/codesign", ["--verify", "--strict", app.path]) else { throw Refused("The update didn't unpack properly.") }
        let info = NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))
        guard info?["CFBundleIdentifier"] as? String == "uk.jsandy.freebird", info?["CFBundleShortVersionString"] as? String == version else { throw Refused("The update wasn't what it said it was.") }
        return app
    }
    private static func run(_ p: String, _ a: [String]) -> Bool {
        let t = Process(); t.executableURL = URL(fileURLWithPath: p); t.arguments = a; t.standardOutput = FileHandle.nullDevice; t.standardError = FileHandle.nullDevice
        guard (try? t.run()) != nil else { return false }; t.waitUntilExit(); return t.terminationStatus == 0
    }

    /// Runs after the app has closed: swaps in the new one, and puts the old one back if the new one doesn't start.
    /// 1 process to wait for, 2 new app, 3 where it goes, 4 the "I'm alive" file, 5 version, 6 working folder, 7 extra word for the new app
    public static let swap = #"""
    #!/bin/sh
    n=0; while kill -0 "$1" 2>/dev/null && [ $n -lt 150 ]; do sleep 0.1; n=$((n+1)); done
    kill -0 "$1" 2>/dev/null && exit 1
    rm -rf "$6/old"; mkdir -p "$6/old"; rm -f "$4"
    ditto "$3" "$6/old/Freebird.app" || exit 1
    rm -rf "$3"
    if ! ditto "$2" "$3"; then rm -rf "$3"; ditto "$6/old/Freebird.app" "$3"; open -g "$3"; exit 1; fi
    open -g "$3" --args --updated $7
    n=0; while [ "$(cat "$4" 2>/dev/null)" != "$5" ] && [ $n -lt ${FREEBIRD_WAIT:-45} ]; do sleep 1; n=$((n+1)); done
    if [ "$(cat "$4" 2>/dev/null)" != "$5" ]; then
      pkill -f "$3/Contents/MacOS/" ; sleep 1
      rm -rf "$3"; ditto "$6/old/Freebird.app" "$3"; echo "$5" > "$6/bad"; open -g "$3"
    fi
    rm -rf "$6/old" "$6/next"
    """#
    public static func install(_ app: URL, over place: URL, version: String, work: URL, alive: URL, hidden: Bool, waitFor pid: Int32 = ProcessInfo.processInfo.processIdentifier) throws {
        let s = work.appending(path: "swap.sh"); try swap.write(to: s, atomically: true, encoding: .utf8)
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh"); p.arguments = [s.path, String(pid), app.path, place.path, alive.path, version, work.path] + (hidden ? ["--hidden"] : [])
        p.standardInput = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; try p.run()
    }
}
