//
//  SpeechTimelineView.swift
//  RepairDesk
//
//  Draws the detector's speech ranges proportionally against the recording
//  duration. Tap a range to select it. Selection is shared with the list
//  in AnalysisResultView through `selection`.
//

import SwiftUI

struct SpeechTimelineView: View {
    let duration: Double
    let segments: [SpeechSegment]
    @Binding var selection: Int?

    @ScaledMetric(relativeTo: .caption2) private var axisHeight: CGFloat = 20
    private let trackHeight: CGFloat = 64

    private var safeDuration: Double { max(duration, 0.001) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            track
            axis
            Text("Time in seconds")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: Track

    private var track: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.quiet)

                ForEach(ticks, id: \.self) { tick in
                    Rectangle()
                        .fill(Color.secondary.opacity(0.18))
                        .frame(width: 1)
                        .offset(x: xPosition(tick, width))
                }

                ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                    let startX = xPosition(segment.startSeconds, width)
                    let endX = xPosition(segment.endSeconds, width)
                    let segmentWidth = max(8, min(endX - startX, width - startX))
                    let isSelected = selection == index

                    Button {
                        selection = isSelected ? nil : index
                        Haptics.select()
                    } label: {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Theme.teal.opacity(selection == nil || isSelected ? 1 : 0.4))
                            .overlay {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(Color.primary, lineWidth: 2)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .frame(width: segmentWidth, height: trackHeight - 16)
                    .offset(x: startX)
                    .accessibilityLabel("Speech range \(index + 1)")
                    .accessibilityValue("\(Fmt.seconds(segment.startSeconds)) to \(Fmt.seconds(segment.endSeconds))")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .frame(height: trackHeight)
    }

    // MARK: Axis

    private var axis: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .topLeading) {
                ForEach(ticks, id: \.self) { tick in
                    Text("\(Int(tick))s")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .position(x: min(max(xPosition(tick, width), 14), width - 14),
                                  y: axisHeight / 2)
                }
            }
        }
        .frame(height: axisHeight)
        .accessibilityHidden(true)
    }

    // MARK: Math

    private func xPosition(_ seconds: Double, _ width: CGFloat) -> CGFloat {
        CGFloat(min(max(seconds / safeDuration, 0), 1)) * width
    }

    /// Whole-second tick marks, about six or fewer across the track.
    private var ticks: [Double] {
        let candidates: [Double] = [1, 2, 5, 10, 15, 20, 30, 60, 120, 300, 600, 1800]
        let step = candidates.first { safeDuration / $0 <= 6 } ?? 3600
        return Array(stride(from: 0.0, through: safeDuration, by: step))
    }
}
