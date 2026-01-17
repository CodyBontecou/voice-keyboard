import UIKit
import SwiftUI

/// Main keyboard view controller that hosts the SwiftUI keyboard interface
class KeyboardViewController: UIInputViewController {

    private var hostingController: UIHostingController<KeyboardView>?
    private let keyboardViewModel = KeyboardViewModel()

    override func viewDidLoad() {
        super.viewDidLoad()

        // Pass the text document proxy to the view model
        keyboardViewModel.setTextDocumentProxy(textDocumentProxy)

        // Create and configure the SwiftUI hosting controller
        let keyboardView = KeyboardView(viewModel: keyboardViewModel)
        let hostingController = UIHostingController(rootView: keyboardView)
        self.hostingController = hostingController

        // Add as child view controller
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)

        // Configure constraints
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.topAnchor.constraint(equalTo: view.topAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        // Set background color
        hostingController.view.backgroundColor = .clear
        view.backgroundColor = UIColor.systemBackground
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        keyboardViewModel.setTextDocumentProxy(textDocumentProxy)
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        keyboardViewModel.setTextDocumentProxy(textDocumentProxy)
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()

        // Update keyboard height based on content
        let targetHeight: CGFloat = 280
        if let constraint = view.constraints.first(where: { $0.firstAttribute == .height }) {
            constraint.constant = targetHeight
        } else {
            view.heightAnchor.constraint(equalToConstant: targetHeight).isActive = true
        }
    }
}

/// View model that bridges the keyboard controller with SwiftUI views
@MainActor
class KeyboardViewModel: ObservableObject {
    @Published var lastTranscription: String = ""
    @Published var errorMessage: String?

    private weak var textDocumentProxy: UITextDocumentProxy?
    private let audioRecorder = AudioRecorder()
    private let settingsManager = SettingsManager.shared
    private lazy var serviceFactory = TranscriptionServiceFactory(settingsManager: settingsManager)

    var recorder: AudioRecorder { audioRecorder }
    var settings: SettingsManager { settingsManager }

    func setTextDocumentProxy(_ proxy: UITextDocumentProxy?) {
        self.textDocumentProxy = proxy
    }

    /// Start voice recording
    func startRecording() async {
        errorMessage = nil
        do {
            _ = try await audioRecorder.startRecording()
        } catch {
            errorMessage = error.localizedDescription
            audioRecorder.setError(error.localizedDescription)
        }
    }

    /// Stop recording and transcribe
    func stopRecordingAndTranscribe() async {
        guard let audioURL = audioRecorder.stopRecording() else {
            audioRecorder.finishProcessing()
            return
        }

        do {
            let service = serviceFactory.getService()
            let language = settingsManager.settings.selectedLanguage.rawValue
            let result = try await service.transcribe(audioURL: audioURL, language: language)

            // Process the transcribed text
            let processedText = processTranscription(result.text)

            // Insert text into the current input field
            insertText(processedText)

            lastTranscription = processedText

            // Clean up audio file
            try? FileManager.default.removeItem(at: audioURL)

        } catch {
            errorMessage = error.localizedDescription
        }

        audioRecorder.finishProcessing()
    }

    /// Cancel the current recording
    func cancelRecording() {
        audioRecorder.cancelRecording()
    }

    /// Insert text at the cursor position
    func insertText(_ text: String) {
        textDocumentProxy?.insertText(text)
    }

    /// Delete backward
    func deleteBackward() {
        textDocumentProxy?.deleteBackward()
    }

    /// Insert a space
    func insertSpace() {
        textDocumentProxy?.insertText(" ")
    }

    /// Insert a newline
    func insertNewline() {
        textDocumentProxy?.insertText("\n")
    }

    /// Switch to the next keyboard
    func switchKeyboard() {
        // This is handled by UIInputViewController
    }

    /// Process transcription for formatting commands
    private func processTranscription(_ text: String) -> String {
        var processed = text

        // Handle voice commands
        let commands: [(pattern: String, replacement: String)] = [
            ("new line", "\n"),
            ("newline", "\n"),
            ("new paragraph", "\n\n"),
            ("period", "."),
            ("comma", ","),
            ("question mark", "?"),
            ("exclamation mark", "!"),
            ("exclamation point", "!"),
        ]

        for command in commands {
            processed = processed.replacingOccurrences(
                of: command.pattern,
                with: command.replacement,
                options: .caseInsensitive
            )
        }

        // Smart capitalization after periods
        if settingsManager.settings.smartCapitalization {
            processed = smartCapitalize(processed)
        }

        return processed
    }

    /// Apply smart capitalization after sentence-ending punctuation
    private func smartCapitalize(_ text: String) -> String {
        var result = ""
        var capitalizeNext = false

        // Check if we should capitalize the first letter based on context
        if let beforeCursor = textDocumentProxy?.documentContextBeforeInput {
            let trimmed = beforeCursor.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasSuffix(".") || trimmed.hasSuffix("!") || trimmed.hasSuffix("?") || trimmed.hasSuffix("\n") {
                capitalizeNext = true
            }
        } else {
            capitalizeNext = true
        }

        for char in text {
            if capitalizeNext && char.isLetter {
                result.append(char.uppercased())
                capitalizeNext = false
            } else {
                result.append(char)
            }

            if char == "." || char == "!" || char == "?" || char == "\n" {
                capitalizeNext = true
            }
        }

        return result
    }
}
