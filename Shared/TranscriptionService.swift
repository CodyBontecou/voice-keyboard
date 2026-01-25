import Foundation

/// Protocol for transcription services
protocol TranscriptionService: Sendable {
    /// Whether the service is available (e.g., has API key, model loaded)
    var isAvailable: Bool { get async }

    /// Transcribe audio data to text
    /// - Parameters:
    ///   - audioURL: URL to the audio file
    ///   - language: Language code for transcription (nil for auto-detect)
    /// - Returns: Transcription result
    func transcribe(audioURL: URL, language: String?) async throws -> TranscriptionResult
}

/// Factory for creating transcription services
@MainActor
final class TranscriptionServiceFactory {
    private let settingsManager: SettingsManager

    init(settingsManager: SettingsManager) {
        self.settingsManager = settingsManager
    }

    /// Get the appropriate transcription service based on settings
    func getService() -> any TranscriptionService {
        let settings = settingsManager.settings

        switch settings.transcriptionMode {
        case .cloudOnly:
            return WhisperAPIService(settingsManager: settingsManager)
        case .localOnly:
            return WhisperLocalService(settingsManager: settingsManager)
        case .auto:
            return AutoTranscriptionService(settingsManager: settingsManager)
        }
    }
}

/// Service that automatically chooses between cloud and local transcription
actor AutoTranscriptionService: TranscriptionService {
    private let cloudService: WhisperAPIService
    private let localService: WhisperLocalService

    init(settingsManager: SettingsManager) {
        self.cloudService = WhisperAPIService(settingsManager: settingsManager)
        self.localService = WhisperLocalService(settingsManager: settingsManager)
    }

    var isAvailable: Bool {
        get async {
            // Available if either service is available
            let cloudAvailable = await cloudService.isAvailable
            let localAvailable = await localService.isAvailable
            return cloudAvailable || localAvailable
        }
    }

    func transcribe(audioURL: URL, language: String?) async throws -> TranscriptionResult {
        // Try cloud first if available
        if await cloudService.isAvailable {
            do {
                return try await cloudService.transcribe(audioURL: audioURL, language: language)
            } catch {
                // Fall through to local on network errors
                if case TranscriptionError.networkError = error {
                    // Continue to local fallback
                } else {
                    throw error
                }
            }
        }

        // Fall back to local
        if await localService.isAvailable {
            return try await localService.transcribe(audioURL: audioURL, language: language)
        }

        throw TranscriptionError.modelNotLoaded
    }
}
