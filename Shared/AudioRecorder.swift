import AVFoundation
import Foundation

/// Recording state
enum RecordingState: Equatable {
    case idle
    case recording
    case processing
    case error(String)

    var isRecording: Bool {
        if case .recording = self { return true }
        return false
    }
}

/// Handles audio recording for voice transcription
@MainActor
final class AudioRecorder: NSObject, ObservableObject {
    @Published private(set) var state: RecordingState = .idle
    @Published private(set) var audioLevel: Float = 0

    private var audioRecorder: AVAudioRecorder?
    private var levelTimer: Timer?
    private var recordingURL: URL?

    private let fileManager = FileManager.default

    /// Check and request microphone permission
    func requestPermission() async -> Bool {
        let status = AVAudioSession.sharedInstance().recordPermission

        switch status {
        case .granted:
            return true
        case .denied:
            return false
        case .undetermined:
            return await withCheckedContinuation { continuation in
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        @unknown default:
            return false
        }
    }

    /// Check if microphone permission is granted
    var hasPermission: Bool {
        AVAudioSession.sharedInstance().recordPermission == .granted
    }

    /// Start recording audio
    func startRecording() async throws -> URL {
        if !hasPermission {
            let granted = await requestPermission()
            guard granted else {
                state = .error("Microphone access denied")
                throw RecordingError.permissionDenied
            }
        }

        // Configure audio session
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try session.setActive(true)

        // Create recording URL in temp directory
        let tempDir = fileManager.temporaryDirectory
        let filename = "voice_recording_\(Date().timeIntervalSince1970).m4a"
        let url = tempDir.appendingPathComponent(filename)
        recordingURL = url

        // Recording settings optimized for Whisper
        // Whisper works best with 16kHz mono audio
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        audioRecorder = try AVAudioRecorder(url: url, settings: settings)
        audioRecorder?.isMeteringEnabled = true
        audioRecorder?.delegate = self

        guard audioRecorder?.record() == true else {
            throw RecordingError.recordingFailed
        }

        state = .recording
        startLevelMonitoring()

        return url
    }

    /// Stop recording and return the audio file URL
    func stopRecording() -> URL? {
        stopLevelMonitoring()
        audioRecorder?.stop()

        let url = recordingURL
        audioRecorder = nil

        state = .processing
        return url
    }

    /// Cancel recording without saving
    func cancelRecording() {
        stopLevelMonitoring()
        audioRecorder?.stop()

        if let url = recordingURL {
            try? fileManager.removeItem(at: url)
        }

        audioRecorder = nil
        recordingURL = nil
        state = .idle
    }

    /// Set state to idle after processing is complete
    func finishProcessing() {
        state = .idle
    }

    /// Set error state
    func setError(_ message: String) {
        state = .error(message)
    }

    /// Clean up old recording files
    func cleanupRecordings() {
        if let url = recordingURL {
            try? fileManager.removeItem(at: url)
            recordingURL = nil
        }
    }

    // MARK: - Audio Level Monitoring

    private func startLevelMonitoring() {
        levelTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateAudioLevel()
            }
        }
    }

    private func stopLevelMonitoring() {
        levelTimer?.invalidate()
        levelTimer = nil
        audioLevel = 0
    }

    private func updateAudioLevel() {
        guard let recorder = audioRecorder, recorder.isRecording else {
            audioLevel = 0
            return
        }

        recorder.updateMeters()
        let level = recorder.averagePower(forChannel: 0)

        // Convert dB to linear scale (0-1)
        // -160 dB is silence, 0 dB is max
        let minDb: Float = -60
        let normalizedLevel = max(0, (level - minDb) / (-minDb))
        audioLevel = normalizedLevel
    }
}

// MARK: - AVAudioRecorderDelegate

extension AudioRecorder: AVAudioRecorderDelegate {
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in
            if !flag {
                state = .error("Recording finished unexpectedly")
            }
        }
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        Task { @MainActor in
            state = .error(error?.localizedDescription ?? "Encoding error")
        }
    }
}

// MARK: - Errors

enum RecordingError: LocalizedError {
    case permissionDenied
    case recordingFailed
    case noRecording

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Microphone permission denied. Please enable in Settings."
        case .recordingFailed:
            return "Failed to start recording"
        case .noRecording:
            return "No recording available"
        }
    }
}
