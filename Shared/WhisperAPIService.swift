import Foundation

/// OpenAI Whisper API transcription service
actor WhisperAPIService: TranscriptionService {
    private let settingsManager: SettingsManager
    private let baseURL = URL(string: "https://api.openai.com/v1/audio/transcriptions")!

    init(settingsManager: SettingsManager) {
        self.settingsManager = settingsManager
    }

    var isAvailable: Bool {
        get async {
            await MainActor.run {
                settingsManager.hasAPIKey
            }
        }
    }

    func transcribe(audioURL: URL, language: String?) async throws -> TranscriptionResult {
        guard let apiKey = await MainActor.run(body: { settingsManager.getAPIKey() }) else {
            throw TranscriptionError.apiKeyMissing
        }

        let audioData = try Data(contentsOf: audioURL)

        // Build multipart form request
        let boundary = UUID().uuidString
        var request = URLRequest(url: baseURL)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()

        // Add model field
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"model\"\r\n\r\n".data(using: .utf8)!)
        body.append("whisper-1\r\n".data(using: .utf8)!)

        // Add language field if specified
        if let language = language, language != "auto" {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"language\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(language)\r\n".data(using: .utf8)!)
        }

        // Add response format for more details
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"response_format\"\r\n\r\n".data(using: .utf8)!)
        body.append("verbose_json\r\n".data(using: .utf8)!)

        // Add audio file
        let filename = audioURL.lastPathComponent
        let mimeType = mimeType(for: audioURL)
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(audioData)
        body.append("\r\n".data(using: .utf8)!)

        // Close boundary
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        request.httpBody = body

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw TranscriptionError.networkError(error)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw TranscriptionError.apiError("Invalid response")
        }

        guard httpResponse.statusCode == 200 else {
            let errorMessage = parseErrorResponse(data) ?? "HTTP \(httpResponse.statusCode)"
            throw TranscriptionError.apiError(errorMessage)
        }

        return try parseResponse(data)
    }

    private func mimeType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "m4a":
            return "audio/m4a"
        case "mp3":
            return "audio/mpeg"
        case "wav":
            return "audio/wav"
        case "webm":
            return "audio/webm"
        case "mp4":
            return "audio/mp4"
        default:
            return "audio/mpeg"
        }
    }

    private func parseResponse(_ data: Data) throws -> TranscriptionResult {
        struct WhisperResponse: Decodable {
            let text: String
            let language: String?
            let duration: Double?
        }

        do {
            let response = try JSONDecoder().decode(WhisperResponse.self, from: data)
            return TranscriptionResult(
                text: response.text.trimmingCharacters(in: .whitespacesAndNewlines),
                language: response.language,
                duration: response.duration,
                confidence: nil,
                source: .openAI
            )
        } catch {
            throw TranscriptionError.transcriptionFailed("Failed to parse response: \(error.localizedDescription)")
        }
    }

    private func parseErrorResponse(_ data: Data) -> String? {
        struct ErrorResponse: Decodable {
            struct ErrorDetail: Decodable {
                let message: String
            }
            let error: ErrorDetail
        }

        guard let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) else {
            return String(data: data, encoding: .utf8)
        }
        return errorResponse.error.message
    }
}
