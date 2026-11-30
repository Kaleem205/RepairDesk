//
//  SavedAnalysisView.swift
//  RepairDesk
//
//  The Saved tab: paste an analysis ID, or tap a recently viewed one.
//

import Combine
import SwiftUI

@MainActor
final class SavedViewModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case loading
        case notFound
        case failed(String)
    }

    @Published var idText = ""
    @Published private(set) var phase: Phase = .idle
    @Published var presented: Analysis?

    var trimmedID: String { idText.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isLoading: Bool { phase == .loading }
    var canOpen: Bool { !trimmedID.isEmpty && !isLoading }

    /// Clears a stale "not found" or error message when the text changes.
    func textChanged() {
        switch phase {
        case .notFound, .failed: phase = .idle
        default: break
        }
    }

    func open(using service: RepairDeskService) async {
        guard canOpen else { return }
        phase = .loading
        do {
            let analysis = try await service.fetchAnalysis(id: trimmedID)
            phase = .idle
            Haptics.success()
            presented = analysis
        } catch is CancellationError {
            phase = .idle
        } catch let error as ServiceError where error.isNotFound {
            phase = .notFound
            Haptics.warning()
        } catch {
            phase = .failed(error.localizedDescription)
            Haptics.error()
        }
    }

    func reopen(_ id: String, using service: RepairDeskService) async {
        guard !isLoading else { return }
        idText = id
        await open(using: service)
    }
}

struct SavedAnalysisView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var recents: RecentsStore
    @StateObject private var vm = SavedViewModel()
    @FocusState private var fieldFocused: Bool

    private var visibleRecents: [RecentAnalysis] {
        recents.items.filter { $0.isDemo == env.isDemo }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    inputCard
                    status
                    if env.isDemo { demoIDs }
                    recentSection
                }
                .padding()
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.canvas.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { openBar }
            .navigationTitle("Saved")
            .navigationBarTitleDisplayMode(.inline)
            .settingsToolbar()
            .navigationDestination(item: $vm.presented) { AnalysisResultView(analysis: $0) }
            .onChange(of: vm.idText) { vm.textChanged() }
        }
    }

    // MARK: Header + input

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Reopen a saved analysis")
                .font(.title2.weight(.bold))
            Text("Paste the analysis ID you copied from a result to open it again.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Analysis ID").font(.headline)

            HStack(spacing: 8) {
                TextField("Paste an analysis ID", text: $vm.idText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.callout.monospaced())
                    .submitLabel(.go)
                    .focused($fieldFocused)
                    .onSubmit { openTyped() }
                if !vm.idText.isEmpty {
                    Button {
                        vm.idText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Clear ID")
                }
            }
            .padding(12)
            .background(Theme.quiet, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack {
                PasteButton(payloadType: String.self) { strings in
                    if let first = strings.first {
                        vm.idText = first.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
                .tint(Theme.teal)
                Spacer()
            }

            if vm.trimmedID.isEmpty {
                Text("Paste an analysis ID to open it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }

    // MARK: Status

    @ViewBuilder private var status: some View {
        switch vm.phase {
        case .idle:
            EmptyView()
        case .loading:
            HStack(spacing: 12) {
                ProgressView().tint(Theme.teal)
                Text("Looking up analysis…").font(.subheadline)
            }
            .cardStyle()
            .accessibilityElement(children: .combine)
        case .notFound:
            NoticeCard(title: "No analysis found",
                       message: "No saved analysis has that ID. Check for missing or extra characters and try again.",
                       systemImage: "questionmark.folder.fill")
        case .failed(let message):
            NoticeCard(title: "Couldn't open that analysis", message: message)
        }
    }

    // MARK: Demo IDs

    private var demoIDs: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Demo IDs", systemImage: "testtube.2")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.amber)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip("Normal result", DemoFixtures.normalID)
                    chip("Identical transcripts", DemoFixtures.identicalID)
                    chip("Long transcript", DemoFixtures.longID)
                    chip("Older analysis", DemoFixtures.legacyID)
                    chip("Unknown ID", DemoFixtures.unknownID)
                }
            }
        }
    }

    private func chip(_ title: String, _ id: String) -> some View {
        Button {
            vm.idText = id
            Haptics.select()
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Theme.amber.opacity(0.15), in: Capsule())
                .foregroundStyle(Theme.amber)
        }
        .buttonStyle(.plain)
    }

    // MARK: Recently viewed

    @ViewBuilder private var recentSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recently Viewed on This iPhone")
                    .font(.headline)
                Spacer()
                if !visibleRecents.isEmpty {
                    Button("Clear") { recents.clear(isDemo: env.isDemo) }
                        .font(.subheadline)
                        .tint(Theme.teal)
                }
            }

            if visibleRecents.isEmpty {
                Text("Analyses you open will appear here so you can reopen them with one tap.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(visibleRecents) { item in
                    recentRow(item)
                }
                Text("Only the ID and filename are remembered on this iPhone. The analysis itself is loaded from the backend.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func recentRow(_ item: RecentAnalysis) -> some View {
        Button {
            fieldFocused = false
            let service = env.service
            Task { await vm.reopen(item.id, using: service) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "clock.arrow.circlepath")
                    .foregroundStyle(Theme.teal)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.filename)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    Text("\(item.id.prefix(8))… · \(item.viewedAt.formatted(.relative(presentation: .named)))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(vm.isLoading)
        .contextMenu {
            Button(role: .destructive) {
                recents.remove(item.id)
            } label: {
                Label("Remove from Recents", systemImage: "trash")
            }
        }
        .accessibilityHint("Reopens this analysis")
    }

    // MARK: Bottom action

    private var openBar: some View {
        Button {
            openTyped()
        } label: {
            Label(vm.isLoading ? "Opening…" : "Open Analysis",
                  systemImage: vm.isLoading ? "hourglass" : "arrow.up.right.square")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!vm.canOpen)
        .padding(.horizontal)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.bar)
    }

    private func openTyped() {
        fieldFocused = false
        let service = env.service
        Task { await vm.open(using: service) }
    }
}
