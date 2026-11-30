import SwiftUI

struct JobsView: View {
    @EnvironmentObject private var store: JobStore
    @State private var search = ""
    @State private var statusFilter: RepairJob.Status?
    @State private var editor: RepairJob?

    private var displayedJobs: [RepairJob] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.jobs.filter { job in
            let matchesStatus = statusFilter == nil || job.status == statusFilter
            let matchesSearch = query.isEmpty || [job.appliance, job.issue, job.customerName, job.phone]
                .contains { $0.localizedCaseInsensitiveContains(query) }
            return matchesStatus && matchesSearch
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if let error = store.loadError {
                    Section {
                        Text(error)
                        Button("Reload jobs") { store.reload() }
                    }
                } else if displayedJobs.isEmpty {
                    if store.jobs.isEmpty {
                        ContentUnavailableView(
                            "No repair jobs",
                            systemImage: "wrench.and.screwdriver",
                            description: Text("Create a job here or start one from a recording’s transcript.")
                        )
                    } else {
                        ContentUnavailableView(
                            "No matching jobs",
                            systemImage: "magnifyingglass",
                            description: Text("Try another search or status.")
                        )
                    }
                } else {
                    ForEach(displayedJobs) { job in
                        Button { editor = job } label: {
                            jobRow(job)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("Jobs")
            .searchable(text: $search, prompt: "Search jobs")
            .toolbar {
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
                    .disabled(store.jobs.isEmpty)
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
        }
    }

    private func jobRow(_ job: RepairJob) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text(job.appliance)
                    .font(.headline)
                Text(job.issue)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                if let visit = job.visitDate {
                    Label(visit.formatted(date: .abbreviated, time: .shortened), systemImage: "calendar")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if job.isDemo {
                    Text("Demo job")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.amber)
                }
            }
            Spacer()
            Text(job.status.rawValue)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.teal)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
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

                Section("Work") {
                    Picker("Status", selection: $draft.status) {
                        ForEach(RepairJob.Status.allCases, id: \.self) { status in
                            Text(status.rawValue).tag(status)
                        }
                    }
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
                        Button("Delete job", role: .destructive) { confirmDelete = true }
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
