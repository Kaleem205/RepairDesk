import Foundation
import SwiftUI

struct JobsView: View {
    private enum Page: String, CaseIterable {
        case today = "Today"
        case pending = "Pending"
        case all = "All Jobs"
    }

    private enum PendingReason: String, CaseIterable {
        case overdue = "Overdue visits"
        case unscheduled = "Schedule a visit"
        case unassigned = "Assign a technician"
    }

    @EnvironmentObject private var store: JobStore
    @Environment(\.calendar) private var calendar
    @Environment(\.scenePhase) private var scenePhase

    @State private var page: Page = .today
    @State private var today = Date.now
    @State private var search = ""
    @State private var statusFilter: RepairJob.Status?
    @State private var editor: RepairJob?

    private var searchQuery: String {
        search.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchingJobs: [RepairJob] {
        let query = searchQuery
        guard !query.isEmpty else { return store.jobs }

        return store.jobs.filter { job in
            [job.appliance, job.issue, job.customerName, job.phone, job.technician ?? ""]
                .contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    private var allJobs: [RepairJob] {
        guard let statusFilter else { return matchingJobs }
        return matchingJobs.filter { $0.status == statusFilter }
    }

    private var visitsToday: [RepairJob] {
        matchingJobs
            .compactMap { job -> (job: RepairJob, date: Date)? in
                guard let date = job.visitDate, calendar.isDate(date, inSameDayAs: today) else {
                    return nil
                }
                return (job, date)
            }
            .sorted { $0.date < $1.date }
            .map(\.job)
    }

    private var pendingGroups: [PendingReason: [RepairJob]] {
        let startOfToday = calendar.startOfDay(for: today)
        var groups: [PendingReason: [RepairJob]] = [:]

        for job in matchingJobs where job.status != .completed {
            if let visit = job.visitDate, visit < startOfToday {
                groups[.overdue, default: []].append(job)
            } else if job.visitDate == nil {
                groups[.unscheduled, default: []].append(job)
            } else if technicianName(for: job).isEmpty {
                groups[.unassigned, default: []].append(job)
            }
        }

        return groups
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("Job view", selection: $page) {
                    ForEach(Page.allCases, id: \.self) { page in
                        Text(page.rawValue).tag(page)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                if let error = store.loadError {
                    Section {
                        Text(error)
                        Button("Reload jobs") { store.reload() }
                    }
                } else {
                    switch page {
                    case .today: todayContent
                    case .pending: pendingContent
                    case .all: allJobsContent
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .navigationTitle("Jobs")
            .searchable(text: $search, prompt: "Search jobs")
            .toolbar {
                if page == .all {
                    ToolbarItem(placement: .topBarLeading) {
                        Menu {
                            Picker("Job status", selection: $statusFilter) {
                                Text("All statuses").tag(nil as RepairJob.Status?)
                                ForEach(RepairJob.Status.allCases, id: \.self) { status in
                                    Text(status.rawValue).tag(Optional(status))
                                }
                            }
                        } label: {
                            Label("Filter by status", systemImage: "line.3.horizontal.decrease")
                        }
                        .disabled(store.jobs.isEmpty || store.loadError != nil)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        editor = RepairJob()
                    } label: {
                        Label("New repair job", systemImage: "plus")
                    }
                    .disabled(store.loadError != nil)
                }
            }
            .sheet(item: $editor) { job in
                JobEditorView(job: job)
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                today = .now
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    today = .now
                }
            }
        }
    }

    @ViewBuilder
    private var todayContent: some View {
        let jobs = visitsToday

        if jobs.isEmpty {
            ContentUnavailableView(
                searchQuery.isEmpty ? "No visits scheduled today" : "No matching visits today",
                systemImage: "calendar"
            )
        } else {
            Section {
                jobRows(jobs)
            } header: {
                Text(today, format: .dateTime.weekday(.wide).day().month(.wide))
                    .textCase(nil)
            }
        }
    }

    @ViewBuilder
    private var pendingContent: some View {
        let groups = pendingGroups

        if groups.isEmpty {
            ContentUnavailableView(
                searchQuery.isEmpty ? "No pending jobs" : "No matching pending jobs",
                systemImage: "checkmark.circle"
            )
        } else {
            ForEach(PendingReason.allCases, id: \.self) { reason in
                if let jobs = groups[reason] {
                    Section(reason.rawValue) {
                        jobRows(jobs)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var allJobsContent: some View {
        let jobs = allJobs

        if store.jobs.isEmpty {
            ContentUnavailableView(
                "No repair jobs",
                systemImage: "wrench.and.screwdriver",
                description: Text("Create a job here or start one from a recording’s transcript.")
            )
        } else if jobs.isEmpty {
            ContentUnavailableView(
                "No matching jobs",
                systemImage: "magnifyingglass",
                description: Text("Try another search or status.")
            )
        } else {
            jobRows(jobs)
        }
    }

    private func jobRows(_ jobs: [RepairJob]) -> some View {
        ForEach(jobs) { job in
            Button {
                editor = job
            } label: {
                jobRow(job)
            }
            .buttonStyle(.plain)
            .listRowBackground(Theme.card)
        }
    }

    private func technicianName(for job: RepairJob) -> String {
        (job.technician ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func jobRow(_ job: RepairJob) -> some View {
        let customer = job.customerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let technician = technicianName(for: job)

        return VStack(alignment: .leading, spacing: 8) {
            if let visit = job.visitDate {
                Label {
                    Text(page == .today
                         ? visit.formatted(date: .omitted, time: .shortened)
                         : visit.formatted(date: .abbreviated, time: .shortened))
                        .monospacedDigit()
                } icon: {
                    Image(systemName: "clock")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.teal)
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(job.appliance)
                        .font(.headline)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    statusLabel(job.status)
                        .fixedSize(horizontal: true, vertical: false)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(job.appliance)
                        .font(.headline)
                    statusLabel(job.status)
                }
            }

            if !customer.isEmpty {
                Text(customer)
                    .font(.subheadline.weight(.medium))
                    .accessibilityLabel("Customer: \(customer)")
            }

            Text(job.issue)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            Label(
                technician.isEmpty ? "Technician unassigned" : "Technician: \(technician)",
                systemImage: "person.badge.key"
            )
            .font(.footnote)
            .foregroundStyle(.secondary)

            if job.isDemo {
                Text("Demo job")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.amber)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 7)
        .contentShape(Rectangle())
    }

    private func statusLabel(_ status: RepairJob.Status) -> some View {
        let color: Color = switch status {
        case .new: Theme.teal
        case .inProgress: Theme.amber
        case .completed: .secondary
        }

        return Text(status.rawValue)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(color.opacity(0.12), in: Capsule())
    }
}

struct JobEditorView: View {
    @EnvironmentObject private var store: JobStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RepairJob
    @State private var operationError: String?
    @State private var confirmDelete = false

    init(job: RepairJob) {
        _draft = State(initialValue: job)
    }

    private var savedJob: RepairJob? {
        store.jobs.first { $0.id == draft.id }
    }

    private var serviceAddress: Binding<String> {
        Binding(
            get: { draft.serviceAddress ?? "" },
            set: { draft.serviceAddress = $0 }
        )
    }

    private var mapsURL: URL? {
        let address = (draft.serviceAddress ?? "")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")

        guard !address.isEmpty else { return nil }

        var components = URLComponents()
        components.scheme = "https"
        components.host = "maps.apple.com"
        components.path = "/search"
        components.queryItems = [URLQueryItem(name: "query", value: address)]

        // Keep literal plus signs in addresses and Plus Codes.
        components.percentEncodedQuery = components.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")

        return components.url
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Appliance", text: $draft.appliance)

                    TextField("Reported issue", text: $draft.issue, axis: .vertical)
                        .lineLimit(3...10)
                } header: {
                    Text("Job details")
                } footer: {
                    if draft.analysisID != nil && savedJob == nil {
                        Text("Check the details against the customer’s recording before saving.")
                    }
                }

                Section("Customer") {
                    TextField("Name (optional)", text: $draft.customerName)
                        .textContentType(.name)

                    TextField("Phone (optional)", text: $draft.phone)
                        .textContentType(.telephoneNumber)
                        .keyboardType(.phonePad)
                }

                Section("Service address") {
                    TextField("Street address, area, and city", text: serviceAddress, axis: .vertical)
                        .textContentType(.fullStreetAddress)
                        .lineLimit(2...4)

                    if let mapsURL {
                        Link(destination: mapsURL) {
                            Label("Open in Maps", systemImage: "map")
                        }
                    }
                }

                Section("Work") {
                    Picker("Status", selection: $draft.status) {
                        ForEach(RepairJob.Status.allCases, id: \.self) { status in
                            Text(status.rawValue).tag(status)
                        }
                    }

                    TextField(
                        "Technician (optional)",
                        text: Binding(
                            get: { draft.technician ?? "" },
                            set: { draft.technician = $0 }
                        )
                    )
                    .textContentType(.name)

                    Toggle("Schedule a visit", isOn: Binding(
                        get: { draft.visitDate != nil },
                        set: { draft.visitDate = $0 ? .now : nil }
                    ))

                    if let visit = draft.visitDate {
                        DatePicker("Visit time", selection: Binding(
                            get: { draft.visitDate ?? visit },
                            set: { draft.visitDate = $0 }
                        ))
                    }
                }

                if let filename = draft.recordingName, let id = draft.analysisID {
                    Section(draft.isDemo ? "Demo recording" : "Source recording") {
                        Text(filename)

                        Text(id)
                            .font(.footnote.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }

                if let savedJob {
                    Section {
                        ShareLink(item: savedJob.handoff) {
                            Label("Share saved job", systemImage: "square.and.arrow.up")
                        }

                        Button("Delete job", role: .destructive) {
                            confirmDelete = true
                        }
                    }
                }
            }
            .navigationTitle(savedJob == nil ? "New repair job" : "Edit repair job")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!draft.canSave)
                }
            }
            .alert("Couldn’t update job", isPresented: Binding(
                get: { operationError != nil },
                set: { if !$0 { operationError = nil } }
            )) {
                Button("OK") {}
            } message: {
                Text(operationError ?? "")
            }
            .confirmationDialog("Delete this job?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete job", role: .destructive) { delete() }
            }
        }
    }

    private func save() {
        do {
            try store.save(draft)
            dismiss()
        } catch {
            operationError = error.localizedDescription
        }
    }

    private func delete() {
        do {
            try store.delete(draft.id)
            dismiss()
        } catch {
            operationError = error.localizedDescription
        }
    }
}
