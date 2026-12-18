// The signing Mac or CI can have the wrong Sparkle key. Verify the ZIP
// against the public key trusted by installed copies, without Keychain access.
import CryptoKit
import Foundation

let args = CommandLine.arguments
guard args.count == 4, let publicKey = Data(base64Encoded: args[1]),
      let signature = Data(base64Encoded: args[2]),
      let verifier = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKey),
      let archive = try? Data(contentsOf: URL(fileURLWithPath: args[3]), options: .alwaysMapped),
      verifier.isValidSignature(signature, for: archive) else {
    FileHandle.standardError.write(Data("Update ZIP does not match the app’s Sparkle public key.\n".utf8))
    exit(1)
}
