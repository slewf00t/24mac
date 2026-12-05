// 24mac update signing (Ed25519, CryptoKit). Local only: never shipped.
//   24mac-sign keygen <private key file>          makes a key, prints the public key (base64)
//   24mac-sign sign <private key file> <version> <sha256>   prints the signature (base64)
//   24mac-sign verify <public key b64> <version> <sha256> <signature b64>
import CryptoKit
import Foundation

func message(_ version: String, _ sha: String) -> Data { Data("24mac update v1\n\(version)\n\(sha.lowercased())\n".utf8) }
func die(_ s: String) -> Never { FileHandle.standardError.write(Data((s + "\n").utf8)); exit(1) }

let a = CommandLine.arguments
switch a.count > 1 ? a[1] : "" {
case "keygen" where a.count == 3:
    if FileManager.default.fileExists(atPath: a[2]) { die("refusing to overwrite \(a[2])") }
    let k = Curve25519.Signing.PrivateKey()
    let ok = FileManager.default.createFile(atPath: a[2], contents: Data(k.rawRepresentation.base64EncodedString().utf8),
                                            attributes: [.posixPermissions: 0o600])
    if !ok { die("could not write \(a[2])") }
    print(k.publicKey.rawRepresentation.base64EncodedString())
case "sign" where a.count == 5:
    guard let s = try? String(contentsOfFile: a[2], encoding: .utf8),
          let raw = Data(base64Encoded: s.trimmingCharacters(in: .whitespacesAndNewlines)),
          let k = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else { die("can't read the key \(a[2])") }
    print(try! k.signature(for: message(a[3], a[4])).base64EncodedString())
case "verify" where a.count == 6:
    guard let pr = Data(base64Encoded: a[2]), let pk = try? Curve25519.Signing.PublicKey(rawRepresentation: pr),
          let sig = Data(base64Encoded: a[5]) else { die("bad input") }
    if pk.isValidSignature(sig, for: message(a[3], a[4])) { print("valid") } else { die("INVALID") }
default:
    die("usage: 24mac-sign keygen FILE | sign KEYFILE VERSION SHA256 | verify PUBKEY VERSION SHA256 SIG")
}
