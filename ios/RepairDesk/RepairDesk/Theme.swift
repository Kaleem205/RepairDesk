//
//  Theme.swift
//  RepairDesk
//
//  Colors, shared styles, haptics, number formatting and the audio motif.
//  Deep navy surfaces, electric teal for actions and speech, amber for warnings.
//  Every color adapts to light and Dark Mode.
//

import SwiftUI
import UIKit

extension Color {
    init(light: Color, dark: Color) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
    }
}

enum Theme {
    static let navy = Color(red: 0.03, green: 0.08, blue: 0.17)
    static let navyLift = Color(red: 0.05, green: 0.19, blue: 0.31)
    static let tealBright = Color(red: 0.13, green: 0.86, blue: 0.80)

    static let teal = Color(light: Color(red: 0.00, green: 0.47, blue: 0.50),
                            dark: Color(red: 0.13, green: 0.86, blue: 0.80))
    static let onTeal = Color(light: .white, dark: Color(red: 0.03, green: 0.08, blue: 0.17))
    static let amber = Color(light: Color(red: 0.70, green: 0.40, blue: 0.00),
                             dark: Color(red: 1.00, green: 0.75, blue: 0.28))

    static let canvas = Color(light: Color(red: 0.94, green: 0.96, blue: 0.98),
                              dark: Color(red: 0.03, green: 0.08, blue: 0.17))
    static let card = Color(light: .white, dark: Color(red: 0.07, green: 0.14, blue: 0.27))
    static let quiet = Color(light: Color(red: 0.87, green: 0.91, blue: 0.95),
                             dark: Color(red: 0.04, green: 0.10, blue: 0.21))
}

// MARK: - Card

struct CardStyle: ViewModifier {
    var accent: Color?

    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder((accent ?? Color.primary).opacity(accent == nil ? 0.08 : 0.55), lineWidth: 1)
            )
    }
}

extension View {
    func cardStyle(accent: Color? = nil) -> some View {
        modifier(CardStyle(accent: accent))
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.onTeal.opacity(isEnabled ? 1 : 0.7))
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 16)
            .background(Theme.teal.opacity(isEnabled ? 1 : 0.4),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.teal)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 16)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.teal, lineWidth: 1.5)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}

// MARK: - Haptics

@MainActor
enum Haptics {
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}

// MARK: - Formatting

enum Fmt {
    static func seconds(_ value: Double) -> String {
        String(format: "%.2f s", value)
    }

    static func duration(_ value: Double) -> String {
        if value < 60 { return String(format: "%.1f s", value) }
        let total = Int(value.rounded(.down))
        return String(format: "%d:%02d (%.1f s)", total / 60, total % 60, value)
    }

    static func channels(_ count: Int) -> String {
        switch count {
        case 1: return "1 (mono)"
        case 2: return "2 (stereo)"
        default: return "\(count)"
        }
    }

    static func hertz(_ value: Int) -> String {
        "\(value.formatted()) Hz"
    }
}

// MARK: - Branding

struct Wordmark: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform.badge.magnifyingglass")
                .font(.system(.title, weight: .bold))
                .foregroundStyle(Theme.tealBright)
            (Text("Repair").foregroundStyle(.white) + Text("Desk").foregroundStyle(Theme.tealBright))
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("RepairDesk")
    }
}

/// Decorative audio bars. Animates only when `isActive`, and never when
/// Reduce Motion is on.
struct AudioMotif: View {
    var isActive = false
    var barCount = 27

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || !isActive)) { context in
            let t = (reduceMotion || !isActive) ? 0 : context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 4) {
                ForEach(0..<barCount, id: \.self) { index in
                    Capsule()
                        .fill(LinearGradient(colors: [Theme.tealBright, Theme.tealBright.opacity(0.45)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(height: barHeight(index, t))
                }
            }
        }
        .frame(height: 84)
        .accessibilityHidden(true)
    }

    private func barHeight(_ index: Int, _ t: Double) -> CGFloat {
        let x = Double(index) / Double(max(barCount - 1, 1))
        let envelope = sin(x * .pi)
        let wobble = isActive
            ? 0.5 + 0.5 * sin(t * 4 + Double(index) * 0.7)
            : 0.5 + 0.5 * sin(Double(index) * 0.9)
        return CGFloat(8 + 72 * envelope * (0.25 + 0.75 * wobble))
    }
}

struct DemoBadge: View {
    var body: some View {
        Label("Demo Mode", systemImage: "testtube.2")
            .font(.caption.weight(.bold))
            .foregroundStyle(Theme.amber)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.amber.opacity(0.15), in: Capsule())
            .accessibilityLabel("Demo mode. Results are sample data.")
    }
}

/// Shared warning / error card.
struct NoticeCard: View {
    let title: String
    let message: String
    var systemImage = "exclamationmark.triangle.fill"

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(Theme.amber)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(message).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .cardStyle(accent: Theme.amber)
        .accessibilityElement(children: .combine)
    }
}
