import CryptoKit
import Foundation

let environment = ProcessInfo.processInfo.environment
guard let publicKey = environment["MILIX_SPARKLE_PUBLIC_KEY"].flatMap({ Data(base64Encoded: $0) }),
      let seed = environment["MILIX_SPARKLE_PRIVATE_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines),
      let privateKeyData = Data(base64Encoded: seed),
      let privateKey = try? Curve25519.Signing.PrivateKey(rawRepresentation: privateKeyData),
      privateKey.publicKey.rawRepresentation == publicKey else {
    FileHandle.standardError.write(Data("Sparkle signing requires a matching public key and a base64 32-byte private seed.\n".utf8))
    exit(1)
}
