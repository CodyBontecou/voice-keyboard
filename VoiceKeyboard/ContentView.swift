import SwiftUI
import AVFoundation

struct ContentView: View {
    @StateObject private var settingsManager = SettingsManager.shared
    @State private var microphonePermissionGranted = false
    @State private var showingPermissionAlert = false

    var body: some View {
        NavigationStack {
            List {
                // Setup Section
                Section {
                    keyboardSetupRow
                    microphonePermissionRow
                } header: {
                    Text("Setup")
                } footer: {
                    Text("Enable the keyboard in Settings and grant microphone access to use voice input.")
                }

                // API Configuration
                Section("API Configuration") {
                    NavigationLink {
                        APIKeySettingsView(settingsManager: settingsManager)
                    } label: {
                        HStack {
                            Label("OpenAI API Key", systemImage: "key")
                            Spacer()
                            if settingsManager.hasAPIKey {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                            } else {
                                Text("Not Set")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }

                // Transcription Settings
                Section("Transcription") {
                    NavigationLink {
                        TranscriptionModeView(settingsManager: settingsManager)
                    } label: {
                        HStack {
                            Label("Mode", systemImage: "waveform")
                            Spacer()
                            Text(settingsManager.settings.transcriptionMode.rawValue)
                                .foregroundColor(.secondary)
                        }
                    }

                    NavigationLink {
                        LanguageSettingsView(settingsManager: settingsManager)
                    } label: {
                        HStack {
                            Label("Language", systemImage: "globe")
                            Spacer()
                            Text("\(settingsManager.settings.selectedLanguage.flag) \(settingsManager.settings.selectedLanguage.displayName)")
                                .foregroundColor(.secondary)
                        }
                    }

                    NavigationLink {
                        ModelSettingsView(settingsManager: settingsManager)
                    } label: {
                        HStack {
                            Label("Local Model", systemImage: "cpu")
                            Spacer()
                            Text(settingsManager.settings.localModelSize.displayName)
                                .foregroundColor(.secondary)
                        }
                    }
                }

                // Formatting Options
                Section("Formatting") {
                    Toggle(isOn: Binding(
                        get: { settingsManager.settings.autoPunctuation },
                        set: { settingsManager.update(\.autoPunctuation, to: $0) }
                    )) {
                        Label("Auto-Punctuation", systemImage: "textformat")
                    }

                    Toggle(isOn: Binding(
                        get: { settingsManager.settings.smartCapitalization },
                        set: { settingsManager.update(\.smartCapitalization, to: $0) }
                    )) {
                        Label("Smart Capitalization", systemImage: "textformat.abc")
                    }
                }

                // About
                Section("About") {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.0.0")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Voice Keyboard")
            .onAppear {
                checkMicrophonePermission()
            }
        }
    }

    // MARK: - Setup Rows

    private var keyboardSetupRow: some View {
        Button {
            openKeyboardSettings()
        } label: {
            HStack {
                Label("Enable Keyboard", systemImage: "keyboard")
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.secondary)
            }
        }
    }

    private var microphonePermissionRow: some View {
        HStack {
            Label("Microphone Access", systemImage: "mic")
            Spacer()
            if microphonePermissionGranted {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
            } else {
                Button("Grant") {
                    requestMicrophonePermission()
                }
            }
        }
    }

    // MARK: - Helpers

    private func openKeyboardSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    private func checkMicrophonePermission() {
        microphonePermissionGranted = AVAudioSession.sharedInstance().recordPermission == .granted
    }

    private func requestMicrophonePermission() {
        AVAudioSession.sharedInstance().requestRecordPermission { granted in
            DispatchQueue.main.async {
                microphonePermissionGranted = granted
                if !granted {
                    showingPermissionAlert = true
                }
            }
        }
    }
}

// MARK: - API Key Settings

struct APIKeySettingsView: View {
    @ObservedObject var settingsManager: SettingsManager
    @State private var apiKey = ""
    @State private var showingKey = false
    @State private var saveError: String?

    var body: some View {
        Form {
            Section {
                HStack {
                    if showingKey {
                        TextField("API Key", text: $apiKey)
                            .textContentType(.password)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                    } else {
                        SecureField("API Key", text: $apiKey)
                    }

                    Button {
                        showingKey.toggle()
                    } label: {
                        Image(systemName: showingKey ? "eye.slash" : "eye")
                    }
                }
            } header: {
                Text("OpenAI API Key")
            } footer: {
                Text("Get your API key from platform.openai.com. The key is stored securely in the Keychain.")
            }

            if let error = saveError {
                Section {
                    Text(error)
                        .foregroundColor(.red)
                }
            }

            Section {
                Button("Save API Key") {
                    saveAPIKey()
                }
                .disabled(apiKey.isEmpty)

                if settingsManager.hasAPIKey {
                    Button("Delete API Key", role: .destructive) {
                        settingsManager.deleteAPIKey()
                        apiKey = ""
                    }
                }
            }
        }
        .navigationTitle("API Key")
        .onAppear {
            if let existingKey = settingsManager.getAPIKey() {
                apiKey = existingKey
            }
        }
    }

    private func saveAPIKey() {
        do {
            try settingsManager.setAPIKey(apiKey)
            saveError = nil
        } catch {
            saveError = error.localizedDescription
        }
    }
}

// MARK: - Transcription Mode

struct TranscriptionModeView: View {
    @ObservedObject var settingsManager: SettingsManager

    var body: some View {
        List(TranscriptionMode.allCases, id: \.rawValue) { mode in
            Button {
                settingsManager.update(\.transcriptionMode, to: mode)
            } label: {
                HStack {
                    VStack(alignment: .leading) {
                        Text(mode.rawValue)
                            .foregroundColor(.primary)
                        Text(mode.description)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    if settingsManager.settings.transcriptionMode == mode {
                        Image(systemName: "checkmark")
                            .foregroundColor(.blue)
                    }
                }
            }
        }
        .navigationTitle("Transcription Mode")
    }
}

// MARK: - Language Settings

struct LanguageSettingsView: View {
    @ObservedObject var settingsManager: SettingsManager

    var body: some View {
        List(TranscriptionLanguage.allCases) { language in
            Button {
                settingsManager.update(\.selectedLanguage, to: language)
            } label: {
                HStack {
                    Text(language.flag)
                    Text(language.displayName)
                        .foregroundColor(.primary)
                    Spacer()
                    if settingsManager.settings.selectedLanguage == language {
                        Image(systemName: "checkmark")
                            .foregroundColor(.blue)
                    }
                }
            }
        }
        .navigationTitle("Language")
    }
}

// MARK: - Model Settings

struct ModelSettingsView: View {
    @ObservedObject var settingsManager: SettingsManager

    var body: some View {
        List(WhisperModelSize.allCases, id: \.rawValue) { model in
            Button {
                settingsManager.update(\.localModelSize, to: model)
            } label: {
                HStack {
                    VStack(alignment: .leading) {
                        Text(model.displayName)
                            .foregroundColor(.primary)
                        Text(model.description)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    if settingsManager.settings.localModelSize == model {
                        Image(systemName: "checkmark")
                            .foregroundColor(.blue)
                    }
                }
            }
        }
        .navigationTitle("Local Model")
    }
}

#Preview {
    ContentView()
}
