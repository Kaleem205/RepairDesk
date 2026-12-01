import SwiftUI

struct AnalysisResultView: View {
    let analysis: Analysis

    @EnvironmentObject private var recents: RecentsStore
    @EnvironmentObject private var jobs: JobStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    enum Mode: String, CaseIterable, Identifiable {
        case original = "Original"
        case reduced = "Noise-Reduced"
        case compare = "Compare"

        var id: String { rawValue }
    }

    @State private var mode: Mode = .original
    @State private var selectedSegment: Int?
    @State private var showDetails = false
    @State private var copiedKey: String?
    @State private var toastMessage: String?
    @State private var jobDraft: RepairJob?

    private var isDemoAnalysis: Bool { DemoFixtures.byID[analysis.id] != nil }
    private var anim: Animation? { reduceMotion ? nil : .smooth }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if isDemoAnalysis { demoBanner }
                headerCard
                transcriptSection
                timelineSection
                technicalSection
            }
            .padding()
            .padding(.bottom, 40)
        }
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle("Result")
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) { toast }
        .sheet(item: $jobDraft) { job in
            JobEditorView(job: job)
        }
        .task { recents.record(analysis, isDemo: isDemoAnalysis) }
    }

    // MARK: - Demo banner

    private var demoBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "testtube.2")
            Text("Demo data. This is a sample result, not from a real recording.")
                .font(.footnote.weight(.semibold))
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.amber)
        .padding(12)
        .background(
            Theme.amber.opacity(0.14),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: - Header

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(analysis.filename)
                .font(.title2.weight(.bold))
                .lineLimit(4)
                .truncationMode(.middle)
                .textSelection(.enabled)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) { infoLabels }
                VStack(alignment: .leading, spacing: 6) { infoLabels }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            let existingJob = jobs.job(for: analysis)
            let original = analysis.transcripts.original
            let reduced = analysis.transcripts.noiseReduced
            let preferredOrder = mode == .reduced ? [reduced, original] : [original, reduced]
            let usableTranscript = preferredOrder.first { transcript in
                transcript.contains { $0.isLetter || $0.isNumber }
            }

            Button {
                if let existingJob {
                    jobDraft = existingJob
                } else if let usableTranscript {
                    jobDraft = RepairJob.draft(
                        from: analysis,
                        transcript: usableTranscript,
                        isDemo: isDemoAnalysis
                    )
                }
            } label: {
                Label(
                    existingJob == nil ? "Create Repair Job" : "Open Repair Job",
                    systemImage: existingJob == nil ? "plus" : "wrench"
                )
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(jobs.loadError != nil || (existingJob == nil && usableTranscript == nil))

            VStack(alignment: .leading, spacing: 6) {
                Button {
                    copy(analysis.id, key: "id", message: "Analysis ID copied")
                } label: {
                    Label(
                        copiedKey == "id" ? "Copied" : "Copy Analysis ID",
                        systemImage: copiedKey == "id" ? "checkmark.circle.fill" : "doc.on.doc"
                    )
                }
                .buttonStyle(SecondaryButtonStyle())

                Text(analysis.id)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .cardStyle()
    }

    @ViewBuilder private var infoLabels: some View {
        Label(Fmt.duration(analysis.durationSeconds), systemImage: "clock")
        let count = analysis.speechSegments.count
        Label("\(count) speech \(count == 1 ? "range" : "ranges")", systemImage: "waveform")
    }

    // MARK: - Transcript

    private var transcriptSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What the customer said")
                .font(.title3.weight(.bold))

            Group {
                if typeSize.isAccessibilitySize {
                    transcriptPicker.pickerStyle(.menu)
                } else {
                    transcriptPicker.pickerStyle(.segmented)
                }
            }
            .onChange(of: mode) { Haptics.select() }

            Group {
                switch mode {
                case .original:
                    transcriptBlock("Original", text: analysis.transcripts.original, key: "original")
                case .reduced:
                    transcriptBlock("Noise-Reduced", text: analysis.transcripts.noiseReduced, key: "reduced")
                case .compare:
                    compareView
                }
            }
            .id(mode)
            .transition(.opacity)
        }
    }

    private var transcriptPicker: some View {
        Picker("Transcript version", selection: $mode.animation(anim)) {
            ForEach(Mode.allCases) { option in
                Text(option.rawValue).tag(option)
            }
        }
    }

    @ViewBuilder private var compareView: some View {
        if analysis.transcripts.match {
            VStack(alignment: .leading, spacing: 12) {
                Label("Both transcripts match.", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.teal)

                transcriptBlock(
                    "Transcript (same in both versions)",
                    text: analysis.transcripts.original,
                    key: "both"
                )
            }
        } else {
            VStack(spacing: 12) {
                transcriptBlock("Original", text: analysis.transcripts.original, key: "original")
                transcriptBlock("Noise-Reduced", text: analysis.transcripts.noiseReduced, key: "reduced")
            }
        }
    }

    private func transcriptBlock(_ title: String, text: String, key: String) -> some View {
        let isEmpty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(.caption.weight(.bold))
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.teal)

                Spacer()

                Button {
                    copy(text, key: key, message: "Transcript copied")
                } label: {
                    Label(
                        copiedKey == key ? "Copied" : "Copy",
                        systemImage: copiedKey == key ? "checkmark.circle.fill" : "doc.on.doc"
                    )
                    .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .tint(Theme.teal)
                .disabled(isEmpty)
                .accessibilityLabel("Copy \(title) transcript")
            }

            if isEmpty {
                Text("No transcript text was returned for this version.")
                    .foregroundStyle(.secondary)
            } else {
                Text(text)
                    .font(.title3)
                    .lineSpacing(6)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(alignment: .leading) {
            Capsule()
                .fill(Theme.teal)
                .frame(width: 4)
                .padding(.vertical, 16)
        }
    }

    // MARK: - Timeline

    private var timelineSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Detected speech")
                .font(.title3.weight(.bold))

            Text("Ranges where the speech detector thinks someone was talking. They don't line up with individual words.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            if analysis.speechSegments.isEmpty {
                Text("No speech ranges were returned for this analysis.")
                    .foregroundStyle(.secondary)
            } else {
                SpeechTimelineView(
                    duration: analysis.durationSeconds,
                    segments: analysis.speechSegments,
                    selection: $selectedSegment
                )
                selectionDetail
                rangeList
            }
        }
        .cardStyle()
        .animation(anim, value: selectedSegment)
    }

    @ViewBuilder private var selectionDetail: some View {
        if let index = selectedSegment, analysis.speechSegments.indices.contains(index) {
            let segment = analysis.speechSegments[index]

            VStack(alignment: .leading, spacing: 8) {
                Text("Range \(index + 1)")
                    .font(.headline)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 96), alignment: .leading)],
                    alignment: .leading,
                    spacing: 8
                ) {
                    stat("Start", Fmt.seconds(segment.startSeconds))
                    stat("End", Fmt.seconds(segment.endSeconds))
                    stat("Duration", Fmt.seconds(segment.durationSeconds))
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Theme.teal.opacity(0.14),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .accessibilityElement(children: .combine)
        } else {
            Text("Tap a range to see its start, end and duration.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.body.monospacedDigit().weight(.semibold))
        }
    }

    private var rangeList: some View {
        VStack(spacing: 8) {
            ForEach(Array(analysis.speechSegments.enumerated()), id: \.offset) { index, segment in
                let isSelected = selectedSegment == index

                Button {
                    selectedSegment = isSelected ? nil : index
                    Haptics.select()
                } label: {
                    HStack(spacing: 12) {
                        Text("\(index + 1)")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Theme.onTeal)
                            .frame(width: 28, height: 28)
                            .background(Theme.teal, in: Circle())

                        Text("\(Fmt.seconds(segment.startSeconds)) → \(Fmt.seconds(segment.endSeconds))")
                            .font(.body.monospacedDigit())
                            .foregroundStyle(.primary)

                        Spacer(minLength: 8)

                        Text(Fmt.seconds(segment.durationSeconds))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)

                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Theme.teal)
                        }
                    }
                    .padding(12)
                    .background(
                        isSelected ? Theme.teal.opacity(0.18) : Theme.quiet.opacity(0.7),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    "Range \(index + 1), \(Fmt.seconds(segment.startSeconds)) to \(Fmt.seconds(segment.endSeconds))"
                )
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    // MARK: - Technical details

    private var technicalSection: some View {
        DisclosureGroup(isExpanded: $showDetails) {
            VStack(spacing: 12) {
                LabeledContent("Original sample rate", value: Fmt.hertz(analysis.sampleRateHz))
                LabeledContent("Original channels", value: Fmt.channels(analysis.channels))

                LabeledContent(
                    "Prepared sample rate",
                    value: analysis.preparedAudio.map { Fmt.hertz($0.sampleRateHz) } ?? "Not available"
                )

                LabeledContent(
                    "Prepared channels",
                    value: analysis.preparedAudio.map { Fmt.channels($0.channels) } ?? "Not available"
                )

                LabeledContent(
                    "Processing time",
                    value: analysis.processingSeconds.map { Fmt.seconds($0) } ?? "Not available"
                )

                LabeledContent(
                    "Real-time factor",
                    value: analysis.realTimeFactor.map { String(format: "%.3f×", $0) } ?? "Not available"
                )

                Text("Real-time factor is processing time divided by recording length. Below 1 means faster than real time.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 12)
        } label: {
            Label("Technical Details", systemImage: "gearshape.2")
                .font(.headline)
        }
        .tint(Theme.teal)
        .cardStyle()
    }

    // MARK: - Copy confirmation

    private func copy(_ text: String, key: String, message: String) {
        UIPasteboard.general.string = text
        Haptics.success()
        AccessibilityNotification.Announcement(message).post()

        withAnimation(anim) {
            copiedKey = key
            toastMessage = message
        }

        Task {
            try? await Task.sleep(for: .seconds(1.8))

            withAnimation(anim) {
                if copiedKey == key { copiedKey = nil }
                if toastMessage == message { toastMessage = nil }
            }
        }
    }

    @ViewBuilder private var toast: some View {
        if let toastMessage {
            Label(toastMessage, systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: Capsule())
                .padding(.bottom, 24)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
