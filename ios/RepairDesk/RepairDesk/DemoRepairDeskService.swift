//
//  DemoRepairDeskService.swift
//  RepairDesk
//
//  Clearly labeled sample data. Everything here is fictional.
//
//  In demo mode the *filename* decides the outcome, so you can test every
//  state with any file (or the built-in "demo file" menus):
//    "silent"                  -> 422 no speech detected
//    "corrupt" or "fail"       -> 422 could not be read or converted
//    "unsupported"             -> 415 unsupported format
//    "long"                    -> long transcript, many speech ranges
//    "match", "same", "identical" -> both transcripts identical
//    "legacy" or "older"       -> older analysis without timing fields
//    anything else             -> normal result (transcripts differ slightly)
//

import Foundation

struct DemoRepairDeskService: RepairDeskService {
    var isDemo: Bool { true }

    func analyze(file: SelectedAudio) async throws -> Analysis {
        try await Task.sleep(for: .seconds(1.8))
        switch DemoFixtures.outcome(for: file.filename) {
        case .success(let analysis):
            return analysis
        case .failure(let status, let message):
            throw ServiceError.http(status: status, detail: message)
        }
    }

    func analyzeBatch(files: [SelectedAudio]) async throws -> BatchResponse {
        try await Task.sleep(for: .seconds(2.4))
        var rows: [BatchRow] = []
        for file in files {
            switch DemoFixtures.outcome(for: file.filename) {
            case .success(let analysis):
                rows.append(BatchRow(filename: file.filename, status: "success",
                                     analysis: analysis, statusCode: nil, error: nil))
            case .failure(let status, let message):
                rows.append(BatchRow(filename: file.filename, status: "failed",
                                     analysis: nil, statusCode: status, error: message))
            }
        }
        let succeeded = rows.filter(\.isSuccess).count
        return BatchResponse(total: rows.count, succeeded: succeeded,
                             failed: rows.count - succeeded, results: rows)
    }

    func fetchAnalysis(id: String) async throws -> Analysis {
        try await Task.sleep(for: .seconds(0.6))
        guard let analysis = DemoFixtures.byID[id.lowercased()] else {
            throw ServiceError.http(status: 404, detail: "Analysis not found.")
        }
        return analysis
    }
}

enum DemoOutcome {
    case success(Analysis)
    case failure(status: Int, message: String)
}

enum DemoFixtures {
    // MARK: IDs

    static let normalID = "9c1d7e52-4a3b-4f1e-8d2a-1b6f0c7e3a11"
    static let identicalID = "2fb017a8-1815-4ca0-b6c7-1cf5cfa121b3"
    static let longID = "c4a8e0f9-7b2d-4d6a-9e31-5f8a2b1c0d44"
    static let legacyID = "5e6b3a90-2c1f-4b8d-a7e4-0d9c1f2a3b55"
    static let unknownID = "00000000-0000-0000-0000-000000000000"

    // MARK: Analyses

    /// Normal result: the two transcripts differ slightly.
    static let normal = Analysis(
        id: normalID,
        filename: "dryer-support.wav",
        durationSeconds: 10.512,
        sampleRateHz: 48_000,
        channels: 1,
        preparedAudio: PreparedAudio(sampleRateHz: 16_000, channels: 1),
        speechSegments: [
            SpeechSegment(startSeconds: 1.18, endSeconds: 3.58),
            SpeechSegment(startSeconds: 7.08, endSeconds: 9.98)
        ],
        transcripts: Transcripts(
            original: "The dryer stops after five minutes and the display says eat four.",
            noiseReduced: "The dryer stops after five minutes and the display says E4."
        ),
        processingSeconds: 2.172,
        realTimeFactor: 0.207
    )

    /// Both transcripts identical (the sample from the brief).
    static let identical = Analysis(
        id: identicalID,
        filename: "dryer-same-transcript.wav",
        durationSeconds: 10.512,
        sampleRateHz: 48_000,
        channels: 1,
        preparedAudio: PreparedAudio(sampleRateHz: 16_000, channels: 1),
        speechSegments: [
            SpeechSegment(startSeconds: 1.18, endSeconds: 3.58),
            SpeechSegment(startSeconds: 7.08, endSeconds: 9.98)
        ],
        transcripts: Transcripts(
            original: "The dryer stops after five minutes.",
            noiseReduced: "The dryer stops after five minutes."
        ),
        processingSeconds: 2.172,
        realTimeFactor: 0.207
    )

    private static let longOriginal = """
    Hi, I'm calling about my front loading washing machine. It's about four years old and until last week it worked perfectly. Now it fills with water, starts the wash cycle, and then after about ten minutes it stops and the display flashes an error code, I think it says E twenty-one. I've tried turning it off at the wall for a few minutes and starting again but it does exactly the same thing. There's also a strange humming noise just before it stops, and a little bit of water has leaked onto the floor near the door seal. I've checked the filter at the bottom and cleaned it out, there were a few coins and a lot of lint in there. My husband thinks it might be the pump but I'm not sure. We haven't used any different detergent and the load size has been normal. I'd like to book an engineer visit if possible, ideally on a weekday afternoon because I work in the mourning. The address is on file, and the best number to reach me on is the mobile number I gave when I registered the warranty. Thank you very much for your help.
    """

    private static let longReduced = longOriginal
        .replacingOccurrences(of: "mourning", with: "morning")
        .replacingOccurrences(of: "E twenty-one", with: "E 21")

    /// Long transcript with many speech ranges, to test scrolling.
    static let long = Analysis(
        id: longID,
        filename: "front-loader-washing-machine-error-e21-customer-call-2026-11-28-afternoon.wav",
        durationSeconds: 94.3,
        sampleRateHz: 44_100,
        channels: 2,
        preparedAudio: PreparedAudio(sampleRateHz: 16_000, channels: 1),
        speechSegments: [
            (2.1, 7.9), (9.4, 16.2), (18.0, 27.5), (29.1, 36.4), (38.0, 44.7), (46.2, 51.0),
            (53.5, 60.8), (62.3, 67.1), (69.0, 75.6), (77.2, 83.0), (85.1, 89.9), (91.0, 93.6)
        ].map { SpeechSegment(startSeconds: $0.0, endSeconds: $0.1) },
        transcripts: Transcripts(original: longOriginal, noiseReduced: longReduced),
        processingSeconds: 21.84,
        realTimeFactor: 0.232
    )

    /// Older saved analysis: no processing time or real-time factor.
    static let legacy = Analysis(
        id: legacyID,
        filename: "oven-older-analysis.mp3",
        durationSeconds: 23.84,
        sampleRateHz: 44_100,
        channels: 2,
        preparedAudio: PreparedAudio(sampleRateHz: 16_000, channels: 1),
        speechSegments: [
            SpeechSegment(startSeconds: 3.2, endSeconds: 8.9),
            SpeechSegment(startSeconds: 11.5, endSeconds: 14.1),
            SpeechSegment(startSeconds: 17.0, endSeconds: 22.4)
        ],
        transcripts: Transcripts(
            original: "The oven heats up but the fan keeps rattling.",
            noiseReduced: "The oven heats up, but the fan keeps rattling."
        ),
        processingSeconds: nil,
        realTimeFactor: nil
    )

    static let byID: [String: Analysis] = [
        normalID: normal, identicalID: identical, longID: long, legacyID: legacy
    ]

    // MARK: Demo files for menus

    static func file(_ name: String) -> SelectedAudio {
        SelectedAudio(url: URL(fileURLWithPath: "/demo/\(name)"), filename: name)
    }

    /// Files offered in the Analyze screen's demo menu.
    static let sampleFiles: [SelectedAudio] = [
        file("dryer-support.wav"),
        file("dryer-same-transcript.wav"),
        file("front-loader-washing-machine-long-call.wav"),
        file("oven-older-analysis.mp3"),
        file("silent_test.wav"),
        file("unsupported-recording.mp3")
    ]

    /// Files that produce a batch with mixed outcomes.
    static let mixedBatchFiles: [SelectedAudio] = [
        file("dryer-support.wav"),
        file("corrupt-call.mp3"),
        file("fridge-long-call.wav"),
        file("silent_test.wav")
    ]

    // MARK: Outcome rules

    static func outcome(for filename: String) -> DemoOutcome {
        let name = filename.lowercased()

        if name.contains("silent") {
            return .failure(status: 422, message: "No speech detected in this recording.")
        }
        if name.contains("corrupt") || name.contains("fail") {
            return .failure(status: 422, message: "The recording could not be read or converted.")
        }
        if name.contains("unsupported") {
            return .failure(status: 415, message: "Unsupported file format. Upload an MP3 or WAV file.")
        }

        let base: Analysis
        if name.contains("long") {
            base = long
        } else if name.contains("match") || name.contains("same") || name.contains("identical") {
            base = identical
        } else if name.contains("legacy") || name.contains("older") {
            base = legacy
        } else {
            base = normal
        }
        return .success(base.withFilename(filename))
    }
}
