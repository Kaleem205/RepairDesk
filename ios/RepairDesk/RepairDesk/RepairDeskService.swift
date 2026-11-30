//
//  RepairDeskService.swift
//  RepairDesk
//
//  The one replaceable seam between the views and the backend.
//  Views only talk to `RepairDeskService`. Demo mode and the live
//  FastAPI client both conform to it.
//

import Foundation
import UniformTypeIdentifiers

// MARK: - Selected files

struct SelectedAudio: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    let filename: String
}

enum AudioImporter {
    static let types: [UTType] = [.mp3, .wav, .mpeg4Audio]
        + ["ogg", "opus"].compactMap { UTType(filenameExtension: $0) }

    static let formatNames = "MP3, WAV, M4A, OGG, or OPUS"
    private static let mimeTypes = [
        "mp3": "audio/mpeg",
        "wav": "audio/wav",
        "m4a": "audio/mp4",
        "ogg": "audio/ogg",
        "opus": "audio/ogg"
    ]

    static func mimeType(for url: URL) throws -> String {
        guard let type = mimeTypes[url.pathExtension.lowercased()] else {
            throw ServiceError.unsupportedAudio
        }
        return type
    }

    /// Copies a picked file into the app's temp folder while the security-scoped
    /// access is open, so it can still be read when the upload starts.
    /// The exact original filename is kept.
    static func copy(_ url: URL) throws -> SelectedAudio {
        _ = try mimeType(for: url)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("RepairDeskUploads", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let destination = folder.appendingPathComponent(url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: destination)
        return SelectedAudio(url: destination, filename: url.lastPathComponent)
    }
}

// MARK: - Errors

enum ServiceError: LocalizedError {
    case http(status: Int, detail: String?)
    case network(host: String)
    case invalidResponse
    case badServerAddress
    case unreadableFile(String)
    case unsupportedAudio

    var isNotFound: Bool {
        if case .http(let status, _) = self { return status == 404 }
        return false
    }

    var errorDescription: String? {
        switch self {
        case .http(let status, let detail):
            switch status {
            case 404: return "No saved analysis has that ID."
            case 415: return detail ?? ServiceError.unsupportedAudio.errorDescription
            case 422: return detail ?? "No speech was detected, or the recording couldn't be read or converted."
            default: return detail ?? "The server sent back an unexpected error (code \(status))."
            }
        case .network(let host):
            return "Couldn't reach the RepairDesk server at \(host). Check that the backend is running and that your iPhone and Mac are on the same Wi-Fi."
        case .invalidResponse:
            return "The server's reply wasn't in the format the app expected."
        case .badServerAddress:
            return "The Mac address isn't set up. Tap the gear icon and enter something like http://192.168.1.10:8000."
        case .unsupportedAudio:
            return "Choose an audio file in one of these formats: \(AudioImporter.formatNames)."
        case .unreadableFile(let name):
            return "Couldn't read \(name) from your iPhone. Try choosing it again."
        }
    }
}

// MARK: - Protocol

protocol RepairDeskService: Sendable {
    /// True for sample data. Views show a "Demo" label when this is true.
    var isDemo: Bool { get }

    /// POST /recordings/inspect
    func analyze(file: SelectedAudio) async throws -> Analysis
    /// POST /recordings/batch
    func analyzeBatch(files: [SelectedAudio]) async throws -> BatchResponse
    /// GET /recordings/{analysis_id}
    func fetchAnalysis(id: String) async throws -> Analysis
}

// MARK: - Live client (FastAPI on the Mac, port 8000)

struct LiveRepairDeskService: RepairDeskService {
    let baseURL: URL?
    var isDemo: Bool { false }

    private let session: URLSession

    init(address: String) {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty, !text.contains("://") { text = "http://" + text }
        if let url = URL(string: text), let host = url.host, !host.isEmpty {
            baseURL = url
        } else {
            baseURL = nil
        }
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 300      // transcription can be slow
        config.timeoutIntervalForResource = 900
        session = URLSession(configuration: config)
    }

    func analyze(file: SelectedAudio) async throws -> Analysis {
        try await upload(path: "recordings/inspect", field: "file", files: [file], as: Analysis.self)
    }

    func analyzeBatch(files: [SelectedAudio]) async throws -> BatchResponse {
        try await upload(path: "recordings/batch", field: "files", files: files, as: BatchResponse.self)
    }

    func fetchAnalysis(id: String) async throws -> Analysis {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        guard let safeID = id.addingPercentEncoding(withAllowedCharacters: allowed), !safeID.isEmpty else {
            throw ServiceError.http(status: 404, detail: nil)
        }
        let url = try endpoint("recordings/\(safeID)")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        return try await send(request, body: nil, as: Analysis.self)
    }

    // MARK: Helpers

    private func endpoint(_ path: String) throws -> URL {
        guard let baseURL else { throw ServiceError.badServerAddress }
        return baseURL.appending(path: path)
    }

    private func upload<T: Decodable>(path: String, field: String, files: [SelectedAudio], as type: T.Type) async throws -> T {
        let url = try endpoint(path)
        let boundary = "RepairDesk-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let body = try multipartBody(field: field, files: files, boundary: boundary)
        return try await send(request, body: body, as: type)
    }

    private func multipartBody(field: String, files: [SelectedAudio], boundary: String) throws -> Data {
        var body = Data()
        for file in files {
            guard let data = try? Data(contentsOf: file.url, options: .mappedIfSafe) else {
                throw ServiceError.unreadableFile(file.filename)
            }
            let safeName = file.filename.replacingOccurrences(of: "\"", with: "%22")
            let mime = try AudioImporter.mimeType(for: file.url)
            body.append("--\(boundary)\r\n")
            body.append("Content-Disposition: form-data; name=\"\(field)\"; filename=\"\(safeName)\"\r\n")
            body.append("Content-Type: \(mime)\r\n\r\n")
            body.append(data)
            body.append("\r\n")
        }
        body.append("--\(boundary)--\r\n")
        return body
    }

    private func send<T: Decodable>(_ request: URLRequest, body: Data?, as type: T.Type) async throws -> T {
        let data: Data
        let response: URLResponse
        do {
            if let body {
                (data, response) = try await session.upload(for: request, from: body)
            } else {
                (data, response) = try await session.data(for: request)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ServiceError.network(host: request.url?.host() ?? "your Mac")
        }

        guard let http = response as? HTTPURLResponse else { throw ServiceError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let detail = (try? JSONDecoder().decode(APIErrorBody.self, from: data))?.detail
            throw ServiceError.http(status: http.statusCode, detail: detail)
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ServiceError.invalidResponse
        }
    }
}

private extension Data {
    mutating func append(_ string: String) {
        if let data = string.data(using: .utf8) { append(data) }
    }
}
