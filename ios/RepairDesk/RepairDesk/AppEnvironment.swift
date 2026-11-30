//
//  AppEnvironment.swift
//  RepairDesk
//
//  Chooses the active service (demo or live), remembers the Mac address,
//  stores recently viewed analyses, and provides the settings sheet.
//

import SwiftUI
import Combine

@MainActor
final class AppEnvironment: ObservableObject {
    enum Mode: String, CaseIterable {
        case demo, live
    }

    private enum Keys {
        static let mode = "repairdesk.mode"
        static let address = "repairdesk.serverAddress"
    }

    @Published var mode: Mode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: Keys.mode) }
    }

    /// Example: http://192.168.1.10:8000
    @Published var serverAddress: String {
        didSet { UserDefaults.standard.set(serverAddress, forKey: Keys.address) }
    }

    init() {
        let saved = UserDefaults.standard.string(forKey: Keys.mode)
        mode = Mode(rawValue: saved ?? "") ?? .demo     // demo until you switch it
        serverAddress = UserDefaults.standard.string(forKey: Keys.address) ?? ""
    }

    var isDemo: Bool { mode == .demo }

    /// The only place the views get a service from.
    var service: RepairDeskService {
        switch mode {
        case .demo: return DemoRepairDeskService()
        case .live: return LiveRepairDeskService(address: serverAddress)
        }
    }
}

// MARK: - Recently viewed

struct RecentAnalysis: Codable, Identifiable, Hashable {
    let id: String
    var filename: String
    var viewedAt: Date
    var isDemo: Bool
}

@MainActor
final class RecentsStore: ObservableObject {
    @Published private(set) var items: [RecentAnalysis] = []

    private let key = "repairdesk.recentAnalyses.v1"
    private let limit = 20

    init() { load() }

    func record(_ analysis: Analysis, isDemo: Bool) {
        items.removeAll { $0.id == analysis.id }
        items.insert(RecentAnalysis(id: analysis.id, filename: analysis.filename,
                                    viewedAt: .now, isDemo: isDemo), at: 0)
        if items.count > limit { items = Array(items.prefix(limit)) }
        save()
    }

    func remove(_ id: String) {
        items.removeAll { $0.id == id }
        save()
    }

    func clear(isDemo: Bool) {
        items.removeAll { $0.isDemo == isDemo }
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([RecentAnalysis].self, from: data) else { return }
        items = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Data source", selection: $env.mode) {
                        Text("Demo data").tag(AppEnvironment.Mode.demo)
                        Text("Live backend").tag(AppEnvironment.Mode.live)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("Demo mode returns clearly labeled sample results and sends nothing over the network.")
                }

                Section {
                    TextField("http://192.168.1.10:8000", text: $env.serverAddress)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                } header: {
                    Text("Mac address (live backend)")
                } footer: {
                    Text("Use your Mac's Wi-Fi IP address or its .local name, plus port 8000. Start the backend with --host 0.0.0.0 so your iPhone can reach it. Your iPhone and Mac must be on the same network.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct SettingsToolbar: ViewModifier {
    @EnvironmentObject private var env: AppEnvironment
    @State private var showSettings = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if env.isDemo { DemoBadge() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
    }
}

extension View {
    func settingsToolbar() -> some View {
        modifier(SettingsToolbar())
    }
}
