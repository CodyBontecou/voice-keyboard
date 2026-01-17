import SwiftUI

/// Main SwiftUI view for the voice keyboard
struct KeyboardView: View {
    @ObservedObject var viewModel: KeyboardViewModel

    @State private var showLanguagePicker = false

    var body: some View {
        VStack(spacing: 12) {
            // Status bar
            statusBar

            // Main recording area
            recordingArea

            // Bottom toolbar
            bottomToolbar
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(uiColor: .systemBackground))
        .sheet(isPresented: $showLanguagePicker) {
            LanguagePickerView(settingsManager: viewModel.settings)
                .presentationDetents([.medium])
        }
    }

    // MARK: - Status Bar

    private var statusBar: some View {
        HStack {
            // Language indicator
            Button {
                showLanguagePicker = true
            } label: {
                HStack(spacing: 4) {
                    Text(viewModel.settings.settings.selectedLanguage.flag)
                    Text(viewModel.settings.settings.selectedLanguage.displayName)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color(uiColor: .secondarySystemBackground))
                .cornerRadius(8)
            }

            Spacer()

            // Error message
            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
                    .lineLimit(1)
            }

            // Mode indicator
            modeIndicator
        }
    }

    private var modeIndicator: some View {
        let mode = viewModel.settings.settings.transcriptionMode
        let icon: String
        let color: Color

        switch mode {
        case .cloudOnly:
            icon = "cloud"
            color = .blue
        case .localOnly:
            icon = "iphone"
            color = .green
        case .auto:
            icon = "arrow.triangle.2.circlepath"
            color = .orange
        }

        return Image(systemName: icon)
            .foregroundColor(color)
            .font(.caption)
    }

    // MARK: - Recording Area

    private var recordingArea: some View {
        VStack(spacing: 16) {
            // Audio level visualization
            AudioLevelView(level: viewModel.recorder.audioLevel, isRecording: viewModel.recorder.state.isRecording)
                .frame(height: 60)

            // Recording button
            recordingButton

            // State label
            stateLabel
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }

    private var recordingButton: some View {
        Button {
            Task {
                await handleRecordingTap()
            }
        } label: {
            ZStack {
                // Outer ring
                Circle()
                    .stroke(recordingButtonColor.opacity(0.3), lineWidth: 4)
                    .frame(width: 80, height: 80)

                // Pulsing animation when recording
                if viewModel.recorder.state.isRecording {
                    Circle()
                        .fill(recordingButtonColor.opacity(0.2))
                        .frame(width: 90, height: 90)
                        .scaleEffect(pulseAnimation ? 1.2 : 1.0)
                        .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: pulseAnimation)
                        .onAppear { pulseAnimation = true }
                        .onDisappear { pulseAnimation = false }
                }

                // Inner button
                Circle()
                    .fill(recordingButtonColor)
                    .frame(width: 64, height: 64)

                // Icon
                recordingButtonIcon
                    .font(.system(size: 28))
                    .foregroundColor(.white)
            }
        }
        .disabled(viewModel.recorder.state == .processing)
    }

    @State private var pulseAnimation = false

    private var recordingButtonColor: Color {
        switch viewModel.recorder.state {
        case .idle:
            return .blue
        case .recording:
            return .red
        case .processing:
            return .orange
        case .error:
            return .gray
        }
    }

    @ViewBuilder
    private var recordingButtonIcon: some View {
        switch viewModel.recorder.state {
        case .idle:
            Image(systemName: "mic.fill")
        case .recording:
            Image(systemName: "stop.fill")
        case .processing:
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .white))
        case .error:
            Image(systemName: "exclamationmark.triangle.fill")
        }
    }

    private var stateLabel: some View {
        Text(stateText)
            .font(.subheadline)
            .foregroundColor(.secondary)
    }

    private var stateText: String {
        switch viewModel.recorder.state {
        case .idle:
            return "Tap to record"
        case .recording:
            return "Recording... Tap to stop"
        case .processing:
            return "Transcribing..."
        case .error(let message):
            return message
        }
    }

    private func handleRecordingTap() async {
        switch viewModel.recorder.state {
        case .idle, .error:
            await viewModel.startRecording()
        case .recording:
            await viewModel.stopRecordingAndTranscribe()
        case .processing:
            break
        }
    }

    // MARK: - Bottom Toolbar

    private var bottomToolbar: some View {
        HStack(spacing: 16) {
            // Globe button for keyboard switching
            Button {
                // This needs to be handled differently - cannot directly call from SwiftUI
            } label: {
                Image(systemName: "globe")
                    .font(.title2)
                    .foregroundColor(.primary)
            }

            Spacer()

            // Space bar
            Button {
                viewModel.insertSpace()
            } label: {
                Text("space")
                    .font(.subheadline)
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(Color(uiColor: .secondarySystemBackground))
                    .cornerRadius(8)
            }

            Spacer()

            // Backspace
            Button {
                viewModel.deleteBackward()
            } label: {
                Image(systemName: "delete.left")
                    .font(.title2)
                    .foregroundColor(.primary)
            }

            // Return
            Button {
                viewModel.insertNewline()
            } label: {
                Image(systemName: "return")
                    .font(.title2)
                    .foregroundColor(.primary)
            }
        }
        .padding(.horizontal, 8)
    }
}

// MARK: - Audio Level Visualization

struct AudioLevelView: View {
    let level: Float
    let isRecording: Bool

    private let barCount = 20

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<barCount, id: \.self) { index in
                AudioBar(
                    isActive: isRecording && Float(index) / Float(barCount) < level,
                    height: barHeight(for: index)
                )
            }
        }
        .padding(.horizontal)
    }

    private func barHeight(for index: Int) -> CGFloat {
        // Create a wave pattern
        let center = Float(barCount) / 2
        let distance = abs(Float(index) - center) / center
        let baseHeight: CGFloat = 20
        let maxHeight: CGFloat = 50

        if isRecording {
            let activeLevel = CGFloat(level) * (1 - CGFloat(distance) * 0.5)
            return baseHeight + (maxHeight - baseHeight) * activeLevel
        }

        return baseHeight
    }
}

struct AudioBar: View {
    let isActive: Bool
    let height: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(isActive ? Color.blue : Color.gray.opacity(0.3))
            .frame(width: 4, height: height)
            .animation(.easeInOut(duration: 0.1), value: height)
            .animation(.easeInOut(duration: 0.1), value: isActive)
    }
}

// MARK: - Language Picker

struct LanguagePickerView: View {
    @ObservedObject var settingsManager: SettingsManager
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            List(TranscriptionLanguage.allCases) { language in
                Button {
                    settingsManager.update(\.selectedLanguage, to: language)
                    dismiss()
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
            .navigationTitle("Select Language")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    KeyboardView(viewModel: KeyboardViewModel())
        .frame(height: 280)
}
