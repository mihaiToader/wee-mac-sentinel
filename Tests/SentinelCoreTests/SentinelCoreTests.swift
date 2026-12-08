import Foundation
import XCTest
@testable import SentinelCore

final class SecretVerifierTests: XCTestCase {
    func testMatchesOnlyTheSecret() {
        let v = SecretVerifier.make(secret: "open sesame", rounds: 1_000)
        XCTAssertTrue(v.matches("open sesame"))
        XCTAssertFalse(v.matches("open sesamE"))
        XCTAssertFalse(v.matches("open sesam"))
        XCTAssertFalse(v.matches(""))
    }

    func testSaltMakesHashesDiffer() {
        let a = SecretVerifier.make(secret: "same", rounds: 1_000)
        let b = SecretVerifier.make(secret: "same", rounds: 1_000)
        XCTAssertNotEqual(a.hash, b.hash)
    }

    func testComposedAndDecomposedFormsMatch() {
        let v = SecretVerifier.make(secret: "caf\u{E9}!", rounds: 1_000)
        XCTAssertTrue(v.matches("cafe\u{301}!"))
    }

    func testDefaultRoundsAreFastEnoughForTheEventTap() {
        // The check runs inside the event tap; macOS disables taps that block ~1s.
        let v = SecretVerifier.make(secret: "timing-check")
        let start = Date()
        XCTAssertTrue(v.matches("timing-check"))
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.25)
    }
}

final class SecretMatcherTests: XCTestCase {
    private let verifier = SecretVerifier.make(secret: "abcd", rounds: 1_000)

    func testTypingTheSecretMatches() {
        var m = SecretMatcher(verifier: verifier)
        XCTAssertEqual(m.feed("a"), .pending)
        XCTAssertEqual(m.feed("b"), .pending)
        XCTAssertEqual(m.feed("c"), .pending)
        XCTAssertEqual(m.feed("d"), .matched)
    }

    func testWrongSecretFailsAtFullLength() {
        var m = SecretMatcher(verifier: verifier)
        XCTAssertEqual(m.feed("x"), .pending)
        XCTAssertEqual(m.feed("b"), .pending)
        XCTAssertEqual(m.feed("c"), .pending)
        XCTAssertEqual(m.feed("d"), .failed)
    }

    func testBufferClearsAfterAnAttempt() {
        var m = SecretMatcher(verifier: verifier)
        for c in "zzzz" { _ = m.feed(String(c)) }
        for c in "abc" { XCTAssertEqual(m.feed(String(c)), .pending) }
        XCTAssertEqual(m.feed("d"), .matched)
    }
}

final class SecretStoreTests: XCTestCase {
    func testRoundTripAndPermissions() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = SecretStore(directory: dir)
        XCTAssertFalse(store.exists)
        XCTAssertNil(try store.load())

        let v = SecretVerifier.make(secret: "stored", rounds: 1_000)
        try store.save(v)
        XCTAssertEqual(try store.load(), v)

        let attrs = try FileManager.default.attributesOfItem(atPath: store.fileURL.path)
        XCTAssertEqual((attrs[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        let raw = try String(contentsOf: store.fileURL, encoding: .utf8)
        XCTAssertFalse(raw.contains("stored"))
    }
}
