// Signs a release so Freebird will accept it as an update. The private key lives only in the maker's keychain.
//   swift scripts/sign.swift key                       makes the key once, and prints the public half
//   swift scripts/sign.swift VERSION Freebird.zip      writes Freebird.zip.sig
import CryptoKit
import Foundation
func run(_ a: [String], input: String? = nil) -> (Int32, String) {
    let p = Process(), o = Pipe(), i = Pipe(); p.executableURL = URL(fileURLWithPath: "/usr/bin/security"); p.arguments = a; p.standardOutput = o; p.standardError = FileHandle.nullDevice; p.standardInput = i
    try! p.run(); if let input { i.fileHandleForWriting.write(Data(input.utf8)) }; try? i.fileHandleForWriting.close()
    let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return (p.terminationStatus, String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
}
let service = "freebird-update-key", a = Array(CommandLine.arguments.dropFirst())
func key() -> Curve25519.Signing.PrivateKey? { let r = run(["find-generic-password", "-s", service, "-w"]); return r.0 == 0 ? Data(base64Encoded: r.1).flatMap { try? .init(rawRepresentation: $0) } : nil }
if a.first == "key" {
    if key() == nil {       // handed over through standard input, so it never shows up in a list of running programs
        _ = run(["-i"], input: "add-generic-password -a freebird -s \(service) -l \"Freebird update signing key\" -w \(Curve25519.Signing.PrivateKey().rawRepresentation.base64EncodedString())\n")
    }
    guard let k = key() else { print("could not save the key"); exit(1) }
    print(k.publicKey.rawRepresentation.base64EncodedString()); exit(0)
}
guard a.count == 2, let zip = FileManager.default.contents(atPath: a[1]) else { print("usage: sign.swift VERSION Freebird.zip"); exit(2) }
guard let k = key() else { print("no signing key on this Mac"); exit(1) }
let message = Data("freebird \(a[0])\n".utf8) + Data(SHA256.hash(data: zip))
try! k.signature(for: message).base64EncodedString().write(toFile: a[1] + ".sig", atomically: true, encoding: .utf8)
print("signed \(a[1]) as version \(a[0])")
