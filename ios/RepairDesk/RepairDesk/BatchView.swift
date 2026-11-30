import Combine
import SwiftUI

@MainActor
final class BatchViewModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case processing
        case finished
        case failed(String)
    }

    @Published private(set) var queue: [SelectedAudio] = []
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var response: BatchResponse?
    @Published private(set) var notice: String?
    @Published var presented: Analysis?

    init() {}

    #if DEBUG
    init(previewResponse: BatchResponse) {
        response = previewResponse
        phase = .finished
    }
    #endif

    var isProcessing: Bool { phase == .processing }

    var canEditQueue: Bool {
        switch phase {
        case .idle, .failed:
            return true
        case .processing, .finished:
            return false
        }
    }

    var canStart: Bool { !queue.isEmpty && canEditQueue }

    func add(_ files: [SelectedAudio], skipped: Int = 0) {
        guard canEditQueue else { return }

        queue.append(contentsOf: files)

        if skipped == 1 {
            notice = "One file couldn't be opened and was skipped."
        } else if skipped > 1 {
            notice = "\(skipped) files couldn't be opened and were skipped."
        } else {
            notice = nil
        }

        if !files.isEmpty {
            Haptics.select()
        }

        if case .failed = phase {
            phase = .idle
        }
    }

    func remove(_ file: SelectedAudio) {
        guard canEditQueue else { return }
        queue.removeAll { $0.id == file.id }
    }

    func startNew() {
        guard !isProcessing else { return }

        queue = []
        response = nil
        notice = nil
        phase = .idle
    }

    func run(using service: RepairDeskService) async {
        guard canStart else { return }

        phase = .processing
        response = nil
        notice = nil

        do {
            let result = try await service.analyzeBatch(files: queue)
            response = result
            phase = .finished

            if result.failed == 0 {
                Haptics.success()
            } else {
                Haptics.warning()
            }
        } catch is CancellationError {
            phase = .idle
        } catch {
            phase = .failed(error.localizedDescription)
            Haptics.error()
        }
    }
}

struct BatchView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var vm: BatchViewModel
    @State private var showPicker = false

    init() {
        _vm = StateObject(wrappedValue: BatchViewModel())
    }

    init(viewModel: BatchViewModel) {
        _vm = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    if let notice = vm.notice {
                        NoticeCard(title: "Some files were skipped", message: notice)
                    }

                    switch vm.phase {
                    case .finished:
                        if let response = vm.response {
                            resultsSection(response)
                        }
                    case .processing:
                        processingPanel
                        queueSection
                    case .failed(let message):
                        NoticeCard(title: "The batch didn't finish", message: message)
                        queueSection
                    case .idle:
                        queueSection
                    }
                }
                .padding()
                .padding(.bottom, 24)
                .animation(reduceMotion ? nil : .smooth, value: vm.phase)
                .animation(reduceMotion ? nil : .smooth, value: vm.queue)
            }
            .background(Theme.canvas.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { actionBar }
            .navigationTitle("Batch")
            .navigationBarTitleDisplayMode(.inline)
            .settingsToolbar()
            .navigationDestination(item: $vm.presented) { analysis in
                AnalysisResultView(analysis: analysis)
            }
            .fileImporter(
                isPresented: $showPicker,
                allowedContentTypes: AudioImporter.types,
                allowsMultipleSelection: true,
                onCompletion: handleImport
            )
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Review several recordings")
                .font(.title2.weight(.bold))

            Text("Add MP3 or WAV files, then start the batch. Results appear together when processing finishes.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Queue

    @ViewBuilder private var queueSection: some View {
        if vm.queue.isEmpty {
            emptyState
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Queue · \(vm.queue.count) file\(vm.queue.count == 1 ? "" : "s")")
                    .font(.headline)

                ForEach(vm.queue) { file in
                    queueRow(file)
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: 44))
                .foregroundStyle(Theme.teal)

            Text("No files queued")
                .font(.headline)

            Text("Add recordings with the button below.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if env.isDemo {
                Button {
                    vm.add(DemoFixtures.mixedBatchFiles)
                } label: {
                    Label("Load demo batch (mixed results)", systemImage: "testtube.2")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .tint(Theme.amber)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .cardStyle()
    }

    private func queueRow(_ file: SelectedAudio) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "music.note")
                .foregroundStyle(Theme.teal)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(file.filename)
                    .font(.body.weight(.medium))
                    .lineLimit(2)
                    .truncationMode(.middle)

                Label(
                    vm.isProcessing ? "Waiting for results" : "Queued",
                    systemImage: vm.isProcessing ? "hourglass" : "clock"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Button {
                vm.remove(file)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .disabled(!vm.canEditQueue)
            .accessibilityLabel("Remove \(file.filename)")
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.vertical, 6)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var processingPanel: some View {
        HStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
                .tint(Theme.teal)

            VStack(alignment: .leading, spacing: 4) {
                Text("Processing \(vm.queue.count) recording\(vm.queue.count == 1 ? "" : "s")…")
                    .font(.headline)

                Text("Results will appear together when the whole batch finishes.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle(accent: Theme.teal)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Results

    private func resultsSection(_ response: BatchResponse) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                tile("Total", value: response.total, icon: "tray.full", tint: .primary)
                tile("Succeeded", value: response.succeeded, icon: "checkmark.circle.fill", tint: Theme.teal)
                tile("Failed", value: response.failed, icon: "exclamationmark.triangle.fill", tint: Theme.amber)
            }

            Text("Results")
                .font(.headline)

            ForEach(response.results) { row in
                if row.isSuccess, let analysis = row.analysis {
                    successRow(row, analysis)
                } else {
                    failedRow(row)
                }
            }
        }
    }

    private func tile(_ title: String, value: Int, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)

            Text("\(value)")
                .font(.system(.title, design: .rounded, weight: .bold))
        }
        .cardStyle()
        .accessibilityElement(children: .combine)
    }

    private func successRow(_ row: BatchRow, _ analysis: Analysis) -> some View {
        Button {
            vm.presented = analysis
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Succeeded", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.teal)

                    Text(row.filename)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .truncationMode(.middle)

                    Text(analysis.transcripts.original)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
            }
            .cardStyle(accent: Theme.teal)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the analysis")
    }

    private func failedRow(_ row: BatchRow) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Failed", systemImage: "exclamationmark.triangle.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.amber)

            Text(row.filename)
                .font(.body.weight(.semibold))
                .lineLimit(2)
                .truncationMode(.middle)

            Text(row.error ?? "No analysis was returned for this file.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let code = row.statusCode {
                Text("Error code \(code)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle(accent: Theme.amber)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Bottom actions

    private var actionBar: some View {
        VStack(spacing: 10) {
            switch vm.phase {
            case .finished:
                Button {
                    vm.startNew()
                } label: {
                    Label("Start New Batch", systemImage: "plus.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())

            case .processing:
                Button {} label: {
                    Label("Processing…", systemImage: "hourglass")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(true)

            case .idle, .failed:
                Button {
                    startBatch()
                } label: {
                    Label(
                        vm.queue.isEmpty ? "Start Batch" : "Start Batch (\(vm.queue.count))",
                        systemImage: "play.fill"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!vm.canStart)

                Button {
                    showPicker = true
                } label: {
                    Label(
                        vm.queue.isEmpty ? "Add Files" : "Add More Files",
                        systemImage: "folder.badge.plus"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(.horizontal)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.bar)
    }

    // MARK: - Actions

    private func startBatch() {
        let service = env.service
        Task { await vm.run(using: service) }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            var files: [SelectedAudio] = []
            var skipped = 0

            for url in urls {
                if let copy = try? AudioImporter.copy(url) {
                    files.append(copy)
                } else {
                    skipped += 1
                }
            }

            vm.add(files, skipped: skipped)

        case .failure(let error):
            if (error as? CocoaError)?.code == .userCancelled { return }
            vm.add([], skipped: 1)
        }
    }
}
