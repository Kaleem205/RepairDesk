//
//  AnalysisModels.swift
//  RepairDesk
//
//  Codable models that match the FastAPI backend contract exactly.
//

import Foundation

struct PreparedAudio: Codable, Hashable {
    let sampleRateHz: Int
    let channels: Int

    enum CodingKeys: String, CodingKey {
        case sampleRateHz = "sample_rate_hz"
        case channels
    }
}

/// A range reported by the energy-based speech detector.
/// These ranges do not map to individual words.
struct SpeechSegment: Codable, Hashable, Identifiable {
    let startSeconds: Double
    let endSeconds: Double

    var id: String { "\(startSeconds)-\(endSeconds)" }
    var durationSeconds: Double { max(0, endSeconds - startSeconds) }

    enum CodingKeys: String, CodingKey {
        case startSeconds = "start_seconds"
        case endSeconds = "end_seconds"
    }
}

struct Transcripts: Codable, Hashable {
    let original: String
    let noiseReduced: String

    enum CodingKeys: String, CodingKey {
        case original
        case noiseReduced = "noise_reduced"
    }

    /// True when both transcripts are the same apart from whitespace.
    var match: Bool {
        Self.normalize(original) == Self.normalize(noiseReduced)
    }

    private static func normalize(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

/// Returned by POST /recordings/inspect and GET /recordings/{analysis_id}.
struct Analysis: Codable, Hashable, Identifiable {
    let id: String
    let filename: String
    let durationSeconds: Double
    let sampleRateHz: Int
    let channels: Int
    let preparedAudio: PreparedAudio?
    let speechSegments: [SpeechSegment]
    let transcripts: Transcripts
    /// Older saved analyses may not have these two timing fields.
    let processingSeconds: Double?
    let realTimeFactor: Double?

    enum CodingKeys: String, CodingKey {
        case id
        case filename
        case durationSeconds = "duration_seconds"
        case sampleRateHz = "sample_rate_hz"
        case channels
        case preparedAudio = "prepared_audio"
        case speechSegments = "speech_segments"
        case transcripts
        case processingSeconds = "processing_seconds"
        case realTimeFactor = "real_time_factor"
    }

    func withFilename(_ name: String) -> Analysis {
        Analysis(
            id: id, filename: name, durationSeconds: durationSeconds,
            sampleRateHz: sampleRateHz, channels: channels,
            preparedAudio: preparedAudio, speechSegments: speechSegments,
            transcripts: transcripts, processingSeconds: processingSeconds,
            realTimeFactor: realTimeFactor
        )
    }
}

/// One row of a POST /recordings/batch response.
struct BatchRow: Codable, Hashable, Identifiable {
    let id = UUID()                 // local only, not part of the JSON
    let filename: String
    let status: String              // "success" or "failed"
    let analysis: Analysis?
    let statusCode: Int?
    let error: String?

    var isSuccess: Bool { status == "success" && analysis != nil }

    enum CodingKeys: String, CodingKey {
        case filename
        case status
        case analysis
        case statusCode = "status_code"
        case error
    }
}

struct BatchResponse: Codable, Hashable {
    let total: Int
    let succeeded: Int
    let failed: Int
    let results: [BatchRow]
}

/// Single-request error body: {"detail": "message"}
struct APIErrorBody: Decodable {
    let detail: String?

    enum CodingKeys: String, CodingKey { case detail }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // FastAPI validation errors can send a list instead of a string.
        detail = try? container.decode(String.self, forKey: .detail)
    }
}
