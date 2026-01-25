import Foundation

/// User settings for the voice keyboard
struct VoiceKeyboardSettings: Codable {
    /// Transcription mode preference
    var transcriptionMode: TranscriptionMode

    /// Selected language for transcription
    var selectedLanguage: TranscriptionLanguage

    /// Whether to enable auto-punctuation
    var autoPunctuation: Bool

    /// Whether to enable smart capitalization
    var smartCapitalization: Bool

    /// WhisperKit model size for local transcription
    var localModelSize: WhisperModelSize

    /// Default settings
    static let `default` = VoiceKeyboardSettings(
        transcriptionMode: .cloudOnly,
        selectedLanguage: .english,
        autoPunctuation: true,
        smartCapitalization: true,
        localModelSize: .base
    )
}

/// How to perform transcription
enum TranscriptionMode: String, Codable, CaseIterable {
    case cloudOnly = "Cloud Only"
    case localOnly = "On-Device Only"
    case auto = "Auto (Cloud with Local Fallback)"

    var description: String {
        switch self {
        case .cloudOnly:
            return "Uses OpenAI Whisper API. Requires internet."
        case .localOnly:
            return "Uses on-device model. Works offline."
        case .auto:
            return "Tries cloud first, falls back to local if unavailable."
        }
    }
}

/// Supported languages for transcription
enum TranscriptionLanguage: String, Codable, CaseIterable, Identifiable {
    case english = "en"
    case spanish = "es"
    case french = "fr"
    case german = "de"
    case italian = "it"
    case portuguese = "pt"
    case dutch = "nl"
    case russian = "ru"
    case chinese = "zh"
    case japanese = "ja"
    case korean = "ko"
    case arabic = "ar"
    case hindi = "hi"
    case auto = "auto"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .english: return "English"
        case .spanish: return "Spanish"
        case .french: return "French"
        case .german: return "German"
        case .italian: return "Italian"
        case .portuguese: return "Portuguese"
        case .dutch: return "Dutch"
        case .russian: return "Russian"
        case .chinese: return "Chinese"
        case .japanese: return "Japanese"
        case .korean: return "Korean"
        case .arabic: return "Arabic"
        case .hindi: return "Hindi"
        case .auto: return "Auto-detect"
        }
    }

    var flag: String {
        switch self {
        case .english: return "🇺🇸"
        case .spanish: return "🇪🇸"
        case .french: return "🇫🇷"
        case .german: return "🇩🇪"
        case .italian: return "🇮🇹"
        case .portuguese: return "🇵🇹"
        case .dutch: return "🇳🇱"
        case .russian: return "🇷🇺"
        case .chinese: return "🇨🇳"
        case .japanese: return "🇯🇵"
        case .korean: return "🇰🇷"
        case .arabic: return "🇸🇦"
        case .hindi: return "🇮🇳"
        case .auto: return "🌐"
        }
    }
}

/// WhisperKit model sizes
enum WhisperModelSize: String, Codable, CaseIterable {
    case tiny = "openai_whisper-tiny"
    case base = "openai_whisper-base"
    case small = "openai_whisper-small"

    var displayName: String {
        switch self {
        case .tiny: return "Tiny (~40MB)"
        case .base: return "Base (~75MB)"
        case .small: return "Small (~250MB)"
        }
    }

    var description: String {
        switch self {
        case .tiny: return "Fastest, lower accuracy"
        case .base: return "Balanced speed and accuracy"
        case .small: return "Best accuracy, slower"
        }
    }
}
