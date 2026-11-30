import Combine
import Foundation

struct RepairJob: Codable, Identifiable {
    enum Status: String, CaseIterable, Codable {
        case new = "New"
        case inProgress = "In progress"
        case completed = "Completed"
    }

    let id: UUID
    var appliance = ""
    var issue = ""
    var customerName = ""
    var phone = ""
    var serviceAddress: String?
    var technician: String?
    var visitDate: Date?
    var status: Status = .new
    var updatedAt = Date.now
    var analysisID: String?
    var recordingName: String?
    var isDemo = false

    init(id: UUID = UUID()) {
        self.id = id
    }

    var canSave: Bool {
        [appliance, issue].allSatisfy {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    static func draft(from analysis: Analysis, transcript: String, isDemo: Bool) -> Self {
        let appliances = [
            "washing machine", "air conditioner", "extractor fan", "water dispenser",
            "coffee machine", "air fryer", "refrigerator", "dishwasher", "microwave",
            "freezer", "vacuum", "dryer", "blender", "kettle", "stove", "fridge", "oven", "iron"
        ]

        let words = transcript.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
        let normalized = " " + words.filter { !$0.isEmpty }.joined(separator: " ") + " "

        var job = Self()
        job.appliance = appliances.first { normalized.contains(" \($0) ") }?.capitalized ?? ""
        job.issue = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        job.customerName = suggestedCustomerName(in: transcript) ?? ""
        job.analysisID = analysis.id
        job.recordingName = analysis.filename
        job.isDemo = isDemo
        return job
    }

    private static func suggestedCustomerName(in transcript: String) -> String? {
        let introduction = #"\bmy\s+(?:full\s+)?name(?:\s+is|['’]s)\s+"#
        guard let expression = try? NSRegularExpression(pattern: introduction, options: .caseInsensitive) else {
            return nil
        }

        let matches = expression.matches(in: transcript, range: NSRange(transcript.startIndex..., in: transcript))

        // A conversation with multiple introductions needs a human to choose the customer.
        guard matches.count == 1, let match = Range(matches[0].range, in: transcript) else {
            return nil
        }

        let clause = transcript[match.upperBound...].prefix { !".,!?;:\n\r—–".contains($0) }
        let words = clause.split(whereSeparator: \.isWhitespace)
        let continuation: Set<String> = [
            "my", "i", "i'm", "i’ve", "i've", "i’m", "and", "the", "our", "we", "it",
            "can", "could", "please", "uh", "um", "speaking", "calling", "from", "at", "with"
        ]

        let name = words.prefix { !continuation.contains($0.lowercased()) }
        let followingWords = words.dropFirst(name.count).prefix(2).map { $0.lowercased() }

        if let nextWord = followingWords.first,
           ["from", "at", "with"].contains(nextWord) || followingWords == ["calling", "from"] {
            return nil
        }

        let nameWord = #"^\p{L}[\p{L}\p{M}]*(?:[’'\-]\p{L}[\p{L}\p{M}]*)*$"#
        guard (1...4).contains(name.count),
              name.allSatisfy({ $0.range(of: nameWord, options: .regularExpression) != nil }) else {
            return nil
        }

        let candidate = name.joined(separator: " ")
        let invalidNames: Set<String> = ["unknown", "anonymous", "not provided", "no name", "not available"]
        guard candidate.count >= 2, !invalidNames.contains(candidate.lowercased()) else {
            return nil
        }

        return candidate
    }

    var handoff: String {
        var lines = [
            "\(isDemo ? "Demo repair job" : "Repair job") — \(appliance)",
            issue,
            "Status: \(status.rawValue)"
        ]

        if !customerName.isEmpty { lines.append("Customer: \(customerName)") }
        if !phone.isEmpty { lines.append("Phone: \(phone)") }
        if let technician { lines.append("Technician: \(technician)") }
        if let visitDate {
            lines.append("Visit: \(visitDate.formatted(date: .abbreviated, time: .shortened))")
        }

        return lines.joined(separator: "\n")
    }
}

@MainActor
final class JobStore: ObservableObject {
    @Published private(set) var jobs: [RepairJob] = []
    @Published private(set) var loadError: String?

    private let directory: URL?

    init(directory: URL? = nil) {
        self.directory = directory
        reload()
    }

    func reload() {
        do {
            let location = try fileLocation()
            if FileManager.default.fileExists(atPath: location.path) {
                jobs = try JSONDecoder().decode([RepairJob].self, from: Data(contentsOf: location))
            } else {
                jobs = []
            }
            loadError = nil
        } catch {
            loadError = "Your saved jobs couldn’t be opened. Try again to reload them."
        }
    }

    func job(for analysis: Analysis) -> RepairJob? {
        jobs.first { $0.analysisID == analysis.id && $0.recordingName == analysis.filename }
    }

    func save(_ draft: RepairJob) throws {
        guard draft.canSave else { throw StoreError.missingDetails }

        var job = draft
        job.appliance = job.appliance.trimmingCharacters(in: .whitespacesAndNewlines)
        job.issue = job.issue.trimmingCharacters(in: .whitespacesAndNewlines)

        let serviceAddress = job.serviceAddress?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        job.serviceAddress = serviceAddress.isEmpty ? nil : serviceAddress

        let technician = job.technician?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        job.technician = technician.isEmpty ? nil : technician
        job.updatedAt = .now

        var updated = jobs
        if let index = updated.firstIndex(where: { $0.id == job.id }) {
            updated[index] = job
        } else {
            updated.append(job)
        }

        try persist(updated)
    }

    func delete(_ id: UUID) throws {
        try persist(jobs.filter { $0.id != id })
    }

    private func fileLocation() throws -> URL {
        let base: URL

        if let directory {
            base = directory
        } else {
            base = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            ).appending(path: "RepairDesk", directoryHint: .isDirectory)
        }

        return base.appending(path: "jobs.json")
    }

    private func persist(_ updated: [RepairJob]) throws {
        guard loadError == nil else { throw StoreError.unavailable }

        let location = try fileLocation()
        let sorted = updated.sorted { $0.updatedAt > $1.updatedAt }
        let data = try JSONEncoder().encode(sorted)

        try FileManager.default.createDirectory(
            at: location.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: location, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        jobs = sorted
    }

    private enum StoreError: LocalizedError {
        case missingDetails
        case unavailable

        var errorDescription: String? {
            switch self {
            case .missingDetails:
                return "Enter the appliance and describe the reported issue."
            case .unavailable:
                return "Reload your saved jobs before making changes."
            }
        }
    }
}
