import Foundation
import CryptoKit

@main
enum Sign {
    static func main() throws {
        let file = URL(fileURLWithPath: CommandLine.arguments[1])
        let keyFile = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/yuantiao-release/signing.key")
        let key = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(contentsOf: keyFile))
        let data = try Data(contentsOf: file)
        let signature = try key.signature(for: data)
        try Release.verify(data, signature: signature)
        try signature.write(to: file.appendingPathExtension("sig"), options: .atomic)
    }
}
