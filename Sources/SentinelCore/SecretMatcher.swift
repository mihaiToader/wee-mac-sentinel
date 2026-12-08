/// Collects typed characters while armed and decides when the secret was typed.
///
/// Only a hash of the secret is known, so prefixes can't be checked: the matcher
/// waits until as many characters as the secret has were typed, then compares.
/// Anything other than an exact match is a failure.
public struct SecretMatcher: Sendable {
    public enum Outcome: Equatable, Sendable {
        case pending
        case matched
        case failed
    }

    private let verifier: SecretVerifier
    private var buffer = ""

    public init(verifier: SecretVerifier) {
        self.verifier = verifier
    }

    public mutating func feed(_ typed: String) -> Outcome {
        buffer += SecretVerifier.normalize(typed)
        buffer = SecretVerifier.normalize(buffer)
        if buffer.count < verifier.length { return .pending }
        defer { buffer = "" }
        return verifier.matches(buffer) ? .matched : .failed
    }

    public mutating func reset() {
        buffer = ""
    }
}
