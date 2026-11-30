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
        [appliance, issue].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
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
        job.analysisID = analysis.id
        job.recordingName = analysis.filename
        job.isDemo = isDemo
        return job
    }

    var handoff: String {
        var lines = ["\(isDemo ? "Demo repair job" : "Repair job") — \(appliance)", issue, "Status: \(status.rawValue)"]
        if !customerName.isEmpty { lines.append("Customer: \(customerName)") }
        if !phone.isEmpty { lines.append("Phone: \(phone)") }
        if let visitDate { lines.append("Visit: \(visitDate.formatted(date: .abbreviated, time: .shortened))") }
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
        try FileManager.default.createDirectory(at: location.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: location, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        jobs = sorted
    }

    private enum StoreError: LocalizedError {
        case missingDetails
        case unavailable

        var errorDescription: String? {
            switch self {
            case .missingDetails: return "Enter the appliance and describe the reported issue."
            case .unavailable: return "Reload your saved jobs before making changes."
            }
        }
    }
}
