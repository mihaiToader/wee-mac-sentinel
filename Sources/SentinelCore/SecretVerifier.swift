import CommonCrypto
import Foundation
import Security

/// A salted, slow hash of the unlock secret. The secret itself is never stored.
public struct SecretVerifier: Codable, Equatable, Sendable {
    /// Number of characters in the secret. Lets the matcher know when to check.
    public let length: Int
    public let salt: Data
    public let hash: Data
    public let rounds: UInt32

    public static let defaultRounds: UInt32 = 100_000
    public static let minimumLength = 4

    public init(length: Int, salt: Data, hash: Data, rounds: UInt32) {
        self.length = length
        self.salt = salt
        self.hash = hash
        self.rounds = rounds
    }

    public static func make(secret: String, rounds: UInt32 = defaultRounds) -> SecretVerifier {
        let normalized = normalize(secret)
        var salt = Data(count: 16)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        precondition(status == errSecSuccess, "Could not generate random salt")
        return SecretVerifier(
            length: normalized.count,
            salt: salt,
            hash: derive(normalized, salt: salt, rounds: rounds),
            rounds: rounds
        )
    }

    public func matches(_ candidate: String) -> Bool {
        let normalized = Self.normalize(candidate)
        guard normalized.count == length else { return false }
        return Self.constantTimeEqual(Self.derive(normalized, salt: salt, rounds: rounds), hash)
    }

    /// Typed keys and the settings text field can produce differently composed
    /// forms of the same character (é vs e + ´); compare the composed form.
    public static func normalize(_ s: String) -> String {
        s.precomposedStringWithCanonicalMapping
    }

    static func derive(_ secret: String, salt: Data, rounds: UInt32) -> Data {
        let password = Array(secret.utf8).map { CChar(bitPattern: $0) }
        var out = Data(count: Int(CC_SHA256_DIGEST_LENGTH))
        let outCount = out.count
        let status = out.withUnsafeMutableBytes { outPtr in
            salt.withUnsafeBytes { saltPtr in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    password, password.count,
                    saltPtr.bindMemory(to: UInt8.self).baseAddress, salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    rounds,
                    outPtr.bindMemory(to: UInt8.self).baseAddress, outCount
                )
            }
        }
        precondition(status == kCCSuccess, "PBKDF2 failed")
        return out
    }

    static func constantTimeEqual(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for (x, y) in zip(a, b) { diff |= x ^ y }
        return diff == 0
    }
}
