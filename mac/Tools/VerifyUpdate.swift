import CryptoKit
import Foundation

let arguments = CommandLine.arguments
guard arguments.count == 4,
    let archive = FileManager.default.contents(atPath: arguments[1]),
    let signature = Data(base64Encoded: arguments[2]),
    let key = Data(base64Encoded: arguments[3]),
    let trusted = try? Curve25519.Signing.PublicKey(rawRepresentation: key)
else {
    print("usage: VerifyUpdate.swift <archive> <signature> <public key>")
    exit(2)
}
guard trusted.isValidSignature(signature, for: archive) else {
    print("Installed apps would refuse this update: UPDATE_KEY does not match SUPublicEDKey.")
    exit(1)
}
