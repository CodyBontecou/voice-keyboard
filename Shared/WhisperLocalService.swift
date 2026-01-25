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
            forSecurityApplicationGroupIdentifier: "group.com.codybontecou.voicekeyboard.shared"
        )?.appendingPathComponent("WhisperModels")
    }()

    init(settingsManager: SettingsManager) {
        self.settingsManager = settingsManager

        // Note: Model is NOT loaded during initialization to avoid memory issues
        // in keyboard extensions. Call loadModel() explicitly when needed.
    }

    var isAvailable: Bool {
        get async {
            // Only consider available if model is already loaded
            // Don't attempt to load model here to avoid exceeding keyboard extension memory limits
            return whisperKit != nil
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
                prewarm: false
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
        do {
            let whisperResults = try await whisper.transcribe(audioPath: audioURL.path, decodeOptions: options)

            guard let whisperResult = whisperResults.first else {
                throw TranscriptionError.transcriptionFailed("No transcription result")
            }

            // Extract text from segments
            let text = whisperResult.text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)

            return TranscriptionResult(
                text: text,
                language: whisperResult.language,
                duration: nil,
                confidence: nil,
                source: .local
            )
        } catch let error as TranscriptionError {
            throw error
        } catch {
            throw TranscriptionError.transcriptionFailed(error.localizedDescription)
        }
    }

    /// Check if the model is downloaded
    func isModelDownloaded() async -> Bool {
        guard let modelDir = modelDirectory else { return false }

        let modelSize = await MainActor.run {
            settingsManager.settings.localModelSize
        }

        // Check if model files exist
        let modelPath = modelDir.appendingPathComponent(modelSize.rawValue)
        return FileManager.default.fileExists(atPath: modelPath.path)
    }

    /// Get the model download progress (0-1)
    func getDownloadProgress() async -> Double? {
        // WhisperKit handles download internally
        // This would need to be implemented with WhisperKit's progress callback
        return nil
    }
}
