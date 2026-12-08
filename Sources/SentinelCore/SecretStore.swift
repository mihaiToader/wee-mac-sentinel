import Foundation

/// Saves the secret's verifier (salt + slow hash, never the secret) to a file
/// readable only by the current user.
///
/// A file is used instead of the Keychain because the app is ad-hoc signed:
/// every rebuild changes its signature and the Keychain would ask for the
/// login password each time the app read the item.
public struct SecretStore: Sendable {
    public let fileURL: URL

    public init(directory: URL) {
        fileURL = directory.appendingPathComponent("secret.json")
    }

    public static var standard: SecretStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return SecretStore(directory: support.appendingPathComponent("WeeMacSentinel", isDirectory: true))
    }

    public var exists: Bool {
        FileManager.default.fileExists(atPath: fileURL.path)
    }

    public func load() throws -> SecretVerifier? {
        guard exists else { return nil }
        return try JSONDecoder().decode(SecretVerifier.self, from: Data(contentsOf: fileURL))
    }

    public func save(_ verifier: SecretVerifier) throws {
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: dir, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try JSONEncoder().encode(verifier).write(to: fileURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}
