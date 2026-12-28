import Foundation

struct AppSettings {
    var provider: ModelProvider
    var baseURL: String
    var model: String
    var instruction: String
    var primaryTranslationLanguage: TranslationLanguage
    var secondaryTranslationLanguage: TranslationLanguage
    var apiKey: String
    var startAtLogin: Bool
}

enum TranslationLanguage: String, CaseIterable, Identifiable {
    case english
    case chinese
    case spanish
    case french
    case german
    case japanese
    case korean
    case portuguese
    case italian
    case russian
    case arabic
    case hindi

    var id: String { rawValue }

    var displayName: String {
        rawValue.capitalized
    }
}

enum ModelProvider: String, CaseIterable, Identifiable {
    case openAI
    case custom
    case local

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .openAI: return "OpenAI (default)"
        case .custom: return "Custom endpoint"
        case .local: return "Local (Ollama/LM Studio)"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .openAI: return "https://api.openai.com/v1"
        case .custom: return "https://api.example.com/v1"
        case .local: return "http://localhost:11434/v1"
        }
    }
}

struct SettingsStore {
    private enum Keys {
        static let provider = "settings.provider"
        static let baseURL = "settings.baseURL"
        static let model = "settings.model"
        static let instruction = "settings.instruction"
        static let primaryTranslationLanguage = "settings.translation.primaryLanguage"
        static let secondaryTranslationLanguage = "settings.translation.secondaryLanguage"
        static let apiKey = "settings.apiKey"
        static let startAtLogin = "settings.startAtLogin"
        static func formerKeyRetired(_ provider: ModelProvider) -> String {
            "settings.formerKeyRetired.\(provider.rawValue)"
        }
    }

    private let settingsFile: URL
    private let keychainService: String
    private let formerKeychainService: String

    init(
        applicationSupport: URL = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!,
        identifier: String = "com.artlands.retext",
        formerIdentifier: String = LaunchController.formerIdentifier
    ) {
        keychainService = identifier
        formerKeychainService = formerIdentifier
        let dir = applicationSupport.appendingPathComponent(identifier, isDirectory: true)
        // Carry settings over from the app's former name; fails harmlessly if already moved.
        try? FileManager.default.moveItem(
            at: applicationSupport.appendingPathComponent(formerIdentifier, isDirectory: true), to: dir
        )
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.settingsFile = dir.appendingPathComponent("settings.json")
    }

    private func loadDict() -> [String: String]? {
        guard FileManager.default.fileExists(atPath: settingsFile.path) else { return nil }
        let data = try? Data(contentsOf: settingsFile)
        guard let data else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: String]
    }

    func load() -> AppSettings {
        let dict = loadDict()
        let providerRaw = dict?[Keys.provider] ?? ModelProvider.openAI.rawValue
        let provider = ModelProvider(rawValue: providerRaw) ?? .openAI
        let baseURL = dict?[Keys.baseURL] ?? provider.defaultBaseURL
        let model = dict?[Keys.model] ?? "gpt-5-nano"
        let instruction = dict?[Keys.instruction] ??
        "Rewrite the text with clearer grammar and tone while preserving the author's intent. Return only the revised text."
        let primaryTranslationLanguage = TranslationLanguage(
            rawValue: dict?[Keys.primaryTranslationLanguage] ?? ""
        ) ?? .english
        let secondaryTranslationLanguage = TranslationLanguage(
            rawValue: dict?[Keys.secondaryTranslationLanguage] ?? ""
        ) ?? .chinese
        let apiKey = apiKey(for: provider)
        let startAtLogin = dict?[Keys.startAtLogin] == "true"
        return AppSettings(
            provider: provider,
            baseURL: baseURL,
            model: model,
            instruction: instruction,
            primaryTranslationLanguage: primaryTranslationLanguage,
            secondaryTranslationLanguage: secondaryTranslationLanguage,
            apiKey: apiKey,
            startAtLogin: startAtLogin
        )
    }

    /// Each provider has its own key, so one provider's key is never sent to another's endpoint.
    func apiKey(for provider: ModelProvider) -> String {
        migrateLegacyAPIKey()
        let saved = storedKey(for: provider)
        if saved.isEmpty, provider == .openAI {
            // Still present only if the Keychain migration failed.
            return loadDict()?[Keys.apiKey] ?? ""
        }
        return saved
    }

    /// Reads the Keychain, moving over a key saved under the app's former name if needed.
    private func storedKey(for provider: ModelProvider) -> String {
        let keychain = keychain(for: provider)
        if let saved = keychain.read(), !saved.isEmpty { return saved }
        guard loadDict()?[Keys.formerKeyRetired(provider)] == nil else { return "" }
        let former = self.keychain(for: provider, service: formerKeychainService)
        guard let key = former.read(), !key.isEmpty else { return "" }
        if (try? keychain.write(key)) != nil { retireFormerKey(for: provider) }
        return key
    }

    /// macOS can refuse to delete an entry created by a differently signed build, so also record
    /// that the former key is finished with; otherwise a cleared key would come back.
    private func retireFormerKey(for provider: ModelProvider) {
        try? keychain(for: provider, service: formerKeychainService).delete()
        var dict = loadDict() ?? [:]
        dict[Keys.formerKeyRetired(provider)] = "true"
        save(dict)
    }

    private func keychain(for provider: ModelProvider, service: String? = nil) -> KeychainStore {
        // "openai.apiKey" predates per-provider keys; keep it so existing keys still load.
        let account = provider == .openAI ? "openai.apiKey" : "\(provider.rawValue).apiKey"
        return KeychainStore(service: service ?? keychainService, account: account)
    }

    /// Moves a legacy plaintext key from settings.json into the Keychain, then scrubs it from disk.
    private func migrateLegacyAPIKey() {
        guard let legacy = loadDict()?[Keys.apiKey] else { return }
        if !legacy.isEmpty, storedKey(for: .openAI).isEmpty {
            guard (try? keychain(for: .openAI).write(legacy)) != nil else { return }
        }
        scrubLegacyAPIKey()
    }

    private func scrubLegacyAPIKey() {
        guard var dict = loadDict() else { return }
        if dict.removeValue(forKey: Keys.apiKey) != nil {
            save(dict)
        }
    }

    func save(provider: ModelProvider) {
        var dict = loadDict() ?? [:]
        dict[Keys.provider] = provider.rawValue
        save(dict)
    }

    func save(baseURL: String) {
        var dict = loadDict() ?? [:]
        dict[Keys.baseURL] = baseURL
        save(dict)
    }

    func save(model: String) {
        var dict = loadDict() ?? [:]
        dict[Keys.model] = model
        save(dict)
    }

    func save(instruction: String) {
        var dict = loadDict() ?? [:]
        dict[Keys.instruction] = instruction
        save(dict)
    }

    func save(primaryTranslationLanguage: TranslationLanguage) {
        var dict = loadDict() ?? [:]
        dict[Keys.primaryTranslationLanguage] = primaryTranslationLanguage.rawValue
        save(dict)
    }

    func save(secondaryTranslationLanguage: TranslationLanguage) {
        var dict = loadDict() ?? [:]
        dict[Keys.secondaryTranslationLanguage] = secondaryTranslationLanguage.rawValue
        save(dict)
    }

    func save(apiKey: String, for provider: ModelProvider) throws {
        let keychain = keychain(for: provider)
        if apiKey.isEmpty {
            try keychain.delete()
        } else {
            try keychain.write(apiKey)
        }
        retireFormerKey(for: provider)
        if provider == .openAI { scrubLegacyAPIKey() }
    }

    func save(startAtLogin: Bool) {
        var dict = loadDict() ?? [:]
        dict[Keys.startAtLogin] = startAtLogin ? "true" : "false"
        save(dict)
    }

    private func save(_ dict: [String: String]) {
        let data = try? JSONSerialization.data(withJSONObject: dict)
        try? data?.write(to: settingsFile, options: .atomic)
    }
}
