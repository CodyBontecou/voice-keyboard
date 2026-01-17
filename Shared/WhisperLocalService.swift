import Foundation
import WhisperKit

/// On-device transcription service using WhisperKit
actor WhisperLocalService: TranscriptionService {
    private let settingsManager: SettingsManager
    private var whisperKit: WhisperKit?
    private var isLoading = false
    private var loadError: Error?

    /// Shared container for model storage
    private let modelDirectory: URL? = {
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.voicekeyboard.shared"
        )?.appendingPathComponent("WhisperModels")
    }()

    init(settingsManager: SettingsManager) {
        self.settingsManager = settingsManager
    }

    var isAvailable: Bool {
        get async {
            // Check if model is loaded or can be loaded
            if whisperKit != nil {
                return true
            }
            // Try to load model if not already loading
            if !isLoading && loadError == nil {
                do {
                    try await loadModel()
                    return true
                } catch {
                    return false
                }
            }
            return false
        }
    }

    /// Load the Whisper model
    func loadModel() async throws {
        guard whisperKit == nil && !isLoading else { return }

        isLoading = true
        defer { isLoading = false }

        let modelSize = await MainActor.run {
            settingsManager.settings.localModelSize
        }

        do {
            // Create model directory if needed
            if let modelDir = modelDirectory {
                try? FileManager.default.createDirectory(
                    at: modelDir,
                    withIntermediateDirectories: true
                )
            }

            // Initialize WhisperKit with the selected model
            let config = WhisperKitConfig(
                model: modelSize.rawValue,
                downloadBase: modelDirectory,
                verbose: false,
                prewarm: true
            )

            whisperKit = try await WhisperKit(config)
            loadError = nil
        } catch {
            loadError = error
            throw TranscriptionError.modelNotLoaded
        }
    }

    /// Unload the model to free memory
    func unloadModel() {
        whisperKit = nil
    }

    func transcribe(audioURL: URL, language: String?) async throws -> TranscriptionResult {
        // Ensure model is loaded
        if whisperKit == nil {
            try await loadModel()
        }

        guard let whisper = whisperKit else {
            throw TranscriptionError.modelNotLoaded
        }

        // Configure transcription options
        var options = DecodingOptions()

        if let language = language, language != "auto" {
            options.language = language
        }

        // Transcribe
        let results: [TranscriptionResult_WhisperKit]
        do {
            results = try await whisper.transcribe(audioPath: audioURL.path, decodeOptions: options)
        } catch {
            throw TranscriptionError.transcriptionFailed(error.localizedDescription)
        }

        guard let result = results.first else {
            throw TranscriptionError.transcriptionFailed("No transcription result")
        }

        // Extract text from segments
        let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)

        return TranscriptionResult(
            text: text,
            language: result.language,
            duration: nil,
            confidence: nil,
            source: .local
        )
    }

    /// Check if the model is downloaded
    func isModelDownloaded() -> Bool {
        guard let modelDir = modelDirectory else { return false }

        let modelSize = Task { @MainActor in
            settingsManager.settings.localModelSize
        }

        // Check if model files exist
        let modelPath = modelDir.appendingPathComponent(modelSize.description)
        return FileManager.default.fileExists(atPath: modelPath.path)
    }

    /// Get the model download progress (0-1)
    func getDownloadProgress() async -> Double? {
        // WhisperKit handles download internally
        // This would need to be implemented with WhisperKit's progress callback
        return nil
    }
}

// Type alias to avoid conflict with our TranscriptionResult
typealias TranscriptionResult_WhisperKit = WhisperKit.TranscriptionResult
