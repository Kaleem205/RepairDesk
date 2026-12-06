//
//  AnalyzeView.swift
//  RepairDesk
//
//  The Analyze tab: idle, file-selected, processing, success and failure.
//  Same layout as before, with light visual polish only.
//

import SwiftUI
import Combine

@MainActor
final class AnalyzeViewModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case selected
        case processing
        case succeeded
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var file: SelectedAudio?
    @Published var presented: Analysis?
    private var lastResult: Analysis?

    var isProcessing: Bool { phase == .processing }

    func select(_ newFile: SelectedAudio) {
        guard !isProcessing else { return }
        file = newFile
        presented = nil
        lastResult = nil
        phase = .selected
        Haptics.select()
    }

    func importRecording(_ url: URL) {
        guard !isProcessing else { return }

        do {
            select(try AudioImporter.copy(url))
        } catch let error as ServiceError {
            failImport(error.localizedDescription)
        } catch {
            failImport(ServiceError.unreadableFile(url.lastPathComponent).localizedDescription)
        }
    }

    func remove() {
        guard !isProcessing else { return }
        file = nil
        lastResult = nil
        phase = .idle
    }

    func failImport(_ message: String) {
        guard !isProcessing else { return }
        file = nil
        presented = nil
        lastResult = nil
        phase = .failed(message)
        Haptics.error()
    }

    func openLastResult() {
        presented = lastResult
    }

    /// Ignored while a request is already running, so double taps can't submit twice.
    func analyze(using service: RepairDeskService) async {
        guard let file, !isProcessing else { return }
        phase = .processing
        do {
            let analysis = try await service.analyze(file: file)
            lastResult = analysis
            phase = .succeeded
            Haptics.success()
            presented = analysis
        } catch is CancellationError {
            phase = .selected
        } catch {
            phase = .failed(error.localizedDescription)
            Haptics.error()
        }
    }
}

struct AnalyzeView: View {
    @EnvironmentObject private var env: AppEnvironment
    @ObservedObject var vm: AnalyzeViewModel
    @State private var showPicker = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    hero
                    statusContent
                    if env.isDemo { demoMenu }
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Theme.canvas.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { actionBar }
            .navigationTitle("Analyze")
            .navigationBarTitleDisplayMode(.inline)
            .settingsToolbar()
            .navigationDestination(item: $vm.presented) { AnalysisResultView(analysis: $0) }
            .fileImporter(isPresented: $showPicker,
                          allowedContentTypes: AudioImporter.types,
                          allowsMultipleSelection: false,
                          onCompletion: handleImport)
        }
    }

    // MARK: Hero

    private var hero: some View {
        VStack(spacing: 18) {
            Wordmark()
            AudioMotif(isActive: vm.isProcessing)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            VStack(spacing: 8) {
                Text("Customer support recordings, decoded.")
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text("Choose a voice note or support recording.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.78))
            }
            .foregroundStyle(.white)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity)
        .background {
            let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
            ZStack {
                shape.fill(LinearGradient(colors: [Theme.navy, Theme.navyLift],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                // Soft teal light behind the waveform
                shape.fill(RadialGradient(colors: [Theme.tealBright.opacity(0.16), .clear],
                                          center: .center, startRadius: 0, endRadius: 220))
            }
        }
        // Fine edge highlight, brighter at the top, for a crisper card
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.20), .white.opacity(0.04)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
        }
        .shadow(color: Theme.navy.opacity(0.25), radius: 18, y: 10)
    }

    // MARK: State content

    private var statusContent: some View {
        VStack(spacing: 16) {
            if let file = vm.file {
                SelectedFileCard(file: file, locked: vm.isProcessing,
                                 onReplace: { showPicker = true },
                                 onRemove: { vm.remove() })
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            switch vm.phase {
            case .idle:
                Label("Supported formats: \(AudioImporter.formatNames).",
                      systemImage: "tray")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            case .selected:
                EmptyView()
            case .processing:
                processingPanel.transition(.opacity)
            case .succeeded:
                successPanel.transition(.opacity)
            case .failed(let message):
                NoticeCard(title: "Couldn't analyze this recording", message: message)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .smooth, value: vm.phase)
        .animation(reduceMotion ? nil : .smooth, value: vm.file)
    }

    private var processingPanel: some View {
        HStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
                .tint(Theme.teal)
            VStack(alignment: .leading, spacing: 6) {
                Text("Analyzing recording…").font(.headline)
                Text("Reading the audio, detecting speech and transcribing the original and noise-reduced versions. This can take a little while.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle(accent: Theme.teal)
        .accessibilityElement(children: .combine)
    }

    private var successPanel: some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.teal)
            VStack(alignment: .leading, spacing: 2) {
                Text("Analysis complete").font(.headline)
                Text("Your result is ready.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .cardStyle(accent: Theme.teal)
        .accessibilityElement(children: .combine)
    }

    // MARK: Demo files

    private var demoMenu: some View {
        Menu {
            ForEach(DemoFixtures.sampleFiles) { sample in
                Button(sample.filename) { vm.select(sample) }
            }
        } label: {
            Label("Use a demo file", systemImage: "testtube.2")
                .font(.subheadline.weight(.semibold))
        }
        .disabled(vm.isProcessing)
        .tint(Theme.amber)
    }

    // MARK: Bottom actions

    private var actionBar: some View {
        VStack(spacing: 10) {
            switch vm.phase {
            case .idle:
                primary("Choose Audio File", icon: "folder.badge.plus") { showPicker = true }
                secondary("Analyze Recording", icon: "waveform.badge.magnifyingglass") {}
                    .disabled(true)
            case .selected:
                primary("Analyze Recording", icon: "waveform.badge.magnifyingglass") { startAnalysis() }
            case .processing:
                primary("Analyzing…", icon: "hourglass") {}
                    .disabled(true)
            case .succeeded:
                primary("View Result", icon: "doc.text.magnifyingglass") { vm.openLastResult() }
                secondary("Analyze Another File", icon: "arrow.triangle.2.circlepath") { showPicker = true }
            case .failed:
                primary("Try Again", icon: "arrow.clockwise") {
                    if vm.file == nil { showPicker = true } else { startAnalysis() }
                }
                secondary("Choose Another File", icon: "folder") { showPicker = true }
            }
        }
        .padding(.horizontal)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private func primary(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).frame(maxWidth: .infinity)
        }
        .buttonStyle(PrimaryButtonStyle())
    }

    private func secondary(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).frame(maxWidth: .infinity)
        }
        .buttonStyle(SecondaryButtonStyle())
    }

    // MARK: Actions

    private func startAnalysis() {
        let service = env.service
        Task { await vm.analyze(using: service) }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            vm.importRecording(url)
        case .failure(let error):
            if (error as? CocoaError)?.code == .userCancelled { return }
            vm.failImport("The audio file couldn't be opened. Try choosing it again.")
        }
    }
}

// MARK: - Selected file card

struct SelectedFileCard: View {
    let file: SelectedAudio
    let locked: Bool
    var onReplace: () -> Void
    var onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "waveform.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(Theme.teal)
                VStack(alignment: .leading, spacing: 4) {
                    Text("SELECTED RECORDING")
                        .font(.caption.weight(.semibold))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)
                    Text(file.filename)
                        .font(.headline)
                        .lineLimit(4)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }

            Divider()

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { buttons }
                VStack(alignment: .leading, spacing: 10) { buttons }
            }
            .buttonStyle(.bordered)
            .disabled(locked)
        }
        .cardStyle()
    }

    @ViewBuilder private var buttons: some View {
        Button(action: onReplace) {
            Label("Replace", systemImage: "arrow.triangle.2.circlepath")
        }
        .tint(Theme.teal)

        Button(role: .destructive, action: onRemove) {
            Label("Remove", systemImage: "trash")
        }
    }
}
