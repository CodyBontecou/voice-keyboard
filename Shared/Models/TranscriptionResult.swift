import Foundation

/// Result from a transcription operation
struct TranscriptionResult: Sendable {
    /// The transcribed text
    let text: String

    /// Language detected or used for transcription
    let language: String?

    /// Duration of the audio in seconds
    let duration: TimeInterval?

    /// Confidence score (0-1) if available
    let confidence: Double?

    /// Source of the transcription
    let source: TranscriptionSource

    enum TranscriptionSource: String, Sendable {
        case openAI = "OpenAI Whisper API"
        case local = "On-Device (WhisperKit)"
    }
}

/// Errors that can occur during transcription
enum TranscriptionError: LocalizedError {
    case noAudioData
    case networkError(Error)
    case apiKeyMissing
    case apiError(String)
    case modelNotLoaded
    case transcriptionFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .noAudioData:
            return "No audio data to transcribe"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .apiKeyMissing:
            return "OpenAI API key not configured"
        case .apiError(let message):
            return "API error: \(message)"
        case .modelNotLoaded:
            return "Transcription model not loaded"
        case .transcriptionFailed(let reason):
            return "Transcription failed: \(reason)"
        case .cancelled:
            return "Transcription was cancelled"
        }
    }
}
