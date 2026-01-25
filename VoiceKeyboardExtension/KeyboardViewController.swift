import UIKit
import SwiftUI
import KeyboardKit

/// Log messages to App Group shared container for debugging
func logToAppGroup(_ message: String) {
    guard let containerURL = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: "group.com.codybontecou.voicekeyboard.shared"
    ) else { return }

    let logFileURL = containerURL.appendingPathComponent("keyboard_debug.log")
    let timestamp = ISO8601DateFormatter().string(from: Date())
    let logMessage = "[\(timestamp)] \(message)\n"

    if let data = logMessage.data(using: .utf8) {
        if FileManager.default.fileExists(atPath: logFileURL.path) {
            if let fileHandle = try? FileHandle(forWritingTo: logFileURL) {
                fileHandle.seekToEndOfFile()
                fileHandle.write(data)
                fileHandle.closeFile()
            }
        } else {
            try? data.write(to: logFileURL)
        }
    }
}

/// Keyboard app configuration
extension KeyboardApp {
    static var voiceKeyboard: KeyboardApp {
        .init(
            name: "Voice Keyboard",
            appGroupId: "group.com.codybontecou.voicekeyboard.shared",
            locales: [.english]
        )
    }
}

/// Main keyboard view controller using KeyboardKit
class KeyboardViewController: KeyboardInputViewController {

    // Voice recording state
    var isRecording = false
    private let audioRecorder = AudioRecorder()
    private let settingsManager = SettingsManager.shared
    private lazy var serviceFactory = TranscriptionServiceFactory(settingsManager: settingsManager)

    override func viewDidLoad() {
        super.viewDidLoad()

        logToAppGroup("KeyboardViewController viewDidLoad started - USING KeyboardKit")

        // Set up KeyboardKit
        setup(for: .voiceKeyboard) { result in
            logToAppGroup("KeyboardKit setup completed: \(result)")
        }

        logToAppGroup("KeyboardViewController viewDidLoad completed - KeyboardKit version")
    }

    override func viewWillSetupKeyboardView() {
        // Don't call super - we're providing a custom view
        setupKeyboardView { [weak self] controller in
            VoiceKeyboardView(
                controller: self,
                services: controller.services,
                state: controller.state
            )
        }
    }

    // MARK: - Voice Recording

    @MainActor
    func toggleRecording() async {
        if isRecording {
            await stopRecording()
        } else {
            await startRecording()
        }
    }

    @MainActor
    private func startRecording() async {
        logToAppGroup("Starting recording")
        isRecording = true

        do {
            _ = try await audioRecorder.startRecording()
            logToAppGroup("Audio recording started successfully")
        } catch {
            logToAppGroup("ERROR starting recording: \(error.localizedDescription)")
            isRecording = false
        }
    }

    @MainActor
    private func stopRecording() async {
        logToAppGroup("Stopping recording")
        isRecording = false

        guard let audioURL = audioRecorder.stopRecording() else {
            logToAppGroup("No audio recorded")
            return
        }

        do {
            logToAppGroup("Starting transcription")
            let service = serviceFactory.getService()
            let language = settingsManager.settings.selectedLanguage.rawValue
            let result = try await service.transcribe(audioURL: audioURL, language: language)

            logToAppGroup("Transcription completed: \(result.text)")

            // Insert transcribed text
            textDocumentProxy.insertText(result.text)

            // Clean up
            try? FileManager.default.removeItem(at: audioURL)
        } catch {
            logToAppGroup("ERROR during transcription: \(error.localizedDescription)")
        }
    }
}

// MARK: - Keyboard View

struct VoiceKeyboardView: View {
    weak var controller: KeyboardViewController?
    let services: Keyboard.Services
    let state: Keyboard.State

    var body: some View {
        VStack(spacing: 0) {
            // Standard KeyboardKit keyboard view
            KeyboardView(
                state: state,
                services: services,
                buttonContent: { $0.view },
                buttonView: { $0.view },
                collapsedView: { _ in EmptyView() },
                emojiKeyboard: { $0.view },
                toolbar: { _ in
                    // Custom toolbar with voice button
                    VoiceToolbarView(
                        isRecording: controller?.isRecording ?? false,
                        onRecordTap: {
                            Task {
                                await controller?.toggleRecording()
                            }
                        }
                    )
                }
            )
        }
    }
}

// MARK: - Voice UI Components

/// Toolbar view with voice recording button
struct VoiceToolbarView: View {
    let isRecording: Bool
    let onRecordTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Spacer()

            Button(action: onRecordTap) {
                Image(systemName: isRecording ? "stop.circle.fill" : "mic.circle.fill")
                    .font(.system(size: 28))
                    .foregroundColor(isRecording ? .red : .blue)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(height: 50)
        .background(Color(uiColor: .systemBackground))
    }
}
