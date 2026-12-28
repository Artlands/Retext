import Carbon
import Foundation
import XCTest
@testable import Retext

final class ReplacementSafetyTests: XCTestCase {
    func testOutlookUsesVerifiedPasteWithAndWithoutAnAccessibleRange() {
        for range in [CFRange(location: 24, length: 30), nil] {
            let selection = TextSelection(
                text: "She go to the office yesterday.", frame: nil, element: nil,
                selectedRange: range, sourceBundleIdentifier: "com.microsoft.Outlook"
            )
            XCTAssertTrue(TextSelection.prefersClipboardSelection(selection.sourceBundleIdentifier))
            XCTAssertTrue(selection.requiresVerifiedPasteReplacement)
        }
    }

    func testNativeEditorsStillUseDirectReplacementWhenRangeIsAvailable() {
        let selection = TextSelection(
            text: "original", frame: nil, element: nil,
            selectedRange: CFRange(location: 0, length: 8),
            sourceBundleIdentifier: "com.apple.TextEdit"
        )
        XCTAssertFalse(selection.requiresVerifiedPasteReplacement)
    }

    func testVSCodeUsesVerifiedPasteEvenWithAnAccessibleRange() {
        let selection = TextSelection(
            text: "She go to the office.", frame: nil, element: nil,
            selectedRange: CFRange(location: 18, length: 21),
            sourceBundleIdentifier: "com.microsoft.VSCode"
        )
        XCTAssertTrue(selection.requiresVerifiedPasteReplacement)
        XCTAssertTrue(TextSelection.prefersClipboardSelection(selection.sourceBundleIdentifier))
        XCTAssertFalse(TextSelection.prefersClipboardSelection("com.apple.TextEdit"))
    }

    func testChangedOrAmbiguousTextIsRejected() {
        XCTAssertNil(ReplacementSafety.range(CFRange(location: 0, length: 3), in: "new text", originalText: "old"))
        XCTAssertNil(ReplacementSafety.range(nil, in: "same same", originalText: "same"))
        XCTAssertNil(ReplacementSafety.range(nil, in: "aaa", originalText: "aa"))
        XCTAssertNil(ReplacementSafety.range(nil, in: "text", originalText: ""))
    }

    func testUnicodeAndMovedSelection() {
        let range = ReplacementSafety.range(CFRange(location: 0, length: 4), in: "👋 hello world", originalText: "hello")
        XCTAssertEqual(range?.location, 3)
        XCTAssertEqual(range?.length, 5)
        let repeated = ReplacementSafety.range(CFRange(location: 5, length: 4), in: "same same", originalText: "same")
        XCTAssertEqual(repeated?.location, 5)
    }

    func testInvalidOffsetsDoNotCrash() {
        for range in [CFRange(location: -1, length: 4), CFRange(location: Int.max, length: Int.max)] {
            XCTAssertNil(ReplacementSafety.range(range, in: "new text", originalText: "old"))
        }
    }
}

@MainActor
final class ReplacementFocusTests: XCTestCase {
    func testWaitsForActivationBeforeRequestingFieldFocus() {
        var ticks = 0
        var focusRequests = 0
        var activated = false
        let restored = ReplacementFocus.restore(
            activate: { activated = true },
            isApplicationActive: { ticks >= 2 },
            isElementFocused: { focusRequests == 1 && ticks >= 4 },
            focusElement: {
                XCTAssertTrue(activated)
                XCTAssertGreaterThanOrEqual(ticks, 2)
                focusRequests += 1
            },
            waitForNextAttempt: { ticks += 1 }
        )
        XCTAssertTrue(restored)
        XCTAssertEqual(ticks, 4)
        XCTAssertEqual(focusRequests, 1)
    }

    func testPreservesFocusWhenEditorRegainsItDuringActivation() {
        var ticks = 0
        let restored = ReplacementFocus.restore(
            activate: {},
            isApplicationActive: { ticks >= 2 },
            isElementFocused: { ticks >= 2 },
            focusElement: { XCTFail("Do not disturb the web editor's restored selection") },
            waitForNextAttempt: { ticks += 1 }
        )
        XCTAssertTrue(restored)
        XCTAssertEqual(ticks, 2)
    }

    func testRejectsFocusInAnotherApplicationEvenIfCapturedElementAppearsFocused() {
        var ticks = 0
        let restored = ReplacementFocus.restore(
            activate: {},
            isApplicationActive: { false },
            isElementFocused: { true },
            focusElement: { XCTFail("Cannot focus a field before its app is active") },
            waitForNextAttempt: { ticks += 1 },
            attempts: 3
        )
        XCTAssertFalse(restored)
        XCTAssertEqual(ticks, 3)
    }

    func testRejectsReplacementWhenCapturedFieldCannotRegainFocus() {
        var focusRequests = 0
        let restored = ReplacementFocus.restore(
            activate: {},
            isApplicationActive: { true },
            isElementFocused: { false },
            focusElement: { focusRequests += 1 },
            waitForNextAttempt: {},
            attempts: 3
        )
        XCTAssertFalse(restored)
        XCTAssertEqual(focusRequests, 1)
    }
}

final class ConfigurationTests: XCTestCase {
    func testEndpointValidation() throws {
        for input in ["", "localhost:11434", "file:///tmp/model", "https://", "https://user:pass@example.com/v1", "https://example.com/v1?key=secret", "https://example.com/#fragment"] {
            XCTAssertThrowsError(try ProviderConfiguration.endpoint(baseURL: input, path: "models"), input)
        }
        XCTAssertEqual(try ProviderConfiguration.endpoint(baseURL: " http://localhost:11434/v1/ \n", path: "chat/completions").absoluteString, "http://localhost:11434/v1/chat/completions")
    }

    func testModelNamesAreTrimmedAndPlaceholderRejected() throws {
        XCTAssertEqual(try ProviderConfiguration.modelName(" local-model\n"), "local-model")
        XCTAssertThrowsError(try ProviderConfiguration.modelName(" \n"))
        XCTAssertThrowsError(try ProviderConfiguration.modelName("__custom__"))
    }
}

private final class StubProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        let body: String
        var status = 200
        if url.path.hasSuffix("models") {
            let key = request.value(forHTTPHeaderField: "Authorization") ?? "anonymous"
            body = "{\"data\":[{\"id\":\"\(url.host!)-\(key)\"},{\"id\":\"duplicate\"},{\"id\":\"duplicate\"}]}"
        } else if url.host == "empty.test" {
            body = "{\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"  \"}}]}"
        } else if url.host == "null.test" {
            body = "{\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":null}}]}"
        } else if url.host == "truncated.test" {
            body = "{\"choices\":[{\"message\":{\"content\":\"Revised\"},\"finish_reason\":\"length\"}]}"
        } else if url.host == "error.test" {
            status = 401
            body = "Unauthorized"
        } else {
            body = "{\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"Revised text\"}}]}"
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@MainActor
final class ProviderTests: XCTestCase {
    fileprivate func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        return URLSession(configuration: config)
    }

    func testModelCacheSeparatesEndpointsAndCredentials() async throws {
        let session = session()
        defer { session.invalidateAndCancel() }
        let fetcher = ModelFetcher(session: session)
        let first = try await fetcher.fetch(baseURL: "https://first.test/v1", apiKey: "one")
        let second = try await fetcher.fetch(baseURL: "https://second.test/v1", apiKey: "one")
        let otherKey = try await fetcher.fetch(baseURL: "https://second.test/v1", apiKey: "two")
        XCTAssertNotEqual(first, second)
        XCTAssertNotEqual(second, otherKey)
        XCTAssertEqual(first.filter { $0 == "duplicate" }.count, 1)
        let refreshed = try await fetcher.fetch(baseURL: "https://first.test/v1", apiKey: "one", forceRefresh: true)
        XCTAssertEqual(first, refreshed)
    }

    func testGenerationSuccessAndErrors() async throws {
        let session = session()
        defer { session.invalidateAndCancel() }
        let service = OpenAIService(session: session)
        let result = try await service.rewrite(text: "original", instruction: "proofread", apiKey: "", model: "test-model", baseURL: "https://success.test/v1")
        XCTAssertEqual(result.rewrittenText, "Revised text")
        XCTAssertEqual(result.originalText, "original")
        for host in ["empty", "null", "error"] {
            do {
                _ = try await service.rewrite(text: "original", instruction: "proofread", apiKey: "", model: "test-model", baseURL: "https://\(host).test/v1")
                XCTFail("Expected \(host) response to fail")
            } catch let error as ServiceError {
                if host != "error" {
                    guard case .emptyModelResponse = error else { return XCTFail("Unexpected error: \(error)") }
                } else {
                    guard case .http(statusCode: 401, body: _) = error else { return XCTFail("Unexpected error: \(error)") }
                }
            }
        }
    }
}

@MainActor
extension ProviderTests {
    func testReplacementKeepsOuterWhitespaceAndRejectsTruncation() async throws {
        let session = session()
        defer { session.invalidateAndCancel() }
        let service = OpenAIService(session: session)
        func run(_ host: String, _ tool: WritingTool?) async throws -> String {
            try await service.rewrite(text: "\t original \r\n", instruction: "x", apiKey: "", model: "m", baseURL: "https://\(host).test/v1", tool: tool).rewrittenText
        }
        let replaced = try await run("success", .proofread)
        XCTAssertEqual(replaced, "\t Revised text \r\n")
        let explained = try await run("success", nil)
        XCTAssertEqual(explained, "Revised text")
        let partial = try await run("truncated", nil)
        XCTAssertEqual(partial, "Revised")
        do {
            _ = try await run("truncated", .proofread)
            XCTFail("Expected truncated replacement to fail")
        } catch ServiceError.truncated {}
    }
}

@MainActor
final class RequestControllerTests: XCTestCase {
    func testDuplicateRequestsAreRejectedAndCompletionClearsBusyState() async {
        let controller = RequestController()
        var runs = 0
        var finishes = 0
        let finished = expectation(description: "request finished")
        XCTAssertTrue(controller.start(operation: { runs += 1 }, onFinish: {
            finishes += 1
            finished.fulfill()
        }))
        XCTAssertTrue(controller.isRunning)
        XCTAssertFalse(controller.start(operation: { runs += 1 }, onFinish: {}))
        await fulfillment(of: [finished], timeout: 1)
        XCTAssertFalse(controller.isRunning)
        XCTAssertEqual(runs, 1)
        XCTAssertEqual(finishes, 1)
    }

    func testCancelledCompletionCannotClearNewRequest() async {
        let controller = RequestController()
        let oldStarted = expectation(description: "old request started")
        let newStarted = expectation(description: "new request started")
        let oldReturned = expectation(description: "old request returned")
        let newFinished = expectation(description: "new request finished")
        var oldContinuation: CheckedContinuation<Void, Never>?
        var newContinuation: CheckedContinuation<Void, Never>?
        var oldFinishes = 0
        var cancellationObserved = false
        controller.start(operation: {
            await withCheckedContinuation { oldContinuation = $0; oldStarted.fulfill() }
            cancellationObserved = Task.isCancelled
            oldReturned.fulfill()
        }, onFinish: { oldFinishes += 1 })
        await fulfillment(of: [oldStarted], timeout: 1)
        controller.cancel()
        XCTAssertFalse(controller.isRunning)
        controller.start(operation: {
            await withCheckedContinuation { newContinuation = $0; newStarted.fulfill() }
        }, onFinish: { newFinished.fulfill() })
        await fulfillment(of: [newStarted], timeout: 1)
        oldContinuation?.resume()
        await fulfillment(of: [oldReturned], timeout: 1)
        XCTAssertTrue(cancellationObserved)
        XCTAssertTrue(controller.isRunning)
        XCTAssertEqual(oldFinishes, 0)
        newContinuation?.resume()
        await fulfillment(of: [newFinished], timeout: 1)
        XCTAssertFalse(controller.isRunning)
    }
}

final class CopyPasteTests: XCTestCase {
    func testDetectsEditorCopyWithoutASelection() {
        func blob(_ json: String) -> Data { Data([9, 0, 0]) + json.data(using: .utf16LittleEndian)! }
        XCTAssertTrue(ReplacementSafety.isEmptySelectionCopy(blob(#"{"version":1,"isFromEmptySelection":true,"mode":"swift"}"#)))
        XCTAssertFalse(ReplacementSafety.isEmptySelectionCopy(blob(#"{"version":1,"isFromEmptySelection":false}"#)))
        XCTAssertFalse(ReplacementSafety.isEmptySelectionCopy(nil))
    }

    @MainActor
    func testShortcutKeysFollowTheKeyboardLayout() throws {
        // kVK codes are US positions: Dvorak types C on the US "I" key and V on the US "." key.
        let expected: [(id: String, c: Int, v: Int)] = [
            ("US", kVK_ANSI_C, kVK_ANSI_V),
            ("Dvorak", kVK_ANSI_I, kVK_ANSI_Period),
            ("DVORAK-QWERTYCMD", kVK_ANSI_C, kVK_ANSI_V),
            ("Russian", kVK_ANSI_C, kVK_ANSI_V)
        ]
        for layout in expected {
            let filter = [kTISPropertyInputSourceID as String: "com.apple.keylayout." + layout.id] as CFDictionary
            let sources = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]
            let source = try XCTUnwrap(sources?.first, layout.id)
            XCTAssertEqual(KeyboardLayout.keyCode(for: "c", in: source).map(Int.init), layout.c, layout.id)
            XCTAssertEqual(KeyboardLayout.keyCode(for: "v", in: source).map(Int.init), layout.v, layout.id)
        }
    }
}

final class SettingsStoreTests: XCTestCase {
    func testAPIKeysAreSeparatePerProviderAndLegacyKeyMigratesToOpenAI() throws {
        // Throwaway identifiers and folder; never touches the app's real settings.
        let identifier = "com.artlands.retext.tests." + UUID().uuidString
        let support = FileManager.default.temporaryDirectory.appendingPathComponent(identifier)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        let store = SettingsStore(applicationSupport: support, identifier: identifier, formerIdentifier: identifier + ".former")
        defer {
            for provider in ModelProvider.allCases { try? store.save(apiKey: "", for: provider) }
            try? FileManager.default.removeItem(at: support)
        }
        let file = support.appendingPathComponent(identifier).appendingPathComponent("settings.json")
        try Data(#"{"settings.apiKey":"legacy","settings.provider":"custom"}"#.utf8).write(to: file)

        XCTAssertEqual(store.load().apiKey, "", "The OpenAI key must not load for a custom endpoint")
        XCTAssertEqual(store.apiKey(for: .openAI), "legacy")
        XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("legacy"))
        XCTAssertEqual(KeychainStore(service: identifier, account: "openai.apiKey").read(), "legacy")

        try store.save(apiKey: "custom-key", for: .custom)
        XCTAssertEqual(store.load().apiKey, "custom-key")
        XCTAssertEqual(store.apiKey(for: .local), "")
        try store.save(apiKey: "", for: .custom)
        XCTAssertEqual(store.apiKey(for: .custom), "")
        XCTAssertEqual(store.apiKey(for: .openAI), "legacy")
    }
}

extension SettingsStoreTests {
    func testSettingsAndKeysMoveFromFormerName() throws {
        let identifier = "com.artlands.retext.tests." + UUID().uuidString
        let former = identifier + ".former"
        let support = FileManager.default.temporaryDirectory.appendingPathComponent(identifier)
        let formerDirectory = support.appendingPathComponent(former)
        try FileManager.default.createDirectory(at: formerDirectory, withIntermediateDirectories: true)
        try Data(#"{"settings.provider":"custom","settings.model":"my-model"}"#.utf8)
            .write(to: formerDirectory.appendingPathComponent("settings.json"))
        let formerCustom = KeychainStore(service: former, account: "custom.apiKey")
        let formerOpenAI = KeychainStore(service: former, account: "openai.apiKey")
        try formerCustom.write("custom-key")
        try formerOpenAI.write("openai-key")
        func makeStore() -> SettingsStore {
            SettingsStore(applicationSupport: support, identifier: identifier, formerIdentifier: former)
        }
        defer {
            for provider in ModelProvider.allCases { try? makeStore().save(apiKey: "", for: provider) }
            try? FileManager.default.removeItem(at: support)
        }

        XCTAssertEqual(makeStore().load().model, "my-model")
        XCTAssertFalse(FileManager.default.fileExists(atPath: formerDirectory.path))
        XCTAssertEqual(makeStore().load().apiKey, "custom-key")
        XCTAssertNil(formerCustom.read())
        XCTAssertEqual(makeStore().load().apiKey, "custom-key")

        // Clearing a key that was never read must not let the old copy return.
        try makeStore().save(apiKey: "", for: .openAI)
        XCTAssertEqual(makeStore().apiKey(for: .openAI), "")

        // Same when macOS refused to delete the old entry, so it is still there.
        try formerCustom.write("custom-key")
        defer { try? formerCustom.delete() }
        try makeStore().save(apiKey: "", for: .custom)
        try formerCustom.write("custom-key")
        XCTAssertEqual(makeStore().apiKey(for: .custom), "")
    }
}

final class LaunchControllerTests: XCTestCase {
    func testLoginItemMovesFromFormerName() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let old = directory.appendingPathComponent(LaunchController.formerIdentifier + ".launch.plist")
        let controller = LaunchController(directory: directory, applicationURL: URL(fileURLWithPath: "/Applications/Retext.app"))
        for enabled in [true, false] {
            try Data().write(to: old)
            XCTAssertTrue(controller.isStartAtLogin())
            try controller.setStartAtLogin(enabled)
            XCTAssertFalse(FileManager.default.fileExists(atPath: old.path))
            XCTAssertEqual(controller.isStartAtLogin(), enabled)
        }
    }

    func testRegistrationUsesBundleAndCanBeRemoved() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let controller = LaunchController(directory: directory, applicationURL: URL(fileURLWithPath: "/Applications/Retext.app"))
        try controller.setStartAtLogin(true)
        XCTAssertTrue(controller.isStartAtLogin())
        let data = try Data(contentsOf: directory.appendingPathComponent("com.artlands.retext.launch.plist"))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(plist["ProgramArguments"] as? [String], ["/usr/bin/open", "-g", "-a", "/Applications/Retext.app", "--args", "--background"])
        try controller.setStartAtLogin(false)
        try controller.setStartAtLogin(false)
        XCTAssertFalse(controller.isStartAtLogin())
    }

    func testUnbundledExecutableIsNotRegistered() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let controller = LaunchController(directory: directory, applicationURL: URL(fileURLWithPath: "/tmp/Retext"))
        XCTAssertThrowsError(try controller.setStartAtLogin(true))
        XCTAssertFalse(controller.isStartAtLogin())
    }
}
