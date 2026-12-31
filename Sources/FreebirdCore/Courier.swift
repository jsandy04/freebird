import CryptoKit
import Foundation

/// Sends a report to whoever makes Freebird, only when someone clicks Send. It is locked on this Mac first, with a key only the maker has,
/// so the server in between holds something it can't read.
public enum Courier {
    static let start = Data("FREEBIRD-REPORT-1\n".utf8), about = Data("freebird report".utf8)
    /// The maker's public key. The other half never leaves the maker's Mac.
    public static let key = "cALZ7SkROtHoAR+fSOVJyg+0b5gl6vPSm5OIy4UCTAs="
    public static let place = URL(string: "https://freebird.jsandy.uk/report")!
    public static let most = 600_000

    public static func seal(_ s: String, to key: String = key) throws -> Data {
        guard let k = Data(base64Encoded: key) else { throw DeskError.server("The key is wrong.") }
        var h = try HPKE.Sender(recipientKey: Curve25519.KeyAgreement.PublicKey(rawRepresentation: k), ciphersuite: .Curve25519_SHA256_ChachaPoly, info: about)
        let small = try (Data(s.utf8) as NSData).compressed(using: .lzfse) as Data
        return start + h.encapsulatedKey + (try h.seal(small))
    }
    public static func open(_ d: Data, with key: Curve25519.KeyAgreement.PrivateKey) throws -> String {
        guard d.starts(with: start), d.count > start.count + 48 else { throw DeskError.server("That isn't a report.") }
        let b = d.dropFirst(start.count)
        var h = try HPKE.Recipient(privateKey: key, ciphersuite: .Curve25519_SHA256_ChachaPoly, info: about, encapsulatedKey: Data(b.prefix(32)))
        return String(decoding: try (h.open(Data(b.dropFirst(32))) as NSData).decompressed(using: .lzfse) as Data, as: UTF8.self)
    }
    /// The drop box answers with the name it filed it under. Nobody has to remember it: the report says which Mac it came from.
    public static func send(_ report: String, to place: URL = place, key: String = key) async throws -> String {
        var r = URLRequest(url: place, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 40); r.httpMethod = "POST"
        r.setValue("Freebird", forHTTPHeaderField: "User-Agent"); r.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let body = try seal(report, to: key); guard body.count <= most else { throw DeskError.server("It's too long to send.") }
        let (d, a) = try await URLSession(configuration: .ephemeral).upload(for: r, from: body), code = String(decoding: d.prefix(12), as: UTF8.self)
        switch (a as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200 where code.range(of: "^[A-Z2-9]{6}$", options: .regularExpression) != nil: return code
        case 429: throw DeskError.server("You've sent quite a few today. Try again tomorrow, or save it to your Desktop.")
        default: throw DeskError.server("I couldn't send it just now. Try again in a bit, or save it to your Desktop.")
        }
    }
}
