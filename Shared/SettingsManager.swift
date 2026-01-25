import Foundation
import Security

/// Manages settings shared between main app and keyboard extension via App Groups
@MainActor
final class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    private let suiteName = "group.com.codybontecou.voicekeyboard.shared"
    private let settingsKey = "voiceKeyboardSettings"
    private let apiKeyService = "com.codybontecou.voicekeyboard.openai-api-key"

    // Keychain access group with Team ID prefix
    private let keychainAccessGroup = "67KC823C9A.com.codybontecou.voicekeyboard.shared"

    private var userDefaults: UserDefaults?

    @Published private(set) var settings: VoiceKeyboardSettings

    private init() {
        self.userDefaults = UserDefaults(suiteName: suiteName)
        self.settings = Self.loadSettings(from: userDefaults, key: settingsKey)
    }

    private static func loadSettings(from defaults: UserDefaults?, key: String) -> VoiceKeyboardSettings {
        guard let defaults = defaults,
              let data = defaults.data(forKey: key),
              let settings = try? JSONDecoder().decode(VoiceKeyboardSettings.self, from: data) else {
            return .default
        }
        return settings
    }

    /// Save settings to shared UserDefaults
    func saveSettings(_ newSettings: VoiceKeyboardSettings) {
        settings = newSettings
        guard let data = try? JSONEncoder().encode(newSettings) else { return }
        userDefaults?.set(data, forKey: settingsKey)
    }

    /// Update a single setting
    func update<T>(_ keyPath: WritableKeyPath<VoiceKeyboardSettings, T>, to value: T) {
        var newSettings = settings
        newSettings[keyPath: keyPath] = value
        saveSettings(newSettings)
    }

    /// Reload settings from storage (useful after app group updates)
    func reloadSettings() {
        settings = Self.loadSettings(from: userDefaults, key: settingsKey)
    }

    // MARK: - API Key Management (Keychain)

    /// Store OpenAI API key securely in Keychain
    func setAPIKey(_ apiKey: String) throws {
        let data = Data(apiKey.utf8)

        // Delete existing key first
        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: apiKeyService,
            kSecAttrAccessGroup as String: keychainAccessGroup
        ]
        SecItemDelete(deleteQuery as CFDictionary)

        // Add new key
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: apiKeyService,
            kSecAttrAccessGroup as String: keychainAccessGroup,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let status = SecItemAdd(addQuery as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.saveFailed(status)
        }
    }

    /// Retrieve OpenAI API key from Keychain
    func getAPIKey() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: apiKeyService,
            kSecAttrAccessGroup as String: keychainAccessGroup,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess,
              let data = result as? Data,
              let apiKey = String(data: data, encoding: .utf8) else {
            return nil
        }

        return apiKey
    }

    /// Delete OpenAI API key from Keychain
    func deleteAPIKey() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: apiKeyService,
            kSecAttrAccessGroup as String: keychainAccessGroup
        ]
        SecItemDelete(query as CFDictionary)
    }

    /// Check if API key is configured
    var hasAPIKey: Bool {
        getAPIKey() != nil
    }
}

enum KeychainError: LocalizedError {
    case saveFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .saveFailed(let status):
            return "Failed to save to Keychain (status: \(status))"
        }
    }
}
